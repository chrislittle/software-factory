#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# CLAUDE.md hard rule 1 (contract-first) and the schemas-and-contracts skill:
# every schema in schemas/ is draft 2020-12, has a schemaVersion with a const,
# and has at least one sample in schemas/samples/ that it accepts. A sample is
# named <schema-name>.json or <schema-name>.<anything>.json.

#
# While schemas/ is empty, the per-schema cases do not run; the planted cases
# below prove the checker works first.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))

    function Test-SfSchemaFolder {
        <#
            Every problem with the schemas and samples under $Root, one string
            each. Empty means every schema is well formed and every sample is
            accepted.
        #>
        param([Parameter(Mandatory)][string]$Root)
        $dir = Join-Path $Root 'schemas'
        if (-not (Test-Path -LiteralPath $dir)) { return }
        $samplesDir = Join-Path $dir 'samples'
        foreach ($schemaFile in Get-ChildItem -LiteralPath $dir -Filter '*.schema.json' -File) {
            $name = $schemaFile.Name -replace '\.schema\.json$', ''
            $text = [System.IO.File]::ReadAllText($schemaFile.FullName)
            try { $schema = $text | ConvertFrom-Json -AsHashtable -ErrorAction Stop }
            catch { "${name}: the schema is not valid JSON"; continue }
            if ($schema['$schema'] -ne 'https://json-schema.org/draft/2020-12/schema') { "${name}: `$schema is not draft 2020-12" }
            $sv = $schema['properties']?['schemaVersion']
            if (-not $sv -or -not $sv.ContainsKey('const')) { "${name}: no schemaVersion property with a const"; continue }
            if (@($schema['required']) -notcontains 'schemaVersion') { "${name}: schemaVersion is not required" }

            $samples = @(Get-ChildItem -LiteralPath $samplesDir -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -eq "$name.json" -or $_.Name -like "$name.*.json" })
            if (-not $samples.Count) { "${name}: no sample in schemas/samples"; continue }
            foreach ($s in $samples) {
                $json = [System.IO.File]::ReadAllText($s.FullName)
                # Test-Json's answer alone is not enough (measured, PowerShell
                # 7.6, 2026-11-29): for a schema it cannot parse ("type":
                # "objekt", "enum":"x") it answers True and writes the error
                # "Cannot parse the JSON schema."; for a $ref it cannot resolve
                # it answers False. So every error is read, whatever the
                # answer: "The JSON is not valid with the schema: ..." is a
                # refused sample, and any other error is a broken schema
                # (SF-MODULE-1 review and re-review).
                $tjErrors = $null
                $ok = Test-Json -Json $json -Schema $text -ErrorAction SilentlyContinue -ErrorVariable tjErrors
                $messages = @($tjErrors | ForEach-Object { $_.Exception.Message })
                $broken = @($messages | Where-Object { $_ -notlike 'The JSON is not valid with the schema*' })
                if ($broken.Count) { "${name}: the schema cannot be loaded: $($broken -join ' ')" }
                elseif (-not $ok -or $messages.Count) { "${name}: sample $($s.Name) is refused by its schema: $($messages -join ' ')" }
            }
        }
        foreach ($s in Get-ChildItem -LiteralPath $samplesDir -Filter '*.json' -File -ErrorAction SilentlyContinue) {
            $base = ($s.Name -split '\.')[0]
            if (-not (Test-Path -LiteralPath (Join-Path $dir "$base.schema.json"))) { "sample $($s.Name) has no schema named $base.schema.json" }
        }
    }

    function New-SfPlantedSchemas {
        param([hashtable]$Files)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        foreach ($rel in $Files.Keys) {
            $path = Join-Path $root $rel
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($path, $Files[$rel])
        }
        $root
    }

    $script:goodSchema = '{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["schemaVersion","state"],"properties":{"schemaVersion":{"const":1},"state":{"enum":["ready","building"]}},"additionalProperties":false}'
}

Describe 'schemas: the repository' {

    It 'every schema is well formed, and every sample is accepted by its schema' {
        @(Test-SfSchemaFolder -Root $script:repoRoot) -join '; ' | Should -BeNullOrEmpty
    }
}

Describe 'schemas: the checker finds what it must' {

    It 'accepts a good schema and sample' {
        $root = New-SfPlantedSchemas @{ 'schemas/job.schema.json' = $script:goodSchema; 'schemas/samples/job.json' = '{"schemaVersion":1,"state":"ready"}' }
        @(Test-SfSchemaFolder -Root $root) | Should -BeNullOrEmpty
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'a sample the schema refuses'; Schema = $null; Sample = '{"schemaVersion":1,"state":"flying"}'; Want = '*is refused by its schema*' }
        @{ What = 'a schema with no sample';     Schema = $null; Sample = $null;                                  Want = '*no sample*' }
        @{ What = 'another draft';               Schema = '{"$schema":"http://json-schema.org/draft-07/schema#","type":"object","required":["schemaVersion"],"properties":{"schemaVersion":{"const":1}}}'; Sample = '{"schemaVersion":1}'; Want = '*not draft 2020-12*' }
        @{ What = 'no schemaVersion const';      Schema = '{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["schemaVersion"],"properties":{"schemaVersion":{"type":"integer"}}}'; Sample = '{"schemaVersion":1}'; Want = '*no schemaVersion property with a const*' }
        @{ What = 'schemaVersion not required';  Schema = '{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"schemaVersion":{"const":1}}}'; Sample = '{"schemaVersion":1}'; Want = '*schemaVersion is not required*' }
        @{ What = 'a schema that cannot load';   Schema = '{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["schemaVersion"],"properties":{"schemaVersion":{"const":1},"x":{"$ref":"#/$defs/missing"}}}'; Sample = '{"schemaVersion":1,"x":1}'; Want = '*cannot be loaded*' }
        @{ What = 'a schema Test-Json cannot parse'; Schema = '{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"objekt","required":["schemaVersion"],"properties":{"schemaVersion":{"const":1},"state":{"enum":"ready"}}}'; Sample = '{"schemaVersion":1,"state":"anything"}'; Want = '*cannot be loaded*' }
        @{ What = 'invalid JSON';                Schema = '{"$schema":'; Sample = '{}'; Want = '*not valid JSON*' }
    ) {
        $files = @{ 'schemas/job.schema.json' = ($Schema ?? $script:goodSchema) }
        if ($Sample) { $files['schemas/samples/job.json'] = $Sample }
        $found = @(Test-SfSchemaFolder -Root (New-SfPlantedSchemas $files))
        ($found -join '; ') | Should -BeLike $Want
    }

    It 'refuses a sample with no schema' {
        $root = New-SfPlantedSchemas @{ 'schemas/job.schema.json' = $script:goodSchema; 'schemas/samples/job.json' = '{"schemaVersion":1,"state":"ready"}'; 'schemas/samples/orphan.json' = '{}' }
        (@(Test-SfSchemaFolder -Root $root) -join '; ') | Should -BeLike '*orphan.json has no schema*'
    }

    It 'reads a second sample named <schema>.<case>.json' {
        $root = New-SfPlantedSchemas @{ 'schemas/job.schema.json' = $script:goodSchema; 'schemas/samples/job.json' = '{"schemaVersion":1,"state":"ready"}'; 'schemas/samples/job.bad.json' = '{"schemaVersion":1,"state":"x"}' }
        (@(Test-SfSchemaFolder -Root $root) -join '; ') | Should -BeLike '*job.bad.json is refused*'
    }
}
