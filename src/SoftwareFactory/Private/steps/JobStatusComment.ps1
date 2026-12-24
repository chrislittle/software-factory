# The one status comment on a job ticket (design section 4; SF-STEP-TABLE-1).
#
# The document is data with the schema schemas/job-status.schema.json (CLAUDE.md
# hard rule 1). In the comment body it is ONE fenced json block between two
# markers, under a few plain lines for the owner:
#
#   State: Review. Round 2 of 3.
#   The security reviewer runs on the head commit.
#   What "done" means:
#   1. <sentence>
#   2. <sentence>
#   <!-- software-factory:job-status -->
#   ```json
#   { ...the document... }
#   ```
#   <!-- /software-factory:job-status -->
#
# The reader reads only the block. It gives back "none" (no comment), "ok" with
# the document, or "not-known" with a reason (hard rule 13): a missing or extra
# marker, broken JSON, an unknown schemaVersion or a field the schema refuses is
# never read as a guess.
#
# Both are pure: no call leaves the process. Which comment is the status comment
# (the factory's own, found by its author) is the boundary's job, not this one.

function Get-SfJobStatusMarker {
    <# The two markers around the status block. #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{
        Start = '<!-- software-factory:job-status -->'
        End   = '<!-- /software-factory:job-status -->'
    }
}

function Get-SfJobStatusSchemaText {
    <# The job-status schema, read from schemas/ in the same clone as the module. #>
    [CmdletBinding()]
    param()
    $schemaPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' '..' '..' 'schemas' 'job-status.schema.json'))
    [System.IO.File]::ReadAllText($schemaPath)
}

function Test-SfJobStatusDocument {
    <#
        Checks one JSON text against the job-status schema. Returns the problems,
        one string each; empty means the schema accepts it. Test-Json's answer
        alone is not enough: it can answer True and still write an error
        (measured in tests/unit/Schemas.Tests.ps1, SF-MODULE-1), so every error
        it writes counts.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Json)
    $tjErrors = $null
    $ok = Test-Json -Json $Json -Schema (Get-SfJobStatusSchemaText) -ErrorAction SilentlyContinue -ErrorVariable tjErrors
    $messages = @($tjErrors | ForEach-Object { $_.Exception.Message })
    if (-not $ok -and -not $messages.Count) { $messages = @('Test-Json refused the document.') }
    $messages
}

function ConvertTo-SfStatusComment {
    <#
    .SYNOPSIS
        Writes the status comment body for one job-status document.
    .DESCRIPTION
        The same document always gives the same text, so the coordinator can
        compare it with the comment on GitHub and skip a write that changes
        nothing. It throws when the schema refuses the document, or when the
        reason holds a marker: a body with two blocks would read as not known.
        Inside the block, each angle bracket is written as its JSON escape
        (backslash, u, 003c or 003e), so no value can close a marker.
        The plain lines show what "done" means (design section 4;
        SF-DONE-MEANS-1). It throws when one of those sentences breaks a rule
        that the schema cannot check: a marker, a control character or more
        than 25 words.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Status)

    $marker = Get-SfJobStatusMarker
    $json = $Status | ConvertTo-Json -Depth 10 -EscapeHandling EscapeHtml
    $problems = @(Test-SfJobStatusDocument -Json $json)
    if ($problems.Count) {
        throw ('The job-status schema refuses this status document: ' + ($problems -join ' '))
    }
    $reasonText = [string]$Status['reason']
    if ($reasonText.Contains('<!--') -or $reasonText.Contains('-->')) {
        throw 'The status reason holds a comment marker. The status comment is not written.'
    }
    $doneLines = Get-SfDoneMeansStatusLine -Status $Status

    $stateWords = @{
        'to-sort' = 'To sort'; 'ready' = 'Ready'; 'building' = 'Building'; 'review' = 'Review'
        'ci' = 'CI'; 'merged' = 'Merged'; 'stopped' = 'Stopped'
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(('State: {0}. Round {1} of 3.' -f $stateWords[[string]$Status['state']], $Status['round']))
    $lines.Add($reasonText)
    if ($Status['needsOwner'] -eq $true) { $lines.Add('Waits for the owner.') }
    foreach ($doneLine in $doneLines) { $lines.Add($doneLine) }
    $lines.Add('')
    $lines.Add($marker.Start)
    $lines.Add('```json')
    $lines.Add(($json -replace "`r`n", "`n"))
    $lines.Add('```')
    $lines.Add($marker.End)
    ($lines -join "`n") + "`n"
}

