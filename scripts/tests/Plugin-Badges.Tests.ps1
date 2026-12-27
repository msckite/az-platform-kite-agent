#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeDiscovery {
    $folder = [IO.Path]::Combine($PSScriptRoot, '..', '..', 'plugins')
    $script:plugins = Get-ChildItem -LiteralPath $folder -Directory | ForEach-Object { @{ Name = $_.Name } }
}

BeforeAll {
    $script:root = [IO.Path]::Combine($PSScriptRoot, '..', '..')

    # The badge reads the version from plugin.json on main, so nobody has to raise it by hand
    function Get-VersionBadge {
        param([string]$Name)

        $manifest = "https://raw.githubusercontent.com/msckite/az-platform-kite-agent/main/plugins/$Name/.claude-plugin/plugin.json"
        "![$Name version](https://img.shields.io/badge/dynamic/json?url=$([uri]::EscapeDataString($manifest))&query=%24.version&label=version&prefix=v)"
    }
}

Describe 'Version badge of <Name>' -ForEach $plugins {
    It 'is in the plugin README' {
        $readme = Get-Content -LiteralPath ([IO.Path]::Combine($root, 'plugins', $Name, 'README.md')) -Raw

        $readme | Should -Match ([regex]::Escape((Get-VersionBadge $Name)))
    }

    It 'is in the second column of the plugins table' {
        $row = @(Get-Content -LiteralPath (Join-Path $root 'README.md') | Where-Object { $_.StartsWith("| [``$Name``]") })

        $row.Count | Should -Be 1
        $row[0].Split('|')[2] | Should -Match ([regex]::Escape((Get-VersionBadge $Name)))
    }
}
