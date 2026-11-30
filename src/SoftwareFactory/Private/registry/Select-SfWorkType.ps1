# Routing: which work type takes a ready job (design section 7; SF-REGISTRY-1).
#
# The rules of section 7, first match wins, a type that is off is skipped:
#   1. a tool only the PC has, a local suite run or a risky path -> a PC
#      builder that is on;
#   2. size S or M with no risky path -> the Copilot coding agent, then the
#      Claude cloud builder;
#   3. anything else -> a PC builder.
# The rules are not written here by type. Each builder entry says what it can
# take (canDo) and its place in the routing order (order); the registry's
# sample gives the cloud types the lower orders and only the PC builders the
# PC needs and size L. So the first entry in order that can take the job and
# is on is the section 7 answer, and a new entry changes nothing else (design
# rule 9). tests/unit/Registry.Tests.ps1 holds each rule to the sample.
#
# Only builders have a limit (section 7). The chosen type at its limit makes
# the job wait: the job does not move to a later type. Running jobs of a type
# that is off still use their places in a shared limit.
#
# Pure: no call leaves the process. The caller reads the running jobs from
# GitHub (the worker:<type> labels) and passes the counts.

function Get-SfWorkTypeInUse {
    <#
        The places in use for one builder entry's limit: its own running jobs
        (scope type), or the running jobs of every entry in its shared group
        (scope shared), or $null for scope each-job (no cap across jobs). A
        type with no count has none running. The caller checks that every
        count is known first. One rule for routing (Select-SfWorkType) and
        the coordinator's builder room (Test-SfBuilderRoom, SF-COORDINATOR-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Registry, [Parameter(Mandatory)][System.Collections.IDictionary]$Entry, [Parameter()][System.Collections.IDictionary]$Running = @{})
    $limit = $Entry['limit']
    $countOf = { param($key) if ($Running.Contains($key)) { [long]$Running[$key] } else { 0 } }
    switch ($limit['scope']) {
        'type' { return (& $countOf $Entry['key']) }
        'shared' {
            $inUse = 0
            foreach ($other in @($Registry['workTypes'])) {
                $otherLimit = $other['limit']
                if ($otherLimit -and $otherLimit['scope'] -eq 'shared' -and $otherLimit['group'] -eq $limit['group']) { $inUse += & $countOf $other['key'] }
            }
            return $inUse
        }
    }
    $null
}

