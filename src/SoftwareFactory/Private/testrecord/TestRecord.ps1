# The test record workflow's logic (SF-TEST-RECORD-WRITER-1; design section 5,
# The test record, What writes it). Pure: no call leaves the process (CLAUDE.md
# hard rule 2). The runs and the post go through the boundary
# (Private/external/TestRecordProcess.ps1, TestRecordGitHub.ps1).
#
# The rule that binds the part: it takes its script, its test command and its
# test patterns from main, never from the job branch. Get-SfTestRunPlan takes
# main's settings only; the caller reads them from the checkout of main, and
# the job branch's settings file is a changed file like any other.
#
# The verdict words come from one place (Get-SfTestRecordVerdictText): the
# guard reads the same four words (Get-SfTestRecordFinding), and a test holds
# the two to each other by giving the guard a record built here.

function Get-SfTestRecordVerdictText {
    <# The four verdicts of a test record (design section 5, The test record, The verdicts). #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Proven = 'PROVEN'; PassesOnBase = 'PASSES ON BASE'; FailsOnHead = 'FAILS ON HEAD'; NoTest = 'NO TEST' }
}

function Get-SfTestRecordWorkflowFile {
    <#
        The file name of the test record workflow in the target's
        .github/workflows/ folder. GitHub's workflow endpoints take the file
        name as the workflow id (REST, workflow runs, read 2026-12-05).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'factory-test-record.yml'
}

function Get-SfTestRecordRunName {
    <#
        The name of one run of the test record workflow (its run-name): the
        job ticket and the head commit. The coordinator finds the run of a
        head commit by this name in the list of the workflow's runs
        (display_title), so a second ask for the same head starts no second
        run (design section 5, The test record step).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$HeadCommit)
    "Test record: job $Job, commit $HeadCommit"
}

function ConvertFrom-SfGitNameStatus {
    <#
        The changed files from the output of
        git diff --name-status -z --no-renames <base> <head>: one entry
        @{ path; status } for each file, status added (A), modified (M),
        removed (D) or changed (T, a change of the file's type). -z keeps a
        path as git holds it, with no quotes. --no-renames gives a renamed
        file as its old path removed and its new path added. Throws on a
        status it does not know, or a record with no path: the caller makes
        the result Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $words = @{ 'A' = 'added'; 'M' = 'modified'; 'D' = 'removed'; 'T' = 'changed' }
    $parts = $Text.Split([char]0)
    # git ends the output with a zero byte, so the last part is empty.
    $count = $parts.Count
    if ($count -and $parts[$count - 1] -eq '') { $count-- }
    if ($count % 2 -ne 0) { throw 'git diff gave a status with no path.' }
    for ($i = 0; $i -lt $count; $i += 2) {
        $status = $parts[$i]
        $path = $parts[$i + 1]
        if (-not $words.ContainsKey($status) -or $status -cnotmatch '^[AMDT]$') { throw "git diff gave the status '$status', which the test record does not read." }
        if (-not $path) { throw 'git diff gave a status with no path.' }
        [pscustomobject]@{ path = $path; status = $words[$status] }
    }
}

function Test-SfTestRecordPath {
    <#
        True when a path is a plain path inside the repository: not empty,
        with / between folders, no backslash, no control character, not
        rooted, no drive, and no . or .. folder. A path that leaves the
        repository could make the base run copy a file outside its checkout.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Path)
    if ($Path -isnot [string] -or -not $Path) { return $false }
    if ($Path -match '[\x00-\x1F\x7F\\]' -or $Path.StartsWith('/') -or $Path -match '^[A-Za-z]:') { return $false }
    foreach ($part in $Path.Split('/')) { if ($part -eq '' -or $part -eq '.' -or $part -eq '..') { return $false } }
    $true
}

