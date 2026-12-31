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
#
# Set-SfCoordinatorLabels and Set-SfCoordinatorStatusComment are the
# factory's one label writer and one status comment writer: the merge command
# (Invoke-SfJobMerge) and the owner action of Start-SfApp use them too
# (SF-MERGE-COMMAND-WRITERS-1). tests/unit/MergeCommand.Tests.ps1 fails when
# another file of the module edits a comment, removes a label or adds one.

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

function Read-SfCoordinatorBranchPullRequests {
    <#
        Every pull request from one branch of the target, open or not, every
        page (SF-STEP-INPUT-1). GET /repos/{owner}/{repo}/pulls with
        head=<owner>:<branch> and state=all
        (docs.github.com/en/rest/pulls/pulls, read 2026-11-29: "head" filters
        by "user or organization name and branch name"). Each item has
        number, state, merged_at, head (ref, sha), base (ref, repo with
        default_branch) and html_url. Select-SfJobPullRequest picks the job's.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Branch)
    $owner = $Repository.Split('/')[0]
    , @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/pulls" -Query @{ head = "${owner}:$Branch"; state = 'all'; per_page = '100' } -Paginate)
}

function Read-SfCoordinatorCiResultRuns {
    <#
        The CI result read of one commit, by the merge proof's own reads
        (SF-CI-RESULT-READ-1; design section 5, How the factory reads CI
        result): @{ workflowRuns; runJobs }. workflowRuns is every workflow
        run of the commit, GET /repos/{owner}/{repo}/actions/runs with
        head_sha; runJobs is the jobs of the newest attempt of each run, by
        run id (Get-SfMergeProofRunJobs). Every list is read to its last
        page, with the count checked against GitHub's total_count
        (Get-SfMergeProofList; SF-STEP-INPUT-1). A failed read throws: a
        part is never the whole. The check runs of a commit are not read:
        GitHub refuses them to a fine-grained personal access token.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit)
    $workflowRuns = Get-SfMergeProofList -Path "repos/$Repository/actions/runs" -Query @{ head_sha = $Commit; per_page = 100 } -ItemField workflow_runs
    $runJobs = Get-SfMergeProofRunJobs -Repository $Repository -WorkflowRuns $workflowRuns
    @{ workflowRuns = $workflowRuns; runJobs = $runJobs }
}

function Read-SfCoordinatorMainCompare {
    <#
        Main's head and GitHub's compare of it with one commit, for "main
        merged in" (Get-SfMainMergedIn; SF-STEP-INPUT-1). The same two reads
        the merge proof makes: GET /repos/{owner}/{repo}/branches/{branch}
        and GET /repos/{owner}/{repo}/compare/{base}...{head}
        (docs.github.com/en/rest/commits/commits, read 2026-11-29). Returns
        MainBranch and Compare as GitHub gives them; a failed read throws.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Base, [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Head)
    $branch = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/branches/$(ConvertTo-SfRestPath $Base)"
    $main = if ($branch -is [System.Collections.IDictionary] -and $branch['commit'] -is [System.Collections.IDictionary]) { [string]$branch['commit']['sha'] } else { '' }
    if ($main -cnotmatch '^[0-9a-f]{40}$') { return [pscustomobject]@{ MainBranch = $branch; Compare = $null } }
    $compare = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/compare/$main...$Head"
    [pscustomobject]@{ MainBranch = $branch; Compare = $compare }
}

function Read-SfCoordinatorCompare {
    <#
        GitHub's compare of two commits, for the changed files that a review
        report must name (SF-REVIEW-READS-ALL-1). GET
        /repos/{owner}/{repo}/compare/{base}...{head}
        (docs.github.com/en/rest/commits/commits, read 2026-11-29), the diff
        from the merge base, as `git diff <base>...<head>`. A failed read
        throws. ConvertTo-SfReviewChangedFile says if the list is complete.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Base, [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Head)
    Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/compare/$Base...$Head"
}

function Read-SfCoordinatorDefaultBranch {
    <#
        The name of the target's default branch, read fresh from GitHub
        (GET /repos/{owner}/{repo}, default_branch). A failed read, or an
        answer with no name, throws: the caller opens no pull request.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository)
    $repo = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository"
    $branch = if ($repo -is [System.Collections.IDictionary] -and $repo['default_branch'] -is [string]) { $repo['default_branch'] } else { '' }
    if (-not $branch) { throw "Not known: GitHub gave no default branch for $Repository." }
    $branch
}

function New-SfCoordinatorPullRequest {
    <#
        Opens one pull request from a branch of the target to its base
        (SF-COORDINATOR-2). POST /repos/{owner}/{repo}/pulls with title,
        head, base and body (docs.github.com/en/rest/pulls/pulls#create-a-pull-request,
        read 2026-11-29: head is "The name of the branch where your changes
        are implemented"; 201 is created, 422 is validation failed). The call
        needs the repository permission Pull requests, write (the permission
        data of GitHub's pages in the public github/docs repository, read
        2026-12-28).

        The path is exactly repos/<owner>/<repo>/pulls, one line of the list
        of calls (Get-SfGitHubWriteShape). Invoke-SfGitHubCall never
        retries this POST (Test-SfGitHubCallRetrySafe; design section 14.1):
        an error after it can come after GitHub opened the pull request, so
        the caller reads the list of pull requests before it acts again.
        An answer with no number throws as Not known.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Branch,
        [Parameter(Mandatory)][string]$Base,
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$Body
    )
    $pr = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/pulls" -Body @{ title = $Title; head = $Branch; base = $Base; body = $Body }
    if ($pr -isnot [System.Collections.IDictionary] -or ($pr['number'] -isnot [long] -and $pr['number'] -isnot [int])) {
        throw 'Not known: GitHub gave no number for the pull request it opened.'
    }
    $pr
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
        writer adds at the same moment). Each removal is a call of its own,
        and a state label (factory:) goes last, whatever order the caller
        gives (SF-LABEL-REPAIR-PARTIAL-1). So a run that stops at any call
        before the last leaves the new state label beside the old one, and
        the next run repairs that (Get-SfLabelRepair). A label that is
        already gone counts as removed (GitHub answers HTTP 404).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue, [string[]]$Add = @(), [string[]]$Remove = @())
    $toAdd = @($Add | Where-Object { $_ })
    if ($toAdd.Count) {
        $null = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues/$Issue/labels" -Body @{ labels = $toAdd }
    }
    $toRemove = @($Remove | Where-Object { $_ })
    foreach ($name in @(@($toRemove | Where-Object { $_ -cnotlike 'factory:*' }) + @($toRemove | Where-Object { $_ -clike 'factory:*' }))) {
        try { $null = Invoke-SfGitHubRest -Method DELETE -Path "repos/$Repository/issues/$Issue/labels/$([uri]::EscapeDataString($name))" }
        catch { if ($_.Exception.Message -notmatch 'HTTP 404') { throw } }
    }
}
