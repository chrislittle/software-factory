#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-FAST-TIMES-1: tools/Update-SfTestTimings.ps1 makes the times of the
# split from the logs of several CI runs, so that one slow GitHub machine
# cannot spoil them. The logs here are made up, in the form that the real logs
# had on 2026-12-26. The other rules of the tool are in PesterParallel.Tests.ps1
# and PesterParallelParts.Tests.ps1.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:timingsTool = Join-Path $script:repoRoot 'tools' 'Update-SfTestTimings.ps1'
    . (Join-Path $script:repoRoot 'tools' 'Invoke-SfPesterParallel.ps1')
    . $script:timingsTool

    function Get-SfFakeLog {
        <#
        .SYNOPSIS
            The log of one job. -Times gives the seconds by what stands after
            them in the line; a name with a tab is a block of a file.
        #>
        param(
            [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.IDictionary]$Times,
            [string]$System = 'Linux', [string]$Share = '1 of 1', [string]$Commit = ('a' * 40), [string]$Split = '0123456789ab'
        )
        $os = @{ Linux = 'Ubuntu'; Windows = 'Microsoft Windows Server 2025'; Mac = 'macOS' }[$System]
        $lines = @(
            '##[group]Operating System', $os, '##[endgroup]'
            '[command]/usr/bin/git log -1 --format=%H', $Commit
            "Share $Share (split $Split): 3 of 9 test files."
            foreach ($key in $Times.Keys) {
                $file, $block = $key -split "`t"
                $s = ([double]$Times[$key]).ToString('0.00', [System.Globalization.CultureInfo]::InvariantCulture)
                if ($block) { "sf-block-seconds $s $file $block" } else { "sf-test-seconds $s $file" }
            }
            'Post job cleanup.'
        )
        (@($lines | Where-Object { $_ } | ForEach-Object { "2026-12-26T10:00:00.1234567Z $_" }) -join "`r`n") + "`r`n"
    }

    function New-SfRunFolder {
        <# The folder of one run: -Logs gives the text of each log by its file name. #>
        param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$Run, [Parameter(Mandatory)][hashtable]$Logs)
        $dir = Join-Path $Root $Run
        $null = [System.IO.Directory]::CreateDirectory($dir)
        foreach ($name in $Logs.Keys) { [System.IO.File]::WriteAllText((Join-Path $dir $name), $Logs[$name]) }
        $dir
    }

    function New-SfSuiteFolder {
        <# A place for one test: a test folder with the named files, each with two blocks, and the path of the timings file. #>
        param([Parameter(Mandatory)][string[]]$Files)
        $top = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $tests = Join-Path $top 'tests'
        $null = [System.IO.Directory]::CreateDirectory($tests)
        foreach ($file in $Files) { [System.IO.File]::WriteAllText((Join-Path $tests $file), "Describe 'one' { It 'a' { } }`nDescribe 'two' { It 'b' { } }`n") }
        [pscustomobject]@{ Top = $top; Tests = $tests; Out = (Join-Path $top 'timings.json') }
    }

    function Invoke-SfTimings {
        <# Runs the tool here. Data is the file it wrote, and Text what it said. #>
        param([Parameter(Mandatory)]$Suite, [Parameter(Mandatory)][hashtable]$With)
        $said = & $script:timingsTool @With -TestRoot $Suite.Tests -OutPath $Suite.Out 6>&1
        [pscustomobject]@{ Text = (@($said | ForEach-Object { [string]$_ }) -join "`n"); Data = ([System.IO.File]::ReadAllText($Suite.Out) | ConvertFrom-Json) }
    }

    function New-SfRuns {
        <#
        .SYNOPSIS
            One folder for each run, with one Linux and one Windows log. -Linux
            and -Windows give the times of each run in order. An entry of $null
            is a run with no log of that system.
        #>
        param([Parameter(Mandatory)]$Suite, [Parameter(Mandatory)][object[]]$Linux, [Parameter(Mandatory)][object[]]$Windows)
        for ($i = 0; $i -lt $Linux.Count; $i++) {
            $commit = [string][char](97 + $i) * 40
            $logs = @{}
            if ($Linux[$i]) { $logs['1.log'] = Get-SfFakeLog -Times $Linux[$i] -Commit $commit }
            if ($Windows[$i]) { $logs['2.log'] = Get-SfFakeLog -Times $Windows[$i] -System Windows -Commit $commit }
            New-SfRunFolder -Root $Suite.Top -Run "10$($i + 1)" -Logs $logs
        }
    }
}

