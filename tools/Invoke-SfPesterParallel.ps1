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

    SF-CI-BALANCE-1: ONE VERY HEAVY FILE IS CUT INTO PARTS by its top-level
    Describe blocks, because one file in one process set the lower limit of
    the whole run. So the split shares out units: a whole file, or a part of
    a file, for example "Coordinator.Tests.ps1 (part 2 of 3)". A file is cut
    only when it has a measured time of 60 s or more and is more than one
    twenty-eighth of the weight of all the files (Get-SfPartCount). The cut uses the
    commit's data only, never the machine. The blocks come from the parser,
    so a new Describe is included by itself. A file with anything else at its
    top level that could make tests runs whole (Get-SfTestBlocks says why).
    Pester reads the whole file for each part and runs only the blocks that
    the part asks for, so each part can prove that no test is lost
    (Get-SfPartErrors).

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
    A part of a file also fails the run when Pester found a block that the
    parser did not, when a block that it asked for did not run all its tests,
    and when another block ran a test.

    A run also warns, and never fails, when the timings file is too old to
    make even groups (Get-SfTimingWarnings).

.PARAMETER TestPath
    A folder of *.Tests.ps1 files, or one file. Default tests/unit.

.PARAMETER Groups
    How many groups run at once. 0 (the default): one for each
    logical processor up to 4, and on a larger machine half of them, at most
    6. Get-SfDefaultTestGroups says why.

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
    A part of a file has a line of its own, with the name of the part. A file
    that takes 30 s or more, and each part, also gets one line for each block
    ("sf-block-seconds <seconds> <file> <block name>"). In GitHub Actions a
    share writes these lines without the switch, so the log of a CI run has
    the times of CI.

.PARAMETER Shard
    Run only this share of the files: 1 to -ShardCount. Give both or neither.

.PARAMETER ShardCount
    How many shares all the files are split into.

.PARAMETER ShardReport
    A file that gets one more line when the share PASSED:
    "share_<n>=share <n> of <count>, split <id>, files <run> of <all>". A
    part of a file counts as one file in both counts, so a lost part shows
    there as a lost file does. In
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
        How many groups run at once when -Groups is not given. The one rule
        for CI, a cloud session, WSL and a PC (SF-CI-FAST-1): one group for
        each logical processor up to 4, and on a larger machine half of them,
        at least 4 and at most 6.
    .DESCRIPTION
        Measured on 2026-12-25 on a Linux container with 4 processors, the
        full suite with nothing beside it: 2 groups took 664 s and 632 s, 3
        groups 429 s, and 4 groups 364 s, with the same tests passed. 4 groups
        used about 5 GB of memory.
        No larger machine is measured, so there the rule gives no more than 4,
        which is measured, or what a PC got before: half of the processors, at
        most 6. To change the count for CI and for every full run, change this
        function. -Groups overrides it for one run.
    #>
    param([Parameter(Mandatory)][int]$Processors)
    $most = [Math]::Max(4, [Math]::Min(6, [Math]::Floor($Processors / 2)))
    [int][Math]::Max(1, [Math]::Min($Processors, $most))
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

function Read-SfTimingsDocument {
    <#
    .SYNOPSIS
        The timings file as data, or $null when there is no file. A file that
        cannot be read stops the run: no split is made from data that nothing
        read.
    #>
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $data = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).Path) | ConvertFrom-Json
    if (-not $data -or $data.PSObject.Properties.Name -notcontains 'seconds' -or -not $data.seconds) {
        throw "The timings file '$Path' has no 'seconds' object."
    }
    $data
}

function Read-SfTestTimings {
    <#
    .SYNOPSIS
        The measured time of each test file, in whole milliseconds, by its
        key (Get-SfTestKey). An empty table when there is no file.
    #>
    param([Parameter(Mandatory)][string]$Path)
    $ms = @{}
    $data = Read-SfTimingsDocument -Path $Path
    if ($null -eq $data) { return $ms }
    foreach ($prop in $data.seconds.PSObject.Properties) {
        $value = [double]$prop.Value
        if ($value -lt 0) { throw "The timings file '$Path' gives $($prop.Name) a time below zero." }
        $ms[[string]$prop.Name] = [long][Math]::Round($value * 1000)
    }
    $ms
}

