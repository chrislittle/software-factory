# Where the module finds the factory files that are not in its own folder: the
# schemas, the page that Start-SfApp serves, and the agent guide (design
# section 14.6, What the package holds; SF-MODULE-PACKAGE-1).
#
# The repository keeps one copy of each file, beside src/. The module lies in
# one of three places, and each place has the files at the same paths below
# one root:
#
#   clone        <root>/src/SoftwareFactory, beside <root>/schemas and the rest
#   module-copy  <target>/.factory/module/src/SoftwareFactory, beside schemas/
#   package      the installed module: the root is the module folder itself.
#                tools/Build-SfModulePackage.ps1 copies the files into it.
#
# Get-SfFactoryFilePath is the one way to such a file.
# tests/unit/ModuleLayout.Tests.ps1 fails when another part of the module
# makes a path that leaves the module folder. Pure: no call leaves the process.
#
# The coordinator's readers call these functions, so the gate of
# tests/unit/CoordinatorNoMerge.Tests.ps1 reads them: they use only what its
# allow-lists hold.

function Get-SfPackageMarkName {
    <#
        The name of the file that marks an installed package. Only
        tools/Build-SfModulePackage.ps1 writes it, and git never holds it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'factory-package.txt'
}

function Get-SfModuleFolder {
    <# The folder of this module: the one with SoftwareFactory.psd1. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
}

function Get-SfModuleLayout {
    <#
        In which place the module of -ModuleFolder lies. Returns Kind
        (package, module-copy, clone or unknown), Folder and Root, the folder
        that the paths of the factory files start from ($null for unknown).

        The mark file says package, before anything else: a package can lie
        in any folder, also in one named src. With no mark, the names of the
        folders decide, and no other place is a guess at one of the three.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ModuleFolder)
    $answer = { param($kind, $root) [pscustomobject]@{ Kind = $kind; Folder = $ModuleFolder; Root = $root } }
    if (Test-Path -LiteralPath "$ModuleFolder/$(Get-SfPackageMarkName)") { return (& $answer 'package' $ModuleFolder) }
    # Both separators, so the check reads the same on Windows and Linux.
    # A path made as text asks for no drive, so a test on Linux can give a
    # Windows path.
    $parts = @($ModuleFolder -split '[\\/]' | Where-Object { $_ })
    if ($parts.Count -lt 3 -or $parts[-1] -ine 'SoftwareFactory' -or $parts[-2] -ine 'src') { return (& $answer 'unknown' $null) }
    $root = [System.IO.Path]::GetFullPath("$ModuleFolder/../..")
    if ($parts.Count -ge 4 -and "$($parts[-4])/$($parts[-3])" -ieq '.factory/module') { return (& $answer 'module-copy' $root) }
    & $answer 'clone' $root
}

function Get-SfFactoryFilePath {
    <#
        The full path of one factory file, from its path in the factory
        repository, such as schemas/work-types.schema.json. It throws, and
        names the file, when the file is not there: a file from another place
        on the PC is never the answer.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-][A-Za-z0-9._-]*(/[A-Za-z0-9_-][A-Za-z0-9._-]*)+\z')][string]$Path)
    $layout = Get-SfModuleLayout -ModuleFolder (Get-SfModuleFolder)
    if ($layout.Kind -ceq 'unknown') {
        throw "The factory file $Path cannot be found. The module folder $($layout.Folder) is not a clone of the factory, a module copy of a target or an installed package."
    }
    $file = [System.IO.Path]::GetFullPath((Join-Path $layout.Root $Path))
    if (Test-Path -LiteralPath $file) { return $file }
    $why = switch ($layout.Kind) {
        'package' { 'The installed module is not complete. Install the module again.' }
        'module-copy' { 'The module copy of a target holds only the module and its schemas.' }
        default { 'The clone of the factory is not complete.' }
    }
    throw "The factory file $Path is not there: $file. $why"
}
