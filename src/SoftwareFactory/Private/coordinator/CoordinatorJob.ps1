# What the coordinator reads about one job, and the rules it keeps beside the
# step table (design section 5; SF-COORDINATOR-1). Pure: no call leaves the
# process. Read-SfCoordinatorJob (CoordinatorRun.ps1) gathers what GitHub
# gives through the boundary and passes it here.
#
# WHAT THIS ITEM READS, AND WHAT IT DOES NOT (hard rule 13). The step table
# needs the branch, the pull request, the CI result runs, the review verdicts
# and the state of each worker. SF-STEP-INPUT-1 builds those reads. Until
# then, a part the step table needs and the coordinator cannot read is a
# readErrors entry, so the job waits for the owner with a true "Not known".
# A read that GitHub did not answer is a failedReads entry instead: the job
# waits for the next run, and for the owner after 3 runs in a row (design
# section 14.1; SF-READ-WAIT-1).
# A part the step table does not read for the job's state is not read, and
# that is safe only because the step table's answer cannot depend on it:
# - at Ready with no branch, the step table reads no pull request, no CI run
#   and no verdict (a verdict or a CI run counts only on the branch head);
# - a worker start record with no state read means the state of the workers
#   is not known.

function Get-SfCoordinatorLimits {
    <#
        The fixed limits of one coordinator run (design section 5).
        - ClaimWaitSeconds: the wait after a claim (10 seconds, measured in
          the routine probes).
        - RunBudgetSeconds: a run starts no step after this time. Cloud
          commands stop at 10 minutes (design section 7), so the run ends
          before that, with its lock released.
        - StaleAfterSeconds: a claim with no release is stale after this time.
          It is longer than the longest run, so a run that is alive never
          loses its lock to a takeover.
        - MaxSteps: the steps one run does for one job. A step table that
          gives no wait in that many steps makes the job wait for the owner.
        - SweepStride: how far the start of the hourly run moves each hour
          (Get-SfSweepOrder; SF-COORDINATOR-EVENTS-1). It is the count of
          jobs one hourly run is sure to reach: a job that the run claims
          takes the 10 second wait and a few reads, and most jobs only wait
          and take no claim, so 10 jobs fit well inside RunBudgetSeconds.
        - MaxPullRequestJobs: the issues of one pull request's "Closes"
          lines that its event reads. Any account can write the text; a job
          pull request closes one job. The rest are left, and the run says so.
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ ClaimWaitSeconds = 10; RunBudgetSeconds = 420; StaleAfterSeconds = 1800; MaxSteps = 5; SweepStride = 10; MaxPullRequestJobs = 10 }
}

function Get-SfPullRequestJobNumber {
    <#
    .SYNOPSIS
        The job tickets a pull request names, for its event
        (design section 5; SF-COORDINATOR-EVENTS-1).
    .DESCRIPTION
        -PullRequest is the pull request as GitHub's REST interface gives it
        (head.ref, body). The head branch factory/job-<n> (Get-SfJobBranchName)
        names job n alone. A pull request on any other branch names each
        issue that a "Closes #<n>" line of its text names
        (Get-SfClosedIssueNumber, the one reader of that line, which leaves
        out a number outside 1 to 9999999999). The caller reads at most
        MaxPullRequestJobs of them, and checks that each number is an open
        job ticket. The pull request
        only wakes the run: the run reads each job fresh, so a pull request
        from any account can start only a run that finds nothing to do.
    #>
    [CmdletBinding()]
    [OutputType([long[]])]
    param([Parameter()][AllowNull()][object]$PullRequest)
    if ($PullRequest -isnot [System.Collections.IDictionary]) { return }
    $head = $PullRequest['head']
    $ref = if ($head -is [System.Collections.IDictionary]) { [string]$head['ref'] } else { '' }
    # The form of Get-SfJobBranchName exactly; a test holds the two together.
    if ($ref -cmatch '^factory/job-([1-9][0-9]{0,9})$') { return [long]$Matches[1] }
    @(Get-SfClosedIssueNumber -Body ([string]$PullRequest['body']))
}

