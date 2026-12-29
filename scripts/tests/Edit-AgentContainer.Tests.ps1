#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:plugin = [IO.Path]::Combine($PSScriptRoot, '..', '..', 'plugins', 'kite-container')
    . ([IO.Path]::Combine($plugin, 'skills', 'change-agent-container', 'scripts', 'Edit-AgentContainer.ps1'))

    $script:cli = 'ghcr.io/devcontainers/features/github-cli:1'
    $script:node = 'ghcr.io/devcontainers/features/node:2'

    function New-TestCheckout {
        $path = Join-Path $TestDrive ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $path
        $parameters = @{
            Repository     = 'octo/hello'
            AgentLogin     = 'octo-agent'
            AgentId        = 42
            Features       = [ordered]@{ $cli = @{} }
            RestoreCommand = 'npm ci'
            HostOnlyPath   = 'config', '.env'
        }
        $null = Add-AgentContainer -Path $path -File @(Get-AgentContainerFile @parameters)
        $path
    }

    function Invoke-TestChange {
        param([string]$Root, [hashtable]$Change)

        $script:output = Join-Path $TestDrive ([guid]::NewGuid())
        $result = @{}
        foreach ($item in Edit-AgentContainer -Path $Root -OutputFolder $output @Change) {
            $result[(Split-Path $item.Path -Leaf)] = $item.Change
        }
        $result
    }

    function Get-Output {
        param([string]$Name)

        [IO.File]::ReadAllText((Join-Path $output ".devcontainer/agent/$Name"))
    }

    function Set-TestLockFile {
        param([string]$Path, [System.Collections.IDictionary]$Features)

        $null = New-Item -ItemType Directory -Path (Split-Path $Path) -Force
        [IO.File]::WriteAllText($Path, (@{ features = $Features } | ConvertTo-Json -Depth 5))
    }
}

