#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-README-STATE-1: the documents call a part "Coming" with a link to its
# item file. When that item closed, the sentence stayed, and nothing failed:
# README.md still said that no part did the two test runs after
# SF-TEST-RECORD-WRITER-1 built that part. So this file reads the state of
# each linked item:
#
# - README.md, docs/user-guide.md and docs/agent-guide.md link an item file
#   only to say that work is not finished. So every item link in them is
#   checked, not only a link whose text is "Coming": "Partly built", and the
#   lines of the list under "### Coming", are the same kind of sentence.
# - docs/architecture.md also links closed items as the source of a fact. So
#   only its three lists of open work are checked.
# - A link to a DONE or a DECIDED item fails. A link to a PARKED item passes
#   only on a line that says "parked": nobody builds that item now, so
#   "Coming" alone is false. A missing item file, or one with no state, is
#   Not known, and that fails with its own message (CLAUDE.md hard rule 13).
# - The state comes from the factory's own reader of an item file,
#   ConvertFrom-SfItemFileHead.
#
# It also holds docs/architecture.md to the exported cmdlets, the schemas and
# the permissions of the coordinator workflow (SF-ARCH-REVIEW-1, finding 12),
# and it refuses a count or a version that goes stale by itself.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    function Get-SfDocumentText {
        param([string]$Name)
        [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $Name))
    }

    $script:openWorkMarkers = @(
        '**What still blocks each move.**'
        '**What is not in place yet:**'
        '## 7. What is not built yet'
    )

    function Get-SfDocumentItemLink {
        <#
            Each markdown link of $Text to an item file of $Root/docs/backlog:
            Line, LineText, Label, Target and Path. $Folder is the folder of
            the document, from $Root. With -Marker, only the lines from a line
            that starts with a marker to the next heading are read, and a
            marker that is not there exactly one time throws.
        #>
        param([string]$Text, [string]$Root, [string]$Folder = '', [string[]]$Marker = @())
        $lines = $Text -split "`r?`n"
        foreach ($one in $Marker) {
            $times = @($lines | Where-Object { $_.StartsWith($one, [System.StringComparison]::Ordinal) }).Count
            if ($times -ne 1) { throw "The document has the line '$one' $times times. This test reads the open work after that line. Correct the line, or change the marker in tests/unit/DocumentState.Tests.ps1." }
        }
        $backlog = [System.IO.Path]::GetFullPath((Join-Path $Root 'docs/backlog'))
        $base = [System.IO.Path]::GetFullPath((Join-Path $Root $Folder))
        $reading = $Marker.Count -eq 0
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($Marker.Count) {
                $starts = @($Marker | Where-Object { $lines[$i].StartsWith($_, [System.StringComparison]::Ordinal) }).Count -gt 0
                if ($starts) { $reading = $true }
                elseif ($lines[$i] -match '^#{1,6}\s') { $reading = $false }
            }
            if (-not $reading) { continue }
            foreach ($m in [regex]::Matches($lines[$i], '\[([^\[\]]*)\]\(\s*([^)\s]+)[^)]*\)')) {
                $target = $m.Groups[2].Value
                if ($target -match '^(?:[a-z]+:|#)') { continue }
                $full = [System.IO.Path]::GetFullPath((Join-Path $base ($target -split '#')[0]))
                if ([System.IO.Path]::GetDirectoryName($full) -cne $backlog) { continue }
                if ([System.IO.Path]::GetFileName($full) -ceq 'README.md') { continue }
                [pscustomobject]@{ Line = $i + 1; LineText = $lines[$i]; Label = $m.Groups[1].Value; Target = $target; Path = $full }
            }
        }
    }

    function Get-SfStaleItemLink {
        <# One message for each link of Get-SfDocumentItemLink whose item is not open work. #>
        param([object[]]$Link, [string]$Document)
        foreach ($one in $Link) {
            $where = "$Document line $($one.Line), the link [$($one.Label)]($($one.Target))"
            if (-not (Test-Path -LiteralPath $one.Path -PathType Leaf)) {
                "$where : the item file is not there, so the state of the item is Not known. Link the item file that exists."
                continue
            }
            $text = [System.IO.File]::ReadAllText($one.Path)
            $head = & (Get-Module SoftwareFactory) { param($t) ConvertFrom-SfItemFileHead -Text $t } $text
            if ($head.Result -ceq 'open') { continue }
            if ($head.Result -cne 'closed') {
                "$where : the state of the item is Not known: $($head.Reason). Correct the first lines of the item file. docs/backlog/README.md shows the form."
                continue
            }
            $state = [regex]::Match($text, '(?m)^\*\*(DONE|PARKED|DECIDED)\b').Groups[1].Value
            if ($state -ceq 'PARKED') {
                # The words only: the file name of an item can hold "parked".
                if (($one.LineText -replace '\]\([^)]*\)', ']') -match '\bparked\b') { continue }
                "$where : the item $($head.Id) is PARKED, and the line does not say so. Write that the item is parked, or remove the link."
                continue
            }
            "$where : the item $($head.Id) is $state, but this document says that its work is not finished. Read what the item built. Write in $Document what is true now. If work is left, link the open item that holds it. If no work is left, remove the link."
        }
    }

    function Get-SfWorkflowPermission {
        <# Each "<name>: <level>" of the top permissions block of a workflow text, sorted. #>
        param([string]$Text)
        $found = [regex]::Match($Text, '(?m)^permissions:[ \t]*\r?\n((?:[ \t]+[a-z-]+:[ \t]*[a-z]+[ \t]*\r?\n)+)')
        if (-not $found.Success) { return }
        [regex]::Matches($found.Groups[1].Value, '([a-z-]+):[ \t]*([a-z]+)') | ForEach-Object { "$($_.Groups[1].Value): $($_.Groups[2].Value)" } | Sort-Object
    }

    function Get-SfStaleNumber {
        <# Each count or version in $Text that goes stale when the code changes. #>
        param([string]$Text)
        $patterns = @(
            'schemas? (?:`[a-z-]+`(?: and )?)+ v[0-9]+'
            '\.Tests\.ps1`\]\([^)]*\) \([0-9]+'
            '\b[0-9]+ exported cmdlets'
            '\bholds [0-9]+ entries'
            '\b[0-9]+ files, [0-9]+ tests'
            'settings file of version 1 to version [0-9]+'
        )
        foreach ($pattern in $patterns) {
            foreach ($m in [regex]::Matches($Text, $pattern)) {
                "'$($m.Value)' goes stale when the code changes. Remove the count or the version."
            }
        }
    }

    $script:documents = @(
        @{ Name = 'README.md'; Folder = ''; Marker = @() }
        @{ Name = 'docs/user-guide.md'; Folder = 'docs'; Marker = @() }
        @{ Name = 'docs/agent-guide.md'; Folder = 'docs'; Marker = @() }
        @{ Name = 'docs/architecture.md'; Folder = 'docs'; Marker = $script:openWorkMarkers }
    )
}

