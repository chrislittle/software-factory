#Requires -Version 7
<#
.SYNOPSIS
    SF-TEST-PARALLEL-1: run the Pester files as several groups at once, each
    group in its own pwsh process, and give one verdict for the whole run.

.DESCRIPTION
    Pester 5 runs every test file one after another on one core, and most of
    the time goes on each file's own start (SF-TEST-SPEED-1). On a machine
    with idle cores, groups of files in separate processes finish in a part
    of the time. The design and its lessons come from a proven runner of
    another project.

    Each group is its own pwsh process with the pinned Pester loaded and no
    window of its own (AGENTS.md section 8), so the groups share nothing in
    memory. Pester gives each test file its own TestDrive, with a new GUID
    in its name, so two groups never write one path.

    THE SPLIT IS MADE FROM DATA IN THE REPOSITORY ONLY: the measured seconds
    of each file in tests/test-timings.json, and the size of a file when no
    file of the run has a time. Every number is whole, ties go to the name in
    ordinal order, and a file is named by its path from the test folder with
    forward slashes. So two processes or two machines make the same split
    from the same commit. A split from a history kept on one machine is what
    made a file run twice or not at all, with every job green, in the other
    project.

    SF-CI-SHARD-1: -Shard and -ShardCount run ONE SHARE of the files, for a
    CI matrix of jobs. Each job makes the split of ALL the files into the
    shares again, by the same rules, and runs its own share as groups. Share 1
    also runs the gates, so it gets less of the tests. -ShardReport writes
    what the share did, and the job CI result compares the reports of all the
    shares.

    The run FAILS when a test fails, when a file cannot be read, when a group
    ends with no result, when a group does not finish in -TimeoutSeconds,
    when Pester calls a group Failed with no failure named, when a file is
    missing from the merged result or runs twice, and when no test passed.

.PARAMETER TestPath
    A folder of *.Tests.ps1 files, or one file. Default tests/unit.

.PARAMETER Groups
    How many groups run at once. 0 (the default): half the logical
    processors, at least 1, at most 6 on a PC so that the PC keeps free cores
    for other work, at most 32 on CI.

.PARAMETER PesterVersion
    The Pester version each group loads. tools/Invoke-SfTests.ps1 gives the
    version it pins.

.PARAMETER TimingsFile
    The measured seconds of each test file. Default tests/test-timings.json.
    Write it with tools/Update-SfTestTimings.ps1.

.PARAMETER TimeoutSeconds
    The time limit of the whole run. A group that does not finish in it is
    stopped, with every process it started, and the run fails.

.PARAMETER ShowTimings
    Write the seconds of each test file, one line each
    ("sf-test-seconds <seconds> <file>"), for tools/Update-SfTestTimings.ps1.

.PARAMETER Shard
    Run only this share of the files: 1 to -ShardCount. Give both or neither.

.PARAMETER ShardCount
    How many shares all the files are split into.

.PARAMETER ShardReport
    A file that gets one more line when the share PASSED:
    "share_<n>=share <n> of <count>, split <id>, files <run> of <all>". In
    CI it is the file that GITHUB_OUTPUT names, so the line is a step output.
    It is never read from the environment: a test that runs this tool in CI
    would write to the real one.

.PARAMETER GatesRan
    The caller ran the gates in this process already. Only then does share 1
    pass with no test file.

.EXAMPLE
    ./tools/Invoke-SfPesterParallel.ps1 -PesterVersion 5.9.1

.EXAMPLE
    ./tools/Invoke-SfPesterParallel.ps1 -PesterVersion 5.9.1 -Groups 1 -ShowTimings *> pester.log
#>
[CmdletBinding()]
param(
    [Parameter()][string]$TestPath = 'tests/unit',
    [Parameter()][ValidateRange(0, 32)][int]$Groups = 0,
    # Required for a run. Not Mandatory: a Mandatory parameter makes a
    # dot-source (the tests load the functions so) wait for a keyboard.
    [Parameter()][string]$PesterVersion,
    [Parameter()][string]$TimingsFile = (Join-Path $PSScriptRoot '..' 'tests' 'test-timings.json'),
    [Parameter()][ValidateRange(1, 86400)][int]$TimeoutSeconds = 3600,
    [Parameter()][switch]$ShowTimings,
    [Parameter()][ValidateRange(0, 32)][int]$Shard = 0,
    [Parameter()][ValidateRange(0, 32)][int]$ShardCount = 0,
    [Parameter()][string]$ShardReport,
    [Parameter()][switch]$GatesRan,
    # Internal: the file of test paths that ONE group runs, and where it
    # writes its result. The parent starts this same script with these.
    [Parameter()][string]$GroupFile,
    [Parameter()][string]$ResultFile,
    # Internal: the process id and start time (UTC ticks) of the parent. A
    # group stops itself when that parent is gone. The start time keeps a
    # new process with the same id from being read as the parent.
    [Parameter()][int]$ParentId,
    [Parameter()][long]$ParentStartTicks
)

