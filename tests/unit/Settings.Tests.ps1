#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-SETTINGS-1: the per-target settings file (design section 9, design rule 10,
# section 13: the bootstrap writes it as .factory/settings.json in the target).
#
# What these tests hold:
# - Read-SfTargetSettings reads the JSON text of the file. It refuses an unknown
#   schemaVersion and each missing required field by name, in a plain sentence,
#   and never guesses. It fills a default only where the design names one.
# - The reader's field table and schemas/target-settings.schema.json say the
#   same thing (required, defaults, enums, minimums, patterns), field by field,
#   in both directions: a rule decided in two places is held to one test
#   (AGENTS.md section 1, item 7).
# - Test-SfRiskyPath answers "is this path risky" from the file, and the answer
#   changes when the file changes.
#
# The cases that remove one required field, and the cases that change one
# default, are made from the schema itself at discovery, and their counts are
# asserted, so a list that binds to nothing fails (writing-tests skill).
BeforeDiscovery {
    # Each field that has a default in the schema, and a value that is not the
    # default. The test 'the table of changes covers every default of the
    # schema' proves this table names every default and nothing else.
    $script:defaultCases = @(
        @{ FieldPath = 'versionLimits.patch.mustItems';          Value = 12 }
        @{ FieldPath = 'versionLimits.patch.paidTestItems';      Value = 0 }
        @{ FieldPath = 'versionLimits.patch.securityPassItems';  Value = 6 }
        @{ FieldPath = 'versionLimits.patch.mustItemsInOneArea'; Value = 2 }
        @{ FieldPath = 'versionLimits.minor.mustItems';          Value = 40 }
        @{ FieldPath = 'versionLimits.minor.paidTestItems';      Value = 2 }
        @{ FieldPath = 'versionLimits.minor.securityPassItems';  Value = 5 }
        @{ FieldPath = 'versionLimits.minor.mustItemsInOneArea'; Value = 4 }
        @{ FieldPath = 'laterVersionBuilderShare';               Value = 0 }
        @{ FieldPath = 'release.publicRepository';               Value = 'contoso/other-public' }
        # Ordered, in the order of the schema, so the JSON of the value and of
        # what the reader gives back can be compared as text.
        @{ FieldPath = 'release.laterSteps';                     Value = @([ordered]@{ what = 'A workflow publishes the release notes.'; workflow = 'notes.yml'; repository = 'target'; startedBy = 'factory' }) }
        @{ FieldPath = 'mergeCall';                              Value = 'owner-command' }
        # SF-GAMING-REVIEW-1: the switch of the gaming check, off by default.
        @{ FieldPath = 'gamingCheck';                            Value = $true }
        # SF-JOB-FACTS-1: the definition of each complexity, and where a
        # builder of each complexity may run.
        @{ FieldPath = 'complexity.simple.definition';           Value = 'The change is one file and its test.' }
        @{ FieldPath = 'complexity.simple.runsOn';               Value = @('pc', 'anthropic-cloud') }
        @{ FieldPath = 'complexity.complex.definition';          Value = 'The change needs a design.' }
        @{ FieldPath = 'complexity.complex.runsOn';              Value = @('pc', 'github-hosted-runner') }
    )

    $discRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $discSchemaFile = Join-Path $discRoot 'schemas/target-settings.schema.json'
    $script:requiredCases = @()
    if (Test-Path -LiteralPath $discSchemaFile) {
        $discSchema = [System.IO.File]::ReadAllText($discSchemaFile) | ConvertFrom-Json -AsHashtable
        function Get-SfDiscRequired {
            param($Node, [string]$Prefix)
            if ($Node.ContainsKey('$ref')) { $Node = $discSchema['$defs'][($Node['$ref'] -replace '^#/\$defs/', '')] }
            if ($Node['type'] -eq 'array' -and $Node['items'] -is [System.Collections.IDictionary] -and $Node['items']['type'] -eq 'object') {
                Get-SfDiscRequired -Node $Node['items'] -Prefix "$Prefix[0]"
                return
            }
            if ($Node['type'] -ne 'object') { return }
            foreach ($name in @($Node['required'])) {
                if ($name -and $name -ne 'schemaVersion') { $Prefix ? "$Prefix.$name" : $name }
            }
            foreach ($name in @($Node['properties'].Keys)) {
                Get-SfDiscRequired -Node $Node['properties'][$name] -Prefix ($Prefix ? "$Prefix.$name" : $name)
            }
        }
        $script:requiredCases = @(Get-SfDiscRequired -Node $discSchema -Prefix '' | ForEach-Object { @{ FieldPath = $_ } })
    }
}

BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    # The switch of the gaming check is private to the module
    # (SF-GAMING-REVIEW-1): this runs it there.
    function Get-SfGamingSwitch {
        param($Settings)
        InModuleScope SoftwareFactory -Parameters @{ s = $Settings } { param($s) Test-SfGamingCheckOn -Settings $s }
    }

    $script:schemaFile = Join-Path $script:repoRoot 'schemas/target-settings.schema.json'
    $script:schemaText = [System.IO.File]::ReadAllText($script:schemaFile)
    $script:schema = $script:schemaText | ConvertFrom-Json -AsHashtable
    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:minimalText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json'))

    function Get-SfSample {
        <# A fresh, changeable copy of a sample, as a hashtable. #>
        param([string]$Text = $script:sampleText)
        ConvertFrom-Json -InputObject $Text -AsHashtable -NoEnumerate -Depth 20
    }

    function ConvertTo-SfJsonText {
        param($Doc)
        ConvertTo-Json -InputObject $Doc -Depth 20 -Compress
    }

    function Split-SfFieldPath {
        <# 'release.laterSteps[0].what' -> 'release', 'laterSteps', 0, 'what' #>
        param([string]$FieldPath)
        foreach ($part in $FieldPath -split '\.') {
            if ($part -match '^(?<name>[^\[]+)\[(?<index>\d+)\]$') { $Matches['name']; [int]$Matches['index'] }
            else { $part }
        }
    }

    function Get-SfParentNode {
        param($Doc, [string]$FieldPath)
        $parts = @(Split-SfFieldPath $FieldPath)
        $node = $Doc
        if ($parts.Count -gt 1) { foreach ($part in $parts[0..($parts.Count - 2)]) { $node = $node[$part] } }
        [pscustomobject]@{ Node = $node; Key = $parts[-1] }
    }

    function Remove-SfField {
        param($Doc, [string]$FieldPath)
        $at = Get-SfParentNode -Doc $Doc -FieldPath $FieldPath
        if (-not $at.Node.Contains($at.Key)) { throw "The test sample has no field $FieldPath to remove." }
        $at.Node.Remove($at.Key)
        $Doc
    }

    function Set-SfField {
        param($Doc, [string]$FieldPath, $Value)
        $at = Get-SfParentNode -Doc $Doc -FieldPath $FieldPath
        $at.Node[$at.Key] = $Value
        $Doc
    }

    function Get-SfSettingValue {
        <# Reads a field path from what the reader gave back. #>
        param($Settings, [string]$FieldPath)
        $node = $Settings
        foreach ($part in @(Split-SfFieldPath $FieldPath)) { $node = ($part -is [int]) ? $node[$part] : $node.$part }
        , $node
    }

    function Test-SfSchemaAccepts {
        param([string]$Json)
        $tjErrors = $null
        $ok = Test-Json -Json $Json -Schema $script:schemaText -ErrorAction SilentlyContinue -ErrorVariable tjErrors
        $ok -and -not @($tjErrors).Count
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'target settings: the sample reads' {

    It 'reads the sample for the sandbox and gives back its values' {
        $s = Read-SfTargetSettings -Json $script:sampleText
        $s.schemaVersion | Should -Be 10
        # SF-JOB-FACTS-1: the sample writes the places of a complex job, and
        # leaves the places of a simple job to the default. SF-ROUTE-BUILDER-HOST-1:
        # the sample writes the new default of a complex job.
        @($s.complexity.complex.runsOn) | Should -Be @('pc', 'anthropic-cloud')
        @($s.complexity.simple.runsOn) | Should -Be @('pc', 'github-hosted-runner', 'anthropic-cloud')
        $s.complexity.simple.definition | Should -BeLike 'The item says exactly what to change.*'
        # SF-GAMING-REVIEW-1: the sample turns the gaming check on.
        $s.gamingCheck | Should -BeTrue
        Get-SfGamingSwitch -Settings $s | Should -BeTrue
        @($s.owners) | Should -Be @('contoso-owner')
        $s.controlIssue | Should -Be 1
        $s.versionInWork | Should -BeExactly '1.1.2'
        $s.PSObject.TypeNames | Should -Contain 'SoftwareFactory.TargetSettings'
        @($s.ciRunners) | Should -Be @('ubuntu-latest')
        $s.release.workflow | Should -Be 'release.yml'
        $s.release.publicRepository | Should -Be 'contoso/factory-sandbox-public'
        @($s.release.laterSteps).Count | Should -Be 4
        $s.release.laterSteps[2].startedBy | Should -Be 'owner'
        $s.coordinator.lockIssue | Should -Be 1
        @($s.trustedSources).Count | Should -Be 6
        # SF-DECIDER-1: the decider source, a GitHub App of its own.
        $s.trustedSources[5].kind | Should -BeExactly 'decider'
        $s.trustedSources[5].login | Should -BeExactly 'contoso-decider[bot]'
        $s.trustedSources[0].performedViaGitHubApp | Should -Be 'claude'
        # SF-FAIL-BEFORE-PASS-AFTER-1: the test record source and the paths
        # that need no test record.
        $s.trustedSources[4].kind | Should -BeExactly 'testRecord'
        @($s.testRecord.notNeededPaths) | Should -Be @('docs/**')
        $s.mergeCall | Should -Be 'not-decided'
        $s.factoryMergesByItself | Should -BeFalse
        @($s.paidTests).Count | Should -Be 1
    }

    It 'reads every sample of the schema with no refusal: <Name>' -ForEach @(
        Get-ChildItem -LiteralPath (Join-Path ([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))) 'schemas/samples') -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq 'target-settings.json' -or $_.Name -like 'target-settings.*.json' } |
            ForEach-Object { @{ Name = $_.Name; File = $_.FullName } }
    ) {
        { Read-SfTargetSettings -Json ([System.IO.File]::ReadAllText($File)) } | Should -Not -Throw
    }

    It 'has three samples: the full one, the minimal one and one for the Azure Functions coordinator' {
        @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'schemas/samples') -File |
            Where-Object { $_.Name -eq 'target-settings.json' -or $_.Name -like 'target-settings.*.json' }).Count | Should -Be 3
    }

    It 'gives back a new copy each time, so a change to one read does not reach the next' {
        $first = Read-SfTargetSettings -Json $script:minimalText
        $first.release.laterSteps += @{ what = 'x' }
        $first.versionLimits.patch.mustItems = 99
        $second = Read-SfTargetSettings -Json $script:minimalText
        @($second.release.laterSteps).Count | Should -Be 0
        $second.versionLimits.patch.mustItems | Should -Be 15
    }
}

