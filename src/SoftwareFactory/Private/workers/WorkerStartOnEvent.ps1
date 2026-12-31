# The one run of a worker start on an issue event, for the two places where a
# GitHub event starts the run (design section 7, How a worker starts):
#   anthropic-cloud    the cloud scheduled task of a Claude cloud work type
#                      (Invoke-SfCloudWorkerStart; SF-WORKER-START-CLOUD-1);
#   copilot-workflow   the factory workflow that starts the Copilot cloud
#                      agent (Invoke-SfCopilotAgentStart;
#                      SF-COPILOT-AGENT-START-NO-PC-1).
# Both places use the same rules, so the rules live here once. Each public
# command prints its own report from the answer.

function Invoke-SfWorkerStartOnEvent {
    <#
    .SYNOPSIS
        One run of a worker start on an issue event: it decides, claims and
        runs the start script of one work type for one job ticket.
    .DESCRIPTION
        The order, each part safe to run again (CLAUDE.md hard rule 3):
          1. read the settings file and the work-type registry from the
             target's default branch;
          2. read the job ticket and its comments fresh, and decide
             (Get-SfCloudWorkerStartDecision, with -Place): the start record
             counts only from a coordinator source, and it starts nothing
             with its end record, for another work type, or with a claim of
             another run. It takes the oldest start record that is free.
             While the factory is paused, or the pause is Not known, it
             starts nothing (design section 14.2);
          3. build the script input and read the start script from the
             default branch. A run that cannot do both posts nothing;
          4. post one claim on the job ticket, wait, read the job ticket
             again, and decide again: only the lowest claim starts. A run
             whose claim lost looks for another start record, at most 3
             claims in one run;
          5. run the start script (Invoke-SfWorkerScript, with
             -ScriptEnvironment) and read its answer
             (ConvertFrom-SfWorkerScriptResult):
             started          the worker started;
             refused, failed  the run writes the end record with failed;
             already-running  nothing more;
             Not known        the run writes nothing: the time limit of the
                              work type ends the wait (design section 14.3).
        The run writes at most four comments: 3 claims, and the end record
        with failed. It writes no label, and it never moves a job.
    .OUTPUTS
        Started ($true only when the start script answered started), Outcome
        (started; nothing: there was nothing to start; failed: a start
        script answered refused or failed, or the work type cannot start;
        not-known: a read, a write or the start script gave no answer),
        Http401 ($true when GitHub answered a call of the run with HTTP 401),
        Reason (one plain sentence when nothing started), Worker (the start
        record), Entry (the registry entry) and Job.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^(none|[1-9][0-9]{0,9})$')][string]$Issue,
        [Parameter(Mandatory)][ValidatePattern('^[a-z0-9]+(-[a-z0-9]+)*$')][string]$WorkType,
        [Parameter(Mandatory)][ValidateSet('anthropic-cloud', 'copilot-workflow', IgnoreCase = $false)][string]$Place,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$ScriptEnvironment
    )
    # Outcome: nothing (nothing to start, a green run), failed or not-known
    # (a red run of the factory workflow; SF-COPILOT-AGENT-START-NO-PC-1,
    # review round 1). A reason that starts with "Not known" is not-known.
    # Http401: a call that GitHub answered with HTTP 401 (an expired or a
    # missing token; Invoke-SfGitHubRest names the status in its error).
    $seen = @{ Http401 = $false }
    $note = { param($err) if ([string]$err.Exception.Message -cmatch '\bHTTP 401\b') { $seen.Http401 = $true } }
    $no = {
        param([string]$why, [string]$outcome)
        if (-not $outcome) { $outcome = if ($why -clike 'Not known*') { 'not-known' } else { 'nothing' } }
        [pscustomobject]@{ Started = $false; Outcome = $outcome; Http401 = $seen.Http401; Reason = $why; Worker = $null; Entry = $null; Job = [long]0 }
    }
    if ($Issue -ceq 'none') { return (& $no 'No issue started this run.') }
    $job = [long]$Issue

    # ---- 1. the settings file and the registry, from the default branch ----
    try { $settingsText = Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json' }
    catch { & $note $_; return (& $no 'Not known: the run could not read the settings file (.factory/settings.json).') }
    try { $settings = Read-SfTargetSettings -Json $settingsText }
    catch { return (& $no "Not known: $($_.Exception.Message)") }
    $sources = @(@($settings.trustedSources) | Where-Object { $_['kind'] -ceq 'coordinator' })
    if (-not $sources.Count) { return (& $no 'Not known: the settings file names no coordinator source (trustedSources).') }
    $registry = $null
    try {
        $reg = ConvertFrom-SfWorkTypeRegistry -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/work-types.json')
        if ($reg.Result -eq 'ok') { $registry = $reg.Registry }
    }
    catch { & $note $_; $registry = $null }
    if ($null -eq $registry) { return (& $no 'Not known: the run could not read the work-type registry (.factory/work-types.json).') }

    # Neither the lock issue nor the control issue is ever a job ticket.
    $lockIssue = $settings.coordinator.lockIssue
    $skip = @(if ($null -ne $lockIssue) { [long]$lockIssue }) + @(if ($null -ne $settings.controlIssue) { [long]$settings.controlIssue })
    if ($skip -contains $job) { return (& $no "Issue $job is the lock issue or the control issue.") }

    # ---- 2. the job ticket, read fresh ----
    $decide = {
        param([long]$claimId)
        $issueDoc = $null
        $comments = $null
        try { $issueDoc = Read-SfCoordinatorIssue -Repository $Repository -Issue $job } catch { & $note $_; $issueDoc = $null }
        try { $comments = Read-SfCoordinatorComments -Repository $Repository -Issue $job } catch { & $note $_; $comments = $null }
        Get-SfCloudWorkerStartDecision -Issue $issueDoc -Comments $comments -WorkType $WorkType -Registry $registry -ClaimId $claimId -Now (Get-SfCoordinatorClock) -Place $Place `
            -CoordinatorSources $sources -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners))
    }
    # One try for each kind of worker: a run whose claim lost looks for
    # another start record (one work type can fill two roles).
    $worker = $null
    $entry = $null
    $pauseRead = $false
    $won = $false
    $lostWords = $null
    for ($try = 1; $try -le 3; $try++) {
        $first = & $decide 0
        if ($first.Result -cne 'claim') { return (& $no $first.Reason) }
        $worker = $first.Worker
        $entry = $first.Entry

        # The pause stops new workers (design section 14.2), read as the
        # coordinator reads it. Only a pause that reads as off lets a start
        # go on: Not known starts nothing.
        if (-not $pauseRead) {
            $pause = Read-SfCoordinatorPause -Context @{ Repository = $Repository; ControlIssue = $settings.controlIssue; Owners = [string[]]@($settings.owners) }
            if ($pause.Paused -is [bool] -and $pause.Paused) { return (& $no 'The factory is paused.') }
            if (-not ($pause.Paused -is [bool])) { return (& $no 'Not known: the run could not read the pause on the control issue.') }
            $pauseRead = $true
        }

        # ---- 3. everything the start needs, before any write ----
        try { $inputJson = New-SfWorkerScriptInput -ScriptName start -Repository $Repository -Job $job -StartRecord $worker }
        catch { return (& $no $_.Exception.Message 'failed') }
        $scriptPath = [string]$entry['scripts']['start']
        if (-not (Test-SfWorkerScriptPath -Path $scriptPath)) {
            return (& $no "The start script of the work type $($entry['name']) ($scriptPath) is not a .ps1 file under .factory/." 'failed')
        }
        try { $scriptText = Read-SfCoordinatorTargetFile -Repository $Repository -Path $scriptPath }
        catch { & $note $_; return (& $no "Not known: the run could not read the start script ($scriptPath) from the default branch.") }

        # ---- 4. the claim: two events at once start one worker ----
        try {
            # The session's own id, only in Anthropic's cloud: the factory
            # workflow of the Copilot cloud agent is no Claude session.
            $sessionId = if ($Place -ceq 'anthropic-cloud') { [Environment]::GetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID') } else { $null }
            # The model that the session uses, from its own log. It decides
            # nothing: with no answer, the claim says Not known.
            $model = $null
            if ($Place -ceq 'anthropic-cloud') { $model = Read-SfSessionModel; if (-not $model) { $model = 'Not known' } }
            $posted = Add-SfCoordinatorComment -Repository $Repository -Issue $job -Body (New-SfWorkerClaimText -Worker $worker -Token (New-SfLockToken) -SessionId $sessionId -Model $model)
            $claimId = [long]$posted['id']
        }
        catch { & $note $_; return (& $no 'Not known: the run could not post its claim on the job ticket.') }
        Wait-SfCoordinatorSeconds -Seconds (Get-SfCoordinatorLimits).ClaimWaitSeconds
        $second = & $decide $claimId
        if ($second.Result -ceq 'start') {
            # The claim was for the start record of the first read. Another
            # start record is another worker: this run has no claim for it.
            if ([long]$second.Worker['id'] -ne [long]$worker['id']) { return (& $no 'Not known: the start record changed while the run waited.') }
            $won = $true
            break
        }
        if (-not $second.Lost) { return (& $no $second.Reason) }
        $lostWords = $second.Reason
    }
    if (-not $won) { return (& $no $lostWords) }

    # ---- 5. the start script ----
    $kindWord = @{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[[string]$worker['kind']]
    try { $ran = Invoke-SfWorkerScript -ScriptText $scriptText -InputJson $inputJson -Environment $ScriptEnvironment }
    catch { return (& $no 'Not known: the run could not run the start script. It wrote no end record.') }
    $read = ConvertFrom-SfWorkerScriptResult -Json $ran.Json -ExitCode $ran.ExitCode -InputJson $inputJson
    if ($read.Result -cne 'ok') { return (& $no "$($read.Reason) The run wrote no end record." 'not-known') }
    switch -CaseSensitive ([string]$read.Document['result']) {
        'started' {
            return [pscustomobject]@{ Started = $true; Outcome = 'started'; Http401 = $false; Reason = $null; Worker = $worker; Entry = $entry; Job = $job }
        }
        'already-running' { return (& $no 'A worker of this kind, round and start commit runs already.') }
        { $_ -cin 'refused', 'failed' } {
            # The part that ran the start script writes the end record with
            # failed (design section 7). The reason is text from a script: it
            # is shown, never obeyed.
            $answerWord = [string]$read.Document['result']
            # The start script of the Copilot cloud agent names HTTP 401 in
            # its reason (Get-SfCopilotAgentAssignResult). The reason only
            # sets the hint in the log; it never moves the job.
            if ([string]$read.Document['reason'] -cmatch '\bHTTP 401\b') { $seen.Http401 = $true }
            $endBody = (New-SfWorkerEndLine -Kind ([string]$worker['kind']) -Round ([int]$worker['round']) -StartCommit ([string]$worker['startCommit']) -Result failed) +
                "`n`nThe start script of the $kindWord answered $answerWord. Its reason: $([string]$read.Document['reason'])`n"
            try { $null = Add-SfCoordinatorComment -Repository $Repository -Issue $job -Body $endBody }
            catch { & $note $_; return (& $no "The start script answered $answerWord. Not known: the run could not write the end record." 'not-known') }
            return (& $no "The start script answered $answerWord. The run wrote the end record with failed." 'failed')
        }
    }
    & $no 'Not known: the start script could not tell if the worker started. The run wrote no end record.'
}