Describe 'A document links open work only while the item is open (SF-README-STATE-1)' {

    It 'names only items that are not finished: <Name>' -ForEach @(
        @{ Name = 'README.md' }, @{ Name = 'docs/user-guide.md' }, @{ Name = 'docs/agent-guide.md' }, @{ Name = 'docs/architecture.md' }
    ) {
        $doc = $script:documents | Where-Object { $_.Name -ceq $Name }
        $text = Get-SfDocumentText -Name $Name
        $links = @(Get-SfDocumentItemLink -Text $text -Root $script:repoRoot -Folder $doc.Folder -Marker $doc.Marker)
        $links.Count | Should -BeGreaterThan 5 -Because 'a check that reads no link checks nothing'
        @(Get-SfStaleItemLink -Link $links -Document $Name) | Should -BeNullOrEmpty
    }

    It 'reads every item file that the document names: <Name>' -ForEach @(
        @{ Name = 'README.md' }, @{ Name = 'docs/user-guide.md' }, @{ Name = 'docs/agent-guide.md' }
    ) {
        # A link in a form that the reader does not know (an HTML link, a link
        # with its address on another line) would pass with no check.
        $doc = $script:documents | Where-Object { $_.Name -ceq $Name }
        $text = Get-SfDocumentText -Name $Name
        $named = [regex]::Matches($text, 'backlog/sf-[A-Za-z0-9-]+\.md').Count
        @(Get-SfDocumentItemLink -Text $text -Root $script:repoRoot -Folder $doc.Folder).Count | Should -Be $named
    }
}

