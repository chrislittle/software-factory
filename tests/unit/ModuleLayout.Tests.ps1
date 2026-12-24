#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MODULE-PACKAGE-1: where the module finds the files it reads (design
# section 14.6, What the package holds). The module lies in one of three
# places: a clone of the factory, the module copy of a target, or an installed
# package. One function says which (Get-SfModuleLayout), and one function
# gives the path of a file (Get-SfFactoryFilePath). What is proven here:
# - the layout comes from a definite mark, and any other place is refused;
# - a missing file is an error that names it, never a file from somewhere else;
# - the factory source runs no git for a module that is not in a clone;
# - no other file of the module makes a path that leaves the module folder.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:moduleFolder = Join-Path $script:repoRoot 'src' 'SoftwareFactory'
    Import-Module (Join-Path $script:moduleFolder 'SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    function New-SfTestFile {
        param([Parameter(Mandatory)][string]$File, [string]$Text = 'x')
        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($File))
        [System.IO.File]::WriteAllText($File, $Text)
    }
    function New-SfTestFolder {
        <# A new empty folder under TestDrive, with its full path. #>
        $folder = Join-Path $TestDrive ([System.IO.Path]::GetRandomFileName())
        $null = [System.IO.Directory]::CreateDirectory($folder)
        $folder
    }
    function Get-SfLayoutOf {
        param([string]$Folder)
        InModuleScope SoftwareFactory -Parameters @{ f = $Folder } { param($f) Get-SfModuleLayout -ModuleFolder $f }
    }
    function Get-SfPathFrom {
        <# The answer of the resolver for a module in -Folder. #>
        param([string]$Folder, [string]$Path)
        InModuleScope SoftwareFactory -Parameters @{ f = $Folder; w = $Path } {
            param($f, $w); $script:tfolder = $f
            Mock Get-SfModuleFolder { $script:tfolder }
            Get-SfFactoryFilePath -Path $w
        }
    }
    $script:mark = InModuleScope SoftwareFactory { Get-SfPackageMarkName }

    function Find-SfOutsideRead {
        <#
            Each place in the PowerShell files under -ModuleFolder that can
            make a path outside that folder without the resolver, as
            "path:line why". $PSScriptRoot may stand only in a Join-Path that
            stays in the module folder, or in GetRelativePath, which makes no
            path to read. A word that is not a constant counts as one name.
        #>
        param([Parameter(Mandatory)][string]$ModuleFolder, [System.Collections.Generic.List[string]]$Scanned)
        foreach ($file in Get-ChildItem -LiteralPath $ModuleFolder -Recurse -File | Where-Object Extension -in '.ps1', '.psm1') {
            $rel = [System.IO.Path]::GetRelativePath($ModuleFolder, $file.FullName) -replace '\\', '/'
            if ($null -ne $Scanned) { $Scanned.Add($rel) }
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($member in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.MemberExpressionAst] }, $true)) {
                if ([string]$member.Member.Extent.Text -in 'ModuleBase', 'ScriptRoot') { "${rel}:$($member.Extent.StartLineNumber) reads $($member.Member.Extent.Text)" }
            }
            foreach ($var in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
                $name = $var.VariablePath.UserPath
                if ($name -in 'PSCommandPath', 'MyInvocation') { "${rel}:$($var.Extent.StartLineNumber) reads `$$name"; continue }
                if ($name -ne 'PSScriptRoot') { continue }
                $parent = $var.Parent
                if ($parent -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and [string]$parent.Member.Extent.Text -eq 'GetRelativePath') { continue }
                if ($parent -isnot [System.Management.Automation.Language.CommandAst] -or $parent.GetCommandName() -ne 'Join-Path') {
                    "${rel}:$($var.Extent.StartLineNumber) uses `$PSScriptRoot outside Join-Path"; continue
                }
                # The depth below the module folder after each segment.
                $depth = @($rel.Split('/')).Count - 1
                $outside = $false
                foreach ($element in @($parent.CommandElements | Select-Object -Skip 1)) {
                    if ([object]::ReferenceEquals($element, $var)) { continue }
                    if ($element -is [System.Management.Automation.Language.CommandParameterAst]) { continue }
                    $text = if ($element -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $element.Value } else { 'name' }
                    foreach ($segment in @($text -split '[\\/]' | Where-Object { $_ -and $_ -ne '.' })) {
                        if ($segment -eq '..') { $depth-- } else { $depth++ }
                        if ($depth -lt 0) { $outside = $true }
                    }
                }
                if ($outside) { "${rel}:$($var.Extent.StartLineNumber) leaves the module folder" }
            }
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the layout of the module' {

    It 'reads this repository as a clone, with the repository as its root' {
        $layout = Get-SfLayoutOf $script:moduleFolder
        $layout.Kind | Should -BeExactly 'clone'
        $layout.Root | Should -BeExactly $script:repoRoot
    }

    It 'reads a target''s module copy as a module copy' {
        $target = New-SfTestFolder
        $layout = Get-SfLayoutOf (Join-Path $target '.factory/module/src/SoftwareFactory')
        $layout.Kind | Should -BeExactly 'module-copy'
        $layout.Root | Should -BeExactly ([System.IO.Path]::GetFullPath((Join-Path $target '.factory/module')))
    }

    It 'reads the Windows path of a module copy the same' {
        (Get-SfLayoutOf 'C:\work\app\.factory\module\src\SoftwareFactory').Kind | Should -BeExactly 'module-copy'
        # Both folder names make a module copy: one alone does not.
        (Get-SfLayoutOf 'C:\work\module\src\SoftwareFactory').Kind | Should -BeExactly 'clone'
        (Get-SfLayoutOf 'C:\work\.factory\other\src\SoftwareFactory').Kind | Should -BeExactly 'clone'
    }

    It 'reads a folder with the mark as a package, with its own folder as the root: <_>' -ForEach @(
        'Modules/SoftwareFactory/0.1.0', 'Modules/SoftwareFactory', 'x/src/SoftwareFactory'
    ) {
        $folder = Join-Path (New-SfTestFolder) $_
        New-SfTestFile (Join-Path $folder $script:mark)
        $layout = Get-SfLayoutOf $folder
        $layout.Kind | Should -BeExactly 'package'
        $layout.Root | Should -BeExactly $folder
    }

    It 'does not guess for a folder with no mark: <_>' -ForEach @('Modules/SoftwareFactory/0.1.0', 'Modules/SoftwareFactory', 'src/Other', 'lib/SoftwareFactory') {
        $layout = Get-SfLayoutOf (Join-Path (New-SfTestFolder) $_)
        $layout.Kind | Should -BeExactly 'unknown'
        $layout.Root | Should -BeNullOrEmpty
    }
}

