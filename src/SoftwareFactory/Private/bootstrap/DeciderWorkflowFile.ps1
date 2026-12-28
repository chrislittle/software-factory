# The decider workflow file in the target (SF-DECIDER-WORKFLOW-1; design section
# 5, The two jobs of the decider workflow, and section 14.5). The text is the
# template Templates/bootstrap/factory-decider.yml, with no change. Pure: no
# external call.

function Get-SfDeciderWorkflowText {
    <# The decider workflow text, with LF line ends. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    (Get-SfBootstrapTemplateText -Name 'factory-decider.yml') -replace "`r`n", "`n"
}

function Get-SfDeciderWorkflowPlan {
    <#
    .SYNOPSIS
        What the bootstrap does with the decider workflow.
    .DESCRIPTION
        State:
        - off: the registry entry decider-workflow is not on. No sentence.
        - refused: the target is private, or its visibility is Not known, or
          it does not get the module copy of this factory commit. Sentence
          says why.
        - add: File is the workflow, for the pull request.
        - same: the target has the text of the template. While the owner did
          not accept the work type, Sentence says what is left. With the work
          type accepted, there is no sentence: the bootstrap knows of nothing
          that is left, and it cannot see a secret, so it says nothing about
          one. The first question that gets no answer says so on the job ticket.
        - differs: the target has another text, or only a file whose name
          differs in capital letters. The bootstrap never changes it.
        Sentence is for Your actions.

        The rule is "on", not Test-SfWorkTypeUsable, as for the Copilot start
        (Test-SfCopilotAgentOn): the workflow must be in place before the owner
        can prove it and accept it. The workflow gives no work by itself: the
        coordinator asks, and a run answers, only when the entry is usable
        (Test-SfDeciderWorkflowOn).

        The template runs on a GitHub-hosted runner, and that is right only on
        a public target (design section 5, Where the decider workflow runs).
        No setting names the owner's builder-only pool yet
        (SF-SETTINGS-BUILDER-RUNNER-1, SF-DECIDER-PRIVATE-POOL-1).

        -CopyState: the State of Get-SfModuleCopyPlan, or $null when the
        target gets no module copy (SF-MERGE-WORKFLOW-COPY-1). The workflow
        runs the cmdlets of this factory commit, so an older or changed copy
        is not enough.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        [Parameter(Mandatory)][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][object]$CopyState
    )
    $path = Get-SfDeciderWorkflowPath
    $result = { param($state, $sentence, $file) [pscustomobject]@{ State = $state; Sentence = $sentence; File = $file } }
    $entry = @(if ($null -ne $Registry) { $Registry['workTypes'] | Where-Object { $_['key'] -ceq 'decider-workflow' -and $_['on'] -eq $true } })
    if (-not $entry.Count) { return (& $result 'off' $null $null) }
    if ($Target['private'] -isnot [bool] -or $Target['private']) {
        $why = if ($Target['private'] -is [bool]) { 'The target is private.' } else { 'Not known: the bootstrap could not read if the target is private.' }
        return (& $result 'refused' "$why The bootstrap does not write the decider workflow. On a private target it must run on your builder-only pool of runners, and no setting names that pool yet. Each new job waits for you." $null)
    }
    if ([string]$CopyState -cnotin 'add', 'current', 'update') {
        return (& $result 'refused' 'The bootstrap does not write the decider workflow: the target does not get the module copy of this factory commit in .factory/module/. Each new job waits for you.' $null)
    }
    $text = Get-SfDeciderWorkflowText
    $there = Find-SfTargetPath -Paths $Target['paths'] -Path $path
    if ($there.OtherCase) { return (& $result 'differs' $there.OtherCase $null) }
    if ($there.Found -and [string]$Target['files'][$path] -cne $text) {
        return (& $result 'differs' "$path is not the factory's decider workflow. The bootstrap does not change it. Compare it with the template of the factory." $null)
    }
    $accepted = Test-SfDeciderWorkflowOn -Registry $Registry
    $left = if ($accepted) { $null }
    else {
        @(
            "The target has the decider workflow $path. The coordinator does not start it until you do action 16 of the factory's docs/owner-actions.md."
            'It then uses your Claude plan or Claude API credit, and the factory does not count that use.'
            'As the last step, set ownerAcceptsUnproven to true for decider-workflow in .factory/work-types.json.'
        ) -join ' '
    }
    $go = @(
        "The target gets the decider workflow $path. It starts no model until you do action 16 of the factory's docs/owner-actions.md."
        'It uses your Claude plan or Claude API credit, and the factory does not count that use.'
        if (-not $accepted) { 'Then set ownerAcceptsUnproven to true for decider-workflow in .factory/work-types.json.' }
    ) -join ' '
    if ($there.Found) { return (& $result 'same' $left $null) }
    & $result 'add' $go ([pscustomobject]@{ path = $path; text = $text; change = 'add' })
}
