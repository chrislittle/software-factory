# The bootstrap plan (design rule 10, section 3a, section 13; SF-BOOTSTRAP-1).
#
# From what the target holds (read by the boundary) and the tools that were
# found, the plan says:
# - the factory labels to make: only the missing ones, never a delete or a
#   rename (step 4);
# - the files of ONE pull request: the settings file, the work-type registry,
#   the backlog README when the target has no backlog folder, the agent
#   definitions of the work types that are on, and the CI result job (step 5);
# - the entries of an existing backlog to import, which the owner approves;
# - the owner's steps in Your actions (step 6).
#
# It stops, and names why, when gh is missing, when the target has no commit
# (a pull request needs one), when a factory file of the target cannot be
# read, or when a role has no choice that is on (Test-SfRegistryRoles). A
# stopped plan makes nothing.
#
# A file the target already has is never planned again: a second run against
# a target that has everything plans nothing. Pure: no external call.

function Get-SfBootstrapTemplateText {
    <# One file of Templates/bootstrap, read from the same clone as the module. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Name)
    $file = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'Templates' 'bootstrap' $Name))
    [System.IO.File]::ReadAllText($file)
}

function Get-SfFactoryLabel {
    <#
        The labels of design section 4 and 4b that do not depend on a job:
        the states, the sizes and the priorities, and worker:<key> for each
        builder key given. risk:<path> and round:<n> are made by the step
        that first needs one.
    #>
    [CmdletBinding()]
    param([string[]]$WorkerKeys = @())
    $states = [ordered]@{
        'factory:to-sort'     = 'The decider has not sorted this job yet.'
        'factory:ready'       = 'The job waits for a builder.'
        'factory:building'    = 'A builder works on this job.'
        'factory:review'      = 'A reviewer reads this job.'
        'factory:ci'          = 'CI runs on this job.'
        'factory:needs-owner' = 'This job waits for the owner.'
        'factory:merged'      = 'The factory merged this job.'
        'factory:stopped'     = 'The factory stopped this job.'
    }
    foreach ($k in $states.Keys) { @{ name = $k; color = '1d76db'; description = $states[$k] } }
    # The owner's switches on the control issue (design section 4,
    # SF-MERGE-PROOF-2). They count only when an owner sets them.
    @{ name = 'factory:paused'; color = 'b60205'; description = 'The owner paused the factory. It counts only on the control issue.' }
    @{ name = 'factory:release-stop'; color = 'b60205'; description = 'Merging stopped for a release. It counts only on the control issue.' }
    foreach ($s in 'S', 'M', 'L') { @{ name = "size:$s"; color = 'c5def5'; description = "The job is size $s." } }
    $priorities = [ordered]@{ top = 'b60205'; high = 'd93f0b'; normal = 'fbca04'; low = 'c2e0c6' }
    foreach ($k in $priorities.Keys) { @{ name = "priority:$k"; color = $priorities[$k]; description = "The owner set the priority $k." } }
    foreach ($k in $WorkerKeys) { @{ name = "worker:$k"; color = '5319e7'; description = "The work type $k builds this job." } }
}

function Get-SfBootstrapToolNeed {
    <#
        What the owner must have for one work type of the catalogue to be on:
        claude (Claude Code), copilot-cli (GitHub Copilot CLI),
        copilot-coding-agent (GitHub says the target has it), copilot-plan
        (Copilot CLI or the Copilot coding agent was found), or none. A key it
        does not know throws: a new catalogue entry needs a line here.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Key)
    switch -CaseSensitive ($Key) {
        { $_ -in 'claude-code-pc-builder', 'claude-cloud-builder', 'claude-reviewer', 'claude-security-reviewer',
            'routines-coordinator', 'routine-decider', 'claude-api-decider', 'claude-security-layer-2-scan', 'claude-security-release-scan' } { return 'claude' }
        { $_ -in 'copilot-cli-pc-builder', 'copilot-cli-reviewer', 'copilot-cli-security-reviewer', 'copilot-cli-decider' } { return 'copilot-cli' }
        'copilot-coding-agent' { return 'copilot-coding-agent' }
        'copilot-code-review' { return 'copilot-plan' }
        # The Azure Functions app needs no Claude and no Copilot; the target's
        # own code scanning is GitHub's. Both are off in the catalogue until
        # the owner sets them on. The GitHub Actions coordinator needs only
        # GitHub (design section 14.5; SF-ACTIONS-HOST-1).
        { $_ -in 'azure-functions-coordinator', 'github-actions-coordinator', 'code-scanning-release-scan' } { return 'none' }
    }
    throw "The bootstrap does not know what the work type '$Key' needs."
}

