# What the start, status and stop scripts of a PC work type answer (design
# section 7, How a worker starts, the place pc; SF-WORKER-START-PC-1).
#
# Invoke-SfPcWorkerScript calls these functions. The process calls go to the
# boundary folder (PcWorkerProcess.ps1); the files here are the worker
# folder's own files on this PC: worker.json, exit.json, start-record.json,
# worker-folder.json and clone/.

function Test-SfPcWorkerScriptInput {
    <#
        The input document as a hashtable, or $null when the script refuses
        it (exit code 2): not JSON, not what the worker-script-input schema
        accepts, or for another script.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Json, [Parameter(Mandatory)][string]$Script)
    if (-not $Json) { return $null }
    $in = $null
    try { $in = ConvertFrom-Json -InputObject $Json -AsHashtable -NoEnumerate -ErrorAction Stop } catch { return $null }
    if ($in -isnot [System.Collections.IDictionary]) { return $null }
    if (@(Test-SfWorkTypeDocument -Json $Json -SchemaText (Get-SfWorkerScriptSchemaText -Document input)).Count) { return $null }
    if ($in['schemaVersion'] -ne 1 -or $in['script'] -cne $Script) { return $null }
    $in
}

function Read-SfPcWorkerRecord {
    <#
        worker.json of a worker folder: Id and StartTicks of the worker
        process. Gives 'none' when the folder has no worker.json, and
        'not-known' when the file cannot be read.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder)
    $file = Join-Path $Folder 'worker.json'
    if (-not [System.IO.File]::Exists($file)) { return 'none' }
    try {
        $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -ErrorAction Stop
        $id = $doc['id']
        $ticks = $doc['startTicks']
        if (($id -isnot [int] -and $id -isnot [long]) -or $id -lt 1 -or $id -gt [int]::MaxValue -or ($ticks -isnot [int] -and $ticks -isnot [long]) -or $ticks -le 0) { return 'not-known' }
        [pscustomobject]@{ Id = [int]$id; StartTicks = [long]$ticks }
    }
    catch { 'not-known' }
}

function Read-SfPcWorkerExit {
    <# The exit code in exit.json of a worker folder, 'none' when there is no file, or 'not-known'. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder)
    $file = Join-Path $Folder 'exit.json'
    if (-not [System.IO.File]::Exists($file)) { return 'none' }
    try {
        $code = ([System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -ErrorAction Stop)['exitCode']
        if ($code -isnot [int] -and $code -isnot [long]) { return 'not-known' }
        [long]$code
    }
    catch { 'not-known' }
}

function Write-SfPcStartRecordFile {
    <#
        Writes start-record.json in a worker folder: the job and the comment
        id of the start record that the command checked by its author
        (SF-WORKER-START-PC-1, review finding of 2026-12-05). The start script
        gives that id to the worker, and the worker reads only that comment.

        Why a file in the worker folder, not a field of the worker-script-input
        schema: the command and the start script are one part, the module on
        this PC, and only they write and read the file. The schema is shared
        with the cloud scripts, which refuse every version but 1; a version 2
        would stop them until each target has new copies.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Job,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$StartRecordId
    )
    if (-not [System.IO.Path]::IsPathRooted($Folder)) { throw 'The worker folder is not a full path.' }
    $doc = [ordered]@{ job = $Job; startRecord = $StartRecordId }
    [System.IO.File]::WriteAllText((Join-Path $Folder 'start-record.json'), ($doc | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false))
}

function Write-SfPcWorkerFolderFile {
    <#
        Writes worker-folder.json in a worker folder: the full names of the
        worker that the short folder name leaves out (SF-PC-WORKER-PATH-1).
        The command writes it before the clone, so a folder whose clone
        failed also says whose it is. No code reads it: it is for a person
        who looks at the folders on the PC. The folder name alone finds the
        worker (Get-SfPcWorkerFolder).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Worker
    )
    if (-not [System.IO.Path]::IsPathRooted($Folder)) { throw 'The worker folder is not a full path.' }
    $doc = [ordered]@{
        repository  = $Repository
        job         = $Job
        workType    = [string]$Worker['workType']
        kind        = [string]$Worker['kind']
        round       = [int]$Worker['round']
        startCommit = $(if ($Worker['startCommit']) { [string]$Worker['startCommit'] } else { $null })
        startRecord = [long]$Worker['id']
    }
    [System.IO.File]::WriteAllText((Join-Path $Folder 'worker-folder.json'), ($doc | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false))
}

function Read-SfPcStartRecordFile {
    <# The start record id in start-record.json of a worker folder, when the file is for -Job; else $null. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][long]$Job)
    $file = Join-Path $Folder 'start-record.json'
    if (-not [System.IO.File]::Exists($file)) { return $null }
    try { $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -ErrorAction Stop } catch { return $null }
    if ($doc -isnot [System.Collections.IDictionary]) { return $null }
    $fileJob = $doc['job']
    $id = $doc['startRecord']
    if ($fileJob -isnot [int] -and $fileJob -isnot [long]) { return $null }
    if ($id -isnot [int] -and $id -isnot [long]) { return $null }
    if ([long]$fileJob -ne $Job -or $id -lt 1) { return $null }
    [long]$id
}

