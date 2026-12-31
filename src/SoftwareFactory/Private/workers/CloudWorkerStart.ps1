# The rules of a worker start in Anthropic's cloud (design section 7, How a
# worker starts, the place anthropic-cloud; SF-WORKER-START-CLOUD-1).
#
# The cloud scheduled task of a Claude cloud work type has a fixed prompt
# (cloud-worker, cloud-reviewer or cloud-security-reviewer .prompt.md in
# src/routines/). The prompt runs one command,
# Invoke-SfCloudWorkerStart, and that command decides with the functions
# here. The model decides nothing about a start.
#
# THE RULES
# - Only a start record from a coordinator source of the settings file counts
#   (Test-SfTrustedCommentAuthor): anybody can comment on a job ticket.
# - A start record with its end record starts nothing, and a start record of
#   another work type starts nothing. The state of each worker comes from the
#   coordinator's own reader (Get-SfJobWorkers).
# - Two events at once: each run posts one claim comment on the job ticket,
#   waits, and reads the job ticket again. Only the lowest claim after the
#   start record starts the worker. A claim counts only from an account that
#   may end that kind of worker (Test-SfWorkerEndAuthor), so a stranger's
#   claim blocks nothing.
# - A claim is never taken over. A run that stops after its claim leaves a
#   worker that never starts: the time limit of the work type ends that wait
#   (design section 14.3). A takeover could start a second worker beside one
#   that still runs.
#
# Not verified (design section 5, The lock): that GitHub gives comment ids in
# creation order, and lists every comment 10 seconds after it was posted. A
# run whose own claim is not in the list says Not known and starts nothing.
#
# Pure: no call leaves the process.

function Get-SfWorkerStartLabel {
    <#
        The label that the coordinator writes after the start record of a
        worker that an issue event starts:
          - a worker in Anthropic's cloud: start:<kind>, for a builder, a
            reviewer or a security reviewer;
          - the builder of the Copilot cloud agent (Test-SfCopilotAgentWorkType):
            start:copilot-cloud-agent (Get-SfCopilotAgentStartLabel). Any
            other kind of that work type gets no label.
        $null for every other place and kind, where nothing waits for a
        label event.

        Why a label: a cloud scheduled task starts on an issue event, and
        the start record is a comment. The cloud scheduled tasks page does
        not say that a comment makes an issue event (design section 7). A
        label does. So the label event after the start record is the event
        that finds the start record on the job ticket. It is never proof: the run reads the
        job ticket fresh.

        The Copilot cloud agent gets start:copilot-cloud-agent for its
        builder (SF-COPILOT-AGENT-START-NO-PC-1): the factory workflow
        factory-copilot-start.yml of the target runs on that label event. A
        label of its own keeps the two paths apart, so a Claude cloud task
        never runs for a Copilot job, and the workflow never for a Claude job.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Entry, [Parameter(Mandatory)][string]$Kind)
    if ($Entry -isnot [System.Collections.IDictionary]) { return $null }
    if (Test-SfCopilotAgentWorkType -Entry $Entry) {
        if ($Kind -ceq 'builder') { return (Get-SfCopilotAgentStartLabel) }
        return $null
    }
    if ($Entry['runsOn'] -cne 'anthropic-cloud') { return $null }
    # The kinds of Get-SfWorkerScriptKind, written out: the coordinator calls
    # this function, and its allow-list gate lets no Get-Command through. A
    # test holds the two lists together.
    if ($Kind -cnotin 'builder', 'reviewer', 'security-reviewer') { return $null }
    "start:$Kind"
}

function Test-SfStartLabelName {
    <#
        Whether a label is one that the coordinator writes to start a worker
        (Get-SfWorkerStartLabel). Any other label that starts with "start:"
        is the target's own, and the factory never removes it.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Name)
    # Contains compares each character. -cin ignores some that nobody sees.
    $names = [System.Collections.Generic.List[string]]@('start:builder', 'start:reviewer', 'start:security-reviewer', (Get-SfCopilotAgentStartLabel))
    $names.Contains($Name)
}

