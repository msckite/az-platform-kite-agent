#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:skill = [IO.Path]::Combine($PSScriptRoot, '..', '..', 'plugins', 'kite-workflow', 'skills', 'sync-labels')
    . ([IO.Path]::Combine($skill, 'scripts', 'Sync-Labels.ps1'))

    function Get-TestLabel {
        param([string]$Name, [string]$Color = 'ffffff', [string]$Description = '', [switch]$IsDefault, [int]$Usage = 0)

        [pscustomobject]@{ Name = $Name; Color = $Color; Description = $Description; IsDefault = [bool]$IsDefault; Usage = $Usage }
    }
}

Describe 'Default label set' {
    BeforeAll {
        $file = [IO.Path]::Combine($skill, 'assets', 'github-labels.jsonc')
        $script:labels = ConvertFrom-LabelFile -Content (Get-Content -LiteralPath $file -Raw)
    }

    It 'is valid' {
        { Assert-LabelSet -Label $labels } | Should -Not -Throw
    }

    It 'has a label for every issue status' {
        $status = 'backlog', 'todo', 'in progress', 'in review', 'done', 'not planned', 'duplicate' | ForEach-Object { "status: $_" }
        $status | Where-Object { $_ -cnotin $labels.Name } | Should -BeNullOrEmpty
    }

    It 'fits the limits of GitHub' {
        $labels | Where-Object { $_.Name.Length -gt 50 -or $_.Description.Length -gt 100 } | Should -BeNullOrEmpty
    }
}

Describe 'ConvertTo-LabelRecord' {
    It 'normalizes the color and a missing description' {
        $record = ConvertTo-LabelRecord ([pscustomobject]@{ name = 'bug'; color = '#D73A4A' })
        $record.Color | Should -Be 'd73a4a'
        $record.Description | Should -Be ''
    }
}

Describe 'Assert-LabelSet' {
    It 'stops on names that differ only in case' {
        { Assert-LabelSet -Label (Get-TestLabel 'bug'), (Get-TestLabel 'Bug') } | Should -Throw '*Duplicate label name*'
    }

    It 'stops on a label without a name' {
        { Assert-LabelSet -Label (Get-TestLabel '') } | Should -Throw '*without a name*'
    }

    It 'stops on an invalid color' {
        { Assert-LabelSet -Label (Get-TestLabel 'bug' 'red') } | Should -Throw '*hex color*'
    }

    It 'stops on a file without labels' {
        { Assert-LabelSet -Label @() } | Should -Throw '*no labels*'
    }
}

Describe 'Get-LabelKey' {
    It 'gives <Name> the key <Key>' -ForEach @(
        @{ Name = 'bug :beetle:'; Key = 'bug' }
        @{ Name = 'Bug'; Key = 'bug' }
        @{ Name = "bug $([char]::ConvertFromUtf32(0x1F41E))"; Key = 'bug' }
        @{ Name = 'approved :+1:'; Key = 'approved' }
        @{ Name = 'status: todo'; Key = 'status: todo' }
        @{ Name = 'a:b:c'; Key = 'a:b:c' }
        @{ Name = ':rocket:'; Key = ':rocket:' }
    ) {
        Get-LabelKey $Name | Should -Be $Key
    }
}

