# The read wait (design section 14.1; SF-READ-WAIT-1, SF-READ-WAIT-TIME-1):
# how long the reads of a job fail, its mark in the status comment, and the
# words of it. Pure: no call leaves the process (CLAUDE.md hard rule
# 2). The caller gives the time now, so a test moves the clock.

function Get-SfReadWaitLimit {
    <#
        The limits of a read wait (design section 14.1). The status comment
        gets the read wait mark only after both:
        - Minutes: the time since the first failed read;
        - Runs: the runs in a row with a failed read. Two short faults that
          are far apart, with no run between them, are 2 runs.
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Runs = 3; Minutes = 120 }
}

function ConvertTo-SfUtcSecond {
    <# A time as a UTC DateTime with whole seconds, or $null when it is not a time. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Value)
    $time = if ($Value -is [DateTimeOffset]) { $Value.UtcDateTime } else { ConvertTo-SfControlEventTime $Value }
    if ($null -eq $time) { return $null }
    # 10000000 ticks are one second. The kind (UTC) stays.
    $time - [timespan]($time.Ticks % 10000000)
}

function ConvertTo-SfStatusTimeText {
    <# A time as the job-status schema writes it (2026-12-24T10:00:00Z), or $null when it is not a time. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Value)
    $time = ConvertTo-SfUtcSecond $Value
    if ($null -eq $time) { return $null }
    $time.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-SfStatusTimeText {
    <#
        One time field of a status document that ConvertFrom-SfStatusComment
        accepted, as text. $null when the document has none (a version before
        4), or when the value is not a time (month 13).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][System.Collections.IDictionary]$Status, [Parameter(Mandatory)][ValidateSet('failedReadSince', 'readWaitAt')][string]$Field)
    if ($null -eq $Status -or -not $Status.Contains($Field)) { return $null }
    ConvertTo-SfStatusTimeText $Status[$Field]
}

function Get-SfRunCount {
    <#
    .SYNOPSIS
        Counts one more run in a row with the same fault, and says whether
        the fault passed its limit.
    .DESCRIPTION
        -Count and -Since are what the last run stored: the runs in a row,
        and the time of the first. -Now is the time of this run. Returns
        Count (at most -Runs), Since (the text to store), TimeKnown and
        OverLimit: $true only when the count reached -Runs AND -Minutes
        passed since the first run.

        The time is Not known (TimeKnown $false) when runs are counted and
        the first time is missing, is not a time, or is after -Now (a clock
        that went back). Then the time starts again at -Now, and the count
        stays: a time that nobody measured never passes a limit (CLAUDE.md
        hard rule 13), and the next runs measure it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateRange(0, [int]::MaxValue)][int]$Count,
        [Parameter()][AllowNull()][object]$Since,
        [Parameter(Mandatory)][DateTimeOffset]$Now,
        [Parameter(Mandatory)][int]$Runs,
        [Parameter(Mandatory)][int]$Minutes
    )
    $nowTime = ConvertTo-SfUtcSecond $Now
    $first = if ($Count -gt 0) { ConvertTo-SfUtcSecond $Since } else { $nowTime }
    $timeKnown = ($null -ne $first -and $first -le $nowTime)
    if (-not $timeKnown) { $first = $nowTime }
    $newCount = [Math]::Min($Count + 1, $Runs)
    [pscustomobject]@{
        Count     = $newCount
        Since     = (ConvertTo-SfStatusTimeText $first)
        TimeKnown = $timeKnown
        OverLimit = ($newCount -ge $Runs -and ($nowTime - $first).TotalMinutes -ge $Minutes)
    }
}

function Get-SfReadWaitSinceWords {
    <# The time of a read wait, as the owner reads it, or $null when it is not a time. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Since)
    # A time with the right shape can be no real date (month 13).
    $time = ConvertTo-SfUtcSecond $Since
    if ($null -eq $time) { return $null }
    $time.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) + ' UTC'
}

