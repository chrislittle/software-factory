#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PLAN-TABLE-1: docs/plans.md says which GitHub, Claude and GitHub Copilot
# plan each part of the factory needs. An owner reads it before the install,
# so a missing row or a cell with no source would send him to a wrong plan.
#
# What is checked here:
# - the table of the choices has exactly one row for each entry of the
#   work-type catalogue, with the role of that entry. The keys come from the
#   catalogue, never from a list in this file;
# - no row names a choice that the catalogue does not have;
# - each cell of each table names a documentation page with the date it was
#   read, or STARTS with "Not verified". Those words later in a cell excuse
#   nothing: "GitHub Enterprise only, and that is not verified" is a claim
#   with no source;
# - the design is never a source. A cell may link it only as a note, after
#   "Not verified";
# - the Claude cell and the GitHub Copilot cell say that the factory does not
#   use that product exactly when the catalogue's field `needs` does not name
#   it;
# - the README, the user guide and the design point to the table.
#
# WHAT THIS CANNOT CHECK: that a page says what the cell says. A person or a
# reviewer reads the page.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    function Read-SfRepoText { param([string]$Rel) [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $Rel)) }
    $script:plans = Read-SfRepoText 'docs/plans.md'
    $script:entries = @((Read-SfRepoText 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json' | ConvertFrom-Json).workTypes)

    function Get-SfPlanTable {
        <# Each Markdown table of the text: its heading, its column names and
           its rows. A row is an ordered table of column name to cell. #>
        param([string]$Text)
        $heading = ''
        $table = $null
        foreach ($line in ($Text -split '\r?\n')) {
            if ($line -match '^#{1,6}\s+(.+?)\s*$') { $heading = $Matches[1] }
            if ($line -notmatch '^\s*\|') {
                if ($table) { $table; $table = $null }
                continue
            }
            $cells = @($line.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
            if (-not $table) {
                $table = [pscustomobject]@{ Heading = $heading; Columns = $cells; Rows = [System.Collections.Generic.List[object]]::new() }
                continue
            }
            if ($line -match '^[\s|:-]+$') { continue }
            if ($cells.Count -ne $table.Columns.Count) { throw "This row has $($cells.Count) cells, and the table has $($table.Columns.Count) columns: $line" }
            $row = [ordered]@{}
            for ($i = 0; $i -lt $cells.Count; $i++) { $row[$table.Columns[$i]] = $cells[$i] }
            $table.Rows.Add($row)
        }
        if ($table) { $table }
    }

    function Get-SfPlanCellFault {
        <# Why a cell has no good source, or nothing when it has one. #>
        param([string]$Cell)
        $links = [regex]::Matches($Cell, '\[[^\]]+\]\((?<url>[^)\s]+)\)(?<read>, read (?<date>\d{4}-\d{2}-\d{2}))?')
        $open = $Cell -cmatch '^Not verified\b'
        $pages = 0
        foreach ($link in $links) {
            $url = $link.Groups['url'].Value
            if ($url -match '^design\.md#') {
                if (-not $open) { 'the design is no source: only a cell that starts with Not verified may link it' }
                continue
            }
            if (-not $link.Groups['read'].Success) { "no read date after $url"; continue }
            $day = [datetime]::MinValue
            if (-not [datetime]::TryParseExact($link.Groups['date'].Value, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture, 'None', [ref]$day)) { "no real date after $url"; continue }
            if ($day -gt [datetime]::UtcNow.AddDays(1)) { "a date in the future after $url"; continue }
            if ($url -match '^https://(docs\.github\.com|code\.claude\.com|platform\.claude\.com)/\S+') { $pages++ }
            else { "not a documentation page: $url" }
        }
        if ($pages -eq 0 -and -not $open) { 'no documentation page with a date, and it does not start with Not verified' }
    }

    $script:tables = @(Get-SfPlanTable $script:plans)
    $script:choices = @($script:tables | Where-Object { $_.Columns -ccontains 'Choice' })
    # The columns that name a row. Every other column is a plan cell.
    $script:nameColumns = @('Role', 'Choice', 'Part')
    function Get-SfRowKey { param($Row) if ($Row['Choice'] -cmatch '`([a-z0-9-]+)`') { $Matches[1] } }
}

Describe 'The plan table has a row for each choice of the catalogue' {
    It 'is one table with the role, the choice and the four plan columns' {
        $script:choices.Count | Should -Be 1
        $script:choices[0].Columns | Should -Be @('Role', 'Choice', 'Claude plan', 'GitHub Copilot plan', 'GitHub plan, public target', 'GitHub plan, private target')
    }

    It 'names each choice of the catalogue one time, and no other choice' {
        $script:entries.Count | Should -BeGreaterThan 0
        $keys = @($script:choices[0].Rows | ForEach-Object { $key = Get-SfRowKey $_; if ($key) { $key } else { "a row with no key: $($_['Choice'])" } })
        ($keys | Sort-Object) -join "`n" | Should -BeExactly (($script:entries.key | Sort-Object) -join "`n")
    }

    It 'gives each choice every role that the catalogue gives it' {
        foreach ($entry in $script:entries) {
            $row = @($script:choices[0].Rows | Where-Object { (Get-SfRowKey $_) -ceq $entry.key })[0]
            $said = @($row['Role'] -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() -replace ' ', '-' } | Sort-Object)
            $said -join ',' | Should -BeExactly ((@($entry.roles) | Sort-Object) -join ',') -Because $entry.key
        }
    }

    It 'says that the factory does not use a product exactly when the catalogue does not need it' {
        $seen = @{ claude = 0; copilot = 0; neither = 0 }
        foreach ($entry in $script:entries) {
            $row = @($script:choices[0].Rows | Where-Object { (Get-SfRowKey $_) -ceq $entry.key })[0]
            $claude = $entry.needs -ceq 'claude'
            $copilot = $entry.needs -clike 'copilot-*'
            $seen[$(if ($claude) { 'claude' } elseif ($copilot) { 'copilot' } else { 'neither' })]++
            ($row['Claude plan'] -cmatch '^Not verified\. The factory does not use Claude here\b') | Should -Be (-not $claude) -Because "the Claude cell of $($entry.key)"
            ($row['GitHub Copilot plan'] -cmatch '^Not verified\. The factory does not use GitHub Copilot here\b') | Should -Be (-not $copilot) -Because "the GitHub Copilot cell of $($entry.key)"
        }
        # Each kind is there, so the loop proved something about each.
        $seen.Values | ForEach-Object { $_ | Should -BeGreaterThan 0 }
    }
}

Describe 'Each cell has a source with a date, or starts with Not verified' {
    It 'finds the fault of a planted cell: <Cell>' -ForEach @(
        @{ Cell = 'GitHub Pro'; Want = 'no documentation page' }
        @{ Cell = ''; Want = 'no documentation page' }
        @{ Cell = 'GitHub Pro ([Plans](https://docs.github.com/en/x))'; Want = 'no read date' }
        @{ Cell = 'Not verified. GitHub Pro ([Plans](https://docs.github.com/en/x))'; Want = 'no read date' }
        @{ Cell = 'GitHub Pro ([Plans](https://docs.github.com/en/x), read 2026-13-40)'; Want = 'no real date' }
        @{ Cell = 'GitHub Pro ([Plans](https://docs.github.com/en/x), read 2999-01-01)'; Want = 'in the future' }
        @{ Cell = 'GitHub Pro ([a blog](https://example.com/x), read 2026-12-24)'; Want = 'not a documentation page' }
        @{ Cell = 'GitHub Pro ([the design](design.md#7-work-types), read 2026-12-24)'; Want = 'the design is no source' }
        @{ Cell = 'None. GitHub Free gives every feature to a private repository ([the design](design.md#7-work-types))'; Want = 'the design is no source' }
        @{ Cell = 'None'; Want = 'no documentation page' }
        @{ Cell = 'GitHub Enterprise only, and that is not verified'; Want = 'no documentation page' }
        @{ Cell = 'GitHub Enterprise only. Not verified'; Want = 'no documentation page' }
    ) {
        (@(Get-SfPlanCellFault $Cell) -join '; ') | Should -Match $Want
    }

    It 'takes a good cell: <Cell>' -ForEach @(
        @{ Cell = 'GitHub Pro ([Plans](https://docs.github.com/en/x), read 2026-11-29)' }
        @{ Cell = 'Not verified. The factory does not use Claude here ([the design](design.md#7-work-types))' }
        @{ Cell = 'Not verified' }
    ) {
        @(Get-SfPlanCellFault $Cell).Count | Should -Be 0
    }

    It 'finds no fault in any plan cell of any table' {
        $read = 0
        $faults = foreach ($table in $script:tables) {
            foreach ($row in $table.Rows) {
                $name = $row[@($script:nameColumns | Where-Object { $table.Columns -ccontains $_ })[-1]]
                foreach ($column in @($table.Columns | Where-Object { $script:nameColumns -cnotcontains $_ })) {
                    $read++
                    foreach ($fault in @(Get-SfPlanCellFault $row[$column])) { "$name, $($column): $fault" }
                }
            }
        }
        $read | Should -BeGreaterThan ($script:entries.Count * 4)
        @($faults) -join "`n" | Should -BeNullOrEmpty
    }

    It 'has a public and a private cell for each GitHub feature' {
        $features = @($script:tables | Where-Object { $_.Columns -ccontains 'Part' -and $_.Heading -match 'GitHub feature' })
        $features.Count | Should -Be 1
        $features[0].Columns | Should -Be @('Part', 'GitHub plan, public target', 'GitHub plan, private target')
        $names = @($features[0].Rows | ForEach-Object { $_['Part'] })
        $wants = '^Issues, labels and pull requests$', 'ruleset or branch protection', '^An environment secret', '^GitHub Actions minutes', '^A GitHub App that you make$', '^The merge queue$'
        $names.Count | Should -Be $wants.Count
        foreach ($want in $wants) { @($names -match $want).Count | Should -Be 1 -Because $want }
    }

    It 'has a row for each home of the control panel' {
        $panel = @($script:tables | Where-Object { $_.Heading -ceq 'The control panel' })
        $panel.Count | Should -Be 1
        @($panel[0].Rows | ForEach-Object { $_['Part'] }) | Should -Be @('The page on your PC (`Start-SfApp`)', 'The Claude artifact')
    }

    It 'says that nothing checks the merge queue' {
        # The first text said that the factory keeps it off. No code does.
        $row = @($script:tables.Rows | Where-Object { $_['Part'] -ceq 'The merge queue' })[0]
        foreach ($column in 'GitHub plan, public target', 'GitHub plan, private target') { $row[$column] | Should -Match 'Keep it off: nothing checks this yet' }
    }

    It 'links only to headings of the design that exist' {
        $slugs = @([regex]::Matches((Read-SfRepoText 'docs/design.md'), '(?m)^#{1,6}\s+(.+?)\s*$') | ForEach-Object { (($_.Groups[1].Value.ToLowerInvariant() -replace '[^\w\- ]', '') -replace ' ', '-') })
        $wanted = @([regex]::Matches($script:plans, '\(design\.md#([^)]+)\)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $wanted.Count | Should -BeGreaterThan 0
        foreach ($slug in $wanted) { $slugs | Should -Contain $slug }
    }
}

Describe 'An owner finds the table before the install' {
    It 'the "<Heading>" section of <File> links it' -ForEach @(
        @{ File = 'README.md'; Heading = '### What you need'; Link = 'docs/plans.md' }
        @{ File = 'README.md'; Heading = '## Documentation map'; Link = 'docs/plans.md' }
        @{ File = 'docs/user-guide.md'; Heading = '# Software Factory user guide'; Link = 'plans.md' }
        @{ File = 'docs/design.md'; Heading = '## 3a. Roles and the tools that can fill them'; Link = 'plans.md' }
    ) {
        $lines = (Read-SfRepoText $File) -split '\r?\n'
        $start = [array]::IndexOf($lines, $Heading)
        $start | Should -BeGreaterOrEqual 0
        $body = foreach ($line in $lines[($start + 1)..($lines.Count - 1)]) { if ($line -match '^#{1,6}\s') { break }; $line }
        ($body -join "`n") | Should -Match ('\]\(' + [regex]::Escape($Link) + '\)')
    }
}
