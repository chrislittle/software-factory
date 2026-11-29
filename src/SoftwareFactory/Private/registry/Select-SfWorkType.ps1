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
        # Two causes, two answers (SF-REGISTRY-1 review). A type that is on but
        # not proven needs the owner: he accepts it, or its probe must pass.
        # A type that is off needs only to be set on again.
        $unproven = @($capable | Where-Object { $_['on'] -eq $true })
        $off = @($capable | Where-Object { $_['on'] -ne $true })
        if ($unproven.Count) {
            $names = Join-SfWorkTypeName -Entries $unproven -Article
            $state = if ($unproven.Count -eq 1) { 'it is on but not proven' } else { 'each is on but not proven' }
            $why = "The job waits for the owner. Only $names can take it, and $state. The owner can accept it, or its probe must pass."
            if ($off.Count) {
                $offNames = Join-SfWorkTypeName -Entries $off -Article
                $offState = if ($off.Count -eq 1) { 'is off' } else { 'are off' }
                $why += " Also $offNames can take it, but $offState."
            }
            return (& $answer 'waits' $null $true $why)
        }
        $names = Join-SfWorkTypeName -Entries $off -Article
        $state = if ($off.Count -eq 1) { 'it is off' } else { 'each is off' }
        return (& $answer 'waits' $null $false "The job waits. Only $names can take it, and $state. Set one of them on to start the job.")
    }

    # ---- first match wins; its limit is never passed ----
    $chosen = $usable[0]
    $limit = $chosen['limit']
    $countOf = { param($key) if ($Running.Contains($key)) { [long]$Running[$key] } else { 0 } }
    $inUse = $null
    switch ($limit['scope']) {
        'type' { $inUse = & $countOf $chosen['key'] }
        'shared' {
            $inUse = 0
            foreach ($entry in $entries) {
                $other = $entry['limit']
                if ($other -and $other['scope'] -eq 'shared' -and $other['group'] -eq $limit['group']) { $inUse += & $countOf $entry['key'] }
            }
        }
    }
    if ($null -ne $inUse -and $inUse -ge [long]$limit['max']) {
        return (& $answer 'waits' $null $false ("The job waits for {0}. The limit is {1}, and {2} run. {3}" -f (Join-SfWorkTypeName -Entries @($chosen) -Article), $limit['max'], $inUse, $limit['reason']))
    }

    $chosenName = Join-SfWorkTypeName -Entries @($chosen) -Article
    $chosenName = $chosenName.Substring(0, 1).ToUpperInvariant() + $chosenName.Substring(1)
    & $answer 'chosen' $chosen['key'] $false ("{0} takes the job. It is the first work type in the routing order that is on and can take this job." -f $chosenName)
}
