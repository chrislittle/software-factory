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
        - the lock issue or the control issue: nothing to do;
        - a closed issue: nothing to do (the hourly run reads open issues
          only, and so does an event);
        - a pull request: the event names the pull request, not the job, so
          the run steps every open job ticket;
        - an issue with no factory: state label: nothing to do;
        - a job ticket: the run steps that job;
        - none: the run steps every open job ticket at Ready, Building,
          Review or CI (Select-SfJobsToStep).
        With -Lock comments each job runs under its own lock
        (Invoke-SfCoordinatorJob). Jobs left
        when the run reaches its time limit are left for the next run.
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
        [Parameter()][ValidateSet('comments', 'none', IgnoreCase = $false)][string]$Lock = 'comments'
    )
    $done = { param([string]$text, [string[]]$jobs = @()) [pscustomobject]@{ Summary = $text; Jobs = @($jobs) } }
    $limits = Get-SfCoordinatorLimits
    $started = Get-SfCoordinatorClock

    # ---- the settings file and the registry, from the default branch ----
    try { $settingsText = Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json' }
    catch { return (& $done 'Not known: the coordinator could not read the settings file (.factory/settings.json). It did nothing.') }
    try { $settings = Read-SfTargetSettings -Json $settingsText }
    catch { return (& $done "Not known: $($_.Exception.Message) The coordinator did nothing.") }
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
        Registry   = $registry
        MergeCall  = Get-SfCoordinatorMergeCall -MergeCallSetting ([string]$settings.mergeCall)
        Limits     = $limits
        Started    = $started
    }

    # ---- which jobs ----
    $every = ($Issue -ceq 'none')
    if (-not $every) {
        $number = [long]$Issue
        if ($context.SkipIssues -contains $number) { return (& $done "Issue $number is the lock issue or the control issue. Nothing to do.") }
        try { $one = Read-SfCoordinatorIssue -Repository $Repository -Issue $number }
        catch { return (& $done "Not known: the coordinator could not read issue $number. It did nothing.") }
        if ($one -is [System.Collections.IDictionary] -and $one.Contains('pull_request') -and $null -ne $one['pull_request']) { $every = $true }
        elseif ($one -isnot [System.Collections.IDictionary] -or $one['state'] -cne 'open') { return (& $done "Issue $number is closed, or its state is not known. Nothing to do.") }
        elseif (-not (Test-SfAppJobIssue -Issue $one)) { return (& $done "Issue $number is not a job ticket. Nothing to do.") }
        else { $jobs = @($number) }
    }
    if ($every) {
        try { $open = Read-SfCoordinatorOpenIssues -Repository $Repository }
        catch { return (& $done 'Not known: the coordinator could not read the open issues. It did nothing.') }
        $jobs = @(Select-SfJobsToStep -Issues $open -SkipIssues $context.SkipIssues)
        if (-not $jobs.Count) { return (& $done 'No open job ticket needs a step.') }
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($job in $jobs) {
        if (((Get-SfCoordinatorClock) - $started).TotalSeconds -ge $limits.RunBudgetSeconds) {
            $lines.Add("Job ${job}: the run reached its time limit first. The next run steps it.")
            continue
        }
        $lines.Add((Invoke-SfCoordinatorJob -Context $context -Job $job))
    }
    & $done ($lines -join ' ') $lines.ToArray()
}
