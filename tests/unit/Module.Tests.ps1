#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# The module loader: every Private/ and Public/ file is loaded, and only what
# Public/ defines is exported. Proven on a copy of the real loader in
# TestDrive, with planted files, so the test does not depend on which parts
# exist yet.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:moduleDir = Join-Path $script:repoRoot 'src/SoftwareFactory'

    function New-SfPlantedModule {
        param([hashtable]$Files)
        $dir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $mod = Join-Path $dir 'SoftwareFactory'
        New-Item -ItemType Directory -Path $mod -Force | Out-Null
        Copy-Item (Join-Path $script:moduleDir 'SoftwareFactory.psm1') $mod
        # The real manifest names the real Public functions (FunctionsToExport,
        # SF-INSTALL-NOVICE-1), which would hide the planted ones. These tests
        # prove the loader in the .psm1, so the planted manifest exports every
        # function the loader exports. tests/unit/ModulePackage.Tests.ps1
        # holds the real list.
        $manifest = [System.IO.File]::ReadAllText((Join-Path $script:moduleDir 'SoftwareFactory.psd1'))
        $open = [regex]::Replace($manifest, '(?s)FunctionsToExport\s*=\s*@\(.*?\)', "FunctionsToExport = '*'")
        if ($open -ceq $manifest) { throw 'The planted manifest could not open FunctionsToExport.' }
        [System.IO.File]::WriteAllText((Join-Path $mod 'SoftwareFactory.psd1'), $open)
        foreach ($rel in $Files.Keys) {
            $path = Join-Path $mod $rel
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($path, $Files[$rel])
        }
        Join-Path $mod 'SoftwareFactory.psd1'
    }
    Block-SfExternalCalls
}

AfterAll { Unblock-SfExternalCalls }

