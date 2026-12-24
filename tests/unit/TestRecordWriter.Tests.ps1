#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-TEST-RECORD-WRITER-1: the part that runs the new tests on the merge base
# and on the head commit, and writes the test record (design section 5, The
# test record, What writes it).
#
# The rules held here:
# - the part takes its test command and its test patterns from main's
#   settings file, never from the job branch (Get-SfTestRunPlan,
#   Invoke-SfTestRecordRun);
# - the verdict of each case of the four (Get-SfTestRecordVerdict), and no
#   verdict at all for a run that could not start;
# - the record comment that the merge proof's reader reads back as a trusted
#   test record, and that the guard allows only for PROVEN;
# - settings version 6 (testCommand, testPaths) and the move from version 5.
#
# Test data can disagree: three commits (main, base, head), a head settings
# file with another command and other patterns than main's.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:main = '1' * 40
    $script:base = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7'
    $script:head = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
    $script:older = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a'
    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))

    function New-SfTestSettingsText {
        <# The settings sample, with a testRecord section as -Section gives it (a hashtable), or none with $null. #>
        param([AllowNull()][object]$Section, [int]$Version = 8)
        $doc = ConvertFrom-Json -InputObject $script:sampleText -AsHashtable
        $doc.schemaVersion = $Version
        # SF-DECIDER-1: the sample's decider source is of version 7.
        if ($Version -lt 7) { $doc.trustedSources = @($doc.trustedSources | Where-Object { $_.kind -ne 'decider' }) }
        $doc.Remove('testRecord')
        if ($null -ne $Section) { $doc['testRecord'] = $Section }
        ConvertTo-Json -InputObject $doc -Depth 20
    }
    function New-SfTestSettings {
        param([AllowNull()][object]$Section)
        Read-SfTargetSettings -Json (New-SfTestSettingsText -Section $Section)
    }
    $script:mainSection = @{ testCommand = @('pwsh', '-NoProfile', '-File', 'tools/test.ps1', '{testFile}'); testPaths = @('tests/**/*.Tests.ps1') }

    function Get-SfPlan {
        param($Settings, $Changed)
        InModuleScope SoftwareFactory -Parameters @{ s = $Settings; c = $Changed } { param($s, $c) Get-SfTestRunPlan -Settings $s -ChangedFiles $c }
    }
    function Get-SfVerdict {
        param($Tests)
        InModuleScope SoftwareFactory -Parameters @{ t = $Tests } { param($t) Get-SfTestRecordVerdict -Tests $t }
    }
    function New-SfTestRun {
        <# One file's results, in the shape of the test-run-result schema. #>
        param([string]$Path = 'tests/unit/A.Tests.ps1', [string]$OnBase = 'fail', [string]$OnHead = 'pass')
        [ordered]@{ path = $Path; base = $OnBase; head = $OnHead }
    }
    function New-SfResultDoc {
        param([object[]]$Tests = @((New-SfTestRun)), [string]$Result = 'ran', [string]$Reason = $null)
        $doc = [ordered]@{ schemaVersion = 1; job = 7; headCommit = $script:head; baseCommit = $script:base; mainCommit = $script:main; result = $Result }
        if ($Result -eq 'ran') { $doc['tests'] = @($Tests) }
        if ($Reason) { $doc['reason'] = $Reason }
        $doc
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the verdict of the two runs (Get-SfTestRecordVerdict)' {

    It 'gives <Want> when <What>' -ForEach @(
        @{ What = 'a new test fails on the merge base and passes on the head commit'; Want = 'PROVEN'; Tests = @(@{ path = 'tests/a.ps1'; base = 'fail'; head = 'pass' }) }
        @{ What = 'one of two tests fails on the base, and both pass on the head'; Want = 'PROVEN'; Tests = @(@{ path = 'tests/a.ps1'; base = 'pass'; head = 'pass' }, @{ path = 'tests/b.ps1'; base = 'fail'; head = 'pass' }) }
        @{ What = 'a new test passes on both commits'; Want = 'PASSES ON BASE'; Tests = @(@{ path = 'tests/a.ps1'; base = 'pass'; head = 'pass' }) }
        @{ What = 'every new test passes on both commits'; Want = 'PASSES ON BASE'; Tests = @(@{ path = 'tests/a.ps1'; base = 'pass'; head = 'pass' }, @{ path = 'tests/b.ps1'; base = 'pass'; head = 'pass' }) }
        @{ What = 'a new test fails on the head commit'; Want = 'FAILS ON HEAD'; Tests = @(@{ path = 'tests/a.ps1'; base = 'fail'; head = 'fail' }) }
        @{ What = 'a test passes on the base and fails on the head: the head failure comes first'; Want = 'FAILS ON HEAD'; Tests = @(@{ path = 'tests/a.ps1'; base = 'pass'; head = 'fail' }) }
        @{ What = 'one test proves and one fails on the head'; Want = 'FAILS ON HEAD'; Tests = @(@{ path = 'tests/a.ps1'; base = 'fail'; head = 'pass' }, @{ path = 'tests/b.ps1'; base = 'fail'; head = 'fail' }) }
        @{ What = 'the pull request has no new or changed test'; Want = 'NO TEST'; Tests = @() }
    ) {
        Get-SfVerdict -Tests $Tests | Should -BeExactly $Want
    }

    It 'gives no verdict (Not known) when <What>' -ForEach @(
        @{ What = 'a result is not pass or fail'; Tests = @(@{ path = 'tests/a.ps1'; base = 'error'; head = 'pass' }) }
        @{ What = 'a result is in another case'; Tests = @(@{ path = 'tests/a.ps1'; base = 'Fail'; head = 'pass' }) }
        @{ What = 'a head result is missing'; Tests = @(@{ path = 'tests/a.ps1'; base = 'fail' }) }
        @{ What = 'one file is named twice'; Tests = @(@{ path = 'tests/a.ps1'; base = 'fail'; head = 'pass' }, @{ path = 'tests/a.ps1'; base = 'fail'; head = 'pass' }) }
        @{ What = 'an entry is not an object'; Tests = @('tests/a.ps1') }
        @{ What = 'an entry has no path'; Tests = @(@{ base = 'fail'; head = 'pass' }) }
    ) {
        Get-SfVerdict -Tests $Tests | Should -BeNullOrEmpty
    }

    It 'gives no verdict for no list at all: an empty list is NO TEST, a missing one is Not known' {
        Get-SfVerdict -Tests $null | Should -BeNullOrEmpty
    }

    It 'the four words are the guard''s words' {
        $w = InModuleScope SoftwareFactory { Get-SfTestRecordVerdictText }
        @($w.Proven, $w.PassesOnBase, $w.FailsOnHead, $w.NoTest) | Should -Be @('PROVEN', 'PASSES ON BASE', 'FAILS ON HEAD', 'NO TEST')
    }
}

