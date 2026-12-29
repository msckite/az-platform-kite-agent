#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:root = [IO.Path]::Combine($PSScriptRoot, '..', '..')
    . ([IO.Path]::Combine($root, 'plugins', 'kite-workflow', 'skills', 'setup-issue-workflow', 'scripts', 'Initialize-IssueWorkflow.ps1'))

    function Get-TestState {
        param([string[]]$Files = @('README.md'), [hashtable]$Change = @{})

        $state = @{
            DefaultBranch = 'main'; Head = 'abc'; Files = $Files; SetupBranch = $false; HasIssues = $true
            DeletesBranches = $false; AllowsSquash = $true; CanAdminister = $true; Rulesets = @()
        }
        foreach ($key in $Change.Keys) { $state[$key] = $Change[$key] }
        [pscustomobject]$state
    }
}

Describe 'Assets' {
    It '<Asset> is the same as the file this repository uses' -ForEach @(
        @{ Asset = 'issue-status-labels.yml'; Path = '.github/workflows/issue-status-labels.yml' }
        @{ Asset = 'human-approval.yaml'; Path = '.github/workflows/human-approval.yaml' }
        @{ Asset = '01-agent-task.yml'; Path = '.github/ISSUE_TEMPLATE/01-agent-task.yml' }
        @{ Asset = 'pull_request_template.md'; Path = '.github/pull_request_template.md' }
    ) {
        $used = (Get-Content -LiteralPath (Join-Path $root $Path) -Raw) -replace "`r`n", "`n"
        (Get-Asset $Asset) -ceq $used | Should -BeTrue
    }

    It 'has the rulesets, named after their file' {
        foreach ($name in 'protect-default-branch', 'protect-non-agent-branches') {
            (Get-Asset "rulesets/$name.json" | ConvertFrom-Json).name | Should -Be $name
        }
    }
}

