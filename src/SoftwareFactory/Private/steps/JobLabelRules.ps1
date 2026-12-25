# The labels of a job ticket that gate a step, and who may change them
# (design section 4, The labels of a job ticket that gate a step;
# SF-OWNER-LABEL-RULE-1, finding SR-13 of the independent review).
#
# Any account with write access can set or remove a label. So the owner wait
# (factory:needs-owner), the round (round:<n>) and the work type
# (worker:<type>) count only by who made the label event. The events come
# through the one parser of the pause and the release stop
# (Get-SfLabelEventList, MergeProofOwnerFields.ps1).
#
# Pure logic, no call leaves the process (CLAUDE.md hard rule 2). Unknown is
# its own answer (hard rule 13): never a pass, and never a change that somebody
# made.

function Get-SfOwnerWaitState {
    <#
        Whether the job ticket waits for the owner, by the owner-only rule:
        $true, $false, or $null for Not known. The guard reads it (the merge
        proof's ownerWait) and the step table reads it (labelRules).

        - The label is on: $true, whoever set it. More waiting is always safe.
        - The label is off: the newest event of the label gives the answer,
          whatever came before it, so no earlier event can turn a removal by
          another account into a pass (review round 2). No event: $false.
          Removed by an owner: $false. Removed by a known account that is not
          an owner: $true, also when no event shows that the label was on: a
          removal proves it. The coordinator then sets the label again, and an
          owner can clear it.
        - $null: the labels, the events or the owners are not readable; the
          newest event says that the label is on, and it is off (GitHub can
          list an event late; not verified); or the author of the removal is
          Not known.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Labels,
        [Parameter()][AllowNull()][object]$Events,
        [Parameter()][AllowNull()][string[]]$Owners
    )
    $name = 'factory:needs-owner'
    if ($Labels -isnot [System.Collections.IList] -or @($Labels | Where-Object { $_ -isnot [string] }).Count) { return $null }
    if ($Labels -contains $name) { return $true }
    $list = Get-SfLabelEventList -Events $Events -Owners $Owners -Name $name
    if ($null -eq $list) { return $null }
    if (-not $list.Count) { return $false }
    $newest = $list[-1]
    if ($newest.Kind -cne 'unlabeled' -or $newest.By -ceq 'unknown') { return $null }
    $newest.By -cne 'owner'
}

