# A file's CODE, with its comments removed.
#
# THE TRAP, four times in an earlier project. A check reads a whole file and
# asserts that a string is present or absent:
#
#   $code | Should -Not -Match 'gh pr merge'
#
# The file still SAYS that string - in a comment that explains the call that
# was removed and why. To anything that matches on the raw text, that history
# is the call itself. So the check passes or fails for the wrong reason, and
# nobody can tell which.
#
# The first fix dropped lines that begin with a comment marker, and a mutation
# walked past it:
#
#   $merged = $null # gh pr merge
#
# A TRAILING comment on a line of code - the form somebody writes when they
# disable something, and the form a line-based strip keeps.
#
# So this is one helper, and it does not guess:
#
#   * PowerShell goes through the PARSER. It tokenizes the file and says which
#     spans are comments, so a '#' inside a string stays and a comment anywhere
#     goes.
#   * JavaScript, HTML script and shell go through a scanner that tracks string
#     state, regular expression literals and template literals, because there
#     is no parser for them here.
#
# Dot-sourced, not named *.Tests.ps1, so Pester does not discover it.
# CodeOnly.Tests.ps1 tests THIS FILE: a check that reads code with comments
# removed is only as good as the removal.

function Get-SfCodeOnly {
    <#
    .SYNOPSIS
        The text of a file with its comments removed, exactly.
    .PARAMETER Path
        The file to read. Its extension chooses the language unless -Language
        says otherwise.
    .PARAMETER Text
        The text to strip, when it did not come from a file.
    .PARAMETER Language
        'PowerShell', 'CStyle' or 'Shell'. CStyle covers JavaScript and HTML
        pages - anything with // and /* */, and <!-- --> in a page. Shell
        covers .sh, where a comment is # to the end of the line.
    .OUTPUTS
        [string]. A comment is replaced by a single space, never deleted
        outright, so removing one cannot join two tokens into a third.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(ParameterSetName = 'Path', Mandatory)][string]$Path,
        [Parameter(ParameterSetName = 'Text', Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter()][ValidateSet('PowerShell', 'CStyle', 'Shell')][string]$Language
    )

    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        $Text = [System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath($Path))
        if (-not $Language) {
            $Language = switch ([System.IO.Path]::GetExtension($Path)) {
                '.ps1'  { 'PowerShell' }
                '.psm1' { 'PowerShell' }
                '.psd1' { 'PowerShell' }
                '.sh'   { 'Shell' }
                '.bash' { 'Shell' }
                default { 'CStyle' }
            }
        }
    }
    if (-not $Language) { $Language = 'CStyle' }
    if ([string]::IsNullOrEmpty($Text)) { return '' }

    if ($Language -eq 'PowerShell') {
        $tokens = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$null)
        $out = $Text
        # Back to front, so removing one span does not move the next one.
        $comments = @($tokens | Where-Object { $_.Kind -eq 'Comment' }) |
            Sort-Object { $_.Extent.StartOffset } -Descending
        foreach ($t in $comments) {
            $start = $t.Extent.StartOffset
            $length = $t.Extent.EndOffset - $start
            $out = $out.Remove($start, $length).Insert($start, ' ')
        }
        return $out
    }

    # CStyle and Shell. The scanner tracks whether a marker is inside a string,
    # and whether a slash opens a regular expression rather than a comment: a
    # regex that holds a quote (an HTML escaper, /[&<>"']/g) opened a string
    # that never closed in an earlier project, and every comment after it
    # came back unstripped.
    $sb = [System.Text.StringBuilder]::new($Text.Length)
    $i = 0
    $n = $Text.Length
    $quote = $null
    # The last character that was neither whitespace nor comment, and the last
    # complete word. A slash after a VALUE is division; after a sign such as
    # = or +, an opening bracket, a statement end or one of the keywords
    # below, it opens a regex.
    $prevSig = [char]0
    $word = ''
    $lastWord = ''
    # A template literal's ${ ... } holds real code. One entry per open
    # interpolation: how many plain braces are still to close.
    $interpStack = [System.Collections.Generic.List[int]]::new()
    # No '<' here: these files can be pages, and every closing tag is '</'.
    $regexBefore = @('(', ',', '=', ':', '[', '!', '&', '|', '?', '{', '}', ';',
                     '+', '-', '*', '%', '>', '~', '^', "`n")
    $regexKeywords = @('return', 'typeof', 'case', 'in', 'of', 'do', 'else',
                       'yield', 'await', 'delete', 'void', 'instanceof', 'new')
    while ($i -lt $n) {
        $c = $Text[$i]
        $next = if ($i + 1 -lt $n) { $Text[$i + 1] } else { [char]0 }

        if ($quote) {
            [void]$sb.Append($c)
            if ($c -eq '\') {
                if ($i + 1 -lt $n) { [void]$sb.Append($next); $i += 2; continue }
            }
            elseif ($quote -eq '`' -and $c -eq '$' -and $next -eq '{') {
                [void]$sb.Append($next)
                $interpStack.Add(0)
                $quote = $null
                $prevSig = '{'
                $i += 2
                continue
            }
            elseif ($c -eq $quote) { $quote = $null; $prevSig = $c }
            $i++
            continue
        }

        # An HTML comment, in a page.
        if ($Language -eq 'CStyle' -and $c -eq '<' -and ($i + 3) -lt $n -and
            $Text[$i + 1] -eq '!' -and $Text[$i + 2] -eq '-' -and $Text[$i + 3] -eq '-') {
            [void]$sb.Append(' ')
            $i += 4
            while ($i -lt $n) {
                if ($Text[$i] -eq '-' -and ($i + 2) -lt $n -and
                    $Text[$i + 1] -eq '-' -and $Text[$i + 2] -eq '>') { $i += 3; break }
                if ($Text[$i] -eq "`n") { [void]$sb.Append("`n") }
                $i++
            }
            continue
        }

        # A backtick is a template literal in JavaScript and command
        # substitution in shell, so it opens a string only in CStyle.
        if ($c -eq '"' -or $c -eq "'" -or ($c -eq '`' -and $Language -eq 'CStyle')) {
            $quote = $c
            [void]$sb.Append($c)
            $i++
            continue
        }

        if ($Language -eq 'Shell' -and $c -eq '#') {
            # A hash begins a comment only at the start of a word.
            $prev = if ($i -gt 0) { $Text[$i - 1] } else { [char]0 }
            if ($i -eq 0 -or $prev -eq ' ' -or $prev -eq "`t" -or $prev -eq "`n" -or $prev -eq "`r" -or
                $prev -eq ';' -or $prev -eq '(' -or $prev -eq '&') {
                [void]$sb.Append(' ')
                while ($i -lt $n -and $Text[$i] -ne "`n") { $i++ }
                continue
            }
        }

        if ($Language -eq 'CStyle' -and $c -eq '/' -and $next -eq '/') {
            # To the end of the line; the newline is KEPT, so line numbers do
            # not shift.
            [void]$sb.Append(' ')
            while ($i -lt $n -and $Text[$i] -ne "`n") { $i++ }
            continue
        }

        if ($Language -eq 'CStyle' -and $c -eq '/' -and $next -eq '*') {
            [void]$sb.Append(' ')
            $i += 2
            while ($i -lt $n) {
                if ($Text[$i] -eq '*' -and ($i + 1 -lt $n) -and $Text[$i + 1] -eq '/') { $i += 2; break }
                if ($Text[$i] -eq "`n") { [void]$sb.Append("`n") }
                $i++
            }
            continue
        }

        # A regular expression literal, kept whole. After the two comment
        # branches, so // and /* still win.
        $wordish = [string]$prevSig -cmatch '[A-Za-z0-9_$]'
        if ($Language -eq 'CStyle' -and $c -eq '/' -and
            ($prevSig -eq [char]0 -or $regexBefore -contains [string]$prevSig -or
             ($wordish -and $regexKeywords -contains $lastWord))) {
            [void]$sb.Append($c)
            $i++
            $inClass = $false
            while ($i -lt $n) {
                $rc = $Text[$i]
                if ($rc -eq "`n") { break }
                [void]$sb.Append($rc)
                if ($rc -eq '\' -and ($i + 1) -lt $n) { [void]$sb.Append($Text[$i + 1]); $i += 2; continue }
                if ($rc -eq '[') { $inClass = $true }
                elseif ($rc -eq ']') { $inClass = $false }
                elseif ($rc -eq '/' -and -not $inClass) { $i++; break }
                $i++
            }
            while ($i -lt $n -and [string]$Text[$i] -cmatch '[a-z]') { [void]$sb.Append($Text[$i]); $i++ }
            $prevSig = ')'
            $word = ''
            $lastWord = ''
            continue
        }

        if ($interpStack.Count -gt 0 -and $c -eq '{') {
            $interpStack[$interpStack.Count - 1] = $interpStack[$interpStack.Count - 1] + 1
        }
        elseif ($interpStack.Count -gt 0 -and $c -eq '}') {
            if ($interpStack[$interpStack.Count - 1] -eq 0) {
                $interpStack.RemoveAt($interpStack.Count - 1)
                [void]$sb.Append($c)
                $quote = '`'
                $prevSig = '}'
                $word = ''
                $i++
                continue
            }
            $interpStack[$interpStack.Count - 1] = $interpStack[$interpStack.Count - 1] - 1
        }

        [void]$sb.Append($c)
        if ([string]$c -cmatch '[A-Za-z0-9_$]') {
            $word += $c
        }
        else {
            if ($word) { $lastWord = $word }
            $word = ''
        }
        if ($c -eq "`n") { $prevSig = "`n" }
        elseif (-not [char]::IsWhiteSpace($c)) { $prevSig = $c }
        $i++
    }
    return $sb.ToString()
}
