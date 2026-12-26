#Requires -Version 7
<#
.SYNOPSIS
    Makes the folder of the module package for the PowerShell Gallery. It
    publishes nothing.

.DESCRIPTION
    Design section 14.6, What the package holds (SF-MODULE-PACKAGE-1). It
    makes <OutputFolder>/SoftwareFactory with:

    - every file of src/SoftwareFactory;
    - the files that the module reads from the folders around it, at the same
      paths: schemas/, the files of src/app that Start-SfApp serves, and
      docs/agent-guide.md;
    - LICENSE: the licence asks for its text in each copy;
    - the mark factory-package.txt, by which the module knows that it is an
      installed package.

    The repository holds one copy of each file, and this folder is never
    committed. The bytes come from the commit that the clone is at (HEAD),
    never from the files on the PC. So a local file, a change that no commit
    holds, or a file that a link names is never in the package. The tool
    checks the bytes of each file against its blob id, and it refuses a commit
    with a link in these files. The tool runs local git commands only, and no
    network call.

    The release record (SF-RELEASE-RECORD-1) is not built. Its item puts it in
    the module folder, so the package then holds it with no change here.

.PARAMETER OutputFolder
    The folder to make the package in. It is outside the clone, and it holds
    no SoftwareFactory folder yet.

.EXAMPLE
    ./tools/Build-SfModulePackage.ps1 -OutputFolder ../factory-package
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputFolder)

$ErrorActionPreference = 'Stop'
$moduleFolder = Join-Path $PSScriptRoot '..' 'src' 'SoftwareFactory'
# The module's own functions: the mark, the sign of the factory, and the reads
# of one commit. Each file holds functions only.
. (Join-Path $moduleFolder 'Private' 'layout' 'FactoryFile.ps1')
. (Join-Path $moduleFolder 'Private' 'bootstrap' 'ActionsHostFiles.ps1')
. (Join-Path $moduleFolder 'Private' 'external' 'FactorySource.ps1')

function Get-SfRealPath {
    <#
        -Path with each link in it followed, also a link in a folder above.
        The part of the path that is not there yet stays as it is.
    #>
    param([Parameter(Mandatory)][string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    $real = [System.IO.Path]::GetPathRoot($full)
    foreach ($part in @($full.Substring($real.Length) -split '[\\/]' | Where-Object { $_ })) {
        $real = [System.IO.Path]::Combine($real, $part)
        if (-not [System.IO.Directory]::Exists($real)) { continue }
        $target = [System.IO.Directory]::ResolveLinkTarget($real, $true)
        # The target can have a link in a folder above it.
        if ($null -ne $target) { $real = Get-SfRealPath -Path $target.FullName }
    }
    $real
}

$repoRoot = Get-SfFactoryCloneRoot
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFolder)
$out = [System.IO.Path]::TrimEndingDirectorySeparator([System.IO.Path]::GetFullPath($out))
$package = Join-Path $out 'SoftwareFactory'
$fromClone = [System.IO.Path]::GetRelativePath((Get-SfRealPath -Path $repoRoot), (Get-SfRealPath -Path $out)) -replace '\\', '/'
if ($fromClone -eq '.' -or -not ($fromClone -eq '..' -or $fromClone.StartsWith('../') -or [System.IO.Path]::IsPathRooted($fromClone))) {
    throw "The folder $out is inside the clone of the factory. The package is never a part of the repository. Choose a folder outside it."
}
if (Test-Path -LiteralPath $package) { throw "The folder $package is there already. This tool deletes nothing. Choose another folder." }

# One commit for every read below. A commit that is not the factory's stops.
Assert-SfFactoryCloneTop
$commit = Get-SfFactoryHeadCommit
$blobs = Get-SfFactoryTreeBlobs -Commit $commit
Assert-SfFactoryCommit -Commit $commit -Blobs $blobs

function Get-SfCommittedText {
    param([Parameter(Mandatory)][string]$Path)
    if (-not $blobs.Contains($Path)) { throw "The package needs $Path, and commit $commit does not hold it." }
    [System.Text.UTF8Encoding]::new($false, $true).GetString((Get-SfFactoryBlobBytes -Blob $blobs[$Path] -Path $Path))
}
$prefix = 'src/SoftwareFactory/'
$manifest = [scriptblock]::Create((Get-SfCommittedText -Path "${prefix}SoftwareFactory.psd1"))
$manifest.CheckRestrictedLanguage([string[]]@(), [string[]]@(), $false)
$version = [string](& $manifest).ModuleVersion
# The list of the app files that Start-SfApp serves, as this commit has it.
$appList = [scriptblock]::Create((Get-SfCommittedText -Path "${prefix}Private/app/AppServer.ps1"))
$appFiles = @(& { . $appList; (Get-SfAppServerFileMap -Demo).Values.File } | Sort-Object -Unique | ForEach-Object { "src/app/$_" })

# The files of the package from outside the module folder, by their paths in
# the repository. A new kind of file is one more line here.
$around = @(
    $blobs.Keys | Where-Object { $_ -cmatch '^schemas/[^/]+\.schema\.json$' }
    $appFiles
    'docs/agent-guide.md'
    'LICENSE'
)
$more = Get-SfFactoryTreeBlobs -Commit $commit -Path @($around | Where-Object { -not $blobs.Contains($_) })
foreach ($rel in $more.Keys) { $blobs[$rel] = $more[$rel] }

# From the path in the commit to the path in the package.
$copies = [ordered]@{}
foreach ($rel in @($blobs.Keys | Where-Object { $_.StartsWith($prefix, [System.StringComparison]::Ordinal) })) { $copies[$rel] = $rel.Substring($prefix.Length) }
foreach ($rel in $around) {
    if (@($copies.Values) -contains $rel) { throw "The module folder holds $rel already. The repository keeps one copy of each file." }
    $copies[$rel] = $rel
}
# Every file is read and checked before the first one is written, so a stop
# here leaves no half package.
$wanted = [ordered]@{}
foreach ($rel in $copies.Keys) {
    if (-not $blobs.Contains($rel)) { throw "The package needs $rel, and commit $commit does not hold it." }
    $wanted[$rel] = $blobs[$rel]
}
$bytes = Get-SfFactoryBlobSet -Blobs $wanted

$status = Invoke-SfGitBytes -Arguments @('status', '--porcelain', '-z', '--no-renames', '--', 'src/SoftwareFactory', 'schemas', 'src/app', 'docs/agent-guide.md', 'LICENSE')
if ($status.ExitCode -ne 0) { throw "git status ended with code $($status.ExitCode) in $repoRoot." }
$changes = @([System.Text.Encoding]::UTF8.GetString([byte[]]$status.Bytes).Split([char]0) | Where-Object { $_ })

foreach ($rel in $copies.Keys) {
    $to = Join-Path $package $copies[$rel]
    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($to))
    [System.IO.File]::WriteAllBytes($to, $bytes[$rel])
}
# The mark is last: a folder with no mark is not a package.
[System.IO.File]::WriteAllText((Join-Path $package (Get-SfPackageMarkName)), "This folder is the installed SoftwareFactory module. Do not delete this file: the module finds its files by it.`n")

Write-Output "Package: $package"
Write-Output "Version: $version"
Write-Output "Commit: $commit"
Write-Output "Files: $($copies.Count + 1)"
if ($changes.Count) { Write-Output "Not in the package: $($changes.Count) changes in the clone that no commit holds. The package has the files of the commit." }
