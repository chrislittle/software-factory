# The writes of the merge command (SF-MERGE-COMMAND-1; design section 5, Who
# makes the merge call). CLAUDE.md hard rule 2: every call here leaves the
# process, so it lives in the boundary folder.
#
# THE MERGE CALL IS HERE AND NOWHERE ELSE. Invoke-SfGitHubRest
# (GitHubRest.ps1) sends GET and POST only: the general call has no PUT.
# Invoke-SfGitHubMergeCall is the one function that sends PUT, and it can
# reach one path only, the merge of one pull request, with the commit id the
# guard allowed as a required field. tests/unit/MergeCommand.Tests.ps1 fails
# when PUT, in any case, appears anywhere else in src/.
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
# Facts about gh, from `gh api --help` (gh 2.98.0, read 2026-11-29):
# --method sets the method, --input <file> sends the body; a failed call
# writes the HTTP status to standard error (the form Invoke-SfGitHubRest
# reads).

function ConvertFrom-SfGhOutput {
    <#
        Splits what gh gave into its text, its error lines and the HTTP status
        it named (or $null). No call: the three writes below share it.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Lines)
    $out = @($Lines | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
    $errorLines = @($Lines | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() })
    $said = ($errorLines + @($out | ForEach-Object { [string]$_ })) -join ' '
    $status = [regex]::Match($said, 'HTTP (\d{3})').Groups[1].Value
    [pscustomobject]@{
        Text   = (@($out | ForEach-Object { [string]$_ }) -join "`n").Trim()
        Said   = $said
        Status = $(if ($status) { [int]$status } else { $null })
    }
}

function New-SfGhBodyFile {
    <# Writes one JSON body to a new temporary file and gives its absolute path. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Body)
    $bodyFile = Join-Path ([System.IO.Path]::GetTempPath()) ('sf-gh-body-' + [guid]::NewGuid().ToString('n') + '.json')
    [System.IO.File]::WriteAllText($bodyFile, (ConvertTo-Json -InputObject $Body -Depth 5 -Compress), [System.Text.UTF8Encoding]::new($false))
    $bodyFile
}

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
    $bodyFile = New-SfGhBodyFile -Body ([ordered]@{ sha = $Commit })
    try {
        $ghArgs = @('api', '--method', 'PUT', '-H', 'Accept: application/vnd.github+json', '-H', 'X-GitHub-Api-Version: 2022-11-28',
            '--input', $bodyFile, "repos/$Repository/pulls/$PullRequest/merge")
        $allLines = @(& gh @ghArgs 2>&1)
        $exitCode = $LASTEXITCODE
    }
    catch {
        return [pscustomobject]@{ Outcome = 'not-known'; Status = $null; MergeCommit = $null; Said = $_.Exception.Message }
    }
    finally {
        if (Test-Path -LiteralPath $bodyFile) { Remove-Item -LiteralPath $bodyFile -Force }
    }
    $answer = ConvertFrom-SfGhOutput -Lines $allLines
    if ($exitCode -ne 0) {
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
    $allLines = @(& gh api --method DELETE -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' $path 2>&1)
    if ($LASTEXITCODE -eq 0) { return }
    $answer = ConvertFrom-SfGhOutput -Lines $allLines
    if ($answer.Status -eq 404) { return }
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
    $path = "repos/$Repository/issues/comments/$CommentId"
    $bodyFile = New-SfGhBodyFile -Body ([ordered]@{ body = $Body })
    try {
        $allLines = @(& gh api --method PATCH -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' --input $bodyFile $path 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally {
        if (Test-Path -LiteralPath $bodyFile) { Remove-Item -LiteralPath $bodyFile -Force }
    }
    if ($exitCode -eq 0) { return }
    $answer = ConvertFrom-SfGhOutput -Lines $allLines
    if ($answer.Status) { throw "GitHub answered HTTP $($answer.Status) for PATCH $path." }
    throw "GitHub did not answer PATCH ${path}: $($answer.Said)"
}
