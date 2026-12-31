function Invoke-SfJobMerge {
    <#
    .SYNOPSIS
        The merge command (SF-MERGE-COMMAND-1): runs the guard on a job's pull
        request and merges at the commit the guard allowed.
    .DESCRIPTION
        Design section 5, Who makes the merge call. The owner runs it from a
        PC with tools/Merge-SfJob.ps1; the run is the owner's decision, so
        nothing asks a question (CLAUDE.md hard rule 6).

        Each run reads the job fresh from GitHub (Read-SfMergeProofAnswer),
        builds the merge proof, and asks the guard (Test-SfMergeAllowed). On
        the guard's allow for the pull request's head commit it makes the
        merge call with that commit id, THEN moves the labels to Merged, THEN
        writes the status comment. GitHub refuses the merge call when anyone
        pushed after the check.

        SF-READY-PROOF-1: it refuses a pull request whose head branch is not
        factory/job-<Job> in the target itself. Before the merge call it
        prints who wrote each proof. After a merge call that merged, it reads
        the merge commit's parents and says whether the merge is on the main
        the guard checked.

        Safe to run again (hard rule 3): a run that stopped after the merge
        call finds the pull request merged and only finishes the labels and
        the status comment. It never makes a second merge call.

        SF-MERGE-WORKFLOW-1 (design section 5, The merge identity): when the
        settings file on main says mergeCall merge-workflow, the owner's run
        holds no token of the merge GitHub App and makes no merge call. On
        the guard's allow it reads the runs of the merge workflow on the head
        of the default branch, and sends one dispatch only when no run for
        this job, pull request and commit waits or runs. Then it reads the
        runs and the pull request again, and says what it found. The merge
        workflow runs this command with -MergeJob and -Commit: the guard runs
        again there, and the merge job makes the merge call.

        Returns Outcome (merged, finished, nothing-to-do, refused,
        not-known, dispatched or running), Commit and Lines (plain sentences
        for the owner).
    .PARAMETER MergeJob
        The merge job of the merge workflow runs the command. It merges only
        when mergeCall is merge-workflow and the head of the pull request is
        -Commit.
    .PARAMETER Commit
        With -MergeJob: the commit of the dispatch, the head commit that the
        guard of the asking part allowed.
    .EXAMPLE
        Invoke-SfJobMerge -Repository contoso/app -Job 7 -PullRequest 12
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$Job,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$PullRequest,
        [switch]$MergeJob,
        [ValidatePattern('^[0-9a-f]{40}$')][string]$Commit
    )
    if ($MergeJob -and -not $Commit) {
        return [pscustomobject]@{ Outcome = 'not-known'; Commit = $null; Lines = @('Not known: the merge job needs the commit of the dispatch.', 'Nothing changed.') }
    }
    $mode = if ($MergeJob) { 'merge-job' } else { 'owner' }
    $answers = Read-SfMergeProofAnswer -Repository $Repository -PullRequest $PullRequest -JobIssue $Job
    $proof = New-SfMergeProof -Answers $answers
    $proofJson = ConvertTo-Json -InputObject $proof -Depth 64 -Compress
    $decision = ConvertFrom-Json -InputObject (Test-SfMergeAllowed -ProofJson $proofJson) -AsHashtable
    # The plan reads the proof as the guard read it: as JSON, not as the live object.
    $proofRead = ConvertFrom-Json -InputObject $proofJson -AsHashtable -NoEnumerate
    $plan = Get-SfMergeCommandPlan -Repository $Repository -Answers $answers -Proof $proofRead -Decision $decision -Job $Job -PullRequest $PullRequest -Mode $mode -AskedCommit $Commit

    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $plan.Lines) { $lines.Add($line) }
    $done = { param($outcome) [pscustomobject]@{ Outcome = $outcome; Commit = $plan.Commit; Lines = $lines.ToArray() } }
    if ($plan.Outcome -in 'refused', 'not-known', 'nothing-to-do') { return (& $done $plan.Outcome) }

    $short = Get-SfShortCommit $plan.Commit
    if ($plan.Outcome -eq 'dispatch') {
        $run = Send-SfMergeWorkflowAsk -Repository $Repository -Job $Job -PullRequest $PullRequest -Commit $plan.Commit -Branch $plan.Dispatch.Branch -MainHead $plan.Dispatch.MainHead -Runs $answers['mainWorkflowRuns']
        foreach ($line in $run.Lines) { $lines.Add($line) }
        return (& $done $run.Outcome)
    }
    if ($plan.Outcome -eq 'merge') {
        # The merge call carries the commit the guard allowed (hard rule 12).
        # A throw from the boundary is Not known: GitHub may have taken the call.
        try { $call = Invoke-SfGitHubMergeCall -Repository $Repository -PullRequest $PullRequest -Commit $plan.Commit }
        catch { $call = [pscustomobject]@{ Outcome = 'not-known'; Status = $null } }
        if ($call.Outcome -eq 'refused' -and $call.Status -eq 409) {
            $lines.Add("GitHub refused the merge (HTTP 409): the head of pull request #$PullRequest is no longer commit $short.")
            $lines.Add('A commit came after the guard checked. Nothing merged.')
            $lines.Add('Run the merge command again after CI result passes on the new head.')
            return (& $done 'refused')
        }
        if ($call.Outcome -eq 'refused') {
            $lines.Add("GitHub refused the merge (HTTP $($call.Status)): GitHub cannot merge pull request #$PullRequest. Nothing merged.")
            return (& $done 'refused')
        }
        if ($call.Outcome -ne 'merged') {
            $lines.Add('Not known: GitHub did not confirm the merge call. The merge can have happened.')
            $lines.Add('Run the merge command again. It reads the pull request and finishes the job.')
            return (& $done 'not-known')
        }
        $lines.Add("GitHub merged pull request #$PullRequest at commit $short.")
        # SF-READY-PROOF-1 (review finding SR-12): main can move between the
        # guard's read and the merge call, and the call names only the head.
        # One read, after the merge, tells the owner; it changes nothing, and
        # a failed read is Not known. A run again finds the pull request
        # merged and makes no merge call, so it does not read this again.
        # A merged answer always has the merge commit (Invoke-SfGitHubMergeCall).
        $parents = $null
        try { $parents = @(Get-SfCommitParent -Repository $Repository -Commit $call.MergeCommit) } catch { $parents = $null }
        foreach ($line in (Get-SfMergeParentLines -Parents $parents -MergeCommit $call.MergeCommit -HeadCommit $plan.Commit -MainHead ([string]$proofRead['mainHeadCommit']))) { $lines.Add($line) }
    }

    # A start label goes before Merged is added: while it is on the job
    # ticket, each added label starts one more session of its cloud task
    # (design section 7; SF-CLOUD-WORKER-NOISE-1). ready-to-merge goes with
    # them (design section 4; SF-READY-TO-MERGE-1). A removal that fails stops
    # nothing: these labels move no job.
    $firstLabels = @($plan.FirstLabels | Where-Object { $_ })
    if ($firstLabels.Count) {
        try { Set-SfCoordinatorLabels -Repository $Repository -Issue $Job -Remove $firstLabels }
        catch {
            Write-Verbose "The merge command could not remove a label. $($_.Exception.Message)"
            $lines.Add("Not known: the merge command could not remove each of these labels from the job ticket: $($firstLabels -join ', ').")
            $lines.Add('Run the merge command again. It removes what is left and makes no merge call.')
        }
    }

    # The labels after the merge, never before: add Merged, then remove CI.
    # SF-MERGE-COMMAND-WRITERS-1: with the coordinator's own label writer,
    # which adds first and then removes, so a fix to it reaches both.
    try {
        if ($plan.AddLabels.Count -or $plan.RemoveLabels.Count) {
            Set-SfCoordinatorLabels -Repository $Repository -Issue $Job -Add @($plan.AddLabels) -Remove @($plan.RemoveLabels)
        }
    }
    catch {
        $lines.Add('Not known: the merge command could not write the labels of the job ticket.')
        $lines.Add('Run the merge command again. It finishes the labels and makes no merge call.')
        return (& $done 'not-known')
    }
    if ($plan.AddLabels.Count -or $plan.RemoveLabels.Count) { $lines.Add('The job ticket is at Merged.') }

    # With the coordinator's own status comment writer. It edits in place only
    # with a comment id: with none it posts a new comment, and the merge
    # command never posts one (design section 5, The merge command). So the
    # write needs both the body and the id. A body with no id is Not known,
    # never a silent skip (review of SF-MERGE-COMMAND-WRITERS-1).
    if ($null -ne $plan.StatusBody -and $null -eq $plan.StatusCommentId) {
        $lines.Add('Not known: the merge command has a status for the job ticket but no status comment to write it to.')
        return (& $done 'not-known')
    }
    if ($null -ne $plan.StatusBody) {
        try { $null = Set-SfCoordinatorStatusComment -Repository $Repository -Issue $Job -CommentId $plan.StatusCommentId -Body $plan.StatusBody }
        catch {
            $lines.Add('Not known: the merge command could not write the status comment.')
            $lines.Add('Run the merge command again. It writes the status comment and makes no merge call.')
            return (& $done 'not-known')
        }
        $lines.Add('The status comment says Merged.')
    }
    & $done $(if ($plan.Outcome -eq 'merge') { 'merged' } else { 'finished' })
}