Describe 'the path of a factory file' {

    It 'gives the file beside src in a clone' {
        Get-SfPathFrom $script:moduleFolder 'schemas/work-types.schema.json' | Should -BeExactly (Join-Path $script:repoRoot 'schemas' 'work-types.schema.json')
    }

    It 'gives the file of a module copy, and names the app as a part that the copy does not hold' {
        $copy = Join-Path (New-SfTestFolder) '.factory/module'
        New-SfTestFile (Join-Path $copy 'schemas/a.schema.json')
        Get-SfPathFrom (Join-Path $copy 'src/SoftwareFactory') 'schemas/a.schema.json' | Should -BeExactly ([System.IO.Path]::GetFullPath((Join-Path $copy 'schemas/a.schema.json')))
        { Get-SfPathFrom (Join-Path $copy 'src/SoftwareFactory') 'src/app/index.html' } | Should -Throw '*src/app/index.html*module copy of a target holds only the module and its schemas*'
    }

    It 'names a file that a package does not hold, and never takes the one beside the package' {
        $root = New-SfTestFolder
        $folder = Join-Path $root 'src/SoftwareFactory'
        New-SfTestFile (Join-Path $folder $script:mark)
        # The file is there for each other layout: two folders up, and four
        # folders up from the reader.
        New-SfTestFile (Join-Path $root 'schemas/a.schema.json')
        New-SfTestFile (Join-Path $root 'src/schemas/a.schema.json')
        { Get-SfPathFrom $folder 'schemas/a.schema.json' } | Should -Throw '*schemas/a.schema.json*installed module*Install the module again*'
        New-SfTestFile (Join-Path $folder 'schemas/a.schema.json')
        Get-SfPathFrom $folder 'schemas/a.schema.json' | Should -BeExactly ([System.IO.Path]::GetFullPath((Join-Path $folder 'schemas/a.schema.json')))
    }

    It 'names a file that a clone does not hold' {
        $root = New-SfTestFolder
        { Get-SfPathFrom (Join-Path $root 'src/SoftwareFactory') 'schemas/a.schema.json' } | Should -Throw '*schemas/a.schema.json*clone*'
    }

    It 'refuses a folder with no mark, also when the file is beside it' {
        $root = New-SfTestFolder
        New-SfTestFile (Join-Path $root 'schemas/a.schema.json')
        New-SfTestFile (Join-Path $root 'Modules/SoftwareFactory/schemas/a.schema.json')
        { Get-SfPathFrom (Join-Path $root 'Modules/SoftwareFactory') 'schemas/a.schema.json' } | Should -Throw '*not a clone of the factory, a module copy of a target or an installed package*'
    }

    It 'Start-SfApp stops before it opens a port, and names the file of the page that is not there' {
        $folder = Join-Path (New-SfTestFolder) 'Modules/SoftwareFactory'
        New-SfTestFile (Join-Path $folder $script:mark)
        New-SfTestFile (Join-Path $folder 'src/app/index.html')
        New-SfTestFile (Join-Path $folder 'src/app/demo/demo-snapshot.js')
        InModuleScope SoftwareFactory -Parameters @{ f = $folder } {
            param($f); $script:tfolder = $f
            Mock Get-SfModuleFolder { $script:tfolder }
            Mock New-SfAppWorker { throw 'the start went on' }
            Mock Open-SfAppListener { throw 'the start went on' }
            { Start-SfApp -Demo -NoBrowser } | Should -Throw '*src/app/external/data.js*Install the module again*'
        }
    }

    It 'takes no path that leaves the root: <_>' -ForEach @('../a.json', 'schemas/../../a.json', 'schemas/./a.json', '/etc/a.json', 'schemas\a.json', 'a.json', 'schemas/a.json/') {
        $path = $_
        # The path itself is refused, not only a file that is not there.
        { Get-SfPathFrom $script:moduleFolder $path } | Should -Throw -ErrorId 'ParameterArgumentValidationError*'
    }

    It 'the clone holds no package mark, and no second copy of a file that the package adds' {
        # One copy of each file: the package tool makes the other.
        foreach ($name in $script:mark, 'schemas', 'docs', 'src') {
            Test-Path -LiteralPath (Join-Path $script:moduleFolder $name) | Should -BeFalse -Because "$name is only in a package"
        }
    }
}

