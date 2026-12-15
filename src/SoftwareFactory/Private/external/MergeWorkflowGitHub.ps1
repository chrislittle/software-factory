# The GitHub calls of the merge workflow (SF-MERGE-WORKFLOW-1; design section
# 5, The merge identity; CLAUDE.md hard rule 2). Every call goes through
# Invoke-SfGitHubRest. The rules are in Private/mergecommand/MergeWorkflow.ps1.
#
# Sources, read 2026-12-15:
# - POST /repos/{owner}/{repo}/actions/workflows/{workflow_id}/dispatches,
#   with ref ("The git reference for the workflow. The reference can be a
#   branch or tag name") and inputs, at most 25; the answer is 200 with
#   workflow_run_id, run_url and html_url
#   (docs.github.com/en/rest/actions/workflows). The boundary never retries
#   a POST that is not a label add (Test-SfGitHubCallRetrySafe), so one ask
#   sends one dispatch.
# - GET /repos/{owner}/{repo}/actions/runs with head_sha: the merge proof's
#   own read of the runs of main's head (Read-SfMergeProofAnswer).
# Not measured: the head_sha of a workflow_dispatch run, and the
# display_title of a run whose run-name has inputs (SF-MERGE-WORKFLOW-1,
# What it must prove).

function Read-SfMergeRuns {
    <#
        Every workflow run of one commit of the target (the head of the
        default branch), every page, with the count held to GitHub's
        total_count. The same read as the merge proof's mainWorkflowRuns.
        A failed or partial read throws: the caller says Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit)
    , (Get-SfMergeProofList -Path "repos/$Repository/actions/runs" -Query @{ head_sha = $Commit; per_page = 100 } -ItemField workflow_runs)
}

function Request-SfMergeWorkflowRun {
    <#
        Asks GitHub for one run of the merge workflow on -Branch (the default
        branch), for one job ticket, pull request and head commit. The POST
        is sent once: an error after GitHub took it is never sent again in
        this run (design section 14.1). The next ask finds the run in the
        list, by its name (Get-SfMergeRunName).
        It makes no merge call: the merge job does, after its own guard. So
        its verb is Request, not one of the verbs that the coordinator's
        no-merge gate (tests/unit/_NoMergeCallGate.ps1) takes as a merge
        function. The gate still reads its body, as it reads every function
        that the coordinator reaches.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Branch,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$Job,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$PullRequest,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit
    )
    $file = Get-SfMergeWorkflowFile
    Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/actions/workflows/$file/dispatches" -Body @{ ref = $Branch; inputs = @{ job = [string]$Job; 'pull-request' = [string]$PullRequest; commit = $Commit } }
}

function Read-SfJobIssueEvents {
    <#
        Every issue event of one job ticket, every page (GET
        repos/{owner}/{repo}/issues/{n}/events, the read of the control
        issue's events in Read-SfCoordinatorPause). The coordinator reads who
        last removed factory:needs-owner (Get-SfOwnerLabelRemovedTime). A
        failed read throws: the caller says Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Issue)
    , (Get-SfMergeProofList -Path "repos/$Repository/issues/$Issue/events" -Query @{ per_page = 100 })
}