function Get-SfTrustedLabelProblem {
    <#
        Whether the round labels (-Kind round) or the work type labels
        (-Kind workType) of the job ticket were set by an account that may set
        them. Returns Known, Problem (the words for the owner, or $null) and
        Counts: with no problem, the label that counted last, or $null.

        Walking the events of the kind in order:
        - an owner's event always counts, and it clears every earlier change
          of another account;
        - a labeled event of the coordinator counts for a round when it is
          the last counted round or one more (with no counted round: 1 or 2),
          and for a work type when no type counts, or the same type. The
          coordinator never lowers a round and never replaces a type, so its
          identity in the hands of a worker cannot do it (SR-01);
        - a labeled event of any other account does not count. On a label that
          is on and counts, it changes nothing;
        - an unlabeled event that is not an owner's, of the round that counted
          last or of a work type that counts, is a change that does not count.
          Of an older round it changes nothing. The coordinator adds the new
          round before it removes the old one (Set-SfCoordinatorLabels), so
          its removal of the last round says that an event is not listed yet:
          Not known, until its event of the same or the next round. It never
          removes a work type;
        - events that do not fit together are Not known (review round 2): a
          removal of a label that no event shows as on, and the removal of a
          label that a Not known author set, because it can be the one that
          counted.
        - a labeled event of an owner settles each other label of the kind from
          before it that is gone from the job ticket with no event, so the way
          out that the words give always works (review round 3).
        Then each label of the kind that is on the job ticket must count.

        Not known (Known $false): the labels, the events, the owners or the
        sources are not readable; the author of a change is Not known; or the
        labels and the events do not agree. -OwnLabels: the labels that this
        run wrote. They count when GitHub does not list their event yet, and
        they never hide a change of another account.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('round', 'workType')][string]$Kind,
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels,
        [Parameter()][AllowNull()][object]$Events,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$OwnLabels = @()
    )
    $answer = { param($known, $why, $counts) [pscustomobject]@{ Known = [bool]$known; Problem = $why; Counts = $counts } }
    if ($null -eq $CoordinatorSources) { return (& $answer $false $null) }
    $prefix = @{ round = 'round:'; workType = 'worker:' }[$Kind]
    $list = Get-SfLabelEventList -Events $Events -Owners $Owners -Prefix $prefix -CoordinatorSources $CoordinatorSources
    if ($null -eq $list) { return (& $answer $false $null) }

    # The names compare with no case: GitHub has one label for a name.
    $roundOf = { param($label) if ($label -match '^round:([1-3])$') { [int]$Matches[1] } else { 0 } }
    # The label a coordinator event may set after the label that counted last.
    $mayFollow = {
        param($label, $after)
        if ($Kind -ceq 'workType') { return ($null -eq $after -or $label -ieq $after) }
        $n = & $roundOf $label
        $from = if ($null -eq $after) { 1 } else { & $roundOf $after }
        $n -ge 1 -and $from -ge 1 -and ($n -eq $from -or $n -eq $from + 1)
    }
    # Each label that the events say is on: trusted, other or unknown. A label
    # that they say is off is $null.
    # $last: the label that counted last. $lost: why the events do not count
    # as they are: other (a change of another account), unknown, or
    # coordinator (its own change of the round is not listed whole yet).
    # $settled: the labels with no event since an owner set another label of
    # the kind. The owner chose then, so such a label may be gone with no event
    # (deleted from the repository, for example), whoever set it. One that is
    # still on the job ticket is judged by its author all the same.
    $on = @{}
    $settled = @{}
    $last = $null
    $lost = $null
    foreach ($one in $list) {
        $label = $one.Label.ToLowerInvariant()
        $settled[$label] = $false
        if ($one.By -ceq 'owner') {
            $lost = $null
            if ($one.Kind -ceq 'labeled') {
                foreach ($older in @($on.Keys)) { $settled[$older] = $true }
                $on[$label] = 'trusted'
                $last = $label
            }
            else {
                # The owner took back the choice, so it settles nothing now.
                if ($label -ceq $last) { $settled = @{} }
                $on[$label] = $null
                if ($null -eq $last -or $on[$last] -cne 'trusted') { $last = @($on.Keys | Where-Object { $on[$_] -ceq 'trusted' } | Sort-Object)[-1] }
            }
            continue
        }
        if ($one.Kind -ceq 'labeled') {
            # A Not known part before this event: the label that counts is
            # not sure, so nobody can say what the coordinator may set now.
            $doubt = $lost -ceq 'unknown' -or @($on.Keys | Where-Object { $_ -cne $label -and $on[$_] -ceq 'unknown' -and -not $settled[$_] }).Count
            if ($on[$label] -ceq 'trusted' -and ($label -ceq $last -or $one.By -ceq 'other')) { continue }
            if ($one.By -ceq 'coordinator' -and (& $mayFollow $label $last) -and -not $doubt) {
                $on[$label] = 'trusted'
                $last = $label
                if ($lost -ceq 'coordinator') { $lost = $null }
            }
            elseif ($one.By -ceq 'coordinator' -and $on[$label] -ceq 'trusted') { continue }
            # Another account that sets the label of a Not known author again
            # does not make that author clear. A round that does not follow,
            # after the coordinator removed the last one, says that an event is
            # not listed.
            elseif ($one.By -ceq 'unknown' -or $on[$label] -ceq 'unknown' -or ($one.By -ceq 'coordinator' -and ($doubt -or $lost -ceq 'coordinator'))) { $on[$label] = 'unknown' }
            else { $on[$label] = 'other' }
            continue
        }
        $was = $on[$label]
        $on[$label] = $null
        $why = if ($null -eq $was -or $was -ceq 'unknown') { 'unknown' }
        elseif ($was -ceq 'trusted' -and ($label -ceq $last -or $Kind -ceq 'workType')) {
            if ($one.By -ceq 'coordinator' -and $Kind -ceq 'workType') { 'other' } else { $one.By }
        }
        else { $null }
        # The worst one stays: other, then unknown, then coordinator.
        if ($why -and $lost -cne 'other' -and -not ($lost -ceq 'unknown' -and $why -ceq 'coordinator')) { $lost = $why }
    }

    $now = @($Labels | Where-Object { $_ -like "$prefix*" } | ForEach-Object { $_.ToLowerInvariant() })
    foreach ($own in @($OwnLabels | Where-Object { $_ -like "$prefix*" } | ForEach-Object { $_.ToLowerInvariant() })) {
        # Also when it is gone from the job ticket: then it is a label with no
        # event that removed it.
        if ($null -eq $on[$own]) {
            $on[$own] = 'trusted'
            $last = $own
            if ($lost -ceq 'coordinator') { $lost = $null }
        }
    }
    if ($lost -ceq 'other' -or @($now | Where-Object { $on[$_] -ceq 'other' }).Count) { return (& $answer $true (Get-SfTrustedLabelWords -Kind $Kind)) }
    if ($lost -or @($now | Where-Object { $on[$_] -cne 'trusted' }).Count) { return (& $answer $false $null) }
    # The events say that a label is on, and the job ticket does not have it.
    # The label that counted last must be there. Of the others, two may be
    # gone: a settled one, and an older round that counted (the coordinator
    # removes it last, and it decides nothing).
    $gone = @($on.Keys | Where-Object { $null -ne $on[$_] -and $now -cnotcontains $_ -and ($_ -ceq $last -or -not ($settled[$_] -or ($Kind -ceq 'round' -and $on[$_] -ceq 'trusted'))) })
    if ($gone.Count) { return (& $answer $false $null) }
    & $answer $true $null $last
}

