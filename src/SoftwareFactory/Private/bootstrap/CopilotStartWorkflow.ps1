# The workflow that starts the Copilot cloud agent (design section 7, How the
# Copilot cloud agent starts; SF-COPILOT-AGENT-START-NO-PC-1). The text is the
# template Templates/bootstrap/factory-copilot-start.yml, with the start label
# of the module filled in, so the label is written in one place. The target
# keeps it as .github/workflows/factory-copilot-start.yml. The bootstrap
# writes it, with the three scripts of the work type and the module copy
# (SF-COPILOT-AGENT-START-BOOTSTRAP-1), only when
# Test-SfCopilotStartWorkflowAllowed says yes. Get-SfCopilotStartWorkflowPlan
# holds that gate, so no other code takes the text without it: the token
# lives only in the environment factory-copilot-start, whose branch rule
# allows only the default branch (the security pass of review round 1 of
# SF-COPILOT-AGENT-START-NO-PC-1). Pure: no external call.

function Get-SfCopilotStartWorkflowPath {
    <# The path of the Copilot start workflow in the target. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    '.github/workflows/factory-copilot-start.yml'
}

function Test-SfCopilotAgentOn {
    <#
        True when the registry has an entry of the Copilot cloud agent that
        is on. The readiness line Copilot start and the bootstrap use this
        one rule, so they never disagree (SF-COPILOT-AGENT-START-BOOTSTRAP-1).

        The rule is "on", not Test-SfWorkTypeUsable, on purpose (review of
        SF-COPILOT-AGENT-START-BOOTSTRAP-1). The catalogue entry is on and
        to-prove, and the owner proves it with a real start: the workflow,
        the scripts and the token must be in place before he accepts it.
        "Usable" would write nothing on a new install until after the proof
        that needs them. The workflow gives no work by itself: a run starts
        a worker only for a start record from a coordinator source
        (Invoke-SfWorkerStartOnEvent), and the coordinator writes one only
        for a usable entry (Select-SfWorkType routes only to one, and a
        builder entry that is not usable has no room in CoordinatorJob). The GitHub
        Actions coordinator uses "usable" because it IS the coordinator: an
        entry that is on and not accepted must not run jobs.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Registry)
    if ($null -eq $Registry) { return $false }
    [bool]@(@($Registry['workTypes']) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['on'] -eq $true -and (Test-SfCopilotAgentWorkType -Entry $_) }).Count
}

function Get-SfCopilotStartWorkflowPlan {
    <#
    .SYNOPSIS
        What the bootstrap does with the Copilot start workflow.
    .DESCRIPTION
        -Decision: the answer of Get-SfCopilotStartEnvironmentDecision.
        State:
        - refused: the decision is not ready. The bootstrap writes no
          workflow and no script. Your actions gives the readiness words.
        - add: File is the workflow, for the pull request.
        - same: the target has the text of the template.
        - differs: the target has another text. The bootstrap never
          changes it, and Sentence is for Your actions.
        The gate is here, so the text never leaves this file without it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        [Parameter()][AllowNull()][object]$Decision
    )
    $path = Get-SfCopilotStartWorkflowPath
    $result = { param($state, $sentence, $file) [pscustomobject]@{ State = $state; Sentence = $sentence; File = $file } }
    if (-not (Test-SfCopilotStartWorkflowAllowed -Decision $Decision)) { return (& $result 'refused' $null $null) }
    $text = Get-SfCopilotStartWorkflowText
    if (@($Target['paths']) -ccontains $path) {
        if ([string]$Target['files'][$path] -ceq $text) { return (& $result 'same' $null $null) }
        return (& $result 'differs' "$path is not the factory's Copilot start workflow. The bootstrap does not change it. Compare it with the template of the factory." $null)
    }
    & $result 'add' $null ([pscustomobject]@{ path = $path; text = $text; change = 'add' })
}