Describe 'target settings: the reader and the schema say the same thing' {

    BeforeAll {
        function Resolve-SfSchemaNode {
            param($Node)
            if ($Node.ContainsKey('$ref')) { return $script:schema['$defs'][($Node['$ref'] -replace '^#/\$defs/', '')] }
            $Node
        }

        function Compare-SfFieldToSchema {
            <# Every difference between one field table entry and its schema node, one string each. #>
            param($Field, $Node, [string]$Where)
            $Node = Resolve-SfSchemaNode $Node
            $kind = $Field.Kind
            $types = @($Node['type'])
            switch ($kind) {
                'object' {
                    if ($types -notcontains 'object') { "${Where}: the schema type is not object" }
                    if ($Node['additionalProperties'] -ne $false) { "${Where}: the schema allows other fields" }
                    Compare-SfFieldsToSchema -Fields $Field.Fields -Node $Node -Where $Where
                }
                'objects' {
                    if ($types -notcontains 'array') { "${Where}: the schema type is not array" }
                    $items = $Node['items']
                    if (@($items['type']) -notcontains 'object') { "${Where}: the schema items are not objects" }
                    if ($items['additionalProperties'] -ne $false) { "${Where}: the schema items allow other fields" }
                    Compare-SfFieldsToSchema -Fields $Field.Fields -Node $items -Where "$Where[]"
                }
                'integer' { if ($types -notcontains 'integer') { "${Where}: the schema type is not integer" } }
                'number' { if ($types -notcontains 'number') { "${Where}: the schema type is not number" } }
                'boolean' { if ($types -notcontains 'boolean') { "${Where}: the schema type is not boolean" } }
                'string' {
                    if ($types -notcontains 'string') { "${Where}: the schema type is not string" }
                    if ($Node['minLength'] -ne 1) { "${Where}: the schema minLength is not 1" }
                    if ($Field.Pattern -ne $Node['pattern']) { "${Where}: the pattern is '$($Field.Pattern)' in the reader and '$($Node['pattern'])' in the schema" }
                }
                'enum' {
                    if ((@($Field.Values) -join ',') -cne (@($Node['enum']) -join ',')) { "${Where}: the values are '$(@($Field.Values) -join ',')' in the reader and '$(@($Node['enum']) -join ',')' in the schema" }
                }
                'globs' {
                    if ($types -notcontains 'array') { "${Where}: the schema type is not array" }
                    if ($Node['items']['minLength'] -ne 1) { "${Where}: the schema minLength of a pattern is not 1" }
                    if ($Field.Pattern -cne $Node['items']['pattern']) { "${Where}: the path pattern rule is '$($Field.Pattern)' in the reader and '$($Node['items']['pattern'])' in the schema" }
                }
                'strings' {
                    if ($types -notcontains 'array') { "${Where}: the schema type is not array" }
                    if ($Node['items']['type'] -ne 'string' -or $Node['items']['minLength'] -ne 1) { "${Where}: the schema items are not texts" }
                    if ($Field.MinItems -ne $Node['minItems']) { "${Where}: minItems is $($Field.MinItems) in the reader and $($Node['minItems']) in the schema" }
                    if ($Field.Pattern -cne $Node['items']['pattern']) { "${Where}: the pattern of each text is '$($Field.Pattern)' in the reader and '$($Node['items']['pattern'])' in the schema" }
                }
                default { "${Where}: the reader has a kind the test does not know: $kind" }
            }
            if ($Field.ContainsKey('Min') -and $Field.Min -ne $Node['minimum']) { "${Where}: the minimum is $($Field.Min) in the reader and $($Node['minimum']) in the schema" }
            if (-not $Field.ContainsKey('Min') -and $Node.ContainsKey('minimum')) { "${Where}: the schema has a minimum and the reader has none" }
            if ([bool]$Field.Nullable -ne ($types -contains 'null')) { "${Where}: null is allowed in one and not the other" }
            if ($Field.ContainsKey('Default') -ne $Node.ContainsKey('default')) { "${Where}: a default is in one and not the other" }
            elseif ($Field.ContainsKey('Default') -and (ConvertTo-Json -InputObject $Field.Default -Compress -Depth 5) -cne (ConvertTo-Json -InputObject $Node['default'] -Compress -Depth 5)) {
                "${Where}: the default is $(ConvertTo-Json -InputObject $Field.Default -Compress) in the reader and $(ConvertTo-Json -InputObject $Node['default'] -Compress) in the schema"
            }
        }

        function Compare-SfFieldsToSchema {
            param($Fields, $Node, [string]$Where)
            $schemaNames = @($Node['properties'].Keys | Where-Object { $_ -ne 'schemaVersion' } | Sort-Object)
            $readerNames = @($Fields | ForEach-Object { $_.Name } | Sort-Object)
            foreach ($n in $schemaNames) { if ($readerNames -cnotcontains $n) { "$Where.${n}: in the schema, not in the reader" } }
            foreach ($n in $readerNames) { if ($schemaNames -cnotcontains $n) { "$Where.${n}: in the reader, not in the schema" } }
            $schemaRequired = @(@($Node['required']) | Where-Object { $_ -and $_ -ne 'schemaVersion' } | Sort-Object)
            $readerRequired = @($Fields | Where-Object { $_.Required } | ForEach-Object { $_.Name } | Sort-Object)
            if (($schemaRequired -join ',') -cne ($readerRequired -join ',')) { "${Where}: required is '$($readerRequired -join ',')' in the reader and '$($schemaRequired -join ',')' in the schema" }
            foreach ($f in $Fields) {
                if ($Node['properties'].Contains($f.Name)) { Compare-SfFieldToSchema -Field $f -Node $Node['properties'][$f.Name] -Where "$Where.$($f.Name)" }
            }
        }

        $script:fields = & (Get-Module SoftwareFactory) { Get-SfTargetSettingsField }
    }

    It 'the field table reads something' {
        @($script:fields).Count | Should -BeGreaterOrEqual 10
    }

    It 'every field, its kind, required, default, minimum, pattern and values match the schema' {
        @(Compare-SfFieldsToSchema -Fields $script:fields -Node $script:schema -Where '') -join '; ' | Should -BeNullOrEmpty
    }

    It 'the comparison finds a planted difference' {
        # The checker itself must be able to fail: one default changed, one
        # field added, one required flag dropped.
        $planted = $script:fields | ConvertTo-Json -Depth 10 | ConvertFrom-Json -AsHashtable
        $planted[0].Required = $false
        $planted += @{ Name = 'extra'; Kind = 'boolean'; Required = $false }
        $found = @(Compare-SfFieldsToSchema -Fields $planted -Node $script:schema -Where '')
        ($found -join '; ') | Should -BeLike '*required is*'
        ($found -join '; ') | Should -BeLike '*.extra: in the reader, not in the schema*'
    }

    It 'the schema version is const 10, and the reader names the same version' {
        $script:schema['properties']['schemaVersion']['const'] | Should -Be 10
        (Read-SfTargetSettings -Json $script:minimalText).schemaVersion | Should -Be 10
    }

    It 'the schema refuses a field it does not know, at the top and inside' {
        $doc = Get-SfSample; $doc['extra'] = 1
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeFalse
        $doc = Get-SfSample; $doc['risk']['extra'] = 1
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeFalse
    }
}

