#Requires -Version 7.2
<#
.SYNOPSIS
    Compares the issue labels of a GitHub repository with a label file and syncs them after approval.

.DESCRIPTION
    Without -ApprovalCode the script only reads. It prints a preview of what it would rename, update, create and delete, with a
    code that belongs to exactly those changes. With -ApprovalCode it compares again and makes the changes only when the code still
    matches, so an approval never covers changes that nobody saw. Afterwards it compares once more to prove that nothing is left.

    Labels that are not in the label file are kept, unless they are passed to -Delete.
    A label whose name differs only in emoji or capitals is renamed, so issues keep it.

    Requires PowerShell 7.2 or later and the GitHub CLI (gh) with a login that may manage labels.

.PARAMETER Repository
    Repository as owner/name. Defaults to the repository of the current folder.

.PARAMETER LabelFile
    Path of a jsonc label file. Defaults to .github/github-labels.jsonc on the default branch of the repository, or else to the
    default label set of this skill.

.PARAMETER Delete
    Labels to delete. Separate names with '|', because 'pwsh -File' can't pass a list.

.PARAMETER ApprovalCode
    Code of the approved preview. Pass the other parameters exactly as in that preview.
#>
[CmdletBinding()]
param(
    [string]$Repository,

    [string]$LabelFile,

    [string[]]$Delete = @(),

    [string]$ApprovalCode
)

$ErrorActionPreference = 'Stop'

$script:StatusPrefix = 'status: '
$script:StatusWorkflow = '.github/workflows/issue-status-labels.yml'
$script:RepositoryLabelFile = '.github/github-labels.jsonc'
$script:DefaultLabelFile = Join-Path -Path $PSScriptRoot -ChildPath '../assets/github-labels.jsonc'

# Labels of release-please. Releases break without them.
$script:ManagedPattern = '^autorelease: '

function Invoke-Gh {
    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [string]$InputText,

        [switch]$AllowNotFound
    )

    # gh writes UTF-8. Without this, Windows consoles garble emoji in label names.
    $encoding = [Console]::OutputEncoding
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $OutputEncoding = [Text.UTF8Encoding]::new($false)
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $all = if ($InputText) { $InputText | gh @Arguments 2>&1 } else { gh @Arguments 2>&1 }
        $exitCode = $LASTEXITCODE
    } finally {
        [Console]::OutputEncoding = $encoding
    }

    $errorText = ($all | Where-Object { $_ -is [Management.Automation.ErrorRecord] }) -join ' '
    if ($exitCode -ne 0) {
        if ($AllowNotFound -and $errorText -match 'HTTP 404') { return $null }
        throw "gh $($Arguments[0]) failed: $errorText"
    }

    $all | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }
}

function ConvertTo-LabelRecord {
    param($Label)

    [pscustomobject]@{
        Name        = ([string]$Label.name).Trim()
        Color       = ([string]$Label.color).TrimStart('#').ToLowerInvariant()
        Description = [string]$Label.description
        IsDefault   = [bool]$Label.isDefault
        Usage       = [int]$Label.issues.totalCount + [int]$Label.pullRequests.totalCount
    }
}

function ConvertFrom-LabelFile {
    param([Parameter(Mandatory)][string]$Content)

    ($Content | ConvertFrom-Json).labels | Where-Object { $_ } | ForEach-Object { ConvertTo-LabelRecord $_ }
}

# GitHub ignores case when it compares label names.
function Assert-LabelSet {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Label
    )

    if ($Label.Count -eq 0) { throw 'The label file has no labels.' }

    if ($Label | Where-Object { [string]::IsNullOrWhiteSpace($_.Name) }) {
        throw 'The label file has a label without a name.'
    }

    $duplicates = @($Label | Group-Object -Property Name | Where-Object { $_.Count -gt 1 })
    if ($duplicates.Count -gt 0) {
        throw "Duplicate label name(s): $($duplicates.Name -join ', ')."
    }

    $colors = @($Label | Where-Object { $_.Color -notmatch '^[0-9a-f]{6}$' })
    if ($colors.Count -gt 0) {
        throw "Not a 6-digit hex color: $($colors.Name -join ', ')."
    }
}

