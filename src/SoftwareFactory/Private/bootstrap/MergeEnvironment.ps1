# The readiness line Merge environment (design section 5, The merge identity;
# section 13, The readiness check; the security pass of SF-MERGE-WORKFLOW-1).
# The key of the merge GitHub App lives only in the GitHub Actions environment
# factory-merge. The environment's deployment branch rule is the one thing
# that keeps the key from a run of a job branch that changes the merge
# workflow. Pure: no external call.

function Get-SfMergeEnvironmentName {
    <# The GitHub Actions environment of the merge job (factory-merge.yml says environment: factory-merge). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'factory-merge'
}

function Get-SfMergeKeySecretName {
    <# The secret of that environment that holds the key of the merge GitHub App. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'FACTORY_MERGE_KEY'
}

function Get-SfMergeEnvironmentLine {
    <#
        The readiness line Merge environment. -HasWorkflow: the target has
        the merge workflow. -State: the answers of Get-SfMergeEnvironmentState,
        or $null when that read threw or did not run.

        Passed with no read when the target has no merge workflow. Else the
        decision of Get-SfEnvironmentKeyDecision: Passed when ready, Missing
        with each reason, Not known otherwise, never Passed from a read that
        failed (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][bool]$HasWorkflow,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$State,
        [Parameter(Mandatory)][string]$DefaultBranch,
        [Parameter()][AllowNull()][object]$Private
    )
    $check = 'Merge environment'
    $envName = Get-SfMergeEnvironmentName
    $secret = Get-SfMergeKeySecretName
    if (-not $HasWorkflow) {
        return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "The target has no merge workflow $(Get-SfMergeWorkflowPath). It needs no environment $envName.")
    }
    $decision = Get-SfEnvironmentKeyDecision -State $State -DefaultBranch $DefaultBranch -Private $Private -EnvironmentName $envName -SecretName $secret -Holds 'key' -PrivateLimit 'There the merge workflow cannot get the key of the merge GitHub App.'
    switch ($decision.Result) {
        'ready' { return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "The environment $envName allows only the branch $DefaultBranch, and holds the secret $secret. The repository has no secret of that name. No sandbox run has measured yet that the branch rule keeps the secret from a run of another branch.") }
        'missing' { return (New-SfReadyLine -Check $check -Result 'Missing' -Detail ((@($decision.Reasons) -join ' ') + " The factory's docs/owner-actions.md, action 14, gives the steps.")) }
    }
    New-SfReadyLine -Check $check -Result 'Not known' -Detail (@($decision.Reasons) -join ' ')
}
