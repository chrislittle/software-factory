# What the start, status and stop scripts of a PC work type answer (design
# section 7, How a worker starts, the place pc; SF-WORKER-START-PC-1).
#
# Invoke-SfPcWorkerScript calls these functions. The process calls go to the
# boundary folder (PcWorkerProcess.ps1); the files here are the worker
# folder's own files on this PC: worker.json, exit.json, start-record.json,
# worker-folder.json, claim-<token>, run-worker.ps1 and clone/.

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
        # -NoEnumerate: a list with one object in it must stay a list, never
        # read as that object (SF-JSON-LIST-READ-1). A list has no field id: the
        # read of it gives null, or throws in strict mode. Both are not-known.
        $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop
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
        # -NoEnumerate: as in Read-SfPcWorkerRecord. A list has no field
        # exitCode: the read gives null, or throws in strict mode. Both are
        # not-known.
        $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop
        $code = $doc['exitCode']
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
        failed also says whose it is. The folder name alone finds the folder
        (Get-SfPcWorkerFolder), and the start record id in the file says that
        the folder is this worker's (Test-SfPcWorkerFolderOwner). The report
        of the denials reads the names too, and checks them against the name
        of the folder (Read-SfPcDenialWorkerNames).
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

function Get-SfPcFolderLinkWords {
    <#
        The report words for a reason of Get-SfPcFolderLinkProblem, with what
        the owner can do about that reason. They name the worker folder by its
        last two names, never by the full path, which can hold a person's name.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Problem, [Parameter(Mandatory)][string]$Folder)
    $name = "$([System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($Folder)))/$([System.IO.Path]::GetFileName($Folder))"
    if ($Problem -clike '* is a link.*') { return "$Problem If the worker folder $name itself is the link, remove that link." }
    "$Problem Make sure that your account can read the worker folder $name and each folder above it."
}

function Write-SfPcWorkerClaimFile {
    <#
        Makes the worker folder when it is not there, and writes the file
        claim-<token> in it: the token of the claim that the command posts
        next (SF-PC-WORKER-FOLDER-MOVE-1). It deletes nothing: a worker of
        another run can be in the folder.

        Returns $null when the file is written. Returns the reason, and
        writes no file, when the folder or a folder above it is a link
        (Get-SfPcFolderLinkProblem): the file, the clear and the clone would
        then act in another place. Throws when it cannot write.

        Why before the claim: a run can stop just after its claim. Without
        this file, the next run finds a claim and no folder, and that is the
        same picture as a folder that moved. With it, the next run knows that
        this PC posted the claim, so it can say that no worker started.
        Why the token: two runs, or two PCs, can claim one worker, and only
        the lowest claim starts it. The file of a claim that lost proves
        nothing.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9]{16,64}$')][string]$Token)
    if (-not [System.IO.Path]::IsPathRooted($Folder)) { throw 'The worker folder is not a full path.' }
    # The check comes before the folder is made, so nothing is made behind a
    # link. It begins at the first part of the path that is there. A link
    # whose target is gone is there too (the read is of the link). A part
    # that cannot be read ends the walk: the check below gives its reason.
    $there = $Folder
    while ($there) {
        try { $null = Test-SfPcLink -Path $there; break }
        catch [System.IO.FileNotFoundException] { $there = [System.IO.Path]::GetDirectoryName($there) }
        catch [System.IO.DirectoryNotFoundException] { $there = [System.IO.Path]::GetDirectoryName($there) }
        catch { break }
    }
    if (-not $there) { throw 'No part of the path of the worker folder is there.' }
    $problem = Get-SfPcFolderLinkProblem -Path $there
    if ($problem) { return $problem }
    $null = [System.IO.Directory]::CreateDirectory($Folder)
    [System.IO.File]::WriteAllText((Join-Path $Folder "claim-$Token"), 'The Software Factory posted the claim with this token from this PC.', [System.Text.UTF8Encoding]::new($false))
    $null
}

function Get-SfPcWorkerFolderEntry {
    <# The entries of a worker folder, in the order that the file system gives. That order is no rule: the caller sorts. #>
    [CmdletBinding()]
    [OutputType([System.IO.FileSystemInfo])]
    param([Parameter(Mandatory)][string]$Folder)
    [System.IO.DirectoryInfo]::new($Folder).GetFileSystemInfos()
}

