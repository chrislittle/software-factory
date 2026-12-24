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

    function Get-SfSourceFile {
        <#
            Every text file this repository writes: the tracked files, and the
            new files that git does not ignore, so a branch is checked before
            its first commit.

            There is no list of extensions to read. The first list had no svg
            (SF-README-2), and then no txt, no cjs and no file without an
            extension (SF-GATES-2): each new kind passed unread. So a file is
            text unless .gitattributes says "binary". git's own guess cannot
            decide it: git calls a file binary when it holds a NUL, which is
            one of the characters this gate looks for.
        #>
        param([Parameter(Mandatory)][string]$Root)
        # quotePath=false: git writes a name with a letter outside ASCII as
        # escapes, and Test-Path then drops the file with no word.
        & git -C $Root -c core.quotePath=false ls-files --cached --others --exclude-standard -- . ':(exclude,attr:binary)' |
            ForEach-Object { Join-Path $Root $_ } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
            ForEach-Object { Get-Item -LiteralPath $_ -Force }
    }

    function Find-SfControlCharacter {
        # Tab, carriage return and line feed are the only ones a text file may
        # hold. Everything else arrived by accident.
        param([object[]]$File)
        foreach ($f in $File) {
            $text = [System.IO.File]::ReadAllText($f.FullName)
            $hits = [regex]::Matches($text, '[\x00-\x08\x0b\x0c\x0e-\x1f]')
            if ($hits.Count) {
                $line = ($text.Substring(0, $hits[0].Index) -split "`n").Count
                $code = [int][char]$hits[0].Value
                "$($f.Name):$line holds character $code ($($hits.Count) in the file)"
            }
        }
    }

    $script:sourceFiles = @(Get-SfSourceFile -Root $script:repoRoot)
}

Describe 'source hygiene: no control character survives an edit' {

    It 'found a real number of files to check, or this proves nothing' {
        @($script:sourceFiles).Count | Should -BeGreaterThan 30
        # SF-README-2: the README pictures are read too.
        @($script:sourceFiles | Where-Object Extension -EQ '.svg').Count | Should -BeGreaterThan 5
    }

    It 'no source file holds a control character' {
        $bad = @(Find-SfControlCharacter -File $script:sourceFiles)
        $bad -join '; ' | Should -BeNullOrEmpty -Because 'a control character in source is always an accident, and it is invisible in a diff. For a new kind of picture or font, add its extension to .gitattributes as binary'
    }

    It 'skips only pictures' {
        # A text file that .gitattributes calls binary would pass unread.
        $skipped = @(& git -C $script:repoRoot -c core.quotePath=false ls-files --cached --others --exclude-standard -- ':(attr:binary)')
        $skipped.Count | Should -BeGreaterThan 0
        @($skipped | Where-Object { $_ -notmatch '\.(png|jpg)$' }) | Should -BeNullOrEmpty -Because '.gitattributes calls each of these files binary, so this gate does not read them. For a new kind of picture or font, add its extension to the list in this test'
    }

    It 'finds a planted control character in <Name>' -ForEach @(
        @{ Name = 'noextension' }, @{ Name = '.hidden' }, @{ Name = 'notes.txt' }, @{ Name = 'view.cjs' }
        @{ Name = 'picture.svg' }, @{ Name = 'kind.nobody-listed' }, @{ Name = "caf$([char]0xE9).md" }
        @{ Name = 'nul.txt'; Character = 0 }
    ) {
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        git init -q $root
        $character = if ($null -ne $Character) { $Character } else { 8 }
        [System.IO.File]::WriteAllText((Join-Path $root $Name), "one`ntwo $([char]$character)`n")
        [System.IO.File]::WriteAllText((Join-Path $root 'clean.txt'), "one`r`n`ttwo`n")
        $want = "${Name}:2 holds character $character (1 in the file)"
        @(Find-SfControlCharacter -File @(Get-SfSourceFile -Root $root)) | Should -Be @($want)
        git -C $root add -A 2>$null
        @(Find-SfControlCharacter -File @(Get-SfSourceFile -Root $root)) | Should -Be @($want) -Because 'a tracked file is read too'
    }

    It 'does not read a picture, or a file that git ignores' {
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        git init -q $root
        [System.IO.File]::WriteAllText((Join-Path $root '.gitattributes'), "*.png binary`n")
        [System.IO.File]::WriteAllText((Join-Path $root '.gitignore'), "out/`n")
        [System.IO.File]::WriteAllText((Join-Path $root 'x.png'), "$([char]8)")
        New-Item -ItemType Directory -Path (Join-Path $root 'out') | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $root 'out' 'x.txt'), "$([char]8)")
        @(Get-SfSourceFile -Root $root | ForEach-Object Name | Sort-Object) | Should -Be @('.gitattributes', '.gitignore')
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
