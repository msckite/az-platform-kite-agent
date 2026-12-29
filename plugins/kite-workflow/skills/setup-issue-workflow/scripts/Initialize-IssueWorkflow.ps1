#Requires -Version 7.2
<#
.SYNOPSIS
    Sets up the issue workflow in a GitHub repository, after approval.

.DESCRIPTION
    Without -ApprovalCode the script only reads. It prints a preview of what is missing, with one code for each part. With -Part
    and -ApprovalCode it compares again and makes the changes of that part only when the code still matches.

    Files            Adds the missing files through one pull request. A repository without commits first gets a README.md.
    BranchDeletion   Turns on the automatic deletion of merged branches.
    Protection       Adds the rulesets that require a pull request with the approval of a human.

    With -WithProtection the files include .github/kite-workflow.json, which lists the machine accounts of the agents. The
    workflow that checks the human approval ignores their approvals.

    Existing files, issue forms, pull request templates and rulesets are never changed.

    Requires PowerShell 7.2 or later and the GitHub CLI (gh) with a login that administers the repository.

.PARAMETER Repository
    Repository as owner/name. Defaults to the repository of the current folder.

.PARAMETER WithProtection
    Also adds the workflow and the settings file that the merge protection needs to the pull request.

.PARAMETER AgentLogin
    GitHub logins of the machine accounts that agents use, separated by commas. Needs -WithProtection. Without it, a new
    settings file lists no account.

.PARAMETER Part
    The approved part.

.PARAMETER ApprovalCode
    Code of the approved part. Pass the other parameters exactly as in that preview.
#>
[CmdletBinding()]
param(
    [string]$Repository,

    [switch]$WithProtection,

    [string[]]$AgentLogin,

    [ValidateSet('', 'Files', 'BranchDeletion', 'Protection')]
    [string]$Part,

    [string]$ApprovalCode
)

$ErrorActionPreference = 'Stop'

. ([IO.Path]::Combine($PSScriptRoot, '..', '..', '..', 'scripts', 'Invoke-Gh.ps1'))

$script:Assets = [IO.Path]::Combine($PSScriptRoot, '..', 'assets')
# No issue number in the name: the status workflow would move that issue.
$script:SetupBranch = 'agent/setup-kite-workflow'
$script:Title = 'chore: Set up the issue workflow'
$script:SettingsFile = '.github/kite-workflow.json'

function Get-Asset {
    param([Parameter(Mandatory)][string]$Name)

    (Get-Content -LiteralPath (Join-Path $script:Assets $Name) -Raw) -replace "`r`n", "`n"
}

function Invoke-GraphQl {
    param(
        [Parameter(Mandatory)][string]$Query,
        [Parameter(Mandatory)][hashtable]$Variables
    )

    $body = @{ query = $Query; variables = $Variables } | ConvertTo-Json -Depth 10 -Compress
    (Invoke-Gh -Arguments 'api', 'graphql', '--input', '-' -InputText $body) -join "`n" | ConvertFrom-Json
}

function Invoke-RestRequest {
    param(
        [Parameter(Mandatory)][ValidateSet('POST', 'PUT', 'PATCH', 'DELETE')][string]$Method,
        [Parameter(Mandatory)][string]$Path,
        [string]$Json
    )

    $arguments = @('api', '-X', $Method, $Path)
    $lines = if ($Json) { Invoke-Gh -Arguments ($arguments + '--input' + '-') -InputText $Json } else { Invoke-Gh -Arguments $arguments }
    if ($lines) { $lines -join "`n" | ConvertFrom-Json }
}