Describe 'the module loader' {

    AfterEach { Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue }

    It 'exports what Public/ defines and nothing from Private/' {
        $psd = New-SfPlantedModule @{
            'Public/Get-SfAlpha.ps1'        = 'function Get-SfAlpha { Get-SfHidden }'
            'Public/Get-SfBeta.ps1'         = 'function Get-SfBeta { 2 }'
            'Private/steps/Get-SfHidden.ps1' = 'function Get-SfHidden { 1 }'
        }
        $m = Import-Module $psd -PassThru -Force
        @($m.ExportedFunctions.Keys | Sort-Object) | Should -Be @('Get-SfAlpha', 'Get-SfBeta')
        Get-SfAlpha | Should -Be 1 -Because 'a public function calls private code'
    }

    It 'exports the name a file defines, not the file name' {
        $psd = New-SfPlantedModule @{ 'Public/Get-SfFileName.ps1' = 'function Get-SfRealName { 3 }' }
        $m = Import-Module $psd -PassThru -Force
        @($m.ExportedFunctions.Keys) | Should -Be @('Get-SfRealName')
    }

    It 'does not export a helper nested inside a public function' {
        $psd = New-SfPlantedModule @{ 'Public/Get-SfOuter.ps1' = 'function Get-SfOuter { function Get-SfInner { 4 }; Get-SfInner }' }
        $m = Import-Module $psd -PassThru -Force
        @($m.ExportedFunctions.Keys) | Should -Be @('Get-SfOuter')
    }

    It 'loads the real module from src/ with no error' {
        { Import-Module (Join-Path $script:moduleDir 'SoftwareFactory.psd1') -Force -ErrorAction Stop } | Should -Not -Throw
    }

    It 'refuses to load a public function named <Name> (CLAUDE.md hard rule 8)' -ForEach @(
        @{ Name = 'Get-Job' }, @{ Name = 'get-sfjob' }, @{ Name = 'Get-SFJOB' }, @{ Name = 'Get-Sfoo' }, @{ Name = 'GetSfJob' }
    ) {
        # The first version of this test read the real module's exports, which
        # are empty until the parts land, so it could not fail (SF-MODULE-1
        # review). The rule now lives in the loader and is proven on planted
        # names; -cnotmatch, because -notmatch ignores case.
        $psd = New-SfPlantedModule @{ "Public/$Name.ps1" = "function $Name { 1 }" }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage "*Verb-SfNoun*$Name*"
    }

    It 'refuses to load when a part file writes an error while it loads' {
        $psd = New-SfPlantedModule @{ 'Private/steps/Bad.ps1' = "Write-Error 'part could not start'`nfunction Get-SfLate { 1 }"; 'Public/Get-SfOk.ps1' = 'function Get-SfOk { 1 }' }
        { Import-Module $psd -Force } | Should -Throw -ExpectedMessage '*part could not start*'
    }

    It 'loads nothing when a part file writes an error, though the caller''s preference is Continue' {
        # The test above runs under the runner's own Stop, so it passed with no
        # Stop in the loader (found by a mutation of SF-CI-BALANCE-1).
        $psd = New-SfPlantedModule @{ 'Private/steps/Bad.ps1' = "Write-Error 'part could not start'`nfunction Get-SfLate { 1 }"; 'Public/Get-SfOk.ps1' = 'function Get-SfOk { 1 }' }
        $was = $global:ErrorActionPreference
        try {
            $global:ErrorActionPreference = 'Continue'
            $ErrorActionPreference = 'Continue'
            Import-Module $psd -Force -PassThru 2>$null | Should -BeNullOrEmpty
            Get-Module SoftwareFactory | Should -BeNullOrEmpty
        }
        finally { $global:ErrorActionPreference = $was }
    }

    It 'loads a public function named <Name>' -ForEach @(@{ Name = 'Get-SfJobState' }, @{ Name = 'ConvertTo-SfJobStatus' }, @{ Name = 'ConvertFrom-SfJobStatus' }) {
        # ConvertTo and ConvertFrom are approved verbs with an inner capital;
        # the first rule refused them (SF-MODULE-1 re-review).
        $psd = New-SfPlantedModule @{ "Public/$Name.ps1" = "function $Name { 1 }" }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Not -Throw
    }

    It 'refuses a public function whose verb is not approved' {
        $psd = New-SfPlantedModule @{ 'Public/Fetch-SfJob.ps1' = 'function Fetch-SfJob { 1 }' }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*approved verb*Fetch-SfJob*'
    }

    It 'refuses a part file that defines a function by <Case>' -ForEach @(
        @{ Case = 'a global scope';  Code = 'function global:Get-SfX { 1 }' }
        @{ Case = 'a script scope';  Code = 'function script:Get-SfX { 1 }' }
        @{ Case = 'the function drive'; Code = '${function:Get-SfX} = { 1 }' }
    ) {
        # Each reached past the duplicate check (measured by the SF-MODULE-1
        # re-review): parts use a plain "function Name".
        $psd = New-SfPlantedModule @{ 'Private/steps/X.ps1' = $Code }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*plain "function Name"*'
    }

    It 'refuses a name a second file defines again inside a block' {
        $psd = New-SfPlantedModule @{
            'Private/guard/A.ps1' = 'function Get-SfX { ''a'' }'
            'Private/steps/B.ps1' = 'if ($true) { function Get-SfX { ''b'' } }'
        }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*replaced or removed the function Get-SfX*'
    }

    It 'refuses a later file that replaces or removes a part''s function by <Case>' -ForEach @(
        @{ Case = 'Set-Item';          Code = 'Set-Item -Path function:Get-SfX -Value ([scriptblock]::Create("''b''"))' }
        @{ Case = 'Invoke-Expression'; Code = 'Invoke-Expression "function Get-SfX { ''b'' }"' }
        @{ Case = 'Remove-Item';       Code = 'Remove-Item -Path function:Get-SfX' }
        @{ Case = 'a helper file dot-sourced from outside src'; Code = '. (Join-Path $PSScriptRoot ''..\..\..\helper.ps1'')' }
    ) {
        # Each loaded with no error before, and the earlier part's function
        # was replaced or gone (measured by the SF-MODULE-1 re-review).
        $psd = New-SfPlantedModule @{ 'Private/guard/A.ps1' = 'function Get-SfX { ''a'' }'; 'Private/steps/B.ps1' = $Code }
        [System.IO.File]::WriteAllText((Join-Path (Split-Path (Split-Path $psd -Parent) -Parent) 'helper.ps1'), 'function Get-SfX { ''helper'' }')
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*replaced or removed the function Get-SfX*'
    }

    It 'keeps a part''s own top-level variables, whatever their names' {
        # The loader once used $file, $key and $approvedVerbs itself and
        # removed them after loading, so a part's variable of that name was
        # lost (measured by the SF-MODULE-1 re-review).
        $psd = New-SfPlantedModule @{
            'Private/steps/Vars.ps1'   = '$approvedVerbs = ''kept''; $file = ''kept too'''
            'Public/Get-SfVars.ps1'    = 'function Get-SfVars { "$approvedVerbs|$file" }'
        }
        Import-Module $psd -Force
        Get-SfVars | Should -Be 'kept|kept too'
    }

    It 'leaves module functions on the caller''s error preference after loading' {
        # The load sets Stop; the first fix put back the load-time value as a
        # module variable, so module functions stopped following the caller
        # (measured by the SF-MODULE-1 re-review).
        $psd = New-SfPlantedModule @{ 'Public/Get-SfPreference.ps1' = 'function Get-SfPreference { $ErrorActionPreference }' }
        Import-Module $psd -Force
        $was = $global:ErrorActionPreference
        try {
            $global:ErrorActionPreference = 'SilentlyContinue'
            Get-SfPreference | Should -Be 'SilentlyContinue'
        }
        finally { $global:ErrorActionPreference = $was }
    }

    It 'refuses to load when two files define one function name: <Case>' -ForEach @(
        @{ Case = 'two private parts';  A = 'Private/guard/Get-SfX.ps1'; B = 'Private/steps/Get-SfX.ps1'; NameB = 'Get-SfX' }
        @{ Case = 'public and private'; A = 'Public/Get-SfX.ps1';        B = 'Private/steps/Other.ps1';   NameB = 'Get-SfX' }
        @{ Case = 'names in two cases'; A = 'Private/guard/A.ps1';       B = 'Private/steps/B.ps1';       NameB = 'get-sfx' }
    ) {
        # Without the check the file loaded last silently replaced the other
        # (measured by the SF-MODULE-1 review).
        $psd = New-SfPlantedModule @{ $A = 'function Get-SfX { ''a'' }'; $B = "function $NameB { 'b' }" }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*defined more than once*'
    }

    It 'refuses a second file whose <Case>' -ForEach @(
        @{ Case = 'code replaces a function under a name in another case'; Code = 'Set-Item -Path function:GET-SFX -Value { ''b'' }' }
        @{ Case = 'code removes a function under a name in another case'; Code = 'Remove-Item -Path function:get-sfx' }
        @{ Case = 'code replaces a function with the same text'; Code = 'Set-Item -Path function:Get-SfX -Value ([scriptblock]::Create((Get-Item function:Get-SfX).Definition))' }
        @{ Case = 'code removes a function and leaves a global one with its name'; Code = 'Set-Item -Path function:global:Get-SfX -Value { ''global'' }; Remove-Item -Path function:Get-SfX' }
    ) {
        # SF-CI-BALANCE-1: the check reads one listing of the function drive.
        # The listing must know a name in any case, and a global function that
        # shows through must not stand in for the part's own.
        $psd = New-SfPlantedModule @{ 'Private/guard/A.ps1' = 'function Get-SfX { ''a'' }'; 'Private/steps/B.ps1' = $Code }
        try { { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*steps*B.ps1 replaced or removed the function Get-SfX that *guard*A.ps1 defines*' }
        finally { Remove-Item -Path function:Get-SfX -ErrorAction Ignore }
    }

    It 'refuses a second file that removes a part''s function when a global one had its name before the load' {
        # SF-CI-BALANCE-1: such a part function was not owned by its part, so
        # the module loaded, and its callers ran the global function. (Remove-Item
        # on "function:global:<name>" removes nothing: _ExternalGuard.ps1.)
        $psd = New-SfPlantedModule @{ 'Private/guard/A.ps1' = 'function Get-SfX { ''a'' }'; 'Private/steps/B.ps1' = 'Remove-Item -Path function:Get-SfX' }
        Set-Item -Path function:global:Get-SfX -Value { 'global' }
        try { { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*replaced or removed the function Get-SfX*' }
        finally { Remove-Item -Path function:Get-SfX -ErrorAction Ignore }
    }

    It 'refuses two part files that both set one global function, <Case>' -ForEach @(
        @{ Case = 'when it was there before the load'; Before = $true }
        @{ Case = 'when it is new'; Before = $false }
    ) {
        # The rule is the same: no part replaces a function that another part
        # set. The loader before SF-CI-BALANCE-1 refused the second case only.
        $psd = New-SfPlantedModule @{
            'Private/guard/A.ps1' = 'Set-Item -Path function:global:Get-SfX -Value { ''a'' }'
            'Private/steps/B.ps1' = 'Set-Item -Path function:global:Get-SfX -Value { ''b'' }'
        }
        if ($Before) { Set-Item -Path function:global:Get-SfX -Value { 'global' } }
        try { { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*steps*B.ps1 replaced or removed the function Get-SfX that *guard*A.ps1 defines*' }
        finally { Remove-Item -Path function:Get-SfX -ErrorAction Ignore }
    }

    It 'checks both of two part files whose names differ only in case: <Bad> has a scoped name' -ForEach @(@{ Bad = 'a.ps1'; Good = 'A.ps1' }, @{ Bad = 'A.ps1'; Good = 'a.ps1' }) {
        # Review of SF-CI-BALANCE-1: the trees were in a table that ignores
        # case, so the tree of one file was never read. Only a file system
        # that keeps the two apart can have this case.
        $psd = New-SfPlantedModule @{ "Private/steps/$Bad" = 'function global:Get-SfY { 1 }' }
        $steps = Join-Path (Split-Path $psd -Parent) 'Private/steps'
        if (Test-Path -LiteralPath (Join-Path $steps $Good)) { Set-ItResult -Skipped -Because 'this file system ignores case, so it cannot hold the two files'; return }
        [System.IO.File]::WriteAllText((Join-Path $steps $Good), 'function Get-SfX { 1 }')
        @([System.IO.Directory]::GetFiles($steps)).Count | Should -Be 2
        try { { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*plain "function Name"*defines global:Get-SfY*' }
        finally { Remove-Item -Path function:Get-SfY -ErrorAction Ignore }
    }

    It 'names the third file when it replaces a function of the first' {
        $psd = New-SfPlantedModule @{
            'Private/guard/A.ps1' = 'function Get-SfX { ''a'' }'
            'Private/guard/B.ps1' = 'function Get-SfY { ''b'' }'
            'Private/steps/C.ps1' = 'Set-Item -Path function:Get-SfX -Value { ''c'' }'
        }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*steps*C.ps1 replaced or removed the function Get-SfX that *guard*A.ps1 defines*'
    }

    It 'refuses a <What> anywhere in a part file' -ForEach @(
        @{ What = 'global function inside a function'; Code = 'function Get-SfX { function global:Get-SfY { 1 } }' }
        @{ What = 'typed assignment to the function drive'; Code = '[scriptblock]${function:Get-SfX} = { 1 }' }
        @{ What = 'function drive assignment inside a function'; Code = 'function Get-SfX { ${function:Get-SfY} = { 1 } }' }
    ) {
        $psd = New-SfPlantedModule @{ 'Private/steps/X.ps1' = $Code }
        { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*plain "function Name"*'
    }

    It 'refuses a second file that replaces a part''s function with code in <Where>' -ForEach @(
        # SF-CI-FAST-1: the loader does not list the functions for a file that
        # holds plain functions and nothing else. Each of these runs code, and
        # the file is a plain function definition beside it.
        @{ Where = 'a statement'; Code = 'Set-Item -Path function:Get-SfX -Value { ''b'' }; function Get-SfZ { 1 }' }
        @{ Where = 'the default of a parameter'; Code = 'param($a = (Set-Item -Path function:Get-SfX -Value { ''b'' })) function Get-SfZ { 1 }' }
        @{ Where = 'a begin block'; Code = 'begin { Set-Item -Path function:Get-SfX -Value { ''b'' } } end { function Get-SfZ { 1 } }' }
        @{ Where = 'a process block'; Code = 'process { Set-Item -Path function:Get-SfX -Value { ''b'' } } end { function Get-SfZ { 1 } }' }
        @{ Where = 'a clean block'; Code = 'end { function Get-SfZ { 1 } } clean { Set-Item -Path function:Get-SfX -Value { ''b'' } }' }
        @{ Where = 'a module that a using statement loads'; Code = "using module '<other>'`nfunction Get-SfZ { 1 }" }
        @{ Where = 'a module that #Requires loads'; Code = "#Requires -Modules '<other>'`nfunction Get-SfZ { 1 }" }
    ) {
        $other = Join-Path $TestDrive 'SfOther.psm1'
        [System.IO.File]::WriteAllText($other, 'function Get-SfX { ''b'' }')
        $psd = New-SfPlantedModule @{ 'Private/guard/A.ps1' = 'function Get-SfX { ''a'' }'; 'Private/steps/B.ps1' = $Code.Replace('<other>', $other) }
        try { { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*steps*B.ps1 replaced or removed the function Get-SfX that *guard*A.ps1 defines*' }
        finally { Remove-Module SfOther -Force -ErrorAction Ignore; Remove-Item -Path function:Get-SfX -ErrorAction Ignore }
    }

    It 'refuses a second file whose plain function takes the name that code of the first set, <Case>' -ForEach @(
        @{ Case = 'in the module'; Code = 'Set-Item -Path function:Get-SfX -Value { ''a'' }' }
        @{ Case = 'in another case'; Code = 'Set-Item -Path function:GET-SFX -Value { ''a'' }' }
        @{ Case = 'as a global function'; Code = 'Set-Item -Path function:global:Get-SfX -Value { ''a'' }' }
    ) {
        $psd = New-SfPlantedModule @{ 'Private/guard/A.ps1' = $Code; 'Private/steps/B.ps1' = 'function Get-SfX { ''b'' }' }
        try { { Import-Module $psd -Force -ErrorAction Stop } | Should -Throw -ExpectedMessage '*steps*B.ps1 replaced or removed the function Get-SfX that *guard*A.ps1 defines*' }
        finally { Remove-Item -Path function:Get-SfX -ErrorAction Ignore }
    }

    It 'lists the functions two times for a part file that runs code, and not at all for a file of plain functions' {
        # SF-CI-BALANCE-1: the loader asked for each loaded function by name
        # after each file, 47,517 times for 112 files, and an import took 4 to
        # 5 s. SF-CI-FAST-1: it then listed them after each file, and that was
        # most of the time that was left. A global function with a command's name
        # runs first, so these count what the loader asks for. No clock: a slow
        # machine cannot fail it.
        $files = @{ 'Private/steps/P3Code.ps1' = '$script:SfPlanted = 1' }
        foreach ($n in 1..4) { $files["Private/steps/P$n.ps1"] = (1..9 | ForEach-Object { "function Get-SfP${n}F$_ { $_ }" }) -join "`n" }
        $psd = New-SfPlantedModule $files
        $global:sfTestAsked = [System.Collections.Generic.List[string]]::new()
        try {
            foreach ($name in 'Get-Item', 'Get-ChildItem', 'Get-Command', 'Get-Content', 'Test-Path') {
                Set-Item -Path "function:global:$name" -Value ([scriptblock]::Create("`$global:sfTestAsked.Add('$name ' + (`$args -join ' ')); Microsoft.PowerShell.$(if ($name -eq 'Get-Command') { 'Core' } else { 'Management' })\$name @args"))
            }
            Import-Module $psd -Force -ErrorAction Stop
        }
        finally {
            foreach ($name in 'Get-Item', 'Get-ChildItem', 'Get-Command', 'Get-Content', 'Test-Path') { Remove-Item -Path "function:$name" -ErrorAction Ignore }
            $asked = @($global:sfTestAsked)
            Remove-Variable -Name sfTestAsked -Scope Global
        }
        # The two listings of the part files show that the count sees the loader.
        @($asked | Where-Object { $_ -match '-Filter' }).Count | Should -Be 2
        @($asked | Where-Object { $_ -match 'function:' }).Count | Should -Be 2 -Because 'one of the 5 files runs code: one listing before it, and one after'
        $asked.Count | Should -Be 4
    }

    It 'parses each part file once, walks each tree once, and runs no command for one function' {
        $tree = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:moduleDir 'SoftwareFactory.psm1'), [ref]$null, [ref]$null)
        $calls = @($tree.FindAll({ $args[0] -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true) | ForEach-Object { $_.Member.Extent.Text })
        @($calls | Where-Object { $_ -eq 'ParseFile' }).Count | Should -Be 1
        @($calls | Where-Object { $_ -eq 'FindAll' }).Count | Should -Be 1
        # A loop inside the loop over the files runs once for each file and
        # each function: a command in its body is the cost this item removed.
        $isLoop = { $args[0] -is [System.Management.Automation.Language.LoopStatementAst] }
        $inner = @($tree.FindAll($isLoop, $true) | ForEach-Object { $_.Body.FindAll($isLoop, $true) })
        $inner.Count | Should -BeGreaterOrEqual 3
        @($inner | ForEach-Object { $_.Body.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true) } | ForEach-Object { $_.Extent.Text }) | Should -BeNullOrEmpty
    }
}
