# Routing: which work type takes a ready job (design section 7; SF-REGISTRY-1).
#
# The rules of section 7, first match wins, a type that is off is skipped:
#   0. a feature -> no builder: the job waits for the owner (section 4a);
#   1. a tool only the PC has or a local suite run -> a PC builder that is
#      on; a risky job -> a builder on the PC or in Anthropic's cloud that is
#      on (SF-ROUTE-BUILDER-HOST-1, decided 2026-12-15);
#   2. a simple job that is not risky -> the Copilot coding agent, then the
#      Claude cloud builder;
#   3. a complex job -> a builder on the PC or in Anthropic's cloud.
# The rules are not written here by type, except one: the places of a risky
# job are a rule of the code (Get-SfRiskyJobPlace, SF-RISKY-PC-ONLY-1). Each
# builder entry says what it can take (canDo), where it runs (runsOn) and its
# place in the routing order (order). The setting complexity of the settings
# file says where a builder of each complexity may run (SF-JOB-FACTS-1; the
# defaults: anywhere for a simple job, the PC and Anthropic's cloud for a
# complex job). The registry's sample gives the cloud types the lower orders
# and only the PC builders the PC needs. So the
# first entry in order that can take the job, runs on an allowed place and is
# on is the section 7 answer, and a new entry changes nothing else (design
# rule 9). tests/unit/Registry.Tests.ps1 and tests/unit/Route.Tests.ps1 hold
# each rule to the samples.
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
        count is known first. It counts only the types the registry holds:
        Get-SfWorkTypeRoom says whether that is enough.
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

function Get-SfWorkTypeRoom {
    <#
        Whether the limit of one builder entry has a free place (design
        section 7, A work type taken out of the registry while its jobs run;
        SF-REGISTRY-REMOVE-1). One rule for routing (Select-SfWorkType), the
        coordinator's builder room (Test-SfBuilderRoom) and the PC command
        (Invoke-SfPcWorkerRun). The caller checks that every count is known
        first.

        Returns Result ('room', 'full' or 'not-known'), InUse (the places in
        use that the registry shows, or $null for scope each-job) and
        InUseText (InUse in words: "at least 4" when more can be in use).

        A running job on a type that is not a builder in the registry can use
        a place of a shared limit, and no document says which one. So a
        shared limit with free places is then not-known, never room.
        tests/fixtures/shared-limit-room.json holds this and the app's
        builderLimit to one rule.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Registry, [Parameter(Mandatory)][System.Collections.IDictionary]$Entry, [Parameter()][System.Collections.IDictionary]$Running = @{})
    $inUse = Get-SfWorkTypeInUse -Registry $Registry -Entry $Entry -Running $Running
    if ($null -eq $inUse) { return [pscustomobject]@{ Result = 'room'; InUse = $null; InUseText = $null } }
    $unplaced = $false
    if ($Entry['limit']['scope'] -eq 'shared') {
        $builderKeys = @($Registry['workTypes'] | Where-Object { @($_['roles']) -contains 'builder' } | ForEach-Object { [string]$_['key'] })
        $unplaced = [bool]@($Running.Keys | Where-Object { $Running[$_] -gt 0 -and $builderKeys -notcontains $_ }).Count
    }
    $result = if ($inUse -ge [long]$Entry['limit']['max']) { 'full' } elseif ($unplaced) { 'not-known' } else { 'room' }
    [pscustomobject]@{ Result = $result; InUse = $inUse; InUseText = $(if ($unplaced) { "at least $inUse" } else { "$inUse" }) }
}

function Get-SfRoomNotKnownText {
    <#
        The reason of a job that waits because Get-SfWorkTypeRoom says
        not-known. One text for routing and for a job that has its work type
        label (Get-SfBuilderRoom). A job that waits for the owner goes on only
        after the owner removes the label, so the text says so.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'Not known: jobs run on a work type that is not a builder in the registry. The free places of the shared limit are not known. ' +
    'Put the work type back and set it to off, or let those jobs finish. Then remove the label factory:needs-owner from the job ticket. The job waits for the owner.'
}

