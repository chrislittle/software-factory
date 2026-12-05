# The GitHub calls of the test record (SF-TEST-RECORD-WRITER-1; design section
# 5, The test record, What writes it, and The test record step; CLAUDE.md hard
# rule 2). Every call goes through Invoke-SfGitHubRest.
#
# Sources, read 2026-12-05:
# - POST /repos/{owner}/{repo}/actions/workflows/{workflow_id}/dispatches,
#   with ref (a branch or tag name) and inputs; the answer holds the workflow
#   run id (docs.github.com/en/rest/actions/workflows). The boundary never
#   retries a POST that is not a label add (Test-SfGitHubCallRetrySafe), so
#   one ask sends one dispatch.
# - GET /repos/{owner}/{repo}/actions/workflows/{workflow_id}/runs, where the
#   workflow id can be the file name; the filters event and branch; each run
#   has display_title, status, conclusion and html_url
#   (docs.github.com/en/rest/actions/workflow-runs).
# - POST /repos/{owner}/{repo}/issues/{number}/comments, body field "body"
#   (docs.github.com/en/rest/issues/comments, read 2026-11-29 by
#   SF-COORDINATOR-1).
# Not measured: a dispatch and the list from the coordinator's hosts
# (SF-TEST-RECORD-SANDBOX-1).

function Read-SfTestRecordRuns {
    <#
        Every workflow_dispatch run of the test record workflow on -Branch
        (the default branch), every page. Each run as GitHub gives it. A
        failed read throws: the caller says Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Branch)
    # The merge proof's own paged read: every page, and the count held to
    # GitHub's total_count, so a partial read is never the whole list.
    $file = Get-SfTestRecordWorkflowFile
    , (Get-SfMergeProofList -Path "repos/$Repository/actions/workflows/$file/runs" -Query @{ event = 'workflow_dispatch'; branch = $Branch; per_page = 100 } -ItemField workflow_runs)
}

function Send-SfTestRecordDispatch {
    <#
        Asks GitHub for one run of the test record workflow on -Branch (the
        default branch), for one job ticket and one head commit. The POST is
        sent once: an error after GitHub took it is never sent again in this
        run (design section 14.1). The next coordinator run finds the run in
        the list, by its name.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Branch,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$HeadCommit
    )
    $file = Get-SfTestRecordWorkflowFile
    Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/actions/workflows/$file/dispatches" -Body @{ ref = $Branch; inputs = @{ job = [string]$Job; head = $HeadCommit } }
}

function Add-SfTestRecordComment {
    <#
        Posts the test record comment on the job ticket, once. The post job
        of the test record workflow calls it, with the token of the test
        record GitHub App (design section 5, The test record, The identity).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue, [Parameter(Mandatory)][string]$Body)
    Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/issues/$Issue/comments" -Body @{ body = $Body }
}
