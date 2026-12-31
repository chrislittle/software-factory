# One coordinator run for one job (design section 5; SF-COORDINATOR-1).
#
# The order, each part safe to run again (CLAUDE.md hard rule 3):
#   0. read the job and run the step table with no lock; when the answer is
#      a wait with nothing to write, stop: no claim (SF-COORDINATOR-EVENTS-1);
#   1. claim the lock for the job on the lock issue, wait, read every page of
#      the lock issue, and decide (Get-SfLockDecision); take a stale claim
#      over once;
#   2. before each step: stop if the run's time is up; read the lock again
#      and stop at once if a release came after this run's claim; read the
#      job fresh from GitHub;
#   3. repair a label change that a stopped run left half done, or run the
#      step table and do its actions in order through the boundary;
#      The label ready-to-merge follows the answer of the step table: it goes
#      before the actions and comes after them (ReadyLabel.ps1);
#      A job ticket that is closed gets no step: only its start labels and
#      ready-to-merge come off (ClosedJob.ps1);
#   4. stop at "wait"; a failed action stops the run and the job waits for
#      the owner with the reason; the step limit does the same. A failed
#      read is a read wait (design section 14.1; SF-READ-WAIT-1): its one
#      write is the count of failed reads in the status comment, and if that
#      write fails, the run writes nothing more for the job. The same holds
#      for the end of a read wait (SF-READ-WAIT-TIME-1);
#   5. release the lock, unless the run lost it. A lock read that fails
#      (design section 5, A lock read that fails; SF-LOCK-UNKNOWN-1): the
#      run posts a lock note when it posts no release, and a run that holds
#      the lock and counts 3 notes makes the job wait for the owner.
# An error that no step expects stops its job only (design section 5, One job
# that throws; SF-RUN-JOB-ISOLATION-1): the job waits for the owner, the run
# posts its release, and the run goes on to the next job.
# With -Lock none (the GitHub Actions host, design section 14.5; SF-ACTIONS-
# HOST-1) the run leaves out step 1, the lock read of step 2, and step 5: the
# workflow's concurrency group lets one run go at a time.
#
# Every decision is tested code: the step table (Get-SfNextStep), the lock
# (Get-SfLockDecision), the guard (Test-SfMergeAllowed, on the merge proof of
# Get-SfMergeProofJson: SF-COORDINATOR-GUARD-1). Nothing here asks a
# model. Every call that leaves the process is in Private/external/.

function Get-SfCoordinatorClock {
    <# The time now, in UTC. One function, so tests can move the clock. #>
    [CmdletBinding()]
    [OutputType([DateTimeOffset])]
    param()
    [DateTimeOffset]::UtcNow
}

function Wait-SfCoordinatorSeconds {
    <# Waits a number of seconds (the wait after a claim). #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Seconds)
    Start-Sleep -Seconds $Seconds
}

function Get-SfCoordinatorActionWords {
    <# The sentence for an action that failed: what the coordinator could not do. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Action, [Parameter()][AllowNull()][AllowEmptyString()][string]$Failure)
    # A pull request POST with no clear answer, then a list read that failed
    # or does not show it: GitHub may have opened it, so the words say Not
    # known, never "could not open" (SF-COORDINATOR-2; hard rule 13).
    if ([string]$Action['do'] -ceq 'open-pull-request' -and $Failure) {
        foreach ($sentence in 'Not known: the coordinator could not read whether GitHub opened the pull request.',
            'Not known: GitHub did not answer the call that opens the pull request, and the list does not show a pull request yet.') {
            if ($Failure.StartsWith($sentence)) { return "$sentence The step stopped." }
        }
    }
    # The test record run finished with no record for the head commit
    # (SF-TEST-RECORD-WRITER-1): the owner reads that sentence.
    if ([string]$Action['do'] -ceq 'ask-test-run' -and $Failure) {
        $finishedWords = Get-SfTestRecordRunFinishedWords
        if ($Failure.StartsWith($finishedWords)) { return "$finishedWords The step stopped." }
    }
    # The merge run ended for the head commit and the pull request is still
    # open (SF-MERGE-WORKFLOW-1): the owner reads that sentence.
    if ([string]$Action['do'] -ceq 'ask-merge-run' -and $Failure) {
        $endedWords = Get-SfMergeRunEndedWords
        if ($Failure.StartsWith($endedWords)) { return "$endedWords The step stopped." }
    }
    # The start record is written and the start label is not (design section
    # 7; SF-WORKER-START-CLOUD-1): "could not start" would be false.
    if ([string]$Action['do'] -ceq 'start-worker' -and $Failure) {
        $labelWords = Get-SfStartLabelFailedWords -Kind ([string]$Action['kind'])
        if ($Failure.StartsWith($labelWords)) { return "$labelWords The step stopped." }
    }
    # GitHub refused the question to the decider, or the dispatch of its
    # workflow (SF-DECIDER-FIRE-1): the owner reads which.
    if ([string]$Action['do'] -ceq 'ask-decider' -and $Failure) {
        foreach ($write in 'question', 'dispatch') {
            $refusedWords = Get-SfDeciderRefusedWords -Write $write
            if ($Failure.StartsWith($refusedWords)) { return "$refusedWords The step stopped." }
        }
    }
    $what = switch ([string]$Action['do']) {
        'labels' { 'change the labels' }
        'repair' { 'change the labels' }
        'start-worker' { 'start the ' + (@{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[[string]$Action['kind']]) }
        'write-status' { 'write the status comment' }
        'say-no-item' { 'write the comment that gives the reason' }
        'open-pull-request' { 'open the pull request' }
        'ask-guard' { 'ask the guard' }
        'ask-scripts' { 'check the scripts of the work type' }
        'ask-test-run' { 'ask for the test record run' }
        'ask-merge-run' { 'ask the merge workflow for the merge call' }
        'ask-decider' { 'ask the decider' }
        'merge' { 'make the merge call' }
        default { 'do a step' }
    }
    "The coordinator could not $what. The step stopped."
}

function Get-SfCoordinatorErrorWords {
    <#
        Names an error for the run's line: its type, and the file and the
        line of the code (design section 5, One job that throws;
        SF-RUN-JOB-ISOLATION-1). Never the message: it can hold text from a
        job ticket, which any account can write on a public repository.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Management.Automation.ErrorRecord]$ErrorRecord)
    $words = "Error: $($ErrorRecord.Exception.GetType().Name)"
    $script = if ($null -ne $ErrorRecord.InvocationInfo) { $ErrorRecord.InvocationInfo.ScriptName }
    if ($script) { $words += " in $(($script -split '[\\/]')[-1]), line $($ErrorRecord.InvocationInfo.ScriptLineNumber)" }
    "$words."
}

function Get-SfTestRecordRunFinishedWords {
    <# The sentence for a test record run that finished with no record for the head commit (SF-TEST-RECORD-WRITER-1). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    # The second and third sentences tell the owner what to do (review
    # finding of SF-TEST-RECORD-WRITER-1): the job waits for the owner on
    # each later run until a record comes, or a new head commit does.
    'Not known: the test record run on the head commit finished, and the job ticket has no test record for that commit. Read the log of the run on GitHub. Then run the workflow again, or push a new commit to the pull request.'
}

function Get-SfStartLabelFailedWords {
    <# The sentence for a start whose start record is written and whose start label is not. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Kind)
    $who = @{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[$Kind]
    "The coordinator wrote the start record of the $who. It could not write the start label."
}

function Read-SfCoordinatorLock {
    <#
        Reads every page of the lock issue's comments and decides the lock
        for one claim. A failed read is Not known (hard rule 13). A read that
        worked also gives NotKnownCount: the lock notes of the job after its
        last release (Get-SfLockNotKnownCount; SF-LOCK-UNKNOWN-1), and
        Comments: the comments it read, to count again after the owner's
        last answer. An answer that the code cannot take (an error in the
        decision or the count) is Not known too, so no error leaves here
        while the run holds a claim (SF-RUN-JOB-ISOLATION-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][long]$ClaimId)
    try {
        $comments = Read-SfCoordinatorComments -Repository $Context.Repository -Issue $Context.LockIssue
        $decision = Get-SfLockDecision -Comments $comments -Job $Job -ClaimId $ClaimId -Sources $Context.Sources -Now (Get-SfCoordinatorClock) -StaleAfterSeconds $Context.Limits.StaleAfterSeconds
        $decision | Add-Member -NotePropertyName NotKnownCount -NotePropertyValue (Get-SfLockNotKnownCount -Comments $comments -Job $Job -Sources $Context.Sources)
    }
    catch { return [pscustomobject]@{ Result = 'not-known'; Winner = $null; Reason = 'Not known: the coordinator could not read the lock issue.'; NotKnownCount = $null; Comments = $null } }
    $decision | Add-Member -NotePropertyName Comments -NotePropertyValue @($comments)
    $decision
}

function Get-SfLockNotKnownReport {
    <#
        Whether the lock notes of a job make it wait for the owner now
        (design section 5, A lock read that fails; SF-LOCK-UNKNOWN-1, review
        finding 1). -Lock is the lock read of a run that holds the lock. With
        fewer than the limit, nothing is read. Else the run reads the issue
        events of the job ticket (Read-SfJobIssueEvents), and counts only the
        notes that GitHub made after an owner last removed factory:needs-owner
        (Get-SfOwnerLabelRemovedTime, the rule of the merge workflow ask). A
        stop whose release never came then does not stop the job again on
        the same notes once the owner answers. Events that cannot be read
        are Not known: the count stays the count after the last release, and
        the words say that the answer is Not known. Returns $null, or the
        reason for the owner.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Lock)
    $limit = [int]$Context.Limits.LockNotKnownRuns
    if ($null -eq $Lock.NotKnownCount -or [int]$Lock.NotKnownCount -lt $limit) { return $null }
    $owners = if ($Context.Contains('Owners') -and $null -ne $Context.Owners) { [string[]]@($Context.Owners) } else { $null }
    $cleared = [pscustomobject]@{ Known = $false; Time = $null }
    try {
        # A plain assignment keeps the list a list.
        $labelEvents = Read-SfJobIssueEvents -Repository $Context.Repository -Issue $Job
        $cleared = Get-SfOwnerLabelRemovedTime -Events $labelEvents -Owners $owners -Name 'factory:needs-owner'
    }
    catch { $cleared = [pscustomobject]@{ Known = $false; Time = $null } }
    if (-not $cleared.Known) { return (Get-SfLockNotKnownWords -LockIssue $Context.LockIssue -Count ([int]$Lock.NotKnownCount) -AnswerKnown $false) }
    $count = [int]$Lock.NotKnownCount
    if ($null -ne $cleared.Time) { $count = Get-SfLockNotKnownCount -Comments @($Lock.Comments) -Job $Job -Sources $Context.Sources -After (ConvertTo-SfLockTime $cleared.Time) }
    if ($count -lt $limit) { return $null }
    Get-SfLockNotKnownWords -LockIssue $Context.LockIssue -Count $count -AnswerKnown $true
}

function Add-SfCoordinatorLockNote {
    <#
        Posts one lock note for a run that ends with a lock that is Not known
        and posts no release (design section 5, A lock read that fails;
        SF-LOCK-UNKNOWN-1). The POST is made once. Returns the words for the
        run's line.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][long]$ClaimId)
    try {
        $null = Add-SfCoordinatorComment -Repository $Context.Repository -Issue $Context.LockIssue -Body (New-SfLockLine -NotKnown -Job $Job -ClaimId $ClaimId)
        'It posted a lock note on the lock issue.'
    }
    catch { 'It could not post a lock note on the lock issue.' }
}

function Get-SfLockNotKnownWords {
    <#
        The reason for a job whose lock notes reached the count
        (SF-LOCK-UNKNOWN-1): what was measured, never a pass or a fail. The
        words say what a note shows, and no more (review finding 2): a note
        comes from a run that could not read the lock issue, from a read that
        worked and was Not known, and from a run that did steps and could not
        read the lock before its release. -AnswerKnown $false: the issue
        events of the job ticket were not read, so the count did not leave
        out the notes before the owner's last answer.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][long]$LockIssue, [Parameter(Mandatory)][int]$Count, [Parameter(Mandatory)][bool]$AnswerKnown)
    $how = 'If the lock is Not known at the end of a coordinator run, and the run posts no release, the run posts a lock note.'
    if ($AnswerKnown) { return "Lock: Not known. The lock issue #$LockIssue has $Count lock notes for this job after its last release and after the last answer of the owner. $how" }
    "Lock: Not known. The lock issue #$LockIssue has $Count lock notes for this job after its last release. $how Not known: the coordinator could not read the issue events of the job ticket. It could not see the last answer of the owner."
}