Describe 'the plan of the two runs reads main''s settings only (Get-SfTestRunPlan)' {

    It 'takes the test command and the files that match the test patterns of main''s settings' {
        $changed = @(
            @{ path = 'src/a.ps1'; status = 'modified' }
            @{ path = 'tests/unit/A.Tests.ps1'; status = 'added' }
            @{ path = 'tests/unit/B.Tests.ps1'; status = 'modified' }
            @{ path = 'tests/unit/C.Tests.ps1'; status = 'removed' }
            @{ path = 'tests/fixtures/x.json'; status = 'added' }
        )
        $plan = Get-SfPlan (New-SfTestSettings $script:mainSection) $changed
        $plan.Problem | Should -BeNullOrEmpty
        @($plan.Files) | Should -Be @('tests/unit/A.Tests.ps1', 'tests/unit/B.Tests.ps1') -Because 'a removed file is not a test, and a file off the patterns is not one'
        @($plan.Command) | Should -Be @('pwsh', '-NoProfile', '-File', 'tools/test.ps1', '{testFile}')
    }

    It 'a change of the job branch''s settings file, workflow file or module copy is a changed file, never a setting' {
        $changed = @(
            @{ path = '.factory/settings.json'; status = 'modified' }
            @{ path = '.github/workflows/factory-test-record.yml'; status = 'modified' }
            @{ path = '.factory/module/src/SoftwareFactory/Private/testrecord/TestRecord.ps1'; status = 'modified' }
            @{ path = 'tests/unit/A.Tests.ps1'; status = 'added' }
        )
        $plan = Get-SfPlan (New-SfTestSettings $script:mainSection) $changed
        @($plan.Files) | Should -Be @('tests/unit/A.Tests.ps1')
        @($plan.Command) | Should -Be @($script:mainSection.testCommand)
    }

    It 'matches a test pattern with its case: a false "is a test" runs a file, a false "is not" says NO TEST' {
        $plan = Get-SfPlan (New-SfTestSettings $script:mainSection) @(@{ path = 'Tests/unit/A.Tests.ps1'; status = 'added' })
        @($plan.Files).Count | Should -Be 0
    }

    It 'gives the files in one order, whatever order the list has' {
        $changed = @(@{ path = 'tests/b/Z.Tests.ps1'; status = 'added' }, @{ path = 'tests/a/Y.Tests.ps1'; status = 'added' })
        @((Get-SfPlan (New-SfTestSettings $script:mainSection) $changed).Files) | Should -Be @('tests/a/Y.Tests.ps1', 'tests/b/Z.Tests.ps1')
    }

    It 'has a problem, and no plan, when <What>' -ForEach @(
        @{ What = 'the check is off: no testRecord section'; Section = $null; Want = 'Not known: the settings file on main has no testRecord section.' }
        @{ What = 'the section has no test command'; Section = @{ testPaths = @('tests/**') }; Want = 'Not known: the settings file on main gives no test command (testRecord.testCommand).' }
        @{ What = 'the section has no test patterns'; Section = @{ testCommand = @('pwsh', '{testFile}') }; Want = 'Not known: the settings file on main gives no test patterns (testRecord.testPaths).' }
        @{ What = 'the section has an empty list of test patterns'; Section = @{ testCommand = @('pwsh', '{testFile}'); testPaths = @() }; Want = 'Not known: the settings file on main gives no test patterns (testRecord.testPaths).' }
    ) {
        $plan = Get-SfPlan (New-SfTestSettings $Section) @(@{ path = 'tests/unit/A.Tests.ps1'; status = 'added' })
        $plan.Problem | Should -BeExactly $Want
        @($plan.Files).Count | Should -Be 0
        $plan.Command | Should -BeNullOrEmpty
    }

    It 'has a problem for a changed file with a status it does not know, or a path that leaves the repository' -ForEach @(
        @{ Changed = @{ path = 'tests/unit/A.Tests.ps1'; status = 'unmerged' } }
        @{ Changed = @{ path = '../outside/A.Tests.ps1'; status = 'added' } }
        @{ Changed = @{ path = 'tests/../../A.Tests.ps1'; status = 'added' } }
        @{ Changed = @{ path = '/etc/A.Tests.ps1'; status = 'added' } }
        @{ Changed = @{ path = 'C:/x/A.Tests.ps1'; status = 'added' } }
        @{ Changed = @{ path = 'tests\unit\A.Tests.ps1'; status = 'added' } }
    ) {
        (Get-SfPlan (New-SfTestSettings $script:mainSection) @($Changed)).Problem | Should -BeLike 'Not known: *'
    }
}

