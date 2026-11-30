# The contract of the start, status and stop scripts of a work type (design
# section 7, How a worker starts; SF-WORKTYPE-SCRIPTS-1).
#
# A script runs in the place where its work type runs. The part that runs it
# there calls it as:
#
#   pwsh -NoProfile -NonInteractive -File <script> -InputPath <file> -ResultPath <file>
#
# -InputPath: one JSON document, schema worker-script-input, written by
#  New-SfWorkerScriptInput from the coordinator's start record.
# -ResultPath: where the script writes one JSON document, schema
#  worker-script-result. ConvertFrom-SfWorkerScriptResult reads it.
#
# Exit codes: 0 - the script ran and wrote its result; 2 - the script refuses
# its input (a schema version or a field it does not know); any other code -
# the script failed. Only exit code 0 with a document that the schema accepts,
# for the same worker as the input, is an answer. Everything else is Not
# known, never a pass and never a fail (CLAUDE.md hard rule 13).
#
# Pure: nothing here runs a script or leaves the process. The parts that run
# the scripts are their own items (one for each place).

function Get-SfWorkerScriptName {
    <# The three scripts of a work type, in the order the registry names them. #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    'start', 'status', 'stop'
}

function Get-SfWorkerScriptKind {
    <#
        The kinds of worker that the coordinator starts with a start record:
        the kinds that New-SfWorkerStartRecord writes. Read from that writer,
        so the two lists cannot drift apart.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    $set = @((Get-Command New-SfWorkerStartRecord).Parameters['Kind'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] })
    if ($set.Count -ne 1) { throw 'Not known: the start record writer does not name its kinds.' }
    [string[]]@($set[0].ValidValues)
}

function Get-SfWorkerScriptSchemaText {
    <# The worker-script-input or worker-script-result schema, from schemas/ in the same clone as the module. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateSet('input', 'result')][string]$Document)
    $schemaPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' '..' '..' 'schemas' "worker-script-$Document.schema.json"))
    [System.IO.File]::ReadAllText($schemaPath)
}

function New-SfWorkerScriptInput {
    <#
    .SYNOPSIS
        The input document of one start, status or stop script, as JSON text.
    .DESCRIPTION
        -StartRecord: the start record as ConvertFrom-SfWorkerStartRecord
        gives it (kind, round, startCommit, workType, rulesCommit). The
        caller chose that record by its author (Test-SfTrustedCommentAuthor):
        anybody can comment on a job ticket.

        A reviewer's or a security reviewer's record with no rules commit
        gives no input: the script must not start it (design section 5,
        Where a reviewer's rules come from). Any record that the schema
        refuses gives none either. Both throw "Not known: ...".

        The seam for SF-MODEL-CHOICE-1: the model and the effort of the work
        type go into this document, with a new schema version.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('start', 'status', 'stop', IgnoreCase = $false)][string]$ScriptName,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$Job,
        [Parameter(Mandatory)][System.Collections.IDictionary]$StartRecord
    )
    $kind = [string]$StartRecord['kind']
    $rules = if ($StartRecord['rulesCommit']) { [string]$StartRecord['rulesCommit'] } else { $null }
    $who = @{ 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[$kind]
    if ($who -and -not $rules) { throw "Not known: the start record of the $who has no rules commit. No script runs for it." }
    $doc = [ordered]@{
        schemaVersion = 1
        script        = $ScriptName
        repository    = $Repository
        job           = $Job
        workType      = [string]$StartRecord['workType']
        kind          = $kind
        round         = $StartRecord['round']
        startCommit   = $(if ($StartRecord['startCommit']) { [string]$StartRecord['startCommit'] } else { $null })
        rulesCommit   = $rules
        branch        = Get-SfJobBranchName -Issue $Job
    }
    $json = $doc | ConvertTo-Json -Depth 5
    if (@(Test-SfWorkTypeDocument -Json $json -SchemaText (Get-SfWorkerScriptSchemaText -Document input)).Count) {
        throw 'Not known: the start record does not give an input that the worker-script-input schema accepts. No script runs for it.'
    }
    $json
}

function Test-SfWorkerScriptSameCommit {
    <# True when two start commits are the same: both none, or the same commit id. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Left, [Parameter()][AllowNull()][object]$Right)
    if ($null -eq $Left -or $null -eq $Right) { return ($null -eq $Left -and $null -eq $Right) }
    ([string]$Left -ceq [string]$Right)
}

