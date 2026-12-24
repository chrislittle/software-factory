#Requires -Version 7
<#
.SYNOPSIS
    Writes .github/copilot-instructions.md and .github/skills/code-review/SKILL.md
    from the rule sources.
.DESCRIPTION
    The rules live in CLAUDE.md, AGENTS.md and the skills in .claude/skills.
    Claude Code does not read .github/copilot-instructions.md, so no rule may
    live only there. This file is therefore GENERATED, from:

      - the block between the copilot-essentials markers in CLAUDE.md (the rules
        every task needs);
      - the title of each numbered hard rule in CLAUDE.md, and its summary,
        written beside it as <!-- copilot-rule: ... -->;
      - the name and description of every skill, so a reader of this one file
        sees which skill holds which area.

    The essentials are written out in full, so a reader that follows no link
    has them.

    It also writes .github/skills/code-review/SKILL.md, a copy of
    .claude/skills/review-rules/SKILL.md named code-review, for Copilot code
    review. Claude Code does not read .github/skills, so the copy does not hide
    Claude Code's own /code-review.

    Three facts about Copilot are NOT VERIFIED (2026-12-24: the cloud session
    could not open docs.github.com). SF-COPILOT-FACTS-1 is the item for them:
      - Copilot reads the skills in .claude/skills;
      - Copilot code review reads a skill folder named code-review;
      - Copilot follows no link in its instructions.
    .github/copilot-instructions.md needs none of the three to be true: each
    rule that every task needs is written out in it.
    .github/skills/code-review/SKILL.md needs the second one: if it is false,
    that copy has no reader.

    Run it after you change the essentials block, a hard rule's title or
    summary, a skill's name or description, or the review-rules skill.
    tests/unit/CopilotInstructions.Tests.ps1 fails when a committed file
    differs from what this script writes.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Root = (Join-Path $PSScriptRoot '..'),
    [string]$OutPath,
    [string]$ReviewSkillOutPath
)

$ErrorActionPreference = 'Stop'

function Get-SfSkillFrontMatter {
    <#
        Reads the front matter of one SKILL.md: the lines between the first two
        '---' lines, as name: value pairs on one line each.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $lines = [System.IO.File]::ReadAllLines($Path)
    if ($lines.Count -lt 3 -or $lines[0] -ne '---') { throw "$Path has no front matter" }
    $end = [Array]::IndexOf($lines, '---', 1)
    if ($end -lt 0) { throw "$Path has no end to its front matter" }
    $fields = [ordered]@{}
    foreach ($line in $lines[1..($end - 1)]) {
        $m = [regex]::Match($line, '^(?<key>[a-z][a-z-]*):\s*(?<value>.*)$')
        if (-not $m.Success) { throw "$Path has a front matter line that is not 'key: value': $line" }
        $fields[$m.Groups['key'].Value] = $m.Groups['value'].Value.Trim()
    }
    [pscustomobject]$fields
}

