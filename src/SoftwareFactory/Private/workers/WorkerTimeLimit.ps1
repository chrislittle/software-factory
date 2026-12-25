# The time limit of one worker run (design section 14.3;
# SF-WORKER-TIME-LIMIT-1). Pure: no external call.
#
# One rule for every part that asks "does this worker still have time": the
# coordinator (ConvertTo-SfCoordinatorJob), the command on the PC
# (Get-SfPcWorkerJobPlan) and the start in Anthropic's cloud or by the
# factory workflow of the Copilot cloud agent
# (Get-SfCloudWorkerStartDecision). Get-SfJobWorkers says what the records on
# the job ticket say; this file says what the clock adds. A record always
# comes first: only a worker with no end record can be past its limit.

function Get-SfWorkerTimeLimitDefault {
    <#
        The time limit, in minutes, where the registry gives none: one day
        (design section 14.3). It is the limit of each work type of a registry
        from before version 5 of the work-types schema, and of a worker whose
        work type is no longer in the registry. The catalogue of the
        bootstrap has the same limit for each work type.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    1440
}

function Get-SfWorkerClockTolerance {
    <#
        How many minutes a start record can be after the clock of a run and
        still be a worker that has time: the clock of that machine can be
        behind GitHub's (design section 14.3).
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    5
}

function Get-SfWorkerTimeLimitState {
    <#
    .SYNOPSIS
        Says whether a worker with no end record is inside its time limit.
    .DESCRIPTION
        -StartedAt: created_at of the start record, GitHub's own time.
        -Entry: the registry entry of its work type, or $null. -Now: the
        clock of this run, read after the comments. -Kind: for the words.

        Returns State, Minutes (the limit, or $null) and Reason:
          inside     at most the limit has gone by, or the start is at most
                     Get-SfWorkerClockTolerance after the clock;
          past       more than the limit has gone by;
          not-known  no clock, no limit, no time that can be read, or a time
                     further after the clock. Reason says which (hard rule 13). It is
                     never inside, or the wait would have no end, and never
                     past, or a worker that has time would be stopped.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$StartedAt,
        [Parameter()][AllowNull()][object]$Entry,
        [Parameter()][AllowNull()][object]$Now,
        [Parameter(Mandatory)][string]$Kind
    )
    $kindWord = Get-SfPcWorkerKindWord -Kind $Kind
    $minutes = if ($Entry -is [System.Collections.IDictionary]) { $Entry['timeLimitMinutes'] } else { $null }
    # A whole number that JSON writes as 90.0 comes as a double, and the
    # schema takes it as an integer.
    if ($minutes -is [double] -and $minutes -eq [Math]::Floor($minutes)) { $minutes = [long]$minutes }
    if (($minutes -isnot [int] -and $minutes -isnot [long]) -or $minutes -lt 1) {
        return [pscustomobject]@{ State = 'not-known'; Minutes = $null; Reason = "Not known: the work-type registry has no time limit for the work type of the $kindWord." }
    }
    $answer = { param($state, $why) [pscustomobject]@{ State = $state; Minutes = [long]$minutes; Reason = $why } }
    if ($Now -isnot [DateTimeOffset]) { return (& $answer 'not-known' "Not known: this run has no time to compare with the start record of the $kindWord.") }
    $began = ConvertTo-SfLockTime -Value $StartedAt
    if ($null -eq $began) { return (& $answer 'not-known' "Not known: the start record of the $kindWord has no time that the factory can read.") }
    $ahead = Get-SfWorkerClockTolerance
    if (($began - $Now).TotalMinutes -gt $ahead) { return (& $answer 'not-known' "Not known: the start record of the $kindWord has a time more than $ahead minutes after the time of this run.") }
    if (($Now - $began).TotalMinutes -gt $minutes) { return (& $answer 'past' "The $kindWord wrote no end record in its time limit of $minutes minutes.") }
    & $answer 'inside' $null
}

function Add-SfWorkerTimeLimit {
    <#
        The workers of Get-SfJobWorkers with the time limit applied, for the
        step table. Only a worker with the state running changes:
          past       state failed, pastLimit $true and limitMinutes: the step
                     table reads it as a failed worker, and it can still run;
          not-known  state not-known and why: the job waits for the owner.
        A worker with its end record, or a reviewer with its verdict, keeps
        its state whatever its time: the records come first.
        -Registry: from its reader; $null makes the limit Not known. A
        worker whose work type is not in the registry, or no longer has its
        role there, has the default limit: the owner can take a work type
        out, and its jobs finish (design section 7; SF-REGISTRY-REMOVE-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Workers,
        [Parameter()][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][object]$Now
    )
    $known = $null -ne $Registry -and (Test-SfWorkTypeRegistryMark -Registry $Registry)
    $entries = @(if ($known) { $Registry['workTypes'] })
    foreach ($w in @($Workers | Where-Object { $null -ne $_ })) {
        if ($w['state'] -ceq 'running') {
            $mine = @($entries | Where-Object { $_['key'] -ceq [string]$w['workType'] -and @($_['roles']) -ccontains [string]$w['kind'] })
            $entry = if ($mine.Count) { $mine[0] } elseif ($known) { @{ timeLimitMinutes = Get-SfWorkerTimeLimitDefault } } else { $null }
            $limit = Get-SfWorkerTimeLimitState -StartedAt $w['startedAt'] -Entry $entry -Now $Now -Kind ([string]$w['kind'])
            if ($limit.State -ceq 'past') {
                $w['state'] = 'failed'
                $w['pastLimit'] = $true
                $w['limitMinutes'] = $limit.Minutes
            }
            elseif ($limit.State -cne 'inside') {
                $w['state'] = 'not-known'
                $w['why'] = $limit.Reason
            }
        }
        $w
    }
}
