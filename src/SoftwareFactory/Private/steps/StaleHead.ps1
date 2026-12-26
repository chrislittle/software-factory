# A stale head that stays (design section 5; SF-GUARD-STALE-LOOP-1): the
# guard's decision is for another head commit than the job read gives, and the
# branch did not move. Such a decision moves nothing. This file counts the
# runs, so the job reaches the owner. Pure: no call leaves the process
# (CLAUDE.md hard rule 2). The caller gives the time now.

function Get-SfStatusStaleHead {
    <#
        The stale head that a status document holds, as the step table writes
        it (jobCommit, guardCommit, runs, since), or $null: a document of a
        version before 5 has none. A time that is not a time (month 13) makes
        it $null too: nothing measured how long the heads differ, so the count
        starts again, and the bad time never stops a later status write.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][System.Collections.IDictionary]$Status)
    if ($null -eq $Status -or $Status['staleHead'] -isnot [System.Collections.IDictionary]) { return $null }
    $held = $Status['staleHead']
    $since = ConvertTo-SfStatusTimeText $held['since']
    if ($null -eq $since) { return $null }
    [ordered]@{ jobCommit = [string]$held['jobCommit']; guardCommit = [string]$held['guardCommit']; runs = [int]$held['runs']; since = $since }
}

function Get-SfStaleHeadWords {
    <#
        The reason of a stale head that stays, with the two commits. The words
        change only when the count or the time does, so a run after the third
        one writes nothing new. -NoBranch: the name of the job's branch when
        GitHub shows no such branch. Then the branch and the pull request can
        never show the same commit, so the owner gets other steps.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$JobCommit, [Parameter(Mandatory)][string]$GuardCommit, [Parameter(Mandatory)][object]$Counted, [Parameter(Mandatory)][object]$Limit, [Parameter()][AllowEmptyString()][string]$NoBranch)
    $hours = $Limit.Minutes / 60
    $since = (ConvertTo-SfUtcSecond $Counted.Since).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    $what = "Not known: which commit is the head of the pull request. The head commit of the job is $(Get-SfShortCommit $JobCommit), and the pull request gives the guard the head commit $(Get-SfShortCommit $GuardCommit)."
    if ($Counted.OverLimit) {
        $what = "$what The two commits differ for $hours hours or more, since $since UTC."
        if ($NoBranch) { return "$what The branch $NoBranch is not on GitHub. Restore the branch at the head commit of the job. When the pull request shows the same commit, remove the label factory:needs-owner. To stop the job, close the job ticket." }
        return "$what Look at the head commit of the pull request on GitHub. When the branch and the pull request show the same commit, remove the label factory:needs-owner."
    }
    $time = "The coordinator counts the time from $since UTC."
    if (-not $Counted.TimeKnown) { $time = "Not known: the time of the first run with these two commits. $time" }
    "$what $time Run $($Counted.Count) of $($Limit.Runs) in a row found these two commits. The job waits for the next run. If the two commits differ for $hours hours, the job waits for the owner."
}

function Get-SfStaleHeadStep {
    <#
        The step of a job at CI with a stale head that stays: it counts this
        run in the status comment, by the limit of the failed reads
        (Get-SfReadWaitLimit: a time and a number of runs). Another pair of
        commits starts the count again. Past the limit the job waits for the
        owner: the status comment first, then the label, so a stop between
        the two keeps the reason. Never a pass (hard rule 13): no other action
        comes with it. -Status is the status comment as it is now, or $null.
        -NoBranch: GitHub shows no branch of the job.
        -Now that is no time is Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter()][AllowNull()][System.Collections.IDictionary]$Status, [Parameter(Mandatory)][string]$JobCommit, [Parameter(Mandatory)][string]$GuardCommit, [Parameter()][AllowNull()][object]$Now, [Parameter()][switch]$NoBranch)
    if ($Now -isnot [DateTimeOffset]) {
        return (Build-SfNextStepResult -Context $Context -Step 'wait-for-owner' -Reason 'Not known: the pull request gives the guard another head commit than the job has. The coordinator gave no time for this run.')
    }
    $held = Get-SfStatusStaleHead -Status $Status
    $same = ($null -ne $held -and $held['jobCommit'] -ceq $JobCommit -and $held['guardCommit'] -ceq $GuardCommit)
    $limit = Get-SfReadWaitLimit
    $counted = Get-SfRunCount -Count $(if ($same) { $held['runs'] } else { 0 }) -Since $(if ($same) { $held['since'] } else { $null }) -Now $Now -Runs $limit.Runs -Minutes $limit.Minutes
    $countCtx = $Context.Clone()
    $countCtx['staleHead'] = [ordered]@{ jobCommit = $JobCommit; guardCommit = $GuardCommit; runs = $counted.Count; since = $counted.Since }
    Build-SfNextStepResult -Context $countCtx -Step 'stale-head' -OwnerFlag:$counted.OverLimit -Reason (Get-SfStaleHeadWords -JobCommit $JobCommit -GuardCommit $GuardCommit -Counted $counted -Limit $limit -NoBranch $(if ($NoBranch) { Get-SfJobBranchName -Issue $Context['issue'] } else { '' }))
}