Describe 'The rule on planted documents (SF-README-STATE-1)' {

    BeforeAll {
        $script:plantRoot = Join-Path $TestDrive 'planted'
        $folder = Join-Path $script:plantRoot 'docs/backlog'
        $null = New-Item -ItemType Directory -Path $folder -Force
        $items = @{
            'sf-open-1-a.md'    = "# SF-OPEN-1: a`n`n**OPEN.** Filed 2026-12-01.`n`nThe word **DONE 2026-12-02.** is only in the text.`n"
            'sf-done-1-b.md'    = "# SF-DONE-1: b`n`n**DONE 2026-12-02.** PR: x.`n"
            'sf-parked-1-c.md'  = "# SF-PARKED-1: c`n`n**PARKED.** Filed 2026-12-01.`n"
            'sf-decided-1-d.md' = "# SF-DECIDED-1: d`n`n**DECIDED.** Filed 2026-12-01.`n"
            'sf-none-1-e.md'    = "# SF-NONE-1: e`n`nSome words, and no state.`n"
            'README.md'         = "# The backlog`n"
        }
        foreach ($name in $items.Keys) { [System.IO.File]::WriteAllText((Join-Path $folder $name), $items[$name]) }

        function Get-SfPlantedProblem {
            param([string]$Text, [string]$Folder = '', [string[]]$Marker = @())
            $links = @(Get-SfDocumentItemLink -Text $Text -Root $script:plantRoot -Folder $Folder -Marker $Marker)
            @(Get-SfStaleItemLink -Link $links -Document 'README.md')
        }
    }

    It 'fails on <What>' -ForEach @(
        @{ What = 'a Coming link to a DONE item'; Text = '[Coming](docs/backlog/sf-done-1-b.md): a thing.'; Says = '*SF-DONE-1 is DONE*' }
        @{ What = 'a Partly built link to a DONE item'; Text = '- [Partly built](docs/backlog/sf-done-1-b.md): a thing.'; Says = '*SF-DONE-1 is DONE*' }
        @{ What = 'a link to a DONE item in a list under Coming'; Text = "### Coming`n`n- [Releases](docs/backlog/sf-done-1-b.md): a thing."; Says = '*line 3,*SF-DONE-1 is DONE*' }
        @{ What = 'a DONE item with a heading in the address'; Text = '[Coming](docs/backlog/sf-done-1-b.md#done)'; Says = '*SF-DONE-1 is DONE*' }
        @{ What = 'a DONE item with a title in the link'; Text = '[Coming](docs/backlog/sf-done-1-b.md "The item")'; Says = '*SF-DONE-1 is DONE*' }
        @{ What = 'a DONE item by a path with ./'; Text = '[Coming](./docs/backlog/sf-done-1-b.md)'; Says = '*SF-DONE-1 is DONE*' }
        @{ What = 'a DONE item after an open one on the same line'; Text = '[Coming](docs/backlog/sf-open-1-a.md), [Coming](docs/backlog/sf-done-1-b.md)'; Says = '*SF-DONE-1 is DONE*' }
        @{ What = 'a DECIDED item'; Text = '[Coming](docs/backlog/sf-decided-1-d.md)'; Says = '*SF-DECIDED-1 is DECIDED*' }
        @{ What = 'a PARKED item that the line calls Coming'; Text = '[Coming](docs/backlog/sf-parked-1-c.md)'; Says = '*SF-PARKED-1 is PARKED*does not say so*' }
        @{ What = 'an item file with no state'; Text = '[Coming](docs/backlog/sf-none-1-e.md)'; Says = '*Not known: the line after its first line is not one of the four states*' }
        @{ What = 'an item file that is not there'; Text = '[Coming](docs/backlog/sf-gone-1-f.md)'; Says = '*file is not there*Not known*' }
    ) {
        $problems = @(Get-SfPlantedProblem -Text $Text)
        $problems.Count | Should -Be 1 -Because $What
        $problems[0] | Should -BeLike $Says
    }

    It 'passes <What>' -ForEach @(
        @{ What = 'a Coming link to an OPEN item'; Text = '[Coming](docs/backlog/sf-open-1-a.md): a thing.' }
        @{ What = 'a PARKED item that the line calls parked'; Text = 'The Azure part, parked: [the item](docs/backlog/sf-parked-1-c.md).' }
        @{ What = 'a link that is not an item file'; Text = '[Items](docs/backlog), [form](docs/backlog/README.md), [web](https://example.com/docs/backlog/sf-done-1-b.md), [here](#coming)' }
    ) {
        @(Get-SfPlantedProblem -Text $Text) | Should -BeNullOrEmpty
    }

    It 'tells the person who closed the item what to do, and where' {
        $said = @(Get-SfPlantedProblem -Text "One.`n[Coming](docs/backlog/sf-done-1-b.md)")[0]
        $said | Should -BeLike 'README.md line 2, the link `[Coming`](docs/backlog/sf-done-1-b.md)*'
        $said | Should -BeLike '*Write in README.md what is true now. If work is left, link the open item that holds it. If no work is left, remove the link.'
    }

    It 'reads the links of a document in docs from the docs folder' {
        @(Get-SfPlantedProblem -Text '[Coming](backlog/sf-done-1-b.md)' -Folder 'docs').Count | Should -Be 1
        @(Get-SfDocumentItemLink -Text '[Coming](backlog/sf-done-1-b.md)' -Root $script:plantRoot).Count | Should -Be 0
    }

    It 'with markers, reads from each marker to the next heading, and nothing else' {
        $text = @(
            '# T'
            'A source: [SF-DONE-1](docs/backlog/sf-done-1-b.md).'
            '**Open:** a list.'
            '- [x](docs/backlog/sf-done-1-b.md)'
            '### Next'
            '- [y](docs/backlog/sf-done-1-b.md)'
            '## Last'
            '- [z](docs/backlog/sf-done-1-b.md)'
        ) -join "`n"
        $links = @(Get-SfDocumentItemLink -Text $text -Root $script:plantRoot -Marker '**Open:**', '## Last')
        @($links | ForEach-Object Label) | Should -Be @('x', 'z')
        @($links | ForEach-Object Line) | Should -Be @(4, 8)
    }

    It 'stops when a marker is not there one time: <What>' -ForEach @(
        @{ What = 'no marker'; Text = '# T' }
        @{ What = 'two markers'; Text = "## Last`n## Last" }
    ) {
        { Get-SfDocumentItemLink -Text $Text -Root $script:plantRoot -Marker '## Last' } | Should -Throw '*This test reads the open work after that line*'
    }
}