$ErrorActionPreference = 'Stop'

function Get-SfDefaultTestGroups {
    <#
    .SYNOPSIS
        How many groups run at once when -Groups is not given: half the
        logical processors, at least 1. At most 6 on a PC, so that the PC
        stays usable and other sessions keep cores; at most 32 on CI.
    #>
    param([Parameter(Mandatory)][int]$Processors, [Parameter(Mandatory)][bool]$OnCi)
    $most = if ($OnCi) { 32 } else { 6 }
    [int][Math]::Max(1, [Math]::Min($most, [Math]::Floor($Processors / 2)))
}

function Get-SfTestFileSize {
    <#
    .SYNOPSIS
        A test file's size in bytes, carriage returns not counted, so a CRLF
        checkout weighs the same as an LF one.
    #>
    param([Parameter(Mandatory)][string]$Path)
    # Latin-1 maps each byte to one character, so this counts bytes exactly.
    $text = [System.Text.Encoding]::Latin1.GetString([System.IO.File]::ReadAllBytes($Path))
    [long]$text.Replace("`r", '').Length
}

function Get-SfTestKey {
    <#
    .SYNOPSIS
        A test file's name for the split and the timings file: its path from
        the test folder, with forward slashes, the same on every checkout.
    #>
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$File)
    [System.IO.Path]::GetRelativePath($Root, $File).Replace('\', '/')
}

function Read-SfTestTimings {
    <#
    .SYNOPSIS
        The measured time of each test file, in whole milliseconds, by its
        key (Get-SfTestKey). An empty table when there is no file. A file
        that cannot be read stops the run: no split is made from data that
        nothing read.
    #>
    param([Parameter(Mandatory)][string]$Path)
    $ms = @{}
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $ms }
    $data = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).Path) | ConvertFrom-Json
    if (-not $data -or $data.PSObject.Properties.Name -notcontains 'seconds' -or -not $data.seconds) {
        throw "The timings file '$Path' has no 'seconds' object."
    }
    foreach ($prop in $data.seconds.PSObject.Properties) {
        $value = [double]$prop.Value
        if ($value -lt 0) { throw "The timings file '$Path' gives $($prop.Name) a time below zero." }
        $ms[[string]$prop.Name] = [long][Math]::Round($value * 1000)
    }
    $ms
}

function Get-SfTestWeights {
    <#
    .SYNOPSIS
        Each file's weight for the split: its measured milliseconds, and for
        a file with no time the median of the measured files of this run (the
        lower of the two middle values when the count is even, so it stays a
        whole number). When no file of this run has a time, every weight is
        the size (Get-SfTestFileSize).
    #>
    param(
        [Parameter(Mandatory)][hashtable]$Sizes,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Measured
    )
    $known = [System.Collections.Generic.List[long]]::new()
    foreach ($key in $Sizes.Keys) { if ($Measured.ContainsKey($key)) { $known.Add([long]$Measured[$key]) } }
    if ($known.Count -eq 0) { return @{} + $Sizes }
    $known.Sort()
    $median = $known[[int][Math]::Floor(($known.Count - 1) / 2)]
    $weights = @{}
    foreach ($key in $Sizes.Keys) { $weights[$key] = if ($Measured.ContainsKey($key)) { [long]$Measured[$key] } else { $median } }
    $weights
}

function Split-SfTestGroups {
    <#
    .SYNOPSIS
        Share the files between groups: the heaviest first, each to the
        lightest group so far, the lower-numbered group on a tie. The first
        group starts with -FirstWeight, for work it does beside its files.
    .OUTPUTS
        An array of exactly Count arrays of keys, each in ordinal order. A
        group is empty only when there are fewer files than groups, or when
        -FirstWeight is more than the other groups get.
    #>
    param([Parameter(Mandatory)][hashtable]$Weights, [Parameter(Mandatory)][int]$Count, [Parameter()][long]$FirstWeight = 0)
    $files = [System.Collections.Generic.List[object]]::new()
    foreach ($key in $Weights.Keys) { $files.Add([pscustomobject]@{ Name = [string]$key; Weight = [long]$Weights[$key] }) }
    # The names are unique, so this order is total: the result never depends
    # on the order the table gives its keys, which differs per process.
    $files.Sort([System.Comparison[object]] {
            param($a, $b)
            $byWeight = $b.Weight.CompareTo($a.Weight)
            if ($byWeight -ne 0) { return $byWeight }
            [string]::CompareOrdinal($a.Name, $b.Name)
        })
    $totals = [long[]]::new($Count)
    $totals[0] = $FirstWeight
    $groupLists = @(for ($i = 0; $i -lt $Count; $i++) { , [System.Collections.Generic.List[string]]::new() })
    foreach ($file in $files) {
        $lightest = 0
        for ($i = 1; $i -lt $Count; $i++) { if ($totals[$i] -lt $totals[$lightest]) { $lightest = $i } }
        $groupLists[$lightest].Add($file.Name)
        $totals[$lightest] += $file.Weight
    }
    , @(foreach ($list in $groupLists) { $names = $list.ToArray(); [Array]::Sort($names, [System.StringComparer]::Ordinal); , $names })
}

