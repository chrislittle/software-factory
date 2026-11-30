# The writes of the merge command (SF-MERGE-COMMAND-1; design section 5, Who
# makes the merge call). CLAUDE.md hard rule 2: every call here leaves the
# process, so it lives in the boundary folder.
#
# THE MERGE CALL IS HERE AND NOWHERE ELSE. Invoke-SfGitHubRest
# (GitHubRest.ps1) has no PUT. Invoke-SfGitHubMergeCall is the one function
# that names PUT, and it can reach one path only, the merge of one pull
# request, with the commit id the guard allowed as a required field. It sends
# it through Invoke-SfGitHubCall, the one place that runs gh, which never
# retries it (SF-RETRY-1). tests/unit/MergeCommand.Tests.ps1 fails when PUT,
# in any case, appears anywhere else in src/.
#
# A POST can also merge: GitHub's REST reference has "Merge a branch",
# POST /repos/{owner}/{repo}/merges, with base and head (a branch name or a
# commit SHA1), answering 201 with the merge commit
# (docs.github.com/en/rest/branches/branches#merge-a-branch, read
# 2026-11-29). The factory never sends it: the same test file fails on any
# merges path in the code of src/.
#
# The two issue writes the merge command needs that GET and POST cannot make
# (the removal of one label, the edit of one status comment) are here too, each
# fixed to its own path shape. SF-MERGE-COMMAND-WRITERS-1 moves them to the
# coordinator's writers when SF-COORDINATOR-1 merges.
#
# Facts about the merge call, from the GitHub REST documentation "Merge a pull
# request" (docs.github.com/en/rest/pulls/pulls, read 2026-11-29):
# PUT /repos/{owner}/{repo}/pulls/{pull_number}/merge; body field sha: "SHA
# that pull request head must match to allow merge"; 200 "if merge was
# successful", with sha, merged and message; 405 "if merge cannot be
# performed"; 409 "if sha was provided and pull request head did not match".
# Measured in factory-sandbox on 2026-11-29 (SF-ROUTINE-PROBES-1): a merge at
# a named commit works, and a moved head gives HTTP 409.
# Every call here goes through Invoke-SfGitHubCall (GitHubRest.ps1), which
# reads what gh gives (ConvertFrom-SfGhAnswer).

function Invoke-SfGitHubMergeCall {
    <#
    .SYNOPSIS
        The merge call: merges one pull request at the commit the guard allowed.
    .DESCRIPTION
        Sends PUT repos/<owner>/<repo>/pulls/<n>/merge with the body field sha.
        GitHub merges only when the pull request's head is that commit, so a
        push after the guard's check makes GitHub refuse (HTTP 409).

        It never throws for an answer GitHub gave. It gives Outcome:
        - merged: GitHub answered with merged true;
        - refused: GitHub answered HTTP 405 or 409, which the documentation
          says it gives when it does not merge;
        - not-known: any other answer, or no answer. The merge may have
          happened (a call can time out after GitHub took it), so the caller
          reads the pull request again and never sends a second call blind.
        Status is the HTTP status gh named, or $null.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$PullRequest,
        # The commit id the guard allowed. Required: a merge call with no sha
        # would merge whatever the head is at that moment (hard rule 12).
        [Parameter(Mandatory)][ValidateScript({ $_ -cmatch '^[0-9a-f]{40}$' })][string]$Commit
    )
    # Through the one call (SF-RETRY-1): it is a write, so it keeps 1 second
    # after the last write, and PUT is not on the safe list, so it is made
    # once and never retried (design section 14.1).
    try {
        $answer = Invoke-SfGitHubCall -Method 'PUT' -Path "repos/$Repository/pulls/$PullRequest/merge" -Body ([ordered]@{ sha = $Commit })
    }
    catch {
        return [pscustomobject]@{ Outcome = 'not-known'; Status = $null; MergeCommit = $null; Said = $_.Exception.Message }
    }
    if (-not $answer.Ok) {
        $outcome = if ($answer.Status -in 405, 409) { 'refused' } else { 'not-known' }
        return [pscustomobject]@{ Outcome = $outcome; Status = $answer.Status; MergeCommit = $null; Said = $answer.Said }
    }
    $parsed = $null
    try { $parsed = ConvertFrom-Json -InputObject $answer.Text -AsHashtable -ErrorAction Stop } catch { $parsed = $null }
    if ($parsed -is [System.Collections.IDictionary] -and $parsed['merged'] -is [bool] -and $parsed['merged'] -and
        $parsed['sha'] -is [string] -and $parsed['sha'] -cmatch '^[0-9a-f]{40}$') {
        return [pscustomobject]@{ Outcome = 'merged'; Status = 200; MergeCommit = $parsed['sha']; Said = $answer.Said }
    }
    [pscustomobject]@{ Outcome = 'not-known'; Status = $answer.Status; MergeCommit = $null; Said = $answer.Said }
}