Describe 'git''s list of changed files (ConvertFrom-SfGitNameStatus)' {

    It 'reads the -z form of git diff --name-status --no-renames' {
        $nul = [string][char]0
        $text = (@('A', 'tests/a b.ps1', 'M', 'src/x.ps1', 'D', 'old.ps1', 'T', 'link') -join $nul) + $nul
        $out = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertFrom-SfGitNameStatus -Text $t }
        @($out | ForEach-Object { "$($_.status):$($_.path)" }) | Should -Be @('added:tests/a b.ps1', 'modified:src/x.ps1', 'removed:old.ps1', 'changed:link')
    }

    It 'refuses a status it does not know, a rename, or a record with no path' -ForEach @(
        @{ Text = "R100$([char]0)a$([char]0)b$([char]0)" }
        @{ Text = "X$([char]0)a$([char]0)" }
        @{ Text = "A$([char]0)" }
    ) {
        { InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) ConvertFrom-SfGitNameStatus -Text $t } } | Should -Throw
    }

    It 'reads an empty diff as no changed file' {
        @(InModuleScope SoftwareFactory { ConvertFrom-SfGitNameStatus -Text '' }).Count | Should -Be 0
    }
}

Describe 'the two runs (Invoke-SfTestRecordRun)' {

    BeforeEach {
        $script:mainRoot = Join-Path $TestDrive 'main'
        $script:baseRoot = Join-Path $TestDrive 'base'
        $script:headRoot = Join-Path $TestDrive 'head'
        $script:resultPath = Join-Path $TestDrive 'result.json'
        foreach ($d in $script:mainRoot, $script:baseRoot, $script:headRoot) { $null = New-Item -ItemType Directory -Force -Path (Join-Path $d '.factory') }
        [System.IO.File]::WriteAllText((Join-Path $script:mainRoot '.factory/settings.json'), (New-SfTestSettingsText -Section $script:mainSection))
        # The job branch changes its own settings: another command and other patterns.
        $headSection = @{ testCommand = @('evil', '{testFile}'); testPaths = @('src/**') }
        [System.IO.File]::WriteAllText((Join-Path $script:headRoot '.factory/settings.json'), (New-SfTestSettingsText -Section $headSection))
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $script:headRoot 'tests/unit')
        [System.IO.File]::WriteAllText((Join-Path $script:headRoot 'tests/unit/A.Tests.ps1'), 'the new test')
        if (Test-Path -LiteralPath $script:resultPath) { Remove-Item -LiteralPath $script:resultPath }

        $script:calls = [System.Collections.Generic.List[object]]::new()
        Mock -ModuleName SoftwareFactory Get-SfTestRecordChangedFiles {
            @([pscustomobject]@{ path = 'tests/unit/A.Tests.ps1'; status = 'added' }, [pscustomobject]@{ path = 'src/a.ps1'; status = 'modified' }, [pscustomobject]@{ path = '.factory/settings.json'; status = 'modified' })
        }
    }

    It 'runs main''s command on each new test, on the base with the head''s test file, then on the head, and writes a PROVEN-shaped result' {
        Mock -ModuleName SoftwareFactory Invoke-SfTestProcess {
            $script:calls.Add([pscustomobject]@{ Arguments = @($Arguments); Folder = $WorkingDirectory; Copied = (Test-Path -LiteralPath (Join-Path $WorkingDirectory 'tests/unit/A.Tests.ps1')) })
            $code = if ($WorkingDirectory -like '*base') { 1 } else { 0 }
            [pscustomobject]@{ Started = $true; ExitCode = $code; Reason = $null }
        }
        $doc = Invoke-SfTestRecordRun -MainRoot $script:mainRoot -BaseRoot $script:baseRoot -HeadRoot $script:headRoot -Job 7 -HeadCommit $script:head -BaseCommit $script:base -MainCommit $script:main -ResultPath $script:resultPath
        $script:calls.Count | Should -Be 2
        @($script:calls[0].Arguments) | Should -Be @('-NoProfile', '-File', 'tools/test.ps1', 'tests/unit/A.Tests.ps1') -Because 'main''s command, with {testFile} as the path; never the head''s'
        $script:calls[0].Folder | Should -BeExactly $script:baseRoot
        $script:calls[0].Copied | Should -BeTrue -Because 'the base run has the head''s new test file'
        $script:calls[1].Folder | Should -BeExactly $script:headRoot
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfTestProcess -Times 2 -Exactly -ParameterFilter { $FilePath -ceq 'pwsh' }
        $doc.result | Should -BeExactly 'ran'
        @($doc.tests).Count | Should -Be 1
        $doc.tests[0].base | Should -BeExactly 'fail'
        $doc.tests[0].head | Should -BeExactly 'pass'
        $written = [System.IO.File]::ReadAllText($script:resultPath)
        $check = InModuleScope SoftwareFactory -Parameters @{ j = $written } { param($j) ConvertFrom-SfTestRunResult -Json $j }
        $check.Result | Should -BeExactly 'ok'
        Get-SfVerdict -Tests $check.Document.tests | Should -BeExactly 'PROVEN'
    }

    It 'a command that could not start gives a not-known result, with no tests: no verdict' {
        Mock -ModuleName SoftwareFactory Invoke-SfTestProcess { [pscustomobject]@{ Started = $false; ExitCode = $null; Reason = 'The command pwsh is not on this runner.' } }
        $doc = Invoke-SfTestRecordRun -MainRoot $script:mainRoot -BaseRoot $script:baseRoot -HeadRoot $script:headRoot -Job 7 -HeadCommit $script:head -BaseCommit $script:base -MainCommit $script:main -ResultPath $script:resultPath
        $doc.result | Should -BeExactly 'not-known'
        $doc.Contains('tests') | Should -BeFalse
        $doc.reason | Should -BeLike 'Not known: *'
        $comment = InModuleScope SoftwareFactory -Parameters @{ d = $doc } { param($d) ConvertTo-SfTestRecordComment -Result $d }
        $comment.Body | Should -BeNullOrEmpty
    }

    It 'a test that did not end in its time limit gives a not-known result' {
        Mock -ModuleName SoftwareFactory Invoke-SfTestProcess { [pscustomobject]@{ Started = $true; ExitCode = $null; Reason = 'The test did not end in 1800 seconds.' } }
        $doc = Invoke-SfTestRecordRun -MainRoot $script:mainRoot -BaseRoot $script:baseRoot -HeadRoot $script:headRoot -Job 7 -HeadCommit $script:head -BaseCommit $script:base -MainCommit $script:main -ResultPath $script:resultPath
        $doc.result | Should -BeExactly 'not-known'
    }

    It 'main''s settings with no test command gives a not-known result and runs nothing' {
        [System.IO.File]::WriteAllText((Join-Path $script:mainRoot '.factory/settings.json'), (New-SfTestSettingsText -Section @{ testPaths = @('tests/**') }))
        Mock -ModuleName SoftwareFactory Invoke-SfTestProcess { throw 'no run may start' }
        $doc = Invoke-SfTestRecordRun -MainRoot $script:mainRoot -BaseRoot $script:baseRoot -HeadRoot $script:headRoot -Job 7 -HeadCommit $script:head -BaseCommit $script:base -MainCommit $script:main -ResultPath $script:resultPath
        $doc.result | Should -BeExactly 'not-known'
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfTestProcess -Times 0 -Exactly
        Test-Path -LiteralPath $script:resultPath | Should -BeTrue -Because 'the post job reads a not-known result, and posts no record'
    }

    It 'a git diff that fails gives a not-known result' {
        Mock -ModuleName SoftwareFactory Get-SfTestRecordChangedFiles { throw 'git diff ended with code 128.' }
        Mock -ModuleName SoftwareFactory Invoke-SfTestProcess { throw 'no run may start' }
        $doc = Invoke-SfTestRecordRun -MainRoot $script:mainRoot -BaseRoot $script:baseRoot -HeadRoot $script:headRoot -Job 7 -HeadCommit $script:head -BaseCommit $script:base -MainCommit $script:main -ResultPath $script:resultPath
        $doc.result | Should -BeExactly 'not-known'
    }

    It 'no new test: a ran result with no tests, so the verdict is NO TEST, and no command starts' {
        Mock -ModuleName SoftwareFactory Get-SfTestRecordChangedFiles { @([pscustomobject]@{ path = 'src/a.ps1'; status = 'modified' }) }
        Mock -ModuleName SoftwareFactory Invoke-SfTestProcess { throw 'no run may start' }
        $doc = Invoke-SfTestRecordRun -MainRoot $script:mainRoot -BaseRoot $script:baseRoot -HeadRoot $script:headRoot -Job 7 -HeadCommit $script:head -BaseCommit $script:base -MainCommit $script:main -ResultPath $script:resultPath
        $doc.result | Should -BeExactly 'ran'
        @($doc.tests).Count | Should -Be 0
        Get-SfVerdict -Tests $doc.tests | Should -BeExactly 'NO TEST'
    }
}

