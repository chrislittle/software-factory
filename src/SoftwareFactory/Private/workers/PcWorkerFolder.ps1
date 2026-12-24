# How the PC command removes worker folders (design section 7, How a worker
# folder goes away; SF-PC-WORKER-FOLDERS-1).
#
# A wrong delete on the owner's PC is the worst outcome here. So:
# - Doubt keeps the folder. Each read that fails is Not known, and Not known
#   deletes nothing.
# - Only a folder that the factory made: its name comes from
#   Get-SfPcWorkerFolder, and worker-folder.json in it gives that same name.
# - No link that is there is followed. A worker writes in its folder, so any
#   entry there can be a symbolic link or a junction. Each delete call here
#   deletes one entry and never recurses: Directory.Delete with recursive
#   false, or File.Delete. Before each list and each change (a delete, a move
#   aside, the read-only mark, the lock file, a new folder), every folder of
#   the path is read for a link, and the entry itself where the call follows
#   it. A link that comes between that read and the call is the limit
#   (Remove-SfPcTree).
# - One rule for the start and for the clean-up: a folder is first moved aside
#   to a name that no start uses. A start into the same folder then never
#   meets a delete that still runs.
#
# These are files of the factory on this PC: no call here leaves the process.

function Get-SfPcFolderEntries {
    <#
        The entries of one folder, never of a folder below it. Hidden and
        system entries too: the default of .NET leaves them out. An entry that
        cannot be read throws.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $options = [System.IO.EnumerationOptions]::new()
    $options.AttributesToSkip = [System.IO.FileAttributes]0
    $options.IgnoreInaccessible = $false
    $options.RecurseSubdirectories = $false
    [System.IO.DirectoryInfo]::new($Path).GetFileSystemInfos('*', $options)
}

function Test-SfPcLink {
    <# True when the entry is a link of any kind: a symbolic link, a junction or a mount point (a reparse point). Reads the entry, never its target. Throws when it cannot. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Path)
    ([System.IO.File]::GetAttributes($Path) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
}

function Get-SfPcFolderLinkProblem {
    <#
        The reason that the command deletes nothing under -Path, or $null:
        -Path itself or a folder above it is a link, or one of them cannot be
        read. The worker root and the folders above it count too: with a link
        there, the command cannot say where a delete acts.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)
    $at = [System.IO.Path]::GetFullPath($Path)
    while ($at) {
        try { $isLink = Test-SfPcLink -Path $at }
        catch { return 'Not known: the command could not read a folder in the path of the worker folder.' }
        if ($isLink) { return 'Not known: a folder in the path of the worker folder is a link. Set SF_PC_WORKER_ROOT to the full path with no link.' }
        $at = [System.IO.Path]::GetDirectoryName($at)
    }
    $null
}

function Get-SfPcFolderProcessProblem {
    <#
        The reason that the worker process of a folder can still run, or $null
        when the files and the processes prove that it does not:
        - no worker.json and no run-worker.ps1: no worker began. The start
          script writes run-worker.ps1 before it begins the process;
        - exit.json with an exit code, and no process that answers as the
          worker: the wrapper writes it as its last step;
        - worker.json, and no process has its id.
        A process that has the id with another start time proves nothing
        alone. On Linux, .NET gave another start time for one process to each
        process that asked (measured on 2026-12-24, 4 reads, 4 answers), so
        a worker that runs can look like another process there.
        The worker process is the wrapper. A process that the tool left behind
        is not seen (SF-PC-WORKER-CHILD-PROCESS-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Folder)
    $ended = (Read-SfPcWorkerExit -Folder $Folder) -is [long]
    $byHand = 'If you know that the worker does not run, delete the folder {0}/{1} in the worker root.' -f [System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($Folder)), [System.IO.Path]::GetFileName($Folder)
    $record = Read-SfPcWorkerRecord -Folder $Folder
    if ($record -is [string]) {
        if ($record -ceq 'none') {
            try { $names = @(Get-SfPcFolderEntries -Path $Folder | ForEach-Object { $_.Name }) } catch { return 'Not known: the command could not read the worker folder.' }
            if ($names -notcontains 'worker.json' -and ($ended -or $names -notcontains 'run-worker.ps1')) { return $null }
        }
        return "Not known: the command could not read which process the worker had. $byHand"
    }
    try {
        $alive = Test-SfPcWorkerProcess -Id $record.Id -StartTicks $record.StartTicks
        $idRuns = Test-SfPcProcessId -Id $record.Id
    }
    catch { return 'Not known: the command could not read the worker process.' }
    if ($alive -isnot [bool] -or $idRuns -isnot [bool]) { return 'Not known: the command could not read the worker process.' }
    if ($alive) { return 'The process of the worker still runs.' }
    if ($idRuns -and -not $ended) { return "Not known: a process with the id of the worker runs, and the folder has no exit code of the worker. $byHand" }
    $null
}

