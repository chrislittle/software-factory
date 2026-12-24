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
        - The label is off: any account can have set the wait, and only an
          owner's own unlabeled event clears it. After a removal by another
          account it is $true, until an owner removes the label.
        - $null: the labels, the events or the owners are not readable; the
          events say that the label is on, and it is off (GitHub can list an
          event late; not verified); or the author of a removal is Not known.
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
    $on = $false
    $waits = $false
    $unknown = $false
    foreach ($one in $list) {
        if ($one.Kind -ceq 'labeled') { $on = $true; $waits = $true; continue }
        $on = $false
        if ($one.By -ceq 'owner') { $waits = $false; $unknown = $false }
        elseif ($one.By -ceq 'unknown') { $unknown = $true }
    }
    if ($on -or ($waits -and $unknown)) { return $null }
    $waits
}

function Get-SfTrustedLabelProblem {
    <#
        Whether the round labels (-Kind round) or the work type labels
        (-Kind workType) of the job ticket were set by an account that may set
        them. Returns Known and Problem (the words for the owner, or $null).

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
        - an unlabeled event that is not an owner's, of the label that counted
          last, is a change that does not count. The coordinator removes only
          an older round: it adds the new label first
          (Set-SfCoordinatorLabels).
        Then each label of the kind that is on the job ticket must count.

        Not known (Known $false): the labels, the events, the owners or the
        sources are not readable; the author of a change is Not known; or the
        labels and the events do not agree. -OwnLabels: the labels that this
        run wrote. They count when GitHub does not list their event yet.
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
    $answer = { param($known, $why) [pscustomobject]@{ Known = [bool]$known; Problem = $why } }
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
    $on = @{}
    $last = $null
    $lost = $null
    foreach ($one in $list) {
        $label = $one.Label.ToLowerInvariant()
        if ($one.By -ceq 'owner') {
            $lost = $null
            if ($one.Kind -ceq 'labeled') { $on[$label] = 'trusted'; $last = $label }
            else {
                $on[$label] = $null
                $last = @($on.Keys | Where-Object { $on[$_] -ceq 'trusted' } | Sort-Object)[-1]
            }
            continue
        }
        if ($one.Kind -ceq 'labeled') {
            if ($on[$label] -ceq 'trusted') { continue }
            if ($one.By -ceq 'coordinator' -and (& $mayFollow $label $last)) { $on[$label] = 'trusted'; $last = $label }
            else { $on[$label] = $(if ($one.By -ceq 'unknown') { 'unknown' } else { 'other' }) }
            continue
        }
        if ($label -ceq $last -and $on[$label] -ceq 'trusted' -and $lost -cne 'other') { $lost = $(if ($one.By -ceq 'unknown') { 'unknown' } else { 'other' }) }
        $on[$label] = $null
    }

    $now = @($Labels | Where-Object { $_ -like "$prefix*" } | ForEach-Object { $_.ToLowerInvariant() })
    foreach ($own in @($OwnLabels | Where-Object { $_ -like "$prefix*" } | ForEach-Object { $_.ToLowerInvariant() })) {
        if ($now -ccontains $own -and $null -eq $on[$own]) { $on[$own] = 'trusted'; $last = $own }
    }
    if ($lost -ceq 'other' -or @($now | Where-Object { $on[$_] -ceq 'other' }).Count) { return (& $answer $true (Get-SfTrustedLabelWords -Kind $Kind)) }
    if ($lost -or @($now | Where-Object { $on[$_] -cne 'trusted' }).Count) { return (& $answer $false $null) }
    # The events say that the newest label is on, and the job ticket does not
    # have it.
    if ($null -ne $last -and $null -ne $on[$last] -and $now -cnotcontains $last) { return (& $answer $false $null) }
    & $answer $true $null
}

function Get-SfJobLabelRules {
    <#
        The three rules for one job ticket, as the step table reads them
        (labelRules): ownerWait ($true, $false or $null), round and workType
        (the words for the owner when a change does not count, or $null), and
        known ($false when a part of the answer is Not known).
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
        ownerWait = $wait
        round     = $round.Problem
        workType  = $type.Problem
        known     = ($null -ne $wait -and $round.Known -and $type.Known)
    }
}

function Get-SfLabelRuleStates {
    <# The states where the labels that gate a step are checked: the step table moves a job there, or writes to it. #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    'to-sort', 'ready', 'building', 'review', 'ci'
}

function Test-SfLabelRuleNeed {
    <#
        True when the job reader reads the events of the job ticket: at the
        states of Get-SfLabelRuleStates, unless the job waits for the owner
        with its label on and its status comment shows that wait (the step
        table then answers with no other part). One rule for the reader and
        for ConvertTo-SfCoordinatorJob.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels, [Parameter()][AllowNull()][AllowEmptyString()][string]$StatusBody)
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