Describe 'Get-LabelPlan' {
    It 'finds nothing to do when the labels match' {
        $label = Get-TestLabel 'bug' 'd73a4a' 'Something is wrong'
        $plan = Get-LabelPlan -Desired $label -Remote $label
        Test-LabelPlanEmpty -Plan $plan | Should -BeTrue
        $plan.Unchanged | Should -Be 1
    }

    It 'handles a repository without labels' {
        (Get-LabelPlan -Desired (Get-TestLabel 'bug') -Remote @()).Create.Name | Should -Be 'bug'
    }

    It 'creates, updates and keeps by name' {
        $desired = (Get-TestLabel 'new'), (Get-TestLabel 'changed' 'ff0000')
        $remote = (Get-TestLabel 'changed' '00ff00'), (Get-TestLabel 'team')
        $plan = Get-LabelPlan -Desired $desired -Remote $remote
        $plan.Create.Name | Should -Be 'new'
        $plan.Update.To.Name | Should -Be 'changed'
        $plan.Kept.Name | Should -Be 'team'
        $plan.Delete.Count | Should -Be 0
    }

    It 'renames <From> to <To>' -ForEach @(
        @{ From = 'bug'; To = 'bug :beetle:' }
        @{ From = 'Bug'; To = 'bug' }
        @{ From = 'on hold :clock:'; To = 'on hold :lock:' }
    ) {
        $plan = Get-LabelPlan -Desired (Get-TestLabel $To) -Remote (Get-TestLabel $From)
        $plan.Rename[0].From.Name | Should -BeExactly $From
        $plan.Rename[0].To.Name | Should -BeExactly $To
        $plan.Create.Count + $plan.Kept.Count | Should -Be 0
    }

    It 'does not guess that another word means the same' {
        $plan = Get-LabelPlan -Desired (Get-TestLabel 'enhancement') -Remote (Get-TestLabel 'feature')
        $plan.Rename.Count | Should -Be 0
        $plan.Kept.Name | Should -Be 'feature'
    }

    It 'keeps both and reports it when the new name already exists' {
        $plan = Get-LabelPlan -Desired (Get-TestLabel 'bug :beetle:') -Remote (Get-TestLabel 'bug :beetle:'), (Get-TestLabel 'bug')
        Test-LabelPlanEmpty -Plan $plan | Should -BeTrue
        $plan.Conflict[0].Lookalikes | Should -Be 'bug'
        $plan.Kept.Name | Should -Be 'bug'
    }

    It 'does not choose between two look-alikes' {
        $plan = Get-LabelPlan -Desired (Get-TestLabel 'bug :beetle:') -Remote (Get-TestLabel 'bug'), (Get-TestLabel 'bug :bug:')
        $plan.Rename.Count | Should -Be 0
        $plan.Create.Name | Should -Be 'bug :beetle:'
        $plan.Kept.Count | Should -Be 2
    }

    It 'does not rename one label to two names' {
        $plan = Get-LabelPlan -Desired (Get-TestLabel 'ok :+1:'), (Get-TestLabel 'ok :heart:') -Remote (Get-TestLabel 'ok')
        $plan.Rename.Count | Should -Be 0
        $plan.Create.Count | Should -Be 2
    }

    It 'skips the status labels only when asked' {
        $desired = (Get-TestLabel 'status: todo'), (Get-TestLabel 'bug')
        (Get-LabelPlan -Desired $desired -Remote @()).Create.Count | Should -Be 2
        $plan = Get-LabelPlan -Desired $desired -Remote @() -SkipStatus
        $plan.Create.Name | Should -Be 'bug'
        $plan.Skipped.Name | Should -Be 'status: todo'
    }

    It 'offers only unused GitHub defaults for deletion' {
        $remote = @(
            Get-TestLabel 'invalid' -IsDefault
            Get-TestLabel 'wontfix' -IsDefault -Usage 2
            Get-TestLabel 'team'
            Get-TestLabel 'autorelease: pending'
        )
        $plan = Get-LabelPlan -Desired (Get-TestLabel 'bug') -Remote $remote
        $plan.Offered.Name | Should -Be 'invalid'
        $plan.Kept.Count | Should -Be 4
    }

    It 'deletes a named label and does not rename it' {
        $plan = Get-LabelPlan -Desired (Get-TestLabel 'bug :beetle:') -Remote (Get-TestLabel 'bug') -Delete 'bug'
        $plan.Delete.Name | Should -Be 'bug'
        $plan.Rename.Count | Should -Be 0
    }

    It 'refuses to delete <Name>' -ForEach @(
        @{ Name = 'missing'; Message = '*no such label*' }
        @{ Name = 'bug'; Message = '*in the label file*' }
        @{ Name = 'autorelease: pending'; Message = '*release tool*' }
    ) {
        $remote = (Get-TestLabel 'bug'), (Get-TestLabel 'autorelease: pending')
        { Get-LabelPlan -Desired (Get-TestLabel 'bug') -Remote $remote -Delete $Name } | Should -Throw $Message
    }
}

Describe 'Get-ApprovalCode' {
    BeforeAll {
        function Get-TestCode {
            param(
                [string]$Repository = 'o/r',
                [object[]]$Desired = (Get-TestLabel 'new'),
                [object[]]$Remote = (Get-TestLabel 'team' -Usage 1),
                [string[]]$Delete = @()
            )

            Get-ApprovalCode -Repository $Repository -Plan (Get-LabelPlan -Desired $Desired -Remote $Remote -Delete $Delete)
        }
    }

    It 'is the same for the same changes, in any order' {
        $a = Get-TestLabel 'a'
        $b = Get-TestLabel 'b'
        Get-TestCode -Desired $a, $b | Should -Be (Get-TestCode -Desired $b, $a)
    }

    It 'differs for another repository, color, delete or usage' {
        $codes = @(
            Get-TestCode
            Get-TestCode -Repository 'o/other'
            Get-TestCode -Desired (Get-TestLabel 'new' '000000')
            Get-TestCode -Delete 'team'
            Get-TestCode -Remote (Get-TestLabel 'team' -Usage 2) -Delete 'team'
        )
        @($codes | Select-Object -Unique).Count | Should -Be 5
    }
}

