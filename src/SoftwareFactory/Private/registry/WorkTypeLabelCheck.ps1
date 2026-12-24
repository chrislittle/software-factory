# The check of the work type label of a job at Ready (design section 7, The
# check of the work type label; SF-ROUTE-PIN-1).
#
# Before this check, the step table read the type of the label through the
# builder room only. A type that was off gave "No builder of this work type has
# room.", a type outside the registry gave "could not count the free
# builders", and a type that cannot take the job started.
#
# Pure: no call leaves the process. The check only stops a start. It never
# chooses a type, and it never changes the label.

function Test-SfWorkTypeLabelNeedsItem {
    <#
        Whether the check needs the item file of the job for this work type:
        true when the canDo of the builder does not list every need, or when
        it runs at a place that takes no risky job. A builder that can take
        every job needs no read. A type that is no builder in the registry
        needs none either: the check stops it without one.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Registry, [Parameter()][AllowNull()][AllowEmptyString()][string]$WorkType)
    $entry = Get-SfStartWorkType -Registry $Registry -Kind 'builder' -JobWorkType $WorkType
    if ($null -eq $entry) { return $false }
    if (@('pc-tools', 'local-suite', 'risky-path' | Where-Object { @($entry['canDo']) -cnotcontains $_ }).Count) { return $true }
    $null -ne (Get-SfRiskyBuilderPlaceWords -Place $entry['runsOn'])
}

