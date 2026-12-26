#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CI-FAST-1: the one check of a JSON text against a schema. It keeps the
# texts that a schema accepted, so these tests prove that a kept answer is
# never given for another text, for another schema or for a refusal.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # The two schemas have the same length, so only their text tells them apart.
    # With two lengths, a key that lost the text of the schema passed every
    # test (review of SF-CI-FAST-1).
    $script:number = '{"type":"object","required":["a"],"properties":{"a":{"type":"integer"}}}'
    $script:flag = '{"type":"object","required":["a"],"properties":{"a":{"type":"boolean"}}}'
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
        $script:number.Length | Should -Be $script:flag.Length
        (Get-SfProblems '{"a":1}' $script:number).Count | Should -Be 0
        (Get-SfProblems '{"a":1}' $script:flag).Count | Should -BeGreaterThan 0
        (Get-SfProblems '{"a":true}' $script:flag).Count | Should -Be 0
        (Get-SfProblems '{"a":true}' $script:number).Count | Should -BeGreaterThan 0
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

    It 'keeps no pair of more than 100,000 characters: <Length>' -ForEach @(@{ Length = 100000; Asked = 1 }, @{ Length = 100001; Asked = 2 }) {
        InModuleScope SoftwareFactory -Parameters @{ length = $Length; asked = $Asked } {
            param($length, $asked)
            Mock Test-Json { $true }
            $json = 'x' * ($length - 1)
            foreach ($n in 1..2) { @(Get-SfSchemaProblem -Json $json -SchemaText 's').Count | Should -Be 0 }
            Should -Invoke Test-Json -Times $asked -Exactly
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

Describe 'Read-SfFactorySchema: the text of one schema of the factory' {

    BeforeEach { InModuleScope SoftwareFactory { $script:SfSchemaTexts.Clear() } }

    It 'gives the text of the file, the first time and the next' {
        $want = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/work-types.schema.json'))
        foreach ($n in 1..2) { InModuleScope SoftwareFactory { Read-SfFactorySchema -Path 'schemas/work-types.schema.json' } | Should -BeExactly $want }
    }

    It 'gives each schema its own text' {
        $texts = InModuleScope SoftwareFactory { foreach ($n in 1..2) { Read-SfFactorySchema -Path 'schemas/worker-script-input.schema.json'; Read-SfFactorySchema -Path 'schemas/worker-script-result.schema.json' } }
        $texts[0] | Should -Match '"title": "Worker script input"'
        $texts[1] | Should -Match '"title": "Worker script result"'
        $texts[2] | Should -BeExactly $texts[0]
        $texts[3] | Should -BeExactly $texts[1]
    }

    It 'finds the file one time' {
        InModuleScope SoftwareFactory {
            $script:tfile = Get-SfFactoryFilePath -Path 'schemas/work-types.schema.json'
            Mock Get-SfFactoryFilePath { $script:tfile }
            foreach ($n in 1..3) { $null = Read-SfFactorySchema -Path 'schemas/work-types.schema.json' }
            Should -Invoke Get-SfFactoryFilePath -Times 1 -Exactly
        }
    }

    It 'throws each time for a schema that is not there, and keeps nothing for it' {
        InModuleScope SoftwareFactory {
            foreach ($n in 1..2) { { Read-SfFactorySchema -Path 'schemas/none.schema.json' } | Should -Throw '*schemas/none.schema.json is not there*' }
            $script:SfSchemaTexts.Count | Should -Be 0
        }
    }
}
