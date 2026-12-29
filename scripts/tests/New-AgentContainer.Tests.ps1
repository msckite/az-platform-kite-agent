#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:root = [IO.Path]::Combine($PSScriptRoot, '..', '..')
    . ([IO.Path]::Combine($root, 'plugins', 'kite-container', 'skills', 'setup-agent-container', 'scripts', 'New-AgentContainer.ps1'))

    function Get-TestFile {
        param([string]$Name, [hashtable]$Change = @{})

        $parameters = @{ Repository = 'Octo/Hello.World'; AgentLogin = 'octo-agent'; AgentId = 42 }
        foreach ($key in $Change.Keys) { $parameters[$key] = $Change[$key] }
        (Get-AgentContainerFile @parameters | Where-Object Path -EQ ".devcontainer/agent/$Name").Content
    }
}

Describe 'Get-AgentContainerFile' {
    It 'fills in every placeholder' {
        foreach ($file in Get-AgentContainerFile -Repository 'octo/hello' -AgentLogin 'octo-agent' -AgentId 42) {
            $file.Content | Should -Not -Match '__[A-Z_]+__' -Because $file.Path
        }
    }

    It 'uses the given machine account and no other' {
        $files = Get-AgentContainerFile -Repository 'octo/hello' -AgentLogin 'octo-agent' -AgentId 42

        $files.Content -join "`n" | Should -Not -Match 'msckite-agent'
        Get-TestFile 'post-create.sh' | Should -Match ([regex]::Escape("'42+octo-agent@users.noreply.github.com'"))
        Get-TestFile 'test-isolation.sh' | Should -Match ([regex]::Escape("= 'octo-agent' ]"))
        Get-TestFile 'Start-AgentContainer.ps1' | Should -Match 'token of octo-agent'
    }

    It 'keeps the token name within 40 characters' {
        $readme = Get-TestFile 'README.md' @{ Repository = "octo/$('a' * 60)" }

        $readme | Should -Match "new\?name=kite-a{35}&target_name=octo&"
    }

    It 'writes a devcontainer.json that is valid JSON, with volumes of this repository only' {
        $config = Get-TestFile 'devcontainer.json' | ConvertFrom-Json

        $config.workspaceFolder | Should -Be '/workspaces/Hello.World'
        @($config.workspaceMount) + $config.mounts | ForEach-Object { $_ | Should -Match '^source=kite-agent-octo\.hello\.world-' }
    }

    It 'gives repositories that differ only in where the dash is their own volumes' {
        $first = Get-TestFile 'devcontainer.json' @{ Repository = 'a-b/c' } | ConvertFrom-Json
        $second = Get-TestFile 'devcontainer.json' @{ Repository = 'a/b-c' } | ConvertFrom-Json

        $first.workspaceMount.Split(',')[0] | Should -Not -Be $second.workspaceMount.Split(',')[0]
    }

    It 'always installs the GitHub CLI' {
        $config = Get-TestFile 'devcontainer.json' @{ Features = @{} } | ConvertFrom-Json

        $config.features.PSObject.Properties.Name | Should -Be 'ghcr.io/devcontainers/features/github-cli:1'
    }

    It 'puts the restore commands and host-only paths in the scripts' {
        $change = @{ RestoreCommand = 'npm ci', 'dotnet restore'; HostOnlyPath = 'config', '.env' }

        Get-TestFile 'clone.sh' $change | Should -Match "(?m)^    npm ci`n    dotnet restore$"
        Get-TestFile 'test-isolation.sh' $change | Should -Match ([regex]::Escape("host_only_paths=('config' '.env')"))
    }

    It 'has LF line endings only' {
        Get-AgentContainerFile -Repository 'octo/hello' -AgentLogin 'octo-agent' -AgentId 42 | ForEach-Object { $_.Content | Should -Not -Match "`r" }
    }

    It 'rejects <Name>' -ForEach @(
        @{ Name = 'a login with a quote'; Change = @{ AgentLogin = "a'b" } }
        @{ Name = 'a login with a new line'; Change = @{ AgentLogin = "octo-agent`n" } }
        @{ Name = 'the login of an App'; Change = @{ AgentLogin = 'octo[bot]' } }
        @{ Name = 'no account ID'; Change = @{ AgentId = 0 } }
        @{ Name = 'a repository without owner'; Change = @{ Repository = 'hello' } }
        @{ Name = 'a repository with a quote'; Change = @{ Repository = "octo/a'b" } }
        @{ Name = 'the repository name ..'; Change = @{ Repository = 'octo/..' } }
        @{ Name = 'a path outside the repository'; Change = @{ HostOnlyPath = '../secrets' } }
        @{ Name = 'a path with a command'; Change = @{ HostOnlyPath = 'a; rm' } }
        @{ Name = 'an image with a new line'; Change = @{ BaseImage = "ubuntu`nRUN true" } }
    ) {
        { Get-TestFile 'Dockerfile' $Change } | Should -Throw
    }
}

Describe 'Add-AgentContainer' {
    BeforeEach {
        $script:target = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $target
        $script:files = @(Get-AgentContainerFile -Repository 'octo/hello' -AgentLogin 'octo-agent' -AgentId 42)
    }

    It 'writes the files and the LF rule' {
        $null = Add-AgentContainer -Path $target -File $files

        foreach ($file in $files) { Join-Path $target $file.Path | Should -Exist }
        Get-Content -LiteralPath (Join-Path $target '.gitattributes') | Should -Be '.devcontainer/agent/*.sh text eol=lf'
    }

    It 'keeps the rules that .gitattributes has' {
        Set-Content -LiteralPath (Join-Path $target '.gitattributes') -Value '*.png binary' -NoNewline

        $null = Add-AgentContainer -Path $target -File $files

        Get-Content -LiteralPath (Join-Path $target '.gitattributes') |
            Should -Be '*.png binary', '.devcontainer/agent/*.sh text eol=lf'
    }

    It 'writes nothing when one of the files exists' {
        $null = New-Item -ItemType File -Path (Join-Path $target '.devcontainer/agent/Dockerfile') -Force

        { Add-AgentContainer -Path $target -File $files } | Should -Throw '*Dockerfile*'

        Get-ChildItem -LiteralPath (Join-Path $target '.devcontainer/agent') | Should -HaveCount 1
        Join-Path $target '.gitattributes' | Should -Not -Exist
    }
}