function Read-SfCoordinatorPause {
    <#
        The pause on the control issue (design sections 4 and 14.2;
        SF-PAUSE-WORKERS-1), by the owner-only rule that the merge proof uses:
        the labels and every page of the issue events, read with the merge
        proof's own boundary call, and Get-SfControlLabelState. Returns
        Paused ($true, $false, or $null for Not known) and Failed ($true when
        GitHub did not answer: a failed read, design section 14.1). With no
        control issue in the settings, the pause is Not known and no read
        failed.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context)
    $control = if ($Context.Contains('ControlIssue')) { $Context.ControlIssue } else { $null }
    if ($null -eq $control) { return [pscustomobject]@{ Paused = $null; Failed = $false } }
    $repo = $Context.Repository
    try {
        # Get-SfMergeProofList gives the list as one object: a plain
        # assignment keeps it a list (as Invoke-SfAppOwnerAction reads it).
        $labels = Get-SfMergeProofList -Path "repos/$repo/issues/$([long]$control)/labels" -Query @{ per_page = 100 }
        $events = Get-SfMergeProofList -Path "repos/$repo/issues/$([long]$control)/events" -Query @{ per_page = 100 }
    }
    catch { return [pscustomobject]@{ Paused = $null; Failed = $true } }
    $owners = if ($Context.Contains('Owners')) { [string[]]@($Context.Owners) } else { $null }
    [pscustomobject]@{ Paused = (Get-SfControlLabelState -Labels $labels -Events $events -Owners $owners -Name 'factory:paused'); Failed = $false }
}

function Get-SfShownOwnerWait {
    <#
        When the status comment shows a wait for the owner: At, the time of
        its last change, and Reason. Else $null. A time that cannot be read is
        -Now, so the wait stays.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Comments,
        [Parameter()][AllowNull()][object[]]$Sources,
        [Parameter(Mandatory)][DateTimeOffset]$Now
    )
    $status = Find-SfCoordinatorStatusComment -Comments $Comments -Sources $Sources
    if ($status.Result -ne 'one') { return $null }
    $shown = ConvertFrom-SfStatusComment -Body ([string]$status.Comment['body'])
    if ($shown.Result -ne 'ok' -or $shown.Status['needsOwner'] -ne $true) { return $null }
    $at = ConvertTo-SfLockTime -Value $status.Comment['updated_at']
    [pscustomobject]@{ At = $(if ($null -eq $at) { $Now } else { $at }); Reason = $shown.Status['reason'] }
}

function Get-SfRiskAcceptedState {
    <#
        For a job at To sort: whether the owner accepted a normal risk that
        the decider was not sure of (Get-SfRiskAccepted; design section 4, The
        intake step; SF-INTAKE-READY-1). -LabelEvents: the issue events that
        the reader read for the label rules (SF-OWNER-LABEL-RULE-1), so one run
        never decides on two lists. It reads them only when the answer is
        eligible with a risk that is not sure, the job ticket has
        no risk: label and no factory:needs-owner, and the status comment
        shows a wait for the owner that names this doubt. In any other case
        nothing was accepted.
        The newest change of the title accepts nothing until the shown reason
        names it: the owner may have ended the wait of a title with no item ID
        (SF-STATUS-NO-ITEM-1). Its age does not matter, and no time can say it:
        the coordinator writes the status again after another account removed
        the label, and the decider can answer again, so both can be newer.
        While factory:needs-owner is on, TitleChangedAt is $null: the owner can
        remove that label for the title, so the reason must not name it yet.
        The caller does the same when another account removed that label.
        Returns Accepted, Failed (the events are Not known: a failed read,
        never a yes) and TitleChangedAt (the newest change, or $null: the
        reason of the doubt names it).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Context,
        [Parameter(Mandatory)][long]$Job,
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels,
        [Parameter(Mandatory)][object]$Answer,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Item,
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Comments,
        [Parameter()][AllowNull()][object]$LabelEvents
    )
    $out = { param($accepted, $failed, $changed) [pscustomobject]@{ Accepted = $accepted; Failed = $failed; TitleChangedAt = $changed } }
    if ($Answer.Result -cne 'answer' -or $Labels -ccontains 'factory:needs-owner' -or (Test-SfRiskLabel -Labels $Labels)) { return (& $out $false $false) }
    $said = ConvertFrom-SfJobFactsAnswer -Json $Answer.Text -Issue $Job -Item $Item
    if ($said.Intake -cne 'eligible' -or $said.Risk -cne 'not-sure') { return (& $out $false $false) }
    $wait = Get-SfShownOwnerWait -Comments $Comments -Sources $Context.Sources -Now (Get-SfCoordinatorClock)
    $title = Get-SfTitleChangedTime -Events $LabelEvents
    if (-not $title.Known) { return (& $out $false $true) }
    if ($null -eq $wait -or -not ([string]$wait.Reason).Contains((Get-SfRiskNotSureWords))) { return (& $out $false $false $title.Time) }
    $series = Get-SfDeciderSeries -LabelEvents $LabelEvents -Owners ([string[]]@($Context.Owners)) -OwnerWaitAt $wait.At
    if ($series.State -ceq 'not-known') { return (& $out $false $true) }
    & $out (Get-SfRiskAccepted -ShownReason $wait.Reason -Series $series -AnswerAt $Answer.At -TitleChangedAt $title.Time) $false $title.Time
}

function Read-SfDeciderAsk {
    <#
    .SYNOPSIS
        For a job at To sort with no answer of the decider: reads what says
        whether the coordinator asks, starts or
        waits (design section 6, How the coordinator asks the decider;
        SF-DECIDER-FIRE-1).
    .DESCRIPTION
        -Answer is what Get-SfJobFactsAnswer read from -Comments. It comes
        back as it was, with no read, when the decider is not needed, when
        there is an answer, when the settings file names no decider source,
        when a result is Not known, or when the job ticket has the label
        factory:needs-owner (nothing moves then). When the registry has no
        decider workflow that may get work, a question counts for nothing.
        Else the reads: the issue events of the job ticket; when no wait for
        the owner is open, the runs of the decider workflow; and before
        an ask or a start, the pause.
        Returns Answer (waits then has Ask: do, question, branch), Failed
        (the plain name of a read that failed, or $null), Paused and
        PauseFailed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Context,
        [Parameter(Mandatory)][long]$Job,
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels,
        [Parameter(Mandatory)][object]$Answer,
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Comments
    )
    $out = { param($a, $failed) [pscustomobject]@{ Answer = $a; Failed = $failed; Paused = $null; PauseFailed = $false } }
    $none = { param($cause) & $out ([pscustomobject]@{ Result = 'none'; Text = $null; Cause = $cause; Questions = $null }) $null }
    if ($Answer.Result -cnotin 'none', 'waits' -or $null -eq $Answer.Questions) { return (& $out $Answer $null) }
    if (-not (Test-SfJobFactsNeedDecider -Labels $Labels) -or $Labels -ccontains 'factory:needs-owner') { return (& $out $Answer $null) }
    if (-not (Test-SfDeciderWorkflowOn -Registry $Context.Registry)) { return (& $none 'The decider gave no answer.') }

    $now = Get-SfCoordinatorClock
    $shownWait = Get-SfShownOwnerWait -Comments $Comments -Sources $Context.Sources -Now $now
    $waitAt = if ($null -ne $shownWait) { $shownWait.At } else { $null }
    $eventsName = 'the issue events of the job ticket'
    # A plain assignment keeps the list a list.
    try { $labelEvents = Read-SfJobIssueEvents -Repository $Context.Repository -Issue $Job }
    catch { return (& $out $Answer $eventsName) }
    $series = Get-SfDeciderSeries -LabelEvents $labelEvents -Owners ([string[]]@($Context.Owners)) -OwnerWaitAt $waitAt
    if ($series.State -ceq 'not-known') { return (& $out $Answer $eventsName) }
    if ($series.State -ceq 'none') { return (& $none $series.Cause) }

    $runsName = 'the runs of the decider workflow'
    try {
        $mainName = Read-SfCoordinatorDefaultBranch -Repository $Context.Repository
        $workflow = Read-SfDeciderWorkflowRuns -Repository $Context.Repository -Branch $mainName
    }
    catch { return (& $out $Answer $runsName) }
    $plan = Get-SfDeciderAskPlan -Questions $Answer.Questions -After $series.After -Workflow $workflow -Job $Job -Now $now
    if ($plan.Do -ceq 'not-known') { return (& $out $Answer $runsName) }
    if ($plan.Do -ceq 'none') { return (& $none $plan.Cause) }
    $ask = [ordered]@{ do = $plan.Do; question = $(if ($plan.Do -ceq 'start') { [long]$plan.Question.Id } else { $null }); branch = [string]$mainName }
    # For too-new the step says its own words and writes no status.
    $result = & $out ([pscustomobject]@{ Result = 'waits'; Text = $null; Cause = (Get-SfDeciderWaitWords); Questions = $null; Ask = $ask }) $null
    if ($plan.Do -cin 'ask', 'start') {
        # The decider spends Claude use, so the pause stops it as it stops a
        # worker start (design section 14.2).
        $pause = Read-SfCoordinatorPause -Context $Context
        $result.Paused = $pause.Paused
        $result.PauseFailed = $pause.Failed
    }
    $result
}