function Get-SfPcFolderProblem {
    <# The one rule for the start and for the clean-up: why a worker folder that is there must stay, or $null (Get-SfPcFolderLinkProblem, Get-SfPcFolderProcessProblem). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Folder)
    $link = Get-SfPcFolderLinkProblem -Path $Folder
    if ($link) { return $link }
    Get-SfPcFolderProcessProblem -Folder $Folder
}

function Invoke-SfPcWithFolderLock {
    <#
        Runs -Action while this process holds the file .folders.lock in the
        worker root open, with no sharing. Two PC commands then never move or
        make worker folders at the same moment. The system closes the file when
        the process ends, so a run that stops leaves no lock. The action is
        short: a move and small files, never a clone or a delete of a tree.
        Throws when the lock is not free within 5 seconds.
        The action runs in a child scope: the names here start with $sfFolder.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][scriptblock]$Action)
    $sfFolderFile = Join-Path $Root '.folders.lock'
    $sfFolderLock = $null
    # The open makes the file: behind a link it would make one in another place.
    Assert-SfPcNoLinkAbove -Path $sfFolderFile -Itself
    for ($sfFolderTry = 0; $null -eq $sfFolderLock; $sfFolderTry++) {
        try { $sfFolderLock = [System.IO.FileStream]::new($sfFolderFile, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None) }
        catch {
            if ($sfFolderTry -ge 25) { throw 'Not known: another run of the command holds the worker folders.' }
            Start-Sleep -Milliseconds 200
        }
    }
    try { & $Action }
    finally { $sfFolderLock.Dispose() }
}

function Move-SfPcFolderAside {
    <#
        Gives a folder a new name beside its old one, <name>-old-<8 hex
        characters>, and returns the new path. Nothing starts a worker in a
        folder of that name. A move that fails throws, and the folder stays.
        The folder and each folder above it are read for a link just before the
        move: with a link above, the move would rename a folder outside the
        worker root.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)
    $aside = '{0}-old-{1}' -f $Path, [guid]::NewGuid().ToString('n').Substring(0, 8)
    Assert-SfPcNoLinkAbove -Path $Path -Itself
    [System.IO.Directory]::Move($Path, $aside)
    $aside
}

function New-SfPcWorkerFolder {
    <#
        Makes the empty folder of a worker that starts now, with
        worker-folder.json in it. A folder with that name from an earlier start
        moves aside; the clean-up deletes it when its own conditions hold.
        Throws when that folder must stay (Get-SfPcFolderProblem).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Worker
    )
    $null = [System.IO.Directory]::CreateDirectory($Root)
    Invoke-SfPcWithFolderLock -Root $Root -Action {
        if ([System.IO.Directory]::Exists($Folder)) {
            $problem = Get-SfPcFolderProblem -Folder $Folder
            if ($problem) { throw $problem }
            $null = Move-SfPcFolderAside -Path $Folder
        }
        Assert-SfPcNoLinkAbove -Path $Folder -Itself
        $null = [System.IO.Directory]::CreateDirectory($Folder)
        Write-SfPcWorkerFolderFile -Folder $Folder -Repository $Repository -Job $Job -Worker $Worker
    }
}