function Get-SfNeededStartLabel {
    <#
        The start labels that a job ticket needs now: one for each running
        worker that Get-SfWorkerStartLabel gives a label and that no run
        claimed yet. After the claim the label has done its work
        (SF-CLOUD-WORKER-NOISE-1). The repair (Get-SfStartLabelRepair) and
        the removal (Get-SfSpentStartLabel) both read this one answer, so one
        never undoes the other.

        -ClaimsOf from Get-SfWorkerClaims: only a claim that it counts takes
        the need away, so the comment of a stranger does not. With $null, no
        worker is claimed.

        Returns Labels, and Known: $false when the label of an unclaimed
        running worker is not known, because the registry did not come
        through its reader or has no single entry for the work type. Known is
        also $false for an unclaimed worker with the state not-known
        (Add-SfWorkerTimeLimit): it can still run, so its label is not spent.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Workers, [Parameter()][AllowNull()][object]$Registry, [Parameter()][AllowNull()][hashtable]$ClaimsOf)
    $known = $true
    $registryRead = ($null -ne $Registry -and (Test-SfWorkTypeRegistryMark -Registry $Registry))
    $needed = [System.Collections.Generic.List[string]]::new()
    foreach ($w in @($Workers | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['state'] -cin 'running', 'not-known' })) {
        if ($null -ne $ClaimsOf -and $ClaimsOf.ContainsKey([long]$w['id']) -and $ClaimsOf[[long]$w['id']].Count) { continue }
        if ($w['state'] -ceq 'not-known') { $known = $false; continue }
        $entry = @(if ($registryRead) { $Registry['workTypes'] | Where-Object { $_['key'] -ceq [string]$w['workType'] } })
        if ($entry.Count -ne 1) { $known = $false; continue }
        $label = Get-SfWorkerStartLabel -Entry $entry[0] -Kind ([string]$w['kind'])
        if ($label -and -not $needed.Contains($label)) { $needed.Add($label) }
    }
    [pscustomobject]@{ Labels = $needed.ToArray(); Known = $known }
}

function Get-SfStartLabelRepair {
    <#
        The start labels that a job ticket needs (Get-SfNeededStartLabel) and
        lacks. The coordinator writes the label after the start record. A run
        that stops between the two leaves a start record that no label event
        follows, and this repair writes the label in the next run
        (CLAUDE.md hard rule 3). A worker that a run claimed gets no label
        again.

        -Workers from Get-SfJobWorkers; -Labels of the job ticket; -Registry
        from its reader; -ClaimsOf from Get-SfWorkerClaims. With no registry
        that the reader accepted, nothing is repaired.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Workers, [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Labels, [Parameter()][AllowNull()][object]$Registry, [Parameter()][AllowNull()][hashtable]$ClaimsOf)
    $have = @($Labels | ForEach-Object { [string]$_ })
    # Written out one by one: the caller collects them with @().
    foreach ($label in (Get-SfNeededStartLabel -Workers $Workers -Registry $Registry -ClaimsOf $ClaimsOf).Labels) {
        if ($have -cnotcontains $label) { $label }
    }
}

function Get-SfSpentStartLabel {
    <#
        The start labels on a job ticket that no worker needs any more
        (Get-SfNeededStartLabel; SF-CLOUD-WORKER-NOISE-1): a run claimed the
        worker, the worker ended, or it is past its time limit.

        Why they come off: the trigger of a cloud worker task is the event
        issues.labeled with a filter on the labels that the ISSUE has, not on
        the label of the event. While start:<kind> is on the job ticket, each
        label that anybody adds starts one more session (measured in the
        sandbox, 2026-12-30; design section 7).

        When the need of one worker is not known, no label is spent:
        a label that a worker still needs must stay.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Workers, [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Labels, [Parameter()][AllowNull()][object]$Registry, [Parameter()][AllowNull()][hashtable]$ClaimsOf)
    $need = Get-SfNeededStartLabel -Workers $Workers -Registry $Registry -ClaimsOf $ClaimsOf
    if (-not $need.Known) { return }
    foreach ($label in @($Labels | ForEach-Object { [string]$_ })) {
        if ((Test-SfStartLabelName -Name $label) -and $need.Labels -cnotcontains $label) { $label }
    }
}

function New-SfWorkerClaimLine {
    <#
        The first line of a claim comment: the run that posts it means to
        start the worker of one start record. It names the kind, the round,
        the start commit and the work type of that start record, and a
        random token (New-SfLockToken).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Worker, [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9]{16,64}$')][string]$Token)
    $commitWord = if ($Worker['startCommit']) { [string]$Worker['startCommit'] } else { 'none' }
    "claim worker $($Worker['kind']) round $($Worker['round']) commit $commitWord type $($Worker['workType']) token $Token"
}

