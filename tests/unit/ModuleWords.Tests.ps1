# SF-APP-WORDS-1: the plain-English gate for the words the module writes
# (CLAUDE.md hard rule 9, the owner-words skill).
#
# A reason that the coordinator, the guard or a reader writes goes to the
# status comment and to the app. So this gate reads EVERY string of the module
# that has a space in it, through the PowerShell parser: a list of the
# functions that write a reason would miss the next one. The rules, and the
# cases that prove them, are in tests/fixtures/sentence-rules.json, which the
# app's gate (tests/js/app-words.test.js) reads too. The rejected words and the
# product words come from tests/fixtures/factory-words.json.
#
# WHAT THIS CANNOT CATCH:
# - a string that the code joins at run time from parts the parser does not see
#   as one sum (-join, a loop): each part is read alone, so a sentence limit
#   counts the part;
# - an instruction whose verb is not in the list of the fixture, or that comes
#   after a condition with commas that start no new part, after "You must" or
#   "Please", or that starts with a name of the fixture ("Open issues ...");
# - a passive with a contraction ("It's refused.") or with a participle after a
#   dash ("self-approved");
# - an irregular participle that is not in the list of the fixture, and a
#   participle that a value gives ($(if ($x) { 'added' })): the gate sees a
#   value there;
# - the text a model or GitHub writes, which the module only passes on;
# - src/SoftwareFactory/Private/bootstrap, whose text goes to the console and
#   the report of the person who installs, not to the app (SF-MODULE-WORDS-1),
#   and src/SoftwareFactory/Templates, which holds no reason.

BeforeDiscovery {
    $fixture = Join-Path $PSScriptRoot '..' 'fixtures' 'sentence-rules.json'
    $cases = @((Get-Content -LiteralPath $fixture -Raw | ConvertFrom-Json).cases | ForEach-Object { @{ Text = $_.text; Kinds = @($_.kinds); Why = $_.why } })
}

