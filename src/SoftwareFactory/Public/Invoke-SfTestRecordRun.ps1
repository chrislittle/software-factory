function Invoke-SfTestRecordRun {
    <#
    .SYNOPSIS
        The run job of the test record workflow: runs the new or changed
        tests on the merge base and on the head commit, and writes the test
        run result.
    .DESCRIPTION
        Design section 5, The test record, What writes it
        (SF-TEST-RECORD-WRITER-1). The workflow checks out three commits in
        three folders, and calls this function from the module copy of main:
        - -MainRoot: main at the run's commit (-MainCommit). Its
          .factory/settings.json gives the test command and the test
          patterns. Nothing else of the job branch is read as a setting.
        - -BaseRoot: the merge base (-BaseCommit). Each new or changed test
          file is copied into it from the head before the base run.
        - -HeadRoot: the head commit (-HeadCommit), with the history that
          holds the merge base: git diff gives the changed files.

        Each test file runs alone, first in -BaseRoot, then in -HeadRoot,
        with the test command of main: its first item is the program, and
        the item {testFile} becomes the path of the file. Exit code 0 is a
        pass; any other exit code is a fail.

        The function always writes one test run result to -ResultPath
        (schemas/test-run-result.schema.json), and gives it back as a
        hashtable. Its result is not-known, with no tests, when main's
        settings file cannot be read or gives no test command or patterns,
        git diff fails, a file cannot be copied, a command does not start,
        or a test does not end in its time limit. The post job posts no
        record for a not-known result (hard rule 13).
    .EXAMPLE
        Invoke-SfTestRecordRun -MainRoot ./main -BaseRoot ./base -HeadRoot ./head -Job 7 -HeadCommit $head -BaseCommit $base -MainCommit $main -ResultPath ./result.json
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$MainRoot,
        [Parameter(Mandatory)][string]$BaseRoot,
        [Parameter(Mandatory)][string]$HeadRoot,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Job,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$HeadCommit,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$BaseCommit,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$MainCommit,
        [Parameter(Mandatory)][string]$ResultPath,
        [Parameter()][ValidateRange(1, 7200)][int]$TimeoutSeconds = 1800
    )
    # .NET file calls need absolute paths (powershell-traps skill).
    $mainFull = [System.IO.Path]::GetFullPath($MainRoot)
    $baseFull = [System.IO.Path]::GetFullPath($BaseRoot)
    $headFull = [System.IO.Path]::GetFullPath($HeadRoot)
    $resultFull = [System.IO.Path]::GetFullPath($ResultPath)

    $doc = [ordered]@{ schemaVersion = 1; job = $Job; headCommit = $HeadCommit; baseCommit = $BaseCommit; mainCommit = $MainCommit; result = 'not-known' }
    $finish = {
        param($why)
        if ($why) { $doc['reason'] = $why } else { $doc['result'] = 'ran' }
        [System.IO.File]::WriteAllText($resultFull, (ConvertTo-Json -InputObject $doc -Depth 10), [System.Text.UTF8Encoding]::new($false))
        $doc
    }

    try { $settings = Read-SfTargetSettings -Json ([System.IO.File]::ReadAllText((Join-Path $mainFull '.factory/settings.json'))) }
    catch { return (& $finish 'Not known: the test record run cannot read the settings file on main.') }
    try { $changed = @(Get-SfTestRecordChangedFiles -Repository $headFull -BaseCommit $BaseCommit -HeadCommit $HeadCommit) }
    catch { return (& $finish 'Not known: git could not list the files that the head commit changes.') }
    $plan = Get-SfTestRunPlan -Settings $settings -ChangedFiles $changed
    if ($plan.Problem) { return (& $finish $plan.Problem) }

    # The base run has the head's new and changed test files.
    foreach ($file in $plan.Files) {
        try {
            $from = Join-Path $headFull $file
            $to = Join-Path $baseFull $file
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($to))
            [System.IO.File]::Copy($from, $to, $true)
        }
        catch { return (& $finish 'Not known: the test record run could not copy a test file of the head commit into the checkout of the merge base.') }
    }

    $program = $plan.Command[0]
    $tests = [System.Collections.Generic.List[object]]::new()
    foreach ($file in $plan.Files) {
        $arguments = [string[]]@($plan.Command | Select-Object -Skip 1 | ForEach-Object { if ($_ -ceq '{testFile}') { $file } else { $_ } })
        $entry = [ordered]@{ path = $file; base = $null; head = $null }
        foreach ($side in @(@('base', $baseFull), @('head', $headFull))) {
            $ran = Invoke-SfTestProcess -FilePath $program -Arguments $arguments -WorkingDirectory $side[1] -TimeoutSeconds $TimeoutSeconds
            if (-not $ran.Started) { return (& $finish 'Not known: the test command did not start.') }
            if ($null -eq $ran.ExitCode) { return (& $finish "Not known: a test did not end in $TimeoutSeconds seconds.") }
            $entry[$side[0]] = $(if ($ran.ExitCode -eq 0) { 'pass' } else { 'fail' })
        }
        $tests.Add($entry)
    }
    $doc['tests'] = @($tests)
    & $finish $null
}