Describe 'Read-SfShareLog: what a log says about itself' {
    It 'reads the system, the share, the split, the commit and the times of <System>' -ForEach @(@{ System = 'Linux' }, @{ System = 'Windows' }) {
        $log = Read-SfShareLog -Name 'x' -Text (Get-SfFakeLog -System $System -Share '3 of 4' -Times ([ordered]@{ 'A.Tests.ps1' = 2; "A.Tests.ps1`tone two" = 1.5; 'H.Tests.ps1 (part 1 of 2)' = 9 }))
        $log.System | Should -BeExactly $System
        $log.Share | Should -BeExactly '3 of 4'
        $log.Split | Should -BeExactly '0123456789ab'
        $log.Commit | Should -BeExactly ('a' * 40)
        $log.Parts | Should -BeTrue
        $log.Times.Count | Should -Be 2
        $log.Times['A.Tests.ps1'] | Should -Be 2
        $log.Times["A.Tests.ps1`tone two"] | Should -Be 1.5
    }

    It 'leaves empty what a log does not say, or says two times' {
        $none = Read-SfShareLog -Name 'x' -Text "sf-test-seconds 1.00 A.Tests.ps1`n"
        $none.System, $none.Share, $none.Commit, $none.Split | Should -Be @('', '', '', '')
        $none.Parts | Should -BeFalse
        $two = Read-SfShareLog -Name 'x' -Text ((Get-SfFakeLog -Times @{}) + (Get-SfFakeLog -Times @{}))
        $two.System, $two.Share, $two.Commit | Should -Be @('', '', '')
        $two.Shares | Should -Be 2
        (Read-SfShareLog -Name 'x' -Text (Get-SfFakeLog -System Mac -Times @{})).System | Should -BeExactly ''
    }
}

Describe 'Get-SfLowerMedian: the middle value, the lower one for an even count' {
    It '<Values>: <Want>' -ForEach @(
        @{ Values = @(7.0); Want = 7 }
        @{ Values = @(80.0, 10.0); Want = 10 }
        @{ Values = @(80.0, 10.0, 12.0); Want = 12 }
        @{ Values = @(80.0, 9.0, 90.0, 11.0); Want = 11 }
    ) {
        Get-SfLowerMedian -Values $Values | Should -Be $Want
    }
}

