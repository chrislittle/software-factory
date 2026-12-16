# Intake's reads and its one new write on GitHub (design section 4, Intake;
# SF-INTAKE-1; CLAUDE.md hard rule 2). Every call goes through
# Invoke-SfGitHubRest. A failed call throws: the caller says Not known and
# makes no job ticket (hard rule 13).
#
# Sources, read 2026-12-16 (docs.github.com/en/rest: issues/issues,
# repos/contents):
# - GET /repos/{owner}/{repo}/issues: state is open, closed or all; the
#   "Issues" endpoints "may return both issues and pull requests", and a pull
#   request has the pull_request key.
# - POST /repos/{owner}/{repo}/issues: labels are "Labels to associate with
#   this issue"; "Only users with push access can set labels for new issues.
#   Labels are silently dropped otherwise." The answer is 201 Created.
# - GET /repos/{owner}/{repo}/contents/{path} on a folder gives "an array of
#   objects, one object for each item in the directory", and "This API has
#   an upper limit of 1,000 files for a directory."
# Not verified until the sandbox run (SF-INTAKE-SANDBOX-1): that the issue
# list shows a new issue at once, and whether GITHUB_TOKEN of the coordinator
# workflow keeps the labels of a new issue.

function Read-SfIntakeBacklogFolder {
    <#
        The entries of the folder docs/backlog on one branch: @{ found =
        $true; entries }, or @{ found = $false } when GitHub answers HTTP
        404 (the folder is not there). Any other failure, or an answer that
        is not a list, throws.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Ref)
    try { $answer = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/contents/docs/backlog" -Query @{ ref = $Ref } }
    catch {
        if ($_.Exception.Message -match 'HTTP 404 ') { return @{ found = $false } }
        throw
    }
    # The answer of Invoke-SfGitHubRest is unrolled: a folder of one entry
    # comes as that entry. So each entry is checked: an entry of the folder
    # has the path docs/backlog/<its name>.
    $entries = @($answer | Where-Object { $null -ne $_ })
    foreach ($e in $entries) {
        if ($e -isnot [System.Collections.IDictionary] -or $e['name'] -isnot [string] -or $e['path'] -cne "docs/backlog/$($e['name'])") {
            throw 'Not known: GitHub did not give the folder docs/backlog as a list of its entries.'
        }
    }
    @{ found = $true; entries = $entries }
}

function Read-SfIntakeIssues {
    <# Every issue of the target, open and closed, every page. GitHub lists pull requests here too. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository)
    , @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/issues" -Query @{ state = 'all'; per_page = '100' } -Paginate)
}

function New-SfIntakeJobTicket {
    <#
        Makes one job ticket: POST /repos/{owner}/{repo}/issues with title,
        body and labels. Invoke-SfGitHubCall never retries this POST
        (Test-SfGitHubCallRetrySafe): an error after it can come after GitHub
        made the issue, so the next run reads the issues before it acts
        again. An answer with no number throws as Not known.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$Body,
        [Parameter(Mandatory)][string[]]$Labels
    )
    $issue = Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues" -Body @{ title = $Title; body = $Body; labels = @($Labels) }
    if ($issue -isnot [System.Collections.IDictionary] -or ($issue['number'] -isnot [long] -and $issue['number'] -isnot [int])) {
        throw 'Not known: GitHub gave no number for the job ticket it made.'
    }
    $issue
}
