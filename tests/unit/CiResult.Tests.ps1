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

    # The script of a step: the lines after its "run: |" that are indented
    # deeper than "run:".
    function Save-SfStepScript {
        param([string]$Step, [string]$File)
        $stepAt = [Array]::IndexOf($script:lines, "      - name: $Step")
        if ($stepAt -lt 0) { throw "ci.yml has no step '$Step'." }
        $runAt = [Array]::FindIndex($script:lines, $stepAt, [Predicate[string]] { param($l) $l -match '^\s*run: \|\s*$' })
        $indent = ($script:lines[$runAt] -replace '^(\s*).*$', '$1').Length
        $body = foreach ($l in $script:lines[($runAt + 1)..($script:lines.Count - 1)]) {
            if ($l.Trim() -and (($l -replace '^(\s*).*$', '$1').Length -le $indent)) { break }
            $l
        }
        $path = Join-Path $TestDrive $File
        [System.IO.File]::WriteAllText($path, ($body -join "`n"))
        $path
    }
    $script:resultScript = Save-SfStepScript -Step 'Every job passed' -File 'ci-result.ps1'
    $script:splitScript = Save-SfStepScript -Step 'Every share made the same split' -File 'ci-split.ps1'

    # The lines of the tests job, and its shares: the list of the matrix.
    $testsAt = [Array]::IndexOf($script:lines, '  tests:')
    $testsEnd = [Array]::FindIndex($script:lines, $testsAt + 1, [Predicate[string]] { param($l) $l -match '^  [a-z][a-z0-9-]*:\s*$' })
    $script:testsJob = @($script:lines[($testsAt + 1)..($testsEnd - 1)])
    $matrix = @($script:testsJob | Where-Object { $_ -match '^        shard: \[(?<l>[0-9, ]+)\]$' } | ForEach-Object { $Matches['l'] })
    $script:shards = @($matrix -split ',' | ForEach-Object { [int]$_.Trim() })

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