Describe 'Edit-AgentContainer' {
    It 'changes nothing without a change' {
        (Invoke-TestChange (New-TestCheckout) @{}).Count | Should -Be 0
    }

    It 'adds a feature in devcontainer.json only' {
        $path = New-TestCheckout

        $result = Invoke-TestChange $path @{ Features = [ordered]@{ $cli = @{}; $node = @{ version = '22' } } }

        @($result.Keys) | Should -Be 'devcontainer.json'
        $result['devcontainer.json'] | Should -Be "Added feature: $node"
        (Get-AgentContainerChoice -Path $output).Features[$node].version | Should -Be '22'
        Get-Output 'devcontainer.json' | Should -Match '// The code lives in a volume'
    }

    It 'gives the same file back when the feature is removed again' {
        $path = New-TestCheckout
        $null = Invoke-TestChange $path @{ Features = [ordered]@{ $cli = @{}; $node = @{} } }
        $first = $output

        $result = Invoke-TestChange $first @{ Features = [ordered]@{ $cli = @{} } }

        $result['devcontainer.json'] | Should -Be "Removed feature: $node"
        Get-Output 'devcontainer.json' |
            Should -BeExactly ([IO.File]::ReadAllText((Join-Path $path '.devcontainer/agent/devcontainer.json')))
    }

    It 'keeps the GitHub CLI' {
        { Invoke-TestChange (New-TestCheckout) @{ Features = @{ $node = @{} } } } | Should -Throw '*GitHub CLI*'
    }

    It 'does not drop comments in the features' {
        $path = New-TestCheckout
        $file = Join-Path $path '.devcontainer/agent/devcontainer.json'
        $content = [IO.File]::ReadAllText($file).Replace("`"$cli`": {}", "`"$cli`": {} // pinned")
        [IO.File]::WriteAllText($file, $content)

        { Invoke-TestChange $path @{ Features = [ordered]@{ $cli = @{}; $node = @{} } } } | Should -Throw '*comments*'
    }

    It 'changes the base image, restore commands and host-only paths, and keeps local changes' {
        $path = New-TestCheckout
        $test = Join-Path $path '.devcontainer/agent/test-isolation.sh'
        [IO.File]::AppendAllText($test, "check 'extra' true`n")

        $result = Invoke-TestChange $path @{
            BaseImage      = 'mcr.microsoft.com/devcontainers/base:ubuntu'
            RestoreCommand = 'npm ci', 'echo "$HOME $1"'
            HostOnlyPath   = @('config')
        }

        $choice = Get-AgentContainerChoice -Path $output
        $choice.BaseImage | Should -Be 'mcr.microsoft.com/devcontainers/base:ubuntu'
        $choice.RestoreCommand | Should -Be 'npm ci', 'echo "$HOME $1"'
        $choice.HostOnlyPath | Should -Be 'config'
        $result['clone.sh'] | Should -Be 'Added restore command: echo "$HOME $1"'
        $result['test-isolation.sh'] | Should -BeLike 'Removed host-only path: .env (*no longer checks*'
        Get-Output 'test-isolation.sh' | Should -Match "check 'extra' true"
    }

    It 'removes all restore commands and host-only paths' {
        $null = Invoke-TestChange (New-TestCheckout) @{ RestoreCommand = @(); HostOnlyPath = @() }

        $choice = Get-AgentContainerChoice -Path $output
        $choice.RestoreCommand | Should -BeNullOrEmpty
        $choice.HostOnlyPath | Should -BeNullOrEmpty
        Get-Output 'clone.sh' | Should -Match '# Nothing to restore'
    }

    It 'refuses a value that is not safe in the files' {
        $path = New-TestCheckout

        { Invoke-TestChange $path @{ HostOnlyPath = "a'; true '" } } | Should -Throw '*Not a path*'
        { Invoke-TestChange $path @{ BaseImage = "ubuntu`nRUN true" } } | Should -Throw '*Not an image*'
    }

    It 'leaves the checkout as it is and refuses an output folder in it' {
        $path = New-TestCheckout
        $before = Get-ChildItem -LiteralPath $path -Recurse -File -Force | Get-FileHash

        $null = Invoke-TestChange $path @{ HostOnlyPath = @() }

        (Get-ChildItem -LiteralPath $path -Recurse -File -Force | Get-FileHash).Hash | Should -Be $before.Hash
        { Edit-AgentContainer -Path $path -OutputFolder (Join-Path $path 'out') } | Should -Throw '*outside*'
    }

    It 'runs as a script with only the named parameters' {
        $path = New-TestCheckout
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        $script = [IO.Path]::Combine($plugin, 'skills', 'change-agent-container', 'scripts', 'Edit-AgentContainer.ps1')

        $result = @(& $script -Checkout $path -OutputFolder $folder -HostOnlyPath @() 6> $null)

        $result.Path | Should -Be '.devcontainer/agent/test-isolation.sh'
    }
}

Describe 'Update-AgentLockFile' {
    BeforeEach {
        $script:repo = New-TestCheckout
        Set-TestLockFile (Join-Path $repo '.devcontainer/agent/devcontainer-lock.json') @{
            $cli = @{ version = '1.0.0' }
        }
        $script:resolved = Join-Path $TestDrive "$([guid]::NewGuid()).json"
        $null = Invoke-TestChange $repo @{ Features = [ordered]@{ $cli = @{}; $node = @{} } }
    }

    It 'keeps the pin of a locked feature and takes the new one' {
        Set-TestLockFile $resolved @{ $cli = @{ version = '1.9.9' }; $node = @{ version = '2.0.0' } }

        $result = Update-AgentLockFile -Path $repo -OutputFolder $output -ResolvedLockFile $resolved

        $lock = (Get-Output 'devcontainer-lock.json' | ConvertFrom-Json -AsHashtable).features
        $lock[$cli].version | Should -Be '1.0.0'
        $lock[$node].version | Should -Be '2.0.0'
        $result.Change | Should -Be "Locked: $node at 2.0.0"
    }

    It 'drops a feature that is no longer used' {
        $old = @{ $cli = @{ version = '1.0.0' }; 'ghcr.io/x/y:1' = @{ version = '1.0.0' } }
        Set-TestLockFile (Join-Path $repo '.devcontainer/agent/devcontainer-lock.json') $old
        Set-TestLockFile $resolved @{ $cli = @{ version = '1.0.0' }; $node = @{ version = '2.0.0' } }

        $result = Update-AgentLockFile -Path $repo -OutputFolder $output -ResolvedLockFile $resolved

        $result.Change | Should -Contain 'Unlocked: ghcr.io/x/y:1'
        Get-Output 'devcontainer-lock.json' | Should -Not -Match 'ghcr.io/x/y'
    }

    It 'refuses a resolved file that lacks a feature' {
        Set-TestLockFile $resolved @{ $cli = @{ version = '1.0.0' } }

        { Update-AgentLockFile -Path $repo -OutputFolder $output -ResolvedLockFile $resolved } | Should -Throw '*lacks*'
    }
}
