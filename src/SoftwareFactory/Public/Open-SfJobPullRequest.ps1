function Open-SfJobPullRequest {
    <#
    .SYNOPSIS
        Opens the pull request of a job after its review, for the session of
        the reviewer whose verdict was the last one that the job needed.
    .DESCRIPTION
        Design section 14.5, Who opens the job's pull request
        (SF-CI-AFTER-REVIEW-1). A reviewer and a security reviewer run this
        command one time, after their record is on the job ticket. It uses the
        GitHub access of the session. The verdict in the record decides
        nothing here: the command reads the job fresh from GitHub, as the
        coordinator does (Read-SfCoordinatorJob), and the step table says if
        the job goes to CI (Get-SfPullRequestDue).

        The command writes nothing unless -StartRecord is a start record of
        the coordinator on this job ticket for a reviewer or a security
        reviewer, and nobody edited it (Get-SfWorkerStartRecordRead). A
        builder opens no pull request, also with the prompt of an older
        version.

        When the pull request is due, the command makes one POST, and never a
        second one (Invoke-SfJobPullRequestPost). Two sessions that end at the
        same time can both make it: GitHub refuses the second pull request of
        a branch, and that session finds the first one. Then the command posts
        one comment on the job ticket, which starts a run of the coordinator
        (New-SfJobPullRequestNoteText). It is safe to run again. A session can
        stop after the POST and before that comment. So a run that finds the
        pull request open, and the job still at Review on its commit, posts the
        comment when no trusted one is there for that commit.

        -StartRecord is the comment id on the line "Start record:" of
        Invoke-SfCloudWorkerStart.
    .OUTPUTS
        An object with Open ($true when the branch has an open pull request),
        Opened ($true when GitHub answered that this command opened it),
        Number and Report. The first line of Report is "Pull request: open",
        "Pull request: not due" (a verdict is missing or asks for changes, or
        the job waits), "Pull request: not opened" or "Pull request: Not
        known". No line holds text of the job ticket or of an answer from
        GitHub.
    .EXAMPLE
        (Open-SfJobPullRequest -Repository contoso/target -Issue 7 -StartRecord 5001).Report
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Issue,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$StartRecord
    )
    $stop = {
        param([string]$First, [string]$Why)
        [pscustomobject]@{ Open = $false; Opened = $false; Number = $null; Report = [string[]]@("Pull request: $First", $Why, 'Do not run this command again. Do not open a pull request in another way.') }
    }

    # ---- may this worker open it ----
    try { $settings = Read-SfTargetSettings -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json') }
    catch { return (& $stop 'not opened' 'The command could not read the settings file (.factory/settings.json).') }
    try { $comments = Read-SfCoordinatorComments -Repository $Repository -Issue $Issue }
    catch { $comments = $null }
    $record = Get-SfWorkerStartRecordRead -Comments $comments -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners)) -Issue $Issue -StartRecord $StartRecord
    # A reviewer whose record is posted has ended, so Reason alone stops
    # nothing here (as in Publish-SfReviewRecord). Its verdict counts below.
    if ($null -eq $record.Worker) { return (& $stop 'not opened' $record.Reason) }
    if ($record.Worker['kind'] -cnotin 'reviewer', 'security-reviewer') { return (& $stop 'not opened' 'The start record is not for a reviewer or a security reviewer. A builder opens no pull request.') }
    $commit = [string]$record.Worker['startCommit']
    if ($commit -cnotmatch '^[0-9a-f]{40}$') { return (& $stop 'not opened' 'The start record names no start commit.') }

    # The comment on the job ticket. $true when GitHub took it.
    $note = {
        param([string]$Result, [string]$Words)
        try { $null = Add-SfCoordinatorComment -Repository $Repository -Issue $Issue -Body (New-SfJobPullRequestNoteText -Result $Result -By ([string]$record.Worker['kind']) -Commit $commit -Words $Words); $true }
        catch { $false }
    }
    $noNote = 'The command could not post its comment on the job ticket.'
    $failed = {
        param([string]$First, [string]$Why)
        $out = & $stop $First $Why
        if (-not (& $note 'not-opened' $Why)) { $out.Report += $noNote }
        $out
    }

    # ---- the job, read fresh, and the step table ----
    try {
        $registry = $null
        $read = ConvertFrom-SfWorkTypeRegistry -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/work-types.json')
        if ($read.Result -ceq 'ok') { $registry = $read.Registry }
        $fresh = Read-SfCoordinatorJob -Context (New-SfJobPullRequestContext -Repository $Repository -Settings $settings -Registry $registry) -Job $Issue
        $due = Get-SfPullRequestDue -Read $fresh -StartCommit $commit -Issue $Issue
    }
    catch { return (& $failed 'Not known' 'The command could not read the job.') }
    switch -CaseSensitive ($due.Result) {
        'open' {
            # The comments are those of the first read. Two sessions that both
            # find no note write two: each only starts a run.
            $was = "Pull request $($due.Number) was open before this command."
            $lines = if (-not $due.AtReview -or @(Get-SfJobPullRequestNote -Comments $comments -TrustedSources @($settings.trustedSources) -HeadCommit $commit -Result 'open').Count) { , "$was The command wrote nothing." }
            elseif (& $note 'open' "Pull request #$($due.Number) is open for commit $($commit.Substring(0, 7)).") { , "$was The command wrote its comment on the job ticket." }
            else { $was, $noNote }
            return [pscustomobject]@{ Open = $true; Opened = $false; Number = $due.Number; Report = [string[]](@('Pull request: open') + @($lines)) }
        }
        'not-due' { return (& $stop 'not due' $due.Reason) }
        'not-known' { return (& $stop 'Not known' $due.Reason) }
        'read-failed' { return (& $failed 'Not known' $due.Reason) }
    }
    if ($due.Result -cne 'due') { return (& $failed 'Not known' 'The command could not read the job.') }

    # ---- the one pull request ----
    try { $post = Invoke-SfJobPullRequestPost -Repository $Repository -Issue $Issue -Title ([string]$fresh.Title) -OpenedBy 'reviewer' }
    catch { return (& $failed 'not opened' 'The command could not read the default branch of the repository.') }
    switch -CaseSensitive ($post.Result) {
        'opened' {
            # After an error, the list shows that it is open, and not who
            # opened it.
            $mine = ($null -eq $post.Cause)
            $words = if ($mine) { "The command opened pull request $($post.Number) from the branch $(Get-SfJobBranchName -Issue $Issue)." } else { "Pull request $($post.Number) of the branch $(Get-SfJobBranchName -Issue $Issue) is open. GitHub gave an error, and the list then showed it." }
            $said = if ($mine) { "The review is complete. The session of the reviewer opened pull request #$($post.Number) for commit $($commit.Substring(0, 7))." } else { "The review is complete. Pull request #$($post.Number) is open for commit $($commit.Substring(0, 7))." }
            $lines = @('Pull request: open', $words) + @(if (-not (& $note 'open' $said)) { $noNote })
            return [pscustomobject]@{ Open = $true; Opened = $mine; Number = $post.Number; Report = [string[]]$lines }
        }
        'refused' { return (& $failed 'not opened' "GitHub refused to open the pull request (HTTP $([regex]::Match($post.Cause, '4[0-9][0-9]').Value)).") }
        'not-listed' { return (& $failed 'Not known' 'GitHub gave no clear answer to the call that opens the pull request, and the list shows no open pull request.') }
        default { return (& $failed 'Not known' 'The command could not read whether GitHub opened the pull request.') }
    }
}
