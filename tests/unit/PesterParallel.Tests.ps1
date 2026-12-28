#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-TEST-PARALLEL-1: tools/Invoke-SfPesterParallel.ps1 runs the Pester files
# as groups, each group in its own pwsh process, and
# tools/Update-SfTestTimings.ps1 writes the measured seconds the groups are
# balanced on (tests/test-timings.json).
#
# The rules held here, each from a proven runner of another project:
# - the split is deterministic: it is made from data in the repository only
#   (the timings file and the file sizes), with an exact order and ties broken
#   by the name in ordinal order. Two processes, or two machines, never split
#   differently, so a file never runs twice or not at all with every group
#   green;
# - every file is in exactly one group, and the groups are balanced on the
#   measured seconds; a file with no time gets the median of the measured
#   files; with no measured file at all, the size is the weight;
# - the run fails when a group fails, when a group ends with no result, when a
#   group does not finish in its time limit, and when a file is missing from
#   the merged result.
#
# The tool is dot-sourced for its functions (it returns before its run when
# it is dot-sourced), and RUN in a child pwsh for the run's own verdict.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:tool = Join-Path $script:repoRoot 'tools' 'Invoke-SfPesterParallel.ps1'
    $script:timingsTool = Join-Path $script:repoRoot 'tools' 'Update-SfTestTimings.ps1'
    $script:runner = Join-Path $script:repoRoot 'tools' 'Invoke-SfTests.ps1'
    . $script:tool
    . $script:timingsTool

    # The Pester version the runner pins, read from the runner: written once.
    $pin = [regex]::Match([System.IO.File]::ReadAllText($script:runner), "\`$PesterVersion = '(?<v>[0-9.]+)'")
    $script:pesterVersion = $pin.Groups['v'].Value

    function New-SfTestSuite {
        <# A folder of test files in the test drive: -Files maps a file name to its text. #>
        param([Parameter(Mandatory)][hashtable]$Files)
        $dir = Join-Path $TestDrive ('suite-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($dir)
        foreach ($name in $Files.Keys) { [System.IO.File]::WriteAllText((Join-Path $dir $name), [string]$Files[$name]) }
        $dir
    }

    function Invoke-SfTestTool {
        <# Runs a tool in a child pwsh (no window: it shares this console) and gives its exit code and output. #>
        param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string[]]$Arguments)
        $out = & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -File $Path @Arguments *>&1
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = (@($out | ForEach-Object { [string]$_ }) -join "`n") }
    }

    $script:passing = "Describe 'a' { It 'passes' { 1 | Should -Be 1 } }"
    $script:failing = "Describe 'b' { It 'fails' { 1 | Should -Be 2 } }"
}

# SF-CI-FAST-1 changed this rule on purpose: it was half the processors, with a
# limit of 6 on a PC and of 32 on CI. Now CI and a PC have one rule.
Describe 'Get-SfDefaultTestGroups: each processor up to 4, then half of them, at most 6' {
    It '<Processors> processors: <Want> groups' -ForEach @(
        @{ Processors = 1; Want = 1 }
        @{ Processors = 2; Want = 2 }
        @{ Processors = 3; Want = 3 }
        @{ Processors = 4; Want = 4 }
        @{ Processors = 6; Want = 4 }
        @{ Processors = 8; Want = 4 }
        @{ Processors = 10; Want = 5 }
        @{ Processors = 16; Want = 6 }
        @{ Processors = 32; Want = 6 }
    ) {
        Get-SfDefaultTestGroups -Processors $Processors | Should -Be $Want
    }

    It 'takes the count of this machine for a run with no -Groups, in GitHub Actions too' {
        $files = @{}
        foreach ($n in 1..7) { $files["F$n.Tests.ps1"] = $script:passing }
        $was = $env:GITHUB_ACTIONS
        try {
            $env:GITHUB_ACTIONS = 'true'
            $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', (New-SfTestSuite $files), '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        }
        finally { $env:GITHUB_ACTIONS = $was }
        $r.ExitCode | Should -Be 0 -Because $r.Text
        $r.Text | Should -Match "7 passed, 0 failed, 0 skipped \($(Get-SfDefaultTestGroups -Processors ([Environment]::ProcessorCount)) groups"
    }
}

Describe 'Split-SfTestGroups: every file once, balanced, the same in every process' {
    It 'puts every file in exactly one group, and gives exactly Count groups' {
        $weights = @{}
        for ($i = 0; $i -lt 23; $i++) { $weights["f$i.Tests.ps1"] = ($i * 37) % 11 }
        $groups = Split-SfTestGroups -Weights $weights -Count 4
        $groups.Count | Should -Be 4
        $all = @($groups | ForEach-Object { $_ })
        $all.Count | Should -Be 23
        @($all | Sort-Object -Unique).Count | Should -Be 23
        [string[]]$want = @($weights.Keys); [Array]::Sort($want, [System.StringComparer]::Ordinal)
        [string[]]$got = $all; [Array]::Sort($got, [System.StringComparer]::Ordinal)
        $got | Should -Be $want
    }

    It 'gives the heaviest file first to the lightest group, so the totals are 19, 18 and 18' {
        $weights = @{}
        foreach ($w in 1..10) { $weights["w$w"] = $w }
        $groups = Split-SfTestGroups -Weights $weights -Count 3
        $totals = @($groups | ForEach-Object { $sum = 0; foreach ($k in $_) { $sum += $weights[$k] }; $sum })
        $totals | Should -Be @(19, 18, 18)
        ($groups[0] -join ',') | Should -BeExactly 'w10,w4,w5'
    }

    It 'breaks a tie by the name in ordinal order, never by the order the table gives the keys' {
        $weights = @{ 'b' = 1; 'ab' = 1; 'a-b' = 1; 'Z' = 1; 'a_c' = 1 }
        $groups = Split-SfTestGroups -Weights $weights -Count 2
        # Ordinal: 'Z' < 'a-b' < 'a_c' < 'ab' < 'b'; they go to groups 1, 2, 1, 2, 1.
        ($groups[0] -join ',') | Should -BeExactly 'Z,a_c,b'
        ($groups[1] -join ',') | Should -BeExactly 'a-b,ab'
    }

    It 'gives an empty group when there are fewer files than groups' {
        $groups = Split-SfTestGroups -Weights @{ 'one' = 5 } -Count 3
        $groups.Count | Should -Be 3
        @($groups[0]) | Should -Be @('one')
        @($groups[1]).Count | Should -Be 0
        @($groups[2]).Count | Should -Be 0
    }

    It 'makes the same split in two other processes, whose tables give their keys in other orders' {
        # .NET gives each process its own string hash seed, so two processes
        # walk the same hashtable in two orders. The split must not care.
        $code = @'
param($Tool)
. $Tool
$w = @{}
for ($i = 0; $i -lt 60; $i++) { $w["file-$i.Tests.ps1"] = $i % 4 }
$g = Split-SfTestGroups -Weights $w -Count 5
Get-SfSplitId -Groups $g
'@
        $file = Join-Path $TestDrive 'split.ps1'
        [System.IO.File]::WriteAllText($file, $code)
        $ids = foreach ($n in 1..2) { & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -File $file -Tool $script:tool }
        $LASTEXITCODE | Should -Be 0
        @($ids).Count | Should -Be 2
        $ids[0] | Should -Match '^[0-9a-f]{12}$'
        $ids[1] | Should -BeExactly $ids[0]
        $w = @{}
        for ($i = 0; $i -lt 60; $i++) { $w["file-$i.Tests.ps1"] = $i % 4 }
        Get-SfSplitId -Groups (Split-SfTestGroups -Weights $w -Count 5) | Should -BeExactly $ids[0]
    }

    It 'gives a split id that changes when one file moves to another group' {
        Get-SfSplitId -Groups @(@('a', 'b'), @('c')) | Should -Not -Be (Get-SfSplitId -Groups @(@('a'), @('b', 'c')))
    }
}

