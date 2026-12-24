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
    <# The exit code in exit.json of -Folder, or $null when no code can be read yet. #>
    param([Parameter(Mandatory)][string]$Folder)
    try {
        $doc = [System.IO.File]::ReadAllText((Join-Path $Folder 'exit.json')) | ConvertFrom-Json -AsHashtable -ErrorAction Stop
        if ($null -eq $doc) { return $null }
        $doc['exitCode']
    }
    catch { $null }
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
    "Processes that it started and that run now: $(if ($children) { $children } else { 'none' })."
    try {
        foreach ($file in ([System.IO.DirectoryInfo]::new($Folder).GetFiles() | Sort-Object Name)) {
            "File $($file.Name): $($file.Length) bytes, written $($file.LastWriteTimeUtc.ToString('HH:mm:ss.fff')) UTC."
        }
    }
    catch { 'Files of the worker folder: Not known.' }
    foreach ($name in 'exit.json', 'worker.log') {
        $path = Join-Path $Folder $name
        if (-not [System.IO.File]::Exists($path)) { "No $name."; continue }
        $text = try { [System.IO.File]::ReadAllText($path) } catch { "Not known. $($_.Exception.Message)" }
        "Text of ${name}: $(if ($text.Length -gt 1000) { $text.Substring($text.Length - 1000) } else { $text })"
    }
}

function Wait-SfTestWorkerExit {
    <#
        The exit code that the worker wrote. -Process: what
        Start-SfPcWorkerProcess returned (Id and StartTicks). Throws with the
        report when the worker ended and wrote no code, at once, and when
        -Seconds passed. -IsAlive replaces the check of the process in the
        tests of this function.
    #>
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][object]$Process,
        [double]$Seconds = 60,
        [scriptblock]$IsAlive = { param($one) Test-SfTestWorkerAlive -Process $one }
    )
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $code = Read-SfTestExitCode -Folder $Folder
        if ($null -ne $code) { return $code }
        $alive = & $IsAlive $Process
        $what = $null
        if ($alive -is [bool] -and -not $alive) {
            # The worker can write the code between the read above and its
            # end, so an ended worker gets one more read.
            $code = Read-SfTestExitCode -Folder $Folder
            if ($null -ne $code) { return $code }
            $what = 'The worker process ended, and it wrote no exit code'
        }
        elseif ($watch.Elapsed.TotalSeconds -ge $Seconds) {
            $what = if ($null -eq $alive) { 'There is no exit code at the time limit. Not known if the worker process runs' } else { 'There is no exit code at the time limit, and the worker process still runs' }
        }
        if ($what) {
            $now = [DateTime]::UtcNow.ToString('HH:mm:ss.fff')
            throw (@("$what. $([math]::Round($watch.Elapsed.TotalSeconds, 1)) seconds after the start of the wait, at $now UTC.") + @(Get-SfTestWorkerReport -Folder $Folder -Process $Process) -join [Environment]::NewLine)
        }
        Start-Sleep -Milliseconds 200
    }
}
