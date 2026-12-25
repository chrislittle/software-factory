# The report of the commands that Claude Code denied an ended PC worker, one
# time for each worker (design section 7, How the PC command works, A denied
# tool call names itself; SF-PC-OWN-END-DENIALS-1).
#
# WHY A WALK OVER THE FOLDERS. The plan of the command holds only a worker
# with no end record, on an open job ticket at Building, at Review or stopped
# (Get-SfPcWorkerJobPlan, Test-SfPcWorkerJobLabels). A builder that posts its
# own end record leaves the plan, so no status script reads it again. Its
# folder stays on this PC: the walk finds it with no read of GitHub.
#
# THE MARK. A small empty file beside the worker folder says that a report
# showed the words. It is no state of a job (CLAUDE.md hard rule 3): it says
# what this PC showed of a log that only this PC has. Beside the folder, not
# in it: the mark then outlives a start that clears, moves or deletes the
# folder.
#   <kind>-<round>-<worker>.<start record id>.denials-shown
#   <kind>-<round>-<worker>.<start record id>.denials-not-known
# "Not known" is said once too. Its own mark lets a later run still name the
# denials, when the log can be read then.
#
# WHAT IS TRUSTED. A worker can write in its folder. So nothing read here
# decides more than a report line, no text of a file goes into a line without
# ConvertTo-SfPcToolText, and no link is followed: not in the path of the
# worker root, and not below it (Get-SfPcFolderLinkProblem). Each read has a
# limit, because this step comes before the starts: the size of a file, the
# parses of one log (ConvertFrom-SfPcWorkerDenials), the time of the step, and
# the lines of one report. Nothing here writes to GitHub.
#
# These are files of the factory on this PC: no call here leaves the process.

function Test-SfPcOwnFolder {
    <# True when -Path is a folder and no link. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path)
    try {
        $marks = [System.IO.File]::GetAttributes($Path)
        [bool]($marks -band [System.IO.FileAttributes]::Directory) -and -not ($marks -band [System.IO.FileAttributes]::ReparsePoint)
    }
    catch { $false }
}

function Read-SfPcDenialWorkerNames {
    <#
        The names of the worker in worker-folder.json of -Folder, or $null when
        they do not give the name that the folder has (Get-SfPcWorkerFolder). So
        the repository, the job, the kind, the round and the work type are
        those of the folder. The start record id has no such proof: it is only
        a part of the name of the mark.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$Folder)
    $file = Join-Path $Folder 'worker-folder.json'
    if ((Get-SfPcOwnFileState -Path $file -MaxBytes 65536) -cne 'plain') { return $null }
    try {
        # -NoEnumerate: as in Read-SfPcWorkerRecord.
        $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop
        if ($doc -isnot [System.Collections.IDictionary]) { return $null }
        foreach ($name in 'job', 'round', 'startRecord') { if (($doc[$name] -isnot [int] -and $doc[$name] -isnot [long]) -or $doc[$name] -lt 1) { return $null } }
        foreach ($name in 'repository', 'workType', 'kind') { if ($doc[$name] -isnot [string]) { return $null } }
        if ($null -ne $doc['startCommit'] -and $doc['startCommit'] -isnot [string]) { return $null }
        $made = Get-SfPcWorkerFolder -Root $Root -Repository $doc['repository'] -Job $doc['job'] -Worker $doc
        $has = Join-Path ([System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($Folder))) ([System.IO.Path]::GetFileName($Folder) -creplace '-old-[0-9a-f]{8}\z', '')
        if ((Join-Path $Root $has) -cne $made) { return $null }
        $doc
    }
    catch { $null }
}

function Get-SfPcDenialMarkPath {
    <# The path of the two marks of one worker, without their last part. A folder that was set aside (-old-) keeps the mark of its worker. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][long]$StartRecordId)
    '{0}.{1}' -f ($Folder -creplace '-old-[0-9a-f]{8}\z', ''), $StartRecordId
}

function Get-SfPcDenialMark {
    <# What a report of this PC showed for one worker: 'shown', 'not-known' or 'none'. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$MarkPath)
    if ([System.IO.File]::Exists("$MarkPath.denials-shown")) { return 'shown' }
    if ([System.IO.File]::Exists("$MarkPath.denials-not-known")) { return 'not-known' }
    'none'
}