function Get-SfCopilotAgentScriptPlan {
    <#
    .SYNOPSIS
        The start, status and stop scripts of the Copilot cloud agent, for
        the bootstrap pull request (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
    .DESCRIPTION
        For each entry of the Copilot cloud agent that is on, and each of its
        three scripts: the text of the factory template. The bootstrap writes
        a script only at the path the catalogue names for it, so a path that
        the owner changed is never written (the script check names it).
        Files: the scripts to add. Sentences: one for each script the target
        has with another text. The bootstrap never changes such a script.
        -Catalog: the catalogue (Get-SfBootstrapCatalog).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Registry,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Catalog
    )
    $files = [System.Collections.Generic.List[object]]::new()
    $sentences = [System.Collections.Generic.List[string]]::new()
    $have = @($Target['paths'] | ForEach-Object { [string]$_ })
    foreach ($entry in @(@($Registry['workTypes']) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['on'] -eq $true -and (Test-SfCopilotAgentWorkType -Entry $_) })) {
        $key = [string]$entry['key']
        $known = @(@($Catalog['workTypes']) | Where-Object { [string]$_['key'] -ceq $key })
        if (-not $known.Count -or $key -cnotmatch '\A[a-z0-9-]+\z') { continue }
        foreach ($scriptName in (Get-SfWorkerScriptName)) {
            $path = [string]$entry['scripts'][$scriptName]
            if ($path -cne [string]$known[0]['scripts'][$scriptName] -or -not (Test-SfWorkerScriptPath -Path $path)) { continue }
            $text = (Get-SfBootstrapTemplateText -Name "work-types/$key/$scriptName.ps1") -replace "`r`n", "`n"
            if ($have -ccontains $path) {
                if ([string]$Target['files'][$path] -cne $text) {
                    $sentences.Add("$path is not the factory's $scriptName script of $([string]$entry['name']). The bootstrap does not change it. Compare it with the template of the factory.")
                }
                continue
            }
            if (@($files | Where-Object { $_.path -ceq $path }).Count) { continue }
            $files.Add([pscustomobject]@{ path = $path; text = $text; change = 'add' })
        }
    }
    [pscustomobject]@{ Files = $files.ToArray(); Sentences = $sentences.ToArray() }
}

function Get-SfCopilotStartTokenAction {
    <#
        The Your actions line for the token of the Copilot start, when the
        environment is not ready (docs/owner-actions.md, action 17). The
        owner makes the token and puts it in the environment secret. The
        factory never asks for the token and never reads it. The
        permissions are those of design section 7, How the Copilot cloud
        agent starts.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$DefaultBranch)
    $envName = Get-SfCopilotStartEnvironmentName
    @(
        "Make the token that starts the Copilot cloud agent, and keep it in the environment $envName of $Repository."
        "Do not start this step yet. It waits until no PC worker uses an account with admin rights on $Repository."
        "Run Test-SfFactoryReady -Repository $Repository. Start this step only when its line Worker admin rights is Passed."
        "The factory's docs/owner-actions.md, action 17, gives the steps."
        'Make a fine-grained personal access token. Give it access to this one repository only.'
        'Repository permissions: Actions, Contents, Issues and Pull requests: Read and write. Metadata: Read-only.'
        'Give the token an expiry date.'
        "In $Repository, make the environment $envName. Let only the branch $DefaultBranch use it."
        "Put the token in the environment secret FACTORY_COPILOT_START_TOKEN. Do not make a repository secret."
        'Do not give the token to the factory or to a chat. The factory never reads it.'
    ) -join "`n"
}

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
    if (-not (Test-SfCopilotAgentOn -Registry $Registry)) { return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "The Copilot cloud agent is off. The target needs no environment $(Get-SfCopilotStartEnvironmentName).") }
    $decision = Get-SfCopilotStartEnvironmentDecision -State $State -DefaultBranch $DefaultBranch -Private $Private
    $envName = Get-SfCopilotStartEnvironmentName
    switch ($decision.Result) {
        'ready' { return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "The environment $envName allows only the branch $DefaultBranch, and holds the secret FACTORY_COPILOT_START_TOKEN. The repository has no secret of that name. No sandbox run has measured yet that the branch rule keeps the secret from a run of another branch.") }
        'missing' { return (New-SfReadyLine -Check $check -Result 'Missing' -Detail ((@($decision.Reasons) -join ' ') + " Until then, the factory does not write the workflow factory-copilot-start.yml, and the Copilot cloud agent does not start with no PC. The factory's docs/owner-actions.md, action 17, gives the steps.")) }
    }
    New-SfReadyLine -Check $check -Result 'Not known' -Detail (@($decision.Reasons) -join ' ')
}
