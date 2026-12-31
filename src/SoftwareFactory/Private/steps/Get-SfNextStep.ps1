# The step table (design section 5; SF-STEP-TABLE-1).
#
# A pure function: no call leaves the process (CLAUDE.md hard rule 2). The
# coordinator reads the job's state from GitHub through the boundary, passes it
# here as one document, and does the actions that come back, in their order,
# through the boundary.
#
# HOW A STEP STAYS SAFE TO RUN AGAIN (hard rule 3). The labels hold the state
# and the round. Each step writes its labels FIRST, then starts its worker or
# opens its pull request, then writes the status comment. A run that stops
# after the label write leaves the job at the new state with no worker; the
# next run reads that and starts the worker. A run that stops after the worker
# start sees the worker running and waits. The one exception is the merge: the
# merge call goes BEFORE the label, so the label never says Merged for a pull
# request that is not merged. A run that stops after the merge sees the pull
# request merged and only moves the label. tests/unit/StepTable.Tests.ps1
# stops a whole job at every action and proves one end state and no worker
# started twice.
#
# A worker start is keyed by its kind, its round and the commit it starts from
# (startCommit), so "has this worker started" is a fact on GitHub, not a memory.
#
# UNKNOWN IS ITS OWN ANSWER (hard rule 13). A part of the state that could not
# be read, a value outside its fixed set, or a status comment that cannot be
# read gives "Not known": the job waits for the owner (factory:needs-owner) and
# nothing moves. A read that GitHub did not answer (failedReads) is Not known
# too, and nothing moves on it, but the job waits for the next run. Reads that
# fail for 2 hours give the status comment a read wait mark, never the owner
# label, and the job goes on by itself when they work again (design section
# 14.1; SF-READ-WAIT-1, SF-READ-WAIT-TIME-1; ReadWait.ps1). A pause that is
# on or Not known stops every worker start (section 14.2; SF-PAUSE-WORKERS-1).

function Get-SfVerdictOnCommit {
    <#
        The verdict of one reviewer kind on one commit: ship, fix, pass, none
        or not-known, with Why (a "Not known:" sentence) for not-known. A
        verdict on another commit does not count. Not known:
        - a verdict whose source the boundary did not mark trusted ($true and
          nothing else): routine comments carry the owner's GitHub user, so
          the account alone does not prove which reviewer wrote it (security
          pass on another branch, 2026-11-29);
        - two verdicts that do not agree, or a word outside the fixed set.
    #>
    [CmdletBinding()]
    param([AllowNull()][object[]]$Verdicts, [Parameter(Mandatory)][string]$Kind, [AllowNull()][string]$Commit)
    $allowed = if ($Kind -eq 'reviewer') { @('ship', 'fix') } else { @('pass', 'fix') }
    $who = if ($Kind -eq 'reviewer') { 'reviewer' } else { 'security reviewer' }
    $mine = @($Verdicts | Where-Object { $_ -and $_['kind'] -ceq $Kind -and $Commit -and $_['commit'] -ceq $Commit })
    if (-not $mine.Count) { return [pscustomobject]@{ Verdict = 'none'; Link = $null; Why = $null } }
    if (@($mine | Where-Object { $_['trusted'] -isnot [bool] -or $_['trusted'] -ne $true }).Count) {
        return [pscustomobject]@{ Verdict = 'not-known'; Link = $null; Why = "Not known: a $who verdict on the head commit comes from a source that the factory does not trust." }
    }
    $words = @($mine | ForEach-Object { [string]$_['verdict'] } | Sort-Object -Unique)
    if ($words.Count -ne 1 -or $allowed -cnotcontains $words[0]) {
        return [pscustomobject]@{ Verdict = 'not-known'; Link = $null; Why = "Not known: the $who verdicts on the head commit do not give one answer." }
    }
    [pscustomobject]@{ Verdict = $words[0]; Link = [string]$mine[-1]['link']; Why = $null }
}

function Get-SfCiResultOnCommit {
    <#
        The CI result runs on one commit as one answer. A commit can have two
        CI result runs (push and pull_request, measured in factory-sandbox),
        and every one of them counts:
        - any run failed: failed, with the link of the failed run;
        - any run not completed: running;
        - any conclusion that is not success or failure (cancelled, timed_out,
          skipped and the rest): not-known - never a pass or a fail;
        - every run succeeded: passed, with the pull_request run's link first.
        A run on another commit, or a run of another name, does not count.
    #>
    [CmdletBinding()]
    param([AllowNull()][object[]]$Runs, [AllowNull()][string]$Commit)
    $mine = @($Runs | Where-Object { $_ -and $_['name'] -ceq 'CI result' -and $Commit -and $_['commit'] -ceq $Commit })
    if (-not $mine.Count) { return [pscustomobject]@{ Result = 'none'; Link = $null; Conclusion = $null } }
    $failed = @($mine | Where-Object { $_['status'] -ceq 'completed' -and $_['conclusion'] -ceq 'failure' })
    if ($failed.Count) { return [pscustomobject]@{ Result = 'failed'; Link = [string]$failed[0]['link']; Conclusion = 'failure' } }
    $open = @($mine | Where-Object { $_['status'] -cne 'completed' })
    if ($open.Count) { return [pscustomobject]@{ Result = 'running'; Link = [string]$open[0]['link']; Conclusion = $null } }
    $odd = @($mine | Where-Object { $_['conclusion'] -cne 'success' })
    if ($odd.Count) { return [pscustomobject]@{ Result = 'not-known'; Link = [string]$odd[0]['link']; Conclusion = [string]$odd[0]['conclusion'] } }
    $first = @($mine | Sort-Object { if ($_['event'] -ceq 'pull_request') { 0 } else { 1 } })[0]
    [pscustomobject]@{ Result = 'passed'; Link = [string]$first['link']; Conclusion = 'success' }
}

function Get-SfFindingsOnCommit {
    <#
        The findings a builder starts with, from the state of one commit: the
        link of each fix verdict on it (the reviewer first, then the security
        reviewer), then the link of a failed CI result on it, then the link of
        a test record on it that says PASSES ON BASE, FAILS ON HEAD or NO TEST
        (-TestRecord, as Get-SfJobRecord gives it; SF-TEST-RECORD-WRITER-1). One rule for
        every path, so a run that stopped after the label write gives the
        builder the same findings as the run that did not stop (found by
        review: the resumed run took the CI link and dropped the review's).
    #>
    [CmdletBinding()]
    param([AllowNull()][object[]]$Verdicts, [AllowNull()][object[]]$Runs, [string[]]$Kinds, [AllowNull()][string]$Commit, [AllowNull()][object]$TestRecord = $null)
    $links = [System.Collections.Generic.List[string]]::new()
    foreach ($k in $Kinds) {
        $v = Get-SfVerdictOnCommit -Verdicts $Verdicts -Kind $k -Commit $Commit
        if ($v.Verdict -eq 'fix' -and $v.Link) { $links.Add($v.Link) }
    }
    $ci = Get-SfCiResultOnCommit -Runs $Runs -Commit $Commit
    if ($ci.Result -eq 'failed' -and $ci.Link) { $links.Add($ci.Link) }
    if ((Test-SfTestRecordSendsBack -TestRecord $TestRecord -Commit $Commit) -and $TestRecord['link'] -is [string] -and $TestRecord['link']) { $links.Add($TestRecord['link']) }
    , @($links)
}

function Test-SfTestRecordSendsBack {
    <#
        True when a test record (as Get-SfJobRecord gives it) is found, is on
        -Commit, and says PASSES ON BASE, FAILS ON HEAD or NO TEST: the job
        goes back to the builder with it (design section 5, The test record
        step; SF-TEST-RECORD-WRITER-1). A record on another commit is old
        evidence and never sends the job back. The words are the writer's
        and the guard's (Get-SfTestRecordVerdictText).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][object]$TestRecord, [AllowNull()][string]$Commit)
    if ($TestRecord -isnot [System.Collections.IDictionary] -or $TestRecord['found'] -ne $true -or -not $Commit) { return $false }
    if ($TestRecord['commit'] -cne $Commit) { return $false }
    $words = Get-SfTestRecordVerdictText
    ([string]$TestRecord['verdict']) -cin @($words.PassesOnBase, $words.FailsOnHead, $words.NoTest)
}

function Test-SfGuardDecisionShape {
    <#
        True when a guard answer has the fields the step table reads, in the
        shape of the schema guard-decision v3 (SF-GUARD-1; version 2 added
        the check testRecord, SF-FAIL-BEFORE-PASS-AFTER-1, and version 3 the
        check gaming, SF-GAMING-REVIEW-1): schemaVersion 3,
        headCommit (a commit id, or null when the guard could not read it),
        and reasons as objects, each with an outcome (refused or notKnown) and
        a text. The decision word is checked by the step table itself.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowNull()][object]$Decision)
    if ($Decision -isnot [System.Collections.IDictionary]) { return $false }
    $version = $Decision['schemaVersion']
    if (($version -isnot [int] -and $version -isnot [long]) -or $version -ne 3) { return $false }
    if (-not $Decision.Contains('headCommit')) { return $false }
    $head = $Decision['headCommit']
    if ($null -ne $head -and ($head -isnot [string] -or $head -cnotmatch '^[0-9a-f]{40}$')) { return $false }
    if (-not $Decision.Contains('reasons')) { return $false }
    foreach ($r in @($Decision['reasons'])) {
        # A reason that is not an object has no outcome, so this line also
        # refuses plain text (a separate type check could never decide alone:
        # mutation G08, SF-STEP-TABLE-1).
        if ($r['outcome'] -cnotin 'refused', 'notKnown') { return $false }
        if ($r['text'] -isnot [string] -or -not $r['text']) { return $false }
    }
    $true
}

function Get-SfGuardRefusalWords {
    <#
        The status comment's reason for a refusal of the guard
        (SF-COORDINATOR-GUARD-1; design section 5, How the coordinator asks
        the guard): "The guard refused the merge." and the text of each reason
        of the guard, in its order. A Not known reason stays as the guard
        wrote it. The reason field of job-status holds at most -Limit
        characters; when the texts do not fit, the words keep the whole
        reasons that fit, then say how many more the guard gave. A cut reason
        would say something the guard did not say. Before a cut, the Not
        known reasons go first, then the other reasons that need the owner
        (Test-SfGuardRefusalNeedsOwner; SF-SECURITY-PASS-STALL-1), then the
        rest, each group in the guard's order: those reasons make the job
        wait for the owner, so the owner must read them (review of
        SF-COORDINATOR-GUARD-1).
        -Reasons: the guard's reasons, each with outcome and text.
        -SecurityReviewerRuns: a security reviewer runs on the head commit.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowEmptyCollection()][object[]]$Reasons = @(), [int]$Limit = 1000, [switch]$SecurityReviewerRuns)
    $words = 'The guard refused the merge.'
    $given = @($Reasons | Where-Object { $null -ne $_ -and $_['text'] })
    $whole = (@($words) + @($given | ForEach-Object { [string]$_['text'] })) -join ' '
    if ($whole.Length -le $Limit) { return $whole }
    $notKnownFirst = @($given | Where-Object { $_['outcome'] -ceq 'notKnown' })
    $rest = @($given | Where-Object { $_['outcome'] -cne 'notKnown' })
    $ownerNext = @($rest | Where-Object { Test-SfGuardRefusalNeedsOwner -Reason $_ -SecurityReviewerRuns:$SecurityReviewerRuns })
    $clearsLast = @($rest | Where-Object { -not (Test-SfGuardRefusalNeedsOwner -Reason $_ -SecurityReviewerRuns:$SecurityReviewerRuns) })
    $all = @($notKnownFirst + $ownerNext + $clearsLast | ForEach-Object { [string]$_['text'] })
    for ($kept = $all.Count - 1; $kept -ge 0; $kept--) {
        $more = $all.Count - $kept
        $tail = if ($more -eq 1) { 'The guard gave 1 more reason.' } else { "The guard gave $more more reasons." }
        $text = (@($words) + @($all | Select-Object -First $kept) + @($tail)) -join ' '
        if ($text.Length -le $Limit) { return $text }
    }
    $words
}