# The name without emoji, in lower case: 'bug', 'Bug' and 'bug :beetle:' have the same key.
function Get-LabelKey {
    param([Parameter(Mandatory)][string]$Name)

    $key = $Name -replace '(?<!\S):[A-Za-z0-9_+-]+:(?!\S)', ' ' -replace '[\p{So}\p{Cs}\uFE0F\u200D]', ' '
    $key = ($key -replace '\s+', ' ').Trim().ToLowerInvariant()
    if ($key) { $key } else { $Name.ToLowerInvariant() }
}

function Get-LabelPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]]$Desired,

        [AllowEmptyCollection()]
        [object[]]$Remote = @(),

        [AllowEmptyCollection()]
        [string[]]$Delete = @(),

        [switch]$SkipStatus
    )

    $skipped = @()
    if ($SkipStatus) {
        $skipped = @($Desired | Where-Object { $_.Name -like "$script:StatusPrefix*" })
        $Desired = @($Desired | Where-Object { $_.Name -notlike "$script:StatusPrefix*" })
    }

    $remoteByName = @{}
    foreach ($label in $Remote) { $remoteByName[$label.Name] = $label }
    $desiredByName = @{}
    foreach ($label in $Desired) { $desiredByName[$label.Name] = $label }

    $deleteNames = @($Delete | Where-Object { $_ } | Sort-Object -Unique)
    foreach ($name in $deleteNames) {
        if (-not $remoteByName.ContainsKey($name)) { throw "Can't delete '$name': the repository has no such label." }
        if ($desiredByName.ContainsKey($name)) { throw "Can't delete '$name': it is in the label file." }
        if ($name -match $script:ManagedPattern) { throw "Can't delete '$name': a release tool manages it." }
    }

    # Labels that no label in the file has as its exact name.
    $free = @($Remote | Where-Object { -not $desiredByName.ContainsKey($_.Name) -and $_.Name -notin $deleteNames })
    $desiredKeys = @($Desired | ForEach-Object { Get-LabelKey $_.Name })

    $rename = [Collections.Generic.List[object]]::new()
    $update = [Collections.Generic.List[object]]::new()
    $create = [Collections.Generic.List[object]]::new()
    $conflict = [Collections.Generic.List[object]]::new()
    $unchanged = 0

    foreach ($label in $Desired) {
        $key = Get-LabelKey $label.Name
        $lookalikes = @($free | Where-Object { (Get-LabelKey $_.Name) -eq $key })
        $current = $remoteByName[$label.Name]

        if (-not $current -and $lookalikes.Count -eq 1 -and @($desiredKeys -eq $key).Count -eq 1) {
            $rename.Add([pscustomobject]@{ From = $lookalikes[0]; To = $label })
            continue
        }

        if ($lookalikes.Count -gt 0) {
            $conflict.Add([pscustomobject]@{ Name = $label.Name; Lookalikes = @($lookalikes.Name) })
        }

        if (-not $current) {
            $create.Add($label)
        } elseif ($current.Name -cne $label.Name) {
            $rename.Add([pscustomobject]@{ From = $current; To = $label })
        } elseif ($current.Color -ne $label.Color -or $current.Description -cne $label.Description) {
            $update.Add([pscustomobject]@{ From = $current; To = $label })
        } else {
            $unchanged++
        }
    }

    $renamed = @($rename | ForEach-Object { $_.From.Name })
    $kept = @($free | Where-Object { $_.Name -notin $renamed })

    [pscustomobject]@{
        Rename    = $rename.ToArray()
        Update    = $update.ToArray()
        Create    = $create.ToArray()
        Delete    = @($deleteNames | ForEach-Object { $remoteByName[$_] })
        Kept      = $kept
        Offered   = @($kept | Where-Object { $_.IsDefault -and $_.Usage -eq 0 -and $_.Name -notmatch $script:ManagedPattern })
        Conflict  = $conflict.ToArray()
        Skipped   = $skipped
        Unchanged = $unchanged
    }
}

function Test-LabelPlanEmpty {
    param([Parameter(Mandatory)]$Plan)

    ($Plan.Rename.Count + $Plan.Update.Count + $Plan.Create.Count + $Plan.Delete.Count) -eq 0
}

