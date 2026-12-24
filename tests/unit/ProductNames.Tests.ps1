#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PRODUCT-NAMES-1: CLAUDE.md hard rule 9 says real terms only, and a real
# term is the name the vendor writes now. Two vendors renamed a product the
# factory names (read 2026-11-29):
#   - Claude: "scheduled tasks, formerly routines", and "a cloud scheduled task,
#     formerly a routine" (https://code.claude.com/docs/en/routines.md).
#   - GitHub: "Copilot cloud agent (formerly known as Copilot coding agent)"
#     (https://github.blog/changelog/2026-04-01-research-plan-and-code-with-copilot-cloud-agent/).
#
# This gate fails on an old name in the documents the owner and the agents
# read as the factory's rules: the standing brief, the design, the owner
# actions, the user guide (SF-USER-GUIDE-1), the table of plans
# (SF-PLAN-TABLE-1), the architecture document
# (SF-ARCHITECTURE-DOC-1), the skills, the saved agents, the generated Copilot files and the
# app. An old name may stay in three places, by the owner-words skill:
#   - in brackets after the new name ("formerly ..."), once per document;
#   - in an identifier, a file name, a path, a label name or a JSON key
#     (`src/routines/`, routines-coordinator, copilot-coding-agent,
#     SF-ROUTINE-PROBES-1), and in a web address;
#   - in a code span.
#
# WHAT THIS DOES NOT READ: the code's own messages, the catalogue's display
# names, the schema descriptions, the tests and src/routines/README.md still
# say the old names. SF-PRODUCT-NAMES-2 changes them and widens this list.
# Dated records (docs/progress.md, docs/reviews/, docs/schema-changes.md,
# docs/backlog/) keep the name of their day.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    # Protected: a code span, a web address, an upper-case SF- item ID, and a
    # token where the old name follows _ / . (src/routines, code/routines) or
    # is followed by - _ / . and a letter or digit (routines-coordinator,
    # routines.md, sf-routine-probes-1). A hyphen IN FRONT alone does not
    # protect: "per-routine" is prose, and the review found the first matcher
    # let it through (SF-PRODUCT-NAMES-1 review, note 1).
    $script:protect = '(`[^`\r\n]*`|https?://[^\s)>\]]+|SF-[A-Z0-9-]+|[A-Za-z0-9_/.-]*[_/.][Rr]outines?[A-Za-z0-9_/.-]*|[A-Za-z0-9_/.-]*[Rr]outines?[-_/.][A-Za-z0-9][A-Za-z0-9_/.-]*)'
    $script:oldNames = @(
        '(?i)(?<![A-Za-z])routines?(?![A-Za-z])',
        '(?i)(?<![A-Za-z])Copilot\s+coding\s+agent(?![A-Za-z])'
    )
    # Only the old name straight after "formerly" is allowed ("formerly a
    # routine", "formerly known as Copilot coding agent"). A "formerly" a few
    # words before must not let a second old name through (review, note 2).
    $script:formerly = '(?i)formerly(\s+known\s+as)?(\s+an?)?\s+$'

    function Find-SfOldProductName {
        <#
            Each old name in each file, as 'path:line name', outside the
            protected spans. A match is allowed only straight after
            "formerly".
        #>
        param([Parameter(Mandatory)][object[]]$Files)
        foreach ($f in $Files) {
            # Blank each protected span with spaces of the same length, so
            # positions (and line numbers) stay true.
            $text = [regex]::Replace($f.Text, $script:protect, { param($m) ' ' * $m.Value.Length })
            foreach ($pattern in $script:oldNames) {
                foreach ($m in [regex]::Matches($text, $pattern)) {
                    $start = [Math]::Max(0, $m.Index - 40)
                    $before = $text.Substring($start, $m.Index - $start)
                    if ($before -match $script:formerly) { continue }
                    $lineNo = ($text.Substring(0, $m.Index) -split "`n").Count
                    "$($f.Rel):$lineNo $($m.Value -replace '\s+', ' ')"
                }
            }
        }
    }

    $script:scanned = @(
        'CLAUDE.md', 'AGENTS.md', 'README.md', 'docs/design.md', 'docs/owner-actions.md', 'docs/user-guide.md', 'docs/plans.md', 'docs/architecture.md',
        '.github/copilot-instructions.md', '.github/skills/code-review/SKILL.md'
    )
    $script:scanned += @(& git -C $script:repoRoot ls-files -- '.claude/skills/*/SKILL.md' '.claude/agents/*.md' 'src/app/*')
    $script:files = @(
        $script:scanned | Sort-Object -Unique | ForEach-Object {
            $full = Join-Path $script:repoRoot $_
            if (Test-Path -LiteralPath $full -PathType Leaf) {
                [pscustomobject]@{ Rel = $_; Text = [System.IO.File]::ReadAllText($full) }
            }
        }
    )
}