Describe 'target settings: the reader refuses what it cannot read' {

    It 'has a case for each required field of the schema' -ForEach @(@{ Cases = $script:requiredCases }) {
        # The cases are made at discovery; they reach the run through -ForEach.
        # Every required field of the schema but schemaVersion: 10 at the top
        # (owners, controlIssue and versionInWork since version 2), 2 in risk,
        # 2 in a paid test, 1 in release, 4 in a later step, 5 in spendLimits,
        # 3 in a trusted source. The lock issue is needed only by a routine
        # coordinator: Get-SfCoordinatorSettingsProblem, below.
        $Cases.Count | Should -Be 27
        foreach ($name in 'owners', 'controlIssue', 'versionInWork') { @($Cases | ForEach-Object { $_.FieldPath }) | Should -Contain $name }
        @($Cases | ForEach-Object { $_.FieldPath }) | Should -Contain 'trustedSources[0].performedViaGitHubApp'
        @($Cases | ForEach-Object { $_.FieldPath }) | Should -Not -Contain 'coordinator.lockIssue'
        @($Cases | ForEach-Object { $_.FieldPath }) | Should -Contain 'release.laterSteps[0].startedBy'
        @($Cases | ForEach-Object { $_.FieldPath }) | Should -Contain 'spendLimits.paidTestUsdPerMonth'
    }

    It 'refuses a file with <FieldPath> left out, by name and in a plain sentence' -ForEach $script:requiredCases {
        $doc = Remove-SfField -Doc (Get-SfSample) -FieldPath $FieldPath
        $json = ConvertTo-SfJsonText $doc
        $err = $null
        try { Read-SfTargetSettings -Json $json | Out-Null } catch { $err = $_.Exception.Message }
        $leaf = ($FieldPath -split '\.')[-1] -replace '\[\d+\]', ''
        $err | Should -BeLike "The factory refuses the settings file.*The settings file does not give * (*$leaf)."
        # [ is a wildcard character in -BeLike: the path is escaped.
        $err | Should -BeLike "*($([WildcardPattern]::Escape($FieldPath)))*"
        # The schema refuses the same file, so the two agree.
        Test-SfSchemaAccepts $json | Should -BeFalse
    }

    It 'refuses a file with schema version <Version>' -ForEach @(
        # SF-RISKY-GLOB-1: version 10 is read now; 11 is the first refused.
        @{ Version = 11;    Want = '*schema version 11. The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = 0;     Want = '*schema version 0. The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '2';   Want = '*schema version "2". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '3';   Want = '*schema version "3". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '4';   Want = '*schema version "4". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '5';   Want = '*schema version "5". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '6';   Want = '*schema version "6". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '7';   Want = '*schema version "7". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '8';   Want = '*schema version "8". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '9';   Want = '*schema version "9". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = 2.5;   Want = '*schema version 2.5. The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
        @{ Version = '1';   Want = '*schema version "1". The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.' }
    ) {
        # A text "1" is not the number 1: the schema refuses it too.
        $doc = Set-SfField -Doc (Get-SfSample) -FieldPath 'schemaVersion' -Value $Version
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage $Want
    }

    It 'names nothing but the version when the version is unknown: it never guesses at the other fields' {
        $doc = Get-SfSample
        $doc['schemaVersion'] = 11
        $doc.Remove('ciRunners')
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeLike '*schema version 11*'
        $err | Should -Not -BeLike '*ciRunners*'
    }

    # SF-FAIL-BEFORE-PASS-AFTER-1: version 3 added the testRecord field and
    # the trusted source kind testRecord. A version 2 file with neither is
    # still read; a version 2 file with one of them is refused by name.
    It 'reads a version 2 file with no part of version 3, as version 10 with no test record source and no list' {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['schemaVersion'] = 2
        $doc['trustedSources'] = @(@{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' })
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        $s.schemaVersion | Should -Be 10
        Get-SfGamingSwitch -Settings $s | Should -BeFalse
        @($s.trustedSources | ForEach-Object { $_.kind }) | Should -Be @('reviewer')
        # No testRecord section: the reader gives none, and the check is off.
        $s.PSObject.Properties['testRecord'] | Should -BeNullOrEmpty
    }

    It 'refuses a version 2 file with <What> of version 3, by name' -ForEach @(
        @{ What = 'the testRecord field'
           Change = { param($d) $d['testRecord'] = @{ notNeededPaths = @('docs/**') } }
           Want = 'The factory refuses the settings file. The settings file has schema version 2, and it has the field testRecord of version 3. Set schemaVersion to 3.' }
        @{ What = 'a trusted source of the kind testRecord'
           Change = { param($d) $d['trustedSources'] = @(@{ kind = 'testRecord'; login = 'contoso-test-runner[bot]'; performedViaGitHubApp = 'contoso-test-runner' }) }
           Want = 'The factory refuses the settings file. The settings file has schema version 2, and it has a trusted source of the kind testRecord of version 3. Set schemaVersion to 3.' }
        @{ What = 'both parts'
           Change = { param($d) $d['testRecord'] = @{}; $d['trustedSources'] = @(@{ kind = 'testRecord'; login = 'contoso-test-runner[bot]'; performedViaGitHubApp = 'contoso-test-runner' }) }
           Want = 'The factory refuses the settings file. The settings file has schema version 2, and it has the field testRecord of version 3. The settings file has schema version 2, and it has a trusted source of the kind testRecord of version 3. Set schemaVersion to 3.' }
    ) {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['schemaVersion'] = 2
        & $Change $doc
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeExactly $Want
        # The same file with version 3 reads.
        $doc['schemaVersion'] = 3
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Not -Throw
    }

    # SF-GAMING-REVIEW-1: version 4 added the gamingCheck field. A version 2
    # or 3 file with no gamingCheck is still read, with the check off; a
    # version 2 or 3 file with the field is refused by name.
    It 'reads a version 3 file with no gamingCheck, as version 10 with the gaming check off' {
        $doc = Get-SfSample
        # SF-DECIDER-1: the sample's decider source is of version 7.
        $doc['trustedSources'] = @($doc['trustedSources'] | Where-Object { $_['kind'] -ne 'decider' })
        $doc['schemaVersion'] = 3
        $doc.Remove('gamingCheck')
        $doc.Remove('complexity')
        # SF-TEST-RECORD-WRITER-1: the sample's test command and test patterns are of version 6.
        $doc['testRecord'].Remove('testCommand'); $doc['testRecord'].Remove('testPaths')
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        $s.schemaVersion | Should -Be 10
        $s.gamingCheck | Should -BeFalse
        Get-SfGamingSwitch -Settings $s | Should -BeFalse
    }

    It 'refuses a version <Version> file with the gamingCheck field of version 4, by name, whatever its value (<Value>)' -ForEach @(
        @{ Version = 3; Value = $true }
        @{ Version = 3; Value = $false }
        @{ Version = 2; Value = $true }
    ) {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['schemaVersion'] = $Version
        $doc['gamingCheck'] = $Value
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeExactly "The factory refuses the settings file. The settings file has schema version $Version, and it has the field gamingCheck of version 4. Set schemaVersion to 4."
        # The same file with version 4 reads, with the switch as the file says.
        $doc['schemaVersion'] = 4
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        Get-SfGamingSwitch -Settings $s | Should -Be $Value
    }

    # SF-JOB-FACTS-1: version 5 added the complexity field. A version 2, 3
    # or 4 file with no complexity is still read, with the defaults; a file
    # of an older version with the field is refused by name.
    It 'reads a version 4 file with no complexity, as version 10 with the defaults of each complexity of version 4' {
        $doc = Get-SfSample
        # SF-DECIDER-1: the sample's decider source is of version 7.
        $doc['trustedSources'] = @($doc['trustedSources'] | Where-Object { $_['kind'] -ne 'decider' })
        $doc['schemaVersion'] = 4
        $doc.Remove('complexity')
        # SF-TEST-RECORD-WRITER-1: the sample's test command and test patterns are of version 6.
        $doc['testRecord'].Remove('testCommand'); $doc['testRecord'].Remove('testPaths')
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        $s.schemaVersion | Should -Be 10
        # SF-ROUTE-BUILDER-HOST-1, review round 1: a file older than version 8
        # keeps the old default of a complex job, the PC only.
        @($s.complexity.complex.runsOn) | Should -Be @('pc')
        @($s.complexity.simple.runsOn) | Should -Be @('pc', 'github-hosted-runner', 'anthropic-cloud')
    }

    It 'refuses a version <Version> file with the complexity field of version 5, by name' -ForEach @(
        @{ Version = 4 }
        @{ Version = 3 }
        @{ Version = 2 }
    ) {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['schemaVersion'] = $Version
        $doc['complexity'] = @{ complex = @{ runsOn = @('pc') } }
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeExactly "The factory refuses the settings file. The settings file has schema version $Version, and it has the field complexity of version 5. Set schemaVersion to 5."
        $doc['schemaVersion'] = 5
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Not -Throw
    }

    It 'refuses a complexity that the factory cannot read: <What>' -ForEach @(
        @{ What = 'a place that is not a builder place'; Value = @{ simple = @{ runsOn = @('pc', 'azure-functions') } }; Want = '*(complexity.simple.runsOn[[]1[]]) must be a text of the form pc, github-hosted-runner or anthropic-cloud.*' }
        @{ What = 'a place in capitals'; Value = @{ complex = @{ runsOn = @('PC') } }; Want = '*(complexity.complex.runsOn[[]0[]])*' }
        @{ What = 'no place'; Value = @{ complex = @{ runsOn = @() } }; Want = '*(complexity.complex.runsOn) must be a list of texts with at least 1 entry.*' }
        @{ What = 'an empty definition'; Value = @{ simple = @{ definition = '' } }; Want = '*(complexity.simple.definition) must be a text.*' }
        @{ What = 'a third answer'; Value = @{ medium = @{ runsOn = @('pc') } }; Want = '*field that the factory does not know (complexity.medium)*' }
        @{ What = 'a list in place of the object'; Value = @('simple'); Want = '*(complexity) must be an object.*' }
    ) {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['complexity'] = $Value
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeLike $Want
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeFalse
    }

    It 'a version 2 file with parts of version 3 and 4 names each part, and asks for version 4' {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['schemaVersion'] = 2
        $doc['testRecord'] = @{}
        $doc['gamingCheck'] = $true
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeExactly 'The factory refuses the settings file. The settings file has schema version 2, and it has the field testRecord of version 3. The settings file has schema version 2, and it has the field gamingCheck of version 4. Set schemaVersion to 4.'
    }

    It 'refuses a gamingCheck that is not true or false: <What>' -ForEach @(
        @{ What = 'a text';  Value = 'true' }
        @{ What = 'null';    Value = $null }
        @{ What = 'a number'; Value = 1 }
    ) {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['gamingCheck'] = $Value
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeLike 'The factory refuses the settings file.*(gamingCheck)*'
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeFalse
    }

    It 'refuses a version 1 file by name, and says in one sentence what to add (SF-MERGE-PROOF-2)' {
        # A version 1 file is the old form of a file the factory wrote: the
        # owner adds three fields and the new version. Nothing is guessed.
        $doc = Get-SfSample
        $doc['schemaVersion'] = 1
        foreach ($name in 'owners', 'controlIssue', 'versionInWork') { $doc.Remove($name) }
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeExactly 'The factory refuses the settings file. The settings file has schema version 1. The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10. Add owners, controlIssue and versionInWork, and set schemaVersion to 2.'
    }

    It 'refuses a file with no schema version' {
        $doc = Remove-SfField -Doc (Get-SfSample) -FieldPath 'schemaVersion'
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage '*does not give its schema version (schemaVersion).*'
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'an empty file';      Json = '';            Want = 'The factory refuses the settings file. The settings file is empty.' }
        @{ What = 'a file of spaces';   Json = "  `n ";       Want = 'The factory refuses the settings file. The settings file is empty.' }
        @{ What = 'text that is not JSON'; Json = '{"schemaVersion":'; Want = 'The factory refuses the settings file. The settings file is not valid JSON.' }
        @{ What = 'a JSON list';        Json = '[{"schemaVersion":1}]'; Want = 'The factory refuses the settings file. The settings file is not a JSON object.' }
        @{ What = 'a JSON text';        Json = '"settings"';  Want = 'The factory refuses the settings file. The settings file is not a JSON object.' }
        @{ What = 'JSON null';          Json = 'null';        Want = 'The factory refuses the settings file. The settings file is not a JSON object.' }
    ) {
        { Read-SfTargetSettings -Json $Json } | Should -Throw -ExpectedMessage $Want
    }

    It 'refuses a field it does not know: <FieldPath>' -ForEach @(
        @{ FieldPath = 'riskPaths' }
        @{ FieldPath = 'risk.otherPaths' }
        @{ FieldPath = 'versionLimits.major' }
        @{ FieldPath = 'release.laterSteps[1].when' }
        @{ FieldPath = 'roles' }
    ) {
        # A misspelt optional field would otherwise be dropped in silence and
        # its default used: a guess.
        $doc = Set-SfField -Doc (Get-SfSample) -FieldPath $FieldPath -Value 1
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage "*has a field that the factory does not know ($([WildcardPattern]::Escape($FieldPath))).*"
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeFalse
    }

    It 'refuses a field name in another case, as the schema does' {
        $doc = Get-SfSample
        $doc.Remove('ciRunners')
        $doc['CIRunners'] = @('ubuntu-latest')
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeLike '*does not give the CI runners (ciRunners).*'
        $err | Should -BeLike '*does not know (CIRunners).*'
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeFalse
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'a text for a whole number';       FieldPath = 'coordinator.lockIssue';            Value = '1';        Want = '*the lock issue of the coordinator (coordinator.lockIssue) must be a whole number of 1 or more.*' }
        @{ What = 'a lock issue of 0';               FieldPath = 'coordinator.lockIssue';            Value = 0;          Want = '*(coordinator.lockIssue) must be a whole number of 1 or more.*' }
        @{ What = 'a fraction for a whole number';   FieldPath = 'versionLimits.patch.mustItems';    Value = 2.5;        Want = '*(versionLimits.patch.mustItems) must be a whole number of 0 or more.*' }
        @{ What = 'a negative builder share';        FieldPath = 'laterVersionBuilderShare';         Value = -1;         Want = '*(laterVersionBuilderShare) must be a whole number of 0 or more.*' }
        @{ What = 'true or false as a text';         FieldPath = 'factoryMergesByItself';            Value = 'false';    Want = '*(factoryMergesByItself) must be true or false.*' }
        @{ What = 'a number for true or false';      FieldPath = 'factoryMergesByItself';            Value = 0;          Want = '*(factoryMergesByItself) must be true or false.*' }
        @{ What = 'a negative spend limit';          FieldPath = 'spendLimits.claudeApiUsdPerMonth'; Value = -5;         Want = '*(spendLimits.claudeApiUsdPerMonth) must be a number of 0 or more.*' }
        @{ What = 'a text for a spend limit';        FieldPath = 'spendLimits.azureUsdPerMonth';     Value = '10';       Want = '*(spendLimits.azureUsdPerMonth) must be a number of 0 or more.*' }
        @{ What = 'no CI runner';                    FieldPath = 'ciRunners';                        Value = @();        Want = '*the CI runners (ciRunners) must be a list of texts with at least 1 entry.*' }
        @{ What = 'an empty CI runner name';         FieldPath = 'ciRunners';                        Value = @('');      Want = '*(ciRunners) must be a list of texts with at least 1 entry.*' }
        @{ What = 'one text for a list';             FieldPath = 'ciRunners';                        Value = 'ubuntu-latest'; Want = '*(ciRunners) must be a list of texts with at least 1 entry.*' }
        @{ What = 'an empty release workflow';       FieldPath = 'release.workflow';                 Value = '';         Want = '*the release workflow (release.workflow) must be a text.*' }
        @{ What = 'a public repository with no owner'; FieldPath = 'release.publicRepository';       Value = 'factory-sandbox-public'; Want = '*(release.publicRepository) must be a text of the form*' }
        @{ What = 'an Azure region in upper case';   FieldPath = 'coordinator.azureRegion';          Value = 'West US';  Want = '*(coordinator.azureRegion) must be a text of the form*' }
        @{ What = 'one text for a list of patterns'; FieldPath = 'risk.layer2ScanPaths';             Value = 'infra/**'; Want = '*(risk.layer2ScanPaths) must be a list of path patterns.*' }
        @{ What = 'a number in a list of patterns';  FieldPath = 'risk.layer2ScanPaths';             Value = @(7);       Want = '*(risk.layer2ScanPaths`[0`]) must be a text.*' }
        @{ What = 'a trusted source of no kind the factory knows'; FieldPath = 'trustedSources[0].kind'; Value = 'builder'; Want = '*(trustedSources`[0`].kind) must be one of: coordinator, reviewer, securityReviewer, layer2ScanRecord, testRecord, decider.*' }
        @{ What = 'a login with a space';            FieldPath = 'trustedSources[0].login';          Value = 'contoso owner'; Want = '*(trustedSources`[0`].login) must be a text of the form*' }
        @{ What = 'an app name in upper case';       FieldPath = 'trustedSources[0].performedViaGitHubApp'; Value = 'Claude'; Want = '*(trustedSources`[0`].performedViaGitHubApp) must be a text of the form*' }
        @{ What = 'no owner';                        FieldPath = 'owners';                           Value = @();        Want = '*the owners (owners) must be a list of texts with at least 1 entry.*' }
        @{ What = 'one text for the owners';         FieldPath = 'owners';                           Value = 'contoso-owner'; Want = '*the owners (owners) must be a list of texts with at least 1 entry.*' }
        @{ What = 'an owner with a space';           FieldPath = 'owners';                           Value = @('contoso-owner', 'contoso owner'); Want = '*the owners (owners`[1`]) must be a text of the form <login>*' }
        @{ What = 'an owner that is a GitHub App';   FieldPath = 'owners';                           Value = @('contoso-factory[bot]'); Want = '*the owners (owners`[0`]) must be a text of the form <login>*' }
        @{ What = 'null owners';                     FieldPath = 'owners';                           Value = $null;      Want = '*gives no value for the owners (owners).*' }
        @{ What = 'a control issue of 0';            FieldPath = 'controlIssue';                     Value = 0;          Want = '*the control issue (controlIssue) must be a whole number of 1 or more.*' }
        @{ What = 'a control issue as a text';       FieldPath = 'controlIssue';                     Value = '7';        Want = '*the control issue (controlIssue) must be a whole number of 1 or more.*' }
        @{ What = 'a version in work with two parts'; FieldPath = 'versionInWork';                   Value = '1.2';      Want = '*the version in work (versionInWork) must be a text of the form x.y.z*' }
        @{ What = 'a version in work with a v';      FieldPath = 'versionInWork';                    Value = 'v1.2.0';   Want = '*the version in work (versionInWork) must be a text of the form x.y.z*' }
        @{ What = 'a version in work as a number';   FieldPath = 'versionInWork';                    Value = 1;          Want = '*the version in work (versionInWork) must be a text.*' }
        @{ What = 'a merge call in another case';   FieldPath = 'mergeCall';                        Value = 'Owner-Command'; Want = '*(mergeCall) must be one of: not-decided, coordinator-routine, azure-functions, owner-command, merge-workflow.*' }
        @{ What = 'a merge call no design names';    FieldPath = 'mergeCall';                        Value = 'model';    Want = '*(mergeCall) must be one of: not-decided, coordinator-routine, azure-functions, owner-command, merge-workflow.*' }
        @{ What = 'null for a required field';       FieldPath = 'ciRunners';                        Value = $null;      Want = '*gives no value for the CI runners (ciRunners).*' }
        @{ What = 'null for a field with a default'; FieldPath = 'laterVersionBuilderShare';         Value = $null;      Want = '*gives no value for*(laterVersionBuilderShare).*' }
        @{ What = 'a list for an object';            FieldPath = 'spendLimits';                      Value = @(1);       Want = '*the spend limits (spendLimits) must be an object.*' }
        @{ What = 'an object for a list of objects'; FieldPath = 'paidTests';                        Value = @{ name = 'x'; what = 'y' }; Want = '*the paid tests (paidTests) must be a list of objects.*' }
        @{ What = 'a text inside a list of objects'; FieldPath = 'paidTests';                        Value = @('x');     Want = '*(paidTests`[0`]) must be an object.*' }
        @{ What = 'a step workflow that is a number'; FieldPath = 'release.laterSteps[0].workflow';  Value = 7;          Want = '*(release.laterSteps`[0`].workflow) must be a text.*' }
    ) {
        $doc = Set-SfField -Doc (Get-SfSample) -FieldPath $FieldPath -Value $Value
        $json = ConvertTo-SfJsonText $doc
        { Read-SfTargetSettings -Json $json } | Should -Throw -ExpectedMessage $Want
        Test-SfSchemaAccepts $json | Should -BeFalse -Because 'the schema refuses what the reader refuses'
    }

    It 'accepts null where the schema allows it: a later step with no workflow, no public repository' {
        $doc = Get-SfSample
        $doc['release']['laterSteps'] = @(@{ what = 'The owner checks the release notes.'; workflow = $null; repository = 'target'; startedBy = 'owner' })
        $doc['release']['publicRepository'] = $null
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        $s.release.publicRepository | Should -BeNullOrEmpty
        $s.release.laterSteps[0].workflow | Should -BeNullOrEmpty
    }

    It 'accepts null for the control issue and the version in work: none is named yet, and no version is in work' {
        $s = Read-SfTargetSettings -Json $script:minimalText
        $s.PSObject.Properties.Name | Should -Contain 'controlIssue'
        $s.PSObject.Properties.Name | Should -Contain 'versionInWork'
        $s.controlIssue | Should -BeNullOrEmpty
        $s.versionInWork | Should -BeNullOrEmpty
        @($s.owners) | Should -Be @('contoso-owner')
        Test-SfSchemaAccepts $script:minimalText | Should -BeTrue
    }

    It 'refuses a <What> that ends in a line break, which a .NET $ lets through' -ForEach @(
        @{ What = 'version in work'; FieldPath = 'versionInWork'; Value = "1.2.0`n"; Want = '*the version in work (versionInWork) must be a text of the form x.y.z*' }
        @{ What = 'owner';           FieldPath = 'owners';        Value = @("contoso-owner`n"); Want = '*the owners (owners`[0`]) must be a text of the form <login>*' }
    ) {
        # Test-Json lets these through as well (measured here), so this case
        # is the reader's alone.
        $doc = Set-SfField -Doc (Get-SfSample) -FieldPath $FieldPath -Value $Value
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage $Want
    }

    It 'reads two owners in their order, with their case' {
        $doc = Set-SfField -Doc (Get-SfSample) -FieldPath 'owners' -Value @('contoso-owner', 'Contoso-Deputy')
        @((Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)).owners) | Should -BeExactly @('contoso-owner', 'Contoso-Deputy')
    }

    It 'accepts 1.0 as the whole number 1, as the schema does' {
        $doc = Set-SfField -Doc (Get-SfSample) -FieldPath 'coordinator.lockIssue' -Value 1.0
        (Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)).coordinator.lockIssue | Should -Be 1
    }

    It 'names every problem of one file, not only the first' {
        $doc = Get-SfSample
        $doc.Remove('ciRunners'); $doc.Remove('release'); $doc['laterVersionBuilderShare'] = -1
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeLike '*(ciRunners).*'
        $err | Should -BeLike '*(release).*'
        $err | Should -BeLike '*(laterVersionBuilderShare)*'
    }

    It 'does not list the fields inside a required object that is missing' {
        # One sentence for the object: its fields are not there to be named.
        $doc = Remove-SfField -Doc (Get-SfSample) -FieldPath 'spendLimits'
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        $err | Should -BeLike '*does not give the spend limits (spendLimits).*'
        $err | Should -Not -BeLike '*spendLimits.*'
    }
}