Describe 'the times of several runs: one slow machine cannot spoil them' {
    It 'writes the median of the runs for each system, then the larger of the two systems' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'B.Tests.ps1'
        # A is slower on Linux, and B on Windows. The mean, the largest and the
        # median of all six values are each another number.
        $runs = New-SfRuns -Suite $suite -Linux @{ 'A.Tests.ps1' = 20; 'B.Tests.ps1' = 5 }, @{ 'A.Tests.ps1' = 35; 'B.Tests.ps1' = 6 }, @{ 'A.Tests.ps1' = 22; 'B.Tests.ps1' = 9 } `
            -Windows @{ 'A.Tests.ps1' = 10; 'B.Tests.ps1' = 15 }, @{ 'A.Tests.ps1' = 11; 'B.Tests.ps1' = 12 }, @{ 'A.Tests.ps1' = 19; 'B.Tests.ps1' = 14 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = $runs }
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 22
        $r.Data.seconds.'B.Tests.ps1' | Should -Be 14
        $r.Text | Should -Not -Match 'WARNING'
        $r.Text | Should -Match 'Linux: each time is the median of 3 runs\.\n'
        $r.Data.source | Should -BeExactly 'the median of the CI runs 101, 102, 103 for each system (the lower middle one for an even count), then the larger of Linux and Windows'
    }

    It 'leaves out a slow machine, names it, and writes the times that the other runs give alone' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'B.Tests.ps1'
        $linux = @{ 'A.Tests.ps1' = 10; 'B.Tests.ps1' = 4 }, @{ 'A.Tests.ps1' = 12; 'B.Tests.ps1' = 5 }, @{ 'A.Tests.ps1' = 14; 'B.Tests.ps1' = 6 }
        $windows = @{ 'A.Tests.ps1' = 15; 'B.Tests.ps1' = 7 }, @{ 'A.Tests.ps1' = 120; 'B.Tests.ps1' = 56 }, @{ 'A.Tests.ps1' = 17; 'B.Tests.ps1' = 8 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $linux -Windows $windows); Source = 'a test' }
        # The median of all three would be 17 and 8.
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 15
        $r.Data.seconds.'B.Tests.ps1' | Should -Be 7
        $r.Text | Should -Match 'WARNING Windows share 1 of 1 of run 102 took 8\.0 times as long as the same tests in the other runs: a slow machine\. Its times are left out\.'
        ([regex]::Matches($r.Text, 'slow machine\.')).Count | Should -Be 1
        $r.Text | Should -Match 'WARNING The Windows times rest on 2 runs, so two slow machines cannot be found\. Give 3 runs or more\.'
        $r.Text | Should -Not -Match 'The Linux times rest'
        $r.Data.source | Should -Match '^a test; the median of the CI runs 101, 102, 103 for .*; left out as slow machines: Windows share 1 of 1 of run 102$'
    }

    It 'finds two slow machines among three runs' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux @{ 'A.Tests.ps1' = 80 }, @{ 'A.Tests.ps1' = 10 }, @{ 'A.Tests.ps1' = 60 } -Windows @{ 'A.Tests.ps1' = 5 }, @{ 'A.Tests.ps1' = 6 }, @{ 'A.Tests.ps1' = 7 }) }
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 10
        $r.Text | Should -Match 'Linux share 1 of 1 of run 101 took 8\.0 times'
        $r.Text | Should -Match 'Linux share 1 of 1 of run 103 took 6\.0 times'
        $r.Text | Should -Not -Match 'faster than'
        $r.Text | Should -Match 'WARNING The Linux times rest on 1 run, so a slow machine cannot be found\. Give 3 runs or more\.'
        $r.Text | Should -Not -Match 'The Windows times rest'
    }

    It 'says it when most machines were slow, because then it cannot find them' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $quick = @{ 'A.Tests.ps1' = 5 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux @{ 'A.Tests.ps1' = 80 }, @{ 'A.Tests.ps1' = 80 }, @{ 'A.Tests.ps1' = 80 }, @{ 'A.Tests.ps1' = 10 } -Windows $quick, $quick, $quick, $quick) }
        $r.Text | Should -Match 'WARNING Linux share 1 of 1 of run 104 was over 3 times faster than the same tests in most runs\. Most of those machines were slow, or the tests became faster\.'
        ([regex]::Matches($r.Text, 'faster than')).Count | Should -Be 1
    }

    It 'a job counts up to 3 times as long as the others: <Slow> of 10 s, left out: <Left>' -ForEach @(@{ Slow = 29.9; Left = $false }, @{ Slow = 30; Left = $true }) {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux @{ 'A.Tests.ps1' = 10 }, @{ 'A.Tests.ps1' = 10 }, @{ 'A.Tests.ps1' = $Slow } -Windows @{ 'A.Tests.ps1' = 5 }, @{ 'A.Tests.ps1' = 5 }, @{ 'A.Tests.ps1' = 5 }) }
        ($r.Text -match 'slow machine\.') | Should -Be $Left
    }

    It 'one test that became slower does not make its machine slow, and its new time does not hide the others' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'B.Tests.ps1', 'C.Tests.ps1'
        $old = @{ 'A.Tests.ps1' = 10; 'B.Tests.ps1' = 20; 'C.Tests.ps1' = 30 }
        $new = @{ 'A.Tests.ps1' = 500; 'B.Tests.ps1' = 21; 'C.Tests.ps1' = 31 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $old, $new, $new -Windows $old, $new, $new) }
        $r.Text | Should -Not -Match 'WARNING'
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 500
        $r.Data.seconds.'B.Tests.ps1' | Should -Be 21
    }

    It 'compares a job with its own system only' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux @{ 'A.Tests.ps1' = 10 }, @{ 'A.Tests.ps1' = 10 }, @{ 'A.Tests.ps1' = 10 } -Windows @{ 'A.Tests.ps1' = 90 }, @{ 'A.Tests.ps1' = 90 }, @{ 'A.Tests.ps1' = 90 }) }
        $r.Text | Should -Not -Match 'WARNING'
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 90
    }

    It 'does not read a slow machine from tests of under 1 s' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'B.Tests.ps1', 'C.Tests.ps1'
        $usual = @{ 'A.Tests.ps1' = 0.1; 'B.Tests.ps1' = 0.2; 'C.Tests.ps1' = 10 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $usual, $usual, @{ 'A.Tests.ps1' = 0.9; 'B.Tests.ps1' = 0.9; 'C.Tests.ps1' = 11 } -Windows $usual, $usual, $usual) }
        $r.Text | Should -Not -Match 'WARNING'
    }

    It 'gives a file that only newer runs have the median of those runs, and names it as the least' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'New.Tests.ps1'
        $old = @{ 'A.Tests.ps1' = 10 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $old, $old, @{ 'A.Tests.ps1' = 10; 'New.Tests.ps1' = 33 } -Windows $old, @{ 'A.Tests.ps1' = 10; 'New.Tests.ps1' = 21 }, @{ 'A.Tests.ps1' = 10; 'New.Tests.ps1' = 20 }) }
        $r.Data.seconds.'New.Tests.ps1' | Should -Be 33
        $r.Text | Should -Match 'Linux: each time is the median of 1 to 3 runs\.\n'
        $r.Text | Should -Match 'WARNING The Linux times of these rest on 1 run, so a slow machine cannot be found there: New\.Tests\.ps1\.'
        $r.Text | Should -Match 'Windows: each time is the median of 2 to 3 runs\. The least: New\.Tests\.ps1\.'
    }

    It 'gives no time from a slow machine to a file that nothing else ran, and names the file' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'New.Tests.ps1'
        [System.IO.File]::WriteAllText($suite.Out, '{"seconds":{"A.Tests.ps1":1,"New.Tests.ps1":3}}')
        $old = @{ 'A.Tests.ps1' = 10 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $old, $old, $old -Windows $old, $old, @{ 'A.Tests.ps1' = 80; 'New.Tests.ps1' = 160 }) }
        $r.Data.seconds.'New.Tests.ps1' | Should -Be 3
        $r.Text | Should -Match 'WARNING The Windows logs that count have no time for 1 test files or parts: New\.Tests\.ps1\.'
        $r.Text | Should -Match 'WARNING The Linux logs that count have no time for 1 test files or parts: New\.Tests\.ps1\.'
    }

    It 'names a file that one system has no time for, though the other has' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'B.Tests.ps1'
        $all = @{ 'A.Tests.ps1' = 10; 'B.Tests.ps1' = 9 }
        $less = @{ 'A.Tests.ps1' = 10 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $all, $all, $all -Windows $less, $less, $less) }
        $r.Text | Should -Match 'WARNING The Windows logs that count have no time for 1 test files or parts: B\.Tests\.ps1\.'
        $r.Text | Should -Not -Match 'The Linux logs that count'
    }

    It 'gives a file that the runs cut in different ways the sum of the medians of its blocks' {
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1'
        $cut = [ordered]@{ 'H.Tests.ps1 (part 1 of 2)' = 90; "H.Tests.ps1`tone" = 80; 'H.Tests.ps1 (part 2 of 2)' = 50; "H.Tests.ps1`ttwo" = 40 }
        $whole = [ordered]@{ 'H.Tests.ps1' = 300; "H.Tests.ps1`tone" = 90; "H.Tests.ps1`ttwo" = 50; "H.Tests.ps1`tgone" = 9 }
        $other = [ordered]@{ 'H.Tests.ps1 (part 1 of 1)' = 200; "H.Tests.ps1`tone" = 70; "H.Tests.ps1`ttwo" = 60 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $cut, $whole, $other -Windows $cut, $whole, $other) }
        $r.Data.blocks.'H.Tests.ps1'.one | Should -Be 80
        $r.Data.blocks.'H.Tests.ps1'.two | Should -Be 50
        $r.Data.seconds.'H.Tests.ps1' | Should -Be 130
        # The block that is gone, and the one run of the whole file, are no
        # reason to say that the times rest on one run.
        $r.Text | Should -Match 'Linux: each time is the median of 3 runs\.'
    }

    It 'says for one run alone that no slow machine can be found, and still writes' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = @(New-SfRuns -Suite $suite -Linux @{ 'A.Tests.ps1' = 80 } -Windows @{ 'A.Tests.ps1' = 9 }) }
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 80
        $r.Text | Should -Match 'WARNING The Linux times rest on 1 run, so a slow machine cannot be found\. Give 3 runs or more\.'
        $r.Text | Should -Match 'WARNING The Windows times rest on 1 run, '
        $r.Text | Should -Not -Match 'times of these'
    }

    It 'names a share, a system and a share with no time that a run does not have' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'B.Tests.ps1'
        $one = New-SfRunFolder -Root $suite.Top -Run '201' -Logs @{
            'a.log' = Get-SfFakeLog -Share '1 of 3' -Times @{ 'A.Tests.ps1' = 5 }
            'b.log' = Get-SfFakeLog -Share '3 of 3' -Times @{}
            'node.log' = "2026-12-26T10:00:00Z node tests`n"
        }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = $one }
        $r.Text | Should -Match 'WARNING Run 201 has no log of Linux share 2 of 3\.'
        $r.Text | Should -Match 'WARNING Run 201 has no log of Windows\.'
        $r.Text | Should -Match 'WARNING Linux share 3 of 3 of run 201 has no time in its log\.'
        $r.Data.source | Should -Match 'then the larger of Linux$'
    }
}