function Get-SfReadWaitWords {
    <#
        The reason of a read wait. -Names: the reads that failed. The words
        change only when the job's state does, so a run that fails in the same
        way writes nothing new. -Over: the sentence of a merged or stopped
        job, which waits for nothing. -OwnerLabel: the label
        factory:needs-owner is on the job ticket, or an account that is not
        an owner removed it, so the job does not go on by itself when the
        reads work (SF-OWNER-WAIT-REASON-1). -NextNotKnown: nobody knows that
        the job goes on when the reads work, so the reason does not say what
        the job does next.

        One read can fail also when GitHub answers: who changed the labels
        (design section 4). A Not known author, or labels that do not agree
        with their events, stay so. Then only the owner's own label events
        help, so the reason gives those steps. The owner label goes on first:
        no run steps the job between two of them.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string[]]$Names, [Parameter(Mandatory)][object]$Counted, [Parameter(Mandatory)][object]$Limit, [Parameter()][AllowNull()][string]$Over, [Parameter()][switch]$OwnerLabel, [Parameter()][switch]$NextNotKnown)
    $since = Get-SfReadWaitSinceWords -Since $Counted.Since
    $what = "Not known: the coordinator could not read $($Names -join ' and ')."
    $owner = 'The job also waits for the owner. When all reads work, the next run for the job looks for the reason of that wait.'
    $time = "The coordinator counts the time of the failed reads from $since."
    if (-not $Counted.TimeKnown) { $time = "Not known: the time of the first failed read. $time" }
    if ($Counted.OverLimit) {
        if ($Counted.TimeKnown) { $time = "The reads of this job failed in each run since $since." }
        if ($Over) { return "$what $time $Over" }
        $words = "$what $time $(if ($OwnerLabel) { $owner } else { 'The factory starts no worker and merges nothing for this job.' })"
        if (-not $OwnerLabel -and -not $NextNotKnown) { $words += ' When GitHub answers and all reads work, the job goes on by itself.' }
        if ($Names -ccontains 'who changed the labels of the job ticket') {
            $words += ' If this read still fails when GitHub answers, do these steps on the GitHub page of the job ticket. Add the label "Waits for the owner". Remove each round label and each work type label. Add the correct ones. Then remove the label "Waits for the owner".'
        }
        return $words
    }
    $next = if ($Over) { " $Over" } elseif ($OwnerLabel) { " $owner" } elseif ($NextNotKnown) { '' } else { ' The job waits for the next run.' }
    "$what $time Run $($Counted.Count) of $($Limit.Runs) in a row has a failed read.$next"
}

function Copy-SfStatusWithReadWait {
    <#
        A copy of a status document with the count of failed reads, its time
        and the read wait mark of the step table's context, and its stale head
        (kept only in a run with a failed read; SF-GUARD-STALE-LOOP-1). Every
        other field stays (SF-READ-WAIT-TIME-1). The answer for what "done" means follows
        the item of the context (SF-DONE-MEANS-INTAKE-1): a title that was
        read and has no item ID, or another one, drops the answer. A title
        that was not read keeps it.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Status, [Parameter(Mandatory)][hashtable]$Context)
    $doc = Copy-SfStatusAsVersion5 -Status $Status -Item $Context['item'] -TitleNotRead:([bool]$Context['titleNotRead'])
    foreach ($field in 'failedReadRuns', 'failedReadSince', 'readWaitAt', 'staleHead') { $doc[$field] = $Context[$field] }
    $doc
}