function Get-SfSweepOrder {
    <#
    .SYNOPSIS
        The order in which the hourly run steps its jobs
        (design section 5; SF-COORDINATOR-EVENTS-1).
    .DESCRIPTION
        -Jobs in issue order (Select-SfJobsToStep). The run starts at the
        place (Hour x Stride) modulo the count of jobs, and goes round the
        list. Hour is the hour number since 1970 (UTC) of the run's start.
        Two hourly runs in a row start Stride places apart. So if the count
        of jobs does not change and each run reaches at least Stride jobs,
        every job is reached within (count / Stride, rounded up) runs in a
        row. If the count changes between runs, the places move and there is
        no bound today: a job can wait many runs (SF-SWEEP-SHORT-RUN-1).
        Nothing is stored: the place comes from the clock (CLAUDE.md hard
        rule 3).
    #>
    [CmdletBinding()]
    [OutputType([long[]])]
    param([Parameter()][AllowEmptyCollection()][long[]]$Jobs, [Parameter(Mandatory)][long]$Hour, [Parameter(Mandatory)][ValidateRange(1, 1000)][int]$Stride)
    $all = @($Jobs)
    $count = $all.Count
    if ($count -eq 0) { return }
    $start = [int]((($Hour % $count) * $Stride) % $count)
    @(@($all[$start..($count - 1)]) + @(if ($start -gt 0) { $all[0..($start - 1)] }))
}

function Get-SfCoordinatorClaimNeed {
    <#
    .SYNOPSIS
        Whether a run claims the lock for a job, from a read of the job made
        before any claim (design section 5; SF-COORDINATOR-EVENTS-1).
    .DESCRIPTION
        -Read is Read-SfCoordinatorJob's answer, -Next the step table's
        answer on it ($null when the run did not ask: a read it cannot act
        on), -Counted whether this run counted a failed read for the job.
        Act is $true when the run would write something for the job: a label
        repair, the guard to ask, a step that is not a wait, or a wait with
        an action (a status write, the needs-owner label). The run then
        claims, and decides again on a fresh read after the claim. Act is
        $false, with Line, when the run would write nothing: GitHub did not
        list a comment this run posted, the comments could not be read, a
        failed read this run already counted, or a wait with no action. A
        job that only waits then gets no lock comment.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Read, [Parameter()][AllowNull()][object]$Next, [Parameter()][bool]$Counted = $false)
    $skip = { param($line) [pscustomobject]@{ Act = $false; Line = $line } }
    $act = [pscustomobject]@{ Act = $true; Line = $null }
    if ($Read.PostedMissing) { return (& $skip 'Not known: GitHub did not list a comment that this run posted on the job ticket. It posted no claim.') }
    if (-not $Read.CommentsRead) {
        return (& $skip 'Not known: the coordinator could not read the comments of the job ticket. It cannot read the count of failed reads, so it wrote nothing for the job. It posted no claim.')
    }
    # A run with a failed read repairs no label (design section 14.1).
    if (@($Read.Repair).Count -and -not @($Read.Job['failedReads']).Count) { return $act }
    if ($null -eq $Next) { return $act }
    if (@($Next.Actions | Where-Object { $_['do'] -ceq 'ask-guard' }).Count) { return $act }
    if ($Next.Step -ceq 'read-wait' -and $Counted) {
        return (& $skip "The job waits: $($Next.Reason) This run counted the failed read before, so it wrote nothing more.")
    }
    if (-not $Next.Wait -or @($Next.Actions).Count) { return $act }
    & $skip "The job waits: $($Next.Reason) It posted no claim."
}

function Get-SfJobBranchName {
    <# The branch a job's builder pushes to: one name for each job ticket (design section 4). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][long]$Issue)
    "factory/job-$Issue"
}

function Get-SfJobItemId {
    <# The backlog item ID from a job ticket title "<ITEM-ID>: <words>", or $null. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Title)
    if ($Title -cmatch '^([A-Z][A-Z0-9-]*-[0-9]+):') { return $Matches[1] }
    $null
}

