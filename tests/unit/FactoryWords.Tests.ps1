#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# The owner-words skill, "Name only what the factory does": the factory builds
# software in a target repository and never runs what the target builds. The
# rules here were first copied from the first target's repository, and its
# product words came along: the owner read "schema migrations" in a hard rule
# and asked why the factory talks about migrations (SF-WORDS-1). No review had
# looked for this, because no rule asked.
#
# This gate fails on the known words in every tracked file, and on the name of
# the first target's repositories: the factory is for any project (design
# rule 10), so no file names one.
#
# WHAT THIS CANNOT CATCH: a product word that is not in the list. The
# review-rules skill ("Every word names what the factory does") asks the
# reviewer to read for those, and each new one goes into the list below.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:self = 'tests/unit/FactoryWords.Tests.ps1'

    # Each word is joined from parts, so this file does not hold it whole.
    $script:productWords = @(
        ('migr' + 'at'),                # migration, migrate, migrating
        ('virtual ' + 'machine'),
        ('(?-i:\bV' + 'Ms?\b)'),         # upper case only: vN -> vM is a version
        ('\bdi' + 'sks?\b'),
        ('guest ' + 'script'),
        ('hyper' + 'visor'),
        ('\bwa' + 'ves?\b'),
        ('lift ' + 'and shift'),
        ('Migration-' + 'Factory')       # the first target's repositories
    )

    function Find-SfProductWord {
        param([Parameter(Mandatory)][object[]]$Files)
        foreach ($f in $Files) {
            $text = $f.Text
            $lineNo = 0
            foreach ($line in ($text -split "`n")) {
                $lineNo++
                foreach ($w in $script:productWords) {
                    if ($line -match "(?i)$w") { "$($f.Rel):$lineNo $($Matches[0])" }
                }
            }
        }
    }

    $script:files = @(
        & git -C $script:repoRoot ls-files --cached --others --exclude-standard |
            Where-Object { $_ -ne $script:self -and (Test-Path -LiteralPath (Join-Path $script:repoRoot $_) -PathType Leaf) } |
            ForEach-Object { [pscustomobject]@{ Rel = $_; Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $_)) } }
    )
}

Describe 'factory words: the scan reads something' {

    It 'finds files to check' {
        $script:files.Count | Should -BeGreaterThan 30
    }

    It 'finds each planted word: <_>' -ForEach @(
        ('Schema ' + 'migrations'), ('a virtual ' + 'machine'), ('the V' + 'Ms'), ('two di' + 'sks'), ('wave ' + '1'), ('Lift ' + 'and shift')
    ) {
        @(Find-SfProductWord -Files @([pscustomobject]@{ Rel = 'x.md'; Text = $_ })).Count | Should -Be 1
    }

    It 'finds the first target''s repository name' {
        @(Find-SfProductWord -Files @([pscustomobject]@{ Rel = 'x.md'; Text = ('The target is vm-' + 'migr' + 'ation-factory.') })).Count | Should -BeGreaterThan 0
    }

    It 'leaves alone ordinary words that contain the letters' {
        $text = "Save the diskette? The risky path, a waiver, VMSS, and schema v1 -> vM."
        @(Find-SfProductWord -Files @([pscustomobject]@{ Rel = 'x.md'; Text = $text })) | Should -BeNullOrEmpty
    }
}

Describe 'factory words: the repository' {

    It 'no tracked file names the target''s product' {
        @(Find-SfProductWord -Files $script:files) -join '; ' | Should -BeNullOrEmpty -Because 'the factory builds software; its files name only what it does (owner-words skill)'
    }
}