function New-SfWorkerClaimText {
    <#
        The text of a claim comment: the claim line (New-SfWorkerClaimLine),
        and for a cloud session a second line "Session: <address>", which the
        control panel shows as a link (design section 7, The session line;
        SF-APP-ONE-JOB-1).

        -SessionId is the value of CLAUDE_CODE_REMOTE_SESSION_ID. Claude
        Code's page "Cloud environments" (Link output back to the session,
        read 2026-12-31) says that the id has the prefix cse_, and that the
        address has the prefix session_. A value in any other form gives no
        line, and the start goes on: the line decides nothing. The value goes
        into a public comment, so only letters and digits pass.

        -Model is the model of the session (Read-SfSessionModel) for a claim in
        Anthropic's cloud, and any other text there when nobody knows it. The
        last line is then "Model: <id>" or "Model: Not known" (design section
        7, The model line; SF-MODEL-NEWEST-1). With no -Model, the claim has no
        such line: only a session in Anthropic's cloud names its model.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Worker,
        [Parameter(Mandatory)][string]$Token,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$SessionId,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Model
    )
    $lines = @(New-SfWorkerClaimLine -Worker $Worker -Token $Token)
    if ($SessionId -cmatch '\Acse_([A-Za-z0-9]{8,128})\z') { $lines += "Session: https://claude.ai/code/session_$($Matches[1])" }
    if ($Model) { $lines += "Model: $(if (Test-SfClaudeModelId $Model) { $Model } else { 'Not known' })" }
    $lines -join [char]10
}

function ConvertFrom-SfWorkerClaimLine {
    <#
        Reads the first line of a comment as a worker claim, or gives $null.
        The whole first line must be the claim: Claude Code adds a footer to
        each comment that a cloud scheduled task posts (measured,
        SF-ROUTINE-PROBES-1), so the lines after it are not read.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    if (-not $Body) { return $null }
    $first = (($Body -replace "`r`n", "`n").Split("`n")[0]).Trim()
    if ($first -cnotmatch '^claim worker (builder|reviewer|security-reviewer) round ([1-3]) commit ([0-9a-f]{40}|none) type ([a-z0-9]+(?:-[a-z0-9]+)*) token ([A-Za-z0-9]{16,64})$') { return $null }
    [ordered]@{
        kind        = $Matches[1]
        round       = [int]$Matches[2]
        startCommit = $(if ($Matches[3] -ceq 'none') { $null } else { $Matches[3] })
        workType    = $Matches[4]
        token       = $Matches[5]
    }
}

function Get-SfWorkerClaims {
    <#
        The claims of each worker, one reader for the cloud start and the PC
        start (SF-WORKER-START-PC-1). -Workers: running workers from
        Get-SfJobWorkers (kind, round, startCommit, workType, id).

        A claim is for the newest worker before it that has its kind, its
        round, its start commit and its work type: a claim from before the
        start record is for an earlier worker. A claim counts only from an
        account that may end that kind of worker (Test-SfWorkerEndAuthor), so
        a stranger's claim blocks nothing.

        Returns a hashtable: the start record's comment id -> the claim
        comments of that worker, in the order of their ids. Every worker has
        an entry, empty when it has no claim.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Workers,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners
    )
    $claimsOf = @{}
    foreach ($w in @($Workers)) { $claimsOf[[long]$w['id']] = [System.Collections.Generic.List[System.Collections.IDictionary]]::new() }
    foreach ($c in @($Comments | Where-Object { $_ -is [System.Collections.IDictionary] } | Sort-Object { [long]$_['id'] })) {
        $line = ConvertFrom-SfWorkerClaimLine -Body ([string]$c['body'])
        if ($null -eq $line) { continue }
        $owner = $null
        foreach ($w in @($Workers)) {
            if ([long]$c['id'] -le [long]$w['id']) { continue }
            $same = ($line['workType'] -ceq [string]$w['workType']) -and ($line['kind'] -ceq [string]$w['kind']) -and ($line['round'] -eq $w['round']) -and
                (Test-SfWorkerScriptSameCommit -Left $line['startCommit'] -Right $w['startCommit'])
            if ($same -and ($null -eq $owner -or [long]$w['id'] -gt [long]$owner['id'])) { $owner = $w }
        }
        if ($null -eq $owner) { continue }
        if (-not (Test-SfWorkerEndAuthor -Comment $c -Kind ([string]$owner['kind']) -TrustedSources $TrustedSources -Owners $Owners)) { continue }
        $claimsOf[[long]$owner['id']].Add($c)
    }
    $claimsOf
}