function Get-SfSplitId {
    <#
    .SYNOPSIS
        A short fingerprint of the whole split, so a person can see that two
        runs of one commit split alike.
    #>
    param([Parameter(Mandatory)][object[]]$Groups)
    $lines = for ($i = 0; $i -lt $Groups.Count; $i++) { foreach ($name in @($Groups[$i])) { "$i`t$name" } }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes((@($lines) -join "`n"))
    $hex = ([System.Security.Cryptography.SHA256]::HashData($bytes) | ForEach-Object { $_.ToString('x2') }) -join ''
    $hex.Substring(0, 12)
}

function Get-SfGatesWeight {
    <#
    .SYNOPSIS
        SF-CI-SHARD-1: what the gates weigh in share 1, in the milliseconds
        of the split. 0 when the split is by size: bytes and time do not add.
    .DESCRIPTION
        In the CI run on main at 9ebfd27, PSScriptAnalyzer took 37 s while no
        group ran, and the tests took 549 s in 2 groups: so it cost 74 of
        1098 file seconds, or 6.7%. The same 70 files took 901 s when they
        were measured for tests/test-timings.json on 2026-12-24, and 6.7% of
        that is 60 s. A wrong number makes the shares less even. It never
        loses a file.
    #>
    param([Parameter(Mandatory)][bool]$ByTime)
    if ($ByTime) { [long]60000 } else { [long]0 }
}

function Format-SfShardReport {
    <#
    .SYNOPSIS
        The line one share reports (SF-CI-SHARD-1). The step "Every share made
        the same split" of .github/workflows/ci.yml reads this exact form, and
        tests/unit/CiResult.Tests.ps1 holds the two together.
    #>
    param(
        [Parameter(Mandatory)][int]$Shard,
        [Parameter(Mandatory)][int]$ShardCount,
        [Parameter(Mandatory)][string]$SplitId,
        [Parameter(Mandatory)][int]$Files,
        [Parameter(Mandatory)][int]$AllFiles
    )
    "share_$Shard=share $Shard of $ShardCount, split $SplitId, files $Files of $AllFiles"
}

function Get-SfFirstLines {
    <# The first four lines of an error message that are not blank. #>
    param([AllowNull()][AllowEmptyString()][string]$Text)
    @([string]$Text -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 4)
}

function Get-SfErrorDetail {
    <#
    .SYNOPSIS
        The full text of each error record: its whole message and its script
        stack trace. A CI log has only what the run prints, so a failure
        shows all of it, not only the first four lines (review of
        SF-TEST-PARALLEL-1).
    #>
    param([AllowNull()][object[]]$Records)
    $parts = foreach ($r in @($Records)) {
        if ($null -eq $r) { continue }
        $message = if ($r.Exception) { [string]$r.Exception.Message } else { [string]$r }
        $stack = [string]$r.ScriptStackTrace
        if ($stack) { "$message`n$stack" } else { $message }
    }
    (@($parts) -join "`n").Trim()
}

function Test-SfSameParent {
    <#
    .SYNOPSIS
        True when a process start time read in the group (-Actual, UTC
        ticks) is the parent's start time that the parent gave (-Expected):
        the two are less than half a second apart.
    .DESCRIPTION
        Review of SF-TEST-PARALLEL-1 (re-check): on Linux .NET works out a
        process start time from the boot time that each process reads for
        itself, so two processes read one parent's start time 0.4 to 2.8 ms
        apart (measured in WSL Ubuntu, pwsh on .NET 10). An exact compare
        made every group on Linux end itself in its first second. Half a
        second still tells the parent from a new process that got its id: a
        process id is not given again that fast.
    #>
    param([Parameter(Mandatory)][long]$Expected, [Parameter(Mandatory)][long]$Actual)
    [Math]::Abs($Expected - $Actual) -lt 5000000
}