Describe 'Get-SfTestWeights: measured seconds, the median for a file with no time, the size when none is measured' {
    It 'takes the measured time of each file, and the lower middle measured time for a file with none' {
        $w = Get-SfTestWeights -Sizes @{ a = 100; b = 200; c = 300 } -Measured @{ a = 5000; b = 1000; gone = 9 }
        $w['a'] | Should -Be 5000
        $w['b'] | Should -Be 1000
        $w['c'] | Should -Be 1000
        $w.ContainsKey('gone') | Should -BeFalse
    }

    It 'takes the middle time when the count of measured files is odd' {
        $w = Get-SfTestWeights -Sizes @{ a = 1; b = 1; c = 1; d = 1 } -Measured @{ a = 300; b = 100; c = 200 }
        $w['d'] | Should -Be 200
    }

    It 'takes the size of every file when no file of this run has a measured time' {
        $w = Get-SfTestWeights -Sizes @{ a = 100; b = 200 } -Measured @{ other = 7 }
        $w['a'] | Should -Be 100
        $w['b'] | Should -Be 200
    }

    It 'takes the size when the timings file is empty' {
        $w = Get-SfTestWeights -Sizes @{ a = 100 } -Measured @{}
        $w['a'] | Should -Be 100
    }
}

Describe 'Get-SfTestFileSize and Get-SfTestKey: the same on every checkout' {
    It 'counts no carriage return, so a CRLF checkout weighs the same as an LF one' {
        $lf = Join-Path $TestDrive 'lf.ps1'; $crlf = Join-Path $TestDrive 'crlf.ps1'
        [System.IO.File]::WriteAllText($lf, "a`nbc`n")
        [System.IO.File]::WriteAllText($crlf, "a`r`nbc`r`n")
        Get-SfTestFileSize -Path $lf | Should -Be 5
        Get-SfTestFileSize -Path $crlf | Should -Be 5
    }

    It 'names a file by its path from the test folder, with forward slashes' {
        $root = Join-Path $TestDrive 'root'
        Get-SfTestKey -Root $root -File (Join-Path $root 'sub' 'X.Tests.ps1') | Should -BeExactly 'sub/X.Tests.ps1'
    }
}

Describe 'Read-SfTestTimings: the measured time of each file, in whole milliseconds' {
    It 'gives an empty table when there is no file' {
        $t = Read-SfTestTimings -Path (Join-Path $TestDrive 'no-such.json')
        $t.Count | Should -Be 0
    }

    It 'reads the seconds of each file' {
        $file = Join-Path $TestDrive 't.json'
        [System.IO.File]::WriteAllText($file, '{"seconds":{"A.Tests.ps1":1.2346,"B.Tests.ps1":0}}')
        $t = Read-SfTestTimings -Path $file
        $t['A.Tests.ps1'] | Should -Be 1235
        $t['B.Tests.ps1'] | Should -Be 0
    }

    It 'stops on <What>, so no split is made from data it cannot read' -ForEach @(
        @{ What = 'a file with no seconds object'; Text = '{"about":"x"}' }
        @{ What = 'a time below zero'; Text = '{"seconds":{"A.Tests.ps1":-1}}' }
        @{ What = 'a file that is not JSON'; Text = '{ broken' }
    ) {
        $file = Join-Path $TestDrive 'bad.json'
        [System.IO.File]::WriteAllText($file, $Text)
        { Read-SfTestTimings -Path $file } | Should -Throw
    }

    It 'reads the timings file of this repository, and it names test files only' {
        $t = Read-SfTestTimings -Path (Join-Path $script:repoRoot 'tests' 'test-timings.json')
        $t.Count | Should -BeGreaterOrEqual 50
        @($t.Keys | Where-Object { $_ -notlike '*.Tests.ps1' }) | Should -BeNullOrEmpty
    }
}

