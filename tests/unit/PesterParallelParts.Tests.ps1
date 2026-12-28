#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-BALANCE-1: tools/Invoke-SfPesterParallel.ps1 cuts a very heavy test
# file into parts by its top-level Describe blocks, warns when the measured
# times are old, and tools/Update-SfTestTimings.ps1 keeps the times of the
# blocks.
#
# The rule that matters most here: a cut never loses a test. The blocks come
# from the parser, each part proves what it ran, and the parent checks that
# every part ran once. The other rules of the split are in
# PesterParallel.Tests.ps1.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:tool = Join-Path $script:repoRoot 'tools' 'Invoke-SfPesterParallel.ps1'
    $script:timingsTool = Join-Path $script:repoRoot 'tools' 'Update-SfTestTimings.ps1'
    . $script:tool
    . $script:timingsTool
    $runnerText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools' 'Invoke-SfTests.ps1'))
    $script:pesterVersion = [regex]::Match($runnerText, "\`$PesterVersion = '(?<v>[0-9.]+)'").Groups['v'].Value

    function New-SfPartFile {
        <# A test file in a folder of its own, and its path. #>
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [string]$Name = 'H.Tests.ps1')
        $dir = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($dir)
        $file = Join-Path $dir $Name
        [System.IO.File]::WriteAllText($file, $Text)
        $file
    }

    function Invoke-SfPartTool {
        <# Runs a tool in a child pwsh, in or out of GitHub Actions, and gives its exit code and output. #>
        param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string[]]$Arguments, [switch]$InActions)
        $was = $env:GITHUB_ACTIONS
        try {
            if ($InActions) { $env:GITHUB_ACTIONS = 'true' } else { Remove-Item -Path env:GITHUB_ACTIONS -ErrorAction Ignore }
            $out = & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -File $Path @Arguments *>&1
            [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = (@($out | ForEach-Object { [string]$_ }) -join "`n") }
        }
        finally { if ($null -eq $was) { Remove-Item -Path env:GITHUB_ACTIONS -ErrorAction Ignore } else { $env:GITHUB_ACTIONS = $was } }
    }

    # A heavy file: 4 Describe statements, 9 tests (2, 3 from one Describe
    # with -ForEach, 1 and one skipped, 2 in a Context). Its root BeforeAll must run in each part.
    $script:heavy = @'
BeforeDiscovery { $cases = 1..3 }
BeforeAll { $script:ready = 'yes' }
AfterAll { }
Describe 'one' {
    It 'a' { $script:ready | Should -Be 'yes' }
    It 'b' { 1 | Should -Be 1 }
}
Describe 'case <_>' -ForEach $cases { It 'c' { $script:ready | Should -Be 'yes' } }
Describe 'one' {
    It 'd' { $script:ready | Should -Be 'yes' }
    It 'e' -Skip { 1 | Should -Be 2 }
}
Describe 'four' {
    Context 'inner' {
        It 'f' { $script:ready | Should -Be 'yes' }
        It 'g' { 1 | Should -Be 1 }
    }
}
'@
    $script:heavyKeys = @('one', 'case <_>', 'one #2', 'four')

    function New-SfHeavySuite {
        <# A folder with the heavy file (100 s in the timings) and 3 light files of 10 s, and the timings file. #>
        param([string]$Heavy = $script:heavy)
        $dir = Split-Path (New-SfPartFile -Text $Heavy) -Parent
        foreach ($n in 'A', 'B', 'C') { [System.IO.File]::WriteAllText((Join-Path $dir "$n.Tests.ps1"), "Describe '$n' { It 'passes' { 1 | Should -Be 1 } }") }
        $timings = Join-Path $TestDrive ('t-' + [guid]::NewGuid().ToString('n') + '.json')
        [System.IO.File]::WriteAllText($timings, '{"seconds":{"A.Tests.ps1":10,"B.Tests.ps1":10,"C.Tests.ps1":10,"H.Tests.ps1":100},"blocks":{"H.Tests.ps1":{"one":40,"case <_>":30,"one #2":20,"four":10}}}')
        [pscustomobject]@{ Dir = $dir; Timings = $timings; Args = @('-TestPath', $dir, '-TimingsFile', $timings, '-PesterVersion', $script:pesterVersion) }
    }
}

Describe 'Get-SfTestBlocks: the blocks of a file, from the parser' {
    It 'finds every top-level Describe with its line, and gives two blocks with one name two keys' {
        $found = Get-SfTestBlocks -Path (New-SfPartFile -Text $script:heavy)
        $found.Why | Should -BeExactly ''
        @($found.Blocks.Key) | Should -Be $script:heavyKeys
        @($found.Blocks.Line) | Should -Be @(4, 8, 9, 13)
        @($found.Blocks | Where-Object { $_.Size -lt 40 }) | Should -BeNullOrEmpty
    }

    It 'includes a new Describe by itself' {
        $found = Get-SfTestBlocks -Path (New-SfPartFile -Text ($script:heavy + "`nDescribe 'new' { It 'h' { 1 } }`n"))
        @($found.Blocks.Key) | Should -Be ($script:heavyKeys + 'new')
    }

    It 'gives a free key when a block has the name that the second one would get, in any case' {
        $found = Get-SfTestBlocks -Path (New-SfPartFile -Text "Describe 'x' { }`nDescribe 'x #2' { }`nDescribe 'X' { }")
        @($found.Blocks.Key) | Should -Be @('x', 'x #2', 'X #3')
    }

    It 'makes the white space of a name single, so its line in a log is one line' {
        $found = Get-SfTestBlocks -Path (New-SfPartFile -Text "Describe ' a`n  b ' { }")
        @($found.Blocks.Key) | Should -Be @('a b')
    }

    It 'counts no carriage return in the size' {
        $lf = Get-SfTestBlocks -Path (New-SfPartFile -Text "Describe 'x' {`n}`n")
        $crlf = Get-SfTestBlocks -Path (New-SfPartFile -Text "Describe 'x' {`r`n}`r`n")
        $crlf.Blocks[0].Size | Should -Be $lf.Blocks[0].Size
    }

    It 'can cut a file with <What>' -ForEach @(
        @{ What = 'using, #Requires and param'; Text = "#Requires -Version 7`nusing namespace System.IO`nparam([string]`$X)`nDescribe 'x' { }" }
        @{ What = 'the name after -Name'; Text = "Describe -Name 'x' { }" }
        @{ What = 'a skipped test on a line of its own'; Text = "Describe 'x' {`nIt 'y' -Skip { }`n}" }
        @{ What = 'a block that is all on one line'; Text = "Describe 'x' { It 'y' { 1 | Should -Be 1 } }" }
    ) {
        $found = Get-SfTestBlocks -Path (New-SfPartFile -Text $Text)
        $found.Why | Should -BeExactly ''
        @($found.Blocks.Key) | Should -Be @('x')
    }

    It 'cannot cut a file with <What>' -ForEach @(
        @{ What = 'a loop'; Text = "foreach (`$n in 1..2) { Describe `"d`$n`" { It 'a' { 1 } } }"; Want = 'line 2 could make tests' }
        @{ What = 'an if'; Text = "if (`$true) { Describe 'd' { It 'a' { 1 } } }"; Want = 'line 2 could make tests' }
        @{ What = 'a dot-source'; Text = '. ./more.ps1'; Want = 'line 2 could make tests' }
        @{ What = 'a dot-source of a name that is allowed'; Text = '. BeforeAll { }'; Want = 'line 2 could make tests' }
        @{ What = 'a call of another command'; Text = 'Add-MyTests'; Want = 'line 2 could make tests' }
        @{ What = 'a function'; Text = 'function Get-X { }'; Want = 'line 2 could make tests' }
        @{ What = 'an assignment'; Text = "`$x = Describe 'd' { }"; Want = 'line 2 could make tests' }
        @{ What = 'a pipeline'; Text = "1..2 | ForEach-Object { Describe `"d`$_`" { } }"; Want = 'line 2 could make tests' }
        @{ What = 'a pipeline that starts with a Describe'; Text = "Describe 'd' { } | Out-Null"; Want = 'line 2 could make tests' }
        @{ What = 'a Describe with a redirection'; Text = "Describe 'd' { } > x.txt"; Want = 'line 2 could make tests' }
        @{ What = 'a Describe in the background'; Text = "Describe 'd' { } &"; Want = 'line 2 could make tests' }
        @{ What = 'a trap'; Text = 'trap { continue }'; Want = 'named block or a trap' }
        @{ What = 'a name that is not plain text'; Text = 'Describe "d $x" { }'; Want = 'the Describe on line 2 does not start with its name' }
        @{ What = 'a name that does not come first'; Text = "Describe -Tag 'fast' 'd' { }"; Want = 'the Describe on line 2 does not start with its name' }
        @{ What = 'an empty name'; Text = "Describe ' ' { }"; Want = 'the Describe on line 2 does not start with its name' }
        @{ What = 'two blocks on one line'; Text = "Describe 'd' { }; Describe 'e' { }"; Want = 'another command starts on line 2, where a Describe starts' }
        @{ What = 'a Describe with -Skip'; Text = "Describe 'd' -Skip { }"; Want = 'line 2 has a -Skip or a splat' }
        @{ What = 'a Describe with a short -Sk'; Text = "Describe 'd' -Sk:`$true { }"; Want = 'line 2 has a -Skip or a splat' }
        @{ What = 'a splatted Describe'; Text = "Describe 'd' @more { }"; Want = 'line 2 has a -Skip or a splat' }
        @{ What = 'a skipped test on the line of its Describe'; Text = "Describe 'd' { It 'y' -Skip { } }"; Want = 'line 2 has a -Skip or a splat' }
        @{ What = 'a skipped test that ends where a Describe starts'; Text = "Describe 'c' {`n It 'x' -Skip { } }; Describe 'd' {`n}"; Want = 'line 3 has a -Skip or a splat' }
        @{ What = 'a -Skip on the line of a Describe, for a test that starts before'; Text = "Describe 'c' {`n It 'x' ```n -Skip { } }; Describe 'd' {`n}"; Want = 'line 4 has a -Skip or a splat' }
        @{ What = 'a splat on the line of a Describe, for a test that starts before'; Text = "Describe 'c' {`n It 'x' ```n @more { } }; Describe 'd' {`n}"; Want = 'line 4 has a -Skip or a splat' }
        @{ What = 'a test of another block on the line of a Describe'; Text = "Describe 'c' {`n It 'x' { } }; Describe 'd' {`n}"; Want = 'another command starts on line 3, where a Describe starts' }
        @{ What = 'a set-up on the line of a Describe'; Text = "BeforeAll { }; Describe 'd' { }"; Want = 'another command starts on line 2, where a Describe starts' }
        @{ What = 'a clean-up after the Describe on its line'; Text = "Describe 'd' { }; AfterAll { }"; Want = 'another command starts on line 2, where a Describe starts' }
        @{ What = 'a Describe with -Skip on its second line'; Text = "Describe 'd' ```n -Skip { }"; Want = 'line 2 has a -Skip or a splat' }
        @{ What = 'a syntax error'; Text = "Describe 'd' { "; Want = 'the parser finds an error in it' }
    ) {
        $found = Get-SfTestBlocks -Path (New-SfPartFile -Text "Describe 'first' { }`n$Text")
        $found.Why | Should -BeLike "*$Want*"
        @($found.Blocks)[0].Key | Should -BeExactly 'first'
    }

    It 'cannot cut a file with a named block' {
        (Get-SfTestBlocks -Path (New-SfPartFile -Text "begin { }`nend { Describe 'x' { } }")).Why | Should -BeLike '*named block or a trap*'
    }
}

