function Test-SfFactoryReady {
    <#
    .SYNOPSIS
        Reads one target repository and says, for each thing the factory
        needs there, Passed, Missing or Not known.
    .DESCRIPTION
        SF-INSTALL-NOVICE-1 (design section 13). The things: the factory
        labels, the settings file, the work-type registry, the control issue,
        the CI result job, the branch protection of the default branch, the
        coordinator (chosen, built, and its settings), the start, status and
        stop script of each work type that is on (SF-WORKTYPE-SCRIPTS-1), the
        reviewer identity, the reviewer source: whether the place of each
        reviewer that is on matches its trusted source
        (SF-REVIEWER-SOURCE-MATCH-1), the decider identity
        (SF-DECIDER-SOURCE-1), and
        the merge identity: whether GitHub lets only
        the factory's merge GitHub App change the default branch
        (SF-MERGE-IDENTITY-BYPASS-1), and the worker admin rights: whether
        the account that gh uses on this PC has admin rights on the target
        (SF-WORKER-ADMIN-TOKEN-1), and the Copilot start: whether the token
        of the Copilot cloud agent lives only in the environment
        factory-copilot-start, which allows only the default branch
        (SF-COPILOT-AGENT-START-NO-PC-1), and the comment limit: whether
        GitHub lets only collaborators comment in a public target, and when
        that limit ends (SF-STRANGER-RUNS-1).

        It only reads, through the boundary: the same reads as the bootstrap
        (Read-SfBootstrapTarget), the branch protection, the control issue
        the settings name, and the Actions settings of the target
        (Get-SfWorkerAdminState). It writes nothing to GitHub. A read that
        failed is Not known, never Missing (CLAUDE.md hard rule 13).
    .OUTPUTS
        One object for each thing: Check, Result (Passed, Missing or Not
        known) and Detail (one plain sentence).
    .EXAMPLE
        Test-SfFactoryReady -Repository contoso/app
    #>
    [CmdletBinding()]
    [OutputType('SoftwareFactory.ReadyLine')]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository
    )

    $target = $null
    $readError = ''
    try { $target = Read-SfBootstrapTarget -Repository $Repository }
    catch { $readError = $_.Exception.Message }
    if (-not $target) { return (Get-SfFactoryReadiness -Target $null -ReadError $readError) }

    $protection = $null
    try { $protection = Get-SfBranchProtectionState -Repository $Repository -Branch ([string]$target['defaultBranch']) }
    catch { $protection = @{ State = 'not-known'; Reason = "GitHub did not answer. $($_.Exception.Message)" } }

    # The control issue the settings name, when the settings can be read.
    $controlState = $null
    $settingsText = $target['files']['.factory/settings.json']
    if ($settingsText) {
        $number = $null
        try { $number = (Read-SfTargetSettings -Json ([string]$settingsText)).controlIssue } catch { $number = $null }
        if ($null -ne $number) { $controlState = Get-SfIssueState -Repository $Repository -Number ([long]$number) }
    }
    # SF-WORKER-ADMIN-TOKEN-1: whether the account that gh uses here has
    # admin rights on the target. A read that throws is Not known.
    $workerAdmin = $null
    try { $workerAdmin = Get-SfWorkerAdminState -Repository $Repository }
    catch { $workerAdmin = @{ State = 'not-known'; Reason = "GitHub did not answer. $($_.Exception.Message)" } }
    # SF-COPILOT-AGENT-START-NO-PC-1 (security pass): the environment that
    # holds the token of the Copilot start, read only when the registry has
    # the Copilot cloud agent on. A read that throws is Not known.
    $copilotStart = $null
    $copilotOn = $false
    try {
        $reg = ConvertFrom-SfWorkTypeRegistry -Json ([string]$target['files']['.factory/work-types.json'])
        # The one rule the line and the bootstrap use (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
        if ($reg.Result -eq 'ok') { $copilotOn = Test-SfCopilotAgentOn -Registry $reg.Registry }
    }
    catch { $copilotOn = $false }
    if ($copilotOn) {
        try { $copilotStart = Get-SfCopilotStartEnvironmentState -Repository $Repository }
        catch { $copilotStart = $null }
    }
    # The security pass of SF-MERGE-WORKFLOW-1: the environment that holds
    # the key of the merge GitHub App, read only when the target has the
    # merge workflow. A read that throws is Not known.
    $mergeEnvironment = $null
    if (@($target['paths']) -ccontains (Get-SfMergeWorkflowPath)) {
        try { $mergeEnvironment = Get-SfMergeEnvironmentState -Repository $Repository }
        catch { $mergeEnvironment = $null }
    }
    # SF-STRANGER-RUNS-1: the limit on comments, read only for a public
    # target. A read that throws is Not known.
    $commentLimit = $null
    if ($target['private'] -is [bool] -and -not $target['private']) {
        try { $commentLimit = Get-SfCommentLimitState -Repository $Repository }
        catch { $commentLimit = $null }
    }
    Get-SfFactoryReadiness -Target $target -Protection $protection -ControlIssueState $controlState -WorkerAdmin $workerAdmin -CopilotStart $copilotStart -MergeEnvironment $mergeEnvironment -CommentLimit $commentLimit
}
