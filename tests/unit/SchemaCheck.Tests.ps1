#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-FAST-1: the one check of a JSON text against a schema. It keeps the
# texts that a schema accepted, so these tests prove that a kept answer is
# never given for another text, for another schema or for a refusal.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    $script:number = '{"type":"object","required":["a"],"properties":{"a":{"type":"integer"}}}'
    $script:text = '{"type":"object","required":["a"],"properties":{"a":{"type":"string"}}}'
    function Get-SfProblems { param($Json, $Schema) , @(InModuleScope SoftwareFactory -Parameters @{ j = $Json; s = $Schema } { param($j, $s) Get-SfSchemaProblem -Json $j -SchemaText $s }) }
}

AfterAll { Unblock-SfExternalCalls }

Describe 'Get-SfSchemaProblem: one JSON text against one schema' {

    BeforeEach { InModuleScope SoftwareFactory { $script:SfSchemaAccepted.Clear() } }

    It 'gives no problem for an accepted text, the first time and the next' {
        foreach ($n in 1..3) { (Get-SfProblems '{"a":1}' $script:number).Count | Should -Be 0 }
    }

    It 'gives the problems of a refused text each time, also after an accepted one' {
        (Get-SfProblems '{"a":1}' $script:number).Count | Should -Be 0
        foreach ($n in 1..3) { (Get-SfProblems '{"a":"x"}' $script:number) -join ' ' | Should -Match 'integer' }
    }

    It 'refuses a text for the schema that refuses it, after another schema accepted it' {
        (Get-SfProblems '{"a":1}' $script:number).Count | Should -Be 0
        (Get-SfProblems '{"a":1}' $script:text).Count | Should -BeGreaterThan 0
        (Get-SfProblems '{"a":"x"}' $script:text).Count | Should -Be 0
        (Get-SfProblems '{"a":"x"}' $script:number).Count | Should -BeGreaterThan 0
    }

    It 'reads a text that differs in the case of one letter as another text' {
        $schema = '{"properties":{"a":{"const":"x"}}}'
        (Get-SfProblems '{"a":"x"}' $schema).Count | Should -Be 0
        (Get-SfProblems '{"a":"X"}' $schema).Count | Should -BeGreaterThan 0
    }

    It 'never joins two pairs of texts into one key' {
        InModuleScope SoftwareFactory {
            Mock Test-Json { $true }
            $null = Get-SfSchemaProblem -Json 'c' -SchemaText 'ab'
            $null = Get-SfSchemaProblem -Json 'bc' -SchemaText 'a'
            Should -Invoke Test-Json -Times 2 -Exactly
        }
    }

    It 'asks Test-Json one time for an accepted text, and each time for a refused one' {
        InModuleScope SoftwareFactory {
            Mock Test-Json { $true } -ParameterFilter { $Json -ceq 'good' }
            Mock Test-Json { $false } -ParameterFilter { $Json -ceq 'bad' }
            foreach ($n in 1..3) {
                @(Get-SfSchemaProblem -Json 'good' -SchemaText 's').Count | Should -Be 0
                @(Get-SfSchemaProblem -Json 'bad' -SchemaText 's') | Should -Be @('Test-Json refused the document.')
            }
            Should -Invoke Test-Json -Times 1 -Exactly -ParameterFilter { $Json -ceq 'good' }
            Should -Invoke Test-Json -Times 3 -Exactly -ParameterFilter { $Json -ceq 'bad' }
        }
    }

    It 'counts an error that Test-Json writes with the answer True as a refusal, each time' {
        InModuleScope SoftwareFactory {
            Mock Test-Json { Write-Error 'planted'; $true }
            foreach ($n in 1..2) { @(Get-SfSchemaProblem -Json 'x' -SchemaText 's') | Should -Be @('planted') }
        }
    }

    It 'keeps no more than 200 texts' {
        InModuleScope SoftwareFactory {
            Mock Test-Json { $true }
            foreach ($n in 1..450) {
                $null = Get-SfSchemaProblem -Json "$n" -SchemaText 's'
                $script:SfSchemaAccepted.Count | Should -BeLessOrEqual 200
            }
            $script:SfSchemaAccepted.Count | Should -Be 50
        }
    }
}