Describe 'Get-SfSplitErrors: each test file and each block has a place in the split' {
    # Review of SF-CI-BALANCE-1: two files whose names differ only in case
    # became one unit, and a failing file was lost with exit code 0. The rule
    # is pure, so it is proven on every system, one that ignores case too.
    BeforeAll {
        function New-SfPlace { param([string]$File, [int[]]$Lines, [int[]]$Known) [pscustomobject]@{ File = $File; FileKey = $File; Lines = $Lines; Known = $Known } }
        $script:places = @((New-SfPlace 'x/A.Tests.ps1'), (New-SfPlace 'x/H.Tests.ps1' @(4, 9) @(4, 8, 9)), (New-SfPlace 'x/H.Tests.ps1' @(8) @(4, 8, 9)))
    }

    It 'gives nothing when each file is there, and each block is in one part' {
        @(Get-SfSplitErrors -Files 'x/H.Tests.ps1', 'x/A.Tests.ps1' -Units $script:places) | Should -BeNullOrEmpty
    }

    It 'names both files when one name differs only in case' {
        $found = @(Get-SfSplitErrors -Files 'x/a.Tests.ps1', 'x/A.Tests.ps1', 'x/H.Tests.ps1' -Units $script:places)
        $found.Count | Should -Be 1
        $found[0] | Should -BeExactly 'The names of these files differ only in case, and only one of them would run: x/a.Tests.ps1, x/A.Tests.ps1. Rename one.'
    }

    It 'names both files when only a folder differs in case' {
        $found = @(Get-SfSplitErrors -Files 'X/A.Tests.ps1', 'x/A.Tests.ps1' -Units $script:places[0])
        $found | Should -Be @('The names of these files differ only in case, and only one of them would run: X/A.Tests.ps1, x/A.Tests.ps1. Rename one.')
    }

    It 'names a file that is lost for another reason' {
        @(Get-SfSplitErrors -Files 'x/A.Tests.ps1', 'x/N.Tests.ps1' -Units $script:places) | Should -Be @('This test file has no place in the split, so it would not run: x/N.Tests.ps1.')
    }

    It 'names a cut file with a block that is in <What>' -ForEach @(@{ What = 'no part'; Second = @() }, @{ What = 'two parts'; Second = @(8, 9) }) {
        $units = @($script:places[1], (New-SfPlace 'x/H.Tests.ps1' $Second @(4, 8, 9)))
        @(Get-SfSplitErrors -Files 'x/H.Tests.ps1' -Units $units) | Should -Be @('Each block of a cut test file must be in exactly one part, and it is not so for x/H.Tests.ps1.')
    }
}

Describe 'Get-SfPartCount: which file is cut, and into how many parts' {
    It '<Weight> of <All> ms and <Blocks> blocks: <Want>' -ForEach @(
        @{ Weight = 200000; All = 2800000; Blocks = 9; Want = 2 }
        @{ Weight = 200001; All = 2800000; Blocks = 9; Want = 3 }
        @{ Weight = 100000; All = 2800000; Blocks = 9; Want = 1 }
        @{ Weight = 100001; All = 2800000; Blocks = 9; Want = 2 }
        @{ Weight = 60000; All = 350000; Blocks = 9; Want = 5 }
        @{ Weight = 59999; All = 350000; Blocks = 9; Want = 1 }
        @{ Weight = 313000; All = 2028250; Blocks = 28; Want = 5 }
        @{ Weight = 100000; All = 227500; Blocks = 4; Want = 4 }
        @{ Weight = 100000; All = 227500; Blocks = 1; Want = 1 }
        @{ Weight = 100000; All = 227500; Blocks = 0; Want = 1 }
    ) {
        Get-SfPartCount -Weight $Weight -AllWeight $All -Blocks $Blocks | Should -Be $Want
    }

    It 'cuts for as many groups as a run of CI has, on <_>' -ForEach @('tests', 'windows') {
        # SF-CI-FAST-TIMES-1: more shares with the old cut leave one part as the
        # limit of the run. A file that is all the weight shows the number.
        $ci = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot '.github' 'workflows' 'ci.yml'))
        $job = [regex]::Match($ci, "(?ms)^  ${_}:\r?$.*?^        shard: \[(?<l>[0-9, ]+)\]\r?$")
        $job.Success | Should -BeTrue
        $shares = @($job.Groups['l'].Value -split ',').Count
        # GitHub's standard runners have 4 processors.
        $groups = $shares * (Get-SfDefaultTestGroups -Processors 4)
        Get-SfPartCount -Weight 100000000 -AllWeight 100000000 -Blocks 1000 | Should -Be $groups
    }
}