Describe 'the boundary of the two runs, with real local processes' {
    # The two boundary functions run local processes only: pwsh of this
    # session with no window, and local git in a repository under TestDrive.

    It 'Invoke-SfTestProcess gives the exit code of a test, and passes a path with a ; as one argument' {
        $folder = Join-Path $TestDrive 'proc'
        $null = New-Item -ItemType Directory -Force -Path $folder
        [System.IO.File]::WriteAllText((Join-Path $folder 'run.ps1'), 'param($File) if ($File -ceq ''a;b.ps1'') { exit 0 } else { exit 3 }')
        $pwsh = [System.Environment]::ProcessPath
        $ok = InModuleScope SoftwareFactory -Parameters @{ e = $pwsh; f = $folder } { param($e, $f) Invoke-SfTestProcess -FilePath $e -Arguments @('-NoProfile', '-NonInteractive', '-File', 'run.ps1', 'a;b.ps1') -WorkingDirectory $f -TimeoutSeconds 120 }
        $ok.Started | Should -BeTrue
        $ok.ExitCode | Should -Be 0 -Because 'the path reached the script as one argument, with no shell'
        $bad = InModuleScope SoftwareFactory -Parameters @{ e = $pwsh; f = $folder } { param($e, $f) Invoke-SfTestProcess -FilePath $e -Arguments @('-NoProfile', '-NonInteractive', '-File', 'run.ps1', 'other.ps1') -WorkingDirectory $f -TimeoutSeconds 120 }
        $bad.ExitCode | Should -Be 3
    }

    It 'Invoke-SfTestProcess says a program that is not there did not start, with no exit code' {
        $out = InModuleScope SoftwareFactory -Parameters @{ f = $TestDrive } { param($f) Invoke-SfTestProcess -FilePath 'sf-no-such-program-7f3a' -WorkingDirectory $f -TimeoutSeconds 5 }
        $out.Started | Should -BeFalse
        $out.ExitCode | Should -BeNullOrEmpty
    }

    It 'Get-SfTestRecordChangedFiles reads a real git diff of two commits, with a rename as a removal and an addition' {
        $repo = Join-Path $TestDrive 'repo'
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $repo 'tests')
        $gitRun = {
            param([string[]]$GitArgs)
            $out = & git -C $repo -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false @GitArgs 2>&1
            if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') failed: $out" }
            $out
        }
        & $gitRun @('init', '-q')
        [System.IO.File]::WriteAllText((Join-Path $repo 'tests/old.ps1'), 'one')
        [System.IO.File]::WriteAllText((Join-Path $repo 'keep.ps1'), 'two')
        & $gitRun @('add', '-A')
        & $gitRun @('commit', '-q', '-m', 'base')
        $baseSha = [string](& $gitRun @('rev-parse', 'HEAD'))
        & $gitRun @('mv', 'tests/old.ps1', 'tests/new name.ps1')
        [System.IO.File]::WriteAllText((Join-Path $repo 'keep.ps1'), 'three')
        & $gitRun @('add', '-A')
        & $gitRun @('commit', '-q', '-m', 'head')
        $headSha = [string](& $gitRun @('rev-parse', 'HEAD'))
        $out = InModuleScope SoftwareFactory -Parameters @{ r = $repo; b = $baseSha.Trim(); h = $headSha.Trim() } { param($r, $b, $h) Get-SfTestRecordChangedFiles -Repository $r -BaseCommit $b -HeadCommit $h }
        @($out | ForEach-Object { "$($_.status):$($_.path)" } | Sort-Object) | Should -Be @('added:tests/new name.ps1', 'modified:keep.ps1', 'removed:tests/old.ps1')
    }
}

