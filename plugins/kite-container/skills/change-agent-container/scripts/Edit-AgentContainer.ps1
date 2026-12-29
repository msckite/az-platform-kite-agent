#Requires -Version 7.2
<#
.SYNOPSIS
Changes choices of the agent container of one repository, in a folder outside the checkout.

.DESCRIPTION
Reads the choices from .devcontainer/agent and edits only the places that hold a changed choice, so local changes
and the version of the files stay as they are. It never changes the checkout. Review the files in OutputFolder and
copy the changed ones yourself.

Name only the choices that change. Each parameter takes the complete new value, not only the addition.

.PARAMETER Checkout
The root folder of the checkout.

.PARAMETER OutputFolder
An empty or new folder outside the checkout for the changed files. With -ResolvedLockFile, the folder of the
earlier run.

.PARAMETER BaseImage
A dev container image with the user vscode.

.PARAMETER FeaturesFile
A JSON file with all dev container features that the container gets.

.PARAMETER RestoreCommand
All shell commands that restore the dependencies after the clone, one per item. @() removes them all.

.PARAMETER HostOnlyPath
All ignored files and folders of a checkout that must not be in the container. @() removes them all.

.PARAMETER ResolvedLockFile
The output of 'devcontainer upgrade --dry-run' for the changed files. Writes devcontainer-lock.json to
OutputFolder, keeping the pins of the features that were already locked.
#>
[CmdletBinding()]
param(
    [string]$Checkout = '.',
    [string]$OutputFolder,
    [string]$BaseImage,
    [string]$FeaturesFile,
    [string[]]$RestoreCommand,
    [string[]]$HostOnlyPath,
    [string]$ResolvedLockFile
)

$ErrorActionPreference = 'Stop'

# Dot-sourcing sets the parameters of those scripts in this scope, so keep the values of this one
$given = @{} + $PSBoundParameters
. ([IO.Path]::Combine($PSScriptRoot, '..', '..', 'upgrade-agent-container', 'scripts', 'Update-AgentContainer.ps1'))

function Resolve-OutputFolder {
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$OutputFolder)

    $output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFolder)
    if ([IO.Path]::GetRelativePath($Root, $output) -notmatch '^\.\.([\\/]|$)') {
        throw "The output folder has to be outside the checkout: $output"
    }
    $output
}

function ConvertTo-SortedJson {
    param([AllowNull()][object]$Value)

    function Sort-Value($item) {
        if ($item -is [System.Collections.IDictionary]) {
            $sorted = [ordered]@{}
            foreach ($key in $item.Keys | Sort-Object) { $sorted[$key] = Sort-Value $item[$key] }
            return $sorted
        }
        $item
    }
    ConvertTo-Json -InputObject (Sort-Value $Value) -Depth 20 -Compress
}

# Replaces what the group of the only match holds. Everything around it stays as it is
function Set-Choice {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)][string]$Pattern,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value,
        [Parameter(Mandatory)][string]$Name
    )

    $found = [regex]::Matches($Content, $Pattern)
    if ($found.Count -ne 1) { throw "Can't change the $Name. Expected one match, found $($found.Count)." }
    $group = $found[0].Groups[1]
    $Content.Remove($group.Index, $group.Length).Insert($group.Index, $Value)
}

function Set-AgentFeature {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Features
    )

    $pattern = '(?m)^  "features": (\{\}|\{\n(?:(?!  \}).*\n)*?  \})'
    $block = Find-Choice $Content $pattern 'features'
    # A new block has no comments, so writing it would drop them
    if (($block -replace '"(?:\\.|[^"\\])*"', '""') -match '//|/\*') {
        throw "Can't change the features: the block in devcontainer.json has comments. Edit it by hand."
    }
    $json = ($Features | ConvertTo-Json -Depth 20) -replace "`r`n", "`n" -replace "`n", "`n  "
    Set-Choice $Content $pattern $json 'features'
}

function Get-ListChange {
    param([string]$Name, [string[]]$Old, [string[]]$New, [string]$RemovedNote)

    foreach ($item in $New | Where-Object { $Old -cnotcontains $_ }) { "Added ${Name}: $item" }
    foreach ($item in $Old | Where-Object { $New -cnotcontains $_ }) { "Removed ${Name}: $item$RemovedNote" }
}

