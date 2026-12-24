# The work-type registry reader (design section 7; SF-REGISTRY-1).
#
# The registry is data with the schema schemas/work-types.schema.json (CLAUDE.md
# hard rule 1). The bootstrap writes it into the target as
# .factory/work-types.json (design section 13); the owner changes it through
# the app. Reading the file from the target is the boundary's job; this reader
# takes the text and is pure.
#
# It gives back "ok" with the registry, or "not-known" with a reason (hard rule
# 13). An unknown schemaVersion, a missing field (named), a field the schema
# refuses, two entries with one key, two builders with one routing order, or
# one shared limit with two sizes is never read as a guess.

function Get-SfWorkTypeSchemaText {
    <# The work-types schema, read from schemas/ in the same clone as the module. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $schemaPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' '..' '..' 'schemas' 'work-types.schema.json'))
    [System.IO.File]::ReadAllText($schemaPath)
}

function Test-SfWorkTypeDocument {
    <#
        Checks one JSON text against the work-types schema. Returns the
        problems, one string each; empty means the schema accepts it.
        Test-Json's answer alone is not enough: it can answer True and still
        write an error (measured in tests/unit/Schemas.Tests.ps1, SF-MODULE-1),
        so every error it writes counts.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Json, [Parameter(Mandatory)][string]$SchemaText)
    $tjErrors = $null
    $ok = Test-Json -Json $Json -Schema $SchemaText -ErrorAction SilentlyContinue -ErrorVariable tjErrors
    $messages = @($tjErrors | ForEach-Object { $_.Exception.Message })
    if (-not $ok -and -not $messages.Count) { $messages = @('Test-Json refused the document.') }
    $messages
}