function Test-SfBootstrapToolPresent {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Need, [Parameter(Mandatory)][System.Collections.IDictionary]$Tools)
    switch ($Need) {
        'claude' { return ($Tools['claudeCode'] -eq $true) }
        'copilot-cli' { return ($Tools['copilotCli'] -eq $true) }
        'copilot-coding-agent' { return ($Tools['copilotCodingAgent'] -eq 'found') }
        'copilot-plan' { return ($Tools['copilotCli'] -eq $true -or $Tools['copilotCodingAgent'] -eq 'found') }
        'none' { return $true }
    }
    throw "The bootstrap does not know the need '$Need'."
}

function New-SfBootstrapRegistryText {
    <#
        The registry from the catalogue (Templates/bootstrap/work-types.catalog.json):
        a work type whose product is missing is off. A to-prove work type the
        owner accepts (-Accept) is set on, with ownerAcceptsUnproven, when its
        product is there; the catalogue never accepts one for the owner.
        Builders use the target's CI runners. Returns Text and Notes.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Tools,
        [string[]]$Accept = @(),
        [Parameter(Mandatory)][string[]]$CiRunners
    )
    $doc = (Get-SfBootstrapTemplateText -Name 'work-types.catalog.json') | ConvertFrom-Json -AsHashtable
    $notes = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $doc['workTypes']) {
        $present = Test-SfBootstrapToolPresent -Need (Get-SfBootstrapToolNeed -Key $entry['key']) -Tools $Tools
        $accepted = $Accept -ccontains $entry['key']
        if ($accepted -and -not $present) {
            $notes.Add("You accepted the $($entry['name']), but its product is missing. The bootstrap set it off.")
        }
        if ($accepted -and $present) {
            $entry['on'] = $true
            if ($entry['proof'] -eq 'to-prove') { $entry['ownerAcceptsUnproven'] = $true }
        }
        if (-not $present) { $entry['on'] = $false }
        if (@($entry['roles']) -contains 'builder') { $entry['ciRunners'] = @($CiRunners) }
    }
    [pscustomobject]@{ Text = (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"; Notes = $notes.ToArray() }
}

function New-SfBootstrapSettingsText {
    <#
        The settings file of a target that has none (design section 9). The
        defaults are the safe ones: no spend (0 allows none), the owner
        presses merge, no trusted source, the factory files and the CI as
        risky paths. Your actions lists each one for the owner to check.
        The owner is the account gh runs as (-Owner). No control issue and
        no version in work are named: null, never left out (SF-MERGE-PROOF-2).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string[]]$CiRunners,
        [Parameter(Mandatory)][string]$ReleaseWorkflow,
        [Parameter(Mandatory)][string]$Owner
    )
    $doc = [ordered]@{
        schemaVersion         = 2
        risk                  = [ordered]@{ securityPassPaths = @('.github/**', '.factory/**'); layer2ScanPaths = @() }
        paidTests             = @()
        ciRunners             = @($CiRunners)
        release               = [ordered]@{ workflow = $ReleaseWorkflow }
        factoryMergesByItself = $false
        spendLimits           = [ordered]@{ azureUsdPerMonth = 0; claudeApiUsdPerMonth = 0; paidReviewsPerMonth = 0; routineRunsPerHour = 0; paidTestUsdPerMonth = 0 }
        trustedSources        = @()
        owners                = @($Owner)
        controlIssue          = $null
        versionInWork         = $null
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function Test-SfItemFileFormat {
    <# True when a text is a backlog item in the factory's format: an ID line and a state. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $lines = @($Text -split "`r?`n")
    $first = @($lines | Where-Object { $_.Trim() } | Select-Object -First 1)
    if (-not $first.Count -or $first[0] -cnotmatch '^# [A-Z][A-Z0-9-]*-[0-9]+: \S') { return $false }
    [bool]@($lines | Where-Object { $_ -cmatch '^\*\*(OPEN|PARKED|DECIDED|DONE [^*]+)\.\*\*' }).Count
}

function Get-SfBacklogImport {
    <#
        The entries of an existing backlog in another format: each file in
        docs/backlog that is not a factory item, and each open issue that is
        not a job ticket. An entry an item file already names in its
        "> **Imported from** | <source> |" line is not listed again.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Target)
    $paths = @($Target['paths'] | Where-Object { $_ -match '^docs/backlog/[^/]+\.md$' -and $_ -ine 'docs/backlog/README.md' } | Sort-Object)
    $imported = @{}
    $others = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $paths) {
        $text = [string]$Target['files'][$path]
        if (Test-SfItemFileFormat -Text $text) {
            foreach ($m in [regex]::Matches($text, '(?m)^> \*\*Imported from\*\* \| (?<s>[^|]+?) \|')) { $imported[$m.Groups['s'].Value] = $true }
        }
        else { $others.Add($path) }
    }
    foreach ($path in $others) {
        if ($imported.ContainsKey($path)) { continue }
        $firstLine = @(([string]$Target['files'][$path]) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
        $title = if ($firstLine.Count) { ConvertTo-SfPlainTitle ($firstLine[0] -replace '^#+\s*', '') } else { $path }
        [pscustomobject]@{ kind = 'file'; source = $path; title = $title }
    }
    foreach ($issue in @($Target['issues'])) {
        if (-not $issue) { continue }
        if (@($issue['labels'] | Where-Object { $_ -like 'factory:*' }).Count) { continue }
        $source = "#$($issue['number'])"
        if ($imported.ContainsKey($source)) { continue }
        [pscustomobject]@{ kind = 'issue'; source = $source; title = (ConvertTo-SfPlainTitle ([string]$issue['title'])) }
    }
}