function Edit-AgentContainer {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$OutputFolder,
        [string]$BaseImage,
        [System.Collections.IDictionary]$Features,
        [AllowEmptyCollection()][AllowEmptyString()][string[]]$RestoreCommand,
        [AllowEmptyCollection()][string[]]$HostOnlyPath
    )

    $root = (Resolve-Path -LiteralPath $Path).ProviderPath
    $output = Resolve-OutputFolder $root $OutputFolder
    if ((Test-Path -LiteralPath $output) -and (Get-ChildItem -LiteralPath $output -Force)) {
        throw "The output folder is not empty: $output"
    }

    $old = Get-AgentContainerChoice -Path $root
    $new = $old.PSObject.Copy()
    if ($PSBoundParameters.ContainsKey('BaseImage')) { $new.BaseImage = $BaseImage }
    if ($PSBoundParameters.ContainsKey('Features')) { $new.Features = $Features }
    if ($PSBoundParameters.ContainsKey('RestoreCommand')) {
        $new.RestoreCommand = @($RestoreCommand | Where-Object { $_ } | ForEach-Object { $_ -split "`r?`n" })
    }
    if ($PSBoundParameters.ContainsKey('HostOnlyPath')) { $new.HostOnlyPath = @($HostOnlyPath | Where-Object { $_ }) }

    if (-not ($new.Features.Keys -like 'ghcr.io/devcontainers/features/github-cli:*')) {
        throw 'The GitHub CLI feature has to stay: the container does not work without it.'
    }
    # The generator refuses values that are not safe to put in the files
    $null = Get-AgentContainerFile -Repository $new.Repository -AgentLogin $new.AgentLogin -AgentId $new.AgentId -BaseImage $new.BaseImage -Features ([ordered]@{} + $new.Features) -HostOnlyPath $new.HostOnlyPath

    $current = [ordered]@{}
    foreach ($name in 'devcontainer.json', 'Dockerfile', 'clone.sh', 'post-create.sh', 'test-isolation.sh') {
        $current[$name] = Read-AgentFile (Join-Path $root ".devcontainer/agent/$name")
    }
    $content = [ordered]@{} + $current
    $change = @{}

    $featuresChanged = (ConvertTo-SortedJson $old.Features) -cne (ConvertTo-SortedJson $new.Features)
    if ($featuresChanged) {
        $content['devcontainer.json'] = Set-AgentFeature $current['devcontainer.json'] $new.Features
        $change['devcontainer.json'] = @(
            Get-ListChange 'feature' @($old.Features.Keys) @($new.Features.Keys)
            foreach ($key in $new.Features.Keys | Where-Object { @($old.Features.Keys) -ccontains $_ }) {
                if ((ConvertTo-SortedJson $old.Features[$key]) -cne (ConvertTo-SortedJson $new.Features[$key])) {
                    "Changed the options of feature: $key"
                }
            }
        )
    }
    if ($new.BaseImage -cne $old.BaseImage) {
        $content['Dockerfile'] = Set-Choice $current['Dockerfile'] '(?m)^FROM[ \t]+(.+?)[ \t]*$' $new.BaseImage 'base image'
        $change['Dockerfile'] = @("Changed the base image: $($old.BaseImage) -> $($new.BaseImage)")
    }
    if (($new.RestoreCommand -join "`n") -cne ($old.RestoreCommand -join "`n")) {
        $block = if ($new.RestoreCommand) { ($new.RestoreCommand | ForEach-Object { "    $_" }) -join "`n" }
        else { '    # Nothing to restore' }
        $content['clone.sh'] = Set-Choice $current['clone.sh'] '(?ms)^if \[ ! -f "\$restored" \]; then\n(.*?)\n    touch "\$restored"$' $block 'restore commands'
        $change['clone.sh'] = @(Get-ListChange 'restore command' $old.RestoreCommand $new.RestoreCommand)
        if (-not $change['clone.sh']) { $change['clone.sh'] = @('Changed the order of the restore commands') }
    }
    if (($new.HostOnlyPath -join ' ') -cne ($old.HostOnlyPath -join ' ')) {
        $list = ($new.HostOnlyPath | ForEach-Object { "'$_'" }) -join ' '
        $content['test-isolation.sh'] = Set-Choice $current['test-isolation.sh'] '(?m)^host_only_paths=\((.*)\)[ \t]*$' $list 'host-only paths'
        $note = ' (the isolation test no longer checks that it is absent)'
        $change['test-isolation.sh'] = @(Get-ListChange 'host-only path' $old.HostOnlyPath $new.HostOnlyPath $note)
    }

    # All of them go to the output folder, so it can be read back and resolved by the dev container CLI
    $folder = Join-Path $output '.devcontainer/agent'
    $null = New-Item -ItemType Directory -Path $folder -Force
    $encoding = [Text.UTF8Encoding]::new($false)
    foreach ($name in $content.Keys) { [IO.File]::WriteAllText((Join-Path $folder $name), $content[$name], $encoding) }

    $read = Get-AgentContainerChoice -Path $output
    if (($read.RestoreCommand -join "`n") -cne ($new.RestoreCommand -join "`n") -or
        (ConvertTo-SortedJson $read.Features) -cne (ConvertTo-SortedJson $new.Features)) {
        throw "The changed files don't read back as intended. Do not use them: $output"
    }

    foreach ($name in $content.Keys | Where-Object { $content[$_] -cne $current[$_] }) {
        [pscustomobject]@{ Path = ".devcontainer/agent/$name"; Change = @($change[$name]) }
    }
}

