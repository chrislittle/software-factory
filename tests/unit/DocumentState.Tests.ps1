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
#   only its three lists of open work are checked, each to the next heading,
#   and the one row of Public/, which says what no workflow runs yet. The
#   other rows of that table can link a closed item.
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
        '| `Public/` |'
        '**What still blocks each move.**'
        '**What is not in place yet:**'
        '## 7. What is not built yet'
    )

    function Get-SfDocumentLine {
        <#
            The lines of $Text that this test reads: Line and LineText. With
            -Marker, only the lines from a line that starts with a marker to
            the next heading are read. A marker that starts with '|' is a row
            of a table: only that one line is read, because the next rows can
            link a closed item as the source of a fact. A marker that is not
            there exactly one time throws.
        #>
        param([string]$Text, [string[]]$Marker = @())
        $lines = $Text -split "`r?`n"
        foreach ($one in $Marker) {
            $times = @($lines | Where-Object { $_.StartsWith($one, [System.StringComparison]::Ordinal) }).Count
            if ($times -ne 1) { throw "The document has the line '$one' $times times. This test reads the open work from that line. Correct the line, or change the marker in tests/unit/DocumentState.Tests.ps1." }
        }
        $reading = $Marker.Count -eq 0
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $isRow = $false
            if ($Marker.Count) {
                $starts = @($Marker | Where-Object { $lines[$i].StartsWith($_, [System.StringComparison]::Ordinal) }).Count -gt 0
                if ($starts -and $lines[$i].StartsWith('|')) { $isRow = $true }
                elseif ($starts) { $reading = $true }
                elseif ($lines[$i] -match '^#{1,6}\s') { $reading = $false }
            }
            if ($reading -or $isRow) { [pscustomobject]@{ Line = $i + 1; LineText = $lines[$i] } }
        }
    }

    function Get-SfDocumentItemLink {
        <#
            Each markdown link to an item file of $Root/docs/backlog in the
            lines of Get-SfDocumentLine: Line, LineText, Label, Target and
            Path. $Folder is the folder of the document, from $Root.
        #>
        param([string]$Text, [string]$Root, [string]$Folder = '', [string[]]$Marker = @())
        $backlog = [System.IO.Path]::GetFullPath((Join-Path $Root 'docs/backlog'))
        $base = [System.IO.Path]::GetFullPath((Join-Path $Root $Folder))
        foreach ($row in @(Get-SfDocumentLine -Text $Text -Marker $Marker)) {
            foreach ($m in [regex]::Matches($row.LineText, '\[([^\[\]]*)\]\(\s*([^)\s]+)[^)]*\)')) {
                $target = $m.Groups[2].Value
                if ($target -match '^(?:[a-z]+:|#)') { continue }
                $full = [System.IO.Path]::GetFullPath((Join-Path $base ($target -split '#')[0]))
                if ([System.IO.Path]::GetDirectoryName($full) -cne $backlog) { continue }
                if ([System.IO.Path]::GetFileName($full) -ceq 'README.md') { continue }
                [pscustomobject]@{ Line = $row.Line; LineText = $row.LineText; Label = $m.Groups[1].Value; Target = $target; Path = $full }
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

    function Get-SfUnreadItemPath {
        <#
            One message for each item file that a line of Get-SfDocumentLine
            names and that Get-SfDocumentItemLink does not read: an HTML link,
            a link with its address on another line, a path with no link. Such
            an item would pass with no check. This also proves that the reader
            works on the real document, with no count that a closed item can
            change.
        #>
        param([string]$Text, [string]$Root, [string]$Document, [string]$Folder = '', [string[]]$Marker = @())
        $links = @(Get-SfDocumentItemLink -Text $Text -Root $Root -Folder $Folder -Marker $Marker)
        foreach ($row in @(Get-SfDocumentLine -Text $Text -Marker $Marker)) {
            $read = [System.Collections.Generic.List[string]]::new()
            foreach ($one in $links) { if ($one.Line -eq $row.Line) { $read.Add([System.IO.Path]::GetFileName($one.Path)) } }
            foreach ($m in [regex]::Matches($row.LineText, 'backlog/(sf-[A-Za-z0-9-]+\.md)')) {
                if ($read.Remove($m.Groups[1].Value)) { continue }
                "$Document line $($row.Line) names $($m.Value), and this test does not read it as a link, so it cannot check the state of the item. Write it on one line as a markdown link: [Coming](<path of the item file>)."
            }
        }
    }

    function Get-SfWorkflowPermission {
        <#
            Each "<name>: <level>" of the top permissions block of a workflow
            text, sorted. Comments and blank lines are not entries, and do not
            end the block. A block in a form that this function does not read
            throws: a part of the list is not the list (CLAUDE.md hard rule 13).
        #>
        param([string]$Text)
        $found = [System.Collections.Generic.List[string]]::new()
        $inBlock = $false
        foreach ($line in ($Text -split "`r?`n")) {
            $code = $line -replace '(^|\s)#.*$', ''
            if (-not $code.Trim()) { continue }
            if (-not $inBlock) {
                if ($code -notmatch '^permissions:(.*)$') { continue }
                if ($Matches[1].Trim()) { throw "The permissions are Not known: this test does not read '$line'. Write one permission on each line, or teach Get-SfWorkflowPermission the form." }
                $inBlock = $true
                continue
            }
            if ($code -notmatch '^\s') { break }
            if ($code -cnotmatch '^\s+([a-z-]+):\s*([a-z]+)\s*$') { throw "The permissions are Not known: this test does not read '$line'. Write it as 'name: level', or teach Get-SfWorkflowPermission the form." }
            $found.Add("$($Matches[1]): $($Matches[2])")
        }
        $found | Sort-Object
    }

    function Get-SfListDifference {
        <#
            One message for each difference between what the document names and
            what the code has. Should -Be on two lists prints the first 10
            entries, and the difference can come after them.
        #>
        param([string[]]$Named, [string[]]$Real, [string]$Place, [string]$Source)
        foreach ($one in $Real) { if ($one -cnotin $Named) { "$Place does not name '$one', and $Source has it. Add it." } }
        foreach ($one in @($Named | Select-Object -Unique)) {
            if ($one -cnotin $Real) { "$Place names '$one', and $Source does not have it. Remove it." }
            elseif (@($Named | Where-Object { $_ -ceq $one }).Count -gt 1) { "$Place names '$one' more than one time. Keep one." }
        }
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
        @(Get-SfStaleItemLink -Link $links -Document $Name) | Should -BeNullOrEmpty
    }

    It 'reads every item file that the document names: <Name>' -ForEach @(
        @{ Name = 'README.md' }, @{ Name = 'docs/user-guide.md' }, @{ Name = 'docs/agent-guide.md' }, @{ Name = 'docs/architecture.md' }
    ) {
        $doc = $script:documents | Where-Object { $_.Name -ceq $Name }
        $text = Get-SfDocumentText -Name $Name
        $text.Trim() | Should -Not -BeNullOrEmpty
        @(Get-SfUnreadItemPath -Text $text -Root $script:repoRoot -Document $Name -Folder $doc.Folder -Marker $doc.Marker) | Should -BeNullOrEmpty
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

    It 'names the path and the line that it does not read as a link: <What>' -ForEach @(
        @{ What = 'an HTML link'; Text = "One.`n<a href=`"docs/backlog/sf-done-1-b.md`">Coming</a>"; Line = 2 }
        @{ What = 'an address on another line'; Text = "[Coming](`ndocs/backlog/sf-done-1-b.md)"; Line = 2 }
        @{ What = 'a path beside a link to the same item'; Text = '[Coming](docs/backlog/sf-done-1-b.md), docs/backlog/sf-done-1-b.md'; Line = 1 }
        @{ What = 'a path beside a link to another item'; Text = '[Coming](docs/backlog/sf-open-1-a.md), docs/backlog/sf-done-1-b.md'; Line = 1 }
    ) {
        $said = @(Get-SfUnreadItemPath -Text $Text -Root $script:plantRoot -Document 'README.md')
        $said.Count | Should -Be 1
        $said[0] | Should -BeLike "README.md line $Line names backlog/sf-done-1-b.md,*Write it on one line as a markdown link*"
    }

    It 'says nothing about a path that it reads, or that is outside the markers' {
        @(Get-SfUnreadItemPath -Text '[a](docs/backlog/sf-done-1-b.md), [b](docs/backlog/sf-done-1-b.md)' -Root $script:plantRoot -Document 'x') | Should -BeNullOrEmpty
        @(Get-SfUnreadItemPath -Text "docs/backlog/sf-done-1-b.md`n## Last`nNothing." -Root $script:plantRoot -Document 'x' -Marker '## Last') | Should -BeNullOrEmpty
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

    It 'with a marker of a table row, reads that row only' {
        $text = @(
            '| Folder | What it holds |'
            '|---|---|'
            '| `A/` | Before: [before](docs/backlog/sf-done-1-b.md) |'
            '| `B/` | Not run yet: [row](docs/backlog/sf-done-1-b.md) |'
            '| `C/` | A source: [next](docs/backlog/sf-done-1-b.md), docs/backlog/sf-done-1-b.md |'
            ''
            'A source after the table: [after](docs/backlog/sf-done-1-b.md).'
        ) -join "`n"
        $said = @(Get-SfPlantedProblem -Text $text -Marker '| `B/` |')
        $said.Count | Should -Be 1
        $said[0] | Should -BeLike 'README.md line 4,*SF-DONE-1 is DONE*'
        @(Get-SfUnreadItemPath -Text $text -Root $script:plantRoot -Document 'x' -Marker '| `B/` |') | Should -BeNullOrEmpty

        $open = $text.Replace('[row](docs/backlog/sf-done-1-b.md)', '[row](docs/backlog/sf-open-1-a.md)')
        @(Get-SfPlantedProblem -Text $open -Marker '| `B/` |') | Should -BeNullOrEmpty
    }

    It 'a marker of a table row does not end the list that it is in' {
        $text = @(
            '**Open:**'
            '| `B/` | x |'
            '| `C/` | [y](docs/backlog/sf-done-1-b.md) |'
            '## Next'
            '[z](docs/backlog/sf-done-1-b.md)'
        ) -join "`n"
        @(Get-SfDocumentItemLink -Text $text -Root $script:plantRoot -Marker '**Open:**', '| `B/` |' | ForEach-Object Label) | Should -Be @('y')
    }

    It 'stops when a marker is not there one time: <What>' -ForEach @(
        @{ What = 'no marker'; Text = '# T' }
        @{ What = 'two markers'; Text = "## Last`n## Last" }
    ) {
        { Get-SfDocumentItemLink -Text $Text -Root $script:plantRoot -Marker '## Last' } | Should -Throw '*This test reads the open work from that line*'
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
        $exported.Count | Should -BeGreaterThan 0
        @(Get-SfListDifference -Named $named -Real $exported -Place 'The row of Public/ in section 3.1 of docs/architecture.md' -Source 'the module manifest') | Should -BeNullOrEmpty
    }

    It 'names each schema, and no other, in the table of section 3.11' {
        $section = [regex]::Match($script:arch, '(?ms)^### 3\.11 .*?(?=^### )').Value
        $named = @([regex]::Matches($section, '(?m)^\| `([a-z0-9-]+)` \|') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'schemas') -Filter '*.schema.json' -File | ForEach-Object { $_.Name -replace '\.schema\.json$', '' } | Sort-Object)
        $files.Count | Should -BeGreaterThan 0
        @(Get-SfListDifference -Named $named -Real $files -Place 'The table in section 3.11 of docs/architecture.md' -Source 'the schemas folder') | Should -BeNullOrEmpty
    }

    It 'says the permissions that the coordinator workflow has' {
        $template = Get-SfDocumentText -Name 'src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml'
        $real = @(Get-SfWorkflowPermission -Text $template)
        $real.Count | Should -BeGreaterThan 0
        $sentence = [regex]::Match($script:arch, '\*\*The coordinator workflow\*\* has (.+?), and nothing else\.')
        $sentence.Success | Should -BeTrue
        $said = @([regex]::Matches($sentence.Groups[1].Value, '`([a-z-]+: [a-z]+)`') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
        @(Get-SfListDifference -Named $said -Real $real -Place 'The sentence about the coordinator workflow in section 5 of docs/architecture.md' -Source 'factory-coordinator.yml') | Should -BeNullOrEmpty
    }

    It 'prints only the difference of two lists' {
        $real = @(1..20 | ForEach-Object { "name-$_" })
        $said = @(Get-SfListDifference -Named (@($real | Where-Object { $_ -cne 'name-17' }) + 'name-3' + 'other') -Real $real -Place 'The row' -Source 'the code')
        $said | Should -Be @(
            "The row does not name 'name-17', and the code has it. Add it."
            "The row names 'name-3' more than one time. Keep one."
            "The row names 'other', and the code does not have it. Remove it."
        )
        @(Get-SfListDifference -Named $real -Real $real -Place 'The row' -Source 'the code') | Should -BeNullOrEmpty
    }

    It 'reads the whole permissions block of a planted workflow: <What>' -ForEach @(
        @{ What = 'no comment'; Block = "permissions:`n  issues: write`n  contents: read`n" }
        @{ What = 'a comment after a permission'; Block = "permissions:`n  issues: write # for the labels`n  contents: read`n" }
        @{ What = 'a comment line'; Block = "permissions:`n  issues: write`n  # The next one reads.`n  contents: read`n" }
        @{ What = 'a comment line at the left edge'; Block = "permissions:`n  issues: write`n# The next one reads.`n  contents: read`n" }
        @{ What = 'a blank line'; Block = "permissions:`n  issues: write`n`n  contents: read`n" }
        @{ What = 'a comment after the key'; Block = "permissions: # least`n  issues: write`n  contents: read`n" }
        @{ What = 'CRLF line ends'; Block = "permissions:`r`n  issues: write`r`n  contents: read`r`n" }
    ) {
        Get-SfWorkflowPermission -Text "on: push`n${Block}`njobs:`n  a: b`n" | Should -Be @('contents: read', 'issues: write')
    }

    It 'stops on a permissions block that it does not read: <What>' -ForEach @(
        @{ What = 'one word for all'; Block = 'permissions: read-all' }
        @{ What = 'a level that is not a plain word'; Block = "permissions:`n  issues: write`n  contents: 'read'" }
    ) {
        { Get-SfWorkflowPermission -Text "on: push`n$Block`njobs:`n  a: b`n" } | Should -Throw '*permissions are Not known*'
    }

    It 'reads no permission in a workflow with no permissions block' {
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