function Get-RepositoryState {
    param([Parameter(Mandatory)][string]$Repository)

    $owner, $name = $Repository -split '/', 2
    $tree = '{ ... on Tree { entries { name } } }'
    $query = @"
query(`$owner: String!, `$name: String!, `$branch: String!) {
  repository(owner: `$owner, name: `$name) {
    hasIssuesEnabled deleteBranchOnMerge squashMergeAllowed viewerCanAdminister
    defaultBranchRef { name target { oid } }
    ref(qualifiedName: `$branch) { name }
    root: object(expression: "HEAD:") $tree
    github: object(expression: "HEAD:.github") $tree
    docs: object(expression: "HEAD:docs") $tree
    workflows: object(expression: "HEAD:.github/workflows") $tree
    forms: object(expression: "HEAD:.github/ISSUE_TEMPLATE") $tree
  }
}
"@
    $data = (Invoke-GraphQl -Query $query -Variables @{ owner = $owner; name = $name; branch = "refs/heads/$script:SetupBranch" }).data.repository

    # Private repositories on the free plan have no rulesets: GitHub answers with 403.
    $rulesets = $null
    try {
        $rulesets = @(Invoke-Gh -Arguments 'api', "repos/$Repository/rulesets?per_page=100", '--jq', '.[].name')
    } catch {
        if ($_.Exception.Message -notmatch 'HTTP 403') { throw }
    }

    $files = @(
        foreach ($folder in @{ root = ''; github = '.github/'; docs = 'docs/'; workflows = '.github/workflows/'; forms = '.github/ISSUE_TEMPLATE/' }.GetEnumerator()) {
            foreach ($entry in $data.($folder.Key).entries) { "$($folder.Value)$($entry.name)" }
        }
    )

    [pscustomobject]@{
        DefaultBranch    = $data.defaultBranchRef.name
        Head             = $data.defaultBranchRef.target.oid
        Files            = $files
        SetupBranch      = [bool]$data.ref
        HasIssues        = $data.hasIssuesEnabled
        DeletesBranches  = $data.deleteBranchOnMerge
        AllowsSquash     = $data.squashMergeAllowed
        CanAdminister    = $data.viewerCanAdminister
        Rulesets         = $rulesets
    }
}

# The logins without duplicates. pwsh -File passes a list as one string, so commas separate them too.
function Get-AgentLogin {
    param([string[]]$AgentLogin)

    $logins = [ordered]@{}
    foreach ($login in @($AgentLogin) -split ',') {
        $login = "$login".Trim()
        if (-not $login) { continue }
        if ($login -notmatch '\A[A-Za-z0-9][A-Za-z0-9-]{0,38}\z') { throw "Not a GitHub login: '$login'. Nothing was changed." }
        $logins[$login.ToLowerInvariant()] = $login
    }
    @($logins.Values)
}