Describe 'Get-SfTestUnits: whole files, and the parts of a very heavy file' {
    BeforeAll {
        function Get-SfUnitsOf {
            <# The units of the heavy file (100 s of -All s) and one light file. #>
            param([string]$Text = $script:heavy, [hashtable]$Measured = @{ 'H.Tests.ps1' = 100000 }, [hashtable]$BlockTimes = @{}, [long]$Light = 100000, [switch]$NoCut)
            $file = New-SfPartFile -Text $Text
            @(Get-SfTestUnits -Files @{ 'H.Tests.ps1' = $file; 'A.Tests.ps1' = 'a-path' } -Weights @{ 'H.Tests.ps1' = 100000; 'A.Tests.ps1' = $Light } -Measured $Measured -BlockTimes $BlockTimes -NoCut:$NoCut)
        }
        $script:times = @{ 'H.Tests.ps1' = @{ 'one' = 40000; 'case <_>' = 30000; 'one #2' = 20000; 'four' = 10000 } }
    }

    It 'cuts the heavy file on the times of its blocks: each block in one part, the parts even' {
        # 100 s of 1120 s: 3 parts. Heaviest first: one, case, one #2 with four.
        $units = Get-SfUnitsOf -BlockTimes $script:times -Light 1020000
        @($units.Key) | Should -Be @('A.Tests.ps1', 'H.Tests.ps1 (part 1 of 3)', 'H.Tests.ps1 (part 2 of 3)', 'H.Tests.ps1 (part 3 of 3)')
        @($units.Weight) | Should -Be @(1020000, 40000, 30000, 30000)
        @($units[1].Blocks) | Should -Be @('one')
        @($units[2].Blocks) | Should -Be @('case <_>')
        @($units[3].Blocks) | Should -Be @('four', 'one #2')
        @($units[3].Lines) | Should -Be @(9, 13)
        foreach ($n in 1..3) { @($units[$n].Known) | Should -Be @(4, 8, 9, 13) }
        $units[1].Path | Should -BeExactly ($units[1].File + ' (part 1 of 3)')
        @($units.Timed) | Should -Be @($false, $true, $true, $true)
        $units[0].Lines | Should -BeNullOrEmpty
        $units[0].Path | Should -BeExactly 'a-path'
    }

    It 'gives each part its portion of the time of the file, when its blocks add up to less' {
        $half = @{ 'H.Tests.ps1' = @{ 'one' = 20000; 'case <_>' = 15000; 'one #2' = 10000; 'four' = 5000 } }
        @((Get-SfUnitsOf -BlockTimes $half -Light 1020000).Weight) | Should -Be @(1020000, 40000, 30000, 30000)
    }

    It 'gives a block with no time the median of the blocks' {
        # one 40, case 30, four 10, and one #2 with no time: 30.
        $some = @{ 'H.Tests.ps1' = @{ 'one' = 40000; 'case <_>' = 30000; 'four' = 10000; 'gone' = 1 } }
        $units = Get-SfUnitsOf -BlockTimes $some -Light 1020000
        @($units.Weight) | Should -Be @(1020000, 36363, 36363, 27272)
    }

    It 'weighs the blocks by size when none has a time' {
        # A block 8 times as long as each of the others, alone in its part.
        $text = "Describe 'long' {`n$('#' * 400)`n}`nDescribe 'a' { $('#' * 5)`n}`nDescribe 'b' { $('#' * 5)`n}"
        $units = Get-SfUnitsOf -Text $text -Light 1300000
        @($units.Count) | Should -Be 3
        @($units[1].Blocks) | Should -Be @('long')
        @($units[2].Blocks) | Should -Be @('a', 'b')
        $units[1].Weight | Should -BeGreaterThan 80000
        ($units[1].Weight + $units[2].Weight) | Should -BeIn @(99999, 100000)
    }

    It 'leaves no part empty when blocks weigh nothing' {
        $none = @{ 'H.Tests.ps1' = @{ 'one' = 0; 'case <_>' = 0; 'one #2' = 0; 'four' = 40000 } }
        $units = Get-SfUnitsOf -BlockTimes $none -Light 1
        $units.Count | Should -Be 5
        @($units[1..4] | ForEach-Object { @($_.Blocks).Count }) | Should -Be @(1, 1, 1, 1)
    }

    It 'does not cut <What>' -ForEach @(
        @{ What = 'a file with no measured time'; More = @{ Measured = @{ 'A.Tests.ps1' = 100000 } } }
        @{ What = 'when the run is one file'; More = @{ NoCut = $true } }
        @{ What = 'a file that takes one twenty-eighth of the time'; More = @{ Light = 2700000 } }
        @{ What = 'a file with a top-level loop'; More = @{ Text = "Describe 'a' { }`nDescribe 'b' { }`nforeach (`$n in 1) { }" } }
        @{ What = 'a file of one block'; More = @{ Text = "Describe 'a' { }" } }
    ) {
        $units = Get-SfUnitsOf @More
        @($units.Key) | Should -Be @('A.Tests.ps1', 'H.Tests.ps1')
        $units[1].Weight | Should -Be 100000
        $units[1].Lines | Should -BeNullOrEmpty
    }

    It 'covers every block of every file of this repository that it cuts, once' {
        $root = Join-Path $script:repoRoot 'tests' 'unit'
        $timings = Join-Path $script:repoRoot 'tests' 'test-timings.json'
        $files = @{}; $sizes = @{}
        foreach ($f in Get-ChildItem -LiteralPath $root -Filter '*.Tests.ps1' -Recurse -File) { $key = Get-SfTestKey -Root $root -File $f.FullName; $files[$key] = $f.FullName; $sizes[$key] = Get-SfTestFileSize -Path $f.FullName }
        $measured = Read-SfTestTimings -Path $timings
        $units = @(Get-SfTestUnits -Files $files -Weights (Get-SfTestWeights -Sizes $sizes -Measured $measured) -Measured $measured -BlockTimes (Read-SfBlockTimings -Path $timings))
        @($units.FileKey | Select-Object -Unique).Count | Should -Be $files.Count
        $files.Count | Should -BeGreaterOrEqual 70
        foreach ($group in @($units | Group-Object FileKey)) {
            if (-not $group.Group[0].Lines) { $group.Count | Should -Be 1; continue }
            $want = @((Get-SfTestBlocks -Path $files[$group.Name]).Blocks.Line)
            @($group.Group | ForEach-Object Lines | Sort-Object) | Should -Be $want
        }
        foreach ($count in 1..8) {
            $weights = @{}
            foreach ($unit in $units) { $weights[$unit.Key] = $unit.Weight }
            $shares = Split-SfTestGroups -Weights $weights -Count $count -FirstWeight (Get-SfGatesWeight -ByTime $true)
            @($shares | ForEach-Object { $_ } | Sort-Object) | Should -Be @($units.Key | Sort-Object)
        }
    }
}

Describe 'Get-SfSplitId: the id covers which blocks a part has' {
    It 'changes when a block moves to another part, and not when no file is cut' {
        $groups = @(@('A', 'H (part 1 of 2)'), @('H (part 2 of 2)'))
        $one = Get-SfSplitId -Groups $groups -Blocks @{ 'H (part 1 of 2)' = @('a', 'b'); 'H (part 2 of 2)' = @('c') }
        $two = Get-SfSplitId -Groups $groups -Blocks @{ 'H (part 1 of 2)' = @('a'); 'H (part 2 of 2)' = @('b', 'c') }
        $one | Should -Match '^[0-9a-f]{12}$'
        $two | Should -Not -Be $one
        Get-SfSplitId -Groups $groups -Blocks @{ other = @('x') } | Should -BeExactly (Get-SfSplitId -Groups $groups)
    }
}

