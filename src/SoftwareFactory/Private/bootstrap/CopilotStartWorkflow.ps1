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
    $envName = Get-SfCopilotStartEnvironmentName
    $secret = 'FACTORY_COPILOT_START_TOKEN'
    $missing = [System.Collections.Generic.List[string]]::new()
    $unknown = [System.Collections.Generic.List[string]]::new()
    $status = { param($answer) if ($answer -is [System.Collections.IDictionary] -and $null -ne $answer['Status']) { [int]$answer['Status'] } else { 0 } }
    $setRule = "Set its deployment branches to Selected branches and tags, with only the branch $DefaultBranch."
    if ($null -eq $State) {
        $unknown.Add('Not known: GitHub did not answer the read of the environment.')
    }
    else {
        $environment = $State['Environment']
        switch (& $status $environment) {
            404 {
                $missing.Add("The target has no GitHub Actions environment $envName.")
                if ($Private -is [bool] -and $Private) {
                    $missing.Add('The target is private. On GitHub Free, a private repository has no environment secrets. There the Copilot cloud agent cannot start with no PC. A public target, or GitHub Pro, Team or Enterprise, has them.')
                }
            }
            200 {
                $rule = if ($environment['Body'] -is [System.Collections.IDictionary]) { $environment['Body']['deployment_branch_policy'] } else { $null }
                if ($rule -isnot [System.Collections.IDictionary]) { $missing.Add("The environment $envName lets every branch use it. $setRule") }
                elseif ($rule['protected_branches'] -eq $true -or $rule['custom_branch_policies'] -ne $true) { $missing.Add("The environment $envName lets every protected branch use it. $setRule") }
                else {
                    $policies = $State['Policies']
                    if ((& $status $policies) -ne 200 -or $policies['Body'] -isnot [System.Collections.IDictionary]) { $unknown.Add("Not known: GitHub did not answer the read of the branch rules of the environment $envName.") }
                    else {
                        $items = @(@($policies['Body']['branch_policies']) | Where-Object { $_ -is [System.Collections.IDictionary] })
                        $total = $policies['Body']['total_count']
                        if ($null -eq $total -or [long]$total -ne $items.Count) { $unknown.Add("Not known: the environment $envName has more branch rules than the factory read.") }
                        elseif (-not ($items.Count -eq 1 -and [string]$items[0]['name'] -ceq $DefaultBranch -and [string]$items[0]['type'] -ceq 'branch')) {
                            $names = @($items | ForEach-Object { "$([string]$_['type']) $([string]$_['name'])" }) -join ', '
                            $missing.Add("The environment $envName allows these branches and tags: $names. It must allow only the branch $DefaultBranch.")
                        }
                    }
                }
            }
            default { $unknown.Add("Not known: GitHub did not answer the read of the environment $envName.") }
        }
        if ((& $status $environment) -eq 200) {
            switch (& $status $State['EnvironmentSecret']) {
                200 { }
                404 { $missing.Add("The environment $envName has no secret $secret.") }
                default { $unknown.Add("Not known: GitHub did not answer the read of the secret of the environment $envName.") }
            }
        }
        switch (& $status $State['RepositorySecret']) {
            404 { }
            200 { $missing.Add("The target has a repository secret $secret. Any account with write access can read it. Delete it, and keep the token only in the environment.") }
            default { $unknown.Add("Not known: GitHub did not answer the read of the repository secret $secret.") }
        }
    }
    $result = if ($missing.Count) { 'missing' } elseif ($unknown.Count) { 'not-known' } else { 'ready' }
    [pscustomobject]@{ Result = $result; Reasons = [string[]]@($missing) + [string[]]@($unknown) }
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