function Get-SfPlaceText {
    <#
        The places of a list of runsOn values, as the owner reads them: "on
        the owner's PC", "on a GitHub-hosted runner or in Anthropic's cloud".
        A value the factory has no words for is said as Not known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Places)
    $words = @{ 'pc' = "on the owner's PC"; 'github-hosted-runner' = 'on a GitHub-hosted runner'; 'anthropic-cloud' = "in Anthropic's cloud" }
    $said = @($Places | ForEach-Object { if ($words.ContainsKey($_)) { $words[$_] } else { 'on a place that is Not known' } })
    if ($said.Count -le 1) { return ($said -join '') }
    (($said[0..($said.Count - 2)]) -join ', ') + ' or ' + $said[-1]
}

function Get-SfRiskyJobPlace {
    <#
        The places where a builder may take a risky job (design section 7,
        Which builder takes a risky job or a complex job; the owner's decision
        of 2026-12-15, SF-ROUTE-BUILDER-HOST-1), in the words of the
        registry's runsOn. A probe showed for each place that its builder
        cannot change a rule or read a secret of the target: the PC is the
        owner's own, and probe 6 of SF-ACTION-BUILDER-SANDBOX-1 measured
        Anthropic's cloud. A runner host joins only when its probe passes
        (SF-ROUTE-RUNNER-HOST-1). The rule holds whatever canDo and the
        settings say (SF-RISKY-PC-ONLY-1). tests/fixtures/risky-job-places.json
        holds this list and the app's RISKY_JOB_PLACES to one list.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    , [string[]]@('pc', 'anthropic-cloud')
}

function Get-SfComplexityPlace {
    <#
        Where a builder of a job of one complexity may run (design section 7,
        How the coordinator routes a job; SF-JOB-FACTS-1): the runsOn values
        of the setting complexity, from settings that Read-SfTargetSettings
        gave back. The one reader of those places. $null when the settings
        are not the reader's, or hold no place for the complexity: Not known,
        never "anywhere" (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Settings, [Parameter(Mandatory)][ValidateSet('simple', 'complex')][string]$Complexity)
    if ($null -eq $Settings -or -not ($Settings.PSObject.TypeNames -contains 'SoftwareFactory.TargetSettings')) { return $null }
    $rules = $Settings.PSObject.Properties['complexity']
    if ($null -eq $rules -or $rules.Value -isnot [System.Collections.IDictionary]) { return $null }
    $rule = $rules.Value[$Complexity]
    if ($rule -isnot [System.Collections.IDictionary]) { return $null }
    $places = @($rule['runsOn'] | Where-Object { $_ -is [string] -and $_ })
    if (-not $places.Count) { return $null }
    , [string[]]$places
}

function Get-SfWorkTypeStopFact {
    <#
        Why an entry that may get no new work (Test-SfWorkTypeUsable) gets
        none: IsOn, NeedsAccept, NotBuilt, and State in plain words. A
        not-built type needs its code, not the owner's acceptance
        (SF-INSTALL-NOVICE-1): no owner can accept it (design section 14.7),
        so NeedsAccept is false for it (SF-ROUTE-NOT-BUILT-1). One rule for
        routing (Select-SfWorkType) and the check of the work type label
        (Get-SfWorkTypeLabelAnswer; SF-ROUTE-PIN-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Entry)
    $isOn = ($Entry['on'] -eq $true)
    $notBuilt = ($Entry['proof'] -eq 'not-built')
    $needsAccept = -not $notBuilt -and -not ($Entry['proof'] -eq 'proven' -or ($Entry['proof'] -eq 'to-prove' -and $Entry['ownerAcceptsUnproven'] -eq $true))
    $state = if ($notBuilt) { 'not built' } elseif (-not $isOn -and $needsAccept) { 'off and not proven' } elseif (-not $isOn) { 'off' } else { 'on but not proven' }
    [pscustomobject]@{ Entry = $Entry; IsOn = $isOn; NeedsAccept = $needsAccept; NotBuilt = $notBuilt; State = $state }
}

function Get-SfWorkTypeStartAction {
    <# What lets a type of Get-SfWorkTypeStopFact get work, in plain words. -Who names the type in the sentence. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$Fact, [Parameter(Mandatory)][string]$Who)
    if ($Fact.NotBuilt) { return "the factory builds $Who" }
    if (-not $Fact.IsOn -and $Fact.NeedsAccept) { return "set $Who on, and the owner accepts it or its probe passes" }
    if (-not $Fact.IsOn) { return "set $Who on" }
    "the owner accepts $Who, or its probe passes"
}

