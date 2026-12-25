#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-RISKY-GLOB-1: settings version 10 refuses a path pattern that holds !, {,
# } or a comma (design section 7, When a Paths entry is risky; section 9).
#
# The glob (ConvertFrom-SfPathGlob) reads each of the four as plain text, so
# !infra/** and src/{a,b}/k.ps1 matched no path the owner meant, and nothing
# told the owner. What these tests hold:
# - The reader refuses each of the four characters alone, in each of the four
#   lists of path patterns, in one plain sentence that names the pattern, and
#   says once for each list how to write it.
# - The schema refuses the same patterns: every case here runs through both.
# - A file of an older version that holds such a pattern is refused too:
#   the factory reads the character as plain text there too.
# - The hint is true: ? stands for the character in a path. A pattern that
#   worked before and is written again by the hint protects every path it did.
# - The patterns the factory itself holds (the floor, the samples, the file
#   the bootstrap writes) have none of the four.
BeforeDiscovery {
    # One character in each case, so no case hides behind another character.
    $script:charCases = @(
        @{ Name = 'an exclamation mark'; Pattern = '!infra/**' }
        @{ Name = 'an exclamation mark inside a name'; Pattern = 'src/a!b/**' }
        @{ Name = 'an opening brace'; Pattern = 'src/a{b/**' }
        @{ Name = 'a closing brace'; Pattern = 'src/a}b/**' }
        @{ Name = 'a comma'; Pattern = 'src/a,b/**' }
        @{ Name = 'a brace list'; Pattern = 'src/{a,b}/k.ps1' }
    )
    $lists = @(
        @{ List = 'risk.securityPassPaths'; Words = 'the paths that need the security pass' }
        @{ List = 'risk.layer2ScanPaths'; Words = 'the paths that need the layer-2 scan' }
        @{ List = 'testRecord.notNeededPaths'; Words = 'the paths that need no test record' }
        @{ List = 'testRecord.testPaths'; Words = 'the patterns of the test files' }
    )
    $script:listCases = @(foreach ($l in $lists) { foreach ($c in $script:charCases) { @{ List = $l.List; Words = $l.Words; Name = $c.Name; Pattern = $c.Pattern } } })
}

BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:schemaText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json'))
    $script:schema = $script:schemaText | ConvertFrom-Json -AsHashtable
    $script:minimalText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json'))
    $script:hint = 'A path pattern cannot hold an exclamation mark (!), a brace ({ or }) or a comma (,). The factory reads each one as plain text, not as a rule. Write one path pattern for each path, such as src/a/** and src/b/**. A path pattern never removes a path from a list. If a real path holds one of these characters, write ? in its place. A pattern for a file ends with the file name, such as docs/a?b.md. A pattern for a folder must end with /**, such as infra?old/**.'

    function New-SfPatternText {
        <# The minimal sample with these patterns in one list, at the given version. #>
        param([string]$List, [string[]]$Patterns, [int]$Version = 10)
        $doc = ConvertFrom-Json -InputObject $script:minimalText -AsHashtable -NoEnumerate -Depth 20
        $doc['schemaVersion'] = $Version
        $section, $name = $List -split '\.'
        if (-not $doc.Contains($section)) { $doc[$section] = @{} }
        $doc[$section][$name] = @($Patterns)
        ConvertTo-Json -InputObject $doc -Depth 20
    }
    function Get-SfRefusal {
        <# The refusal of the reader, or $null when it reads the text. #>
        param([string]$Json)
        try { $null = Read-SfTargetSettings -Json $Json; $null } catch { $_.Exception.Message }
    }
    function Test-SfSchemaTakes {
        param([string]$Json, [string]$Schema = $script:schemaText)
        $tjErrors = $null
        $ok = Test-Json -Json $Json -Schema $Schema -ErrorAction SilentlyContinue -ErrorVariable tjErrors
        [bool]($ok -and -not @($tjErrors).Count)
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'settings version 10: a path pattern with !, {, } or a comma is refused (SF-RISKY-GLOB-1)' {

    It 'the cases cover the four lists and the six patterns' -ForEach @(@{ Cases = $script:listCases }) {
        @($Cases).Count | Should -Be 24
        # The lists are every field of the kind globs in the field table.
        $globs = InModuleScope SoftwareFactory {
            foreach ($f in Get-SfTargetSettingsField) { foreach ($g in @($f.Fields)) { if ($g -and $g.Kind -ceq 'globs') { "$($f.Name).$($g.Name)" } } }
        }
        @($Cases | ForEach-Object { $_.List } | Select-Object -Unique) | Should -Be @($globs)
    }

    It '<List>: <Name> (<Pattern>) is refused, in one sentence that names it; the schema refuses it too' -ForEach $script:listCases {
        $json = New-SfPatternText -List $List -Patterns 'docs/**', $Pattern
        Get-SfRefusal $json | Should -BeExactly "The factory refuses the settings file. The path pattern ""$Pattern"" in $Words ($List[1]) holds a character that a path pattern cannot hold. $script:hint"
        Test-SfSchemaTakes $json | Should -BeFalse
        # The same file without the pattern reads, so the pattern alone is refused.
        $good = New-SfPatternText -List $List -Patterns 'docs/**'
        Get-SfRefusal $good | Should -BeNullOrEmpty
        Test-SfSchemaTakes $good | Should -BeTrue
    }

    It 'the reader''s rule and the schema give the same answer for a pattern with each printable character' {
        $rule = InModuleScope SoftwareFactory {
            $risk = @(Get-SfTargetSettingsField | Where-Object { $_.Name -ceq 'risk' })[0]
            $risk.Fields[0].Pattern
        }
        $itemSchema = ConvertTo-Json -InputObject $script:schema['$defs']['globs'] -Depth 10
        $refused = foreach ($code in 32..126) {
            $one = "a$([char]$code)b"
            $inReader = $one -cmatch $rule
            $inSchema = Test-SfSchemaTakes -Json (ConvertTo-Json -InputObject @($one)) -Schema $itemSchema
            $inReader | Should -Be $inSchema -Because "the pattern $one has one answer"
            if (-not $inReader) { [string][char]$code }
        }
        # The backslash was refused before (SF-SETTINGS-1).
        @($refused) | Should -Be @('!', ',', [string][char]92, '{', '}')
    }

    It 'a version <Version> file with such a pattern is refused with the same sentence' -ForEach @(2..9 | ForEach-Object { @{ Version = $_ } }) {
        $err = Get-SfRefusal (New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'src/{a,b}/k.ps1' -Version $Version)
        $err | Should -BeExactly "The factory refuses the settings file. The path pattern ""src/{a,b}/k.ps1"" in the paths that need the security pass (risk.securityPassPaths[0]) holds a character that a path pattern cannot hold. $script:hint"
        Get-SfRefusal (New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'src/a/k.ps1' -Version $Version) | Should -BeNullOrEmpty
    }

    It 'names each such pattern, and says once for the list how to write it' {
        $err = Get-SfRefusal (New-SfPatternText -List 'risk.securityPassPaths' -Patterns '!infra/**', 'src/{a,b}/**')
        ([regex]::Matches($err, 'holds a character that a path pattern cannot hold')).Count | Should -Be 2
        ([regex]::Matches($err, [regex]::Escape($script:hint))).Count | Should -Be 1
        $err | Should -Not -Match 'cannot match a path'
        $err | Should -Not -Match 'For a folder, write'
    }

    It 'a pattern that breaks both rules gets both sentences, and both hints' {
        $err = Get-SfRefusal (New-SfPatternText -List 'risk.securityPassPaths' -Patterns './src/{a,b}/**')
        $err | Should -Match 'holds a character that a path pattern cannot hold\.'
        $err | Should -Match 'cannot match a path\.'
        $err | Should -Match ([regex]::Escape($script:hint))
        $err | Should -Match 'For a folder, write'
    }

    It 'a pattern that only cannot match a path gets no sentence about the characters' {
        $err = Get-SfRefusal (New-SfPatternText -List 'risk.securityPassPaths' -Patterns './infra/**')
        $err | Should -Match 'cannot match a path\.'
        $err | Should -Not -Match 'cannot hold'
    }

    It 'the hint is true: ? stands for the character <Char> of a real path, and one pattern for each path protects both' -ForEach @(
        @{ Char = '!' }, @{ Char = '{' }, @{ Char = '}' }, @{ Char = ',' }
    ) {
        $s = Read-SfTargetSettings -Json (New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'src/x?y/**', 'src/a/**', 'src/b/**')
        Test-SfRiskyPath -Settings $s -Path "src/x$($Char)y/k.ps1" | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'src/a/k.ps1' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'src/b/k.ps1' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'src/c/k.ps1' | Should -BeFalse
    }

    # A plain pattern (no * and no ?) covers every path under it, and a pattern
    # with a ? does not. So infra,old protected infra,old/main.bicep before
    # version 10, and infra?old alone does not. The owner follows the hint of
    # the refusal, so this test does too: it adds /** only when the refusal
    # says so.
    It 'a pattern that worked before (<Form>) and is written again by the hint protects every path it did' -ForEach @(
        @{ Form = 'a file'; Old = 'docs/a,b.md'; Folder = $false; Paths = @('docs/a,b.md') }
        @{ Form = 'a file in a folder that has the character'; Old = 'src/a{1}/k.ps1'; Folder = $false; Paths = @('src/a{1}/k.ps1') }
        @{ Form = 'a plain folder'; Old = 'infra,old'; Folder = $true; Paths = @('infra,old/main.bicep', 'infra,old/net/hub.bicep') }
        @{ Form = 'a folder deeper down'; Old = 'src/app/!keys'; Folder = $true; Paths = @('src/app/!keys/read.ps1', 'src/app/!keys/a/b.ps1') }
        @{ Form = 'a folder with no such character in a folder that has one'; Old = 'src/{old}/api'; Folder = $true; Paths = @('src/{old}/api/get.ps1') }
        @{ Form = 'a pattern that ends in /**'; Old = 'src/a,b/**'; Folder = $true; Paths = @('src/a,b/k.ps1', 'src/a,b/c/d.ps1') }
    ) {
        $refusal = Get-SfRefusal (New-SfPatternText -List 'risk.securityPassPaths' -Patterns $Old)
        $new = $Old
        if ($refusal -cmatch 'write \? in its place\.') { $new = $new -creplace '[!{},]', '?' }
        if ($Folder -and $refusal -cmatch 'A pattern for a folder must end with /\*\*' -and -not $new.EndsWith('/**')) { $new = "$new/**" }

        $settings = Read-SfTargetSettings -Json (New-SfPatternText -List 'risk.securityPassPaths' -Patterns $new)
        $oldRule = InModuleScope SoftwareFactory -Parameters @{ Old = $Old } { param($Old) ConvertFrom-SfPathGlob $Old }
        foreach ($one in $Paths) {
            $one | Should -Match $oldRule -Because "the pattern $Old protected $one before version 10"
            Test-SfRiskyPath -Settings $settings -Path $one | Should -BeTrue -Because "$new is written in the place of $Old"
        }
    }

    It 'each example of the hint is a pattern that the reader takes, and it protects what the hint says' {
        $s = Read-SfTargetSettings -Json (New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'docs/a?b.md', 'infra?old/**')
        Test-SfRiskyPath -Settings $s -Path 'docs/a,b.md' | Should -BeTrue
        Test-SfRiskyPath -Settings $s -Path 'infra,old/net/hub.bicep' | Should -BeTrue
        # The defect that the hint must prevent: the ? alone loses the folder.
        $lost = Read-SfTargetSettings -Json (New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'infra?old')
        Test-SfRiskyPath -Settings $lost -Path 'infra,old/main.bicep' | Should -BeFalse
    }
}

Describe 'settings version 10: the siblings that hold or write path patterns' {

    It 'each pattern of the floor of risky paths follows the rule of the field table' {
        $answer = InModuleScope SoftwareFactory {
            $rule = @(Get-SfTargetSettingsField | Where-Object { $_.Name -ceq 'risk' })[0].Fields[0].Pattern
            [pscustomobject]@{ Count = @(Get-SfRiskyPathFloor).Count; Bad = @(Get-SfRiskyPathFloor | Where-Object { $_ -cnotmatch $rule }) }
        }
        $answer.Count | Should -BeGreaterThan 20
        $answer.Bad | Should -BeNullOrEmpty
    }

    It 'the sample <_> is version 10, and the reader and the schema take it' -ForEach @('target-settings.json', 'target-settings.minimal.json', 'target-settings.azure-functions.json') {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "schemas/samples/$_"))
        ($text | ConvertFrom-Json).schemaVersion | Should -Be 10
        Get-SfRefusal $text | Should -BeNullOrEmpty
        Test-SfSchemaTakes $text | Should -BeTrue
    }

    It 'the settings of the merge proof sample <_> still read' -ForEach @('merge-proof.json', 'merge-proof.refuse.json') {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "schemas/samples/$_")) | ConvertFrom-Json -AsHashtable
        Get-SfRefusal (ConvertTo-Json -InputObject $doc['settings'] -Depth 20) | Should -BeNullOrEmpty
    }

    It 'the move of version 9 to version 10 changes the version only, keeps each field in its order, and refuses another version' {
        $v9 = (New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'src/a/**' -Version 9) -replace "`r`n", "`n"
        $moved = InModuleScope SoftwareFactory -Parameters @{ t = $v9 } { param($t) ConvertTo-SfSettingsVersion10 -Text $t }
        ((ConvertFrom-Json -InputObject $moved) | ConvertTo-Json -Depth 20) -replace '"schemaVersion": 10', '"schemaVersion": 9' | Should -BeExactly ((ConvertFrom-Json -InputObject $v9) | ConvertTo-Json -Depth 20)
        (Read-SfTargetSettings -Json $moved).schemaVersion | Should -Be 10
        { InModuleScope SoftwareFactory -Parameters @{ t = $moved } { param($t) ConvertTo-SfSettingsVersion10 -Text $t } } | Should -Throw -ExpectedMessage '*not of schema version 9*'
    }

    It 'the move of version 9 to version 10 refuses a list with one settings file in it' {
        # SF-JSON-LIST-READ-1: ConvertFrom-Json gives the one object of such a list, unless it gets -NoEnumerate.
        $v9 = New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'src/a/**' -Version 9
        InModuleScope SoftwareFactory -Parameters @{ t = $v9 } { param($t) ConvertTo-SfSettingsVersion10 -Text $t } | Should -Not -BeNullOrEmpty
        { InModuleScope SoftwareFactory -Parameters @{ t = "[$v9]" } { param($t) ConvertTo-SfSettingsVersion10 -Text $t } } | Should -Throw -ExpectedMessage '*not of schema version 9*'
    }

    It 'the move never rewrites a pattern of the owner: the moved file is refused by name' {
        $v9 = New-SfPatternText -List 'risk.layer2ScanPaths' -Patterns '!infra/**' -Version 9
        $moved = InModuleScope SoftwareFactory -Parameters @{ t = $v9 } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' }
        $doc = $moved | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 10
        @($doc.risk.layer2ScanPaths) | Should -Be @('!infra/**')
        Get-SfRefusal $moved | Should -BeLike '*The path pattern "!infra/`*`*" in the paths that need the layer-2 scan (risk.layer2ScanPaths`[0`]) holds a character that a path pattern cannot hold.*'
    }

    It 'the app gets Not known with the whole refusal for such a file, never its patterns' {
        $read = @{ result = 'ok'; readAt = '2026-12-24T12:00:04Z'; reason = $null; text = (New-SfPatternText -List 'risk.securityPassPaths' -Patterns 'src/{a,b}/k.ps1') }
        $out = InModuleScope SoftwareFactory -Parameters @{ r = $read } { param($r) ConvertTo-SfAppDocumentRead -Read $r -Kind settings }
        $out.Document.result | Should -Be 'not-known'
        $out.Document.document | Should -BeNullOrEmpty
        $out.Document.reason | Should -BeLike '*"src/{a,b}/k.ps1"*'
        $out.Document.reason | Should -BeLike "*$([WildcardPattern]::Escape($script:hint))"
    }
}
