# The one POST that opens the pull request of a job (design section 5, How the
# coordinator opens the pull request, and section 14.5, Who opens the job's
# pull request; SF-COORDINATOR-2, SF-ACTIONS-HOST-PR-1).
#
# Two parts open a pull request: the coordinator, and the command that the
# session of a reviewer runs after its record (Open-SfJobPullRequest;
# SF-CI-AFTER-REVIEW-1). Both call Invoke-SfJobPullRequestPost, so the rule
# about a lost answer is written once. Each GitHub call is a function of
# Private/external/.

function Get-SfPullRequestOpenLimit {
    <#
        The minutes that a job at Review waits for the session of the last
        reviewer to open the pull request (design section 14.5). It is a
        number of the factory's own, not a measured one: longer than the 10
        minutes after which a cloud command stops (design section 7).
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    15
}

function Get-SfPullRequestOpenerState {
    <#
        Whether the session of the last reviewer can still open the pull
        request of a job whose review is complete (SF-CI-AFTER-REVIEW-1).
        -Verdicts: kind and at of each needed verdict on the head commit.
        -Now: the clock of the run. -Notes: from Get-SfJobPullRequestNote.

        Only the session whose verdict is the newest one opens the pull
        request, so only its note says that nobody opens it. A note of the
        other session, or a note from before that verdict, says nothing: the
        last session still runs its command, and that command opens nothing
        once the job waits for the owner. GitHub gives times in seconds, and a
        session writes its note after its verdict, so an equal time counts.
        Two newest verdicts in the same second: each session must have
        written a note. A note with a time that is Not known does not count.

        Returns Minutes (the limit) and State:
          waits       the newest verdict is inside the limit;
          not-opened  that session wrote that it could not open one;
          past        the limit has gone by, or a time is Not known: never a
                      wait with no end (hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Verdicts, [Parameter()][AllowNull()][object]$Now, [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Notes)
    $minutes = Get-SfPullRequestOpenLimit
    $answer = { param($state) [pscustomobject]@{ State = $state; Minutes = $minutes } }
    $made = @($Verdicts | ForEach-Object { [pscustomobject]@{ Kind = $_['kind']; At = (ConvertTo-SfLockTime -Value $_['at']) } })
    if ($Now -isnot [DateTimeOffset] -or -not $made.Count -or @($made | Where-Object { $null -eq $_.At }).Count) { return (& $answer 'past') }
    $newest = @($made.At | Sort-Object)[-1]
    $open = @($made | Where-Object { $_.At -eq $newest } | Where-Object {
            $kind = $_.Kind
            -not @($Notes | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq $kind } | ForEach-Object { ConvertTo-SfLockTime -Value $_['at'] } | Where-Object { $null -ne $_ -and $_ -ge $newest }).Count
        })
    if (-not $open.Count) { return (& $answer 'not-opened') }
    $age = ($Now - $newest).TotalMinutes
    & $answer $(if ($age -le $minutes -and $age -ge - (Get-SfWorkerClockTolerance)) { 'waits' } else { 'past' })
}

function New-SfJobPullRequestNoteText {
    <#
        The one comment of Open-SfJobPullRequest on the job ticket. A comment
        starts a run of the coordinator on GitHub Actions, and a new pull
        request starts none (design section 14.5). With open, that run moves
        the job to CI. With not-opened from the session of the newest verdict,
        it gives the job to the owner at once. -By is the kind of the worker.
        -Words is a sentence of the command, never text from GitHub.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('open', 'not-opened', IgnoreCase = $false)][string]$Result,
        [Parameter(Mandatory)][ValidateSet('reviewer', 'security-reviewer', IgnoreCase = $false)][string]$By,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit,
        [Parameter(Mandatory)][string]$Words
    )
    $first = if ($Result -ceq 'open') { 'Pull request: open' } else { 'Pull request: not opened' }
    $first, '', $Words, "<!-- software-factory:pull-request result=$Result by=$By commit=$Commit -->" -join "`n"
}

