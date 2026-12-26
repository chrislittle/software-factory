#Requires -Version 7
<#
.SYNOPSIS
    SF-TEST-PARALLEL-1: write tests/test-timings.json - the measured seconds
    of each test file, which tools/Invoke-SfPesterParallel.ps1 balances its
    groups on - from the saved output of a run.

.DESCRIPTION
    tools/Invoke-SfPesterParallel.ps1 -ShowTimings writes one line for each
    test file it ran: "sf-test-seconds <seconds> <file>". This tool reads
    those lines and writes the timings file.

    SF-CI-BALANCE-1: it also reads one line for each top-level Describe block
    of a heavy file ("sf-block-seconds <seconds> <file> <block name>"), and
    writes them as "blocks". The runner cuts a very heavy file into parts on
    them. The time of a file that ran in parts is the sum of its blocks: each
    part reads the whole file and runs its set-up again, so the times of the
    parts added up are more than the file takes. A block that is no longer in
    its file is removed.

    In GitHub Actions each share writes these lines without a switch, and a
    line may start with GitHub's time stamp. There are two ways to give logs:

    -RunPath: SEVERAL RUNS OF CI, one folder for each run (SF-CI-FAST-TIMES-1).
    Use this for the plan of CI. A GitHub machine can be many times slower
    than the others, and the logs of one run cannot show it. The rule:
    1. A job is compared with the other runs, on the test files it ran, for
       its own system. A job that took 3 times as long or more is left out, by
       name. Each file counts one time. A job that ran few files can look slow
       when half of them became slower, so read the names.
    2. Each file and each block gets, for each system, the median of the runs
       that are left. For an even count it is the lower of the two middle
       ones, as in the split: a machine fault only makes a time longer.
    3. The larger of the two systems is written.
    A file that ran in parts gets the sum of its blocks, so it does not matter
    if the runs cut it in different ways. The tool says on how many runs the
    times rest. Give 3 runs or more, all newer than the last large change of
    the tests: the median of old runs hides a test that became slower.

    -LogPath: THE LOGS OF ONE RUN. Each file and each block keeps its larger
    time. So give the logs of all the shares, of Linux and of Windows,
    together. A slow machine spoils these times, and the tool cannot see it.

    A log of a share says its system, its share, its split and its commit, but
    not its run. So the folder says the run. The tool stops when the logs of
    one run do not fit together, and when one log is in two runs.

    The tool warns, by name, when the logs have no time for a test file, for a
    part of one, or for a Describe block of a file whose other blocks have one.

    A file this output does not name keeps the time the timings file gives
    it. A file that is no longer in the test folder is removed. The names are
    in ordinal order, so the file changes only where a time changes. A run
    never writes the timings file by itself: every run reads the same numbers
    from the commit, so every run makes the same split.

    Measure with one group (-Groups 1) when you can: groups that run at the
    same time share the processor, so their times are larger and less even.

.PARAMETER LogPath
    The output of ONE run: saved output of tools/Invoke-SfPesterParallel.ps1
    -ShowTimings, or of tools/Invoke-SfTests.ps1 -ShowTimings, or the logs of
    the shares of one CI run.

.PARAMETER RunPath
    One folder for each CI run. Its name is the name of the run, for example
    the run id. It holds the log of each job of the run as <any name>.log, one
    file for each job. A log of a job that runs no share is not used.

.PARAMETER Source
    What the file says the times were measured on. With -RunPath the tool
    writes the runs and the rule itself, after this text.

.PARAMETER TestRoot
    The test folder the file names are relative to. Default tests/unit.

.PARAMETER OutPath
    Default tests/test-timings.json.

.EXAMPLE
    ./tools/Invoke-SfTests.ps1 -TestsOnly -Groups 1 -ShowTimings *> pester.log
    ./tools/Update-SfTestTimings.ps1 -LogPath pester.log

.EXAMPLE
    ./tools/Update-SfTestTimings.ps1 -RunPath (Get-ChildItem <folder of the runs> -Directory).FullName
#>
[CmdletBinding()]
param(
    # Required for a run. Not Mandatory: a Mandatory parameter makes a
    # dot-source (the tests load the functions so) wait for a keyboard.
    [Parameter()][string[]]$LogPath,
    [Parameter()][string[]]$RunPath,
    [Parameter()][string]$Source = 'one group on a PC',
    [Parameter()][string]$TestRoot = (Join-Path $PSScriptRoot '..' 'tests' 'unit'),
    [Parameter()][string]$OutPath = (Join-Path $PSScriptRoot '..' 'tests' 'test-timings.json')
)