Describe 'Get-SetupPlan' {
    It 'adds three files to a repository with only a README' {
        (Get-SetupPlan -State (Get-TestState)).Add.Count | Should -Be 3
    }

    It 'adds the approval workflow only when asked' {
        (Get-SetupPlan -State (Get-TestState) -WithProtection).Add.Path | Should -Contain '.github/workflows/human-approval.yaml'
    }

    It 'adds the settings file with the machine accounts, only with the approval workflow' {
        (Get-SetupPlan -State (Get-TestState)).Add.Path | Should -Not -Contain '.github/kite-workflow.json'
        $plan = Get-SetupPlan -State (Get-TestState) -WithProtection -AgentLogin 'octo-agent, Other,OCTO-AGENT'
        $content = ($plan.Add | Where-Object Path -EQ '.github/kite-workflow.json').Content
        ($content | ConvertFrom-Json).agentLogins | Should -Be 'OCTO-AGENT', 'Other'
        Test-Json -Json $content -SchemaFile ([IO.Path]::Combine($root, 'schemas', 'kite-workflow.schema.json')) | Should -BeTrue
    }

    It 'writes an empty list without a machine account' {
        $plan = Get-SetupPlan -State (Get-TestState) -WithProtection
        ($plan.Add | Where-Object Path -EQ '.github/kite-workflow.json').Content | Should -BeExactly "{`n  `"agentLogins`": []`n}`n"
    }

    It 'never changes an existing settings file' {
        $plan = Get-SetupPlan -State (Get-TestState -Files '.github/kite-workflow.json') -WithProtection -AgentLogin 'octo-agent'
        $plan.Add.Path | Should -Not -Contain '.github/kite-workflow.json'
    }

    It 'refuses <Login> as a login' -ForEach @(
        @{ Login = '@octo' }, @{ Login = 'octo agent' }, @{ Login = 'octo"]' }, @{ Login = 'app[bot]' }, @{ Login = '-octo' }
    ) {
        { Get-SetupPlan -State (Get-TestState) -WithProtection -AgentLogin $Login } | Should -Throw '*Not a GitHub login*'
    }

    It 'adds nothing next to <Existing>' -ForEach @(
        @{ Existing = '.github/workflows/issue-status-labels.yaml'; Path = '.github/workflows/issue-status-labels.yml' }
        @{ Existing = '.github/ISSUE_TEMPLATE/bug.md'; Path = '.github/ISSUE_TEMPLATE/01-agent-task.yml' }
        @{ Existing = 'ISSUE_TEMPLATE.md'; Path = '.github/ISSUE_TEMPLATE/01-agent-task.yml' }
        @{ Existing = 'docs/PULL_REQUEST_TEMPLATE.md'; Path = '.github/pull_request_template.md' }
        @{ Existing = '.github/PULL_REQUEST_TEMPLATE'; Path = '.github/pull_request_template.md' }
    ) {
        $plan = Get-SetupPlan -State (Get-TestState -Files $Existing)
        $plan.Add.Path | Should -Not -Contain $Path
        $plan.Add.Count | Should -Be 2
    }

    It 'still adds the form when there is only a config.yml' {
        (Get-SetupPlan -State (Get-TestState -Files '.github/ISSUE_TEMPLATE/config.yml')).Add.Count | Should -Be 3
    }

    It 'handles a repository without commits' {
        $plan = Get-SetupPlan -State (Get-TestState -Files @() -Change @{ Head = $null; DefaultBranch = $null })
        $plan.NeedsFirstCommit | Should -BeTrue
        $plan.Add.Count | Should -Be 3
    }

    It 'does not offer the files when the setup branch exists' {
        Get-AvailablePart (Get-SetupPlan -State (Get-TestState -Change @{ SetupBranch = $true })) | Should -Be 'BranchDeletion'
    }

    It 'does not offer protection when <Case>' -ForEach @(
        @{ Case = 'the approval workflow is missing'; Files = @('README.md'); Change = @{} }
        @{ Case = 'squash merging is off'; Files = @('.github/workflows/human-approval.yaml', '.github/kite-workflow.json'); Change = @{ AllowsSquash = $false } }
        @{ Case = 'the settings file is missing'; Files = @('.github/workflows/human-approval.yaml'); Change = @{} }
        @{ Case = 'the plan has no rulesets'; Files = @('.github/workflows/human-approval.yaml', '.github/kite-workflow.json'); Change = @{ Rulesets = $null } }
    ) {
        $plan = Get-SetupPlan -State (Get-TestState -Files $Files -Change $Change) -WithProtection
        $plan.ProtectionBlocked | Should -Not -BeNullOrEmpty
        Get-AvailablePart $plan | Should -Not -Contain 'Protection'
    }

    It 'offers only the missing ruleset' {
        $plan = Get-SetupPlan -State (Get-TestState -Files '.github/workflows/human-approval.yaml', '.github/kite-workflow.json' -Change @{ Rulesets = @('protect-default-branch') })
        $plan.Rulesets | Should -Be 'protect-non-agent-branches'
        Get-AvailablePart $plan | Should -Contain 'Protection'
    }
}

Describe 'Invoke-IssueWorkflowSetup' {
    BeforeAll {
        function Get-PreviewCode {
            param([string]$Part, [switch]$WithProtection)

            $line = Invoke-IssueWorkflowSetup -Repository 'o/r' -WithProtection:$WithProtection | Where-Object { $_ -like "*Approval code for ${Part}: *" }
            $line -replace '.*: '
        }
    }

    BeforeEach {
        $script:state = Get-TestState
        $script:calls = [Collections.Generic.List[string]]::new()
        $script:commit = $null
        Mock Get-RepositoryState { $state }
        Mock Invoke-Gh { 'main' }
        Mock Invoke-GraphQl { $calls.Add('COMMIT'); $script:commit = $Variables.input }
        Mock Invoke-RestRequest {
            $calls.Add("$Method $Path")
            if ($Path -like '*/contents/*') { [pscustomobject]@{ commit = [pscustomobject]@{ sha = 'first' } } }
            if ($Path -like '*/pulls') { [pscustomobject]@{ html_url = 'https://example.com/1' } }
            if ($Method -eq 'PATCH') { [pscustomobject]@{ delete_branch_on_merge = $true } }
        }
    }

    It 'changes nothing without a code' {
        $text = Invoke-IssueWorkflowSetup -Repository 'o/r'
        $text | Should -Contain 'Files to add: 3'
        $text | Select-Object -Last 1 | Should -Be 'Nothing was changed.'
        $calls.Count | Should -Be 0
    }

    It 'changes nothing with <Case>' -ForEach @(
        @{ Case = 'a wrong code'; Parameters = @{ Part = 'Files'; ApprovalCode = '00000000' } }
        @{ Case = 'a part without a code'; Parameters = @{ Part = 'Files' } }
        @{ Case = 'a code without a part'; Parameters = @{ ApprovalCode = '00000000' } }
        @{ Case = 'a part that is not offered'; Parameters = @{ Part = 'Protection'; ApprovalCode = '00000000' } }
    ) {
        { Invoke-IssueWorkflowSetup -Repository 'o/r' @Parameters } | Should -Throw '*Nothing was changed*'
        $calls.Count | Should -Be 0
    }

    It 'refuses the code of another part or of another set of files' {
        { Invoke-IssueWorkflowSetup -Repository 'o/r' -Part Files -ApprovalCode (Get-PreviewCode BranchDeletion) } | Should -Throw '*does not match*'
        { Invoke-IssueWorkflowSetup -Repository 'o/r' -WithProtection -Part Files -ApprovalCode (Get-PreviewCode Files) } | Should -Throw '*does not match*'
        $calls.Count | Should -Be 0
    }

    It 'refuses the code when a file appeared after the preview' {
        $code = Get-PreviewCode Files
        $state.Files = '.github/pull_request_template.md'
        { Invoke-IssueWorkflowSetup -Repository 'o/r' -Part Files -ApprovalCode $code } | Should -Throw '*does not match*'
    }

    It 'opens one pull request with the exact files' {
        Invoke-IssueWorkflowSetup -Repository 'o/r' -Part Files -ApprovalCode (Get-PreviewCode Files) | Should -Be 'Opened: https://example.com/1'
        $calls | Should -Be 'POST repos/o/r/git/refs', 'COMMIT', 'POST repos/o/r/pulls'
        $commit.expectedHeadOid | Should -Be 'abc'
        $commit.fileChanges.additions.Count | Should -Be 3
        $text = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($commit.fileChanges.additions[0].contents))
        $text -ceq (Get-Asset 'issue-status-labels.yml') | Should -BeTrue
    }

    It 'needs -WithProtection for -AgentLogin' {
        { Invoke-IssueWorkflowSetup -Repository 'o/r' -AgentLogin 'octo-agent' } | Should -Throw '*Nothing was changed*'
        $calls.Count | Should -Be 0
    }

    It 'shows the machine accounts and binds the code to them' {
        $text = Invoke-IssueWorkflowSetup -Repository 'o/r' -WithProtection -AgentLogin 'octo-agent'
        $text | Should -Contain '  .github/kite-workflow.json: lists the machine accounts whose approval never counts: octo-agent'
        $code = ($text -like '*Approval code for Files: *') -replace '.*: ' -join ''
        { Invoke-IssueWorkflowSetup -Repository 'o/r' -WithProtection -AgentLogin 'other' -Part Files -ApprovalCode $code } | Should -Throw '*does not match*'
        $calls.Count | Should -Be 0
        Invoke-IssueWorkflowSetup -Repository 'o/r' -WithProtection -AgentLogin 'octo-agent' -Part Files -ApprovalCode $code | Should -Be 'Opened: https://example.com/1'
        $commit.fileChanges.additions.path | Should -Contain '.github/kite-workflow.json'
    }

    It 'asks to check an existing settings file' {
        $state.Files = '.github/kite-workflow.json'
        $text = Invoke-IssueWorkflowSetup -Repository 'o/r' -WithProtection -AgentLogin 'octo-agent'
        $text | Should -Contain '  .github/kite-workflow.json is not changed. Check that it lists: octo-agent'
        $text | Select-Object -Last 1 | Should -Be 'Nothing was changed.'
    }

    It 'starts an empty repository with a README' {
        $script:state = Get-TestState -Files @() -Change @{ Head = $null; DefaultBranch = $null }
        $result = Invoke-IssueWorkflowSetup -Repository 'o/r' -Part Files -ApprovalCode (Get-PreviewCode Files)
        $result[0] | Should -Be 'Created: README.md on main'
        $calls[0] | Should -Be 'PUT repos/o/r/contents/README.md'
        $commit.expectedHeadOid | Should -Be 'first'
    }

    It 'removes its branch when the commit fails, and explains a missing scope' {
        $code = Get-PreviewCode Files
        Mock Invoke-GraphQl { throw 'refusing without `workflow` scope' }
        { Invoke-IssueWorkflowSetup -Repository 'o/r' -Part Files -ApprovalCode $code } | Should -Throw '*removed again*gh auth refresh*'
        $calls[-1] | Should -Be 'DELETE repos/o/r/git/refs/heads/agent/setup-kite-workflow'
    }

    It 'turns on only the branch deletion' {
        Invoke-IssueWorkflowSetup -Repository 'o/r' -Part BranchDeletion -ApprovalCode (Get-PreviewCode BranchDeletion) | Should -BeLike 'Verified*'
        $calls | Should -Be 'PATCH repos/o/r'
    }

    It 'adds both rulesets' {
        $state.Files = '.github/workflows/human-approval.yaml', '.github/kite-workflow.json'
        $null = Invoke-IssueWorkflowSetup -Repository 'o/r' -Part Protection -ApprovalCode (Get-PreviewCode Protection)
        $calls | Should -Be 'POST repos/o/r/rulesets', 'POST repos/o/r/rulesets'
    }

    It 'says when there is nothing to do' {
        $script:state = Get-TestState -Files '.github/workflows/issue-status-labels.yml', '.github/workflows/human-approval.yaml', '.github/ISSUE_TEMPLATE/01-agent-task.yml', '.github/pull_request_template.md', '.github/kite-workflow.json' -Change @{
            DeletesBranches = $true; Rulesets = 'protect-default-branch', 'protect-non-agent-branches'
        }
        Invoke-IssueWorkflowSetup -Repository 'o/r' | Select-Object -Last 1 | Should -Be 'Nothing to set up now.'
    }
}
