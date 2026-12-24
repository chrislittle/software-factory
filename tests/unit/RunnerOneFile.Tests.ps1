#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-TEST-ONE-FILE-PROMPT-1: a run of ONE test file (tools/Invoke-SfTests.ps1
# -TestPath <file>) never waits for the keyboard.
#
# The runner itself RUNS here, as a real process with a stdin that stays OPEN
# and gives nothing, the way a shell script or a terminal gives it. That is
# what made the wait: with a closed stdin a prompt ends at once, so a test with
# a closed stdin would pass on the old runner. Each process has a time limit,
# and one that reaches it is stopped and fails the test.
#
# The planted test files are in a folder with a space in its name.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:runner = Join-Path $script:repoRoot 'tools' 'Invoke-SfTests.ps1'
    $script:limitSeconds = 120

    function New-SfPlantedFile {
        <# Writes a file under a new folder with a space in its name, and gives its path. #>
        param([Parameter(Mandatory)][string]$Text, [string]$Name = 'Planted.Tests.ps1')
        $dir = Join-Path $TestDrive ('one file ' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = [System.IO.Directory]::CreateDirectory($dir)
        $path = Join-Path $dir $Name
        [System.IO.File]::WriteAllText($path, $Text)
        $path
    }

    function Start-SfOpenInput {
        <# Starts pwsh -File with a stdin that stays open, with no window, and NOT with -NonInteractive. #>
        param([Parameter(Mandatory)][string[]]$Arguments, [hashtable]$Environment = @{})
        $start = [System.Diagnostics.ProcessStartInfo]::new([System.Environment]::ProcessPath)
        foreach ($word in @('-NoProfile', '-File') + $Arguments) { $start.ArgumentList.Add($word) }
        # In CI, Pester writes a group line between the name of a failed test
        # and its error. The planted runs write the same text everywhere.
        foreach ($name in 'GITHUB_ACTIONS', 'TF_BUILD') { $null = $start.Environment.Remove($name) }
        foreach ($name in $Environment.Keys) { $start.Environment[$name] = $Environment[$name] }
        $start.WorkingDirectory = $TestDrive
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardInput = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        [System.Diagnostics.Process]::Start($start)
    }

    function Invoke-SfOpenInput {
        <# Runs pwsh -File to its end, or to the time limit. -Typed is one line that waits in its stdin. #>
        param([Parameter(Mandatory)][string[]]$Arguments, [hashtable]$Environment = @{}, [string]$Typed)
        $process = Start-SfOpenInput -Arguments $Arguments -Environment $Environment
        try {
            $out = $process.StandardOutput.ReadToEndAsync()
            $err = $process.StandardError.ReadToEndAsync()
            if ($Typed) { $process.StandardInput.WriteLine($Typed); $process.StandardInput.Flush() }
            $ended = $process.WaitForExit($script:limitSeconds * 1000)
            if (-not $ended) { $process.Kill($true); $null = $process.WaitForExit(10000) }
            $text = ($out.Result + $err.Result) -replace '\x1b\[[0-9;]*m', ''
            [pscustomobject]@{ Ended = $ended; ExitCode = $(if ($ended) { $process.ExitCode }); Text = $text }
        }
        finally { $process.Dispose() }
    }

    function Invoke-SfOneFile {
        param([Parameter(Mandatory)][string]$Text, [string[]]$More = @(), [hashtable]$Environment = @{})
        $temp = Join-Path $TestDrive ('temp-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        $null = [System.IO.Directory]::CreateDirectory($temp)
        $names = $Environment.Clone()
        foreach ($name in 'TMP', 'TEMP', 'TMPDIR') { $names[$name] = $temp }
        $run = Invoke-SfOpenInput -Arguments (@($script:runner, '-TestsOnly', '-TestPath', (New-SfPlantedFile -Text $Text)) + $More) -Environment $names
        $run.Ended | Should -BeTrue -Because "the run must not wait. It wrote: $($run.Text)"
        @(Get-ChildItem -LiteralPath $temp -Filter 'sf-one-file-*') | Should -BeNullOrEmpty -Because 'the runner removes the file with the verdict'
        $run
    }

    function Test-SfProcessGone {
        param([Parameter(Mandatory)][int]$Id, [int]$Seconds = 20)
        $until = [DateTime]::UtcNow.AddSeconds($Seconds)
        while ([DateTime]::UtcNow -lt $until) {
            $found = Get-Process -Id $Id -ErrorAction SilentlyContinue
            if (-not $found -or $found.HasExited) { return $true }
            Start-Sleep -Milliseconds 200
        }
        $false
    }
}

Describe 'a run of one test file never waits for the keyboard' {
    It 'fails with a message, and does not wait, for a mandatory parameter left out, a Read-Host and a choice' {
        # One run for the three: a prompt that waits stops the run at its test.
        $run = Invoke-SfOneFile -Text @'
Describe 'planted' {
    It 'leaves out a parameter' { function Get-Planted { param([Parameter(Mandatory)][string]$Repository) $Repository }; Get-Planted }
    It 'calls Read-Host' { Read-Host planted }
    It 'asks for a choice' { $Host.UI.PromptForChoice('c', 'm', @('&Yes', '&No'), 0) }
    It 'does not ask' { 1 | Should -Be 1 }
}
'@
        $run.ExitCode | Should -Be 1 -Because $run.Text
        $run.Text | Should -Match 'planted\.leaves out a parameter[^\n]*\n[^\n]*missing mandatory parameters: Repository'
        $run.Text | Should -Match 'planted\.calls Read-Host[^\n]*\n[^\n]*NonInteractive mode'
        $run.Text | Should -Match 'planted\.asks for a choice[^\n]*\n[^\n]*NonInteractive mode'
        $run.Text | Should -Match 'Tests Passed: 1, Failed: 3' -Because 'the test after the prompts runs too'
        $run.Text | Should -Match '  3 test\(s\) failed\.'
        $run.Text | Should -Not -Match 'gave no verdict' -Because 'the run named its failure itself'
    }

    It 'gives an end of input to a read of the console and to a program that a test starts, shows Pester''s output and exits 0' {
        $run = Invoke-SfOneFile -Text @'
Describe 'planted' {
    It 'reads the console' { [Console]::In.ReadLine() | Should -BeNullOrEmpty }
    It 'starts a program that reads its input' { & ([System.Environment]::ProcessPath) -NoProfile -Command '[Console]::In.ReadToEnd().Length' | Should -Be '0' }
    It 'is skipped' -Skip { 1 }
}
'@
        $run.ExitCode | Should -Be 0 -Because $run.Text
        $run.Text | Should -Match 'Pester [0-9.]+ on .*Planted\.Tests\.ps1'
        $run.Text | Should -Match 'Tests Passed: 2, Failed: 0, Skipped: 1'
        $run.Text | Should -Match '  2 passed, 1 skipped'
    }
}

Describe 'a run of one test file keeps its exit codes and the pinned Pester' {
    It 'exits 1 and names the cause when <What>' -ForEach @(
        @{ What = 'the file throws while Pester reads it'; Text = "Describe 'planted' { It 'passes' { 1 | Should -Be 1 } }`nthrow 'made for this test'"; Says = 'threw while Pester read them: Planted\.Tests\.ps1' }
        @{ What = 'no test passed'; Text = "Describe 'planted' { It 'is skipped' -Skip { 1 } }"; Says = 'No test passed' }
        @{ What = 'a test ends its whole process with exit code 0'; Text = "Describe 'planted' { It 'ends' { [System.Environment]::Exit(0) } }"; Says = 'ended with exit code 0 and gave no verdict' }
        @{ What = 'a test ends its whole process with exit code 1'; Text = "Describe 'planted' { It 'ends' { [System.Environment]::Exit(1) } }"; Says = 'ended with exit code 1 and gave no verdict' }
    ) {
        $run = Invoke-SfOneFile -Text $Text
        $run.ExitCode | Should -Be 1 -Because $run.Text
        $run.Text | Should -Match $Says
    }

    It 'runs the file on the version that -PesterVersion gives' {
        # A stand-in Pester with a version of its own: with the real one, a
        # lost -PesterVersion would give the same version by its default.
        $modules = Join-Path $TestDrive 'stand-in'
        $dir = Join-Path $modules 'Pester' '99.0.0'
        $null = [System.IO.Directory]::CreateDirectory($dir)
        [System.IO.File]::WriteAllText((Join-Path $dir 'Pester.psd1'), "@{ RootModule = 'Pester.psm1'; ModuleVersion = '99.0.0'; FunctionsToExport = '*' }")
        [System.IO.File]::WriteAllText((Join-Path $dir 'Pester.psm1'), @'
function New-PesterConfiguration { @{ Run = @{}; Output = @{} } }
function Invoke-Pester {
    param($Configuration)
    [pscustomobject]@{ Containers = @(); Result = 'Passed'; FailedCount = 0; FailedBlocksCount = 0; PassedCount = 77; SkippedCount = 0 }
}
'@)
        $run = Invoke-SfOneFile -Text "Describe 'planted' { }" -More '-PesterVersion', '99.0.0' -Environment @{ PSModulePath = $modules + [System.IO.Path]::PathSeparator + $env:PSModulePath }
        $run.ExitCode | Should -Be 0 -Because $run.Text
        $run.Text | Should -Match '  77 passed, 0 skipped'
    }
}

Describe 'the session that calls the runner for one test file' {
    It 'is not changed by the tests, keeps its own input, and gets the exit code, when it makes a non-zero exit code an error' {
        $passes = New-SfPlantedFile -Text "Describe 'planted' { It 'changes its session' { `$global:sfPlanted = 1; `$env:SF_PLANTED = '1'; Set-Location ([System.IO.Path]::GetTempPath()); 1 | Should -Be 1 } }"
        $fails = New-SfPlantedFile -Text "Describe 'planted' { It 'fails' { 1 | Should -Be 2 } }"
        # A person's session: no -NonInteractive, and a line that waits in its
        # input, which belongs to that session and not to the tests.
        $caller = New-SfPlantedFile -Name 'caller.ps1' -Text @'
param([string]$Runner, [string]$Passes, [string]$Fails)
$PSNativeCommandUseErrorActionPreference = $true
$before = (Get-Location).Path
& $Runner -TestsOnly -TestPath $Passes
"pass code [$LASTEXITCODE]"
& $Runner -TestsOnly -TestPath $Fails
"fail code [$LASTEXITCODE]"
"same place [$((Get-Location).Path -ceq $before)]"
"preference [$ErrorActionPreference]"
"left [$global:sfPlanted$env:SF_PLANTED]"
"typed [$(Read-Host)]"
# Last: a dot-call sets $ErrorActionPreference of the caller, as it always did.
. $Runner -TestsOnly -TestPath $Passes
"dot code [$LASTEXITCODE]"
"native errors [$PSNativeCommandUseErrorActionPreference]"
'@
        $run = Invoke-SfOpenInput -Arguments @($caller, '-Runner', $script:runner, '-Passes', $passes, '-Fails', $fails) -Typed 'one line'
        $run.Ended | Should -BeTrue -Because $run.Text
        foreach ($line in 'pass code [0]', 'fail code [1]', 'same place [True]', 'preference [Continue]', 'left []', 'typed [one line]', 'dot code [0]', 'native errors [True]', '1 test(s) failed.') {
            $run.Text.Contains($line) | Should -BeTrue -Because "the caller must say '$line'. It wrote: $($run.Text)"
        }
        $run.Text | Should -Not -Match 'non-zero exit code'
        $run.Text | Should -Not -Match 'gave no verdict'
    }

    It 'ends the tests too when it is killed (AGENTS.md section 8)' {
        $marker = Join-Path $TestDrive ('pid-' + [guid]::NewGuid().ToString('n'))
        # The file appears whole: it is written under another name first.
        $file = New-SfPlantedFile -Text "Describe 'planted' { It 'sleeps' { [System.IO.File]::WriteAllText('$marker.new', [string]`$PID); [System.IO.File]::Move('$marker.new', '$marker'); Start-Sleep -Seconds 120 } }"
        $process = Start-SfOpenInput -Arguments @($script:runner, '-TestsOnly', '-TestPath', $file)
        $testId = 0
        try {
            $null = $process.StandardOutput.ReadToEndAsync()
            $null = $process.StandardError.ReadToEndAsync()
            $until = [DateTime]::UtcNow.AddSeconds(60)
            while (-not (Test-Path -LiteralPath $marker) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
            $testId = [int][System.IO.File]::ReadAllText($marker)
            $testId | Should -Not -Be $process.Id
            $process.Kill()
            Test-SfProcessGone -Id $testId | Should -BeTrue
        }
        finally {
            if (-not $process.HasExited) { $process.Kill($true) }
            $process.Dispose()
            if ($testId) { Stop-Process -Id $testId -Force -ErrorAction SilentlyContinue }
        }
    }
}