function ConvertFrom-SfWorkTypeRegistry {
    <#
    .SYNOPSIS
        Reads the work-type registry from its JSON text.
    .DESCRIPTION
        Returns an object with Result ('ok' or 'not-known'), Registry (the
        document as a hashtable, only when Result is 'ok') and Reason (a plain
        sentence that starts "Not known:", only when Result is 'not-known').
        The fields it asks for by name are read from the schema, so the two
        lists cannot drift apart.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)

    $notKnown = { param($why) [pscustomobject]@{ Result = 'not-known'; Registry = $null; Reason = "Not known: $why" } }

    # -NoEnumerate: a list with one object in it must stay a list, never
    # read as that object (SF-JSON-LIST-READ-1).
    try { $doc = $Json | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop }
    catch { return (& $notKnown 'the work-type registry is not valid JSON.') }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $notKnown 'the work-type registry is not one JSON object.') }

    # The version first, by name: a document of another version is never read
    # field by field (schemas-and-contracts skill).
    $version = $doc['schemaVersion']
    if ($null -eq $version) { return (& $notKnown 'the work-type registry has no schema version.') }
    if ($version -isnot [long] -and $version -isnot [int]) { return (& $notKnown 'the work-type registry has a schema version that is not a whole number.') }
    # Version 2 (SF-INSTALL-NOVICE-1) added needs, agentFile, measuredBy and
    # the proof not-built. A version 1 document is still read: it is a version
    # 2 document without those, after a check that it holds none of them. It
    # then goes through the move to version 3 below, as a version 2 document.
    # Version 3 (SF-JOB-FACTS-1) took size-S, size-M and size-L out of
    # canDo: the setting complexity of the settings file says where a job
    # may go. A version 1 or 2 document is still read: the reader takes each
    # size out of canDo and reads the result as version 3. That is the move
    # of a target's file, done at each read (SF-SCHEMA-MOVES-1 writes it
    # into the file).
    # Version 5 (SF-WORKER-TIME-LIMIT-1) added timeLimitMinutes. A version 1,
    # 2 or 3 document is still read: each entry that gets a start record has
    # the one default (Get-SfWorkerTimeLimitDefault), never "no limit". No
    # version 4 is on main: it is refused by name.
    if ($version -notin 1, 2, 3, 5) { return (& $notKnown "the work-type registry has schema version $version. This factory reads versions 1, 2, 3 and 5.") }
    $schemaJson = $Json
    $schemaText = Get-SfWorkTypeSchemaText
    $schema = $schemaText | ConvertFrom-Json -AsHashtable
    # The roles with a time limit, from the schema, so that the reader and
    # the schema cannot drift apart.
    $timedRule = @($schema['$defs']['workType']['allOf'])[0]
    $timedRoles = @($timedRule['if']['properties']['roles']['contains']['enum'])
    $timedRequired = @($timedRule['then']['required'])
    if ($version -eq 1) {
        foreach ($entry in @($doc['workTypes'] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            foreach ($field in 'needs', 'agentFile', 'measuredBy') {
                if ($entry.Contains($field)) { return (& $notKnown "the work-type registry has schema version 1, and $($entry['key']) has the field '$field' of version 2.") }
            }
            if ($entry['proof'] -eq 'not-built') { return (& $notKnown "the work-type registry has schema version 1, and $($entry['key']) has the proof not-built of version 2.") }
        }
    }
    if ($version -lt 3) {
        $sizes = @('size-S', 'size-M', 'size-L')
        foreach ($entry in @($doc['workTypes'] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            $canDo = $entry['canDo']
            if ($canDo -is [System.Collections.IList] -and $canDo -isnot [string]) {
                $entry['canDo'] = @($canDo | Where-Object { $sizes -cnotcontains $_ })
            }
        }
    }
    if ($version -lt 5) {
        foreach ($entry in @($doc['workTypes'] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            if ($entry.Contains('timeLimitMinutes')) { return (& $notKnown "the work-type registry has schema version $version, and $($entry['key']) has the field 'timeLimitMinutes' of version 5.") }
            if (@($entry['roles'] | Where-Object { $timedRoles -ccontains $_ }).Count) { $entry['timeLimitMinutes'] = Get-SfWorkerTimeLimitDefault }
        }
        $doc['schemaVersion'] = 5
        $schemaJson = $doc | ConvertTo-Json -Depth 20
    }

    foreach ($field in @($schema['required'])) {
        if (-not $doc.Contains($field)) { return (& $notKnown "the work-type registry has no field '$field'.") }
    }
    $entryRequired = @($schema['$defs']['workType']['required'])
    $builderRequired = @($schema['$defs']['workType']['then']['required'])

    $entries = @($doc['workTypes'])
    for ($i = 0; $i -lt $entries.Count; $i++) {
        $entry = $entries[$i]
        if ($entry -isnot [System.Collections.IDictionary]) { return (& $notKnown "work type $($i + 1) is not one JSON object.") }
        $label = if ($entry['key'] -is [string] -and $entry['key']) { $entry['key'] } else { "work type $($i + 1)" }
        foreach ($field in $entryRequired) {
            if (-not $entry.Contains($field)) { return (& $notKnown "$label has no field '$field'.") }
        }
        if (@($entry['roles']) -contains 'builder') {
            foreach ($field in $builderRequired) {
                if (-not $entry.Contains($field)) { return (& $notKnown "$label has no field '$field'.") }
            }
        }
        if (@($entry['roles'] | Where-Object { $timedRoles -ccontains $_ }).Count) {
            foreach ($field in $timedRequired) {
                if (-not $entry.Contains($field)) { return (& $notKnown "$label has no field '$field'.") }
            }
        }
    }

    if (@(Test-SfWorkTypeDocument -Json $schemaJson -SchemaText $schemaText).Count) {
        return (& $notKnown 'the work-type registry does not match the work-types schema.')
    }

    # What one schema cannot say: keys are unique, builders have distinct
    # routing orders (first match wins needs one first), and every entry of
    # one shared limit gives the same size.
    $seenKeys = @{}
    $seenOrders = @{}
    $groupMax = @{}
    foreach ($entry in $entries) {
        if ($seenKeys.ContainsKey($entry['key'])) { return (& $notKnown "two work types have the key $($entry['key']).") }
        $seenKeys[$entry['key']] = $true
        if (@($entry['roles']) -contains 'builder') {
            $order = [long]$entry['order']
            if ($seenOrders.ContainsKey($order)) { return (& $notKnown "two builders have the routing order $order.") }
            $seenOrders[$order] = $true
            $limit = $entry['limit']
            if ($limit['scope'] -eq 'shared') {
                $group = $limit['group']
                if ($groupMax.ContainsKey($group) -and $groupMax[$group] -ne [long]$limit['max']) {
                    return (& $notKnown "the shared limit $group has two sizes.")
                }
                $groupMax[$group] = [long]$limit['max']
            }
        }
    }

    # The mark says this reader accepted the document. Routing and the checks
    # below refuse a registry without it: a hand-built @{} would otherwise
    # read as "no work type can take the job", an answer nothing measured
    # (SF-REGISTRY-1 review). A copy (Clone) loses the mark, on purpose.
    $doc.PSObject.TypeNames.Insert(0, (Get-SfWorkTypeRegistryMark))
    [pscustomobject]@{ Result = 'ok'; Registry = $doc; Reason = $null }
}

function Get-SfWorkTypeRegistryMark {
    <# The type name the reader puts on a registry it accepted. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'SoftwareFactory.WorkTypeRegistry'
}

function Test-SfWorkTypeRegistryMark {
    <# True when the registry came from ConvertFrom-SfWorkTypeRegistry. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowNull()][object]$Registry)
    ($null -ne $Registry) -and ($Registry.PSObject.TypeNames -contains (Get-SfWorkTypeRegistryMark))
}

function Test-SfWorkTypeUsable {
    <#
        True when an entry may get new work: it is on, and it is proven or the
        owner set a to-prove entry on knowingly (design section 13, step 3).
        The owner's knowing choice never switches on an entry that is off, and
        never makes a not-built entry usable: the factory has no code for it
        (SF-INSTALL-NOVICE-1).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Entry)
    ($Entry['on'] -eq $true) -and ($Entry['proof'] -eq 'proven' -or ($Entry['proof'] -eq 'to-prove' -and $Entry['ownerAcceptsUnproven'] -eq $true))
}

function Join-SfWorkTypeName {
    <# The names of some entries as one plain list: "A", "A or B", "A, B or C". #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Entries, [string]$Word = 'or', [switch]$Article)
    # With -Article each name gets "the" in front ("the Claude Code builder on
    # the PC"), unless the name already starts with "The".
    $names = @($Entries | ForEach-Object {
            $entryName = [string]$_['name']
            if ($Article -and $entryName -notmatch '^The ') { "the $entryName" } else { $entryName }
        })
    if ($names.Count -le 1) { return ($names -join '') }
    (($names[0..($names.Count - 2)]) -join ', ') + " $Word " + $names[-1]
}
