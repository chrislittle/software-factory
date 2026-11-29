# One coordinator run for one job (design section 5; SF-COORDINATOR-1).
#
# The order, each part safe to run again (CLAUDE.md hard rule 3):
#   1. claim the lock for the job on the lock issue, wait, read every page of
#      the lock issue, and decide (Get-SfLockDecision); take a stale claim
#      over once;
#   2. before each step: stop if the run's time is up; read the lock again
#      and stop at once if a release came after this run's claim; read the
#      job fresh from GitHub;
#   3. repair a label change that a stopped run left half done, or run the
#      step table and do its actions in order through the boundary;
#   4. stop at "wait"; a failed action stops the run and the job waits for
#      the owner with the reason; the step limit does the same;
#   5. release the lock, unless the run lost it.
#
# Every decision is tested code: the step table (Get-SfNextStep), the lock
# (Get-SfLockDecision), the guard (Test-SfMergeAllowed). Nothing here asks a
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
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Action)
    $what = switch ([string]$Action['do']) {
        'labels' { 'change the labels' }
        'repair' { 'change the labels' }
        'start-worker' { 'start the ' + (@{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[[string]$Action['kind']]) }
        'write-status' { 'write the status comment' }
        'open-pull-request' { 'open the pull request' }
        'ask-guard' { 'ask the guard' }
        'merge' { 'make the merge call' }
        default { 'do a step' }
    }
    "The coordinator could not $what. The step stopped."
}

function Read-SfCoordinatorLock {
    <#
        Reads every page of the lock issue's comments and decides the lock
        for one claim. A failed read is Not known (hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][long]$ClaimId)
    try { $comments = Read-SfCoordinatorComments -Repository $Context.Repository -Issue $Context.LockIssue }
    catch { return [pscustomobject]@{ Result = 'not-known'; Winner = $null; Reason = 'Not known: the coordinator could not read the lock issue.' } }
    Get-SfLockDecision -Comments $comments -Job $Job -ClaimId $ClaimId -Sources $Context.Sources -Now (Get-SfCoordinatorClock) -StaleAfterSeconds $Context.Limits.StaleAfterSeconds
}

