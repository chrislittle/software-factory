function Invoke-SfCopilotAgentScript {
    <#
    .SYNOPSIS
        The work of one start, status or stop script of the Copilot cloud
        agent.
    .DESCRIPTION
        Design section 7, How the Copilot cloud agent starts
        (SF-COPILOT-AGENT-START-NO-PC-1). The scripts of the work type
        (.factory/work-types/copilot-coding-agent/start.ps1, status.ps1 and
        stop.ps1) are short: each imports the module and calls this command.
        So the call that leaves the process goes through the module's
        boundary folder (CLAUDE.md hard rule 2), and this code has tests.

        -Script: start, status or stop. -WorkType: the key of the work type
        that the script belongs to. -InputPath and -ResultPath: the contract
        of design section 7.

        Answers, in the result file (Get-SfCopilotAgentScriptAnswer):
          start   started (GitHub names the assignee Copilot); refused
                  (another work type or kind); failed (GitHub refused the
                  call, or named no assignee Copilot); not-known (no answer,
                  or an answer that can come after GitHub took the call);
          status  not-known;
          stop    failed.
    .OUTPUTS
        The exit code for the script: 0 when the result is written, 2 when
        the input is refused.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)][ValidateSet('start', 'status', 'stop', IgnoreCase = $false)][string]$Script,
        [Parameter(Mandatory)][ValidatePattern('^[a-z0-9]+(-[a-z0-9]+)*$')][string]$WorkType,
        [Parameter(Mandatory)][string]$InputPath,
        [Parameter(Mandatory)][string]$ResultPath
    )
    $inputJson = $null
    try { $inputJson = [System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath($InputPath)) } catch { return 2 }
    $in = Test-SfPcWorkerScriptInput -Json $inputJson -Script $Script
    if ($null -eq $in) { return 2 }
    $answer = Get-SfCopilotAgentScriptAnswer -Script $Script -InputDocument $in -WorkType $WorkType
    $out = [ordered]@{
        schemaVersion = 1
        script        = $Script
        workType      = $in['workType']
        job           = $in['job']
        kind          = $in['kind']
        round         = $in['round']
        startCommit   = $in['startCommit']
        result        = $answer.Result
    }
    if ($answer.Reason) { $out['reason'] = $answer.Reason }
    [System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($ResultPath), ($out | ConvertTo-Json -Depth 5), [System.Text.UTF8Encoding]::new($false))
    0
}
