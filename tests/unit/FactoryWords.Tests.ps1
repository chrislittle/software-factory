#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# The owner-words skill, "Name only what the factory does": the factory builds
# software in a target repository and never runs what the target builds. The
# rules here were first copied from an earlier project's repository, and that
# project's product words came along: the owner read "schema migrations" in a
# hard rule and asked why the factory talks about migrations (SF-WORDS-1). No
# review had looked for this, because no rule asked.
#
# This gate fails on the known words in every tracked file. The factory is for
# any project (design rule 10), so no file names one or speaks of its users as
# that project did ("the operator", "a customer's machine", "the lab test").
#
# WHAT THIS CANNOT CATCH: a product word that is not in the list. The
# review-rules skill ("Every word names what the factory does") asks the
# reviewer to read for those, and each new one goes into the list in
# tests/fixtures/factory-words.json, with a planted text in the test 'finds
# each planted word'.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:self = 'tests/unit/FactoryWords.Tests.ps1'

    # The list lives in tests/fixtures/factory-words.json, which the app's
    # words test (tests/js/app-words.test.js) reads too: one rule, one fixture
    # (SF-APP-1). Each pattern there writes one letter in square brackets, so
    # the fixture does not hold the word whole and this scan does not find it.
    # The earlier project's repository name holds the first word, so the first
    # entry catches it too: a separate entry for the name could never be the
    # only one that matches (the test 'finds the earlier project's repository
    # name' proves the first entry catches it).
    $script:wordsFixture = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/factory-words.json')) | ConvertFrom-Json
    $script:productWords = @($script:wordsFixture.productWords | ForEach-Object {
            if ($_.caseSensitive) { "(?-i:$($_.pattern))" } else { $_.pattern }
        })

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

    # SF-USER-GUIDE-1: a picture file is bytes, not words. The user guide's
    # PNG screenshots are the first binary files in the repository, and their
    # bytes matched a short case-sensitive word by chance. A picture's own
    # words are its alt text, in the document that shows it, and this scan
    # reads that document.
    $script:pictureFile = '(?i)\.(png|jpe?g|gif|ico|webp)$'
    $script:files = @(
        & git -C $script:repoRoot ls-files --cached --others --exclude-standard |
            Where-Object { $_ -ne $script:self -and $_ -notmatch $script:pictureFile -and (Test-Path -LiteralPath (Join-Path $script:repoRoot $_) -PathType Leaf) } |
            ForEach-Object { [pscustomobject]@{ Rel = $_; Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $_)) } }
    )
}

Describe 'factory words: the scan reads something' {

    It 'finds files to check' {
        $script:files.Count | Should -BeGreaterThan 30
    }

    It 'reads no picture file, and still reads the documents and the svg pictures' {
        # SF-USER-GUIDE-1: the guide's PNG screenshots are not read as text.
        @(& git -C $script:repoRoot ls-files --cached --others --exclude-standard | Where-Object { $_ -match $script:pictureFile }).Count | Should -BeGreaterThan 0 -Because 'the rule must have a picture file to skip'
        @($script:files.Rel | Where-Object { $_ -match $script:pictureFile }) | Should -BeNullOrEmpty
        @($script:files.Rel) | Should -Contain 'docs/user-guide.md'
        @($script:files.Rel | Where-Object { $_ -like '*.svg' }).Count | Should -BeGreaterThan 5
    }

    # One planted text for each entry of the list, by its index. Each text is
    # caught by its own entry, and by no other entry.
    It 'finds each planted word: <Text>' -ForEach @(
        @{ Index = 0;  Text = ('Schema ' + 'migr' + 'ations') }
        @{ Index = 1;  Text = ('a virtual ' + 'machine') }
        @{ Index = 2;  Text = ('the V' + 'Ms') }
        @{ Index = 3;  Text = ('two di' + 'sks') }
        @{ Index = 4;  Text = ('the guest ' + 'script runs') }
        @{ Index = 5;  Text = ('the hyper' + 'visor host') }
        @{ Index = 6;  Text = ('wa' + 've 1') }
        @{ Index = 7;  Text = ('Lift ' + 'and shift') }
        @{ Index = 8;  Text = ('the l' + 'ab test') }
        @{ Index = 9;  Text = ('what the opera' + 'tor sees') }
        @{ Index = 9;  Text = ('an opera' + 'tor sees it') }
        @{ Index = 9;  Text = ('read the user opera' + 'tor manual') }
        @{ Index = 10; Text = ('a custo' + 'mer''s machine') }
    ) {
        $Text -match "(?i)$($script:productWords[$Index])" | Should -BeTrue -Because "entry $Index of the list must catch its own planted text"
        @(Find-SfProductWord -Files @([pscustomobject]@{ Rel = 'x.md'; Text = $Text })).Count | Should -Be 1
    }

    It 'has a planted text for every entry of the list' {
        # The -ForEach list above names indexes 0 to 10; a new entry needs a new
        # planted text, or this count fails.
        $script:productWords.Count | Should -Be 11
    }

    It 'finds the earlier project''s repository name' {
        @(Find-SfProductWord -Files @([pscustomobject]@{ Rel = 'x.md'; Text = ('The target is vm-' + 'migr' + 'ation-factory.') })).Count | Should -Be 1
    }

    It 'leaves alone the software word in a code comment' {
        $text = ('# A slash after the -and opera' + 'tor, or after a comparison opera' + 'tor, opens a regex.')
        @(Find-SfProductWord -Files @([pscustomobject]@{ Rel = 'x.ps1'; Text = $text })) | Should -BeNullOrEmpty
    }

    It 'leaves alone ordinary words that contain the letters' {
        $text = "Save the diskette? The risky path, a waiver, VMSS, and schema v1 -> vM. A label, a collaborator, the customs office, cooperators."
        @(Find-SfProductWord -Files @([pscustomobject]@{ Rel = 'x.md'; Text = $text })) | Should -BeNullOrEmpty
    }
}

Describe 'factory words: the repository' {

    It 'no tracked file names the target''s product' {
        @(Find-SfProductWord -Files $script:files) -join '; ' | Should -BeNullOrEmpty -Because 'the factory builds software; its files name only what it does (owner-words skill)'
    }
}