function Get-SfReadCountReset {
    <#
    .SYNOPSIS
        The status document that takes an old count of failed reads, the read
        wait mark and an old stale head away after a run whose reads all
        worked, or $null when there is nothing to write (design sections 5
        and 14.1; SF-READ-WAIT-TIME-1, SF-GUARD-STALE-LOOP-1).
    .DESCRIPTION
        For a run whose step wrote no status: without this write, a later
        failed read would continue the old count, and its reason would say
        that each run since then failed. A later stale head would continue
        an old stale count in the same way.

        -Job is the document of the step table. The status comment stays as it
        was: its item, state, round and what "done" means. A wait for the
        owner that it shows keeps its reason. Else the reason is the one of a
        failed read, and -Words, the reason of the step, takes its place.
        -EndsOwnerWait: the label is off, and the step comes only after the end
        of the wait that the comment shows (a question to the decider, the
        guard) or gives a new reason for the owner (the title). For the guard,
        that end can also be a push after a stale head whose label write
        failed: the old pair of commits is void then. So the status does not
        show the old wait again. With the label on, the wait stays.

        The stale head stays beside a wait for the owner that the comment
        shows: no run asks the guard then, so nothing is known about the two
        heads. The caller does not ask for a run that counted a stale head.

        $null too when the comment shows a wait for the owner, the label is
        off and no step ended the wait: the owner can have removed it, and a
        new time on the comment would make that removal look older than the
        wait (Get-SfDeciderSeries).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Job, [Parameter(Mandatory)][string]$Words, [Parameter()][switch]$EndsOwnerWait)
    if (@($Job['failedReads'] | Where-Object { $_ }).Count) { return $null }
    $read = ConvertFrom-SfStatusComment -Body $Job['statusComment']
    if ($read.Result -cne 'ok') { return $null }
    $labelOn = (@($Job['labels']) -ccontains 'factory:needs-owner')
    $ownerWait = ($read.Status['needsOwner'] -eq $true -and ($labelOn -or -not $EndsOwnerWait))
    $oldStale = (-not $ownerWait -and $null -ne $read.Status['staleHead'])
    if ((Get-SfStatusFailedReadRuns -Status $read.Status) -eq 0 -and -not $oldStale) { return $null }
    if ($ownerWait -and -not $labelOn) { return $null }
    # The one exception to the item rule of design section 4: this write is not
    # about the item, and the item in the comment stays. So what "done" means
    # stays too, also when the title has no item ID or another one. Each
    # reader compares the item before it uses the answer.
    $doc = Copy-SfStatusAsVersion5 -Status $read.Status -Item $Job['item'] -TitleNotRead
    $doc['failedReadRuns'] = 0
    $doc['failedReadSince'] = $null
    $doc['readWaitAt'] = $null
    if (-not $ownerWait) {
        $doc['staleHead'] = $null
        $doc['needsOwner'] = $false
        $doc['reason'] = $Words
    }
    $doc
}

function Test-SfReadWaitShown {
    <# True when a status document that the reader accepted has the read wait mark. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][System.Collections.IDictionary]$Status)
    $null -ne $Status -and $Status.Contains('readWaitAt') -and $null -ne $Status['readWaitAt']
}

function Get-SfReadWaitStop {
    <#
    .SYNOPSIS
        Why a part outside the coordinator's steps merges nothing and starts
        no worker for a job: its read wait (design section 14.1;
        SF-READ-WAIT-TIME-1). $null when the job has none.
    .DESCRIPTION
        -Comments: every comment of the job ticket. -Sources: the sources of
        the settings file. A mark that cannot be read is Not known, never "no
        wait" (CLAUDE.md hard rule 13): no list of comments, two status
        comments from the coordinator, or one that the reader refuses. A job
        ticket with no status comment has no mark.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Comments, [Parameter()][AllowNull()][object[]]$Sources)
    $found = if ($null -eq $Comments) { $null } else { Find-SfCoordinatorStatusComment -Comments @($Comments) -Sources $Sources }
    if ($null -ne $found -and $found.Result -ceq 'none') { return $null }
    $read = if ($null -ne $found -and $found.Result -ceq 'one') { ConvertFrom-SfStatusComment -Body ([string]$found.Comment['body']) } else { $null }
    if ($null -eq $read -or $read.Result -cne 'ok') { return 'Not known: the status comment of the job ticket, so nobody can say if the reads of this job still fail.' }
    if (-not (Test-SfReadWaitShown -Status $read.Status)) { return $null }
    $since = Get-SfReadWaitSinceWords -Since $read.Status['failedReadSince']
    $what = if ($since) { "the reads of this job failed in each run since $since." } else { 'since when the reads of this job fail.' }
    "Not known: $what When all reads work again, the coordinator ends this wait."
}