function ConvertFrom-SfWorkerScriptResult {
    <#
    .SYNOPSIS
        Reads what one start, status or stop script answered.
    .DESCRIPTION
        -Json: the text of the result file, or $null when the script wrote
        none. -ExitCode: the script's exit code, or $null when none came.
        -InputJson: the input document the script got.

        Returns Result ('ok' or 'not-known'), Document (the result as a
        hashtable, only when Result is 'ok') and Reason (a plain sentence
        that starts "Not known:", only when Result is 'not-known').

        'ok' needs all of: exit code 0; one JSON object with schema version
        1 that the worker-script-result schema accepts; and the script, work
        type, job, kind, round and start commit of the input. A result for
        another worker is never read for this one. The document's own result
        can still be not-known: the caller reads Document.result.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Json,
        [Parameter()][AllowNull()][object]$ExitCode,
        [Parameter(Mandatory)][AllowEmptyString()][string]$InputJson
    )
    $notKnown = { param($why) [pscustomobject]@{ Result = 'not-known'; Document = $null; Reason = "Not known: $why" } }

    # The input first: without it, nothing says which worker the result is for.
    $in = $null
    # -NoEnumerate: a list with one object in it must stay a list, never
    # read as that object.
    try { $in = ConvertFrom-Json -InputObject $InputJson -AsHashtable -NoEnumerate -ErrorAction Stop } catch { $in = $null }
    if ($in -isnot [System.Collections.IDictionary] -or @(Test-SfWorkTypeDocument -Json $InputJson -SchemaText (Get-SfWorkerScriptSchemaText -Document input)).Count) {
        return (& $notKnown 'the script input does not match the worker-script-input schema, so the result has no worker to answer for.')
    }
    $name = [string]$in['script']

    if ($null -eq $ExitCode -or ($ExitCode -isnot [int] -and $ExitCode -isnot [long])) { return (& $notKnown "the $name script gave no exit code.") }
    if ([long]$ExitCode -eq 2) { return (& $notKnown "the $name script refused its input, with exit code 2.") }
    if ([long]$ExitCode -ne 0) { return (& $notKnown "the $name script failed, with exit code $ExitCode.") }

    if (-not $Json -or -not $Json.Trim()) { return (& $notKnown "the $name script wrote no result.") }
    try { $doc = ConvertFrom-Json -InputObject $Json -AsHashtable -NoEnumerate -ErrorAction Stop }
    catch { return (& $notKnown "the result of the $name script is not valid JSON.") }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $notKnown "the result of the $name script is not one JSON object.") }

    # The version first, by name: a document of another version is never read
    # field by field (schemas-and-contracts skill).
    $version = $doc['schemaVersion']
    if ($null -eq $version) { return (& $notKnown "the result of the $name script has no schema version.") }
    if ($version -isnot [long] -and $version -isnot [int]) { return (& $notKnown "the result of the $name script has a schema version that is not a whole number.") }
    if ($version -ne 1) { return (& $notKnown "the result of the $name script has schema version $version. This factory reads version 1.") }

    if (@(Test-SfWorkTypeDocument -Json $Json -SchemaText (Get-SfWorkerScriptSchemaText -Document result)).Count) {
        return (& $notKnown "the result of the $name script does not match the worker-script-result schema.")
    }

    # The result names its worker again. Every field must be the input's: a
    # result for another job, round or commit is not an answer for this one.
    # Both schemas bound each number (the job ticket to 9999999999, the
    # round to 3), so each fits a [long]. A script writes the result, so the
    # reader does not rest on that alone: a number that does not cast is Not
    # known, never a throw (review of SF-WORKTYPE-SCRIPTS-1).
    try {
        $same = ([string]$doc['script'] -ceq $name) -and
            ([string]$doc['workType'] -ceq [string]$in['workType']) -and
            ([long]$doc['job'] -eq [long]$in['job']) -and
            ([string]$doc['kind'] -ceq [string]$in['kind']) -and
            ([long]$doc['round'] -eq [long]$in['round']) -and
            (Test-SfWorkerScriptSameCommit -Left $doc['startCommit'] -Right $in['startCommit'])
    }
    catch { return (& $notKnown "the result of the $name script, or its input, has a number that the reader cannot read.") }
    if (-not $same) { return (& $notKnown "the result of the $name script names another worker than its input.") }

    [pscustomobject]@{ Result = 'ok'; Document = $doc; Reason = $null }
}
