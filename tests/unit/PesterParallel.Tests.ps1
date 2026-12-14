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

Describe 'Get-SfDefaultTestGroups: half the processors, at least 1, at most 6 on a PC' {
    It '<Processors> processors, CI <OnCi>: <Want> groups' -ForEach @(
        @{ Processors = 16; OnCi = $false; Want = 6 }
        @{ Processors = 8; OnCi = $false; Want = 4 }
        @{ Processors = 3; OnCi = $false; Want = 1 }
        @{ Processors = 1; OnCi = $false; Want = 1 }
        @{ Processors = 16; OnCi = $true; Want = 8 }
        @{ Processors = 4; OnCi = $true; Want = 2 }
        @{ Processors = 128; OnCi = $true; Want = 32 }
    ) {
        Get-SfDefaultTestGroups -Processors $Processors -OnCi $OnCi | Should -Be $Want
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
            param([string[]]$Files, [int]$Passed = 1, [int]$Failed = 0, [string]$Run = 'Passed', [int]$FailedContainers = 0, [object[]]$Tests = @(), [object[]]$Unread = @(), [switch]$NoRun)
            $doc = [ordered]@{
                passed = $Passed; failed = $Failed; skipped = 0
                tests = $Tests; files = $Unread; blocks = @(); fileErrors = @()
                seconds = @($Files | ForEach-Object { [ordered]@{ file = $_; s = 1.5 } })
            }
            if (-not $NoRun) { $doc.run = [ordered]@{ result = $Run; failedContainers = $FailedContainers } }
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
