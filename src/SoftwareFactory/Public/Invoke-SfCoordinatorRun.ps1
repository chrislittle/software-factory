function Invoke-SfCoordinatorRun {
    <#
    .SYNOPSIS
        The coordinator's entry point: one run for one event, or the hourly
        run over every job that the step table can move.
    .DESCRIPTION
        Design section 5. The coordinator routine's fixed prompt
        (src/routines/coordinator.prompt.md) runs only this function; the
        routine never decides a step.

        The run reads the target's settings file and work-type registry from
        its default branch. It needs, from the settings file, at least one
        coordinator source (trustedSources, kind coordinator), and with
        -Lock comments the lock issue (coordinator.lockIssue). Without them it
        takes no lock and writes nothing, and its result says Not known with
        the reason.

        -Lock comments (the default, for the routine) takes the comment lock
        of design section 5 for each job. -Lock none takes no lock: the
        GitHub Actions workflow lets one run go at a time (section 14.5).
        Before it writes anything, the run checks that the registry names the
        host of its lock (Get-SfCoordinatorHostProblem); otherwise, and when
        it cannot read the registry, it does nothing.

        -Issue is the number the event names, or none for the hourly run:
        - the control issue: with the pause off, the same as none, so the end
          of the pause wakes the jobs (SF-PAUSE-WAKE-1). With the pause on or
          Not known, nothing to do;
        - the lock issue: nothing to do, also when it is the control issue
          and the run uses the comment lock;
        - a closed job ticket: the run removes its start labels and the label
          ready-to-merge, and changes nothing else (SF-CLOSED-START-LABEL-1).
          The hourly run reads open issues only;
        - any other closed issue: nothing to do;
        - a pull request: the run steps only the job the pull request names,
          by its head branch factory/job-<n> or a "Closes #<n>" line
          (Get-SfPullRequestJobNumber), when it is an open job ticket. A closed
          one gets only the removal above; a pull
          request that names none steps nothing (SF-COORDINATOR-EVENTS-1);
        - an issue with no factory: state label: nothing to do;
        - a job ticket: the run steps that job;
        - none: the run does intake first (Invoke-SfCoordinatorIntake: one
          job ticket for each OPEN item file with none; SF-INTAKE-1), then
          reads the open issues fresh and steps every open job ticket at To
          sort, Ready, Building, Review or CI that does not wait for the
          owner (Select-SfJobsToStep; SF-INTAKE-HOURLY-1), from a start that
          moves with the hour (Get-SfSweepOrder). So a job ticket that intake
          made in this run is stepped at To sort in this run, when GitHub
          lists it.
        -CommentBot is the login of the bot whose comment is the event, or
        empty for every other event. The GitHub Actions workflow gives it
        (design section 14.5, Who can start a run; SF-STRANGER-RUNS-1). When
        no trusted source of the settings file has that login, the run steps
        no job. The workflow itself judges a person.

        With -Lock comments each job runs under its own lock
        (Invoke-SfCoordinatorJob), claimed only when a read of the job before
        the claim gives an action. Jobs left
        when the run reaches its time limit are left for the next run.
        One job that throws does not end the run for the jobs after it
        (SF-RUN-JOB-ISOLATION-1): its line says Not known, with the error.
    .OUTPUTS
        An object with Summary (one plain line for the routine to report) and
        Jobs (one line for each job the run stepped).
    .EXAMPLE
        (Invoke-SfCoordinatorRun -Repository contoso/target -Issue none).Summary
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^(none|[1-9][0-9]{0,9})$')][string]$Issue,
        [Parameter()][ValidateSet('comments', 'none', IgnoreCase = $false)][string]$Lock = 'comments',
        [Parameter()][AllowEmptyString()][string]$CommentBot = ''
    )
    $done = { param([string]$text, [string[]]$jobs = @()) [pscustomobject]@{ Summary = $text; Jobs = @($jobs) } }
    $limits = Get-SfCoordinatorLimits
    $started = Get-SfCoordinatorClock

    # ---- the settings file and the registry, from the default branch ----
    try { $settingsText = Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json' }
    catch { return (& $done 'Not known: the coordinator could not read the settings file (.factory/settings.json). It did nothing.') }
    try { $settings = Read-SfTargetSettings -Json $settingsText }
    catch { return (& $done "Not known: $($_.Exception.Message) The coordinator did nothing.") }
    if ($CommentBot -and @(@($settings.trustedSources) | ForEach-Object { [string]$_['login'] }) -cnotcontains $CommentBot) {
        return (& $done 'The comment is from a bot that is not a trusted source of the settings file. Nothing to do.')
    }
    $coordinatorKey = if ($Lock -ceq 'none') { 'github-actions-coordinator' } else { 'routines-coordinator' }
    $problems = @(Get-SfCoordinatorSettingsProblem -Settings $settings -Coordinator $coordinatorKey)
    if ($problems.Count) { return (& $done ("Not known: $($problems -join ' ') The coordinator did nothing.")) }
    $sources = @(@($settings.trustedSources) | Where-Object { $_['kind'] -ceq 'coordinator' })
    if (-not $sources.Count) {
        return (& $done 'Not known: the settings file names no coordinator source (trustedSources). The coordinator takes no lock and did nothing.')
    }
    $registry = $null
    try {
        $reg = ConvertFrom-SfWorkTypeRegistry -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/work-types.json')
        if ($reg.Result -eq 'ok') { $registry = $reg.Registry }
    }
    catch { $registry = $null }
    # The lock must match the host the registry names (design section 14.5):
    # a run with no lock beside a run with the comment lock could act on one
    # job at once.
    $hostProblem = Get-SfCoordinatorHostProblem -Registry $registry -Lock $Lock
    if ($hostProblem) { return (& $done "$hostProblem The coordinator did nothing.") }

    $lockIssue = $settings.coordinator.lockIssue
    $context = @{
        Repository = $Repository
        Lock       = $Lock
        LockIssue  = $(if ($null -ne $lockIssue) { [long]$lockIssue } else { [long]0 })
        # Neither the lock issue nor the control issue (it holds the owner's
        # switches, design section 4) is ever a job ticket.
        SkipIssues = @(if ($null -ne $lockIssue) { [long]$lockIssue }) + @(if ($null -ne $settings.controlIssue) { [long]$settings.controlIssue })
        Posted     = @{}
        # The jobs this run counted a failed read for (design section 14.1):
        # a run counts a job once. In the process only, never a job's state.
        Counted    = [System.Collections.Generic.HashSet[long]]::new()
        # The pause on the control issue, by the owner-only rule of design
        # section 4 (section 14.2; SF-PAUSE-WORKERS-1).
        ControlIssue = $settings.controlIssue
        Owners     = [string[]]@($settings.owners)
        Sources    = $sources
        # Every trusted source of the settings file: whose verdict records
        # and end records count (design section 5, How the coordinator reads
        # a job; SF-STEP-INPUT-1).
        TrustedSources = @($settings.trustedSources)
        Registry   = $registry
        # The settings as Read-SfTargetSettings gave them: routing reads the
        # risky paths (design section 7; SF-ROUTE-1).
        Settings   = $settings
        MergeCall  = Get-SfCoordinatorMergeCall -MergeCallSetting ([string]$settings.mergeCall) -Lock $Lock -MergesByItself $settings.factoryMergesByItself
        # The GitHub Actions host opens no pull request (SF-ACTIONS-HOST-PR-1).
        OpensPullRequest = Test-SfCoordinatorOpensPullRequest -Lock $Lock
        Limits     = $limits
        Started    = $started
    }

    # ---- which jobs ----
    # An open job ticket, read as GitHub gives it: the one test for the job
    # an issue event names and for each job a pull request names.
    $isOpenJob = { param($doc) $doc -is [System.Collections.IDictionary] -and $doc['state'] -ceq 'open' -and (Test-SfAppJobIssue -Issue $doc) }
    # A closed job ticket with a label to take off (ClosedJob.ps1). It takes
    # the lock and reads again in the same way as an open one.
    $isClosedJob = { param($doc) $doc -is [System.Collections.IDictionary] -and $doc['state'] -ceq 'closed' -and (Test-SfAppJobIssue -Issue $doc) -and @(Get-SfClosedJobLabel -Labels (Get-SfAppLabelName -Issue $doc)).Count }
    $unreadWords = ''
    $intakeWords = ''
    # The end of the pause wakes the jobs (design section 14.2;
    # SF-PAUSE-WAKE-1). The event of the label names the control issue, which
    # is no job: with the pause off, this run steps the open jobs, as a run
    # with no issue does. With the comment lock, an issue that is also the
    # lock issue is left out: each lock comment is an event of it.
    $everyJob = $Issue -ceq 'none'
    if (-not $everyJob -and $null -ne $settings.controlIssue -and [long]$Issue -eq [long]$settings.controlIssue -and ($Lock -ceq 'none' -or [long]$Issue -ne $context.LockIssue)) {
        $pause = Read-SfCoordinatorPause -Context $context
        if ($null -eq $pause.Paused) { return (& $done "Not known: issue $Issue is the control issue, and the coordinator could not tell if the pause is on. It stepped no job.") }
        if ($pause.Paused) { return (& $done "Issue $Issue is the control issue, and the factory is paused. Nothing to do.") }
        $everyJob = $true
    }
    if ($everyJob) {
        # Intake first (design section 4, Intake; SF-INTAKE-1): one job
        # ticket for each OPEN item file with none. Its line ends the summary.
        # The read of the open issues comes after it, so this run steps at To
        # sort a job ticket that intake made, when GitHub lists it: on the
        # GitHub Actions host no event reaches that job ticket
        # (SF-INTAKE-HOURLY-1; design section 5).
        $intakeWords = ' ' + (Invoke-SfCoordinatorIntake -Context $context)
        try { $open = Read-SfCoordinatorOpenIssues -Repository $Repository }
        catch { return (& $done ('Not known: the coordinator could not read the open issues. It stepped no job.' + $intakeWords)) }
        $picked = [long[]]@(Select-SfJobsToStep -Issues $open -SkipIssues $context.SkipIssues)
        if (-not $picked.Count) { return (& $done ('No open job ticket needs a step.' + $intakeWords)) }
        # The start moves with the hour, so every job is reached within a
        # bounded count of hourly runs (design section 5; SF-COORDINATOR-EVENTS-1).
        $hour = [long][Math]::Floor($started.ToUnixTimeSeconds() / 3600)
        $jobs = @(Get-SfSweepOrder -Jobs $picked -Hour $hour -Stride $limits.SweepStride)
    }
    else {
        $number = [long]$Issue
        if ($context.SkipIssues -contains $number) { return (& $done "Issue $number is the lock issue or the control issue. Nothing to do.") }
        try { $one = Read-SfCoordinatorIssue -Repository $Repository -Issue $number }
        catch { return (& $done "Not known: the coordinator could not read issue $number. It did nothing.") }
        if ($one -is [System.Collections.IDictionary] -and $one.Contains('pull_request') -and $null -ne $one['pull_request']) {
            # A pull request event steps only the job of that pull request
            # (design section 5; SF-COORDINATOR-EVENTS-1), never every job.
            try { $pull = Read-SfCoordinatorPullRequest -Repository $Repository -PullRequest $number }
            catch { return (& $done "Not known: the coordinator could not read pull request $number. It did nothing.") }
            # Any account can write the text: the run reads at most
            # MaxPullRequestJobs of the issues it names, and says so.
            try { $names = @(Get-SfPullRequestJobNumber -PullRequest $pull) }
            catch { return (& $done "Not known: the coordinator could not read which job pull request $number names. It did nothing.") }
            $capWords = ''
            if ($names.Count -gt $limits.MaxPullRequestJobs) {
                $capWords = " Pull request $number names $($names.Count) issues. The coordinator read the first $($limits.MaxPullRequestJobs)."
                $names = @($names[0..($limits.MaxPullRequestJobs - 1)])
            }
            $jobs = [System.Collections.Generic.List[long]]::new()
            $unread = [System.Collections.Generic.List[long]]::new()
            foreach ($named in $names) {
                if ($context.SkipIssues -contains $named -or $jobs.Contains($named)) { continue }
                # A named issue that cannot be read is Not known, never "no
                # job": the run says so, and the hourly run reaches it.
                try { $doc = Read-SfCoordinatorIssue -Repository $Repository -Issue $named } catch { $unread.Add($named); continue }
                if ((& $isOpenJob $doc) -or (& $isClosedJob $doc)) { $jobs.Add($named) }
            }
            $unreadWords = $(if ($unread.Count) { " Not known: the coordinator could not read issue $($unread -join ' or ')." } else { '' }) + $capWords
            if (-not $jobs.Count) {
                if ($unread.Count) { return (& $done "Pull request $number names no job ticket that the coordinator could read.$unreadWords It did nothing.") }
                return (& $done "Pull request $number names no job ticket. Nothing to do.$capWords")
            }
        }
        elseif (& $isClosedJob $one) { $jobs = @($number) }
        elseif ($one -isnot [System.Collections.IDictionary] -or $one['state'] -cne 'open') { return (& $done "Issue $number is closed, or its state is not known. Nothing to do.") }
        elseif (-not (& $isOpenJob $one)) { return (& $done "Issue $number is not a job ticket. Nothing to do.") }
        else { $jobs = @($number) }
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($job in $jobs) {
        if (((Get-SfCoordinatorClock) - $started).TotalSeconds -ge $limits.RunBudgetSeconds) {
            $lines.Add("Job ${job}: the run reached its time limit first. The next run steps it.")
            continue
        }
        # A job that throws gives a line too: Invoke-SfCoordinatorJob has the
        # catch for each job (SF-RUN-JOB-ISOLATION-1).
        $lines.Add((Invoke-SfCoordinatorJob -Context $context -Job $job))
    }
    & $done (($lines -join ' ') + $unreadWords + $intakeWords) $lines.ToArray()
}