function Format-SfFailureDetail {
    <#
    .SYNOPSIS
        The lines a failed run prints after its list of failures: the whole
        error and stack trace of each failure that has one, then each
        group's error output that is not empty.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Failures,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Groups
    )
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($t in $Failures) {
        if ($null -eq $t -or $t.PSObject.Properties.Name -notcontains 'detail' -or -not [string]$t.detail) { continue }
        $lines.Add("---- The full error of: $($t.name)")
        foreach ($line in ([string]$t.detail -split "`r?`n")) { $lines.Add("     $line") }
    }
    foreach ($g in $Groups) {
        $text = ([string]$g.Error).Trim()
        if (-not $text) { continue }
        $lines.Add("---- The error output of $($g.Label):")
        foreach ($line in ($text -split "`r?`n")) { $lines.Add("     $line") }
    }
    $lines.ToArray()
}

function ConvertTo-SfGroupResult {
    <#
    .SYNOPSIS
        What one group's Pester run found, as plain data for the parent: the
        counts, every failure with its reason, the run's own verdict, and the
        seconds of each file.
    .DESCRIPTION
        A Describe that throws part way through discovery leaves its
        container's Result Passed and its FailedCount 0; the error is only in
        the container's ErrorRecord. So a container with ANY error record is
        a failure, and the run's own Result and failed container count travel
        with the result, for the parent to judge too.
    #>
    param([Parameter(Mandatory)]$Result)
    [ordered]@{
        passed     = $Result.PassedCount
        failed     = $Result.FailedCount
        skipped    = $Result.SkippedCount
        run        = [ordered]@{ result = [string]$Result.Result; failedContainers = [int]$Result.FailedContainersCount }
        # Each file that holds no test at all, read per file, so the verdict
        # does not depend on which files share a group. Pester calls such a
        # file NotRun and the run Passed (measured 2026-12-14 with Pester
        # 5.9.1: a file with an empty Describe, and a file with no Describe).
        # A file that threw while Pester read it is in "files" already.
        empty      = @($Result.Containers | Where-Object { [int]$_.TotalCount -eq 0 -and $_.Result -ne 'Failed' -and -not @($_.ErrorRecord).Count } | ForEach-Object { [string]$_.Item })
        tests      = @($Result.Failed | ForEach-Object {
                [ordered]@{ name = $_.ExpandedPath; why = Get-SfFirstLines ([string]$_.ErrorRecord.Exception.Message); detail = Get-SfErrorDetail -Records $_.ErrorRecord } })
        # A file whose discovery or set-up threw has no failed TEST to show:
        # that includes a file whose container says Passed but holds an
        # error - Pester ran the tests it found before the throw, and lost
        # the rest.
        files      = @($Result.Containers | Where-Object { ($_.Result -eq 'Failed' -or @($_.ErrorRecord).Count) -and $_.FailedCount -eq 0 } | ForEach-Object {
                $kind = if ($_.PassedCount -eq 0) { 'unread' } elseif ($_.Result -ne 'Failed') { 'partial' } else { 'setup' }
                [ordered]@{ name = [string]$_.Item; kind = $kind; why = Get-SfFirstLines ([string](@($_.ErrorRecord)[0].Exception.Message)); detail = Get-SfErrorDetail -Records $_.ErrorRecord } })
        # A BeforeAll or AfterAll that throws: Pester marks the tests under it
        # failed with an EMPTY error, and keeps the reason on the block.
        blocks     = @($Result.FailedBlocks | ForEach-Object {
                [ordered]@{ name = [string]$_.ExpandedPath; why = Get-SfFirstLines ([string](@($_.ErrorRecord)[0].Exception.Message)); detail = Get-SfErrorDetail -Records $_.ErrorRecord } })
        # And a file-level BeforeAll or AfterAll, which sits on the container
        # even when some of its tests also failed.
        fileErrors = @($Result.Containers | Where-Object { @($_.ErrorRecord).Count -and $_.FailedCount -gt 0 } | ForEach-Object {
                [ordered]@{ name = [string]$_.Item; why = Get-SfFirstLines ([string](@($_.ErrorRecord)[0].Exception.Message)); detail = Get-SfErrorDetail -Records $_.ErrorRecord } })
        # Every file Pester ran, with its seconds, discovery included. The
        # parent checks that every file of the run is here exactly once.
        seconds    = @($Result.Containers | ForEach-Object { [ordered]@{ file = [string]$_.Item; s = [Math]::Round(($_.Duration + $_.DiscoveryDuration).TotalSeconds, 2) } })
    }
}