function Read-SfCoordinatorJob {
    <#
        Reads one job fresh from GitHub through the boundary, and builds the
        step table's input (ConvertTo-SfCoordinatorJob). Each read that fails
        becomes Not known in the input, never an empty answer.

        What it reads (design section 5, How the coordinator reads a job;
        SF-STEP-INPUT-1): the job ticket and its comments (the status
        comment, the start and end records of the workers, the verdict
        records), the branch head, and by the state (Get-SfJobReadNeed) the
        pull requests of the branch, the CI result runs of the head commit
        (its workflow runs and their jobs, SF-CI-RESULT-READ-1), and main's head with the compare. The head is the branch's,
        or, when the branch has no commit, the head of its open or merged
        pull request. Context.TrustedSources (every trusted source of the
        settings file) and Context.Owners decide whose records count.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job)
    $repo = $Context.Repository
    $now = Get-SfCoordinatorClock
    # A context with no trusted sources or no owners does not say whose
    # records count: $null, which ConvertTo-SfCoordinatorJob reads as Not
    # known, never as "nobody is trusted" (review of SF-STEP-INPUT-1).
    $trusted = if ($Context.Contains('TrustedSources') -and $null -ne $Context.TrustedSources) { @($Context.TrustedSources) } else { $null }
    $owners = if ($Context.Contains('Owners') -and $null -ne $Context.Owners) { [string[]]@($Context.Owners) } else { $null }
    $read = @{ number = $Job; repository = $repo; now = $now; sources = $Context.Sources; trustedSources = $trusted; owners = $owners; registry = $Context.Registry; mergeCall = $Context.MergeCall
        branchHead = $null; branchError = $false; running = $null; runningError = $false; paused = $null; pauseError = $false
        pullsError = $false; ciError = $false; mergedInError = $false
        # A context that does not say it gives $null: Not known (SF-ACTIONS-HOST-PR-1).
        opensPullRequest = $Context['OpensPullRequest'] }
    try { $read['issue'] = Read-SfCoordinatorIssue -Repository $repo -Issue $Job } catch { $read['issue'] = $null }
    try { $read['comments'] = Read-SfCoordinatorComments -Repository $repo -Issue $Job } catch { $read['comments'] = $null }
    # After the comments, so that no start record in them is newer than it.
    $read['now'] = Get-SfCoordinatorClock
    $labels = if ($read['issue'] -is [System.Collections.IDictionary]) { [string[]](Get-SfAppLabelName -Issue $read['issue']) } else { @() }
    $state = (Get-SfJobLabelState -Labels $labels).State
    $branch = Get-SfJobBranchName -Issue $Job
    if ($state -in 'ready', 'building', 'review', 'ci', 'merged') {
        try { $read['branchHead'] = Read-SfCoordinatorBranchHead -Repository $repo -Branch $branch }
        catch { $read['branchError'] = $true }
    }
    # The parts the state needs (Get-SfJobReadNeed: one rule with
    # ConvertTo-SfCoordinatorJob, which reads a part it was not given as Not
    # known). With no comment list the status comment is not known, and the
    # job writes nothing (design section 14.1), so nothing more is read. A
    # failed branch read still reads the pull request: the run then counts
    # a failed read, never a part that was not read.
    if ($null -ne $read['comments']) {
        $status = Find-SfCoordinatorStatusComment -Comments $read['comments'] -Sources $Context.Sources
        $statusBody = if ($status.Result -eq 'one') { [string]$status.Comment['body'] } else { $null }
        $need = Get-SfJobReadNeed -State $state -StatusMerged (Test-SfStatusShowsMerge -StatusBody $statusBody)
        $head = $read['branchHead']
        $pull = $null
        if ($need.PullRequest) {
            try {
                $read['pulls'] = Read-SfCoordinatorBranchPullRequests -Repository $repo -Branch $branch
                $chosen = Select-SfJobPullRequest -Pulls $read['pulls'] -Branch $branch
                if ($chosen.Result -eq 'one') { $pull = $chosen.PullRequest }
            }
            catch { $read['pullsError'] = $true }
        }
        # The same rule as ConvertTo-SfCoordinatorJob: a deleted branch takes
        # the head of its open or merged pull request.
        if (-not $read['branchError'] -and -not $head -and $null -ne $pull -and $pull['state'] -in 'open', 'merged') { $head = $pull['head'] }
        if ($head -and $need.CiResult) {
            try { $read['ciResultRuns'] = Read-SfCoordinatorCiResultRuns -Repository $repo -Commit $head }
            catch { $read['ciError'] = $true }
        }
        if ($head -and $need.MainMergedIn -and $null -ne $pull -and $pull['state'] -ceq 'open') {
            try {
                $mc = Read-SfCoordinatorMainCompare -Repository $repo -Base ([string]$pull['base']) -Head $head
                $read['mainBranch'] = $mc.MainBranch
                $read['compare'] = $mc.Compare
            }
            catch { $read['mergedInError'] = $true }
        }
        # Who changed the labels that gate a step (design section 4;
        # SF-OWNER-LABEL-RULE-1).
        if (Test-SfLabelRuleNeed -Labels $labels -StatusBody $statusBody) {
            # The list comes as one object: a plain assignment keeps it a list.
            try { $read['labelEvents'] = Read-SfJobIssueEvents -Repository $repo -Issue $Job }
            catch { $read['labelEventsError'] = $true }
            $read['ownLabels'] = @(if ($Context.Contains('OwnLabels') -and $Context.OwnLabels.ContainsKey($Job)) { $Context.OwnLabels[$Job] })
        }
        # The branch risk step (design section 5; SF-ROUTE-RISK-LABEL-1):
        # the changed files of the head commit, by the compare of the default
        # branch's head with it, the compare that "main merged in" reads. The
        # default branch is read fresh, as for the rules commit. Main's
        # settings come from the run. A failed read is a failed read.
        if (Test-SfBranchRiskNeed -State $state -Labels $labels -Head $head) {
            $read['settings'] = if ($Context.Contains('Settings')) { $Context.Settings } else { $null }
            try {
                $mainName = Read-SfCoordinatorDefaultBranch -Repository $repo
                $read['riskCompare'] = (Read-SfCoordinatorMainCompare -Repository $repo -Base $mainName -Head $head).Compare
            }
            catch { $read['riskError'] = $true }
        }
    }
    if ($state -eq 'ready') {
        try { $read['running'] = Get-SfRunningBuilderCount -Issues (Read-SfCoordinatorOpenIssues -Repository $repo) -Registry $Context.Registry }
        catch { $read['running'] = Get-SfRunningBuilderCount -Issues @() -Registry $Context.Registry -ReadFailed; $read['runningError'] = $true }
        # Routing (design section 7; SF-ROUTE-1): with no work type label,
        # the item file the job ticket names, from the default branch, with
        # the merge proof's own file read (HTTP 404 is found false). A job
        # ticket that names no one item file reads nothing: routing says so.
        # With one work type label, the check of that label reads the same
        # file, only when the type leaves a need of the job open
        # (Test-SfWorkTypeLabelNeedsItem; SF-ROUTE-PIN-1).
        $read['settings'] = if ($Context.Contains('Settings')) { $Context.Settings } else { $null }
        $itemPath = Get-SfJobTicketItemPath -Issue $read['issue']
        $workerLabels = @($labels | Where-Object { $_ -clike 'worker:*' })
        $itemNeeded = ($workerLabels.Count -eq 0) -or ($workerLabels.Count -eq 1 -and (Test-SfWorkTypeLabelNeedsItem -Registry $Context.Registry -WorkType $workerLabels[0].Substring('worker:'.Length)))
        if ($itemNeeded -and $itemPath) {
            try {
                $file = Get-SfMergeProofFile -Repository $repo -FilePath $itemPath -Ref (Read-SfCoordinatorDefaultBranch -Repository $repo)
                $read['itemFile'] = @{ path = $itemPath; found = [bool]$file['found']; text = $file['text'] }
            }
            catch { $read['itemError'] = $true }
        }
    }
    # The job facts at To sort (design section 4, The intake step;
    # SF-ROUTE-INPUTS-1): the item file the job ticket names, read from the
    # default branch as routing reads it, main's settings, and the decider's
    # answers from the comments this read already has.
    if ($state -eq 'to-sort') {
        $read['settings'] = if ($Context.Contains('Settings')) { $Context.Settings } else { $null }
        $itemPath = Get-SfJobTicketItemPath -Issue $read['issue']
        if ($itemPath) {
            try {
                $file = Get-SfMergeProofFile -Repository $repo -FilePath $itemPath -Ref (Read-SfCoordinatorDefaultBranch -Repository $repo)
                $read['itemFile'] = @{ path = $itemPath; found = [bool]$file['found']; text = $file['text'] }
            }
            catch { $read['itemError'] = $true }
        }
        if ($null -ne $read['comments']) {
            # Only a trusted decider source whose login no other role uses,
            # and the coordinator's own question record (SF-DECIDER-1).
            try { $read['factsAnswer'] = Get-SfJobFactsAnswer -Comments @($read['comments']) -Job $Job -Item (Get-SfJobItemId -Title $(if ($read['issue'] -is [System.Collections.IDictionary]) { [string]$read['issue']['title'] })) -TrustedSources $trusted -Owners $owners -CoordinatorSources @($Context.Sources) -Now (Get-SfCoordinatorClock) }
            catch { $read['factsAnswerError'] = $true }
            # What the coordinator does about a missing answer: ask, start or
            # wait (SF-DECIDER-FIRE-1). Before it: whether the owner accepted
            # a risk that the answer is not sure of (SF-INTAKE-READY-1).
            if (-not $read['factsAnswerError']) {
                $accepted = Get-SfRiskAcceptedState -LabelEvents $read['labelEvents'] -Context $Context -Job $Job -Labels $labels -Answer $read['factsAnswer'] -Item (Get-SfJobItemId -Title $(if ($read['issue'] -is [System.Collections.IDictionary]) { [string]$read['issue']['title'] })) -Comments @($read['comments'])
                $read['riskAccepted'] = $accepted.Accepted
                $read['riskAcceptedError'] = $accepted.Failed
                $read['titleChangedAt'] = $accepted.TitleChangedAt
                # Another account removed the owner wait: the job still waits, so
                # this read sees the label as on. Else its answer is about the
                # removed label, and the step table gives that to the owner as
                # the reason (SF-OWNER-WAIT-REASON-1).
                $waitLabels = @($labels)
                if ((Get-SfOwnerWaitState -Labels $waitLabels -Events $read['labelEvents'] -Owners $owners) -eq $true) {
                    $waitLabels += 'factory:needs-owner'
                    # The reason must not name a change of the title while the
                    # job still waits: the owner can end that wait for the
                    # title, and the next run would read that as the owner who
                    # accepts the risk (SF-STATUS-NO-ITEM-1).
                    $read['titleChangedAt'] = $null
                }
                $asking = Read-SfDeciderAsk -Context $Context -Job $Job -Labels $waitLabels -Answer $read['factsAnswer'] -Comments @($read['comments'])
                $read['factsAnswer'] = $asking.Answer
                $read['deciderAskError'] = $asking.Failed
                $read['paused'] = $asking.Paused
                $read['pauseError'] = $asking.PauseFailed
            }
        }
    }
    # The pause, before every step of a job the step table moves: a step can
    # start a worker at each of these states (design section 14.2).
    if ($state -in 'ready', 'building', 'review', 'ci') {
        $pause = Read-SfCoordinatorPause -Context $Context
        $read['paused'] = $pause.Paused
        $read['pauseError'] = $pause.Failed
    }
    $built = ConvertTo-SfCoordinatorJob -Read $read
    # Every comment this run posted on the job ticket must be in the list:
    # a list without one is not the job as it is (GitHub may list a comment
    # late; not verified, design section 5).
    $posted = @(if ($Context.Contains('Posted') -and $Context.Posted.ContainsKey($Job)) { $Context.Posted[$Job] })
    $commentMissing = -not (Test-SfPostedCommentsListed -Posted $posted -Comments $read['comments'])
    # Every pull request this run opened for the job must be in the list of
    # the branch's pull requests (SF-COORDINATOR-2): a step on a list without
    # it could open a second one. A list this read did not take (a state that
    # does not read the pull request, or a failed read: a read wait, which
    # opens nothing) is not checked here.
    $opened = @(if ($Context.Contains('Opened') -and $Context.Opened.ContainsKey($Job)) { $Context.Opened[$Job] })
    $pullMissing = $false
    if ($opened.Count -and $read.Contains('pulls') -and -not $read['pullsError']) {
        $pullMissing = -not (Test-SfOpenedPullRequestsListed -Opened $opened -Pulls $read['pulls'])
    }
    # Every work type label this run set on the job must be on the job
    # ticket as read (SF-ROUTE-1): a read without it would route again and
    # could choose a second type. The same for the risk label
    # (SF-ROUTE-RISK-LABEL-1). A failed issue read is a read wait.
    $labelMissing = $false
    [string[]]$missingLabels = @()
    $labeled = @(if ($Context.Contains('Labeled') -and $Context.Labeled.ContainsKey($Job)) { $Context.Labeled[$Job] })
    if ($labeled.Count -and $read['issue'] -is [System.Collections.IDictionary]) {
        # The risk label counts in any case (SF-RISK-LABEL-CASE-1): GitHub can
        # give back the spelling that the repository already has (not
        # verified), and every reader reads that one. The work type label is
        # read with its case, so it must be back with its case. -contains
        # ignores case.
        $missingLabels = @(foreach ($name in $labeled) {
                if ($labels -ccontains $name) { continue }
                if ((Test-SfRiskLabel -Labels @($name)) -and $labels -contains $name) { continue }
                $name
            })
        $labelMissing = [bool]$missingLabels.Count
    }
    $built | Add-Member -NotePropertyName PostedMissing -NotePropertyValue ($commentMissing -or $pullMissing -or $labelMissing)
    $built | Add-Member -NotePropertyName PullMissing -NotePropertyValue $pullMissing
    $built | Add-Member -NotePropertyName LabelMissing -NotePropertyValue $labelMissing
    # Which labels: the summary names each one (Get-SfPostedMissingWords).
    $built | Add-Member -NotePropertyName MissingLabels -NotePropertyValue $missingLabels
    # Closed only when GitHub answered so: a failed read is never "closed".
    $built | Add-Member -NotePropertyName Closed -NotePropertyValue ($read['issue'] -is [System.Collections.IDictionary] -and $read['issue']['state'] -ceq 'closed')
    # The time of this read, for the time of the failed reads
    # (SF-READ-WAIT-TIME-1).
    $built.Job['now'] = Get-SfCoordinatorClock
    $built
}

function Add-SfPostedComment {
    <# Keeps the id of a comment this run posted on a job ticket. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter()][AllowNull()][object]$Comment)
    if ($Comment -isnot [System.Collections.IDictionary] -or ($Comment['id'] -isnot [long] -and $Comment['id'] -isnot [int])) { return }
    if (-not $Context.Contains('Posted')) { $Context['Posted'] = @{} }
    if (-not $Context.Posted.ContainsKey($Job)) { $Context.Posted[$Job] = [System.Collections.Generic.List[long]]::new() }
    $Context.Posted[$Job].Add([long]$Comment['id'])
}

