#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# The work item ledger: one file per item in docs/backlog, each with its state
# and, while it is open, one Open board line (CLAUDE.md hard rule 5,
# docs/backlog/README.md).
#
# In the target repository every item was once appended to one file at one
# anchor, and two open pull requests collided there six times in one day; then
# the board was a committed table, and collided five times in one day. Two
# files that are never the same file cannot conflict, so each item is a file
# and each board row lives in its item. These tests are the enforcement:
# without them the old habit returns on the first busy day.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:entryDir = Join-Path $script:repoRoot 'docs' 'backlog'
    $script:boardTool = Join-Path $script:repoRoot 'tools' 'Update-SfBoard.ps1'
    . $script:boardTool
    $script:openSections = @(Get-SfBoardSection | Where-Object { $_ -ne 'Closed since this list was last checked' })
    $script:idPattern = '[A-Z][A-Z0-9-]*[0-9]'

    function Get-SfItem {
        param([string]$Dir)
        foreach ($f in @(Get-ChildItem -LiteralPath $Dir -Filter '*.md' -File | Where-Object Name -ne 'README.md' | Sort-Object Name)) {
            $text = [System.IO.File]::ReadAllText($f.FullName) -replace "`r`n", "`n"
            $first = ($text -split "`n")[0]
            $id = [regex]::Match($first, "^# (?<id>$script:idPattern): \S").Groups['id'].Value
            $state = [regex]::Match($text, '(?m)^\*\*(?<s>OPEN|DONE \d{4}-\d{2}-\d{2}|PARKED|DECIDED)\.\*\*').Groups['s'].Value
            [pscustomobject]@{
                File  = $f.Name
                Id    = $id
                State = $(if ($state -like 'DONE*') { 'DONE' } else { $state })
                Text  = $text
            }
        }
    }
    $script:items = @(Get-SfItem -Dir $script:entryDir)
    $script:rows = @(Get-SfBoardRow -Root $script:repoRoot)
}

Describe 'the ledger: every item is a file that names itself and its state' {

    It 'finds items to check, so this cannot pass by reading nothing' {
        $script:items.Count | Should -BeGreaterOrEqual 10
    }

    It 'the README says why there is one file per item and no index' {
        $readme = [System.IO.File]::ReadAllText((Join-Path $script:entryDir 'README.md'))
        $readme | Should -Match '(?i)One file per work item'
        $readme | Should -Match '(?i)cannot conflict'
        $readme | Should -Match '(?i)no generated index'
        Test-Path (Join-Path $script:entryDir 'index.md') | Should -BeFalse
    }

    It 'every item starts "# ITEM-ID: <sentence>"' {
        @($script:items | Where-Object { -not $_.Id } | ForEach-Object File) | Should -BeNullOrEmpty
    }

    It 'every item says its state: OPEN, DONE <date>, PARKED or DECIDED' {
        @($script:items | Where-Object { -not $_.State } | ForEach-Object File) | Should -BeNullOrEmpty
    }

    It 'every file is named after its item, in lower case' {
        @($script:items | Where-Object { $_.Id -and -not $_.File.StartsWith($_.Id.ToLowerInvariant() + '-') } | ForEach-Object File) | Should -BeNullOrEmpty
    }

    It 'no two items share a name' {
        $twice = @($script:items | Where-Object Id | Group-Object Id | Where-Object Count -gt 1 | ForEach-Object Name)
        $twice | Should -BeNullOrEmpty -Because 'an item name points at one item'
    }

    It 'every OPEN item says what it must prove' {
        @($script:items | Where-Object { $_.State -eq 'OPEN' -and $_.Text -notmatch '(?m)^## What it must prove\s*$' } | ForEach-Object File) | Should -BeNullOrEmpty
    }

    It 'every DONE item has its Done section' {
        @($script:items | Where-Object { $_.State -eq 'DONE' -and $_.Text -notmatch '(?m)^## Done \(\d{4}-\d{2}-\d{2}\)\s*$' } | ForEach-Object File) | Should -BeNullOrEmpty
    }
}