Describe 'Measure-SfGroupResult and Merge-SfGroupResults: the verdict of the run' {
    BeforeAll {
        function New-SfGroupData {
            <# One group's result as the group writes it, read back from JSON. -Files are the full paths Pester ran. #>
            param([string[]]$Files, [int]$Passed = 1, [int]$Failed = 0, [string]$Run = 'Passed', [int]$FailedContainers = 0, [object[]]$Tests = @(), [object[]]$Unread = @(), [switch]$NoRun, [int]$Total = 1, [int]$Skipped = 0)
            $doc = [ordered]@{
                passed = $Passed; failed = $Failed; skipped = $Skipped
                tests = $Tests; files = $Unread; blocks = @(); fileErrors = @()
                seconds = @($Files | ForEach-Object { [ordered]@{ file = $_; s = 1.5 } })
            }
            if (-not $NoRun) { $doc.run = [ordered]@{ result = $Run; failedContainers = $FailedContainers; total = $Total } }
            $doc | ConvertTo-Json -Depth 6 | ConvertFrom-Json
        }
        $script:fa = [System.IO.Path]::GetFullPath((Join-Path $TestDrive 'A.Tests.ps1'))
        $script:fb = [System.IO.Path]::GetFullPath((Join-Path $TestDrive 'B.Tests.ps1'))
    }

    It 'passes a run where every group passed and every file ran once' {
        $m = Merge-SfGroupResults -Expected @($script:fa, $script:fb) -Groups @(
            [pscustomobject]@{ Label = 'group 1'; Data = (New-SfGroupData -Files $script:fa); Error = '' }
            [pscustomobject]@{ Label = 'group 2'; Data = (New-SfGroupData -Files $script:fb); Error = '' })
        $m.Failed | Should -Be 0
        $m.Passed | Should -Be 2
        @($m.Failures).Count | Should -Be 0
        @($m.Seconds).Count | Should -Be 2
    }

    It 'fails a run where one group has a failed test, and names the test' {
        $bad = New-SfGroupData -Files $script:fb -Passed 0 -Failed 1 -Run 'Failed' -Tests @([ordered]@{ name = 'b.fails'; why = @('Expected 2') })
        $m = Merge-SfGroupResults -Expected @($script:fa, $script:fb) -Groups @(
            [pscustomobject]@{ Label = 'group 1'; Data = (New-SfGroupData -Files $script:fa); Error = '' }
            [pscustomobject]@{ Label = 'group 2'; Data = $bad; Error = '' })
        $m.Failed | Should -Be 1
        @($m.Failures.name) | Should -Contain 'b.fails'
    }

    It 'fails a run where a group ended with no result, and gives its error' {
        $m = Merge-SfGroupResults -Expected @($script:fa, $script:fb) -Groups @(
            [pscustomobject]@{ Label = 'group 1'; Data = (New-SfGroupData -Files $script:fa); Error = '' }
            [pscustomobject]@{ Label = 'group 2 (1 files)'; Data = $null; Error = "it broke`nline two" })
        $m.Failed | Should -BeGreaterOrEqual 1
        @($m.Failures.name) | Should -Contain 'group 2 (1 files) ended without a result'
        @($m.Failures | Where-Object name -eq 'group 2 (1 files) ended without a result').why | Should -Contain 'it broke'
    }

    It 'fails a run where a file is missing from the merged result, though every group passed' {
        $m = Merge-SfGroupResults -Expected @($script:fa, $script:fb) -Groups @(
            [pscustomobject]@{ Label = 'group 1'; Data = (New-SfGroupData -Files $script:fa); Error = '' })
        $m.Failed | Should -Be 1
        @($m.Failures.name) | Should -Contain 'did not run: B.Tests.ps1'
    }

    It 'fails a run where a file ran twice' {
        $m = Merge-SfGroupResults -Expected @($script:fa) -Groups @(
            [pscustomobject]@{ Label = 'group 1'; Data = (New-SfGroupData -Files $script:fa); Error = '' }
            [pscustomobject]@{ Label = 'group 2'; Data = (New-SfGroupData -Files $script:fa); Error = '' })
        $m.Failed | Should -Be 1
        @($m.Failures.name) | Should -Contain 'ran 2 times: A.Tests.ps1'
    }

    It 'fails a run where a file ran that the run did not ask for' {
        $m = Merge-SfGroupResults -Expected @($script:fa) -Groups @(
            [pscustomobject]@{ Label = 'group 1'; Data = (New-SfGroupData -Files @($script:fa, $script:fb)); Error = '' })
        $m.Failed | Should -Be 1
        @($m.Failures.name) | Should -Contain 'ran, but the run did not ask for it: B.Tests.ps1'
    }

    It 'fails a run where no test passed, so it proves nothing' {
        $m = Merge-SfGroupResults -Expected @($script:fa) -Groups @(
            [pscustomobject]@{ Label = 'group 1'; Data = (New-SfGroupData -Files $script:fa -Passed 0); Error = '' })
        $m.Failed | Should -Be 1
        @($m.Failures.name) | Should -Contain 'No test passed, so the run proves nothing.'
    }

    It 'fails a group that Pester calls Failed, though it names no failed test or file' {
        $v = Measure-SfGroupResult -Group (New-SfGroupData -Files $script:fa -Run 'Failed') -Label 'group 1'
        $v.Failed | Should -Be 1
        $v.Failures[0].name | Should -Match '^group 1: Pester gave the result Failed'
    }

    It 'fails a group with a failed container, though it names no failed test or file' {
        $v = Measure-SfGroupResult -Group (New-SfGroupData -Files $script:fa -FailedContainers 1) -Label 'group 1'
        $v.Failed | Should -Be 1
    }

    It 'fails a group with no run record, which cannot be judged' {
        $v = Measure-SfGroupResult -Group (New-SfGroupData -Files $script:fa -NoRun) -Label 'group 1'
        $v.Failed | Should -Be 1
        $v.Failures[0].name | Should -BeExactly 'group 1 gave a result with no run record, so the run cannot be judged'
    }

    It 'counts a file that could not be read as a failure: <Kind>' -ForEach @(
        @{ Kind = 'unread'; Want = 'could not run: A.Tests.ps1' }
        @{ Kind = 'partial'; Want = 'some tests did not run, Pester stopped while it read A.Tests.ps1' }
        @{ Kind = 'setup'; Want = 'set-up or clean-up failed in A.Tests.ps1' }
    ) {
        $data = New-SfGroupData -Files $script:fa -Unread @([ordered]@{ name = $script:fa; kind = $Kind; why = @('boom') })
        $v = Measure-SfGroupResult -Group $data -Label 'group 1'
        $v.Failed | Should -Be 1
        $v.Failures[0].name | Should -BeExactly $Want
    }
}