function Test-SfPcEntryPath {
    <#
        True when -Name in the folder -Directory is a plain path: the system
        reads the text of it as that one entry. Windows drops a dot or a space
        at the end of a name when it reads a path (not measured here). So an
        entry named ".. " could stand for the folder above: it is refused.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Directory, [Parameter(Mandatory)][string]$Name)
    if ($Name -match '^\.+\s*$') { return $false }
    $path = [System.IO.Path]::Join($Directory, $Name)
    [string]::Equals([System.IO.Path]::GetFullPath($path), $path, [System.StringComparison]::Ordinal) -and
        [string]::Equals([System.IO.Path]::GetDirectoryName($path), $Directory, [System.StringComparison]::Ordinal)
}

function Remove-SfPcDiskEntry {
    <# Deletes one entry: a file, an empty folder, or a link itself. It never recurses: a folder that holds something throws. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][bool]$IsFolder)
    if ($IsFolder) { [System.IO.Directory]::Delete($Path, $false) } else { [System.IO.File]::Delete($Path) }
}

function Set-SfPcDiskMarks {
    <# Sets the attributes of one entry. The call follows a link: the caller checks the entry itself first. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][System.IO.FileAttributes]$Marks)
    [System.IO.File]::SetAttributes($Path, $Marks)
}

function Assert-SfPcNoLinkAbove {
    <#
        Throws an InvalidOperationException when a folder above -Path is a
        link, up to the root of the drive. The system goes through such a link
        for every call on -Path. A part that is not there is no link.
        -Itself: -Path must be no link too. For a delete it is left out: the
        delete of a link deletes the link and does not follow it. A call that
        follows a link in the last part of the path (the read-only mark, the
        open of a file) needs it, and so does the move of a folder.
        This read and the next call are two steps (Remove-SfPcTree).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter()][switch]$Itself)
    $at = if ($Itself) { $Path } else { [System.IO.Path]::GetDirectoryName($Path) }
    while ($at) {
        try { $isLink = Test-SfPcLink -Path $at }
        catch [System.IO.FileNotFoundException] { $isLink = $false }
        catch [System.IO.DirectoryNotFoundException] { $isLink = $false }
        if ($isLink) { throw [System.InvalidOperationException]::new('Not known: a file or a folder became a link while the command worked. The command stopped there.') }
        $at = [System.IO.Path]::GetDirectoryName($at)
    }
}

function Remove-SfPcEntry {
    <#
        Deletes one entry (Remove-SfPcDiskEntry), with a check for a link above
        it before each call that changes something (Assert-SfPcNoLinkAbove).
        git writes its objects read-only. Windows refuses the delete of a
        read-only file (not measured here, SF-PC-WORKER-FOLDERS-WINDOWS-1). So
        after a refusal the read-only mark goes, and the delete runs once more.
        Never for a link, and never for a file with more than one name (a hard
        link): the mark belongs to the file, and another name of it can be
        outside the worker root. PowerShell gives the link type of a file.
        An entry that is already gone is deleted.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][bool]$IsFolder)
    Assert-SfPcNoLinkAbove -Path $Path
    try { Remove-SfPcDiskEntry -Path $Path -IsFolder $IsFolder }
    catch {
        $refused = $_
        try { $marks = [System.IO.File]::GetAttributes($Path) }
        catch [System.IO.FileNotFoundException] { return }
        catch [System.IO.DirectoryNotFoundException] { return }
        $readOnly = [System.IO.FileAttributes]::ReadOnly
        if (($marks -band [System.IO.FileAttributes]::ReparsePoint) -or -not ($marks -band $readOnly)) { throw $refused }
        if ((Get-Item -LiteralPath $Path -Force -ErrorAction Stop).LinkType) { throw $refused }
        Assert-SfPcNoLinkAbove -Path $Path -Itself
        Set-SfPcDiskMarks -Path $Path -Marks ($marks -band (-bnot $readOnly))
        Assert-SfPcNoLinkAbove -Path $Path
        Remove-SfPcDiskEntry -Path $Path -IsFolder $IsFolder
    }
}