Describe 'Get-SfPartErrors: a part proves that no test is lost' {
    BeforeAll {
        function New-SfFakeBlock {
            <# A Pester block with one test for each result, the last one in an inner block. #>
            param([int]$Line, [string[]]$Results)
            $tests = @($Results | ForEach-Object { [pscustomobject]@{ Result = $_ } })
            $inner = [pscustomobject]@{ Tests = @($tests | Select-Object -Last 1); Blocks = @() }
            [pscustomobject]@{ StartLine = $Line; ExpandedName = "b$Line"; Tests = @($tests | Select-Object -SkipLast 1); Blocks = @($inner) }
        }
        $script:part = [pscustomobject]@{ path = '/t/H.Tests.ps1 (part 1 of 2)'; lines = @(4, 8); known = @(4, 8, 9) }
    }

    It 'gives nothing for a part that ran its blocks and nothing else; a skipped test ran' {
        $c = [pscustomobject]@{ Blocks = @((New-SfFakeBlock 4 'Passed', 'Skipped'), (New-SfFakeBlock 8 'Passed', 'Failed'), (New-SfFakeBlock 8 'Passed'), (New-SfFakeBlock 9 'NotRun', 'NotRun')) }
        @(Get-SfPartErrors -Container $c -Part $script:part) | Should -BeNullOrEmpty
    }

    It 'names <What>' -ForEach @(
        @{ What = 'a block that the parser did not find'; Blocks = @(@(4, 'Passed'), @(8, 'Passed'), @(9, 'NotRun'), @(12, 'NotRun')); Want = "H.Tests.ps1 (part 1 of 2): Pester found the block 'b12' at line 12, and the parser did not, so no part runs it" }
        @{ What = 'a test of its block that did not run'; Blocks = @(@(4, 'Passed'), @(8, 'Passed', 'NotRun'), @(9, 'NotRun')); Want = "H.Tests.ps1 (part 1 of 2): the block 'b8' at line 8 did not run 1 of its 2 tests" }
        @{ What = 'a block of another part that ran a test'; Blocks = @(@(4, 'Passed'), @(8, 'Passed'), @(9, 'NotRun', 'Skipped')); Want = "H.Tests.ps1 (part 1 of 2): ran 1 tests of the block 'b9' at line 9, which is not in this part" }
        @{ What = 'a block that Pester did not find'; Blocks = @(@(4, 'Passed'), @(9, 'NotRun')); Want = 'H.Tests.ps1 (part 1 of 2): Pester did not find the block at line 8, which this part must run' }
    ) {
        $c = [pscustomobject]@{ Blocks = @($Blocks | ForEach-Object { New-SfFakeBlock -Line $_[0] -Results @($_ | Select-Object -Skip 1) }) }
        @(Get-SfPartErrors -Container $c -Part $script:part) | Should -Be @($Want)
    }

    It 'fails the run by name, though Pester says Passed' {
        $data = [pscustomobject]@{ passed = 3; failed = 0; skipped = 0; run = [pscustomobject]@{ result = 'Passed'; failedContainers = 0 }; partErrors = @('H: lost a test', 'H: ran another') }
        $v = Measure-SfGroupResult -Group $data -Label 'group 1'
        $v.Failed | Should -Be 2
        @($v.Failures.name) | Should -Be @('H: lost a test', 'H: ran another')
    }
}