function Get-SfJobPullRequestNote {
    <#
        The notes of Open-SfJobPullRequest with -Result for the head commit:
        kind (reviewer or security-reviewer) and at of each. A note counts
        only from the trusted source of the kind that it names, in a comment
        that nobody edited. not-opened only makes the job wait for the owner
        sooner (Get-SfPullRequestOpenerState). open only stops a second note.
        A note is never proof.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object[]]$Comments, [Parameter()][AllowNull()][object[]]$TrustedSources, [Parameter(Mandatory)][string]$HeadCommit, [Parameter(Mandatory)][ValidateSet('open', 'not-opened', IgnoreCase = $false)][string]$Result)
    $sources = @{ 'reviewer' = 'reviewer'; 'security-reviewer' = 'securityReviewer' }
    foreach ($c in @($Comments)) {
        if ($c -isnot [System.Collections.IDictionary] -or $c['body'] -isnot [string]) { continue }
        if ($c['created_at'] -ne $c['updated_at']) { continue }
        $lines = @($c['body'] -split '\r?\n' | ForEach-Object { $_.Trim() })
        foreach ($by in 'reviewer', 'security-reviewer') {
            if ($lines -ccontains "<!-- software-factory:pull-request result=$Result by=$by commit=$HeadCommit -->" -and
                (Test-SfTrustedCommentAuthor -Comment $c -Sources @($TrustedSources) -Kind $sources[$by])) { @{ kind = $by; at = $c['created_at'] } }
        }
    }
}

function New-SfJobPullRequestContext {
    <#
        The context of Read-SfCoordinatorJob for the command of a reviewer's
        session: the same settings that a coordinator run gives it. The
        command can open a pull request, so OpensPullRequest is $true: the
        step table then answers with the step open-pull-request.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][object]$Settings, [Parameter()][AllowNull()][object]$Registry)
    @{
        Repository = $Repository; Settings = $Settings; Registry = $Registry
        Sources = @(@($Settings.trustedSources) | Where-Object { $_['kind'] -ceq 'coordinator' })
        TrustedSources = @($Settings.trustedSources); Owners = [string[]]@($Settings.owners); ControlIssue = $Settings.controlIssue
        MergeCall = 'not-known'; OpensPullRequest = $true
    }
}

function Get-SfPullRequestDue {
    <#
    .SYNOPSIS
        Whether the pull request of a job opens now, from a fresh read of the
        job (Read-SfCoordinatorJob).
    .DESCRIPTION
        The step table decides (Get-SfNextStep), so the command and the
        coordinator have one rule: each needed verdict passes on the head
        commit, no owner wait, no other worker. This function adds what the
        step table does not ask at that step: the job ticket is open, the
        head commit is the one that this session reviewed (-StartCommit), and
        the factory is not paused.

        Returns Result and Reason (words of the factory only): due; open,
        Number and AtReview ($true when the job is still at Review on the
        commit of this session, so its coordinator run can be missing); not-due; read-failed (GitHub did not answer a read);
        not-known (a part that the factory cannot read: the coordinator reads
        the same part and gives the job to the owner).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Read, [Parameter(Mandatory)][string]$StartCommit, [Parameter(Mandatory)][long]$Issue)
    $answer = { param($result, $why, $number, $atReview) [pscustomobject]@{ Result = $result; Reason = $why; Number = $number; AtReview = ($atReview -eq $true) } }
    $job = $Read.Job
    $branch = Get-SfJobBranchName -Issue $Issue
    # At Review the step table reads no CI result, and none is there before the
    # pull request is open. A cloud session that may not read the runs stops
    # nothing.
    foreach ($key in 'failedReads', 'readErrors') { $job[$key] = @($job[$key] | Where-Object { $_ -cne 'the CI result' }) }
    if ($job['failedReads'].Count) { return (& $answer 'read-failed' "The command could not read $($job['failedReads'] -join ' and ').") }
    if ($job['readErrors'].Count) { return (& $answer 'not-known' "The command could not read $($job['readErrors'] -join ' and ').") }
    if ($Read.Closed) { return (& $answer 'not-due' 'The job ticket is closed.') }
    $pull = $job['pullRequest']
    $review = (Get-SfJobLabelState -Labels $job['labels']).State -ceq 'review'
    $same = $job['branch']['head'] -ceq $StartCommit
    if ($null -ne $pull -and $pull['state'] -ceq 'open') { return (& $answer 'open' $null ([long]$pull['number']) ($review -and $same)) }
    if ($null -ne $pull) { return (& $answer 'not-due' "Pull request $($pull['number']) of the branch $branch is $($pull['state']). The command opens no other one.") }
    if (-not $review) { return (& $answer 'not-due' 'The job is not at Review.') }
    if (-not $same) { return (& $answer 'not-due' "The head commit of the branch $branch is not the commit that this session reviewed.") }
    if (-not ($job['paused'] -is [bool] -and -not $job['paused'])) { return (& $answer 'not-due' 'The factory is paused, or the command could not tell if it is.') }
    $next = Get-SfNextStep -Job $job
    if ($next.Step -cne 'open-pull-request' -or -not @($next.Actions | Where-Object { $_['do'] -ceq 'open-pull-request' }).Count) {
        return (& $answer 'not-due' "The next step of the job is not its pull request. The step table says: $($next.Step).")
    }
    & $answer 'due' $null
}

