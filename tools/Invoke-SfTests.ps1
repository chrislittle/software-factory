#Requires -Version 7
<#
.SYNOPSIS
    The one way to run this repository's checks: the Pester install check, the
    analyzer, the Pester suite and the node tests - in CI's order.

.DESCRIPTION
    It CHECKS THE PESTER INSTALL BEFORE IT USES IT. In an earlier project a
    script wrote through a variable named $p after calling Invoke-Pester, which
    wrote over Pester's own source. The damage was invisible until the next run,
    when every test in a file failed with a parse error that named a Pester
    line and nothing of yours. So the runner parses every installed Pester first
    and, if one is damaged, says so in one line with the repair command.

    It PINS the Pester version CI installs. A bare Invoke-Pester takes the
    newest installed version, which can be another major version than CI's.

    It fails on Pester's verdict, not only on the failed count: a Describe that
    throws while Pester reads it runs only the tests found before the throw and
    reports "0 failed". A container error, or a run that found no test, fails.

    It fails on an analyzer that did not finish (SF-RUNNER-STOP-1), and says
    which it was: the analyzer stopped with its own error, it gave no result
    for a file, or it ended the run in silence. Only an error that the
    analyzer found in the code is called one.

    SF-CI-FAST-1: with a FOLDER of tests, the analyzer runs in a process of its
    own BESIDE the tests, because it uses one processor and the tests waited
    for it. Its output is written after the tests, whole, and also when a test
    failed. The run passes only when the analyzer said that it passed: a
    process that ends with no verdict, or that does not end in its time limit,
    fails the run, and a share then writes no report. With ONE test file the
    analyzer runs first, and no test runs after it failed.

    SF-TEST-PARALLEL-1: a FOLDER runs as groups of files at once, each group
    in its own pwsh process (tools/Invoke-SfPesterParallel.ps1), balanced on
    the measured seconds in tests/test-timings.json. The run fails when any
    group fails, and when any file is missing from the merged result. ONE
    file writes Pester's own output, so a person who works on one file sees it.

    SF-TEST-ONE-FILE-PROMPT-1: ONE file runs in a pwsh process of its own too,
    with -NonInteractive and an input that is empty. A call that would ask for
    a value then fails with a message, and never waits for the keyboard. The
    tests change nothing in the session that calls this runner, and they do
    not see its variables or its breakpoints.

.PARAMETER TestPath
    A folder or ONE test file. Default: tests/unit.

.PARAMETER TestsOnly
    Run the Pester tests alone: no analyzer and no node tests.

.PARAMETER NoJs
    Run everything except the node tests (CI runs them in their own job).

.PARAMETER Groups
    For a folder: how many groups run at once. 0 (the default): one for
    each logical processor up to 4, and on a larger machine half of them, at
    most 6 (Get-SfDefaultTestGroups in tools/Invoke-SfPesterParallel.ps1 says
    why). 1 runs every file in one process, one after another.

.PARAMETER ShowTimings
    For a folder: write the seconds of each test file, for
    tools/Update-SfTestTimings.ps1.

.PARAMETER Shard
    SF-CI-SHARD-1, for a CI matrix of jobs: run share 1 to -ShardCount of the
    test files. Only share 1 runs the analyzer and the node tests. With no
    -Shard, every check runs.

.PARAMETER ShardCount
    How many shares the test files are split into. Give it with -Shard.

.PARAMETER ShardReport
    The file that gets the share's report line when the share passed
    (tools/Invoke-SfPesterParallel.ps1).
#>
[CmdletBinding()]
param(
    # The version .github/workflows/ci.yml installs. Change both together.
    [Parameter()][string]$PesterVersion = '5.9.1',
    [Parameter()][string]$AnalyzerVersion = '1.25.0',
    [Parameter()][string]$TestPath = 'tests/unit',
    [Parameter()][switch]$TestsOnly,
    [Parameter()][switch]$NoJs,
    [Parameter()][ValidateRange(0, 32)][int]$Groups = 0,
    [Parameter()][switch]$ShowTimings,
    [Parameter()][ValidateRange(0, 32)][int]$Shard = 0,
    [Parameter()][ValidateRange(0, 32)][int]$ShardCount = 0,
    [Parameter()][string]$ShardReport,
    # Internal: the process id of the runner that started this one to run ONE
    # test file. This script starts itself with it; a person never gives it.
    [Parameter()][int]$OneFileParent = 0,
    # Internal: the file that this process writes its verdict to.
    [Parameter()][string]$OneFileResult,
    # Internal: the process id of the runner that started this one to run the
    # analyzer alone, beside the tests (SF-CI-FAST-1), and its verdict file.
    [Parameter()][int]$AnalyzerParent = 0,
    [Parameter()][string]$AnalyzerResult,
    # Internal: the time limit of the analyzer beside the tests.
    [Parameter()][ValidateRange(1, 86400)][int]$AnalyzerSeconds = 3600
)

