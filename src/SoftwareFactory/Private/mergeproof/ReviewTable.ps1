# The tables of a review report that show what the reviewer read (design
# section 5, What a reviewer read; SF-REVIEW-READS-ALL-1). Pure: no call leaves
# the process (CLAUDE.md hard rule 2).
#
# Publish-SfReviewRecord checks each report with Test-SfReviewTable before it
# posts, so a report with a wrong table is never a record.
# tools/Test-SfReviewReport.ps1 uses the same rules for this repository.
#
# A file name comes from the branch, so it is data and can be hostile. No row
# starts with a name. A name that this file gives back goes through
# ConvertTo-SfReviewFileName, so it is one line and hides no character. Names
# are compared ordinally: @{} and -eq do not see each difference
# (powershell-traps).

function Get-SfReviewTableWord {
    <# The words of a row of files-read. The agent files name the same words (tests/unit/ReadingRule.Tests.ps1). #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    'full', 'deleted', 'binary', 'submodule', 'generated', 'part'
}

function Get-SfReviewTableForm {
    <# The form of the tables of one kind of report, as lines. A refusal shows it. #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer')][string]$Kind)
    $fence = '`' * 3
    'The form is below. Write one row for each changed file, with one of the words: ' + ((Get-SfReviewTableWord) -join ', ') + '.'
    "${fence}files-read"
    'full <file>'
    $fence
    if ($Kind -ceq 'reviewer') {
        'Write one row for each new or changed sentence, label or claim, or the one row none.'
        "${fence}claims"
        'proved <file>:<line> <- <file>:<line>'
        'not-proved <file>:<line>'
        $fence
    }
}