function Remove-SfPcTree {
    <#
        Deletes -Path and what is in it, and follows no link: a link goes, its
        target stays. Returns $null when all of it is gone, else the reason. It
        goes on after an entry that it cannot delete. It stops at -Until
        (Get-SfCoordinatorClock), and at the first folder of the path that
        became a link. The next run goes on from there.

        The limit: each call names its entry by the whole path. The check of
        every folder of that path comes just before each list and each change,
        but the check and the call are two steps. A process that puts a link in
        the path between the two sends that one call through the link. The next
        check stops the delete.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][DateTimeOffset]$Until)
    $stack = [System.Collections.Generic.Stack[object]]::new()
    $stack.Push(@($Path, $false))
    while ($stack.Count) {
        if ((Get-SfCoordinatorClock) -ge $Until) { return 'Not known: the run reached its time limit before the delete ended.' }
        $at, $emptied = $stack.Pop()
        # An entry that stays needs no word here: the folder above it then
        # refuses to go, and the read at the end finds -Path.
        try {
            $marks = [System.IO.File]::GetAttributes($at)
            $isFolder = ($marks -band [System.IO.FileAttributes]::Directory) -ne 0
            if ($isFolder -and -not $emptied -and -not ($marks -band [System.IO.FileAttributes]::ReparsePoint)) {
                $stack.Push(@($at, $true))
                Assert-SfPcNoLinkAbove -Path $at
                foreach ($entry in @(Get-SfPcFolderEntries -Path $at)) {
                    if (Test-SfPcEntryPath -Directory $at -Name $entry.Name) { $stack.Push(@($entry.FullName, $false)) }
                }
            }
            else { Remove-SfPcEntry -Path $at -IsFolder $isFolder }
        }
        catch [System.InvalidOperationException] { return $_.Exception.Message }
        catch { $null = $_ }
    }
    # The answer "gone" comes from a read, never from calls that gave no error.
    try { Assert-SfPcNoLinkAbove -Path $Path; $null = [System.IO.File]::GetAttributes($Path) }
    catch [System.InvalidOperationException] { return $_.Exception.Message }
    catch [System.IO.FileNotFoundException] { return $null }
    catch [System.IO.DirectoryNotFoundException] { return $null }
    catch { $null = $_ }
    'Not known: the command could not delete every file.'
}

function Remove-SfPcWorkerFolder {
    <#
        Deletes a worker folder that was moved aside. worker.json and
        worker-folder.json go last, so a delete that stops leaves a folder
        that the next run still knows. Returns $null, or the reason that it is
        not gone.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][DateTimeOffset]$Until)
    $failed = 'Not known: the command could not delete every file.'
    try {
        $last = 'worker.json', 'worker-folder.json'
        $problem = Get-SfPcFolderLinkProblem -Path $Path
        if ($problem) { return $problem }
        foreach ($entry in @(Get-SfPcFolderEntries -Path $Path)) {
            if ($last -contains $entry.Name) { continue }
            $why = if (Test-SfPcEntryPath -Directory $Path -Name $entry.Name) { Remove-SfPcTree -Path $entry.FullName -Until $Until } else { $failed }
            if ($why) { $problem = $why }
            # Something changes the folder while the command deletes: delete no more.
            if ($why -clike 'Not known: a file or a folder became a link*') { return $why }
        }
        if ($problem) { return $problem }
        foreach ($name in $last) { Remove-SfPcEntry -Path (Join-Path $Path $name) -IsFolder $false }
        Remove-SfPcEntry -Path $Path -IsFolder $true
    }
    catch [System.InvalidOperationException] { return $_.Exception.Message }
    catch { return $failed }
    $null
}

function Read-SfPcWorkerFolderFile {
    <#
        The names in worker-folder.json of a folder in the worker root, or
        $null when they do not prove that the factory made the folder. The proof:
        Get-SfPcWorkerFolder gives, for those names, the job folder and the
        name that this folder has (without the end that Move-SfPcFolderAside
        adds).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$Folder)
    try {
        $file = Join-Path $Folder 'worker-folder.json'
        if ((Test-SfPcLink -Path $file) -or [System.IO.FileInfo]::new($file).Length -gt 65536) { return $null }
        # -NoEnumerate: as in Read-SfPcWorkerRecord.
        $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop
        if ($doc -isnot [System.Collections.IDictionary]) { return $null }
        foreach ($name in 'job', 'round', 'startRecord') { if ($doc[$name] -isnot [int] -and $doc[$name] -isnot [long]) { return $null } }
        foreach ($name in 'repository', 'workType', 'kind') { if ($doc[$name] -isnot [string]) { return $null } }
        if ($doc['job'] -lt 1 -or $doc['startRecord'] -lt 1) { return $null }
        if ($null -ne $doc['startCommit'] -and $doc['startCommit'] -isnot [string]) { return $null }
        $made = Get-SfPcWorkerFolder -Root $Root -Repository $doc['repository'] -Job $doc['job'] -Worker $doc
        $leaf = [System.IO.Path]::GetFileName($Folder) -creplace '-old-[0-9a-f]{8}\z', ''
        if ($leaf -cne [System.IO.Path]::GetFileName($made)) { return $null }
        if ([System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($Folder)) -cne [System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($made))) { return $null }
        $doc
    }
    catch { $null }
}

