# The writer's side of a record comment (SF-RECORD-WRITE-1; design section 5,
# Who writes each record). Get-SfJobRecord (New-SfMergeProof.ps1) is the one
# reader. Pure: no call leaves the process (CLAUDE.md hard rule 2).
#
# The reviewer and the security reviewer post their own records, with their
# own identity. The coordinator never posts a record: a record with the
# coordinator's login is refused when the factory merges by itself
# (SF-VERDICT-SOURCE-1), and a coordinator source that can write a review
# would join two roles that design section 5 keeps apart.
#
# Each word of a record comes from one place: the verdict words from
# Get-SfRecordVerdictText (the guard and the step table read them too), the
# gaming words from Get-SfGamingAnswerText, and the record line from
# New-SfRecordLine (the start record gives it to the reviewer).

function Get-SfRecordVerdictText {
    <#
        The verdict words of a record's first line, "Verdict: <word>":
        SHIP passes a review, CLEAN passes a security pass, and FIX FIRST is
        the other verdict of both. The guard, the step table, the writer of
        a record comment and the bootstrap's reviewer agents take the words
        from here (design section 5, Who writes each record).
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Ship = 'SHIP'; Clean = 'CLEAN'; FixFirst = 'FIX FIRST' }
}

function Get-SfRecordPassVerdict {
    <# The one verdict word that passes a record of this kind: SHIP for a review, CLEAN for a security pass. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer')][string]$Kind)
    $words = Get-SfRecordVerdictText
    if ($Kind -ceq 'reviewer') { return $words.Ship }
    $words.Clean
}

function Get-SfRecordCommentLimit {
    <#
        The most bytes (UTF-8) of a record comment. GitHub's documentation of
        the comment call gives no limit
        (https://docs.github.com/en/rest/issues/comments, read 2026-12-31), and
        no measurement of the factory has one. A limit of 65,536 characters is
        often named: not verified. So this limit is below it, and it counts
        bytes, which are never fewer than the characters.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    60000
}

function New-SfRecordLine {
    <#
        The record line of a review or a security pass on one commit:
        <!-- software-factory:record kind=<kind> commit=<commit id> -->.
        The form that Get-SfJobRecord reads. The start record gives this
        line to the reviewer (New-SfWorkerStartRecord), and the reviewer
        ends its record with it.

        A test record names its base commit too, and only a test record
        does (SF-TEST-RECORD-WRITER-1; the reader reads any other case as Not
        known): <!-- software-factory:record kind=testRecord commit=<head
        commit id> base=<merge base commit id> -->. ConvertTo-SfTestRecordComment
        ends the test record with it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer', 'testRecord')][string]$Kind,
        [Parameter(Mandatory)][string]$Commit,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Base
    )
    if ($Commit -cnotmatch '^[0-9a-f]{40}$') { throw "A record line needs a full commit id, not '$Commit'." }
    if ($Kind -ceq 'testRecord') {
        if ($Base -cnotmatch '^[0-9a-f]{40}$') { throw "A test record line needs the full commit id of its base, not '$Base'." }
        return "<!-- software-factory:record kind=testRecord commit=$Commit base=$Base -->"
    }
    if ($Base) { throw 'Only a test record line names a base commit.' }
    "<!-- software-factory:record kind=$Kind commit=$Commit -->"
}

function ConvertTo-SfRecordComment {
    <#
    .SYNOPSIS
        The body of a record comment, from a reviewer's report and the
        record line of its start record.
    .DESCRIPTION
        For a part that posts a report for a reviewer (design section 5,
        Who writes each record). The body is the report, then the record
        line as the last line. Line ends become one line feed, and the
        spaces at the end of each line go.

        Returns Body, or Problem (a "Not known:" sentence) with no body when
        the report is not a record that the reader takes as the reviewer
        meant it:
        - the first line is not "Verdict: <word>" with one of the two words
          of the kind (SHIP or FIX FIRST for a review, CLEAN or FIX FIRST
          for a security pass);
        - a review with no Gaming line, or a report with two (the case of
          the word ignored, as the reader does), or a Gaming line that is
          not one of the two answers of Get-SfGamingAnswerText;
        - a report that has a record line already: the reader reads two
          record lines as Not known;
        - a record line that is not of this kind, or not the form that
          New-SfRecordLine writes.
        A refused report gives no record: the reviewer posts the end record
        with failed.

        This function does not read the tables of what the reviewer read
        (Test-SfReviewTable). They need the list of the changed files, so
        Publish-SfReviewRecord checks them.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer')][string]$Kind,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Report,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RecordLine
    )
    $refuse = { param($why) [pscustomobject]@{ Body = $null; Problem = "Not known: the report is not a record. $why" } }
    $line = if ($null -ne $RecordLine) { $RecordLine.Trim() } else { '' }
    if ($line -cnotmatch "^<!-- software-factory:record kind=$Kind commit=[0-9a-f]{40} -->$") {
        return (& $refuse "The record line is not a record line of the kind $Kind.")
    }
    $lines = @(([string]$Report -replace '\r\n?', "`n").TrimEnd("`n").Split("`n") | ForEach-Object { $_.TrimEnd() })
    if (-not $lines.Count -or -not $lines[0]) { return (& $refuse 'The report is empty, or its first line is empty.') }

    $words = Get-SfRecordVerdictText
    $allowed = @((Get-SfRecordPassVerdict -Kind $Kind), $words.FixFirst)
    if ($lines[0] -cnotmatch '^Verdict: (?<word>.+)$' -or $allowed -cnotcontains $Matches['word']) {
        return (& $refuse ('The first line is not "Verdict: {0}" or "Verdict: {1}".' -f $allowed[0], $allowed[1]))
    }
    # The reader trims each line before it looks for a record line or a
    # Gaming line, so the writer does the same.
    if (@($lines | Where-Object { $_.Trim() -clike '<!-- software-factory:record*' }).Count) {
        return (& $refuse 'The report has a record line already.')
    }
    $gamingLines = @($lines | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^gaming:' })
    if ($gamingLines.Count -gt 1) { return (& $refuse 'The report has more than one Gaming line.') }
    if ($Kind -ceq 'reviewer' -and $gamingLines.Count -ne 1) { return (& $refuse 'The review has no Gaming line.') }
    $answers = Get-SfGamingAnswerText
    if ($gamingLines.Count -eq 1 -and @($answers.Solves, $answers.Games) -cnotcontains $gamingLines[0].Substring('Gaming:'.Length).Trim()) {
        return (& $refuse ('The Gaming line is not "Gaming: {0}" or "Gaming: {1}".' -f $answers.Solves, $answers.Games))
    }

    [pscustomobject]@{ Body = (($lines + $line) -join "`n") + "`n"; Problem = $null }
}
