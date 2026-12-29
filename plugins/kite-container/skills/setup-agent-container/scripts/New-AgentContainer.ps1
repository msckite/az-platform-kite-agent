#Requires -Version 7.2
<#
.SYNOPSIS
Writes the agent container of one repository to .devcontainer/agent.

.DESCRIPTION
Without -Write it only shows the files. It never overwrites a file: when one of them exists, nothing is written.

.PARAMETER Repository
The repository on GitHub, as owner/name.

.PARAMETER AgentLogin
The GitHub login of your machine account, which the agent signs in with.

.PARAMETER AgentId
The public ID of that account, for the commit email: gh api users/<login> --jq .id

.PARAMETER Path
The root folder of the checkout.

.PARAMETER BaseImage
A dev container image with the user vscode.

.PARAMETER FeaturesFile
A JSON file with the dev container features to use instead of the default ones.

.PARAMETER RestoreCommand
Shell commands that restore the dependencies after the clone, one per item.

.PARAMETER HostOnlyPath
Ignored files and folders of a checkout that must not be in the container, such as config.

.PARAMETER Write
Writes the files.
#>
[CmdletBinding()]
param(
    [string]$Repository,
    [string]$AgentLogin,
    [long]$AgentId,
    [string]$Path = '.',
    [string]$BaseImage = 'mcr.microsoft.com/devcontainers/dotnet:8.0',
    [string]$FeaturesFile,
    [string[]]$RestoreCommand = @(),
    [string[]]$HostOnlyPath = @(),
    [switch]$Write
)

$ErrorActionPreference = 'Stop'
$folder = '.devcontainer/agent'
$attributeRule = "$folder/*.sh text eol=lf"

function Get-DefaultFeature {
    [ordered]@{
        'ghcr.io/devcontainers/features/powershell:2' = [ordered]@{
            modules = 'Az.Accounts,Az.Resources,Az.ManagedServiceIdentity,Pester,psake,Microsoft.PowerShell.PlatyPS,PSScriptAnalyzer==1.24.0'
        }
        'ghcr.io/devcontainers/features/github-cli:1' = @{}
        'ghcr.io/devcontainers/features/node:2'       = @{}
    }
}

function Get-AgentContainerFile {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$AgentLogin,
        [Parameter(Mandatory)][long]$AgentId,
        [string]$BaseImage = 'mcr.microsoft.com/devcontainers/dotnet:8.0',
        [System.Collections.IDictionary]$Features = (Get-DefaultFeature),
        [string[]]$RestoreCommand = @(),
        [string[]]$HostOnlyPath = @()
    )

    # These values end up in shell scripts, so only plain names and paths are accepted
    if ($Repository -notmatch '^[A-Za-z0-9-]+/(?!\.{1,2}$)[A-Za-z0-9._-]+$') { throw "Not an owner/name: $Repository" }
    if ($AgentLogin -notmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,38}\z') { throw "Not a GitHub user login: $AgentLogin" }
    if ($AgentId -le 0) { throw "Not a GitHub account ID: $AgentId" }
    if ($BaseImage -notmatch '^[A-Za-z0-9./:@_-]+$') { throw "Not an image name: $BaseImage" }
    foreach ($item in $HostOnlyPath) {
        if ($item -notmatch '^[A-Za-z0-9._/-]+$' -or $item.StartsWith('/') -or $item.Split('/') -contains '..') {
            throw "Not a path inside the repository: $item"
        }
    }

    # The container can't work without the GitHub CLI
    if (-not ($Features.Keys -like 'ghcr.io/devcontainers/features/github-cli:*')) {
        $Features['ghcr.io/devcontainers/features/github-cli:1'] = @{}
    }

    $owner, $name = $Repository.Split('/')
    $restore = if ($RestoreCommand) { ($RestoreCommand | ForEach-Object { "    $_" }) -join "`n" }
    else { '    # Nothing to restore' }
    $manifest = Join-Path $PSScriptRoot '../../../.claude-plugin/plugin.json'
    $values = [ordered]@{
        __VERSION__         = (Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json).version
        __REPOSITORY__      = $Repository
        __REPO__            = $name
        __AGENT_LOGIN__     = $AgentLogin
        __AGENT_ID__        = "$AgentId"
        __OWNER__           = $owner
        # GitHub allows 40 characters in a token name
        __TOKEN_NAME__      = "kite-$name".Substring(0, [Math]::Min(40, $name.Length + 5))
        # A dot can't be part of an owner name, so two repositories never get the same volumes
        __SLUG__            = "$owner.$name".ToLowerInvariant()
        __BASE_IMAGE__      = $BaseImage
        __FEATURES__        = ($Features | ConvertTo-Json -Depth 5) -replace "`r`n", "`n" -replace "`n", "`n  "
        __HOST_ONLY_PATHS__ = ($HostOnlyPath | ForEach-Object { "'$_'" }) -join ' '
        __RESTORE__         = $restore -replace "`r`n", "`n"
    }

    $assets = Join-Path $PSScriptRoot '..' 'assets'
    foreach ($asset in Get-ChildItem -LiteralPath $assets -File | Sort-Object Name) {
        $content = (Get-Content -LiteralPath $asset.FullName -Raw) -replace "`r`n", "`n"
        foreach ($key in $values.Keys) { $content = $content.Replace($key, $values[$key]) }
        [pscustomobject]@{ Path = "$folder/$($asset.Name)"; Content = $content }
    }
}

function Add-AgentContainer {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][object[]]$File
    )

    $root = (Resolve-Path -LiteralPath $Path).ProviderPath
    $existing = @($File | Where-Object { Test-Path -LiteralPath (Join-Path $root $_.Path) })
    if ($existing) { throw "Nothing was written, because these files exist: $($existing.Path -join ', ')" }

    $encoding = [Text.UTF8Encoding]::new($false)
    $null = New-Item -ItemType Directory -Path (Join-Path $root $folder) -Force
    foreach ($item in $File) {
        [IO.File]::WriteAllText((Join-Path $root $item.Path), $item.Content, $encoding)
        $item.Path
    }

    $attributes = Join-Path $root '.gitattributes'
    $content = if (Test-Path -LiteralPath $attributes) { [IO.File]::ReadAllText($attributes) } else { '' }
    if (($content -split "`r?`n") -notcontains $attributeRule) {
        $separator = if ($content -and -not $content.EndsWith("`n")) { "`n" } else { '' }
        [IO.File]::AppendAllText($attributes, "$separator$attributeRule`n", $encoding)
        '.gitattributes'
    }
}

# Dot-sourcing loads the functions only, for the tests
if ($MyInvocation.InvocationName -eq '.') { return }

if (-not $Repository) { throw 'Name the repository with -Repository <owner>/<name>.' }
if (-not $AgentLogin -or -not $AgentId) {
    throw 'Name your machine account with -AgentLogin <login> -AgentId <id>. The ID: gh api users/<login> --jq .id'
}

$parameters = @{
    Repository     = $Repository
    AgentLogin     = $AgentLogin
    AgentId        = $AgentId
    BaseImage      = $BaseImage
    RestoreCommand = $RestoreCommand
    HostOnlyPath   = $HostOnlyPath
}
if ($FeaturesFile) {
    $parameters.Features = Get-Content -LiteralPath $FeaturesFile -Raw | ConvertFrom-Json -AsHashtable
}
$files = @(Get-AgentContainerFile @parameters)

if ($Write) {
    Add-AgentContainer -Path $Path -File $files
}
else {
    foreach ($file in $files) { "===== $($file.Path)"; $file.Content }
    "===== .gitattributes (line added)"
    $attributeRule
}