function Select-SfWorkType {
    <#
    .SYNOPSIS
        Chooses the work type for one ready job, or says why the job waits.
    .DESCRIPTION
        Registry: the document from ConvertFrom-SfWorkTypeRegistry. Any other
        (a hand-built hashtable, a copy) gives "not-known".
        Job: the job facts (design section 4, The job facts): scope
        ('one-job' or 'feature'); for one job, complexity ('simple' or
        'complex'), risky, needsPcTool and needsLocalSuite (each a boolean).
        A missing or wrong value is not known: the job waits for the owner
        (CLAUDE.md hard rule 13). A feature goes to no builder: it waits for
        the owner, and no other fact is read.
        Settings: what Read-SfTargetSettings gave back. Its setting
        complexity says where a builder of each complexity may run
        (Get-SfComplexityPlace). Any other value is not known.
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
        [Parameter()][AllowNull()][object]$Settings,
        [Parameter()][System.Collections.IDictionary]$Running = @{}
    )

    $answer = { param($result, $workType, $needsOwner, $why) [pscustomobject]@{ Result = $result; WorkType = $workType; NeedsOwner = $needsOwner; Reason = $why } }
    $notKnown = { param($why) & $answer 'not-known' $null $true "Not known: $why The job waits for the owner." }

    # ---- only a registry the reader accepted is read (hard rule 13) ----
    if (-not (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        return (& $notKnown 'the work-type registry did not come through its reader.')
    }

    # ---- the job's facts: each one is known, or the answer is not known ----
    # The scope first: a feature goes to no builder, so no other fact and no
    # setting is read for it (design section 4a; SF-JOB-FACTS-1).
    $scope = $Job['scope']
    if ($scope -isnot [string] -or @('one-job', 'feature') -cnotcontains $scope) { return (& $notKnown 'the job has no scope, one job or a feature.') }
    if ($scope -ceq 'feature') {
        return (& $answer 'waits' $null $true 'The job waits for the owner. The job is a feature that needs a design. The factory cannot write the design or split a feature yet.')
    }
    $complexity = $Job['complexity']
    if ($complexity -isnot [string] -or @('simple', 'complex') -cnotcontains $complexity) { return (& $notKnown 'the job has no complexity, simple or complex.') }
    $facts = [ordered]@{
        risky           = 'whether the job is risky is not known.'
        needsPcTool     = 'whether the job needs a tool that only the PC has is not known.'
        needsLocalSuite = 'whether the job needs a local suite run is not known.'
    }
    foreach ($fact in $facts.Keys) {
        if ($Job[$fact] -isnot [bool]) { return (& $notKnown $facts[$fact]) }
    }

    # ---- where a builder of this complexity may run: the settings ----
    if ($null -eq $Settings -or -not ($Settings.PSObject.TypeNames -contains 'SoftwareFactory.TargetSettings')) {
        return (& $notKnown 'the factory could not read the settings file, so the places of each complexity are not known.')
    }
    $places = Get-SfComplexityPlace -Settings $Settings -Complexity $complexity
    if ($null -eq $places) { return (& $notKnown "the settings file does not say where a builder of a $complexity job may run.") }

    $entries = @($Registry['workTypes'])

    # ---- the running counts: each one is known ----
    foreach ($runKey in @($Running.Keys)) {
        $count = $Running[$runKey]
        if (($count -isnot [int] -and $count -isnot [long]) -or $count -lt 0) {
            return (& $notKnown 'the factory could not read how many jobs run on a work type.')
        }
    }

    # ---- what the job needs, in the words of canDo ----
    $needs = @()
    if ($Job['needsPcTool']) { $needs += 'pc-tools' }
    if ($Job['needsLocalSuite']) { $needs += 'local-suite' }
    if ($Job['risky']) { $needs += 'risky-path' }

    $builders = @($entries | Where-Object { @($_['roles']) -contains 'builder' } | Sort-Object { [long]$_['order'] })
    $capable = @($builders | Where-Object {
            $canDo = @($_['canDo'])
            @($needs | Where-Object { $canDo -cnotcontains $_ }).Count -eq 0
        })
    if (-not $capable.Count) {
        return (& $answer 'waits' $null $true 'The job waits for the owner. No work type in the registry can take a job like this.')
    }
    # A risky job goes only to a builder on the PC or in Anthropic's cloud
    # (SF-ROUTE-BUILDER-HOST-1, the owner's decision of 2026-12-15). This is a
    # rule of the code, not of the data: a builder at any other place that
    # lists risky-path in its canDo still never gets a risky job
    # (SF-RISKY-PC-ONLY-1). It runs before the places of the settings, so the
    # setting complexity cannot open another place for a risky job.
    if ($Job['risky']) {
        $riskyPlaces = Get-SfRiskyJobPlace
        $capable = @($capable | Where-Object { $riskyPlaces -ccontains [string]$_['runsOn'] })
        if (-not $capable.Count) {
            return (& $answer 'waits' $null $true ("The job waits for the owner. A risky job runs only $(Get-SfPlaceText -Places $riskyPlaces). No work type there can take it."))
        }
    }
    # Only a builder that runs on a place the settings allow for the job's
    # complexity (SF-JOB-FACTS-1).
    $capable = @($capable | Where-Object { $places -ccontains [string]$_['runsOn'] })
    if (-not $capable.Count) {
        return (& $answer 'waits' $null $true ("The job waits for the owner. The settings file lets a $complexity job run only $(Get-SfPlaceText -Places $places). No work type there can take it."))
    }

    $usable = @($capable | Where-Object { Test-SfWorkTypeUsable -Entry $_ })
    if (-not $usable.Count) {
        # Each capable type has two facts: on or off, and proven (or accepted)
        # or not (SF-REGISTRY-1 reviews). The reason says, for each type, what
        # it still needs: to be set on, the owner's acceptance (or its probe),
        # or both. Only the owner can accept, so the job waits for the owner
        # when any capable type needs acceptance; a sentence that says "set it
        # on" alone for a type that would still wait is false.
        $typeFacts = @($capable | ForEach-Object { Get-SfWorkTypeStopFact -Entry $_ })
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
        if ($typeFacts.Count -eq 1) {
            $only = $typeFacts[0]
            $why = "$first Only $(Join-SfWorkTypeName -Entries @($only.Entry) -Article) can take it, and it is $($only.State). To start the job, $(Get-SfWorkTypeStartAction -Fact $only -Who 'it')."
        }
        else {
            $listed = @($typeFacts | ForEach-Object { '{0} ({1})' -f (Join-SfWorkTypeName -Entries @($_.Entry) -Article), $_.State }) -join ', '
            $actions = @($typeFacts | ForEach-Object { Get-SfWorkTypeStartAction -Fact $_ -Who (Join-SfWorkTypeName -Entries @($_.Entry) -Article) }) -join '; or '
            $why = "$first The work types that can take it are $listed. To start the job, $actions."
        }
        return (& $answer 'waits' $null $needsOwner $why)
    }

    # ---- first match wins; its limit is never passed ----
    $chosen = $usable[0]
    $limit = $chosen['limit']
    $room = Get-SfWorkTypeRoom -Registry $Registry -Entry $chosen -Running $Running
    if ($room.Result -ceq 'full') {
        return (& $answer 'waits' $null $false ("The job waits for {0}. The limit is {1}, and {2} run. {3}" -f (Join-SfWorkTypeName -Entries @($chosen) -Article), $limit['max'], $room.InUseText, $limit['reason']))
    }
    # Only a type with a shared limit waits for the jobs of a removed type
    # (SF-REGISTRY-REMOVE-1).
    if ($room.Result -cne 'room') {
        return (& $answer 'not-known' $null $true (Get-SfRoomNotKnownText))
    }

    $chosenName = Join-SfWorkTypeName -Entries @($chosen) -Article
    $chosenName = $chosenName.Substring(0, 1).ToUpperInvariant() + $chosenName.Substring(1)
    & $answer 'chosen' $chosen['key'] $false ("{0} takes the job. It is the first work type in the routing order that is on and can take this job." -f $chosenName)
}
