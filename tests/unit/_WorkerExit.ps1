# Wait for the exit code of one real worker process, and say what was there
# when the wait fails (SF-PC-SESSION-VARIABLE-FLAKE-1).
#
# A test that waited for exit.json with "the file exists" failed once in a
# full run with "Expected $true, but got $false". That message cannot tell a
# slow start from a worker that ended with no exit code, so nobody could name
# the cause. This wait tells them apart, and its error is the measurement:
# the time, the process, the files of the worker folder and the load.
#
# The file can exist with no text in it: the wrapper makes the file, and then
# writes the text (measured on Linux: 7 of 150 reads right after the file
# appeared were empty). So the wait ends on a code that can be read, not on
# the file.
#
# Dot-source it in BeforeAll, after the import of the module. Not named
# *.Tests.ps1 on purpose: Pester discovers only test files.

function Read-SfTestExitCode {
    <#
        One read of exit.json in -Folder. State: 'code' (Code holds it),
        'no-file', 'no-code' (it was read, and it holds no exit code) or
        'cannot-read' (it is there; the code is Not known). Words says it.
    #>
    param([Parameter(Mandatory)][string]$Folder)
    $path = Join-Path $Folder 'exit.json'
    $text = $null
    try { $text = [System.IO.File]::ReadAllText($path) }
    catch {
        if (-not [System.IO.Path]::Exists($path)) { return [pscustomobject]@{ State = 'no-file'; Code = $null; Words = 'There is no exit.json.' } }
        return [pscustomobject]@{ State = 'cannot-read'; Code = $null; Words = "exit.json is there and cannot be read, so the exit code is Not known. $($_.Exception.Message)" }
    }
    $code = try { ($text | ConvertFrom-Json -AsHashtable -ErrorAction Stop)['exitCode'] } catch { $null }
    if ($null -eq $code) { return [pscustomobject]@{ State = 'no-code'; Code = $null; Words = 'exit.json holds no exit code.' } }
    [pscustomobject]@{ State = 'code'; Code = $code; Words = "The exit code is $code." }
}

function Test-SfTestWorkerAlive {
    <# True or false by the factory's own check, or $null when it cannot say. #>
    param([Parameter(Mandatory)][object]$Process)
    try { & (Get-Module SoftwareFactory) { param($i, $s) Test-SfPcWorkerProcess -Id $i -StartTicks $s } $Process.Id $Process.StartTicks }
    catch { $null }
}

function Get-SfTestWorkerReport {
    <# What the worker folder, the process and the machine look like now, as text. A part that cannot be read says Not known. #>
    param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][object]$Process)
    $load = try { [System.IO.File]::ReadAllText('/proc/loadavg').Trim() } catch { 'Not known' }
    "Process id $($Process.Id). Processors: $([System.Environment]::ProcessorCount). Load: $load. pwsh processes: $(@(Get-Process -Name pwsh -ErrorAction SilentlyContinue).Count)."
    $children = try { @(Get-Process -ErrorAction Stop | Where-Object { $_.Parent -and $_.Parent.Id -eq $Process.Id } | ForEach-Object { "$($_.ProcessName) $($_.Id)" }) -join ', ' } catch { 'Not known' }
    # A process that the tool started has the tool as its parent, or no known
    # parent after the tool ended, so this list cannot show it.
    "Direct child processes of the worker process that run now: $(if ($children) { $children } else { 'none' }). A process that a child started is not in this list."
    try {
        foreach ($file in ([System.IO.DirectoryInfo]::new($Folder).GetFiles() | Sort-Object Name)) {
            "File $($file.Name): $($file.Length) bytes, written $($file.LastWriteTimeUtc.ToString('HH:mm:ss.fff')) UTC."
        }
    }
    catch { 'Files of the worker folder: Not known.' }
    foreach ($name in 'exit.json', 'worker.log') {
        $path = Join-Path $Folder $name
        if ([System.IO.Directory]::Exists($path)) { "$name is a folder, not a file."; continue }
        if (-not [System.IO.File]::Exists($path)) { "No $name."; continue }
        $text = try { [System.IO.File]::ReadAllText($path) } catch { "Not known. $($_.Exception.Message)" }
        "Text of ${name}: $(if ($text.Length -gt 1000) { $text.Substring($text.Length - 1000) } else { $text })"
    }
}

function Wait-SfTestWorkerExit {
    <#
        The exit code that the worker wrote. -Process: what
        Start-SfPcWorkerProcess returned (Id and StartTicks). Throws with the
        report when the worker ended and there is no code, at once, and when
        -Seconds passed. A file that cannot be read is Not known, so the wait
        goes on until -Seconds: on Windows the wrapper itself can hold it for
        a moment. -IsAlive replaces the check of the process in the tests of
        this function.
    #>
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][object]$Process,
        [double]$Seconds = 60,
        [scriptblock]$IsAlive = { param($one) Test-SfTestWorkerAlive -Process $one }
    )
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $read = Read-SfTestExitCode -Folder $Folder
        if ($read.State -eq 'code') { return $read.Code }
        $alive = & $IsAlive $Process
        $ended = $alive -is [bool] -and -not $alive
        $atLimit = $watch.Elapsed.TotalSeconds -ge $Seconds
        if ($ended -or $atLimit) {
            $seconds1 = [math]::Round($watch.Elapsed.TotalSeconds, 1)
            $now = [DateTime]::UtcNow.ToString('HH:mm:ss.fff')
            $report = @(Get-SfTestWorkerReport -Folder $Folder -Process $Process)
            # The code can come during the check of the process, and during
            # the report. So the last read is after both, just before the throw.
            $read = Read-SfTestExitCode -Folder $Folder
            if ($read.State -eq 'code') { return $read.Code }
            if ($atLimit -or $read.State -ne 'cannot-read') {
                $worker = if ($ended) { 'The worker process ended.' } elseif ($null -eq $alive) { 'The time limit passed. Not known if the worker process runs.' } else { 'The time limit passed, and the worker process still runs.' }
                throw (@("$worker $($read.Words) $seconds1 seconds after the start of the wait, at $now UTC.") + $report -join [Environment]::NewLine)
            }
        }
        Start-Sleep -Milliseconds 200
    }
}