function Measure-SfGroupResult {
    <#
    .SYNOPSIS
        The parent's verdict on one group's result (read back from JSON): the
        counts to add up, and each failure to print with its reason.
    .DESCRIPTION
        A failed file counts as one failure. A failed block or a file-level
        error is a reason only: the tests it failed are counted already. A
        group whose result from Pester is not Passed, or that has a failed
        container, is a failure even when nothing else names one. So is each
        file that holds no test, and a result with no run record, which
        cannot be judged.
    #>
    param([Parameter(Mandatory)]$Group, [Parameter(Mandatory)][string]$Label)
    $failures = [System.Collections.Generic.List[object]]::new()
    $failed = [int]$Group.failed
    foreach ($t in @($Group.tests)) { if ($t) { $failures.Add($t) } }
    foreach ($f in @($Group.files)) {
        if (-not $f) { continue }
        $leaf = Split-Path ([string]$f.name) -Leaf
        $name = switch ([string]$f.kind) {
            'unread' { "could not run: $leaf" }
            'partial' { "some tests did not run, Pester stopped while it read $leaf" }
            default { "set-up or clean-up failed in $leaf" }
        }
        $failures.Add([pscustomobject]@{ name = $name; why = $f.why; detail = $f.detail }); $failed++
    }
    # A file with no test proves nothing. A file that holds only skipped or
    # only inconclusive tests has a test, and passes.
    foreach ($e in @($Group.empty)) {
        if (-not $e) { continue }
        $failures.Add([pscustomobject]@{ name = "holds no test, so it proves nothing: $(Split-Path ([string]$e) -Leaf)"; why = @() }); $failed++
    }
    foreach ($b in @($Group.blocks)) { if ($b) { $failures.Add([pscustomobject]@{ name = "set-up or clean-up failed: $($b.name)"; why = $b.why; detail = $b.detail }) } }
    foreach ($f in @($Group.fileErrors)) { if ($f) { $failures.Add([pscustomobject]@{ name = "set-up or clean-up failed in $(Split-Path ([string]$f.name) -Leaf)"; why = $f.why; detail = $f.detail }) } }
    if (-not $Group.run) {
        $failures.Add([pscustomobject]@{ name = "$Label gave a result with no run record, so the run cannot be judged"; why = @() }); $failed++
    }
    elseif ($failed -eq 0 -and ([string]$Group.run.result -ne 'Passed' -or [int]$Group.run.failedContainers -gt 0)) {
        # Only Passed passes: Failed, NotRun or a result that a new Pester
        # adds is never green. The runner before this item refused anything
        # but Passed too.
        $failures.Add([pscustomobject]@{
                name = "${Label}: Pester gave the result $($Group.run.result) with $([int]$Group.run.failedContainers) failed container(s), and named no failed test or file"
                why  = @()
            }); $failed++
    }
    [pscustomobject]@{ Passed = [int]$Group.passed; Failed = $failed; Skipped = [int]$Group.skipped; Failures = @($failures) }
}

function Merge-SfGroupResults {
    <#
    .SYNOPSIS
        The verdict of the whole run, from every group's result: the counts,
        every failure, and the seconds of each file.
    .DESCRIPTION
        -Expected holds the full path of every file the run asked for.
        -Groups holds one entry per group: Label, Data (the group's result
        read back from JSON, or $null when the group wrote none) and Error
        (what the group wrote to its error output).

        A group with no result fails the run. Every expected file must be in
        the merged result exactly once: a file missing, a file that ran twice
        and a file the run did not ask for each fail the run, even when every
        group passed. A run where no test passed proves nothing, and fails.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Expected,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Groups
    )
    $passed = 0; $failed = 0; $skipped = 0
    $failures = [System.Collections.Generic.List[object]]::new()
    $seconds = [System.Collections.Generic.List[object]]::new()
    $ran = [System.Collections.Generic.Dictionary[string, int]]::new([System.StringComparer]::Ordinal)
    foreach ($g in $Groups) {
        if ($null -eq $g.Data) {
            $failures.Add([pscustomobject]@{ name = "$($g.Label) ended without a result"; why = @(Get-SfFirstLines ([string]$g.Error)) })
            $failed++
            continue
        }
        $verdict = Measure-SfGroupResult -Group $g.Data -Label ([string]$g.Label)
        $passed += $verdict.Passed; $failed += $verdict.Failed; $skipped += $verdict.Skipped
        foreach ($t in $verdict.Failures) { $failures.Add($t) }
        foreach ($s in @($g.Data.seconds)) {
            if (-not $s) { continue }
            $seconds.Add($s)
            $full = [System.IO.Path]::GetFullPath([string]$s.file)
            $ran[$full] = 1 + $(if ($ran.ContainsKey($full)) { $ran[$full] } else { 0 })
        }
    }
    $asked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($file in $Expected) {
        $full = [System.IO.Path]::GetFullPath($file)
        $null = $asked.Add($full)
        $leaf = Split-Path $full -Leaf
        # Only a group that gave a result can say what it ran: a group with
        # no result has failed the run already.
        if (-not $ran.ContainsKey($full)) {
            if (@($Groups | Where-Object { $null -eq $_.Data }).Count -eq 0) {
                $failures.Add([pscustomobject]@{ name = "did not run: $leaf"; why = @() }); $failed++
            }
        }
        elseif ($ran[$full] -gt 1) {
            $failures.Add([pscustomobject]@{ name = "ran $($ran[$full]) times: $leaf"; why = @() }); $failed++
        }
    }
    foreach ($full in $ran.Keys) {
        if (-not $asked.Contains($full)) {
            $failures.Add([pscustomobject]@{ name = "ran, but the run did not ask for it: $(Split-Path $full -Leaf)"; why = @() }); $failed++
        }
    }
    if ($passed -eq 0) {
        $failures.Add([pscustomobject]@{ name = 'No test passed, so the run proves nothing.'; why = @() }); $failed++
    }
    [pscustomobject]@{ Passed = $passed; Failed = $failed; Skipped = $skipped; Failures = @($failures); Seconds = @($seconds) }
}