function Get-SfCoordinatorMergeCall {
    <#
        The step table's mergeCall from the settings file's mergeCall
        (design section 5, Who makes the merge call): allowed only when the
        owner chose the coordinator routine; not-allowed for every other
        choice, not-decided too (the job the guard allows waits at CI).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$MergeCallSetting)
    if ($MergeCallSetting -ceq 'coordinator-routine') { return 'allowed' }
    'not-allowed'
}

function New-SfWorkerStartRecord {
    <#
        The comment on the job ticket that starts one worker. Its first line
        is the record the coordinator reads back (kind, round, start commit,
        work type); the lines after it are what the worker reads. Each job's
        details live here, on GitHub, never in a routine prompt (measured in
        SF-CLOUD-BUILDER-1: a routine can run its old prompt).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][long]$Issue,
        [Parameter(Mandatory)][string]$Item,
        [Parameter(Mandatory)][ValidateSet('builder', 'reviewer', 'security-reviewer')][string]$Kind,
        [Parameter(Mandatory)][int]$Round,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$StartCommit,
        [Parameter(Mandatory)][string]$WorkType,
        [Parameter(Mandatory)][string]$StartScript,
        [Parameter()][AllowEmptyCollection()][string[]]$Findings = @()
    )
    $commitWord = if ($StartCommit) { $StartCommit } else { 'none' }
    $who = @{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[$Kind]
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("start worker $Kind round $Round commit $commitWord type $WorkType")
    $lines.Add('')
    $lines.Add("The coordinator started the $who for round $Round of 3.")
    $lines.Add("Item: $Item. The item file is the spec.")
    $lines.Add("Branch: $(Get-SfJobBranchName -Issue $Issue)")
    $lines.Add("Start commit: $commitWord")
    $lines.Add("Start script: $StartScript")
    $found = @($Findings | Where-Object { $_ })
    if ($found.Count) {
        $lines.Add('Findings:')
        foreach ($f in $found) { $lines.Add("- $f") }
    }
    else { $lines.Add('Findings: none') }
    ($lines -join "`n") + "`n"
}

function ConvertFrom-SfWorkerStartRecord {
    <# Reads the first line of a comment as a worker start record, or gives $null. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    if (-not $Body) { return $null }
    $first = (($Body -replace "`r`n", "`n").Split("`n")[0]).Trim()
    if ($first -cnotmatch '^start worker (builder|reviewer|security-reviewer) round ([1-3]) commit ([0-9a-f]{40}|none) type ([a-z0-9]+(?:-[a-z0-9]+)*)$') { return $null }
    [ordered]@{
        kind        = $Matches[1]
        round       = [int]$Matches[2]
        startCommit = $(if ($Matches[3] -ceq 'none') { $null } else { $Matches[3] })
        workType    = $Matches[4]
    }
}

function Find-SfCoordinatorStatusComment {
    <#
        The one status comment of a job ticket: the comment that holds the
        status marker AND comes from a coordinator source of the settings
        file. A comment by anybody else that holds the marker is not it.
        Returns Result: none, one (with Comment) or not-known (two or more:
        the coordinator writes one and rewrites it).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object[]]$Comments, [Parameter()][AllowNull()][object[]]$Sources)
    $marker = (Get-SfJobStatusMarker).Start
    $mine = @(@($Comments) | Where-Object {
            $_ -is [System.Collections.IDictionary] -and ([string]$_['body']).Contains($marker) -and (Test-SfTrustedCommentAuthor -Comment $_ -Sources $Sources -Kind coordinator)
        })
    if (-not $mine.Count) { return [pscustomobject]@{ Result = 'none'; Comment = $null; Count = 0 } }
    if ($mine.Count -gt 1) { return [pscustomobject]@{ Result = 'not-known'; Comment = $null; Count = $mine.Count } }
    [pscustomobject]@{ Result = 'one'; Comment = $mine[0]; Count = 1 }
}