# The same changes to the same repository always give the same code. Any other change gives another code.
function Get-ApprovalCode {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)]$Plan
    )

    [string[]]$lines = @(
        ConvertTo-Json -Compress -InputObject @('repository', $Repository.ToLowerInvariant())
        foreach ($item in @($Plan.Rename) + @($Plan.Update)) {
            ConvertTo-Json -Compress -InputObject @('change', $item.From.Name, $item.From.Color, $item.From.Description, $item.To.Name, $item.To.Color, $item.To.Description)
        }
        foreach ($label in $Plan.Create) { ConvertTo-Json -Compress -InputObject @('create', $label.Name, $label.Color, $label.Description) }
        foreach ($label in $Plan.Delete) { ConvertTo-Json -Compress -InputObject @('delete', $label.Name, $label.Usage) }
    )
    [Array]::Sort($lines, [StringComparer]::Ordinal)
    $hash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($lines -join "`n"))
    [Convert]::ToHexString($hash).Substring(0, 8)
}

function Get-RepositoryLabel {
    param([Parameter(Mandatory)][string]$Repository)

    $owner, $name = $Repository -split '/', 2
    $query = 'query($owner:String!,$name:String!,$endCursor:String){repository(owner:$owner,name:$name){labels(first:100,after:$endCursor){pageInfo{hasNextPage endCursor} nodes{name color description isDefault issues{totalCount} pullRequests{totalCount}}}}}'
    Invoke-Gh -Arguments 'api', 'graphql', '--paginate', '-f', "owner=$owner", '-f', "name=$name", '-f', "query=$query", '--jq', '.data.repository.labels.nodes[]' |
        ForEach-Object { ConvertTo-LabelRecord ($_ | ConvertFrom-Json) }
}

function Get-RepositoryFile {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Path
    )

    $lines = Invoke-Gh -AllowNotFound -Arguments 'api', "repos/$Repository/contents/$Path", '-H', 'Accept: application/vnd.github.raw+json'
    if ($null -ne $lines) { $lines -join "`n" }
}

function Invoke-LabelRequest {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][ValidateSet('POST', 'PATCH', 'DELETE')][string]$Method,
        [string]$Name,
        [hashtable]$Body
    )

    $path = "repos/$Repository/labels"
    if ($Name) { $path += "/$([Uri]::EscapeDataString($Name))" }
    $arguments = @('api', '-X', $Method, $path)
    if ($Body) {
        $null = Invoke-Gh -Arguments ($arguments + '--input' + '-') -InputText ($Body | ConvertTo-Json -Compress)
    } else {
        $null = Invoke-Gh -Arguments $arguments
    }
}

function Invoke-LabelPlan {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)]$Plan
    )

    foreach ($item in $Plan.Rename) {
        Invoke-LabelRequest -Repository $Repository -Method PATCH -Name $item.From.Name -Body @{ new_name = $item.To.Name; color = $item.To.Color; description = $item.To.Description }
        "Renamed: $($item.From.Name) -> $($item.To.Name)"
    }
    foreach ($item in $Plan.Update) {
        Invoke-LabelRequest -Repository $Repository -Method PATCH -Name $item.From.Name -Body @{ color = $item.To.Color; description = $item.To.Description }
        "Updated: $($item.To.Name)"
    }
    foreach ($label in $Plan.Create) {
        Invoke-LabelRequest -Repository $Repository -Method POST -Body @{ name = $label.Name; color = $label.Color; description = $label.Description }
        "Created: $($label.Name)"
    }
    foreach ($label in $Plan.Delete) {
        Invoke-LabelRequest -Repository $Repository -Method DELETE -Name $label.Name
        "Deleted: $($label.Name)"
    }
}

function Format-LabelChange {
    param($From, $To)

    $changes = @(
        if ($From.Color -ne $To.Color) { "color #$($From.Color) -> #$($To.Color)" }
        if ($From.Description -cne $To.Description) { "description '$($From.Description)' -> '$($To.Description)'" }
    )
    if ($changes) { " ($($changes -join '; '))" }
}