function Get-SfAgentFilePlan {
    <#
        The agent definitions of the work types that are on: Claude Code
        reads .claude/agents/, GitHub Copilot CLI reads .github/agents/ (to
        prove, SF-BOOTSTRAP-AGENTS-1). One file for each role, whichever
        entries need it.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object[]]$Entries)
    $map = @{
        'claude-code-pc-builder'        = @('.claude/agents/factory-builder.md', 'builder')
        'claude-cloud-builder'          = @('.claude/agents/factory-builder.md', 'builder')
        'claude-reviewer'               = @('.claude/agents/factory-reviewer.md', 'reviewer')
        'claude-security-reviewer'      = @('.claude/agents/factory-security-reviewer.md', 'security-reviewer')
        'copilot-cli-pc-builder'        = @('.github/agents/factory-builder.agent.md', 'builder')
        'copilot-cli-reviewer'          = @('.github/agents/factory-reviewer.agent.md', 'reviewer')
        'copilot-cli-security-reviewer' = @('.github/agents/factory-security-reviewer.agent.md', 'security-reviewer')
    }
    $descriptions = @{
        'builder'           = 'Builds one backlog item of the Software Factory to a pushed branch, tests first.'
        'reviewer'          = 'Reviews one finished branch for the Software Factory. Read-only. First line: Verdict: SHIP or Verdict: FIX FIRST.'
        'security-reviewer' = 'Security pass over one branch that changes a risky path. Read-only. First line: Verdict: SHIP or Verdict: FIX FIRST.'
    }
    $seen = @{}
    foreach ($entry in $Entries) {
        if ($entry['on'] -ne $true -or -not $map.ContainsKey($entry['key'])) { continue }
        $path, $role = $map[$entry['key']]
        if ($seen.ContainsKey($path)) { continue }
        $seen[$path] = $true
        $text = "---`nname: factory-$role`ndescription: $($descriptions[$role])`n---`n`n" + (Get-SfBootstrapTemplateText -Name "agents/$role.md")
        [pscustomobject]@{ path = $path; text = $text }
    }
}