function Get-SfPcCloneNames {
    <# The names in a worker folder that hold its clone: clone, and a clone that was moved aside. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder)
    Get-SfPcFolderEntries -Path $Folder | ForEach-Object { $_.Name } | Where-Object { $_ -cmatch '\Aclone(-old-[0-9a-f]{8})?\z' }
}

function Get-SfPcFolderList {
    <#
        The worker folders in the worker root. Returns Folders (each with Path,
        Names, HasClone and MadeAt, the write time of worker-folder.json) and
        Unknown, the count of the folders that the command cannot read as its
        own. A link is never entered. An empty folder counts nowhere.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root)
    $unknown = 0
    $folders = [System.Collections.Generic.List[object]]::new()
    foreach ($jobFolder in @(Get-SfPcFolderEntries -Path $Root | Where-Object { $_ -is [System.IO.DirectoryInfo] })) {
        try {
            if ($jobFolder.Name -cnotmatch '\A[0-9a-f]{12}\z' -or (Test-SfPcLink -Path $jobFolder.FullName)) { $unknown++; continue }
            $inside = @(Get-SfPcFolderEntries -Path $jobFolder.FullName | Where-Object { $_ -is [System.IO.DirectoryInfo] })
        }
        catch { $unknown++; continue }
        foreach ($one in $inside) {
            try {
                if (Test-SfPcLink -Path $one.FullName) { $unknown++; continue }
                if (-not @(Get-SfPcFolderEntries -Path $one.FullName).Count) { continue }
                $names = Read-SfPcWorkerFolderFile -Root $Root -Folder $one.FullName
                if ($null -eq $names) { $unknown++; continue }
                $folders.Add([pscustomobject]@{
                        Path     = $one.FullName
                        Names    = $names
                        HasClone = [bool]@(Get-SfPcCloneNames -Folder $one.FullName).Count
                        MadeAt   = [DateTimeOffset]::new([System.IO.File]::GetLastWriteTimeUtc((Join-Path $one.FullName 'worker-folder.json')))
                    })
            }
            catch { $unknown++ }
        }
    }
    [pscustomobject]@{ Folders = $folders.ToArray(); Unknown = $unknown }
}

