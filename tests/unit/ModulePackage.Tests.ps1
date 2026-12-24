#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-INSTALL-NOVICE-1: the module is ready for the PowerShell Gallery (design
# section 13). Test-ModuleManifest accepts the manifest; it has the fields the
# Gallery shows; and FunctionsToExport names every function of Public/ and
# nothing else, so the Gallery lists exactly the module's cmdlets. Nothing
# here publishes: publishing needs the owner's key (SF-GALLERY-PUBLISH-1).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:manifestPath = Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1'
    Import-Module $script:manifestPath -Force
    Block-SfExternalCalls

    $script:manifest = Import-PowerShellDataFile -LiteralPath $script:manifestPath
    # The functions of Public/, from the parser: top-level definitions only.
    $script:publicNames = @(foreach ($file in Get-ChildItem -Path (Join-Path $script:repoRoot 'src/SoftwareFactory/Public') -Filter '*.ps1' -File) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object Name
        }) | Sort-Object
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the module manifest' {

    It 'Test-ModuleManifest accepts it' {
        $errs = $null
        $m = Test-ModuleManifest -Path $script:manifestPath -ErrorAction SilentlyContinue -ErrorVariable errs
        $errs | Should -BeNullOrEmpty
        $m.Name | Should -Be 'SoftwareFactory'
    }

    It 'found the Public functions to compare' {
        $script:publicNames.Count | Should -BeGreaterThan 5
    }

    It 'FunctionsToExport names every Public function, and nothing else' {
        $listed = @($script:manifest.FunctionsToExport)
        $listed | Should -Not -Contain '*'
        @($listed | Sort-Object) | Should -Be $script:publicNames
    }

    It 'the loaded module exports every Public function' {
        @((Get-Module SoftwareFactory).ExportedFunctions.Keys | Sort-Object) | Should -Be $script:publicNames
    }

    It 'has the fields the PowerShell Gallery shows' {
        $script:manifest.Description | Should -Not -BeNullOrEmpty
        $script:manifest.Author | Should -Be 'Software Factory'
        $script:manifest.ModuleVersion | Should -Match '^\d+\.\d+\.\d+$'
        @($script:manifest.PrivateData.PSData.Tags).Count | Should -BeGreaterThan 2
        foreach ($tag in $script:manifest.PrivateData.PSData.Tags) { $tag | Should -Not -Match '\s' -Because 'a Gallery tag has no space' }
        $script:manifest.PrivateData.PSData.ProjectUri | Should -Match '^https://example\.com/'
    }

    # SF-SHARING-FILES-1: the owner chose the MIT licence on 2026-12-10. Before,
    # this test said that the manifest names no licence.
    It 'names the MIT licence, and the copyright line of the LICENSE file' {
        $script:manifest.PrivateData.PSData.LicenseUri | Should -BeExactly 'https://choosealicense.com/licenses/mit/'
        $line = @(Get-Content -LiteralPath (Join-Path $script:repoRoot 'LICENSE') | Where-Object { $_ -match '^Copyright\b' })
        $line.Count | Should -Be 1
        $script:manifest.Copyright | Should -BeExactly "$($line[0])."
    }
}