# SF-CI-SHARD-1: the tests job is a matrix, and each job runs one share of the
# test files. The step "Every share made the same split" is lifted out of
# ci.yml and RUN, on reports that the test tool's own function writes.
Describe 'the shares of the tests job' {
    BeforeAll {
        . (Join-Path $script:repoRoot 'tools' 'Invoke-SfPesterParallel.ps1')

        function New-SfReports {
            <# The outputs of the tests job for 3 shares of 70 files. -Change edits the reports. #>
            param([scriptblock]$Change)
            $made = [ordered]@{}
            foreach ($s in @(1, 20), @(2, 26), @(3, 24)) {
                $name, $value = (Format-SfShardReport -Shard $s[0] -ShardCount 3 -SplitId '0123456789ab' -Files $s[1] -AllFiles 70) -split '=', 2
                $made[$name] = $value
            }
            if ($Change) { & $Change $made }
            $made | ConvertTo-Json
        }

        function Invoke-SfSplitCheck {
            param([AllowEmptyString()][string]$Reports)
            $env:SF_REPORTS = $Reports
            try {
                $out = & pwsh -NoProfile -NonInteractive -File $script:splitScript 2>&1
                [pscustomobject]@{ Exit = $LASTEXITCODE; Output = ($out -join "`n") }
            }
            finally { Remove-Item Env:SF_REPORTS -ErrorAction SilentlyContinue }
        }
    }

    It 'has shares 1 to the count, and one output for each share' {
        $script:shards.Count | Should -BeGreaterThan 1
        $script:shards | Should -Be @(1..$script:shards.Count)
        $outputs = @($script:testsJob | Where-Object { $_ -match '^      share_' })
        $outputs | Should -Be @($script:shards | ForEach-Object { "      share_${_}: `${{ steps.pester.outputs.share_$_ }}" })
        $script:testsJob | Should -Contain '      fail-fast: false'
    }

    It 'gives each job its share and the count of the matrix, and the runner gets them' {
        # The whole step, line by line: one more argument (-TestsOnly, or
        # -TestPath) would run less than every check, and every job would pass.
        $stepAt = [Array]::IndexOf($script:testsJob, '      - name: Gates and Pester tests')
        $stepAt | Should -BeGreaterThan 0
        $step = @($script:testsJob[($stepAt + 1)..($script:testsJob.Count - 1)] | Where-Object { $_.Trim() })
        $step | Should -Be @(
            '        id: pester'
            '        shell: pwsh'
            '        env:'
            '          SF_SHARD: ${{ matrix.shard }}'
            '          SF_SHARD_COUNT: ${{ strategy.job-total }}'
            '        run: ./tools/Invoke-SfTests.ps1 -NoJs -Shard $env:SF_SHARD -ShardCount $env:SF_SHARD_COUNT -ShardReport $env:GITHUB_OUTPUT'
        )
        $run = @($step | Where-Object { $_ -match '^        run: ' })
        # The command itself runs, on a stand-in for the runner. The stand-in
        # has CmdletBinding: a plain param() drops an unknown argument in
        # silence.
        $dir = Join-Path $TestDrive 'wiring'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $dir 'tools'))
        [System.IO.File]::WriteAllText((Join-Path $dir 'tools' 'Invoke-SfTests.ps1'), '[CmdletBinding()] param([switch]$NoJs, [int]$Shard, [int]$ShardCount, [string]$ShardReport) "$NoJs $Shard $ShardCount $ShardReport"')
        [System.IO.File]::WriteAllText((Join-Path $dir 'step.ps1'), ('Set-Location -LiteralPath $PSScriptRoot; $env:SF_SHARD = "2"; $env:SF_SHARD_COUNT = "5"; $env:GITHUB_OUTPUT = "out-file"; ' + ($run[0] -replace '^\s*run: ', '')))
        & pwsh -NoProfile -NonInteractive -File (Join-Path $dir 'step.ps1') | Should -BeExactly 'True 2 5 out-file'
    }

    It 'no job and no step can fail in silence, or be skipped by a condition' {
        # continue-on-error makes a failed job or step pass. The one condition
        # is the one that runs CI result when a job it needs fails.
        @($script:lines | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '\bcontinue-on-error\b' }) | Should -BeNullOrEmpty
        @($script:lines | Where-Object { $_ -match '^\s*(- )?["'']?if["'']?\s*:' }) | Should -Be @('    if: ${{ always() }}')
    }

    It 'the split check reads the outputs of the tests job' {
        $stepAt = [Array]::IndexOf($script:lines, '      - name: Every share made the same split')
        $stepAt | Should -BeGreaterThan ([Array]::IndexOf($script:lines, '  ci-result:'))
        $script:lines[($stepAt + 1)..($stepAt + 4)] | Should -Be @('        shell: pwsh', '        env:', '          SF_REPORTS: ${{ toJSON(needs.tests.outputs) }}', '        run: |')
    }

    It 'passes when every share reports the same split and the files add up' {
        $r = Invoke-SfSplitCheck (New-SfReports)
        $r.Output | Should -Match 'Every share made the split 0123456789ab, and the shares ran all 70 test files\.'
        $r.Exit | Should -Be 0
    }

    It 'passes when the gates share has no test file' {
        $r = Invoke-SfSplitCheck (New-SfReports { param($m) $m.share_1 = $m.share_1 -replace 'files 20', 'files 0'; $m.share_2 = $m.share_2 -replace 'files 26', 'files 46' })
        $r.Exit | Should -Be 0
    }

    It 'fails when <What>' -ForEach @(
        @{ What = 'two shares report different split ids'; Want = 'made different splits: 0123456789ab, ffff56789012'
            Change = { param($m) $m.share_2 = $m.share_2 -replace '0123456789ab', 'ffff56789012' } }
        @{ What = 'the last share did not report'; Want = 'did not report: 3'; Change = { param($m) $m.Remove('share_3') } }
        @{ What = 'a middle share did not report, and the files still add up'; Want = 'did not report: 2'
            Change = { param($m) $m.Remove('share_2'); $m.share_1 = $m.share_1 -replace 'files 20', 'files 46' } }
        @{ What = 'the files add up to one less than every file'; Want = 'ran 69 test files, and there are 70'
            Change = { param($m) $m.share_1 = $m.share_1 -replace 'files 20', 'files 19' } }
        @{ What = 'the files add up to one more than every file'; Want = 'ran 71 test files, and there are 70'
            Change = { param($m) $m.share_1 = $m.share_1 -replace 'files 20', 'files 21' } }
        @{ What = 'no share ran a file'; Want = 'ran 0 test files'
            Change = { param($m) foreach ($k in @($m.Keys)) { $m[$k] = $m[$k] -replace 'files \d+ of 70', 'files 0 of 0' } } }
        @{ What = 'the shares count the test files differently'; Want = 'do not agree on the count of test files: 70, 71'
            Change = { param($m) $m.share_3 = $m.share_3 -replace 'of 70', 'of 71' } }
        @{ What = 'the shares count the shares differently'; Want = 'do not agree on the count of shares: 3, 4'
            Change = { param($m) $m.share_3 = $m.share_3 -replace 'of 3', 'of 4' } }
        @{ What = 'a share past the count reports no file'; Want = 'not in the split: 4'
            Change = { param($m) $m.share_4 = 'share 4 of 3, split 0123456789ab, files 0 of 70' } }
        @{ What = 'a report is under the name of another share'; Want = 'The report share_2 cannot be read'
            Change = { param($m) $m.share_2 = $m.share_1 } }
        @{ What = 'a report is empty'; Want = 'The report share_2 cannot be read'; Change = { param($m) $m.share_2 = '' } }
        @{ What = 'a report has more text after it'; Want = 'The report share_2 cannot be read'; Change = { param($m) $m.share_2 += ' x' } }
    ) {
        $r = Invoke-SfSplitCheck (New-SfReports $Change)
        $r.Output | Should -Match $Want
        $r.Exit | Should -Be 1
    }

    It 'fails when no share reported: "<_>"' -ForEach @('{}', '', 'null') {
        $r = Invoke-SfSplitCheck $_
        $r.Output | Should -Match 'No share reported its split'
        $r.Exit | Should -Be 1
    }

    It 'fails when the reports are not JSON' {
        (Invoke-SfSplitCheck '{ broken').Exit | Should -Not -Be 0
    }

    # The guard and the bootstrap read a CI workflow with this reader. The
    # factory's own CI, with its matrix, must read as complete.
    It 'the factory''s own reader finds that CI result needs every job' {
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'CiWorkflow.ps1')
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'WorkflowYaml.ps1')
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'BootstrapPlan.ps1')
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'CiResultJob.ps1')
        $read = Read-SfWorkflowJobs -Text ($script:lines -join "`n")
        $read.Readable | Should -BeTrue
        @($read.Jobs.Id) | Should -Be $script:jobIds
        $job = @($read.Jobs | Where-Object Name -CEQ 'CI result')
        $job.Count | Should -Be 1
        $state = Get-SfCiResultJobState -Path 'ci.yml' -Read $read
        $state.Complete | Should -BeTrue -Because $state.Sentence
    }
}

# SF-CI-TEST-TIMEOUT-1: the tests job had a limit of 10 minutes. The tests job took
# 5m42s to 8m38s on 2026-12-04, and the runs on main after two merges hit the
# limit, were cancelled and made CI result fail on main. The limit is 30 minutes:
# about 3.5 times the slowest measured run, so a slow runner does not turn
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
