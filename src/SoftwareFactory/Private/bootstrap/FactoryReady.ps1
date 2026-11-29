# What the factory needs in one target, checked from what the boundary read
# (SF-INSTALL-NOVICE-1, design section 13). Pure: Test-SfFactoryReady does
# the reads; this file says, for each thing, Passed, Missing or Not known.
# A read that failed is Not known, never Missing and never Passed (CLAUDE.md
# hard rule 13).

function New-SfReadyLine {
    <# One line of the check: the thing, its result and one plain sentence. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Check, [Parameter(Mandatory)][ValidateSet('Passed', 'Missing', 'Not known')][string]$Result, [string]$Detail = '')
    [pscustomobject]@{ PSTypeName = 'SoftwareFactory.ReadyLine'; Check = $Check; Result = $Result; Detail = $Detail }
}

function Get-SfFactoryReadiness {
    <#
    .SYNOPSIS
        Says, for each thing the factory needs in a target, Passed, Missing
        or Not known.
    .DESCRIPTION
        -Target: what Read-SfBootstrapTarget read, or $null when that read
        failed (-ReadError says why). -Protection: State and Reason of the
        default branch's branch protection. -ControlIssueState: found,
        missing or not-known for the control issue the settings name, or
        $null when the settings name none or were not read.

        The things, in order: labels, the settings file, the work-type
        registry, the control issue, the CI result job, branch protection,
        and the coordinator (chosen, built, and its settings).
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][System.Collections.IDictionary]$Target,
        [string]$ReadError = '',
        [System.Collections.IDictionary]$Protection,
        [AllowNull()][string]$ControlIssueState
    )
    $names = 'Labels', 'Settings file', 'Work-type registry', 'Control issue', 'CI result job', 'Branch protection', 'Coordinator'
    if (-not $Target) {
        $why = if ($ReadError) { "GitHub did not answer. $ReadError" } else { 'GitHub did not answer.' }
        foreach ($n in $names) { New-SfReadyLine -Check $n -Result 'Not known' -Detail $why }
        return
    }
    $paths = @($Target['paths'])
    $settingsPath = '.factory/settings.json'
    $registryPath = '.factory/work-types.json'

    # The settings file and the registry first: the other checks read them.
    $settings = $null
    $settingsLine = if ($paths -notcontains $settingsPath) { New-SfReadyLine -Check 'Settings file' -Result 'Missing' -Detail "The target has no $settingsPath." }
    else {
        try {
            $settings = Read-SfTargetSettings -Json ([string]$Target['files'][$settingsPath])
            New-SfReadyLine -Check 'Settings file' -Result 'Passed' -Detail "$settingsPath has schema version 2, and the reader accepts it."
        }
        catch { New-SfReadyLine -Check 'Settings file' -Result 'Missing' -Detail $_.Exception.Message }
    }
    $registry = $null
    $registryLine = if ($paths -notcontains $registryPath) { New-SfReadyLine -Check 'Work-type registry' -Result 'Missing' -Detail "The target has no $registryPath." }
    else {
        $read = ConvertFrom-SfWorkTypeRegistry -Json ([string]$Target['files'][$registryPath])
        if ($read.Result -eq 'ok') {
            $registry = $read.Registry
            New-SfReadyLine -Check 'Work-type registry' -Result 'Passed' -Detail "The reader accepts $registryPath."
        }
        else { New-SfReadyLine -Check 'Work-type registry' -Result 'Missing' -Detail "The reader refuses $registryPath. $($read.Reason)" }
    }

    # Labels: every factory label, and worker:<key> for each builder that is on.
    if ($registry) {
        $workerKeys = @($registry['workTypes'] | Where-Object { $_['on'] -eq $true -and @($_['roles']) -contains 'builder' } | ForEach-Object { $_['key'] })
        $have = @($Target['labels'] | ForEach-Object { [string]$_ })
        $missing = @(Get-SfFactoryLabel -WorkerKeys $workerKeys | Where-Object { $have -notcontains $_.name } | ForEach-Object { $_.name })
        if ($missing.Count) { New-SfReadyLine -Check 'Labels' -Result 'Missing' -Detail "These labels are missing: $($missing -join ', ')." }
        else { New-SfReadyLine -Check 'Labels' -Result 'Passed' -Detail 'Every factory label is there.' }
    }
    else { New-SfReadyLine -Check 'Labels' -Result 'Not known' -Detail 'The worker labels come from the registry, and the registry was not read.' }
    $settingsLine
    $registryLine

    # The control issue.
    if (-not $settings) { New-SfReadyLine -Check 'Control issue' -Result 'Not known' -Detail 'The settings file was not read.' }
    elseif ($null -eq $settings.controlIssue) { New-SfReadyLine -Check 'Control issue' -Result 'Missing' -Detail 'The settings file names no control issue. The guard refuses every merge.' }
    else {
        switch ($ControlIssueState) {
            'found' { New-SfReadyLine -Check 'Control issue' -Result 'Passed' -Detail "Issue #$($settings.controlIssue) is there." }
            'missing' { New-SfReadyLine -Check 'Control issue' -Result 'Missing' -Detail "The settings file names issue #$($settings.controlIssue), and GitHub has no such issue." }
            default { New-SfReadyLine -Check 'Control issue' -Result 'Not known' -Detail "GitHub did not answer for issue #$($settings.controlIssue)." }
        }
    }

    # The CI result job, read as the bootstrap reads it.
    $ci = Get-SfCiPlan -Target $Target
    switch ($ci.State) {
        'present-complete' { New-SfReadyLine -Check 'CI result job' -Result 'Passed' -Detail $ci.Sentence }
        'present-incomplete' { New-SfReadyLine -Check 'CI result job' -Result 'Missing' -Detail $ci.Sentence }
        'not-known' { New-SfReadyLine -Check 'CI result job' -Result 'Not known' -Detail $ci.Sentence }
        'stop' { New-SfReadyLine -Check 'CI result job' -Result 'Not known' -Detail $ci.Sentence }
        default { New-SfReadyLine -Check 'CI result job' -Result 'Missing' -Detail 'No workflow has a job named CI result.' }
    }

    # Branch protection of the default branch.
    $branch = [string]$Target['defaultBranch']
    $state = if ($Protection) { [string]$Protection['State'] } else { '' }
    switch ($state) {
        'protected' { New-SfReadyLine -Check 'Branch protection' -Result 'Passed' -Detail "$branch is protected." }
        'not-protected' { New-SfReadyLine -Check 'Branch protection' -Result 'Missing' -Detail (Get-SfBranchProtectionAction -Branch $branch -Protection $Protection) }
        default {
            $why = if ($Protection -and $Protection['Reason']) { [string]$Protection['Reason'] } else { 'It was not read.' }
            New-SfReadyLine -Check 'Branch protection' -Result 'Not known' -Detail $why
        }
    }

    # The coordinator: a usable choice (a not-built one never is), and the
    # settings that choice needs.
    if (-not $registry) { New-SfReadyLine -Check 'Coordinator' -Result 'Not known' -Detail 'The registry was not read.' }
    else {
        $choices = @($registry['workTypes'] | Where-Object { @($_['roles']) -contains 'coordinator' })
        $usable = @($choices | Where-Object { Test-SfWorkTypeUsable -Entry $_ })
        if (-not $usable.Count) {
            $notBuilt = @($choices | Where-Object { $_['proof'] -eq 'not-built' })
            $tail = if ($notBuilt.Count) { ' Not built: ' + (Join-SfWorkTypeName -Entries $notBuilt -Word 'and') + '.' } else { '' }
            New-SfReadyLine -Check 'Coordinator' -Result 'Missing' -Detail ("No coordinator is on and proven or accepted." + $tail)
        }
        elseif (-not $settings) { New-SfReadyLine -Check 'Coordinator' -Result 'Not known' -Detail 'The settings file was not read, so its coordinator settings were not checked.' }
        else {
            $problems = @(foreach ($c in $usable) {
                    if ($c['key'] -cin 'routines-coordinator', 'azure-functions-coordinator') { Get-SfCoordinatorSettingsProblem -Settings $settings -Coordinator $c['key'] }
                    # SF-ACTIONS-BOOTSTRAP-1: the GitHub Actions coordinator
                    # runs from its workflow and the module copy.
                    if ($c['key'] -ceq 'github-actions-coordinator') {
                        foreach ($need in @((Get-SfCoordinatorWorkflowPath), ((Get-SfModuleCopyRoot) + 'factory-commit.txt'))) {
                            if ($paths -cnotcontains $need) { "The target has no $need. The GitHub Actions coordinator needs it." }
                        }
                    }
                })
            # Two coordinators on: a run of either host does nothing
            # (Get-SfCoordinatorHostProblem, design section 14.5).
            if ($usable.Count -gt 1) { $problems = @("More than one coordinator is on: $(Join-SfWorkTypeName -Entries $usable -Word 'and'). A coordinator run does nothing while two are on.") + $problems }
            $name = Join-SfWorkTypeName -Entries $usable -Word 'and'
            if ($problems.Count) { New-SfReadyLine -Check 'Coordinator' -Result 'Missing' -Detail ($problems -join ' ') }
            elseif (@($usable | Where-Object { $_['proof'] -eq 'proven' }).Count) { New-SfReadyLine -Check 'Coordinator' -Result 'Passed' -Detail "The coordinator is the $name." }
            else { New-SfReadyLine -Check 'Coordinator' -Result 'Passed' -Detail "The coordinator is the $name. It is not proven. The owner accepted it." }
        }
    }
}
