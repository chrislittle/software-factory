function Invoke-SfPcWorkerScript {
    <#
    .SYNOPSIS
        The work of one start, status or stop script of a PC work type.
    .DESCRIPTION
        Design section 7, How a worker starts, the place pc
        (SF-WORKER-START-PC-1). The scripts of a PC work type
        (.factory/work-types/<key>/start.ps1, status.ps1 and stop.ps1) are
        short: each imports the module and calls this command with its own
        work type, tool and agent file. So every call that leaves the
        process goes through the module's boundary folder (CLAUDE.md hard
        rule 2), and this code has tests.

        The script runs in the worker folder (Invoke-SfPcWorkerRun gives it
        as the working folder). The folder holds the clone of the default
        branch (clone/), and after a start, worker.json with the process id
        and the start time of the worker, worker.log with its output, and
        exit.json when it ended.

        -Script: start, status or stop. -WorkType: the key of the work type
        that the script belongs to. -Tool: claude-code or copilot-cli.
        -AgentFile: the agent file of the work type, in the clone.
        -InputPath and -ResultPath: the contract of design section 7.
        -Folder: the worker folder; the current folder when none is given.

        Answers, in the result file:
          start   started; already-running (the worker of this folder runs);
                  refused (another work type or kind, or a worker that ran
                  in this folder already); failed (no clone, or the process
                  did not start); not-known (the process began, and the
                  script then lost it);
          status  running; finished or failed (exit.json, by exit code);
                  not-running (the files show that no worker started here,
                  or it ended with no exit.json); not-known (worker.json
                  cannot be read, or it is missing and the files do not show
                  that nothing runs, SF-PC-WORKER-FOLDER-MOVE-1). When
                  a Claude Code worker ended, the reason also names the tool
                  calls that Claude Code denied, from worker.log, or says
                  that they are Not known (SF-PC-BUILDER-GH-DENIED-1). When
                  a Copilot CLI worker ended, the reason says that they are
                  Not known (SF-PC-COPILOT-DENIALS-1);
          stop    stopped; not-running; failed (the process did not end);
                  not-known (no worker.json, as for status).
    .OUTPUTS
        The exit code for the script: 0 when the result is written, 2 when
        the input is refused.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)][ValidateSet('start', 'status', 'stop', IgnoreCase = $false)][string]$Script,
        [Parameter(Mandatory)][ValidatePattern('^[a-z0-9]+(-[a-z0-9]+)*$')][string]$WorkType,
        [Parameter(Mandatory)][ValidateSet('claude-code', 'copilot-cli', IgnoreCase = $false)][string]$Tool,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9._/-]+$')][string]$AgentFile,
        [Parameter(Mandatory)][string]$InputPath,
        [Parameter(Mandatory)][string]$ResultPath,
        [Parameter()][string]$Folder
    )
    if (-not $Folder) { $Folder = (Get-Location -PSProvider FileSystem).ProviderPath }
    $inputJson = $null
    try { $inputJson = [System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath($InputPath)) } catch { return 2 }
    $in = Test-SfPcWorkerScriptInput -Json $inputJson -Script $Script
    if ($null -eq $in) { return 2 }
    $answer = Get-SfPcWorkerScriptAnswer -Script $Script -InputDocument $in -WorkType $WorkType -Tool $Tool -AgentFile $AgentFile -Folder $Folder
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
    if ($answer.PSObject.Properties['WorkerId'] -and $answer.WorkerId) { $out['workerId'] = $answer.WorkerId }
    [System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($ResultPath), ($out | ConvertTo-Json -Depth 5), [System.Text.UTF8Encoding]::new($false))
    0
}