function Get-SettingsContent {
    param([string[]]$AgentLogin)

    $list = @($AgentLogin | ForEach-Object { "    `"$_`"" }) -join ",`n"
    $value = if ($list) { "[`n$list`n  ]" } else { '[]' }
    "{`n  `"agentLogins`": $value`n}`n"
}

# Every file, what it is for, its content and the pattern of files that make it unnecessary.
function Get-SetupFile {
    param(
        [switch]$WithProtection,
        [string[]]$AgentLogin
    )

    [pscustomobject]@{
        Path = '.github/workflows/issue-status-labels.yml'; Content = Get-Asset 'issue-status-labels.yml'; Pattern = '^\.github/workflows/issue-status-labels\.ya?ml$'
        Purpose = 'mirrors the issue status in a label and moves an issue to In progress when its branch is pushed'
    }
    [pscustomobject]@{
        Path = '.github/ISSUE_TEMPLATE/01-agent-task.yml'; Content = Get-Asset '01-agent-task.yml'; Pattern = '^\.github/ISSUE_TEMPLATE/(?!config\.ya?ml$).+|^(\.github/|docs/)?issue_template\.\w+$'
        Purpose = 'issue form for a goal, a plan and a smoke test'
    }
    [pscustomobject]@{
        Path = '.github/pull_request_template.md'; Content = Get-Asset 'pull_request_template.md'; Pattern = '^(\.github/|docs/)?pull_request_template(\.\w+)?$'
        Purpose = 'pull request template with the smoke test and a checklist'
    }
    if ($WithProtection) {
        [pscustomobject]@{
            Path = '.github/workflows/human-approval.yaml'; Content = Get-Asset 'human-approval.yaml'; Pattern = '^\.github/workflows/human-approval\.ya?ml$'
            Purpose = 'reports whether a human approved the pull request, needed for the merge protection'
        }
        $logins = @(Get-AgentLogin $AgentLogin)
        $listed = if ($logins) { "lists the machine accounts whose approval never counts: $($logins -join ', ')" } else {
            'lists no machine account, so the approval of every user with write access counts. Add -AgentLogin when an agent uses one'
        }
        [pscustomobject]@{
            Path = $script:SettingsFile; Content = Get-SettingsContent $logins; Pattern = '^\.github/kite-workflow\.json$'
            Purpose = $listed
        }
    }
}

function Get-SetupPlan {
    param(
        [Parameter(Mandatory)]$State,
        [switch]$WithProtection,
        [string[]]$AgentLogin
    )

    $add = [Collections.Generic.List[object]]::new()
    $present = [Collections.Generic.List[object]]::new()
    foreach ($file in Get-SetupFile -WithProtection:$WithProtection -AgentLogin $AgentLogin) {
        $existing = @(@($State.Files) -match $file.Pattern)
        if ($existing.Count -gt 0) { $present.Add([pscustomobject]@{ File = $file; Existing = $existing }) } else { $add.Add($file) }
    }

    $wanted = @(Get-ChildItem -LiteralPath (Join-Path $script:Assets 'rulesets') -Filter *.json | Sort-Object Name | ForEach-Object { $_.BaseName })
    $missing = @($wanted | Where-Object { $_ -notin $State.Rulesets })
    $blocked = if ($null -eq $State.Rulesets) {
        'GitHub offers no rulesets for this repository. A private repository needs a paid plan.'
    } elseif ($missing.Count -eq 0) {
        $null
    } elseif (-not (@($State.Files) -match '^\.github/workflows/human-approval\.ya?ml$')) {
        'human-approval.yaml is not on the default branch yet. Without it, the protection would block every merge. Add it with -WithProtection and merge that pull request first.'
    } elseif ($script:SettingsFile -notin @($State.Files)) {
        "$script:SettingsFile is not on the default branch yet. The approval workflow needs it, otherwise the protection would block every merge. Add it with -WithProtection and merge that pull request first."
    } elseif (-not $State.AllowsSquash) {
        'The repository does not allow squash merging, the only merge method the protection accepts.'
    }

    [pscustomobject]@{
        Add               = $add.ToArray()
        Present           = $present.ToArray()
        NeedsFirstCommit  = $add.Count -gt 0 -and -not $State.Head
        FilesBlocked      = $add.Count -gt 0 -and $State.SetupBranch
        BranchDeletion    = -not $State.DeletesBranches
        Rulesets          = $missing
        ProtectionBlocked = $blocked
    }
}

# The code covers the repository, the part and the exact content, so any other change gives another code.
function Get-SetupCode {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Part,
        [Parameter(Mandatory)]$Plan
    )

    $content = @(
        $Repository.ToLowerInvariant()
        $Part
        switch ($Part) {
            'Files' {
                "first commit: $($Plan.NeedsFirstCommit)"
                foreach ($file in $Plan.Add) { $file.Path; $file.Content }
            }
            'Protection' { foreach ($name in $Plan.Rulesets) { Get-Asset "rulesets/$name.json" } }
        }
    )
    $hash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($content | ConvertTo-Json -Compress)))
    [Convert]::ToHexString($hash).Substring(0, 8)
}

# The parts that can be approved now.
function Get-AvailablePart {
    param([Parameter(Mandatory)]$Plan)

    if ($Plan.Add.Count -gt 0 -and -not $Plan.FilesBlocked) { 'Files' }
    if ($Plan.BranchDeletion) { 'BranchDeletion' }
    if ($Plan.Rulesets.Count -gt 0 -and -not $Plan.ProtectionBlocked) { 'Protection' }
}

function Format-SetupPlan {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)]$Plan,
        [string[]]$AgentLogin
    )

    "Repository: $Repository"
    if (-not $State.CanAdminister) { 'Warning: this login does not administer the repository, so not every part can be applied.' }
    if (-not $State.HasIssues) { 'Warning: issues are turned off in this repository. Turn them on in the settings first.' }

    ''
    "Files to add: $($Plan.Add.Count)"
    if ($Plan.NeedsFirstCommit) { '  README.md: committed to the default branch directly, because the repository has no commits yet' }
    foreach ($file in $Plan.Add) { "  $($file.Path): $($file.Purpose)" }
    foreach ($item in $Plan.Present) { "  Not added: $($item.File.Path), the repository has $($item.Existing -join ', ')" }
    if ($AgentLogin -and $script:SettingsFile -in @($State.Files)) {
        "  $script:SettingsFile is not changed. Check that it lists: $($AgentLogin -join ', ')"
    }
    if ($Plan.FilesBlocked) {
        "  The branch $script:SetupBranch already exists. Merge or close its pull request and delete the branch first."
    } elseif ($Plan.Add.Count -gt 0) {
        "  Added through one pull request from $script:SetupBranch. Approval code for Files: $(Get-SetupCode $Repository Files $Plan)"
    }

    ''
    if ($Plan.BranchDeletion) {
        "Automatic deletion of merged branches: off. Approval code for BranchDeletion: $(Get-SetupCode $Repository BranchDeletion $Plan)"
    } else {
        'Automatic deletion of merged branches: on'
    }

    ''
    if ($Plan.ProtectionBlocked) {
        "Merge protection: can't be added now. $($Plan.ProtectionBlocked)"
    } elseif ($Plan.Rulesets.Count -gt 0) {
        'Merge protection: incomplete or off. It applies to everyone: only branches named agent/** still accept a direct push.'
        "  Rulesets to add: $($Plan.Rulesets -join ', '). Approval code for Protection: $(Get-SetupCode $Repository Protection $Plan)"
    } else {
        'Merge protection: on'
    }

    ''
    if (@(Get-AvailablePart $Plan).Count -gt 0) { 'Nothing was changed.' } else { 'Nothing to set up now.' }
}

function Invoke-FileSetup {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)]$Plan
    )

    $head = $State.Head
    $base = $State.DefaultBranch
    if ($Plan.NeedsFirstCommit) {
        $name = ($Repository -split '/', 2)[1]
        $body = @{ message = 'docs: Add README'; content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("# $name`n")) } | ConvertTo-Json -Compress
        $head = (Invoke-RestRequest -Method PUT -Path "repos/$Repository/contents/README.md" -Json $body).commit.sha
        $base = (Invoke-Gh -Arguments 'api', "repos/$Repository", '--jq', '.default_branch') -join ''
        "Created: README.md on $base"
    }

    $null = Invoke-RestRequest -Method POST -Path "repos/$Repository/git/refs" -Json (@{ ref = "refs/heads/$script:SetupBranch"; sha = $head } | ConvertTo-Json -Compress)
    try {
        $additions = @($Plan.Add | ForEach-Object {
                @{ path = $_.Path; contents = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($_.Content)) }
            })
        $null = Invoke-GraphQl -Query 'mutation($input: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $input) { commit { oid } } }' -Variables @{
            input = @{
                branch          = @{ repositoryNameWithOwner = $Repository; branchName = $script:SetupBranch }
                message         = @{ headline = $script:Title }
                expectedHeadOid = $head
                fileChanges     = @{ additions = $additions }
            }
        }

        $description = @(
            '## Summary', ''
            'Adds the files that the issue workflow of the `kite-workflow` plugin needs:', ''
            $Plan.Add | ForEach-Object { "- ``$($_.Path)``: $($_.Purpose)" }
            if ($script:SettingsFile -in @($Plan.Add.Path)) {
                ''
                "The approval workflow reads ``$script:SettingsFile`` from the default branch. Until this pull request is merged, the status ``human-approval`` can be `failure` here."
            }
            '', '## After the merge', ''
            'Sync the issue labels, so the `status:` labels get their color and description.'
        ) -join "`n"
        $pull = Invoke-RestRequest -Method POST -Path "repos/$Repository/pulls" -Json (@{ title = $script:Title; head = $script:SetupBranch; base = $base; body = $description } | ConvertTo-Json -Compress)
    } catch {
        # The branch was created above, so it holds nothing of anyone else.
        $reason = $_.Exception.Message
        $left = 'The new branch was removed again.'
        try { $null = Invoke-RestRequest -Method DELETE -Path "repos/$Repository/git/refs/heads/$script:SetupBranch" } catch { $left = "The branch $script:SetupBranch is still there." }
        $hint = if ($reason -match 'workflow') { " The login may not add workflows. For the GitHub CLI, run 'gh auth refresh -s workflow'." }
        throw "The pull request was not opened: $reason $left$hint"
    }
    "Opened: $($pull.html_url)"
}