function ConvertTo-SfReviewFileName {
    <#
        A file name as one line that hides nothing. An ordinary name stays as
        it is. Any other name is in double quotes with the escapes of git
        (core.quotePath), each byte outside ASCII as an octal number. That is
        so for a quote, a backslash, a control or format character, a letter
        that shows as nothing, a space at an end, a letter that is not in its
        composed form, and the 4 signs that an old console prints as a line
        break (ConvertTo-SfWorkerJobTextLine).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Name)
    $odd = '["\\]|[\p{C}\p{Zl}\p{Zp}]|[\p{Zs}-[ ]]|[\uFE00-\uFE0F\u034F\u115F\u1160\u17B4\u17B5\u180B-\u180F\u2800\u3164\uFFA0]|[\u25D9\u266A\u2642\u2640]|\A | \z|\A\z'
    # \p{C} holds a lone surrogate, on which IsNormalized throws.
    if ($Name -cnotmatch $odd -and $Name.IsNormalized()) { return $Name }
    $out = [System.Text.StringBuilder]::new('"')
    foreach ($byte in [System.Text.Encoding]::UTF8.GetBytes($Name)) {
        $null = if ($byte -eq 0x22 -or $byte -eq 0x5C) { $out.Append('\').Append([char]$byte) }
        elseif ($byte -ge 0x20 -and $byte -lt 0x7F) { $out.Append([char]$byte) }
        else { $out.Append('\').Append([Convert]::ToString([int]$byte, 8).PadLeft(3, '0')) }
    }
    $out.Append('"').ToString()
}

function ConvertFrom-SfReviewFileName {
    <#
        The real file name of a name in a table: the text itself, or the text
        in double quotes with the escapes of git. $null when a quoted name is
        not in that form, or its bytes are not UTF-8.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    if (-not $Text) { return $null }
    if ($Text[0] -ne '"') { return $Text }
    if ($Text -cnotmatch '\A"((?:[^"\\]|\\(?:[abtnvfr"\\]|[0-3][0-7][0-7]))+)"\z') { return $null }
    $signs = 'abtnvfr'
    $bytes = [System.Collections.Generic.List[byte]]::new()
    foreach ($m in [regex]::Matches($Matches[1], '\\([0-3][0-7][0-7])|\\(.)|[^\\]+')) {
        if ($m.Groups[1].Success) { $bytes.Add([Convert]::ToByte($m.Groups[1].Value, 8)) }
        elseif ($m.Groups[2].Success) {
            # The signs are the bytes 7 to 13, in the order of git.
            $at = $signs.IndexOf($m.Groups[2].Value, [System.StringComparison]::Ordinal)
            $bytes.Add([byte]$(if ($at -ge 0) { @(7, 8, 9, 10, 11, 12, 13)[$at] } else { [int]$m.Groups[2].Value[0] }))
        }
        else { $bytes.AddRange([System.Text.Encoding]::UTF8.GetBytes($m.Value)) }
    }
    try { [System.Text.UTF8Encoding]::new($false, $true).GetString($bytes.ToArray()) }
    catch { $null }
}

function ConvertTo-SfReviewChangedFile {
    <#
        The changed files of a branch from GitHub's compare of the rules commit
        with the start commit. Returns Files (path, previousPath, removed and
        changes of each) and Reason. With a Reason, the list is Not known and
        Files is $null (hard rule 13): no list, an empty list, a file whose
        name, status or count of changed lines is missing, one name two times,
        or a list that GitHub can cut short (Get-SfCompareFileLimit).
        -Complete: the list comes from git (ConvertFrom-SfGitChangedFile),
        which cuts nothing short.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Compare, [Parameter()][switch]$Complete)
    $notKnown = { param($why) [pscustomobject]@{ Files = $null; Reason = $why } }
    $unread = 'The command could not read the list of the changed files of the branch.'
    if ($Compare -isnot [System.Collections.IDictionary]) { return (& $notKnown $unread) }
    # Never through the output of an if: that makes one file of a list of one.
    $list = $Compare['files']
    if ($list -isnot [System.Collections.IList] -or -not $list.Count) { return (& $notKnown $unread) }
    $limit = Get-SfCompareFileLimit
    if (-not $Complete -and $list.Count -ge $limit) { return (& $notKnown "The branch changes $limit files or more, so the command cannot read the whole list. Split the item into smaller items.") }
    # The one reading of a changed file for the whole factory gives the names.
    $names = ConvertTo-SfMergeProofChangedFile -Files $list -ExpectedCount $list.Count
    if ($null -eq $names) { return (& $notKnown $unread) }
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $files = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $list.Count; $i++) {
        $status = $list[$i]['status']
        $changes = $list[$i]['changes']
        if ($status -isnot [string] -or -not $status -or ($changes -isnot [int] -and $changes -isnot [long]) -or -not $seen.Add($names[$i]['path'])) { return (& $notKnown $unread) }
        $files.Add([pscustomobject]@{ path = $names[$i]['path']; previousPath = $names[$i]['previousPath']; removed = (Test-SfSameText $status 'removed'); changes = $changes })
    }
    [pscustomobject]@{ Files = $files.ToArray(); Reason = $null }
}

function ConvertFrom-SfGitChangedFile {
    <#
        The output of `git diff --name-status -z -M` and `git diff --numstat -z
        -M` for one range, in the shape of GitHub's compare. A file that git
        counts as binary has 0 changed lines, as at GitHub. $null when the two
        lists do not have the same files.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$NameStatus, [Parameter(Mandatory)][AllowEmptyString()][string]$NumStat)
    # Every entry ends with a NUL, so the last part is empty.
    $counts = [System.Collections.Generic.Dictionary[string, int]]::new([System.StringComparer]::Ordinal)
    $parts = $NumStat.Split([char]0)
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $cells = $parts[$i].Split([char]9, 3)
        if ($cells.Count -ne 3) { return $null }
        # A renamed file has an empty name here, then its old and new name.
        $path = if ($cells[2]) { $cells[2] } else { $i += 2; $parts[$i] }
        $counts[$path] = if ($cells[0] -ceq '-') { 0 } else { [int]$cells[0] + [int]$cells[1] }
    }
    $files = [System.Collections.Generic.List[object]]::new()
    $parts = $NameStatus.Split([char]0)
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $sign = $parts[$i]
        $file = @{ status = $(if ($sign -ceq 'D') { 'removed' } else { 'modified' }) }
        if ($sign -cmatch '^[RC]') { $i++; $file['previous_filename'] = $parts[$i] }
        $i++
        $file['filename'] = $parts[$i]
        if (-not $counts.ContainsKey($parts[$i])) { return $null }
        $file['changes'] = $counts[$parts[$i]]
        $files.Add($file)
    }
    if ($files.Count -ne $counts.get_Count()) { return $null }
    @{ files = $files.ToArray() }
}