function Remove-SfPcWorkerFolderEntry {
    <# Deletes one entry of a worker folder. For a link in the folder it deletes the link, never what the link points to. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.IO.FileSystemInfo]$Entry)
    if ($Entry -is [System.IO.DirectoryInfo]) { [System.IO.Directory]::Delete($Entry.FullName, $true) } else { $Entry.Delete() }
}

function Clear-SfPcWorkerFolder {
    <#
        Deletes everything in a worker folder except the file of the claim
        with -Token, for a new start. Returns $null, or the reason that it
        deleted nothing: the folder or a folder above it is a link
        (Get-SfPcFolderLinkProblem). A list of a linked folder gives the files
        of its target, so the check is here again, just before the list: the
        folder can change while the command waits after its claim. The check
        and the list are two steps, so a change between them is a limit.
        Throws when an entry cannot be deleted.

        With -Root and -WorkTypeEntry, it first keeps the log of the earlier
        worker when no report showed its denials (Copy-SfPcUnshownLog,
        SF-PC-OWN-END-DENIALS-1). That comes after the check for a link, and
        before the first delete. It is a copy: the folder keeps its name, so
        the file of the claim stays in it at every point. When the copy fails,
        the path of the mark of the earlier worker goes into -Lost, and the
        clear goes on.

        The order, for a run that stops partway:
        1. what proves the folder for an earlier claim (the other claim files
           and worker-folder.json). An earlier worker can still run. Without
           its wrapper, the folder would say that it never started;
        2. run-worker.ps1. While an old one is there, the folder says that a
           process of the new claim began;
        3. the rest, with start-record.json last: it says whose log is in the
           folder (Get-SfPcLogRecordId).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9]{16,64}$')][string]$Token, [string]$Root, [System.Collections.IDictionary]$WorkTypeEntry, [System.Collections.Generic.List[string]]$Lost)
    if (-not [System.IO.Path]::IsPathRooted($Folder)) { throw 'The worker folder is not a full path.' }
    $problem = Get-SfPcFolderLinkProblem -Path $Folder
    if ($problem) { return $problem }
    if ($WorkTypeEntry) {
        $failed = Copy-SfPcUnshownLog -Root $Root -Folder $Folder -Entry $WorkTypeEntry
        if ($failed -and $null -ne $Lost) { $Lost.Add($failed) }
    }
    $entries = @(Get-SfPcWorkerFolderEntry -Folder $Folder | Where-Object { $_.Name -cne "claim-$Token" })
    $proofs = @($entries | Where-Object { $_.Name -clike 'claim-*' -or $_.Name -ceq 'worker-folder.json' })
    $wrapper = @($entries | Where-Object { $_.Name -ceq 'run-worker.ps1' })
    $rest = @($entries | Where-Object { $_ -notin $proofs -and $_ -notin $wrapper } | Sort-Object { $_.Name -ceq 'start-record.json' })
    foreach ($entry in $proofs + $wrapper + $rest) { Remove-SfPcWorkerFolderEntry -Entry $entry }
    $null
}

function Test-SfPcWorkerFolderOwner {
    <#
        True when a worker folder on this PC is the folder of one claimed
        worker (SF-PC-WORKER-FOLDER-MOVE-1). One of two files proves it:
        - claim-<token>, with the token of the claim that counts: this PC
          posted that claim (Write-SfPcWorkerClaimFile);
        - worker-folder.json with the id of the start record: the command
          writes it only after its claim won.
        False for anything else: no folder, an empty one, the folder of
        another start record, or a file that it cannot read. The command then
        knows nothing of the worker, and says Not known.

        It reads through a link. An owner can move a folder and leave a link
        to it, and the content still proves the worker. The read, the status
        script and the stop script delete nothing in the folder.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][long]$StartRecordId,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Claim
    )
    $line = ConvertFrom-SfWorkerClaimLine -Body ([string]$Claim['body'])
    if ($null -ne $line -and [System.IO.File]::Exists((Join-Path $Folder "claim-$($line['token'])"))) { return $true }
    # -NoEnumerate: as in Read-SfPcWorkerRecord.
    try { $doc = [System.IO.File]::ReadAllText((Join-Path $Folder 'worker-folder.json')) | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop } catch { return $false }
    if ($doc -isnot [System.Collections.IDictionary]) { return $false }
    $id = $doc['startRecord']
    ($id -is [int] -or $id -is [long]) -and $id -eq $StartRecordId
}