Describe 'the ledger: the Open board lines' {

    It 'every board line is well formed and names a section the board knows' {
        @($script:rows | Where-Object Problem | ForEach-Object { "$($_.File):$($_.Line) $($_.Problem)" }) | Should -BeNullOrEmpty
    }

    It 'the board tool builds the board and exits 0' {
        & $script:boardTool -Root $script:repoRoot -Check
        $LASTEXITCODE | Should -Be 0 -Because 'run ./tools/Update-SfBoard.ps1 to see the problem'
    }

    It 'every board line labels its own item' {
        $wrong = foreach ($r in $script:rows) {
            $item = $script:items | Where-Object File -eq $r.File
            if ($item.Id -ne $r.Label) { "$($r.File) labels $($r.Label), not $($item.Id)" }
        }
        @($wrong) | Should -BeNullOrEmpty
    }

    It 'no two board lines share a label' {
        @($script:rows | Group-Object Label | Where-Object Count -gt 1 | ForEach-Object Name) | Should -BeNullOrEmpty
    }

    It 'every OPEN or PARKED item is on the board in an open section' {
        $missing = foreach ($i in @($script:items | Where-Object { $_.State -in 'OPEN', 'PARKED' })) {
            if (-not ($script:rows | Where-Object { $_.File -eq $i.File -and $_.Section -in $script:openSections })) { $i.File }
        }
        @($missing) | Should -BeNullOrEmpty -Because 'an open item nobody can find on the board is forgotten'
    }

    It 'no DONE item sits in an open section' {
        $stale = foreach ($i in @($script:items | Where-Object State -eq 'DONE')) {
            if ($script:rows | Where-Object { $_.File -eq $i.File -and $_.Section -in $script:openSections }) { $i.File }
        }
        @($stale) | Should -BeNullOrEmpty
    }

    It 'the board tool writes no file' {
        $before = @(Get-ChildItem -LiteralPath $script:repoRoot -Recurse -File -Force | Where-Object FullName -notmatch '[\\/]\.git[\\/]' |
                ForEach-Object { '{0}|{1}' -f $_.FullName, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash })
        & $script:boardTool -Root $script:repoRoot | Out-Null
        $after = @(Get-ChildItem -LiteralPath $script:repoRoot -Recurse -File -Force | Where-Object FullName -notmatch '[\\/]\.git[\\/]' |
                ForEach-Object { '{0}|{1}' -f $_.FullName, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash })
        Compare-Object $before $after | Should -BeNullOrEmpty -Because 'the board is shown, never stored'
    }
}

Describe 'the board tool refuses a malformed line' {

    It 'refuses <What>' -ForEach @(
        @{ What = 'an unknown section'; Line = '> **Open board** | Somewhere else | 1 | **SF-X-1** | **Text** |' }
        @{ What = 'an order that is not a number'; Line = '> **Open board** | Open work | first | **SF-X-1** | **Text** |' }
        @{ What = 'a label that is not bold'; Line = '> **Open board** | Open work | 1 | SF-X-1 | **Text** |' }
        @{ What = 'a missing field'; Line = '> **Open board** | Open work | **SF-X-1** | **Text** |' }
    ) {
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $dir = Join-Path $root 'docs' 'backlog'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'sf-x-1-thing.md'), "# SF-X-1: a thing`n`n**OPEN.**`n`n$Line`n")
        @(Get-SfBoardRow -Root $root | Where-Object Problem).Count | Should -Be 1 -Because "$What is not a board line the board can read"
        & $script:boardTool -Root $root -Check
        $LASTEXITCODE | Should -Be 1
    }

    It 'does not read a line inside a fenced example' {
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $dir = Join-Path $root 'docs' 'backlog'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $fence = '```'
        [System.IO.File]::WriteAllText((Join-Path $dir 'sf-x-1-thing.md'), "# SF-X-1: a thing`n`n$fence`n> **Open board** | Nowhere | 1 | **SF-X-1** | **Text** |`n$fence`n")
        @(Get-SfBoardRow -Root $root).Count | Should -Be 0
    }
}
