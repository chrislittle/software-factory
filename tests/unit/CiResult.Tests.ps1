#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# The "CI result" job is what a person, the coordinator and the guard read to
# know whether a commit passed (AGENTS.md section 3). In an earlier project an
# aggregate job proven only on all-green runs was a defect kind
# (review-traps: everything except success fails). So its own script is lifted
# out of ci.yml and RUN with each result GitHub can give.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:ciPath = Join-Path $script:repoRoot '.github' 'workflows' 'ci.yml'
    $script:lines = [System.IO.File]::ReadAllLines($script:ciPath)

    # The job ids under "jobs:", in the order ci.yml writes them.
    $jobsAt = [Array]::IndexOf($script:lines, 'jobs:')
    $script:jobIds = @($script:lines[($jobsAt + 1)..($script:lines.Count - 1)] |
            Where-Object { $_ -match '^  (?<id>[a-z][a-z0-9-]*):\s*$' } | ForEach-Object { $Matches['id'] })

    # The script of the step "Every job passed": the lines after its "run: |"
    # that are indented deeper than "run:".
    $stepAt = [Array]::FindIndex($script:lines, [Predicate[string]] { param($l) $l -match '^\s*- name: Every job passed\s*$' })
    $runAt = [Array]::FindIndex($script:lines, $stepAt, [Predicate[string]] { param($l) $l -match '^\s*run: \|\s*$' })
    $indent = ($script:lines[$runAt] -replace '^(\s*).*$', '$1').Length
    $body = foreach ($l in $script:lines[($runAt + 1)..($script:lines.Count - 1)]) {
        if ($l.Trim() -and (($l -replace '^(\s*).*$', '$1').Length -le $indent)) { break }
        $l
    }
    $script:resultScript = Join-Path $TestDrive 'ci-result.ps1'
    [System.IO.File]::WriteAllText($script:resultScript, ($body -join "`n"))

    function Invoke-SfCiResult {
        param([AllowEmptyString()][string]$Needs)
        $env:SF_NEEDS = $Needs
        try {
            $out = & pwsh -NoProfile -NonInteractive -File $script:resultScript 2>&1
            [pscustomobject]@{ Exit = $LASTEXITCODE; Output = ($out -join "`n") }
        }
        finally { Remove-Item Env:SF_NEEDS -ErrorAction SilentlyContinue }
    }
}

Describe 'the CI result job' {

    It 'is named exactly "CI result" and needs every other job' {
        $script:jobIds | Should -Contain 'ci-result'
        $resultAt = [Array]::IndexOf($script:lines, '  ci-result:')
        $script:lines[$resultAt + 1] | Should -Be '    name: CI result'
        $needs = [regex]::Match($script:lines[$resultAt + 2], '^\s*needs:\s*\[(?<n>[^\]]*)\]').Groups['n'].Value -split ',' | ForEach-Object Trim
        @($needs | Sort-Object) | Should -Be @($script:jobIds | Where-Object { $_ -ne 'ci-result' } | Sort-Object)
        $script:lines[$resultAt + 3] | Should -Match '^\s*if: \$\{\{ always\(\) \}\}\s*$' -Because 'it must run when a job it needs fails'
    }

    It 'found its script in ci.yml' {
        [System.IO.File]::ReadAllText($script:resultScript) | Should -Match 'SF_NEEDS'
    }

    It 'passes when every job passed' {
        $r = Invoke-SfCiResult '{"tests":{"result":"success"},"js":{"result":"success"}}'
        $r.Exit | Should -Be 0
    }

    It 'fails when a job is <_>' -ForEach @('failure', 'cancelled', 'skipped', '') {
        $r = Invoke-SfCiResult ('{"tests":{"result":"success"},"js":{"result":"' + $_ + '"}}')
        $r.Exit | Should -Be 1
        $r.Output | Should -Match 'did not pass: js'
    }

    It 'fails when no job result came' -ForEach @('{}', '', 'null') {
        $r = Invoke-SfCiResult $_
        $r.Exit | Should -Be 1
    }
}

# SF-CI-TEST-TIMEOUT-1: the tests job had a limit of 10 minutes. The tests job took
# 5m42s to 8m38s on 2026-12-04, and the runs on main after two merges hit the
# limit, were cancelled and made CI result fail on main. The limit is 30 minutes:
# about three times the slowest measured run, so a slow runner does not turn
# main red, and a run that hangs still stops.
Describe 'the Gates and Pester tests job' {

    It 'has a time limit of 30 minutes' {
        $jobAt = [Array]::IndexOf($script:lines, '  tests:')
        $jobAt | Should -BeGreaterThan 0
        $next = [Array]::FindIndex($script:lines, $jobAt + 1, [Predicate[string]] { param($l) $l -match '^  [a-z][a-z0-9-]*:\s*$' })
        $job = $script:lines[($jobAt + 1)..($next - 1)]
        @($job | Where-Object { $_ -match '^    timeout-minutes:' }) | Should -Be @('    timeout-minutes: 30')
    }
}
