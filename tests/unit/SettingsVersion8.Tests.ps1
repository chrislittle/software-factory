#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ROUTE-BUILDER-HOST-1, review round 1: settings version 8 changes the
# default places of a complex job (design section 9; section 7, Which builder
# takes a risky job or a complex job). Hard rule 1: a changed default is a
# schema change, so the version goes up.
#
# - A file of version 2 to 7 that does not give complexity.complex.runsOn
#   keeps its old meaning: the PC only.
# - A file of version 8 that does not give it gets the PC and Anthropic's
#   cloud.
# - The reader reads versions 2 to 10 (SF-MERGE-WORKFLOW-1 added 9,
#   SF-RISKY-GLOB-1 added 10) and refuses 11 by its number.
# - The bootstrap's move of a version 7 file to version 8 writes the old
#   default into the file when the file did not give it, so the move never
#   changes what the file means.
#
# tests/fixtures/complex-places-by-version.json holds the rule; the app's
# complexPlaceDefault is held to the same fixture (tests/js/app-job-facts.test.js).
BeforeDiscovery {
    $discRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:versionCases = @(([System.IO.File]::ReadAllText((Join-Path $discRoot 'tests/fixtures/complex-places-by-version.json')) | ConvertFrom-Json -AsHashtable)['cases'] |
        ForEach-Object { @{ Version = [int]$_['schemaVersion']; Places = @($_['complexRunsOn']) } })
    $script:oldCases = @($script:versionCases | Where-Object { $_.Version -ge 5 -and $_.Version -le 7 })
}

BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:fixture = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/complex-places-by-version.json')) | ConvertFrom-Json -AsHashtable
    $script:schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json')) | ConvertFrom-Json -AsHashtable
    $script:minimalText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json'))

    function New-SfMinimal {
        <# The minimal sample, with the given version and complexity (none when -Complexity is not given). #>
        param([int]$Version, $Complexity)
        $doc = ConvertFrom-Json -InputObject $script:minimalText -AsHashtable -NoEnumerate -Depth 20
        $doc['schemaVersion'] = $Version
        if ($PSBoundParameters.ContainsKey('Complexity')) { $doc['complexity'] = $Complexity }
        ConvertTo-Json -InputObject $doc -Depth 20
    }
    function Get-SfDefaultPlace {
        param([int]$Version)
        # InModuleScope gives back the list the function returns as one
        # item; the pipe unrolls it, as a direct call in the module does.
        InModuleScope SoftwareFactory -Parameters @{ v = $Version } { param($v) Get-SfComplexPlaceDefault -SchemaVersion $v } | ForEach-Object { $_ }
    }
    function Move-SfToEight {
        param([string]$Text)
        InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) ConvertTo-SfSettingsVersion8 -Text $t }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'settings version 8: the default places of a complex job, by version (hard rule 1)' {

    # SF-MERGE-WORKFLOW-1 moved the newest version to 9 on purpose, and
    # SF-RISKY-GLOB-1 to 10. Neither changed a default, so the newest case
    # has the default of version 8.
    It 'the schema is version 10, and its default is the places of the newest case of the fixture' {
        $script:schema.properties.schemaVersion.const | Should -Be 10
        $newest = @($script:fixture.cases | Sort-Object { $_.schemaVersion })[-1]
        $newest.schemaVersion | Should -Be 10
        @($script:schema.properties.complexity.properties.complex.properties.runsOn.default) | Should -Be @($newest.complexRunsOn)
        @($newest.complexRunsOn) | Should -Be @('pc', 'anthropic-cloud')
    }

    It 'the fixture covers each version the reader reads, 2 to 10, and names 1 and 11 as not read' {
        @($script:fixture.cases | ForEach-Object { [int]$_.schemaVersion }) | Should -Be @(2, 3, 4, 5, 6, 7, 8, 9, 10)
        @($script:fixture.notRead) | Should -Be @(1, 11)
        @($script:fixture.cases).Count | Should -Be 9
    }

    It 'version <Version>: the default places of a complex job are the fixture''s' -ForEach $script:versionCases {
        @(Get-SfDefaultPlace -Version $Version) | Should -Be $Places
    }

    It 'version <Version> with no complexity: the reader fills the fixture''s places, and gives back version 10' -ForEach $script:versionCases {
        $s = Read-SfTargetSettings -Json (New-SfMinimal -Version $Version)
        $s.schemaVersion | Should -Be 10
        @($s.complexity.complex.runsOn) | Should -Be $Places
        # The default of a simple job did not change in version 8.
        @($s.complexity.simple.runsOn) | Should -Be @('pc', 'github-hosted-runner', 'anthropic-cloud')
    }

    It 'version <Version> with complexity but no complex places: the reader fills the fixture''s places' -ForEach $script:oldCases {
        $simpleOnly = Read-SfTargetSettings -Json (New-SfMinimal -Version $Version -Complexity @{ simple = @{ runsOn = @('pc') } })
        @($simpleOnly.complexity.complex.runsOn) | Should -Be $Places
        @($simpleOnly.complexity.simple.runsOn) | Should -Be @('pc')
        $definitionOnly = Read-SfTargetSettings -Json (New-SfMinimal -Version $Version -Complexity @{ complex = @{ definition = 'The change needs a design.' } })
        @($definitionOnly.complexity.complex.runsOn) | Should -Be $Places
        $definitionOnly.complexity.complex.definition | Should -BeExactly 'The change needs a design.'
    }

    It 'version 8 with complexity but no complex places: the reader fills the PC and Anthropic''s cloud' {
        $s = Read-SfTargetSettings -Json (New-SfMinimal -Version 8 -Complexity @{ simple = @{ runsOn = @('pc') } })
        @($s.complexity.complex.runsOn) | Should -Be @('pc', 'anthropic-cloud')
    }

    It 'version <Version> keeps the complex places that the file gives: <Given>' -ForEach @(
        @{ Version = 5; Given = @('anthropic-cloud') }
        @{ Version = 7; Given = @('anthropic-cloud') }
        @{ Version = 7; Given = @('pc', 'anthropic-cloud') }
        @{ Version = 8; Given = @('pc') }
        @{ Version = 8; Given = @('github-hosted-runner') }
    ) {
        $s = Read-SfTargetSettings -Json (New-SfMinimal -Version $Version -Complexity @{ complex = @{ runsOn = $Given } })
        @($s.complexity.complex.runsOn) | Should -Be $Given
    }

    It 'refuses version <Version> by its number, and names the versions it reads' -ForEach @(@{ Version = 11 }, @{ Version = 0 }) {
        { Read-SfTargetSettings -Json (New-SfMinimal -Version $Version) } | Should -Throw -ExpectedMessage "The factory refuses the settings file. The settings file has schema version $Version. The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10."
    }

    It 'has no default for version <_>: the reader refuses it, so no default is guessed' -ForEach @(1, 11) {
        { Get-SfDefaultPlace -Version $_ } | Should -Throw -ExpectedMessage "*schema version $_*"
    }
}