function Get-SfPcWorkerNoRecordState {
    <#
        What a worker folder with no worker.json says about its worker
        (SF-PC-WORKER-FOLDER-MOVE-1):
          ended        run-worker.ps1 and exit.json are there: the wrapper
                       wrote its exit code;
          began        run-worker.ps1 is there and no exit.json: a worker
                       process can have begun, and it can still run;
          not-started  no run-worker.ps1, and a file that the command writes
                       before a start is there: no worker began here;
          not-known    none of these files: the folder says nothing.
        Start-SfPcWorkerProcess writes run-worker.ps1 before the process
        begins, and removes it when no process began. A script that stops
        between that write and the begin leaves the file with no process:
        that reads as began, never as not-started.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Folder)
    if ([System.IO.File]::Exists((Join-Path $Folder 'run-worker.ps1'))) {
        if ([System.IO.File]::Exists((Join-Path $Folder 'exit.json'))) { return 'ended' }
        return 'began'
    }
    if ([System.IO.File]::Exists((Join-Path $Folder 'worker-folder.json'))) { return 'not-started' }
    if ([System.IO.Directory]::Exists($Folder) -and [System.IO.Directory]::GetFiles($Folder, 'claim-*').Count) { return 'not-started' }
    'not-known'
}

function Get-SfPcWorkerEndByHandWords {
    <#
        How a person ends the wait for a worker whose state is Not known: an
        end record posted by hand (design section 7). The words name the
        accounts that count (Test-SfWorkerEndAuthor): an account in owners
        for a builder, and a trusted source of its own kind for a reviewer
        or a security reviewer.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][System.Collections.IDictionary]$Worker)
    $who = switch -CaseSensitive ([string]$Worker['kind']) {
        'reviewer' { 'a trusted source of the kind reviewer' }
        'security-reviewer' { 'a trusted source of the kind securityReviewer' }
        default { 'an account in owners' }
    }
    "If you know that the worker does not run, post an end record. It counts only from $who in the settings file. Post this line as a comment on issue ${Job}: " +
    (New-SfWorkerEndLine -Kind ([string]$Worker['kind']) -Round ([int]$Worker['round']) -StartCommit ([string]$Worker['startCommit']) -Result failed)
}

function Read-SfPcStartRecordFile {
    <# The start record id in start-record.json of a worker folder, when the file is for -Job; else $null. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][long]$Job)
    $file = Join-Path $Folder 'start-record.json'
    if (-not [System.IO.File]::Exists($file)) { return $null }
    # -NoEnumerate: as in Read-SfPcWorkerRecord.
    try { $doc = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop } catch { return $null }
    if ($doc -isnot [System.Collections.IDictionary]) { return $null }
    $fileJob = $doc['job']
    $id = $doc['startRecord']
    if ($fileJob -isnot [int] -and $fileJob -isnot [long]) { return $null }
    if ($id -isnot [int] -and $id -isnot [long]) { return $null }
    if ([long]$fileJob -ne $Job -or $id -lt 1) { return $null }
    [long]$id
}

function Get-SfPcOwnFileState {
    <#
        'plain' for a file of -Path itself, 'none' when nothing has that name,
        and 'other' for everything that the command does not open: a link of
        any kind (a reparse point), a folder, a named pipe or a device, a file
        over -MaxBytes, or an entry that it cannot read. It reads the entry,
        never its target, and it opens nothing: the open of a named pipe waits
        until a process writes to it (SF-PC-OWN-END-DENIALS-1, review finding
        of 2026-12-24).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path, [Parameter()][long]$MaxBytes = [long]::MaxValue)
    try {
        $marks = [System.IO.File]::GetAttributes($Path)
        if ($marks -band ([System.IO.FileAttributes]::ReparsePoint -bor [System.IO.FileAttributes]::Directory -bor [System.IO.FileAttributes]::Device)) { return 'other' }
        # .NET gives a named pipe the attributes of a file. PowerShell adds
        # UnixStat, with the kind of the entry, on a system that has it.
        $entry = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        $stat = $entry.PSObject.Properties['UnixStat']
        if ($null -ne $stat -and [string]$stat.Value.ItemType -cne 'File') { return 'other' }
        if ($entry.Length -gt $MaxBytes) { return 'other' }
        'plain'
    }
    catch [System.IO.FileNotFoundException] { 'none' }
    catch [System.IO.DirectoryNotFoundException] { 'none' }
    catch { 'other' }
}

function Get-SfPcWorkerLogLimit {
    <# The largest worker.log, in bytes, that the status script reads for the permission denials (8 MB). #>
    [CmdletBinding()]
    [OutputType([long])]
    param()
    [long]8388608
}

