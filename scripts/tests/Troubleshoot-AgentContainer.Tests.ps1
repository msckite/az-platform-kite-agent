#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

# The skill explains the messages of the container scripts, so a new or changed message must reach the skill too
BeforeDiscovery {
    $skills = [IO.Path]::Combine($PSScriptRoot, '..', '..', 'plugins', 'kite-container', 'skills')
    $assets = [IO.Path]::Combine($skills, 'setup-agent-container', 'assets')

    $start = Get-Content -LiteralPath (Join-Path $assets 'Start-AgentContainer.ps1') -Raw
    $test = Get-Content -LiteralPath (Join-Path $assets 'test-isolation.sh') -Raw

    # A message with a variable or placeholder in it is compared up to there, the first sentence only
    $script:errors = [regex]::Matches($start, "throw ['`"](?<text>[^'`"$]{2,}?)(\.|['`"])") |
        ForEach-Object { @{ Message = $_.Groups['text'].Value } }
    $script:checks = [regex]::Matches($test, "(?m)^check ['`"](?<text>[^'`"$]+)") |
        ForEach-Object { @{ Message = ($_.Groups['text'].Value -split '__[A-Z_]+__')[0].Trim() } }
}

BeforeAll {
    $script:skill = Get-Content -Raw -LiteralPath ([IO.Path]::Combine(
            $PSScriptRoot, '..', '..', 'plugins', 'kite-container', 'skills', 'troubleshoot-agent-container', 'SKILL.md'))
}

Describe 'The troubleshooting skill' {
    It 'explains the start error "<Message>"' -ForEach $errors {
        $skill | Should -Match ([regex]::Escape($Message))
    }

    It 'explains the failed check "<Message>"' -ForEach $checks {
        $skill | Should -Match ([regex]::Escape($Message))
    }
}
