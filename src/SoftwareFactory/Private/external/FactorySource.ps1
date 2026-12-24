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
    <#
        The root of the factory clone this module was loaded from. It throws
        for a module in any other place, and for a folder with no .git of its
        own: git would then answer for the repository around the folder, which
        is not the factory (SF-MODULE-PACKAGE-1). .git is a folder, or the
        file of a git worktree.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $layout = Get-SfModuleLayout -ModuleFolder (Get-SfModuleFolder)
    $from = 'Run the bootstrap from a clone of the factory.'
    switch ($layout.Kind) {
        'package' { throw "The module runs from an installed package, not from a clone of the factory. The package names no commit of the factory. $from" }
        'module-copy' { throw "The module runs from the module copy of a target (.factory/module), not from a factory clone. $from" }
        'unknown' { throw "The module folder $($layout.Folder) is not a clone of the factory. $from" }
    }
    $gitPath = [System.IO.Path]::Combine($layout.Root, '.git')
    if (-not [System.IO.Directory]::Exists($gitPath) -and -not [System.IO.File]::Exists($gitPath)) {
        throw "The folder $($layout.Root) has no .git, so it is not a clone of the factory. $from"
    }
    $layout.Root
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

function Get-SfFactoryMainState {
    <#
        Whether -Commit is on the factory's main branch as the clone knows
        it: the branch refs/remotes/origin/HEAD names, else origin/main.
        Returns OnMain ($true, $false, or $null for not known), Ref (such as
        origin/main) and Reason. Local git only: the clone is not fetched,
        so a commit newer than the clone's origin/main is not on main. A
        copy of a commit off main would put code that no review merged into
        a target (SF-ACTIONS-BOOTSTRAP-1 review).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit)
    $ref = $null
    $sym = Invoke-SfGitBytes -Arguments @('symbolic-ref', '--quiet', 'refs/remotes/origin/HEAD')
    if ($sym.ExitCode -eq 0) { $ref = [System.Text.Encoding]::ASCII.GetString([byte[]]$sym.Bytes).Trim() }
    else {
        $main = Invoke-SfGitBytes -Arguments @('rev-parse', '--verify', '--quiet', 'refs/remotes/origin/main^{commit}')
        if ($main.ExitCode -eq 0) { $ref = 'refs/remotes/origin/main' }
    }
    if (-not $ref -or $ref -cnotmatch '^refs/remotes/origin/[A-Za-z0-9._/-]+$') {
        return @{ OnMain = $null; Ref = $null; Reason = 'The factory clone knows no main branch of origin (refs/remotes/origin/HEAD or origin/main).' }
    }
    $short = $ref -replace '^refs/remotes/', ''
    $anc = Invoke-SfGitBytes -Arguments @('merge-base', '--is-ancestor', $Commit, $ref)
    switch ($anc.ExitCode) {
        0 { return @{ OnMain = $true; Ref = $short; Reason = '' } }
        1 { return @{ OnMain = $false; Ref = $short; Reason = "The commit $($Commit.Substring(0, 7)) is not on $short." } }
    }
    @{ OnMain = $null; Ref = $short; Reason = "git did not say whether the commit $($Commit.Substring(0, 7)) is on $short (code $($anc.ExitCode))." }
}

function Get-SfFactoryCommitRelation {
    <#
        How the commit a target's copy names (-Recorded) stands to the
        clone's commit (-Head), from git merge-base --is-ancestor: older (an
        ancestor of -Head), newer (-Head is its ancestor), sibling (neither),
        or $null when git did not say. Only an older copy is updated
        (SF-ACTIONS-BOOTSTRAP-1 review: "different" is not "newer").
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Recorded,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Head
    )
    $a = Invoke-SfGitBytes -Arguments @('merge-base', '--is-ancestor', $Recorded, $Head)
    if ($a.ExitCode -eq 0) { return 'older' }
    if ($a.ExitCode -ne 1) { return $null }
    $b = Invoke-SfGitBytes -Arguments @('merge-base', '--is-ancestor', $Head, $Recorded)
    switch ($b.ExitCode) {
        0 { return 'newer' }
        1 { return 'sibling' }
    }
    $null
}

function Read-SfFactoryModuleSource {
    <#
    .SYNOPSIS
        Reads the module files of the commit the factory clone is at.
    .DESCRIPTION
        Returns State ok, Commit (HEAD), MainRef (the main branch it is on,
        such as origin/main), Files (path, text, blob: every file of
        src/SoftwareFactory/ and schemas/ at that commit) and Recorded.
        -RecordedCommit is the commit the target's copy names: Recorded then
        holds commit, blobs (path -> blob id at that commit, or null when
        the clone does not have it) and relation (Get-SfFactoryCommitRelation;
        null for the same commit or a commit the clone does not have). A
        recorded value that is not a commit id never reaches git, and gives
        no Recorded.

        It runs no git when the module is not in a factory clone: an installed
        package, or a target's module copy (Get-SfFactoryCloneRoot). It reads
        no file
        when HEAD is not on the factory's main branch (SF-ACTIONS-BOOTSTRAP-1
        review).

        Any failure gives State not-known and Reason: the plan then never
        guesses at the copy (CLAUDE.md hard rule 13). It never throws.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$RecordedCommit)
    try {
        # Throws for a module that is not in a clone, before any git call.
        $null = Get-SfFactoryCloneRoot
        $head = Invoke-SfGitBytes -Arguments @('rev-parse', '--verify', 'HEAD^{commit}')
        if ($head.ExitCode -ne 0) { throw "git could not read the commit of the factory clone (code $($head.ExitCode))." }
        $commit = [System.Text.Encoding]::ASCII.GetString([byte[]]$head.Bytes).Trim()
        if ($commit -cnotmatch '^[0-9a-f]{40}$') { throw "git gave '$commit' as the commit of the factory clone." }
        $main = Get-SfFactoryMainState -Commit $commit
        if ($main.OnMain -ne $true) {
            if ($main.OnMain -eq $false) { throw "The factory clone is at commit $($commit.Substring(0, 7)), which is not on $($main.Ref). The bootstrap copies only a commit on the factory's main branch, so a target never runs code that no review merged." }
            throw "Not known: $($main.Reason)"
        }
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
            $relation = $null
            if ($RecordedCommit -ceq $commit) { $old = [ordered]@{}; foreach ($k in $blobs.Keys) { $old[$k] = $blobs[$k] } }
            else {
                $have = Invoke-SfGitBytes -Arguments @('cat-file', '-e', "$RecordedCommit^{commit}")
                if ($have.ExitCode -eq 0) {
                    $old = Get-SfFactoryTreeBlobs -Commit $RecordedCommit
                    $relation = Get-SfFactoryCommitRelation -Recorded $RecordedCommit -Head $commit
                }
            }
            $recorded = @{ commit = $RecordedCommit; blobs = $old; relation = $relation }
        }
        @{ State = 'ok'; Reason = ''; Commit = $commit; MainRef = $main.Ref; Files = $files; Recorded = $recorded }
    }
    catch { @{ State = 'not-known'; Reason = $_.Exception.Message; Commit = $null; MainRef = $null; Files = @(); Recorded = $null } }
}