function Add-SfPcDenialMark {
    <#
        Writes the mark, and returns $true when this run shows the words. Only
        one of two runs at once can make the file (FileMode.CreateNew): the
        other gets $false. A mark that cannot be written gives $true: a line
        that shows twice is better than a line that is lost. The path is
        checked for a link here again, just before the write: minutes can pass
        after the walk. A path with a link gets no mark.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$MarkPath, [Parameter(Mandatory)][bool]$Known)
    if (Get-SfPcFolderLinkProblem -Path ([System.IO.Path]::GetDirectoryName($MarkPath))) { return $true }
    if (-not $Known -and (Get-SfPcDenialMark -MarkPath $MarkPath) -cne 'none') { return $false }
    $file = '{0}.{1}' -f $MarkPath, $(if ($Known) { 'denials-shown' } else { 'denials-not-known' })
    try {
        [System.IO.FileStream]::new($file, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write).Dispose()
        $true
    }
    catch { -not [System.IO.File]::Exists($file) }
}

function Get-SfPcDenialTool {
    <#
        Whether the log of a worker of one registry entry names its denials:
        'claude' (the field needs of the entry); 'other' for another tool,
        whose log names none (SF-PC-COPILOT-DENIALS-1); 'not-known' for no
        entry, or an entry with no needs.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][System.Collections.IDictionary]$Entry)
    if ($null -eq $Entry -or $Entry['needs'] -isnot [string]) { return 'not-known' }
    if ((Get-SfPcWorkerTool -Entry $Entry) -ceq 'claude') { 'claude' } else { 'other' }
}

function Test-SfPcDenialLogReady {
    <#
        False when the worker of -Folder still runs, or when no worker started
        there: its log says nothing yet. True in every other case, also when
        the state of the process is Not known: the read of the log then
        answers.

        With no worker.json, the folder can say that a worker process began
        (Get-SfPcWorkerNoRecordState). It can still run, and the command can
        be between its start and the write of worker.json. So this gives False
        until run-worker.ps1 is as old as the grace time of a claim. After
        that, the state stays Not known, and so does the log.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Folder)
    $state = Get-SfPcOwnFileState -Path (Join-Path $Folder 'worker.json') -MaxBytes 65536
    if ($state -ceq 'none') {
        if ((Get-SfPcOwnFileState -Path (Join-Path $Folder 'exit.json')) -cne 'none') { return $true }
        if ((Get-SfPcOwnFileState -Path (Join-Path $Folder 'worker.log')) -ceq 'none') { return $false }
        if ((Get-SfPcWorkerNoRecordState -Folder $Folder) -cne 'began') { return $true }
        $age = ((Get-SfCoordinatorClock).UtcDateTime - [System.IO.File]::GetLastWriteTimeUtc((Join-Path $Folder 'run-worker.ps1'))).TotalSeconds
        return $age -lt 0 -or $age -ge (Get-SfPcWorkerLimits).ClaimGraceSeconds
    }
    if ($state -cne 'plain') { return $true }
    $record = Read-SfPcWorkerRecord -Folder $Folder
    if ($record -is [string]) { return $true }
    try { -not (Test-SfPcWorkerProcess -Id $record.Id -StartTicks $record.StartTicks) } catch { $true }
}

function Get-SfPcLogRecordId {
    <#
        The start record id in start-record.json of -Folder, or $null: whose
        log is there, when worker-folder.json does not say it. A clear deletes
        that file last (Clear-SfPcWorkerFolder), and a start writes it again
        before its worker begins.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder)
    $file = Join-Path $Folder 'start-record.json'
    if ((Get-SfPcOwnFileState -Path $file -MaxBytes 65536) -cne 'plain') { return $null }
    try { $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop } catch { return $null }
    if ($doc -isnot [System.Collections.IDictionary]) { return $null }
    $id = $doc['startRecord']
    if (($id -is [int] -or $id -is [long]) -and $id -ge 1) { [long]$id }
}

function Test-SfPcLogKept {
    <#
        True when it is proven that the log in -Folder needs no line of its
        own: a report of this PC showed the denials of that start record (its
        mark), or a whole copy of the log is there (Copy-SfPcUnshownLog). A
        claim file proves nothing: the folder of each started worker has one,
        and a worker can delete worker-folder.json. A mark or a copy of
        another start record proves nothing either.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$Folder, [Parameter()][AllowNull()][object]$RecordId)
    if ($null -eq $RecordId) { return $false }
    if ((Get-SfPcDenialMark -MarkPath (Get-SfPcDenialMarkPath -Folder $Folder -StartRecordId $RecordId)) -cne 'none') { return $true }
    try { $copies = [System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($Folder), "$([System.IO.Path]::GetFileName($Folder))-old-*") } catch { return $false }
    foreach ($copy in $copies) {
        if (-not (Test-SfPcOwnFolder -Path $copy) -or (Get-SfPcOwnFileState -Path (Join-Path $copy 'worker.log')) -cne 'plain') { continue }
        $names = Read-SfPcDenialWorkerNames -Root $Root -Folder $copy
        if ($names -and $names['startRecord'] -eq $RecordId) { return $true }
    }
    $false
}