$ErrorActionPreference = 'Stop'

function Get-SfTimingLines {
    <#
    .SYNOPSIS
        The seconds of each test file named in a text, by file. A log can put
        a time stamp before each line, so the line may start anywhere. A file
        named twice keeps its larger time. The line of a part of a file is
        not the time of a file (Get-SfCutFiles).
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $found = @{}
    foreach ($m in [regex]::Matches($Text, '(?m)sf-test-seconds (\d+(?:\.\d+)?) (\S+\.Tests\.ps1)\s*$')) {
        $value = [double]::Parse($m.Groups[1].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $key = $m.Groups[2].Value
        if (-not $found.ContainsKey($key) -or $found[$key] -lt $value) { $found[$key] = $value }
    }
    $found
}

function Get-SfCutFiles {
    <# The files that a text names as run in parts: "sf-test-seconds <seconds> <file> (part 2 of 3)". #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    [regex]::Matches($Text, '(?m)sf-test-seconds \d+(?:\.\d+)? (\S+\.Tests\.ps1) \(part \d+ of \d+\)\s*$') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
}

function Get-SfMissingTimings {
    <#
    .SYNOPSIS
        The test files, and the parts of a cut file, that no log has a time
        for: the logs of only some shares give an old and a new time in one
        file. A name counts by its exact text. In ordinal order.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string[]]$Texts, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Present)
    $whole = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $parts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $cuts = [System.Collections.Generic.Dictionary[string, int[]]]::new([System.StringComparer]::Ordinal)
    foreach ($text in $Texts) {
        foreach ($m in [regex]::Matches($text, '(?m)sf-test-seconds \d+(?:\.\d+)? (\S+\.Tests\.ps1)(?: \(part (\d+) of (\d+)\))?\s*$')) {
            $file = $m.Groups[1].Value
            if (-not $m.Groups[2].Success) { $null = $whole.Add($file); continue }
            $of = [int]$m.Groups[3].Value
            $null = $parts.Add("$file (part $([int]$m.Groups[2].Value) of $of)")
            $cuts[$file] = [int[]]@(@(if ($cuts.ContainsKey($file)) { $cuts[$file] }) + $of | Select-Object -Unique)
        }
    }
    $missing = [string[]]@(foreach ($file in $Present) {
            if ($whole.Contains($file)) { continue }
            if (-not $cuts.ContainsKey($file)) { $file; continue }
            # Logs of two runs can cut a file in two ways: one whole set is enough.
            $least = $null
            foreach ($of in $cuts[$file]) {
                $gone = @(foreach ($n in 1..$of) { $name = "$file (part $n of $of)"; if (-not $parts.Contains($name)) { $name } })
                if ($null -eq $least -or $gone.Count -lt $least.Count) { $least = $gone }
            }
            $least
        })
    [Array]::Sort($missing, [System.StringComparer]::Ordinal)
    $missing
}

function Add-SfBlockTimingLines {
    <#
    .SYNOPSIS
        Adds the seconds of each block that a text names to -Found, by file
        and then by block name. A block named twice keeps its larger time.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Found)
    foreach ($m in [regex]::Matches($Text, '(?m)sf-block-seconds (\d+(?:\.\d+)?) (\S+\.Tests\.ps1) (\S[^\r\n]*?)\s*$')) {
        $value = [double]::Parse($m.Groups[1].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $file = $m.Groups[2].Value
        $name = $m.Groups[3].Value
        if (-not $Found.ContainsKey($file)) { $Found[$file] = @{} }
        if (-not $Found[$file].ContainsKey($name) -or $Found[$file][$name] -lt $value) { $Found[$file][$name] = $value }
    }
}

function Merge-SfBlockTimings {
    <#
    .SYNOPSIS
        The new block times: a measured block gets its new time, rounded to a
        tenth of a second; another block keeps the time it had; a block or a
        file that is not in -Present is removed. Ordered by name, ordinal.
        -Present gives the names of the blocks of each file.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Old,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Measured,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Present
    )
    $files = [string[]]@($Present.Keys)
    [Array]::Sort($files, [System.StringComparer]::Ordinal)
    $ordered = [ordered]@{}
    foreach ($file in $files) {
        $was = if ($Old.ContainsKey($file)) { $Old[$file] } else { @{} }
        $now = if ($Measured.ContainsKey($file)) { $Measured[$file] } else { @{} }
        $blocks = Merge-SfTestTimings -Old $was -Measured $now -Present ([string[]]@($Present[$file]))
        if ($blocks.Count) { $ordered[$file] = $blocks }
    }
    $ordered
}

