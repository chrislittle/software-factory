# One GitHub workflow text as a tree (SF-CI-CONTINUE-ON-ERROR-1; design
# section 5, How the factory reads a workflow for the guard).
#
# The guard's proof reads a workflow file that a builder's branch wrote, so
# the writer of the text can be an attacker. A search for a word in the lines
# can be fooled: YAML can write one key in many ways (quotes, escapes, one
# line in braces, an alias), and a text over more than one line can hide a
# real key, or show one that is not there. So this file reads the WHOLE text
# from its first line, by the rules of YAML 1.2.2 (https://yaml.org/spec/1.2.2/,
# read 2026-12-24 for the shapes below), and accepts only the shapes that it
# knows. Every other shape throws, and the answer is Not known (hard rule
# 13). It never skips a line that it does not understand.
#
# It accepts: block mappings and lists, plain values (also over more than one
# line), quoted values on one line, block texts (| and >), lists and mappings
# in brackets (also over more than one line), comments, and anchors and
# aliases, which GitHub reads (Reusing workflow configurations, YAML anchors
# and aliases, https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations,
# read 2026-12-24 from the page source).
#
# It does not accept, on purpose: a quoted value over more than one line, a
# key with an escape in it, a key written with "?", a tag (!), a tab outside a
# block text, a control character or a line break that only some YAML readers
# know, an indent number after | or >, an anchor name used two times, one key
# two times in one mapping (YAML 1.2.2 section 3.2.1.1 asks for unique keys, and
# which one GitHub takes is not known), and a second document.
#
# A node is one object with Kind: map (Pairs: each a Key text and a Value
# node, in order; no key is there two times, but two can differ in case), list (Items), alias (Name, Target), or
# scalar (Value, Text and Style: plain, quoted, block (|), folded (>) or empty).
# Value keeps each escape of a text in double quotes as the file has it, so a
# check for one exact value never takes an escape. Text is what YAML gives. Pure.

function Read-SfWorkflowYaml {
    <#
        The tree of one workflow text: Readable, Reason (one phrase with the
        line, or $null) and Root (the top mapping, or $null). Any error is
        Readable false, never a part of a tree.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    try {
        $body = if ($Text.StartsWith([string][char]0xFEFF, [System.StringComparison]::Ordinal)) { $Text.Substring(1) } else { $Text }
        # YAML 1.1 readers end a line at U+0085, U+2028 and U+2029, and every
        # reader at a carriage return alone: a comment could end there.
        if ($body -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F-\x9F\u2028\u2029\uFEFF]' -or $body -match '\r(?!\n)') {
            throw 'workflow-yaml: it has a control character or an unusual line break'
        }
        $state = [pscustomobject]@{
            Lines   = [string[]]@($body -split '\r?\n')
            Row     = 0
            Anchors = @{}
        }
        if ((Move-SfYamlToContent $state) -and $state.Lines[$state.Row] -cmatch '^--- *$') { $state.Row++ }
        for ($i = $state.Row; $i -lt $state.Lines.Count; $i++) {
            if ($state.Lines[$i] -cmatch '^(---|\.\.\.)( |$)') { throw (New-SfYamlError $i 'starts or ends a YAML document') }
        }
        # A mapping at column 0 ends only at the end of the text.
        $root = Read-SfYamlMap $state 0 0
        [pscustomobject]@{ Readable = $true; Reason = $null; Root = $root }
    }
    catch {
        # Only the reader's own errors have the mark. The text of another error
        # is not for the owner.
        $why = if ($_.Exception.Message -cmatch '^workflow-yaml: (.+)$') { $Matches[1] } else { 'its YAML has a shape that the factory does not read' }
        [pscustomobject]@{ Readable = $false; Reason = $why; Root = $null }
    }
}

function New-SfYamlError {
    <# The text to throw for a shape that this reader does not read. $Row counts from 0. #>
    param([int]$Row, [string]$What)
    "workflow-yaml: line $($Row + 1) $What"
}

function New-SfYamlScalar {
    <# A scalar node. #>
    param([AllowEmptyString()][string]$Value, [string]$Style, [AllowEmptyString()][string]$Text = $Value)
    [pscustomobject]@{ Kind = 'scalar'; Value = $Value; Text = $Text; Style = $Style }
}

