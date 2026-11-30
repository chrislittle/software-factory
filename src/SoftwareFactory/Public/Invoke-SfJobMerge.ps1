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

        Returns Outcome (merged, finished, nothing-to-do, refused or
        not-known), Commit and Lines (plain sentences for the owner).
    .EXAMPLE
        Invoke-SfJobMerge -Repository contoso/app -Job 7 -PullRequest 12
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$Job,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$PullRequest
    )
    $answers = Read-SfMergeProofAnswer -Repository $Repository -PullRequest $PullRequest -JobIssue $Job
    $proof = New-SfMergeProof -Answers $answers
    $proofJson = ConvertTo-Json -InputObject $proof -Depth 64 -Compress
    $decision = ConvertFrom-Json -InputObject (Test-SfMergeAllowed -ProofJson $proofJson) -AsHashtable
    # The plan reads the proof as the guard read it: as JSON, not as the live object.
    $proofRead = ConvertFrom-Json -InputObject $proofJson -AsHashtable -NoEnumerate
    $plan = Get-SfMergeCommandPlan -Repository $Repository -Answers $answers -Proof $proofRead -Decision $decision -Job $Job -PullRequest $PullRequest

    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $plan.Lines) { $lines.Add($line) }
    $done = { param($outcome) [pscustomobject]@{ Outcome = $outcome; Commit = $plan.Commit; Lines = $lines.ToArray() } }
    if ($plan.Outcome -in 'refused', 'not-known', 'nothing-to-do') { return (& $done $plan.Outcome) }

    $short = Get-SfShortCommit $plan.Commit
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

    # The labels after the merge, never before: add Merged, then remove CI.
    try {
        if ($plan.AddLabels.Count) { Add-SfJobLabel -Repository $Repository -Issue $Job -Name $plan.AddLabels }
        foreach ($name in $plan.RemoveLabels) { Remove-SfJobLabel -Repository $Repository -Issue $Job -Name $name }
    }
    catch {
        $lines.Add('Not known: the merge command could not write the labels of the job ticket.')
        $lines.Add('Run the merge command again. It finishes the labels and makes no merge call.')
        return (& $done 'not-known')
    }
    if ($plan.AddLabels.Count -or $plan.RemoveLabels.Count) { $lines.Add('The job ticket is at Merged.') }

    if ($null -ne $plan.StatusBody) {
        try { Set-SfJobStatusCommentBody -Repository $Repository -CommentId $plan.StatusCommentId -Body $plan.StatusBody }
        catch {
            $lines.Add('Not known: the merge command could not write the status comment.')
            $lines.Add('Run the merge command again. It writes the status comment and makes no merge call.')
            return (& $done 'not-known')
        }
        $lines.Add('The status comment says Merged.')
    }
    & $done $(if ($plan.Outcome -eq 'merge') { 'merged' } else { 'finished' })
}