Describe 'target settings: the rules across fields' {

    It 'gives no Azure region when the file gives none: no guess' {
        (Read-SfTargetSettings -Json $script:minimalText).coordinator.azureRegion | Should -BeNullOrEmpty
    }

    It 'refuses a later release step in the public repository when the file names no public repository (<Case>)' -ForEach @(
        @{ Case = 'left out'; Remove = $true }
        @{ Case = 'null';     Remove = $false }
    ) {
        $doc = Get-SfSample
        if ($Remove) { $doc['release'].Remove('publicRepository') } else { $doc['release']['publicRepository'] = $null }
        $json = ConvertTo-SfJsonText $doc
        { Read-SfTargetSettings -Json $json } | Should -Throw -ExpectedMessage '*A later release step is in the public repository. The settings file does not give the public repository (release.publicRepository).*'
        Test-SfSchemaAccepts $json | Should -BeFalse
    }

    It 'reads later release steps in the target alone with no public repository' {
        $doc = Get-SfSample
        $doc['release'].Remove('publicRepository')
        $doc['release']['laterSteps'] = @(@{ what = 'A workflow publishes the release notes.'; workflow = 'notes.yml'; repository = 'target'; startedBy = 'factory' })
        (Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)).release.laterSteps[0].workflow | Should -Be 'notes.yml'
    }

    It 'refuses two paid tests with one name' {
        $doc = Get-SfSample
        $doc['paidTests'] = @(@{ name = 'smoke'; what = 'One.' }, @{ name = 'smoke'; what = 'Two.' })
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage "*Two paid tests have the name 'smoke' (paidTests). Each paid test needs its own name.*"
    }

    It 'refuses two paid tests whose names differ only in case' {
        # A person reads Smoke and smoke as one paid test (SF-SETTINGS-1
        # review: this rule survived a mutation to a case-sensitive compare).
        $doc = Get-SfSample
        $doc['paidTests'] = @(@{ name = 'Smoke'; what = 'One.' }, @{ name = 'smoke'; what = 'Two.' })
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage '*Two paid tests have the name*(paidTests). Each paid test needs its own name.*'
    }

}