BeforeAll {
    $script:repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $script:moduleRoot = Join-Path $script:repoRoot 'src' 'SoftwareFactory'
    $script:rules = Get-Content -LiteralPath (Join-Path $script:repoRoot 'tests' 'fixtures' 'sentence-rules.json') -Raw | ConvertFrom-Json
    $script:words = Get-Content -LiteralPath (Join-Path $script:repoRoot 'tests' 'fixtures' 'factory-words.json') -Raw | ConvertFrom-Json
    # The place of a value in a string, the same sign as in tests/js/_literals.js.
    $script:value = [string][char]0x25C7

    $ignore = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
    $r = $script:rules
    $script:instructionRx = [regex]::new($r.instruction.leadIn + '(?!(?:' + ($r.instruction.names -join '|') + ')\b)(?:' + ($r.instruction.verbs -join '|') + ')(?![\w-])', $ignore)
    $script:passiveRx = [regex]::new('\b(' + $r.passive.be + ')((?:\s+(?:' + $r.passive.adverb + ')){0,3})\s+(' + $r.passive.participle + ')\b(\s+by\b)?', $ignore)
    $script:ingRx = [regex]::new($r.ing.pattern, $ignore)

    function script:Get-SfSentenceProblem {
        <# Every sentence rule that one text breaks: Kind and Text. #>
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
        foreach ($sentence in @([regex]::Split($Text, '(?<=[.!?])\s+') | Where-Object { $_ })) {
            $count = @([regex]::Split($sentence, '\s+') | Where-Object { $_ -match "[A-Za-z0-9$script:value]" }).Count
            $kind = if ($script:instructionRx.IsMatch($sentence)) { 'instruction' } else { 'description' }
            if ($count -gt $script:rules.maxWords.$kind) { [pscustomobject]@{ Kind = $kind; Text = "$count words in ""$sentence""" } }
        }
        foreach ($m in $script:passiveRx.Matches($Text)) {
            $state = @($script:rules.passive.states | Where-Object { $_.word -eq $m.Groups[3].Value }).Count -gt 0
            if ($state -and $m.Groups[1].Value -in 'is', 'are' -and -not $m.Groups[4].Success) { continue }
            [pscustomobject]@{ Kind = 'passive'; Text = "passive ""$($m.Value)"" in ""$Text""" }
        }
        foreach ($m in $script:ingRx.Matches($Text)) {
            $allowed = @($script:rules.ing.exceptions | Where-Object { $_.word -eq $m.Value -and (-not $_.whole -or $Text.Trim() -eq $_.word) }).Count -gt 0
            if (-not $allowed) { [pscustomobject]@{ Kind = 'ing'; Text = "-ing word ""$($m.Value)"" in ""$Text""" } }
        }
    }

    function script:Get-SfBannedWord {
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
        foreach ($w in @($script:words.productWords) + @($script:words.rejectedWords)) {
            $hit = if ($w.caseSensitive) { $Text -cmatch $w.pattern } else { $Text -match $w.pattern }
            if ($hit) { [pscustomobject]@{ Kind = 'word'; Text = "refused word in ""$Text""" } }
        }
    }

    function script:Test-SfStringAst {
        param($Ast)
        $Ast -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $Ast -is [System.Management.Automation.Language.ExpandableStringExpressionAst]
    }

    function script:Get-SfAstText {
        <# The text one expression makes, with a sign in the place of each value. #>
        param($Ast)
        if ($Ast -is [System.Management.Automation.Language.StringConstantExpressionAst]) { return [regex]::Replace($Ast.Value, '\{[0-9]+(?:[,:][^{}]*)?\}', $script:value) }
        if ($Ast -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
            $text = $Ast.Extent.Text
            foreach ($n in @($Ast.NestedExpressions | Sort-Object { $_.Extent.StartOffset } -Descending)) {
                $text = $text.Remove($n.Extent.StartOffset - $Ast.Extent.StartOffset, $n.Extent.EndOffset - $n.Extent.StartOffset).Insert($n.Extent.StartOffset - $Ast.Extent.StartOffset, $script:value)
            }
            $text = $text -replace '\A@?"(?:\r?\n)?', '' -replace '(?:\r?\n)?"@?\z', '' -replace '""', '"'
            return [regex]::Replace($text, '`(.)', { param($m) if ($m.Groups[1].Value -in 'n', 'r', 't') { "`n" } else { $m.Groups[1].Value } })
        }
        if ($Ast -is [System.Management.Automation.Language.BinaryExpressionAst] -and $Ast.Operator -eq 'Plus') { return (Get-SfAstText $Ast.Left) + (Get-SfAstText $Ast.Right) }
        return $script:value
    }

    function script:Get-SfModuleString {
        <# Every text that the strings of one script make: Line, Text, and
           Strings, the count of string literals in it. A sum of strings is one
           text; a string inside $( ) is a text of its own. #>
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Source)
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($Source, [ref]$null, [ref]$parseErrors)
        if ($parseErrors.Count) { throw "The parser found an error: $($parseErrors[0].Message)" }
        $sums = @{}
        foreach ($s in $ast.FindAll({ param($x) Test-SfStringAst $x }, $true)) {
            $top = $s
            while ($top.Parent -is [System.Management.Automation.Language.BinaryExpressionAst] -and $top.Parent.Operator -eq 'Plus') { $top = $top.Parent }
            $key = "$($top.Extent.StartOffset)-$($top.Extent.EndOffset)"
            if ($sums.ContainsKey($key)) { $sums[$key].Strings++; continue }
            $sums[$key] = [pscustomobject]@{ Line = $top.Extent.StartLineNumber; Text = (Get-SfAstText $top); Strings = 1 }
        }
        $sums.Values | Sort-Object Line
    }

    function script:Get-SfModuleWordProblem {
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Source, [string]$Name = 'planted')
        foreach ($t in @(Get-SfModuleString -Source $Source)) {
            foreach ($line in ($t.Text -split '\r?\n')) {
                # A text with no space is a name, a key or a path, not a sentence.
                if ($line.Trim() -notmatch '\s') { continue }
                # A text that waits for its own item: this exact text, in this file only.
                $waits = @($script:rules.exactTexts | Where-Object { $_.file -ceq $Name -and $_.text -ceq $line }).Count -gt 0
                foreach ($found in @(if (-not $waits) { Get-SfSentenceProblem -Text $line }) + @(Get-SfBannedWord -Text $line)) { "${Name}:$($t.Line) $($found.Text)" }
            }
        }
    }

    $script:files = @(Get-ChildItem -LiteralPath $script:moduleRoot -Recurse -File -Filter '*.ps1' |
            ForEach-Object { [pscustomobject]@{ Rel = [System.IO.Path]::GetRelativePath($script:moduleRoot, $_.FullName).Replace('\', '/'); Text = [System.IO.File]::ReadAllText($_.FullName) } } |
            Where-Object { $_.Rel -notlike 'Private/bootstrap/*' -and $_.Rel -notlike 'Templates/*' })
}

Describe 'The sentence rules that both word gates use' {
    It 'gives [<Kinds>] for <Why>' -ForEach $cases {
        (@(Get-SfSentenceProblem -Text $Text).Kind | Sort-Object) -join ', ' | Should -Be (($Kinds | Sort-Object) -join ', ')
    }

    It 'has a case for each kind of problem, and a reason for each exception' {
        $kinds = @($script:rules.cases | ForEach-Object { $_.kinds } | Sort-Object -Unique)
        $kinds -join ', ' | Should -Be 'description, ing, instruction, passive'
        $exceptions = @($script:rules.passive.states) + @($script:rules.ing.exceptions)
        $exceptions.Count | Should -BeGreaterThan 0
        foreach ($e in $exceptions) { "$($e.word): $($e.reason)" | Should -Match '^[a-z]+: .{20,}\.$' }
    }
}

Describe 'The words the module writes' {
    It 'finds a planted sentence in <Why>' -ForEach @(
        @{ Why = 'a single-quoted string'; Source = '$reason = ''The merge is refused.''' }
        @{ Why = 'a string with a value'; Source = '$reason = "The merge of $name is refused."' }
        @{ Why = 'a value between the verb parts'; Source = '$reason = "The label of $($job.Issue) could not be read."' }
        @{ Why = 'a sum of strings'; Source = '$reason = ''The merge is '' + ''refused.''' }
        @{ Why = 'a string inside a value'; Source = '$reason = "Job: $(if ($x) { ''it was changed.'' })"' }
        @{ Why = 'a here-string'; Source = "`$reason = @'`nOne line.`nThe merge is refused.`n'@" }
        @{ Why = 'a format string'; Source = '$reason = ''The merge of {0} is refused.'' -f $name' }
        @{ Why = 'a throw'; Source = 'throw ''The merge is refused.''' }
        @{ Why = 'a lower-case part of a sentence'; Source = '$why = ''the file was changed''' }
        @{ Why = 'a rejected word'; Source = '$why = ''Open your in' + 'box now.''' }
    ) {
        @(Get-SfModuleWordProblem -Source $Source).Count | Should -Be 1
    }

    It 'does not read a comment, a help block or a name' {
        @(Get-SfModuleWordProblem -Source "# The merge is refused.`nfunction Get-X { <# It was changed. #> 'waiting' }").Count | Should -Be 0
    }

    It 'counts a value as one word of a sentence' {
        $source = '$x = "The ' + ('word ' * 23) + '$name."'
        @(Get-SfModuleWordProblem -Source $source).Count | Should -Be 0
        @(Get-SfModuleWordProblem -Source $source.Replace('$name', '$name $name')).Count | Should -Be 1
    }

    It 'passes a text that waits for its item only as that exact text, in that file' {
        # The planted text keeps the proof when the list is empty (SF-GUARD-WORDS-1).
        $listed = @($script:rules.exactTexts)
        $planted = [pscustomobject]@{ file = 'Private/guard/Get-SfGuardDecision.ps1'; text = 'Merging of the planted text stopped.' }
        $inCode = { param($text) '$reasons.Add((New-SfGuardReason -Check releaseStop -Outcome refused -Text ''' + $text.Replace("'", "''") + '''))' }
        @(Get-SfModuleWordProblem -Source (& $inCode $planted.text) -Name $planted.file).Count | Should -Be 1 -Because 'it is not in the list yet'
        try {
            $script:rules.exactTexts = @($listed) + $planted
            foreach ($e in $script:rules.exactTexts) {
                $other = if ($e.file -ceq 'Private/guard/GuardHelpers.ps1') { 'Private/guard/Get-SfGuardDecision.ps1' } else { 'Private/guard/GuardHelpers.ps1' }
                @(Get-SfModuleWordProblem -Source (& $inCode $e.text) -Name $e.file).Count | Should -Be 0
                @(Get-SfModuleWordProblem -Source (& $inCode $e.text) -Name $other).Count | Should -Be 1
                @(Get-SfModuleWordProblem -Source (& $inCode ($e.text + ' It waits.')) -Name $e.file).Count | Should -Be 1
                @(Get-SfModuleWordProblem -Source (& $inCode $e.text.ToUpperInvariant()) -Name $e.file).Count | Should -Be 1
            }
        }
        finally { $script:rules.exactTexts = $listed }
        # A new sentence of the guard that breaks a rule still fails.
        foreach ($text in 'The merge was refused.', 'Merging stopped for the pause.', 'The label could not be read.') {
            @(Get-SfModuleWordProblem -Source (& $inCode $text) -Name 'Private/guard/Get-SfGuardDecision.ps1').Count | Should -Be 1 -Because $text
        }
    }

    It 'has no text that waits and is not in its file, or whose item is not open' {
        foreach ($e in $script:rules.exactTexts) {
            $file = @($script:files | Where-Object { $_.Rel -ceq $e.file })
            $file.Count | Should -Be 1
            @(Get-SfModuleString -Source $file[0].Text).Text | Should -Contain $e.text
            $e.reason | Should -Match '^.{20,}\.$'
            $item = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'docs' 'backlog') -Filter "$($e.item.ToLowerInvariant())-*.md")
            $item.Count | Should -Be 1
            [System.IO.File]::ReadAllText($item[0].FullName) | Should -Match '(?m)^\*\*OPEN\.\*\*'
        }
    }

    It 'reads the whole module' {
        # Far fewer than today means that the gate lost its place: today it
        # reads about 100 files and 1700 texts with a space.
        $script:files.Count | Should -BeGreaterThan 80
        foreach ($folder in 'Private/app', 'Private/coordinator', 'Private/external', 'Private/guard', 'Private/registry', 'Private/settings', 'Private/steps', 'Private/workers', 'Public') {
            @($script:files | Where-Object { $_.Rel -like "$folder/*" }).Count | Should -BeGreaterThan 0 -Because "$folder writes reasons"
        }
        $texts = @($script:files | ForEach-Object { Get-SfModuleString -Source $_.Text } | Where-Object { $_.Text -match '\s' })
        $texts.Count | Should -BeGreaterThan 1300
        $texts.Text | Should -Contain 'The factory is paused.'
    }

    It 'breaks no word rule' {
        $problems = @($script:files | ForEach-Object { Get-SfModuleWordProblem -Source $_.Text -Name $_.Rel })
        $problems -join "`n" | Should -BeNullOrEmpty
    }
}
