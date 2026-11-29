#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# The module loader: every Private/ and Public/ file is loaded, and only what
# Public/ defines is exported. Proven on a copy of the real loader in
# TestDrive, with planted files, so the test does not depend on which parts
# exist yet.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:moduleDir = Join-Path $script:repoRoot 'src/SoftwareFactory'

    function New-SfPlantedModule {
        param([hashtable]$Files)
        $dir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $mod = Join-Path $dir 'SoftwareFactory'
        New-Item -ItemType Directory -Path $mod -Force | Out-Null
        Copy-Item (Join-Path $script:moduleDir 'SoftwareFactory.psm1') $mod
        Copy-Item (Join-Path $script:moduleDir 'SoftwareFactory.psd1') $mod
        foreach ($rel in $Files.Keys) {
            $path = Join-Path $mod $rel
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($path, $Files[$rel])
        }
        Join-Path $mod 'SoftwareFactory.psd1'
    }
}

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

    It 'every exported function has the Sf noun prefix (CLAUDE.md hard rule 8)' {
        $m = Import-Module (Join-Path $script:moduleDir 'SoftwareFactory.psd1') -PassThru -Force
        $bad = @($m.ExportedFunctions.Keys | Where-Object { $_ -notmatch '^[A-Z][a-z]+-Sf[A-Z]' })
        $bad -join ', ' | Should -BeNullOrEmpty
    }
}