Describe 'the factory source needs a clone' {

    BeforeAll {
        function Read-SfSourceFrom {
            <# Read-SfFactoryModuleSource for a module in -Folder, with each git call counted and refused. #>
            param([string]$Folder)
            InModuleScope SoftwareFactory -Parameters @{ f = $Folder } {
                param($f); $script:tfolder = $f
                Mock Get-SfModuleFolder { $script:tfolder }
                Mock Invoke-SfGitBytes { throw 'git ran' }
                Read-SfFactoryModuleSource
                Should -Invoke Invoke-SfGitBytes -Times 0 -Exactly
            }
        }
    }

    It 'is Not known for an installed package in a folder that git holds, and runs no git' {
        $modules = New-SfTestFolder
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $modules '.git'))
        $folder = Join-Path $modules 'src/SoftwareFactory'
        New-SfTestFile (Join-Path $folder $script:mark)
        $s = Read-SfSourceFrom $folder
        $s.State | Should -BeExactly 'not-known'
        $s.Reason | Should -BeExactly 'The module runs from an installed package, not from a clone of the factory. The package names no commit of the factory. Run the bootstrap from a clone of the factory.'
        @($s.Files).Count | Should -Be 0
    }

    It 'is Not known for a module copy, a folder with no mark, and a folder with no .git, and runs no git' {
        (Read-SfSourceFrom (Join-Path (New-SfTestFolder) '.factory/module/src/SoftwareFactory')).Reason | Should -Match 'module copy of a target'
        (Read-SfSourceFrom (Join-Path (New-SfTestFolder) 'Modules/SoftwareFactory')).Reason | Should -Match 'not a clone of the factory'
        # A folder with no .git of its own: git would answer for the
        # repository around it.
        $outer = New-SfTestFolder
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $outer '.git'))
        (Read-SfSourceFrom (Join-Path $outer 'inner/src/SoftwareFactory')).Reason | Should -Match 'has no \.git'
    }

    It 'the root of a clone is the folder with .git, a folder or the file of a worktree' {
        foreach ($kind in 'folder', 'file') {
            $root = New-SfTestFolder
            if ($kind -eq 'folder') { $null = [System.IO.Directory]::CreateDirectory((Join-Path $root '.git')) } else { New-SfTestFile (Join-Path $root '.git') 'gitdir: x' }
            $got = InModuleScope SoftwareFactory -Parameters @{ f = (Join-Path $root 'src/SoftwareFactory') } {
                param($f); $script:tfolder = $f
                Mock Get-SfModuleFolder { $script:tfolder }
                Get-SfFactoryCloneRoot
            }
            $got | Should -BeExactly $root -Because "the .git is a $kind"
        }
    }
}