Describe 'the review of the several runs (SF-CI-FAST-TIMES-1)' {
    BeforeAll {
        $script:quick = @{ 'A.Tests.ps1' = 5 }
    }

    It 'keeps two logs apart whose names differ only in case: the slow one is <Slow>' -ForEach @(@{ Slow = 'a.log'; Usual = 'A.log' }, @{ Slow = 'A.log'; Usual = 'a.log' }) {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'B.Tests.ps1'
        $runs = @(foreach ($n in 1..3) {
                $commit = [string]$n * 40
                $times = if ($n -eq 1) { 100, 10 } else { 10, 10 }
                New-SfRunFolder -Root $suite.Top -Run "10$n" -Logs ([hashtable]::new(@{
                            $Slow = Get-SfFakeLog -Share '1 of 2' -Commit $commit -Times @{ 'A.Tests.ps1' = $times[0] }
                        }, [System.StringComparer]::Ordinal))
                [System.IO.File]::WriteAllText((Join-Path $suite.Top "10$n" $(if ($n -eq 1) { $Usual } else { 'z.log' })), (Get-SfFakeLog -Share '2 of 2' -Commit $commit -Times @{ 'B.Tests.ps1' = $times[1] }))
            })
        if (@(Get-ChildItem -LiteralPath $runs[0]).Count -lt 2) { Set-ItResult -Skipped -Because 'this file system ignores case, so it cannot hold the two files'; return }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = $runs }
        $r.Text | Should -Match 'Linux share 1 of 2 of run 101 took 10\.0 times'
        $r.Text | Should -Not -Match 'Linux share 2 of 2 of run 101 took'
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 10
        $r.Data.seconds.'B.Tests.ps1' | Should -Be 10
        $r.Text | Should -Match 'Linux: each time is the median of 2 to 3 runs\. The least: A\.Tests\.ps1\.'
    }

    It 'counts a file one time for the speed of a machine, however many blocks it has' {
        # H became 10 times slower and has two blocks. B and C did not change.
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1', 'B.Tests.ps1', 'C.Tests.ps1'
        $was = @{ 'B.Tests.ps1' = 20; 'C.Tests.ps1' = 20; 'H.Tests.ps1 (part 1 of 1)' = 9; "H.Tests.ps1`tone" = 2; "H.Tests.ps1`ttwo" = 6; "H.Tests.ps1`tthree" = 3; "H.Tests.ps1`tfour" = 4 }
        $now = @{ 'B.Tests.ps1' = 20; 'C.Tests.ps1' = 21; 'H.Tests.ps1 (part 1 of 1)' = 90; "H.Tests.ps1`tone" = 20; "H.Tests.ps1`ttwo" = 60; "H.Tests.ps1`tthree" = 30; "H.Tests.ps1`tfour" = 40 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $was, $was, $now -Windows $was, $was, $was) }
        $r.Text | Should -Not -Match 'slow machine'
    }

    It 'counts a whole file one time, and not its blocks too' {
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1', 'B.Tests.ps1'
        $was = @{ 'B.Tests.ps1' = 20; 'H.Tests.ps1' = 40; "H.Tests.ps1`tone" = 30 }
        $now = @{ 'B.Tests.ps1' = 20; 'H.Tests.ps1' = 400; "H.Tests.ps1`tone" = 300 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $was, $was, $now -Windows $was, $was, $was) }
        $r.Text | Should -Not -Match 'slow machine'
    }

    It 'compares the sum of the blocks when the other runs cut the file: <Now> s of 30 s' -ForEach @(@{ Now = 45; Slow = $false }, @{ Now = 100; Slow = $true }) {
        # Block one is 10 times slower in both cases. The sum decides.
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1'
        $was = @{ 'H.Tests.ps1 (part 1 of 1)' = 40; "H.Tests.ps1`tone" = 1; "H.Tests.ps1`ttwo" = 29 }
        $new = @{ 'H.Tests.ps1' = 999; "H.Tests.ps1`tone" = 10; "H.Tests.ps1`ttwo" = ($Now - 10); "H.Tests.ps1`tonly here" = 900 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $was, $was, $new -Windows $was, $was, $was) }
        ($r.Text -match 'took \d+\.\d times') | Should -Be $Slow
    }

    It 'calls a job far faster from a third of the time on: <Fast> of 10 s' -ForEach @(@{ Fast = 3.4; Said = $false }, @{ Fast = 3.3; Said = $true }) {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $ten = @{ 'A.Tests.ps1' = 10 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $ten, $ten, $ten, @{ 'A.Tests.ps1' = $Fast } -Windows $quick, $quick, $quick, $quick) }
        ($r.Text -match 'faster than') | Should -Be $Said
    }

    It 'uses a file for the speed from 1 s on: <Usual> s' -ForEach @(@{ Usual = 0.9; Slow = $false }, @{ Usual = 1; Slow = $true }) {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $was = @{ 'A.Tests.ps1' = $Usual }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $was, $was, @{ 'A.Tests.ps1' = 10 } -Windows $quick, $quick, $quick) }
        ($r.Text -match 'took \d+\.\d times') | Should -Be $Slow
    }

    It 'keeps the whole time of a file that only a slow machine ran in parts' {
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1'
        $whole = @{ 'H.Tests.ps1' = 100; "H.Tests.ps1`tone" = 40; "H.Tests.ps1`ttwo" = 40 }
        $cut = @{ 'H.Tests.ps1 (part 1 of 1)' = 1000; "H.Tests.ps1`tone" = 400; "H.Tests.ps1`ttwo" = 400 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $whole, $whole, $cut -Windows $whole, $whole, $whole) }
        $r.Text | Should -Match 'Linux share 1 of 1 of run 103 took 10\.0 times'
        $r.Data.seconds.'H.Tests.ps1' | Should -Be 100
    }

    It 'warns for a file and a block that rest on 1 run among others with 3, and not for the whole system' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1', 'H.Tests.ps1', 'New.Tests.ps1'
        $was = @{ 'A.Tests.ps1' = 10; 'H.Tests.ps1 (part 1 of 1)' = 60; "H.Tests.ps1`tone" = 50 }
        $now = $was + @{ 'New.Tests.ps1' = 9; "H.Tests.ps1`ttwo" = 5 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $was, $was, $now -Windows $now, $now, $was) }
        $r.Text | Should -Match 'WARNING The Linux times of these rest on 1 run, so a slow machine cannot be found there: H\.Tests\.ps1 \(two\), New\.Tests\.ps1\.'
        $r.Text | Should -Not -Match 'The (Linux|Windows) times rest on'
        $r.Text | Should -Not -Match 'The Windows times of these'
        $r.Text | Should -Match 'Windows: each time is the median of 2 to 3 runs\. The least: H\.Tests\.ps1 \(two\), New\.Tests\.ps1\.'
    }

    It 'names at most 10 in one line, and says how many more there are' {
        $names = @(foreach ($n in 10..21) { "N$n.Tests.ps1" })
        $suite = New-SfSuiteFolder -Files (@('A.Tests.ps1') + $names)
        $was = @{ 'A.Tests.ps1' = 10 }
        $now = @{ 'A.Tests.ps1' = 10 }
        foreach ($name in $names) { $now[$name] = 4 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $was, $was, $now -Windows $now, $now, $now) }
        $r.Text | Should -Match 'cannot be found there: N10\.Tests\.ps1, .*, N19\.Tests\.ps1 and 2 more\.'
        $r.Text | Should -Not -Match 'N20'
    }

    It 'says why a file that some runs cut rests on fewer runs' {
        # Two runs ran it whole, in under 30 s, so they wrote no block times.
        # Run 104 did not run it on Linux, so it is not one of them.
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1', 'A.Tests.ps1'
        $whole = @{ 'H.Tests.ps1' = 28; 'A.Tests.ps1' = 5 }
        $cut = @{ 'H.Tests.ps1 (part 1 of 1)' = 70; "H.Tests.ps1`tone" = 30; "H.Tests.ps1`ttwo" = 30; 'A.Tests.ps1' = 5 }
        $both = @{ 'H.Tests.ps1' = 70; "H.Tests.ps1`tone" = 30; "H.Tests.ps1`ttwo" = 30; 'A.Tests.ps1' = 5 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $whole, $whole, $cut, @{ 'A.Tests.ps1' = 5 } -Windows $both, $both, $cut, $both) }
        $r.Data.seconds.'H.Tests.ps1' | Should -Be 60
        $r.Text | Should -Match 'WARNING H\.Tests\.ps1 ran in parts in some runs, so its time is the sum of its blocks\. On Linux, these runs ran it whole with no time for a block, so they do not count for it: 101, 102\.'
        $r.Text | Should -Not -Match 'On Windows, '
    }

    It 'names no Describe of a file whose logs have no block at all' {
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1'
        [System.IO.File]::WriteAllText($suite.Out, '{"seconds":{"H.Tests.ps1":40},"blocks":{"H.Tests.ps1":{"one":30}}}')
        $times = @{ 'H.Tests.ps1' = 20 }
        $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = (New-SfRuns -Suite $suite -Linux $times, $times, $times -Windows $times, $times, $times) }
        $r.Text | Should -Not -Match 'WARNING'
    }

    It 'names a Describe that no log has, for <Way>' -ForEach @(@{ Way = '-RunPath' }, @{ Way = '-LogPath' }) {
        $suite = New-SfSuiteFolder -Files 'H.Tests.ps1', 'A.Tests.ps1'
        $times = @{ 'H.Tests.ps1' = 40; "H.Tests.ps1`tone" = 30; 'A.Tests.ps1' = 5 }
        $runs = @(New-SfRuns -Suite $suite -Linux $times, $times, $times -Windows ($times + @{ "H.Tests.ps1`ttwo" = 9 }), $times, $times)
        # A has no block time in any log: a file of under 30 s writes none.
        if ($Way -eq '-RunPath') {
            $r = Invoke-SfTimings -Suite $suite -With @{ RunPath = $runs }
            $r.Text | Should -Match 'WARNING The Linux logs that count have no time for 1 Describe blocks: H\.Tests\.ps1 \(two\)\.'
            $r.Text | Should -Not -Match 'The Windows logs that count'
        }
        else {
            $r = Invoke-SfTimings -Suite $suite -With @{ LogPath = (Join-Path $runs[1] '1.log') }
            $r.Text | Should -Match 'WARNING The logs have no time for 1 Describe blocks: H\.Tests\.ps1 \(two\)\.'
            (Invoke-SfTimings -Suite $suite -With @{ LogPath = (Join-Path $runs[0] '2.log') }).Text | Should -Not -Match 'Describe blocks'
        }
    }
}

