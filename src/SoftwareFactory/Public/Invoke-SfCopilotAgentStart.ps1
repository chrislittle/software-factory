function Invoke-SfCopilotAgentStart {
    <#
    .SYNOPSIS
        One run of the factory workflow factory-copilot-start.yml: it starts
        the Copilot cloud agent for the start record of one job ticket.
    .DESCRIPTION
        Design section 7, How the Copilot cloud agent starts
        (SF-COPILOT-AGENT-START-NO-PC-1; the owner's decision of 2026-12-15).
        The coordinator adds the label start:copilot-cloud-agent after the
        start record. The workflow runs on that label event, with the owner's
        fine-grained personal access token as GH_TOKEN, and runs this command.

        The rules are the rules of the Claude cloud start
        (Invoke-SfWorkerStartOnEvent, with -Place copilot-workflow): the start
        record counts only from a coordinator source; nothing starts with its
        end record, for another work type, while the factory is paused or the
        pause is Not known; one claim; and the end record with failed after
        refused or failed. The command reads the start script of the work
        type from the default branch and runs it with SF_MODULE_PATH set to
        this module, so the script calls Invoke-SfCopilotAgentScript of the
        same module. The start script makes the call that assigns the job
        ticket to the Copilot cloud agent.

        Each comment of the run (the claim, an end record) carries the
        account of the token: the owner's.

        -Issue is the number that the event names, or none. -WorkType is the
        key of the work type of the Copilot cloud agent.
        The workflow step ends with ExitCode, so the owner sees a red run in
        GitHub Actions when the start failed or is Not known (review round 1
        of SF-COPILOT-AGENT-START-NO-PC-1). A run with nothing to start is
        green. A red run writes no end record when the start is Not known:
        the time limit of the work type ends the wait (design section 14.3).
        With no GH_TOKEN, the run makes no call at all.
    .OUTPUTS
        An object with Start ($true only when the start script answered
        started), Outcome (started, nothing, failed or not-known), ExitCode
        (0 for started and nothing, 1 for failed and not-known) and Report:
        the lines for the log of the workflow run
        (Get-SfCopilotAgentStartReport).
    .EXAMPLE
        (Invoke-SfCopilotAgentStart -Repository contoso/target -Issue 7 -WorkType copilot-coding-agent).Report
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^(none|[1-9][0-9]{0,9})$')][string]$Issue,
        [Parameter(Mandatory)][ValidatePattern('^[a-z0-9]+(-[a-z0-9]+)*$')][string]$WorkType
    )
    # The workflow sets GH_TOKEN from the secret. A secret that is not set
    # gives no token: the run then makes no call. The value is never shown.
    if ([string]::IsNullOrWhiteSpace($env:GH_TOKEN)) {
        $why = 'Not known: the secret FACTORY_COPILOT_START_TOKEN is missing or empty in this run.'
        return [pscustomobject]@{ Start = $false; Outcome = 'not-known'; ExitCode = 1; Report = (Get-SfCopilotAgentStartReport -Reason $why) }
    }
    $moduleManifest = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' 'SoftwareFactory.psd1'))
    $run = Invoke-SfWorkerStartOnEvent -Repository $Repository -Issue $Issue -WorkType $WorkType -Place copilot-workflow -ScriptEnvironment @{ SF_MODULE_PATH = $moduleManifest }
    if ($run.Started) { return [pscustomobject]@{ Start = $true; Outcome = 'started'; ExitCode = 0; Report = (Get-SfCopilotAgentStartReport -Worker $run.Worker -Job $run.Job) } }
    $exitCode = if ($run.Outcome -cin 'failed', 'not-known') { 1 } else { 0 }
    [pscustomobject]@{ Start = $false; Outcome = $run.Outcome; ExitCode = $exitCode; Report = (Get-SfCopilotAgentStartReport -Reason $run.Reason -Http401:([bool]$run.Http401)) }
}