function Get-SfReviewTableBlock {
    <#
        One table of a report: State (none, many, open or ok), Rows (its rows
        with no space at an end, the empty ones left out), and From and To
        (the numbers of its first and last line).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines, [Parameter(Mandatory)][ValidateSet('files-read', 'claims')][string]$Name)
    $answer = { param($state, $rows, $from, $to) [pscustomobject]@{ State = $state; Rows = [string[]]@($rows); From = $from; To = $to } }
    $fence = '`' * 3
    $starts = @(for ($i = 0; $i -lt $Lines.Count; $i++) { if (Test-SfSameText $Lines[$i].Trim() "$fence$Name") { $i } })
    if (-not $starts.Count) { return (& $answer 'none' @()) }
    if ($starts.Count -gt 1) { return (& $answer 'many' @()) }
    $rows = [System.Collections.Generic.List[string]]::new()
    for ($i = $starts[0] + 1; $i -lt $Lines.Count; $i++) {
        $row = $Lines[$i].Trim()
        if (Test-SfSameText $row $fence) { return (& $answer 'ok' $rows.ToArray() $starts[0] $i) }
        if ($row) { $rows.Add($row) }
    }
    & $answer 'open' @()
}

function Remove-SfReviewTable {
    <#
        A report without its two tables, for a reader of the findings: a row
        is no finding, and a file name can hold the words of one. A table with
        no end stays, so the reader never loses the lines after it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Report)
    $lines = @($Report -split '\r?\n')
    foreach ($name in 'files-read', 'claims') {
        $block = Get-SfReviewTableBlock -Lines $lines -Name $name
        if ($block.State -cne 'ok') { continue }
        $lines = @($lines | Select-Object -First $block.From) + @('') + @($lines | Select-Object -Skip ($block.To + 1))
    }
    $lines -join "`n"
}