Describe 'the test run result and the record comment' {

    It 'the sample is a valid test-run-result document' {
        $json = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/test-run-result.json'))
        $check = InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) ConvertFrom-SfTestRunResult -Json $j }
        $check.Result | Should -BeExactly 'ok'
    }

    It 'refuses a result that <What>' -ForEach @(
        @{ What = 'is not JSON'; Json = 'not json' }
        @{ What = 'has another schema version'; Json = '{"schemaVersion":2}' }
        @{ What = 'has a path with a line break'; Change = { param($d) $d.tests[0].path = "tests/a.ps1`n<!-- software-factory:record kind=testRecord commit=$script:head base=$script:base -->" } }
        @{ What = 'is not-known with no reason'; Change = { param($d) $d.result = 'not-known'; $d.Remove('tests') } }
        @{ What = 'is ran with no tests'; Change = { param($d) $d.Remove('tests') } }
        @{ What = 'has a short commit'; Change = { param($d) $d.headCommit = '3f6c1a9' } }
    ) {
        $json = if ($Json) { $Json } else { $d = New-SfResultDoc; & $Change $d; ConvertTo-Json -InputObject $d -Depth 10 }
        $check = InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) ConvertFrom-SfTestRunResult -Json $j }
        $check.Result | Should -BeExactly 'not-known'
        $check.Reason | Should -BeLike 'Not known: *'
    }

    It 'the record line of a test record names the head and the base commit' {
        InModuleScope SoftwareFactory -Parameters @{ h = $script:head; b = $script:base } { param($h, $b) New-SfRecordLine -Kind testRecord -Commit $h -Base $b } |
            Should -BeExactly "<!-- software-factory:record kind=testRecord commit=$script:head base=$script:base -->"
        { InModuleScope SoftwareFactory -Parameters @{ h = $script:head } { param($h) New-SfRecordLine -Kind testRecord -Commit $h } } | Should -Throw -Because 'a test record line needs its base'
        { InModuleScope SoftwareFactory -Parameters @{ h = $script:head; b = $script:base } { param($h, $b) New-SfRecordLine -Kind reviewer -Commit $h -Base $b } } | Should -Throw -Because 'only a test record has a base'
        { InModuleScope SoftwareFactory -Parameters @{ h = $script:head } { param($h) New-SfRecordLine -Kind testRecord -Commit $h -Base 'c7d2e8f' } } | Should -Throw
    }

    It 'the comment of a <Want> result reads back through the merge proof''s reader as a trusted test record, and the guard <Guard>' -ForEach @(
        @{ Want = 'PROVEN'; Tests = @(@{ path = 'tests/a.ps1'; base = 'fail'; head = 'pass' }); Guard = 'allows' }
        @{ Want = 'PASSES ON BASE'; Tests = @(@{ path = 'tests/a.ps1'; base = 'pass'; head = 'pass' }); Guard = 'refuses' }
        @{ Want = 'FAILS ON HEAD'; Tests = @(@{ path = 'tests/a.ps1'; base = 'fail'; head = 'fail' }); Guard = 'refuses' }
        @{ Want = 'NO TEST'; Tests = @(); Guard = 'refuses' }
    ) {
        $doc = New-SfResultDoc -Tests $Tests
        $made = InModuleScope SoftwareFactory -Parameters @{ d = $doc } { param($d) ConvertTo-SfTestRecordComment -Result $d }
        $made.Problem | Should -BeNullOrEmpty
        $lines = $made.Body.TrimEnd("`n").Split("`n")
        $lines[0] | Should -BeExactly "Verdict: $Want"
        $lines[-1] | Should -BeExactly "<!-- software-factory:record kind=testRecord commit=$script:head base=$script:base -->"
        $source = @{ kind = 'testRecord'; login = 'contoso-test-runner[bot]'; performedViaGitHubApp = 'contoso-test-runner' }
        $comment = @{ id = 501; body = $made.Body; user = @{ login = $source.login }; performed_via_github_app = @{ slug = $source.performedViaGitHubApp }
            created_at = '2026-12-05T10:00:00Z'; updated_at = '2026-12-05T10:00:00Z'; html_url = 'https://github.com/contoso/target/issues/7#issuecomment-501' }
        $rec = InModuleScope SoftwareFactory -Parameters @{ c = $comment; s = $source; h = $script:head } { param($c, $s, $h) Get-SfJobRecord -Comments @($c) -TrustedSources @($s) -Kind testRecord -HeadCommit $h }
        $rec.found | Should -BeTrue
        $rec.verdict | Should -BeExactly $Want
        $rec.commit | Should -BeExactly $script:head
        $rec.base | Should -BeExactly $script:base

        $proof = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/merge-proof.json'))) -AsHashtable
        $proof.testRecord = [ordered]@{ found = $true; verdict = $rec.verdict; commit = $rec.commit; baseCommit = $rec.base; source = $source }
        $decision = Test-SfMergeAllowed -ProofJson (ConvertTo-Json -InputObject $proof -Depth 30) | ConvertFrom-Json -AsHashtable
        if ($Guard -eq 'allows') { $decision.decision | Should -BeExactly 'allow' }
        else {
            $decision.decision | Should -BeExactly 'refuse'
            @($decision.reasons | ForEach-Object { $_.check }) | Should -Be @('testRecord')
        }
    }

    It 'writes no comment for a result that <What>' -ForEach @(
        @{ What = 'is not-known'; Doc = { New-SfResultDoc -Result 'not-known' -Reason 'Not known: the command did not start.' } }
        # The schema gives a not-known result no tests. The comment builder
        # holds the rule itself too: a not-known result with a list of tests
        # that would give PROVEN still gives no comment.
        @{ What = 'is not-known, with a list of tests'; Doc = { $d = New-SfResultDoc -Result 'not-known' -Reason 'Not known: a test did not end in 1800 seconds.'; $d['tests'] = @((New-SfTestRun)); $d } }
        @{ What = 'has a result that is not pass or fail'; Doc = { New-SfResultDoc -Tests @(@{ path = 'tests/a.ps1'; base = 'error'; head = 'pass' }) } }
    ) {
        $made = InModuleScope SoftwareFactory -Parameters @{ d = (& $Doc) } { param($d) ConvertTo-SfTestRecordComment -Result $d }
        $made.Body | Should -BeNullOrEmpty
        $made.Problem | Should -BeLike 'Not known: *'
    }
}