$ErrorActionPreference = 'Stop'
if ($OneFileParent -or $AnalyzerParent) {
    # A runner that is killed (an agent's time limit) runs no finally, so this
    # process would run on with no limit (AGENTS.md section 8). The groups of
    # tools/Invoke-SfPesterParallel.ps1 have the same rule. A thread of its own
    # watches the parent and then ends this process. It holds the parent from
    # the start, so a new process that gets the same id is not read as it.
    $watcher = [powershell]::Create()
    $null = $watcher.AddScript({
            param([int]$Id)
            # Short waits, not WaitForExit: this process cannot end while a
            # thread of it is in that call (measured). No finally: it runs
            # when this process ends by itself, and Kill changes the exit code.
            try {
                $parent = [System.Diagnostics.Process]::GetProcessById($Id)
                while (-not $parent.HasExited) { Start-Sleep -Seconds 1 }
            }
            catch { $null = $_ }
            [System.Diagnostics.Process]::GetCurrentProcess().Kill()
        }).AddArgument($OneFileParent ? $OneFileParent : $AnalyzerParent)
    $null = $watcher.BeginInvoke()
}
# The gates run once: with no share, or in share 1.
$runGates = -not $TestsOnly -and $Shard -le 1
$analyzer = $null
$work = $null
$repoRoot = Split-Path $PSScriptRoot -Parent
Push-Location $repoRoot
try {
    # A folder runs in groups of files. Every share option goes there too.
    $runFolder = $Shard -or $ShardCount -or $ShardReport -or -not (Test-Path -LiteralPath $TestPath -PathType Leaf)

    # ---- 0. is the toolchain intact? ------------------------------------
    # Every installed version, not only the pinned one: a damaged newer copy is
    # what a bare Invoke-Pester picks up next.
    $damaged = @()
    foreach ($mod in Get-Module Pester -ListAvailable) {
        $dir = Split-Path $mod.Path -Parent
        $files = Get-ChildItem $dir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -in '.ps1', '.psm1' }
        foreach ($file in $files) {
            $parseErrors = $null
            [System.Management.Automation.Language.Parser]::ParseFile(
                $file.FullName, [ref]$null, [ref]$parseErrors) | Out-Null
            if ($parseErrors.Count) {
                $damaged += [pscustomobject]@{ Version = $mod.Version; File = $file.Name; First = $parseErrors[0].Message }
            }
        }
    }
    if ($damaged.Count) {
        Write-Host 'YOUR PESTER INSTALL IS DAMAGED. This is not a fault in your tests.' -ForegroundColor Red
        foreach ($d in $damaged) { Write-Host ('  Pester {0}  {1}: {2}' -f $d.Version, $d.File, $d.First) -ForegroundColor Red }
        foreach ($v in ($damaged.Version | Sort-Object -Unique)) {
            Write-Host ('Repair it with: Install-Module Pester -RequiredVersion {0} -Force -SkipPublisherCheck -Scope CurrentUser' -f $v) -ForegroundColor Yellow
        }
        exit 2
    }

    # ---- 0b. pin Pester BEFORE anything else loads it -------------------
    # PSScriptAnalyzer loads the Pester assembly. After that, importing another
    # Pester version fails with "Assembly with same name is already loaded".
    if (-not (Get-Module Pester -ListAvailable | Where-Object { $_.Version -eq [version]$PesterVersion })) {
        throw "Pester $PesterVersion is not installed. Install it with: Install-Module Pester -RequiredVersion $PesterVersion -Force -SkipPublisherCheck -Scope CurrentUser"
    }
    Import-Module Pester -RequiredVersion $PesterVersion -Force

    if ($runGates -and $runFolder -and -not $AnalyzerParent) {
        # ---- 1. the analyzer, beside the tests (SF-CI-FAST-1) -------------
        # This script again, for stage 1 only. Its output goes to files, so it
        # is not mixed with the output of the tests. The folder stands beside
        # those of tools/Invoke-SfPesterParallel.ps1, which removes the folder
        # of a killed run after a day.
        Write-Host 'PSScriptAnalyzer runs beside the tests. Its result comes after them.' -ForegroundColor Cyan
        $work = Join-Path ([System.IO.Path]::GetTempPath()) 'sf-tests' "run-analyzer-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        $null = New-Item -ItemType Directory -Path $work -Force
        $analyzer = Start-Process -FilePath ([System.Environment]::ProcessPath) -NoNewWindow -PassThru -RedirectStandardOutput (Join-Path $work 'out.txt') -RedirectStandardError (Join-Path $work 'err.txt') -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-File', "`"$PSCommandPath`"", '-PesterVersion', $PesterVersion, '-AnalyzerVersion', $AnalyzerVersion, '-AnalyzerParent', $PID, '-AnalyzerResult', "`"$(Join-Path $work 'verdict.txt')`"")
        $analyzerDeadline = [DateTime]::UtcNow.AddSeconds($AnalyzerSeconds)
    }
    elseif ($runGates) {
        # ---- 1. the analyzer, before the test of one file -----------------
        Write-Host 'PSScriptAnalyzer...' -ForegroundColor Cyan
        if (-not (Get-Module PSScriptAnalyzer -ListAvailable | Where-Object { $_.Version -eq [version]$AnalyzerVersion })) {
            throw "PSScriptAnalyzer $AnalyzerVersion is not installed. Install it with: Install-Module PSScriptAnalyzer -RequiredVersion $AnalyzerVersion -Force -Scope CurrentUser"
        }
        # SF-RUNNER-STOP-1: the analyzer can fail by itself, with no error in
        # the code. Its own error is printed and called a crash, and a stage
        # that did not measure every file never passes.
        #
        # The files are listed first, so a folder that the analyzer never gets
        # to is missed too, and outside the try below, so an error here keeps
        # its own message. The full path is made the way the analyzer makes it.
        $folders = @('src', 'tools' | Where-Object { Test-Path -LiteralPath $_ })
        $files = @(foreach ($folder in $folders) {
                $start = (Get-Item -LiteralPath $folder).FullName.Length
                $base = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath((Resolve-Path -LiteralPath $folder).Path)
                Get-ChildItem -LiteralPath $folder -Recurse -File -Force | Where-Object Extension -In '.ps1', '.psm1', '.psd1' | ForEach-Object {
                    $below = $_.FullName.Substring($start)
                    [pscustomobject]@{ Name = ($folder + $below).Replace('\', '/'); Full = $base + $below }
                }
            })

        $answer = @()
        $analyzerStop = $null
        $analyzerEnded = $false
        try {
            # Only the analyzer's own calls stand here: a throw from another
            # line would be called a crash of the analyzer.
            try {
                Import-Module PSScriptAnalyzer -RequiredVersion $AnalyzerVersion -Force
                foreach ($folder in $folders) {
                    # The verbose stream names each file that the analyzer
                    # starts. A warning stops too: the analyzer writes one, and
                    # leaves the file out, when the parser throws on a file.
                    $answer += @(Invoke-ScriptAnalyzer -Path $folder -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 -Verbose -ErrorAction Stop -WarningAction Stop 4>&1)
                }
            }
            catch { $analyzerStop = $_ }
            $analyzerEnded = $true
        }
        finally {
            # An exit inside the analyzer unwinds this script with no error,
            # and the run would end with the exit code it gave.
            if (-not $analyzerEnded) {
                Write-Host '  PSScriptAnalyzer ended the run before it gave a result. The code is not checked.' -ForegroundColor Red
                exit 1
            }
        }
        if ($analyzerStop) {
            Write-Host '  PSScriptAnalyzer stopped with its own error. The code is not checked.' -ForegroundColor Red
            Write-Host '  This is not an error that the analyzer found in the code.' -ForegroundColor Red
            Write-Host ('  Error: {0}: {1}' -f $analyzerStop.Exception.GetType().FullName, $analyzerStop.Exception.Message) -ForegroundColor Red
            Write-Host "  Error id: $($analyzerStop.FullyQualifiedErrorId)" -ForegroundColor Red
            if ($analyzerStop.TargetObject) { Write-Host "  Target: $($analyzerStop.TargetObject)" -ForegroundColor Red }
            if ($analyzerStop.Exception.StackTrace) { Write-Host "  Stack: $($analyzerStop.Exception.StackTrace)" -ForegroundColor Red }
            Write-Host "  Script: $($analyzerStop.ScriptStackTrace)" -ForegroundColor Red
            exit 1
        }
        # A file has a result when the analyzer started it AND could read it:
        # it names the file before the read, and gives a failed read as a
        # parse error with the id FileReadError.
        $started = @($answer | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -match '\.ps[md]?1$' } | ForEach-Object Message)
        $found = @($answer | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] })
        $unread = @($found | Where-Object RuleName -eq 'FileReadError')
        $noResult = @(foreach ($file in $files) {
                if (-not ($started | Where-Object { $_.EndsWith(" $($file.Full)", [System.StringComparison]::Ordinal) })) { $file.Name }
            })
        $noResult += @(foreach ($record in $unread) {
                $name = $files | Where-Object Full -EQ $record.ScriptPath | Select-Object -First 1 -ExpandProperty Name
                '{0}: {1}' -f ($name ? $name : $record.ScriptPath), $record.Message
            })
        if ($noResult.Count) {
            Write-Host "  PSScriptAnalyzer gave no result for $($noResult.Count) of $($files.Count) file(s). The code is not checked." -ForegroundColor Red
            foreach ($line in $noResult | Select-Object -First 10) { Write-Host "    $line" -ForegroundColor Red }
            exit 1
        }
        # A syntax error is an error in the code (SF-ANALYZER-PARSE-1).
        $analyzerErrors = @($found | Where-Object { $_.Severity -in 'Error', 'ParseError' })
        if ($analyzerErrors.Count) {
            # With no terminal the width is -1, and the table comes out empty.
            $found | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
            throw "$($analyzerErrors.Count) PSScriptAnalyzer error(s)."
        }
        Write-Host ('  clean ({0} warning(s))' -f $found.Count) -ForegroundColor Green
        if ($AnalyzerParent) {
            [System.IO.File]::WriteAllText($AnalyzerResult, 'passed')
            exit 0
        }
    }

    # ---- 2. the Pester suite, on the pinned version ---------------------
    # SF-TEST-PARALLEL-1: a folder runs as groups of files at once. The tool
    # gives the verdict: it fails on a failed group, a group with no result,
    # a file missing from the merged result, and a run where no test passed.
    # The tool refuses a wrong share option.
    if ($runFolder) {
        # Cleared first: the tool sets it to 1 on a failure, and a native
        # command that failed earlier in the caller's session must not
        # make a green run exit 1.
        $global:LASTEXITCODE = 0
        # The analyzer has no verdict yet, so the report of a share with one
        # waits in a file of its own (CI result counts a report as a pass).
        $toolReport = if ($analyzer -and $ShardReport) { Join-Path $work 'report.txt' } else { $ShardReport }
        & (Join-Path $PSScriptRoot 'Invoke-SfPesterParallel.ps1') -TestPath $TestPath -PesterVersion $PesterVersion -Groups $Groups -ShowTimings:$ShowTimings `
            -Shard $Shard -ShardCount $ShardCount -ShardReport $toolReport -GatesRan:$runGates
        $testsFailed = [bool]$LASTEXITCODE
        if ($analyzer) {
            # Short waits, so a stop of this script lands between them, and the
            # finally below then stops the analyzer.
            while (-not $analyzer.WaitForExit(500) -and [DateTime]::UtcNow -lt $analyzerDeadline) { $null = $null }
            $inTime = $analyzer.HasExited
            if (-not $inTime) { $analyzer.Kill($true); $null = $analyzer.WaitForExit(10000) }
            foreach ($name in 'out.txt', 'err.txt') {
                $text = [System.IO.File]::ReadAllText((Join-Path $work $name)).TrimEnd()
                if ($text) { Write-Host $text }
            }
            $verdictFile = Join-Path $work 'verdict.txt'
            $verdict = if (Test-Path -LiteralPath $verdictFile) { [System.IO.File]::ReadAllText($verdictFile) }
            if (-not $inTime) { Write-Host "  PSScriptAnalyzer did not end in $AnalyzerSeconds s and was stopped. The code is not checked." -ForegroundColor Red }
            if (-not $inTime -or $verdict -cne 'passed') {
                Write-Host '  The analyzer did not pass, so this run fails.' -ForegroundColor Red
                exit 1
            }
        }
        if ($testsFailed) { exit 1 }
        if ($toolReport -cne $ShardReport) {
            $reportFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ShardReport)
            [System.IO.File]::AppendAllText($reportFile, [System.IO.File]::ReadAllText($toolReport))
        }
    }
    elseif (-not $OneFileParent) {
        # SF-TEST-ONE-FILE-PROMPT-1: in the caller's own process, a call with a
        # missing mandatory parameter asked for it and waited with no end.
        # -NonInteractive makes each prompt of PowerShell an error. The empty
        # input is for the rest (a read of the console, a program that a test
        # starts), and it leaves the caller's own input alone. The output goes
        # straight to the caller's console when nothing captures it. A captured
        # run gets it as text, and waits for a process that a test leaves behind
        # and that still holds the output.
        #
        # The verdict comes from a file that the process writes last, as in the
        # groups, never from its exit code: a test can end the process with any.
        $resultFile = Join-Path ([System.IO.Path]::GetTempPath()) "sf-one-file-$([guid]::NewGuid().ToString('N')).txt"
        try {
            # In a scope of its own: a session can make a non-zero exit code an
            # error, which would throw here, and its setting stays as it is.
            & {
                $PSNativeCommandUseErrorActionPreference = $false
                $null | & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -File $PSCommandPath -TestsOnly -TestPath $TestPath -PesterVersion $PesterVersion -OneFileParent $PID -OneFileResult $resultFile
            }
            $verdict = if (Test-Path -LiteralPath $resultFile) { [System.IO.File]::ReadAllText($resultFile) }
        }
        finally { Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue }
        if ($verdict -cne 'passed') {
            # With the verdict 'failed', the process named the cause itself.
            if ($verdict -cne 'failed') { Write-Host "  The process of the test file ended with exit code $LASTEXITCODE and gave no verdict." -ForegroundColor Red }
            exit 1
        }
    }
    else {
        Write-Host "Pester $PesterVersion on $TestPath..." -ForegroundColor Cyan
        $config = New-PesterConfiguration
        $config.Run.Path = $TestPath
        $config.Run.PassThru = $true
        $config.Output.Verbosity = 'Normal'
        $result = Invoke-Pester -Configuration $config

        $containerErrors = @($result.Containers | Where-Object { $_.ErrorRecord.Count -gt 0 })
        $problems = @()
        if ($result.Result -ne 'Passed') { $problems += "Pester says the run is $($result.Result)." }
        if ($result.FailedCount) { $problems += "$($result.FailedCount) test(s) failed." }
        if ($result.FailedBlocksCount) { $problems += "$($result.FailedBlocksCount) block(s) failed in BeforeAll or AfterAll." }
        if ($containerErrors.Count) { $problems += "$($containerErrors.Count) file(s) threw while Pester read them: $(($containerErrors | ForEach-Object { Split-Path ([string]$_.Item) -Leaf }) -join ', ')." }
        if ($result.PassedCount -eq 0) { $problems += 'No test passed, so the run proves nothing.' }
        if ($problems.Count) {
            foreach ($line in $problems) { Write-Host "  $line" -ForegroundColor Red }
            [System.IO.File]::WriteAllText($OneFileResult, 'failed')
            exit 1
        }
        Write-Host ('  {0} passed, {1} skipped' -f $result.PassedCount, $result.SkippedCount) -ForegroundColor Green
        [System.IO.File]::WriteAllText($OneFileResult, 'passed')
    }

    # ---- 3. the node tests ----------------------------------------------
    if ($runGates -and -not $NoJs) {
        & (Join-Path $PSScriptRoot 'Invoke-SfJsTests.ps1')
        if ($LASTEXITCODE) { exit 1 }
    }
    $global:LASTEXITCODE = 0
}
finally {
    if ($analyzer -and -not $analyzer.HasExited) {
        try { $analyzer.Kill($true); $null = $analyzer.WaitForExit(10000) } catch { Write-Warning "The analyzer could not be stopped: $($_.Exception.Message)" }
    }
    if ($work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    Pop-Location
}