function Get-SfJobLabelRules {
    <#
        The three rules for one job ticket, as the step table reads them
        (labelRules): ownerWait ($true, $false or $null), round and workType
        (the words for the owner when a change does not count, or $null), and
        known ($false when a part of the answer is Not known). roundCounts is
        the round label that counted last, for the label repair
        (Get-SfTrustedLabelRepair).
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels,
        [Parameter()][AllowNull()][object]$Events,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$OwnLabels = @()
    )
    $wait = Get-SfOwnerWaitState -Labels @($Labels) -Events $Events -Owners $Owners
    $round = Get-SfTrustedLabelProblem -Kind round -Labels @($Labels) -Events $Events -Owners $Owners -CoordinatorSources $CoordinatorSources -OwnLabels $OwnLabels
    $type = Get-SfTrustedLabelProblem -Kind workType -Labels @($Labels) -Events $Events -Owners $Owners -CoordinatorSources $CoordinatorSources -OwnLabels $OwnLabels
    [ordered]@{
        ownerWait   = $wait
        round       = $round.Problem
        workType    = $type.Problem
        known       = ($null -ne $wait -and $round.Known -and $type.Known)
        roundCounts = $round.Counts
    }
}

function Get-SfLabelRuleStates {
    <# The states where the labels that gate a step are checked: the step table moves a job there, or writes to it. #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    'to-sort', 'ready', 'building', 'review', 'ci'
}

