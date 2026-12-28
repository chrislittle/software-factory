function Open-SfJobPullRequest {
    <#
    .SYNOPSIS
        Opens the pull request of a job for the Claude cloud builder that
        pushed its branch, or finds the open one.
    .DESCRIPTION
        Design section 14.5, Who opens the job's pull request
        (SF-ACTIONS-HOST-PR-1). A cloud builder runs this command one time,
        after its push and before its end record. It uses the GitHub access of
        the session.

        The command writes nothing unless -StartRecord is a start record of
        the coordinator on this job ticket for a builder that has no end
        record, and nobody edited it. Get-SfWorkerJobText uses the same check
        (Get-SfWorkerStartRecordRead).

        It reads the branch factory/job-<issue> and the list of its pull
        requests. With an open one it writes nothing. With a merged or a
        closed one, or a read that is Not known, it writes nothing and says
        so. With none, it makes one POST, and never a second one
        (Invoke-SfJobPullRequestPost). It is safe to run again.

        -StartRecord is the comment id on the line "Start record:" of
        Invoke-SfCloudWorkerStart.
    .OUTPUTS
        An object with Open ($true when the branch has an open pull request),
        Opened ($true when GitHub answered that this command opened it),
        Number and Report. The
        first line of Report is "Pull request: open", "Pull request: not
        opened" or "Pull request: Not known". No line holds text of the job
        ticket or of an answer from GitHub.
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
        [pscustomobject]@{ Open = $false; Opened = $false; Number = $null; Report = [string[]]@("Pull request: $First", $Why, 'Do not run this command again. Do not open a pull request in another way. Write these lines in your end record.') }
    }

    # ---- may this worker open it ----
    try { $settings = Read-SfTargetSettings -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json') }
    catch { return (& $stop 'not opened' 'The command could not read the settings file (.factory/settings.json).') }
    try { $comments = Read-SfCoordinatorComments -Repository $Repository -Issue $Issue }
    catch { $comments = $null }
    $record = Get-SfWorkerStartRecordRead -Comments $comments -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners)) -Issue $Issue -StartRecord $StartRecord
    if ($record.Reason) { return (& $stop 'not opened' $record.Reason) }
    if ($record.Worker['kind'] -cne 'builder') { return (& $stop 'not opened' 'The start record is not for a builder.') }

    # ---- the job, read fresh ----
    $branch = Get-SfJobBranchName -Issue $Issue
    try { $ticket = Read-SfCoordinatorIssue -Repository $Repository -Issue $Issue }
    catch { $ticket = $null }
    if ($ticket -isnot [System.Collections.IDictionary]) { return (& $stop 'not opened' 'The command could not read the job ticket.') }
    try { $head = Read-SfCoordinatorBranchHead -Repository $Repository -Branch $branch }
    catch { return (& $stop 'not opened' "The command could not read the branch $branch.") }
    if (-not $head) { return (& $stop 'not opened' "The branch $branch is not on GitHub. Push it before you run this command.") }
    $unread = "The command could not read the pull requests of the branch $branch."
    try { $chosen = Select-SfJobPullRequest -Pulls (Read-SfCoordinatorBranchPullRequests -Repository $Repository -Branch $branch) -Branch $branch }
    catch { return (& $stop 'Not known' $unread) }
    if ($chosen.Result -ceq 'one') {
        $number = [long]$chosen.PullRequest['number']
        if ($chosen.PullRequest['state'] -ceq 'open') {
            return [pscustomobject]@{ Open = $true; Opened = $false; Number = $number; Report = [string[]]@('Pull request: open', "Pull request $number was open before this command. The command wrote nothing.") }
        }
        return (& $stop 'not opened' "Pull request $number of the branch $branch is $($chosen.PullRequest['state']). The command opens no other one.")
    }
    # Only a list that was read, and holds no pull request of the job, leads to
    # the POST.
    if ($chosen.Result -cne 'none') { return (& $stop 'Not known' $unread) }

    # ---- the one write ----
    try { $post = Invoke-SfJobPullRequestPost -Repository $Repository -Issue $Issue -Title ([string]$ticket['title']) -OpenedBy 'builder' }
    catch { return (& $stop 'not opened' 'The command could not read the default branch of the repository.') }
    switch -CaseSensitive ($post.Result) {
        'opened' {
            # After an error, the list shows that it is open, and not who
            # opened it.
            $mine = ($null -eq $post.Cause)
            $words = if ($mine) { "The command opened pull request $($post.Number) from the branch $branch." } else { "Pull request $($post.Number) of the branch $branch is open. GitHub gave an error, and the list then showed it." }
            return [pscustomobject]@{ Open = $true; Opened = $mine; Number = $post.Number; Report = [string[]]@('Pull request: open', $words) }
        }
        'refused' { return (& $stop 'not opened' "GitHub refused to open the pull request (HTTP $([regex]::Match($post.Cause, '4[0-9][0-9]').Value)).") }
        'not-listed' { return (& $stop 'Not known' 'GitHub gave no clear answer to the call that opens the pull request, and the list shows no open pull request.') }
        default { return (& $stop 'Not known' 'The command could not read whether GitHub opened the pull request.') }
    }
}
