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
    committed. Only a file that git tracks goes into the package, so a local
    file never reaches a person who installs it. The tool runs local git
    commands only, and no network call.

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
$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFolder)
$out = [System.IO.Path]::TrimEndingDirectorySeparator([System.IO.Path]::GetFullPath($out))
$package = Join-Path $out 'SoftwareFactory'
$fromClone = [System.IO.Path]::GetRelativePath($repoRoot, $out) -replace '\\', '/'
if ($fromClone -eq '.' -or -not ($fromClone -eq '..' -or $fromClone.StartsWith('../') -or [System.IO.Path]::IsPathRooted($fromClone))) {
    throw "The folder $out is inside the clone of the factory. The package is never a part of the repository. Choose a folder outside it."
}
if (Test-Path -LiteralPath $package) { throw "The folder $package is there already. This tool deletes nothing. Choose another folder." }

function Get-SfTrackedFile {
    <# The files git tracks at -PathSpec, as paths from the root of the clone. #>
    param([Parameter(Mandatory)][string[]]$PathSpec)
    $found = @(& git -C $repoRoot -c core.quotePath=false ls-files -- @PathSpec)
    if ($LASTEXITCODE -ne 0) { throw "git ls-files ended with code $LASTEXITCODE in $repoRoot." }
    $found
}

# The module's own two answers: the name of the mark, and the fixed list of
# files that Start-SfApp serves. Both files hold functions only.
$moduleFolder = Join-Path $repoRoot 'src' 'SoftwareFactory'
. (Join-Path $moduleFolder 'Private' 'layout' 'FactoryFile.ps1')
. (Join-Path $moduleFolder 'Private' 'app' 'AppServer.ps1')
$mark = Get-SfPackageMarkName
$version = [string](Import-PowerShellDataFile -LiteralPath (Join-Path $moduleFolder 'SoftwareFactory.psd1')).ModuleVersion

# The files of the package from outside the module folder, by their paths in
# the repository. A new kind of file is one more line here.
$around = @(
    Get-SfTrackedFile -PathSpec ':(glob)schemas/*.schema.json'
    (Get-SfAppServerFileMap -Demo).Values.File | Sort-Object -Unique | ForEach-Object { "src/app/$_" }
    'docs/agent-guide.md'
    'LICENSE'
)

# From the path in the clone to the path in the package.
$copies = [ordered]@{}
$prefix = 'src/SoftwareFactory/'
foreach ($rel in Get-SfTrackedFile -PathSpec 'src/SoftwareFactory') { $copies[$rel] = $rel.Substring($prefix.Length) }
foreach ($rel in $around) {
    if (@($copies.Values) -contains $rel) { throw "The module folder holds $rel already. The repository keeps one copy of each file." }
    $copies[$rel] = $rel
}
# Every file is there before the first one is copied, so a stop here leaves no
# half package.
$tracked = @(Get-SfTrackedFile -PathSpec @($copies.Keys))
foreach ($rel in $copies.Keys) {
    if ($tracked -cnotcontains $rel) { throw "The package needs $rel, and git does not track that file." }
    if (-not [System.IO.File]::Exists((Join-Path $repoRoot $rel))) { throw "The package needs $rel, and the clone does not have it." }
}

$commit = [string](& git -C $repoRoot rev-parse --verify HEAD)
if ($LASTEXITCODE -ne 0) { throw "git could not read the commit of the clone (code $LASTEXITCODE)." }
$changes = @(& git -C $repoRoot status --porcelain -- src/SoftwareFactory schemas src/app docs/agent-guide.md LICENSE)
if ($LASTEXITCODE -ne 0) { throw "git status ended with code $LASTEXITCODE in $repoRoot." }

foreach ($rel in $copies.Keys) {
    $to = Join-Path $package $copies[$rel]
    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($to))
    [System.IO.File]::Copy((Join-Path $repoRoot $rel), $to)
}
# The mark is last: a folder with no mark is not a package.
[System.IO.File]::WriteAllText((Join-Path $package $mark), "This folder is the installed SoftwareFactory module. Do not delete this file: the module finds its files by it.`n")

Write-Output "Package: $package"
Write-Output "Version: $version"
Write-Output "Commit: $commit"
Write-Output "Files: $($copies.Count + 1)"
if ($changes.Count) { Write-Output "Do not publish this folder: the clone has $($changes.Count) changes in these files that no commit holds." }