function Add-SfJobLabel {
    <#
        Adds labels to one job ticket: POST issues/<n>/labels, which adds to
        the labels the issue has (GitHub REST documentation, issues/labels,
        read 2026-11-29). A failed call throws.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$Issue,
        [Parameter(Mandatory)][string[]]$Name
    )
    $null = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues/$Issue/labels" -Body @{ labels = @($Name) }
}

function Get-SfCommitParent {
    <#
        The parents of one commit, as commit ids (SF-READY-PROOF-1): GET
        repos/<o>/<r>/commits/<sha>, field parents, each with sha (GitHub
        REST "Get a commit", docs.github.com/en/rest/commits/commits, read
        2026-11-29; the page does not give the order of the parents). A read
        only. A failed call, or an answer with no list of full commit ids,
        throws: the caller says Not known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateScript({ $_ -cmatch '^[0-9a-f]{40}$' })][string]$Commit
    )
    $answer = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/commits/$Commit"
    # A plain assignment, never $parents = if (...): an if unrolls a list of
    # one parent (a squash merge) to the parent, which is not a list.
    $parents = $null
    if ($answer -is [System.Collections.IDictionary]) { $parents = $answer['parents'] }
    if ($parents -isnot [System.Collections.IList] -or -not $parents.Count) { throw "GitHub gave no parents for commit $Commit." }
    # Every parent is checked before any is given, so a bad one gives none.
    $ids = foreach ($parent in $parents) {
        $sha = if ($parent -is [System.Collections.IDictionary]) { $parent['sha'] } else { $null }
        if ($sha -isnot [string] -or $sha -cnotmatch '^[0-9a-f]{40}$') { throw "GitHub gave parents for commit $Commit that are not commit ids." }
        $sha
    }
    # One string for each parent, through the pipeline: the caller collects them with @().
    $ids
}

function Remove-SfJobLabel {
    <#
        Removes one label from one job ticket: DELETE
        issues/<n>/labels/<name>. GitHub answers HTTP 404 when the issue does
        not have the label (GitHub REST documentation, issues/labels, read
        2026-11-29): that counts as removed. Any other failure throws.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$Issue,
        # A factory label name: one path part, never . or ..
        [Parameter(Mandatory)][ValidateScript({ $_ -cmatch '^[a-z0-9][a-z0-9:-]*$' })][string]$Name
    )
    $path = "repos/$Repository/issues/$Issue/labels/$([uri]::EscapeDataString($Name))"
    # Through the one call: a label removal is on the safe list, so a 5xx is
    # retried, and a 404 after a retry means the first call removed it.
    $answer = Invoke-SfGitHubCall -Method DELETE -Path $path
    if ($answer.Ok -or $answer.Status -eq 404) { return }
    if ($answer.Status) { throw "GitHub answered HTTP $($answer.Status) for DELETE $path." }
    throw "GitHub did not answer DELETE ${path}: $($answer.Said)"
}

function Set-SfJobStatusCommentBody {
    <#
        Writes a new body into one existing comment (the job's status
        comment): PATCH issues/comments/<id>, body field body (GitHub REST
        documentation, issues/comments, read 2026-11-29). A failed call
        throws.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$CommentId,
        [Parameter(Mandatory)][string]$Body
    )
    # Through the general call, which retries a comment edit (SF-RETRY-1).
    $null = Invoke-SfGitHubRest -Method PATCH -Path "repos/$Repository/issues/comments/$CommentId" -Body ([ordered]@{ body = $Body })
}