function Get-SfPcFolderDecision {
    <#
        What the job ticket lets the command delete of one worker folder.
        -Names: worker-folder.json. -Issue and -Comments: the job ticket, read
        fresh. Pure. Returns:
          Delete  'nothing'; 'clone' (the job ticket is closed and has the end
                  record of the worker); or 'folder' (also -KeepDays days
                  passed since the later of the two);
          Reason  why something stays that the owner must know, or $null.
        The times are those of GitHub, the clock is that of this PC. A time
        that cannot be read, or that is after the clock, never gives 'folder'.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Names,
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter(Mandatory)][DateTimeOffset]$Now,
        [Parameter(Mandatory)][int]$KeepDays
    )
    $say = { param($delete, $why) [pscustomobject]@{ Delete = $delete; Reason = $why } }
    # An issue that moved to another repository can answer with another number.
    if ($Issue -isnot [System.Collections.IDictionary] -or $Issue['number'] -ne $Names['job'] -or $Issue['state'] -cnotin 'open', 'closed') { return (& $say 'nothing' 'Not known: the command could not read the state of the job ticket.') }
    if ($Issue['state'] -ceq 'open') { return (& $say 'nothing' $null) }
    $sources = @(@($TrustedSources) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'coordinator' })
    $read = Get-SfJobWorkers -Comments $Comments -CoordinatorSources $sources -TrustedSources $TrustedSources -Owners $Owners
    $mine = @($read.Workers | Where-Object { $_['id'] -eq $Names['startRecord'] })
    if (-not $read.Known -or $mine.Count -ne 1) { return (& $say 'nothing' 'Not known: the command could not read the records of the worker on the job ticket.') }
    foreach ($field in 'kind', 'round', 'startCommit', 'workType') {
        if ([string]$mine[0][$field] -cne [string]$Names[$field]) { return (& $say 'nothing' 'Not known: the start record on the job ticket is not the one of the worker folder.') }
    }
    if ($mine[0]['state'] -cnotin 'finished', 'failed') { return (& $say 'nothing' 'The job ticket is closed, and it has no end record of the worker.') }
    # Each end line of such a worker counts here, from any account: one more
    # time can only keep the log longer.
    $times = @(
        , @('the job ticket closed', $Issue['closed_at'])
        foreach ($c in @($Comments)) {
            $end = ConvertFrom-SfWorkerEndRecord -Body ([string]$c['body'])
            if ($null -ne $end -and $end['kind'] -ceq $Names['kind'] -and $end['round'] -eq $Names['round'] -and [string]$end['startCommit'] -ceq [string]$Names['startCommit']) { , @('the worker ended', $c['created_at']) }
        }
    )
    $due = $true
    foreach ($time in $times) {
        $what, $value = $time
        $at = ConvertTo-SfLockTime -Value $value
        if ($null -eq $at) { return (& $say 'clone' "Not known: the command could not read when $what.") }
        if ($at -gt $Now) { return (& $say 'clone' "Not known: $what at a time after the clock of this PC.") }
        if (($Now - $at).TotalDays -lt $KeepDays) { $due = $false }
    }
    & $say $(if ($due) { 'folder' } else { 'clone' }) $null
}