function Read-SfPcOwnDenials {
    <# Read-SfPcWorkerDenials for a folder that a worker could change: a worker folder that is a link is Not known, and is not read. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder)
    if (-not (Test-SfPcOwnFolder -Path $Folder)) {
        return [pscustomobject]@{ Known = $false; Denials = @(); Why = 'The worker folder is a link, or the command cannot read it.' }
    }
    Read-SfPcWorkerDenials -Folder $Folder
}

function Get-SfPcStatusDenials {
    <#
        The denials that a status script already put into a line of this run.
        -Workers: each with Head (the start of its line), Folder and
        StartRecordId. For each one whose line holds the words: when an
        earlier run showed them, the words go out of the line now; else it
        returns one pending mark (Complete-SfPcDenialLines). After -Until, it
        reads no log more: the line stays as it is, with no mark. When such a
        line says the denials, the path of its mark goes into Unread of
        -State: the same report then gives that worker no second line.

        A start that stopped after its claim leaves the log of the earlier
        worker in the folder, and the status script reads it as the log of
        the new worker. Then the words go out of the line: the line of the
        earlier worker gives them (Get-SfPcDenialFolders). When nothing proves
        that (Test-SfPcLogKept), the words stay in the line.

        A folder with no worker-folder.json and no start-record.json does not
        say whose it is, so the next run cannot find the mark of this worker.
        FolderMark of the pending item is then the mark of the problem line of
        that folder (Get-SfPcDenialFolders): this line is said in its place.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Lines,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Workers,
        [Parameter(Mandatory)][DateTimeOffset]$Until,
        [Parameter(Mandatory)][System.Collections.IDictionary]$State
    )
    $isLate = $false
    foreach ($one in $Workers) {
        $read = $null
        $names = $null
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            $line = $Lines[$i]
            if (-not $line.StartsWith("$($one.Head): ", [System.StringComparison]::Ordinal) -or -not $line.Contains('Claude Code')) { continue }
            if ($null -eq $read) {
                if (Test-SfPcOwnFolder -Path $one.Folder) { $names = Read-SfPcDenialWorkerNames -Root $Root -Folder $one.Folder }
                $ofRecord = if ($names) { $names['startRecord'] } elseif (Test-SfPcOwnFolder -Path $one.Folder) { Get-SfPcLogRecordId -Folder $one.Folder }
                $folderMark = if ($null -eq $ofRecord -and (Test-SfPcOwnFolder -Path $one.Folder)) { "$($one.Folder).0" }
                if ($null -eq $ofRecord) { $ofRecord = $one.StartRecordId }
                if (-not $isLate) { $isLate = (Get-SfCoordinatorClock) -ge $Until }
                if ($isLate) {
                    if ($line -cmatch 'Claude Code denied |Permission denials of Claude Code: ') { $State.Unread += Get-SfPcDenialMarkPath -Folder $one.Folder -StartRecordId $ofRecord }
                    continue
                }
                $read = Read-SfPcOwnDenials -Folder $one.Folder
            }
            $words = Get-SfPcWorkerDenialWords -Read $read
            if (-not $line.Contains(" $words")) { continue }
            $without = $line.Replace(" The status script said: $words", '').Replace(" $words", '')
            if ($ofRecord -ne $one.StartRecordId -and ($names -or (Test-SfPcLogKept -Root $Root -Folder $one.Folder -RecordId $ofRecord))) { $Lines[$i] = $without; continue }
            $markPath = Get-SfPcDenialMarkPath -Folder $one.Folder -StartRecordId $ofRecord
            $mark = Get-SfPcDenialMark -MarkPath $markPath
            if ($mark -ceq 'shown' -or ($mark -ceq 'not-known' -and -not $read.Known)) { $Lines[$i] = $without; continue }
            [pscustomobject]@{ MarkPath = $markPath; Known = [bool]$read.Known; Index = $i; Without = $without; Folder = $one.Folder; FolderMark = $folderMark }
        }
    }
}