function Get-SfLabelRepair {
    <#
    .SYNOPSIS
        The labels to remove after a run stopped inside a label change.
    .DESCRIPTION
        Set-SfCoordinatorLabels adds the new labels, then removes the old
        ones: GitHub has no single call that does both without replacing
        every label. A run that stops between the two calls leaves the old
        state label beside the new one, and the step table reads two state
        labels as Not known. The status comment is written after the labels,
        so it still shows the state the step started from. When the job has
        exactly two state labels, one of them is that state (Ready when the
        job has no status comment yet: no step ran), and the other is a state
        the step table moves it to, the old one goes. A round label the same
        step replaced (round n beside round n + 1) goes with it.
        A move to Merged is never repaired: the merge is never taken from a
        label. Any other mix repairs nothing, and the job waits for the owner.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Labels, [Parameter()][AllowNull()][AllowEmptyString()][string]$StatusBody)
    $all = @($Labels | ForEach-Object { [string]$_ })
    $states = @($all | Where-Object { $_ -clike 'factory:*' -and $_ -cne 'factory:needs-owner' })
    if ($states.Count -ne 2) { return , @() }
    $from = 'ready'
    $fromRound = 1
    if ($null -ne $StatusBody -and $StatusBody -ne '') {
        $read = ConvertFrom-SfStatusComment -Body $StatusBody
        if ($read.Result -ne 'ok') { return , @() }
        $from = [string]$read.Status['state']
        $fromRound = [int]$read.Status['round']
    }
    $moves = @{ 'ready' = @('building'); 'building' = @('review'); 'review' = @('building', 'ci'); 'ci' = @('building') }
    $names = @($states | ForEach-Object { $_.Substring('factory:'.Length) })
    if ($names -cnotcontains $from -or -not $moves.ContainsKey($from)) { return , @() }
    $to = @($names | Where-Object { $_ -cne $from })
    if ($to.Count -ne 1 -or $moves[$from] -cnotcontains $to[0]) { return , @() }
    $remove = [System.Collections.Generic.List[string]]::new()
    $remove.Add("factory:$from")
    $rounds = @($all | Where-Object { $_ -clike 'round:*' })
    if ($rounds.Count -eq 2 -and $rounds -ccontains "round:$fromRound" -and $rounds -ccontains "round:$($fromRound + 1)") { $remove.Add("round:$fromRound") }
    , $remove.ToArray()
}

function Get-SfRunningBuilderCount {
    <#
        The running jobs of each builder work type: the open job tickets at
        Building with its worker:<type> label (design section 7: the limit
        counts the jobs a builder works on). Every builder of the registry
        has an entry. With -ReadFailed every count is $null: Not known, never
        0, so routing and the builder room never pass a limit on a read that
        failed (SF-REGISTRY-1 review).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Issues, [Parameter()][AllowNull()][object]$Registry, [switch]$ReadFailed)
    $counts = @{}
    $builders = @()
    if ($null -ne $Registry -and (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        $builders = @($Registry['workTypes'] | Where-Object { @($_['roles']) -contains 'builder' })
    }
    foreach ($b in $builders) { $counts[[string]$b['key']] = $(if ($ReadFailed) { $null } else { [long]0 }) }
    if ($ReadFailed) { return $counts }
    foreach ($issue in @($Issues)) {
        if (-not (Test-SfAppJobIssue -Issue $issue)) { continue }
        $names = [string[]](Get-SfAppLabelName -Issue $issue)
        if ($names -cnotcontains 'factory:building') { continue }
        foreach ($w in @($names | Where-Object { $_ -clike 'worker:*' })) {
            $key = $w.Substring('worker:'.Length)
            if ($counts.ContainsKey($key)) { $counts[$key]++ } else { $counts[$key] = [long]1 }
        }
    }
    $counts
}