Describe 'ConvertTo-SfGroupResult: what one group writes for the parent' {
    It 'writes a file whose container holds an error, though Pester says it Passed, as partial' {
        $err = [System.Management.Automation.ErrorRecord]::new([System.Exception]::new('thrown while read'), 'x', 'NotSpecified', $null)
        $container = [pscustomobject]@{ Item = 'C:\t\A.Tests.ps1'; Result = 'Passed'; ErrorRecord = @($err); FailedCount = 0; PassedCount = 2
            Duration = [timespan]::FromSeconds(2); DiscoveryDuration = [timespan]::FromSeconds(1) }
        $result = [pscustomobject]@{ PassedCount = 2; FailedCount = 0; SkippedCount = 0; Result = 'Passed'; FailedContainersCount = 0
            Failed = @(); FailedBlocks = @(); Containers = @($container) }
        $doc = ConvertTo-SfGroupResult -Result $result | ConvertTo-Json -Depth 6 | ConvertFrom-Json
        $doc.files[0].kind | Should -BeExactly 'partial'
        $doc.files[0].why | Should -Contain 'thrown while read'
        $doc.seconds[0].s | Should -Be 3
        $doc.run.result | Should -BeExactly 'Passed'
    }
}

Describe 'the run: groups in their own processes, and one verdict' {
    It 'passes when every group passes, and runs every file' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'B.Tests.ps1' = $script:passing; 'C.Tests.ps1' = $script:passing }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $dir, '-Groups', '2', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'), '-ShowTimings')
        $r.Text | Should -Match '3 passed, 0 failed'
        $r.Text | Should -Match 'in 2 groups at once'
        @([regex]::Matches($r.Text, '(?m)^sf-test-seconds \d+\.\d\d [ABC]\.Tests\.ps1$')).Count | Should -Be 3
        $r.ExitCode | Should -Be 0
    }

    It 'fails when one group fails, and names the failed test' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'B.Tests.ps1' = $script:failing }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $dir, '-Groups', '2', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $r.Text | Should -Match '1 passed, 1 failed'
        $r.Text | Should -Match 'FAIL b\.fails'
        $r.ExitCode | Should -Be 1
    }

    It 'fails when a group process ends with no result' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'B.Tests.ps1' = "[System.Environment]::Exit(7)`n$script:passing" }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $dir, '-Groups', '2', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $r.Text | Should -Match 'FAIL group \d \(1 files\) ended without a result'
        $r.ExitCode | Should -Be 1
    }

    It 'stops a group that does not finish in its time limit, and fails' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = "Describe 'slow' { It 'sleeps' { Start-Sleep -Seconds 120 } }" }
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $dir, '-Groups', '1', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'), '-TimeoutSeconds', '8')
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 60
        $r.Text | Should -Match 'did not finish in 8 s and was stopped'
        $r.ExitCode | Should -Be 1
    }

    It 'runs each group in its own process, and each test file in its own TestDrive' {
        $probe = 'Describe ''t'' { It ''writes its process and TestDrive'' { [System.IO.File]::WriteAllText((Join-Path ''{0}'' ([guid]::NewGuid().ToString(''n''))), "$PID $TestDrive"); 1 | Should -Be 1 } }'
        $out = Join-Path $TestDrive ('seen-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($out)
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $probe.Replace('{0}', $out); 'B.Tests.ps1' = $probe.Replace('{0}', $out) }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $dir, '-Groups', '2', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $r.ExitCode | Should -Be 0
        $seen = @(Get-ChildItem -LiteralPath $out -File | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) -split ' ', 2 })
        $seen.Count | Should -Be 4
        $seen[0] | Should -Match '^\d+$'
        $seen[0] | Should -Not -Be $seen[2]
        $seen[0] | Should -Not -Be ([string]$PID)
        $seen[1] | Should -Not -BeExactly $seen[3]
    }

    It 'the test runner sends a folder to the groups, and fails when a group fails' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'B.Tests.ps1' = $script:failing }
        $r = Invoke-SfTestTool -Path $script:runner -Arguments @('-TestsOnly', '-TestPath', $dir, '-Groups', '2')
        $r.Text | Should -Match 'in 2 groups at once'
        $r.ExitCode | Should -Be 1
    }

    It 'the test runner passes a folder whose groups all pass' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'B.Tests.ps1' = $script:passing }
        $r = Invoke-SfTestTool -Path $script:runner -Arguments @('-TestsOnly', '-TestPath', $dir, '-Groups', '2')
        $r.Text | Should -Match '2 passed, 0 failed'
        $r.ExitCode | Should -Be 0
    }
}

