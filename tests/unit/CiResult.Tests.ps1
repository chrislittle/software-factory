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

    # The lines of a job of ci.yml, without its id.
    function Get-SfCiJobLines {
        param([string]$Id)
        $at = [Array]::IndexOf($script:lines, "  ${Id}:")
        if ($at -lt 0) { throw "ci.yml has no job '$Id'." }
        $end = [Array]::FindIndex($script:lines, $at + 1, [Predicate[string]] { param($l) $l -match '^  [a-z][a-z0-9-]*:\s*$' })
        @($script:lines[($at + 1)..($end - 1)])
    }
    # The lines of a step of a job, after its name, with no blank line.
    function Get-SfCiStepLines {
        param([string[]]$Job, [string]$Step)
        $at = [Array]::IndexOf($Job, "      - name: $Step")
        if ($at -lt 0) { throw "The job has no step '$Step'." }
        foreach ($l in $Job[($at + 1)..($Job.Count - 1)]) {
            if ($l -match '^      - ') { break }
            if ($l.Trim() -and $l -notmatch '^\s*#') { $l }
        }
    }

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

    It 'fails when only the Windows job is <_>' -ForEach @('failure', 'cancelled', 'skipped', '') {
        $r = Invoke-SfCiResult ('{"js":{"result":"success"},"tests":{"result":"success"},"windows":{"result":"' + $_ + '"}}')
        $r.Exit | Should -Be 1
        $r.Output | Should -Match 'did not pass: windows'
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
# test files. SF-CI-WINDOWS-1: so is the windows job. The step "Every share
# made the same split" is lifted out of ci.yml and RUN, on reports that the
# test tool's own function writes.
Describe 'the shares of the test jobs' {
    BeforeAll {
        . (Join-Path $script:repoRoot 'tools' 'Invoke-SfPesterParallel.ps1')

        function New-SfReports {
            <# The outputs of a test job for 3 shares of 70 files. -Change edits the reports. #>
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
            <# Runs the step. The reports of the system that is not given are good ones. #>
            param([AllowEmptyString()][string]$Linux = (New-SfReports), [AllowEmptyString()][string]$Windows = (New-SfReports))
            $env:SF_REPORTS_LINUX = $Linux
            $env:SF_REPORTS_WINDOWS = $Windows
            try {
                $out = & pwsh -NoProfile -NonInteractive -File $script:splitScript 2>&1
                [pscustomobject]@{ Exit = $LASTEXITCODE; Output = ($out -join "`n") }
            }
            finally { Remove-Item Env:SF_REPORTS_LINUX, Env:SF_REPORTS_WINDOWS -ErrorAction SilentlyContinue }
        }
    }

    It 'the job <Id> runs on <RunsOn>, has shares 1 to the count, and one output for each share' -ForEach @(
        @{ Id = 'tests'; RunsOn = 'ubuntu-latest' }
        @{ Id = 'windows'; RunsOn = 'windows-latest' }
    ) {
        $job = Get-SfCiJobLines $Id
        @($job | Where-Object { $_ -match '^    runs-on:' }) | Should -Be @("    runs-on: $RunsOn")
        $matrix = @($job | Where-Object { $_ -match '^        shard: \[(?<l>[0-9, ]+)\]$' } | ForEach-Object { $Matches['l'] })
        $shards = @($matrix -split ',' | ForEach-Object { [int]$_.Trim() })
        $shards.Count | Should -BeGreaterThan 1
        $shards | Should -Be @(1..$shards.Count)
        $outputs = @($job | Where-Object { $_ -match '^      share_' })
        $outputs | Should -Be @($shards | ForEach-Object { "      share_${_}: `${{ steps.pester.outputs.share_$_ }}" })
        $job | Should -Contain '      fail-fast: false'
    }

    It 'the job <Id> gives each job its share and the count of the matrix, and the runner gets them' -ForEach @(
        # The Windows job has no -NoJs: its share 1 runs the node tests too.
        @{ Id = 'tests'; Step = 'Gates and Pester tests'; NoJs = '-NoJs '; Want = 'True 2 5 out-file' }
        @{ Id = 'windows'; Step = 'Gates, Pester tests and node tests'; NoJs = ''; Want = 'False 2 5 out-file' }
    ) {
        # The whole step, line by line: one more argument (-TestsOnly, or
        # -TestPath) would run less than every check, and every job would pass.
        $stepLines = @(Get-SfCiStepLines -Job (Get-SfCiJobLines $Id) -Step $Step)
        $stepLines | Should -Be @(
            '        id: pester'
            '        shell: pwsh'
            '        env:'
            '          SF_SHARD: ${{ matrix.shard }}'
            '          SF_SHARD_COUNT: ${{ strategy.job-total }}'
            "        run: ./tools/Invoke-SfTests.ps1 $NoJs-Shard `$env:SF_SHARD -ShardCount `$env:SF_SHARD_COUNT -ShardReport `$env:GITHUB_OUTPUT"
        )
        $run = @($stepLines | Where-Object { $_ -match '^        run: ' })
        # The command itself runs, on a stand-in for the runner. The stand-in
        # has CmdletBinding: a plain param() drops an unknown argument in
        # silence.
        $dir = Join-Path $TestDrive "wiring-$Id"
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $dir 'tools'))
        [System.IO.File]::WriteAllText((Join-Path $dir 'tools' 'Invoke-SfTests.ps1'), '[CmdletBinding()] param([switch]$NoJs, [int]$Shard, [int]$ShardCount, [string]$ShardReport) "$NoJs $Shard $ShardCount $ShardReport"')
        [System.IO.File]::WriteAllText((Join-Path $dir 'step.ps1'), ('Set-Location -LiteralPath $PSScriptRoot; $env:SF_SHARD = "2"; $env:SF_SHARD_COUNT = "5"; $env:GITHUB_OUTPUT = "out-file"; ' + ($run[0] -replace '^\s*run: ', '')))
        & pwsh -NoProfile -NonInteractive -File (Join-Path $dir 'step.ps1') | Should -BeExactly $Want
    }

    It 'the Windows job installs the same modules, with the same step, and the versions are the ones the runner pins' {
        $name = 'Install Pester and PSScriptAnalyzer at the pinned versions'
        $linux = @(Get-SfCiStepLines -Job (Get-SfCiJobLines 'tests') -Step $name)
        @(Get-SfCiStepLines -Job (Get-SfCiJobLines 'windows') -Step $name) | Should -Be $linux
        $runner = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools' 'Invoke-SfTests.ps1'))
        foreach ($pair in @('Pester', 'PesterVersion'), @('PSScriptAnalyzer', 'AnalyzerVersion')) {
            $pin = [regex]::Match($runner, "\[string\]\`$$($pair[1]) = '([0-9.]+)'").Groups[1].Value
            $pin | Should -Not -BeNullOrEmpty
            ($linux -join "`n") | Should -Match ([regex]::Escape("@{ Name = '$($pair[0])'; Version = '$pin' }"))
        }
    }

    It 'every action is pinned by its full commit SHA, and the workflow token only reads' {
        $uses = @($script:lines | Where-Object { $_ -match '^\s*(- )?uses:' })
        $uses.Count | Should -Be 3 -Because 'each job but CI result checks the commit out'
        $uses | Should -Match '^\s*(- )?uses: [\w./-]+@[0-9a-f]{40} # v\d'
        $at = [Array]::IndexOf($script:lines, 'permissions:')
        $script:lines[$at + 1] | Should -BeExactly '  contents: read'
        $script:lines[$at + 2] | Should -BeExactly ''
        @($script:lines | Where-Object { $_ -match '^\s*permissions\s*:' }).Count | Should -Be 1
    }

    It 'no job and no step can fail in silence, or be skipped by a condition' {
        # continue-on-error makes a failed job or step pass. The one condition
        # is the one that runs CI result when a job it needs fails.
        @($script:lines | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '\bcontinue-on-error\b' }) | Should -BeNullOrEmpty
        @($script:lines | Where-Object { $_ -match '^\s*(- )?["'']?if["'']?\s*:' }) | Should -Be @('    if: ${{ always() }}')
    }

    It 'the split check reads the outputs of both test jobs' {
        $stepAt = [Array]::IndexOf($script:lines, '      - name: Every share made the same split')
        $stepAt | Should -BeGreaterThan ([Array]::IndexOf($script:lines, '  ci-result:'))
        $script:lines[($stepAt + 1)..($stepAt + 5)] | Should -Be @('        shell: pwsh', '        env:', '          SF_REPORTS_LINUX: ${{ toJSON(needs.tests.outputs) }}', '          SF_REPORTS_WINDOWS: ${{ toJSON(needs.windows.outputs) }}', '        run: |')
    }

    It 'passes when every share reports the same split and the files add up' {
        $r = Invoke-SfSplitCheck
        foreach ($system in 'Linux', 'Windows') { $r.Output | Should -Match "${system}: Every share made the split 0123456789ab, and the shares ran all 70 test files\." }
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
        # Each system in turn has the bad reports, and the other has good ones.
        $bad = New-SfReports $Change
        foreach ($system in 'Linux', 'Windows') {
            $given = @{ $system = $bad }
            $r = Invoke-SfSplitCheck @given
            $r.Output | Should -Match "${system}: .*$Want"
            $r.Exit | Should -Be 1
        }
    }

    It 'passes when the two systems have another count of shares, and each ran every file' {
        $two = [ordered]@{ share_1 = 'share 1 of 2, split ffffffffffff, files 30 of 70'; share_2 = 'share 2 of 2, split ffffffffffff, files 40 of 70' } | ConvertTo-Json
        (Invoke-SfSplitCheck -Windows $two).Exit | Should -Be 0
    }

    It 'fails when the two systems count the test files differently, and each adds up' {
        $r = Invoke-SfSplitCheck -Windows (New-SfReports { param($m) foreach ($k in @($m.Keys)) { $m[$k] = $m[$k] -replace 'of 70', 'of 69' }; $m.share_1 = $m.share_1 -replace 'files 20', 'files 19' })
        $r.Output | Should -Match 'Linux and Windows do not agree on the count of test files: 70, 69'
        $r.Exit | Should -Be 1
    }

    It 'fails when no share reported: "<_>"' -ForEach @('{}', '', 'null') {
        foreach ($system in 'Linux', 'Windows') {
            $given = @{ $system = $_ }
            $r = Invoke-SfSplitCheck @given
            $r.Output | Should -Match "${system}: No share reported its split"
            $r.Exit | Should -Be 1
        }
    }

    It 'fails when the reports are not JSON' {
        # The good reports of Linux come first: they must not stand in for
        # the reports of Windows that cannot be read.
        (Invoke-SfSplitCheck -Linux '{ broken').Exit | Should -Not -Be 0
        (Invoke-SfSplitCheck -Windows '{ broken').Exit | Should -Not -Be 0
    }

    # The guard and the bootstrap read a CI workflow with this reader. The
    # factory's own CI, with its matrix, must read as complete.
    It 'the factory''s own reader finds that CI result needs every job' {
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'CiWorkflow.ps1')
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'WorkflowYaml.ps1')
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'BootstrapPlan.ps1')
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'bootstrap' 'CiResultJob.ps1')
        . (Join-Path $script:repoRoot 'src' 'SoftwareFactory' 'Private' 'github' 'SameText.ps1')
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
Describe 'the time limit of the test jobs' {

    It 'the job <_> has a time limit of 30 minutes' -ForEach @('tests', 'windows') {
        @(Get-SfCiJobLines $_ | Where-Object { $_ -match '^    timeout-minutes:' }) | Should -Be @('    timeout-minutes: 30')
    }
}