Describe 'product names: the scan reads something' {

    It 'finds the documents to check' {
        # 8 named files, at least 10 skills, 3 saved agents and 2 app files.
        $script:files.Count | Should -BeGreaterThan 20
        @($script:files.Rel) | Should -Contain 'docs/design.md'
        @($script:files.Rel) | Should -Contain 'docs/user-guide.md'
        @($script:files.Rel) | Should -Contain 'docs/architecture.md'
        @($script:files.Rel) | Should -Contain '.claude/skills/owner-words/SKILL.md'
        @($script:files.Rel) | Should -Contain 'src/app/index.html'
    }

    It 'finds the old name in: <Text>' -ForEach @(
        @{ Text = 'The coordinator is a Claude Code routine.' }
        @{ Text = 'Routines are a research preview.' }
        @{ Text = 'Claude Code routines; fallback an Azure Functions app.' }
        @{ Text = 'assigning an issue starts the Copilot coding agent;' }
        @{ Text = "the target has the Copilot coding`n  agent in its assignees" }
        @{ Text = 'a routine''s comment keeps its login' }
        @{ Text = 'GitHub events have an hourly cap per-routine.' }
        @{ Text = 'cloud scheduled tasks (formerly routines) or a routine' }
        @{ Text = 'scheduled tasks, formerly a dashboard; the routine runs' }
    ) {
        @(Find-SfOldProductName -Files @([pscustomobject]@{ Rel = 'x.md'; Text = $Text })).Count | Should -Be 1
    }

    It 'leaves alone the allowed old name in: <Text>' -ForEach @(
        @{ Text = 'a cloud scheduled task (formerly a routine)' }
        @{ Text = 'scheduled tasks, formerly routines' }
        @{ Text = "the Copilot cloud agent (formerly Copilot coding`n  agent)" }
        @{ Text = 'The prompt is `src/routines/coordinator.prompt.md`.' }
        @{ Text = 'the entries routines-coordinator and copilot-coding-agent' }
        @{ Text = 'the probes (SF-ROUTINE-PROBES-1, SF-BOOTSTRAP-ROUTINE-1)' }
        @{ Text = '(https://code.claude.com/docs/en/routines.md, read 2026-11-29)' }
        @{ Text = 'Make it at claude.ai/code/routines or with the `/routines` command.' }
        @{ Text = 'routinely, a subroutine' }
        @{ Text = 'Copilot cloud agent (formerly known as Copilot coding agent)' }
        @{ Text = 'see sf-routine-probes-1 and the file routines.md' }
    ) {
        @(Find-SfOldProductName -Files @([pscustomobject]@{ Rel = 'x.md'; Text = $Text })) | Should -BeNullOrEmpty
    }

    It 'gives the line of the old name' {
        $found = @(Find-SfOldProductName -Files @([pscustomobject]@{ Rel = 'x.md'; Text = "one`ntwo`na routine here" }))
        $found | Should -Be @('x.md:3 routine')
    }
}

Describe 'product names: the documents' {

    It 'no document uses an old product name outside "formerly", an identifier or a web address' {
        @(Find-SfOldProductName -Files $script:files) -join '; ' | Should -BeNullOrEmpty -Because 'a vendor renamed the product; the owner-words skill holds the rule'
    }

    It 'each renamed document says the old name once, in brackets' -ForEach @(
        @{ Rel = 'CLAUDE.md'; Old = 'formerly routines' }
        @{ Rel = 'AGENTS.md'; Old = 'formerly routine' }
        @{ Rel = 'README.md'; Old = 'formerly routine' }
        @{ Rel = 'README.md'; Old = 'formerly Copilot coding agent' }
        @{ Rel = 'docs/design.md'; Old = 'formerly a routine' }
        @{ Rel = 'docs/design.md'; Old = 'formerly Copilot coding agent' }
        @{ Rel = 'docs/owner-actions.md'; Old = 'formerly routine' }
        @{ Rel = 'docs/owner-actions.md'; Old = 'formerly Copilot coding agent' }
        # SF-USER-GUIDE-1: the user guide names both renamed products.
        @{ Rel = 'docs/user-guide.md'; Old = 'formerly routine' }
        @{ Rel = 'docs/user-guide.md'; Old = 'formerly Copilot coding agent' }
        # SF-ARCHITECTURE-DOC-1: the architecture document names both too.
        @{ Rel = 'docs/architecture.md'; Old = 'formerly routine' }
        @{ Rel = 'docs/architecture.md'; Old = 'formerly Copilot coding agent' }
        @{ Rel = '.claude/skills/owner-words/SKILL.md'; Old = 'formerly routine' }
        @{ Rel = '.claude/skills/owner-words/SKILL.md'; Old = 'formerly Copilot coding agent' }
    ) {
        $text = ($script:files | Where-Object Rel -EQ $Rel).Text -replace '\s+', ' '
        $text | Should -BeLike "*($Old*"
    }
}

Describe 'product names: the registry keys keep the old names' {

    # The design (section 14.5) says the keys keep the old names, so a registry
    # written before the rename still reads. The catalogue the bootstrap copies
    # goes through the factory's own reader.
    It 'the reader accepts the catalogue, and the catalogue holds the key <Key>' -ForEach @(
        @{ Key = 'routines-coordinator' }
        @{ Key = 'copilot-coding-agent' }
    ) {
        $json = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))
        $read = InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        $read.Result | Should -Be 'ok' -Because $read.Reason
        @($read.Registry.workTypes.key) | Should -Contain $Key
    }
}