Describe 'the verdict of one group: only Passed passes (review of SF-TEST-PARALLEL-1)' {
    BeforeAll {
        function New-SfVerdictData {
            param([int]$Passed = 0, [int]$Skipped = 0, [string]$Run = 'Passed', [string[]]$Empty = @())
            [ordered]@{
                passed = $Passed; failed = 0; skipped = $Skipped; tests = @(); files = @(); blocks = @(); fileErrors = @(); seconds = @()
                run = [ordered]@{ result = $Run; failedContainers = 0 }; empty = $Empty
            } | ConvertTo-Json -Depth 6 | ConvertFrom-Json
        }
    }

    It 'fails a group whose result is <Run>, though it names no failed test' -ForEach @(
        @{ Run = 'NotRun' }
        @{ Run = 'Inconclusive' }
        @{ Run = '' }
    ) {
        $v = Measure-SfGroupResult -Group (New-SfVerdictData -Passed 1 -Run $Run) -Label 'group 1'
        $v.Failed | Should -Be 1
        $v.Failures[0].name | Should -Match '^group 1: Pester gave the result'
    }

    It 'fails each file that holds no test, though the group has passed tests and Pester says Passed' {
        $v = Measure-SfGroupResult -Group (New-SfVerdictData -Passed 3 -Empty @('C:\t\E.Tests.ps1', 'C:\t\F.Tests.ps1')) -Label 'group 2'
        $v.Failed | Should -Be 2
        @($v.Failures.name) | Should -Be @('holds no test, so it proves nothing: E.Tests.ps1', 'holds no test, so it proves nothing: F.Tests.ps1')
    }

    It 'ConvertTo-SfGroupResult lists a file with no test, and not a file with only a skipped test' {
        $c = {
            param($Item, $Total, $Result)
            [pscustomobject]@{ Item = $Item; Result = $Result; ErrorRecord = @(); FailedCount = 0; PassedCount = 0; TotalCount = $Total
                Duration = [timespan]::FromSeconds(1); DiscoveryDuration = [timespan]::Zero }
        }
        $result = [pscustomobject]@{ PassedCount = 1; FailedCount = 0; SkippedCount = 1; Result = 'Passed'; FailedContainersCount = 0; Failed = @(); FailedBlocks = @()
            Containers = @((& $c 'C:\t\E.Tests.ps1' 0 'NotRun'), (& $c 'C:\t\S.Tests.ps1' 1 'Skipped'), (& $c 'C:\t\A.Tests.ps1' 1 'Passed')) }
        $doc = ConvertTo-SfGroupResult -Result $result | ConvertTo-Json -Depth 6 | ConvertFrom-Json
        @($doc.empty) | Should -Be @('C:\t\E.Tests.ps1')
    }

    It 'passes a group whose only tests are skipped, or only inconclusive' {
        (Measure-SfGroupResult -Group (New-SfVerdictData -Skipped 1) -Label 'g').Failed | Should -Be 0
        (Measure-SfGroupResult -Group (New-SfVerdictData) -Label 'g').Failed | Should -Be 0
    }

    It 'a run: a file with no test fails <Note>; a skipped-only and an inconclusive-only file pass' -ForEach @(
        @{ Groups = '1'; Note = 'in a group with a passing file' }
        @{ Groups = '2'; Note = 'in a group of its own' }
    ) {
        $empty = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'E.Tests.ps1' = "Describe 'e' { }" }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $empty, '-Groups', $Groups, '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $r.Text | Should -Match 'FAIL holds no test, so it proves nothing: E\.Tests\.ps1'
        $r.ExitCode | Should -Be 1
        $quiet = New-SfTestSuite @{
            'A.Tests.ps1' = $script:passing
            'S.Tests.ps1' = "Describe 's' { It 'skips' -Skip { 1 } }"
            'I.Tests.ps1' = "Describe 'i' { It 'is inconclusive' { Set-ItResult -Inconclusive -Because 'a test of the runner' } }"
        }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $quiet, '-Groups', '3', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $r.Text | Should -Match 'in 3 groups at once'
        $r.ExitCode | Should -Be 0
    }
}

Describe 'a failed run prints each whole error (review of SF-TEST-PARALLEL-1)' {
    It 'Format-SfFailureDetail gives every line of each error, and each error output that is not empty' {
        $lines = Format-SfFailureDetail -Failures @(
            [pscustomobject]@{ name = 't1'; why = @('a'); detail = "a`nb`nc`nd`ne`nf`nat <ScriptBlock>, x.ps1: line 3" }
            [pscustomobject]@{ name = 't2'; why = @('none') }
        ) -Groups @(
            [pscustomobject]@{ Label = 'group 1 (2 files)'; Error = "boom`nagain" }
            [pscustomobject]@{ Label = 'group 2 (1 files)'; Error = '  ' }
        )
        ($lines -join "`n") | Should -BeExactly ((
                '---- The full error of: t1', '     a', '     b', '     c', '     d', '     e', '     f', '     at <ScriptBlock>, x.ps1: line 3',
                '---- The error output of group 1 (2 files):', '     boom', '     again') -join "`n")
    }

    It 'a run prints the sixth line of a failed test''s message, its stack trace, and the group''s error output' {
        $test = 'Describe ''d'' { It ''fails long'' { [Console]::Error.WriteLine(''err-marker-7''); throw "line one`nline two`nline three`nline four`nline five`nline six" } }'
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'D.Tests.ps1' = $test }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $dir, '-Groups', '2', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $r.ExitCode | Should -Be 1
        $r.Text | Should -Match '---- The full error of: d\.fails long'
        $r.Text | Should -Match '(?m)^\s+line six\s*$'
        $r.Text | Should -Match 'at <ScriptBlock>, .*D\.Tests\.ps1'
        $r.Text | Should -Match '---- The error output of group \d \(1 files\):'
        $r.Text | Should -Match 'err-marker-7'
    }

    It 'a run that passes prints no detail' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing }
        $r = Invoke-SfTestTool -Path $script:tool -Arguments @('-TestPath', $dir, '-Groups', '1', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $r.ExitCode | Should -Be 0
        $r.Text | Should -Not -Match '----'
    }
}

Describe 'Test-SfSameParent: the parent start time, read in another process (review of SF-TEST-PARALLEL-1)' {
    It 'is the same parent when the two reads are <What>' -ForEach @(
        @{ What = 'equal (Windows)'; Diff = 0 }
        @{ What = '0.4 ms apart (Linux)'; Diff = 3775 }
        @{ What = '2.8 ms apart, the other way (Linux)'; Diff = -27565 }
        @{ What = 'just under half a second apart'; Diff = 4999999 }
    ) {
        $start = 639328884698134919
        Test-SfSameParent -Expected $start -Actual ($start + $Diff) | Should -BeTrue
    }

    It 'is not the same parent when the two reads are <What>' -ForEach @(
        @{ What = 'half a second apart'; Diff = 5000000 }
        @{ What = 'a minute apart, the other way'; Diff = -600000000 }
    ) {
        $start = 639328884698134919
        Test-SfSameParent -Expected $start -Actual ($start + $Diff) | Should -BeFalse
    }
}

