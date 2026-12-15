# The rules of the start of the Copilot cloud agent (design section 7, How the
# Copilot cloud agent starts; SF-COPILOT-AGENT-START-NO-PC-1; the owner's
# decision of 2026-12-15).
#
# One way for every owner, inside GitHub: the coordinator adds the label
# start:copilot-cloud-agent after the start record, and the factory workflow
# factory-copilot-start.yml of the target runs Invoke-SfCopilotAgentStart with
# the owner's fine-grained personal access token. The start script of the work
# type assigns the job ticket to the Copilot cloud agent.
#
# Pure, but for Get-SfCopilotAgentScriptAnswer: it reads the job ticket
# (Read-SfCoordinatorIssue) and makes the one call (Add-SfCopilotAgentAssignee),
# both through the boundary folder.

function Test-SfCopilotAgentWorkType {
    <#
        True when a registry entry is the Copilot cloud agent: it runs on a
        GitHub-hosted runner and needs the Copilot cloud agent. Copilot code
        review and the GitHub Actions coordinator also run on a runner, and
        each needs something else, so neither gets this start.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Entry)
    if ($Entry -isnot [System.Collections.IDictionary]) { return $false }
    ($Entry['runsOn'] -ceq 'github-hosted-runner') -and ($Entry['needs'] -ceq 'copilot-coding-agent')
}

function Get-SfCopilotAgentStartLabel {
    <#
        The label that the coordinator adds after the start record of the
        Copilot cloud agent. The workflow template takes it from here, so the
        label is written in one place.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'start:copilot-cloud-agent'
}

function Get-SfCopilotAgentAssignee {
    <#
        The assignee of the call that starts the Copilot cloud agent
        (measured, SF-COPILOT-AGENT-1 and SF-COPILOT-AGENT-START-PROBE-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'copilot-swe-agent[bot]'
}

function Get-SfCopilotAgentAssignResult {
    <#
    .SYNOPSIS
        Reads the answer of the call that assigns the job ticket to the
        Copilot cloud agent, as a start script result.
    .DESCRIPTION
        -Answer: the answer of Invoke-SfGitHubCall (Ok, Status, Text).

        Returns Result and Reason:
          started    GitHub answered 2xx, and its answer names the assignee
                     Copilot (measured 2026-12-15: HTTP 201, with the
                     assignees Copilot and the owner's account);
          failed     GitHub refused the call with 4xx, or answered 2xx with
                     no assignee Copilot (SF-COPILOT-AGENT-1 measured an
                     HTTP 201 with no assignee for another name);
          not-known  no answer, a 5xx, another status, or a 2xx answer that
                     the factory cannot read. GitHub can have taken the
                     call, so nothing may treat it as a refusal (CLAUDE.md
                     hard rule 13; design section 14.1).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Answer)
    $res = { param($r, $why) [pscustomobject]@{ Result = $r; Reason = $why } }
    $taken = 'GitHub can have taken the call that starts the Copilot cloud agent.'
    $status = $null
    if ($null -ne $Answer -and $Answer.PSObject.Properties['Status'] -and $null -ne $Answer.Status) { $status = [int]$Answer.Status }
    if ($null -eq $status) { return (& $res 'not-known' "Not known: GitHub did not answer. $taken") }
    if ($status -ge 400 -and $status -le 499) {
        return (& $res 'failed' "GitHub refused the call that starts the Copilot cloud agent with HTTP $status. Check the token FACTORY_COPILOT_START_TOKEN and its expiry date.")
    }
    if ($status -lt 200 -or $status -gt 299) { return (& $res 'not-known' "Not known: GitHub answered HTTP $status. $taken") }
    $doc = $null
    try { $doc = ConvertFrom-Json -InputObject ([string]$Answer.Text) -AsHashtable -ErrorAction Stop } catch { $doc = $null }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $res 'not-known' "Not known: GitHub answered HTTP $status, and the factory could not read the answer.") }
    $logins = @(@($doc['assignees']) | Where-Object { $_ -is [System.Collections.IDictionary] } | ForEach-Object { [string]$_['login'] })
    # The login compares with its case: GitHub names the agent Copilot.
    if ($logins -ccontains 'Copilot') { return (& $res 'started' $null) }
    & $res 'failed' "GitHub answered HTTP $status, and Copilot is not an assignee of the job ticket. The Copilot cloud agent did not start."
}

function Test-SfCopilotAgentAssigned {
    <#
        Whether Copilot is an assignee of a job ticket, as GitHub gives the
        issue: $true, $false, or $null when the issue has no list of
        assignees (Not known). The login compares with its case, as in
        Get-SfCopilotAgentAssignResult.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Issue)
    if ($Issue -isnot [System.Collections.IDictionary] -or $null -eq $Issue['assignees']) { return $null }
    $logins = @(@($Issue['assignees']) | Where-Object { $_ -is [System.Collections.IDictionary] } | ForEach-Object { [string]$_['login'] })
    [bool]($logins -ccontains 'Copilot')
}

