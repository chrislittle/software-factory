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
# Pure, but for Get-SfCopilotAgentScriptAnswer: it makes the one call through
# the boundary function Add-SfCopilotAgentAssignee.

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

function Get-SfCopilotAgentScriptAnswer {
    <#
        The answer of one script of the Copilot cloud agent, before the call.
        -InputDocument: the input that the schema accepted. -WorkType: the
        work type of the script. The call (Add-SfCopilotAgentAssignee, in the
        boundary folder) runs only for a start that this function allows,
        for the repository and the job ticket of the input.

        start   refused for another work type or another kind; else the call,
                read by Get-SfCopilotAgentAssignResult. A call that throws is
                Not known: it can come after GitHub took the call.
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
    $answer = $null
    try { $answer = Add-SfCopilotAgentAssignee -Repository ([string]$InputDocument['repository']) -Issue ([long]$InputDocument['job']) }
    catch { return (& $res 'not-known' 'Not known: the call that starts the Copilot cloud agent did not run to its end.') }
    Get-SfCopilotAgentAssignResult -Answer $answer
}

function Get-SfCopilotAgentStartReport {
    <#
        The lines that Invoke-SfCopilotAgentStart prints in the log of the
        workflow run. The first line is "Start: yes" or "Start: no".
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter()][AllowNull()][string]$Reason,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Worker,
        [Parameter()][long]$Job = 0
    )
    if ($Reason) { return [string[]]@('Start: no', "$Reason The run starts no worker.") }
    [string[]]@(
        'Start: yes'
        "The Copilot cloud agent started for job ticket issue $Job."
        "Start record: comment $($Worker['id'])"
    )
}
