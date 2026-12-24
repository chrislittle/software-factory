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
    $script:sign = InModuleScope SoftwareFactory { Get-SfFactorySign }
    function New-SfTestClone {
        <# A folder with the sign of the factory, and the module folder in it. Returns the root. #>
        param([string]$Root = (New-SfTestFolder))
        foreach ($rel in $script:sign.Path, 'src/SoftwareFactory/SoftwareFactory.psd1') {
            New-SfTestFile (Join-Path $Root $rel) ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot $rel)))
        }
        $Root
    }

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
        foreach ($name in 'module', '.factory/other') {
            $clone = New-SfTestClone (Join-Path (New-SfTestFolder) $name)
            (Get-SfLayoutOf (Join-Path $clone 'src/SoftwareFactory')).Kind | Should -BeExactly 'clone' -Because $name
        }
    }

    It 'the sign of the factory is in this repository, and only a file with its text is the sign' {
        [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $script:sign.Path)) | Should -Match ([regex]::Escape($script:sign.Text))
        $root = New-SfTestClone
        $folder = Join-Path $root 'src/SoftwareFactory'
        (Get-SfLayoutOf $folder).Kind | Should -BeExactly 'clone'
        # The module in the src folder of any other repository: with no
        # schema, or with a schema of that repository at the same path.
        [System.IO.File]::WriteAllText((Join-Path $root $script:sign.Path), '{ "$id": "https://example.com/other/schemas/job-status.schema.json" }')
        (Get-SfLayoutOf $folder).Kind | Should -BeExactly 'unknown'
        [System.IO.File]::Delete((Join-Path $root $script:sign.Path))
        (Get-SfLayoutOf $folder).Kind | Should -BeExactly 'unknown'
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

    It 'the sign of the factory does not make a clone of a folder with another name: <_>' -ForEach @('src/Other', 'lib/SoftwareFactory') {
        (Get-SfLayoutOf (Join-Path (New-SfTestClone) $_)).Kind | Should -BeExactly 'unknown'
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
        $root = New-SfTestClone
        { Get-SfPathFrom (Join-Path $root 'src/SoftwareFactory') 'schemas/a.schema.json' } | Should -Throw '*schemas/a.schema.json*The clone of the factory is not complete*'
    }

    It 'reads no file of an unrelated repository that holds the module in src' {
        $root = New-SfTestFolder
        New-SfTestFile (Join-Path $root 'schemas/a.schema.json')
        { Get-SfPathFrom (Join-Path $root 'src/SoftwareFactory') 'schemas/a.schema.json' } | Should -Throw '*not a clone of the factory, a module copy of a target or an installed package*'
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
        $s.Reason | Should -BeExactly 'The module runs from an installed package, not from a clone of the factory. The package names no commit of the factory. Run this from a clone of the factory.'
        @($s.Files).Count | Should -Be 0
    }

    It 'is Not known for a module copy, a folder with no mark, and a folder with no .git, and runs no git' {
        (Read-SfSourceFrom (Join-Path (New-SfTestFolder) '.factory/module/src/SoftwareFactory')).Reason | Should -Match 'module copy of a target'
        (Read-SfSourceFrom (Join-Path (New-SfTestFolder) 'Modules/SoftwareFactory')).Reason | Should -Match 'not a clone of the factory'
        # A folder with no .git of its own: git would answer for the
        # repository around it.
        $outer = New-SfTestFolder
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $outer '.git'))
        $inner = New-SfTestClone (Join-Path $outer 'inner')
        (Read-SfSourceFrom (Join-Path $inner 'src/SoftwareFactory')).Reason | Should -Match 'has no \.git'
    }

    It 'the root of a clone is the folder with .git, a folder or the file of a worktree' {
        foreach ($kind in 'folder', 'file') {
            $root = New-SfTestClone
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

Describe 'the factory source reads only a commit of the factory' {
    # Real git, in small repositories under TestDrive. A path that is only the
    # same as the factory's proves nothing: the commit itself has the sign.
    BeforeAll {
        function Invoke-SfTestGit {
            param([string]$Root, [Parameter(ValueFromRemainingArguments)][string[]]$Rest)
            $out = & git -C $Root -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false @Rest
            if ($LASTEXITCODE -ne 0) { throw "git $Rest ended with code $LASTEXITCODE" }
            $out
        }
        function New-SfTestRepository {
            <# A clone of a small factory at one commit on origin/main, changed by -Before first. #>
            param([string]$Root = (New-SfTestClone), [scriptblock]$Before = { })
            $null = & $Before $Root
            Invoke-SfTestGit $Root init -q
            Invoke-SfTestGit $Root add -A
            Invoke-SfTestGit $Root commit -q -m x
            Invoke-SfTestGit $Root update-ref refs/remotes/origin/main HEAD
            $Root
        }
        function Read-SfSourceOf {
            param([string]$Root, [string]$Recorded)
            InModuleScope SoftwareFactory -Parameters @{ f = (Join-Path $Root 'src/SoftwareFactory'); r = $Recorded } {
                param($f, $r); $script:tfolder = $f
                Mock Get-SfModuleFolder { $script:tfolder }
                Read-SfFactoryModuleSource -RecordedCommit $r
            }
        }
        $script:manifestRel = 'src/SoftwareFactory/SoftwareFactory.psd1'
        $script:manifestText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $script:manifestRel))
        $script:moduleId = [string](Import-PowerShellDataFile -LiteralPath (Join-Path $script:repoRoot $script:manifestRel)).GUID
    }

    It 'reads a commit of the factory, in a clone and in a worktree of it' {
        $root = New-SfTestRepository
        $tree = Join-Path (New-SfTestFolder) 'tree'
        Invoke-SfTestGit $root worktree add -q --detach $tree
        Join-Path $tree '.git' | Should -Exist
        [System.IO.File]::Exists((Join-Path $tree '.git')) | Should -BeTrue
        foreach ($place in $root, $tree) {
            $s = Read-SfSourceOf $place
            $s.State | Should -BeExactly 'ok' -Because $s.Reason
            @($s.Files | ForEach-Object { $_.path } | Sort-Object) | Should -Be @($script:sign.Path, $script:manifestRel | Sort-Object)
        }
    }

    It 'reads a clone that a link names' {
        $root = New-SfTestRepository
        $link = Join-Path (New-SfTestFolder) 'link'
        $null = New-Item -ItemType $(if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }) -Path $link -Target $root
        # Pester on Windows cannot empty its folder with a junction in it.
        try { $s = Read-SfSourceOf $link } finally { [System.IO.Directory]::Delete($link) }
        $s.State | Should -BeExactly 'ok' -Because $s.Reason
    }

    It 'is Not known, with no file, when the commit <Case>' -ForEach @(
        @{ Case = 'has no manifest of the module'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; New = $null; Want = 'has no src/SoftwareFactory/SoftwareFactory\.psd1' }
        @{ Case = 'has the manifest of another module'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; New = "@{ GUID = '00000000-0000-0000-0000-000000000000' }"; Want = 'not the id of the factory module' }
        @{ Case = 'has a manifest with no id'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; New = "@{ ModuleVersion = '0.1.0' }"; Want = 'not the id of the factory module' }
        @{ Case = 'has the id under another name'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; New = 'other name'; Want = 'not the id of the factory module' }
        @{ Case = 'has the id in a comment only'; File = 'src/SoftwareFactory/SoftwareFactory.psd1'; New = 'comment'; Want = 'not the id of the factory module' }
        @{ Case = 'has no schema of the factory'; File = 'schemas/job-status.schema.json'; New = $null; Want = 'has no schemas/job-status\.schema\.json' }
        @{ Case = 'has another schema at that path'; File = 'schemas/job-status.schema.json'; New = '{}'; Want = 'not the schema of the factory' }
    ) {
        # The folder has the files of the factory. The commit does not.
        $root = New-SfTestClone
        $file = Join-Path $root $File
        $good = [System.IO.File]::ReadAllText($file)
        New-SfTestFile (Join-Path $root 'src/SoftwareFactory/other.ps1')
        if ($null -eq $New) { [System.IO.File]::Delete($file) }
        else { [System.IO.File]::WriteAllText($file, $(if ($New -eq 'other name') { "@{ Other = '$script:moduleId'; GUID = '00000000-0000-0000-0000-000000000000' }" } elseif ($New -eq 'comment') { "<#`nGUID = '$script:moduleId'`n#>`n@{ ModuleVersion = '0.1.0' }" } else { $New })) }
        $null = New-SfTestRepository $root
        [System.IO.File]::WriteAllText($file, $good)
        $s = Read-SfSourceOf $root
        $s.State | Should -BeExactly 'not-known'
        $s.Reason | Should -Match $Want
        @($s.Files).Count | Should -Be 0
        $s.Commit | Should -BeNullOrEmpty
    }

    It 'is Not known when git answers for the repository around the folder' {
        # An empty .git folder is no repository, so git goes up to the outer one.
        $outer = New-SfTestRepository
        $inner = New-SfTestClone (Join-Path $outer 'inner')
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $inner '.git'))
        $s = Read-SfSourceOf $inner
        $s.State | Should -BeExactly 'not-known'
        $s.Reason | Should -Match 'not the root of a git repository'
        @($s.Files).Count | Should -Be 0
    }

    It 'is Not known when the folder is in no repository' {
        $root = New-SfTestClone
        New-SfTestFile (Join-Path $root '.git') 'gitdir: none'
        (Read-SfSourceOf $root).Reason | Should -Match 'not the root of a git repository'
    }

    It 'reads its own clone when <_> names another repository' -ForEach @('GIT_DIR', 'GIT_WORK_TREE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY') {
        $root = New-SfTestRepository
        $head = [string](Invoke-SfTestGit $root rev-parse HEAD)
        $other = New-SfTestRepository -Before { param($r) New-SfTestFile (Join-Path $r 'schemas/other.json') }
        $name = $_
        $value = switch ($name) { 'GIT_WORK_TREE' { $other } 'GIT_OBJECT_DIRECTORY' { Join-Path $other '.git/objects' } default { Join-Path $other '.git' } }
        $old = [Environment]::GetEnvironmentVariable($name)
        try {
            [Environment]::SetEnvironmentVariable($name, $value)
            $s = Read-SfSourceOf $root
        }
        finally { [Environment]::SetEnvironmentVariable($name, $(if ($null -eq $old) { [NullString]::Value } else { $old })) }
        $s.State | Should -BeExactly 'ok' -Because $s.Reason
        $s.Commit | Should -BeExactly $head
    }

    It 'still reads the files of an older recorded commit that had no id' {
        $root = New-SfTestClone
        $file = Join-Path $root $script:manifestRel
        [System.IO.File]::WriteAllText($file, "@{ ModuleVersion = '0.1.0' }")
        $null = New-SfTestRepository $root
        $old = [string](Invoke-SfTestGit $root rev-parse HEAD)
        [System.IO.File]::WriteAllText($file, $script:manifestText)
        Invoke-SfTestGit $root commit -q -a -m y
        Invoke-SfTestGit $root update-ref refs/remotes/origin/main HEAD
        $s = Read-SfSourceOf $root $old
        $s.State | Should -BeExactly 'ok' -Because $s.Reason
        $s.Recorded.commit | Should -BeExactly $old
        $s.Recorded.relation | Should -BeExactly 'older'
        @($s.Recorded.blobs.Keys) | Should -Contain $script:manifestRel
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