function Get-SfWorkTypeLabelAnswer {
    <#
    .SYNOPSIS
        Whether the work type of the job's worker:<type> label can take the
        job.
    .DESCRIPTION
        -Registry: from ConvertFrom-SfWorkTypeRegistry, or $null.
        -WorkType: the type that the label names. -Issue, -ItemFile and
        -Settings: as for Get-SfJobRouteFacts.
        Returns result and reason ($null for can):
        - can: the builder may start.
        - waits: the type is only off, or it is not built. The job waits, and
          it goes on by itself when that changes, as in routing.
        - cannot and not-known: the job waits for the owner. It goes on only
          after the owner removes factory:needs-owner, so each reason says so.
        What the type can take comes before its state: "set it on" alone is
        no help for a type that cannot take the job, and it is not true while
        a fact of the job is Not known. The limit of the type is not read
        here (Test-SfBuilderRoom).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$WorkType,
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object]$ItemFile,
        [Parameter()][AllowNull()][object]$Settings
    )
    $answer = { param($result, $why) [ordered]@{ result = $result; reason = $why } }
    # The words of Get-SfRoomNotKnownText: a job with this label does not go
    # on before the owner removes it.
    $forOwner = { param($result, $why) & $answer $result "$why Then remove the label factory:needs-owner from the job ticket. The job waits for the owner." }
    if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        return (& $forOwner 'not-known' 'Not known: the coordinator could not read the work-type registry. Correct the file .factory/work-types.json on the default branch.')
    }
    $label = 'The work type label of the job ticket names'
    $named = @($Registry['workTypes'] | Where-Object { $_['key'] -ceq $WorkType })
    if (-not $named.Count) {
        return (& $forOwner 'cannot' "$label a work type that is not in the registry. Replace the label with the label of a builder in the registry.")
    }
    $entry = $named[0]
    # The registry gives the name with no length limit, and the status reason
    # holds 1000 characters: the cut of the scripts check.
    $name = Join-SfWorkTypeName -Entries @(@{ name = (Get-SfAppShortText -Text ([string]$entry['name']) -Max (Get-SfWorkerScriptCut -Of 'name')) }) -Article
    if (@($entry['roles']) -cnotcontains 'builder') {
        return (& $forOwner 'cannot' "$label $name. That work type is not a builder. Replace the label with the label of a builder.")
    }

    # ---- the needs that the type leaves open; each fact is known or has a why ----
    $canDo = @($entry['canDo'])
    $placeWhy = Get-SfRiskyBuilderPlaceWords -Place $entry['runsOn']
    $unknown = [System.Collections.Generic.List[string]]::new()
    $repair = [System.Collections.Generic.List[string]]::new()
    $needs = [System.Collections.Generic.List[string]]::new()
    if (Test-SfWorkTypeLabelNeedsItem -Registry $Registry -WorkType $WorkType) {
        # A risk: label comes first, as in routing: no rule lowers it.
        $labels = if ($Issue -is [System.Collections.IDictionary]) { [string[]](Get-SfAppLabelName -Issue $Issue) } else { @() }
        $risky = [bool]@($labels | Where-Object { $_ -clike 'risk:*' }).Count
        $item = Get-SfJobItemText -Issue $Issue -ItemFile $ItemFile
        if ($null -ne $item.Why) {
            $unknown.Add($item.Why)
            $repair.Add('Write the path of one item file in the job ticket text. Put that file on the default branch.')
        }
        else {
            if (-not $risky -and ($null -ne $placeWhy -or $canDo -cnotcontains 'risky-path')) {
                $rules = Get-SfItemPathsRisk -Text $item.Text -Settings $Settings
                if ($null -ne $rules.Why) {
                    $unknown.Add($rules.Why)
                    $repair.Add($(if ($rules.Why -clike '*settings file*') { 'Correct the settings file .factory/settings.json on the default branch.' }
                            else { 'Put one Paths line in the item file on the default branch, with the plain paths that the job changes.' }))
                }
                else { $risky = $rules.Risky }
            }
            if ($canDo -cnotcontains 'pc-tools' -or $canDo -cnotcontains 'local-suite') {
                $read = Get-SfItemNeeds -Text $item.Text
                if ($null -ne $read.Why) {
                    $unknown.Add($read.Why)
                    $repair.Add('Put one Needs line in the item file on the default branch, with none, pc-tools or local-suite.')
                }
                else { foreach ($need in @($read.Needs)) { $needs.Add($need) } }
            }
        }
        if ($risky) { $needs.Add('risky-path') }
    }
    $missing = @($needs | Where-Object { $canDo -cnotcontains $_ })
    # Only the risk stands in the way: the words that name the places.
    if ($needs -ccontains 'risky-path' -and $null -ne $placeWhy -and -not @($missing | Where-Object { $_ -cne 'risky-path' }).Count) {
        return (& $forOwner 'cannot' $placeWhy)
    }
    if ($missing.Count) {
        $words = @(
            if ($missing -ccontains 'pc-tools') { 'The job needs a tool that only the PC has.' }
            if ($missing -ccontains 'local-suite') { 'The job needs a local suite run.' }
            if ($missing -ccontains 'risky-path') { 'The job is risky.' }
        ) -join ' '
        return (& $forOwner 'cannot' "$words $label $name. That work type cannot take such a job. Replace the label with the label of a builder that can.")
    }

    # ---- on, and proven or accepted: the words of routing ----
    $fact = if (Test-SfWorkTypeUsable -Entry $entry) { $null } else { Get-SfWorkTypeStopFact -Entry $entry }
    $first = if ($null -eq $fact) { '' } else { "$label $name. That work type is $($fact.State)." }
    # No owner can accept a not-built type (SF-ROUTE-NOT-BUILT-1), so the wait
    # is not for the owner. The owner can still replace the label.
    if ($null -ne $fact -and $fact.NotBuilt) { return (& $answer 'waits' "$first Replace the label with the label of another builder.") }
    # Every fact that is Not known, not only the first: the owner corrects
    # them all, and then the job goes on.
    if ($unknown.Count) { return (& $forOwner 'not-known' ((@($unknown) + @($repair)) -join ' ')) }
    if ($null -ne $fact) {
        $start = "$first To start the job, $(Get-SfWorkTypeStartAction -Fact $fact -Who 'it'). Or replace the label with the label of another builder."
        # Only off: "set it on" is all that the job needs.
        if (-not $fact.NeedsAccept) { return (& $answer 'waits' $start) }
        return (& $forOwner 'cannot' $start)
    }
    & $answer 'can' $null
}

function Get-SfWorkTypeLabelStop {
    <#
        Why a job at Ready starts no builder, from the answer of
        Get-SfWorkTypeLabelAnswer: the Step (wait or wait-for-owner) and the
        Reason. $null when the type can take the job. An answer that is
        missing, or of another shape, is Not known (hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Answer)
    if ($Answer -is [System.Collections.IDictionary] -and $Answer['result'] -is [string]) {
        if ($Answer['result'] -ceq 'can') { return $null }
        if ($Answer['result'] -cin 'waits', 'cannot', 'not-known' -and $Answer['reason'] -is [string] -and $Answer['reason']) {
            return [pscustomobject]@{ Step = $(if ($Answer['result'] -ceq 'waits') { 'wait' } else { 'wait-for-owner' }); Reason = $Answer['reason'] }
        }
    }
    [pscustomobject]@{
        Step   = 'wait-for-owner'
        Reason = 'Not known: the coordinator did not read whether the work type of the job can take the job. ' +
        'Remove the label factory:needs-owner from the job ticket, and the coordinator reads it again. The job waits for the owner.'
    }
}