function Build-SfNextStepResult {
    <#
        Builds the step table's answer: the step, its reason, its ordered
        actions, and the status document. It adds the write-status action when
        the status may be written and its text changed. If the status document
        cannot be written (the schema refuses it), the answer becomes Not known
        and every other action is dropped. The schema refuses a new document
        at Merged with no merge record, at Stopped with no item ID in the
        title, and with a work type label that is no work type key. When the
        context has shownStatus (the status comment as it is), that document
        then holds the wait: its item, state and merge record stay, and the
        owner gets the reason of the step (SF-READ-WAIT-TIME-1). The order of
        the writes stays the one of the step.

        THE PAUSE (design section 14.2; SF-PAUSE-WORKERS-1). Every step that
        starts a worker comes through here, so the rule is in one place: when
        the context's pause is not $false, the step becomes a wait with no
        label and no worker start, and the job keeps its state. A pause that
        is $true waits; any other value is Not known, and the job waits for
        the owner (hard rule 13).

        A READ WAIT (-Step read-wait; design section 14.1; SF-READ-WAIT-1)
        writes the status comment FIRST: the count of failed reads is the one
        write a run makes for the job, and it never makes the job wait for
        the owner (SF-READ-WAIT-TIME-1). With no labels to build the status
        from, -BaseStatus (the status document as it was) gives every field
        but the count, its two times, the reason and the owner flag. A read
        wait that cannot write the status writes nothing at all. A wait for the owner takes
        -BaseStatus in the same way (SF-OWNER-LABEL-RULE-1): with labels that
        do not fit there is no round to write, and the owner needs the reason.

        A STALE HEAD THAT STAYS (-Step stale-head; Get-SfStaleHeadStep) writes
        the status comment first too, and with -OwnerFlag (past its limit) the
        needs-owner label after it: a stop between the two keeps the count and
        the reason with the two commits (SF-GUARD-STALE-LOOP-1).

        -OwnerMerge is the merge command that the owner runs now (design
        section 4; SF-READY-TO-MERGE-1). One step gives it: the allow of the
        guard when the owner makes the merge call. Each other step writes
        null, so an old command never stays in the status comment.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Context,
        [Parameter(Mandatory)][string]$Step,
        [Parameter(Mandatory)][string]$Reason,
        [object[]]$Actions = @(),
        [string]$State,
        [int]$Round,
        [AllowNull()][object]$Merge = $null,
        [AllowNull()][System.Collections.IDictionary]$OwnerMerge = $null,
        [AllowNull()][System.Collections.IDictionary]$BaseStatus = $null,
        [switch]$OwnerFlag
    )
    # The ask for a test record run stops in the same way
    # (SF-TEST-RECORD-WRITER-1): it starts a workflow run on the target. So
    # does the ask for a merge run (SF-MERGE-WORKFLOW-1), and the question to
    # the decider, which spends Claude use (SF-DECIDER-FIRE-1).
    $starts = @($Actions | Where-Object { $_['do'] -ceq 'start-worker' }).Count
    $asks = @($Actions | Where-Object { $_['do'] -cin 'ask-test-run', 'ask-merge-run', 'ask-decider' }).Count
    if (($starts -or $asks) -and -not ($Context['paused'] -is [bool] -and $Context['paused'] -eq $false)) {
        $none = if ($starts) { 'The coordinator starts no worker.' }
        elseif (@($Actions | Where-Object { $_['do'] -ceq 'ask-merge-run' }).Count) { 'The coordinator asks the merge workflow for no merge call.' }
        elseif (@($Actions | Where-Object { $_['do'] -ceq 'ask-decider' }).Count) { 'The coordinator does not ask the decider.' }
        else { 'The coordinator asks for no test record run.' }
        if ($Context['paused'] -is [bool] -and $Context['paused']) {
            return (Build-SfNextStepResult -Context $Context -Step 'wait' -Reason "The factory is paused. $none")
        }
        return (Build-SfNextStepResult -Context $Context -Step 'wait-for-owner' `
                -Reason "Pause: Not known. The pause counts only from a label change by an owner, on the control issue that the settings file names. $none")
    }
    $readWait = ($Step -ceq 'read-wait')
    $staleHead = ($Step -ceq 'stale-head')
    $owner = ($Step -eq 'wait-for-owner' -or ($staleHead -and $OwnerFlag))
    $nothingWritten = { param($why) [pscustomobject]@{ Step = 'read-wait'; Wait = $true; NeedsOwner = $false; Reason = $why; Actions = @(); Status = $null } }
    $all = [System.Collections.Generic.List[object]]::new()
    $ownerLabelWrite = [ordered]@{ do = 'labels'; add = @('factory:needs-owner'); remove = @() }
    if ($owner -and -not $staleHead) { $all.Add($ownerLabelWrite) }
    foreach ($a in $Actions) { $all.Add($a) }

    $doc = $null
    if (-not $Context.canWriteStatus -and ($readWait -or $null -ne $BaseStatus)) {
        if ($null -eq $BaseStatus) { return (& $nothingWritten "$Reason The job ticket has no status comment that can hold the count, so the coordinator wrote nothing.") }
        # The newest version, with what "done" means as the comment had it
        # (SF-DONE-MEANS-1): every status write keeps the first answer. In a
        # run that GitHub gave no job ticket, the title is not read, which is
        # not "another item" (SF-DONE-MEANS-INTAKE-1).
        $doc = Copy-SfStatusWithReadWait -Status $BaseStatus -Context $Context
        $doc['needsOwner'] = [bool]$owner
        $doc['reason'] = $Reason
    }
    elseif ($Context.canWriteStatus) {
        if (-not $State) { $State = $Context.state }
        if (-not $Round) { $Round = $Context.round }
        $head = $Context.head
        $rv = Get-SfVerdictOnCommit -Verdicts $Context.verdicts -Kind 'reviewer' -Commit $head
        $sv = Get-SfVerdictOnCommit -Verdicts $Context.verdicts -Kind 'security-reviewer' -Commit $head
        $ci = Get-SfCiResultOnCommit -Runs $Context.ciRuns -Commit $head
        $doc = [ordered]@{
            schemaVersion = 6
            issue         = $Context.issue
            item          = $Context.item
            state         = $State
            round         = $Round
            workType      = $Context.workType
            ciRunners     = $Context.ciRunners
            review        = [ordered]@{ verdict = $rv.Verdict; commit = $(if ($rv.Verdict -in 'ship', 'fix') { $head } else { $null }); link = $(if ($rv.Link) { $rv.Link } else { $null }) }
            security      = [ordered]@{ needed = [bool]$Context.securityNeeded; verdict = $sv.Verdict; commit = $(if ($sv.Verdict -in 'pass', 'fix') { $head } else { $null }); link = $(if ($sv.Link) { $sv.Link } else { $null }) }
            ciResult      = [ordered]@{ result = $ci.Result; commit = $(if ($ci.Result -ne 'none') { $head } else { $null }); link = $(if ($ci.Link) { $ci.Link } else { $null }) }
            needsOwner    = [bool]$owner
            failedReadRuns = [int]$Context.failedReadRuns
            failedReadSince = $Context['failedReadSince']
            readWaitAt    = $Context['readWaitAt']
            staleHead     = $Context['staleHead']
            ownerMerge    = $OwnerMerge
            reason        = $Reason
            # What "done" means, as the status comment had it: the first
            # answer of the decider stays (design section 4; SF-DONE-MEANS-1).
            doneMeans     = $(if ($Context['doneMeans'] -is [System.Collections.IDictionary]) { $Context['doneMeans'] } else { Get-SfDoneMeansNone })
            merge         = $Merge
        }
        # The model family (SF-GAMING-REVIEW-1; design section 7, The model
        # family of a work type): at Review and at CI the status reason says
        # when the builder and the reviewer are of one family, or that it is
        # Not known. Only when the coordinator gave the families. The reason
        # field holds 1000 characters: the step's own reason comes first,
        # and the fact is left out when it does not fit. The returned Reason
        # does not change: the fact moves nothing.
        if ($Context.ContainsKey('modelFamilies') -and $State -in 'review', 'ci') {
            $fact = Get-SfModelFamilySentence -Families $Context['modelFamilies']
            if ($fact -and ($Reason.Length + 1 + $fact.Length) -le 1000) { $doc['reason'] = "$Reason $fact" }
        }
    }
    if ($null -ne $doc) {
        try { $body = ConvertTo-SfStatusComment -Status $doc }
        catch {
            if ($readWait) { return (& $nothingWritten "$Reason The coordinator could not write the status comment, so it wrote nothing.") }
            $flag = [ordered]@{ do = 'labels'; add = @('factory:needs-owner'); remove = @() }
            $body = $null
            if ($null -ne $Context['shownStatus']) {
                # A stale head under its limit becomes this wait. Its reason is
                # not the two commits, so the count goes (SF-GUARD-STALE-LOOP-1).
                $keptCtx = $Context
                if (-not $owner) {
                    if ($staleHead) { $keptCtx = $Context.Clone(); $keptCtx['staleHead'] = $null; $staleHead = $false }
                    $owner = $true
                    $Step = 'wait-for-owner'
                    $Reason = 'Not known: the coordinator could not make a new status document from what it read of the job.'
                }
                $doc = Copy-SfStatusWithReadWait -Status $Context['shownStatus'] -Context $keptCtx
                $doc['needsOwner'] = $true
                $doc['reason'] = $Reason
                try { $body = ConvertTo-SfStatusComment -Status $doc } catch { $body = $null }
            }
            if ($null -eq $body) {
                return [pscustomobject]@{
                    Step = 'wait-for-owner'; Wait = $true; NeedsOwner = $true
                    Reason = 'Not known: the coordinator could not write the status comment.'
                    Actions = @($flag)
                    Status = $null
                }
            }
            # A new list: every other action of the step is dropped.
            $all = [System.Collections.Generic.List[object]]::new()
            # A stale head past its limit adds the label after the status (below).
            if (-not $staleHead) { $all.Add($flag) }
        }
        # Compare up to the end marker only: Claude Code adds a footer to every
        # comment a routine posts (measured in the routine probes, 2026-11-29),
        # and a whole-body compare would write the status again on every run.
        $endMarker = (Get-SfJobStatusMarker).End
        $cut = { param($text) if ($null -eq $text) { return $null }; $t = ([string]$text) -replace "`r`n", "`n"; $i = $t.IndexOf($endMarker, [System.StringComparison]::Ordinal); if ($i -lt 0) { $t } else { $t.Substring(0, $i + $endMarker.Length) } }
        if ((& $cut $body) -cne (& $cut $Context.statusComment)) { $all.Add([ordered]@{ do = 'write-status'; status = $doc }) }
    }
    if ($owner -and $staleHead) { $all.Add($ownerLabelWrite) }
    [pscustomobject]@{
        Step       = $Step
        Wait       = ($Step -in 'wait', 'wait-for-owner', 'read-wait', 'stale-head')
        NeedsOwner = [bool]$owner
        Reason     = $Reason
        Actions    = @($all)
        Status     = $doc
    }
}

