# The process of one PC worker: start it, ask whether it runs, stop it
# (design section 7, How a worker starts, the place pc; SF-WORKER-START-PC-1;
# CLAUDE.md hard rule 2).
#
# A worker is a new process that runs Claude Code or GitHub Copilot CLI, and
# it calls Claude or GitHub: that leaves this process, so these calls live in
# the boundary folder, and a test mocks them. The start script of a PC work
# type calls them through Invoke-SfPcWorkerScript.
#
# THE WRAPPER. The worker runs inside a small pwsh script, run-worker.ps1, in
# the worker folder. It runs the tool in the clone, sends all of the tool's
# output to worker.log, and writes exit.json with the tool's exit code when
# the tool ends. So the status script can tell "ended" from "never started"
# after the process is gone.
#
# WHY SHELL EXECUTE. Measured on Windows 11 on 2026-12-05: a process that a
# script starts with UseShellExecute set to false keeps the output pipe of the
# command that ran the script open, with or without redirection of its own
# output. The command that waits for the end of that output then waits until
# the worker ends. A process started with UseShellExecute set to true, or
# with Start-Process, does not keep it (the same measurement). So the worker
# starts with UseShellExecute set to true and a hidden window. On macOS and
# Linux, .NET runs an executable file directly when UseShellExecute is true;
# that is not measured (SF-WORKER-START-PC-MAC-1).
#
# Nothing here uses a call that only one operating system has: no Windows
# Task Scheduler, no launchd, no registry key, and no path of one system
# (tests/unit/PcWorkerScript.Tests.ps1 reads this file).

function Get-SfPcWorkerWrapperText {
    <#
        The text of run-worker.ps1. It reads worker-command.json in its own
        folder: the file path of the tool, its arguments and the folder it
        runs in. The arguments go to the tool as a list, never through a
        shell, so a word in them is never read as a command. The tool gets
        an empty standard input: it never waits for a keyboard (CLAUDE.md
        hard rule 6).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    @'
#Requires -Version 7
# The wrapper of one Software Factory worker on the PC (design section 7).
# Written by Start-SfPcWorkerProcess. It runs the tool once and writes exit.json.
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$log = Join-Path $here 'worker.log'
$code = 1
try {
    $command = [System.IO.File]::ReadAllText((Join-Path $here 'worker-command.json')) | ConvertFrom-Json -AsHashtable -NoEnumerate
    if ($command -isnot [System.Collections.IDictionary]) { throw 'worker-command.json is not one JSON object.' }
    Set-Location -LiteralPath $command['workingDirectory']
    $toolArgs = [string[]]@($command['arguments'])
    @() | & $command['filePath'] @toolArgs *> $log
    $code = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 1 }
}
catch {
    [System.IO.File]::AppendAllText($log, "The wrapper could not run the tool: $($_.Exception.Message)" + [Environment]::NewLine)
    $code = 1
}
[System.IO.File]::WriteAllText((Join-Path $here 'exit.json'), (@{ exitCode = $code } | ConvertTo-Json))
'@
}

function Start-SfPcWorkerProcess {
    <#
    .SYNOPSIS
        Starts one worker process, which goes on after the script that
        started it ends.
    .DESCRIPTION
        -Folder: the worker folder (a full path). -FilePath and -Arguments:
        the tool and its arguments (Get-SfPcWorkerCommand). -WorkingDirectory:
        the clone that the tool works in.

        Writes worker-command.json and run-worker.ps1 into -Folder, and
        starts run-worker.ps1 with the pwsh of this process, without the
        variables of the Claude Code session (Invoke-SfPcWithoutSessionVariable).
        The wrapper changes no variable, so the tool gets the same
        environment. Returns Id (the
        process id of the wrapper) and StartTicks (its start time in UTC, in
        ticks). Test-SfPcWorkerProcess needs both: a process id alone can
        belong to another process later.

        When it throws, run-worker.ps1 stays in -Folder only when a process
        began. The start and the status script read that file as "a worker
        process began here" (SF-PC-WORKER-FOLDER-MOVE-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter()][AllowEmptyCollection()][string[]]$Arguments = @(),
        [Parameter(Mandatory)][string]$WorkingDirectory
    )
    foreach ($path in $Folder, $WorkingDirectory) { if (-not [System.IO.Path]::IsPathRooted($path)) { throw 'The worker needs full paths.' } }
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    $command = [ordered]@{ filePath = $FilePath; arguments = @($Arguments); workingDirectory = $WorkingDirectory }
    [System.IO.File]::WriteAllText((Join-Path $Folder 'worker-command.json'), ($command | ConvertTo-Json -Depth 5), $utf8)
    $wrapper = Join-Path $Folder 'run-worker.ps1'
    [System.IO.File]::WriteAllText($wrapper, (Get-SfPcWorkerWrapperText), $utf8)

    $start = [System.Diagnostics.ProcessStartInfo]::new([System.Environment]::ProcessPath)
    foreach ($word in '-NoProfile', '-NonInteractive', '-File', $wrapper) { $start.ArgumentList.Add($word) }
    $start.UseShellExecute = $true
    $start.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $start.WorkingDirectory = $Folder
    # The wrapper and the tool get no variable of the Claude Code session
    # that runs the PC command (SF-PC-WORKER-CLEAN-ENV-1). With
    # UseShellExecute set to true, .NET refuses a change to
    # ProcessStartInfo.Environment ("The Process object must have the
    # UseShellExecute property set to false in order to use environment
    # variables", measured with PowerShell 7.6 on .NET 10 on 2026-12-08), and
    # the new process gets the environment of this process. So this process
    # removes them for the start only, and puts them back.
    $began = @{ Process = $null }
    try {
        Invoke-SfPcWithoutSessionVariable -Action { $began.Process = [System.Diagnostics.Process]::Start($start) }
        if ($null -eq $began.Process) { throw 'The worker process did not start.' }
    }
    catch {
        if ($null -eq $began.Process) { [System.IO.File]::Delete($wrapper) }
        throw
    }
    $process = $began.Process
    try {
        [pscustomobject]@{ Id = [int]$process.Id; StartTicks = [long]$process.StartTime.ToUniversalTime().Ticks }
    }
    finally { $process.Dispose() }
}