function Get-SfCiPlan {
    <#
        What the bootstrap does to the target's CI. State is one of:
        present-complete, present-incomplete (a CI result job is there; it
        is read, never changed), add (one workflow runs on pull requests and
        gets the job), new-workflow (none does), several-workflows (more than
        one does; the bootstrap changes none), not-known (a workflow it
        cannot read) and stop (an added job would fail on every pull request
        or not run on some, or no free name for a new workflow: the plan
        stops). Also the CI runners its jobs use.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Target)
    $workflowPaths = @($Target['paths'] | Where-Object { $_ -match '^\.github/workflows/[^/]+\.ya?ml$' } | Sort-Object)
    $reads = @(foreach ($path in $workflowPaths) { [pscustomobject]@{ Path = $path; Read = (Read-SfWorkflowJobs -Text ([string]$Target['files'][$path])) } })

    $runners = @($reads | Where-Object { $_.Read.Readable } | ForEach-Object { $_.Read.Jobs } | ForEach-Object RunsOn |
            Where-Object { $_ -and -not $_.StartsWith('${{') -and -not $_.StartsWith('[') } | Sort-Object -Unique)
    if (-not $runners.Count) { $runners = @('ubuntu-latest') }
    $result = { param($state, $wf, $sentence, $file) [pscustomobject]@{ State = $state; Workflow = $wf; Sentence = $sentence; File = $file; Runners = $runners } }

    foreach ($r in $reads) {
        if (-not $r.Read.Readable) { continue }
        $job = @($r.Read.Jobs | Where-Object { $_.Name -ceq 'CI result' } | Select-Object -First 1)
        if ($job.Count) {
            $state = Get-SfCiResultJobState -Path $r.Path -Read $r.Read -Job $job[0]
            return (& $result $(if ($state.Complete) { 'present-complete' } else { 'present-incomplete' }) $r.Path $state.Sentence $null)
        }
    }
    $unreadable = @($reads | Where-Object { -not $_.Read.Readable })
    if ($unreadable.Count) {
        $u = $unreadable[0]
        return (& $result 'not-known' $u.Path "CI: Not known. The bootstrap cannot read $($u.Path): $($u.Read.Reason). It changed no workflow." $null)
    }
    # A trigger this reader cannot read may run on pull requests, with
    # filters: the plan stops as not known (review round 2).
    $notRead = @($reads | Where-Object { $_.Read.TriggerNotRead })
    if ($notRead.Count) {
        $nr = $notRead[0]
        return (& $result 'stop' $nr.Path "CI: Not known. $($nr.Path): $($nr.Read.TriggerNotRead), and the bootstrap does not read that form. It cannot tell which pull requests start a run. Write the trigger as a block, or add the CI result job by hand." $null)
    }
    $onPr = @($reads | Where-Object { $_.Read.OnPullRequest })
    if ($onPr.Count -gt 1) {
        $names = ($onPr | ForEach-Object Path) -join ', '
        return (& $result 'several-workflows' $null "These workflows run on pull requests: $names. The bootstrap adds the CI result job to one workflow only, so it changed none." $null)
    }
    if ($onPr.Count -eq 1) {
        # Shapes where an added CI result job fails on every pull request, or
        # does not run on some (SF-BOOTSTRAP-1 review). The plan stops; the
        # owner adds the job by hand or changes the workflow.
        $wf = $onPr[0]
        $why = [System.Collections.Generic.List[string]]::new()
        foreach ($j in @($wf.Read.Jobs | Where-Object { $_.If -and $_.If -notmatch '^\s*(\$\{\{\s*)?always\(\)(\s*\}\})?\s*$' })) {
            $why.Add("CI: Not known. The job $($j.Id) in $($wf.Path) has its own if: condition. On a pull request where it does not run, CI result fails. Add the CI result job by hand, or remove the condition.")
        }
        foreach ($filter in @($wf.Read.PullRequestFilters)) {
            $why.Add("CI: Not known. The pull_request trigger in $($wf.Path) has the filter $filter. A pull request outside the filter gets no CI result. Remove the filter, or add the CI result job by hand.")
        }
        if ($wf.Read.DefaultsWorkingDirectory) {
            $why.Add("CI: Not known. $($wf.Path) sets a working directory for every run step in its defaults. The CI result job has no checkout, so its step cannot start there. Add the CI result job by hand, or remove that working directory.")
        }
        if ($why.Count) { return (& $result 'stop' $wf.Path ($why -join ' ') $null) }
        $text = Add-SfCiResultJob -Read $onPr[0].Read
        return (& $result 'add' $onPr[0].Path "The bootstrap adds the job CI result to $($onPr[0].Path). It needs every other job." ([pscustomobject]@{ path = $onPr[0].Path; text = $text; change = 'change' }))
    }
    $free = @('.github/workflows/ci.yml', '.github/workflows/factory-ci.yml' | Where-Object { @($Target['paths']) -notcontains $_ })
    if (-not $free.Count) {
        return (& $result 'stop' $null 'CI: Not known. No workflow runs on pull requests, and the names ci.yml and factory-ci.yml are both taken in .github/workflows. Add the CI result job by hand, or free one of the names.' $null)
    }
    $newPath = $free[0]
    $text = New-SfCiWorkflowText -DefaultBranch $Target['defaultBranch']
    & $result 'new-workflow' $newPath "No workflow runs on pull requests. The bootstrap adds $newPath with the job CI result." ([pscustomobject]@{ path = $newPath; text = $text; change = 'add' })
}