function Get-SfCutFileSeconds {
    <#
    .SYNOPSIS
        The time of a file that ran in parts: the sum of its blocks. A block
        with no time counts as the median of the others, as it does in the
        split. $null when no block has a time.
    #>
    param([Parameter(Mandatory)][AllowNull()][System.Collections.IDictionary]$Blocks, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Present)
    if (-not $Blocks -or -not $Blocks.Count) { return $null }
    $sizes = @{}
    $ms = @{}
    foreach ($name in $Present) { $sizes[$name] = [long]0 }
    foreach ($name in $Blocks.Keys) { $ms[$name] = [long][Math]::Round([double]$Blocks[$name] * 1000) }
    $sum = [long]0
    foreach ($value in (Get-SfTestWeights -Sizes $sizes -Measured $ms).Values) { $sum += $value }
    $sum / 1000
}

function Merge-SfTestTimings {
    <#
    .SYNOPSIS
        The new timings: a measured file gets its new time, rounded to a
        tenth of a second; another file keeps the time it had; a file not in
        the test folder now is removed. Ordered by name, ordinal.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Old,
        [Parameter(Mandatory)][hashtable]$Measured,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Present
    )
    $merged = @{}
    foreach ($key in $Present) {
        if ($Measured.ContainsKey($key)) { $merged[$key] = [Math]::Round([double]$Measured[$key], 1) }
        elseif ($Old.ContainsKey($key)) { $merged[$key] = [double]$Old[$key] }
    }
    $names = [string[]]@($merged.Keys)
    [Array]::Sort($names, [System.StringComparer]::Ordinal)
    $ordered = [ordered]@{}
    foreach ($name in $names) { $ordered[$name] = $merged[$name] }
    $ordered
}

function Read-SfShareLog {
    <#
    .SYNOPSIS
        SF-CI-FAST-TIMES-1: what one log says about itself, and its times.
    .DESCRIPTION
        The form of the logs was read from 48 logs of 6 CI runs on 2026-12-26.
        A log says the operating system, the share and its split, and the
        commit that was checked out. Each of these is empty when the log does
        not say it exactly one time: nothing is guessed.
    .OUTPUTS
        Name, Text, Hash, System (Linux, Windows or empty), Share (such as
        "3 of 4"), Shares (how many share lines), Split, Commit, Parts (it
        names a part of a file), Times: the seconds by name, where a whole file
        has its own name and a block has "<file><tab><block>".
    #>
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $systems = @([regex]::Matches($Text, '##\[group\]Operating System\s*\n\S+ (Ubuntu|Microsoft Windows)\b') | ForEach-Object { $_.Groups[1].Value })
    $shares = @([regex]::Matches($Text, '\bShare (\d+ of \d+) \(split ([0-9a-f]+)\): '))
    $commits = @([regex]::Matches($Text, ' log -1 --format=%H\s*\n\S+ ([0-9a-f]{40})\s*\n') | ForEach-Object { $_.Groups[1].Value })
    $times = Get-SfTimingLines -Text $Text
    $blocks = @{}
    Add-SfBlockTimingLines -Text $Text -Found $blocks
    foreach ($file in $blocks.Keys) { foreach ($block in $blocks[$file].Keys) { $times["$file`t$block"] = $blocks[$file][$block] } }
    [pscustomobject]@{
        Name   = $Name
        Text   = $Text
        Hash   = [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Text)))
        System = if ($systems.Count -ne 1) { '' } elseif ($systems[0] -eq 'Ubuntu') { 'Linux' } else { 'Windows' }
        Share  = if ($shares.Count -eq 1) { $shares[0].Groups[1].Value } else { '' }
        Shares = $shares.Count
        Split  = if ($shares.Count -eq 1) { $shares[0].Groups[2].Value } else { '' }
        Commit = if ($commits.Count -eq 1) { $commits[0] } else { '' }
        Parts  = [bool]@(Get-SfCutFiles -Text $Text).Count
        Times  = $times
    }
}

