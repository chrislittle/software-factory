# The read wait (design section 14.1; SF-READ-WAIT-1, SF-READ-WAIT-TIME-1):
# how long the reads of a job fail, and whose wait for the owner the
# coordinator may end. Pure: no call leaves the process (CLAUDE.md hard rule
# 2). The caller gives the time now, so a test moves the clock.

function Get-SfReadWaitLimit {
    <#
        The limits of a read wait (design section 14.1). A job waits for the
        owner only after both:
        - Minutes: the time since the first failed read;
        - Runs: the runs in a row with a failed read. Two short faults that
          are far apart, with no run between them, are 2 runs.
        LabelMinutes: the longest time between the write of the status
        comment and the factory:needs-owner label of the same run. It is
        longer than the three retries of one label write.
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Runs = 3; Minutes = 120; LabelMinutes = 5 }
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

function Get-SfReadWaitWords {
    <#
        The reason of a read wait. -Names: the reads that failed, as words.
        The words change only when the job's state does, so a run that fails
        in the same way writes nothing new.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Names, [Parameter(Mandatory)][object]$Counted, [Parameter(Mandatory)][object]$Limit)
    $hours = $Limit.Minutes / 60
    $since = (ConvertTo-SfUtcSecond $Counted.Since).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    $what = "Not known: the coordinator could not read $Names."
    if ($Counted.OverLimit) {
        return "$what The reads of this job failed for $hours hours or more, since $since UTC. When all reads work again, the coordinator ends this wait."
    }
    $time = "The coordinator counts the time of the failed reads from $since UTC."
    if (-not $Counted.TimeKnown) { $time = "Not known: the time of the first failed read. $time" }
    "$what $time This is run $($Counted.Count) of $($Limit.Runs) in a row with a failed read. The job waits for the next run. If the reads fail for $hours hours, the job waits for the owner."
}

function Test-SfReadWaitShown {
    <#
        True when a status document says that failed reads alone made the job
        wait for the owner (readWaitAt). It is not enough to end the wait:
        Get-SfReadWaitLabelSetter says who set the label.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][System.Collections.IDictionary]$Status)
    $null -ne $Status -and $Status.Contains('readWaitAt') -and $null -ne $Status['readWaitAt'] -and $Status['needsOwner'] -eq $true
}

function Get-SfReadWaitLabelSetter {
    <#
    .SYNOPSIS
        Who set factory:needs-owner on a job whose status comment shows a
        read wait: own, other or not-known (design section 14.1).
    .DESCRIPTION
        A read wait writes the status comment first and the label right after
        it. While the job waits, the coordinator does not write the comment.
        So the label is the read wait's own only when GitHub shows exactly
        one event of the label at or after the last change of the status
        comment (-WrittenAt, its updated_at), and that event:
        - set the label;
        - came from a coordinator source of the settings file;
        - came within LabelMinutes of the comment.
        Anything else is other: the owner set the label, somebody removed it
        and set it again, somebody edited the comment, or the coordinator set
        the label in another step. Both times are GitHub's.

        An event's source is its actor and its GitHub App
        (Test-SfTrustedCommentAuthor, with the actor as the user). An owner's
        own label change has no GitHub App (measured, design section 4). So
        an event with no GitHub App is other, also when the settings file
        has a coordinator source with no GitHub App: that source can have the
        owner's login, and nothing on the event tells the two apart. One
        login is different: github-actions[bot] counts with no GitHub App
        too. Whether GitHub names the App on a label event of GITHUB_TOKEN is
        not verified, and no owner has that login.

        not-known: a list, a time or an event that is not in GitHub's shape.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][object]$Events,
        [Parameter()][AllowNull()][object[]]$Sources,
        [Parameter()][AllowNull()][object]$WrittenAt
    )
    $written = ConvertTo-SfUtcSecond $WrittenAt
    if ($Events -isnot [System.Collections.IList] -or $null -eq $written) { return 'not-known' }
    $after = [System.Collections.Generic.List[object]]::new()
    foreach ($issueEvent in $Events) {
        if ($issueEvent -isnot [System.Collections.IDictionary] -or $issueEvent['event'] -isnot [string]) { return 'not-known' }
        if ($issueEvent['event'] -cnotin 'labeled', 'unlabeled') { continue }
        $labelName = if ($issueEvent['label'] -is [System.Collections.IDictionary]) { $issueEvent['label']['name'] } else { $null }
        if ($labelName -isnot [string]) { return 'not-known' }
        if ($labelName -ine 'factory:needs-owner') { continue }
        $time = ConvertTo-SfUtcSecond $issueEvent['created_at']
        if ($null -eq $time -or -not $issueEvent.Contains('performed_via_github_app')) { return 'not-known' }
        if ($time -ge $written) { $after.Add([pscustomobject]@{ Event = $issueEvent; Time = $time }) }
    }
    if ($after.Count -ne 1) { return 'other' }
    $one = $after[0].Event
    if ($one['event'] -cne 'labeled') { return 'other' }
    if (($after[0].Time - $written).TotalMinutes -gt (Get-SfReadWaitLimit).LabelMinutes) { return 'other' }
    if (Test-SfCoordinatorLabelEvent -LabelEvent $one -Sources $Sources) { return 'own' }
    'other'
}

function Test-SfCoordinatorLabelEvent {
    <#
        True when a coordinator source made this label event. The rule, and
        why an event with no GitHub App is not the coordinator's, is in
        Get-SfReadWaitLabelSetter.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$LabelEvent, [Parameter()][AllowNull()][object[]]$Sources)
    $as = @{ user = $LabelEvent['actor']; performed_via_github_app = $LabelEvent['performed_via_github_app'] }
    if ($null -eq $as.performed_via_github_app) {
        $login = if ($LabelEvent['actor'] -is [System.Collections.IDictionary]) { $LabelEvent['actor']['login'] } else { $null }
        if ($login -cne (Get-SfActionsHostLogin)) { return $false }
        $as.performed_via_github_app = @{ slug = (Get-SfActionsHostApp) }
    }
    [bool](Test-SfTrustedCommentAuthor -Comment $as -Sources $Sources -Kind coordinator)
}