Describe 'target settings: the coordinator settings for the registry''s choice' {

    BeforeAll {
        function Read-SfSettingsWithCoordinator {
            param($Coordinator, [string]$MergeCall)
            $doc = Get-SfSample
            if ($null -eq $Coordinator) { $doc.Remove('coordinator') } else { $doc['coordinator'] = $Coordinator }
            if ($MergeCall) { $doc['mergeCall'] = $MergeCall }
            $json = ConvertTo-SfJsonText $doc
            Test-SfSchemaAccepts $json | Should -BeTrue -Because 'the schema cannot know the coordinator: the registry chooses it'
            Read-SfTargetSettings -Json $json
        }
    }

    It 'a routine coordinator needs the lock issue (<Case>)' -ForEach @(
        @{ Case = 'no coordinator object'; Coordinator = $null }
        @{ Case = 'a region only';         Coordinator = @{ azureRegion = 'eastus2' } }
    ) {
        # Design section 5: the lock of the coordinator routine is on one lock
        # issue for each target.
        $s = Read-SfSettingsWithCoordinator -Coordinator $Coordinator
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator routines-coordinator) |
            Should -Be @('The coordinator is a Claude Code routine. The settings file does not give its lock issue (coordinator.lockIssue).')
    }

    It 'a routine coordinator with its lock issue has no problem' {
        $s = Read-SfSettingsWithCoordinator -Coordinator @{ lockIssue = 3 }
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator routines-coordinator).Count | Should -Be 0
    }

    It 'the Azure Functions coordinator needs its Azure region, and not the lock issue' {
        $s = Read-SfSettingsWithCoordinator -Coordinator @{ lockIssue = 3 }
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator azure-functions-coordinator) |
            Should -Be @('The coordinator is the Azure Functions app. The settings file does not give its Azure region (coordinator.azureRegion).')
        $s = Read-SfSettingsWithCoordinator -Coordinator @{ azureRegion = 'northeurope' }
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator azure-functions-coordinator).Count | Should -Be 0
        $s.coordinator.azureRegion | Should -Be 'northeurope'
    }

    It 'a merge call made by the Azure Functions app needs the Azure region, whatever the coordinator' {
        $s = Read-SfSettingsWithCoordinator -Coordinator @{ lockIssue = 3 } -MergeCall 'azure-functions'
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator routines-coordinator) |
            Should -Be @('The Azure Functions app makes the merge call. The settings file does not give its Azure region (coordinator.azureRegion).')
        $s = Read-SfSettingsWithCoordinator -Coordinator @{ lockIssue = 3; azureRegion = 'eastus2' } -MergeCall 'azure-functions'
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator routines-coordinator).Count | Should -Be 0
    }

    It 'the GitHub Actions coordinator needs no lock issue and no region (SF-ACTIONS-HOST-1)' {
        # Design section 14.5: its concurrency group is the lock.
        $s = Read-SfSettingsWithCoordinator -Coordinator $null
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator github-actions-coordinator).Count | Should -Be 0
        $s = Read-SfSettingsWithCoordinator -Coordinator $null -MergeCall 'azure-functions'
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator github-actions-coordinator) |
            Should -Be @('The Azure Functions app makes the merge call. The settings file does not give its Azure region (coordinator.azureRegion).')
    }

    It 'names both problems when both are missing' {
        $s = Read-SfSettingsWithCoordinator -Coordinator $null -MergeCall 'azure-functions'
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator routines-coordinator).Count | Should -Be 2
    }

    It 'refuses a coordinator the registry does not name, and settings that did not come from the reader' {
        $s = Read-SfTargetSettings -Json $script:sampleText
        { Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator 'cron' } | Should -Throw
        # Only the registry's own names: one vocabulary for the coordinator.
        { Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator 'claude-routines' } | Should -Throw
        { Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator 'Routines-Coordinator' } | Should -Throw
        { Get-SfCoordinatorSettingsProblem -Settings ([pscustomobject]@{ coordinator = @{} }) -Coordinator routines-coordinator } | Should -Throw
    }

    It 'the Azure Functions sample has what its coordinator needs' {
        $s = Read-SfTargetSettings -Json ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.azure-functions.json')))
        @(Get-SfCoordinatorSettingsProblem -Settings $s -Coordinator azure-functions-coordinator).Count | Should -Be 0
    }
}

Describe 'target settings: the GitHub Actions coordinator as a trusted source (SF-ACTIONS-HOST-1)' {
    # Design section 14.5: a workflow writes with GITHUB_TOKEN as
    # github-actions[bot]. Probe 3 measured the GitHub App on its comments;
    # both shapes (with that App, and with none) must read, and the comment
    # must match the source exactly.

    It 'the schema and the reader take github-actions[bot] as a coordinator source, with the GitHub App <App>' -ForEach @(
        @{ App = 'github-actions' }
        @{ App = $null }
    ) {
        $doc = Get-SfSample
        $doc.trustedSources = @([ordered]@{ kind = 'coordinator'; login = 'github-actions[bot]'; performedViaGitHubApp = $App })
        $json = ConvertTo-SfJsonText $doc
        Test-SfSchemaAccepts $json | Should -BeTrue
        $s = Read-SfTargetSettings -Json $json
        @($s.trustedSources).Count | Should -Be 1
        $s.trustedSources[0]['login'] | Should -BeExactly 'github-actions[bot]'
    }

    It 'a comment counts as the coordinator''s only with the exact login and GitHub App: <What>' -ForEach @(
        @{ What = 'the bot with its App';                Login = 'github-actions[bot]'; App = 'github-actions'; SourceApp = 'github-actions'; Want = $true }
        @{ What = 'the bot with no App, source no App';  Login = 'github-actions[bot]'; App = $null;            SourceApp = $null;            Want = $true }
        @{ What = 'the bot with its App, source no App'; Login = 'github-actions[bot]'; App = 'github-actions'; SourceApp = $null;            Want = $false }
        @{ What = 'the bot with no App, source its App'; Login = 'github-actions[bot]'; App = $null;            SourceApp = 'github-actions'; Want = $false }
        @{ What = 'a login with no [bot]';               Login = 'github-actions';      App = 'github-actions'; SourceApp = 'github-actions'; Want = $false }
        @{ What = 'another bot with the same App';       Login = 'contoso-app[bot]';    App = 'github-actions'; SourceApp = 'github-actions'; Want = $false }
        @{ What = 'the login in other case';             Login = 'GitHub-Actions[bot]'; App = 'github-actions'; SourceApp = 'github-actions'; Want = $false }
    ) {
        $sources = @(@{ kind = 'coordinator'; login = 'github-actions[bot]'; performedViaGitHubApp = $SourceApp })
        $comment = @{ id = 1; body = 'x'; user = @{ login = $Login }; performed_via_github_app = $(if ($null -eq $App) { $null } else { @{ slug = $App } }) }
        InModuleScope SoftwareFactory -Parameters @{ c = $comment; s = $sources } { param($c, $s) Test-SfTrustedCommentAuthor -Comment $c -Sources $s -Kind coordinator } |
            Should -Be $Want
    }
}

Describe 'target settings: a path pattern that can never match is refused' {

    It 'refuses the pattern <Pattern>, names it, and says how to write it' -ForEach @(
        @{ Pattern = './infra/**' }
        @{ Pattern = '/infra/**' }
        @{ Pattern = 'infra/' }
        @{ Pattern = 'infra/** ' }
        @{ Pattern = ' infra/**' }
        @{ Pattern = 'infra//main.bicep' }
        @{ Pattern = 'infra/./main.bicep' }
        @{ Pattern = 'infra/../main.bicep' }
        @{ Pattern = 'src\guard\**' }
        # These two break one rule only (the trailing space, the backslash):
        # the two above also hold a ** inside a name, so they could not show
        # the rule alone (two mutation survivors in the fix round).
        @{ Pattern = 'infra/main.bicep ' }
        # A control character inside a name (built here, so this file holds none).
        @{ Pattern = "infra$([char]9)x/**" }
        @{ Pattern = "infra/a$([char]10)b" }
        @{ Pattern = 'src\guard\main.ps1' }
        @{ Pattern = 'a**/b' }
        @{ Pattern = 'src/**b' }
        @{ Pattern = 'src/***' }
        @{ Pattern = '' }
        @{ Pattern = '.' }
    ) {
        # Each of these was read before and matched no path (SF-SETTINGS-1
        # review): a risky folder written this way was never risky.
        $doc = Get-SfSample
        $doc['risk']['securityPassPaths'] = @('.github/**', $Pattern)
        $json = ConvertTo-SfJsonText $doc
        $err = $null
        try { Read-SfTargetSettings -Json $json | Out-Null } catch { $err = $_.Exception.Message }
        $shown = [WildcardPattern]::Escape((ConvertTo-Json -InputObject $Pattern -Compress))
        $err | Should -BeLike "*The path pattern $shown in the paths that need the security pass (risk.securityPassPaths``[1``]) cannot match a path.*"
        $err | Should -BeLike '*For a folder, write infra/`*`*.*'
        Test-SfSchemaAccepts $json | Should -BeFalse -Because 'the schema refuses what the reader refuses'
    }

    It 'says how to write a pattern once for each list, not once for each pattern' {
        $doc = Get-SfSample
        $doc['risk']['securityPassPaths'] = @('infra/', './src/**')
        $err = $null
        try { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) | Out-Null } catch { $err = $_.Exception.Message }
        ([regex]::Matches($err, 'For a folder, write')).Count | Should -Be 1
        ([regex]::Matches($err, 'cannot match a path')).Count | Should -Be 2
    }

    It 'reads the pattern <Pattern>' -ForEach @(
        @{ Pattern = '**' }
        @{ Pattern = '**/x.ps1' }
        @{ Pattern = 'src/**/x.ps1' }
        @{ Pattern = '*.ps1' }
        @{ Pattern = 'docs/my file.md' }
        @{ Pattern = '..config/a' }
        @{ Pattern = '.github/workflows/release*.yml' }
        @{ Pattern = 'src/?.ps1' }
    ) {
        $doc = Get-SfSample
        $doc['risk']['securityPassPaths'] = @($Pattern)
        $json = ConvertTo-SfJsonText $doc
        @((Read-SfTargetSettings -Json $json).risk.securityPassPaths) | Should -Be @($Pattern)
        Test-SfSchemaAccepts $json | Should -BeTrue
    }
}