Describe 'Invoke-LabelSync' {
    BeforeAll {
        function Get-PreviewCode {
            param([string[]]$Delete = @())

            (Invoke-LabelSync -Repository 'o/r' -Delete $Delete | Select-Object -Last 1) -replace '.*: '
        }
    }

    BeforeEach {
        $script:remote = [Collections.Generic.List[object]]::new()
        $remote.Add((Get-TestLabel 'bug' 'd73a4a' 'Broken' -IsDefault -Usage 3))
        $remote.Add((Get-TestLabel 'invalid' -IsDefault))

        Mock Get-RepositoryLabel { $remote.ToArray() }
        Mock Start-Sleep { }
        Mock Get-RepositoryFile {
            if ($Path -like '*.jsonc') {
                '{ "labels": [ { "name": "bug :beetle:", "color": "#d73a4a", "description": "Fix it" }, { "name": "status: todo", "color": "#ffffff" } ] }'
            }
        }
        Mock Invoke-LabelRequest {
            $old = $remote | Where-Object { $_.Name -eq $Name }
            if ($old) { $null = $remote.Remove($old) }
            if ($Method -eq 'PATCH') { $remote.Add((Get-TestLabel ($Body.new_name ?? $Name) $Body.color $Body.description)) }
            if ($Method -eq 'POST') { $remote.Add((Get-TestLabel $Body.name $Body.color $Body.description)) }
        }
    }

    It 'changes nothing without a code' {
        $text = Invoke-LabelSync -Repository 'o/r'
        $text | Should -Contain "  bug -> bug :beetle: (description 'Broken' -> 'Fix it')"
        $text -join "`n" | Should -BeLike '*Skipped: 1 status labels*Can be deleted*invalid*Approval code*'
        Should -Invoke Invoke-LabelRequest -Times 0 -Exactly
    }

    It 'changes nothing with a wrong code' {
        { Invoke-LabelSync -Repository 'o/r' -ApprovalCode '00000000' } | Should -Throw '*does not match*'
        Should -Invoke Invoke-LabelRequest -Times 0 -Exactly
    }

    It 'changes nothing when the labels changed after the preview' {
        $code = Get-PreviewCode
        $remote[0].Color = '000000'
        { Invoke-LabelSync -Repository 'o/r' -ApprovalCode $code } | Should -Throw '*does not match*'
        Should -Invoke Invoke-LabelRequest -Times 0 -Exactly
    }

    It 'makes the approved changes and nothing else' {
        $result = Invoke-LabelSync -Repository 'o/r' -ApprovalCode (Get-PreviewCode)
        $result | Should -Contain 'Renamed: bug -> bug :beetle:'
        $result | Select-Object -Last 1 | Should -BeLike 'Verified*'
        Should -Invoke Invoke-LabelRequest -Times 1 -Exactly
        $remote.Name | Should -Contain 'invalid'
    }

    It 'deletes only with the code of a preview that names the label' {
        { Invoke-LabelSync -Repository 'o/r' -Delete 'invalid' -ApprovalCode (Get-PreviewCode) } | Should -Throw '*does not match*'
        $null = Invoke-LabelSync -Repository 'o/r' -Delete 'invalid' -ApprovalCode (Get-PreviewCode -Delete 'invalid')
        $remote.Name | Should -Be 'bug :beetle:'
    }

    It 'splits the names to delete' {
        $remote.Add((Get-TestLabel 'old one'))
        Invoke-LabelSync -Repository 'o/r' -Delete 'invalid|old one' | Should -Contain 'Delete: 2'
    }

    It 'says so when it stops halfway' {
        $code = Get-PreviewCode
        Mock Invoke-LabelRequest { throw 'HTTP 403.' }
        { Invoke-LabelSync -Repository 'o/r' -ApprovalCode $code } | Should -Throw '*Stopped halfway*'
    }

    It 'refuses an invalid repository name' {
        { Invoke-LabelSync -Repository 'r' } | Should -Throw '*Not a repository name*'
    }
}