if ($MyInvocation.InvocationName -eq '.') { return }
if (-not $PesterVersion) { throw 'Give -PesterVersion: tools/Invoke-SfTests.ps1 gives the version it pins.' }

# ---------------------------------------------------------------- one group
if ($GroupFile) {
    # Review of SF-TEST-PARALLEL-1: a parent that is killed (an agent's time
    # limit, a closed terminal) runs no finally, so its groups would run on
    # with no limit (AGENTS.md section 8). Each group watches its parent on
    # a thread of its own, once a second, and stops itself when the parent
    # is gone. The start time tells the parent from a new process that got
    # the same id.
    if ($ParentId) {
        $watcher = [powershell]::Create()
        # The watch runs in a runspace of its own, so it gets the text of
        # Test-SfSameParent, not the function: one rule, in one place.
        $null = $watcher.AddScript({
                param([int]$Id, [long]$Ticks, [string]$SameText)
                $same = [scriptblock]::Create($SameText)
                while ($true) {
                    $alive = $false
                    try {
                        $parent = [System.Diagnostics.Process]::GetProcessById($Id)
                        $alive = (-not $parent.HasExited) -and (& $same $Ticks $parent.StartTime.ToUniversalTime().Ticks)
                    }
                    catch { $alive = $false }
                    # Kill($true) refuses a tree that holds the calling
                    # process (measured 2026-12-14: the group ran on), so
                    # the group ends itself alone. A process that one of
                    # its tests started ends by that test's own time limit.
                    if (-not $alive) { [System.Diagnostics.Process]::GetCurrentProcess().Kill() }
                    Start-Sleep -Seconds 1
                }
            }).AddArgument($ParentId).AddArgument($ParentStartTicks).AddArgument(${function:Test-SfSameParent}.ToString())
        $null = $watcher.BeginInvoke()
    }
    Import-Module Pester -RequiredVersion $PesterVersion -Force
    $files = @([System.IO.File]::ReadAllLines($GroupFile) | Where-Object { $_ })
    $config = New-PesterConfiguration
    $config.Run.Path = $files
    $config.Run.PassThru = $true
    $config.Output.Verbosity = 'None'
    # Pester makes and deletes a key under HKCU\Software\Pester for every
    # test file. In the other project, several Pester processes that wrote
    # that one key at once made each call take 0.4 to 1.5 s, and the suite
    # took 3 to 6 times longer. No test here uses TestRegistry, so turning
    # it off removes no coverage.
    $config.TestRegistry.Enabled = $false
    $result = Invoke-Pester -Configuration $config
    $json = ConvertTo-SfGroupResult -Result $result | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($ResultFile, $json, [System.Text.UTF8Encoding]::new($false))
    exit 0
}