function Test-SfBuilderRoom {
    <#
        Whether a builder of one work type has room for one more job: $true,
        $false, or $null when not known (no registry the reader accepted, a
        work type that is not a builder in it, or a running count that was
        not read). A type that may get no new work (off, or not proven and
        not accepted) has no room. The limit is the one Select-SfWorkType
        uses (Get-SfWorkTypeInUse).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Registry, [Parameter()][AllowNull()][AllowEmptyString()][string]$WorkType, [Parameter()][AllowNull()][System.Collections.IDictionary]$Running)
    if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) { return $null }
    if (-not $WorkType -or $null -eq $Running) { return $null }
    $entry = @($Registry['workTypes'] | Where-Object { $_['key'] -ceq $WorkType -and @($_['roles']) -contains 'builder' })
    if ($entry.Count -ne 1) { return $null }
    foreach ($k in @($Running.Keys)) {
        $v = $Running[$k]
        if (($v -isnot [int] -and $v -isnot [long]) -or $v -lt 0) { return $null }
    }
    if (-not (Test-SfWorkTypeUsable -Entry $entry[0])) { return $false }
    $inUse = Get-SfWorkTypeInUse -Registry $Registry -Entry $entry[0] -Running $Running
    if ($null -eq $inUse) { return $true }
    $inUse -lt [long]$entry[0]['limit']['max']
}

function Get-SfStartWorkType {
    <#
        The registry entry that does one worker start: for a builder, the
        job's own work type (its worker:<type> label, set at routing); for a
        reviewer or a security reviewer, the first entry of that role in the
        registry that may get new work. $null when there is none.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Registry, [Parameter(Mandatory)][string]$Kind, [Parameter()][AllowNull()][AllowEmptyString()][string]$JobWorkType)
    if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) { return $null }
    $entries = @($Registry['workTypes'])
    if ($Kind -ceq 'builder') {
        $own = @($entries | Where-Object { $_['key'] -ceq $JobWorkType -and @($_['roles']) -contains 'builder' })
        if ($own.Count -eq 1) { return $own[0] }
        return $null
    }
    $usable = @($entries | Where-Object { @($_['roles']) -contains $Kind -and (Test-SfWorkTypeUsable -Entry $_) })
    if ($usable.Count) { return $usable[0] }
    $null
}