function Add-SfOpenedPullRequest {
    <#
        Keeps the number of a pull request this run opened for a job
        (SF-COORDINATOR-2). Each later read of the job in this run must list
        it (Read-SfCoordinatorJob), as each comment the run posted.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][long]$Number)
    if (-not $Context.Contains('Opened')) { $Context['Opened'] = @{} }
    if (-not $Context.Opened.ContainsKey($Job)) { $Context.Opened[$Job] = [System.Collections.Generic.List[long]]::new() }
    $Context.Opened[$Job].Add($Number)
}

function Remove-SfSpentStartLabel {
    <#
        Removes the start labels that no worker needs any more
        (Get-SfSpentStartLabel) from the job ticket, before the coordinator
        adds a label (design section 7; SF-CLOUD-WORKER-NOISE-1). While one is
        there, each added label starts one more session of its cloud task.

        A removal that fails never stops the job: the label costs a session
        and moves nothing. The read keeps the list, so the next label write,
        or the next run, tries again. After a removal that worked the list of
        this read is empty, and its labels are the ones that are left: the
        label ready-to-merge comes only when no start label is there
        (SF-READY-TO-MERGE-1).

        -All: every start label of the job ticket goes, for the move to
        Merged. No worker of a merged job starts any more.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Read, [switch]$All)
    $spent = @(if ($All) { $Read.Job['labels'] | Where-Object { Test-SfStartLabelName -Name $_ } } else { Get-SfReadSpentStartLabel -Read $Read })
    if (-not $spent.Count) { return }
    try {
        Set-SfCoordinatorLabels -Repository $Context.Repository -Issue $Job -Remove $spent
        $Read.SpentStartLabels = [string[]]@()
        $Read.Job['labels'] = [string[]]@($Read.Job['labels'] | Where-Object { $spent -cnotcontains $_ })
    }
    catch { return }
}

function Invoke-SfCoordinatorAction {
    <#
        Does one action of the step table through the boundary. Throws when
        the action fails. ask-guard is not done here: the run asks the guard
        and runs the step table again with its decision.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][System.Collections.IDictionary]$Action, [Parameter(Mandatory)]$Read)
    $repo = $Context.Repository
    switch ([string]$Action['do']) {
        'labels' {
            # Before the add. The run removed them after its read of the job,
            # except with a failed read and in a stop
            # (SF-CLOUD-WORKER-NOISE-1).
            Remove-SfSpentStartLabel -Context $Context -Job $Job -Read $Read -All:(@($Action['add']) -ccontains 'factory:merged')
            Set-SfCoordinatorLabels -Repository $repo -Issue $Job -Add @($Action['add']) -Remove @($Action['remove'])
            # A work type label this run set: each later read of the job in
            # this run must list it (Read-SfCoordinatorJob; SF-ROUTE-1). The
            # risk label of the branch risk step too (SF-ROUTE-RISK-LABEL-1):
            # a read without it would read the files and write it again.
            foreach ($added in @($Action['add'] | Where-Object { [string]$_ -clike 'worker:*' -or [string]$_ -ceq 'risk:risky' })) {
                if (-not $Context.Contains('Labeled')) { $Context['Labeled'] = @{} }
                if (-not $Context.Labeled.ContainsKey($Job)) { $Context.Labeled[$Job] = [System.Collections.Generic.List[string]]::new() }
                $Context.Labeled[$Job].Add([string]$added)
            }
            # The round and work type labels this run set count as the
            # coordinator's before GitHub lists their events
            # (SF-OWNER-LABEL-RULE-1).
            foreach ($own in @($Action['add'] | Where-Object { [string]$_ -clike 'worker:*' -or [string]$_ -clike 'round:*' })) {
                if (-not $Context.Contains('OwnLabels')) { $Context['OwnLabels'] = @{} }
                if (-not $Context.OwnLabels.ContainsKey($Job)) { $Context.OwnLabels[$Job] = [System.Collections.Generic.List[string]]::new() }
                $Context.OwnLabels[$Job].Add([string]$own)
            }
        }
        'write-status' {
            # The one status comment is not known (two from the coordinator):
            # a write would make one more. The job's labels still say what the
            # step table decided (design section 14.1).
            if (-not $Read.StatusKnown) { return }
            $body = ConvertTo-SfStatusComment -Status $Action['status']
            $made = Set-SfCoordinatorStatusComment -Repository $repo -Issue $Job -CommentId $Read.StatusCommentId -Body $body
            if ($null -ne $made) { Add-SfPostedComment -Context $Context -Job $Job -Comment $made }
        }
        'say-no-item' {
            # SF-STATUS-NO-ITEM-1 (design section 4, A title with no item
            # ID). The POST is sent at most once for a job in a run, and
            # never retried (design section 14.1). GitHub's 4xx answer is a
            # refusal: the step stops, and the job waits for the owner. After
            # any other failure GitHub can have taken it, so the run reads the
            # comments again. Context.NoItemSaid tells the run loop if the
            # comment is there: only then does the label follow.
            $Context['NoItemSaid'] = $false
            if (-not $Context.Contains('NoItemSent')) { $Context['NoItemSent'] = [System.Collections.Generic.HashSet[long]]::new() }
            if (-not $Context.NoItemSent.Add($Job)) { return }
            try { $made = Add-SfCoordinatorComment -Repository $repo -Issue $Job -Body (New-SfNoItemComment) }
            catch {
                if ($_.Exception.Message -cmatch '^GitHub answered HTTP 4[0-9][0-9] ') { throw }
                try { $again = Read-SfCoordinatorComments -Repository $repo -Issue $Job } catch { return }
                $Context['NoItemSaid'] = ((Get-SfNoItemNote -Issue @{} -Comments $again -Sources $Context.Sources) -ceq 'posted')
                return
            }
            Add-SfPostedComment -Context $Context -Job $Job -Comment $made
            $Context['NoItemSaid'] = $true
        }
        'start-worker' {
            # The job's work type is its worker:<type> label, set at routing:
            # a Ready job without one never starts (the step table). A second
            # worker label for a reviewer would make the job Not known, so the
            # start writes only the start record the worker reads.
            $workerLabels = @($Read.Job['labels'] | Where-Object { $_ -clike 'worker:*' })
            $jobType = if ($workerLabels.Count -eq 1) { $workerLabels[0].Substring('worker:'.Length) } else { $null }
            $entry = Get-SfStartWorkType -Registry $Context.Registry -Kind ([string]$Action['kind']) -JobWorkType $jobType
            if ($null -eq $entry) { throw 'Not known: the registry has no work type for this worker.' }
            # A reviewer and a security reviewer take their rules from the
            # default branch at its head commit, read now, never from the job
            # branch (design section 5, Where a reviewer's rules come from;
            # SF-REVIEWER-RULES-FROM-MAIN-1). The two reads the coordinator
            # already has: the default branch's name, then its head. A failed
            # read, or a branch with no commit, throws before the post.
            $rulesCommit = $null
            if ([string]$Action['kind'] -cne 'builder') {
                $mainName = Read-SfCoordinatorDefaultBranch -Repository $repo
                $rulesCommit = Read-SfCoordinatorBranchHead -Repository $repo -Branch $mainName
                if (-not $rulesCommit) { throw "Not known: the default branch $mainName has no commit." }
            }
            # What "done" means (design section 4; SF-DONE-MEANS-1): from the
            # one status comment of a coordinator source, which the job reader
            # found. A sentence in the issue text, or in a comment from
            # another account, is never used. With no status comment that the
            # coordinator can read, the record says Not known.
            $doneMeans = if ($Read.StatusKnown) { Get-SfDoneMeansFromStatusComment -Body $Read.Job['statusComment'] -Item ([string]$Read.Job['item']) } else { $null }
            $body = New-SfWorkerStartRecord -Issue $Job -Item ([string]$Read.Job['item']) -Kind ([string]$Action['kind']) -Round ([int]$Action['round']) `
                -StartCommit ([string]$Action['startCommit']) -WorkType ([string]$entry['key']) -StartScript ([string]$entry['scripts']['start']) -Findings @($Action['findings']) `
                -RulesCommit $rulesCommit -DoneMeans $doneMeans
            # A worker in Anthropic's cloud starts on a label event, and the
            # start record is a comment (design section 7, How a worker
            # starts; SF-WORKER-START-CLOUD-1). The order is: remove a start
            # label left from an earlier start, post the start record, add
            # the start label. So the label event comes when the record is on
            # the job ticket. A run that stops after the remove leaves no
            # record and no label, and the next run does this step again. A
            # run that stops after the record leaves a running worker with no
            # start label, and the next run writes the label
            # (Get-SfStartLabelRepair). The remove comes BEFORE the record:
            # an old label beside a new record would look complete, and no
            # label event would follow.
            $startLabel = Get-SfWorkerStartLabel -Entry $entry -Kind ([string]$Action['kind'])
            if ($startLabel) { Set-SfCoordinatorLabels -Repository $repo -Issue $Job -Remove @($startLabel) }
            $made = Add-SfCoordinatorComment -Repository $repo -Issue $Job -Body $body
            Add-SfPostedComment -Context $Context -Job $Job -Comment $made
            if ($startLabel) {
                try { Set-SfCoordinatorLabels -Repository $repo -Issue $Job -Add @($startLabel) }
                catch { throw "$(Get-SfStartLabelFailedWords -Kind ([string]$Action['kind'])) $($_.Exception.Message)" }
            }
        }
        'open-pull-request' {
            # SF-COORDINATOR-2 (design section 5): one pull request from the
            # job branch (design section 4) to the default branch. The step
            # table asks for it only when this step's fresh read found no
            # pull request of the branch: an open one moves the job to CI, a
            # merged or closed one makes the job wait for the owner and is
            # never reopened.
            # The POST and the read after an error are one function with the
            # command of a cloud builder (SF-ACTIONS-HOST-PR-1). A failed
            # read of the default branch throws here: nothing was posted. A
            # later run reads the job fresh before any second try.
            $title = if ($Read.PSObject.Properties['Title']) { [string]$Read.Title } else { $null }
            $post = Invoke-SfJobPullRequestPost -Repository $repo -Issue $Job -Title $title -OpenedBy 'coordinator'
            switch -CaseSensitive ($post.Result) {
                'opened' { Add-SfOpenedPullRequest -Context $Context -Job $Job -Number $post.Number }
                'refused' { throw "GitHub did not open the pull request. $($post.Cause)" }
                'not-listed' { throw "Not known: GitHub did not answer the call that opens the pull request, and the list does not show a pull request yet. $($post.Cause)" }
                default { throw "Not known: the coordinator could not read whether GitHub opened the pull request. $($post.Cause)" }
            }
        }
        'ask-test-run' {
            # SF-TEST-RECORD-WRITER-1 (design section 5, The test record
            # step): the run of the test record workflow for this job ticket
            # and this head commit is found by its name (the workflow's
            # run-name), on the default branch that GitHub names, read now.
            # - a run that is not completed: the job waits for it;
            # - a completed run: its record is read again from the job
            #   ticket (it can come after this run's job read). No trusted,
            #   readable record for the head commit stops the step, and the
            #   job waits for the owner (hard rule 13);
            # - no run: one dispatch. The POST is never retried (design
            #   section 14.1), and the run does no more steps for the job
            #   after it, so a run that GitHub lists late is not asked for
            #   twice in one run.
            # A failed read throws before the dispatch.
            $commit = [string]$Action['commit']
            $mainName = Read-SfCoordinatorDefaultBranch -Repository $repo
            $runName = Get-SfTestRecordRunName -Job $Job -HeadCommit $commit
            # The list comes as one object: a plain assignment keeps it a list
            # (as Read-SfCoordinatorPause reads Get-SfMergeProofList).
            $allRuns = Read-SfTestRecordRuns -Repository $repo -Branch $mainName
            $mine = @(@($allRuns) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['display_title'] -ceq $runName })
            if (@($mine | Where-Object { $_['status'] -cne 'completed' }).Count) { return }
            if ($mine.Count) {
                # A plain assignment: an if expression turns a list of one
                # source into the source itself, which the reader refuses.
                $trusted = $null
                if ($Context.Contains('TrustedSources') -and $null -ne $Context.TrustedSources) { $trusted = @($Context.TrustedSources) }
                $fresh = Read-SfCoordinatorComments -Repository $repo -Issue $Job
                $record = Get-SfJobRecord -Comments @($fresh) -TrustedSources $trusted -Kind testRecord -HeadCommit $commit
                if ($record -is [System.Collections.IDictionary] -and $record['found'] -eq $true -and $record['commit'] -ceq $commit) { return }
                throw (Get-SfTestRecordRunFinishedWords)
            }
            Send-SfTestRecordDispatch -Repository $repo -Branch $mainName -Job $Job -HeadCommit $commit
        }
        'ask-merge-run' {
            # SF-MERGE-WORKFLOW-1 (design section 5, The merge identity): the
            # GitHub Actions coordinator asks the merge workflow for the
            # merge call. Only that host gets this action: on a cloud
            # scheduled task mergeCall merge-workflow gives owner-command
            # (Get-SfCoordinatorMergeCall). The run of the merge workflow for
            # this job, pull request and commit is found by its name, among
            # the runs of the head of the default branch, read now: the
            # merge job runs only on that commit.
            # - a run that is not completed: the job waits for it;
            # - a run that ended, and the pull request is still at CI: the
            #   step stops, and the job waits for the owner. A second
            #   dispatch for the same commit would end the same way;
            # - no run: one dispatch. The POST is never retried (design
            #   section 14.1), and the run does no more steps for the job
            #   after it, so a run that GitHub lists late is not asked for
            #   twice in one run.
            # A failed read throws before the dispatch.
            # Review round 1: a run that ended counts for the stop only when
            # GitHub made it after an owner last removed factory:needs-owner
            # from the job ticket. The owner's removal is the owner's answer
            # to the stop, so the next ask sends one new dispatch, and the
            # job does not stop again on the same run. A dispatch with no
            # answer is a wait, not a stop: the next run reads the runs
            # first (hard rule 3). GitHub's 4xx answer stops the step.
            # Context.MergeAsk tells the run loop what happened: waits,
            # asked or not-known.
            $commit = [string]$Action['commit']
            $pullRequest = [long]$Action['pullRequest']
            $mainName = Read-SfCoordinatorDefaultBranch -Repository $repo
            $mainHead = Read-SfCoordinatorBranchHead -Repository $repo -Branch $mainName
            if ($mainHead -cnotmatch '^[0-9a-f]{40}$') { throw "Not known: GitHub gave no head commit for the branch $mainName." }
            $runName = Get-SfMergeRunName -Job $Job -PullRequest $pullRequest -Commit $commit
            # The list comes as one object: a plain assignment keeps it a list.
            $allRuns = Read-SfMergeRuns -Repository $repo -Commit $mainHead
            $ask = Get-SfMergeRunAsk -Runs $allRuns -RunName $runName -Asker coordinator
            if ($ask.Do -ceq 'stop') {
                $owners = if ($Context.Contains('Owners')) { [string[]]@($Context.Owners) } else { $null }
                # A plain assignment keeps the list a list.
                $labelEvents = Read-SfJobIssueEvents -Repository $repo -Issue $Job
                $cleared = Get-SfOwnerLabelRemovedTime -Events $labelEvents -Owners $owners -Name 'factory:needs-owner'
                if (-not $cleared.Known) { throw 'Not known: the coordinator could not read who removed factory:needs-owner from the job ticket.' }
                if ($null -ne $cleared.Time) { $ask = Get-SfMergeRunAsk -Runs $allRuns -RunName $runName -Asker coordinator -After $cleared.Time }
            }
            switch -CaseSensitive ($ask.Do) {
                'wait' { $Context['MergeAsk'] = 'waits'; return }
                'stop' { throw (Get-SfMergeRunEndedWords) }
                'dispatch' {
                    try { Request-SfMergeWorkflowRun -Repository $repo -Branch $mainName -Job $Job -PullRequest $pullRequest -Commit $commit }
                    catch {
                        $sendError = $_.Exception.Message
                        if ($sendError -cmatch '^GitHub answered HTTP 4[0-9][0-9] ') { throw "GitHub refused the dispatch to the merge workflow. $sendError" }
                        $Context['MergeAsk'] = 'not-known'
                        return
                    }
                    $Context['MergeAsk'] = 'asked'
                }
                default { throw 'Not known: the coordinator could not read the runs of the merge workflow.' }
            }
        }
        'ask-decider' {
            # SF-DECIDER-FIRE-1 (design section 6, How the coordinator asks
            # the decider): the question record, then one dispatch of the
            # decider workflow, whose run has the id of the question in its
            # name. With a question id the record is there already, and only
            # the dispatch goes. Each POST is sent once. GitHub's 4xx answer
            # is a refusal: the step stops, and the job waits for the owner.
            # Any other failure is Not known: GitHub may have taken the POST,
            # so the job waits, and a later run reads the comments and the
            # runs first. Context.DeciderAsk tells the run loop what
            # happened: asked or not-known.
            $Context['DeciderAsk'] = 'not-known'
            $question = $Action['question']
            if ($null -eq $question) {
                $askBody = New-SfDeciderAskRecord -Issue $Job -Item ([string]$Read.Job['item'])
                try { $made = Add-SfCoordinatorComment -Repository $repo -Issue $Job -Body $askBody }
                catch {
                    $postError = $_.Exception.Message
                    # An answer with no comment id is Not known too: GitHub
                    # took the POST.
                    if ($postError -cmatch '^GitHub did not answer |^GitHub answered HTTP 5[0-9][0-9] |^Not known: ') { return }
                    if ($postError -cmatch '^GitHub answered HTTP 4[0-9][0-9] ') { throw "$(Get-SfDeciderRefusedWords -Write question) $postError" }
                    throw
                }
                Add-SfPostedComment -Context $Context -Job $Job -Comment $made
                $question = if ($made -is [System.Collections.IDictionary]) { $made['id'] } else { $null }
                if ($question -isnot [int] -and $question -isnot [long]) { return }
            }
            try { Send-SfDeciderDispatch -Repository $repo -Branch ([string]$Action['branch']) -Job $Job -Question ([long]$question) }
            catch {
                $sendError = $_.Exception.Message
                if ($sendError -cmatch '^GitHub answered HTTP 4[0-9][0-9] ') { throw "$(Get-SfDeciderRefusedWords -Write dispatch) $sendError" }
                return
            }
            $Context['DeciderAsk'] = 'asked'
        }
        # The coordinator never makes the merge call (SF-COORDINATOR-GUARD-1;
        # design section 5, How the coordinator asks the guard): no setting
        # gives the step table mergeCall allowed (Get-SfCoordinatorMergeCall).
        # If a merge action still comes, the step stops, and the job waits for
        # the owner. Only the merge command calls Invoke-SfGitHubMergeCall.
        'merge' { throw 'The coordinator does not make the merge call.' }
        default { throw "The coordinator does not know the action $($Action['do'])." }
    }
}