function Invoke-IssueWorkflowSetup {
    [CmdletBinding()]
    param(
        [string]$Repository,
        [switch]$WithProtection,
        [string[]]$AgentLogin,
        [string]$Part,
        [string]$ApprovalCode
    )

    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        throw 'The GitHub CLI (gh) was not found. Install it from https://cli.github.com.'
    }
    if ([bool]$Part -ne [bool]$ApprovalCode) { throw 'Pass -Part and -ApprovalCode together. Nothing was changed.' }
    if ($AgentLogin -and -not $WithProtection) { throw '-AgentLogin needs -WithProtection. Nothing was changed.' }
    $logins = @(Get-AgentLogin $AgentLogin)

    if (-not $Repository) {
        $Repository = Invoke-Gh -Arguments 'repo', 'view', '--json', 'nameWithOwner', '--jq', '.nameWithOwner'
    }
    if ($Repository -notmatch '^[\w.-]+/[\w.-]+$') { throw "Not a repository name such as owner/name: '$Repository'." }

    $state = Get-RepositoryState -Repository $Repository
    $plan = Get-SetupPlan -State $state -WithProtection:$WithProtection -AgentLogin $logins

    if (-not $Part) {
        Format-SetupPlan -Repository $Repository -State $state -Plan $plan -AgentLogin $logins
        return
    }

    if ($Part -notin @(Get-AvailablePart $plan)) { throw "There is nothing to apply for $Part now. Nothing was changed. Make a new preview." }
    if ($ApprovalCode -ne (Get-SetupCode $Repository $Part $plan)) {
        throw "Approval code $ApprovalCode does not match the current changes. Nothing was changed. Make a new preview and ask for approval again."
    }

    switch ($Part) {
        'Files' { Invoke-FileSetup -Repository $Repository -State $state -Plan $plan }
        'BranchDeletion' {
            $result = Invoke-RestRequest -Method PATCH -Path "repos/$Repository" -Json '{"delete_branch_on_merge":true}'
            if (-not $result.delete_branch_on_merge) { throw 'GitHub did not turn on the automatic deletion of merged branches.' }
            'Verified: merged branches are deleted automatically.'
        }
        'Protection' {
            foreach ($name in $plan.Rulesets) {
                $null = Invoke-RestRequest -Method POST -Path "repos/$Repository/rulesets" -Json (Get-Asset "rulesets/$name.json")
                "Created: ruleset $name"
            }
        }
    }
}

# Dot-sourcing only defines the functions.
if ($MyInvocation.InvocationName -ne '.') {
    Invoke-IssueWorkflowSetup -Repository $Repository -WithProtection:$WithProtection -AgentLogin $AgentLogin -Part $Part -ApprovalCode $ApprovalCode
}