function Select-SfJobsToStep {
    <#
        The job tickets an hourly run steps, lowest number first: every open
        job ticket (not a pull request, not an issue in -SkipIssues: the lock
        issue and the control issue) at Ready,
        Building, Review or CI, or with state labels the step table cannot
        read (the run repairs them or makes the job wait for the owner). A
        job that waits for the owner, or is at To sort, Merged or Stopped, is
        left alone: the step table moves none of them.
    #>
    [CmdletBinding()]
    [OutputType([long[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Issues, [Parameter(Mandatory)][long[]]$SkipIssues)
    $picked = foreach ($issue in @($Issues)) {
        if (-not (Test-SfAppJobIssue -Issue $issue)) { continue }
        $number = $issue['number']
        if (($number -isnot [int] -and $number -isnot [long]) -or $SkipIssues -contains [long]$number) { continue }
        $state = Get-SfJobLabelState -Labels ([string[]](Get-SfAppLabelName -Issue $issue))
        if ($state.NeedsOwner) { continue }
        if ($state.Problem -or $state.State -in 'ready', 'building', 'review', 'ci') { [long]$number }
    }
    # Written out one by one: the caller collects them with @().
    @($picked | Sort-Object)
}

function ConvertTo-SfCoordinatorJob {
    <#
    .SYNOPSIS
        Builds the step table's input for one job from what the coordinator
        read on GitHub.
    .DESCRIPTION
        -Read holds what the boundary gave: issue (the job ticket, or $null
        when the read failed), comments (or $null), branchHead and
        branchError, running (the running builder counts, from
        Get-SfRunningBuilderCount) and runningError, paused and pauseError
        (the pause on the control issue, Read-SfCoordinatorPause), and the
        context: sources, registry and mergeCall. Returns Job (every key
        Get-SfNextStep reads), Repair (the labels Get-SfLabelRepair names),
        StatusCommentId, CommentsRead ($false when the comment list was not
        read: the count of failed reads cannot be read) and StatusKnown
        ($false when the one status comment is not known: no comment list,
        or two status comments).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Read)
    $readErrors = [System.Collections.Generic.List[string]]::new()
    # The reads GitHub did not answer (design section 14.1).
    $failedReads = [System.Collections.Generic.List[string]]::new()
    $number = [long]$Read['number']
    $issue = $Read['issue']
    $labels = @()
    $title = $null
    if ($issue -is [System.Collections.IDictionary]) {
        $labels = [string[]](Get-SfAppLabelName -Issue $issue)
        $title = [string]$issue['title']
    }
    else { $failedReads.Add('the job ticket') }

    $statusBody = $null
    $statusId = $null
    $statusKnown = $false
    $records = @()
    if ($null -eq $Read['comments']) { $failedReads.Add('the comments of the job ticket') }
    else {
        $found = Find-SfCoordinatorStatusComment -Comments $Read['comments'] -Sources $Read['sources']
        if ($found.Result -eq 'not-known') { $readErrors.Add('the status comment') }
        else {
            $statusKnown = $true
            if ($found.Result -eq 'one') { $statusBody = [string]$found.Comment['body']; $statusId = $found.Comment['id'] }
        }
        $records = @(@($Read['comments']) | Where-Object { $_ -is [System.Collections.IDictionary] -and (Test-SfTrustedCommentAuthor -Comment $_ -Sources $Read['sources'] -Kind coordinator) } |
                ForEach-Object { ConvertFrom-SfWorkerStartRecord -Body ([string]$_['body']) } | Where-Object { $null -ne $_ })
    }

    # A title with no item ID gives no item: the job-status schema then
    # refuses the status document, and the step table makes the job wait for
    # the owner (SF-STATUS-NO-ITEM-1 says why the owner reads no reason).
    $item = Get-SfJobItemId -Title $title

    $labelState = Get-SfJobLabelState -Labels $labels
    $state = $labelState.State
    $head = $null
    if ($Read['branchError']) { $failedReads.Add('the branch') }
    else { $head = $Read['branchHead'] }
    if ($Read['runningError']) { $failedReads.Add('the open job tickets') }
    if ($Read['pauseError']) { $failedReads.Add('the pause on the control issue') }

    # The parts SF-STEP-INPUT-1 reads. A verdict and a CI run count only on
    # the branch head, so with no head there is nothing to read.
    if ($head) { $readErrors.Add('the review verdicts'); $readErrors.Add('the CI result') }
    $statusMerged = $false
    if ($statusBody) {
        $st = ConvertFrom-SfStatusComment -Body $statusBody
        $statusMerged = ($st.Result -eq 'ok' -and $st.Status['state'] -ceq 'merged')
    }
    if ($state -in 'review', 'ci' -or ($state -eq 'merged' -and -not $statusMerged)) { $readErrors.Add('the pull request') }
    if ($records.Count) { $readErrors.Add('the state of the workers') }

    $workerLabels = @($labels | Where-Object { $_ -clike 'worker:*' })
    $builderRoom = $null
    if ($state -eq 'ready' -and $workerLabels.Count -eq 1) {
        $builderRoom = Test-SfBuilderRoom -Registry $Read['registry'] -WorkType $workerLabels[0].Substring('worker:'.Length) -Running $Read['running']
    }

    $job = [ordered]@{
        issue         = $number
        item          = $item
        labels        = $labels
        statusComment = $statusBody
        branch        = @{ head = $head }
        pullRequest   = $null
        ciRuns        = @()
        verdicts      = @()
        workers       = @()
        builderRoom   = $builderRoom
        ciRunners     = $null
        lock          = 'held'
        guardDecision = $null
        readErrors    = @($readErrors)
        mergeCall     = [string]$Read['mergeCall']
        paused        = $Read['paused']
        failedReads   = @($failedReads)
    }
    $repair = if ($statusKnown) { @(Get-SfLabelRepair -Labels $labels -StatusBody $statusBody) } else { @() }
    [pscustomobject]@{ Job = $job; Repair = $repair; StatusCommentId = $statusId; CommentsRead = ($null -ne $Read['comments']); StatusKnown = $statusKnown }
}
