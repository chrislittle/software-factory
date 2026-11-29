# The coordinator's reads and writes on GitHub (design section 5;
# SF-COORDINATOR-1; CLAUDE.md hard rule 2). Every call goes through
# Invoke-SfGitHubRest: REST only, because GraphQL is refused from Claude Code
# routines (measured, SF-ROUTINE-PROBES-1).
#
# A failed call throws, with GitHub's status in the message. The caller turns
# a failed read into Not known (hard rule 13), never into an empty answer.
#
# Every list is read to its last page (-Paginate): the lock decision, the
# status comment and the worker start records all read the whole list.
#
# Sources, read 2026-11-29 (docs.github.com/en/rest: issues/comments,
# issues/labels, git/refs, repos/contents):
# - a comment is edited with PATCH /repos/{owner}/{repo}/issues/comments/{id},
#   body field "body";
# - POST /repos/{owner}/{repo}/issues/{number}/labels with {"labels": [...]}
#   adds to the issue's existing labels; DELETE .../labels/{name} answers
#   404 when the label does not exist;
# - GET /repos/{owner}/{repo}/git/matching-refs/{ref} gives the references
#   that start with {ref}, as a list. What it answers when none matches is
#   not on the page: an empty list reads as "no branch", and any failure
#   (a 404 too) is Not known, never "no branch".
# Not verified until the SF-COORDINATOR-1 sandbox run: the label write and
# the matching-refs read from a routine.

function Read-SfCoordinatorTargetFile {
    <#
        The text of one file on the target's default branch. A missing file
        throws (GitHub answers HTTP 404): the caller says Not known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Path)
    $repo = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository"
    $branch = if ($repo -is [System.Collections.IDictionary]) { [string]$repo['default_branch'] } else { '' }
    if (-not $branch) { throw "Not known: GitHub gave no default branch for $Repository." }
    $content = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/contents/$(ConvertTo-SfRestPath $Path)" -Query @{ ref = $branch }
    $base64 = ([string]$content['content']) -replace '\s', ''
    [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($base64))
}

function Read-SfCoordinatorIssue {
    <# One issue (or pull request) as GitHub gives it, with its labels read fresh. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue)
    Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/issues/$Issue"
}

function Read-SfCoordinatorPullRequest {
    <#
        One pull request as GitHub gives it: its head branch (head.ref) and
        its text (body), which name its job (Get-SfPullRequestJobNumber;
        SF-COORDINATOR-EVENTS-1). GET /repos/{owner}/{repo}/pulls/{number}
        (docs.github.com/en/rest/pulls/pulls, read 2026-11-29). The issue
        read of a pull request has no head branch.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$PullRequest)
    Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/pulls/$PullRequest"
}

function Read-SfCoordinatorComments {
    <# Every comment of one issue, every page, in GitHub's order. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue)
    , @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/issues/$Issue/comments" -Query @{ per_page = '100' } -Paginate)
}

function Read-SfCoordinatorOpenIssues {
    <# Every open issue of the target, every page. GitHub lists pull requests here too. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository)
    , @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/issues" -Query @{ state = 'open'; per_page = '100' } -Paginate)
}

function Read-SfCoordinatorBranchHead {
    <#
        The head commit of one branch, or $null when the branch does not
        exist. The read lists the references that start with the branch name
        and keeps the exact one, so a branch whose name only starts the same
        (factory/job-70 for factory/job-7) is not read as this one. A failed
        read throws: it is never "not pushed".
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Branch)
    $refs = @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/git/matching-refs/heads/$(ConvertTo-SfRestPath $Branch)" -Paginate)
    $exact = @($refs | Where-Object { $_ -is [System.Collections.IDictionary] -and [string]$_['ref'] -ceq "refs/heads/$Branch" })
    if (-not $exact.Count) { return $null }
    $sha = [string]$exact[0]['object']['sha']
    if ($sha -cnotmatch '^[0-9a-f]{40}$') { throw "Not known: GitHub gave no commit for the branch $Branch." }
    $sha
}

function Add-SfCoordinatorComment {
    <# Posts one comment on one issue. Returns the comment as GitHub gives it (its id and time). #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue, [Parameter(Mandatory)][string]$Body)
    $comment = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues/$Issue/comments" -Body @{ body = $Body }
    if ($comment -isnot [System.Collections.IDictionary] -or ($comment['id'] -isnot [long] -and $comment['id'] -isnot [int])) {
        throw 'Not known: GitHub gave no id for the comment it posted.'
    }
    $comment
}

function Set-SfCoordinatorStatusComment {
    <#
        Writes the one status comment of a job ticket: an edit in place when
        the job has one (CommentId), else a new comment, which it gives back.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue, [AllowNull()][object]$CommentId, [Parameter(Mandatory)][string]$Body)
    if ($null -ne $CommentId) {
        $null = Invoke-SfGitHubRest -Method PATCH -Path "repos/$Repository/issues/comments/$([long]$CommentId)" -Body @{ body = $Body }
    }
    else {
        # The new comment goes back to the caller: the run keeps its id.
        return (Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues/$Issue/comments" -Body @{ body = $Body })
    }
}

function Set-SfCoordinatorLabels {
    <#
        Adds labels to a job ticket, THEN removes labels from it: two calls,
        because the REST interface has no single call that adds and removes
        without replacing every label (which would lose a label another
        writer adds at the same moment). A run that stops between the two
        calls leaves the new state label beside the old one; the next run
        repairs that (Get-SfLabelRepair). A label that is already gone counts
        as removed (GitHub answers HTTP 404).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue, [string[]]$Add = @(), [string[]]$Remove = @())
    $toAdd = @($Add | Where-Object { $_ })
    if ($toAdd.Count) {
        $null = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues/$Issue/labels" -Body @{ labels = $toAdd }
    }
    foreach ($name in @($Remove | Where-Object { $_ })) {
        try { $null = Invoke-SfGitHubRest -Method DELETE -Path "repos/$Repository/issues/$Issue/labels/$([uri]::EscapeDataString($name))" }
        catch { if ($_.Exception.Message -notmatch 'HTTP 404') { throw } }
    }
}