# ---------------------------------------------------------------- the parent
if ([bool]$Shard -ne [bool]$ShardCount) { throw 'Give -Shard and -ShardCount together.' }
if ($Shard -gt $ShardCount) { throw "There is no share $Shard of $ShardCount." }
if ($ShardReport -and -not $Shard) { throw 'Give -ShardReport only with -Shard: a run of every file is no share.' }
if ($Shard -and (Test-Path -LiteralPath $TestPath -PathType Leaf)) { throw 'Give a folder with -Shard: one file has no shares.' }
if ($Groups -lt 1) { $Groups = Get-SfDefaultTestGroups -Processors ([Environment]::ProcessorCount) -OnCi ([bool]$env:GITHUB_ACTIONS) }
$isFile = Test-Path -LiteralPath $TestPath -PathType Leaf
$testRoot = if ($isFile) { Split-Path (Resolve-Path -LiteralPath $TestPath).Path -Parent } else { (Resolve-Path -LiteralPath $TestPath).Path }
$allFiles = if ($isFile) { @((Resolve-Path -LiteralPath $TestPath).Path) }
else { @(Get-ChildItem -LiteralPath $testRoot -Filter '*.Tests.ps1' -Recurse -File | ForEach-Object FullName) }
if (-not $allFiles.Count) { throw "No test files under '$TestPath'." }

$byKey = @{}
$sizes = @{}
foreach ($file in $allFiles) {
    $key = Get-SfTestKey -Root $testRoot -File $file
    $byKey[$key] = $file
    $sizes[$key] = Get-SfTestFileSize -Path $file
}
$measured = Read-SfTestTimings -Path $TimingsFile
$weights = Get-SfTestWeights -Sizes $sizes -Measured $measured
$byTime = @($sizes.Keys | Where-Object { $measured.ContainsKey($_) }).Count

# SF-CI-SHARD-1: the split of ALL the files into the shares, the same in every
# job. The files of this run are then the files of one share.
$runFiles = $allFiles
if ($Shard) {
    $shares = Split-SfTestGroups -Weights $weights -Count $ShardCount -FirstWeight (Get-SfGatesWeight -ByTime ([bool]$byTime))
    $shareId = Get-SfSplitId -Groups $shares
    $shareKeys = @($shares[$Shard - 1])
    $runFiles = @($shareKeys | ForEach-Object { $byKey[$_] })
    $shareWeights = @{}
    foreach ($key in $shareKeys) { $shareWeights[$key] = $weights[$key] }
    $weights = $shareWeights
    Write-Host ('Share {0} of {1} (split {2}): {3} of {4} test files.' -f $Shard, $ShardCount, $shareId, $runFiles.Count, $allFiles.Count) -ForegroundColor Cyan
    $reportLine = Format-SfShardReport -Shard $Shard -ShardCount $ShardCount -SplitId $shareId -Files $runFiles.Count -AllFiles $allFiles.Count
    $reportFile = if ($ShardReport) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ShardReport) }
    if (-not $runFiles.Count) {
        if ($Shard -ne 1 -or -not $GatesRan) {
            Write-Host "  FAIL share $Shard of $ShardCount has no test file, so it proves nothing. Use fewer shares." -ForegroundColor Red
            exit 1
        }
        Write-Host '  This share ran the gates only.' -ForegroundColor Green
        if ($reportFile) { [System.IO.File]::AppendAllText($reportFile, "$reportLine`n") }
        exit 0
    }
}
$count = [Math]::Min($Groups, $runFiles.Count)
$split = Split-SfTestGroups -Weights $weights -Count $count
$splitId = Get-SfSplitId -Groups $split
$basis = if ($byTime) { "by measured time, $byTime of $($allFiles.Count) files measured" } else { 'by size, no file has a measured time' }

# Every group's list of files, result and output live under one run folder.
# A run that was killed leaves its folder, and the next run removes any older
# than a day: far longer than a suite, so a run in another worktree never
# loses a folder it still uses.
$scratchRoot = Join-Path ([System.IO.Path]::GetTempPath()) 'sf-tests'
Get-ChildItem -LiteralPath $scratchRoot -Directory -Filter 'run-*' -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
$work = Join-Path $scratchRoot "run-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$null = New-Item -ItemType Directory -Path $work -Force

