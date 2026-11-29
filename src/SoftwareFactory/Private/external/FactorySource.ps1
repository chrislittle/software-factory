# The factory module as one commit of the factory clone (design section 14.5;
# SF-ACTIONS-BOOTSTRAP-1; CLAUDE.md hard rule 2: git is a process outside this
# one, so its calls live here).
#
# The bootstrap writes a pinned copy of the module into a target that runs the
# GitHub Actions coordinator: src/SoftwareFactory/ and schemas/ of the commit
# the factory clone is at (HEAD), never the working tree, so the copy is
# exactly that commit even when the clone has changes nobody committed. Only
# local git verbs run here: rev-parse, ls-tree, cat-file. None reaches a
# remote.
#
# Each file's bytes are checked against the blob id git gives for it, and must
# be UTF-8: the bootstrap writes each file as text, and the target's blob id of
# the file is then the factory's (Get-SfGitBlobId).

function Get-SfFactoryCloneRoot {
    <# The root of the factory clone this module was loaded from. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' '..' '..'))
}

function Invoke-SfGitBytes {
    <#
        Runs git with -Arguments in the factory clone and gives back ExitCode
        and Bytes (standard output, unchanged). The arguments go to git one
        by one (ProcessStartInfo.ArgumentList), never through a shell. A git
        that is not there throws.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Arguments)
    $info = [System.Diagnostics.ProcessStartInfo]::new('git')
    $info.WorkingDirectory = Get-SfFactoryCloneRoot
    foreach ($a in $Arguments) { $info.ArgumentList.Add($a) }
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($info)
    try {
        $errTask = $proc.StandardError.ReadToEndAsync()
        $buffer = [System.IO.MemoryStream]::new()
        $proc.StandardOutput.BaseStream.CopyTo($buffer)
        # A fixed limit: one git call on one blob ends in well under a minute.
        if (-not $proc.WaitForExit(60000)) { $proc.Kill(); throw "git $($Arguments[0]) did not end in 60 seconds." }
        $null = $errTask.Result
        @{ ExitCode = $proc.ExitCode; Bytes = $buffer.ToArray() }
    }
    finally { $proc.Dispose() }
}

function Get-SfFactoryTreeBlobs {
    <#
        The module files of one commit: path -> blob id, from git ls-tree -r
        -z <commit> -- src/SoftwareFactory schemas. Throws on a file that is
        not a plain or executable file (a link or a submodule), or on a git
        error.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit)
    $out = Invoke-SfGitBytes -Arguments @('ls-tree', '-r', '-z', $Commit, '--', 'src/SoftwareFactory', 'schemas')
    if ($out.ExitCode -ne 0) { throw "git ls-tree ended with code $($out.ExitCode) for commit $Commit." }
    $text = [System.Text.UTF8Encoding]::new($false, $true).GetString([byte[]]$out.Bytes)
    $blobs = [ordered]@{}
    foreach ($record in @($text.Split([char]0) | Where-Object { $_ })) {
        if ($record -cnotmatch '^(?<mode>[0-7]{6}) (?<type>\w+) (?<sha>[0-9a-f]{40})\t(?<path>.+)$') { throw "git ls-tree gave a line the bootstrap does not read: $record" }
        if ($Matches['type'] -cne 'blob' -or $Matches['mode'] -cnotin '100644', '100755') { throw "$($Matches['path']) is not a plain file (mode $($Matches['mode']), $($Matches['type'])). The bootstrap copies only plain files." }
        $blobs[$Matches['path']] = $Matches['sha']
    }
    $blobs
}

function Read-SfFactoryModuleSource {
    <#
    .SYNOPSIS
        Reads the module files of the commit the factory clone is at.
    .DESCRIPTION
        Returns State ok, Commit (HEAD), Files (path, text, blob: every file
        of src/SoftwareFactory/ and schemas/ at that commit) and Recorded.
        -RecordedCommit is the commit the target's copy names: Recorded then
        holds commit and blobs (path -> blob id at that commit), or null
        blobs when the clone does not have it. A recorded value that is not
        a commit id never reaches git, and gives no Recorded.

        Any failure gives State not-known and Reason: the plan then never
        guesses at the copy (CLAUDE.md hard rule 13). It never throws.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$RecordedCommit)
    try {
        $head = Invoke-SfGitBytes -Arguments @('rev-parse', '--verify', 'HEAD^{commit}')
        if ($head.ExitCode -ne 0) { throw "git could not read the commit of the factory clone (code $($head.ExitCode))." }
        $commit = [System.Text.Encoding]::ASCII.GetString([byte[]]$head.Bytes).Trim()
        if ($commit -cnotmatch '^[0-9a-f]{40}$') { throw "git gave '$commit' as the commit of the factory clone." }
        $blobs = Get-SfFactoryTreeBlobs -Commit $commit
        if (-not $blobs.Count) { throw "Commit $commit has no file in src/SoftwareFactory or schemas." }
        $strict = [System.Text.UTF8Encoding]::new($false, $true)
        $files = @(foreach ($path in $blobs.Keys) {
                $sha = [string]$blobs[$path]
                $read = Invoke-SfGitBytes -Arguments @('cat-file', 'blob', $sha)
                if ($read.ExitCode -ne 0) { throw "git could not read $path (code $($read.ExitCode))." }
                $bytes = [byte[]]$read.Bytes
                if ((Get-SfGitBlobIdOfBytes -Bytes $bytes) -cne $sha) { throw "The bytes git gave for $path are not its blob $sha." }
                try { $text = $strict.GetString($bytes) }
                catch { throw "$path is not UTF-8 text. The bootstrap writes each file of the copy as text." }
                @{ path = $path; text = $text; blob = $sha }
            })
        $recorded = $null
        if ($RecordedCommit -and $RecordedCommit -cmatch '^[0-9a-f]{40}$') {
            $old = $null
            if ($RecordedCommit -ceq $commit) { $old = [ordered]@{}; foreach ($k in $blobs.Keys) { $old[$k] = $blobs[$k] } }
            else {
                $have = Invoke-SfGitBytes -Arguments @('cat-file', '-e', "$RecordedCommit^{commit}")
                if ($have.ExitCode -eq 0) { $old = Get-SfFactoryTreeBlobs -Commit $RecordedCommit }
            }
            $recorded = @{ commit = $RecordedCommit; blobs = $old }
        }
        @{ State = 'ok'; Reason = ''; Commit = $commit; Files = $files; Recorded = $recorded }
    }
    catch { @{ State = 'not-known'; Reason = $_.Exception.Message; Commit = $null; Files = @(); Recorded = $null } }
}