Describe 'the run of a file in parts' {
    It 'runs each test once, each part in its own Pester run, and gives the times of the parts and of their blocks' {
        $suite = New-SfHeavySuite
        $whole = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args[0..1] + $suite.Args[4..5] + @('-TimingsFile', (Join-Path $TestDrive 'none.json'), '-Groups', '1'))
        $whole.Text | Should -Match '11 passed, 0 failed, 1 skipped'
        $whole.Text | Should -Not -Match 'part \d of'
        $r = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args + @('-Groups', '2', '-ShowTimings'))
        $r.Text | Should -Match '11 passed, 0 failed, 1 skipped \(2 groups'
        $r.ExitCode | Should -Be 0
        # 100 of 130 s, 4 blocks: 4 parts, and 3 whole files.
        $r.Text | Should -Match '7 test files in 2 groups at once'
        $r.Text | Should -Match 'A part of a file counts as one: H\.Tests\.ps1 runs in 4 parts\.'
        @([regex]::Matches($r.Text, '(?m)^sf-test-seconds \d+\.\d\d H\.Tests\.ps1 \(part \d of 4\)$')).Count | Should -Be 4
        @([regex]::Matches($r.Text, '(?m)^sf-block-seconds \d+\.\d\d H\.Tests\.ps1 (.+)$') | ForEach-Object { $_.Groups[1].Value } | Sort-Object) | Should -Be @($script:heavyKeys | Sort-Object)
        $r.Text | Should -Not -Match 'sf-block-seconds \S+ A\.Tests'
    }

    It 'runs a group that holds only parts, and not the whole folder it stands in' {
        # 2 groups with one unit each: no group has a whole file.
        $text = "Describe 'a' { It 'x' { 1 | Should -Be 1 } }`nDescribe 'b' { It 'y' { 1 | Should -Be 1 } }"
        $file = New-SfPartFile -Text $text
        $timings = Join-Path $TestDrive 'only.json'
        [System.IO.File]::WriteAllText($timings, '{"seconds":{"H.Tests.ps1":100}}')
        $r = Invoke-SfPartTool -Path $script:tool -Arguments @('-TestPath', (Split-Path $file -Parent), '-TimingsFile', $timings, '-PesterVersion', $script:pesterVersion, '-Groups', '2')
        $r.Text | Should -Match '2 passed, 0 failed, 0 skipped \(2 groups'
        $r.ExitCode | Should -Be 0
    }

    It 'fails, with the name of the test, when a test of one part fails' {
        $suite = New-SfHeavySuite -Heavy ($script:heavy.Replace("It 'g' { 1 | Should -Be 1 }", "It 'g' { 1 | Should -Be 2 }"))
        $r = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args + @('-Groups', '2'))
        $r.Text | Should -Match 'FAIL four\.inner\.g'
        $r.Text | Should -Match '10 passed, 1 failed'
        $r.ExitCode | Should -Be 1
    }

    It 'stops before any test when two files differ only in case, though one of them fails: <Mode>' -ForEach @(@{ Mode = 'every file'; More = @() }, @{ Mode = 'a share'; More = @('-Shard', '1', '-ShardCount', '1') }) {
        $good = New-SfPartFile -Name 'a.Tests.ps1' -Text "Describe 'a' { It 'x' { 1 | Should -Be 1 } }"
        $dir = Split-Path $good -Parent
        $bad = Join-Path $dir 'A.Tests.ps1'
        if (Test-Path -LiteralPath $bad) { Set-ItResult -Skipped -Because 'this file system ignores case, so it cannot hold the two files (Get-SfSplitErrors has the rule)'; return }
        $mark = Join-Path $dir 'ran.txt'
        [System.IO.File]::WriteAllText($bad, "Describe 'A' { It 'x' { [System.IO.File]::WriteAllText('$mark', 'x'); 1 | Should -Be 2 } }")
        [System.IO.File]::WriteAllText($good, "Describe 'a' { It 'x' { [System.IO.File]::WriteAllText('$mark', 'x'); 1 | Should -Be 1 } }")
        $r = Invoke-SfPartTool -Path $script:tool -Arguments (@('-TestPath', $dir, '-TimingsFile', (Join-Path $TestDrive 'none.json'), '-PesterVersion', $script:pesterVersion, '-Groups', '1') + $More)
        $r.ExitCode | Should -Be 1
        $plain = ($r.Text -replace '\x1b\[[0-9;]*m', '') -replace '\s+\|?\s*', ' '
        $plain | Should -Match 'differ only in case'
        $plain | Should -MatchExactly 'A\.Tests\.ps1'
        $plain | Should -MatchExactly 'a\.Tests\.ps1'
        $r.Text | Should -Not -Match '\d passed'
        Test-Path -LiteralPath $mark | Should -BeFalse
    }

    It 'runs a file whole when a skipped test ends where a Describe starts, and the test stays skipped' {
        $suite = New-SfHeavySuite -Heavy "Describe 'one' {`n    It 'a' { 1 | Should -Be 1 }`n    It 'x' -Skip { 1 | Should -Be 2 } }; Describe 'four' {`n    It 'b' { 1 | Should -Be 1 }`n}"
        $r = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args + @('-Groups', '1'))
        $r.Text | Should -Not -Match 'runs in \d parts'
        $r.Text | Should -Match '5 passed, 0 failed, 1 skipped'
        $r.ExitCode | Should -Be 0
    }

    It 'fails when Pester finds a block that the parser does not, though no test fails' {
        # BeforeDiscovery is allowed at the top, and here it makes a block.
        $suite = New-SfHeavySuite -Heavy ("BeforeDiscovery { Describe 'hidden' { It 'z' { 1 | Should -Be 1 } } }`n" + $script:heavy)
        $r = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args + @('-Groups', '1'))
        $r.Text | Should -Match "FAIL H\.Tests\.ps1 \(part 1 of 4\): Pester found the block 'hidden' at line 1, and the parser did not"
        $r.ExitCode | Should -Be 1
    }

    It 'leaves no variable of a group that a test file can take for its own' {
        # PowerShell looks a name up through the callers, so a test that reads
        # its own unset $Job got the $job of a loop here, and 4 tests failed.
        $names = 'job', 'jobs', 'part', 'parts', 'run', 'runs', 'work', 'config', 'result', 'json', 'files', 'step', 'item'
        $probe = "Describe '{0}' { It 'x' { @(foreach (`$n in '$($names -join "', '")') { if (Get-Variable -Name `$n -ErrorAction Ignore) { `$n } }) | Should -BeNullOrEmpty } }"
        $suite = New-SfHeavySuite -Heavy ($probe.Replace('{0}', 'a') + "`n" + $probe.Replace('{0}', 'b'))
        [System.IO.File]::WriteAllText((Join-Path $suite.Dir 'A.Tests.ps1'), $probe.Replace('{0}', 'whole'))
        $r = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args + @('-Groups', '1'))
        $r.Text | Should -Match 'H\.Tests\.ps1 runs in 2 parts'
        $r.Text | Should -Match '5 passed, 0 failed'
        # And no other name: each variable that the group sets from the work on.
        $text = [System.IO.File]::ReadAllText($script:tool)
        $from = $text.IndexOf('$sfGroupWork = ')
        $from | Should -BeGreaterThan 0
        $body = [System.Management.Automation.Language.Parser]::ParseInput($text.Substring($from, $text.IndexOf("`n    exit 0`n}", $from) - $from), [ref]$null, [ref]$null)
        $set = @($body.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -or $args[0] -is [System.Management.Automation.Language.ForEachStatementAst] }, $true) | ForEach-Object {
                $left = if ($_ -is [System.Management.Automation.Language.ForEachStatementAst]) { $_.Variable } else { $_.Left }
                if ($left -is [System.Management.Automation.Language.VariableExpressionAst]) { $left.VariablePath.UserPath }
            })
        $set.Count | Should -BeGreaterOrEqual 7
        @($set | Where-Object { $_ -cnotlike 'sfGroup*' }) | Should -BeNullOrEmpty
    }

    It 'never cuts one file that runs alone' {
        $suite = New-SfHeavySuite
        $r = Invoke-SfPartTool -Path $script:tool -Arguments (@('-TestPath', (Join-Path $suite.Dir 'H.Tests.ps1')) + $suite.Args[2..5])
        $r.Text | Should -Match '8 passed, 0 failed, 1 skipped \(1 groups'
        $r.Text | Should -Not -Match 'part \d of|WARNING'
    }

    It 'runs the parts in the shares: each unit in one share, one split id, and the counts add up' {
        $suite = New-SfHeavySuite
        $report = Join-Path $TestDrive ('report-' + [guid]::NewGuid().ToString('n'))
        $passed = 0; $skipped = 0
        $ran = foreach ($n in 1..3) {
            # The gates weigh 210 s, so share 1 can have no test.
            $r = Invoke-SfPartTool -Path $script:tool -InActions:($n -eq 3) -Arguments ($suite.Args + @('-Groups', '1', '-Shard', "$n", '-ShardCount', '3', '-GatesRan', '-ShowTimings', '-ShardReport', $report))
            $r.ExitCode | Should -Be 0
            $r.Text | Should -Match "Share $n of 3 \(split [0-9a-f]{12}\): \d of 7 test files\. A part of a file counts as one: H\.Tests\.ps1 runs in 4 parts\."
            $sum = [regex]::Match($r.Text, '(\d+) passed, 0 failed, (\d+) skipped')
            if ($sum.Success) { $passed += [int]$sum.Groups[1].Value; $skipped += [int]$sum.Groups[2].Value }
            [regex]::Matches($r.Text, '(?m)^sf-test-seconds \S+ (.+)$') | ForEach-Object { $_.Groups[1].Value }
        }
        $passed | Should -Be 11
        $skipped | Should -Be 1
        @($ran | Sort-Object) | Should -Be @(@('A', 'B', 'C' | ForEach-Object { "$_.Tests.ps1" }) + @(1..4 | ForEach-Object { "H.Tests.ps1 (part $_ of 4)" }))
        $lines = @([System.IO.File]::ReadAllLines($report))
        $lines.Count | Should -Be 3
        @($lines | ForEach-Object { [regex]::Match($_, 'split ([0-9a-f]{12}),').Groups[1].Value } | Select-Object -Unique).Count | Should -Be 1
        (@($lines | ForEach-Object { [int][regex]::Match($_, 'files (\d+) of 7$').Groups[1].Value }) | Measure-Object -Sum).Sum | Should -Be 7
    }

    It 'gives another split id to a share whose blocks have other times' {
        $suite = New-SfHeavySuite
        $ids = foreach ($n in 1..2) {
            $r = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args + @('-Groups', '1', '-Shard', '1', '-ShardCount', '1'))
            [regex]::Match($r.Text, 'split ([0-9a-f]{12})\)').Groups[1].Value
            # The parts keep their names and weights, and two blocks change places.
            [System.IO.File]::WriteAllText($suite.Timings, [System.IO.File]::ReadAllText($suite.Timings).Replace('"one":40,"case <_>":30', '"one":30,"case <_>":40'))
        }
        $ids[0] | Should -Match '^[0-9a-f]{12}$'
        $ids[1] | Should -Not -Be $ids[0]
    }

    It 'a share writes its times without the switch in GitHub Actions only: <InActions>' -ForEach @(
        @{ InActions = $true; Share = $true; Want = $true }
        @{ InActions = $false; Share = $true; Want = $false }
        @{ InActions = $true; Share = $false; Want = $false }
    ) {
        $file = New-SfPartFile -Text "Describe 'a' { It 'x' { 1 | Should -Be 1 } }"
        $more = if ($Share) { @('-Shard', '1', '-ShardCount', '1') } else { @() }
        $r = Invoke-SfPartTool -Path $script:tool -InActions:$InActions -Arguments (@('-TestPath', (Split-Path $file -Parent), '-TimingsFile', (Join-Path $TestDrive 'none.json'), '-PesterVersion', $script:pesterVersion, '-Groups', '1') + $more)
        $r.ExitCode | Should -Be 0
        ($r.Text -match '(?m)^sf-test-seconds \S+ H\.Tests\.ps1$') | Should -Be $Want
    }
}