function Get-SfMergeAskRunWords {
    <#
        The run line after the coordinator's ask of the merge workflow
        (SF-MERGE-WORKFLOW-1, review round 1, note 7). -Ask is what the ask
        did: waits (a run for this commit waits or runs), asked (one
        dispatch that GitHub took) or not-known (no answer to the dispatch).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowEmptyString()][string]$Ask, [Parameter(Mandatory)][string]$Commit)
    $allowed = "The guard allowed the merge at commit $Commit."
    switch -CaseSensitive ($Ask) {
        'waits' { return "$allowed A run of the merge workflow for this commit waits or runs. The next run reads it." }
        'asked' { return "$allowed The coordinator asked the merge workflow for the merge call. The next run reads the merge workflow run." }
        'not-known' { return "$allowed Not known: GitHub did not confirm the dispatch to the merge workflow. The next run reads the runs before it asks again." }
    }
    "$allowed Not known: the coordinator could not say what the ask of the merge workflow did."
}

function Get-SfCoordinatorGuardDecision {
    <#
        Runs the guard on the job's pull request and gives its decision as a
        hashtable (SF-COORDINATOR-GUARD-1; design section 5, How the
        coordinator asks the guard). The proof is the merge proof writer's
        document (Get-SfMergeProofJson, SF-MERGE-PROOF-1), read fresh from
        GitHub for the pull request and the job ticket; there is no second
        proof builder. A read the writer could not make is null in the proof,
        and the guard refuses it as Not known. The guard is not changed here:
        each refusal is its own.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][long]$PullRequest)
    $proofJson = Get-SfMergeProofJson -Repository $Context.Repository -PullRequest $PullRequest -JobIssue $Job
    Test-SfMergeAllowed -ProofJson $proofJson | ConvertFrom-Json -AsHashtable -NoEnumerate
}