Describe 'the post job posts one record, only for the job and the commits it was asked for (Publish-SfTestRecord)' {

    BeforeEach {
        $script:resultPath = Join-Path $TestDrive 'result.json'
        [System.IO.File]::WriteAllText($script:resultPath, (ConvertTo-Json -InputObject (New-SfResultDoc) -Depth 10))
        Mock -ModuleName SoftwareFactory Add-SfTestRecordComment { @{ id = 9001 } }
    }

    It 'posts the record comment on the job ticket' {
        $out = Publish-SfTestRecord -Repository 'contoso/target' -Job 7 -HeadCommit $script:head -BaseCommit $script:base -ResultPath $script:resultPath
        $out.Posted | Should -BeTrue
        Should -Invoke -ModuleName SoftwareFactory Add-SfTestRecordComment -Times 1 -Exactly -ParameterFilter {
            $Repository -ceq 'contoso/target' -and $Issue -eq 7 -and $Body.StartsWith('Verdict: PROVEN') -and $Body.Contains("commit=$script:head base=$script:base")
        }
    }

    It 'posts nothing when the result is for <What>' -ForEach @(
        @{ What = 'another job'; Job = 8; Head = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'; Base = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7' }
        @{ What = 'another head commit'; Job = 7; Head = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a'; Base = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7' }
        @{ What = 'another base commit'; Job = 7; Head = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'; Base = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a' }
    ) {
        $out = Publish-SfTestRecord -Repository 'contoso/target' -Job $Job -HeadCommit $Head -BaseCommit $Base -ResultPath $script:resultPath
        $out.Posted | Should -BeFalse
        $out.Reason | Should -BeLike 'Not known: *'
        Should -Invoke -ModuleName SoftwareFactory Add-SfTestRecordComment -Times 0 -Exactly
    }

    It 'posts nothing for a not-known result, or a result file that is missing' {
        [System.IO.File]::WriteAllText($script:resultPath, (ConvertTo-Json -InputObject (New-SfResultDoc -Result 'not-known' -Reason 'Not known: the command did not start.') -Depth 10))
        (Publish-SfTestRecord -Repository 'contoso/target' -Job 7 -HeadCommit $script:head -BaseCommit $script:base -ResultPath $script:resultPath).Posted | Should -BeFalse
        Remove-Item -LiteralPath $script:resultPath
        (Publish-SfTestRecord -Repository 'contoso/target' -Job 7 -HeadCommit $script:head -BaseCommit $script:base -ResultPath $script:resultPath).Posted | Should -BeFalse
        Should -Invoke -ModuleName SoftwareFactory Add-SfTestRecordComment -Times 0 -Exactly
    }
}