function Get-SfRunMixErrors {
    <#
    .SYNOPSIS
        SF-CI-FAST-TIMES-1: why these logs cannot be the logs of one run, one
        sentence each, with the first two logs that do not fit. Only what a
        log says is compared.
    #>
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Logs)
    foreach ($group in @($Logs | Where-Object { $_.System -and $_.Share } | Group-Object { "$($_.System) share $($_.Share)" } | Where-Object Count -gt 1)) {
        "$(@($group.Group.Name)[0..1] -join ' and ') are each $($group.Name)."
    }
    foreach ($what in 'Commit', 'Split') {
        $kinds = @($Logs | Where-Object { $_.$what } | Group-Object $what)
        if ($kinds.Count -gt 1) { "$($kinds[0].Group[0].Name) and $($kinds[1].Group[0].Name) have a different $($what.ToLowerInvariant())." }
    }
}

function Get-SfLowerMedian {
    <# The middle value, and for an even count the lower of the two, as in Get-SfTestWeights. #>
    param([Parameter(Mandatory)][double[]]$Values)
    $sorted = [double[]]@($Values)
    [Array]::Sort($sorted)
    $sorted[[int][Math]::Floor(($sorted.Count - 1) / 2)]
}

function Get-SfJobSlowness {
    <#
    .SYNOPSIS
        SF-CI-FAST-TIMES-1: how many times longer a job took than the other
        runs. $null when no other run has a time to compare with.
    .DESCRIPTION
        The median, over the test files of this job, of the time of the file
        divided by its median time in the other runs on the same system. A
        file counts one time, so one file that became slower does not make the
        machine slow, however many blocks it has. For a file that this job or
        the other runs cut, the sum of the blocks that both have is compared.
        A time below 1 s in the other runs is not used: it says little about a
        machine.
    #>
    param([Parameter(Mandatory)]$Log, [Parameter(Mandatory)][object[]]$Logs)
    $others = @($Logs | Where-Object { $_.System -eq $Log.System -and $_.Run -cne $Log.Run })
    $here = @{}
    $usual = @{}
    foreach ($key in $Log.Times.Keys) {
        $there = [double[]]@(foreach ($other in $others) { if ($other.Times.ContainsKey($key)) { $other.Times[$key] } })
        if (-not $there.Count) { continue }
        $file, $block = $key -split "`t"
        # The whole time of a file wins over its blocks.
        $name = if ($block) { "$file`tblocks" } else { $file }
        $here[$name] = $Log.Times[$key] + $(if ($here.ContainsKey($name)) { $here[$name] } else { 0.0 })
        $usual[$name] = (Get-SfLowerMedian -Values $there) + $(if ($usual.ContainsKey($name)) { $usual[$name] } else { 0.0 })
    }
    $ratios = [System.Collections.Generic.List[double]]::new()
    foreach ($name in $here.Keys) {
        $file, $block = $name -split "`t"
        if ($block -and $here.ContainsKey($file)) { continue }
        if ($usual[$name] -ge 1) { $ratios.Add($here[$name] / $usual[$name]) }
    }
    if ($ratios.Count) { Get-SfLowerMedian -Values $ratios.ToArray() }
}

function Get-SfRunTimings {
    <#
    .SYNOPSIS
        SF-CI-FAST-TIMES-1: the times of several runs as one time for each
        file and each block. The help of the tool gives the rule.
    .DESCRIPTION
        The limit of 3 is between what was measured on 2026-12-26 in 48 jobs
        of 6 runs: 47 jobs took 0.70 to 1.51 times as long as the other runs,
        and the job on the slow machine 6.4 times.
    .OUTPUTS
        Logs (those that count), Out (those that are left out), Odd (those far
        faster than the others), Value (the seconds by name) and Runs (by system, then by name: how many runs gave a time). Each log
        gets the property Slowness.
    #>
    param([Parameter(Mandatory)][object[]]$Logs)
    $limit = 3.0
    # On the log itself, not in a table by its name: a.log and A.log are two
    # logs on Linux, and a table here ignores case.
    foreach ($log in $Logs) { Add-Member -InputObject $log -NotePropertyName Slowness -NotePropertyValue (Get-SfJobSlowness -Log $log -Logs $Logs) -Force }
    $isSlow = { param($Log) $null -ne $Log.Slowness -and $Log.Slowness -ge $limit }
    $out = @($Logs | Where-Object { & $isSlow $_ })
    $kept = @($Logs | Where-Object { -not (& $isSlow $_) })
    # Compared again without the slow jobs: a job that is far faster than most
    # says that most machines were slow, or that the tests became faster.
    $odd = @(foreach ($log in $kept) {
            $again = Get-SfJobSlowness -Log $log -Logs $kept
            if ($null -ne $again -and $again -le 1 / $limit) { $log }
        })
    $value = @{}
    $runs = @{}
    foreach ($system in @($kept | ForEach-Object System | Sort-Object -Unique)) {
        $all = @{}
        foreach ($log in @($kept | Where-Object System -EQ $system)) {
            foreach ($key in $log.Times.Keys) {
                if (-not $all.ContainsKey($key)) { $all[$key] = [System.Collections.Generic.List[double]]::new() }
                $all[$key].Add($log.Times[$key])
            }
        }
        $runs[$system] = @{}
        foreach ($key in $all.Keys) {
            $runs[$system][$key] = $all[$key].Count
            $median = Get-SfLowerMedian -Values $all[$key].ToArray()
            if (-not $value.ContainsKey($key) -or $value[$key] -lt $median) { $value[$key] = $median }
        }
    }
    [pscustomobject]@{ Logs = $kept; Out = $out; Odd = $odd; Value = $value; Runs = $runs }
}