function Resolve-SfCoordinatorGuardStep {
    <#
        When the step table asks for the guard, asks it and runs the step
        table again with its decision (SF-COORDINATOR-GUARD-1). Returns Next
        (the step table's answer to give the run) and Stale: $null, or the
        words for the run's line when the decision may not be written for the
        job. Moved is $true only when the branch read again shows a push.

        The guard's head commit is not the commit the step table asked for:
        the decision is stale. The branch is then read again
        (SF-GUARD-STALE-LOOP-1; design section 5, A stale head that stays):
        - it shows another commit: the head moved while the writer read the
          pull request. Stale says so, and the next run asks again;
        - it cannot be read: Stale says Not known;
        - else it did not move: the step table counts the run (stale-head).
        A step table answer with no ask-guard comes back as it was.
        Throws when the guard cannot be asked (no pull request number, or the
        writer threw): the caller stops the step.

        The decision counts only for this read, in this run: it is never
        stored and never used again (design section 5, The guard's answer).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Read, [Parameter(Mandatory)][object]$Next)
    $ask = @($Next.Actions | Where-Object { $_['do'] -ceq 'ask-guard' })
    if (-not $ask.Count) { return [pscustomobject]@{ Next = $Next; Stale = $null; Moved = $false } }
    $commit = [string]$ask[0]['commit']
    $pull = $Read.Job['pullRequest']
    $number = if ($pull -is [System.Collections.IDictionary]) { $pull['number'] } else { $null }
    if (($number -isnot [int] -and $number -isnot [long]) -or $number -lt 1) { throw 'Not known: the job read gave no pull request number for the guard.' }
    $decision = Get-SfCoordinatorGuardDecision -Context $Context -Job $Job -PullRequest ([long]$number)
    # A decision for a commit the guard read is for that commit only. A
    # decision with no commit (the guard could not read the head) goes to
    # the step table, which makes the job wait for the owner.
    $guardHead = if ($decision -is [System.Collections.IDictionary]) { $decision['headCommit'] } else { $null }
    $doc = [ordered]@{}
    foreach ($k in $Read.Job.Keys) { $doc[$k] = $Read.Job[$k] }
    if ($guardHead -is [string] -and $guardHead -cne $commit) {
        try { $branchNow = Read-SfCoordinatorBranchHead -Repository $Context.Repository -Branch (Get-SfJobBranchName -Issue $Job) }
        catch { return [pscustomobject]@{ Next = $Next; Stale = 'Not known: the guard read another head commit than the job has, and the coordinator could not read the branch again. It wrote nothing for the job. The next run asks the guard again.'; Moved = $false } }
        if ($branchNow -is [string] -and $branchNow -cne $commit) { return [pscustomobject]@{ Next = $Next; Stale = (Get-SfCoordinatorStaleGuardWords); Moved = $true } }
        $doc['staleHeadStays'] = $true
        $doc['staleHeadNoBranch'] = ($null -eq $branchNow)
    }
    $doc['guardDecision'] = $decision
    [pscustomobject]@{ Next = (Get-SfNextStep -Job $doc); Stale = $null; Moved = $false }
}

function Get-SfScriptsReadName {
    <# The plain name of the scripts read in a failed read (design section 14.1; SF-WORKTYPE-SCRIPTS-GATE-1). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'the scripts of the work type'
}

function Resolve-SfCoordinatorScriptStep {
    <#
    .SYNOPSIS
        When the step table asks for the scripts of a worker start, reads
        them and runs the step table again with the answers
        (SF-WORKTYPE-SCRIPTS-GATE-1; design section 5, The scripts check
        before a worker start).
    .DESCRIPTION
        For each kind the ask names, the registry entry that does the start
        is the one the start itself uses (Get-SfStartWorkType, with the job's
        worker:<type> label). The reads: the name of the default branch
        once (Read-SfCoordinatorDefaultBranch), then each script path of
        each entry (Get-SfWorkerScriptReadPath) with the file read that
        routing uses (Get-SfMergeProofFile): HTTP 404 is a missing script.
        So one builder start adds 4 GET calls, and the start of the reviewer
        and the security reviewer adds 7. A path that is not a .ps1 file
        under .factory/ is never read.

        A read that GitHub does not answer is a failed read (design section
        14.1): the step table then answers with the read wait, never with a
        missing script and never with a start. A step table answer with no
        ask-scripts comes back as it was. Throws when the step table asks
        again after the answers: the caller stops the step.

        The answers count only for this read, in this run: they are never
        stored. Each run reads the scripts again before each start.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Read, [Parameter(Mandatory)][object]$Next)
    $ask = @($Next.Actions | Where-Object { $_['do'] -ceq 'ask-scripts' })
    if (-not $ask.Count) { return $Next }
    $repo = $Context.Repository
    $workerLabels = @($Read.Job['labels'] | Where-Object { $_ -clike 'worker:*' })
    $jobType = if ($workerLabels.Count -eq 1) { $workerLabels[0].Substring('worker:'.Length) } else { $null }
    $doc = [ordered]@{}
    foreach ($k in $Read.Job.Keys) { $doc[$k] = $Read.Job[$k] }
    $answers = [ordered]@{}
    if ($doc.Contains('workerScripts') -and $doc['workerScripts'] -is [System.Collections.IDictionary]) {
        foreach ($k in $doc['workerScripts'].Keys) { $answers[$k] = $doc['workerScripts'][$k] }
    }
    $mainName = $null
    $failed = $false
    foreach ($kind in @($ask[0]['kinds'] | ForEach-Object { [string]$_ })) {
        $entry = Get-SfStartWorkType -Registry $Context.Registry -Kind $kind -JobWorkType $jobType
        $found = @{}
        foreach ($scriptPath in @(Get-SfWorkerScriptReadPath -Entry $entry)) {
            try {
                if ($null -eq $mainName) { $mainName = Read-SfCoordinatorDefaultBranch -Repository $repo }
                $found[$scriptPath] = [bool](Get-SfMergeProofFile -Repository $repo -FilePath $scriptPath -Ref $mainName)['found']
            }
            catch { $failed = $true; break }
        }
        if ($failed) { break }
        $answers[$kind] = Get-SfWorkerScriptAnswer -Entry $entry -Kind $kind -Found $found
    }
    if ($failed) { $doc['failedReads'] = @(@($doc['failedReads'] | Where-Object { $_ }) + (Get-SfScriptsReadName)) }
    $doc['workerScripts'] = $answers
    $again = Get-SfNextStep -Job $doc
    if (@($again.Actions | Where-Object { $_['do'] -ceq 'ask-scripts' }).Count) { throw 'Not known: the step table asked for the scripts again after the coordinator read them.' }
    $again
}

function Get-SfCoordinatorStaleGuardWords {
    <# The run's line for a guard decision on a head that moved (SF-COORDINATOR-GUARD-1). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'The head commit moved while the coordinator asked the guard. The next run asks the guard again.'
}

function Test-SfRunCounted {
    <#
        Whether this run counted the job before for one step: read-wait (the
        failed reads, Context.Counted) or stale-head (Context.CountedStale).
        A run counts a job once for each, also in a second round.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter()][AllowNull()][string]$Step)
    $key = @{ 'read-wait' = 'Counted'; 'stale-head' = 'CountedStale' }[[string]$Step]
    $null -ne $key -and $Context.Contains($key) -and $Context[$key].Contains($Job)
}

function Add-SfRunCounted {
    <# Keeps that this run counted the job for one step (Test-SfRunCounted). #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][ValidateSet('read-wait', 'stale-head')][string]$Step)
    $key = if ($Step -ceq 'stale-head') { 'CountedStale' } else { 'Counted' }
    if (-not $Context.Contains($key)) { $Context[$key] = [System.Collections.Generic.HashSet[long]]::new() }
    $null = $Context[$key].Add($Job)
}

function Clear-SfCoordinatorReadCount {
    <#
        Takes an old count of failed reads and an old stale head away after a
        step or a stop that wrote no status, in one status write
        (Get-SfReadCountReset; design sections 5 and 14.1;
        SF-READ-WAIT-TIME-1, SF-GUARD-STALE-LOOP-1). -Read is the last read of the job.
        Returns the sentence for the run's line when the write failed, with a
        space before it, else an empty string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Read, [Parameter(Mandatory)][string]$Words, [Parameter()][switch]$EndsOwnerWait)
    try {
        $reset = Get-SfReadCountReset -Job $Read.Job -Words $Words -EndsOwnerWait:$EndsOwnerWait
        if ($null -ne $reset) { Invoke-SfCoordinatorAction -Context $Context -Job $Job -Action ([ordered]@{ do = 'write-status'; status = $reset }) -Read $Read }
    }
    catch { return ' The coordinator could not take the old count away. A later run tries again.' }
    ''
}

function Stop-SfCoordinatorJob {
    <#
        Makes the job wait for the owner with the coordinator's reason: reads
        the job fresh, runs the step table with stopReason, and does its
        actions (the needs-owner label, then the status). Each write that
        fails is left: the run then says so in its result. Returns Written
        ($true when every write worked), OwnerLabel ($true when this stop
        wrote the needs-owner label: the status write can fail after the
        label write, so one answer cannot stand for the other) and CountWords
        (the answer of Clear-SfCoordinatorReadCount).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][string]$Reason)
    $all = $true
    $ownerLabel = $false
    $read = Read-SfCoordinatorJob -Context $Context -Job $Job
    # A closed job ticket waits for nobody (ClosedJob.ps1).
    $closed = { param($from) [pscustomobject]@{ Written = $true; OwnerLabel = $false; CountWords = ''; ClosedWords = (Remove-SfClosedJobLabel -Context $Context -Job $Job -Read $from) } }
    if ($read.Closed) { return (& $closed $read) }
    if ($read.PostedMissing) { return [pscustomobject]@{ Written = $false; OwnerLabel = $false } }
    # With no comment list the status comment is not known: a new one would
    # be a second (design section 14.1). Nothing is written.
    if (-not $read.CommentsRead) { return [pscustomobject]@{ Written = $false; OwnerLabel = $false } }
    if (@($read.Repair).Count) {
        # A label change the failed step left half done: repair it first, so
        # the step table can read one state and write the status.
        try {
            Set-SfCoordinatorLabels -Repository $Context.Repository -Issue $Job -Remove @($read.Repair)
            $read = Read-SfCoordinatorJob -Context $Context -Job $Job
        }
        catch { $all = $false }
        if ($read.Closed) { return (& $closed $read) }
    }
    $doc = [ordered]@{}
    foreach ($k in $read.Job.Keys) { $doc[$k] = $read.Job[$k] }
    $doc['stopReason'] = $Reason
    $next = Get-SfNextStep -Job $doc
    # A job that waits for the owner is not ready to merge
    # (SF-READY-TO-MERGE-1). A removal that fails is left for the next run.
    $null = Remove-SfReadyLabel -Context $Context -Job $Job -Change (Get-SfReadyLabelChange -Read $read -Next $next -MergesByItself $Context.Settings.factoryMergesByItself)
    foreach ($a in @($next.Actions)) {
        try {
            Invoke-SfCoordinatorAction -Context $Context -Job $Job -Action $a -Read $read
            if ($a['do'] -ceq 'labels' -and @($a['add']) -ccontains 'factory:needs-owner') { $ownerLabel = $true }
        }
        catch { $all = $false }
    }
    # A stop with no status to write leaves no old count of failed reads. That
    # is a title with no item ID (Get-SfNextStep): the title is then the
    # reason. In every other case the reason is the one of the stop. A status
    # write of the stop that failed is not sent again: GitHub can have accepted
    # it, and a write from the old text would take the stop's reason away.
    $countWords = ''
    if (-not @($next.Actions | Where-Object { $_['do'] -ceq 'write-status' }).Count) {
        $byTitle = $read.Job.Contains('noItemNote')
        $countWords = Clear-SfCoordinatorReadCount -Context $Context -Job $Job -Read $read -Words $(if ($byTitle) { Get-SfNoItemWords } else { $Reason }) -EndsOwnerWait:$byTitle
    }
    [pscustomobject]@{ Written = $all; OwnerLabel = $ownerLabel; CountWords = $countWords }
}

function Invoke-SfCoordinatorJobStop {
    <#
        Stop-SfCoordinatorJob for a round, in a try of its own (design
        section 5, One job that throws; SF-RUN-JOB-ISOLATION-1): an error in
        the stop never hides the first error, and never ends the round before
        its release. After such an error the job ticket could not be read as
        a job, so the one write left is the needs-owner label. A job ticket
        that a fresh read shows as closed does not get it (ClosedJob.ps1).
        When that read fails too, the label goes on: an open job must not
        lose its wait, and more waiting is always safe. Returns
        Written ($true when every write of the stop worked) and Words (the
        sentences for the run's line, with a space before them). The words
        say that the job waits only when the label is on the job ticket: the
        stop wrote it, or, after a stop that failed, a fresh read shows it
        (a label from before, or a write whose answer was lost).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][string]$Reason)
    $stopError = ''
    try {
        $stop = Stop-SfCoordinatorJob -Context $Context -Job $Job -Reason $Reason
        if ($stop.ClosedWords) { return [pscustomobject]@{ Written = $true; Words = " $($stop.ClosedWords)" } }
        $stopError = $stop.CountWords
        if ($stop.Written) { return [pscustomobject]@{ Written = $true; Words = " The job waits for the owner.$stopError" } }
        $waits = $stop.OwnerLabel
    }
    catch {
        $stopError = " The stop of the job also failed. $(Get-SfCoordinatorErrorWords -ErrorRecord $_)"
        $issue = $null
        try { $issue = Read-SfCoordinatorIssue -Repository $Context.Repository -Issue $Job } catch { $issue = $null }
        if ($issue -is [System.Collections.IDictionary] -and $issue['state'] -ceq 'closed') {
            $words = Remove-SfClosedJobLabel -Context $Context -Job $Job -Read ([pscustomobject]@{ Job = @{ labels = [string[]](Get-SfAppLabelName -Issue $issue) } })
            return [pscustomobject]@{ Written = $true; Words = " $words$stopError" }
        }
        try { Set-SfCoordinatorLabels -Repository $Context.Repository -Issue $Job -Add @('factory:needs-owner'); $waits = $true }
        catch { $waits = $false }
    }
    if (-not $waits) {
        try { $waits = (Get-SfAppLabelName -Issue (Read-SfCoordinatorIssue -Repository $Context.Repository -Issue $Job)) -ccontains 'factory:needs-owner' }
        catch { $waits = $false }
    }
    $label = if ($waits) { 'The job waits for the owner. The coordinator could not write that to the job ticket.' } else { 'The coordinator could not make the job wait for the owner.' }
    [pscustomobject]@{ Written = $false; Words = " $label$stopError" }
}