Describe 'the times of the blocks in the result of a group' {
    BeforeAll {
        function New-SfTimedContainer {
            <# A container of the heavy file: each test took 1 s, and its set-up -Setup s. #>
            param([double]$Setup)
            $blocks = foreach ($line in 4, 8, 8, 9) {
                [pscustomobject]@{ StartLine = $line; Name = 'pester name'; ExpandedName = 'x'; Blocks = @()
                    Tests = @(foreach ($n in 1..2) { [pscustomobject]@{ Result = $(if ($line -eq 9) { 'NotRun' } else { 'Passed' }); Duration = [timespan]::FromSeconds(1) } }) }
            }
            [pscustomobject]@{ Item = $script:heavyFile; Result = 'Passed'; ErrorRecord = @(); FailedCount = 0; PassedCount = 6; TotalCount = 8; Blocks = @($blocks)
                Duration = [timespan]::FromSeconds($Setup); DiscoveryDuration = [timespan]::FromSeconds(1) }
        }
        $script:heavyFile = New-SfPartFile -Text $script:heavy
        function Get-SfTimedDoc {
            param([double]$Setup, $Part)
            $result = [pscustomobject]@{ PassedCount = 6; FailedCount = 0; SkippedCount = 0; Result = 'Passed'; FailedContainersCount = 0; Failed = @(); FailedBlocks = @(); Containers = @(New-SfTimedContainer -Setup $Setup) }
            ConvertTo-SfGroupResult -Result $result -Part $Part | ConvertTo-Json -Depth 8 | ConvertFrom-Json
        }
    }

    It 'gives the blocks of a file that took 30 s, by the name the parser gives, and adds up a -ForEach' {
        $doc = Get-SfTimedDoc -Setup 29
        @($doc.seconds[0].blocks | ForEach-Object { "$($_.name)=$($_.s)" }) | Should -Be @('one=2', 'case <_>=4')
        $doc.seconds[0].file | Should -BeExactly $script:heavyFile
        @($doc.partErrors) | Should -BeNullOrEmpty
    }

    It 'gives no block of a file that took less' {
        @((Get-SfTimedDoc -Setup 28.9).seconds[0].blocks) | Should -BeNullOrEmpty
    }

    It 'gives the blocks of a part always, under the name of the part, with what the part did wrong' {
        $doc = Get-SfTimedDoc -Setup 1 -Part ([pscustomobject]@{ path = "$script:heavyFile (part 1 of 2)"; lines = @(4); known = @(4, 8, 9, 13) })
        @($doc.seconds[0].blocks.name) | Should -Be @('one', 'case <_>')
        $doc.seconds[0].file | Should -BeExactly "$script:heavyFile (part 1 of 2)"
        $doc.seconds[0].source | Should -BeExactly $script:heavyFile
        @($doc.partErrors).Count | Should -Be 2
        $doc.partErrors[0] | Should -Match "ran 2 tests of the block 'x' at line 8"
    }
}

Describe 'Read-SfBlockTimings: the measured time of each block' {
    It 'reads the blocks in whole milliseconds, by file and by name' {
        $file = Join-Path $TestDrive 'b.json'
        [System.IO.File]::WriteAllText($file, '{"seconds":{"A.Tests.ps1":1},"blocks":{"A.Tests.ps1":{"x y":1.2346,"z":0}}}')
        $t = Read-SfBlockTimings -Path $file
        $t['A.Tests.ps1']['x y'] | Should -Be 1235
        $t['A.Tests.ps1']['z'] | Should -Be 0
    }

    It 'gives an empty table for an old timings file with no blocks, and for no file' {
        $file = Join-Path $TestDrive 'old.json'
        [System.IO.File]::WriteAllText($file, '{"seconds":{"A.Tests.ps1":1}}')
        (Read-SfBlockTimings -Path $file).Count | Should -Be 0
        (Read-SfBlockTimings -Path (Join-Path $TestDrive 'no-such.json')).Count | Should -Be 0
    }

    It 'stops on a time below zero' {
        $file = Join-Path $TestDrive 'neg.json'
        [System.IO.File]::WriteAllText($file, '{"seconds":{"A.Tests.ps1":1},"blocks":{"A.Tests.ps1":{"x":-1}}}')
        { Read-SfBlockTimings -Path $file } | Should -Throw '*below zero*'
    }
}