Describe 'The architecture document names what is on main (SF-ARCH-REVIEW-1, finding 12)' {

    BeforeAll {
        $script:arch = Get-SfDocumentText -Name 'docs/architecture.md'
    }

    It 'names each exported cmdlet, and no other, in the row of Public/' {
        $row = @([regex]::Matches($script:arch, '(?m)^\| `Public/` \| (.+) \|\r?$'))
        $row.Count | Should -Be 1
        $named = @([regex]::Matches($row[0].Groups[1].Value, '`([A-Za-z]+-Sf[A-Za-z]+)`') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
        $exported = @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1')).FunctionsToExport | Sort-Object)
        $exported.Count | Should -BeGreaterThan 5
        $named | Should -Be $exported -Because 'section 3.1 of docs/architecture.md lists the exported cmdlets: add the new one to the row, or take the removed one out'
    }

    It 'names each schema, and no other, in the table of section 3.11' {
        $section = [regex]::Match($script:arch, '(?ms)^### 3\.11 .*?(?=^### )').Value
        $named = @([regex]::Matches($section, '(?m)^\| `([a-z0-9-]+)` \|') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'schemas') -Filter '*.schema.json' -File | ForEach-Object { $_.Name -replace '\.schema\.json$', '' } | Sort-Object)
        $files.Count | Should -BeGreaterThan 5
        $named | Should -Be $files -Because 'section 3.11 of docs/architecture.md lists the schemas: add the new one with its writer and its reader, or take the removed one out'
    }

    It 'says the permissions that the coordinator workflow has' {
        $template = Get-SfDocumentText -Name 'src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml'
        $real = @(Get-SfWorkflowPermission -Text $template)
        $real.Count | Should -BeGreaterThan 0
        $sentence = [regex]::Match($script:arch, '\*\*The coordinator workflow\*\* has (.+?), and nothing else\.')
        $sentence.Success | Should -BeTrue
        $said = @([regex]::Matches($sentence.Groups[1].Value, '`([a-z-]+: [a-z]+)`') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
        $said | Should -Be $real -Because 'section 5 of docs/architecture.md lists the permissions of factory-coordinator.yml'
    }

    It 'reads the permissions of a planted workflow' {
        Get-SfWorkflowPermission -Text "on: push`npermissions:`n  issues: write`n  contents: read`n`njobs:`n  a: b`n" | Should -Be @('contents: read', 'issues: write')
        Get-SfWorkflowPermission -Text "on: push`njobs:`n  a: b`n" | Should -BeNullOrEmpty
    }

    It 'states no count and no version that goes stale by itself: <Name>' -ForEach @(
        @{ Name = 'README.md' }, @{ Name = 'docs/agent-guide.md' }, @{ Name = 'docs/architecture.md' }
    ) {
        @(Get-SfStaleNumber -Text (Get-SfDocumentText -Name $Name)) | Should -BeNullOrEmpty
    }

    It 'finds each planted stale number: <Text>' -ForEach @(
        @{ Text = 'One document (schema `merge-proof` v5).' }
        @{ Text = 'One label (schemas `app-action` and `app-action-answer` v1).' }
        @{ Text = '[`Guard.Tests.ps1`](../tests/unit/Guard.Tests.ps1) (61)' }
        @{ Text = 'The 10 exported cmdlets: a, b.' }
        @{ Text = 'The catalogue holds 21 entries.' }
        @{ Text = 'The node tests: 8 files, 167 tests.' }
        @{ Text = 'It changes a settings file of version 1 to version 4.' }
    ) {
        @(Get-SfStaleNumber -Text $Text).Count | Should -Be 1
    }

    It 'passes a planted text with no stale number' {
        $good = 'The schema `merge-proof`. The exported cmdlets. A settings file of version 1 to the newest version. Version 8 changed the default.'
        @(Get-SfStaleNumber -Text $good) | Should -BeNullOrEmpty
    }
}
