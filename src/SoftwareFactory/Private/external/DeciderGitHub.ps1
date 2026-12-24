# The GitHub calls of the question to the decider (SF-DECIDER-FIRE-1; design
# section 6, How the coordinator asks the decider; CLAUDE.md hard rule 2).
# Every call goes through Invoke-SfGitHubRest. The question record itself is
# a comment: Add-SfCoordinatorComment posts it.
#
# The two endpoints are those of the test record run, with their sources and
# dates in TestRecordGitHub.ps1.
# Not measured (SF-DECIDER-WORKFLOW-1): the display_title of a run whose
# run-name has inputs, how fast GitHub lists a new run, and that both calls
# answer HTTP 404 for a workflow file that is not in the repository.

function Read-SfDeciderWorkflowRuns {
    <#
        Every workflow_dispatch run of the decider workflow on -Branch (the
        default branch), every page: Found $true and Runs. Found is $false
        when GitHub answers HTTP 404. Any other failure, and a partial read,
        throws: the caller says Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Branch)
    $file = Get-SfDeciderWorkflowFile
    try {
        # A plain assignment keeps the list a list.
        $runs = Get-SfMergeProofList -Path "repos/$Repository/actions/workflows/$file/runs" -Query @{ event = 'workflow_dispatch'; branch = $Branch; per_page = 100 } -ItemField workflow_runs
    }
    catch {
        if ($_.Exception.Message -cmatch '^GitHub answered HTTP 404 ') { return [pscustomobject]@{ Found = $false; Runs = @() } }
        throw
    }
    [pscustomobject]@{ Found = $true; Runs = $runs }
}

function Send-SfDeciderDispatch {
    <#
        Asks GitHub for one run of the decider workflow on -Branch (the
        default branch), for one job ticket and one question record. The POST
        is sent once and never retried (design section 14.1): a later
        coordinator run finds the run by its name (Get-SfDeciderRunName).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Branch,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$Job,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$Question
    )
    $file = Get-SfDeciderWorkflowFile
    Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/actions/workflows/$file/dispatches" -Body @{ ref = $Branch; inputs = @{ job = [string]$Job; question = [string]$Question } }
}