Describe 'target settings: defaults only where the design names one' {

    BeforeAll {
        function Get-SfSchemaDefaultPath {
            param($Node, [string]$Prefix)
            if ($Node.ContainsKey('$ref')) { $Node = $script:schema['$defs'][($Node['$ref'] -replace '^#/\$defs/', '')] }
            if ($Node.ContainsKey('default') -and $Prefix) { $Prefix }
            if ($Node['properties']) {
                foreach ($name in $Node['properties'].Keys) { Get-SfSchemaDefaultPath -Node $Node['properties'][$name] -Prefix ($Prefix ? "$Prefix.$name" : $name) }
            }
        }
    }

    It 'the table of changes covers every default of the schema, and nothing else' -ForEach @(@{ Changes = $script:defaultCases }) {
        $schemaPaths = @(Get-SfSchemaDefaultPath -Node $script:schema -Prefix '' | Sort-Object)
        $schemaPaths.Count | Should -Be 17
        (@($Changes | ForEach-Object { $_.FieldPath } | Sort-Object) -join ',') | Should -Be ($schemaPaths -join ',')
    }

    It 'fills each default of the design into a file that leaves it out' {
        $s = Read-SfTargetSettings -Json $script:minimalText
        # Design section 8: patch 15 Must, minor 30; 1 paid test; 4 security
        # pass; 3 Must items in one area.
        $s.versionLimits.patch.mustItems | Should -Be 15
        $s.versionLimits.minor.mustItems | Should -Be 30
        foreach ($kind in 'patch', 'minor') {
            $s.versionLimits.$kind.paidTestItems | Should -Be 1
            $s.versionLimits.$kind.securityPassItems | Should -Be 4
            $s.versionLimits.$kind.mustItemsInOneArea | Should -Be 3
        }
        # Design section 4b: one builder slot kept for later versions.
        $s.laterVersionBuilderShare | Should -Be 1
        # Design section 9: a target with one repository names no later steps.
        $s.release.publicRepository | Should -BeNullOrEmpty
        $s.release.Contains('publicRepository') | Should -BeTrue
        @($s.release.laterSteps).Count | Should -Be 0
        # Design section 3a: the choice version 1 proves first, for each role.
        # Design section 5, "Who makes the merge call": not decided yet.
        $s.mergeCall | Should -Be 'not-decided'
        # Design section 5, The gaming answer, The switch: off when the file
        # gives no gamingCheck (SF-GAMING-REVIEW-1).
        $s.gamingCheck | Should -BeFalse
        Get-SfGamingSwitch -Settings $s | Should -BeFalse
        # A settings object with no gamingCheck property at all (a writer that
        # is not the reader): the switch is off, never on.
        $s.PSObject.Properties.Remove('gamingCheck')
        $null -eq $s.PSObject.Properties['gamingCheck'] | Should -BeTrue
        Get-SfGamingSwitch -Settings $s | Should -BeFalse
    }

    It 'fills the definitions and the places of each complexity into a file that leaves them out (SF-JOB-FACTS-1)' {
        # Design section 9: a simple job may go to the PC, a GitHub-hosted
        # runner or Anthropic's cloud; a complex job may go to the PC or
        # Anthropic's cloud (SF-ROUTE-BUILDER-HOST-1, decided 2026-12-15).
        # The definitions are the text of the schema's defaults.
        $s = Read-SfTargetSettings -Json $script:minimalText
        @($s.complexity.simple.runsOn) | Should -Be @('pc', 'github-hosted-runner', 'anthropic-cloud')
        @($s.complexity.complex.runsOn) | Should -Be @('pc', 'anthropic-cloud')
        $s.complexity.simple.definition | Should -BeExactly $script:schema['properties']['complexity']['properties']['simple']['properties']['definition']['default']
        $s.complexity.complex.definition | Should -BeExactly $script:schema['properties']['complexity']['properties']['complex']['properties']['definition']['default']
        $s.complexity.simple.definition | Should -Not -Be $s.complexity.complex.definition
    }

    It 'fills the other values of complexity when the file gives only one' {
        $doc = Get-SfSample -Text $script:minimalText
        # SF-ROUTE-BUILDER-HOST-1: the value disagrees with the default of a
        # complex job (the PC and Anthropic's cloud), so the test shows the read.
        $doc['complexity'] = @{ complex = @{ runsOn = @('pc') } }
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        @($s.complexity.complex.runsOn) | Should -Be @('pc')
        $s.complexity.complex.definition | Should -BeLike 'The change needs a design choice*'
        @($s.complexity.simple.runsOn) | Should -Be @('pc', 'github-hosted-runner', 'anthropic-cloud')
    }

    It 'fills the other limits of a version when the file gives only one' {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['versionLimits'] = @{ minor = @{ mustItems = 20 } }
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        $s.versionLimits.minor.mustItems | Should -Be 20
        $s.versionLimits.minor.securityPassItems | Should -Be 4
        $s.versionLimits.patch.mustItems | Should -Be 15
    }

    It 'reads <FieldPath> changed from its default' -ForEach $script:defaultCases {
        # Each case starts from the minimal sample, where the field is left
        # out, and sets only this field (and what it needs).
        $doc = Get-SfSample -Text $script:minimalText
        foreach ($objectPath in 'versionLimits', 'versionLimits.patch', 'versionLimits.minor', 'complexity', 'complexity.simple', 'complexity.complex') {
            if ($FieldPath -like "$objectPath.*" -and $null -eq (Get-SfSettingValue -Settings $doc -FieldPath $objectPath)) { Set-SfField -Doc $doc -FieldPath $objectPath -Value @{} | Out-Null }
        }
        Set-SfField -Doc $doc -FieldPath $FieldPath -Value $Value | Out-Null
        if ($Also) { foreach ($k in $Also.Keys) { Set-SfField -Doc $doc -FieldPath $k -Value $Also[$k] | Out-Null } }
        $before = Get-SfSettingValue -Settings (Read-SfTargetSettings -Json $script:minimalText) -FieldPath $FieldPath
        $after = Get-SfSettingValue -Settings (Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)) -FieldPath $FieldPath
        (ConvertTo-Json -InputObject $after -Compress -Depth 5) | Should -Be (ConvertTo-Json -InputObject $Value -Compress -Depth 5)
        (ConvertTo-Json -InputObject $after -Compress -Depth 5) | Should -Not -Be (ConvertTo-Json -InputObject $before -Compress -Depth 5)
    }

    It 'has no default for a field the design names none for: the minimal sample holds every required field' {
        # The minimal sample holds the required fields only. Each one left out
        # is refused (the cases above), so none of them has a default.
        $doc = Get-SfSample -Text $script:minimalText
        (@($doc.Keys | Sort-Object) -join ',') | Should -Be ((@($script:schema['required']) | Sort-Object) -join ',')
    }
}

Describe 'target settings: is this path risky' {

    BeforeAll {
        function Read-SfSettingsWithRisk {
            param([string[]]$SecurityPass = @(), [string[]]$Layer2 = @())
            $doc = Get-SfSample -Text $script:minimalText
            $doc['risk'] = @{ securityPassPaths = @($SecurityPass); layer2ScanPaths = @($Layer2) }
            Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        }
    }

    It 'answers from the sample' {
        $s = Read-SfTargetSettings -Json $script:sampleText
        Test-SfRiskyPath -Settings $s -Path '.github/workflows/ci.yml' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'src/Get-Thing.ps1' | Should -BeFalse
    }

    It 'changes its answer when the file changes' {
        $s = Read-SfSettingsWithRisk -SecurityPass @('docs/**')
        Test-SfRiskyPath -Settings $s -Path 'src/Get-Thing.ps1' | Should -BeFalse
        $s = Read-SfSettingsWithRisk -SecurityPass @('src/**')
        Test-SfRiskyPath -Settings $s -Path 'src/Get-Thing.ps1' | Should -BeTrue
    }

    It 'a path that needs the layer-2 scan needs the security pass too' {
        $s = Read-SfSettingsWithRisk -SecurityPass @('src/**') -Layer2 @('infra/**')
        Test-SfRiskyPath -Settings $s -Path 'infra/main.bicep' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'infra/main.bicep' -Layer2Scan | Should -BeTrue
    }

    It 'a path that needs only the security pass does not need the layer-2 scan' {
        $s = Read-SfSettingsWithRisk -SecurityPass @('src/**') -Layer2 @('infra/**')
        Test-SfRiskyPath -Settings $s -Path 'src/a.ps1' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'src/a.ps1' -Layer2Scan | Should -BeFalse
    }

    It 'no risky path in the file: only the floor of risky paths is risky' {
        # SF-RISKY-FLOOR-1 changed this rule on purpose: before, a file with
        # both lists empty made nothing risky, .github included (review
        # finding SR-03). Now the floor stays, and a path off the floor is
        # still not risky.
        $s = Read-SfSettingsWithRisk
        Test-SfRiskyPath -Settings $s -Path '.github/workflows/ci.yml' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'src/Get-Thing.ps1' | Should -BeFalse
    }

    It 'any one risky path in a list makes the change risky' {
        $s = Read-SfSettingsWithRisk -SecurityPass @('infra/**')
        Test-SfRiskyPath -Settings $s -Path @('docs/a.md', 'infra/b.bicep', 'src/c.ps1') | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path @('docs/a.md', 'src/c.ps1') | Should -BeFalse
    }

    It 'pattern <Pattern> and path <Path>: <Want>' -ForEach @(
        @{ Pattern = 'infra/**';            Path = 'infra/main.bicep';           Want = $true }
        @{ Pattern = 'infra/**';            Path = 'infra/a/b/c.json';           Want = $true }
        @{ Pattern = 'infra/**';            Path = 'infrastructure/a.json';      Want = $false }
        @{ Pattern = 'infra/**';            Path = 'src/infra/a.json';           Want = $false }
        @{ Pattern = '**/external/**';      Path = 'external/a.ps1';             Want = $true }
        @{ Pattern = '**/external/**';      Path = 'src/Private/external/a.ps1'; Want = $true }
        @{ Pattern = '**/external/**';      Path = 'src/externals/a.ps1';        Want = $false }
        @{ Pattern = 'src/**/guard.ps1';    Path = 'src/guard.ps1';              Want = $true }
        @{ Pattern = 'src/**/guard.ps1';    Path = 'src/a/b/guard.ps1';          Want = $true }
        @{ Pattern = 'src/*.ps1';           Path = 'src/a.ps1';                  Want = $true }
        @{ Pattern = 'src/*.ps1';           Path = 'src/a/b.ps1';                Want = $false }
        @{ Pattern = 'src/?.ps1';           Path = 'src/a.ps1';                  Want = $true }
        @{ Pattern = 'src/?.ps1';           Path = 'src/ab.ps1';                 Want = $false }
        @{ Pattern = 'src/?.ps1';           Path = 'src//.ps1';                  Want = $false }
        @{ Pattern = 'release.yml';         Path = 'releaseXyml';                Want = $false }
        @{ Pattern = 'release.yml';         Path = 'release.yml';                Want = $true }
        @{ Pattern = 'release.yml';         Path = 'a/release.yml';              Want = $false }
        @{ Pattern = 'release.yml';         Path = 'release.yml.bak';            Want = $false }
        @{ Pattern = 'src/*.ps1';           Path = 'src/a.ps1x';                 Want = $false }
        @{ Pattern = 'Infra/**';            Path = 'infra/a.json';               Want = $true }
        @{ Pattern = 'infra/**';            Path = 'INFRA/a.json';               Want = $true }
        @{ Pattern = 'infra/**';            Path = 'infra\a.json';               Want = $true }
        @{ Pattern = 'infra/**';            Path = './infra/a.json';             Want = $true }
        @{ Pattern = 'infra/**';            Path = '/infra/a.json';              Want = $true }
        @{ Pattern = 'a+b/(x)/**';          Path = 'a+b/(x)/c';                  Want = $true }
        # A pattern with no * and no ? names a file or a folder: it matches the
        # path and everything under it (design section 9; SF-SETTINGS-1
        # re-review: .github matched nothing under .github).
        @{ Pattern = '.github';             Path = '.github/workflows/ci.yml';   Want = $true }
        @{ Pattern = 'infra';               Path = 'infra';                      Want = $true }
        @{ Pattern = 'infra';               Path = 'infra/main.bicep';           Want = $true }
        @{ Pattern = 'infra';               Path = 'infrastructure/a.json';      Want = $false }
        @{ Pattern = 'src/guard';           Path = 'src/guard/a/b.ps1';          Want = $true }
        @{ Pattern = 'docs/*.md';           Path = 'docs/a.md/b';                Want = $false }
        @{ Pattern = 'a+b/(x)/**';          Path = 'aab/x/c';                    Want = $false }
    ) {
        # Patterns are whole paths from the root of the repository. Case is
        # ignored: a path in another case is still the same folder on a
        # Windows checkout, and a false "risky" costs one more review, while a
        # false "not risky" skips the security pass.
        $s = Read-SfSettingsWithRisk -SecurityPass @($Pattern)
        Test-SfRiskyPath -Settings $s -Path $Path | Should -Be $Want
    }

    It 'refuses settings that did not come from the reader' {
        $plain = [pscustomobject]@{ risk = @{ securityPassPaths = @('**'); layer2ScanPaths = @() } }
        { Test-SfRiskyPath -Settings $plain -Path 'a.ps1' } | Should -Throw
    }

    It 'refuses <Case>' -ForEach @(
        @{ Case = 'no path';      Value = @() }
        @{ Case = 'an empty path'; Value = @('') }
        @{ Case = 'a null path';  Value = $null }
    ) {
        # No path is not "not risky": the question has no answer.
        $s = Read-SfTargetSettings -Json $script:sampleText
        { Test-SfRiskyPath -Settings $s -Path $Value } | Should -Throw
    }
}