function Get-SfCloudWorkerStartDecision {
    <#
    .SYNOPSIS
        Says whether a run in Anthropic's cloud, or a run of the factory
        workflow of the Copilot cloud agent (-Place copilot-workflow),
        starts a worker for one job ticket and one work type.
    .DESCRIPTION
        -Issue: the job ticket as GitHub gives it, or $null when the read
        failed. -Comments: every comment of it, or $null when the read
        failed. -WorkType: the key of the work type of this cloud scheduled
        task. -Registry: the registry from its reader. -CoordinatorSources,
        -TrustedSources and -Owners: from the settings file. -Now: the clock,
        read after the comments. A start record past the time limit of the
        work type starts nothing, and one whose time is Not known is Not
        known (design section 14.3; SF-WORKER-TIME-LIMIT-1). -ClaimId: the
        comment id of the claim of this run, or 0 before the claim.

        Returns Result, Reason (one plain sentence, or $null), Worker (the
        start record: kind, round, startCommit, workType, rulesCommit and id)
        and Entry (the registry entry):
          claim      (only with -ClaimId 0) Worker is the oldest start record
                     that runs and has no claim: the run posts its claim,
                     waits, and asks again with -ClaimId;
          start      (only with a -ClaimId) the claim of this run is the
                     lowest claim for the start record;
          nothing    there is nothing to start, and Reason says why. Lost is
                     $true when the claim of this run was not the lowest:
                     the run can then look for another start record;
          not-known  a read failed, GitHub did not list the claim of this
                     run, or the job has a read wait (SF-READ-WAIT-TIME-1).
                     The run starts nothing (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter(Mandatory)][string]$WorkType,
        [Parameter()][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter(Mandatory)][DateTimeOffset]$Now,
        [Parameter()][long]$ClaimId = 0,
        # The place of the run: anthropic-cloud, the cloud scheduled task of
        # a Claude cloud work type; copilot-workflow, the factory workflow
        # that starts the Copilot cloud agent (SF-COPILOT-AGENT-START-NO-PC-1).
        [Parameter()][ValidateSet('anthropic-cloud', 'copilot-workflow', IgnoreCase = $false)][string]$Place = 'anthropic-cloud'
    )
    $answer = { param($result, $why, $worker, $entry) [pscustomobject]@{ Result = $result; Reason = $why; Worker = $worker; Entry = $entry; Lost = $false } }

    # ---- the work type ----
    if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        return (& $answer 'not-known' 'Not known: the work-type registry did not come through its reader.' $null $null)
    }
    $entries = @($Registry['workTypes'] | Where-Object { $_['key'] -ceq $WorkType })
    if ($entries.Count -ne 1) { return (& $answer 'nothing' "The registry has no work type $WorkType." $null $null) }
    $entry = $entries[0]
    $name = [string]$entry['name']
    if ($Place -ceq 'copilot-workflow') {
        if (-not (Test-SfCopilotAgentWorkType -Entry $entry)) { return (& $answer 'nothing' "The work type $name is not the Copilot cloud agent." $null $entry) }
    }
    elseif ($entry['runsOn'] -cne 'anthropic-cloud') { return (& $answer 'nothing' "The work type $name does not run in Anthropic's cloud." $null $entry) }

    # ---- the job ticket, read fresh ----
    if ($Issue -isnot [System.Collections.IDictionary]) { return (& $answer 'not-known' 'Not known: the run could not read the job ticket.' $null $entry) }
    # Test-SfAppJobIssue says no for a pull request and for the status issue.
    if ($Issue['state'] -cne 'open' -or -not (Test-SfAppJobIssue -Issue $Issue)) {
        return (& $answer 'nothing' 'The issue is not an open job ticket.' $null $entry)
    }
    $labels = [string[]](Get-SfAppLabelName -Issue $Issue)
    if ($labels -ccontains 'factory:stopped') { return (& $answer 'nothing' 'The job is stopped.' $null $entry) }
    if ($null -eq $Comments) { return (& $answer 'not-known' 'Not known: the run could not read the comments of the job ticket.' $null $entry) }

    # ---- the start record, by its author, with no end record ----
    $read = Get-SfJobWorkers -Comments @($Comments) -CoordinatorSources @($CoordinatorSources) -TrustedSources @($TrustedSources) -Owners $Owners
    if (-not $read.Known) { return (& $answer 'not-known' 'Not known: the run could not read the state of the workers of the job ticket.' $null $entry) }
    $mine = @($read.Workers | Where-Object { $_['workType'] -ceq $WorkType })
    if (-not $mine.Count) { return (& $answer 'nothing' "The job ticket has no start record for the work type $name." $null $entry) }
    $running = @($mine | Where-Object { $_['state'] -ceq 'running' } | Sort-Object { [long]$_['id'] })
    if (-not $running.Count) { return (& $answer 'nothing' "Each start record for the work type $name has its end record." $null $entry) }
    # One work type can fill two roles, and the coordinator then starts two
    # workers in one step. Each start record gets its own run, so every
    # start record of a kind that the work type fills is a candidate, the
    # oldest first.
    $candidates = @($running | Where-Object { @($entry['roles']) -ccontains [string]$_['kind'] })
    if (-not $candidates.Count) {
        $who = @{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[[string]$running[-1]['kind']]
        return (& $answer 'nothing' "The start record names the $who. The work type $name does not fill that role." $running[-1] $entry)
    }

    # ---- the time limit of the work type ----
    # The coordinator reads a start record past its limit as a failed worker,
    # so no run starts it any more.
    $limits = @($candidates | ForEach-Object { [pscustomobject]@{ Worker = $_; Limit = (Get-SfWorkerTimeLimitState -StartedAt $_['startedAt'] -Entry $entry -Now $Now -Kind ([string]$_['kind'])) } })
    $candidates = @($limits | Where-Object { $_.Limit.State -ceq 'inside' } | ForEach-Object { $_.Worker })
    if (-not $candidates.Count) {
        $unread = @($limits | Where-Object { $_.Limit.State -ceq 'not-known' })
        if ($unread.Count) { return (& $answer 'not-known' $unread[0].Limit.Reason $unread[0].Worker $entry) }
        return (& $answer 'nothing' $limits[-1].Limit.Reason $limits[-1].Worker $entry)
    }

    # ---- the claims, each for one start record ----
    # A claim is for the newest candidate before it that has its kind, its
    # round, its start commit and this work type. One reader of the claims
    # for the cloud and the PC (Get-SfWorkerClaims).
    $claimsOf = @{}
    $claimComments = Get-SfWorkerClaims -Comments $Comments -Workers $candidates -TrustedSources $TrustedSources -Owners $Owners
    foreach ($w in $candidates) {
        $claimsOf[[long]$w['id']] = [System.Collections.Generic.List[long]]::new()
        foreach ($c in $claimComments[[long]$w['id']]) { $claimsOf[[long]$w['id']].Add([long]$c['id']) }
    }
    if ($ClaimId -le 0) {
        foreach ($w in $candidates) {
            if ($claimsOf[[long]$w['id']].Count) { continue }
            # No new worker while the reads of the job fail (design section
            # 14.1; SF-READ-WAIT-TIME-1).
            $readWait = Get-SfReadWaitStop -Comments $Comments -Sources $CoordinatorSources
            if ($readWait) { return (& $answer 'not-known' $readWait $w $entry) }
            return (& $answer 'claim' $null $w $entry)
        }
        return (& $answer 'nothing' 'Another run claimed this worker.' $candidates[0] $entry)
    }
    $worker = $null
    foreach ($w in $candidates) { if ($claimsOf[[long]$w['id']].Contains($ClaimId)) { $worker = $w } }
    if ($null -eq $worker) { return (& $answer 'not-known' 'Not known: GitHub did not list the claim of this run on the job ticket.' $candidates[0] $entry) }
    $lowest = ($claimsOf[[long]$worker['id']] | Measure-Object -Minimum).Minimum
    if ([long]$lowest -ne $ClaimId) {
        $lost = & $answer 'nothing' 'Another run claimed this worker first.' $worker $entry
        $lost.Lost = $true
        return $lost
    }
    & $answer 'start' $null $worker $entry
}