# 'devcontainer upgrade' resolves every feature again. Only new features may get a new pin
function Update-AgentLockFile {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$OutputFolder,
        [Parameter(Mandatory)][string]$ResolvedLockFile
    )

    $root = (Resolve-Path -LiteralPath $Path).ProviderPath
    $folder = Join-Path (Resolve-OutputFolder $root $OutputFolder) '.devcontainer/agent'
    $wanted = @((Read-AgentFile (Join-Path $folder 'devcontainer.json') | ConvertFrom-Json -AsHashtable).features.Keys)
    $resolved = (Read-AgentFile $ResolvedLockFile | ConvertFrom-Json -AsHashtable).features
    if ($null -eq $resolved) { throw "No features in the resolved lock file: $ResolvedLockFile" }
    $missing = @($wanted | Where-Object { @($resolved.Keys) -cnotcontains $_ })
    if ($missing) { throw "The resolved lock file is not of these files. It lacks: $($missing -join ', ')" }

    $lock = '.devcontainer/agent/devcontainer-lock.json'
    $source = Join-Path $root $lock
    $text = if (Test-Path -LiteralPath $source) { Read-AgentFile $source }
    $current = if ($text) { ($text | ConvertFrom-Json -AsHashtable).features }

    $features = [ordered]@{}
    $change = foreach ($key in $resolved.Keys | Sort-Object) {
        if ($current -and @($current.Keys) -ccontains $key) { $features[$key] = $current[$key] }
        else { $features[$key] = $resolved[$key]; "Locked: $key at $($resolved[$key].version)" }
    }
    $change = @($change) + @(if ($current) {
            foreach ($key in $current.Keys | Where-Object { @($resolved.Keys) -cnotcontains $_ }) { "Unlocked: $key" }
        })

    $json = ([ordered]@{ features = $features } | ConvertTo-Json -Depth 20) -replace "`r`n", "`n"
    if (-not $text -or $text.EndsWith("`n")) { $json += "`n" }
    [IO.File]::WriteAllText((Join-Path $folder 'devcontainer-lock.json'), $json, [Text.UTF8Encoding]::new($false))
    [pscustomobject]@{ Path = $lock; Change = $change }
}

# Dot-sourcing loads the functions only, for the tests
if ($MyInvocation.InvocationName -eq '.') { return }

if (-not $given.OutputFolder) { throw 'Name a folder outside the checkout with -OutputFolder.' }
$path = if ($given.ContainsKey('Checkout')) { $given.Checkout } else { '.' }

if ($given.ResolvedLockFile) {
    Update-AgentLockFile -Path $path -OutputFolder $given.OutputFolder -ResolvedLockFile $given.ResolvedLockFile
    return
}

$parameters = @{ Path = $path; OutputFolder = $given.OutputFolder }
foreach ($name in 'BaseImage', 'RestoreCommand', 'HostOnlyPath') {
    if ($given.ContainsKey($name)) { $parameters[$name] = $given[$name] }
}
if ($given.FeaturesFile) {
    $parameters.Features = Get-Content -LiteralPath $given.FeaturesFile -Raw | ConvertFrom-Json -AsHashtable
}

$choice = Get-AgentContainerChoice -Path $path
$choice | Format-List Repository, AgentLogin, BaseImage, @{ n = 'Features'; e = { $_.Features | ConvertTo-Json -Depth 20 } },
    RestoreCommand, HostOnlyPath | Out-String | Write-Host
Edit-AgentContainer @parameters