function ConvertFrom-SfPcWorkerDenials {
    <#
    .SYNOPSIS
        The permission denials in the output of a Claude Code builder
        (SF-PC-BUILDER-GH-DENIED-1).
    .DESCRIPTION
        -Text: worker.log, the output of claude -p --output-format json. The
        wrapper sends stdout and stderr to that one file, so a line from
        stderr can come before the result.

        Returns Known, Denials (each with Tool and Command, or Command $null
        for a tool with no command) and Why (when Known is $false).

        The sources (read 2026-12-08):
        - https://code.claude.com/docs/en/headless.md: json output is the
          result with the session id and metadata; the result message lists
          the denials in permission_denials.
        - https://code.claude.com/docs/en/agent-sdk/typescript.md: a result
          message has type "result", and SDKPermissionDenial has tool_name,
          tool_use_id and tool_input.
        - Measured (probe A, 2026-12-08): the json output has the field
          permission_denials. Its list was empty, so probe A saw no denial.
        - Measured (the fourth sandbox run, 2026-12-10): the tool_input of a
          PowerShell denial has the keys command and description. The key
          command of a Bash denial is still not measured; the Agent SDK page
          gives tool_input no fields. A denial with no command shows its
          tool only.

        The rules:
        - The result is one line that starts with "{" (the last first), or
          the text from the first line that starts with "{" to the end. It is
          one JSON object with type "result".
        - The limits of one read (review finding of 2026-12-24). A worker can
          write its log, and a parse of each line of a long log took minutes.
          So only a line that holds "result" in double quotes is looked at,
          and at most 100 of them, from the last one back. The result of
          Claude Code is one line, and Claude Code prints it when the run
          ends. After it, the log can hold only lines from stderr. So the
          result is lost only when 100 later lines hold that word in double
          quotes. Then the answer is Not known.
        - One parse has no limit of its own time. Its size limits it: a line
          is at most the log, 8 MB (Get-SfPcWorkerLogLimit), and
          ConvertFrom-Json stops at 1024 levels. The slowest text of 8 MB that
          was tried took 4 seconds (Linux, PowerShell 7.5.4, 2026-12-24). The
          lines share the 8 MB, and the text from the first "{" is parsed one
          time more. So a read costs at most two parses of 8 MB.
        - permission_denials must be a list. Each denial has a tool_name that
          is a text that is not empty, and a tool_input that is an object; a
          command, when there is one, is a text.
        - Anything else is Not known: never "no denials" (CLAUDE.md hard
          rule 13). Only a list that was read, and is empty, is no denial.

        The tool name and the command are text from a tool. This function
        only reads them. Get-SfPcWorkerDenialWords makes them safe to show.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    $notKnown = { param($why) [pscustomobject]@{ Known = $false; Denials = @(); Why = $why } }
    $notJson = 'worker.log does not hold the JSON result of Claude Code.'
    $badShape = 'The JSON result of Claude Code has no list of permission denials in the documented shape.'
    if (-not $Text -or -not $Text.Trim()) { return (& $notKnown $notJson) }

    $resultOf = {
        param([string]$candidate)
        try { $parsed = ConvertFrom-Json -InputObject $candidate -AsHashtable -NoEnumerate -ErrorAction Stop } catch { return }
        if ($parsed -is [System.Collections.IDictionary] -and $parsed['type'] -is [string] -and $parsed['type'] -ceq 'result') { $parsed }
    }
    $doc = $null
    # The result on many lines, or with nothing before it.
    $first = [regex]::Match($Text, '(?m)^[ \t]*\{')
    $fromFirst = if ($first.Success) { $Text.Substring($first.Index) }
    $isFirst = $first.Success -and -not $Text.Substring(0, $first.Index).Trim()
    if ($isFirst) { $doc = & $resultOf $fromFirst }
    # The result on one line, from the last line back.
    $at = $Text.Length - 1
    for ($seen = 0; $null -eq $doc -and $at -ge 0; $seen++) {
        $at = $Text.LastIndexOf('"result"', $at, [System.StringComparison]::Ordinal)
        if ($at -lt 0) { break }
        if ($seen -ge 100) { return (& $notKnown 'worker.log has too many lines that can be the JSON result of Claude Code.') }
        $begin = $Text.LastIndexOf("`n", $at) + 1
        $end = $Text.IndexOf("`n", $at)
        $line = $Text.Substring($begin, $(if ($end -lt 0) { $Text.Length } else { $end }) - $begin).Trim()
        if ($line.StartsWith('{', [System.StringComparison]::Ordinal)) { $doc = & $resultOf $line }
        $at = $begin - 1
    }
    if ($null -eq $doc -and $first.Success -and -not $isFirst) { $doc = & $resultOf $fromFirst }
    if ($null -eq $doc) { return (& $notKnown $notJson) }

    $list = $doc['permission_denials']
    if ($list -isnot [System.Collections.IList]) { return (& $notKnown $badShape) }
    $denials = [System.Collections.Generic.List[object]]::new()
    foreach ($one in $list) {
        if ($one -isnot [System.Collections.IDictionary]) { return (& $notKnown $badShape) }
        $tool = $one['tool_name']
        $toolInput = $one['tool_input']
        if ($tool -isnot [string] -or -not $tool) { return (& $notKnown $badShape) }
        if ($toolInput -isnot [System.Collections.IDictionary]) { return (& $notKnown $badShape) }
        $command = $null
        if ($toolInput.Contains('command')) {
            if ($toolInput['command'] -isnot [string]) { return (& $notKnown $badShape) }
            $command = [string]$toolInput['command']
        }
        $denials.Add([pscustomobject]@{ Tool = $tool; Command = $command })
    }
    [pscustomobject]@{ Known = $true; Denials = $denials.ToArray(); Why = $null }
}

