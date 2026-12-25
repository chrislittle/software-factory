#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-RUNNER-STOP-1: the analyzer stage of tools/Invoke-SfTests.ps1.
#
# The runner itself RUNS here, in a child pwsh, on a small repository in the
# test drive: a copy of the runner, one source file and one passing test. The
# stand-in analyzer is a module named PSScriptAnalyzer with a version of its
# own, given to the runner with -AnalyzerVersion, so the order of the module
# folders does not matter and the real analyzer is never the one that answers.
#
# The rules held here:
# - an analyzer that stops with its own error is named as a crash, its error is
#   printed, and it is never called an analyzer error in the code;
# - an analyzer that ends without a result for every file fails the run, and a
#   file that it started and could not read has no result;
# - an analyzer that ends the whole script in silence fails the run too;
# - an analyzer error in the code keeps its own message, and a syntax error is
#   one (SF-ANALYZER-PARSE-1);
# - an error of the runner itself is never called a stop of the analyzer;
# - with one test file, no Pester test runs after any of them, and the exit
#   code is 1;
# - with a folder of tests, the analyzer runs beside them, and the run fails
#   for either one, and says both (SF-CI-FAST-1).
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:runner = Join-Path $script:repoRoot 'tools' 'Invoke-SfTests.ps1'
    $script:standInVersion = '99.0.0'

    # What the real analyzer writes to the verbose stream for each file it
    # starts (measured on 1.25.0). The stand-in writes the same, and finds its
    # files ($files, set before each body) the way the analyzer does.
    $script:readsAll = '        foreach ($file in $files) { Write-Verbose "Analyzing file: $file" }'

    function New-SfRunnerRepo {
        <# A small repository with a copy of the runner. -Source maps a path under it to a file's text. #>
        param([hashtable]$Source = @{ 'src/Good.ps1' = 'function Get-SfGood { 1 }' })
        $dir = Join-Path $TestDrive ('repo-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        $files = $Source.Clone()
        $files['tests/unit/A.Tests.ps1'] = "Describe 'a' { It 'passes' { 1 | Should -Be 1 } }"
        foreach ($rel in $files.Keys) {
            $path = Join-Path $dir $rel
            $null = [System.IO.Directory]::CreateDirectory((Split-Path $path -Parent))
            [System.IO.File]::WriteAllText($path, [string]$files[$rel])
        }
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $dir 'tools'))
        [System.IO.File]::Copy($script:runner, (Join-Path $dir 'tools' 'Invoke-SfTests.ps1'))
        [System.IO.File]::Copy((Join-Path $script:repoRoot 'PSScriptAnalyzerSettings.psd1'), (Join-Path $dir 'PSScriptAnalyzerSettings.psd1'))
        $dir
    }

    function Invoke-SfRunner {
        <# Runs the copy of the runner in a child pwsh. With -Body, a stand-in Invoke-ScriptAnalyzer has that body. -Before runs first in the same process. -More are more words for the runner. #>
        param([Parameter(Mandatory)][string]$Repo, [string]$Body, [string]$Before, [string]$TestPath = 'tests/unit/A.Tests.ps1', [string[]]$More = @())
        $arguments = @('-TestPath', $TestPath, '-NoJs') + $More
        $oldPath = $env:PSModulePath
        try {
            if ($PSBoundParameters.ContainsKey('Body')) {
                $dir = Join-Path $Repo 'stand-in' 'PSScriptAnalyzer' $script:standInVersion
                $null = [System.IO.Directory]::CreateDirectory($dir)
                [System.IO.File]::WriteAllText((Join-Path $dir 'PSScriptAnalyzer.psm1'), @"
function Invoke-ScriptAnalyzer {
    [CmdletBinding()]
    param([string]`$Path, [switch]`$Recurse, [string]`$Settings)
        `$full = `$PSCmdlet.GetUnresolvedProviderPathFromPSPath((Resolve-Path -LiteralPath `$Path).Path)
        `$files = [System.IO.Directory]::GetFiles(`$full, '*', 'AllDirectories')
$Body
}
"@)
                [System.IO.File]::WriteAllText((Join-Path $dir 'PSScriptAnalyzer.psd1'),
                    "@{ RootModule = 'PSScriptAnalyzer.psm1'; ModuleVersion = '$($script:standInVersion)'; GUID = '$([guid]::NewGuid())'; FunctionsToExport = 'Invoke-ScriptAnalyzer' }")
                $env:PSModulePath = (Join-Path $Repo 'stand-in') + [System.IO.Path]::PathSeparator + $oldPath
                $arguments += @('-AnalyzerVersion', $script:standInVersion)
            }
            $file = Join-Path $Repo 'tools' 'Invoke-SfTests.ps1'
            if ($Before) {
                $file = Join-Path $Repo 'start.ps1'
                $arguments = @()
                [System.IO.File]::WriteAllText($file, "$Before`n& (Join-Path `$PSScriptRoot 'tools' 'Invoke-SfTests.ps1') -TestPath 'tests/unit/A.Tests.ps1' -NoJs -AnalyzerVersion '$($script:standInVersion)'`nexit `$LASTEXITCODE")
            }
            $out = & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -File $file @arguments *>&1
            $exitCode = $LASTEXITCODE
        }
        finally { $env:PSModulePath = $oldPath }
        # The colours of an error record split its words.
        $text = (@($out | ForEach-Object { [string]$_ }) -join "`n") -replace '\x1b\[[0-9;]*m', ''
        [pscustomobject]@{ ExitCode = $exitCode; Text = $text }
    }

    $script:crashed = 'PSScriptAnalyzer stopped with its own error'
    $script:noResult = 'PSScriptAnalyzer gave no result for'
    $script:silent = 'PSScriptAnalyzer ended the run before it gave a result'
    $script:codeError = 'PSScriptAnalyzer error\(s\)\.'

    function Assert-SfOnlyMessage {
        <# The run failed in the analyzer stage, with -Want and none of the other three messages. #>
        param([Parameter(Mandatory)]$Run, [Parameter(Mandatory)][string]$Want)
        $Run.ExitCode | Should -Be 1 -Because $Run.Text
        $Run.Text | Should -Match $Want
        foreach ($other in @($script:crashed, $script:noResult, $script:silent, $script:codeError) | Where-Object { $_ -ne $Want }) {
            $Run.Text | Should -Not -Match $other
        }
        $Run.Text | Should -Not -Match '  clean \('
        $Run.Text | Should -Not -Match 'Pester [0-9.]+ on ' -Because 'no test runs after a failed analyzer stage'
    }
}