function Get-SfCopilotAgentScriptAnswer {
    <#
        The answer of one script of the Copilot cloud agent, before the call.
        -InputDocument: the input that the schema accepted. -WorkType: the
        work type of the script. The call (Add-SfCopilotAgentAssignee, in the
        boundary folder) runs only for a start that this function allows,
        for the repository and the job ticket of the input.

        start   refused for another work type or another kind; Not known with
                no call when the read of the job ticket fails or Copilot is
                an assignee already; else the call, read by
                Get-SfCopilotAgentAssignResult. A call that throws is Not
                known: it can come after GitHub took the call.
        status  not-known: nothing reads the events of the agent yet
                (SF-WORKER-START-GITHUB-1).
        stop    failed: no call that stops the agent is verified.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('start', 'status', 'stop', IgnoreCase = $false)][string]$Script,
        [Parameter(Mandatory)][System.Collections.IDictionary]$InputDocument,
        [Parameter(Mandatory)][string]$WorkType
    )
    $res = { param($r, $why) [pscustomobject]@{ Result = $r; Reason = $why } }
    switch -CaseSensitive ($Script) {
        'status' { return (& $res 'not-known' 'The factory does not read the events of the Copilot cloud agent yet.') }
        'stop' { return (& $res 'failed' 'No call that stops the Copilot cloud agent is verified. The script stopped nothing.') }
    }
    if ([string]$InputDocument['workType'] -cne $WorkType) { return (& $res 'refused' "This script starts only the work type $WorkType.") }
    if ([string]$InputDocument['kind'] -cne 'builder') { return (& $res 'refused' 'This script starts only a builder.') }
    # Read the assignees first. When Copilot is an assignee already (round 2,
    # or an assignment by hand), an answer that names Copilot is no proof of
    # a new start: the run cannot tell, so it is Not known and makes no call
    # (review round 1 of SF-COPILOT-AGENT-START-NO-PC-1; design section 7).
    $repository = [string]$InputDocument['repository']
    $job = [long]$InputDocument['job']
    $assigned = $null
    try { $assigned = Test-SfCopilotAgentAssigned -Issue (Read-SfCoordinatorIssue -Repository $repository -Issue $job) }
    catch { $assigned = $null }
    if ($null -eq $assigned) { return (& $res 'not-known' 'Not known: the script could not read the assignees of the job ticket. It made no call.') }
    if ($assigned) { return (& $res 'not-known' 'Not known: Copilot is an assignee of the job ticket already, so the answer of a new call cannot show a new start. The script made no call.') }
    $answer = $null
    try { $answer = Add-SfCopilotAgentAssignee -Repository ([string]$InputDocument['repository']) -Issue ([long]$InputDocument['job']) }
    catch { return (& $res 'not-known' 'Not known: the call that starts the Copilot cloud agent did not run to its end.') }
    Get-SfCopilotAgentAssignResult -Answer $answer
}

function Get-SfCopilotStartSenderDecision {
    <#
    .SYNOPSIS
        Whether the account that added the start label may let the workflow
        run load the token (review round 1 of SF-COPILOT-AGENT-START-NO-PC-1).
    .DESCRIPTION
        -Settings: the settings file from Read-SfTargetSettings, or $null when
        it could not be read. -Sender: the login that the event names as the
        account that added the label.

        Allowed are the accounts that the factory already trusts for a
        start: the login of a coordinator source in trustedSources (the
        coordinator writes the label) and an owner (who can add the label by
        hand). A login compares with its case, as the trusted sources do.
        Any other account (an account with only the triage role, a reviewer
        source) is refused: the run stays green and never loads the token.
        A settings file that could not be read, or no sender, is Not known:
        the run is red.

        Returns Allowed, ExitCode and Report (the lines for the log).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Settings,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Sender
    )
    $tail = 'The run does not use the token and starts no worker.'
    $deny = { param($why, $code) [pscustomobject]@{ Allowed = $false; ExitCode = $code; Report = [string[]]@('Start: no', "$why $tail") } }
    if ($null -eq $Settings) { return (& $deny 'Not known: the run could not read the settings file (.factory/settings.json).' 1) }
    if ([string]::IsNullOrWhiteSpace($Sender)) { return (& $deny 'Not known: the event names no account that added the label.' 1) }
    $coordinatorLogins = @(@($Settings.trustedSources) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'coordinator' } | ForEach-Object { [string]$_['login'] })
    $owners = @(@($Settings.owners) | ForEach-Object { [string]$_ })
    if (($coordinatorLogins -ccontains $Sender) -or ($owners -ccontains $Sender)) {
        return [pscustomobject]@{ Allowed = $true; ExitCode = 0; Report = [string[]]@("The label was added by $Sender. The run starts the next step.") }
    }
    & $deny "The label was added by $Sender. That account is not an owner or the coordinator." 0
}

function Get-SfCopilotAgentStartReport {
    <#
        The lines that Invoke-SfCopilotAgentStart prints in the log of the
        workflow run. The first line is "Start: yes" or "Start: no".
        -Http401: GitHub answered a call of the run with HTTP 401, so the
        last line says that the token can be expired or missing. No line
        holds the token.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter()][AllowNull()][string]$Reason,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Worker,
        [Parameter()][long]$Job = 0,
        [Parameter()][switch]$Http401
    )
    if ($Reason) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add('Start: no')
        $lines.Add("$Reason The run starts no worker.")
        if ($Http401) { $lines.Add('GitHub answered HTTP 401. The token in the secret FACTORY_COPILOT_START_TOKEN can be expired or missing. Make a new token and save it in that secret.') }
        return [string[]]$lines.ToArray()
    }
    [string[]]@(
        'Start: yes'
        "The Copilot cloud agent started for job ticket issue $Job."
        "Start record: comment $($Worker['id'])"
    )
}