function Get-SfCloudWorkerReport {
    <#
        The lines that Invoke-SfCloudWorkerStart prints for the session of
        the cloud scheduled task. The first line is "Start: yes" or
        "Start: no". With no start, the second line says why. With a start,
        the lines name what the worker needs: its kind, the job ticket, the
        comment of its start record, its branch, its start commit, the agent
        file of its work type, and the two end record lines.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter()][AllowNull()][string]$Reason,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Worker,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Entry,
        [Parameter()][long]$Job = 0
    )
    if ($Reason) { return [string[]]@('Start: no', "$Reason The run starts no worker.") }
    $commitWord = if ($Worker['startCommit']) { [string]$Worker['startCommit'] } else { 'none' }
    $agent = if ($Entry['agentFile'] -is [System.Collections.IDictionary] -and $Entry['agentFile']['path']) { [string]$Entry['agentFile']['path'] } else { 'none' }
    $end = { param($result) New-SfWorkerEndLine -Kind ([string]$Worker['kind']) -Round ([int]$Worker['round']) -StartCommit ([string]$Worker['startCommit']) -Result $result }
    [string[]]@(
        'Start: yes'
        "Kind: $($Worker['kind'])"
        "Job ticket: issue $Job"
        "Start record: comment $($Worker['id'])"
        "Branch: $(Get-SfJobBranchName -Issue $Job)"
        "Start commit: $commitWord"
        "Agent file: $agent"
        "End record, finished: $(& $end 'finished')"
        "End record, failed: $(& $end 'failed')"
    )
}