function Get-SfPcDenialFolders {
    <#
        The worker folders of -Repository in the worker root whose words no
        report showed yet: Folder, MarkPath, Mark, Head and Tool. Problem is a
        text for a folder whose log the command does not read: a link, or a
        folder that does not say whose it is.

        It looks at the clock at each 50th entry, also an entry whose name is
        no name of a worker folder. After -Until it stops, and sets Cut of
        -State to $true. Each run has a new random order, so no folder is
        always behind the others.

        The read of the names in one folder is one step with no look at the
        clock: 400,000 names took 13.7 seconds in the review. To stop inside
        it would be worse. The file system gives the names in its own order,
        so the last names would come in no run.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Registry,
        [Parameter(Mandatory)][DateTimeOffset]$Until,
        [Parameter(Mandatory)][System.Collections.IDictionary]$State
    )
    $looked = 0
    $problemOf = {
        param([string]$path, [string]$name, [string]$why)
        # The name matched a fixed pattern, so it is safe to show.
        $markPath = "$path.0"
        if ((Get-SfPcDenialMark -MarkPath $markPath) -ceq 'none') { [pscustomobject]@{ Folder = $path; MarkPath = $markPath; Mark = 'none'; Head = "The worker folder $name"; Tool = 'not-known'; Problem = $why } }
    }
    $isLink = 'It is a link, or the command cannot read it.'
    foreach ($found in ([System.IO.Directory]::GetFileSystemEntries($Root) | Sort-Object { Get-Random })) {
        $jobName = [System.IO.Path]::GetFileName($found)
        $looked++
        if ($looked % 50 -eq 0 -and (Get-SfCoordinatorClock) -ge $Until) { $State.Cut = $true; return }
        if ($jobName -cnotmatch '\A[0-9a-f]{12}\z') { continue }
        # Join-Path, as in Get-SfPcWorkerFolder: one worker has one path text.
        $jobFolder = Join-Path $Root $jobName
        $inside = $null
        try { if (Test-SfPcOwnFolder -Path $jobFolder) { $inside = [System.IO.Directory]::GetFileSystemEntries($jobFolder) } } catch { $inside = $null }
        if ($null -eq $inside) { & $problemOf $jobFolder $jobName $isLink; continue }
        foreach ($foundInside in ($inside | Sort-Object { Get-Random })) {
            $leaf = [System.IO.Path]::GetFileName($foundInside)
            $folder = Join-Path $jobFolder $leaf
            $looked++
            if ($looked % 50 -eq 0 -and (Get-SfCoordinatorClock) -ge $Until) { $State.Cut = $true; return }
            if ($leaf -cnotmatch '\A(builder|reviewer|security-reviewer)-[1-3]-[0-9a-f]{8}(-old-[0-9a-f]{8})?\z') { continue }
            if (-not (Test-SfPcOwnFolder -Path $folder)) { & $problemOf $folder "$jobName/$leaf" $isLink; continue }
            # A copy that a stopped run did not end: the first folder is still whole.
            if ($leaf -clike '*-old-*' -and (Get-SfPcOwnFileState -Path (Join-Path $folder 'worker.log')) -ceq 'none') { continue }
            $names = Read-SfPcDenialWorkerNames -Root $Root -Folder $folder
            if ($null -eq $names) {
                if (Test-SfPcLogKept -Root $Root -Folder $folder -RecordId (Get-SfPcLogRecordId -Folder $folder)) { continue }
                if (Test-SfPcDenialLogReady -Folder $folder) { & $problemOf $folder "$jobName/$leaf" 'The command could not read whose worker it was.' }
                continue
            }
            if ([string]$names['repository'] -ne $Repository) { continue }
            $entry = @($Registry['workTypes'] | Where-Object { $_['key'] -ceq $names['workType'] }) | Select-Object -First 1
            $tool = Get-SfPcDenialTool -Entry $entry
            if ($tool -ceq 'other') { continue }
            $markPath = Get-SfPcDenialMarkPath -Folder $folder -StartRecordId $names['startRecord']
            $mark = Get-SfPcDenialMark -MarkPath $markPath
            if ($mark -ceq 'shown') { continue }
            [pscustomobject]@{ Folder = $folder; MarkPath = $markPath; Mark = $mark; Head = "Issue $($names['job']), $(Get-SfPcWorkerKindWord -Kind $names['kind']), round $($names['round'])"; Tool = $tool; Problem = $null }
        }
    }
}