$started = Get-Date
# The groups keep the caller's temporary folder. Pester gives each test file a
# TestDrive with a new GUID in its name, and the factory names its own temp
# files with a new GUID, so two groups never write one path. A test that
# counted the whole temporary folder met other processes' folders; it now
# counts a folder of its own (CloudWorkerStart.Tests.ps1).
# A temporary folder per group was tried and measured on 2026-12-14: its
# longer path made the worker clone path of PcWorkerStart.Tests.ps1 178
# characters long, past the factory's limit of 160, and 43 tests failed.
$procs = [System.Collections.Generic.List[object]]::new()
$parentTicks = [System.Diagnostics.Process]::GetCurrentProcess().StartTime.ToUniversalTime().Ticks
for ($i = 0; $i -lt $split.Count; $i++) {
    $groupFile = Join-Path $work "group-$i.txt"
    $groupResult = Join-Path $work "result-$i.json"
    [System.IO.File]::WriteAllLines($groupFile, [string[]]@($split[$i] | ForEach-Object { $byKey[$_] }))
    $argList = @('-NoProfile', '-NonInteractive', '-File', $PSCommandPath, '-GroupFile', $groupFile, '-ResultFile', $groupResult, '-PesterVersion', $PesterVersion,
        '-ParentId', $PID, '-ParentStartTicks', $parentTicks)
    $procs.Add([pscustomobject]@{
            Index = $i; ResultFile = $groupResult; Files = @($split[$i]).Count; Error = (Join-Path $work "err-$i.txt"); TimedOut = $false
            Process = Start-Process -FilePath ([System.Environment]::ProcessPath) -ArgumentList $argList -NoNewWindow -PassThru `
                -RedirectStandardOutput (Join-Path $work "out-$i.txt") -RedirectStandardError (Join-Path $work "err-$i.txt")
        })
}
Write-Host ("Pester {0}: {1} test files in {2} groups at once (split {3}, {4})..." -f $PesterVersion, $runFiles.Count, $procs.Count, $splitId, $basis) -ForegroundColor Cyan

# One wait with a fixed limit for the whole run. A group still running at the
# limit is stopped with every process it started, and has no result.
# Review of SF-TEST-PARALLEL-1: the wait is in short slices, so a stop of this
# script (Ctrl+C, or a host that stops it) lands between them, and the
# finally then stops every group that still runs. A parent that is killed
# runs no finally: each group watches its parent for that case.
$deadline = $started.AddSeconds($TimeoutSeconds)
try {
    foreach ($g in $procs) {
        while (-not $g.Process.WaitForExit(500)) {
            if ((Get-Date) -ge $deadline) {
                $g.TimedOut = $true
                try { $g.Process.Kill($true) } catch { Write-Warning "Group $($g.Index + 1) could not be stopped: $($_.Exception.Message)" }
                $null = $g.Process.WaitForExit(10000)
                break
            }
        }
    }
}
finally {
    foreach ($g in $procs) {
        if (-not $g.Process.HasExited) {
            try { $g.Process.Kill($true) } catch { Write-Warning "Group $($g.Index + 1) could not be stopped: $($_.Exception.Message)" }
        }
    }
}

$groupResults = foreach ($g in $procs) {
    $label = "group $($g.Index + 1) ($($g.Files) files)"
    $data = $null
    # What the group wrote to its error output, read before the run folder
    # is removed: it is printed when the run fails.
    $errText = [string](Get-Content -LiteralPath $g.Error -Raw -ErrorAction SilentlyContinue)
    if ($g.TimedOut) {
        $errText = ("It did not finish in $TimeoutSeconds s and was stopped.`n" + $errText).Trim()
    }
    elseif (Test-Path -LiteralPath $g.ResultFile) {
        $data = [System.IO.File]::ReadAllText($g.ResultFile) | ConvertFrom-Json
    }
    [pscustomobject]@{ Label = $label; Data = $data; Error = $errText }
}
$merged = Merge-SfGroupResults -Expected $runFiles -Groups @($groupResults)
Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue

if ($ShowTimings) {
    foreach ($s in @($merged.Seconds | Sort-Object { Get-SfTestKey -Root $testRoot -File ([string]$_.file) })) {
        $key = Get-SfTestKey -Root $testRoot -File ([string]$s.file)
        Write-Host ('sf-test-seconds {0} {1}' -f ([double]$s.s).ToString('0.00', [System.Globalization.CultureInfo]::InvariantCulture), $key)
    }
}

$elapsed = [Math]::Round(((Get-Date) - $started).TotalSeconds)
$colour = if ($merged.Failed) { 'Red' } else { 'Green' }
Write-Host ("{0} passed, {1} failed, {2} skipped ({3} groups, {4} s)" -f $merged.Passed, $merged.Failed, $merged.Skipped, $procs.Count, $elapsed) -ForegroundColor $colour
foreach ($t in $merged.Failures) {
    Write-Host ("  FAIL {0}" -f $t.name) -ForegroundColor Red
    foreach ($line in @($t.why)) { if ($line) { Write-Host ("       {0}" -f ([string]$line).Trim()) -ForegroundColor DarkRed } }
}
# Review of SF-TEST-PARALLEL-1: a CI log holds only what the run prints, so a
# failed run prints the whole error and stack trace of each failure, and what
# each group wrote to its error output.
if ($merged.Failed) {
    foreach ($line in @(Format-SfFailureDetail -Failures $merged.Failures -Groups @($groupResults))) { Write-Host $line }
}
if ($merged.Failed) { exit 1 }
# Only a share that passed reports, so CI result has no report of any other.
if ($Shard -and $reportFile) { [System.IO.File]::AppendAllText($reportFile, "$reportLine`n") }
exit 0