function Invoke-SfPcFolderCleanup {
    <#
    .SYNOPSIS
        Deletes what the ended PC workers of one target left on this PC, and
        returns the report lines.
    .DESCRIPTION
        The last step of Invoke-SfPcWorkerRun. -OpenJobs: the numbers of the
        open issues that the run read; their folders cost no more reads. -Began:
        the start of the run, for its time limit.

        A folder can go only when, each read fresh: the job ticket is closed,
        it has the end record of the worker, and no process of the worker runs.
        Then the clone goes at once. The other files, with worker.log, stay for
        FolderDays days. One folder costs one read of the issue and one of its
        comments, and a run reads at most MaxFolders folders. Each run
        takes them in a new random order. So folders that stay never block the
        others for good, whatever the time between two runs, and also after a
        run that stopped. No run has to remember where the last one ended.

        Nothing here ends the run: each failure is a line.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter()][AllowNull()][AllowEmptyCollection()][long[]]$OpenJobs,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter(Mandatory)][DateTimeOffset]$Began
    )
    $limits = Get-SfPcWorkerLimits
    $until = $Began.AddSeconds($limits.TaskSeconds - $limits.MarginSeconds)
    try {
        $Root = [System.IO.Path]::TrimEndingDirectorySeparator([System.IO.Path]::GetFullPath($Root))
        if (-not [System.IO.Directory]::Exists($Root)) { return }
        $problem = Get-SfPcFolderLinkProblem -Path $Root
        if ($problem) { return "The worker folders stay. $problem" }
        $list = Get-SfPcFolderList -Root $Root
    }
    catch { return 'The worker folders stay. Not known: the command could not read the worker root.' }
    if ($list.Unknown) { "Not known: the command cannot read what $($list.Unknown) of the folders in the worker root are. They stay." }

    $now = Get-SfCoordinatorClock
    $wait = @($list.Folders | Where-Object {
            # A clone is gone and the folder is younger than the wait: nothing can be due.
            $young = -not $_.HasClone -and $_.MadeAt -le $now -and ($now - $_.MadeAt).TotalDays -lt $limits.FolderDays
            $_.Names['repository'] -eq $Repository -and $OpenJobs -notcontains $_.Names['job'] -and -not $young
        })
    if (-not $wait.Count) { return }
    $done = 0
    foreach ($one in @($wait | Get-Random -Count $wait.Count)) {
        if ($done -ge $limits.MaxFolders -or -not (Test-SfPcRunHasTime -Elapsed ((Get-SfCoordinatorClock) - $Began).TotalSeconds -Step folder)) {
            "The worker folders that wait for the next run: $($wait.Count - $done)."
            return
        }
        $done++
        $names = $one.Names
        $head = "Issue $($names['job']), $(Get-SfPcWorkerKindWord -Kind $names['kind']), round $($names['round'])"
        try {
            $comments = $null
            $issue = $null
            try {
                $issue = Read-SfCoordinatorIssue -Repository $Repository -Issue $names['job']
                if ($issue -is [System.Collections.IDictionary] -and $issue['state'] -ceq 'closed') { $comments = Read-SfCoordinatorComments -Repository $Repository -Issue $names['job'] }
            }
            catch { "${head}: Not known: the command could not read the job ticket. The worker folder stays."; continue }
            $decision = Get-SfPcFolderDecision -Names $names -Issue $issue -Comments $comments -TrustedSources $TrustedSources -Owners $Owners -Now (Get-SfCoordinatorClock) -KeepDays $limits.FolderDays
            if ($decision.Reason) { "${head}: $($decision.Reason) $(if ($decision.Delete -ceq 'clone') { 'The log of the worker stays.' } else { 'The worker folder stays.' })" }
            if ($decision.Delete -ceq 'nothing' -or ($decision.Delete -ceq 'clone' -and -not $one.HasClone)) { continue }

            # The last checks and the move are one step for every PC command.
            $state = @{ Path = $one.Path; Problem = $null }
            Invoke-SfPcWithFolderLock -Root $Root -Action {
                $state.Problem = Get-SfPcFolderProblem -Folder $state.Path
                if ($state.Problem) { return }
                # A start can have made this folder new since the list.
                $again = Read-SfPcWorkerFolderFile -Root $Root -Folder $state.Path
                if ($null -eq $again -or $again['startRecord'] -ne $names['startRecord']) { $state.Problem = 'Not known: the worker folder changed while the command read the job ticket.'; return }
                if ($decision.Delete -ceq 'folder') {
                    if ($state.Path -cnotmatch '-old-[0-9a-f]{8}\z') { $state.Path = Move-SfPcFolderAside -Path $state.Path }
                }
                elseif (@(Get-SfPcCloneNames -Folder $state.Path) -ccontains 'clone') {
                    $clone = Join-Path $state.Path 'clone'
                    # A clone that is a link: the link goes here, and no folder moves.
                    if (Test-SfPcLink -Path $clone) { Remove-SfPcEntry -Path $clone -IsFolder ([bool]([System.IO.File]::GetAttributes($clone) -band [System.IO.FileAttributes]::Directory)) }
                    else { $null = Move-SfPcFolderAside -Path $clone }
                }
            }
            if ($state.Problem) { "${head}: $($state.Problem) The worker folder stays."; continue }

            if ($decision.Delete -ceq 'folder') {
                $why = Remove-SfPcWorkerFolder -Path $state.Path -Until $until
                if (-not $why) {
                    # The job folder goes with its last worker folder. A folder that is not empty refuses.
                    try { Invoke-SfPcWithFolderLock -Root $Root -Action { Remove-SfPcEntry -Path ([System.IO.Path]::GetDirectoryName($state.Path)) -IsFolder $true } } catch { $null = $_ }
                }
                $what = 'the worker folder'
            }
            else {
                $why = $null
                # A clone moved aside only: a start can have made a new clone since the lock.
                foreach ($name in @(Get-SfPcCloneNames -Folder $state.Path | Where-Object { $_ -cne 'clone' })) {
                    $said = Remove-SfPcTree -Path (Join-Path $state.Path $name) -Until $until
                    if ($said) { $why = $said }
                }
                $what = 'the clone of the worker'
            }
            if ($why) { "${head}: The command did not delete all of $what. $why The next run tries again." }
            else { "${head}: The job ticket is closed. The command deleted $what." }
        }
        catch [System.InvalidOperationException] { "${head}: $($_.Exception.Message) The next run tries again." }
        catch { "${head}: Not known: the command could not delete the worker folder. The next run tries again." }
    }
}