function Add-SfPcDenialLines {
    <#
    .SYNOPSIS
        Adds one line for each ended PC worker whose denied commands no report
        of this PC showed yet.
    .DESCRIPTION
        A step of Invoke-SfPcWorkerRun, before the starts. -Lines: the lines of
        the run; the function adds to them. -Workers: the workers that a
        status script read in this run (Get-SfPcStatusDenials). -Began: the
        start of the run. It reads no job ticket, and it writes no file.

        It returns the pending marks. The command gives them to
        Complete-SfPcDenialLines as its last act: a run that stops before that
        leaves no mark, and the next run shows the lines.

        The step has three parts: the logs of the lines of the status scripts,
        the list of the folders, and the logs of those folders. Each part has
        its own 10 seconds, and begins no read after them, or after the first
        510 seconds of a run. So no part can take the time of the next one: a
        run that comes to the logs before the 510 seconds reads some.

        It adds at most 20 lines for folders: the report goes to a session.
        The folders with no mark come first, in a new random order in each
        run. A folder whose mark cannot be written stays in the list, but
        keeps no place in it. Only a line that shows gets a mark. Nothing here
        ends the run.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Registry,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Lines,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Workers,
        [Parameter(Mandatory)][DateTimeOffset]$Began
    )
    $pending = [System.Collections.Generic.List[object]]::new()
    try {
        if (-not [System.IO.Directory]::Exists($Root)) { return }
        $problem = Get-SfPcFolderLinkProblem -Path $Root
        if ($problem) { $Lines.Add("The command read no worker log. $problem"); return }
        $limits = Get-SfPcWorkerLimits
        $last = $Began.AddSeconds($limits.TaskSeconds - 3 * $limits.MarginSeconds)
        $state = @{ Cut = $false; Unread = @() }
        $endOfPart = { $end = (Get-SfCoordinatorClock).AddSeconds(10); if ($last -lt $end) { $last } else { $end } }
        foreach ($one in @(Get-SfPcStatusDenials -Root $Root -Lines $Lines -Workers $Workers -Until (& $endOfPart) -State $state)) { $pending.Add($one) }
        $taken = @($pending | ForEach-Object { $_.MarkPath }) + $state.Unread
        $told = @($pending | ForEach-Object { $_.Folder })
        $list = @(Get-SfPcDenialFolders -Root $Root -Repository $Repository -Registry $Registry -Until (& $endOfPart) -State $state | Where-Object { $taken -cnotcontains $_.MarkPath -and -not ($_.Problem -and $told -ccontains $_.Folder) } | Sort-Object { $_.Mark -ceq 'not-known' }, { Get-Random })
        if ($state.Cut) { $Lines.Add('Not known: the command had no time to look at every worker folder. Each run takes the folders in a new random order.') }
        $until = & $endOfPart
        $shown = 0
        for ($n = 0; $n -lt $list.Count; $n++) {
            $one = $list[$n]
            $isFull = $shown -ge 20
            if ($isFull -or (Get-SfCoordinatorClock) -ge $until) {
                $left = @($list[$n..($list.Count - 1)] | Where-Object { $_.Mark -ceq 'none' }).Count
                $why = if ($isFull) { 'one run shows the lines of 20 worker folders at most.' } else { 'the command had no time to read each worker log.' }
                if ($left) { $Lines.Add("Not known: $why Worker folders that wait for a later run: $left.") }
                break
            }
            if ($one.Problem) { $read = [pscustomobject]@{ Known = $false; Denials = @(); Why = $one.Problem } }
            else {
                if (-not (Test-SfPcDenialLogReady -Folder $one.Folder)) { continue }
                $read = Read-SfPcOwnDenials -Folder $one.Folder
                if (-not $read.Known) {
                    if ($one.Mark -ceq 'not-known') { continue }
                    if ($one.Tool -ceq 'not-known') { $read.Why = 'The work-type registry does not name the tool of this worker.' }
                }
            }
            $pending.Add([pscustomobject]@{ MarkPath = $one.MarkPath; Known = [bool]$read.Known; Index = $Lines.Count; Without = ''; FolderMark = $null })
            $Lines.Add("$($one.Head): $(Get-SfPcWorkerDenialWords -Read $read)")
            $shown++
        }
    }
    catch { $Lines.Add('Not known: the command could not read every worker folder, so it cannot name every command that Claude Code denied.') }
    $pending.ToArray()
}

