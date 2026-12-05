# Runs one start, status or stop script of a work type (design section 7, How
# a worker starts; SF-WORKER-START-CLOUD-1; CLAUDE.md hard rule 2).
#
# A script is code from the target's default branch, and it runs as a new
# process: that leaves this process, so the call lives in the boundary folder
# and a test mocks it.
#
# The contract (Private/workers/WorkerScript.ps1):
#   pwsh -NoProfile -NonInteractive -File <script> -InputPath <file> -ResultPath <file>

function Invoke-SfWorkerScript {
    <#
    .SYNOPSIS
        Runs one script of a work type, and gives its exit code and the text
        of its result file.
    .DESCRIPTION
        -ScriptText: the text of the script, as the caller read it from the
        target's default branch. It never comes from a job branch: a builder
        writes the job branch (design section 7). -InputJson: the input
        document (New-SfWorkerScriptInput).

        The script, its input and its result live in one new folder under
        the temporary folder, and the folder is removed after the run. The
        script runs with the pwsh of this process. Its output is not read:
        only the result file is an answer.

        -WorkingDirectory: the folder the script runs in (SF-WORKER-START-PC-1:
        the worker folder on the PC, which holds the worker's clone). With
        none, the script runs in its own temporary folder. -Environment:
        variables for the script process only (the PC start gives
        SF_MODULE_PATH, the module of the run).

        Returns ExitCode ($null when the script did not end before
        -TimeoutSeconds: it is stopped) and Json (the text of the result
        file, or $null when the script wrote none). The caller reads both
        with ConvertFrom-SfWorkerScriptResult, which says Not known for
        everything that is not an answer.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ScriptText,
        [Parameter(Mandatory)][string]$InputJson,
        [Parameter()][ValidateRange(1, 600)][int]$TimeoutSeconds = 120,
        [Parameter()][AllowNull()][string]$WorkingDirectory,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Environment
    )
    $folder = Join-Path ([System.IO.Path]::GetTempPath()) ('sf-worker-script-' + [guid]::NewGuid().ToString('n'))
    $null = [System.IO.Directory]::CreateDirectory($folder)
    try {
        $scriptPath = Join-Path $folder 'script.ps1'
        $inputPath = Join-Path $folder 'input.json'
        $resultPath = Join-Path $folder 'result.json'
        $utf8 = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllText($scriptPath, $ScriptText, $utf8)
        [System.IO.File]::WriteAllText($inputPath, $InputJson, $utf8)

        $start = [System.Diagnostics.ProcessStartInfo]::new([System.Environment]::ProcessPath)
        foreach ($word in '-NoProfile', '-NonInteractive', '-File', $scriptPath, '-InputPath', $inputPath, '-ResultPath', $resultPath) { $start.ArgumentList.Add($word) }
        $start.WorkingDirectory = if ($WorkingDirectory) { $WorkingDirectory } else { $folder }
        if ($null -ne $Environment) { foreach ($k in @($Environment.Keys)) { $start.Environment[[string]$k] = [string]$Environment[$k] } }
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        # The output is taken and dropped, so the script cannot fill a pipe
        # and wait, and its text never reaches the session that runs this.
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.RedirectStandardInput = $true
        $process = [System.Diagnostics.Process]::new()
        $process.StartInfo = $start
        $exitCode = $null
        try {
            $null = $process.Start()
            $process.StandardInput.Close()
            $process.BeginOutputReadLine()
            $process.BeginErrorReadLine()
            if ($process.WaitForExit($TimeoutSeconds * 1000)) {
                # No second WaitForExit() with no limit: it waits for the end
                # of the output, and a process that the script started can
                # hold the output open until that process ends (measured on
                # Windows 11 on 2026-12-05, SF-WORKER-START-PC-1). Only the
                # result file is an answer, and the script wrote it before
                # it ended.
                $exitCode = [int]$process.ExitCode
            }
            else {
                try { $process.Kill($true) } catch { $null = $_ }
                $null = $process.WaitForExit(5000)
            }
        }
        finally { $process.Dispose() }

        $json = $null
        if ($null -ne $exitCode -and [System.IO.File]::Exists($resultPath)) { $json = [System.IO.File]::ReadAllText($resultPath) }
        [pscustomobject]@{ ExitCode = $exitCode; Json = $json }
    }
    finally {
        try { [System.IO.Directory]::Delete($folder, $true) } catch { $null = $_ }
    }
}