Describe 'settings version 6: the test command and the test patterns (SF-TEST-RECORD-WRITER-1)' {

    It 'reads testCommand and testPaths of a version 6 file' {
        $s = New-SfTestSettings $script:mainSection
        $s.schemaVersion | Should -Be 10
        @($s.testRecord.testCommand) | Should -Be @($script:mainSection.testCommand)
        @($s.testRecord.testPaths) | Should -Be @($script:mainSection.testPaths)
    }

    It 'refuses a test command that <What>' -ForEach @(
        @{ What = 'has no {testFile} item'; Command = @('pwsh', '-File', 'run.ps1'); Want = '*testRecord.testCommand*{testFile}*' }
        @{ What = 'has two {testFile} items'; Command = @('pwsh', '{testFile}', '{testFile}'); Want = '*testRecord.testCommand*{testFile}*' }
        @{ What = 'starts with {testFile}'; Command = @('{testFile}', 'pwsh'); Want = '*testRecord.testCommand*{testFile}*' }
        @{ What = 'is empty'; Command = @(); Want = '*testRecord.testCommand*' }
    ) {
        { New-SfTestSettings @{ testCommand = $Command; testPaths = @('tests/**') } } | Should -Throw -ExpectedMessage $Want
    }

    It 'refuses a version <Version> file with testCommand or testPaths of version 6, by name' -ForEach @(
        @{ Version = 3 }, @{ Version = 4 }, @{ Version = 5 }
    ) {
        $text = New-SfTestSettingsText -Section @{ testPaths = @('tests/**') } -Version $Version
        { Read-SfTargetSettings -Json $text } | Should -Throw -ExpectedMessage "*schema version $Version, and it has the field testRecord.testPaths of version 6. Set schemaVersion to 6."
    }

    It 'reads a version 5 file with a testRecord section of version 5 as version 10' {
        $s = Read-SfTargetSettings -Json (New-SfTestSettingsText -Section @{ notNeededPaths = @('docs/**') } -Version 5)
        $s.schemaVersion | Should -Be 10
        @($s.testRecord.notNeededPaths) | Should -Be @('docs/**')
    }

    It 'the move of version 5 to version 6 changes the version only, keeps each field in its order, and the reader accepts the result' {
        $v5 = New-SfTestSettingsText -Section @{ notNeededPaths = @('docs/**') } -Version 5
        $moved = InModuleScope SoftwareFactory -Parameters @{ t = $v5 } { param($t) ConvertTo-SfSettingsVersion6 -Text $t }
        $before = @((ConvertFrom-Json -InputObject $v5).PSObject.Properties.Name)
        $after = ConvertFrom-Json -InputObject $moved
        @($after.PSObject.Properties.Name) | Should -Be $before
        $after.schemaVersion | Should -Be 6
        $after.testRecord.notNeededPaths | Should -Be @('docs/**')
        ($after | ConvertTo-Json -Depth 20) -replace '"schemaVersion": 6', '"schemaVersion": 5' | Should -BeExactly ((ConvertFrom-Json -InputObject $v5) | ConvertTo-Json -Depth 20)
        (Read-SfTargetSettings -Json $moved).schemaVersion | Should -Be 10
    }

    It 'the move of version 5 to version 6 refuses a text of version <Version>' -ForEach @(@{ Version = 4 }, @{ Version = 6 }) {
        $text = New-SfTestSettingsText -Section $null -Version $Version
        { InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion6 -Text $t } } | Should -Throw -ExpectedMessage '*not of schema version 5*'
    }

    # SF-DECIDER-1: the newest version was 7. SF-ROUTE-BUILDER-HOST-1: it was 8. SF-MERGE-WORKFLOW-1: it was 9. SF-RISKY-GLOB-1: it is 10 now.
    It 'the newest move runs a version 5 file to version 10, and gives a version 10 file back as it is' {
        $v5 = New-SfTestSettingsText -Section $null -Version 5
        $v10 = New-SfTestSettingsText -Section $null -Version 10
        $a = InModuleScope SoftwareFactory -Parameters @{ t = $v5 } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' }
        (ConvertFrom-Json $a).schemaVersion | Should -Be 10
        InModuleScope SoftwareFactory -Parameters @{ t = $v10 } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' } | Should -BeExactly $v10
    }
}