Describe 'no group runs on after its parent (review of SF-TEST-PARALLEL-1, AGENTS.md section 8)' {
    BeforeAll {
        function New-SfSleeperSuite {
            <# One test file that writes its process id to -Marker, then sleeps for 120 s. #>
            param([Parameter(Mandatory)][string]$Marker)
            New-SfTestSuite @{ 'Z.Tests.ps1' = "Describe 'z' { It 'sleeps' { [System.IO.File]::WriteAllText('$Marker', [string]`$PID); Start-Sleep -Seconds 120 } }" }
        }
        function Wait-SfTestMarker {
            <# The process id in -Marker, once it is there; at most 90 s. #>
            param([Parameter(Mandatory)][string]$Marker)
            $limit = [DateTime]::UtcNow.AddSeconds(90)
            while ([DateTime]::UtcNow -lt $limit) {
                if (Test-Path -LiteralPath $Marker) { $text = [System.IO.File]::ReadAllText($Marker); if ($text -match '^\d+$') { return [int]$text } }
                Start-Sleep -Milliseconds 250
            }
            throw 'The group did not start its test in 90 s.'
        }
        function Wait-SfTestProcessGone {
            <# True when the process -Id is gone within -Seconds. #>
            param([Parameter(Mandatory)][int]$Id, [int]$Seconds = 20)
            $limit = [DateTime]::UtcNow.AddSeconds($Seconds)
            while ([DateTime]::UtcNow -lt $limit) {
                if (-not (Get-Process -Id $Id -ErrorAction SilentlyContinue)) { return $true }
                Start-Sleep -Milliseconds 250
            }
            $false
        }
    }

    It 'a parent that is killed: its group stops itself' {
        $marker = Join-Path $TestDrive ('pid-' + [guid]::NewGuid().ToString('n'))
        $dir = New-SfSleeperSuite -Marker $marker
        $out = Join-Path $TestDrive ('out-' + [guid]::NewGuid().ToString('n'))
        $parent = Start-Process -FilePath ([System.Environment]::ProcessPath) -NoNewWindow -PassThru -RedirectStandardOutput "$out.txt" -RedirectStandardError "$out.err" -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-File', $script:tool, '-TestPath', $dir, '-Groups', '1', '-PesterVersion', $script:pesterVersion, '-TimingsFile', (Join-Path $TestDrive 'none.json'))
        $groupId = $null
        try {
            $groupId = Wait-SfTestMarker -Marker $marker
            $groupId | Should -Not -Be $parent.Id
            $parent.Kill()
            $null = $parent.WaitForExit(10000)
            Wait-SfTestProcessGone -Id $groupId | Should -BeTrue
        }
        finally {
            if (-not $parent.HasExited) { $parent.Kill($true) }
            if ($groupId) { Stop-Process -Id $groupId -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'a parent that is stopped (as Ctrl+C stops it): its finally stops the group' {
        $marker = Join-Path $TestDrive ('pid-' + [guid]::NewGuid().ToString('n'))
        $dir = New-SfSleeperSuite -Marker $marker
        # The tool runs in a runspace of this process, so this process stays
        # alive and the group's own watch of its parent does not fire: only
        # the finally of the tool can stop the group here.
        $ps = [powershell]::Create()
        $null = $ps.AddCommand($script:tool).AddParameter('TestPath', $dir).AddParameter('Groups', 1).AddParameter('PesterVersion', $script:pesterVersion).AddParameter('TimingsFile', (Join-Path $TestDrive 'none.json'))
        $handle = $ps.BeginInvoke()
        $groupId = $null
        try {
            $groupId = Wait-SfTestMarker -Marker $marker
            $groupId | Should -Not -Be $PID
            # The stop lands between two short waits: it never waits for the
            # group's 120 s sleep to end.
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            $ps.Stop()
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 15
            Wait-SfTestProcessGone -Id $groupId -Seconds 5 | Should -BeTrue
            (Get-Process -Id $PID) | Should -Not -BeNullOrEmpty
        }
        finally {
            if (-not $handle.IsCompleted) { $ps.Stop() }
            $ps.Dispose()
            if ($groupId) { Stop-Process -Id $groupId -Force -ErrorAction SilentlyContinue }
        }
    }
}

Describe 'the shares: one part of the test files for each CI job (SF-CI-SHARD-1)' {
    BeforeAll {
        function Get-SfRealWeights {
            <# The weights of this repository's own test files, as a run makes them. #>
            $root = Join-Path $script:repoRoot 'tests' 'unit'
            $sizes = @{}
            foreach ($f in Get-ChildItem -LiteralPath $root -Filter '*.Tests.ps1' -Recurse -File) { $sizes[(Get-SfTestKey -Root $root -File $f.FullName)] = Get-SfTestFileSize -Path $f.FullName }
            Get-SfTestWeights -Sizes $sizes -Measured (Read-SfTestTimings -Path (Join-Path $script:repoRoot 'tests' 'test-timings.json'))
        }
        function Invoke-SfShare {
            <# One share of a folder, run by the tool in its own process. #>
            param([string]$Dir, [int]$Shard, [int]$Count, [string]$Report, [string[]]$More = @())
            $timings = Join-Path $TestDrive 'none.json'
            $list = @('-TestPath', $Dir, '-Groups', '1', '-PesterVersion', $script:pesterVersion, '-TimingsFile', $timings, '-Shard', "$Shard", '-ShardCount', "$Count", '-ShowTimings') + $More
            if ($Report) { $list += @('-ShardReport', $Report) }
            Invoke-SfTestTool -Path $script:tool -Arguments $list
        }
    }

    It 'puts every test file of this repository in exactly one of <_> shares, and leaves no share empty' -ForEach (1..8) {
        $weights = Get-SfRealWeights
        [string[]]$want = @($weights.Keys); [Array]::Sort($want, [System.StringComparer]::Ordinal)
        $want.Count | Should -BeGreaterOrEqual 70
        $shares = Split-SfTestGroups -Weights $weights -Count $_ -FirstWeight (Get-SfGatesWeight -ByTime $true)
        $shares.Count | Should -Be $_
        [string[]]$got = @($shares | ForEach-Object { $_ }); [Array]::Sort($got, [System.StringComparer]::Ordinal)
        $got | Should -Be $want
        @($shares | Where-Object { @($_).Count -eq 0 }).Count | Should -Be 0
    }

    It 'gives the first share less of the tests, by the weight of the gates' {
        $weights = @{}
        foreach ($n in 1..12) { $weights["f$n"] = 10 }
        $shares = Split-SfTestGroups -Weights $weights -Count 3 -FirstWeight 30
        @($shares | ForEach-Object { @($_).Count }) | Should -Be @(2, 5, 5)
    }

    It 'gives the gates a weight when the split is by time, and none when it is by size' {
        Get-SfGatesWeight -ByTime $true | Should -BeGreaterThan 0
        Get-SfGatesWeight -ByTime $false | Should -Be 0
    }

    It 'gives share 1 of 7 so few tests that it ends with the others, though the analyzer makes them 1.5 times slower' {
        # SF-CI-FAST-TIMES-1: with 60 s for the gates, share 1 took 297 s in CI
        # and no other job more than 211 s. 645 files of 5 s are the 3225 s of
        # all the files on 2026-12-28.
        $weights = @{}
        foreach ($n in 1..645) { $weights["f$n"] = 5000 }
        $shares = Split-SfTestGroups -Weights $weights -Count 7 -FirstWeight (Get-SfGatesWeight -ByTime $true)
        $counts = @($shares | ForEach-Object { @($_).Count })
        $counts[0] | Should -BeGreaterThan 40
        ($counts[0] * 1.5) | Should -BeLessOrEqual ($counts[1..6] | Measure-Object -Minimum).Minimum
    }

    It 'runs each file in one share, every share in its own process with the same split id, and each passed share reports' {
        $files = @{}
        foreach ($n in 1..7) { $files["F$n.Tests.ps1"] = $script:passing + (' ' * $n) }
        $dir = New-SfTestSuite $files
        $report = Join-Path $TestDrive ('report-' + [guid]::NewGuid().ToString('n'))
        [System.IO.File]::WriteAllText($report, "kept=1`n")
        $ran = foreach ($n in 1..3) {
            $r = Invoke-SfShare -Dir $dir -Shard $n -Count 3 -Report $report
            $r.ExitCode | Should -Be 0
            [regex]::Matches($r.Text, '(?m)^sf-test-seconds \S+ (\S+)$') | ForEach-Object { $_.Groups[1].Value }
        }
        @($ran | Sort-Object) | Should -Be @($files.Keys | Sort-Object)
        $lines = @([System.IO.File]::ReadAllLines($report))
        $lines.Count | Should -Be 4
        $lines[0] | Should -BeExactly 'kept=1'
        $id = [regex]::Match($lines[1], 'split ([0-9a-f]{12}),').Groups[1].Value
        $id | Should -Not -BeNullOrEmpty
        $lines[1..3] | Should -Be @("share_1=share 1 of 3, split $id, files 3 of 7", "share_2=share 2 of 3, split $id, files 2 of 7", "share_3=share 3 of 3, split $id, files 2 of 7")
    }

    It 'takes the gates weight in a run by time: share 1 gets no file that another share can take' {
        # Two files of 1 ms: with the gates in share 1, both go to share 2.
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'B.Tests.ps1' = $script:passing }
        $timings = Join-Path $TestDrive 'two.json'
        [System.IO.File]::WriteAllText($timings, '{"seconds":{"A.Tests.ps1":0.001,"B.Tests.ps1":0.001}}')
        $common = @('-TestPath', $dir, '-Groups', '1', '-PesterVersion', $script:pesterVersion, '-TimingsFile', $timings, '-ShardCount', '2')
        $r = Invoke-SfTestTool -Path $script:tool -Arguments ($common + @('-Shard', '2'))
        $r.Text | Should -Match 'Share 2 of 2 \(split [0-9a-f]{12}\): 2 of 2 test files\.'
        $r.ExitCode | Should -Be 0
        $report = Join-Path $TestDrive ('report-' + [guid]::NewGuid().ToString('n'))
        $r = Invoke-SfTestTool -Path $script:tool -Arguments ($common + @('-Shard', '1', '-GatesRan', '-ShardReport', $report))
        $r.Text | Should -Match 'This share ran the gates only\.'
        $r.ExitCode | Should -Be 0
        [System.IO.File]::ReadAllText($report) | Should -Match '^share_1=share 1 of 2, split [0-9a-f]{12}, files 0 of 2\n$'
        # With no gates, the same share ran nothing at all.
        $r = Invoke-SfTestTool -Path $script:tool -Arguments ($common + @('-Shard', '1'))
        $r.Text | Should -Match 'FAIL share 1 of 2 has no test file'
        $r.ExitCode | Should -Be 1
    }

    It 'fails a share with no file that is not the gates share, and it does not report' {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing }
        $report = Join-Path $TestDrive ('report-' + [guid]::NewGuid().ToString('n'))
        $r = Invoke-SfShare -Dir $dir -Shard 2 -Count 2 -Report $report -More @('-GatesRan')
        $r.Text | Should -Match 'FAIL share 2 of 2 has no test file'
        $r.ExitCode | Should -Be 1
        Test-Path -LiteralPath $report | Should -BeFalse
    }

    It 'a share with a failed test fails, and does not report' {
        $dir = New-SfTestSuite @{ 'B.Tests.ps1' = $script:failing }
        $report = Join-Path $TestDrive ('report-' + [guid]::NewGuid().ToString('n'))
        $r = Invoke-SfShare -Dir $dir -Shard 1 -Count 1 -Report $report
        $r.ExitCode | Should -Be 1
        Test-Path -LiteralPath $report | Should -BeFalse
    }

    It 'the <Tool> stops on <What>' -ForEach @(
        foreach ($t in 'tool', 'runner') {
            @{ Tool = $t; What = 'a share with no count'; More = @('-Shard', '1'); Want = 'Give -Shard and -ShardCount together'; OneFile = $true }
            @{ Tool = $t; What = 'a count with no share'; More = @('-ShardCount', '2'); Want = 'Give -Shard and -ShardCount together'; OneFile = $true }
            @{ Tool = $t; What = 'a share past the count'; More = @('-Shard', '3', '-ShardCount', '2'); Want = 'There is no share 3 of 2' }
            @{ Tool = $t; What = 'a report with no share'; More = @('-ShardReport', 'x'); Want = 'Give -ShardReport only with -Shard'; OneFile = $true }
            @{ Tool = $t; What = 'a share of one file'; More = @('-Shard', '1', '-ShardCount', '1'); Want = 'one file has no shares'; OneFile = $true }
        }
    ) {
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing }
        $path = if ($OneFile) { Join-Path $dir 'A.Tests.ps1' } else { $dir }
        [string[]]$first = if ($Tool -eq 'tool') { @('-PesterVersion', $script:pesterVersion) } else { @('-TestsOnly') }
        $file = if ($Tool -eq 'tool') { $script:tool } else { $script:runner }
        $r = Invoke-SfTestTool -Path $file -Arguments ($first + @('-TestPath', $path, '-Groups', '1') + $More)
        $r.ExitCode | Should -Not -Be 0
        $r.Text | Should -Match $Want
        $r.Text | Should -Not -Match '\d+ passed'
    }

    It 'the test runner runs the analyzer in share 1 only: share <Shard>, analyzer <Want>' -ForEach @(
        @{ Shard = 1; Want = $true }
        @{ Shard = 2; Want = $false }
    ) {
        # A copy of the two tools in a repository of its own, whose analyzer
        # finds an error: a share that runs the analyzer fails on it.
        $root = Join-Path $TestDrive ('repo-' + [guid]::NewGuid().ToString('n'))
        foreach ($d in 'tools', 'src', 'tests') { $null = [System.IO.Directory]::CreateDirectory((Join-Path $root $d)) }
        foreach ($t in $script:tool, $script:runner) { Copy-Item -LiteralPath $t -Destination (Join-Path $root 'tools') }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot 'PSScriptAnalyzerSettings.psd1') -Destination $root
        [System.IO.File]::WriteAllText((Join-Path $root 'src' 'bad.ps1'), 'function Get-X { param([string]$Password, [string]$UserName) ConvertTo-SecureString -String "x" -AsPlainText -Force }')
        $dir = New-SfTestSuite @{ 'A.Tests.ps1' = $script:passing; 'B.Tests.ps1' = $script:passing }
        $report = Join-Path $TestDrive ('report-' + [guid]::NewGuid().ToString('n'))
        $r = Invoke-SfTestTool -Path (Join-Path $root 'tools' 'Invoke-SfTests.ps1') -Arguments @('-NoJs', '-TestPath', $dir, '-Groups', '1', '-Shard', "$Shard", '-ShardCount', '2', '-ShardReport', $report)
        if ($Want) {
            $r.Text | Should -Match 'PSScriptAnalyzer error\(s\)'
            $r.ExitCode | Should -Not -Be 0
            Test-Path -LiteralPath $report | Should -BeFalse
        }
        else {
            $r.Text | Should -Not -Match 'PSScriptAnalyzer'
            $r.Text | Should -Match '1 passed, 0 failed'
            $r.ExitCode | Should -Be 0
            [System.IO.File]::ReadAllText($report) | Should -Match '^share_2=share 2 of 2, '
        }
    }
}

