#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Every agent rule lives where Claude Code AND GitHub Copilot both read it -
# CLAUDE.md, AGENTS.md and .claude/skills - and .github/copilot-instructions.md
# is generated from those, never edited (AGENTS.md section 0). This holds the
# generated files to their sources, and the sources to the shape the generator
# reads.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:tool = Join-Path $script:repoRoot 'tools' 'Update-SfCopilotInstructions.ps1'
    $script:skillRoot = Join-Path $script:repoRoot '.claude' 'skills'
    $script:claudeText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'CLAUDE.md')) -replace "`r`n", "`n"
    $script:copilot = Join-Path $script:repoRoot '.github' 'copilot-instructions.md'

    # Writes a small repository for the generator into TestDrive.
    function New-CopilotFixture {
        param([string]$Claude, [hashtable]$Skills)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $root '.github') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $root 'CLAUDE.md'), $Claude)
        foreach ($name in $Skills.Keys) {
            $dir = Join-Path $root '.claude' 'skills' $name
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $dir 'SKILL.md'), $Skills[$name])
        }
        $root
    }
    $script:goodClaude = "# Brief`n`n<!-- copilot-essentials:start -->`n## Every task`n`n- Rule alpha says one thing.`n<!-- copilot-essentials:end -->`n`n## Hard rules`n`n1. **First rule.** Text. <!-- copilot-rule: Do the first thing. -->`n2. **Second rule** more text. <!-- copilot-rule: Never do the second thing. -->`n   A second line.`n`n## Layout`n"
    $script:goodSkill = "---`nname: review-rules`ndescription: The checks of a review. Use when you review.`n---`n`n# Review`n"
}

Describe 'the generated Copilot files match their sources' {

    It 'the committed copilot-instructions.md is what the tool writes (run tools/Update-SfCopilotInstructions.ps1)' {
        $out = Join-Path $TestDrive 'copilot-instructions.md'
        $review = Join-Path $TestDrive 'code-review-SKILL.md'
        & $script:tool -Root $script:repoRoot -OutPath $out -ReviewSkillOutPath $review | Out-Null
        [System.IO.File]::ReadAllText($script:copilot) | Should -BeExactly ([System.IO.File]::ReadAllText($out)) -Because 'run tools/Update-SfCopilotInstructions.ps1 and commit the result'
    }

    It 'the committed code-review skill is the generated copy of review-rules' {
        $out = Join-Path $TestDrive 'copilot-instructions-2.md'
        $review = Join-Path $TestDrive 'code-review-SKILL-2.md'
        & $script:tool -Root $script:repoRoot -OutPath $out -ReviewSkillOutPath $review | Out-Null
        $committed = Join-Path $script:repoRoot '.github' 'skills' 'code-review' 'SKILL.md'
        [System.IO.File]::ReadAllText($committed) | Should -BeExactly ([System.IO.File]::ReadAllText($review)) -Because 'edit .claude/skills/review-rules/SKILL.md, then run the tool'
        [System.IO.File]::ReadAllLines($committed)[0..1] | Should -Be @('---', 'name: code-review')
    }
}

Describe 'CLAUDE.md has the shape the generator reads' {

    It 'every hard rule has its own copilot-rule summary, and the file names each rule' {
        $titles = @([regex]::Matches($script:claudeText, '(?m)^(\d+)\.\s+\*\*(?<t>.+?)\*\*') | ForEach-Object { $_.Groups['t'].Value.Trim().TrimEnd('.') })
        $titles.Count | Should -BeGreaterOrEqual 10 -Because 'CLAUDE.md lists the hard rules'
        @([regex]::Matches($script:claudeText, '<!-- copilot-rule: ')).Count | Should -Be $titles.Count
        $text = [System.IO.File]::ReadAllText($script:copilot)
        for ($i = 0; $i -lt $titles.Count; $i++) { $text | Should -Match ([regex]::Escape("$($i + 1). $($titles[$i]):")) }
    }

    It 'the generated file states every essential inline, not by a link' {
        $block = [regex]::Match($script:claudeText, '(?s)<!-- copilot-essentials:start -->(?<b>.*?)<!-- copilot-essentials:end -->').Groups['b'].Value
        $bullets = @([regex]::Matches($block, '(?m)^- (?<first>.+)$') | ForEach-Object { $_.Groups['first'].Value.Trim() })
        $bullets.Count | Should -BeGreaterOrEqual 6 -Because 'the every-task block must hold the essentials, or this proves nothing'
        $text = [System.IO.File]::ReadAllText($script:copilot)
        foreach ($first in $bullets) { $text.Contains($first) | Should -BeTrue -Because "the essential '$first' must be written out" }
    }

    It 'every skill has only a name and a description in its front matter' {
        . $script:tool
        $skills = @(Get-ChildItem -LiteralPath $script:skillRoot -Filter 'SKILL.md' -Recurse -File)
        $skills.Count | Should -BeGreaterOrEqual 9
        foreach ($s in $skills) {
            $fm = Get-SfSkillFrontMatter -Path $s.FullName
            @($fm.PSObject.Properties.Name) | Should -Be @('name', 'description') -Because "$($s.FullName) carries only name and description"
        }
    }
}

Describe 'the generator refuses a source it cannot read' {

    It 'writes the rules from a good fixture' {
        $root = New-CopilotFixture -Claude $script:goodClaude -Skills @{ 'review-rules' = $script:goodSkill }
        & $script:tool -Root $root | Out-Null
        $text = [System.IO.File]::ReadAllText((Join-Path $root '.github' 'copilot-instructions.md'))
        $text | Should -Match '(?m)^1\. First rule: Do the first thing\.$'
        $text | Should -Match '(?m)^2\. Second rule: Never do the second thing\.$'
        $text | Should -Match '(?m)^- Rule alpha says one thing\.$'
    }

    It 'stops on a hard rule with no summary' {
        $claude = $script:goodClaude -replace ' <!-- copilot-rule: Never do the second thing\. -->', ''
        $root = New-CopilotFixture -Claude $claude -Skills @{ 'review-rules' = $script:goodSkill }
        { & $script:tool -Root $root } | Should -Throw -ExpectedMessage '*Hard rule 2*no <!-- copilot-rule*'
    }

    It 'stops when the essentials block is missing' {
        $claude = $script:goodClaude -replace '<!-- copilot-essentials:start -->', ''
        $root = New-CopilotFixture -Claude $claude -Skills @{ 'review-rules' = $script:goodSkill }
        { & $script:tool -Root $root } | Should -Throw -ExpectedMessage '*no block between*'
    }

    It 'stops on a skill whose name is not its folder' {
        $root = New-CopilotFixture -Claude $script:goodClaude -Skills @{ 'review-rules' = $script:goodSkill; 'other' = ($script:goodSkill -replace 'name: review-rules', 'name: something-else') }
        { & $script:tool -Root $root } | Should -Throw -ExpectedMessage "*not its folder 'other'*"
    }
}