Describe 'settings version 8: the move of a version 7 file keeps what the file means' {

    It 'a version 7 file with no complexity: the move writes the PC as the complex places, and the read is the same' {
        $v7 = New-SfMinimal -Version 7
        $moved = Move-SfToEight -Text $v7
        $doc = $moved | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 8
        @($doc.complexity.Keys) | Should -Be @('complex')
        @($doc.complexity.complex.Keys) | Should -Be @('runsOn')
        @($doc.complexity.complex.runsOn) | Should -Be @('pc')
        # Each other field stays as the owner wrote it, in its order; complexity comes last.
        $names = @((ConvertFrom-Json -InputObject $moved).PSObject.Properties.Name)
        $names[0..($names.Count - 2)] | Should -Be @((ConvertFrom-Json -InputObject $v7).PSObject.Properties.Name)
        $names[-1] | Should -Be 'complexity'
        (Read-SfTargetSettings -Json $moved | ConvertTo-Json -Depth 20) | Should -BeExactly (Read-SfTargetSettings -Json $v7 | ConvertTo-Json -Depth 20)
    }

    It 'a version 7 file with complexity but no complex places: the move adds them, and keeps the rest' -ForEach @(
        @{ What = 'only the simple complexity'; Complexity = [ordered]@{ simple = [ordered]@{ runsOn = @('pc') } } }
        @{ What = 'a complex definition'; Complexity = [ordered]@{ simple = [ordered]@{ definition = 'One file.' }; complex = [ordered]@{ definition = 'The change needs a design.' } } }
    ) {
        $v7 = New-SfMinimal -Version 7 -Complexity $Complexity
        $moved = Move-SfToEight -Text $v7
        $doc = $moved | ConvertFrom-Json -AsHashtable
        @($doc.complexity.complex.runsOn) | Should -Be @('pc')
        foreach ($key in $Complexity.Keys) {
            foreach ($field in $Complexity[$key].Keys) { $doc.complexity[$key][$field] | Should -Be $Complexity[$key][$field] }
        }
        (Read-SfTargetSettings -Json $moved | ConvertTo-Json -Depth 20) | Should -BeExactly (Read-SfTargetSettings -Json $v7 | ConvertTo-Json -Depth 20)
    }

    It 'a version 7 file that gives the complex places: the move changes the version only' {
        $v7 = New-SfMinimal -Version 7 -Complexity ([ordered]@{ complex = [ordered]@{ runsOn = @('anthropic-cloud') } })
        $moved = Move-SfToEight -Text $v7
        ((ConvertFrom-Json -InputObject $moved) | ConvertTo-Json -Depth 20) -replace '"schemaVersion": 8', '"schemaVersion": 7' | Should -BeExactly ((ConvertFrom-Json -InputObject $v7) | ConvertTo-Json -Depth 20)
    }

    It 'refuses a text that is not of version 7, and two runs give the same text' {
        $moved = Move-SfToEight -Text (New-SfMinimal -Version 7)
        { Move-SfToEight -Text $moved } | Should -Throw -ExpectedMessage '*not of schema version 7*'
        { Move-SfToEight -Text (New-SfMinimal -Version 6) } | Should -Throw -ExpectedMessage '*not of schema version 7*'
        Move-SfToEight -Text (New-SfMinimal -Version 7) | Should -BeExactly $moved
    }

    It 'the moves of a version 6 file reach version 10, with the PC as the complex places' {
        $newest = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfMinimal -Version 6) } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' }
        $doc = $newest | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 10
        @($doc.complexity.complex.runsOn) | Should -Be @('pc')
    }

    # SF-RISKY-GLOB-1: version 10 is the newest now, so a version 10 text
    # comes back as it is.
    It 'a version 10 text comes back from the moves as it is' {
        $v10 = New-SfMinimal -Version 10
        InModuleScope SoftwareFactory -Parameters @{ t = $v10 } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' } | Should -BeExactly $v10
    }
}