function Select-SfWorkType {
    <#
    .SYNOPSIS
        Chooses the work type for one ready job, or says why the job waits.
    .DESCRIPTION
        Registry: the document from ConvertFrom-SfWorkTypeRegistry. Any other
        (a hand-built hashtable, a copy) gives "not-known".
        Job: size ('S', 'M' or 'L'), riskyPath, needsPcTool and
        needsLocalSuite (each a boolean). A missing or wrong value is not
        known: the job waits for the owner (CLAUDE.md hard rule 13).
        Running: the number of running jobs of each work type, by key. A type
        with no entry has none; a $null count is not known.

        Returns Result ('chosen', 'waits' or 'not-known'), WorkType (the key,
        only when chosen), NeedsOwner, and Reason (plain words that name work
        types by name, never by key).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Registry,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Job,
        [Parameter()][System.Collections.IDictionary]$Running = @{}
    )

    $answer = { param($result, $workType, $needsOwner, $why) [pscustomobject]@{ Result = $result; WorkType = $workType; NeedsOwner = $needsOwner; Reason = $why } }
    $notKnown = { param($why) & $answer 'not-known' $null $true "Not known: $why The job waits for the owner." }

    # ---- only a registry the reader accepted is read (hard rule 13) ----
    if (-not (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        return (& $notKnown 'the work-type registry did not come through its reader.')
    }

    # ---- the job's facts: each one is known, or the answer is not known ----
    $size = $Job['size']
    if ($size -isnot [string] -or @('S', 'M', 'L') -cnotcontains $size) { return (& $notKnown 'the job has no size S, M or L.') }
    $facts = [ordered]@{
        riskyPath       = 'whether the job changes a risky path is not known.'
        needsPcTool     = 'whether the job needs a tool that only the PC has is not known.'
        needsLocalSuite = 'whether the job needs a local suite run is not known.'
    }
    foreach ($fact in $facts.Keys) {
        if ($Job[$fact] -isnot [bool]) { return (& $notKnown $facts[$fact]) }
    }

    $entries = @($Registry['workTypes'])
    $byKey = @{}
    foreach ($entry in $entries) { $byKey[$entry['key']] = $entry }

    # ---- the running counts: each one is known and belongs to an entry ----
    foreach ($runKey in @($Running.Keys)) {
        $count = $Running[$runKey]
        if (($count -isnot [int] -and $count -isnot [long]) -or $count -lt 0) {
            return (& $notKnown 'the number of running jobs of a work type could not be read.')
        }
        if (-not $byKey.ContainsKey($runKey)) {
            return (& $notKnown 'jobs run on a work type that is not in the registry, so the free places are not known.')
        }
    }

    # ---- what the job needs, in the words of canDo ----
    $needs = @("size-$size")
    if ($Job['needsPcTool']) { $needs += 'pc-tools' }
    if ($Job['needsLocalSuite']) { $needs += 'local-suite' }
    if ($Job['riskyPath']) { $needs += 'risky-path' }

    $builders = @($entries | Where-Object { @($_['roles']) -contains 'builder' } | Sort-Object { [long]$_['order'] })
    $capable = @($builders | Where-Object {
            $canDo = @($_['canDo'])
            @($needs | Where-Object { $canDo -cnotcontains $_ }).Count -eq 0
        })
    if (-not $capable.Count) {
        return (& $answer 'waits' $null $true 'The job waits for the owner. No work type in the registry can take a job like this.')
    }

    $usable = @($capable | Where-Object { Test-SfWorkTypeUsable -Entry $_ })
    if (-not $usable.Count) {
        # Each capable type has two facts: on or off, and proven (or accepted)
        # or not (SF-REGISTRY-1 reviews). The reason says, for each type, what
        # it still needs: to be set on, the owner's acceptance (or its probe),
        # or both. Only the owner can accept, so the job waits for the owner
        # when any capable type needs acceptance; a sentence that says "set it
        # on" alone for a type that would still wait is false.
        $typeFacts = foreach ($entry in $capable) {
            $isOn = ($entry['on'] -eq $true)
            # A not-built type needs its code, not the owner's acceptance
            # (SF-INSTALL-NOVICE-1): no owner can accept it (design section
            # 14.7), so it never makes the job wait for the owner
            # (SF-ROUTE-NOT-BUILT-1).
            $notBuilt = ($entry['proof'] -eq 'not-built')
            $needsAccept = -not $notBuilt -and -not ($entry['proof'] -eq 'proven' -or ($entry['proof'] -eq 'to-prove' -and $entry['ownerAcceptsUnproven'] -eq $true))
            $state = if ($notBuilt) { 'not built' } elseif (-not $isOn -and $needsAccept) { 'off and not proven' } elseif (-not $isOn) { 'off' } else { 'on but not proven' }
            [pscustomobject]@{ Entry = $entry; IsOn = $isOn; NeedsAccept = $needsAccept; NotBuilt = $notBuilt; State = $state }
        }
        $typeFacts = @($typeFacts)
        $needsOwner = @($typeFacts | Where-Object NeedsAccept).Count -gt 0
        # Only not-built types can take the job: the sentence says the
        # factory cannot build it and names no action for the owner
        # (SF-ROUTE-NOT-BUILT-1).
        if (-not @($typeFacts | Where-Object { -not $_.NotBuilt }).Count) {
            if ($typeFacts.Count -eq 1) {
                $why = "The factory cannot build this job yet. Only $(Join-SfWorkTypeName -Entries @($typeFacts[0].Entry) -Article) can take it, and it is not built."
            }
            else {
                $listed = @($typeFacts | ForEach-Object { '{0} (not built)' -f (Join-SfWorkTypeName -Entries @($_.Entry) -Article) }) -join ', '
                $why = "The factory cannot build this job yet. The work types that can take it are $listed."
            }
            return (& $answer 'waits' $null $false $why)
        }
        $first = if ($needsOwner) { 'The job waits for the owner.' } else { 'The job waits.' }
        $actionFor = {
            param($fact, [string]$who)
            if ($fact.NotBuilt) { "the factory builds $who" }
            elseif (-not $fact.IsOn -and $fact.NeedsAccept) { "set $who on, and the owner accepts it or its probe passes" }
            elseif (-not $fact.IsOn) { "set $who on" }
            else { "the owner accepts $who, or its probe passes" }
        }
        if ($typeFacts.Count -eq 1) {
            $only = $typeFacts[0]
            $why = "$first Only $(Join-SfWorkTypeName -Entries @($only.Entry) -Article) can take it, and it is $($only.State). To start the job, $(& $actionFor $only 'it')."
        }
        else {
            $listed = @($typeFacts | ForEach-Object { '{0} ({1})' -f (Join-SfWorkTypeName -Entries @($_.Entry) -Article), $_.State }) -join ', '
            $actions = @($typeFacts | ForEach-Object { & $actionFor $_ (Join-SfWorkTypeName -Entries @($_.Entry) -Article) }) -join '; or '
            $why = "$first The work types that can take it are $listed. To start the job, $actions."
        }
        return (& $answer 'waits' $null $needsOwner $why)
    }

    # ---- first match wins; its limit is never passed ----
    $chosen = $usable[0]
    $limit = $chosen['limit']
    $inUse = Get-SfWorkTypeInUse -Registry $Registry -Entry $chosen -Running $Running
    if ($null -ne $inUse -and $inUse -ge [long]$limit['max']) {
        return (& $answer 'waits' $null $false ("The job waits for {0}. The limit is {1}, and {2} run. {3}" -f (Join-SfWorkTypeName -Entries @($chosen) -Article), $limit['max'], $inUse, $limit['reason']))
    }

    $chosenName = Join-SfWorkTypeName -Entries @($chosen) -Article
    $chosenName = $chosenName.Substring(0, 1).ToUpperInvariant() + $chosenName.Substring(1)
    & $answer 'chosen' $chosen['key'] $false ("{0} takes the job. It is the first work type in the routing order that is on and can take this job." -f $chosenName)
}