function Read-SfRunFolder {
    <#
    .SYNOPSIS
        SF-CI-FAST-TIMES-1: the share logs of one CI run, from its folder. It
        stops on a log that it cannot place: a time with no known system or
        share would be a guess.
    #>
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { throw "-RunPath needs one folder for each run, and '$Path' is not a folder." }
    $folder = [System.IO.DirectoryInfo]::new((Resolve-Path -LiteralPath $Path).Path)
    $logs = @(foreach ($file in @(Get-ChildItem -LiteralPath $folder.FullName -Filter '*.log' -File | Sort-Object Name)) {
            $log = Read-SfShareLog -Name "$($folder.Name)/$($file.Name)" -Text ([System.IO.File]::ReadAllText($file.FullName))
            if (-not $log.Times.Count -and -not $log.Parts -and -not $log.Shares) { continue }
            if ($log.Shares -gt 1) { throw "$($log.Name) holds the output of $($log.Shares) shares. Save the log of each job as one file." }
            $gone = @(foreach ($what in 'System', 'Share', 'Commit') { if (-not $log.$what) { $what.ToLowerInvariant() } })
            if ($gone.Count) { throw "$($log.Name) does not say its $($gone -join ', '), so its times have no place. -RunPath takes the whole log of each job of a CI run." }
            Add-Member -InputObject $log -NotePropertyName Run -NotePropertyValue $folder.Name
            Add-Member -InputObject $log -NotePropertyName Job -NotePropertyValue "$($log.System) share $($log.Share) of run $($folder.Name)"
            $log
        })
    if (-not $logs.Count) { throw "The folder '$($folder.FullName)' has no log of a share (*.log)." }
    $mix = @(Get-SfRunMixErrors -Logs $logs)
    if ($mix.Count) { throw "The logs in '$($folder.FullName)' are not the logs of one run: $($mix[0]) Put the logs of each run in a folder of its own." }
    $logs
}

