# The one status comment on a job ticket (design section 4; SF-STEP-TABLE-1).
#
# The document is data with the schema schemas/job-status.schema.json (CLAUDE.md
# hard rule 1). In the comment body it is ONE fenced json block between two
# markers, under a few plain lines for the owner:
#
#   State: Review. Round 2 of 3.
#   The security reviewer runs on the head commit.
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

    $stateWords = @{
        'to-sort' = 'To sort'; 'ready' = 'Ready'; 'building' = 'Building'; 'review' = 'Review'
        'ci' = 'CI'; 'merged' = 'Merged'; 'stopped' = 'Stopped'
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(('State: {0}. Round {1} of 3.' -f $stateWords[[string]$Status['state']], $Status['round']))
    $lines.Add($reasonText)
    if ($Status['needsOwner'] -eq $true) { $lines.Add('Waits for the owner.') }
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

    try { $doc = $json | ConvertFrom-Json -AsHashtable -ErrorAction Stop }
    catch { return (& $notKnown 'the status block is not valid JSON.') }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $notKnown 'the status block is not one JSON object.') }

    # The version first, by name: a document of another version is never read
    # field by field (schemas-and-contracts skill).
    $version = $doc['schemaVersion']
    if ($null -eq $version) { return (& $notKnown 'the status block has no schema version.') }
    if ($version -isnot [long] -and $version -isnot [int]) { return (& $notKnown 'the status block has a schema version that is not a number.') }
    if ($version -ne 1) { return (& $notKnown "the status block has schema version $version. This factory reads version 1.") }

    if (@(Test-SfJobStatusDocument -Json $json).Count) {
        return (& $notKnown 'the status block does not match the job-status schema.')
    }
    [pscustomobject]@{ Result = 'ok'; Status = $doc; Reason = $null }
}