Describe 'target settings: the floor of risky paths (SF-RISKY-FLOOR-1)' {
    # Design section 5, Merging: the classifier holds a built-in floor of
    # risky paths. The settings file can add to it and never remove from it.
    # The floor is for the security pass only, not for the layer-2 scan.
    # Review finding SR-03: a builder's branch could change the files that
    # its reviewer obeys, and with both lists empty nothing was risky.

    BeforeAll {
        function Read-SfSettingsWithRisk {
            param([string[]]$SecurityPass = @(), [string[]]$Layer2 = @())
            $doc = Get-SfSample -Text $script:minimalText
            $doc['risk'] = @{ securityPassPaths = @($SecurityPass); layer2ScanPaths = @($Layer2) }
            Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        }
        $script:floorCases = @(
            # Each floor entry has one path here that only it matches, so a
            # floor with one entry less fails one case.
            @{ Path = '.github/workflows/ci.yml' }
            @{ Path = '.github/copilot-instructions.md' }
            @{ Path = '.factory/settings.json' }
            @{ Path = '.claude/agents/reviewer.md' }
            @{ Path = '.claude/skills/review-rules/SKILL.md' }
            @{ Path = 'CLAUDE.md' }
            @{ Path = 'CLAUDE.md/x' }
            @{ Path = 'src/CLAUDE.md' }
            @{ Path = 'src/a/b/CLAUDE.md' }
            @{ Path = 'AGENTS.md' }
            @{ Path = 'AGENTS.md/x' }
            @{ Path = 'src/AGENTS.md' }
            @{ Path = 'CONTRIBUTING.md' }
            @{ Path = 'claude.md' }
            # SF-RISKY-FLOOR-2: the rule and settings files of other agent
            # tools. A root entry (GEMINI.md) has its own case under it
            # (GEMINI.md/x), because **/GEMINI.md matches the root file too.
            @{ Path = 'src/.claude/rules/x.md' }
            @{ Path = 'CLAUDE.local.md/x' }
            @{ Path = 'src/CLAUDE.local.md' }
            @{ Path = 'GEMINI.md/x' }
            @{ Path = 'src/a/GEMINI.md' }
            @{ Path = 'AGENTS.override.md/x' }
            @{ Path = 'src/AGENTS.override.md' }
            @{ Path = 'AGENTS.local.md/x' }
            @{ Path = 'src/AGENTS.local.md' }
            @{ Path = 'AGENT.md/x' }
            @{ Path = 'src/AGENT.md' }
            @{ Path = 'REVIEW.md/x' }
            @{ Path = 'src/REVIEW.md' }
            @{ Path = '.mcp.json' }
            @{ Path = '.cursor/rules/review.mdc' }
            @{ Path = '.agents/skills/review/SKILL.md' }
            @{ Path = '.codex/config.toml' }
            @{ Path = '.windsurfrules' }
            @{ Path = '.windsurf/rules/style.md' }
            @{ Path = '.devin/rules/style.md' }
        )
    }

    It 'the floor is exactly the list of the fixture, which the app is held to too (SF-APP-RISKY-FLOOR-1)' {
        # The list was written here before. The fixture holds it now, and
        # tests/js/app-risky-floor.test.js holds the app to the same file.
        $fixture = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '..' 'fixtures' 'risky-path-floor.json')) | ConvertFrom-Json -AsHashtable
        @($fixture['paths']).Count | Should -BeGreaterThan 0
        $floor = InModuleScope SoftwareFactory { Get-SfRiskyPathFloor }
        @($floor) | Should -BeExactly @($fixture['paths']) -Because 'a change of Get-SfRiskyPathFloor needs the same list, in the same order, as "paths" in tests/fixtures/risky-path-floor.json and as RISKY_PATH_FLOOR in src/app/index.html'
    }

    It 'the floor is exactly the list in docs/design.md, section 5, Merging (SF-RISKY-FLOOR-2)' {
        # The design list and the code list are one list: read the design's
        # bullets, not a copy of them. Text in brackets explains a bullet; the
        # patterns are the code spans outside the brackets.
        $design = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..' '..' 'docs' 'design.md')
        $start = $design.IndexOf('- **The floor of risky paths**')
        $start | Should -BeGreaterThan 0
        $end = $design.IndexOf("A builder's branch can change the rules", $start)
        $end | Should -BeGreaterThan $start
        # One bullet can go on over more lines: join each bullet first.
        $bullets = [System.Collections.Generic.List[string]]::new()
        foreach ($line in ($design.Substring($start, $end - $start) -split '\r?\n')) {
            if ($line -match '^  - ') { $bullets.Add($line) }
            elseif ($line -match '^    \S' -and $bullets.Count -gt 0) { $bullets[$bullets.Count - 1] += ' ' + $line.Trim() }
        }
        $named = [System.Collections.Generic.List[string]]::new()
        foreach ($bullet in $bullets) {
            $plain = [regex]::Replace($bullet, '\([^)]*\)', '')
            foreach ($m in [regex]::Matches($plain, '`([^`]+)`')) { $named.Add($m.Groups[1].Value) }
        }
        # The design has 17 bullets in the list: the count proves the reader
        # found them all.
        $bullets.Count | Should -Be 17
        $named.Count | Should -BeGreaterThan 0
        $floor = InModuleScope SoftwareFactory { Get-SfRiskyPathFloor }
        @($named | Sort-Object) | Should -BeExactly @($floor | Sort-Object)
    }

    It 'with both lists of the settings empty, <Path> is risky' -ForEach @(
        @{ Path = '.github/workflows/ci.yml' }, @{ Path = '.github/copilot-instructions.md' }, @{ Path = '.factory/settings.json' }
        @{ Path = '.claude/agents/reviewer.md' }, @{ Path = '.claude/skills/review-rules/SKILL.md' }, @{ Path = 'CLAUDE.md' }, @{ Path = 'CLAUDE.md/x' }
        @{ Path = 'src/CLAUDE.md' }, @{ Path = 'src/a/b/CLAUDE.md' }, @{ Path = 'AGENTS.md' }, @{ Path = 'AGENTS.md/x' }, @{ Path = 'src/AGENTS.md' }
        @{ Path = 'CONTRIBUTING.md' }, @{ Path = 'claude.md' }, @{ Path = './CLAUDE.md' }, @{ Path = 'src\CLAUDE.md' }
        @{ Path = 'CLAUDE.local.md' }, @{ Path = 'src/CLAUDE.local.md' }, @{ Path = 'GEMINI.md' }, @{ Path = 'src/a/GEMINI.md' }, @{ Path = 'gemini.md' }
        @{ Path = 'AGENTS.override.md' }, @{ Path = 'src/AGENTS.override.md' }, @{ Path = 'AGENTS.local.md' }, @{ Path = 'AGENT.md' }, @{ Path = 'REVIEW.md' }
        @{ Path = '.mcp.json' }, @{ Path = '.cursor/mcp.json' }, @{ Path = '.cursor/rules/review.mdc' }, @{ Path = '.agents/skills/review/SKILL.md' }
        @{ Path = '.codex/config.toml' }, @{ Path = '.windsurfrules' }, @{ Path = '.windsurf/rules/style.md' }, @{ Path = '.devin/mcp_config.json' }, @{ Path = 'src/.claude/rules/x.md' }, @{ Path = 'pkg/a/.claude/skills/r/SKILL.md' }
    ) {
        $s = Read-SfSettingsWithRisk
        Test-SfRiskyPath -Settings $s -Path $Path | Should -BeTrue
    }

    It 'with other paths in the settings, every floor path is still risky: the settings add, never replace' {
        $s = Read-SfSettingsWithRisk -SecurityPass @('infra/**') -Layer2 @('deploy/**')
        $answers = @($script:floorCases | ForEach-Object { Test-SfRiskyPath -Settings $s -Path $_.Path })
        $answers.Count | Should -Be $script:floorCases.Count
        @($answers | Where-Object { $_ -ne $true }).Count | Should -Be 0
        # And the settings' own paths still count.
        Test-SfRiskyPath -Settings $s -Path 'infra/main.bicep' | Should -BeTrue
    }

    It 'a pattern in the settings that looks like a removal is refused, and would not remove a floor path' {
        # Changed on purpose by SF-RISKY-GLOB-1: the reader took "!CLAUDE.md"
        # as a plain pattern before, and refuses it now. The classifier still
        # takes no path off the floor when settings hold one (put in after
        # the read here).
        { Read-SfSettingsWithRisk -SecurityPass @('!CLAUDE.md') } | Should -Throw -ExpectedMessage '*The path pattern "!CLAUDE.md"*'
        $s = Read-SfSettingsWithRisk -SecurityPass @('infra/**')
        $s.risk.securityPassPaths = @('!CLAUDE.md', '!.claude/**')
        Test-SfRiskyPath -Settings $s -Path 'CLAUDE.md' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path '.claude/agents/reviewer.md' | Should -BeTrue
    }

    It 'the settings file has no field that changes the floor: the reader refuses one' {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['risk'] = @{ securityPassPaths = @(); layer2ScanPaths = @(); floor = @() }
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage 'The factory refuses the settings file*'
    }

    It 'a path off the floor, <Path>, is not risky when the settings list no path' -ForEach @(
        @{ Path = 'src/app/index.html' }, @{ Path = 'docs/CLAUDE.md.bak' }, @{ Path = 'src/MYCLAUDE.md' }, @{ Path = 'tests/AGENTS.md.txt' }
        @{ Path = 'github/workflows/ci.yml' }, @{ Path = 'src/.claude.md' }, @{ Path = 'CONTRIBUTING.md.txt' }, @{ Path = 'src/claude/x.ps1' }
        @{ Path = 'docs/GEMINI.md.bak' }, @{ Path = '.mcp.json.bak' }, @{ Path = 'src/cursor/x.ps1' }, @{ Path = 'MYREVIEW.md' }, @{ Path = 'agents/x.md' }
        @{ Path = 'src/codex/a.ps1' }, @{ Path = '.windsurfrules.txt' }, @{ Path = 'devin/a.md' }, @{ Path = 'src/AGENTS.md.local' }
    ) {
        $s = Read-SfSettingsWithRisk
        Test-SfRiskyPath -Settings $s -Path $Path | Should -BeFalse
    }

    It 'the floor does not make a path need the layer-2 scan: <Path>' -ForEach @(
        @{ Path = 'CLAUDE.md' }, @{ Path = '.claude/agents/reviewer.md' }, @{ Path = '.github/workflows/ci.yml' }, @{ Path = 'src/AGENTS.md' }
    ) {
        $s = Read-SfSettingsWithRisk -Layer2 @('infra/**')
        Test-SfRiskyPath -Settings $s -Path $Path -Layer2Scan | Should -BeFalse
        Test-SfRiskyPath -Settings $s -Path $Path | Should -BeTrue
    }
}