Describe 'the analyzer stage of tools/Invoke-SfTests.ps1' {
    It 'passes, and runs the tests, when the analyzer read every file and found nothing' {
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body $script:readsAll
        $run.ExitCode | Should -Be 0 -Because $run.Text
        $run.Text | Should -Match '  clean \(0 warning\(s\)\)'
        $run.Text | Should -Match '1 passed'
        # The verbose lines are a measurement, not output for a person.
        $run.Text | Should -Not -Match 'Analyzing file'
    }

    It 'passes and counts a warning' {
        $body = $script:readsAll + "`n        if (`$Path -like '*src') { [pscustomobject]@{ Severity = 'Warning'; RuleName = 'PSMade'; Message = 'made warning' } }"
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body $body
        $run.ExitCode | Should -Be 0 -Because $run.Text
        $run.Text | Should -Match '  clean \(1 warning\(s\)\)'
    }

    It 'names an analyzer that throws as a crash, and prints its own error' {
        $body = "        throw [System.NullReferenceException]::new('Object reference not set: made for this test')"
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:crashed
        $run.Text | Should -Match 'This is not an error that the analyzer found in the code'
        $run.Text | Should -Match 'System\.NullReferenceException'
        $run.Text | Should -Match 'Object reference not set: made for this test'
        # A PowerShell throw has no .NET stack, so there is no empty line for it.
        $run.Text | Should -Not -Match '  Stack:'
        $run.Text | Should -Match '  Script: at Invoke-ScriptAnalyzer'
    }

    It 'prints the .NET stack of a crash inside the analyzer' {
        # The stack names the code that failed: it showed the cause of this item.
        $body = "        try { [int]::Parse('made') } catch { throw `$_.Exception.InnerException }"
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:crashed
        $run.Text | Should -Match '  Error: System\.FormatException'
        $run.Text | Should -Match '  Stack: +at System\.'
    }

    It 'prints the file and the error id of a <Kind> that does not end the analyzer, and says crash' -ForEach @(
        # The real analyzer writes a rule that failed this way: RULE_ERROR, with the file as the target.
        @{ Kind = 'written error'; Line = "Write-Error -Message 'made rule failure' -ErrorId 'RULE_ERROR' -TargetObject 'made-target.psm1'"; Wants = @('made rule failure', 'RULE_ERROR', 'made-target\.psm1') }
        # The real analyzer writes only a warning when the parser throws on a file, and leaves that file out.
        @{ Kind = 'written warning'; Line = "Write-Warning 'made: the parser threw'"; Wants = @('made: the parser threw') }
    ) {
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body ($script:readsAll + "`n        $Line")
        Assert-SfOnlyMessage -Run $run -Want $script:crashed
        foreach ($want in $Wants) { $run.Text | Should -Match $want }
    }

    It 'fails when the analyzer returns at once with nothing' {
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body '        return'
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match 'gave no result for 2 of 2 file\(s\)'
        $run.Text | Should -Match 'src/Good\.ps1'
        $run.Text | Should -Match 'tools/Invoke-SfTests\.ps1'
    }

    It 'fails, and names the file, when the analyzer returns before the last file' {
        $repo = New-SfRunnerRepo -Source @{
            'src/Good.ps1' = 'function Get-SfGood { 1 }'; 'src/part/Good.ps1' = 'function Get-SfPart { 1 }'
            'src/Mod.psm1' = '1'; 'src/Mod.psd1' = '@{}'; 'src/note.txt' = 'not a script'
        }
        $body = "        foreach (`$file in `$files) { if (`$file -notmatch 'part') { Write-Verbose `"Analyzing file: `$file`" } }"
        $run = Invoke-SfRunner -Repo $repo -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match 'gave no result for 1 of 5 file\(s\)'
        $run.Text | Should -Match 'src/part/Good\.ps1'
    }

    It 'fails when the analyzer never gets to <Name>' -ForEach @(@{ Name = 'Mod.psm1' }, @{ Name = 'Mod.psd1' }) {
        $repo = New-SfRunnerRepo -Source @{ 'src/Good.ps1' = '1'; 'src/Mod.psm1' = '1'; 'src/Mod.psd1' = '@{}' }
        $body = "        foreach (`$file in `$files) { if ((Split-Path `$file -Leaf) -ne '$Name') { Write-Verbose `"Analyzing file: `$file`" } }"
        $run = Invoke-SfRunner -Repo $repo -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match ([regex]::Escape("src/$Name"))
    }

    It 'does not take a file as read because a deeper file has the same last folders' {
        $repo = New-SfRunnerRepo -Source @{ 'src/A.ps1' = '1'; 'src/x/src/A.ps1' = '1' }
        $body = "        foreach (`$file in `$files) { if (`$file -notmatch 'A\.ps1$' -or `$file -match '[\\/]x[\\/]') { Write-Verbose `"Analyzing file: `$file`" } }"
        $run = Invoke-SfRunner -Repo $repo -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match 'gave no result for 1 of 3 file\(s\)'
        $run.Text | Should -Match '(?m)^    src/A\.ps1$'
    }

    It 'fails when the real analyzer cannot read a file that another program holds' {
        # The analyzer names the file as started BEFORE it reads it, and gives
        # no finding for it, so the error in this file passed as clean.
        $repo = New-SfRunnerRepo -Source @{ 'src/Good.ps1' = 'function Get-SfGood { 1 }'; 'src/Bad.ps1' = "ConvertTo-SecureString 'made' -AsPlainText -Force" }
        $lock = [System.IO.File]::Open((Join-Path $repo 'src' 'Bad.ps1'), 'Open', 'ReadWrite', 'None')
        try { $run = Invoke-SfRunner -Repo $repo }
        finally { $lock.Dispose() }
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match 'gave no result for 1 of 3 file\(s\)'
        $run.Text | Should -Match '(?m)^    src/Bad\.ps1: .+'
    }

    It 'fails when the real analyzer finds a link to a file that is not there' {
        $repo = New-SfRunnerRepo
        try { $null = New-Item -ItemType SymbolicLink -Path (Join-Path $repo 'src' 'D.ps1') -Target (Join-Path $repo 'none.ps1') -ErrorAction Stop }
        catch {
            # Windows lets only some accounts make a link. No other system refuses one.
            if (-not $IsWindows) { throw }
            Set-ItResult -Skipped -Because "this account cannot make a link: $($_.Exception.Message)"
            return
        }
        $run = Invoke-SfRunner -Repo $repo
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match '(?m)^    src/D\.ps1: .+'
    }

    It 'gives the true error when the runner itself cannot list the files' {
        $before = "function Get-ChildItem { if (`$args -contains 'src') { throw 'made: the folder cannot be listed' }; Microsoft.PowerShell.Management\Get-ChildItem @args }"
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body $script:readsAll -Before $before
        $run.ExitCode | Should -Be 1 -Because $run.Text
        $run.Text | Should -Match 'made: the folder cannot be listed'
        foreach ($message in $script:crashed, $script:noResult, $script:silent, $script:codeError) { $run.Text | Should -Not -Match $message }
    }

    It 'fails when the analyzer leaves the loop over the folders at <Folder>' -ForEach @(@{ Folder = 'src' }, @{ Folder = 'tools' }) {
        # A break with no loop of its own leaves the nearest loop of a caller,
        # with no error.
        $body = "        if (`$Path -like '*$Folder') { break }`n" + $script:readsAll
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match "    $Folder/"
    }

    It 'fails when the analyzer ends the whole script in silence' {
        $run = Invoke-SfRunner -Repo (New-SfRunnerRepo) -Body '        exit 0'
        Assert-SfOnlyMessage -Run $run -Want $script:silent
    }

    It 'keeps its own message for an error that the real analyzer found in the code' {
        $repo = New-SfRunnerRepo -Source @{ 'src/Bad.ps1' = "ConvertTo-SecureString 'made' -AsPlainText -Force" }
        $run = Invoke-SfRunner -Repo $repo
        Assert-SfOnlyMessage -Run $run -Want $script:codeError
        $run.Text | Should -Match '1 PSScriptAnalyzer error\(s\)\.'
        # The table was empty with no terminal, so the run named no error.
        $run.Text | Should -Match 'PSAvoidUsingConvertToSecureStringWithPlainText +Error +Bad\.ps1'
    }

    It 'names the file and the line of a syntax error, as an error in the code' {
        $repo = New-SfRunnerRepo -Source @{ 'src/Bad.ps1' = "function Get-SfBad {`n    if ( }" }
        $run = Invoke-SfRunner -Repo $repo
        Assert-SfOnlyMessage -Run $run -Want $script:codeError
        $run.Text | Should -Match 'IfStatementMissingCondition +ParseError +Bad\.ps1 +2 '
    }

    It 'reads every file with the real analyzer, so a clean repository passes' {
        # Holds the pinned version to what the runner measures: a later version
        # that names its files in another way fails here, not in silence.
        $repo = New-SfRunnerRepo -Source @{ 'src/Good.ps1' = 'function Get-SfGood { 1 }'; 'src/a b/Mod.psm1' = 'function Get-SfPart { 1 }' }
        $run = Invoke-SfRunner -Repo $repo
        $run.ExitCode | Should -Be 0 -Because $run.Text
        $run.Text | Should -Match '  clean \('
        $run.Text | Should -Match '1 passed'
    }
}