function Get-SfTestRunPlan {
    <#
    .SYNOPSIS
        The two runs of the test record workflow: the test files and the test
        command, from main's settings only.
    .DESCRIPTION
        -Settings: main's settings file, read with Read-SfTargetSettings from
        the checkout of main at the run's commit. Never the job branch's: a
        change of the job branch's settings file, workflow file or module copy
        is a changed file, never a setting (design section 5, The test record,
        From main only).
        -ChangedFiles: each file the pull request changes, @{ path; status }
        (ConvertFrom-SfGitNameStatus).

        Returns Files (the new or changed test files: added, modified or
        changed, on a pattern of testRecord.testPaths, with their case; a
        removed file is not a test; in ordinal path order), Command (the list
        of testRecord.testCommand) and Problem. Problem is a "Not known:"
        sentence, with no files and no command, when the settings file has no
        testRecord section, no test command, or no test patterns, or when a
        changed file has a status it does not know or a path that leaves the
        repository.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][PSTypeName('SoftwareFactory.TargetSettings')]$Settings,
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$ChangedFiles
    )
    $none = { param($why) [pscustomobject]@{ Files = @(); Command = $null; Problem = "Not known: $why" } }
    if (-not (Test-SfTestRecordOn -Settings $Settings)) { return (& $none 'the settings file on main has no testRecord section.') }
    $section = $Settings.testRecord
    $command = @($section['testCommand'] | Where-Object { $null -ne $_ })
    if (-not $command.Count) { return (& $none 'the settings file on main gives no test command (testRecord.testCommand).') }
    $patterns = @($section['testPaths'] | Where-Object { $_ })
    if (-not $patterns.Count) { return (& $none 'the settings file on main gives no test patterns (testRecord.testPaths).') }
    $expressions = @($patterns | ForEach-Object { ConvertFrom-SfPathGlob -Pattern $_ })

    $files = [System.Collections.Generic.List[string]]::new()
    foreach ($c in @($ChangedFiles)) {
        $path = $c.path
        $status = $c.status
        if ($status -cnotin 'added', 'modified', 'removed', 'changed') { return (& $none "a changed file has the status '$status', which the test record does not read.") }
        if (-not (Test-SfTestRecordPath -Path $path)) { return (& $none 'a changed file has a path that is not a plain path inside the repository.') }
        if ($status -ceq 'removed') { continue }
        foreach ($rx in $expressions) {
            if ([regex]::IsMatch($path, $rx, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) { $files.Add($path); break }
        }
    }
    $sorted = [string[]]@($files | Select-Object -Unique)
    [System.Array]::Sort($sorted, [System.StringComparer]::Ordinal)
    [pscustomobject]@{ Files = $sorted; Command = [string[]]$command; Problem = $null }
}

function Get-SfTestRecordVerdict {
    <#
        The verdict of the two runs (design section 5, The test record, The
        verdict), from -Tests: one entry for each new or changed test file,
        @{ path; base; head }, each result pass or fail.
        - no entry: NO TEST;
        - a file failed on the head commit: FAILS ON HEAD (it comes first:
          the builder must fix a broken head first);
        - each file passed on the merge base: PASSES ON BASE;
        - else, at least one failed on the base and each passed on the head:
          PROVEN.
        $null (Not known, never a verdict) for no list, an entry that is not
        an object, a path that is missing or named twice, or a result that
        is not exactly pass or fail.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Tests)
    if ($null -eq $Tests) { return $null }
    $words = Get-SfTestRecordVerdictText
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $headFailed = $false
    $baseFailed = $false
    foreach ($t in $Tests) {
        if ($t -isnot [System.Collections.IDictionary]) { return $null }
        $path = $t['path']
        if ($path -isnot [string] -or -not $path -or -not $seen.Add($path)) { return $null }
        if ($t['base'] -cnotin 'pass', 'fail' -or $t['head'] -cnotin 'pass', 'fail') { return $null }
        if ($t['head'] -ceq 'fail') { $headFailed = $true }
        if ($t['base'] -ceq 'fail') { $baseFailed = $true }
    }
    if (-not $seen.Count) { return $words.NoTest }
    if ($headFailed) { return $words.FailsOnHead }
    if (-not $baseFailed) { return $words.PassesOnBase }
    $words.Proven
}

