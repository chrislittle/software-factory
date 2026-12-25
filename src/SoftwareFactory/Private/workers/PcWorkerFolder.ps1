# Whether a worker folder on this PC is behind a link (design section 7, How
# the PC command works; SF-PC-WORKER-FOLDER-MOVE-1, SF-PC-WORKER-FOLDERS-1).
#
# These are files of the factory on this PC: no call here leaves the process.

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