function Get-SfUntimedBlocks {
    <#
    .SYNOPSIS
        SF-CI-FAST-TIMES-1: the Describe blocks that no log has a time for, as
        "<file> (<block>)". Only a file with the time of another block: a file
        of under 30 s that ran whole writes no block time. -Timed has the names
        "<file><tab><block>", and -Blocks the blocks of each file now.
    #>
    param([Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Timed, [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Blocks)
    $files = [string[]]@($Blocks.Keys)
    [Array]::Sort($files, [System.StringComparer]::Ordinal)
    foreach ($file in $files) {
        $all = @($Blocks[$file] | Where-Object { $_ })
        $gone = @($all | Where-Object { -not $Timed.ContainsKey("$file`t$_") })
        if ($gone.Count -lt $all.Count) { foreach ($block in $gone) { "$file ($block)" } }
    }
}

function Format-SfNameList {
    <# The first 10 names, in ordinal order, and how many more there are. #>
    param([Parameter(Mandatory)][string[]]$Names)
    $sorted = [string[]]@($Names)
    [Array]::Sort($sorted, [System.StringComparer]::Ordinal)
    ($sorted | Select-Object -First 10 | Join-String -Separator ', ') + $(if ($sorted.Count -gt 10) { " and $($sorted.Count - 10) more" })
}

function Get-SfRunReport {
    <#
    .SYNOPSIS
        SF-CI-FAST-TIMES-1: what the tool says about the runs. Text, and Warn
        for what the reader must look at. -Blocks gives the names of the blocks
        that each file has now, and -Cut the files that a log that counts has
        in parts.
    #>
    param([Parameter(Mandatory)]$Result, [Parameter(Mandatory)][object[]]$All, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Present, [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Blocks, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Cut)
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $say = { param([string]$Text, [bool]$Warn = $true) [pscustomobject]@{ Warn = $Warn; Text = $Text } }
    foreach ($log in $Result.Out) {
        & $say "$($log.Job) took $(([double]$log.Slowness).ToString('0.0', $inv)) times as long as the same tests in the other runs: a slow machine. Its times are left out."
    }
    foreach ($log in $Result.Odd) {
        & $say "$($log.Job) was over 3 times faster than the same tests in most runs. Most of those machines were slow, or the tests became faster. Look at the logs, and give other runs."
    }
    foreach ($log in $All) {
        if (-not $log.Times.Count) { & $say "$($log.Job) has no time in its log." }
    }
    foreach ($group in @($All | Group-Object Run)) {
        foreach ($system in 'Linux', 'Windows') {
            $mine = @($group.Group | Where-Object System -EQ $system)
            if (-not $mine.Count) { & $say "Run $($group.Name) has no log of $system."; continue }
            $of = [int]($mine[0].Share -split ' ')[-1]
            $lost = @(1..$of | Where-Object { $mine.Share -notcontains "$_ of $of" })
            if ($lost.Count) { & $say "Run $($group.Name) has no log of $system share $($lost -join ', ') of $of." }
        }
    }
    foreach ($system in @($Result.Runs.Keys | Sort-Object)) {
        $runs = $Result.Runs[$system]
        $counts = @{}
        foreach ($file in $Present) {
            if ($runs.ContainsKey($file)) { $counts[$file] = $runs[$file]; continue }
            # A file that ran in parts: each of its blocks. A block that is
            # gone from the file does not count.
            foreach ($block in @($Blocks[$file])) { if ($block -and $runs.ContainsKey("$file`t$block")) { $counts["$file ($block)"] = $runs["$file`t$block"] } }
        }
        if (-not $counts.Count) { continue }
        $span = $counts.Values | Measure-Object -Minimum -Maximum
        $few = Format-SfNameList -Names @($counts.Keys | Where-Object { $counts[$_] -eq $span.Minimum })
        $uneven = $span.Minimum -lt $span.Maximum
        $least = if ($uneven -and $span.Minimum -gt 1) { " The least: $few." } else { '' }
        $from = if ($uneven) { "$($span.Minimum) to $($span.Maximum)" } else { "$($span.Maximum)" }
        & $say "${system}: each time is the median of $from runs.$least" $false
        if ($uneven -and $span.Minimum -eq 1) { & $say "The $system times of these rest on 1 run, so a slow machine cannot be found there: $few." }
        if ($span.Maximum -eq 1) { & $say "The $system times rest on 1 run, so a slow machine cannot be found. Give 3 runs or more." }
        if ($span.Maximum -eq 2) { & $say "The $system times rest on 2 runs, so two slow machines cannot be found. Give 3 runs or more." }
        $missing = @(Get-SfMissingTimings -Texts ([string[]]@($Result.Logs | Where-Object System -EQ $system | ForEach-Object Text)) -Present $Present)
        if ($missing.Count) { & $say "The $system logs that count have no time for $($missing.Count) test files or parts: $($missing -join ', ')." }
        $untimed = @(Get-SfUntimedBlocks -Timed $runs -Blocks $Blocks)
        if ($untimed.Count) { & $say "The $system logs that count have no time for $($untimed.Count) Describe blocks: $(Format-SfNameList -Names $untimed)." }
        foreach ($file in $Cut) {
            $lost = @($Result.Logs | Where-Object { $_.System -eq $system -and $_.Times.ContainsKey($file) -and -not @($_.Times.Keys -like "$([WildcardPattern]::Escape($file))`t*").Count })
            if ($lost.Count) { & $say "$file ran in parts in some runs, so its time is the sum of its blocks. On $system, these runs ran it whole with no time for a block, so they do not count for it: $($lost.Run -join ', ')." }
        }
    }
}

if ($MyInvocation.InvocationName -eq '.') { return }
if ($LogPath -and $RunPath) { throw 'Give -LogPath or -RunPath, not both: -LogPath is one run, and -RunPath is several.' }
if (-not $LogPath -and -not $RunPath) { throw 'Give -RunPath: one folder with the logs for each CI run. Or give -LogPath: the saved output of one run with -ShowTimings.' }
# The runner's own functions: which blocks a file has, and how a block with no
# time counts, are decided there. A dot-source runs nothing.
. (Join-Path $PSScriptRoot 'Invoke-SfPesterParallel.ps1')

$measured = @{}
$blockSeconds = @{}
$cutFiles = @{}
$texts = [System.Collections.Generic.List[string]]::new()
$result = $null
$ciShare = $false
if ($RunPath) {
    $runLogs = @(foreach ($folder in $RunPath) { Read-SfRunFolder -Path $folder })
    $same = @($RunPath | ForEach-Object { [System.IO.DirectoryInfo]::new((Resolve-Path -LiteralPath $_).Path).Name } | Group-Object | Where-Object Count -gt 1)
    if ($same.Count) { throw "Two folders have the name $($same.Name -join ', '), so one run would count two times. Give each run one time." }
    $same = @($runLogs | Group-Object Hash | Where-Object Count -gt 1)
    if ($same.Count) { throw "These are one log, so its run would count two times: $($same[0].Group.Name -join ', ')." }
    if (-not @($runLogs | Where-Object { $_.Times.Count }).Count) { throw 'The logs name no test file time (no "sf-test-seconds" line).' }
    $result = Get-SfRunTimings -Logs $runLogs
    foreach ($log in $result.Logs) {
        $texts.Add($log.Text)
        foreach ($key in @(Get-SfCutFiles -Text $log.Text)) { $cutFiles[$key] = $true }
    }
    foreach ($key in $result.Value.Keys) {
        $file, $block = $key -split "`t"
        if (-not $block) { $measured[$file] = $result.Value[$key]; continue }
        if (-not $blockSeconds.ContainsKey($file)) { $blockSeconds[$file] = @{} }
        $blockSeconds[$file][$block] = $result.Value[$key]
    }
    # A file that only some runs cut: its blocks have a time in each run, and
    # the whole file only in the others.
    foreach ($file in $cutFiles.Keys) {
        if (-not $blockSeconds.ContainsKey($file)) { continue }
        $measured.Remove($file)
        foreach ($table in $result.Runs.Values) { $table.Remove($file) }
    }
    $rule = "the median of the CI runs $(@($runLogs.Run | Select-Object -Unique) -join ', ') for each system (the lower middle one for an even count), then the larger of $(@($result.Runs.Keys | Sort-Object) -join ' and ')"
    if ($result.Out.Count) { $rule += "; left out as slow machines: $($result.Out.Job -join ', ')" }
    $Source = if ($PSBoundParameters.ContainsKey('Source')) { "$Source; $rule" } else { $rule }
}
else {
    $oneRun = @(foreach ($log in $LogPath) { Read-SfShareLog -Name $log -Text ([System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $log).Path)) })
    $mix = @(Get-SfRunMixErrors -Logs $oneRun)
    if ($mix.Count) { throw "-LogPath takes the logs of one run, and these are of more than one: $($mix[0]) Put the logs of each run in a folder of its own, and give the folders with -RunPath." }
    $ciShare = [bool]@($oneRun | Where-Object Shares).Count
}
foreach ($log in @($LogPath)) {
    if (-not $log) { continue }
    $text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $log).Path)
    $texts.Add($text)
    Add-SfBlockTimingLines -Text $text -Found $blockSeconds
    foreach ($key in @(Get-SfCutFiles -Text $text)) { $cutFiles[$key] = $true }
    $lines = Get-SfTimingLines -Text $text
    foreach ($key in $lines.Keys) { if (-not $measured.ContainsKey($key) -or $measured[$key] -lt $lines[$key]) { $measured[$key] = $lines[$key] } }
}
if (-not $measured.Count -and -not $cutFiles.Count) {
    throw 'The output names no test file time (no "sf-test-seconds" line). Give the output of a run with -ShowTimings.'
}

