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
# - an analyzer that ends without a result for every file fails the run;
# - an analyzer that ends the whole script in silence fails the run too;
# - an analyzer error in the code keeps its own message;
# - no Pester test runs after any of them, and the exit code is 1.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:runner = Join-Path $script:repoRoot 'tools' 'Invoke-SfTests.ps1'
    $script:standInVersion = '99.0.0'

    # What the real analyzer writes to the verbose stream for each file it
    # starts (measured on 1.25.0). The stand-in writes the same.
    $script:readsAll = @'
        foreach ($file in Get-ChildItem -LiteralPath $Path -Recurse -File) { Write-Verbose "Analyzing file: $($file.FullName)" }
'@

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
        <# Runs the copy of the runner in a child pwsh. With -Body, a stand-in Invoke-ScriptAnalyzer has that body. #>
        param([Parameter(Mandatory)][string]$Repo, [string]$Body)
        $arguments = @('-TestPath', 'tests/unit/A.Tests.ps1', '-NoJs')
        $oldPath = $env:PSModulePath
        try {
            if ($PSBoundParameters.ContainsKey('Body')) {
                $dir = Join-Path $Repo 'stand-in' 'PSScriptAnalyzer' $script:standInVersion
                $null = [System.IO.Directory]::CreateDirectory($dir)
                [System.IO.File]::WriteAllText((Join-Path $dir 'PSScriptAnalyzer.psm1'), @"
function Invoke-ScriptAnalyzer {
    [CmdletBinding()]
    param([string]`$Path, [switch]`$Recurse, [string]`$Settings)
$Body
}
"@)
                [System.IO.File]::WriteAllText((Join-Path $dir 'PSScriptAnalyzer.psd1'),
                    "@{ RootModule = 'PSScriptAnalyzer.psm1'; ModuleVersion = '$($script:standInVersion)'; GUID = '$([guid]::NewGuid())'; FunctionsToExport = 'Invoke-ScriptAnalyzer' }")
                $env:PSModulePath = (Join-Path $Repo 'stand-in') + [System.IO.Path]::PathSeparator + $oldPath
                $arguments += @('-AnalyzerVersion', $script:standInVersion)
            }
            $out = & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -File (Join-Path $Repo 'tools' 'Invoke-SfTests.ps1') @arguments *>&1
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
        # The real analyzer writes only a warning for a file that it cannot read.
        @{ Kind = 'written warning'; Line = "Write-Warning 'made: the file is in use'"; Wants = @('made: the file is in use') }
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
        $body = "        foreach (`$file in Get-ChildItem -LiteralPath `$Path -Recurse -File) { if (`$file.FullName -notmatch 'part') { Write-Verbose `"Analyzing file: `$(`$file.FullName)`" } }"
        $run = Invoke-SfRunner -Repo $repo -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match 'gave no result for 1 of 5 file\(s\)'
        $run.Text | Should -Match 'src/part/Good\.ps1'
    }

    It 'fails when the analyzer never gets to <Name>' -ForEach @(@{ Name = 'Mod.psm1' }, @{ Name = 'Mod.psd1' }) {
        $repo = New-SfRunnerRepo -Source @{ 'src/Good.ps1' = '1'; 'src/Mod.psm1' = '1'; 'src/Mod.psd1' = '@{}' }
        $body = "        foreach (`$file in Get-ChildItem -LiteralPath `$Path -Recurse -File) { if (`$file.Name -ne '$Name') { Write-Verbose `"Analyzing file: `$(`$file.FullName)`" } }"
        $run = Invoke-SfRunner -Repo $repo -Body $body
        Assert-SfOnlyMessage -Run $run -Want $script:noResult
        $run.Text | Should -Match ([regex]::Escape("src/$Name"))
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

Describe 'no analyzed file gives Export-ModuleMember a parameter name' {
    # The analyzer resolves such a name through CommandInfo.ResolveParameter,
    # which fails now and then when two of its rules ask at the same time
    # (PSScriptAnalyzer issue 1351, open; the item has the measurement). The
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