function Read-SfCoordinatorJob {
    <#
        Reads one job fresh from GitHub through the boundary, and builds the
        step table's input (ConvertTo-SfCoordinatorJob). Each read that fails
        becomes Not known in the input, never an empty answer.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job)
    $repo = $Context.Repository
    $read = @{ number = $Job; sources = $Context.Sources; registry = $Context.Registry; mergeCall = $Context.MergeCall; branchHead = $null; branchError = $false; running = $null }
    try { $read['issue'] = Read-SfCoordinatorIssue -Repository $repo -Issue $Job } catch { $read['issue'] = $null }
    try { $read['comments'] = Read-SfCoordinatorComments -Repository $repo -Issue $Job } catch { $read['comments'] = $null }
    $labels = if ($read['issue'] -is [System.Collections.IDictionary]) { [string[]](Get-SfAppLabelName -Issue $read['issue']) } else { @() }
    $state = (Get-SfJobLabelState -Labels $labels).State
    if ($state -in 'ready', 'building', 'review', 'ci', 'merged') {
        try { $read['branchHead'] = Read-SfCoordinatorBranchHead -Repository $repo -Branch (Get-SfJobBranchName -Issue $Job) }
        catch { $read['branchError'] = $true }
    }
    if ($state -eq 'ready') {
        try { $read['running'] = Get-SfRunningBuilderCount -Issues (Read-SfCoordinatorOpenIssues -Repository $repo) -Registry $Context.Registry }
        catch { $read['running'] = Get-SfRunningBuilderCount -Issues @() -Registry $Context.Registry -ReadFailed }
    }
    ConvertTo-SfCoordinatorJob -Read $read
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
        'labels' { Set-SfCoordinatorLabels -Repository $repo -Issue $Job -Add @($Action['add']) -Remove @($Action['remove']) }
        'write-status' {
            $body = ConvertTo-SfStatusComment -Status $Action['status']
            Set-SfCoordinatorStatusComment -Repository $repo -Issue $Job -CommentId $Read.StatusCommentId -Body $body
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
            $body = New-SfWorkerStartRecord -Issue $Job -Item ([string]$Read.Job['item']) -Kind ([string]$Action['kind']) -Round ([int]$Action['round']) `
                -StartCommit ([string]$Action['startCommit']) -WorkType ([string]$entry['key']) -StartScript ([string]$entry['scripts']['start']) -Findings @($Action['findings'])
            $null = Add-SfCoordinatorComment -Repository $repo -Issue $Job -Body $body
        }
        # SF-COORDINATOR-2 opens the pull request (the job branch is named in
        # design section 4) and SF-COORDINATOR-GUARD-1 makes the merge call
        # when the owner chose the coordinator routine. Until then each one
        # stops the step, and the job waits for the owner.
        'open-pull-request' { throw 'The coordinator does not open a pull request yet (SF-COORDINATOR-2).' }
        'merge' { throw 'The coordinator does not make the merge call yet (SF-COORDINATOR-GUARD-1).' }
        default { throw "The coordinator does not know the action $($Action['do'])." }
    }
}

function Get-SfCoordinatorGuardDecision {
    <#
        Runs the guard for one commit and gives its decision as a hashtable.
        The merge proof writer is SF-MERGE-PROOF-1; SF-COORDINATOR-GUARD-1
        joins it here. Until then the proof is null, and the guard refuses as
        Not known: the job waits for the owner and nothing merges.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][string]$Commit)
    $proofJson = $null
    Test-SfMergeAllowed -ProofJson $proofJson | ConvertFrom-Json -AsHashtable -NoEnumerate
}

function Stop-SfCoordinatorJob {
    <#
        Makes the job wait for the owner with the coordinator's reason: reads
        the job fresh, runs the step table with stopReason, and does its
        actions (the needs-owner label, then the status). Each write that
        fails is left: the run then says so in its result.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][string]$Reason)
    $all = $true
    $read = Read-SfCoordinatorJob -Context $Context -Job $Job
    if (@($read.Repair).Count) {
        # A label change the failed step left half done: repair it first, so
        # the step table can read one state and write the status.
        try {
            Set-SfCoordinatorLabels -Repository $Context.Repository -Issue $Job -Remove @($read.Repair)
            $read = Read-SfCoordinatorJob -Context $Context -Job $Job
        }
        catch { $all = $false }
    }
    $doc = [ordered]@{}
    foreach ($k in $read.Job.Keys) { $doc[$k] = $read.Job[$k] }
    $doc['stopReason'] = $Reason
    $next = Get-SfNextStep -Job $doc
    foreach ($a in @($next.Actions)) {
        try { Invoke-SfCoordinatorAction -Context $Context -Job $Job -Action $a -Read $read }
        catch { $all = $false }
    }
    $all
}

function Invoke-SfCoordinatorJob {
    <#
    .SYNOPSIS
        One run for one job: the lock, the steps until wait, the release.
    .DESCRIPTION
        -Context: Repository, LockIssue, Sources (the coordinator's trusted
        sources), Registry, MergeCall, Limits and Started (the run's start
        time). Returns one plain line that says what the run did.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job)
    $repo = $Context.Repository
    $limits = $Context.Limits
    $say = { param($text) "Job ${Job}: $text" }
    $claimOnce = {
        $posted = Add-SfCoordinatorComment -Repository $repo -Issue $Context.LockIssue -Body (New-SfLockLine -Claim -Job $Job -Token (New-SfLockToken))
        [long]$posted['id']
    }

    # ---- 1. the lock ----
    try { $claimId = & $claimOnce }
    catch { return (& $say 'Not known: the coordinator could not post its claim on the lock issue. It did nothing.') }
    Wait-SfCoordinatorSeconds -Seconds $limits.ClaimWaitSeconds
    $lock = Read-SfCoordinatorLock -Context $Context -Job $Job -ClaimId $claimId
    if ($lock.Result -eq 'stale') {
        try {
            $null = Add-SfCoordinatorComment -Repository $repo -Issue $Context.LockIssue -Body (New-SfLockLine -Release -Job $Job -StaleClaim $lock.Winner)
            $claimId = & $claimOnce
        }
        catch { return (& $say 'Not known: the coordinator could not take over a stale claim. It did nothing.') }
        Wait-SfCoordinatorSeconds -Seconds $limits.ClaimWaitSeconds
        $lock = Read-SfCoordinatorLock -Context $Context -Job $Job -ClaimId $claimId
    }
    if ($lock.Result -ne 'held') {
        # A second stale answer after a takeover is not taken over again.
        $why = if ($lock.Result -eq 'not-known') { "$($lock.Reason) It did nothing." } else { 'another coordinator run holds the lock. It did nothing.' }
        return (& $say $why)
    }

    # ---- 2 to 4. the steps ----
    $steps = 0
    $outcome = $null
    $release = $true
    while ($true) {
      try {
        if (((Get-SfCoordinatorClock) - $Context.Started).TotalSeconds -ge $limits.RunBudgetSeconds) {
            $outcome = "The run reached its time limit after $steps steps. The next run goes on."
            break
        }
        $again = Read-SfCoordinatorLock -Context $Context -Job $Job -ClaimId $claimId
        if ($again.Result -ne 'held') {
            $release = $false
            $outcome = if ($again.Result -eq 'not-known') { "$($again.Reason) The run stopped after $steps steps." } else { "A release came after the claim of this run. The run stopped after $steps steps." }
            break
        }
        $read = Read-SfCoordinatorJob -Context $Context -Job $Job

        if (@($read.Repair).Count) {
            if ($steps -ge $limits.MaxSteps) { $outcome = 'limit'; break }
            try { Set-SfCoordinatorLabels -Repository $repo -Issue $Job -Remove @($read.Repair) }
            catch { $outcome = @{ failed = (Get-SfCoordinatorActionWords -Action @{ do = 'repair' }) }; break }
            $steps++
            continue
        }

        $next = Get-SfNextStep -Job $read.Job
        $askGuard = @($next.Actions | Where-Object { $_.do -eq 'ask-guard' })
        if ($askGuard.Count) {
            try {
                $doc = [ordered]@{}
                foreach ($k in $read.Job.Keys) { $doc[$k] = $read.Job[$k] }
                $doc['guardDecision'] = Get-SfCoordinatorGuardDecision -Context $Context -Job $Job -Commit ([string]$askGuard[0].commit)
                $next = Get-SfNextStep -Job $doc
            }
            catch { $outcome = @{ failed = (Get-SfCoordinatorActionWords -Action @{ do = 'ask-guard' }) }; break }
        }
        if (-not $next.Wait -and $steps -ge $limits.MaxSteps) { $outcome = 'limit'; break }

        $failed = $null
        foreach ($a in @($next.Actions)) {
            if ($a.do -eq 'ask-guard') { continue }
            try { Invoke-SfCoordinatorAction -Context $Context -Job $Job -Action $a -Read $read }
            catch { $failed = Get-SfCoordinatorActionWords -Action $a; break }
        }
        if ($failed) { $outcome = @{ failed = $failed }; break }
        if ($next.Wait) { $outcome = "The job waits: $($next.Reason)"; break }
        $steps++
      }
      catch {
        # Nothing above should throw; if it does, the step stops like a
        # failed action, never with the lock held and no word to the owner.
        $outcome = @{ failed = 'The coordinator could not do a step. The step stopped.' }
        break
      }
    }

    if ($outcome -eq 'limit') {
        $reason = "The coordinator stopped after $($limits.MaxSteps) steps in one run. The step table did not give a wait."
        $written = Stop-SfCoordinatorJob -Context $Context -Job $Job -Reason $reason
        $outcome = "The run reached the step limit of $($limits.MaxSteps). The job waits for the owner." + $(if (-not $written) { ' The coordinator could not write that to the job ticket.' } else { '' })
    }
    elseif ($outcome -is [hashtable]) {
        $written = Stop-SfCoordinatorJob -Context $Context -Job $Job -Reason $outcome.failed
        $outcome = "$($outcome.failed) The run stopped after $steps steps, and the job waits for the owner." + $(if (-not $written) { ' The coordinator could not write that to the job ticket.' } else { '' })
    }

    # ---- 5. the release ----
    if ($release) {
        try { $null = Add-SfCoordinatorComment -Repository $repo -Issue $Context.LockIssue -Body (New-SfLockLine -Release -Job $Job) }
        catch { $outcome += ' The coordinator could not post its release; the claim is stale after the time limit.' }
    }
    & $say $outcome
}
