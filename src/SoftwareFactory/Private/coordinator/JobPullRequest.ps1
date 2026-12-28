# The one POST that opens the pull request of a job (design section 5, How the
# coordinator opens the pull request, and section 14.5, Who opens the job's
# pull request; SF-COORDINATOR-2, SF-ACTIONS-HOST-PR-1).
#
# Two parts open a pull request: the coordinator, and the command of a Claude
# cloud builder (Open-SfJobPullRequest). Both call Invoke-SfJobPullRequestPost,
# so the rule about a lost answer is written once. Each GitHub call is a
# function of Private/external/.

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
        [Parameter(Mandatory)][ValidateSet('coordinator', 'builder', IgnoreCase = $false)][string]$OpenedBy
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