function Get-SfPcWorkerScriptAnswer {
    <#
        The result and the reason of one script of a PC work type, for an
        input that Test-SfPcWorkerScriptInput accepted. See
        Invoke-SfPcWorkerScript for the answers.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Script,
        [Parameter(Mandatory)][System.Collections.IDictionary]$InputDocument,
        [Parameter(Mandatory)][string]$WorkType,
        [Parameter(Mandatory)][string]$Tool,
        [Parameter(Mandatory)][string]$AgentFile,
        [Parameter(Mandatory)][string]$Folder
    )
    $say = { param($result, $why) [pscustomobject]@{ Result = $result; Reason = $why } }
    if ([string]$InputDocument['workType'] -cne $WorkType) { return (& $say $(if ($Script -ceq 'start') { 'refused' } else { 'not-known' }) "This script is for the work type $WorkType only.") }
    if ([string]$InputDocument['kind'] -cne 'builder') { return (& $say $(if ($Script -ceq 'start') { 'refused' } else { 'not-known' }) 'This script is for a builder only.') }
    if (-not [System.IO.Path]::IsPathRooted($Folder)) { return (& $say $(if ($Script -ceq 'start') { 'failed' } else { 'not-known' }) 'The worker folder is not a full path.') }

    $record = Read-SfPcWorkerRecord -Folder $Folder
    switch -CaseSensitive ($Script) {
        'start' {
            if ($record -is [string] -and $record -ceq 'not-known') { return (& $say 'failed' 'The script could not read worker.json in the worker folder.') }
            if ($record -isnot [string]) {
                $alive = $null
                try { $alive = Test-SfPcWorkerProcess -Id $record.Id -StartTicks $record.StartTicks } catch { return (& $say 'failed' 'The script could not read the worker process of this folder.') }
                if ($alive) { return (& $say 'already-running' $null) }
                return (& $say 'refused' 'A worker ran in this folder already. The script starts no second worker.')
            }
            $clone = Join-Path $Folder 'clone'
            if (-not [System.IO.Directory]::Exists($clone)) { return (& $say 'failed' 'The worker folder has no clone of the default branch.') }
            $startRecordId = Read-SfPcStartRecordFile -Folder $Folder -Job ([long]$InputDocument['job'])
            if ($null -eq $startRecordId) { return (& $say 'failed' 'The worker folder has no start record id from the command.') }
            $brief = Get-SfPcWorkerBrief -InputDocument $InputDocument -AgentFile $AgentFile -StartRecordId $startRecordId
            $command = Get-SfPcWorkerCommand -Tool $Tool -Brief $brief
            # What runs for the tool, found as the sign-in read finds it
            # (SF-PC-TOOL-SIGNIN-1, re-review of 2026-12-08): the check and
            # the worker run one path. The wrapper runs a script or a program
            # file by its path and gives it the brief whole. A batch file
            # cuts the brief at its first line break, so it starts no worker.
            try { $found = Resolve-SfPcToolProgram -Name $command.FilePath }
            catch { return (& $say 'failed' "The $($command.FilePath) command has no program file on PATH. The script started no worker.") }
            if ($found.Kind -cnotin 'program', 'script') { return (& $say 'failed' "The $($command.FilePath) command on this PC is a batch file (.cmd or .bat). A batch file cuts the brief at its first line break, so the script started no worker.") }
            try { $proc = Start-SfPcWorkerProcess -Folder $Folder -FilePath $found.Path -Arguments $command.Arguments -WorkingDirectory $clone }
            catch { return (& $say 'failed' 'The worker process did not start.') }
            $doc = [ordered]@{ id = $proc.Id; startTicks = $proc.StartTicks; tool = $Tool }
            try { [System.IO.File]::WriteAllText((Join-Path $Folder 'worker.json'), ($doc | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false)) }
            catch {
                # A worker with no worker.json cannot be stopped by the stop
                # script, so the script stops it now.
                try { $null = Stop-SfPcWorkerProcess -Id $proc.Id -StartTicks $proc.StartTicks } catch { $null = $_ }
                return (& $say 'failed' 'The script could not write worker.json. It stopped the worker.')
            }
            return [pscustomobject]@{ Result = 'started'; Reason = $null; WorkerId = "process $($proc.Id)" }
        }
        'status' {
            if ($record -is [string] -and $record -ceq 'none') { return (& $say 'not-running' 'No worker started in this folder on this PC.') }
            if ($record -is [string]) { return (& $say 'not-known' 'The script could not read worker.json in the worker folder.') }
            $alive = $null
            try { $alive = Test-SfPcWorkerProcess -Id $record.Id -StartTicks $record.StartTicks } catch { return (& $say 'not-known' 'The script could not read the worker process.') }
            if ($alive) { return (& $say 'running' $null) }
            $exit = Read-SfPcWorkerExit -Folder $Folder
            if ($exit -is [string] -and $exit -ceq 'none') { return (& $say 'not-running' 'The worker process ended, and it wrote no exit code.') }
            if ($exit -is [string]) { return (& $say 'not-known' 'The script could not read exit.json in the worker folder.') }
            if ($exit -eq 0) { return (& $say 'finished' $null) }
            return (& $say 'failed' "The worker ended with exit code $exit.")
        }
        'stop' {
            if ($record -is [string] -and $record -ceq 'none') { return (& $say 'not-running' 'No worker started in this folder on this PC.') }
            if ($record -is [string]) { return (& $say 'failed' 'The script could not read worker.json, so it could not stop the worker.') }
            try { $done = Stop-SfPcWorkerProcess -Id $record.Id -StartTicks $record.StartTicks }
            catch { return (& $say 'failed' 'The worker process did not end.') }
            if ($done -ceq 'stopped') { return (& $say 'stopped' $null) }
            return (& $say 'not-running' 'The worker process was not running.')
        }
    }
}