function New-SfBootstrapPlan {
    <#
    .SYNOPSIS
        Plans the bootstrap of one target.
    .DESCRIPTION
        -Target: what the boundary read (repository, defaultBranch,
        hasCommits, paths, files: path -> text, labels, issues,
        openBootstrapPullRequest, bootstrapBranchExists). -Tools: gh, claudeCode, copilotCli
        (true/false) and copilotCodingAgent (found, not-found, not-known).
        -Owner: acceptUnproven, the to-prove work types the owner sets on
        knowingly.

        Returns Stop, StopReasons, Labels, Files (path, text, change: add or
        change), CiResult, Import, PullRequest (branch, base, title, body, or
        null), YourActions, Notes and RoleCheck.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Tools,
        [System.Collections.IDictionary]$Owner = @{}
    )
    $repo = [string]$Target['repository']
    $accept = @($Owner['acceptUnproven'] | Where-Object { $_ })
    $paths = @($Target['paths'])
    $stopReasons = [System.Collections.Generic.List[string]]::new()
    $actions = [System.Collections.Generic.List[string]]::new()
    $notes = [System.Collections.Generic.List[string]]::new()
    $stopped = {
        param($roleCheck)
        [pscustomobject]@{
            Repository = $repo; Stop = $true; StopReasons = $stopReasons.ToArray(); Labels = @(); Files = @(); CiResult = $null
            Import = @(); PullRequest = $null; YourActions = $actions.ToArray(); Notes = $notes.ToArray(); RoleCheck = $roleCheck
        }
    }

    if ($Tools['gh'] -ne $true) {
        $stopReasons.Add('gh is not on PATH. The bootstrap reads and writes GitHub through gh.')
        return (& $stopped $null)
    }
    if ($Target['hasCommits'] -ne $true) {
        $stopReasons.Add("$repo has no commit. The bootstrap opens a pull request, and a pull request needs a commit on the default branch.")
        $actions.Add("Make a first commit on the default branch of $repo, for example a README. Then run the bootstrap again.")
        return (& $stopped $null)
    }
    $catalogKeys = @(((Get-SfBootstrapTemplateText -Name 'work-types.catalog.json') | ConvertFrom-Json -AsHashtable)['workTypes'] | ForEach-Object { $_['key'] })
    foreach ($k in $accept) {
        if ($catalogKeys -cnotcontains $k) { $stopReasons.Add("The bootstrap does not know the work type '$k'. The work types it knows: $($catalogKeys -join ', ').") }
    }
    if ($stopReasons.Count) { return (& $stopped $null) }

    $ci = Get-SfCiPlan -Target $Target
    if ($ci.State -eq 'stop') {
        $stopReasons.Add($ci.Sentence)
        return (& $stopped $null)
    }
    $files = [System.Collections.Generic.List[object]]::new()

    # The registry: the target's own when it has one, else a new one.
    $registryPath = '.factory/work-types.json'
    if ($paths -contains $registryPath) {
        $read = ConvertFrom-SfWorkTypeRegistry -Json ([string]$Target['files'][$registryPath])
        if ($read.Result -ne 'ok') {
            $stopReasons.Add("The registry $registryPath of $repo cannot be read. $($read.Reason)")
            return (& $stopped $null)
        }
        $registry = $read.Registry
    }
    else {
        $made = New-SfBootstrapRegistryText -Tools $Tools -Accept $accept -CiRunners $ci.Runners
        foreach ($n in $made.Notes) { $notes.Add($n) }
        $read = ConvertFrom-SfWorkTypeRegistry -Json $made.Text
        if ($read.Result -ne 'ok') { throw "The bootstrap made a registry its reader refuses: $($read.Reason)" }
        $registry = $read.Registry
        $files.Add([pscustomobject]@{ path = $registryPath; text = $made.Text; change = 'add' })
    }

    $roleCheck = Test-SfRegistryRoles -Registry $registry
    if (-not $roleCheck.Complete) {
        foreach ($r in $roleCheck.Reasons) { if ($r -notmatch 'waits for the owner|not proven') { $stopReasons.Add($r) } }
        return (& $stopped $roleCheck)
    }
    foreach ($r in $roleCheck.Reasons) { $notes.Add($r) }

    # The settings file: the target's own when it has one, else a new one.
    $settingsPath = '.factory/settings.json'
    $newSettings = $paths -notcontains $settingsPath
    if ($newSettings) {
        $release = @($paths | Where-Object { $_ -match '^\.github/workflows/release[^/]*\.ya?ml$' } | Sort-Object | Select-Object -First 1)
        $releaseWorkflow = if ($release.Count) { $release[0] -replace '^.*/', '' } else { 'release.yml' }
        # The owner of a new settings file is the account gh runs as. With no
        # account, the file would name nobody, so the bootstrap stops.
        $ownerLogin = [string]$Target['ghLogin']
        if (-not $ownerLogin) {
            $stopReasons.Add("The bootstrap could not read the account gh runs as. It names that account as the owner in $settingsPath, so it makes no settings file. Run the bootstrap again.")
            return (& $stopped $roleCheck)
        }
        $settingsText = New-SfBootstrapSettingsText -CiRunners $ci.Runners -ReleaseWorkflow $releaseWorkflow -Owner $ownerLogin
        $files.Add([pscustomobject]@{ path = $settingsPath; text = $settingsText; change = 'add' })
    }
    else { $settingsText = [string]$Target['files'][$settingsPath] }
    try { $settings = Read-SfTargetSettings -Json $settingsText }
    catch {
        if ($newSettings) { throw "The bootstrap made a settings file its reader refuses: $($_.Exception.Message)" }
        $stopReasons.Add("The settings file $settingsPath of $repo cannot be read. $($_.Exception.Message)")
        return (& $stopped $roleCheck)
    }

    $entries = @($registry['workTypes'])
    $usable = @($entries | Where-Object { Test-SfWorkTypeUsable -Entry $_ })

    # The backlog README, when the target has no backlog folder.
    if (-not @($paths | Where-Object { $_ -like 'docs/backlog/*' }).Count) {
        $files.Add([pscustomobject]@{ path = 'docs/backlog/README.md'; text = (Get-SfBootstrapTemplateText -Name 'backlog-README.md'); change = 'add' })
    }
    foreach ($a in @(Get-SfAgentFilePlan -Entries $entries)) {
        if ($paths -notcontains $a.path) { $files.Add([pscustomobject]@{ path = $a.path; text = $a.text; change = 'add' }) }
    }
    if ($ci.File) { $files.Add($ci.File) }

    $import = @(Get-SfBacklogImport -Target $Target)
    $workerKeys = @($entries | Where-Object { $_['on'] -eq $true -and @($_['roles']) -contains 'builder' } | ForEach-Object { $_['key'] })
    # -notcontains ignores case: a label the target wrote as Factory:Ready is
    # the same label to the owner, so the bootstrap makes no second one.
    $have = @($Target['labels'] | ForEach-Object { [string]$_ })
    $labels = @(Get-SfFactoryLabel -WorkerKeys $workerKeys | Where-Object { $have -notcontains $_.name })

    # One pull request, never a second one while the first is open.
    $open = $Target['openBootstrapPullRequest']
    $pullRequest = $null
    $branchInTheWay = (-not $open) -and ($Target['bootstrapBranchExists'] -eq $true)
    if ($open) {
        # The bootstrap vouches only for a pull request it made, unchanged:
        # anyone with write access can open one from factory/bootstrap whose
        # settings name them as a trusted source (security pass).
        $own = Test-SfBootstrapPullRequestOwn -Open $open -Login ([string]$Target['ghLogin']) -Files $files.ToArray()
        if (-not $own.Own) {
            $stopReasons.Add("A pull request from factory/bootstrap is open in ${repo}: #$($open['number']). The bootstrap did not make it, or it changed after the bootstrap made it.")
            foreach ($r in $own.Reasons) { $stopReasons.Add($r) }
            $stopReasons.Add('Check that pull request before any merge. The bootstrap makes nothing while it is open.')
            return (& $stopped $roleCheck)
        }
    }
    if ($open -or $branchInTheWay) {
        $files.Clear()
    }

    # Your actions (design section 13, step 6).
    $actions.Add(@(
            "Make the factory's GitHub App, or use the one you have, and install it on $repo only."
            'To make it: select your profile picture, then Settings, Developer settings, GitHub Apps, New GitHub App.'
            'Give it a name and a homepage URL. Clear Active under Webhook.'
            'Repository permissions: Contents: Read and write. Pull requests: Read and write. Metadata: Read-only.'
            'Issues: Read and write is to prove. The App probe measures whether labels need it.'
            "To install it: open the App, select Install App, then Only select repositories, then $repo."
            'The bootstrap cannot read whether the App is installed. The factory does not merge until it is.'
        ) -join "`n")
    if (@($entries | Where-Object { $_['on'] -eq $true -and (Get-SfBootstrapToolNeed -Key $_['key']) -eq 'claude' }).Count) {
        $actions.Add("Install the Claude GitHub App on ${repo}: run /install-github-app in Claude Code, or open https://github.com/apps/claude. Approve the connection of the factory's routines to GitHub. These steps are to prove.")
    }
    $pcTypes = @($entries | Where-Object { $_['on'] -eq $true -and $_['runsOn'] -eq 'pc' })
    if ($pcTypes.Count) {
        $actions.Add("Confirm the PC work types: $(Join-SfWorkTypeName -Entries $pcTypes -Word 'and'). The PC that ran the bootstrap is not always the builder PC. If it is not, set them off in $registryPath.")
    }
    switch ($Tools['copilotCodingAgent']) {
        'found' { $notes.Add("The bootstrap found the Copilot coding agent in the assignees of $repo. This way to read it is to prove.") }
        'not-known' { $actions.Add("Copilot coding agent: Not known. GitHub did not answer. The bootstrap set it off. If $repo has it, set it on in $registryPath.") }
        default {
            if ($Tools['copilotCli'] -eq $true) { $actions.Add("The bootstrap did not find the Copilot coding agent in the assignees of $repo. This way to read it is to prove. If $repo has it, set it on in $registryPath.") }
        }
    }
    if ($import.Count) {
        $issueNote = if (@($import | Where-Object kind -eq 'issue').Count) { ' Each issue stays the job ticket. The factory makes no second issue.' } else { '' }
        $entryWord = if ($import.Count -eq 1) { 'entry' } else { 'entries' }
        $actions.Add("Approve the import of $($import.Count) backlog $entryWord. One import pull request then writes one item file for each entry, with a link to its source.$issueNote")
    }
    switch ($ci.State) {
        'present-incomplete' { $actions.Add("$($ci.Sentence) Change the job by hand. The bootstrap does not change it.") }
        'several-workflows' { $actions.Add("$($ci.Sentence) Add a job named CI result that needs every other job, in one workflow.") }
        'not-known' { $actions.Add("$($ci.Sentence) Add a job named CI result that needs every other job.") }
        'new-workflow' { $actions.Add("The new workflow $($ci.Workflow) checks only the factory files. Add the tests of $repo as jobs in it. CI result must need each one.") }
    }
    if ($newSettings) {
        if ($releaseWorkflow -eq 'release.yml' -and -not $release.Count) { $actions.Add("$repo has no release workflow. Write its name in $settingsPath before the first release.") }
        $actions.Add("Check the settings in ${settingsPath}: every spend limit is 0, the routine runs an hour too. So nothing that costs money or a limited allowance runs. The owner presses merge. The risky paths are .github and .factory.")
        $actions.Add("Add the trusted sources to $settingsPath after the GitHub App is installed. Until then, no comment counts as the coordinator's or a reviewer's.")
        $actions.Add("Write the version the factory works on as versionInWork in $settingsPath, such as 1.2.0. While it is null, only items with no version merge.")
    }
    if ($null -eq $settings.controlIssue) {
        $actions.Add("Make one issue for the labels factory:paused and factory:release-stop, and write its number as controlIssue in $settingsPath. It can be the lock issue. Until then, the guard refuses every merge.")
    }
    foreach ($c in @($usable | Where-Object { @($_['roles']) -contains 'coordinator' })) {
        if ($c['key'] -cin 'routines-coordinator', 'azure-functions-coordinator') {
            foreach ($problem in @(Get-SfCoordinatorSettingsProblem -Settings $settings -Coordinator $c['key'])) { $actions.Add("$problem Add it to $settingsPath.") }
        }
    }
    if ($open) {
        $actions.Add("Merge the bootstrap pull request #$($open['number']). Nothing starts until it is merged. The bootstrap opens no second pull request.")
    }
    elseif ($branchInTheWay) {
        $actions.Add("The branch factory/bootstrap is in $repo, with no open pull request. Delete the branch, then run the bootstrap again. The bootstrap does not write over it.")
    }
    elseif ($files.Count) {
        $actions.Add('Merge the bootstrap pull request. Nothing starts until it is merged.')
        $body = @(
            'The Software Factory bootstrap made this pull request. It adds only factory files and the CI result job. It changes no other file.'
            ''
            '## Files'
            ($files | ForEach-Object { "- $($_.path) ($(if ($_.change -eq 'add') { 'new' } else { 'changed' }))" })
            ''
            '## Your actions'
            ($actions | ForEach-Object { '- ' + ($_ -replace "`n", ' ') })
        ) -join "`n"
        $pullRequest = [pscustomobject]@{ branch = 'factory/bootstrap'; base = [string]$Target['defaultBranch']; title = 'Put the Software Factory into this repository'; body = $body }
    }

    [pscustomobject]@{
        Repository  = $repo
        Stop        = $false
        StopReasons = @()
        Labels      = $labels
        Files       = $files.ToArray()
        CiResult    = $ci
        Import      = $import
        PullRequest = $pullRequest
        YourActions = $actions.ToArray()
        Notes       = $notes.ToArray()
        RoleCheck   = $roleCheck
    }
}

