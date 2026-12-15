# The workflow that starts the Copilot cloud agent (design section 7, How the
# Copilot cloud agent starts; SF-COPILOT-AGENT-START-NO-PC-1). The text is the
# template Templates/bootstrap/factory-copilot-start.yml, with the start label
# of the module filled in, so the label is written in one place. The target
# keeps it as .github/workflows/factory-copilot-start.yml. The bootstrap does
# not write it yet (SF-COPILOT-AGENT-START-BOOTSTRAP-1). When it does, it
# writes it only when Test-SfCopilotStartWorkflowAllowed says yes: the token
# lives only in the environment factory-copilot-start, whose branch rule
# allows only the default branch (the security pass of review round 1 of
# SF-COPILOT-AGENT-START-NO-PC-1). Pure: no external call.

function Get-SfCopilotStartWorkflowText {
    <#
        The workflow text, with LF line ends, and the label of
        Get-SfCopilotAgentStartLabel in the condition of its job.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $text = (Get-SfBootstrapTemplateText -Name 'factory-copilot-start.yml') -replace "`r`n", "`n"
    $placeholder = "'<start-label>'"
    if (([regex]::Matches($text, [regex]::Escape($placeholder))).Count -ne 1) { throw 'The Copilot start workflow template has no one place for the start label.' }
    $text.Replace($placeholder, "'$(Get-SfCopilotAgentStartLabel)'")
}

function Get-SfCopilotStartEnvironmentName {
    <# The GitHub Actions environment that holds the token of the Copilot start. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'factory-copilot-start'
}

function Get-SfCopilotStartEnvironmentDecision {
    <#
    .SYNOPSIS
        Says if the target keeps the token of the Copilot start where only a
        run of the default branch can get it: ready, missing or not-known.
    .DESCRIPTION
        Any account with write access can read a repository secret (design
        section 14.5). A model worker can push a workflow to its own branch.
        So the token lives only in the environment factory-copilot-start, and
        the environment allows only the default branch.

        -State: the answers of Get-SfCopilotStartEnvironmentState, or $null
        when that read threw. -Private: the private field of the repository,
        or $null when it was not read.

        ready      the environment uses selected branches and tags, with one
                   rule: the default branch, of the type branch, with its
                   case; it holds the secret; and the repository has no
                   secret of that name.
        missing    GitHub answered, and one of those is not so. Reasons says
                   each one. A missing piece wins over a failed read: the
                   owner can act on it.
        not-known  a read failed, or the rules fill more than one page.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][System.Collections.IDictionary]$State,
        [Parameter(Mandatory)][string]$DefaultBranch,
        [Parameter()][AllowNull()][object]$Private
    )
    # The rule is shared with the merge environment (the security pass of
    # SF-MERGE-WORKFLOW-1): one rule, each with its own names and words.
    Get-SfEnvironmentKeyDecision -State $State -DefaultBranch $DefaultBranch -Private $Private -EnvironmentName (Get-SfCopilotStartEnvironmentName) -SecretName 'FACTORY_COPILOT_START_TOKEN' -Holds 'token' -PrivateLimit 'There the Copilot cloud agent cannot start with no PC.'
}

function Test-SfCopilotStartWorkflowAllowed {
    <#
        True only when the decision is ready. The bootstrap writes the
        workflow factory-copilot-start.yml only then
        (SF-COPILOT-AGENT-START-BOOTSTRAP-1): with no environment, the token
        would have to be a repository secret, which any account with write
        access can read.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Decision)
    [bool]($null -ne $Decision -and [string]$Decision.Result -ceq 'ready')
}

function Get-SfCopilotStartLine {
    <#
        The readiness line Copilot start (design section 13): Passed when the
        Copilot cloud agent is off, or when the environment is ready;
        Missing with each reason; Not known when the registry or a read
        failed (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$State,
        [Parameter(Mandatory)][string]$DefaultBranch,
        [Parameter()][AllowNull()][object]$Private
    )
    $check = 'Copilot start'
    if ($null -eq $Registry) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail 'The registry was not read.') }
    $on = @($Registry['workTypes'] | Where-Object { $_['on'] -eq $true -and (Test-SfCopilotAgentWorkType -Entry $_) })
    if (-not $on.Count) { return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "The Copilot cloud agent is off. The target needs no environment $(Get-SfCopilotStartEnvironmentName).") }
    $decision = Get-SfCopilotStartEnvironmentDecision -State $State -DefaultBranch $DefaultBranch -Private $Private
    $envName = Get-SfCopilotStartEnvironmentName
    switch ($decision.Result) {
        'ready' { return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "The environment $envName allows only the branch $DefaultBranch, and holds the secret FACTORY_COPILOT_START_TOKEN. The repository has no secret of that name. No sandbox run has measured yet that the branch rule keeps the secret from a run of another branch.") }
        'missing' { return (New-SfReadyLine -Check $check -Result 'Missing' -Detail ((@($decision.Reasons) -join ' ') + " Until then, the factory does not write the workflow factory-copilot-start.yml, and the Copilot cloud agent does not start with no PC. The factory's docs/owner-actions.md, action 17, gives the steps.")) }
    }
    New-SfReadyLine -Check $check -Result 'Not known' -Detail (@($decision.Reasons) -join ' ')
}