function ConvertFrom-SfStatusComment {
    <#
    .SYNOPSIS
        Reads the job-status document back from a status comment body.
    .DESCRIPTION
        Returns an object with Result ('none', 'ok' or 'not-known'), Status (the
        document as a hashtable, only when Result is 'ok') and Reason (a plain
        sentence that starts "Not known:", only when Result is 'not-known').
        $null means the job ticket has no status comment: Result 'none'.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][object]$Body)

    if ($null -eq $Body) { return [pscustomobject]@{ Result = 'none'; Status = $null; Reason = $null } }
    $notKnown = { param($why) [pscustomobject]@{ Result = 'not-known'; Status = $null; Reason = "Not known: $why" } }

    $marker = Get-SfJobStatusMarker
    $text = ([string]$Body) -replace "`r`n", "`n"
    $starts = [regex]::Matches($text, [regex]::Escape($marker.Start)).Count
    $ends = [regex]::Matches($text, [regex]::Escape($marker.End)).Count
    $startAt = $text.IndexOf($marker.Start, [System.StringComparison]::Ordinal)
    $endAt = $text.IndexOf($marker.End, [System.StringComparison]::Ordinal)
    if ($starts -ne 1 -or $ends -ne 1 -or $endAt -lt $startAt) {
        return (& $notKnown 'the status comment has no status block.')
    }
    $inner = $text.Substring($startAt + $marker.Start.Length, $endAt - $startAt - $marker.Start.Length).Trim()
    $fence = [regex]::Match($inner, '\A```json\n(?<json>[\s\S]*)\n```\z')
    if (-not $fence.Success) { return (& $notKnown 'the status comment has no status block.') }
    $json = $fence.Groups['json'].Value

    # -NoEnumerate: a list with one object in it must stay a list, never
    # read as that object (SF-JSON-LIST-READ-1).
    try { $doc = $json | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop }
    catch { return (& $notKnown 'the status block is not valid JSON.') }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $notKnown 'the status block is not one JSON object.') }

    # The version first, by name: a document of another version is never read
    # field by field (schemas-and-contracts skill).
    $version = $doc['schemaVersion']
    if ($null -eq $version) { return (& $notKnown 'the status block has no schema version.') }
    if ($version -isnot [long] -and $version -isnot [int]) { return (& $notKnown 'the status block has a schema version that is not a number.') }
    if ($version -lt 1 -or $version -gt 5) { return (& $notKnown "the status block has schema version $version. This factory reads versions 1, 2, 3, 4 and 5.") }

    # Version 2 (SF-READ-WAIT-1) added failedReadRuns, version 3
    # (SF-DONE-MEANS-1) added doneMeans, version 4 (SF-READ-WAIT-TIME-1)
    # added failedReadSince and readWaitAt, and version 5
    # (SF-GUARD-STALE-LOOP-1) added staleHead. An older comment is still read:
    # it is a version 5 document with the count 0, the doneMeans answer none,
    # no time and no stale head, so it is checked against the one schema that
    # way, after a check that it holds no field of a later version. The
    # document comes back as it was written, with its own version.
    $schemaJson = $json
    if ($version -ne 5) {
        if ($version -eq 1 -and $doc.Contains('failedReadRuns')) { return (& $notKnown 'the status block has schema version 1 and the field failedReadRuns of version 2.') }
        if ($doc.Contains('staleHead')) { return (& $notKnown "the status block has schema version $version and the field staleHead of version 5.") }
        foreach ($later in 'failedReadSince', 'readWaitAt') {
            if ($version -ne 4 -and $doc.Contains($later)) { return (& $notKnown "the status block has schema version $version and the field $later of version 4.") }
        }
        if ($version -lt 3 -and $doc.Contains('doneMeans')) { return (& $notKnown "the status block has schema version $version and the field doneMeans of version 3.") }
        $asFive = $json | ConvertFrom-Json -AsHashtable
        $asFive['schemaVersion'] = 5
        if ($version -eq 1) { $asFive['failedReadRuns'] = 0 }
        if ($version -lt 3) { $asFive['doneMeans'] = Get-SfDoneMeansNone }
        if ($version -lt 4) { $asFive['failedReadSince'] = $null; $asFive['readWaitAt'] = $null }
        $asFive['staleHead'] = $null
        $schemaJson = $asFive | ConvertTo-Json -Depth 10
    }
    if (@(Test-SfJobStatusDocument -Json $schemaJson).Count) {
        return (& $notKnown 'the status block does not match the job-status schema.')
    }
    # The rules of a sentence that the schema cannot check (25 words, a control
    # character, a comment marker). The writer refuses such a sentence, so a
    # comment that holds one did not come from the writer. Without this check
    # each step copied the field and the writer threw on every run.
    if ($version -ge 3) {
        foreach ($sentence in @($doc['doneMeans']['sentences'])) {
            if (Test-SfDoneMeansSentence -Sentence $sentence) { return (& $notKnown 'the status block holds a sentence of what "done" means that breaks a rule.') }
        }
    }
    [pscustomobject]@{ Result = 'ok'; Status = $doc; Reason = $null }
}

function Get-SfStatusFailedReadRuns {
    <#
        The count of runs in a row with a failed read (design section 14.1)
        from a status document that ConvertFrom-SfStatusComment accepted: its
        failedReadRuns, or 0 for a version 1 document, which has none. What
        "done" means has its own reader, Get-SfStatusDoneMeans.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Status)
    if ($Status.Contains('failedReadRuns')) { return [int]$Status['failedReadRuns'] }
    0
}
