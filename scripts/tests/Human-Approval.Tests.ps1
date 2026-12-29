#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

# Runs the script of the human-approval workflow with a fake GitHub API. Needs Node.js, otherwise these tests are skipped.

BeforeDiscovery {
    $script:noNode = -not (Get-Command node -ErrorAction SilentlyContinue)
}

BeforeAll {
    $script:root = [IO.Path]::Combine($PSScriptRoot, '..', '..')
    $lines = Get-Content -LiteralPath ([IO.Path]::Combine($root, '.github', 'workflows', 'human-approval.yaml'))
    $start = [array]::IndexOf($lines, ($lines -match '^\s+script: \|$')[0]) + 1
    $source = $lines[$start..($lines.Count - 1)] -join "`n"

    $script:runner = Join-Path $TestDrive 'run.mjs'
    Set-Content -LiteralPath $runner -Value (@'
const input = JSON.parse(process.argv[2]);
const statuses = [];
const pr = { number: 1, user: { login: 'author' }, head: { sha: 'head' } };
const context = { repo: { owner: 'o', repo: 'r' }, payload: { pull_request: pr, repository: { default_branch: 'main' } } };
const core = { info() {}, setFailed() {} };
const listReviews = () => {};
const github = {
  paginate: async () => input.reviews.map(([login, state, type, commit]) =>
    ({ user: { login, type: type ?? 'User' }, state, commit_id: commit ?? 'head' })),
  rest: {
    pulls: { listReviews },
    repos: {
      getContent: async ({ path, ref }) => {
        if (input.file === null || path !== '.github/kite-workflow.json' || ref !== 'main') throw new Error('Not Found');
        return { data: { content: Buffer.from(input.file).toString('base64') } };
      },
      getCollaboratorPermissionLevel: async ({ username }) => ({ data: { role_name: username === 'reader' ? 'read' : 'write' } }),
      createCommitStatus: async (status) => { statuses.push(status); },
    },
  },
};
const AsyncFunction = Object.getPrototypeOf(async () => {}).constructor;
await new AsyncFunction('github', 'context', 'core', __SCRIPT__)(github, context, core);
console.log(JSON.stringify(statuses));
'@.Replace('__SCRIPT__', (ConvertTo-Json $source)))

    function Invoke-Approval {
        param([AllowNull()][object]$File, [object[]]$Reviews)

        $json = @{ file = $File; reviews = @($Reviews) } | ConvertTo-Json -Depth 5 -Compress
        $output = node $runner $json
        if ($LASTEXITCODE -ne 0) { throw 'The workflow script failed.' }
        $output | ConvertFrom-Json
    }

    $script:list = '{ "agentLogins": ["Octo-Agent"] }'
}

Describe 'human-approval workflow' -Skip:$noNode {
    It 'accepts a human' {
        $status = Invoke-Approval -File $list -Reviews @(, @('human', 'APPROVED'))
        $status.state | Should -Be 'success'
        $status.sha | Should -Be 'head'
    }

    It 'ignores <Case>' -ForEach @(
        @{ Case = 'a listed machine account, whatever its case'; Review = @('octo-agent', 'APPROVED') }
        @{ Case = 'the author'; Review = @('author', 'APPROVED') }
        @{ Case = 'a bot'; Review = @('app', 'APPROVED', 'Bot') }
        @{ Case = 'an approval of an old commit'; Review = @('human', 'APPROVED', 'User', 'old') }
        @{ Case = 'a user without write access'; Review = @('reader', 'APPROVED') }
    ) {
        (Invoke-Approval -File $list -Reviews @(, $Review)).state | Should -Be 'failure'
    }

    It 'accepts any user with write access when the list is empty' {
        (Invoke-Approval -File '{ "agentLogins": [] }' -Reviews @(, @('octo-agent', 'APPROVED'))).state | Should -Be 'success'
    }

    It 'reads a file with a byte order mark' {
        (Invoke-Approval -File ([char]0xFEFF + $list) -Reviews @(, @('human', 'APPROVED'))).state | Should -Be 'success'
    }

    It 'fails and names the file when it is <Case>' -ForEach @(
        @{ Case = 'missing'; File = $null }
        @{ Case = 'not JSON'; File = '{' }
        @{ Case = 'without agentLogins'; File = '{}' }
        @{ Case = 'null'; File = 'null' }
        @{ Case = 'a string instead of a list'; File = '{ "agentLogins": "octo-agent" }' }
        @{ Case = 'a list with something else than a login'; File = '{ "agentLogins": [1] }' }
        @{ Case = 'a list with an invalid login'; File = '{ "agentLogins": ["@octo-agent"] }' }
    ) {
        $status = Invoke-Approval -File $File -Reviews @(, @('human', 'APPROVED'))
        $status.state | Should -Be 'failure'
        $status.description | Should -BeLike '*.github/kite-workflow.json*'
    }
}

Describe 'kite-workflow.json of this repository' {
    It 'matches the schema' {
        Test-Json -LiteralPath ([IO.Path]::Combine($root, '.github', 'kite-workflow.json')) -SchemaFile ([IO.Path]::Combine($root, 'schemas', 'kite-workflow.schema.json')) | Should -BeTrue
    }
}