function Invoke-SfPcWithoutSessionVariable {
    <#
    .SYNOPSIS
        Runs -Action while this process has no variable of the Claude Code
        session (Test-SfPcSessionVariableName), and puts each one back with
        its value after the action, also when the action throws.
    .DESCRIPTION
        Gives the output of -Action. A process that the action starts gets
        the environment without those variables.

        The variables are gone from this whole process while the action
        runs. The PC command runs one start at a time in the child pwsh of a
        start script, and nothing else in that process reads them then.
        The variables of this function start with $sfSession: the action
        runs in a child scope of this function, so a shorter name could hide
        a variable of the caller.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][scriptblock]$Action)
    $sfSessionSaved = [System.Collections.Generic.List[object]]::new()
    try {
        foreach ($sfSessionName in (Select-SfPcSessionVariableName -Name @([System.Environment]::GetEnvironmentVariables().Keys))) {
            $sfSessionSaved.Add([pscustomobject]@{ Name = $sfSessionName; Value = [System.Environment]::GetEnvironmentVariable($sfSessionName) })
            # [NullString]::Value, never $null: PowerShell gives a .NET string
            # parameter an empty string for $null, and Windows then keeps the
            # variable with an empty value (measured on 2026-12-08).
            [System.Environment]::SetEnvironmentVariable($sfSessionName, [NullString]::Value)
        }
        & $Action
    }
    finally {
        foreach ($sfSessionOne in $sfSessionSaved) { [System.Environment]::SetEnvironmentVariable($sfSessionOne.Name, $sfSessionOne.Value) }
    }
}

function Get-SfPcWorkerProcessHandle {
    <# The process with -Id when it is the one that started at -StartTicks, or $null. Throws when the start time cannot be read. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Id, [Parameter(Mandatory)][long]$StartTicks)
    $process = $null
    try { $process = [System.Diagnostics.Process]::GetProcessById($Id) }
    catch [System.ArgumentException] { return $null }
    Select-SfPcWorkerProcess -Process $process -StartTicks $StartTicks
}

function Select-SfPcWorkerProcess {
    <#
        -Process when it still runs and started at -StartTicks, else $null.
        Throws only when a process that still runs has a start time that
        cannot be read: the caller says Not known.

        SF-PC-WORKER-EXIT-RACE-1: a process can end between the read of
        HasExited and the read of StartTime. .NET then gives no start time
        (on Linux, CI on main on 2026-12-15: the read gave $null, and the
        next call on it threw). A process that ended is not running, so the
        answer is $null, never an error. The check reads HasExited again
        after Refresh to tell that case from a start time that cannot be
        read for another reason.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Process, [Parameter(Mandatory)][long]$StartTicks)
    if ($Process.HasExited) { $Process.Dispose(); return $null }
    $processId = $Process.Id
    $startTime = $null
    $readError = $null
    try { $startTime = $Process.StartTime } catch { $readError = $_ }
    if ($null -eq $startTime) {
        $exited = $false
        try { $Process.Refresh(); $exited = [bool]$Process.HasExited } catch { $exited = $false }
        $Process.Dispose()
        if ($exited) { return $null }
        if ($null -ne $readError) { throw $readError }
        throw "The factory cannot read the start time of process $processId."
    }
    if ([long]$startTime.ToUniversalTime().Ticks -ne $StartTicks) { $Process.Dispose(); return $null }
    $Process
}

function Test-SfPcWorkerProcess {
    <#
        True when the worker process with -Id and -StartTicks still runs. A
        process id that another process has now is not the worker. Throws
        when this process cannot read it: the caller says Not known.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][int]$Id, [Parameter(Mandatory)][long]$StartTicks)
    $process = Get-SfPcWorkerProcessHandle -Id $Id -StartTicks $StartTicks
    if ($null -eq $process) { return $false }
    $process.Dispose()
    $true
}

function Stop-SfPcWorkerProcess {
    <#
        Ends the worker process with -Id and -StartTicks, and every process
        that it started (Process.Kill with entireProcessTree, .NET 5 and
        later). Returns 'stopped', or 'not-running' when no such process
        runs. Throws when the process did not end within 30 seconds.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][int]$Id, [Parameter(Mandatory)][long]$StartTicks)
    $process = Get-SfPcWorkerProcessHandle -Id $Id -StartTicks $StartTicks
    if ($null -eq $process) { return 'not-running' }
    try {
        $process.Kill($true)
        if (-not $process.WaitForExit(30000)) { throw 'The worker process did not end within 30 seconds.' }
        'stopped'
    }
    finally { $process.Dispose() }
}

function Test-SfPcProcessId {
    <#
        True when any process has the id -Id now, whatever its start time. The
        clean-up of the worker folders asks it before a delete
        (Get-SfPcFolderProcessProblem). Throws when it cannot tell.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][int]$Id)
    try { $process = [System.Diagnostics.Process]::GetProcessById($Id) }
    catch [System.ArgumentException] { return $false }
    try { -not $process.HasExited } finally { $process.Dispose() }
}