Describe 'the analyzer beside a folder of tests (SF-CI-FAST-1)' {
    BeforeAll {
        function New-SfBesideRepo {
            <# A repository whose tests/unit folder holds -Test, with the tool that runs a folder too. #>
            param([string]$Test = "Describe 'a' { It 'passes' { 1 | Should -Be 1 } }")
            $dir = New-SfRunnerRepo
            [System.IO.File]::WriteAllText((Join-Path $dir 'tests' 'unit' 'A.Tests.ps1'), $Test)
            [System.IO.File]::Copy((Join-Path $script:repoRoot 'tools' 'Invoke-SfPesterParallel.ps1'), (Join-Path $dir 'tools' 'Invoke-SfPesterParallel.ps1'))
            $dir
        }
        function Get-SfWaitText {
            <# A line of script that says it is there, and waits for the other side for at most 40 s. #>
            param([string]$Mine, [string]$Other)
            "[System.IO.File]::WriteAllText('$Mine', 'x'); `$until = [DateTime]::UtcNow.AddSeconds(40); while (-not [System.IO.File]::Exists('$Other')) { if ([DateTime]::UtcNow -gt `$until) { throw 'the other side never came' }; Start-Sleep -Milliseconds 100 }"
        }
        $script:notPassed = 'The analyzer did not pass, so this run fails'
    }

    It 'runs at the same time as the tests, writes its result after theirs, and a share then reports' {
        # Each side waits for the other, so neither can end before the other starts.
        $a = Join-Path $TestDrive 'beside-analyzer'
        $t = Join-Path $TestDrive 'beside-test'
        $repo = New-SfBesideRepo -Test "Describe 'a' { It 'passes' { $(Get-SfWaitText -Mine $t -Other $a) } }"
        $report = Join-Path $repo 'report.txt'
        [System.IO.File]::WriteAllText($report, "kept=1`n")
        # A temporary folder of its own, to see what the runner leaves in it.
        $temp = Join-Path $repo 'temp'
        $null = [System.IO.Directory]::CreateDirectory($temp)
        $was = @{}
        foreach ($name in 'TMP', 'TEMP', 'TMPDIR') { $was[$name] = [Environment]::GetEnvironmentVariable($name); [Environment]::SetEnvironmentVariable($name, $temp) }
        try {
            $run = Invoke-SfRunner -Repo $repo -Body ("        $(Get-SfWaitText -Mine $a -Other $t)`n" + $script:readsAll) -TestPath 'tests/unit' -More @('-Shard', '1', '-ShardCount', '1', '-ShardReport', $report)
        }
        finally { foreach ($name in $was.Keys) { [Environment]::SetEnvironmentVariable($name, $was[$name]) } }
        $run.ExitCode | Should -Be 0 -Because $run.Text
        $run.Text | Should -Match '(?s)1 passed, 0 failed.*  clean \(0 warning\(s\)\)'
        $run.Text | Should -Not -Match 'Analyzing file'
        [System.IO.File]::ReadAllText($report) | Should -Match '\Akept=1\nshare_1=share 1 of 1, split [0-9a-f]{12}, files 1 of 1\n\z'
        [System.IO.Directory]::Exists((Join-Path $temp 'sf-tests')) | Should -BeTrue -Because 'the run must use this folder, or the next line proves nothing'
        @(Get-ChildItem -LiteralPath $temp -Filter 'sf-analyzer-*') | Should -BeNullOrEmpty
    }

    It 'fails the run, writes no report, and still says the result of the tests, when the analyzer <What>' -ForEach @(
        @{ What = 'finds an error in the code'; Body = "        [pscustomobject]@{ Severity = 'Error'; RuleName = 'PSMade'; Message = 'made error' }"; Want = 'PSScriptAnalyzer error\(s\)\.' }
        @{ What = 'ends its process with exit code 0'; Body = '        [System.Environment]::Exit(0)'; Want = 'The analyzer did not pass' }
    ) {
        $repo = New-SfBesideRepo
        $report = Join-Path $repo 'report.txt'
        $run = Invoke-SfRunner -Repo $repo -Body ($script:readsAll + "`n" + $Body) -TestPath 'tests/unit' -More @('-Shard', '1', '-ShardCount', '1', '-ShardReport', $report)
        $run.ExitCode | Should -Be 1 -Because $run.Text
        $run.Text | Should -Match $Want
        $run.Text | Should -Match $script:notPassed
        $run.Text | Should -Match '1 passed, 0 failed'
        $run.Text | Should -Not -Match '  clean \('
        [System.IO.File]::Exists($report) | Should -BeFalse
    }

    It 'fails the run when a test fails, and still says the result of the analyzer' {
        $run = Invoke-SfRunner -Repo (New-SfBesideRepo -Test "Describe 'a' { It 'fails' { 1 | Should -Be 2 } }") -Body $script:readsAll -TestPath 'tests/unit'
        $run.ExitCode | Should -Be 1 -Because $run.Text
        $run.Text | Should -Match 'FAIL a\.fails'
        $run.Text | Should -Match '  clean \('
        $run.Text | Should -Not -Match $script:notPassed
    }

    It 'stops an analyzer that does not end in its time limit, and fails the run' {
        $marker = Join-Path $TestDrive ('pid-' + [guid]::NewGuid().ToString('n'))
        $run = Invoke-SfRunner -Repo (New-SfBesideRepo) -Body "        [System.IO.File]::WriteAllText('$marker', [string]`$PID); Start-Sleep -Seconds 45" -TestPath 'tests/unit' -More @('-AnalyzerSeconds', '8')
        $run.ExitCode | Should -Be 1 -Because $run.Text
        $run.Text | Should -Match 'PSScriptAnalyzer did not end in 8 s and was stopped'
        # On a slow machine the time ends before the analyzer writes its id.
        if ([System.IO.File]::Exists($marker)) { Get-Process -Id ([int][System.IO.File]::ReadAllText($marker)) -ErrorAction SilentlyContinue | Should -BeNullOrEmpty }
    }

    It 'stops the analyzer when the run stops on an error, in a session that lives on' {
        # A person calls the runner in an open session. The analyzer watches
        # that session, so only the runner itself can stop it.
        $marker = Join-Path $TestDrive ('pid-' + [guid]::NewGuid().ToString('n'))
        $caller = @'
try { & (Join-Path $PSScriptRoot 'tools' 'Invoke-SfTests.ps1') -NoJs -AnalyzerVersion '<version>' -Shard 3 -ShardCount 2 } catch { "stopped: $_" }
$until = [DateTime]::UtcNow.AddSeconds(5)
while (-not [System.IO.File]::Exists('<marker>') -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
Start-Sleep -Milliseconds 500
$alive = [System.IO.File]::Exists('<marker>') -and (Get-Process -Id ([int][System.IO.File]::ReadAllText('<marker>')) -ErrorAction SilentlyContinue)
"alive: $([bool]$alive)"
exit 0
'@
        $caller = $caller.Replace('<version>', $script:standInVersion).Replace('<marker>', $marker)
        $run = Invoke-SfRunner -Repo (New-SfBesideRepo) -Body "        [System.IO.File]::WriteAllText('$marker.new', [string]`$PID); [System.IO.File]::Move('$marker.new', '$marker'); Start-Sleep -Seconds 60" -Before $caller
        $run.Text | Should -Match 'stopped: There is no share 3 of 2'
        $run.Text | Should -Match 'alive: False'
    }

    It 'the analyzer process ends when the runner is killed (AGENTS.md section 8)' {
        $marker = Join-Path $TestDrive ('pid-' + [guid]::NewGuid().ToString('n'))
        $repo = New-SfBesideRepo
        $null = Invoke-SfRunner -Repo $repo -Body "        [System.IO.File]::WriteAllText('$marker.new', [string]`$PID); [System.IO.File]::Move('$marker.new', '$marker'); Start-Sleep -Seconds 45" -TestPath 'tests/unit/none.Tests.ps1' -More @('-TestsOnly')
        $was = $env:PSModulePath
        $env:PSModulePath = (Join-Path $repo 'stand-in') + [System.IO.Path]::PathSeparator + $was
        try {
            $runner = Start-Process -FilePath ([System.Environment]::ProcessPath) -NoNewWindow -PassThru -RedirectStandardOutput (Join-Path $repo 'out.txt') -RedirectStandardError (Join-Path $repo 'err.txt') -ArgumentList @(
                '-NoProfile', '-NonInteractive', '-File', "`"$(Join-Path $repo 'tools' 'Invoke-SfTests.ps1')`"", '-NoJs', '-AnalyzerVersion', $script:standInVersion)
        }
        finally { $env:PSModulePath = $was }
        $analyzerId = 0
        try {
            $until = [DateTime]::UtcNow.AddSeconds(60)
            while (-not [System.IO.File]::Exists($marker) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
            $analyzerId = [int][System.IO.File]::ReadAllText($marker)
            $analyzerId | Should -Not -Be $runner.Id
            $runner.Kill()
            $until = [DateTime]::UtcNow.AddSeconds(30)
            while ((Get-Process -Id $analyzerId -ErrorAction SilentlyContinue) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
            Get-Process -Id $analyzerId -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
        finally {
            if (-not $runner.HasExited) { $runner.Kill($true) }
            if ($analyzerId) { Stop-Process -Id $analyzerId -Force -ErrorAction SilentlyContinue }
        }
    }
}

Describe 'no analyzed file gives Export-ModuleMember a parameter name' {
    # The analyzer resolves such a name through CommandInfo.ResolveParameter,
    # which can fail when two of its rules ask at the same time (the item has
    # the measurement and its source). The
    # first position of Export-ModuleMember is -Function, so the name is not
    # needed.
    BeforeAll {
        function Get-SfNamedExport {
            <# The Export-ModuleMember calls in one script text that give a parameter name. #>
            param([Parameter(Mandatory)][string]$Text)
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
            $ast.FindAll({
                    $args[0] -is [System.Management.Automation.Language.CommandAst] -and
                    $args[0].GetCommandName() -match '(^|\\)Export-ModuleMember$' -and
                    @($args[0].CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] }).Count
                }, $true) | ForEach-Object { $_.Extent.Text }
        }
    }

    It 'finds a planted name, and not a positional call' {
        @(Get-SfNamedExport 'Export-ModuleMember -Function $a').Count | Should -Be 1
        @(Get-SfNamedExport 'if (1) { export-modulemember $a -Alias b }').Count | Should -Be 1
        @(Get-SfNamedExport 'Export-ModuleMember $a').Count | Should -Be 0
    }

    It 'finds none in src/ and tools/' {
        $files = @('src', 'tools' | ForEach-Object { Get-ChildItem -LiteralPath (Join-Path $script:repoRoot $_) -Recurse -File } |
                Where-Object Extension -In '.ps1', '.psm1')
        $files.Count | Should -BeGreaterThan 100
        @($files | Where-Object { [System.IO.File]::ReadAllText($_.FullName) -match 'Export-ModuleMember' }).Count | Should -BeGreaterThan 0
        $bad = foreach ($file in $files) {
            Get-SfNamedExport ([System.IO.File]::ReadAllText($file.FullName)) | ForEach-Object { '{0}: {1}' -f $file.Name, $_ }
        }
        @($bad) | Should -BeNullOrEmpty
    }
}