function Format-LabelPlan {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)]$Plan
    )

    "Repository: $Repository"
    "Label file: $Source"
    ''
    "Rename: $($Plan.Rename.Count)"
    foreach ($item in $Plan.Rename) { "  $($item.From.Name) -> $($item.To.Name)$(Format-LabelChange $item.From $item.To)" }
    "Update: $($Plan.Update.Count)"
    foreach ($item in $Plan.Update) { "  $($item.To.Name)$(Format-LabelChange $item.From $item.To)" }
    "Create: $($Plan.Create.Count)"
    foreach ($label in $Plan.Create) { "  $($label.Name)" }
    "Delete: $($Plan.Delete.Count)"
    foreach ($label in $Plan.Delete) { "  $($label.Name) (used by $($label.Usage) issues and pull requests)" }
    "Unchanged: $($Plan.Unchanged)"
    "Kept, not in the label file: $($Plan.Kept.Count)"
    foreach ($label in $Plan.Kept) { "  $($label.Name) (used by $($label.Usage) issues and pull requests)" }

    foreach ($item in $Plan.Conflict) {
        "Look-alikes: '$($item.Name)' in the label file and '$($item.Lookalikes -join "', '")' in the repository. A rename is not possible, so the look-alikes are kept."
    }
    if ($Plan.Skipped.Count -gt 0) {
        "Skipped: $($Plan.Skipped.Count) status labels, because the repository has no $script:StatusWorkflow that keeps them up to date."
    }
    if ($Plan.Offered.Count -gt 0) {
        "Can be deleted, GitHub defaults that nothing uses: $($Plan.Offered.Name -join ' | ')"
    }
}

function Invoke-LabelSync {
    [CmdletBinding()]
    param(
        [string]$Repository,
        [string]$LabelFile,
        [string[]]$Delete = @(),
        [string]$ApprovalCode
    )

    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        throw 'The GitHub CLI (gh) was not found. Install it from https://cli.github.com.'
    }

    if (-not $Repository) {
        $Repository = Invoke-Gh -Arguments 'repo', 'view', '--json', 'nameWithOwner', '--jq', '.nameWithOwner'
    }
    if ($Repository -notmatch '^[\w.-]+/[\w.-]+$') { throw "Not a repository name such as owner/name: '$Repository'." }

    if ($LabelFile) {
        $content = Get-Content -LiteralPath $LabelFile -Raw
        $source = $LabelFile
    } else {
        $content = Get-RepositoryFile -Repository $Repository -Path $script:RepositoryLabelFile
        $source = "$script:RepositoryLabelFile of the repository"
        if (-not $content) {
            $content = Get-Content -LiteralPath $script:DefaultLabelFile -Raw
            $source = 'default label set of the skill'
        }
    }

    $desired = @(ConvertFrom-LabelFile -Content $content)
    Assert-LabelSet -Label $desired
    $deleteNames = @($Delete | ForEach-Object { $_ -split '\|' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $skipStatus = -not (Get-RepositoryFile -Repository $Repository -Path $script:StatusWorkflow)

    $plan = Get-LabelPlan -Desired $desired -Remote @(Get-RepositoryLabel -Repository $Repository) -Delete $deleteNames -SkipStatus:$skipStatus
    $empty = Test-LabelPlanEmpty -Plan $plan
    $code = Get-ApprovalCode -Repository $Repository -Plan $plan

    if (-not $ApprovalCode) {
        Format-LabelPlan -Repository $Repository -Source $source -Plan $plan
        ''
        if ($empty) { 'Nothing to change.' } else { "Nothing was changed. Approval code for exactly these changes: $code" }
        return
    }

    if ($ApprovalCode -ne $code) {
        throw "Approval code $ApprovalCode does not match the current changes. Nothing was changed. Make a new preview and ask for approval again."
    }
    if ($empty) { 'Nothing to change.'; return }

    try {
        Invoke-LabelPlan -Repository $Repository -Plan $plan
    } catch {
        throw "Stopped halfway: $($_.Exception.Message) Only the changes listed above were made. Make a new preview to see what is left."
    }

    # GitHub can need a moment before a query returns the new labels.
    foreach ($attempt in 1..4) {
        $left = Get-LabelPlan -Desired $desired -Remote @(Get-RepositoryLabel -Repository $Repository) -SkipStatus:$skipStatus
        $undeleted = @($left.Kept | Where-Object { $_.Name -in $deleteNames })
        if ((Test-LabelPlanEmpty -Plan $left) -and $undeleted.Count -eq 0) {
            'Verified: a new comparison finds nothing to change.'
            return
        }
        if ($attempt -lt 4) { Start-Sleep -Seconds 2 }
    }
    throw 'The changes were made, but a new comparison still finds differences. Make a new preview to see them.'
}

# Dot-sourcing only defines the functions.
if ($MyInvocation.InvocationName -ne '.') {
    Invoke-LabelSync -Repository $Repository -LabelFile $LabelFile -Delete $Delete -ApprovalCode $ApprovalCode
}
