#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# NO CONTROL CHARACTERS IN SOURCE (CLAUDE.md hard rule 15). In an earlier
# project this cost real time three times, and each time the symptom pointed
# somewhere else:
#
#   1. A regex written through a shell heredoc took a literal BACKSPACE where
#      `\b` was meant. The test stopped matching anything and stayed GREEN.
#   2. A Windows path took a literal BEL where `\a` was meant.
#   3. A comment that told a person how to register a service held a literal
#      VERTICAL TAB where `\v` was meant, for weeks. A comment cannot fail a
#      build, which is why it lasted.
#
# The pattern is one thing: a backslash and a letter, in a string written
# through a layer that reads C escapes. The character is invisible in every
# editor and every diff, so the guard is "is the byte there at all".
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    # Everything this repository writes, the documents included. SF-README-2
    # added svg: the README pictures are text that an agent writes, and a
    # planted control character in one passed this gate before.
    $script:sourceFiles = @(
        & git -C $script:repoRoot ls-files --cached --others --exclude-standard |
            Where-Object { $_ -match '\.(ps1|psm1|psd1|sh|yml|yaml|json|js|mjs|html|css|md|bicep|svg)$' } |
            ForEach-Object { Join-Path $script:repoRoot $_ } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
            ForEach-Object { Get-Item -LiteralPath $_ }
    )
}

Describe 'source hygiene: no control character survives an edit' {

    It 'found a real number of files to check, or this proves nothing' {
        @($script:sourceFiles).Count | Should -BeGreaterThan 30
        # SF-README-2: the README pictures are read too.
        @($script:sourceFiles | Where-Object Extension -EQ '.svg').Count | Should -BeGreaterThan 5
    }

    It 'no source file holds a control character' {
        # Tab, carriage return and line feed are the only ones a text file may
        # hold. Everything else arrived by accident.
        $bad = foreach ($file in $script:sourceFiles) {
            $text = [System.IO.File]::ReadAllText($file.FullName)
            $hits = [regex]::Matches($text, '[\x00-\x08\x0b\x0c\x0e-\x1f]')
            if ($hits.Count) {
                $line = ($text.Substring(0, $hits[0].Index) -split "`n").Count
                $code = [int][char]$hits[0].Value
                "$($file.Name):$line holds character $code ($($hits.Count) in the file)"
            }
        }
        $bad -join '; ' | Should -BeNullOrEmpty -Because 'a control character in source is always an accident, and it is invisible in a diff'
    }
}

Describe 'source hygiene: and no escape MAKES one when the script runs' {
    <#
        PowerShell has its own escape character, the backtick, and it is what
        somebody reaches for to make a word look like code. In a DOUBLE-QUOTED
        string, backtick-a is the BELL character: in an earlier project a
        user was told to repair a command called 'z containerapp', with an
        invisible beep in front of it.

        The file holds a legal backtick and a legal letter, so the rule above
        cannot see it. This reads the STRINGS through the parser and fails on
        an escape that makes a control character: a, b, e, f, v and 0.
        Backtick-n, backtick-r and backtick-t are written on purpose.
    #>

    It 'no expandable string carries an escape that makes a control character' {
        $offenders = [System.Collections.Generic.List[string]]::new()
        $scripts = @($script:sourceFiles | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' })
        $scripts.Count | Should -BeGreaterThan 8 -Because 'a check that reads nothing passes'
        foreach ($f in $scripts) {
            $tokens = $null
            $errs = $null
            [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errs) | Out-Null
            foreach ($t in $tokens) {
                if ($t.Kind -notin @([System.Management.Automation.Language.TokenKind]::StringExpandable,
                                     [System.Management.Automation.Language.TokenKind]::HereStringExpandable)) { continue }
                # The pattern holds a backtick and a BRACKET, so it cannot
                # match itself, and this string is single-quoted anyway.
                if ($t.Text -match '`[abefv0]') {
                    $offenders.Add("$($f.Name):$($t.Extent.StartLineNumber)")
                }
            }
        }
        $offenders -join '; ' | Should -BeNullOrEmpty -Because 'the reader sees a control character where a word was meant'
    }
}