# SF-FAIL-BEFORE-PASS-AFTER-1 (design section 5, The test record, A job that
# needs no test): a job needs no test record only when every path it changes
# is on a pattern of testRecord.notNeededPaths. Test-SfTestRecordNeeded is the
# one classifier; the guard asks it.
Describe 'target settings: which jobs need a test record (SF-FAIL-BEFORE-PASS-AFTER-1)' {

    BeforeAll {
        function Test-SfTestNeeded {
            <# The classifier's answer for settings with this list (a section with no list when $null; no section with -NoSection) and these paths. #>
            param([AllowNull()][string[]]$Patterns, [string[]]$Path, [switch]$NoSection)
            $doc = Get-SfSample -Text $script:minimalText
            $doc.Remove('testRecord')
            if (-not $NoSection) { $doc['testRecord'] = if ($null -ne $Patterns) { @{ notNeededPaths = @($Patterns) } } else { @{} } }
            $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
            InModuleScope SoftwareFactory -Parameters @{ s = $s; paths = $Path } { param($s, $paths) Test-SfTestRecordNeeded -Settings $s -Path $paths }
        }
    }

    It 'the schema and the reader take the list and a test record source' {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['testRecord'] = @{ notNeededPaths = @('docs/**', '*.md') }
        $doc['trustedSources'] = @(@{ kind = 'testRecord'; login = 'contoso-test-runner[bot]'; performedViaGitHubApp = 'contoso-test-runner' })
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeTrue
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        @($s.testRecord.notNeededPaths) | Should -Be @('docs/**', '*.md')
        $s.trustedSources[0].kind | Should -BeExactly 'testRecord'
        $s.trustedSources[0].login | Should -BeExactly 'contoso-test-runner[bot]'
    }

    It 'the schema and the reader both refuse <What>' -ForEach @(
        @{ What = 'a field they do not know in testRecord'; Value = @{ notNeededPaths = @(); always = $true }; Want = '*a field that the factory does not know (testRecord.always).*' }
        @{ What = 'a list that is a text'; Value = @{ notNeededPaths = 'docs/**' }; Want = '*the paths that need no test record (testRecord.notNeededPaths) must be a list of path patterns.*' }
        @{ What = 'a pattern that cannot match a path'; Value = @{ notNeededPaths = @('docs/**', '/src/**') }; Want = '*The path pattern "/src/**" in the paths that need no test record (testRecord.notNeededPaths`[1`]) cannot match a path.*' }
        @{ What = 'testRecord as a list'; Value = @('docs/**'); Want = '*the test record rule (testRecord) must be an object.*' }
    ) {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['testRecord'] = $Value
        Test-SfSchemaAccepts (ConvertTo-SfJsonText $doc) | Should -BeFalse
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage $Want
    }

    # The switch: the check is on only when the settings file has a
    # testRecord section. SF-TEST-RECORD-WRITER-1 writes the section.
    It 'the check is <State> for <What>' -ForEach @(
        @{ State = 'off'; What = 'a file with no testRecord section'; Section = $null; Want = $false }
        @{ State = 'on'; What = 'a section with nothing in it'; Section = @{}; Want = $true }
        @{ State = 'on'; What = 'a section with an empty list'; Section = @{ notNeededPaths = @() }; Want = $true }
        @{ State = 'on'; What = 'a section whose list is **'; Section = @{ notNeededPaths = @('**') }; Want = $true }
    ) {
        $doc = Get-SfSample -Text $script:minimalText
        $doc.Remove('testRecord')
        if ($null -ne $Section) { $doc['testRecord'] = $Section }
        $s = Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc)
        InModuleScope SoftwareFactory -Parameters @{ s = $s } { param($s) Test-SfTestRecordOn -Settings $s } | Should -Be $Want
    }

    It 'with no testRecord section, no change needs a test record' {
        Test-SfTestNeeded -NoSection -Path 'docs/guide.md' | Should -BeFalse
        Test-SfTestNeeded -NoSection -Path @('README.md', 'src/a.ps1') | Should -BeFalse
        Test-SfTestNeeded -Patterns $null -Path @('README.md', 'src/a.ps1') | Should -BeTrue -Because 'the section alone switches the check on'
    }

    It 'a testRecord section that is null is refused: it does not switch the check off' {
        $doc = Get-SfSample -Text $script:minimalText
        $doc['testRecord'] = $null
        { Read-SfTargetSettings -Json (ConvertTo-SfJsonText $doc) } | Should -Throw -ExpectedMessage '*gives no value for the test record rule (testRecord).*'
    }

    It 'with <What>, every change needs a test record' -ForEach @(
        @{ What = 'a section with no list'; Patterns = $null }
        @{ What = 'an empty list'; Patterns = @() }
    ) {
        Test-SfTestNeeded -Patterns $Patterns -Path 'docs/guide.md' | Should -BeTrue
        Test-SfTestNeeded -Patterns $Patterns -Path @('README.md', 'src/a.ps1') | Should -BeTrue
    }

    It 'changes its answer when the file changes' {
        Test-SfTestNeeded -Patterns @('docs/**') -Path 'docs/guide.md' | Should -BeFalse
        Test-SfTestNeeded -Patterns @('site/**') -Path 'docs/guide.md' | Should -BeTrue
    }

    It 'needs none only when every path is on a pattern: <What>' -ForEach @(
        @{ What = 'two paths on one pattern'; Patterns = @('docs/**'); Path = @('docs/a.md', 'docs/b/c.md'); Want = $false }
        @{ What = 'two paths, each on its own pattern'; Patterns = @('docs/**', '*.md'); Path = @('docs/a.txt', 'README.md'); Want = $false }
        @{ What = 'the last of three paths is on no pattern'; Patterns = @('docs/**'); Path = @('docs/a.md', 'docs/b.md', 'src/c.ps1'); Want = $true }
        @{ What = 'the first of three paths is on no pattern'; Patterns = @('docs/**'); Path = @('src/c.ps1', 'docs/a.md', 'docs/b.md'); Want = $true }
        @{ What = 'the middle path is on no pattern'; Patterns = @('docs/**', '*.md'); Path = @('docs/a.md', 'src/c.ps1', 'README.md'); Want = $true }
    ) {
        Test-SfTestNeeded -Patterns $Patterns -Path $Path | Should -Be $Want
    }

    It 'pattern <Pattern> and path <Path>: needs a test record is <Want>' -ForEach @(
        @{ Pattern = 'docs/**';   Path = 'docs/guide.md';        Want = $false }
        @{ Pattern = 'docs/**';   Path = 'docs/a/b/c.md';        Want = $false }
        @{ Pattern = 'docs/**';   Path = 'documents/guide.md';   Want = $true }
        @{ Pattern = 'docs/**';   Path = 'src/docs/guide.md';    Want = $true }
        @{ Pattern = 'docs';      Path = 'docs/guide.md';        Want = $false }
        @{ Pattern = 'docs';      Path = 'docs-tools/run.ps1';   Want = $true }
        @{ Pattern = '*.md';      Path = 'README.md';            Want = $false }
        @{ Pattern = '*.md';      Path = 'src/README.md';        Want = $true }
        @{ Pattern = '**/*.md';   Path = 'src/a/README.md';      Want = $false }
        @{ Pattern = '**/*.md';   Path = 'src/a/README.md.ps1';  Want = $true }
        @{ Pattern = '**';        Path = 'src/a/b.ps1';          Want = $false }
        # The path is matched as GitHub gives it: with its case, and with no
        # change to a backslash or a ./ at the start. A false "needs none"
        # skips the proof, so nothing is made wider here. Test-SfRiskyPath
        # ignores case for the same reason, in the other direction.
        @{ Pattern = 'docs/**';   Path = 'Docs/guide.md';        Want = $true }
        @{ Pattern = 'Docs/**';   Path = 'docs/guide.md';        Want = $true }
        @{ Pattern = '*.md';      Path = 'README.MD';            Want = $true }
        @{ Pattern = 'docs/**';   Path = 'docs\guide.md';        Want = $true }
        @{ Pattern = 'docs/**';   Path = './docs/guide.md';      Want = $true }
    ) {
        Test-SfTestNeeded -Patterns @($Pattern) -Path $Path | Should -Be $Want
    }

    It 'refuses settings that did not come from the reader' {
        $plain = [pscustomobject]@{ testRecord = @{ notNeededPaths = @('**') } }
        { InModuleScope SoftwareFactory -Parameters @{ s = $plain } { param($s) Test-SfTestRecordNeeded -Settings $s -Path 'a.ps1' } } | Should -Throw
    }

    It 'refuses <Case>' -ForEach @(
        @{ Case = 'no path'; Value = @() }
        @{ Case = 'an empty path'; Value = @('') }
        @{ Case = 'a null path'; Value = $null }
    ) {
        # No path is not "needs none": the question has no answer.
        $s = Read-SfTargetSettings -Json $script:sampleText
        { InModuleScope SoftwareFactory -Parameters @{ s = $s; v = $Value } { param($s, $v) Test-SfTestRecordNeeded -Settings $s -Path $v } } | Should -Throw
    }
}