function Test-SfReviewTable {
    <#
    .SYNOPSIS
        Whether the tables of a report name each changed file and prove each
        claim.
    .DESCRIPTION
        -Files: from ConvertTo-SfReviewChangedFile. Returns Problem ($null, or
        one sentence) and Lines: each problem on a line that starts with "| ",
        then the form of the tables. All the problems of a report are in one
        answer, so one correction is enough. A file name in a line went through
        ConvertTo-SfReviewFileName. The lines have a limit of about 20,000
        characters, and then say how many problems are left out.

        Passes says if the verdict can pass. With FIX FIRST the claims are not
        checked: the review has a finding, and a wrong row must not hold it
        back.

        -Allowed: names that a row can have and that need no row.

        The tables say what the reviewer read. Nothing here can tell if that
        is true (design section 5).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer')][string]$Kind,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Report,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Files,
        [Parameter()][AllowEmptyCollection()][string[]]$Allowed = @()
    )
    $lines = @(([string]$Report -replace '\r\n?', "`n").Split("`n"))
    # Each other first line counts as a pass: a word that this check cannot
    # read must not open a way around it.
    $passes = -not (Test-SfSameText $lines[0].TrimEnd() ('Verdict: ' + (Get-SfRecordVerdictText).FixFirst))
    $problems = [System.Collections.Generic.List[string]]::new()
    $say = { param([string]$What, $Name) $problems.Add('| ' + $What + $(if ($null -ne $Name) { ': ' + (ConvertTo-SfReviewFileName -Name $Name) } else { '.' })) }
    $open = {
        param([string]$Name)
        $block = Get-SfReviewTableBlock -Lines $lines -Name $Name
        switch -CaseSensitive ($block.State) {
            'none' { & $say "The report has no $Name table" }
            'many' { & $say "The report has two or more $Name tables" }
            'open' { & $say "The $Name table has no last line" }
        }
        $block
    }

    $changed = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($f in $Files) { $changed[$f.path] = $f }
    $oldNames = [System.Collections.Generic.HashSet[string]]::new([string[]](@($Files | Where-Object { $_.previousPath } | ForEach-Object { $_.previousPath }) + $Allowed), [System.StringComparer]::Ordinal)

    # ---- the files ----
    $block = & $open 'files-read'
    $named = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $words = Get-SfReviewTableWord
    for ($i = 0; $i -lt $block.Rows.Count; $i++) {
        $path = $null
        if ($block.Rows[$i] -cmatch ('\A(?<word>' + ($words -join '|') + ') +(?<name>.+)\z')) {
            $word = $Matches['word']
            $path = ConvertFrom-SfReviewFileName -Text $Matches['name']
        }
        if ($null -eq $path -or $path -ceq '') { & $say "Row $($i + 1) of files-read has no readable word or file name"; continue }
        $file = $null
        if (-not $changed.TryGetValue($path, [ref]$file)) {
            # git can show a renamed file as one deleted and one added file.
            if (-not $oldNames.Contains($path)) { & $say 'This file is not in the change' $path }
            continue
        }
        if (-not $named.Add($path)) { & $say 'Two rows for this file' $path; continue }
        if ($word -ceq 'deleted' -and -not $file.removed) { & $say 'GitHub does not list this file as removed' $path }
        if ($word -ceq 'binary' -and $file.changes -gt 0) { & $say 'GitHub counts changed lines in this file, so it is not binary' $path }
        # One line for the old commit and one for the new. Git has that count.
        # The count of GitHub is not measured, so 0 is taken too.
        if ($word -ceq 'submodule' -and $file.changes -gt 2) { & $say 'GitHub counts more than 2 changed lines in this file, so it is not a submodule' $path }
        if ($word -ceq 'part' -and $passes) { & $say 'The report passes, and the reviewer read this file in part' $path }
    }
    foreach ($f in $Files) { if (-not $named.Contains($f.path)) { & $say 'No row for this file' $f.path } }

    # ---- the claims ----
    if ($Kind -ceq 'reviewer' -and $passes) {
        $block = & $open 'claims'
        if ($block.State -ceq 'ok' -and -not $block.Rows.Count) { & $say 'The claims table has no row' }
        for ($i = 0; $i -lt $block.Rows.Count; $i++) {
            $row = $block.Rows[$i]
            if ($block.Rows.Count -eq 1 -and (Test-SfSameText $row 'none')) { continue }
            # A file name can hold the arrow: each place where the row can
            # split is tried, and the one with a changed file counts.
            $places = @(
                if ($row -cmatch '\Anot-proved +(?<claim>.+)\z') { $Matches['claim'] }
                elseif ($row -cmatch '\Aproved +(?<rest>.+)\z') {
                    $rest = $Matches['rest']
                    foreach ($m in [regex]::Matches($rest, ' <- ')) {
                        if ($rest.Substring($m.Index + 4) -cmatch '\A(?:\S.*:[0-9]+(?:-[0-9]+)?|https://\S+)\z') { $rest.Substring(0, $m.Index) }
                    }
                }
            )
            $claims = @($places | ForEach-Object { if ($_ -cmatch '\A(?<name>.+):[0-9]+(?:-[0-9]+)?\z') { ConvertFrom-SfReviewFileName -Text $Matches['name'] } } | Where-Object { $_ })
            if (-not $claims.Count) { & $say "Row $($i + 1) of claims is not in the form of the table"; continue }
            $known = @($claims | Where-Object { $changed.ContainsKey($_) })
            if (-not $known.Count) { & $say 'This claim is in a file that is not in the change' $claims[0]; continue }
            if ($row.StartsWith('not-proved', [System.StringComparison]::Ordinal)) { & $say 'The report passes, and a claim in this file has no proof' $known[0] }
        }
    }

    if (-not $problems.Count) { return [pscustomobject]@{ Problem = $null; Passes = $passes; Lines = [string[]]@() } }
    $shown = [System.Collections.Generic.List[string]]::new()
    $length = 0
    foreach ($line in $problems) {
        $length += $line.Length
        if ($length -gt 20000) { break }
        $shown.Add($line)
    }
    if ($shown.Count -lt $problems.Count) { $shown.Add("| $($problems.Count - $shown.Count) more problems are not in this answer.") }
    [pscustomobject]@{ Problem = 'The tables of what the reviewer read are not correct.'; Passes = $passes; Lines = [string[]]($shown.ToArray() + @(Get-SfReviewTableForm -Kind $Kind)) }
}