Describe 'Update-SfTestTimings: the timings file, from the lines a run writes' {
    It 'reads each "sf-test-seconds" line, wherever it starts, and keeps the larger time of a file named twice' {
        $text = "2026-12-14T10:00:00Z sf-test-seconds 1.50 A.Tests.ps1`nnoise`nsf-test-seconds 2.25 sub/B.Tests.ps1`nsf-test-seconds 0.75 A.Tests.ps1`n"
        $t = Get-SfTimingLines -Text $text
        $t.Count | Should -Be 2
        $t['A.Tests.ps1'] | Should -Be 1.5
        $t['sub/B.Tests.ps1'] | Should -Be 2.25
    }

    It 'gives a new time to a measured file, keeps the old time of a file not measured, and drops a file that is gone' {
        $m = Merge-SfTestTimings -Old @{ 'A.Tests.ps1' = 9.0; 'B.Tests.ps1' = 4.0; 'Gone.Tests.ps1' = 3.0 } -Measured @{ 'A.Tests.ps1' = 1.26 } -Present @('B.Tests.ps1', 'A.Tests.ps1', 'C.Tests.ps1')
        @($m.Keys) | Should -Be @('A.Tests.ps1', 'B.Tests.ps1')
        $m['A.Tests.ps1'] | Should -Be 1.3
        $m['B.Tests.ps1'] | Should -Be 4.0
    }

    It 'writes the file from a saved output, in ordinal order, and the runner reads it back' {
        $root = Join-Path $TestDrive 'troot'
        $null = [System.IO.Directory]::CreateDirectory($root)
        # Ordinal order puts 'B' before 'a', and 'a' before 'c'; a culture sort
        # puts 'B' after 'a'.
        foreach ($n in 'c.Tests.ps1', 'B.Tests.ps1', 'a.Tests.ps1') { [System.IO.File]::WriteAllText((Join-Path $root $n), '') }
        $log = Join-Path $TestDrive 'run.log'
        [System.IO.File]::WriteAllText($log, "sf-test-seconds 3.00 c.Tests.ps1`nsf-test-seconds 1.00 B.Tests.ps1`nsf-test-seconds 2.00 a.Tests.ps1`n")
        $outFile = Join-Path $TestDrive 'timings.json'
        $r = Invoke-SfTestTool -Path $script:timingsTool -Arguments @('-LogPath', $log, '-TestRoot', $root, '-OutPath', $outFile)
        $r.ExitCode | Should -Be 0
        $text = [System.IO.File]::ReadAllText($outFile)
        $text.IndexOf('"B.Tests.ps1"') | Should -BeLessThan $text.IndexOf('"a.Tests.ps1"')
        $text.IndexOf('"a.Tests.ps1"') | Should -BeLessThan $text.IndexOf('"c.Tests.ps1"')
        $text | Should -Not -Match "`r"
        $t = Read-SfTestTimings -Path $outFile
        $t['c.Tests.ps1'] | Should -Be 3000
        $t['B.Tests.ps1'] | Should -Be 1000
    }

    It 'stops when the output names no test file time' {
        $log = Join-Path $TestDrive 'empty.log'
        [System.IO.File]::WriteAllText($log, "nothing here`n")
        $r = Invoke-SfTestTool -Path $script:timingsTool -Arguments @('-LogPath', $log, '-OutPath', (Join-Path $TestDrive 'never.json'))
        $r.ExitCode | Should -Not -Be 0
        Test-Path (Join-Path $TestDrive 'never.json') | Should -BeFalse
    }
}