function Get-SfTestRunResultSchemaText {
    <# The test-run-result schema, from schemas/ in the same clone, or module copy, as the module. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $schemaPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' '..' '..' 'schemas' 'test-run-result.schema.json'))
    [System.IO.File]::ReadAllText($schemaPath)
}

function ConvertFrom-SfTestRunResult {
    <#
        Reads the test run result that the run job wrote. Returns Result
        ('ok' or 'not-known'), Document (a hashtable, only for 'ok') and
        Reason (a "Not known:" sentence, only for 'not-known'). 'ok' needs one
        JSON object of schema version 1 that the test-run-result schema
        accepts. The document's own result can still be not-known: the caller
        reads Document.result.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Json)
    $notKnown = { param($why) [pscustomobject]@{ Result = 'not-known'; Document = $null; Reason = "Not known: $why" } }
    if (-not $Json -or -not $Json.Trim()) { return (& $notKnown 'the run job wrote no test run result.') }
    try { $doc = ConvertFrom-Json -InputObject $Json -AsHashtable -NoEnumerate -ErrorAction Stop }
    catch { return (& $notKnown 'the test run result is not valid JSON.') }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $notKnown 'the test run result is not one JSON object.') }
    # The version first, by name (schemas-and-contracts skill).
    $version = $doc['schemaVersion']
    if (($version -isnot [long] -and $version -isnot [int]) -or $version -ne 1) { return (& $notKnown 'the test run result is not of schema version 1.') }
    if (@(Test-SfWorkTypeDocument -Json $Json -SchemaText (Get-SfTestRunResultSchemaText)).Count) {
        return (& $notKnown 'the test run result does not match the test-run-result schema.')
    }
    [pscustomobject]@{ Result = 'ok'; Document = $doc; Reason = $null }
}

function ConvertTo-SfTestRecordComment {
    <#
        The body of the test record comment, from a test run result
        (design section 5, The test record, The record comment):
        - the first line is "Verdict: <verdict>" (Get-SfTestRecordVerdict);
        - one line names the two commits;
        - one line for each test file, with its result on each commit;
        - the last line is the record line, with the head commit and the
          base commit (New-SfRecordLine -Kind testRecord).
        Returns Body, or Problem (a "Not known:" sentence) with no body for a
        not-known result, or results that give no verdict. A result with no
        body gives no record.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Result)
    $refuse = { param($why) [pscustomobject]@{ Body = $null; Problem = "Not known: $why" } }
    if ($Result['result'] -cne 'ran') { return (& $refuse 'the test runs gave no answer, so the workflow writes no test record.') }
    # Two plain assignments: an if expression turns an empty list into $null,
    # and an empty list is NO TEST while no list is Not known.
    $tests = $null
    if ($Result.Contains('tests')) { $tests = @($Result['tests']) }
    $verdict = Get-SfTestRecordVerdict -Tests $tests
    if ($null -eq $verdict) { return (& $refuse 'the test run result gives no verdict.') }
    $head = [string]$Result['headCommit']
    $base = [string]$Result['baseCommit']
    $line = New-SfRecordLine -Kind testRecord -Commit $head -Base $base
    $words = @{ pass = 'passed'; fail = 'failed' }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("Verdict: $verdict")
    $lines.Add("The new or changed tests ran on the merge base $($base.Substring(0, 7)) and on the head commit $($head.Substring(0, 7)).")
    if (-not $tests.Count) { $lines.Add('The pull request adds or changes no test file.') }
    foreach ($t in $tests) { $lines.Add("- $($t['path']): $($words[[string]$t['base']]) on the merge base, $($words[[string]$t['head']]) on the head commit.") }
    $lines.Add($line)
    [pscustomobject]@{ Body = ($lines -join "`n") + "`n"; Problem = $null }
}
