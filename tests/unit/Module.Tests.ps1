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
}