function Get-SfCopilotInstructions {
    <#
        Returns the text of .github/copilot-instructions.md for the repository
        at $Root.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root)

    $claude = [System.IO.File]::ReadAllText((Join-Path $Root 'CLAUDE.md')) -replace "`r`n", "`n"

    $start = '<!-- copilot-essentials:start -->'
    $end = '<!-- copilot-essentials:end -->'
    $block = [regex]::Match($claude, [regex]::Escape($start) + '(?<body>.*?)' + [regex]::Escape($end), 'Singleline')
    if (-not $block.Success) { throw "CLAUDE.md has no block between $start and $end" }
    # The block's own heading is replaced by the heading written below.
    $essentials = ($block.Groups['body'].Value -replace '(?m)^##\s.*\n', '').Trim()
    if (-not $essentials) { throw 'The copilot-essentials block in CLAUDE.md is empty' }

    $hard = [regex]::Match($claude, '(?ms)^## Hard rules\s*$(?<body>.*?)^## ')
    if (-not $hard.Success) { throw 'CLAUDE.md has no "## Hard rules" section' }
    # Each rule as its title and its summary, the summary written by hand in
    # CLAUDE.md as <!-- copilot-rule: ... --> on the rule's first line. A
    # summary picked by position loses the instruction, so none is picked: a
    # rule with no summary stops the tool.
    $rules = @([regex]::Matches($hard.Groups['body'].Value, '(?ms)^(?<n>\d+)\.\s+(?<text>.+?)(?=^\d+\.\s|\z)') |
        ForEach-Object {
            $n = $_.Groups['n'].Value
            $text = ($_.Groups['text'].Value -replace '\s+', ' ').Trim()
            $title = [regex]::Match($text, '^\*\*(?<t>.+?)\*\*').Groups['t'].Value.Trim().TrimEnd('.')
            if (-not $title) { throw "Hard rule $n has no bold title" }
            $summary = [regex]::Match($text, '<!--\s*copilot-rule:\s*(?<s>.+?)\s*-->')
            if (-not $summary.Success) { throw "Hard rule $n in CLAUDE.md has no <!-- copilot-rule: ... --> summary" }
            '{0}. {1}: {2}' -f $n, $title, $summary.Groups['s'].Value
        })
    if ($rules.Count -eq 0) { throw 'CLAUDE.md lists no numbered hard rule' }

    $skillRoot = Join-Path $Root '.claude' 'skills'
    $skills = @(Get-ChildItem -LiteralPath $skillRoot -Directory | Sort-Object Name | ForEach-Object {
            $file = Join-Path $_.FullName 'SKILL.md'
            if (-not (Test-Path -LiteralPath $file)) { throw "$($_.Name) has no SKILL.md" }
            $fm = Get-SfSkillFrontMatter -Path $file
            if ($fm.name -ne $_.Name) { throw "$file names itself '$($fm.name)', not its folder '$($_.Name)'" }
            if (-not $fm.description) { throw "$file has no description" }
            '- **{0}** (`.claude/skills/{0}/SKILL.md`): {1}' -f $fm.name, $fm.description
        })
    if ($skills.Count -eq 0) { throw "No skill in $skillRoot" }

    $out = @(
        '<!-- Generated by tools/Update-SfCopilotInstructions.ps1 from CLAUDE.md and .claude/skills. Do not edit this file: change those and run the tool. -->'
        ''
        '# Instructions for GitHub Copilot and other assistants'
        ''
        'The rules of this repository are in CLAUDE.md (the hard rules), AGENTS.md (how work is claimed, branched, tested, reviewed and merged), docs/design.md (the design, authoritative) and the skills in `.claude/skills/` (one area each). Read them before you change anything. The rules every task needs are also written out below.'
        ''
        '## Every task'
        ''
        $essentials
        ''
        '## The hard rules (the full text of each is in CLAUDE.md)'
        ''
        $rules
        ''
        '## Skills'
        ''
        'Load each skill whose area your change touches.'
        ''
        $skills
    )
    ($out -join "`n") + "`n"
}

function Get-SfCopilotReviewSkill {
    <#
        Returns the text of .github/skills/code-review/SKILL.md: the
        review-rules skill with the name code-review and a line that says the
        file is generated. The front matter stays first, as a skill needs.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root)

    $source = Join-Path $Root '.claude' 'skills' 'review-rules' 'SKILL.md'
    if (-not (Test-Path -LiteralPath $source)) { throw "There is no review-rules skill at $source" }
    $fm = Get-SfSkillFrontMatter -Path $source
    if ($fm.name -ne 'review-rules') { throw "$source names itself '$($fm.name)', not review-rules" }
    $lines = [System.IO.File]::ReadAllLines($source)
    $end = [Array]::IndexOf($lines, '---', 1)
    $body = ($lines[($end + 1)..($lines.Count - 1)] -join "`n").Trim()
    (@(
        '---'
        'name: code-review'
        "description: $($fm.description)"
        '---'
        ''
        '<!-- Generated by tools/Update-SfCopilotInstructions.ps1 from .claude/skills/review-rules/SKILL.md. Do not edit this file: edit .claude/skills/review-rules/SKILL.md and run the tool. -->'
        ''
        $body
    ) -join "`n") + "`n"
}

function Write-SfGeneratedFile([string]$Path, [string]$Text, [string]$What) {
    $before = if (Test-Path -LiteralPath $Path) { [System.IO.File]::ReadAllText($Path) } else { $null }
    if ($before -eq $Text) { Write-Host "The $What is already in step with its sources."; return }
    if ($PSCmdlet.ShouldProcess($Path, "write the $What")) {
        $dir = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [System.IO.File]::WriteAllText($Path, $Text)
        Write-Host "Wrote $Path"
    }
}

# Dot-sourced by the tests for its functions: write nothing then.
if ($MyInvocation.InvocationName -eq '.') { return }

$Root = [System.IO.Path]::GetFullPath($Root)
if (-not $OutPath) { $OutPath = Join-Path $Root '.github' 'copilot-instructions.md' }
if (-not $ReviewSkillOutPath) { $ReviewSkillOutPath = Join-Path $Root '.github' 'skills' 'code-review' 'SKILL.md' }
Write-SfGeneratedFile -Path $OutPath -Text (Get-SfCopilotInstructions -Root $Root) -What 'Copilot instructions'
Write-SfGeneratedFile -Path $ReviewSkillOutPath -Text (Get-SfCopilotReviewSkill -Root $Root) -What 'Copilot code-review skill'