function Complete-SfPcDenialLines {
    <#
        Writes the marks of the lines of this run, and returns the lines to
        show. The command calls it when nothing is left but to give the
        report. When another run showed the same words first, they go out of
        this report.

        -Lost: each line about a copy that failed (Index), and the MarkPath of
        its earlier worker. Only now is it known which report has the denials
        of that worker, so the line gets its words here.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Lines,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Pending,
        [Parameter()][AllowEmptyCollection()][object[]]$Lost = @()
    )
    $here = @(foreach ($one in $Pending) {
            if (Add-SfPcDenialMark -MarkPath $one.MarkPath -Known $one.Known) {
                $one.MarkPath
                if ($one.FolderMark) { $null = Add-SfPcDenialMark -MarkPath $one.FolderMark -Known $false }
            }
            else { $Lines[$one.Index] = $one.Without }
        })
    foreach ($one in $Lost) {
        $words = if ($here -ccontains $one.MarkPath) { 'This report has the line of its permission denials.' }
        elseif ((Get-SfPcDenialMark -MarkPath $one.MarkPath) -cne 'none') { 'Another run of the command has the line of its permission denials.' }
        else { 'Its permission denials are Not known.' }
        $Lines[$one.Index] = "$($one.Head): The command could not copy the log of an earlier worker in the same folder. $words The start goes on."
    }
    $Lines | Where-Object { $_ }
}

function Copy-SfPcUnshownFile {
    <# Copies one file of a worker folder. A log over the limit of the reader gives an empty file that is over it too: both say the same, and the copy costs nothing. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$From, [Parameter(Mandatory)][string]$To)
    $limit = Get-SfPcWorkerLogLimit
    if ([System.IO.FileInfo]::new($From).Length -le $limit) { [System.IO.File]::Copy($From, $To); return }
    $file = [System.IO.FileStream]::new($To, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write)
    try { $file.SetLength($limit + 1) } finally { $file.Dispose() }
}

function Remove-SfPcUnshownCopy {
    <# Deletes a copy that failed, when that is possible. What stays has no worker.log, so it gives no line. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder)
    try {
        foreach ($name in 'worker.log.part', 'worker-folder.json') { [System.IO.File]::Delete((Join-Path $Folder $name)) }
        [System.IO.Directory]::Delete($Folder, $false)
    }
    catch { $null = $_ }
}

function Copy-SfPcUnshownLog {
    <#
        Before a start clears the folder of an earlier worker
        (Clear-SfPcWorkerFolder): when no report showed the denials of that
        worker, its names and its log go into a new folder beside it,
        <name>-old-<8 hex characters>. This run shows them, but it can stop
        before its report. The next run then still has the log.

        Why a copy, and no new name for the folder: the folder holds the file
        of the claim that this run posted. Without that file, a run that stops
        here leaves a claim with no proof, and the worker stays Not known
        (SF-PC-WORKER-FOLDER-MOVE-1).

        The names come first, and the log gets its name when it is whole. So a
        run that stops partway leaves a folder with no worker.log, which gives
        no line, and the first folder is still whole. When both folders are
        whole, they have one mark, so one line shows. The caller checked the
        path for a link.

        A report must not stop a start. So a copy that fails (no free space)
        throws nothing: the part of it goes, and the function returns the path
        of the mark of the earlier worker. Else it returns $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][System.Collections.IDictionary]$Entry)
    if ((Get-SfPcDenialTool -Entry $Entry) -ceq 'other') { return }
    $log = Join-Path $Folder 'worker.log'
    if ((Get-SfPcOwnFileState -Path $log) -cne 'plain') { return }
    $names = Read-SfPcDenialWorkerNames -Root $Root -Folder $Folder
    if ($null -eq $names) { return }
    $markPath = Get-SfPcDenialMarkPath -Folder $Folder -StartRecordId $names['startRecord']
    if ((Get-SfPcDenialMark -MarkPath $markPath) -cne 'none') { return }
    $aside = '{0}-old-{1}' -f $Folder, [guid]::NewGuid().ToString('n').Substring(0, 8)
    try {
        $null = [System.IO.Directory]::CreateDirectory($aside)
        Copy-SfPcUnshownFile -From (Join-Path $Folder 'worker-folder.json') -To (Join-Path $aside 'worker-folder.json')
        $part = Join-Path $aside 'worker.log.part'
        Copy-SfPcUnshownFile -From $log -To $part
        [System.IO.File]::Move($part, (Join-Path $aside 'worker.log'))
    }
    catch {
        Remove-SfPcUnshownCopy -Folder $aside
        $markPath
    }
}