function Read-SfPcWorkerDenials {
    <#
        The permission denials in worker.log of a worker folder
        (ConvertFrom-SfPcWorkerDenials). A folder with no worker.log, a file
        that cannot be read, a file over Get-SfPcWorkerLogLimit, or an entry
        that is no plain file (a link, a named pipe) is Not known. worker.log is a file of the worker folder on this PC, never a
        call that leaves the process.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder)
    $notKnown = { param($why) [pscustomobject]@{ Known = $false; Denials = @(); Why = $why } }
    $file = Join-Path $Folder 'worker.log'
    switch (Get-SfPcOwnFileState -Path $file) {
        'none' { return (& $notKnown 'The worker folder has no worker.log.') }
        'other' { return (& $notKnown 'worker.log is a link or no plain file, or the command cannot read it.') }
    }
    $limit = Get-SfPcWorkerLogLimit
    $text = $null
    try {
        if ([System.IO.FileInfo]::new($file).Length -gt $limit) { return (& $notKnown "worker.log is larger than the read limit of $($limit / 1MB) MB.") }
        $text = [System.IO.File]::ReadAllText($file)
    }
    catch { return (& $notKnown 'The script could not read worker.log.') }
    ConvertFrom-SfPcWorkerDenials -Text $text
}

function Get-SfPcWorkerDenialWords {
    <#
        One or two sentences for the permission denials of a Claude Code
        builder (SF-PC-BUILDER-GH-DENIED-1), for the reason of the status
        script. The command reads that reason into the report line of the
        run (Invoke-SfPcWorkerRun), and never posts it on GitHub.

        - Not known: "Permission denials of Claude Code: Not known." and why.
        - No denial: "Claude Code denied no tool call."
        - Denials: the count, then at most 3, each as the tool and the
          command in double quotes, then how many more.

        A tool name and a command are text from a tool: shown, never obeyed.
        ConvertTo-SfPcToolText cleans each one. A tool name is at most 60
        characters and a command at most 200, so the longest reason of the
        status script fits the 1000 characters of the worker-script-result
        schema.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$Read)
    if (-not $Read.Known) { return "Permission denials of Claude Code: Not known. $($Read.Why)" }
    $list = @($Read.Denials)
    if ($list.Count -eq 0) { return 'Claude Code denied no tool call.' }
    $shown = foreach ($d in ($list | Select-Object -First 3)) {
        $tool = ConvertTo-SfPcToolText -Text $d.Tool -MaxChars 60
        if ($null -ne $d.Command) { "$tool ""$(ConvertTo-SfPcToolText -Text $d.Command -MaxChars 200)""" } else { $tool }
    }
    $count = if ($list.Count -eq 1) { '1 tool call' } else { "$($list.Count) tool calls" }
    $words = "Claude Code denied ${count}: " + (@($shown) -join '; ')
    if ($list.Count -gt 3) { $words += "; and $($list.Count - 3) more" }
    $words + '.'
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
    # A folder with no worker.json: 'not-running' only when the files prove
    # that nothing runs, never because the file is missing
    # (SF-PC-WORKER-FOLDER-MOVE-1).
    $noRecord = $null
    if ($Script -cne 'start' -and $record -is [string] -and $record -ceq 'none') {
        $noRecord = Get-SfPcWorkerNoRecordState -Folder $Folder
        if ($noRecord -ceq 'not-started') { return (& $say 'not-running' 'No worker started in this folder on this PC.') }
        if ($noRecord -cne 'ended') {
            $why = if ($noRecord -ceq 'began') { 'The start script began a worker process, and the folder has no worker.json.' } else { 'The folder does not show if a worker started.' }
            return (& $say 'not-known' "$why The worker can still run and push. $(Get-SfPcWorkerEndByHandWords -Job ([long]$InputDocument['job']) -Worker $InputDocument)")
        }
    }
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
            if (-not (Get-SfPcModuleArgument)) { return (& $say 'failed' 'The folder path of the factory module on this PC has a character that a command cannot hold safely. Move the module to a folder with letters, digits and spaces only. The script started no worker.') }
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
            catch {
                # run-worker.ps1 stays only when a process began (Start-SfPcWorkerProcess).
                if ([System.IO.File]::Exists((Join-Path $Folder 'run-worker.ps1'))) { return (& $say 'not-known' 'The script could not tell if the worker process started. The worker can still run and push.') }
                return (& $say 'failed' 'The worker process did not start.')
            }
            $doc = [ordered]@{ id = $proc.Id; startTicks = $proc.StartTicks; tool = $Tool }
            try { [System.IO.File]::WriteAllText((Join-Path $Folder 'worker.json'), ($doc | ConvertTo-Json), [System.Text.UTF8Encoding]::new($false)) }
            catch {
                # A worker with no worker.json cannot be stopped by the stop
                # script, so the script stops it now.
                try { $null = Stop-SfPcWorkerProcess -Id $proc.Id -StartTicks $proc.StartTicks }
                catch { return (& $say 'not-known' 'The script could not write worker.json, and it could not stop the worker. The worker can still run and push.') }
                # Nothing runs now, so the next status must not read a worker that began.
                try { [System.IO.File]::Delete((Join-Path $Folder 'run-worker.ps1')) } catch { $null = $_ }
                return (& $say 'failed' 'The script could not write worker.json. It stopped the worker.')
            }
            return [pscustomobject]@{ Result = 'started'; Reason = $null; WorkerId = "process $($proc.Id)" }
        }
        'status' {
            if ($noRecord -cne 'ended') {
                if ($record -is [string]) { return (& $say 'not-known' 'The script could not read worker.json in the worker folder.') }
                $alive = $null
                try { $alive = Test-SfPcWorkerProcess -Id $record.Id -StartTicks $record.StartTicks } catch { return (& $say 'not-known' 'The script could not read the worker process.') }
                if ($alive) { return (& $say 'running' $null) }
            }
            # The worker ended: a Claude Code builder names each tool call that
            # Claude Code denied (SF-PC-BUILDER-GH-DENIED-1). Copilot CLI 1.0.117
            # documents no output that names a denied call (copilot --help,
            # read 2026-12-08), so the script does not read its log. It says
            # that the denials are Not known: silence would read as "none
            # denied" (SF-PC-COPILOT-DENIALS-1, CLAUDE.md hard rule 13).
            $denials = if ($Tool -ceq 'claude-code') { Get-SfPcWorkerDenialWords -Read (Read-SfPcWorkerDenials -Folder $Folder) }
            else { 'Permission denials of Copilot CLI: Not known. The factory cannot read denied tool calls from the output of Copilot CLI.' }
            $join = { param($first) "$first $denials" }
            $exit = Read-SfPcWorkerExit -Folder $Folder
            if ($exit -is [string] -and $exit -ceq 'none') { return (& $say 'not-running' (& $join 'The worker process ended, and it wrote no exit code.')) }
            if ($exit -is [string]) { return (& $say 'not-known' (& $join 'The script could not read exit.json in the worker folder.')) }
            if ($exit -eq 0) { return (& $say 'finished' $denials) }
            return (& $say 'failed' (& $join "The worker ended with exit code $exit."))
        }
        'stop' {
            if ($noRecord -ceq 'ended') { return (& $say 'not-running' 'The script found no worker process that runs.') }
            if ($record -is [string]) { return (& $say 'failed' 'The script could not read worker.json, so it could not stop the worker.') }
            try { $done = Stop-SfPcWorkerProcess -Id $record.Id -StartTicks $record.StartTicks }
            catch { return (& $say 'failed' 'The worker process did not end.') }
            if ($done -ceq 'stopped') { return (& $say 'stopped' $null) }
            return (& $say 'not-running' 'The script found no worker process that runs.')
        }
    }
}