function Invoke-SfCoordinatorJobRound {
    <#
        One round for one job: the claim, the lock, the steps, the release.
        Returns Line (what the round did), Released (the id of the release
        it posted, or 0) and SeenClaim (the newest claim for the job that the
        round saw before its last read of the job).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job)
    $repo = $Context.Repository
    $limits = $Context.Limits
    $done = { param($text, $released, $seen) [pscustomobject]@{ Line = $text; Released = [long]$released; SeenClaim = [long]$seen } }
    $claimOnce = {
        $posted = Add-SfCoordinatorComment -Repository $repo -Issue $Context.LockIssue -Body (New-SfLockLine -Claim -Job $Job -Token (New-SfLockToken))
        [long]$posted['id']
    }

    # With -Lock none the host lets one run go at a time (design section
    # 14.5): no claim, no lock read before each step, and no release. The
    # run checked the registry for that host before it came here.
    $noLock = ($Context.Contains('Lock') -and $Context.Lock -ceq 'none')

    # ---- 0. read the job before any claim (SF-COORDINATOR-EVENTS-1) ----
    # A run claims the lock only when the step table gives an action: a job
    # that only waits gets no lock comment (design section 5). The read here
    # decides only whether to claim; after the claim the run reads the job
    # again and decides on that read. Anything that throws here claims, and
    # the steps below decide. With no lock there is no claim to spare.
    $preClosed = $false
    if (-not $noLock) {
        $need = $null
        try {
            $pre = Read-SfCoordinatorJob -Context $Context -Job $Job
            # A closed job ticket (ClosedJob.ps1): a claim only for a label
            # to remove.
            $preClosed = [bool]$pre.Closed
            if ($preClosed -and -not @(Get-SfClosedJobLabel -Labels $pre.Job['labels']).Count) { return (& $done 'The job ticket is closed. Nothing to do. It posted no claim.' 0 0) }
            $preNext = $null
            if (-not $preClosed -and -not $pre.PostedMissing -and $pre.CommentsRead -and -not (@($pre.Repair).Count -and -not @($pre.Job['failedReads']).Count)) {
                $preNext = Get-SfNextStep -Job $pre.Job
                # The guard only reads, so the read before the claim asks it
                # too (SF-COORDINATOR-GUARD-1): a job whose status comment
                # already shows the guard's answer gets no claim. A head that
                # moved writes nothing, so it gets no claim either. A stale
                # head that stays must be counted, so it gets one
                # (SF-GUARD-STALE-LOOP-1). A guard
                # that cannot be asked throws: the run claims, and the steps
                # below decide.
                $preGuard = Resolve-SfCoordinatorGuardStep -Context $Context -Job $Job -Read $pre -Next $preNext
                # An old count is still there after a push: the run claims,
                # and takes it away after the claim (SF-READ-WAIT-TIME-1). A
                # second read of the branch that failed takes nothing away.
                if ($preGuard.Stale -and -not $preGuard.Moved) { return (& $done "$($preGuard.Stale) It posted no claim." 0 0) }
                if ($preGuard.Stale -and $null -eq (Get-SfReadCountReset -Job $pre.Job -Words (Get-SfCoordinatorStaleGuardWords) -EndsOwnerWait)) { return (& $done "$($preGuard.Stale) It posted no claim." 0 0) }
                $preNext = $preGuard.Next
                # The scripts of the work type can be the one read that
                # fails. While the status comment counts failed reads, the
                # read before the claim reads them too, so a job that only
                # waits gets no claim in each run (SF-READ-WAIT-TIME-1). A
                # job with no count reads them after the claim only.
                $preStatus = ConvertFrom-SfStatusComment -Body $pre.Job['statusComment']
                if ($preStatus.Result -eq 'ok' -and (Get-SfStatusFailedReadRuns -Status $preStatus.Status) -gt 0) {
                    $preNext = Resolve-SfCoordinatorScriptStep -Context $Context -Job $Job -Read $pre -Next $preNext
                }
            }
            $counted = ($null -ne $preNext -and (Test-SfRunCounted -Context $Context -Job $Job -Step $preNext.Step))
            $need = if ($preClosed) { $null } else { Get-SfCoordinatorClaimNeed -Read $pre -Next $preNext -Counted $counted }
            # The label ready-to-merge to add or to remove: the run claims
            # (SF-READY-TO-MERGE-1).
            $preReady = Get-SfReadyLabelChange -Read $pre -Next $preNext -MergesByItself $Context.Settings.factoryMergesByItself
            if (@($preReady.Add).Count -or @($preReady.Remove).Count) { $need = $null }
            # A step that writes nothing, beside an old count of failed reads
            # (SF-READ-WAIT-TIME-1) or an old stale head
            # (SF-GUARD-STALE-LOOP-1): the run claims to take it away.
            if ($null -ne $preNext -and $preNext.Step -cnotin 'read-wait', 'stale-head' -and $null -ne (Get-SfReadCountReset -Job $pre.Job -Words $preNext.Reason -EndsOwnerWait:($pre.Job.Contains('noItemNote')))) { $need = $null }
        }
        catch { $need = $null }
        if ($null -ne $need -and -not $need.Act) { return (& $done $need.Line 0 0) }
    }

    # ---- 1. the lock ----
    if ($noLock) { $claimId = [long]0; $lock = [pscustomobject]@{ Result = 'held'; LastClaim = [long]0 } }
    else {
        # The time before the claim post: the claim on GitHub is not older
        # than this (SF-LOCK-UNKNOWN-1, the release after a failed read).
        $claimedAt = Get-SfCoordinatorClock
        try { $claimId = & $claimOnce }
        catch { return (& $done 'Not known: the coordinator could not post its claim on the lock issue. It did nothing.' 0 0) }
        Wait-SfCoordinatorSeconds -Seconds $limits.ClaimWaitSeconds
        $lock = Read-SfCoordinatorLock -Context $Context -Job $Job -ClaimId $claimId
        if ($lock.Result -eq 'stale') {
            try {
                $null = Add-SfCoordinatorComment -Repository $repo -Issue $Context.LockIssue -Body (New-SfLockLine -Release -Job $Job -StaleClaim $lock.Winner)
                $claimedAt = Get-SfCoordinatorClock
                $claimId = & $claimOnce
            }
            catch { return (& $done 'Not known: the coordinator could not take over a stale claim. It did nothing.' 0 0) }
            Wait-SfCoordinatorSeconds -Seconds $limits.ClaimWaitSeconds
            $lock = Read-SfCoordinatorLock -Context $Context -Job $Job -ClaimId $claimId
        }
        if ($lock.Result -ne 'held') {
            # A second stale answer after a takeover is not taken over again.
            # A lock that is Not known leaves the claim, and the run posts a
            # lock note (design section 5, A lock read that fails).
            $why = if ($lock.Result -eq 'not-known') { "$($lock.Reason) It did nothing. $(Add-SfCoordinatorLockNote -Context $Context -Job $Job -ClaimId $claimId)" } else { 'another coordinator run holds the lock. It did nothing.' }
            return (& $done $why 0 0)
        }
    }
    # The last lock read that worked said held (SF-LOCK-UNKNOWN-1): only
    # then may a run post its release after a failed read.
    $lastHeld = $true

    # ---- the lock notes reach the owner (SF-LOCK-UNKNOWN-1) ----
    # A run that holds the lock and counts LockNotKnownRuns notes, after the
    # last release and after the owner's last answer, makes the job wait for
    # the owner, and does no other step. If it cannot write that, it posts
    # no release: the notes stay, and the next run that holds the lock tries
    # again. Once the owner answers, those notes no longer count (review
    # finding 1).
    $reported = $false
    $outcome = $null
    $lockWords = $null
    $lockError = ''
    try { if (-not $noLock) { $lockWords = Get-SfLockNotKnownReport -Context $Context -Job $Job -Lock $lock } }
    catch {
        # The notes can be at the limit, so this wait for the owner follows
        # the same rule: no release when it is not written
        # (SF-RUN-JOB-ISOLATION-1, review round 1, note a).
        $lockWords = 'The coordinator could not do a step. The step stopped.'
        $lockError = " $(Get-SfCoordinatorErrorWords -ErrorRecord $_)"
    }
    if ($null -ne $lockWords) {
        $stop = Invoke-SfCoordinatorJobStop -Context $Context -Job $Job -Reason $lockWords
        if (-not $stop.Written) { return (& $done "$lockWords$lockError$($stop.Words) It posted no release, so the next run that holds the lock tries again." 0 0) }
        $outcome = "$lockWords$lockError$($stop.Words)"
        $reported = $true
    }

    # ---- 2 to 4. the steps ----
    $steps = 0
    # The last read of the job when all its reads worked and no status write
    # came after it: an old count of failed reads can still be in the status
    # comment (Get-SfReadCountReset; SF-READ-WAIT-TIME-1).
    $leftRead = $null
    $leftWords = ''
    $endsOwnerWait = $false
    $seen = [long]$lock.LastClaim
    while (-not $reported) {
      try {
        if (((Get-SfCoordinatorClock) - $Context.Started).TotalSeconds -ge $limits.RunBudgetSeconds) {
            $outcome = "The run reached its time limit after $steps steps. The next run goes on."
            break
        }
        if (-not $noLock) {
            $again = Read-SfCoordinatorLock -Context $Context -Job $Job -ClaimId $claimId
            if ($again.Result -ne 'not-known') { $lastHeld = ($again.Result -eq 'held') }
            if ($again.Result -ne 'held') {
                $outcome = if ($again.Result -eq 'not-known') { "$($again.Reason) The run stopped after $steps steps." } else { "A release came after the claim of this run. The run stopped after $steps steps." }
                break
            }
            # Every claim seen here came from an event before this read of the
            # job, so this read covers it. A claim after it is read again
            # before the lock goes (Invoke-SfCoordinatorJob).
            $seen = [long]$again.LastClaim
        }
        $leftRead = $null
        $read = Read-SfCoordinatorJob -Context $Context -Job $Job
        # No step and no wait for the owner on a closed job ticket, also when
        # it closed after the start of this run (ClosedJob.ps1).
        if ($read.Closed) { $outcome = Remove-SfClosedJobLabel -Context $Context -Job $Job -Read $read; break }
        if ($read.PostedMissing) {
            # GitHub did not list a comment this run posted (a start record or
            # the status comment), or a pull request it opened: the read is
            # Not known, and nothing is done on it, so no worker starts twice,
            # no second status is made and no second pull request opens.
            $outcome = "$(Get-SfPostedMissingWords -Read $read) The run stopped after $steps steps."
            break
        }
        if (-not $read.CommentsRead) {
            # The count of failed reads lives in the status comment, and the
            # status comment is not known with no comment list: nothing is
            # written for the job (design section 14.1).
            $outcome = "Not known: the coordinator could not read the comments of the job ticket. It cannot read the count of failed reads, so it wrote nothing for the job. The run stopped after $steps steps."
            break
        }

        $leftRead = $read
        $leftWords = 'All reads of this job work again.'

        # The start labels that no worker needs any more go before any label
        # is added, and also while the job only waits: then a label that
        # another account adds starts no session either
        # (SF-CLOUD-WORKER-NOISE-1). It is no step, and it needs no new read:
        # no step reads a start label.
        if (-not @($read.Job['failedReads']).Count) { Remove-SfSpentStartLabel -Context $Context -Job $Job -Read $read }

        # A run with a failed read repairs no label: its one write is the
        # count of failed reads (design section 14.1; review note b). The
        # step table reads the two state labels as Not known and writes the
        # count on the status comment as it was.
        # A start label that a stopped run did not write is repaired the same
        # way (Get-SfStartLabelRepair; SF-WORKER-START-CLOUD-1).
        if ((@($read.Repair).Count -or @(Get-SfReadStartLabel -Read $read).Count) -and -not @($read.Job['failedReads']).Count) {
            if ($steps -ge $limits.MaxSteps) { $outcome = 'limit'; break }
            try { Set-SfCoordinatorLabels -Repository $repo -Issue $Job -Add @(Get-SfReadStartLabel -Read $read) -Remove @($read.Repair) }
            catch { $outcome = @{ failed = (Get-SfCoordinatorActionWords -Action @{ do = 'repair' }) }; break }
            $steps++
            continue
        }

        $next = Get-SfNextStep -Job $read.Job
        # Beside a late comment too, the reason is only the one of the title.
        $endsOwnerWait = $read.Job.Contains('noItemNote')
        $leftWords = if ($endsOwnerWait) { Get-SfNoItemWords } else { $next.Reason }
        if (@($next.Actions | Where-Object { $_.do -eq 'ask-guard' }).Count) {
            # SF-COORDINATOR-GUARD-1: the guard on the merge proof of this
            # read. A decision on a head that moved writes nothing.
            try { $resolved = Resolve-SfCoordinatorGuardStep -Context $Context -Job $Job -Read $read -Next $next }
            catch { $outcome = @{ failed = (Get-SfCoordinatorActionWords -Action @{ do = 'ask-guard' }) }; break }
            if ($resolved.Stale) {
                # A second read of the branch that failed is a failed read, so
                # the run takes no old count away (SF-GUARD-STALE-LOOP-1).
                if ($resolved.Moved) { $leftWords = $resolved.Stale; $endsOwnerWait = $true } else { $leftRead = $null }
                $outcome = "$($resolved.Stale) The run stopped after $steps steps."
                break
            }
            $next = $resolved.Next
        }
        if (@($next.Actions | Where-Object { $_.do -eq 'ask-scripts' }).Count) {
            # SF-WORKTYPE-SCRIPTS-GATE-1: the scripts of the worker the step
            # starts, read on this run's lock, before any write for the step.
            try { $next = Resolve-SfCoordinatorScriptStep -Context $Context -Job $Job -Read $read -Next $next }
            catch { $outcome = @{ failed = (Get-SfCoordinatorActionWords -Action @{ do = 'ask-scripts' }) }; break }
        }
        if (-not $next.Wait -and $steps -ge $limits.MaxSteps) { $outcome = 'limit'; break }

        $readWait = ($next.Step -ceq 'read-wait')
        $staleHead = ($next.Step -ceq 'stale-head')
        # The scripts of the work type can be the one read that failed.
        # A run that counts a stale head leaves that count, also when the
        # status comment has the same words already.
        if ($readWait -or $staleHead) { $leftRead = $null }
        if (Test-SfRunCounted -Context $Context -Job $Job -Step $next.Step) {
            # A run counts a job once (design section 14.1), also in a second
            # round after a claim came before its release.
            $outcome = "The job waits: $($next.Reason) $(Get-SfRunCountedWords -Step $next.Step)"
            break
        }

        # SF-READY-TO-MERGE-1 (design section 4): the label goes before the
        # other writes of the step, and it comes after them (below). A write
        # that fails stops no step: its words go in the line of the run.
        $ready = Get-SfReadyLabelChange -Read $read -Next $next -MergesByItself $Context.Settings.factoryMergesByItself
        $readyWords = Remove-SfReadyLabel -Context $Context -Job $Job -Change $ready
        $failed = $null
        $started = $false
        $asked = $false
        $unsaid = $false
        $Context['MergeAsk'] = $null
        foreach ($a in @($next.Actions)) {
            if ($a.do -eq 'ask-guard') { continue }
            try { Invoke-SfCoordinatorAction -Context $Context -Job $Job -Action $a -Read $read }
            catch { $failed = Get-SfCoordinatorActionWords -Action $a -Failure $_.Exception.Message; break }
            if ($a.do -eq 'start-worker') { $started = $true }
            if ($a.do -eq 'ask-test-run') { $asked = 'The next run reads the test record run.' }
            if ($a.do -eq 'ask-merge-run') { $asked = Get-SfMergeAskRunWords -Ask ([string]$Context['MergeAsk']) -Commit ([string]$a.commit) }
            if ($a.do -eq 'ask-decider') {
                # Not confirmed: the status does not say that the coordinator
                # asked. A later run reads what GitHub has.
                $asked = Get-SfDeciderAskRunWords -Ask ([string]$Context['DeciderAsk'])
                if ($Context['DeciderAsk'] -cne 'asked') { $leftWords = $asked; $endsOwnerWait = $true; break }
            }
            # No label with no reason: a later run reads the comments first
            # (SF-STATUS-NO-ITEM-1).
            if ($a.do -eq 'say-no-item' -and -not $Context['NoItemSaid']) { $unsaid = $true; break }
            # Each status write of the step table has the count of this read.
            if ($a.do -eq 'write-status') { $leftRead = $null }
        }
        # A step that failed writes no more, or its stop takes the count away.
        if ($failed) { $leftRead = $null }
        if ($failed -and $readWait) {
            # A run that cannot write the count writes nothing more for the
            # job and starts nothing. The next run reads the count as it is
            # (design section 14.1). The status write is the one action.
            $outcome = "$($next.Reason) The coordinator could not write the count of failed reads. It wrote nothing more for the job."
            break
        }
        if ($failed -and $next.Step -ceq 'end-read-wait') {
            # One more short fault, never a wait for the owner: the mark
            # stays, and the next run tries again (SF-READ-WAIT-TIME-1).
            $outcome = "All reads of this job work again. $($failed -replace ' The step stopped\.$', '') It wrote nothing more for the job. The next run tries again."
            break
        }
        if ($failed -and $staleHead -and $a.do -ceq 'labels') {
            # The status comment has the count and the reason with the two
            # commits. A stop here would write over them and start the count
            # again, so the run writes nothing more, and the next run adds
            # the label (SF-GUARD-STALE-LOOP-1).
            $outcome = "$($next.Reason) $($failed -replace ' The step stopped\.$', '') It wrote nothing more for the job. The next run tries again."
            break
        }
        if ($failed) { $outcome = @{ failed = $failed }; break }
        if ($readWait -or $staleHead) { Add-SfRunCounted -Context $Context -Job $Job -Step $next.Step }
        if ($unsaid) { $outcome = "$($next.Reason) Not known: GitHub did not confirm the comment that gives the reason. A later run reads the comments before it writes."; break }
        $readyWords += Add-SfReadyLabel -Context $Context -Job $Job -Read $read -Change $ready
        if ($next.Wait) { $outcome = "The job waits: $($next.Reason)$readyWords"; break }
        $steps++
        if ($started) {
            # After a worker start the run does no more steps for this job: a
            # later read in the same run could miss the new start record
            # (GitHub may list it late), and the worker's own events wake the
            # next run.
            $outcome = "$($next.Reason) The next run reads the worker."
            break
        }
        if ($asked) {
            # After the ask for a test record run the run does no more steps
            # for this job: GitHub may list a new run late, and a second ask
            # in this run would send a second dispatch (SF-TEST-RECORD-WRITER-1).
            # The ask for a merge run stops in the same way (SF-MERGE-WORKFLOW-1).
            # Its words say what the ask did, not the step table's reason
            # (review round 1, note 7).
            $outcome = if ($a.do -eq 'ask-merge-run' -or $next.Step -ceq 'ask-decider') { $asked } else { "$($next.Reason) $asked" }
            break
        }
      }
      catch {
        # Nothing above should throw; if it does, the step stops like a
        # failed action, never with the lock held and no word to the owner.
        $outcome = @{ failed = 'The coordinator could not do a step. The step stopped.'; error = " $(Get-SfCoordinatorErrorWords -ErrorRecord $_)" }
        break
      }
    }

    # A run whose reads all worked leaves no old count of failed reads (design
    # section 14.1; SF-READ-WAIT-TIME-1): the last write, while the run holds
    # the lock. A stop does it itself (Stop-SfCoordinatorJob).
    $resetCount = {
        if ($null -eq $leftRead) { return '' }
        Clear-SfCoordinatorReadCount -Context $Context -Job $Job -Read $leftRead -Words $leftWords -EndsOwnerWait:$endsOwnerWait
    }

    if ($outcome -eq 'limit') {
        $leftRead = $null
        $reason = "The coordinator stopped after $($limits.MaxSteps) steps in one run. The step table did not give a wait."
        $stop = Invoke-SfCoordinatorJobStop -Context $Context -Job $Job -Reason $reason
        $outcome = "The run reached the step limit of $($limits.MaxSteps).$($stop.Words)"
    }
    elseif ($outcome -is [hashtable]) {
        $leftRead = $null
        $stop = Invoke-SfCoordinatorJobStop -Context $Context -Job $Job -Reason $outcome.failed
        $outcome = "$($outcome.failed)$($outcome.error) The run stopped after $steps steps.$($stop.Words)"
    }

    # ---- 5. the release, only while the run still holds the lock ----
    # With no lock there is nothing to release, and no second round
    # (Invoke-SfCoordinatorJob stops when Released is 0).
    if ($noLock) { return (& $done ($outcome + (& $resetCount)) 0 0) }
    $final = Read-SfCoordinatorLock -Context $Context -Job $Job -ClaimId $claimId
    if ($final.Result -eq 'not-known' -and (Test-SfLockReleaseAfterNotKnown -LastHeld $lastHeld -ClaimedAt $claimedAt -Now (Get-SfCoordinatorClock) -StaleAfterSeconds $limits.StaleAfterSeconds)) {
        # A failed read is Not known, never a release by another run (hard
        # rule 13). While this run held the lock no other run held it, and a
        # takeover needs a stale claim: so the run posts its release, and the
        # job does not wait for a stale claim (design section 5, A lock read
        # that fails; SF-LOCK-UNKNOWN-1).
        $outcome += ' Not known: the coordinator could not read the lock issue before its release. Its last lock read showed that it held the lock, so it posted its release.'
    }
    elseif ($final.Result -ne 'held') {
        # Otherwise the claim stays until it is stale, and the run posts a
        # lock note: the count that reaches the owner.
        if ($final.Result -eq 'not-known') { $outcome += " Not known: the coordinator could not read the lock issue before its release. It posted no release. $(Add-SfCoordinatorLockNote -Context $Context -Job $Job -ClaimId $claimId)" }
        elseif ($outcome -notmatch 'release came after') { $outcome += ' A release came after the claim of this run, so it posted no release.' }
        return (& $done $outcome 0 $seen)
    }
    else { $outcome += (& $resetCount) }
    try {
        $posted = Add-SfCoordinatorComment -Repository $repo -Issue $Context.LockIssue -Body (New-SfLockLine -Release -Job $Job)
        return (& $done $outcome ([long]$posted['id']) $seen)
    }
    catch { return (& $done ($outcome + ' The coordinator could not post its release; the claim is stale after the time limit.') 0 $seen) }
}