function Read-SfBlockTimings {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1: the measured time of each top-level Describe block of
        the heavy test files, in whole milliseconds: by file key, then by
        block key (Get-SfTestBlocks). An empty table when the timings file has
        no 'blocks' object: a file from before this item has none, and the
        blocks of a file then weigh their size.
    #>
    param([Parameter(Mandatory)][string]$Path)
    $byFile = @{}
    $data = Read-SfTimingsDocument -Path $Path
    if ($null -eq $data -or $data.PSObject.Properties.Name -notcontains 'blocks' -or -not $data.blocks) { return $byFile }
    foreach ($file in $data.blocks.PSObject.Properties) {
        $ms = @{}
        foreach ($prop in $file.Value.PSObject.Properties) {
            $value = [double]$prop.Value
            if ($value -lt 0) { throw "The timings file '$Path' gives the block '$($prop.Name)' of $($file.Name) a time below zero." }
            $ms[[string]$prop.Name] = [long][Math]::Round($value * 1000)
        }
        $byFile[[string]$file.Name] = $ms
    }
    $byFile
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

function Get-SfTestBlocks {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1: the top-level Describe blocks of a test file, read by
        the parser, and whether the file can be cut into parts by them.
    .DESCRIPTION
        A part runs its blocks by their line (Pester's Filter.Line), so the
        parser must know every block and every line. Why is empty when the
        file can be cut. Otherwise it is one sentence, and the file runs
        whole:
        - the parser finds an error in the file;
        - the file has a top-level statement that could make tests: anything
          but a plain Describe, BeforeAll, AfterAll, BeforeDiscovery, using,
          #Requires and param;
        - a Describe does not start with its name as plain text, so its times
          have no name to be kept under;
        - another command, not one inside the Describe, starts on the line of
          a Describe, so one line names both: a second Describe, or the last
          test of the block before;
        - a -Skip or a splat stands on the line where a Describe starts, or in
          a command that starts there. Pester 5.9.1 runs what a line filter
          names even when it has -Skip (Test-ShouldRun in its source, read
          2026-12-25), so a part would run a test that the whole file skips.
    .OUTPUTS
        Why, and Blocks: Key (the name with its white space made single, and
        " #2" for the second block with one name), Line and Size.
    #>
    param([Parameter(Mandatory)][string]$Path)
    $parseErrors = $null
    $tree = [System.Management.Automation.Language.Parser]::ParseFile([System.IO.Path]::GetFullPath($Path), [ref]$null, [ref]$parseErrors)
    $why = [System.Collections.Generic.List[string]]::new()
    if (@($parseErrors).Count) { $why.Add('the parser finds an error in it') }
    if ($tree.BeginBlock -or $tree.ProcessBlock -or $tree.DynamicParamBlock -or $tree.CleanBlock -or ($tree.EndBlock -and $tree.EndBlock.Traps)) {
        $why.Add('it has a named block or a trap')
    }
    $blocks = [System.Collections.Generic.List[object]]::new()
    $keys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $commands = @($tree.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true))
    $skipLines = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($each in $commands) {
        foreach ($word in $each.CommandElements) {
            $skips = $word -is [System.Management.Automation.Language.CommandParameterAst] -and 'Skip'.StartsWith($word.ParameterName, [System.StringComparison]::OrdinalIgnoreCase)
            $splat = $word -is [System.Management.Automation.Language.VariableExpressionAst] -and $word.Splatted
            if ($skips -or $splat) { $null = $skipLines.Add($each.Extent.StartLineNumber); $null = $skipLines.Add($word.Extent.StartLineNumber) }
        }
    }
    foreach ($statement in @(if ($tree.EndBlock) { $tree.EndBlock.Statements })) {
        $line = $statement.Extent.StartLineNumber
        $command = $null
        if ($statement -is [System.Management.Automation.Language.PipelineAst] -and -not $statement.Background -and $statement.PipelineElements.Count -eq 1 -and
            $statement.PipelineElements[0] -is [System.Management.Automation.Language.CommandAst]) { $command = $statement.PipelineElements[0] }
        $plain = $command -and $command.InvocationOperator -eq 'Unknown' -and -not $command.Redirections.Count
        if (-not $plain -or $command.GetCommandName() -notin 'Describe', 'BeforeAll', 'AfterAll', 'BeforeDiscovery') {
            $why.Add("line $line could make tests, and it is not a plain Describe")
            continue
        }
        if ($command.GetCommandName() -ne 'Describe') { continue }

        $words = $command.CommandElements
        $at = if ($words.Count -gt 1 -and $words[1] -is [System.Management.Automation.Language.CommandParameterAst] -and $words[1].ParameterName -eq 'Name' -and -not $words[1].Argument) { 2 } else { 1 }
        $name = if ($words.Count -gt $at -and $words[$at] -is [System.Management.Automation.Language.StringConstantExpressionAst]) { ($words[$at].Value -replace '\s+', ' ').Trim() }
        if (-not $name) { $why.Add("the Describe on line $line does not start with its name as plain text"); continue }
        if ($skipLines.Contains($line)) { $why.Add("line $line has a -Skip or a splat, and a line filter runs a skipped block") }
        foreach ($each in $commands) {
            if ($each.Extent.StartLineNumber -ne $line) { continue }
            if ($each.Extent.StartOffset -lt $statement.Extent.StartOffset -or $each.Extent.StartOffset -ge $statement.Extent.EndOffset) {
                $why.Add("another command starts on line $line, where a Describe starts"); break
            }
        }
        $key = $name
        for ($n = 2; -not $keys.Add($key); $n++) { $key = "$name #$n" }
        $blocks.Add([pscustomobject]@{ Key = $key; Line = $line; Size = [long]$statement.Extent.Text.Replace("`r", '').Length })
    }
    [pscustomobject]@{ Why = $(if ($why.Count) { $why[0] } else { '' }); Blocks = $blocks.ToArray() }
}

function Get-SfPartCount {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1: how many parts a file is cut into. 1 is a whole file.
    .DESCRIPTION
        A file is cut when it takes 60 s or more AND more than one twenty-eighth of
        the weight of all the files. The count is the least that brings each
        part to about that portion, and never more than the count of blocks.
        Each part reads the whole file again and runs its set-up again, so
        fewer parts cost less. An even group of CI has one twenty-eighth: 7
        shares of 4 groups on each system (SF-CI-FAST-TIMES-1). Change this
        number and the shares of ci.yml together: a test compares them. The count of groups is not
        read here: the cut must be the same on every machine.
    #>
    param([Parameter(Mandatory)][long]$Weight, [Parameter(Mandatory)][long]$AllWeight, [Parameter(Mandatory)][int]$Blocks)
    if ($Weight -lt 60000 -or $Blocks -lt 2) { return 1 }
    # Rounded up: one twenty-eighth or less gives 1, a whole file.
    $rest = [long]0
    $parts = [Math]::DivRem($Weight * 28, $AllWeight, [ref]$rest)
    if ($rest) { $parts++ }
    [int][Math]::Min($Blocks, $parts)
}

function Get-SfTestUnits {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1: what the split shares out: each file as one unit, and
        each very heavy file as its parts.
    .DESCRIPTION
        The blocks go to the parts as files go to groups (Split-SfTestGroups),
        on their measured time; a block with no time gets the median of the
        file's blocks, and with no measured block the size decides
        (Get-SfTestWeights). A part weighs its portion of the file's time, so
        the parts together weigh the file, whatever the blocks weigh in.
        Only a file with a measured time is cut.
    .OUTPUTS
        One object for each unit, in ordinal order of the files: Key (the name
        in the split), Path (the name in the result: the full path, and the
        part), File, FileKey, Weight, Timed, and for a part Blocks (its block
        keys), Lines (the lines it asks for) and Known (the lines of every
        block of the file). A whole file has $null there.
    #>
    param(
        [Parameter(Mandatory)][hashtable]$Files,
        [Parameter(Mandatory)][hashtable]$Weights,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Measured,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$BlockTimes,
        [Parameter()][switch]$NoCut
    )
    $all = [long]0
    foreach ($key in $Files.Keys) { $all += [long]$Weights[$key] }
    [string[]]$names = @($Files.Keys)
    [Array]::Sort($names, [System.StringComparer]::Ordinal)
    foreach ($key in $names) {
        $weight = [long]$Weights[$key]
        $timed = $Measured.ContainsKey($key)
        $found = $null
        $count = 1
        # The first question needs no parser: few files are this heavy.
        if (-not $NoCut -and $timed -and (Get-SfPartCount -Weight $weight -AllWeight $all -Blocks ([int]::MaxValue)) -gt 1) {
            $found = Get-SfTestBlocks -Path $Files[$key]
            if (-not $found.Why) { $count = Get-SfPartCount -Weight $weight -AllWeight $all -Blocks $found.Blocks.Count }
        }
        if ($count -eq 1) {
            [pscustomobject]@{ Key = $key; Path = $Files[$key]; File = $Files[$key]; FileKey = $key; Weight = $weight; Timed = $timed; Blocks = $null; Lines = $null; Known = $null }
            continue
        }
        $sizes = @{}
        $lineOf = @{}
        foreach ($block in $found.Blocks) { $sizes[$block.Key] = $block.Size; $lineOf[$block.Key] = $block.Line }
        $times = if ($BlockTimes.ContainsKey($key)) { $BlockTimes[$key] } else { @{} }
        $blockWeights = Get-SfTestWeights -Sizes $sizes -Measured $times
        # A block of no weight would go to a part that has none, twice over,
        # and leave another part empty.
        foreach ($name in @($blockWeights.Keys)) { if ($blockWeights[$name] -lt 1) { $blockWeights[$name] = [long]1 } }
        $sum = [long]0
        foreach ($value in $blockWeights.Values) { $sum += $value }
        $parts = Split-SfTestGroups -Weights $blockWeights -Count $count
        for ($i = 0; $i -lt $count; $i++) {
            $mine = [long]0
            foreach ($name in $parts[$i]) { $mine += $blockWeights[$name] }
            $part = ' (part {0} of {1})' -f ($i + 1), $count
            [pscustomobject]@{
                Key = $key + $part; Path = $Files[$key] + $part; File = $Files[$key]; FileKey = $key; Timed = $true
                Weight = [long][Math]::Floor([decimal]$weight * $mine / $sum)
                Blocks = [string[]]@($parts[$i])
                Lines = [int[]]@($parts[$i] | ForEach-Object { $lineOf[$_] } | Sort-Object)
                Known = [int[]]@($found.Blocks.Line)
            }
        }
    }
}

function Get-SfSplitErrors {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1 (review): what the split lost, one sentence each. No
        line when each test file is in the split, and each block of a cut file
        is in exactly one part.
    .DESCRIPTION
        The tables of the split ignore case, so on a file system that does not,
        A.Tests.ps1 and a.Tests.ps1 became one unit, and a failing file was
        lost with exit code 0. -Files is the list that the folder gave, and no
        table stands between it and this check. It compares by exact text.
    #>
    param([Parameter(Mandatory)][string[]]$Files, [Parameter(Mandatory)][object[]]$Units)
    $placed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($unit in $Units) { $null = $placed.Add([string]$unit.File) }
    foreach ($file in $Files) {
        if ($placed.Contains($file)) { continue }
        $same = @($Files | Where-Object { $_ -eq $file })
        if ($same.Count -gt 1) { "The names of these files differ only in case, and only one of them would run: $($same -join ', '). Rename one." }
        else { "This test file has no place in the split, so it would not run: $file." }
    }
    foreach ($group in @($Units | Where-Object { $_.Known } | Group-Object -Property File)) {
        $ran = @($group.Group | ForEach-Object { $_.Lines } | Sort-Object) -join ','
        $known = @($group.Group[0].Known | Sort-Object) -join ','
        if ($ran -cne $known) { "Each block of a cut test file must be in exactly one part, and it is not so for $($group.Name)." }
    }
}

function Get-SfSplitId {
    <#
    .SYNOPSIS
        A short fingerprint of the whole split, so a person can see that two
        runs of one commit split alike. -Blocks gives the block keys of each
        part by its name (SF-CI-BALANCE-1): two shares that cut one file in
        two ways have two ids, though the names of the parts are the same.
    #>
    param([Parameter(Mandatory)][object[]]$Groups, [Parameter()][hashtable]$Blocks = @{})
    $lines = for ($i = 0; $i -lt $Groups.Count; $i++) {
        foreach ($name in @($Groups[$i])) {
            "$i`t$name"
            foreach ($block in @($Blocks[$name])) { if ($block) { "$i`t$name`t$block" } }
        }
    }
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
        The analyzer runs beside the 4 groups of share 1 on 4 processors. In
        CI run 52354275860, the first with 7 shares, share 1 had 413 s of
        files, and was about 1.5 times slower than the other shares on both
        systems. The analyzer is the likely cause. A slow machine can be a
        part of it: this is one run, and eight earlier runs show less
        (SF-CI-FAST-TIMES-1). Half of 413 s is about 210 s. The number before
        was 60 s, from a run where no group ran beside the analyzer. Too much
        costs little: the other shares get 5 s more in each group. A wrong
        number never loses a file.
    #>
    param([Parameter(Mandatory)][bool]$ByTime)
    if ($ByTime) { [long]210000 } else { [long]0 }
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

function Get-SfBlockTests {
    <# Every test of a Pester block, those of the blocks inside it too. #>
    param([Parameter(Mandatory)]$Block)
    foreach ($test in @($Block.Tests)) { if ($null -ne $test) { $test } }
    foreach ($inner in @($Block.Blocks)) { if ($null -ne $inner) { Get-SfBlockTests -Block $inner } }
}

function Get-SfPartErrors {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1: what is wrong with the run of one part of a file. No
        line when the part ran all the tests of its blocks and nothing else.
    .DESCRIPTION
        Pester finds every test of the file for each part, and its line filter
        leaves the tests of the other parts NotRun. So each part can prove:
        (a) every block that Pester found is one that the parser found, or a
        block could be in no part;
        (b) each block of the part ran all its tests;
        (c) no other block ran a test.
        A Describe with -ForEach is several blocks on one line.
    #>
    param([Parameter(Mandatory)]$Container, [Parameter(Mandatory)]$Part)
    $leaf = Split-Path ([string]$Part.path) -Leaf
    $seen = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($block in @($Container.Blocks)) {
        if ($null -eq $block) { continue }
        $line = [int]$block.StartLine
        $null = $seen.Add($line)
        $what = "the block '$($block.ExpandedName)' at line $line"
        if (@($Part.known) -notcontains $line) { "${leaf}: Pester found $what, and the parser did not, so no part runs it" }
        $tests = @(Get-SfBlockTests -Block $block)
        $left = @($tests | Where-Object { [string]$_.Result -eq 'NotRun' }).Count
        if (@($Part.lines) -contains $line) {
            if ($left) { "${leaf}: $what did not run $left of its $($tests.Count) tests" }
        }
        elseif ($left -ne $tests.Count) { "${leaf}: ran $($tests.Count - $left) tests of $what, which is not in this part" }
    }
    foreach ($line in @($Part.lines)) {
        if (-not $seen.Contains([int]$line)) { "${leaf}: Pester did not find the block at line $line, which this part must run" }
    }
}

function Get-SfBlockSeconds {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1: the seconds of each top-level block of a file that
        ran a test, by its key (Get-SfTestBlocks).
    .DESCRIPTION
        The sum of the times of its tests. Pester 5.9.1 gives a time for the
        block too, but it grows from block to block: the last block of
        Coordinator.Tests.ps1 said 280 s for 3.7 s of tests (measured
        2026-12-25). A block that the parser does not know has Pester's name.
    #>
    param([Parameter(Mandatory)]$Container)
    $keyOf = @{}
    foreach ($known in (Get-SfTestBlocks -Path ([string]$Container.Item)).Blocks) { $keyOf[$known.Line] = $known.Key }
    $sums = [ordered]@{}
    foreach ($block in @($Container.Blocks)) {
        if ($null -eq $block) { continue }
        $tests = @(Get-SfBlockTests -Block $block | Where-Object { [string]$_.Result -ne 'NotRun' })
        if (-not $tests.Count) { continue }
        $line = [int]$block.StartLine
        $key = if ($keyOf.ContainsKey($line)) { $keyOf[$line] } else { ([string]$block.Name -replace '\s+', ' ').Trim() }
        $sum = 0.0
        foreach ($test in $tests) { $sum += $test.Duration.TotalSeconds }
        $sums[$key] = $sum + $(if ($sums.Contains($key)) { $sums[$key] } else { 0.0 })
    }
    foreach ($key in $sums.Keys) { [ordered]@{ name = $key; s = [Math]::Round($sums[$key], 2) } }
}

function ConvertTo-SfGroupResult {
    <#
    .SYNOPSIS
        What one Pester run of a group found, as plain data for the parent: the
        counts, every failure with its reason, the run's own verdict, and the
        seconds of each file. -Part is the part of a file that the run was
        for; its result has the name of the part, and what Get-SfPartErrors
        found.
    .DESCRIPTION
        A Describe that throws part way through discovery leaves its
        container's Result Passed and its FailedCount 0; the error is only in
        the container's ErrorRecord. So a container with ANY error record is
        a failure, and the run's own Result and failed container count travel
        with the result, for the parent to judge too.
    #>
    param([Parameter(Mandatory)]$Result, [Parameter()]$Part)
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
        partErrors = @(if ($Part) { $Result.Containers | ForEach-Object { Get-SfPartErrors -Container $_ -Part $Part } })
        # Every file Pester ran, with its seconds, discovery included. The
        # parent checks that every file of the run is here exactly once, and
        # every part: a part has its own name here. The blocks of a file have
        # their seconds here from 30 s on, and those of a part always.
        seconds    = @($Result.Containers | ForEach-Object {
                $took = ($_.Duration + $_.DiscoveryDuration).TotalSeconds
                [ordered]@{
                    file   = if ($Part) { [string]$Part.path } else { [string]$_.Item }
                    s      = [Math]::Round($took, 2)
                    source = [string]$_.Item
                    blocks = @(if ($Part -or $took -ge 30) { Get-SfBlockSeconds -Container $_ })
                }
            })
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
    # SF-CI-BALANCE-1: a part of a file that did not run exactly its blocks.
    foreach ($e in @($Group.partErrors)) {
        if (-not $e) { continue }
        $failures.Add([pscustomobject]@{ name = [string]$e; why = @() }); $failed++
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
        -Expected holds the full path of every file the run asked for, and
        for a part of a file the path with the part: "<path> (part 2 of 3)".
        -Groups holds one entry for each Pester run of each group: Label,
        Data (its result read back from JSON, or $null when the group wrote
        none) and Error (what the group wrote to its error output).

        A group with no result fails the run. Every expected file and part must
        be in the merged result exactly once: a file missing, a file that ran twice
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

function Get-SfTimingWarnings {
    <#
    .SYNOPSIS
        SF-CI-BALANCE-1: what makes the groups uneven, one sentence each. A
        warning never fails a run.
    .DESCRIPTION
        CI became slow in silence when the times in tests/test-timings.json
        were old: 16 of 87 files had no time, and AppSnapshot.Tests.ps1 took 4
        times its time. So a run says it when:
        - more than a tenth of the units have no measured time;
        - a unit took over 60 s more than planned, and over one and a half
          times its plan. The plan is scaled first by the median of measured
          to planned time in this run, so a slower machine alone gives no
          warning. The second part is for a machine that is many times slower:
          there 60 s is a small part of a file's time. Measured on such a
          machine (CI run 51995134978): AppSnapshot.Tests.ps1 took 371 s.
          Computed from the times of six runs, its scaled plan is 296 s, so 60
          s alone would name it. The log of that run names two other files,
          with the old times: they took 1.8 and 2.1 times their plan, and are
          still named (SF-CI-FAST-TIMES-1);
        - a unit is heavier than the even part of one group, so it limits CI.
        The last two need measured times, so a split by size gives neither.
    .PARAMETER Units
        Every unit of the split (Get-SfTestUnits), not only those of one share.
    .PARAMETER Ran
        The seconds of each unit that ran here, by its key.
    .PARAMETER Groups
        How many groups all the shares have together.
    .PARAMETER FirstWeight
        The weight of the gates in share 1.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Units,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Ran,
        [Parameter(Mandatory)][int]$Groups,
        [Parameter()][long]$FirstWeight = 0
    )
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $refresh = 'Measure the files again and write the times with tools/Update-SfTestTimings.ps1.'
    $untimed = @($Units | Where-Object { -not $_.Timed })
    if ($untimed.Count * 10 -gt $Units.Count) {
        "$($untimed.Count) of $($Units.Count) test files have no measured time, so the split guesses it: $($untimed.Key -join ', '). $refresh"
    }
    if ($untimed.Count -eq $Units.Count) { return }

    $ratios = [System.Collections.Generic.List[double]]::new()
    foreach ($unit in $Units) { if ($unit.Timed -and $unit.Weight -gt 0 -and $Ran.ContainsKey($unit.Key)) { $ratios.Add(1000 * [double]$Ran[$unit.Key] / $unit.Weight) } }
    if ($ratios.Count) {
        $ratios.Sort()
        $ratio = $ratios[[int][Math]::Floor(($ratios.Count - 1) / 2)]
        $late = @(foreach ($unit in $Units) {
                if (-not $Ran.ContainsKey($unit.Key)) { continue }
                $planned = $unit.Weight / 1000 * $ratio
                if ([double]$Ran[$unit.Key] -gt [Math]::Max($planned + 60, $planned * 1.5)) { '{0} ({1} s, planned {2} s)' -f $unit.Key, ([double]$Ran[$unit.Key]).ToString('0', $inv), $planned.ToString('0', $inv) }
            })
        if ($late.Count) { "These took over 60 s more than the split planned: $($late -join ', '). $refresh" }
    }

    $all = $FirstWeight
    foreach ($unit in $Units) { $all += $unit.Weight }
    $even = $all / $Groups
    $heavy = @(foreach ($unit in $Units) { if ($unit.Weight -gt $even) { '{0} ({1} s)' -f $unit.Key, ($unit.Weight / 1000).ToString('0', $inv) } })
    if ($heavy.Count) {
        "One group has an even part of $(($even / 1000).ToString('0', $inv)) s, and each of these alone takes longer, so it limits the run: $($heavy -join ', '). $refresh If it is still so, divide the file."
    }
}

function Format-SfWarningLine {
    <# A warning as GitHub Actions reads it from a log, or as plain text elsewhere. #>
    param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][bool]$InActions)
    if ($InActions) { "::warning::$Text" } else { "  WARNING $Text" }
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
    # A test file sees every variable of this script, because PowerShell looks
    # a name up through the callers. A test that read its own unset $Job got
    # this script's $job (SF-CI-BALANCE-1). So each variable that is set here
    # from now on starts with $sfGroup.
    # The whole files run in one Pester run. Each part of a file runs in one
    # of its own, because the line filter holds for a whole run
    # (SF-CI-BALANCE-1).
    $sfGroupWork = [System.IO.File]::ReadAllText($GroupFile) | ConvertFrom-Json
    $sfGroupRuns = @(
        if (@($sfGroupWork.files).Count) { [pscustomobject]@{ Paths = [string[]]@($sfGroupWork.files); Part = $null } }
        foreach ($sfGroupPart in @($sfGroupWork.parts)) { [pscustomobject]@{ Paths = [string[]]@([string]$sfGroupPart.file); Part = $sfGroupPart } }
    )
    # Pester makes and deletes a key under HKCU\Software\Pester for every
    # test file. In the other project, several Pester processes that wrote
    # that one key at once made each call take 0.4 to 1.5 s, and the suite
    # took 3 to 6 times longer. No test here uses TestRegistry, so turning
    # it off removes no coverage.
    $sfGroupResults = @(foreach ($sfGroupRun in $sfGroupRuns) {
            $sfGroupConfig = New-PesterConfiguration
            $sfGroupConfig.Run.Path = $sfGroupRun.Paths
            $sfGroupConfig.Run.PassThru = $true
            $sfGroupConfig.Output.Verbosity = 'None'
            $sfGroupConfig.TestRegistry.Enabled = $false
            if ($sfGroupRun.Part) { $sfGroupConfig.Filter.Line = [string[]]@($sfGroupRun.Part.lines | ForEach-Object { '{0}:{1}' -f $sfGroupRun.Part.file, $_ }) }
            $sfGroupResult = Invoke-Pester -Configuration $sfGroupConfig
            ConvertTo-SfGroupResult -Result $sfGroupResult -Part $sfGroupRun.Part
        })
    $sfGroupJson = [ordered]@{ runs = $sfGroupResults } | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($ResultFile, $sfGroupJson, [System.Text.UTF8Encoding]::new($false))
    exit 0
}

# ---------------------------------------------------------------- the parent
if ([bool]$Shard -ne [bool]$ShardCount) { throw 'Give -Shard and -ShardCount together.' }
if ($Shard -gt $ShardCount) { throw "There is no share $Shard of $ShardCount." }
if ($ShardReport -and -not $Shard) { throw 'Give -ShardReport only with -Shard: a run of every file is no share.' }
if ($Shard -and (Test-Path -LiteralPath $TestPath -PathType Leaf)) { throw 'Give a folder with -Shard: one file has no shares.' }
if ($Groups -lt 1) { $Groups = Get-SfDefaultTestGroups -Processors ([Environment]::ProcessorCount) }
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
$byTime = @($sizes.Keys | Where-Object { $measured.ContainsKey($_) }).Count
# SF-CI-BALANCE-1: what the split shares out. One file alone is never cut.
$units = @(Get-SfTestUnits -Files $byKey -Weights (Get-SfTestWeights -Sizes $sizes -Measured $measured) -Measured $measured `
        -BlockTimes (Read-SfBlockTimings -Path $TimingsFile) -NoCut:$isFile)
# Every count and every list from here on comes from the units, so what they
# lost would be lost in silence: compare them with the folder first.
$lost = @(Get-SfSplitErrors -Files $allFiles -Units $units)
if ($lost.Count) { throw ($lost -join ' ') }
$unitOf = @{}
$weights = @{}
$blocksOf = @{}
foreach ($unit in $units) {
    $unitOf[$unit.Key] = $unit
    $weights[$unit.Key] = $unit.Weight
    if ($unit.Lines) { $blocksOf[$unit.Key] = $unit.Blocks }
}
$cut = @($units | Where-Object Lines | Group-Object FileKey | ForEach-Object { "$($_.Name) runs in $($_.Count) parts" })
$cutText = if ($cut.Count) { " A part of a file counts as one: $($cut -join ', ')." } else { '' }
$gatesWeight = if ($Shard) { Get-SfGatesWeight -ByTime ([bool]$byTime) } else { [long]0 }

# SF-CI-SHARD-1: the split of ALL the units into the shares, the same in every
# job. The units of this run are then the units of one share.
$runKeys = @($units.Key)
if ($Shard) {
    $shares = Split-SfTestGroups -Weights $weights -Count $ShardCount -FirstWeight $gatesWeight
    $shareId = Get-SfSplitId -Groups $shares -Blocks $blocksOf
    $runKeys = @($shares[$Shard - 1])
    $shareWeights = @{}
    foreach ($key in $runKeys) { $shareWeights[$key] = $weights[$key] }
    $weights = $shareWeights
    Write-Host ('Share {0} of {1} (split {2}): {3} of {4} test files.{5}' -f $Shard, $ShardCount, $shareId, $runKeys.Count, $units.Count, $cutText) -ForegroundColor Cyan
    $reportLine = Format-SfShardReport -Shard $Shard -ShardCount $ShardCount -SplitId $shareId -Files $runKeys.Count -AllFiles $units.Count
    $reportFile = if ($ShardReport) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ShardReport) }
    if (-not $runKeys.Count) {
        if ($Shard -ne 1 -or -not $GatesRan) {
            Write-Host "  FAIL share $Shard of $ShardCount has no test file, so it proves nothing. Use fewer shares." -ForegroundColor Red
            exit 1
        }
        Write-Host '  This share ran the gates only.' -ForegroundColor Green
        if ($reportFile) { [System.IO.File]::AppendAllText($reportFile, "$reportLine`n") }
        exit 0
    }
}
$count = [Math]::Min($Groups, $runKeys.Count)
$split = Split-SfTestGroups -Weights $weights -Count $count
$splitId = Get-SfSplitId -Groups $split -Blocks $blocksOf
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
    $groupFile = Join-Path $work "group-$i.json"
    $groupResult = Join-Path $work "result-$i.json"
    $mine = @($split[$i] | ForEach-Object { $unitOf[$_] })
    $groupWork = [ordered]@{
        files = [string[]]@($mine | Where-Object { -not $_.Lines } | ForEach-Object File)
        parts = @($mine | Where-Object Lines | ForEach-Object { [ordered]@{ path = $_.Path; file = $_.File; lines = $_.Lines; known = $_.Known } })
    }
    [System.IO.File]::WriteAllText($groupFile, ($groupWork | ConvertTo-Json -Depth 5))
    $argList = @('-NoProfile', '-NonInteractive', '-File', $PSCommandPath, '-GroupFile', $groupFile, '-ResultFile', $groupResult, '-PesterVersion', $PesterVersion,
        '-ParentId', $PID, '-ParentStartTicks', $parentTicks)
    $procs.Add([pscustomobject]@{
            Index = $i; ResultFile = $groupResult; Files = @($split[$i]).Count; Error = (Join-Path $work "err-$i.txt"); TimedOut = $false
            Process = Start-Process -FilePath ([System.Environment]::ProcessPath) -ArgumentList $argList -NoNewWindow -PassThru `
                -RedirectStandardOutput (Join-Path $work "out-$i.txt") -RedirectStandardError (Join-Path $work "err-$i.txt")
        })
}
Write-Host ("Pester {0}: {1} test files in {2} groups at once (split {3}, {4})..." -f $PesterVersion, $runKeys.Count, $procs.Count, $splitId, $basis) -ForegroundColor Cyan
if ($cut.Count -and -not $Shard) { Write-Host $cutText -ForegroundColor Cyan }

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
    # One entry for each Pester run of the group. The error output is the
    # group's, so only its first entry has it.
    if (-not $data -or -not @($data.runs).Count) { [pscustomobject]@{ Label = $label; Data = $null; Error = $errText }; continue }
    foreach ($run in @($data.runs)) { [pscustomobject]@{ Label = $label; Data = $run; Error = $errText }; $errText = '' }
}
$merged = Merge-SfGroupResults -Expected ([string[]]@($runKeys | ForEach-Object { $unitOf[$_].Path })) -Groups @($groupResults)
Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue

if ($ShowTimings -or ($Shard -and $env:GITHUB_ACTIONS)) {
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    foreach ($s in @($merged.Seconds | Sort-Object { Get-SfTestKey -Root $testRoot -File ([string]$_.file) })) {
        Write-Host ('sf-test-seconds {0} {1}' -f ([double]$s.s).ToString('0.00', $inv), (Get-SfTestKey -Root $testRoot -File ([string]$s.file)))
        foreach ($block in @($s.blocks)) {
            if ($block) { Write-Host ('sf-block-seconds {0} {1} {2}' -f ([double]$block.s).ToString('0.00', $inv), (Get-SfTestKey -Root $testRoot -File ([string]$s.source)), $block.name) }
        }
    }
}
# SF-CI-BALANCE-1: an uneven split is said, and never fails the run. One file
# alone has no split.
if (-not $isFile) {
    $ran = @{}
    foreach ($s in $merged.Seconds) { $ran[(Get-SfTestKey -Root $testRoot -File ([string]$s.file))] = [double]$s.s }
    foreach ($text in @(Get-SfTimingWarnings -Units $units -Ran $ran -Groups ($Groups * [Math]::Max(1, $ShardCount)) -FirstWeight $gatesWeight)) {
        Write-Host (Format-SfWarningLine -Text $text -InActions ([bool]$env:GITHUB_ACTIONS)) -ForegroundColor Yellow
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