function ConvertFrom-SfYamlEscape {
    <#
        The text that a value in double quotes stands for: each escape of YAML
        1.2.2, section 5.7. $Raw holds no other escape (Read-SfYamlQuoted).
    #>
    param([AllowEmptyString()][string]$Raw)
    $short = 'abtnvfreN_LP0'
    $codes = 7, 8, 9, 10, 11, 12, 13, 27, 0x85, 0xA0, 0x2028, 0x2029, 0
    $parts = [System.Collections.Generic.List[string]]::new()
    $from = 0
    while (($slash = $Raw.IndexOf('\', $from, [System.StringComparison]::Ordinal)) -ge 0) {
        $parts.Add($Raw.Substring($from, $slash - $from))
        $mark = [string]$Raw[$slash + 1]
        $length = if ($mark -ceq 'x') { 2 } elseif ($mark -ceq 'u') { 4 } elseif ($mark -ceq 'U') { 8 } else { 0 }
        $from = $slash + 2 + $length
        if ($length) {
            $code = [int]"0x$($Raw.Substring($slash + 2, $length))"
            if ($code -gt 0xFFFF) {
                # .NET holds such a character as two: a surrogate pair.
                $parts.Add([string][char](0xD800 + (($code - 0x10000) -shr 10)) + [char](0xDC00 + (($code - 0x10000) -band 0x3FF)))
            }
            else { $parts.Add([string][char]$code) }
            continue
        }
        $at = $short.IndexOf($mark, [System.StringComparison]::Ordinal)
        # A space, a quote, a slash and a backslash stand for themselves.
        $parts.Add($(if ($at -ge 0) { [string][char]$codes[$at] } else { $mark }))
    }
    $parts.Add($Raw.Substring($from))
    $parts -join ''
}

function Test-SfYamlBlank {
    <# True for the end of a line that holds nothing: spaces, or a comment after a space. #>
    param([AllowEmptyString()][string]$Tail)
    $Tail -cmatch '^ *$' -or $Tail -cmatch '^ +#'
}

function Move-SfYamlToContent {
    <#
        Moves to the next line that is not blank and not only a comment.
        False at the end of the text. A tab in such a line is not read: it is
        a space to some YAML readers and an error to others.
    #>
    param($State)
    while ($State.Row -lt $State.Lines.Count) {
        $line = $State.Lines[$State.Row]
        if ($line -cnotmatch '^ *(#|$)') {
            if ($line.Contains("`t")) { throw (New-SfYamlError $State.Row 'has a tab') }
            return $true
        }
        $State.Row++
    }
    $false
}

function Read-SfYamlQuoted {
    <#
        The quoted text that starts at $At of a line: Value, End (the place
        after its last quote), Escaped (it has a backslash, so Value is not
        the text that YAML gives) and Text (that text). It must end on the
        same line.
    #>
    param([string]$Line, [int]$At, [int]$Row)
    $pattern = if ($Line[$At] -eq '"') { '^"((?:[^"\\]|\\.)*)"' } else { "^'((?:[^']|'')*)'" }
    $m = [regex]::Match($Line.Substring($At), $pattern)
    if (-not $m.Success) { throw (New-SfYamlError $Row 'has a quoted text that does not end on the same line') }
    $raw = $m.Groups[1].Value
    $double = $Line[$At] -eq '"'
    # Only the escapes of YAML 1.2.2 (section 5.7). YAML refuses a text with
    # another one ("\q"), so the reader does not call such a file readable.
    $known = '^(?:[^\\]|\\(?:[0abtnvfre "/\\N_LP]|x[0-9A-Fa-f]{2}|u[0-9A-Fa-f]{4}|U00(?:0[0-9A-Fa-f]|10)[0-9A-Fa-f]{4}))*\z'
    if ($double -and $raw -cnotmatch $known) { throw (New-SfYamlError $Row 'has an escape in a quoted text that YAML does not have') }
    [pscustomobject]@{
        Value   = $(if ($double) { $raw } else { $raw.Replace("''", "'") })
        Text    = $(if ($double) { ConvertFrom-SfYamlEscape $raw } else { $raw.Replace("''", "'") })
        End     = $At + $m.Length
        Escaped = ($double -and $raw.Contains('\'))
    }
}

function Split-SfYamlKey {
    <#
        The key at the start of $Rest ("key: value", "key:"): Key and Tail
        (the text after the colon, with its first space). $null when $Rest is
        not a key.
    #>
    param([string]$Rest, [int]$Row)
    if ($Rest[0] -in [char]'"', [char]"'") {
        $quoted = Read-SfYamlQuoted $Rest 0 $Row
        $m = [regex]::Match($Rest.Substring($quoted.End), '^ *:( .*)?$')
        if (-not $m.Success) { return $null }
        if ($quoted.Escaped) { throw (New-SfYamlError $Row 'has a key with an escape in it') }
        return [pscustomobject]@{ Key = $quoted.Value; Tail = $m.Groups[1].Value }
    }
    if ($Rest -cmatch '^[,\[\]{}#&*!|>%@`]' -or $Rest -cmatch '^[-?:]( |$)') { return $null }
    $colon = [regex]::Match($Rest, ':( |$)')
    $comment = $Rest.IndexOf(' #', [System.StringComparison]::Ordinal)
    if (-not $colon.Success -or ($comment -ge 0 -and $comment -lt $colon.Index)) { return $null }
    [pscustomobject]@{ Key = $Rest.Substring(0, $colon.Index).TrimEnd(' '); Tail = $Rest.Substring($colon.Index + 1) }
}

function Read-SfYamlMap {
    <# The block mapping whose keys are at column $Column. #>
    param($State, [int]$Column, [int]$Depth)
    $pairs = [System.Collections.Generic.List[object]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    while (Move-SfYamlToContent $State) {
        $line = $State.Lines[$State.Row]
        $indent = Get-SfYamlIndent $line
        if ($indent -lt $Column) { break }
        if ($indent -gt $Column) { throw (New-SfYamlError $State.Row 'has an indent that does not agree with the lines above it') }
        $key = Split-SfYamlKey $line.Substring($Column) $State.Row
        if (-not $key) { throw (New-SfYamlError $State.Row 'is not a key that the factory can read') }
        if (-not $seen.Add($key.Key)) { throw (New-SfYamlError $State.Row 'has a key that is there two times') }
        $pairs.Add([pscustomobject]@{ Key = $key.Key; Value = (Read-SfYamlValue $State $key.Tail $Column $true $Depth) })
    }
    [pscustomobject]@{ Kind = 'map'; Pairs = $pairs.ToArray() }
}

function Read-SfYamlList {
    <# The block list whose dashes are at column $Column. #>
    param($State, [int]$Column, [int]$Depth)
    $items = [System.Collections.Generic.List[object]]::new()
    while (Move-SfYamlToContent $State) {
        $line = $State.Lines[$State.Row]
        $indent = Get-SfYamlIndent $line
        if ($indent -lt $Column) { break }
        $m = [regex]::Match($line.Substring($Column), '^-( +|$)')
        # A key at the column of the dashes: the list was the value of a key
        # at the same column, and the mapping goes on. A deeper line that is
        # no item goes back too: the mapping around the list refuses it.
        if (-not $m.Success) { break }
        $rest = $line.Substring($Column + $m.Length)
        # Length, because -eq says that a text of only U+200B is empty.
        if (-not $rest.Length -or $rest[0] -eq [char]'#') { $items.Add((Read-SfYamlValue $State '' $Column $false $Depth)); continue }
        # "- key: value" starts a node at the column of the key: the dash
        # becomes a space, and the node reads its own lines.
        $at = $Column + $m.Length
        $State.Lines[$State.Row] = (' ' * $at) + $rest
        $items.Add((Read-SfYamlNode $State $at $Column ($Depth + 1)))
    }
    [pscustomobject]@{ Kind = 'list'; Items = $items.ToArray() }
}

function Read-SfYamlNode {
    <# The node that starts at column $At of the current line, in a parent at column $Parent. #>
    param($State, [int]$At, [int]$Parent, [int]$Depth)
    # Each level of mappings and lists comes through here, so one limit holds
    # them all: a text of ten thousand levels must not end the process. An
    # alias is not a level: who follows one must bound its own walk.
    if ($Depth -gt 40) { throw (New-SfYamlError $State.Row 'is too deep') }
    $rest = $State.Lines[$State.Row].Substring($At)
    if ($rest -cmatch '^-( |$)') { return (Read-SfYamlList $State $At $Depth) }
    if (Split-SfYamlKey $rest $State.Row) { return (Read-SfYamlMap $State $At $Depth) }
    Read-SfYamlValue $State " $rest" $Parent $false $Depth
}

function Read-SfYamlValue {
    <#
        The value after a key or a dash. $Tail is the text on the current
        line, $Parent the column of the key or the dash. -OfKey: a list under
        a key can have its dashes at the key's own column.
    #>
    param($State, [AllowEmptyString()][string]$Tail, [int]$Parent, [bool]$OfKey, [int]$Depth)
    $row = $State.Row
    if (Test-SfYamlBlank $Tail) {
        $State.Row++
        if (-not (Move-SfYamlToContent $State)) { return (New-SfYamlScalar '' 'empty') }
        $line = $State.Lines[$State.Row]
        $indent = Get-SfYamlIndent $line
        if ($indent -gt $Parent) { return (Read-SfYamlNode $State $indent $Parent ($Depth + 1)) }
        if ($OfKey -and $indent -eq $Parent -and $line.Substring($indent) -cmatch '^-( |$)') { return (Read-SfYamlList $State $indent ($Depth + 1)) }
        return (New-SfYamlScalar '' 'empty')
    }
    # The spaces at the end of the line are nothing, and without them $Tail is
    # the end of the line itself: the place of a bracket is counted from there.
    $State.Lines[$row] = $State.Lines[$row].TrimEnd(' ')
    $text = $Tail.Trim(' ')
    $first = $text[0]

    if ($first -eq [char]'|' -or $first -eq [char]'>') {
        if ($text -cnotmatch '^[|>][+-]?( +#.*)?$') { throw (New-SfYamlError $row 'starts a block text in a form that the factory does not read') }
        return (Read-SfYamlBlockText $State $Parent $(if ($first -eq [char]'|') { 'block' } else { 'folded' }))
    }
    if ($first -eq [char]'"' -or $first -eq [char]"'") {
        $quoted = Read-SfYamlQuoted $text 0 $row
        if (-not (Test-SfYamlBlank $text.Substring($quoted.End))) { throw (New-SfYamlError $row 'has text after a quoted value') }
        $State.Row++
        return (New-SfYamlScalar $quoted.Value 'quoted' $quoted.Text)
    }
    if ($first -eq [char]'[' -or $first -eq [char]'{') {
        $cursor = [pscustomobject]@{ State = $State; Column = $State.Lines[$row].Length - $text.Length }
        $node = Read-SfYamlFlow $cursor ($Depth + 1)
        if (-not (Test-SfYamlBlank $State.Lines[$State.Row].Substring($cursor.Column))) { throw (New-SfYamlError $State.Row 'has text after a value in brackets') }
        $State.Row++
        return $node
    }
    if ($first -eq [char]'&') {
        $m = [regex]::Match($text, '^&([A-Za-z0-9_-]+)(?: +(.*))?$')
        if (-not $m.Success) { throw (New-SfYamlError $row 'has an anchor that the factory does not read') }
        $after = $m.Groups[2].Value
        if ($after -cmatch '^[&*]') { throw (New-SfYamlError $row 'has an anchor that the factory does not read') }
        $node = Read-SfYamlValue $State $(if ($after) { " $after" } else { '' }) $Parent $OfKey ($Depth + 1)
        # Which of two anchors with one name an alias means depends on the
        # reader's order, so a second one is not read. A name that differs only
        # in case is a second one here too: the table does not see case.
        $name = $m.Groups[1].Value
        if ($State.Anchors.ContainsKey($name)) { throw (New-SfYamlError $row 'uses an anchor name a second time') }
        $State.Anchors[$name] = [pscustomobject]@{ Name = $name; Node = $node }
        return $node
    }
    if ($first -eq [char]'*') {
        $m = [regex]::Match($text, '^\*([A-Za-z0-9_-]+)( +#.*)?$')
        if (-not $m.Success) { throw (New-SfYamlError $row 'has an alias that the factory does not read') }
        $State.Row++
        return (Get-SfYamlAlias $State $m.Groups[1].Value $row)
    }
    Read-SfYamlPlain $State $text $Parent
}

function Get-SfYamlAlias {
    <# The alias node of an anchor that the text defined before. #>
    param($State, [string]$Name, [int]$Row)
    $anchor = $State.Anchors[$Name]
    if ($null -eq $anchor -or $anchor.Name -cne $Name) { throw (New-SfYamlError $Row 'has an alias with no anchor before it') }
    [pscustomobject]@{ Kind = 'alias'; Name = $anchor.Name; Target = $anchor.Node }
}

function Read-SfYamlPlain {
    <#
        A plain value, with the deeper lines that continue it. A comment ends
        it. A ": " in it is an error in YAML, so it is not read here. The end
        of a line is a space, and each empty line after it is a line break
        (YAML 1.2.2, section 6.5, Line Folding).
    #>
    param($State, [string]$Text, [int]$Parent)
    if ($Text -cmatch '^[,\[\]{}#&*!|>''"%@`]' -or $Text -cmatch '^[-?:]( |$)') { throw (New-SfYamlError $State.Row 'has a value that the factory cannot read') }
    $parts = [System.Collections.Generic.List[string]]::new()
    $join = ''
    $piece = $Text
    while ($true) {
        $comment = $piece.IndexOf(' #', [System.StringComparison]::Ordinal)
        if ($comment -ge 0) { $piece = $piece.Substring(0, $comment) }
        if ($piece -cmatch ':( |$)') { throw (New-SfYamlError $State.Row 'has a colon in a value with no quotes') }
        $parts.Add($join + $piece.Trim(' '))
        $State.Row++
        if ($comment -ge 0) { break }
        $next = $State.Row
        while ($next -lt $State.Lines.Count -and $State.Lines[$next] -cmatch '^ *$') { $next++ }
        if ($next -ge $State.Lines.Count -or (Get-SfYamlIndent $State.Lines[$next]) -le $Parent -or $State.Lines[$next] -cmatch '^ *#') { break }
        if ($State.Lines[$next].Contains("`t")) { throw (New-SfYamlError $next 'has a tab') }
        $join = if ($next -eq $State.Row) { ' ' } else { "`n" * ($next - $State.Row) }
        $State.Row = $next
        $piece = $State.Lines[$next].Trim(' ')
    }
    New-SfYamlScalar ($parts -join '') 'plain'
}

function Read-SfYamlBlockText {
    <#
        The text under | or >: the lines at the indent of its first line with
        content, or deeper. That indent is deeper than $Parent, the column of
        the key or the dash, so a line at the key's own column is never text.
        Value is the lines with that indent removed, one line break between
        them (also for >), and no empty line at the end. $Style is block for |
        and folded for >: GitHub reads another text than Value for a folded one.
    #>
    param($State, [int]$Parent, [string]$Style)
    $State.Row++
    $indent = -1
    $blank = 0
    $body = [System.Collections.Generic.List[string]]::new()
    while ($State.Row -lt $State.Lines.Count) {
        $line = $State.Lines[$State.Row]
        if ($line -cmatch '^ *$') {
            if ($indent -lt 0) { $blank = [Math]::Max($blank, $line.Length) }
            $body.Add($(if ($indent -ge 0 -and $line.Length -gt $indent) { $line.Substring($indent) } else { '' }))
            $State.Row++
            continue
        }
        $own = Get-SfYamlIndent $line
        if ($indent -lt 0) {
            if ($own -le $Parent) { break }
            # YAML does not allow it, and some readers then take the longer
            # indent: the text would end before this line.
            if ($blank -gt $own) { throw (New-SfYamlError $State.Row 'is less indented than an empty line before it') }
            $indent = $own
        }
        elseif ($own -lt $indent) { break }
        $body.Add($line.Substring($indent))
        $State.Row++
    }
    New-SfYamlScalar (($body -join "`n").TrimEnd("`n")) $Style
}

function Move-SfYamlFlow {
    <# Moves to the next character inside brackets, over spaces, comments and line ends, and gives it. #>
    param($Cursor)
    $state = $Cursor.State
    while ($true) {
        $line = $state.Lines[$state.Row]
        while ($Cursor.Column -lt $line.Length -and $line[$Cursor.Column] -eq [char]' ') { $Cursor.Column++ }
        if ($Cursor.Column -lt $line.Length -and -not ($line[$Cursor.Column] -eq [char]'#' -and ($Cursor.Column -eq 0 -or $line[$Cursor.Column - 1] -eq [char]' '))) { return $line[$Cursor.Column] }
        $state.Row++
        $Cursor.Column = 0
        if (-not (Move-SfYamlToContent $state)) { throw 'workflow-yaml: a bracket in it does not end' }
    }
}

function Read-SfYamlFlow {
    <#
        One node inside brackets, or the bracket itself, at the cursor. A
        plain value there ends at the end of its line. An anchor in brackets,
        and a key in a list ([a: 1]), are not read.
    #>
    param($Cursor, [int]$Depth)
    $state = $Cursor.State
    if ($Depth -gt 40) { throw (New-SfYamlError $state.Row 'is too deep') }
    $char = Move-SfYamlFlow $Cursor
    $line = $state.Lines[$state.Row]

    if ($char -eq [char]'[') {
        $Cursor.Column++
        $items = [System.Collections.Generic.List[object]]::new()
        while ((Move-SfYamlFlow $Cursor) -ne [char]']') {
            $items.Add((Read-SfYamlFlow $Cursor ($Depth + 1)))
            $end = Move-SfYamlFlow $Cursor
            if ($end -eq [char]',') { $Cursor.Column++ }
            elseif ($end -ne [char]']') { throw (New-SfYamlError $state.Row 'has a list in brackets that the factory cannot read') }
        }
        $Cursor.Column++
        return [pscustomobject]@{ Kind = 'list'; Items = $items.ToArray() }
    }
    if ($char -eq [char]'{') {
        $Cursor.Column++
        $pairs = [System.Collections.Generic.List[object]]::new()
        $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        while (($start = Move-SfYamlFlow $Cursor) -ne [char]'}') {
            $keyLine = $state.Lines[$state.Row]
            if ($start -eq [char]'"' -and (Read-SfYamlQuoted $keyLine $Cursor.Column $state.Row).Escaped) { throw (New-SfYamlError $state.Row 'has a key with an escape in it') }
            $key = Read-SfYamlFlow $Cursor ($Depth + 1)
            # "{a:1}" is one text to one reader and a key to another.
            if ($key.Kind -cne 'scalar' -or ($key.Style -ceq 'plain' -and $key.Value.Contains(':'))) { throw (New-SfYamlError $state.Row 'has a key in brackets that the factory cannot read') }
            if (-not $seen.Add($key.Value)) { throw (New-SfYamlError $state.Row 'has a key that is there two times') }
            $value = New-SfYamlScalar '' 'empty'
            $end = Move-SfYamlFlow $Cursor
            if ($end -eq [char]':') {
                $Cursor.Column++
                if ((Move-SfYamlFlow $Cursor) -notin [char]',', [char]'}') { $value = Read-SfYamlFlow $Cursor ($Depth + 1) }
                $end = Move-SfYamlFlow $Cursor
            }
            $pairs.Add([pscustomobject]@{ Key = $key.Value; Value = $value })
            if ($end -eq [char]',') { $Cursor.Column++ }
            elseif ($end -ne [char]'}') { throw (New-SfYamlError $state.Row 'has a mapping in brackets that the factory cannot read') }
        }
        $Cursor.Column++
        return [pscustomobject]@{ Kind = 'map'; Pairs = $pairs.ToArray() }
    }
    if ($char -eq [char]'"' -or $char -eq [char]"'") {
        $quoted = Read-SfYamlQuoted $line $Cursor.Column $state.Row
        $Cursor.Column = $quoted.End
        return (New-SfYamlScalar $quoted.Value 'quoted' $quoted.Text)
    }
    if ($char -eq [char]'*') {
        $m = [regex]::Match($line.Substring($Cursor.Column), '^\*([A-Za-z0-9_-]+)(?=[ ,\]}]|$)')
        if (-not $m.Success) { throw (New-SfYamlError $state.Row 'has an alias that the factory does not read') }
        $Cursor.Column += $m.Length
        return (Get-SfYamlAlias $state $m.Groups[1].Value $state.Row)
    }
    # A plain value ends at a bracket, a comma, a comment, or a colon with a
    # space, a bracket, a comma or the end of the line after it.
    $m = [regex]::Match($line.Substring($Cursor.Column), '^(?![,\[\]{}#&*!|>''"%@`]|[-?:](?:[ ,\[\]{}]|$))(?:[^,\[\]{}: ]|:(?![ ,\[\]{}]|$)| (?!#))+')
    if (-not $m.Success) { throw (New-SfYamlError $state.Row 'has a value in brackets that the factory cannot read') }
    $Cursor.Column += $m.Length
    New-SfYamlScalar $m.Value.Trim(' ') 'plain'
}
