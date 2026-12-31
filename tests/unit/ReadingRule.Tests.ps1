#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-REVIEW-READS-ALL-1: the builder, the reviewer and the security reviewer of
# this repository and of a target have the same reading rule, and each file that
# shows the tables of a report shows a form that the reader takes
# (Test-SfReviewTable).
BeforeDiscovery {
    $script:ruleFiles = @(
        '.claude/agents/sf-builder.md', '.claude/agents/sf-reviewer.md', '.claude/agents/sf-security-reviewer.md'
        '.claude/skills/review-rules/SKILL.md', '.claude/skills/security-review/SKILL.md'
        'src/SoftwareFactory/Templates/bootstrap/agents/builder.md'
        'src/SoftwareFactory/Templates/bootstrap/agents/reviewer.md'
        'src/SoftwareFactory/Templates/bootstrap/agents/security-reviewer.md'
    )
    $script:formFiles = @(
        @{ File = '.claude/skills/review-rules/SKILL.md'; Kind = 'reviewer' }
        @{ File = 'src/SoftwareFactory/Templates/bootstrap/agents/reviewer.md'; Kind = 'reviewer' }
        @{ File = 'src/SoftwareFactory/Templates/bootstrap/agents/security-reviewer.md'; Kind = 'securityReviewer' }
    )
}
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    function Get-SfRuleText { param([string]$File) [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $File)) -replace "`r`n", "`n" }
    function Get-SfRuleSection {
        <# The section of the reading rule as one line, or nothing. #>
        param([string]$File)
        $m = [regex]::Match((Get-SfRuleText $File), '(?s)\n## Read each changed file in full\n(.*?)\n## ')
        $m.Groups[1].Value -replace '\s+', ' '
    }
}
AfterAll { Unblock-SfExternalCalls }

Describe 'one reading rule for each builder and each reviewer' {
    It '<_> has the rule, in its own section' -ForEach $script:ruleFiles {
        $section = Get-SfRuleSection $_
        foreach ($sentence in @(
                'Read each changed file from its start to its end, not only its changed lines.'
                'Also read the code that uses what the change writes.'
                'A diff, a search result or a part of a file is not the file.'
                'Find the line of code that proves each new or changed sentence, label and claim: in a document, a message, a comment, the screen text and the item file.'
                'A claim that no line proves is wrong or not verified.'
            )) { $section.Contains($sentence) | Should -BeTrue -Because $sentence }
    }

    It '<_> says to read a long file in parts' -ForEach @($script:ruleFiles | Where-Object { $_ -like '*agents/*' }) {
        (Get-SfRuleSection $_).Contains('The output of one command can be cut. Read a long file in parts, and go on to its last line.') | Should -BeTrue
    }

    It 'the security pass of this repository skips no changed file' {
        foreach ($file in '.claude/agents/sf-security-reviewer.md', '.claude/skills/security-review/SKILL.md') { Get-SfRuleText $file | Should -Not -Match '(?i)\bskip (tests|docs)' }
    }
}

Describe 'the form of the tables' {
    It '<File> shows a form that the reader takes, and names each word' -ForEach $script:formFiles {
        $text = Get-SfRuleText $File
        $verdict = @{ reviewer = 'SHIP'; securityReviewer = 'CLEAN' }[$Kind]
        # The example of the file, as the report of a change with its files.
        $answer = InModuleScope SoftwareFactory -Parameters @{ t = $text; k = $Kind; v = $verdict } {
            param($t, $k, $v)
            $files = @('src/example.ps1', 'docs/old page.md', 'package-lock.json') + @(if ($k -ceq 'reviewer') { 'docs/guide.md' }) | ForEach-Object { [pscustomobject]@{ path = $_; previousPath = $null; removed = ($_ -like '*old*'); changes = 3 } }
            Test-SfReviewTable -Kind $k -Report "Verdict: $v`n$t" -Files $files
        }
        # Only the file of the example claim has no row.
        @($answer.Lines | Where-Object { $_.StartsWith('| ', [StringComparison]::Ordinal) }) | Should -Be @(if ($Kind -ceq 'reviewer') { '| No row for this file: docs/guide.md' })
        foreach ($word in InModuleScope SoftwareFactory { Get-SfReviewTableWord }) { $text.Contains('`' + $word + '`') | Should -BeTrue -Because $word }
        if ($Kind -ceq 'reviewer') { $text.Contains('`not-proved <file>:<line>`') | Should -BeTrue } else { $text | Should -Not -Match 'files-read` and `claims' }
    }

    It 'the form that a refusal prints has the words of the reader' {
        $form = InModuleScope SoftwareFactory { (Get-SfReviewTableForm -Kind reviewer) -join "`n" }
        foreach ($part in 'full, deleted, binary, submodule, generated, part.', '```files-read', '```claims', 'not-proved <file>:<line>', 'the one row none') { $form.Contains($part) | Should -BeTrue -Because $part }
    }

    It '<File>: a file that the reviewer cannot read is no finding for the builder' -ForEach @($script:formFiles | Where-Object { $_.File -like '*agents/*' }) {
        $flat = (Get-SfRuleText $File) -replace '\s+', ' '
        $flat.Contains('That is no finding: a builder cannot repair it. If you have no other finding, post the end record with `failed`.') | Should -BeTrue
        $flat.Contains('`git diff --raw --no-abbrev <rules commit>...<start commit>`') | Should -BeTrue
    }

    It 'AGENTS.md sends each report through the tool' {
        (Get-SfRuleText 'AGENTS.md').Contains('`./tools/Test-SfReviewReport.ps1 -ReportPath <file> -Range main...HEAD`') | Should -BeTrue
    }
}