function Get-SfTrustedLabelRepair {
    <#
        The part of the label repair (Get-SfLabelRepair) that the label rules
        let through. The repair reads names only. A round label goes only
        when the rules know every part of the answer, find no change of
        another account in the rounds, and the round label that counted last
        is another one: the coordinator never removes the newest round. The
        old state label goes in each case.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Repair, [Parameter()][AllowNull()][object]$Rules)
    $may = ($Rules -is [System.Collections.IDictionary] -and $Rules['known'] -eq $true -and -not $Rules['round'] -and $Rules['roundCounts'] -is [string])
    @($Repair | Where-Object { $_ -and ($_ -cnotlike 'round:*' -or ($may -and $_ -cne $Rules['roundCounts'])) })
}

function Test-SfLabelRuleNeed {
    <#
        True when the job reader reads the events of the job ticket: at the
        states of Get-SfLabelRuleStates, unless the job waits for the owner
        with its label on and its status comment shows that wait (the step
        table then answers with no other part). Also true when the label
        repair would remove a round label, at each state: who set the rounds
        decides it (Get-SfTrustedLabelRepair). One rule for the reader and
        for ConvertTo-SfCoordinatorJob.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels, [Parameter()][AllowNull()][AllowEmptyString()][string]$StatusBody)
    if (@((Get-SfLabelRepair -Labels $Labels -StatusBody $StatusBody) | Where-Object { $_ -clike 'round:*' }).Count) { return $true }
    $state = Get-SfJobLabelState -Labels $Labels
    if ($state.State -cnotin (Get-SfLabelRuleStates)) { return $false }
    if (-not $state.NeedsOwner) { return $true }
    $status = ConvertFrom-SfStatusComment -Body $StatusBody
    -not ($status.Result -eq 'ok' -and $status.Status['needsOwner'] -eq $true)
}

function Get-SfOwnerWaitRemovedWords {
    <# The sentences for a job whose wait label another account removed. The owner reads them. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'An account that is not an owner removed the label "Waits for the owner". The job still waits. To go on, remove that label yourself on the GitHub page of the job ticket.'
}

function Get-SfTrustedLabelWords {
    <# The sentences for a change of the round or the work type label that does not count. The owner reads them. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateSet('round', 'workType')][string]$Kind)
    if ($Kind -ceq 'round') {
        return 'Round: a change of the round label does not count. An owner did not make it, and it is not a step of the coordinator. Remove each round label yourself on the GitHub page of the job ticket. Add the correct round label. Then remove the label "Waits for the owner".'
    }
    'Work type: a change of the work type label does not count. An owner did not make it, and it is not a step of the coordinator. Remove each work type label yourself on the GitHub page of the job ticket. Add the correct work type label. Then remove the label "Waits for the owner".'
}

function Get-SfLabelRuleStop {
    <#
        The step table's answer to labelRules: the reason why the job waits
        for the owner, or $null when the step table goes on. -StatusReason:
        the reason in the status comment while it shows the wait, or $null.
        After a removal of the wait by another account, that reason stays
        after the notice, one time, cut to what a status comment holds. The
        sentence that the writer adds at its end is taken off first: the
        writer adds it again.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Rules, [Parameter()][AllowNull()][string]$StatusReason)
    $limit = 1000
    $unread = 'Not known: the coordinator could not read who changed the labels of the job ticket.'
    if ($Rules -isnot [System.Collections.IDictionary]) { return $unread }
    if ($Rules['ownerWait'] -is [bool] -and $Rules['ownerWait']) {
        $notice = Get-SfOwnerWaitRemovedWords
        if (-not $StatusReason) { return $notice }
        $old = Get-SfReasonWithoutModelFamily -Reason $StatusReason
        $text = if ($old.StartsWith($notice, [System.StringComparison]::Ordinal)) { $old } else { "$notice The reason was: $old" }
        if ($text.Length -gt $limit) { $text = $text.Substring(0, $limit - 3) + '...' }
        return $text
    }
    foreach ($kind in 'round', 'workType') {
        if (-not $Rules.Contains($kind)) { return $unread }
        if ($Rules[$kind]) { return [string]$Rules[$kind] }
    }
    if ($Rules['ownerWait'] -isnot [bool]) { return $unread }
    $null
}