Describe 'no reader leaves the module folder without the resolver' {

    It 'the scan finds <Case>' -ForEach @(
        @{ Case = 'a path to the folders around the module'; Code = 'Join-Path $PSScriptRoot ''..'' ''..'' ''..'' ''..'' ''schemas'''; Bad = $true }
        @{ Case = 'the same path in one word'; Code = 'Join-Path $PSScriptRoot ''../../../schemas'''; Bad = $true }
        @{ Case = 'the same path with parameter names'; Code = 'Join-Path -Path $PSScriptRoot -ChildPath ''..\..\..\schemas'''; Bad = $true }
        @{ Case = 'a path in a string'; Code = '"$PSScriptRoot/../../../schemas"'; Bad = $true }
        @{ Case = 'a copy of $PSScriptRoot'; Code = '$here = $PSScriptRoot'; Bad = $true }
        @{ Case = 'Split-Path on $PSScriptRoot'; Code = 'Split-Path $PSScriptRoot -Parent'; Bad = $true }
        @{ Case = '$PSCommandPath'; Code = 'Split-Path $PSCommandPath'; Bad = $true }
        @{ Case = '$MyInvocation'; Code = '$MyInvocation.MyCommand.Path'; Bad = $true }
        @{ Case = 'ModuleBase'; Code = '(Get-Module SoftwareFactory).ModuleBase'; Bad = $true }
        @{ Case = 'nothing in a path that stays in the module'; Code = 'Join-Path $PSScriptRoot ''..'' ''..'' ''Templates'' $Name'; Bad = $false }
        @{ Case = 'nothing in a comment'; Code = '# Join-Path $PSScriptRoot ''../../../schemas'''; Bad = $false }
    ) {
        $module = New-SfTestFolder
        New-SfTestFile (Join-Path $module 'Private/part/Reader.ps1') $Code
        $found = @(Find-SfOutsideRead -ModuleFolder $module)
        if ($Bad) { $found.Count | Should -Be 1; $found[0] | Should -Match '^Private/part/Reader\.ps1:1 ' }
        else { $found | Should -BeNullOrEmpty }
    }

    It 'the module has none' {
        $scanned = [System.Collections.Generic.List[string]]::new()
        $found = @(Find-SfOutsideRead -ModuleFolder $script:moduleFolder -Scanned $scanned)
        $scanned.Count | Should -BeGreaterThan 60
        $scanned | Should -Contain 'Public/Start-SfApp.ps1'
        $found -join '; ' | Should -BeNullOrEmpty -Because 'an installed module has no folders around it: use Get-SfFactoryFilePath, and add the file to tools/Build-SfModulePackage.ps1'
    }
}