function Invoke-SfJobPullRequestPost {
    <#
    .SYNOPSIS
        Opens the pull request of a job with one POST, and says what is known
        after it.
    .DESCRIPTION
        The caller read the pull requests of the job branch first, and found
        none. -Title is the title of the job ticket. -OpenedBy is the part
        that the text of the pull request names.

        The POST is made once and never retried (design section 14.1): an
        error can come after GitHub opened the pull request. After an error
        the function reads the list of the branch's pull requests again. It
        never posts a second time.

        Returns Result, Number and Cause (the error of the POST, or $null):
        - opened: an open pull request, Number;
        - refused: GitHub gave a 4xx answer, and the list shows no open one;
        - not-listed: no clear answer (no answer, a 5xx, or an answer with no
          number), and the list shows no open one. GitHub may have opened it
          and list it late: Not known (hard rule 13);
        - not-read: the POST gave an error, and the list was not read.
        A read of the default branch that fails throws: nothing was posted.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][long]$Issue,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Title,
        [Parameter(Mandatory)][ValidateSet('coordinator', 'reviewer', IgnoreCase = $false)][string]$OpenedBy
    )
    $branch = Get-SfJobBranchName -Issue $Issue
    $text = New-SfJobPullRequestText -Issue $Issue -Title $Title -OpenedBy $OpenedBy
    $base = Read-SfCoordinatorDefaultBranch -Repository $Repository
    try {
        $made = New-SfCoordinatorPullRequest -Repository $Repository -Branch $branch -Base $base -Title $text.title -Body $text.body
        return [pscustomobject]@{ Result = 'opened'; Number = [long]$made['number']; Cause = $null }
    }
    catch { $postError = $_.Exception.Message }
    try { $again = Select-SfJobPullRequest -Pulls (Read-SfCoordinatorBranchPullRequests -Repository $Repository -Branch $branch) -Branch $branch }
    catch { return [pscustomobject]@{ Result = 'not-read'; Number = $null; Cause = $postError } }
    if ($again.Result -ceq 'not-known') { return [pscustomobject]@{ Result = 'not-read'; Number = $null; Cause = $postError } }
    if ($again.Result -ceq 'one' -and $again.PullRequest['state'] -ceq 'open') {
        return [pscustomobject]@{ Result = 'opened'; Number = [long]$again.PullRequest['number']; Cause = $postError }
    }
    # Only a 4xx answer is a refusal (Invoke-SfGitHubRest says "GitHub
    # answered HTTP <code>"; review of SF-COORDINATOR-2).
    $result = if ($postError -cmatch '^GitHub answered HTTP 4[0-9][0-9] ') { 'refused' } else { 'not-listed' }
    [pscustomobject]@{ Result = $result; Number = $null; Cause = $postError }
}