function New-SfBootstrapStop {
    <# A plan that stops before anything was read, with one reason: it makes nothing. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Reason)
    [pscustomobject]@{
        Repository = $Repository; Stop = $true; StopReasons = @($Reason); Labels = @(); Files = @(); CiResult = $null
        Import = @(); PullRequest = $null; YourActions = @(); Notes = @(); RoleCheck = $null
    }
}
function ConvertTo-SfPlainTitle {
    <#
        A title from an issue or a backlog file, with every control and
        format character taken out, so text anybody can write cannot change
        the terminal or the report (security pass).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    ($Text -replace '[\p{Cc}\p{Cf}]', '').Trim()
}

function Test-SfBootstrapPullRequestOwn {
    <#
    .SYNOPSIS
        Says whether an open pull request from factory/bootstrap is the one
        the bootstrap made, unchanged.
    .DESCRIPTION
        Own only when all hold: its author is the account gh runs as
        (-Login); it has exactly one commit, whose one parent is in the
        default branch's history; and its files are exactly the planned
        paths, each added or modified, with exactly the planned text. A fact
        that could not be read is not a match. Returns Own and Reasons (one
        plain sentence for each failed check).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Open,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Login,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Files
    )
    $reasons = [System.Collections.Generic.List[string]]::new()
    $author = [string]$Open['author']
    if (-not $Login -or -not $author -or $author -ne $Login) {
        $reasons.Add("Its author is $(if ($author) { $author } else { 'not known' }), not the account gh runs as ($(if ($Login) { $Login } else { 'not known' })).")
    }
    if ($Open['commitCount'] -ne 1) { $reasons.Add("It has $(if ($null -ne $Open['commitCount']) { $Open['commitCount'] } else { 'a count that is not known of' }) commits, not one.") }
    elseif ($Open['parentInDefault'] -ne $true) { $reasons.Add('Its commit does not start from a commit of the default branch.') }

    $prFiles = $Open['files']
    if ($null -eq $prFiles) { $reasons.Add('Its files could not be read.') }
    else {
        $byPath = @{}
        foreach ($pf in @($prFiles)) { $byPath[[string]$pf['path']] = $pf }
        $planned = @{}
        foreach ($f in $Files) { $planned[[string]$f.path] = [string]$f.text }
        $extra = @($byPath.Keys | Where-Object { -not $planned.ContainsKey($_) } | Sort-Object)
        $missing = @($planned.Keys | Where-Object { -not $byPath.ContainsKey($_) } | Sort-Object)
        if ($extra.Count) { $reasons.Add("It changes files the bootstrap did not plan: $($extra -join ', ').") }
        if ($missing.Count) { $reasons.Add("It lacks files the bootstrap plans: $($missing -join ', ').") }
        foreach ($path in @($planned.Keys | Where-Object { $byPath.ContainsKey($_) } | Sort-Object)) {
            $pf = $byPath[$path]
            if ($pf['status'] -notin 'added', 'modified' -or $null -eq $pf['text'] -or [string]$pf['text'] -cne $planned[$path]) {
                $reasons.Add("The text of $path in it is not the text the bootstrap plans.")
            }
        }
    }
    [pscustomobject]@{ Own = ($reasons.Count -eq 0); Reasons = $reasons.ToArray() }
}