Describe 'the tool never guesses to which run a log belongs' {
    BeforeAll {
        $script:suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $script:times = @{ 'A.Tests.ps1' = 10 }
        $script:good = New-SfRunFolder -Root $script:suite.Top -Run '301' -Logs @{ '1.log' = Get-SfFakeLog -Times $script:times }
    }

    It 'stops, and writes nothing, on <What>' -ForEach @(
        @{ What = 'one share two times in a run'; Want = '*x/1.log and x/2.log are each Linux share 1 of 1.*a folder of its own.'; Logs = { @{ '1.log' = Get-SfFakeLog -Times $times; '2.log' = Get-SfFakeLog -Times @{ 'A.Tests.ps1' = 11 } } } }
        @{ What = 'two commits in a run'; Want = '*x/1.log and x/2.log have a different commit.*'; Logs = { @{ '1.log' = Get-SfFakeLog -Times $times; '2.log' = Get-SfFakeLog -Times $times -System Windows -Commit ('b' * 40) } } }
        @{ What = 'two splits in a run'; Want = '*x/1.log and x/2.log have a different split.*'; Logs = { @{ '1.log' = Get-SfFakeLog -Times $times; '2.log' = Get-SfFakeLog -Times $times -System Windows -Split 'ffff456789ab' } } }
        @{ What = 'a log of an unknown system'; Want = '*x/1.log does not say its system, so*'; Logs = { @{ '1.log' = Get-SfFakeLog -Times $times -System Mac } } }
        @{ What = 'a log with times only'; Want = '*x/1.log does not say its system, share, commit, so*'; Logs = { @{ '1.log' = "sf-test-seconds 1.00 A.Tests.ps1`n" } } }
        @{ What = 'a log of two jobs'; Want = '*x/1.log holds the output of 2 shares.*'; Logs = { @{ '1.log' = (Get-SfFakeLog -Times $times) + (Get-SfFakeLog -Times $times -System Windows) } } }
        @{ What = 'a run with no log of a share'; Want = '*has no log of a share*'; Logs = { @{ '1.log' = "node`n"; 'jobs.json' = '{}' } } }
        @{ What = 'the log of another run'; Want = '*These are one log*: 301/1.log, x/1.log.*'; Logs = { @{ '1.log' = Get-SfFakeLog -Times $times } } }
        @{ What = 'share logs with no times'; Alone = $true; Want = '*The logs name no test file time*'; Logs = { @{ '1.log' = Get-SfFakeLog -Times @{} } } }
    ) {
        $times = $script:times
        $dir = New-SfRunFolder -Root (Join-Path $script:suite.Top ([guid]::NewGuid().ToString('n'))) -Run 'x' -Logs (& $Logs)
        $paths = if ($Alone) { @($dir) } else { @($script:good, $dir) }
        { & $script:timingsTool -RunPath $paths -TestRoot $script:suite.Tests -OutPath $script:suite.Out 6>$null } | Should -Throw -ExpectedMessage $Want
        Test-Path -LiteralPath $script:suite.Out | Should -BeFalse
    }

    It 'stops on <What>' -ForEach @(
        @{ What = 'a file in place of a folder'; Want = "*one folder for each run*"; With = { @{ RunPath = (Join-Path $script:good '1.log') } } }
        @{ What = 'the same run two times'; Want = '*Two folders have the name 301*'; With = { @{ RunPath = @($script:good, $script:good) } } }
        @{ What = 'both ways to give logs'; Want = '*not both*'; With = { @{ RunPath = $script:good; LogPath = (Join-Path $script:good '1.log') } } }
        @{ What = 'no log at all'; Want = '*Give -RunPath*-LogPath*'; With = { @{} } }
    ) {
        $with = & $With
        { & $script:timingsTool @with -TestRoot $script:suite.Tests -OutPath $script:suite.Out 6>$null } | Should -Throw -ExpectedMessage $Want
        Test-Path -LiteralPath $script:suite.Out | Should -BeFalse
    }

    It '-LogPath takes the logs of one run as before, and says that it cannot see a slow machine' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $dir = New-SfRunFolder -Root $suite.Top -Run 'r' -Logs @{ '1.log' = Get-SfFakeLog -Times @{ 'A.Tests.ps1' = 10 }; '2.log' = Get-SfFakeLog -System Windows -Times @{ 'A.Tests.ps1' = 14 } }
        $r = Invoke-SfTimings -Suite $suite -With @{ LogPath = @((Join-Path $dir '1.log'), (Join-Path $dir '2.log')); Source = 'one run' }
        $r.Data.seconds.'A.Tests.ps1' | Should -Be 14
        $r.Data.source | Should -BeExactly 'one run'
        $r.Text | Should -Match 'logs of one run, so the tool cannot see a slow machine\. Give several runs with -RunPath'
        $plain = Join-Path $suite.Top 'plain.log'
        [System.IO.File]::WriteAllText($plain, "sf-test-seconds 3.00 A.Tests.ps1`n")
        (Invoke-SfTimings -Suite $suite -With @{ LogPath = $plain }).Text | Should -Not -Match 'slow machine'
    }

    It '-LogPath stops on the logs of two runs, and names -RunPath' {
        $suite = New-SfSuiteFolder -Files 'A.Tests.ps1'
        $dir = New-SfRunFolder -Root $suite.Top -Run 'r' -Logs @{ '1.log' = Get-SfFakeLog -Times @{ 'A.Tests.ps1' = 10 }; '2.log' = Get-SfFakeLog -Times @{ 'A.Tests.ps1' = 14 } }
        { & $script:timingsTool -LogPath (Join-Path $dir '1.log'), (Join-Path $dir '2.log') -TestRoot $suite.Tests -OutPath $suite.Out 6>$null } | Should -Throw -ExpectedMessage '*more than one: *are each Linux share 1 of 1.*with -RunPath.'
        Test-Path -LiteralPath $suite.Out | Should -BeFalse
    }
}