function Get-SfRouteStep {
    <#
        The step at Ready with no work type label (design section 7, How the
        coordinator routes a job; SF-ROUTE-1), from the routing document
        Get-SfJobRouting gave (result, workType, needsOwner, reason):
        - chosen: the route step writes the worker:<type> label, then the
          status comment, which shows the type. The job stays at Ready, and
          the next step starts the builder. No worker starts here.
        - waits: a wait with the reason; for the owner when needsOwner is
          $true.
        - not-known: the job waits for the owner with the reason.
        A document of any other shape is Not known (hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter()][AllowNull()][object]$Routing)
    $unreadable = { Build-SfNextStepResult -Context $Context -Step 'wait-for-owner' -Reason 'Not known: the coordinator did not choose a work type for the job.' }
    if ($Routing -isnot [System.Collections.IDictionary]) { return (& $unreadable) }
    $why = $Routing['reason']
    if ($why -isnot [string] -or -not $why) { return (& $unreadable) }
    switch -CaseSensitive ($Routing['result']) {
        'chosen' {
            # The form of a work type key, as the start record reads it
            # (ConvertFrom-SfWorkerStartRecord).
            $key = $Routing['workType']
            if ($key -isnot [string] -or $key -cnotmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') { return (& $unreadable) }
            $routed = $Context.Clone()
            $routed.workType = $key
            return (Build-SfNextStepResult -Context $routed -Step 'route' -Reason $why `
                    -Actions @([ordered]@{ do = 'labels'; add = @("worker:$key"); remove = @() }))
        }
        'waits' {
            if ($Routing['needsOwner'] -isnot [bool]) { return (& $unreadable) }
            $waitStep = if ($Routing['needsOwner']) { 'wait-for-owner' } else { 'wait' }
            return (Build-SfNextStepResult -Context $Context -Step $waitStep -Reason $why)
        }
        'not-known' { return (Build-SfNextStepResult -Context $Context -Step 'wait-for-owner' -Reason $why) }
    }
    & $unreadable
}

function Get-SfFactsStep {
    <#
        The step at To sort (design section 4, The intake step;
        SF-ROUTE-INPUTS-1), from the facts document Get-SfJobFactsWrite gave
        (add, needsOwner, reason):
        - needsOwner: the job waits for the owner with the reason. The labels
          to add go in the same label call as factory:needs-owner, after it
          in the list, so a stop never leaves facts with no wait.
        - labels to add and no owner: the step writes them, then the status.
        - nothing to add: the job waits at To sort. The answer is the reason
          (a string) for the caller's wait that writes no status, or, when
          -OwnerShown (the status comment still shows a wait for the owner),
          a wait that writes the status again without the wait.
        - ask (with nothing to add and no owner): the question to the decider,
          its start, or the wait for its answer (Get-SfDeciderAskStep;
          SF-DECIDER-FIRE-1).
        - doneMeans (answer, sentences; SF-DONE-MEANS-INTAKE-1): the answer
          goes into the status write of the step, through
          Set-SfStatusDoneMeans, so the first answer stays. With nothing to
          add and no owner, that write is the whole step (store-done-means).
        - ready ($true, with nothing to add, no owner and no ask): the job
          moves from To sort to Ready, then the status (design section 4, The
          intake answer; SF-INTAKE-READY-1). Only while the status comment
          holds a written answer for what "done" means, or with -Feature.
        A document of any other shape, a label outside the five job fact
        labels, or two labels of one kind is Not known (hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter()][AllowNull()][object]$Facts, [Parameter()][bool]$OwnerShown = $false, [Parameter()][bool]$Feature = $false)
    $unreadable = { Build-SfNextStepResult -Context $Context -Step 'wait-for-owner' -Reason 'Not known: the coordinator did not read the job facts.' }
    if ($Facts -isnot [System.Collections.IDictionary]) { return (& $unreadable) }
    $why = $Facts['reason']
    $owner = $Facts['needsOwner']
    $list = $Facts['add']
    if ($why -isnot [string] -or -not $why -or $owner -isnot [bool] -or ($null -ne $list -and $list -isnot [System.Collections.IList])) { return (& $unreadable) }
    $add = @($list | Where-Object { $null -ne $_ })
    $allowed = @('scope:one-job', 'scope:feature', 'complexity:simple', 'complexity:complex', 'risk:risky')
    if (@($add | Where-Object { $_ -isnot [string] -or $allowed -cnotcontains $_ }).Count) { return (& $unreadable) }
    $kinds = @($add | ForEach-Object { $_.Split(':')[0] })
    if (@($kinds | Sort-Object -Unique).Count -ne $kinds.Count) { return (& $unreadable) }

    if ($Facts.Contains('ask')) {
        $askStep = if (-not $owner -and -not $add.Count -and -not $Facts.Contains('ready') -and -not $Facts.Contains('doneMeans')) { Get-SfDeciderAskStep -Context $Context -Ask $Facts['ask'] -Reason $why } else { $null }
        if ($null -eq $askStep) { return (& $unreadable) }
        return $askStep
    }

    # The one step of the coordinator that moves a job to Ready. The label
    # call adds the new state, then removes the old one; a stop between the
    # two is repaired by the next run (Get-SfLabelRepair).
    if ($Facts.Contains('ready')) {
        if ($Facts['ready'] -isnot [bool] -or -not $Facts['ready'] -or $owner -or $add.Count -or $Facts.Contains('doneMeans')) { return (& $unreadable) }
        if (-not $Feature -and $Context.doneMeans['answer'] -cne 'written') { return (& $unreadable) }
        return (Build-SfNextStepResult -Context $Context -Step 'move-to-ready' -Reason $why -State 'ready' `
                -Actions @([ordered]@{ do = 'labels'; add = @('factory:ready'); remove = @('factory:to-sort') }))
    }

    # The status is written in the same step as the label call, so it is
    # built from the labels as they are after it, as the route step does
    # with the work type (review of SF-ROUTE-INPUTS-1): with risk:risky
    # added, the security pass is needed. The other labels the step can add
    # (scope:, complexity:) feed no field of the status.
    $after = $Context
    if ($add -ccontains 'risk:risky') {
        $after = $Context.Clone()
        $after.securityNeeded = $true
    }
    $stores = $false
    if ($Facts.Contains('doneMeans')) {
        $done = $Facts['doneMeans']
        if ($done -isnot [System.Collections.IDictionary] -or $done['answer'] -cnotin 'written', 'not sure') { return (& $unreadable) }
        $set = Set-SfStatusDoneMeans -Status ([ordered]@{ item = $Context.item; doneMeans = $Context.doneMeans }) -Item $Context.item -Answer $done['answer'] -Sentences $done['sentences']
        # An answer that is not written always comes with the wait.
        if ($set.NeedsOwner -and -not $owner) { return (& $unreadable) }
        $stores = $set.Changed
        $after = $after.Clone()
        $after.doneMeans = $set.Status['doneMeans']
    }
    if ($owner) {
        $waits = Build-SfNextStepResult -Context $after -Step 'wait-for-owner' -Reason $why
        if ($add.Count -and $waits.Reason -ceq $why) {
            $flag = @($waits.Actions | Where-Object { $_['do'] -ceq 'labels' -and @($_['add']) -ccontains 'factory:needs-owner' })
            if ($flag.Count) { $flag[0]['add'] = [string[]](@($flag[0]['add']) + $add) }
        }
        return $waits
    }
    if ($add.Count) {
        return (Build-SfNextStepResult -Context $after -Step 'write-facts' -Reason $why -Actions @([ordered]@{ do = 'labels'; add = [string[]]$add; remove = @() }))
    }
    if ($stores) { return (Build-SfNextStepResult -Context $after -Step 'store-done-means' -Reason $why) }
    if ($OwnerShown) { return (Build-SfNextStepResult -Context $Context -Step 'wait' -Reason $why) }
    $why
}

function Get-SfNextStep {
    <#
    .SYNOPSIS
        The step table: the one next step for a job, or a wait with its reason.
    .DESCRIPTION
        -Job is the job's state read from GitHub, a hashtable with every key
        below (a value may be empty, never missing):
          issue          the job ticket number
          item           the backlog item ID
          labels         every label on the job ticket
          statusComment  the body of the factory's status comment, or $null
          branch         @{ head = <commit id, or $null when not pushed> }
          pullRequest    $null, or @{ number; state = open|merged|closed;
                         head; mainMergedIn = $true|$false|$null; link }
          ciRuns         every CI result run on the branch:
                         @{ name; event; commit; status; conclusion; link }
          verdicts       every review verdict: @{ kind = reviewer|
                         security-reviewer; verdict = ship|fix|pass; commit;
                         link }
          workers        every worker started for the job: @{ kind =
                         builder|reviewer|security-reviewer; round;
                         startCommit; state = running|finished|failed|
                         not-known }. A worker past its time limit is failed
                         with pastLimit = $true and limitMinutes; a worker
                         whose time is Not known is not-known with why
                         (Add-SfWorkerTimeLimit)
          builderRoom    $true, $false, or $null when not known; then the key
                         builderRoomWhy can hold the reason for the owner
          ciRunners      fixed, on-demand, or $null
          lock           held, not-held or not-known (the lock between two
                         coordinator runs, SF-ROUTINE-PROBES-1)
          guardDecision  $null, or the guard's answer for one commit, in the
                         schema guard-decision v3 (SF-GUARD-1): decision =
                         allow|refuse; headCommit; reasons = objects with
                         check, outcome = refused|notKnown, and text
          readErrors     plain names of the parts the coordinator cannot read:
                         a document it cannot read (two status comments, an
                         edited record, two open pull requests), or a part
                         it was not given (SF-STEP-INPUT-1). The job waits
                         for the owner.
          mergeCall      who makes the merge call, from the settings file
                         (Get-SfCoordinatorMergeCall; SF-COORDINATOR-GUARD-1):
                         owner-command (the owner, with the merge command:
                         the reason names it), not-allowed (the Azure
                         Functions app), refused (the settings name the
                         coordinator, which does not make the call: the job
                         waits for the owner), allowed (the part that runs
                         this step makes the call: the coordinator never
                         gives it), merge-workflow (the GitHub Actions
                         coordinator asks the merge workflow for the merge
                         call: SF-MERGE-WORKFLOW-1), or not-known
          paused         the pause on the control issue by the owner-only
                         rule (Get-SfControlLabelState): $true, $false, or
                         $null when not known. A step that would start a
                         worker waits unless it is $false (SF-PAUSE-WORKERS-1).
          failedReads    plain names of the reads that GitHub did not answer
                         in this run. The job waits for the next run, never
                         for the owner (SF-READ-WAIT-1, SF-READ-WAIT-TIME-1).
          labelRules     who changed the owner wait, the round and the work
                         type (Get-SfJobLabelRules; SF-OWNER-LABEL-RULE-1):
                         @{ ownerWait; round; workType }. Read at To sort,
                         Ready, Building, Review and CI; missing there, it is
                         Not known.
        One key is read only with failedReads, with staleHeadStays, and at
        Review with no pull request: now, the time of this run
        (DateTimeOffset). Without it the read wait writes nothing, and a
        stale head is Not known.
        One more optional key, read only beside a guardDecision for another
        commit than the branch head: staleHeadStays, $true when the
        coordinator read the branch again and it did not move
        (SF-GUARD-STALE-LOOP-1). The step stale-head then counts the run.
        With any other value the answer is ask-guard, as for no decision.
        staleHeadNoBranch comes with it: $true when that read showed no
        branch, so the reason gives the owner other steps.
        One more optional key: noItemNote, only when the title was read and
        has no item ID: posted, missing or late (Get-SfNoItemNote;
        SF-STATUS-NO-ITEM-1). The job then waits for the owner, before every
        other row, except at Merged and Stopped.
        One key may be added: stopReason, a plain sentence from the
        coordinator when it stopped the run (a failed step, the step limit).
        The answer is then wait-for-owner with that reason. Another key may
        be added: repository (<owner>/<name>), for the merge command that
        the reason names with mergeCall owner-command; without it, that
        answer is Not known (SF-COORDINATOR-GUARD-1).
        One more optional key: modelFamilies, @{ builder; reviewer }, each
        Claude, GitHub Copilot or $null (Get-SfJobModelFamily;
        SF-GAMING-REVIEW-1). At Review and at CI the status reason then says
        when the two are of one family, or that it is Not known.
        One more key is read only at Review with a SHIP, and at CI, for a job
        with no pull request: opensPullRequest, $true when the coordinator of
        this run opens it, and $false on the GitHub Actions host (design
        section 14.5, Who opens the job's pull request;
        SF-ACTIONS-HOST-PR-1). With $false the job waits for the owner, and
        the reason says what to do. Missing there, it is Not known: no pull
        request opens, and the job waits for the owner.
        At Review with $false the job first waits for the session of the last
        reviewer, which opens the pull request after its record
        (Get-SfPullRequestOpenerState; SF-CI-AFTER-REVIEW-1). That reads the
        key now, the time (at) of each needed verdict, and one optional key:
        pullRequestNotes, the kind and the time (at) of each reviewer's
        session that wrote on the job ticket that it could not open one for
        the head commit.
        One more optional key: testRecord, the test record of the job as
        Get-SfJobRecord gives it, or $null when the coordinator could not
        read it (SF-TEST-RECORD-WRITER-1). The test record step reads it at
        CI; missing there, it is Not known. A builder start adds its link
        when it says PASSES ON BASE, FAILS ON HEAD or NO TEST on the head.
        One more key is read only at Ready with no work type label: routing,
        the answer of Get-SfJobRouting (result = chosen|waits|not-known;
        workType; needsOwner; reason; SF-ROUTE-1). Missing there, it is Not
        known. A route step writes the worker:<type> label and the status.
        One more key is read only at Ready with a work type label:
        workTypeAnswer, the answer of Get-SfWorkTypeLabelAnswer (result = can|
        waits|cannot|not-known; reason; SF-ROUTE-PIN-1). waits is a plain
        wait; cannot and not-known wait for the owner. Missing there, it is
        Not known.
        One more key is read only at To sort: facts, the answer of
        Get-SfJobFactsWrite (add; needsOwner; reason; SF-ROUTE-INPUTS-1).
        Missing there, it is Not known. A write-facts step writes the job
        fact labels and the status; the job stays at To sort. A
        store-done-means step writes only the status, with what "done"
        means (the key doneMeans; SF-DONE-MEANS-INTAKE-1). A
        move-to-ready step (the key ready) moves the job to Ready
        (SF-INTAKE-READY-1).
        One more key is read only at Building (when the reviewers would
        start) and at Review: branchRisk, the answer of Get-SfBranchRisk
        (result = risky|normal|not-known; reason; tooLarge;
        SF-ROUTE-RISK-LABEL-1). Missing there, it is Not known for a job with
        no risk: label. A write-risk step writes risk:risky and the status;
        the job keeps its state. With tooLarge no reviewer starts, also for a
        job with a risk: label (SF-REVIEW-READS-ALL-1).
        One more key is read only at a builder start of a job with a risk:
        label: builderPlace, the runsOn of the job's work type (or $null).
        A place outside Get-SfRiskyJobPlace, or one missing, makes the job
        wait for the owner, and no builder starts (SF-ROUTE-RISK-LABEL-1).
        One more key is read at each worker start: workerScripts, kind ->
        the answer of Get-SfWorkerScriptAnswer (result = present|missing|
        not-known; reason; SF-WORKTYPE-SCRIPTS-GATE-1). With no answer for a
        kind it starts, the answer is the step ask-scripts, whose one action
        (kinds) asks the coordinator to read the scripts and run this step
        again. Missing or Not known makes the job wait for the owner, and no
        worker starts.
        Returns Step, Wait, NeedsOwner, Reason (plain words for the owner),
        Actions (in the order the coordinator does them) and Status (the
        job-status document, or $null when it may not be written).

        The actions: labels (add, remove); start-worker (kind, round,
        startCommit, findings: a list of links, empty for a reviewer); open-pull-request; ask-guard (commit: the
        coordinator runs the guard for that commit and runs this step again
        with its decision); ask-test-run (commit: the coordinator finds or
        asks for the test record run on that commit; SF-TEST-RECORD-WRITER-1);
        ask-merge-run (commit, pullRequest: the coordinator finds or asks for
        the run of the merge workflow; SF-MERGE-WORKFLOW-1);
        ask-decider (question, branch: the coordinator writes the question
        record when question is $null, and starts the decider workflow;
        SF-DECIDER-FIRE-1);
        say-no-item (the one comment for a job ticket that names no backlog
        item; SF-STATUS-NO-ITEM-1);
        merge (commit: the merge call carries it); write-status (status);
        ask-scripts (kinds: the coordinator reads the scripts of the work
        type of each kind and runs this step again; SF-WORKTYPE-SCRIPTS-GATE-1).

        The steps read-wait (a failed read) and end-read-wait (all reads
        work again) make one status write. If it fails, the coordinator
        writes nothing more for the job. The step stale-head writes the status
        comment first, and then, past the limit, the needs-owner label. If the
        label write fails, the coordinator writes nothing more for the job.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Job)

    $ownerLabel = 'factory:needs-owner'
    $noStatus = @{ canWriteStatus = $false }
    $required = @('issue', 'item', 'labels', 'statusComment', 'branch', 'pullRequest', 'ciRuns', 'verdicts', 'workers',
        'builderRoom', 'ciRunners', 'lock', 'guardDecision', 'readErrors', 'mergeCall', 'paused', 'failedReads')
    if (@($required | Where-Object { -not $Job.Contains($_) }).Count) {
        return (Build-SfNextStepResult -Context $noStatus -Step 'wait-for-owner' -Reason 'Not known: the coordinator did not read every part of the job.')
    }

    # The lock first: a run that does not hold it does nothing at all, not
    # even the needs-owner label. The hourly run tries again.
    if ($Job['lock'] -cne 'held') {
        $lockReason = if ($Job['lock'] -ceq 'not-held') { 'Another coordinator run holds the lock for this job.' } else { 'Not known: the coordinator could not read the lock for this job.' }
        return [pscustomobject]@{ Step = 'wait'; Wait = $true; NeedsOwner = $false; Reason = $lockReason; Actions = @(); Status = $null }
    }

    $labels = @($Job['labels'] | ForEach-Object { [string]$_ })
    $hasOwnerLabel = ($labels -ccontains $ownerLabel)

    # The labels: one rule, held to tests/fixtures/job-labels.json with the
    # app's own reader (Get-SfJobLabelState; SF-APP-1 review).
    $labelState = Get-SfJobLabelState -Labels $labels
    $workerLabels = @($labels | Where-Object { $_ -clike 'worker:*' })
    $state = $labelState.State
    $round = $labelState.Round
    $roundMissing = $labelState.RoundMissing
    $problem = $labelState.Problem

    $read = ConvertFrom-SfStatusComment -Body $Job['statusComment']
    $branchHead = if ($Job['branch'] -is [System.Collections.IDictionary]) { $Job['branch']['head'] } else { $null }
    # The count of runs in a row with a failed read (design section 14.1):
    # from the status comment, 0 with none, $null when the comment cannot be
    # read. A run whose reads all work writes 0 with its step.
    $failedReads = @($Job['failedReads'] | Where-Object { $_ })
    $oldCount = if ($read.Result -eq 'ok') { Get-SfStatusFailedReadRuns -Status $read.Status } elseif ($read.Result -eq 'none') { 0 } else { $null }
    # The reader's own marks of a job ticket, or of its title alone, that
    # GitHub did not give (ConvertTo-SfCoordinatorJob). An empty item alone is
    # a title that was read and has no item ID.
    $titleNotRead = ($failedReads -ccontains 'the job ticket' -or $failedReads -ccontains 'the title of the job ticket')
    $ctx = @{
        # With a title that was not read, no new status document can name the
        # item: only the one that is there can hold the count
        # (SF-READ-WAIT-TIME-1).
        canWriteStatus = (-not $problem -and -not $titleNotRead -and $read.Result -in 'none', 'ok')
        issue          = $Job['issue']
        item           = $Job['item']
        titleNotRead   = $titleNotRead
        state          = $state
        round          = $round
        workType       = $(if ($workerLabels.Count -eq 1) { $workerLabels[0].Substring('worker:'.Length) } else { $null })
        ciRunners      = $Job['ciRunners']
        securityNeeded = Test-SfRiskLabel -Labels $labels
        head           = $branchHead
        verdicts       = @($Job['verdicts'])
        ciRuns         = @($Job['ciRuns'])
        statusComment  = $Job['statusComment']
        paused         = $Job['paused']
        failedReadRuns = $(if ($failedReads.Count -and $null -ne $oldCount) { $oldCount } else { 0 })
        # The count's time and the read wait mark (SF-READ-WAIT-TIME-1): each
        # status write keeps them while a read fails, and takes them away in a
        # run whose reads all work.
        failedReadSince = $(if ($failedReads.Count -and $oldCount) { Get-SfStatusTimeText -Status $read.Status -Field failedReadSince } else { $null })
        readWaitAt     = $(if ($failedReads.Count -and $oldCount) { Get-SfStatusTimeText -Status $read.Status -Field readWaitAt } else { $null })
        # The stale head that the status comment holds stays in a run with a
        # failed read: such a run proves nothing about the two heads. Every
        # other status write takes it away (SF-GUARD-STALE-LOOP-1).
        staleHead      = $(if ($failedReads.Count -and $read.Result -eq 'ok') { Get-SfStatusStaleHead -Status $read.Status } else { $null })
        # The count that the status comment shows now, for a step that writes
        # the status only to start the count again (SF-DECIDER-FIRE-1).
        oldFailedReadRuns = $oldCount
        # What "done" means, from the status comment as it is now. A comment
        # that cannot be read is never written over (canWriteStatus above),
        # so the sentences are never lost to a failed read. An answer that
        # was stored for another item is none (SF-DONE-MEANS-INTAKE-1).
        doneMeans      = $(if ($read.Result -eq 'ok') { Get-SfStatusDoneMeansField -Status $read.Status -Item $Job['item'] } else { Get-SfDoneMeansNone })
    }
    # The model families of the builder and the reviewer, when the
    # coordinator read the registry (SF-GAMING-REVIEW-1). An optional key:
    # with none, the status says nothing about the family.
    if ($Job.Contains('modelFamilies')) { $ctx['modelFamilies'] = $Job['modelFamilies'] }
    # A job ticket that names no backlog item (design section 4, A title with
    # no item ID; SF-STATUS-NO-ITEM-1). The title was read, so this comes
    # before a failed read of another part: with no item ID no status document
    # can hold the count of failed reads, and the owner would never hear.
    $noItem = $Job.Contains('noItemNote') -and $state -notin 'merged', 'stopped'

    # The status comment as it is now. With labels that do not fit, a wait for
    # the owner keeps its state and its round and writes the new reason: else
    # the comment keeps an old one, such as a read wait that ended
    # (SF-READ-WAIT-TIME-1).
    # With no item ID in the title, no step writes the status comment. The run
    # only takes an old count of failed reads away (Get-SfReadCountReset).
    $base = if ($read.Result -eq 'ok' -and -not $noItem) { $read.Status } else { $null }
    # The same document for a step whose new one the schema refuses. Not for a
    # merge that the status comment does not show, beside a title with no item
    # ID: the merge record needs that ID, so the reason of the title stays the
    # one the owner gets (design section 4, Merged and Stopped).
    $mergeNotShown = ($state -ceq 'merged' -and $Job.Contains('noItemNote') -and $null -ne $base -and $base['state'] -cne 'merged')
    $ctx['shownStatus'] = $(if ($mergeNotShown) { $null } else { $base })
    $notKnown = { param($why) Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason $why -BaseStatus $base }

    # The coordinator stopped the run (a step failed, or the step limit came
    # first; SF-COORDINATOR-1): the job waits for the owner with that reason.
    # The status is written even when the needs-owner label is already set,
    # so the reason the owner reads is the cause of this stop.
    if ($Job.Contains('stopReason') -and $Job['stopReason']) {
        return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason ([string]$Job['stopReason']) -BaseStatus $base)
    }

    # The job already waits for the owner: nothing moves.
    # - If the status comment shows the wait (needsOwner true), nothing is
    #   written here (the run takes an old count of failed reads away,
    #   Get-SfReadCountReset): it keeps the reason the owner was asked for,
    #   even when that cause is gone on a later run (a guard Not known, a read error).
    # - If it does not show the wait (a run stopped after the label and before
    #   the status write, found by review), the status is written: with the
    #   reason of the owner wait the step table works out without the label,
    #   else "The job waits for the owner." (the owner set the label by hand).
    #   When that reason needs the guard's answer, the step asks the guard,
    #   and the coordinator runs this step again with it
    #   (SF-OWNER-WAIT-REASON-1). Only the status is ever written here, so no
    #   answer of the guard merges, starts or clears anything.
    # - A title with no item ID comes before both: the status cannot be
    #   written then, so it could show a reason that the owner has solved
    #   (SF-STATUS-NO-ITEM-1, review round 1).
    # needsOwner true in the status ends the search for the reason. So a
    # status that a later run can correct says false. What each answer
    # without the label (the inner answer) writes:
    #   wait-for-owner        its reason, needsOwner true.
    #   ask-guard             nothing: the coordinator asks the guard. After a
    #                         refusal only for this label or for its removal
    #                         (Test-SfGuardRefusalIsOwnerFlag): the general
    #                         sentence, needsOwner true.
    #   ask-scripts           nothing: the coordinator reads the scripts. After
    #                         the guard's answer: the general sentence,
    #                         needsOwner true (SF-OWNER-WAIT-ALLOW-1).
    #   stale-head            under its limit: the general sentence and the
    #                         count, needsOwner false (SF-GUARD-STALE-LOOP-1).
    #                         Past it: as wait-for-owner.
    #   wait                  the general sentence. needsOwner false at Ready,
    #                         Building, Review and CI. True at To sort and
    #                         Stopped. True after the guard's answer, when it
    #                         allows, or refuses only for the pause, a release
    #                         stop or a later version: those can last for
    #                         days, and no run may ask the guard all that time.
    #   a start, a move, another ask, record-merge, merge
    #                         the general sentence, needsOwner true: with this
    #                         label nothing does that step, so the answer stays.
    # At Merged a wait by hand writes no new status. A stop, and a part that
    # nobody can read, write their reason on the status comment as it is.
    # A failed read is not in this list: with a part of the job not read, no
    # answer is sure. The block of the failed reads (below) writes the count
    # and the read wait mark, with needsOwner false. So a failed read never
    # ends the search, and the first good run goes on with it
    # (SF-READ-WAIT-TIME-1).
    $readErrors = @($Job['readErrors'] | Where-Object { $_ })
    # A job at one of these states goes on to nothing, so no reason says that
    # it waits or goes on.
    $still = @{ 'merged' = 'The job is merged.'; 'stopped' = 'The job is stopped.' }
    if ($hasOwnerLabel) {
        if ($noItem) { return (Get-SfNoItemStep -Note $Job['noItemNote'] -Labeled $true) }
        if ($read.Result -eq 'ok' -and $read.Status['needsOwner'] -eq $true) {
            return [pscustomobject]@{ Step = 'wait'; Wait = $true; NeedsOwner = $true; Reason = [string]$read.Status['reason']; Actions = @(); Status = $null }
        }
    }
    if ($hasOwnerLabel -and ($readErrors.Count -or -not $failedReads.Count)) {
        $without = [ordered]@{}
        foreach ($k in $Job.Keys) { $without[$k] = $Job[$k] }
        $without['labels'] = @($labels | Where-Object { $_ -cne $ownerLabel })
        # The reads work after a read wait: without this, the answer is the
        # end of that wait and not the reason of this one. Each status write
        # below takes the mark away.
        if ($read.Result -eq 'ok' -and (Test-SfReadWaitShown -Status $read.Status)) {
            $without['statusComment'] = ConvertTo-SfStatusComment -Status (Copy-SfStatusWithReadWait -Status $read.Status -Context $ctx)
        }
        # The guard refuses a job with this label, and one whose label another
        # account removed. That refusal is not why the job waits, so it is
        # left out here. With no other refusal, the guard
        # gives no reason for the wait.
        $guardSaid = $Job['guardDecision']
        $onlyFlagRefused = $false
        if ($null -ne $guardSaid -and (Test-SfGuardDecisionShape -Decision $guardSaid) -and $guardSaid['decision'] -ceq 'refuse' -and $guardSaid['headCommit'] -ceq $branchHead) {
            $others = @($guardSaid['reasons'] | Where-Object { -not (Test-SfGuardRefusalIsOwnerFlag -Reason $_) })
            if ($others.Count -lt @($guardSaid['reasons']).Count) {
                $onlyFlagRefused = ($others.Count -eq 0)
                $rest = [ordered]@{}
                foreach ($k in $guardSaid.Keys) { $rest[$k] = $guardSaid[$k] }
                $rest['reasons'] = $others
                $without['guardDecision'] = if ($onlyFlagRefused) { $null } else { $rest }
            }
        }
        # Without the label, the wait is not one that another account removed
        # (SF-OWNER-LABEL-RULE-1): the reason is the one behind the wait.
        if ($Job['labelRules'] -is [System.Collections.IDictionary]) {
            $innerRules = [ordered]@{}
            foreach ($k in $Job['labelRules'].Keys) { $innerRules[$k] = $Job['labelRules'][$k] }
            $innerRules['ownerWait'] = $false
            $without['labelRules'] = $innerRules
        }
        $inner = Get-SfNextStep -Job $without
        # The reason needs the guard's answer (SF-OWNER-WAIT-REASON-1): the
        # step gives the question only, with no status write.
        if ($inner.Step -ceq 'ask-guard' -and -not $onlyFlagRefused) {
            return [pscustomobject]@{
                Step = 'ask-guard'; Wait = $false; NeedsOwner = $false; Reason = $inner.Reason
                Actions = @($inner.Actions | Where-Object { $_.do -eq 'ask-guard' }); Status = $null
            }
        }
        # The reason may be a scripts check that has no answer yet
        # (SF-WORKTYPE-SCRIPTS-GATE-1): the ask writes nothing, and the
        # coordinator runs this step again with the answer, so the owner
        # reads why the job waits. After the guard's answer the step does not
        # ask: the scripts step drops that answer, so the two questions would
        # follow each other to the step limit (SF-GUARD-SCRIPTS-LOOP-1).
        if ($inner.Step -ceq 'ask-scripts' -and $null -eq $guardSaid) { return $inner }
        if ($inner.NeedsOwner) {
            return [pscustomobject]@{
                Step = 'wait'; Wait = $true; NeedsOwner = $true; Reason = $inner.Reason
                Actions = @($inner.Actions | Where-Object { $_.do -eq 'write-status' }); Status = $inner.Status
            }
        }
        # At Merged, and at Merged and Stopped with labels that do not fit,
        # the step table has no status of its own to write. The end of a read
        # wait or of a count still goes in the status comment as it was, with
        # the sentence of the state (SF-READ-WAIT-TIME-1).
        if (-not $ctx.canWriteStatus -or $state -ceq 'merged') {
            $ended = $null
            if ($null -ne $base -and $still.ContainsKey([string]$state) -and ((Test-SfReadWaitShown -Status $base) -or $oldCount -gt 0 -or $null -ne $base['staleHead'])) {
                $ended = Copy-SfStatusWithReadWait -Status $base -Context $ctx
                $ended['reason'] = $still[$state]
            }
            return [pscustomobject]@{
                Step = 'wait'; Wait = $true; NeedsOwner = $true; Reason = 'The job waits for the owner.'
                Actions = @(if ($ended) { [ordered]@{ do = 'write-status'; status = $ended } }); Status = $ended
            }
        }
        # A stale head under its limit (SF-GUARD-STALE-LOOP-1): the label was
        # there before the limit, so the two commits are not its reason. The
        # run counts, so a later run finds the reason with the two commits.
        if ($inner.Step -ceq 'stale-head') {
            $countCtx = $ctx.Clone()
            $countCtx['staleHead'] = $inner.Status['staleHead']
            $counts = Build-SfNextStepResult -Context $countCtx -Step 'stale-head' -Reason 'The job waits for the owner.'
            $counts.NeedsOwner = $true
            return $counts
        }
        $guardLeft = $without['guardDecision']
        $longChecks = @('factoryPaused', 'releaseStop', 'version')
        $canChange = ($inner.Step -ceq 'wait' -and $state -cin 'ready', 'building', 'review', 'ci' -and
            ($null -eq $guardLeft -or @($guardLeft['reasons'] | Where-Object { $_['check'] -cnotin $longChecks }).Count))
        $byHand = Build-SfNextStepResult -Context $ctx -Step $(if ($canChange) { 'wait' } else { 'wait-for-owner' }) -Reason 'The job waits for the owner.'
        return [pscustomobject]@{
            Step = 'wait'; Wait = $true; NeedsOwner = $true; Reason = $byHand.Reason
            Actions = @($byHand.Actions | Where-Object { $_.do -eq 'write-status' }); Status = $byHand.Status
        }
    }

    if ($noItem) { return (Get-SfNoItemStep -Note $Job['noItemNote'] -Labeled $false) }

    # A part the coordinator cannot read (a document it cannot read, such as
    # two status comments, or a part it was not given, SF-STEP-INPUT-1) makes the job
    # wait for the owner at once, before a failed read: the count of failed
    # reads cannot live in a status comment that is not known, so a read wait
    # would count nothing in every run (design section 14.1; review finding 1).
    if ($readErrors.Count) { return (& $notKnown ('Not known: the coordinator could not read {0}.' -f ($readErrors -join ' and '))) }

    # A failed read (design section 14.1; SF-READ-WAIT-1): the job waits for
    # the next run, and never for the owner. It comes before every step: with
    # a part of the job not read, no step is sure. Past the limit, which is a
    # time, the status comment has the read wait mark (SF-READ-WAIT-TIME-1).
    # Never a pass (hard rule 13): no label moves and no worker starts on it.
    if ($failedReads.Count) {
        $names = $failedReads -join ' and '
        $nothingWritten = { param($why) [pscustomobject]@{ Step = 'read-wait'; Wait = $true; NeedsOwner = $false; Reason = "Not known: the coordinator could not read $names. $why"; Actions = @(); Status = $null } }
        if ($null -eq $oldCount) { return (& $nothingWritten 'It could not read the count of failed reads in the status comment, so it wrote nothing.') }
        # The labels were not read, and the status comment shows a wait for
        # the owner: the label can be on the job ticket, so the reason of that
        # wait stays.
        if ($failedReads -ccontains 'the job ticket' -and $read.Result -eq 'ok' -and $read.Status['needsOwner'] -eq $true) {
            return [pscustomobject]@{ Step = 'wait'; Wait = $true; NeedsOwner = $true; Reason = [string]$read.Status['reason']; Actions = @(); Status = $null }
        }
        if ($Job['now'] -isnot [DateTimeOffset]) { return (& $nothingWritten 'It gave no time for the failed read, so it wrote nothing.') }
        $limit = Get-SfReadWaitLimit
        $counted = Get-SfRunCount -Count $oldCount -Since $ctx.failedReadSince -Now $Job['now'] -Runs $limit.Runs -Minutes $limit.Minutes
        # The mark stays while a read fails, also when the clock went back or
        # the first time is Not known: only good reads end the wait.
        if (Test-SfReadWaitShown -Status $read.Status) {
            $counted.OverLimit = $true
            if ($ctx.failedReadSince) { $counted.Since = $ctx.failedReadSince; $counted.TimeKnown = $true }
        }
        # With no labels read, the status comment can still show the merge.
        $shownState = if ($state) { [string]$state } elseif ($read.Result -eq 'ok') { [string]$read.Status['state'] } else { '' }
        $over = $still[$shownState]
        $countCtx = $ctx.Clone()
        $countCtx.failedReadRuns = $counted.Count
        $countCtx.failedReadSince = $counted.Since
        $countCtx.readWaitAt = $(if (-not $counted.OverLimit) { $null } elseif ($ctx.readWaitAt) { $ctx.readWaitAt } else { ConvertTo-SfStatusTimeText $Job['now'] })
        # What the job does when the reads work. It waits for the owner with
        # the label on, and also after another account removed the label: the
        # label rules then set it again. It goes on by itself only when this
        # run read the labels and who changed them, and they stop nothing.
        # Else the reason does not say it (CLAUDE.md hard rule 13).
        $rules = $Job['labelRules']
        $isRules = ($rules -is [System.Collections.IDictionary])
        $ownerNext = ($hasOwnerLabel -or ($isRules -and $rules['ownerWait'] -is [bool] -and $rules['ownerWait']))
        # Labels that were not read are a label problem. At Merged and Stopped
        # the words are the sentence of the state ($over).
        $goesOn = (-not $problem -and $isRules -and $rules['known'] -ne $false -and -not (Get-SfLabelRuleStop -Rules $rules))
        $words = Get-SfReadWaitWords -Names $failedReads -Counted $counted -Limit $limit -Over $over -OwnerLabel:$ownerNext -NextNotKnown:(-not $goesOn)
        $waiting = Build-SfNextStepResult -Context $countCtx -Step 'read-wait' -Reason $words -BaseStatus $base
        # The label on the job ticket says that the job waits for the owner.
        # The status write does not: its needsOwner is false.
        $waiting.NeedsOwner = [bool]$hasOwnerLabel
        return $waiting
    }

    if ($problem -and -not $state) { return (& $notKnown $problem) }

    # The labels that gate a step count only by who changed them (design
    # section 4; SF-OWNER-LABEL-RULE-1): before every step of a job the step
    # table moves. The label goes on first, then the status (hard rule 3).
    if ($state -cin (Get-SfLabelRuleStates)) {
        $shownReason = if ($read.Result -eq 'ok' -and $read.Status['needsOwner'] -eq $true) { [string]$read.Status['reason'] } else { $null }
        # Another account removed the label before a status comment showed the
        # wait: the reason is found as for a job with the label (above), so
        # the guard or the scripts are asked first (SF-OWNER-WAIT-REASON-1).
        # A status comment that shows the wait gives its own reason there.
        # The count of a stale head stays with that wait, so the next stale
        # head does not start again at 1 (SF-GUARD-STALE-LOOP-1).
        $labelCtx = $ctx
        if ($Job['labelRules'] -is [System.Collections.IDictionary] -and $Job['labelRules']['ownerWait'] -is [bool] -and $Job['labelRules']['ownerWait']) {
            $flagged = [ordered]@{}
            foreach ($k in $Job.Keys) { $flagged[$k] = $Job[$k] }
            $flagged['labels'] = $labels + $ownerLabel
            $found = Get-SfNextStep -Job $flagged
            if ($found.Step -cin 'ask-guard', 'ask-scripts') { return $found }
            if ($found.Reason -cne 'The job waits for the owner.') { $shownReason = $found.Reason }
            $labelCtx = $ctx.Clone()
            $labelCtx['staleHead'] = if ($null -ne $found.Status) { $found.Status['staleHead'] } elseif ($read.Result -eq 'ok' -and $read.Status['needsOwner'] -eq $true) { Get-SfStatusStaleHead -Status $read.Status } else { $null }
        }
        $labelStop = Get-SfLabelRuleStop -Rules $Job['labelRules'] -StatusReason $shownReason
        if ($labelStop) {
            return (Build-SfNextStepResult -Context $labelCtx -Step 'wait-for-owner' -Reason $labelStop -BaseStatus $base)
        }
    }

    # Labels that do not fit stop the job here, before the end of a read wait
    # says that the job goes on. The write below takes the mark away too. At
    # Merged and Stopped nothing moves, so nothing asks the owner.
    if ($problem -and $read.Result -ne 'not-known' -and -not $still.ContainsKey([string]$state)) { return (& $notKnown $problem) }

    # The end of a read wait (design section 14.1; SF-READ-WAIT-TIME-1): all
    # reads work, so the mark goes, before every step that could start a
    # worker, ask the decider or ask for a merge. The next step is the job's
    # own. When that one starts a worker, its scripts are read first: they can
    # be the read that fails, and then the read wait does not end.
    if ($read.Result -eq 'ok' -and (Test-SfReadWaitShown -Status $read.Status)) {
        $ended = Copy-SfStatusWithReadWait -Status $read.Status -Context $ctx
        $ended['needsOwner'] = $false
        $ended['reason'] = 'All reads of this job work again. The job goes on.'
        $after = [ordered]@{}
        foreach ($k in $Job.Keys) { $after[$k] = $Job[$k] }
        $after['statusComment'] = ConvertTo-SfStatusComment -Status $ended
        $own = Get-SfNextStep -Job $after
        if ($own.Step -ceq 'ask-scripts') { return $own }
        # With no step after this one, this reason stays in the status
        # comment: it is then the state's own sentence, or the reason of the
        # wait.
        if ($still.ContainsKey([string]$state)) { $ended['reason'] = $still[$state] }
        elseif ($own.Step -ceq 'wait' -and -not @($own.Actions).Count) { $ended['reason'] = $own.Reason }
        return [pscustomobject]@{
            Step = 'end-read-wait'; Wait = $false; NeedsOwner = $false; Reason = $ended['reason']
            Actions = @([ordered]@{ do = 'write-status'; status = $ended }); Status = $ended
        }
    }

    # The states the step table does not move. At To sort it writes the job
    # facts (SF-ROUTE-INPUTS-1) and moves the job to Ready on the decider's
    # intake answer (SF-INTAKE-READY-1).
    # A state the step table does not move still starts the count of failed
    # reads again: a run whose reads all work writes 0 (design section 14.1;
    # review finding 2). The reason was the one of a failed read, so it
    # becomes the reason of this wait. At Merged and Stopped it also ends a
    # wait for the owner that the comment shows: the label is off here, and no
    # later step writes the status. The rest of the comment stays as it was.
    $nothing = {
        param($why)
        $reset = @()
        $resetDoc = $null
        if (-not $failedReads.Count -and $read.Result -eq 'ok' -and ($oldCount -gt 0 -or $read.Status['needsOwner'] -eq $true)) {
            $resetDoc = Copy-SfStatusWithReadWait -Status $read.Status -Context $ctx
            $resetDoc['needsOwner'] = $false
            $resetDoc['reason'] = $why
            $reset = @([ordered]@{ do = 'write-status'; status = $resetDoc })
        }
        [pscustomobject]@{ Step = 'wait'; Wait = $true; NeedsOwner = $false; Reason = $why; Actions = $reset; Status = $resetDoc }
    }
    if ($state -eq 'to-sort') {
        # The intake step (design section 4, The intake step;
        # SF-ROUTE-INPUTS-1): a status comment that cannot be read is Not
        # known, as at every state that the step table moves.
        if ($read.Result -eq 'not-known') { return (& $notKnown $read.Reason) }
        $factsStep = Get-SfFactsStep -Context $ctx -Facts $(if ($Job.Contains('facts')) { $Job['facts'] } else { $null }) `
            -OwnerShown ($read.Result -eq 'ok' -and $read.Status['needsOwner'] -eq $true) -Feature ($labels -ccontains 'scope:feature')
        if ($factsStep -is [string]) { return (& $nothing $factsStep) }
        return $factsStep
    }
    if ($state -eq 'stopped') { return (& $nothing $still[$state]) }
    if ($state -eq 'merged' -and ($read.Result -ne 'ok' -or $read.Status['state'] -cne 'merged')) {
        # A run that stopped after the Merged label and before the status
        # write: the status comment still shows CI. If the pull request is
        # merged with its proof, the merge record is written now (found by the
        # kill-resume test). Otherwise the job stays as it is.
        $mpr = $Job['pullRequest']
        if ($read.Result -ne 'not-known' -and -not $problem -and $branchHead -and $mpr -is [System.Collections.IDictionary] -and $mpr['state'] -ceq 'merged' -and $mpr['head'] -ceq $branchHead) {
            $mrv = Get-SfVerdictOnCommit -Verdicts $ctx.verdicts -Kind 'reviewer' -Commit $branchHead
            $mci = Get-SfCiResultOnCommit -Runs $ctx.ciRuns -Commit $branchHead
            if ($mrv.Verdict -eq 'ship' -and $mci.Result -eq 'passed') {
                # The merge record needs the item ID too.
                if ($Job.Contains('noItemNote')) { return (Get-SfNoItemStep -Note $Job['noItemNote'] -Labeled $false) }
                return (Build-SfNextStepResult -Context $ctx -Step 'record-merge' -State 'merged' `
                        -Reason ('The pull request is merged at commit {0}.' -f $branchHead.Substring(0, [Math]::Min(7, $branchHead.Length))) `
                        -Merge ([ordered]@{ commit = $branchHead; reviewLink = $mrv.Link; ciRunLink = $mci.Link }))
            }
        }
    }
    if ($state -eq 'merged') { return (& $nothing $still[$state]) }
    if ($read.Result -eq 'not-known') { return (& $notKnown $read.Reason) }

    $workers = @($Job['workers'] | Where-Object { $null -ne $_ })
    foreach ($w in $workers) {
        if ($w['kind'] -cnotin 'builder', 'reviewer', 'security-reviewer' -or $w['state'] -cnotin 'running', 'finished', 'failed', 'not-known') {
            return (& $notKnown 'Not known: a worker of this job has a kind or a state that the step table does not know.')
        }
    }
    # A worker whose time the coordinator could not read or compare
    # (Add-SfWorkerTimeLimit; design section 14.3): never running, or the
    # wait would have no end, and never failed.
    # A builder, or a reviewer of the head commit, holds every step. A
    # reviewer of an older commit pushes nothing and its verdict counts for
    # nothing here, so it holds only a worker start ($scriptsStop): it can
    # still run, and two workers never run for one job.
    $timeUnknownStop = {
        param([object[]]$of)
        $noTime = @($of | Where-Object { $_['state'] -ceq 'not-known' })
        if (-not $noTime.Count) { return $null }
        & $notKnown $(if ($noTime[0]['why']) { [string]$noTime[0]['why'] } else { 'Not known: the coordinator could not read the time limit of a worker of this job.' })
    }
    $unreadStop = & $timeUnknownStop @($workers | Where-Object { $_['kind'] -ceq 'builder' -or $_['startCommit'] -ceq $branchHead })
    if ($null -ne $unreadStop) { return $unreadStop }
    $running = @($workers | Where-Object { $_['state'] -ceq 'running' })
    # A builder past its time limit reads as failed, but it wrote no end
    # record: it can still run and push. So it holds every worker start of
    # the job, also after a push, until its end record is on the job ticket
    # (design section 5, A worker past its time limit; SF-WORKER-TIME-LIMIT-1).
    # $null: no such builder.
    $pastLimitStop = {
        $late = @($workers | Where-Object { $_['kind'] -ceq 'builder' -and $_['pastLimit'] -eq $true })
        if (-not $late.Count) { return $null }
        Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason "The builder wrote no end record in its time limit of $($late[-1]['limitMinutes']) minutes. The coordinator starts no other worker before that record is on the job ticket. Make sure that the builder stopped. If the job ticket has no end record for it, post one. Then remove the label ""Waits for the owner"" (factory:needs-owner) from the job ticket. If the branch has no new commit, the job then waits for you again."
    }
    # What moves a job whose reviewer gave no verdict on the head commit. The
    # label alone does not: the next run reads the same records.
    $verdictHelp = 'The job can go on only after that verdict, or after a new commit on the branch. After one of them, remove the label "Waits for the owner" (factory:needs-owner) from the job ticket.'
    # A job that needs its pull request and has none, on a host whose
    # coordinator opens none (design section 14.5, Who opens the job's pull
    # request; SF-ACTIONS-HOST-PR-1). At Review the session of the last
    # reviewer opens it (SF-CI-AFTER-REVIEW-1): its record starts a run of the
    # coordinator before the session gets to the pull request, so the job
    # waits a short time first. After that, and at CI, the owner opens it: no
    # session starts again for it, so no loop can use sessions. No label of the
    # state moves. Only $true opens one; a missing answer is Not known. The line
    # "Closes #<issue>" is what the app finds the pull request by, and what
    # makes GitHub close the job ticket at the merge.
    $noPullRequestStop = {
        param([string]$Lead, [switch]$AfterReview)
        $opens = $Job['opensPullRequest']
        if ($opens -is [bool] -and $opens) { return $null }
        if ($opens -isnot [bool]) { return (& $notKnown 'Not known: the coordinator did not read if it opens the pull request on its host.') }
        $jobBranch = Get-SfJobBranchName -Issue ([long]$ctx.issue)
        $byHand = "pull request from the branch $jobBranch to the default branch. Write the line ""Closes #$($ctx.issue)"" in its text. "
        if ($AfterReview) {
            $made = @($ctx.verdicts | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['commit'] -ceq $branchHead -and $_['kind'] -cin $neededKinds })
            $opener = Get-SfPullRequestOpenerState -Verdicts $made -Now $Job['now'] -Notes @($Job['pullRequestNotes'])
            if ($opener.State -ceq 'waits') {
                # The reason holds the steps too: on a host with no schedule
                # no run can come after the limit (SF-LATE-WORKER-NO-RUN-1).
                return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason ("$Lead The session of the last reviewer opens the pull request. " +
                        "If the branch $jobBranch has no pull request $($opener.Minutes) minutes after the review, do these steps. Open a $($byHand)Do not merge the pull request by hand."))
            }
            if ($opener.State -ceq 'not-opened') { $Lead = "$Lead The session of the reviewer could not open the pull request." }
        }
        Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason ("$Lead The branch $jobBranch has no pull request. The coordinator on GitHub Actions does not open one. " +
            "Open a $byHand" +
            'Then remove the label "Waits for the owner" (factory:needs-owner) from the job ticket. Do not merge the pull request by hand.')
    }
    $kindWords = @{ 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }
    $neededKinds = @('reviewer') + @(if ($ctx.securityNeeded) { 'security-reviewer' })
    # The test record of the job, an optional key (SF-TEST-RECORD-WRITER-1):
    # missing is the same as $null, which the test record step reads as Not
    # known.
    $jobTestRecord = if ($Job.Contains('testRecord')) { $Job['testRecord'] } else { $null }
    # Every builder start takes its findings from one rule (Get-SfFindingsOnCommit).
    $startBuilder = {
        param($forRound)
        $found = Get-SfFindingsOnCommit -Verdicts $ctx.verdicts -Runs $ctx.ciRuns -Kinds $neededKinds -Commit $branchHead -TestRecord $jobTestRecord
        [ordered]@{ do = 'start-worker'; kind = 'builder'; round = $forRound; startCommit = $branchHead; findings = $found }
    }
    # The place of a risky job's builder (design section 7, Which builder
    # takes a risky job; section 5, The branch risk step). Routing reads the
    # place rule once, and the branch risk step can make a job risky after
    # routing, with its work type label kept. So each builder start of a job
    # with a risk: label reads the place again: a builder at a place outside
    # Get-SfRiskyJobPlace, or at a place that is Not known, does not start,
    # and the job waits for the owner. The step table never replaces the
    # work type label (the owner's pin wins). $null: the builder may start.
    $riskyPlaceStop = {
        if (-not $ctx.securityNeeded) { return $null }
        $place = if ($Job.Contains('builderPlace')) { $Job['builderPlace'] } else { $null }
        $placeWhy = Get-SfRiskyBuilderPlaceWords -Place $place
        if ($null -eq $placeWhy) { return $null }
        Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason $placeWhy
    }
    # The scripts check before a worker start (design section 5, The scripts
    # check before a worker start; SF-WORKTYPE-SCRIPTS-GATE-1). Every start
    # of a builder, a reviewer or a security reviewer comes through here,
    # right before its actions, so a check that stops writes no label and
    # no start record. With no answer for a kind it starts, the step asks
    # the coordinator for one (ask-scripts) and writes nothing; the
    # coordinator reads the scripts and runs the step table again. A
    # missing script, or an answer that is Not known, makes the job wait for
    # the owner. While the pause is not $false, the start answers with the
    # pause (Build-SfNextStepResult) and nothing is read. $null: the worker
    # may start.
    $scriptsStop = {
        param([string[]]$startKinds)
        $lateStop = & $pastLimitStop
        if ($null -ne $lateStop) { return $lateStop }
        $unreadStop = & $timeUnknownStop $workers
        if ($null -ne $unreadStop) { return $unreadStop }
        if (-not ($ctx.paused -is [bool] -and $ctx.paused -eq $false)) { return $null }
        $answers = if ($Job.Contains('workerScripts')) { $Job['workerScripts'] } else { $null }
        $unasked = @($startKinds | Where-Object { $answers -isnot [System.Collections.IDictionary] -or -not $answers.Contains($_) })
        if ($unasked.Count) {
            return [pscustomobject]@{
                Step = 'ask-scripts'; Wait = $false; NeedsOwner = $false; Status = $null
                Reason = 'The coordinator reads the scripts of the work type before it starts the worker.'
                Actions = @([ordered]@{ do = 'ask-scripts'; kinds = [string[]]$unasked })
            }
        }
        $scriptsWhy = Get-SfWorkerScriptStopWords -Answers $answers -Kinds $startKinds
        if ($null -eq $scriptsWhy) { return $null }
        Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason $scriptsWhy
    }
    # The branch risk step (design section 5, The branch risk step;
    # SF-ROUTE-RISK-LABEL-1): a job with no risk: label whose branch changes
    # a risky path gets risk:risky BEFORE a reviewer starts, at Building, and
    # at Review in every step (a push gives a new head commit). The label
    # comes first, then the status; the job keeps its state, and the next
    # step starts the security reviewer by the label (neededKinds). $null:
    # the step table goes on. A read that is missing, or not in the shape
    # Get-SfBranchRisk gives, is Not known (hard rule 13).
    $branchRiskStep = {
        if ($ctx.securityNeeded) { return $null }
        $risk = if ($Job.Contains('branchRisk')) { $Job['branchRisk'] } else { $null }
        $unread = { & $notKnown (Get-SfBranchRiskUnreadWords) }
        if ($risk -isnot [System.Collections.IDictionary]) { return (& $unread) }
        switch -CaseSensitive ($risk['result']) {
            'normal' { return $null }
            'risky' {
                $after = $ctx.Clone()
                $after.securityNeeded = $true
                return (Build-SfNextStepResult -Context $after -Step 'write-risk' `
                        -Reason 'The branch changes a risky path, so the job needs the security pass. The coordinator wrote the risk label.' `
                        -Actions @([ordered]@{ do = 'labels'; add = @('risk:risky'); remove = @() }))
            }
            'not-known' {
                if ($risk['reason'] -isnot [string] -or -not $risk['reason']) { return (& $unread) }
                return (& $notKnown $risk['reason'])
            }
        }
        & $unread
    }
    # A reviewer of too many files can give no record (design section 5, What
    # a reviewer read), so none starts. $branchRiskStep says so for a job with
    # no risk: label. Any other Not known does not stop a job with the label:
    # the label is the owner's way on.
    $tooLargeStop = {
        $risk = if ($Job.Contains('branchRisk')) { $Job['branchRisk'] } else { $null }
        if ($risk -is [System.Collections.IDictionary] -and $risk['tooLarge'] -eq $true) { return (& $notKnown $risk['reason']) }
        $null
    }

    switch ($state) {
        'ready' {
            if ($running.Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'A worker runs for this job, and the job is at Ready.') }
            # No work type label: the coordinator routes the job (design
            # section 7, How the coordinator routes a job; SF-ROUTE-1). A
            # label that is on the job is never replaced, whoever set it: the
            # owner's pin wins (SF-ROUTE-PIN-1), so routing is read only here.
            if ($workerLabels.Count -eq 0) { return (Get-SfRouteStep -Context $ctx -Routing $(if ($Job.Contains('routing')) { $Job['routing'] } else { $null })) }
            # The check of the label, before the place and the room: it knows
            # why a type cannot take the job (SF-ROUTE-PIN-1).
            $labelStop = Get-SfWorkTypeLabelStop -Answer $(if ($Job.Contains('workTypeAnswer')) { $Job['workTypeAnswer'] } else { $null })
            if ($null -ne $labelStop) { return (Build-SfNextStepResult -Context $ctx -Step $labelStop.Step -Reason $labelStop.Reason) }
            $placeStop = & $riskyPlaceStop
            if ($null -ne $placeStop) { return $placeStop }
            if ($Job['builderRoom'] -isnot [bool]) { return (& $notKnown $(if ($Job['builderRoomWhy']) { [string]$Job['builderRoomWhy'] } else { 'Not known: the coordinator could not count the free builders.' })) }
            if (-not $Job['builderRoom']) { return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'No builder of this work type has room.') }
            $scriptStop = & $scriptsStop @('builder')
            if ($null -ne $scriptStop) { return $scriptStop }
            $add = @('factory:building') + @(if ($roundMissing) { 'round:1' })
            return (Build-SfNextStepResult -Context $ctx -Step 'start-builder' -State 'building' `
                    -Reason ('The coordinator started the builder for round {0} of 3.' -f $round) `
                    -Actions @([ordered]@{ do = 'labels'; add = $add; remove = @('factory:ready') }, (& $startBuilder $round)))
        }

        'building' {
            if (@($running | Where-Object { $_['kind'] -ceq 'builder' }).Count) {
                return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason ('The builder runs for round {0} of 3.' -f $round))
            }
            $lateStop = & $pastLimitStop
            if ($null -ne $lateStop) { return $lateStop }
            $builders = @($workers | Where-Object { $_['kind'] -ceq 'builder' -and [int]$_['round'] -eq $round })
            $fromHead = @($builders | Where-Object { $_['startCommit'] -ceq $branchHead -or ($null -eq $_['startCommit'] -and $null -eq $branchHead) })
            if (@($fromHead | Where-Object { $_['state'] -ceq 'failed' }).Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'The builder stopped with an error.') }
            if (@($fromHead | Where-Object { $_['state'] -ceq 'finished' }).Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'The builder finished, and the branch did not change.') }
            # Never start a worker while another runs for the job.
            if ($running.Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'A worker runs for this job.') }

            $ciHead = Get-SfCiResultOnCommit -Runs $ctx.ciRuns -Commit $branchHead
            $finished = @($builders | Where-Object { $_['state'] -ceq 'finished' })
            if (-not $branchHead -or -not $finished.Count -or $ciHead.Result -eq 'failed') {
                # The builder of this round has not started (a run stopped after
                # the label write), or CI failed on the head and no builder
                # started from it yet.
                $placeStop = & $riskyPlaceStop
                if ($null -ne $placeStop) { return $placeStop }
                $scriptStop = & $scriptsStop @('builder')
                if ($null -ne $scriptStop) { return $scriptStop }
                return (Build-SfNextStepResult -Context $ctx -Step 'start-builder' `
                        -Reason ('The coordinator started the builder for round {0} of 3.' -f $round) `
                        -Actions @(& $startBuilder $round))
            }
            $riskStep = & $branchRiskStep
            if ($null -ne $riskStep) { return $riskStep }
            $largeStop = & $tooLargeStop
            if ($null -ne $largeStop) { return $largeStop }
            $scriptStop = & $scriptsStop $neededKinds
            if ($null -ne $scriptStop) { return $scriptStop }
            $starts = @($neededKinds | ForEach-Object { [ordered]@{ do = 'start-worker'; kind = $_; round = $round; startCommit = $branchHead; findings = @() } })
            $who = if ($ctx.securityNeeded) { 'the reviewer and the security reviewer' } else { 'the reviewer' }
            return (Build-SfNextStepResult -Context $ctx -Step 'start-reviewers' -State 'review' -Reason "The coordinator started $who." `
                    -Actions (@([ordered]@{ do = 'labels'; add = @('factory:review'); remove = @('factory:building') }) + $starts))
        }

        'review' {
            if (-not $branchHead) { return (& $notKnown 'Not known: the branch has no commit.') }
            # Before any verdict counts: a SHIP on this head never moves a
            # job whose head changes a risky path to CI without the label.
            $riskStep = & $branchRiskStep
            if ($null -ne $riskStep) { return $riskStep }
            $toStart = [System.Collections.Generic.List[string]]::new()
            $runningKinds = [System.Collections.Generic.List[string]]::new()
            $haveFix = $false
            foreach ($k in $neededKinds) {
                $v = Get-SfVerdictOnCommit -Verdicts $ctx.verdicts -Kind $k -Commit $branchHead
                if ($v.Verdict -eq 'not-known') { return (& $notKnown $v.Why) }
                if ($v.Verdict -ne 'none') {
                    if ($v.Verdict -eq 'fix') { $haveFix = $true }
                    continue
                }
                $mine = @($workers | Where-Object { $_['kind'] -ceq $k -and $_['startCommit'] -ceq $branchHead })
                if (@($mine | Where-Object { $_['state'] -ceq 'running' }).Count) { $runningKinds.Add($k) }
                elseif (@($mine | Where-Object { $_['pastLimit'] -eq $true }).Count) {
                    # A reviewer pushes nothing, so only the head commit it
                    # reads waits for it. Its late verdict counts as any verdict.
                    $lateMinutes = @($mine | Where-Object { $_['pastLimit'] -eq $true })[-1]['limitMinutes']
                    return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason "The $($kindWords[$k]) wrote no verdict on the head commit in its time limit of $lateMinutes minutes. $verdictHelp")
                }
                elseif ($mine.Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason "The $($kindWords[$k]) stopped and wrote no verdict on the head commit. $verdictHelp") }
                elseif (@($running | Where-Object { $_['kind'] -ceq $k }).Count) { $runningKinds.Add($k) }
                else { $toStart.Add($k) }
            }
            if ($toStart.Count) {
                $largeStop = & $tooLargeStop
                if ($null -ne $largeStop) { return $largeStop }
                $scriptStop = & $scriptsStop @($toStart)
                if ($null -ne $scriptStop) { return $scriptStop }
                $starts = @($toStart | ForEach-Object { [ordered]@{ do = 'start-worker'; kind = $_; round = $round; startCommit = $branchHead; findings = @() } })
                $who = (@($toStart | ForEach-Object { 'the ' + $kindWords[$_] }) -join ' and ')
                return (Build-SfNextStepResult -Context $ctx -Step 'start-reviewers' -Reason "The coordinator started $who." -Actions $starts)
            }
            if ($runningKinds.Count) {
                $who = (@($runningKinds | ForEach-Object { $kindWords[$_] }) -join ' and the ')
                $verb = if ($runningKinds.Count -gt 1) { 'run' } else { 'runs' }
                return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason "The $who $verb on the head commit.")
            }
            if ($haveFix) {
                if ($round -ge 3) {
                    return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'The review asked for changes in round 3 of 3. Round 4 does not start.')
                }
                if ($running.Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'A worker runs for this job.') }
                $placeStop = & $riskyPlaceStop
                if ($null -ne $placeStop) { return $placeStop }
                $scriptStop = & $scriptsStop @('builder')
                if ($null -ne $scriptStop) { return $scriptStop }
                $next = $round + 1
                return (Build-SfNextStepResult -Context $ctx -Step 'back-to-builder' -State 'building' -Round $next `
                        -Reason ('The review asked for changes. The coordinator started the builder for round {0} of 3.' -f $next) `
                        -Actions @([ordered]@{ do = 'labels'; add = @('factory:building', "round:$next"); remove = @('factory:review', "round:$round") }, (& $startBuilder $next)))
            }
            $toCi = @([ordered]@{ do = 'labels'; add = @('factory:ci'); remove = @('factory:review') })
            if ($null -eq $Job['pullRequest']) {
                $openStop = & $noPullRequestStop 'The review said SHIP.' -AfterReview
                if ($null -ne $openStop) { return $openStop }
                return (Build-SfNextStepResult -Context $ctx -Step 'open-pull-request' -State 'ci' -Reason 'The review said SHIP. The coordinator opened the pull request.' `
                        -Actions ($toCi + @([ordered]@{ do = 'open-pull-request' })))
            }
            # The reader gives the newest merged or closed pull request when
            # none is open (design section 5): only an open one moves the job
            # to CI. A merged or closed one waits for the owner with its true
            # state (review of SF-STEP-INPUT-1).
            $reviewPr = $Job['pullRequest']
            $prState = if ($reviewPr -is [System.Collections.IDictionary]) { $reviewPr['state'] } else { $null }
            if ($prState -ceq 'merged') { return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'The review said SHIP. The pull request of the branch is merged, and the job is at Review.') }
            if ($prState -ceq 'closed') { return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'The review said SHIP. The pull request of the branch is closed and not merged.') }
            if ($prState -cne 'open') { return (& $notKnown 'Not known: the pull request state is not open, merged or closed.') }
            return (Build-SfNextStepResult -Context $ctx -Step 'open-pull-request' -State 'ci' -Reason 'The review said SHIP. The pull request is open.' -Actions $toCi)
        }

        'ci' {
            if (-not $branchHead) { return (& $notKnown 'Not known: the branch has no commit.') }
            $pr = $Job['pullRequest']
            if ($null -eq $pr) {
                $openStop = & $noPullRequestStop 'The job is at CI.'
                if ($null -ne $openStop) { return $openStop }
                return (Build-SfNextStepResult -Context $ctx -Step 'open-pull-request' -Reason 'The coordinator opened the pull request.' -Actions @([ordered]@{ do = 'open-pull-request' }))
            }
            if ($pr['head'] -cne $branchHead) { return (& $notKnown 'Not known: the pull request head and the branch head are not the same commit.') }
            $ci = Get-SfCiResultOnCommit -Runs $ctx.ciRuns -Commit $branchHead
            $rv = Get-SfVerdictOnCommit -Verdicts $ctx.verdicts -Kind 'reviewer' -Commit $branchHead
            $short = $branchHead.Substring(0, [Math]::Min(7, $branchHead.Length))
            $toMerged = [ordered]@{ do = 'labels'; add = @('factory:merged'); remove = @('factory:ci') }
            $mergedReason = "The pull request is merged at commit $short."

            if ($pr['state'] -ceq 'merged') {
                # A run that stopped after the merge call: only the label and
                # the status are left. No second merge call.
                if ($rv.Verdict -ne 'ship' -or $ci.Result -ne 'passed') {
                    return (& $notKnown 'Not known: the pull request is merged, and its head commit lacks the proof of the review or of the CI result.')
                }
                return (Build-SfNextStepResult -Context $ctx -Step 'record-merge' -State 'merged' -Reason $mergedReason -Actions @($toMerged) `
                        -Merge ([ordered]@{ commit = $branchHead; reviewLink = $rv.Link; ciRunLink = $ci.Link }))
            }
            if ($pr['state'] -ceq 'closed') { return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'The pull request is closed and not merged.') }
            if ($pr['state'] -cne 'open') { return (& $notKnown 'Not known: the pull request state is not open, merged or closed.') }

            # One answer for a branch that does not hold main (SF-MAIN-MERGE-1),
            # with or without a CI result: GitHub runs no pull_request workflow
            # while the pull request has a merge conflict, so a wait for the CI
            # result would have no end (design section 14.3; SF-CONFLICT-NO-CI-1).
            $mainNotMergedIn = ($pr['mainMergedIn'] -is [bool] -and $pr['mainMergedIn'] -eq $false)
            $mainAnswer = { Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason 'Main is not merged into the branch.' }

            switch ($ci.Result) {
                'none' {
                    if ($mainNotMergedIn) { return (& $mainAnswer) }
                    return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'CI result: no result yet on the head commit.')
                }
                'running' { return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'CI runs on the head commit.') }
                'not-known' { return (& $notKnown "Not known: CI result has the conclusion $($ci.Conclusion) on the head commit.") }
                'failed' {
                    if ($running.Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'A worker runs for this job.') }
                    $placeStop = & $riskyPlaceStop
                    if ($null -ne $placeStop) { return $placeStop }
                    $scriptStop = & $scriptsStop @('builder')
                    if ($null -ne $scriptStop) { return $scriptStop }
                    return (Build-SfNextStepResult -Context $ctx -Step 'back-to-builder' -State 'building' `
                            -Reason 'CI result failed on the head commit. The coordinator started the builder with the test that failed.' `
                            -Actions @([ordered]@{ do = 'labels'; add = @('factory:building'); remove = @('factory:ci') }, (& $startBuilder $round)))
                }
            }

            # CI result passed on the head.
            if ($mainNotMergedIn) { return (& $mainAnswer) }
            if ($pr['mainMergedIn'] -isnot [bool]) { return (& $notKnown 'Not known: the coordinator could not check that main is merged into the branch.') }
            if ($rv.Verdict -eq 'not-known') { return (& $notKnown $rv.Why) }
            if ($rv.Verdict -ne 'ship') { return (& $notKnown 'Not known: the head commit has no SHIP verdict.') }

            # The merge needs the guard's allow for this exact commit (hard
            # rule 12). The step table never decides a merge: no decision, or a
            # decision for another commit, sends the coordinator to the guard.
            #
            # The guard's answer has the schema guard-decision v3 (SF-GUARD-1):
            # the commit is headCommit, and each reason is an object whose text
            # the owner reads. A document of another shape is Not known: read
            # by the wrong field, a real decision would never match the head
            # and the job would ask the guard again forever (found by review).
            $guard = $Job['guardDecision']
            if ($null -ne $guard -and -not (Test-SfGuardDecisionShape -Decision $guard)) {
                return (& $notKnown 'Not known: the guard decision does not match the guard-decision schema.')
            }
            # A security reviewer that runs on the head commit writes its
            # verdict, so "no security pass is on record" clears by itself
            # only then (SF-SECURITY-PASS-STALL-1).
            $securityRuns = [bool]@($running | Where-Object { $_['kind'] -ceq 'security-reviewer' -and $_['startCommit'] -ceq $branchHead }).Count
            $refusedWords = if ($null -ne $guard) { Get-SfGuardRefusalWords -Reasons @($guard['reasons']) -SecurityReviewerRuns:$securityRuns } else { '' }
            if ($null -ne $guard -and $null -eq $guard['headCommit']) {
                # The guard could not read the commit: asking again would loop.
                return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason $refusedWords)
            }
            if ($null -ne $guard -and $guard['headCommit'] -cne $branchHead -and $Job.Contains('staleHeadStays') -and $Job['staleHeadStays'] -is [bool] -and $Job['staleHeadStays']) {
                # SF-GUARD-STALE-LOOP-1: the branch did not move, so asking
                # again can give the same answer in every run. Count it.
                return (Get-SfStaleHeadStep -Context $ctx -Status $(if ($read.Result -eq 'ok') { $read.Status } else { $null }) -JobCommit $branchHead -GuardCommit $guard['headCommit'] -Now $(if ($Job.Contains('now')) { $Job['now'] } else { $null }) `
                        -NoBranch:($Job['staleHeadNoBranch'] -is [bool] -and $Job['staleHeadNoBranch']))
            }
            if ($null -eq $guard -or $guard['headCommit'] -cne $branchHead) {
                return (Build-SfNextStepResult -Context $ctx -Step 'ask-guard' -Reason 'CI result passed on the head commit. The coordinator asks the guard.' `
                        -Actions @([ordered]@{ do = 'ask-guard'; commit = $branchHead }))
            }
            if ($guard['decision'] -ceq 'refuse') {
                # A check the guard could not read is unknown (hard rule 13):
                # the job waits for the owner. A refusal of checks the guard
                # read waits at CI only when a later run clears each reason by
                # itself; one reason that needs the owner makes the job wait
                # for the owner, with the guard's reason. The classes are data
                # (Get-SfGuardRefusalRows; design section 5, Which refusals
                # clear by themselves; SF-SECURITY-PASS-STALL-1, finding SR-06:
                # a missing security pass was a quiet wait forever).
                $ownerReasons = @($guard['reasons'] | Where-Object { Test-SfGuardRefusalNeedsOwner -Reason $_ -SecurityReviewerRuns:$securityRuns })
                # The test record step (design section 5;
                # SF-TEST-RECORD-WRITER-1): with no reason that needs the
                # owner, a reason of the class test-record-step makes the step
                # table act on the test record.
                if (-not $ownerReasons.Count -and @($guard['reasons'] | Where-Object { Test-SfGuardRefusalIsTestRecordStep -Reason $_ }).Count) {
                    if ($jobTestRecord -isnot [System.Collections.IDictionary] -or $jobTestRecord['found'] -isnot [bool]) {
                        return (& $notKnown 'Not known: the coordinator could not read the test record of the job ticket.')
                    }
                    $recordWord = [string]$jobTestRecord['verdict']
                    if (Test-SfTestRecordSendsBack -TestRecord $jobTestRecord -Commit $branchHead) {
                        if ($round -ge 3) {
                            return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' -Reason "The test record on the head commit says $recordWord in round 3 of 3. Round 4 does not start.")
                        }
                        if ($running.Count) { return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'A worker runs for this job.') }
                        $placeStop = & $riskyPlaceStop
                        if ($null -ne $placeStop) { return $placeStop }
                        $scriptStop = & $scriptsStop @('builder')
                        if ($null -ne $scriptStop) { return $scriptStop }
                        $next = $round + 1
                        return (Build-SfNextStepResult -Context $ctx -Step 'back-to-builder' -State 'building' -Round $next `
                                -Reason "The test record on the head commit says $recordWord. The coordinator started the builder for round $next of 3." `
                                -Actions @([ordered]@{ do = 'labels'; add = @('factory:building', "round:$next"); remove = @('factory:ci', "round:$round") }, (& $startBuilder $next)))
                    }
                    if ($jobTestRecord['found'] -and $jobTestRecord['commit'] -ceq $branchHead) {
                        # A record on the head that the guard did not read:
                        # it came after the guard's read. PROVEN waits for the
                        # next run, which asks the guard again.
                        if ($recordWord -ceq (Get-SfTestRecordVerdictText).Proven) {
                            return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason 'The test record on the head commit says PROVEN. The next run asks the guard again.')
                        }
                        return (& $notKnown 'Not known: the test record on the head commit gives a verdict that the step table does not know.')
                    }
                    # No record, or a record on an older commit: ask for the
                    # run on the head. The status reason holds 1000
                    # characters, so the guard's words are cut to leave room.
                    $askWords = ' The coordinator asks for the test record run on the head commit.'
                    $askReason = (Get-SfGuardRefusalWords -Reasons @($guard['reasons']) -SecurityReviewerRuns:$securityRuns -Limit (1000 - $askWords.Length)) + $askWords
                    return (Build-SfNextStepResult -Context $ctx -Step 'ask-test-run' -Reason $askReason -Actions @([ordered]@{ do = 'ask-test-run'; commit = $branchHead }))
                }
                # A refuse with no reason names nothing that could clear.
                $refuseStep = if ($ownerReasons.Count -or -not @($guard['reasons']).Count) { 'wait-for-owner' } else { 'wait' }
                return (Build-SfNextStepResult -Context $ctx -Step $refuseStep -Reason $refusedWords)
            }
            if ($guard['decision'] -cne 'allow') { return (& $notKnown 'Not known: the guard decision is not allow or refuse.') }

            # Who makes the merge call (design section 5, branch
            # feat/sf-routine-probes-1): a routine cannot with default
            # settings. A coordinator that may not make it leaves the job at CI,
            # and the status comment says the job waits for the merge call.
            # Whoever makes it runs this step with mergeCall = allowed, so the
            # guard runs again on the head at that moment and the merge call
            # carries that commit. A push in between changes the head, and CI
            # starts again on it.
            if ($Job['mergeCall'] -cnotin 'allowed', 'not-allowed', 'owner-command', 'refused', 'merge-workflow') { return (& $notKnown 'Not known: the settings do not say who makes the merge call.') }
            if ($Job['mergeCall'] -ceq 'not-allowed') {
                return (Build-SfNextStepResult -Context $ctx -Step 'wait' -Reason "The guard allowed the merge at commit $short. The job waits for the merge call.")
            }
            if ($Job['mergeCall'] -ceq 'owner-command') {
                # SF-COORDINATOR-GUARD-1 (design section 5, How the coordinator
                # asks the guard): the owner makes the merge call with the
                # merge command. The job waits at CI with NO needs-owner
                # label: the guard refuses a job with that label, so the
                # label would make the merge command refuse. The reason names
                # the commit the guard allowed and the exact command.
                $repoName = if ($Job.Contains('repository')) { [string]$Job['repository'] } else { '' }
                $prNumber = $pr['number']
                if ($repoName -cnotmatch '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$' -or ($prNumber -isnot [int] -and $prNumber -isnot [long]) -or $prNumber -lt 1) {
                    return (& $notKnown 'Not known: the coordinator could not name the repository and the pull request for the merge command.')
                }
                # The same command as data, for the app (SF-READY-TO-MERGE-1).
                $command = "tools/Merge-SfJob.ps1 -Repository $repoName -Job $($Job['issue']) -PullRequest $prNumber"
                return (Build-SfNextStepResult -Context $ctx -Step 'wait' `
                        -Reason "The guard allowed the merge at commit $branchHead. The owner makes the merge call with the merge command. Run: $command" `
                        -OwnerMerge ([ordered]@{ commit = $branchHead; pullRequest = [long]$prNumber; command = $command }))
            }
            if ($Job['mergeCall'] -ceq 'merge-workflow') {
                # SF-MERGE-WORKFLOW-1 (design section 5, The merge identity):
                # the GitHub Actions coordinator asks the merge workflow for
                # the merge call, with one dispatch for this pull request
                # and this commit. The job stays at CI with NO needs-owner
                # label: the merge job runs the guard again on the head of
                # the pull request, and that guard refuses a job with the
                # label. The coordinator makes no merge call of its own.
                $prNumber = $pr['number']
                if (($prNumber -isnot [int] -and $prNumber -isnot [long]) -or $prNumber -lt 1) {
                    return (& $notKnown 'Not known: the coordinator could not name the pull request for the merge workflow.')
                }
                return (Build-SfNextStepResult -Context $ctx -Step 'ask-merge-run' `
                        -Reason "The guard allowed the merge at commit $branchHead. The coordinator asks the merge workflow for the merge call." `
                        -Actions @([ordered]@{ do = 'ask-merge-run'; commit = $branchHead; pullRequest = [long]$prNumber }))
            }
            if ($Job['mergeCall'] -ceq 'refused') {
                # The settings say the coordinator makes the merge call. It
                # does not: a cloud scheduled task's safety check refused the
                # call, and the coordinator's trusted identity is shared with
                # other cloud scheduled tasks until SF-COORDINATOR-SOURCE-1 and
                # SF-VERDICT-SOURCE-1 close (design section 5).
                return (Build-SfNextStepResult -Context $ctx -Step 'wait-for-owner' `
                        -Reason ("The guard allowed the merge at commit $short. The settings file says that the coordinator makes the merge call. " +
                            'The coordinator does not make the merge call. Set mergeCall in the settings file to owner-command.'))
            }
            return (Build-SfNextStepResult -Context $ctx -Step 'merge' -State 'merged' -Reason $mergedReason `
                    -Actions @([ordered]@{ do = 'merge'; commit = $branchHead }, $toMerged) `
                    -Merge ([ordered]@{ commit = $branchHead; reviewLink = $rv.Link; ciRunLink = $ci.Link }))
        }
    }
    & $notKnown 'Not known: the step table has no row for this job.'
}