Describe 'Get-SfTimingWarnings: an uneven split is said, and never fails a run' {
    BeforeAll {
        function New-SfUnit { param([string]$Key, [double]$Seconds, [bool]$Timed = $true) [pscustomobject]@{ Key = $Key; Weight = [long]($Seconds * 1000); Timed = $Timed } }
        # 10 units of 20 s, and the times of a machine that is twice as slow.
        $script:units = @(foreach ($n in 0..9) { New-SfUnit "U$n" 20 })
        $script:ran = @{}
        foreach ($n in 0..9) { $script:ran["U$n"] = 40.0 }
    }

    It 'gives none when each unit takes its planned time on a slower machine' {
        @(Get-SfTimingWarnings -Units $script:units -Ran $script:ran -Groups 6) | Should -BeNullOrEmpty
    }

    It 'gives none for 1 of 10 units with no measured time, and one for 2 of 10, with their names' {
        $script:units[3] = New-SfUnit 'U3' 20 $false
        @(Get-SfTimingWarnings -Units $script:units -Ran $script:ran -Groups 6) | Should -BeNullOrEmpty
        $script:units[4] = New-SfUnit 'U4' 20 $false
        $w = @(Get-SfTimingWarnings -Units $script:units -Ran $script:ran -Groups 6)
        $w.Count | Should -Be 1
        $w[0] | Should -Match '^2 of 10 test files have no measured time.*: U3, U4\. .*tools/Update-SfTestTimings\.ps1'
        $script:units[3] = New-SfUnit 'U3' 20; $script:units[4] = New-SfUnit 'U4' 20
    }

    It 'names a unit that took over 60 s more than planned, after the scale of this machine' {
        # Planned 20 s, and 40 s at this machine's median ratio of 2.
        $script:ran['U5'] = 100.0
        @(Get-SfTimingWarnings -Units $script:units -Ran $script:ran -Groups 6) | Should -BeNullOrEmpty
        $script:ran['U5'] = 100.1
        $w = @(Get-SfTimingWarnings -Units $script:units -Ran $script:ran -Groups 6)
        $w.Count | Should -Be 1
        $w[0] | Should -Match 'over 60 s more than the split planned: U5 \(100 s, planned 40 s\)\. .*tools/Update-SfTestTimings\.ps1'
        $script:ran['U5'] = 40.0
    }

    It 'does not name a unit on a machine many times slower, up to one and a half times its plan' {
        # SF-CI-FAST-TIMES-1: 20 s planned, on a machine that is 8 times
        # slower, so 160 s. 240 s is 80 s more, and 10 s at the usual speed.
        $ran = @{}
        foreach ($n in 0..9) { $ran["U$n"] = 160.0 }
        $ran['U5'] = 240.0
        @(Get-SfTimingWarnings -Units $script:units -Ran $ran -Groups 6) | Should -BeNullOrEmpty
        $ran['U5'] = 240.1
        @(Get-SfTimingWarnings -Units $script:units -Ran $ran -Groups 6) | Should -Match 'planned: U5 \(240 s, planned 160 s\)'
    }

    It 'names AppSnapshot.Tests.ps1 at the speed of CI, where it made share 1 slow, and not on a fast machine' {
        # Planned: the timings file of 2026-12-24. Measured: a run of
        # 2026-12-25 on the build machine. Share 1 took 5.4 times as long in CI
        # as there (1200 s and 221 s), and the times of one file in CI are not
        # known, so the test takes that factor for each file.
        $units = @((New-SfUnit 'AppSnapshot.Tests.ps1' 21.2), (New-SfUnit 'StepTable.Tests.ps1' 42.6), (New-SfUnit 'AppServerStall.Tests.ps1' 38.3))
        $here = @{ 'AppSnapshot.Tests.ps1' = 80.36; 'StepTable.Tests.ps1' = 39.91; 'AppServerStall.Tests.ps1' = 40.02 }
        @(Get-SfTimingWarnings -Units $units -Ran $here -Groups 1) | Should -BeNullOrEmpty
        $ci = @{}
        foreach ($key in $here.Keys) { $ci[$key] = 5.4 * $here[$key] }
        $w = @(Get-SfTimingWarnings -Units $units -Ran $ci -Groups 1)
        $w.Count | Should -Be 1
        $w[0] | Should -Match 'planned: AppSnapshot\.Tests\.ps1 \(434 s, planned 1\d\d s\)\. '
    }

    It 'does not use a unit with <What> for the scale' -ForEach @(
        @{ What = 'no measured time'; Odd = 1; Timed = $false }
        @{ What = 'no weight'; Odd = 0; Timed = $true }
    ) {
        # One known unit, at 2 times its plan, and two odd ones that took
        # 100 s. With the odd ones in the scale, 100 s would be as planned.
        $units = @((New-SfUnit 'known' 20), (New-SfUnit 'odd1' $Odd $Timed), (New-SfUnit 'odd2' $Odd $Timed))
        $w = @(Get-SfTimingWarnings -Units $units -Ran @{ known = 40; odd1 = 100; odd2 = 100 } -Groups 1)
        $w[-1] | Should -Match "planned: odd1 \(100 s, planned $(2 * $Odd) s\), odd2 \(100 s"
        $w[-1] | Should -Not -Match 'known'
    }

    It 'names a unit that is heavier than the even part of one group, with the gates counted' {
        # 200 s of units and 100 s of gates in 6 groups: 50 s for each.
        $units = @($script:units[0..6]) + (New-SfUnit 'big' 60)
        $w = @(Get-SfTimingWarnings -Units $units -Ran @{} -Groups 6 -FirstWeight 100000)
        $w.Count | Should -Be 1
        $w[0] | Should -Match 'even part of 50 s.*: big \(60 s\)\. .*tools/Update-SfTestTimings\.ps1'
        @(Get-SfTimingWarnings -Units $units -Ran @{} -Groups 6 -FirstWeight 160000) | Should -BeNullOrEmpty
    }

    It 'gives only the first warning when no unit has a time: a size is not a time' {
        $units = @((New-SfUnit 'big' 900 $false), (New-SfUnit 'a' 1 $false))
        $w = @(Get-SfTimingWarnings -Units $units -Ran @{ big = 900; a = 1 } -Groups 6)
        $w.Count | Should -Be 1
        $w[0] | Should -Match '^2 of 2 test files have no measured time'
    }

    It 'a warning has the form that GitHub Actions reads there, and is plain text elsewhere' {
        Format-SfWarningLine -Text 'x' -InActions $true | Should -BeExactly '::warning::x'
        Format-SfWarningLine -Text 'x' -InActions $false | Should -BeExactly '  WARNING x'
    }

    It 'a run with a warning passes; in GitHub Actions: <InActions>' -ForEach @(@{ InActions = $true; Want = '(?m)^::warning::1 of 4 test files' }, @{ InActions = $false; Want = '(?m)^  WARNING 1 of 4 test files' }) {
        $dir = Split-Path (New-SfPartFile -Text "Describe 'a' { It 'x' { 1 | Should -Be 1 } }") -Parent
        foreach ($n in 'A', 'B', 'C') { Copy-Item -LiteralPath (Join-Path $dir 'H.Tests.ps1') -Destination (Join-Path $dir "$n.Tests.ps1") }
        $timings = Join-Path $TestDrive 'three.json'
        [System.IO.File]::WriteAllText($timings, '{"seconds":{"A.Tests.ps1":1,"B.Tests.ps1":1,"C.Tests.ps1":1}}')
        $r = Invoke-SfPartTool -Path $script:tool -InActions:$InActions -Arguments @('-TestPath', $dir, '-TimingsFile', $timings, '-PesterVersion', $script:pesterVersion, '-Groups', '2')
        $r.Text | Should -Match $Want
        $r.Text | Should -Match 'measured time, so the split guesses it: H\.Tests\.ps1\.'
        $r.Text | Should -Not -Match 'limits the run'
        $r.ExitCode | Should -Be 0
    }

    It 'a share counts the groups of every share for the even part, and the whole split for the names' {
        # 351 s and 3 of 1 s, one block, so it is not cut. 2 shares of 1 group
        # with the gates: (354 + 210) / 2 = 282 s. One group alone would be 564 s.
        $dir = Split-Path (New-SfPartFile -Text "Describe 'a' { It 'x' { 1 | Should -Be 1 } }") -Parent
        foreach ($n in 'A', 'B', 'C') { Copy-Item -LiteralPath (Join-Path $dir 'H.Tests.ps1') -Destination (Join-Path $dir "$n.Tests.ps1") }
        $timings = Join-Path $TestDrive 'limit.json'
        [System.IO.File]::WriteAllText($timings, '{"seconds":{"A.Tests.ps1":1,"B.Tests.ps1":1,"C.Tests.ps1":1,"H.Tests.ps1":351}}')
        $common = @('-TestPath', $dir, '-TimingsFile', $timings, '-PesterVersion', $script:pesterVersion, '-Groups', '1')
        (Invoke-SfPartTool -Path $script:tool -Arguments $common).Text | Should -Not -Match 'WARNING'
        $r = Invoke-SfPartTool -Path $script:tool -Arguments ($common + @('-Shard', '1', '-ShardCount', '2'))
        $r.Text | Should -Match 'WARNING One group has an even part of 282 s.*limits the run: H\.Tests\.ps1 \(351 s\)'
        $r.ExitCode | Should -Be 0
    }
}