$root = (Resolve-Path -LiteralPath $TestRoot).Path
$present = @(Get-ChildItem -LiteralPath $root -Filter '*.Tests.ps1' -Recurse -File |
        ForEach-Object { [System.IO.Path]::GetRelativePath($root, $_.FullName).Replace('\', '/') })
# The tables here ignore case, so two such files would share one time. The
# runner refuses them too (Get-SfSplitErrors).
$twins = @($present | Group-Object | Where-Object Count -gt 1 | ForEach-Object { $_.Group -join ', ' })
if ($twins.Count) { throw "The names of these test files differ only in case: $($twins -join '; '). Rename one." }
$old = @{}
$oldBlocks = @{}
if (Test-Path -LiteralPath $OutPath -PathType Leaf) {
    $data = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $OutPath).Path) | ConvertFrom-Json
    foreach ($prop in @($data.seconds.PSObject.Properties)) { $old[[string]$prop.Name] = [double]$prop.Value }
    $ms = Read-SfBlockTimings -Path $OutPath
    foreach ($file in $ms.Keys) {
        $oldBlocks[$file] = @{}
        foreach ($name in $ms[$file].Keys) { $oldBlocks[$file][$name] = $ms[$file][$name] / 1000 }
    }
}
$presentBlocks = @{}
foreach ($file in @($present | Where-Object { $blockSeconds.ContainsKey($_) -or $oldBlocks.ContainsKey($_) })) {
    $presentBlocks[$file] = @((Get-SfTestBlocks -Path (Join-Path $root $file)).Blocks | ForEach-Object Key)
}
$blocks = Merge-SfBlockTimings -Old $oldBlocks -Measured $blockSeconds -Present $presentBlocks
foreach ($file in $cutFiles.Keys) {
    if ($measured.ContainsKey($file) -or -not $presentBlocks.ContainsKey($file)) { continue }
    $sum = Get-SfCutFileSeconds -Blocks $blocks[$file] -Present $presentBlocks[$file]
    if ($null -ne $sum) { $measured[$file] = $sum }
}
$seconds = Merge-SfTestTimings -Old $old -Measured $measured -Present $present
$out = [ordered]@{
    about    = 'SF-TEST-PARALLEL-1: the seconds of each test file, which tools/Invoke-SfPesterParallel.ps1 balances its groups on. Written by tools/Update-SfTestTimings.ps1; a test run only reads it.'
    measured = [DateTime]::UtcNow.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    source   = $Source
    seconds  = $seconds
}
if ($blocks.Count) { $out.blocks = $blocks }
$json = ($out | ConvertTo-Json -Depth 4) -replace "`r`n", "`n"
$fullOut = [System.IO.Path]::GetFullPath($OutPath)
[System.IO.File]::WriteAllText($fullOut, $json + "`n", [System.Text.UTF8Encoding]::new($false))
$measuredHere = @($present | Where-Object { $measured.ContainsKey($_) }).Count
Write-Host ('{0}: {1} test files measured, {2} kept from before, {3} with no time.' -f $fullOut, $measuredHere, (@($seconds.Keys).Count - $measuredHere), ($present.Count - @($seconds.Keys).Count))
if ($result) {
    foreach ($line in @(Get-SfRunReport -Result $result -All $runLogs -Present $present -Blocks $presentBlocks -Cut ([string[]]@($cutFiles.Keys | Where-Object { $presentBlocks.ContainsKey($_) } | Sort-Object)))) {
        if ($line.Warn) { Write-Host (Format-SfWarningLine -InActions $false -Text $line.Text) -ForegroundColor Yellow } else { Write-Host $line.Text }
    }
}
if ($ciShare) { Write-Host 'These are the logs of one run, so the tool cannot see a slow machine. Give several runs with -RunPath for the plan of CI.' }
# With -RunPath the report names these for each system.
$missing = @(if (-not $result) { Get-SfMissingTimings -Texts $texts -Present $present })
$timed = @{}
foreach ($file in $blockSeconds.Keys) { foreach ($block in $blockSeconds[$file].Keys) { $timed["$file`t$block"] = $true } }
$untimed = @(if (-not $result) { Get-SfUntimedBlocks -Timed $timed -Blocks $presentBlocks })
if ($untimed.Count) { Write-Host (Format-SfWarningLine -InActions $false -Text "The logs have no time for $($untimed.Count) Describe blocks: $(Format-SfNameList -Names $untimed).") -ForegroundColor Yellow }
if ($missing.Count) {
    Write-Host (Format-SfWarningLine -InActions $false -Text "The logs have no time for $($missing.Count) test files or parts: $($missing -join ', '). Give the logs of all the shares.") -ForegroundColor Yellow
}