function Invoke-SfCoordinatorJob {
    <#
    .SYNOPSIS
        One run for one job: rounds of the lock, the steps and the release.
    .DESCRIPTION
        -Context: Repository, LockIssue, Sources (the coordinator's trusted
        sources), TrustedSources (every trusted source, for the verdict and
        end records), Registry, MergeCall, Limits, Started (the run's start time),
        Posted (the comment ids the run posted, by job), Opened (the pull
        request numbers the run opened, by job; SF-COORDINATOR-2), ControlIssue and
        Owners (for the pause, design section 14.2), Counted (the jobs this
        run counted a failed read for, design section 14.1), CountedStale (the
        jobs this run counted a stale head for, SF-GUARD-STALE-LOOP-1),
        Settings (the risky paths for routing), Labeled (the work type labels
        the run set, by job; SF-ROUTE-1) and OwnLabels (the round and work
        type labels the run set, by job; SF-OWNER-LABEL-RULE-1).

        An event that comes while a run holds the lock is not lost (design
        section 5): its run posts a claim and does nothing. After the winner
        posts its release, it reads the lock issue again. A claim for the job
        after the winner's last read of the job and before its release came
        from an event the winner did not read, and that release made the
        claim count for nothing. So the winner claims again and runs one more
        round. A claim after the release is not voided: its own run acts.
        At most 3 rounds, and none after the time limit.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job)
    $lines = [System.Collections.Generic.List[string]]::new()
    # The round limit is the break at the end of the loop, so the line of the
    # last round says that no round follows.
    # One job that throws never ends the run for the jobs after it (design
    # section 5, One job that throws; SF-RUN-JOB-ISOLATION-1): the catch keeps
    # the lines of the rounds before the error. It writes nothing on GitHub:
    # the run does not know at this place whether it holds the lock.
    try {
      for ($round = 1; $true; $round++) {
        $r = Invoke-SfCoordinatorJobRound -Context $Context -Job $Job
        $lines.Add($r.Line)
        if ($r.Released -le 0) { break }
        try { $comments = Read-SfCoordinatorComments -Repository $Context.Repository -Issue $Context.LockIssue }
        catch { $lines.Add('Not known: the coordinator could not read the lock issue after its release.'); break }
        if (-not (Test-SfLockClaimBetween -Comments $comments -Job $Job -After $r.SeenClaim -Before $r.Released -Sources $Context.Sources)) { break }
        if (((Get-SfCoordinatorClock) - $Context.Started).TotalSeconds -ge $Context.Limits.RunBudgetSeconds) {
            $lines.Add('A claim came before the release, and the run reached its time limit. The next run steps the job.')
            break
        }
        if ($round -ge 3) {
            # The round limit: the hourly run steps the job.
            $lines.Add('A claim came before the release, and the run reached its limit of 3 rounds. The next run steps the job.')
            break
        }
        $lines.Add('A claim came before the release. The coordinator claims the job again.')
      }
    }
    catch { $lines.Add("Not known: the coordinator stopped the job on an error. $(Get-SfCoordinatorErrorWords -ErrorRecord $_) The next run reads the job again.") }
    "Job ${Job}: " + ($lines -join ' ')
}