Describe 'Update-SfTestTimings: the times of the blocks' {
    It 'reads the blocks after a time stamp of GitHub, and keeps the larger time of a block named twice' {
        $found = @{}
        Add-SfBlockTimingLines -Text "2026-12-25T10:00:00.1234567Z sf-block-seconds 1.50 A.Tests.ps1 a b (part of x)`r`nnoise`n" -Found $found
        Add-SfBlockTimingLines -Text "sf-block-seconds 0.75 A.Tests.ps1 a b (part of x)`nsf-block-seconds 2.25 sub/B.Tests.ps1 c`n" -Found $found
        $found['A.Tests.ps1']['a b (part of x)'] | Should -Be 1.5
        $found['sub/B.Tests.ps1']['c'] | Should -Be 2.25
        $found['A.Tests.ps1'].Count | Should -Be 1
        Add-SfBlockTimingLines -Text 'sf-block-seconds 7.00 sub/B.Tests.ps1 c' -Found $found
        $found['sub/B.Tests.ps1']['c'] | Should -Be 7
    }

    It 'does not read the time of a part as the time of the file' {
        $text = "Z sf-test-seconds 1.50 H.Tests.ps1 (part 1 of 2)`nZ sf-test-seconds 1.50 H.Tests.ps1 (part 2 of 2)`r`nsf-test-seconds 2.00 A.Tests.ps1`n"
        @((Get-SfTimingLines -Text $text).Keys) | Should -Be @('A.Tests.ps1')
        @(Get-SfCutFiles -Text $text) | Should -Be @('H.Tests.ps1')
    }

    It 'gives a measured block its new time, keeps the old time of another, and drops a block and a file that are gone' {
        $m = Merge-SfBlockTimings -Old @{ 'H.Tests.ps1' = @{ b = 4.0; gone = 3.0 }; 'Gone.Tests.ps1' = @{ x = 1.0 } } -Measured @{ 'H.Tests.ps1' = @{ a = 1.26; other = 2.0 } } -Present @{ 'H.Tests.ps1' = @('b', 'a', 'c'); 'N.Tests.ps1' = @('n') }
        @($m.Keys) | Should -Be @('H.Tests.ps1')
        @($m['H.Tests.ps1'].Keys) | Should -Be @('a', 'b')
        $m['H.Tests.ps1']['a'] | Should -Be 1.3
        $m['H.Tests.ps1']['b'] | Should -Be 4.0
    }

    It 'gives a cut file the sum of its blocks, a block with no time as the median, and no time from no block' {
        Get-SfCutFileSeconds -Blocks @{ a = 10.0; b = 20.0; c = 60.0 } -Present @('a', 'b', 'c') | Should -Be 90
        Get-SfCutFileSeconds -Blocks @{ a = 10.0; b = 20.0; c = 60.0 } -Present @('a', 'b', 'c', 'new') | Should -Be 110
        Get-SfCutFileSeconds -Blocks $null -Present @('a') | Should -BeNullOrEmpty
    }

    It 'writes the times from the logs of all the shares, and the next run cuts on them' {
        $suite = New-SfHeavySuite
        $names = [System.IO.File]::ReadAllText($suite.Timings) -replace '"four":10', '"four":10,"gone block":5' -replace '"A.Tests.ps1":10', '"A.Tests.ps1":10,"Gone.Tests.ps1":3'
        [System.IO.File]::WriteAllText($suite.Timings, $names)
        $logs = foreach ($n in 1..2) { Join-Path $TestDrive "share$n.log" }
        $stamp = '2026-12-25T10:00:00.1234567Z '
        # A part takes more than its blocks: 45 + 60 s for 90 s of blocks.
        [System.IO.File]::WriteAllText($logs[0], "${stamp}sf-test-seconds 45.00 H.Tests.ps1 (part 1 of 2)`r`n${stamp}sf-block-seconds 41.04 H.Tests.ps1 one`r`n${stamp}sf-test-seconds 9.00 A.Tests.ps1`r`n")
        [System.IO.File]::WriteAllText($logs[1], "${stamp}sf-test-seconds 60.00 H.Tests.ps1 (part 2 of 2)`r`n${stamp}sf-block-seconds 29.00 H.Tests.ps1 case <_>`r`n${stamp}sf-block-seconds 12.00 H.Tests.ps1 one #2`r`n${stamp}sf-test-seconds 8.00 B.Tests.ps1`r`n")
        & $script:timingsTool -LogPath $logs -TestRoot $suite.Dir -OutPath $suite.Timings -Source 'a test' 6>$null
        $data = [System.IO.File]::ReadAllText($suite.Timings) | ConvertFrom-Json
        @($data.seconds.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) | Should -Be @('A.Tests.ps1=9', 'B.Tests.ps1=8', 'C.Tests.ps1=10', 'H.Tests.ps1=92')
        @($data.blocks.'H.Tests.ps1'.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) | Should -Be @('case <_>=29', 'four=10', 'one=41', 'one #2=12')
        $r = Invoke-SfPartTool -Path $script:tool -Arguments ($suite.Args + @('-Groups', '1'))
        $r.Text | Should -Match 'H\.Tests\.ps1 runs in 4 parts'
        $r.ExitCode | Should -Be 0
    }

    It 'names what no log has: a file, a part of a file, and nothing that is there' {
        $all = 'A.Tests.ps1', 'sub/B.Tests.ps1', 'H.Tests.ps1'
        $stamp = '2026-12-25T10:00:00.1234567Z '
        $one = "${stamp}sf-test-seconds 1.00 A.Tests.ps1`r`n${stamp}sf-test-seconds 9.00 H.Tests.ps1 (part 1 of 3)`r`n"
        @(Get-SfMissingTimings -Texts $one -Present $all) | Should -Be @('H.Tests.ps1 (part 2 of 3)', 'H.Tests.ps1 (part 3 of 3)', 'sub/B.Tests.ps1')
        $two = "sf-test-seconds 1.00 sub/B.Tests.ps1`nsf-test-seconds 9.00 H.Tests.ps1 (part 3 of 3)`nsf-test-seconds 9.00 H.Tests.ps1 (part 2 of 3)`n"
        @(Get-SfMissingTimings -Texts $one, $two -Present $all) | Should -BeNullOrEmpty
        # The whole file is there too, or a run that cut it in another way.
        @(Get-SfMissingTimings -Texts $one, "sf-test-seconds 9.00 H.Tests.ps1`n" -Present @('H.Tests.ps1')) | Should -BeNullOrEmpty
        @(Get-SfMissingTimings -Texts $one, "sf-test-seconds 9.00 H.Tests.ps1 (part 1 of 2)`nsf-test-seconds 9.00 H.Tests.ps1 (part 2 of 2)`n" -Present @('H.Tests.ps1')) | Should -BeNullOrEmpty
        # A name in another case is another file.
        @(Get-SfMissingTimings -Texts $one -Present @('a.Tests.ps1', 'A.Tests.ps1')) | Should -BeExactly @('a.Tests.ps1')
    }

    It 'warns with the names when the logs hold only some shares, and still writes: <Mode>' -ForEach @(@{ Mode = 'one share'; All = $false }, @{ Mode = 'every share'; All = $true }) {
        $suite = New-SfHeavySuite
        $logs = @(Join-Path $TestDrive 's1.log')
        [System.IO.File]::WriteAllText($logs[0], "sf-test-seconds 9.00 A.Tests.ps1`nsf-test-seconds 9.00 H.Tests.ps1`n")
        if ($All) { $logs += Join-Path $TestDrive 's2.log'; [System.IO.File]::WriteAllText($logs[1], "sf-test-seconds 8.00 B.Tests.ps1`nsf-test-seconds 8.00 C.Tests.ps1`n") }
        $command = "& '$script:timingsTool' -LogPath '$($logs -join "', '")' -TestRoot '$($suite.Dir)' -OutPath '$($suite.Timings)'"
        $text = @(& ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -Command "$command; exit `$LASTEXITCODE" *>&1 | ForEach-Object { [string]$_ }) -join "`n"
        $LASTEXITCODE | Should -Be 0
        ([System.IO.File]::ReadAllText($suite.Timings) | ConvertFrom-Json).seconds.'A.Tests.ps1' | Should -Be 9
        if ($All) { $text | Should -Not -Match 'WARNING' }
        else { $text | Should -Match 'WARNING The logs have no time for 2 test files or parts: B\.Tests\.ps1, C\.Tests\.ps1\. Give the logs of all the shares\.' }
    }

    It 'stops when two test files differ only in case, and writes nothing' {
        $suite = New-SfHeavySuite
        if (Test-Path -LiteralPath (Join-Path $suite.Dir 'a.Tests.ps1')) { Set-ItResult -Skipped -Because 'this file system ignores case, so it cannot hold the two files'; return }
        [System.IO.File]::WriteAllText((Join-Path $suite.Dir 'a.Tests.ps1'), 'x')
        $log = Join-Path $TestDrive 'case.log'
        [System.IO.File]::WriteAllText($log, "sf-test-seconds 9.00 A.Tests.ps1`n")
        $before = [System.IO.File]::ReadAllText($suite.Timings)
        { & $script:timingsTool -LogPath $log -TestRoot $suite.Dir -OutPath $suite.Timings 6>$null } | Should -Throw -ExpectedMessage '*differ only in case*'
        [System.IO.File]::ReadAllText($suite.Timings) | Should -BeExactly $before
    }

    It 'reads a log that names parts only' {
        $suite = New-SfHeavySuite
        $log = Join-Path $TestDrive 'parts.log'
        [System.IO.File]::WriteAllText($log, "sf-test-seconds 9.00 H.Tests.ps1 (part 1 of 2)`nsf-block-seconds 20.00 H.Tests.ps1 one`n")
        & $script:timingsTool -LogPath $log -TestRoot $suite.Dir -OutPath $suite.Timings 6>$null
        # one 20, case 30, one #2 20 and four 10.
        ([System.IO.File]::ReadAllText($suite.Timings) | ConvertFrom-Json).seconds.'H.Tests.ps1' | Should -Be 80
    }

    It 'takes the whole time of a file that ran whole, and adds no blocks object when nothing has a block' {
        $suite = New-SfHeavySuite
        $log = Join-Path $TestDrive 'whole.log'
        [System.IO.File]::WriteAllText($log, "sf-test-seconds 9.00 H.Tests.ps1 (part 1 of 2)`nsf-test-seconds 50.00 H.Tests.ps1`nsf-block-seconds 20.00 H.Tests.ps1 one`n")
        & $script:timingsTool -LogPath $log -TestRoot $suite.Dir -OutPath $suite.Timings 6>$null
        ([System.IO.File]::ReadAllText($suite.Timings) | ConvertFrom-Json).seconds.'H.Tests.ps1' | Should -Be 50
        $new = Join-Path $TestDrive 'plain.json'
        [System.IO.File]::WriteAllText($log, "sf-test-seconds 5.00 H.Tests.ps1`n")
        & $script:timingsTool -LogPath $log -TestRoot $suite.Dir -OutPath $new 6>$null
        ([System.IO.File]::ReadAllText($new) | ConvertFrom-Json).PSObject.Properties.Name | Should -Not -Contain 'blocks'
    }
}
