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
        failed (-ReadError says why). -Protection: State, Reason and Missing
        of the default branch's branch protection
        (Get-SfBranchProtectionState). -ControlIssueState: found, missing or
        not-known for the control issue the settings name, or $null when the
        settings name none or were not read.

        The things, in order: labels, the settings file, the work-type
        registry, the control issue, the CI result job, branch protection,
        the coordinator (chosen, built, and its settings), the scripts of the
        work types that are on (SF-WORKTYPE-SCRIPTS-1), the reviewer
        identity (SF-READY-PROOF-1), the reviewer source
        (SF-REVIEWER-SOURCE-MATCH-1), the decider identity
        (SF-DECIDER-SOURCE-1), the merge identity
        (SF-MERGE-IDENTITY-BYPASS-1), the Copilot start (the environment of its
        token; SF-COPILOT-AGENT-START-NO-PC-1) and the worker admin rights
        (SF-WORKER-ADMIN-TOKEN-1). -CopilotStart: the answers of
        Get-SfCopilotStartEnvironmentState, or $null (Not known when the
        Copilot cloud agent is on). -MergeEnvironment: the answers of
        Get-SfMergeEnvironmentState, or $null (Not known when the target has
        the merge workflow; the security pass of SF-MERGE-WORKFLOW-1). The
        line Merge environment comes after Copilot start. -CommentLimit: the
        answer of Get-SfCommentLimitState for a public target, or $null (Not
        known there), and -Now, the time its end is compared with
        (SF-STRANGER-RUNS-1). The line Comment limit comes after Merge
        environment. -WorkerAdmin: the answer of
        Get-SfWorkerAdminState, or $null when it was not read (Not known).
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][System.Collections.IDictionary]$Target,
        [string]$ReadError = '',
        [System.Collections.IDictionary]$Protection,
        [AllowNull()][string]$ControlIssueState,
        [AllowNull()][System.Collections.IDictionary]$WorkerAdmin,
        [AllowNull()][System.Collections.IDictionary]$CopilotStart,
        [AllowNull()][System.Collections.IDictionary]$MergeEnvironment,
        [AllowNull()][System.Collections.IDictionary]$CommentLimit,
        [DateTimeOffset]$Now = [DateTimeOffset]::UtcNow
    )
    $names = 'Labels', 'Settings file', 'Work-type registry', 'Control issue', 'CI result job', 'Branch protection', 'Coordinator', 'Work-type scripts', 'Reviewer identity', 'Reviewer source', 'Decider identity', 'Merge identity', 'Copilot start', 'Merge environment', 'Comment limit', 'Worker admin rights'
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
    $settingsLine = if (-not ($settingsFile = Find-SfTargetPath -Paths $paths -Path $settingsPath).Found) { New-SfReadyLine -Check 'Settings file' -Result 'Missing' -Detail ($settingsFile.OtherCase ?? "The target has no $settingsPath.") }
    else {
        try {
            $settings = Read-SfTargetSettings -Json ([string]$Target['files'][$settingsPath])
            # The reader reads versions 2 to 10 (SF-FAIL-BEFORE-PASS-AFTER-1,
            # SF-GAMING-REVIEW-1, SF-JOB-FACTS-1, SF-TEST-RECORD-WRITER-1,
            # SF-DECIDER-1, SF-ROUTE-BUILDER-HOST-1, SF-MERGE-WORKFLOW-1,
            # SF-RISKY-GLOB-1), and its result always says 10. The line
            # names the version of the file, which the reader accepted.
            $fileVersion = (ConvertFrom-Json -InputObject ([string]$Target['files'][$settingsPath]) -AsHashtable)['schemaVersion']
            # The same line says if the test record check is on (design
            # section 5, The test record, The switch): a check that is off
            # is said, never quiet.
            $testRecordWords = if (Test-SfTestRecordOn -Settings $settings) { 'The test record check is on: the guard refuses a merge whose new tests are not proven.' }
            else { 'The test record check is off: the file has no testRecord section. The guard does not check that a new test fails on the merge base.' }
            # The gaming check too (design section 5, The gaming answer, The
            # switch; SF-GAMING-REVIEW-1): off is said, never quiet.
            $gamingWords = if (Test-SfGamingCheckOn -Settings $settings) { 'The gaming check is on: the guard refuses a merge whose review does not say "solves the problem" for the head commit.' }
            else { 'The gaming check is off: the file does not set gamingCheck to true. The guard does not ask for the gaming answer of the review.' }
            New-SfReadyLine -Check 'Settings file' -Result 'Passed' -Detail "$settingsPath has schema version $fileVersion, and the reader accepts it. $testRecordWords $gamingWords"
        }
        catch { New-SfReadyLine -Check 'Settings file' -Result 'Missing' -Detail $_.Exception.Message }
    }
    $registry = $null
    $registryLine = if (-not ($registryFile = Find-SfTargetPath -Paths $paths -Path $registryPath).Found) { New-SfReadyLine -Check 'Work-type registry' -Result 'Missing' -Detail ($registryFile.OtherCase ?? "The target has no $registryPath.") }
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
        'present-not-known' { New-SfReadyLine -Check 'CI result job' -Result 'Not known' -Detail $ci.Sentence }
        'not-known' { New-SfReadyLine -Check 'CI result job' -Result 'Not known' -Detail $ci.Sentence }
        'stop' { New-SfReadyLine -Check 'CI result job' -Result 'Not known' -Detail $ci.Sentence }
        default {
            # A file that the factory cannot read could hold the job.
            if ($ci.Unclear) { New-SfReadyLine -Check 'CI result job' -Result 'Not known' -Detail $ci.Unclear }
            else { New-SfReadyLine -Check 'CI result job' -Result 'Missing' -Detail 'No workflow has a job named CI result.' }
        }
    }

    # Branch protection of the default branch.
    $branch = [string]$Target['defaultBranch']
    $state = if ($Protection) { [string]$Protection['State'] } else { '' }
    switch ($state) {
        # SF-READY-PROOF-1 (review finding SR-02): Passed only when the rules
        # require a pull request and CI result and block force pushes; a rule
        # without one of them is Missing, and the line names each one.
        # SF-READY-BYPASS-1: a need that an account can bypass is Missing too
        # (the boundary gives incomplete), and the line names the bypass.
        'protected' { New-SfReadyLine -Check 'Branch protection' -Result 'Passed' -Detail (Get-SfBranchProtectionAction -Branch $branch -Protection $Protection) }
        'not-protected' { New-SfReadyLine -Check 'Branch protection' -Result 'Missing' -Detail (Get-SfBranchProtectionAction -Branch $branch -Protection $Protection) }
        'incomplete' { New-SfReadyLine -Check 'Branch protection' -Result 'Missing' -Detail (Get-SfBranchProtectionAction -Branch $branch -Protection $Protection) }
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
                            $there = Find-SfTargetPath -Paths $paths -Path $need
                            if (-not $there.Found) { "$($there.OtherCase ?? "The target has no $need.") The GitHub Actions coordinator needs it." }
                        }
                        # SF-STRANGER-RUNS-1: who can start a run. The list
                        # in the workflow is a copy of the settings file.
                        if ((Find-SfTargetPath -Paths $paths -Path (Get-SfCoordinatorWorkflowPath)).Found) {
                            Get-SfCoordinatorCommentProblem -Text ([string]$Target['files'][(Get-SfCoordinatorWorkflowPath)]) -Settings $settings -Private $Target['private']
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

    # The start, status and stop script of each work type that is on
    # (SF-WORKTYPE-SCRIPTS-1; design section 7, How a worker starts). The
    # file list is the boundary's: every file of the default branch, or the
    # read threw. With no list, the registry was not read either, and the
    # line says Not known, never "no script".
    Get-SfWorkTypeScriptLine -Registry $registry -Paths $Target['paths']

    Get-SfReviewerIdentityLine -Settings $settings

    # SF-REVIEWER-SOURCE-MATCH-1: the place where each reviewer runs and its
    # trusted source. The identity line above asks who else can post as the
    # source; this one asks if the reviewer itself does.
    Get-SfReviewerSourceLine -Match (Get-SfReviewerSourceMatch -Registry $registry -Settings $settings)

    Get-SfDeciderIdentityLine -Settings $settings

    Get-SfMergeIdentityLine -Branch $branch -Protection $Protection -WorkerAdmin $WorkerAdmin

    # SF-COPILOT-AGENT-START-NO-PC-1 (security pass): the token of the
    # Copilot start lives only in an environment that allows only the default
    # branch. -CopilotStart: the answers of Get-SfCopilotStartEnvironmentState.
    Get-SfCopilotStartLine -Registry $registry -State $CopilotStart -DefaultBranch $branch -Private $Target['private']

    # The security pass of SF-MERGE-WORKFLOW-1: the key of the merge GitHub
    # App lives only in the environment factory-merge, which allows only the
    # default branch.
    # A merge workflow with other capital letters in its name is not that
    # workflow, and the line is never Passed for it.
    $mergeWorkflow = Find-SfTargetPath -Paths $paths -Path (Get-SfMergeWorkflowPath)
    if ($mergeWorkflow.OtherCase) { New-SfReadyLine -Check 'Merge environment' -Result 'Missing' -Detail $mergeWorkflow.OtherCase }
    else { Get-SfMergeEnvironmentLine -HasWorkflow $mergeWorkflow.Found -State $MergeEnvironment -DefaultBranch $branch -Private $Target['private'] }

    # SF-STRANGER-RUNS-1 (design section 13, The comment limit).
    Get-SfCommentLimitLine -Repository ([string]$Target['repository']) -Private $Target['private'] -Answer $CommentLimit -Now $Now

    Get-SfWorkerAdminLine -Repository ([string]$Target['repository']) -State $WorkerAdmin
}

function Get-SfDeciderIdentityLine {
    <#
        The readiness line about the decider's identity (SF-DECIDER-SOURCE-1;
        design section 5, The decider's identity; section 6, How the
        coordinator reads the decider's answer). -Settings: what
        Read-SfTargetSettings read, or $null when it was not read (Not
        known).

        Missing when the settings file has no decider source: no comment
        counts as an answer of the decider, and each new job waits for the
        owner, also with all its job facts on labels. Missing when a decider source uses a
        login that another role can post as: the reader's own list
        (Get-SfDeciderRefusedLogin), compared without case as the reader
        does. The coordinator counts no answer from such a source. Passed
        otherwise. This line refuses nothing.
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$Settings)
    $check = 'Decider identity'
    if ($null -eq $Settings) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail 'The settings file was not read.') }
    $go = "Make a decider GitHub App of its own. The factory's docs/owner-actions.md, action 16, gives the steps."
    $logins = @(@($Settings.trustedSources) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'decider' } | ForEach-Object { [string]$_['login'] } | Select-Object -Unique)
    if (-not $logins.Count) {
        return (New-SfReadyLine -Check $check -Result 'Missing' -Detail ('The settings file has no trusted source for the decider. No comment counts as an answer of the decider. Each new job waits for the owner, also when all its job facts are on labels. ' + $go))
    }
    $refused = @(Get-SfDeciderRefusedLogin -TrustedSources @($Settings.trustedSources) -Owners @($Settings.owners))
    $shared = @($logins | Where-Object { $refused -contains $_ })
    if ($shared.Count) {
        $that = if ($shared.Count -gt 1) { 'those accounts' } else { 'that account' }
        $them = if ($shared.Count -gt 1) { 'them' } else { 'it' }
        return (New-SfReadyLine -Check $check -Result 'Missing' -Detail "The decider source posts as $($shared -join ' and '). Another role of the factory can also post as $that. The coordinator counts no answer from $them. $go")
    }
    $that = if ($logins.Count -gt 1) { 'those accounts' } else { 'that account' }
    New-SfReadyLine -Check $check -Result 'Passed' -Detail "The decider posts as $($logins -join ' and '). The settings file gives $that to no other role."
}

function Get-SfMergeIdentityLine {
    <#
        The readiness line about the merge identity (SF-MERGE-IDENTITY-BYPASS-1;
        design section 5, The merge identity). -Protection: the answer of
        Get-SfBranchProtectionState, whose MergeIdentity
        (ConvertTo-SfMergeIdentityState) says who can change -Branch past
        its ruleset rules.

        Passed only for merge-app with a GitHub App id: the line names the
        id, because the settings file does not name the merge identity yet
        (SF-READY-MERGE-BYPASS-1). Missing for no-rule, nobody and others.
        Not known for not-known, for a state it does not know, and when the
        read gave no MergeIdentity: never Passed (CLAUDE.md hard rule 13).

        SF-WORKER-ADMIN-TOKEN-1: -WorkerAdmin is the answer of
        Get-SfWorkerAdminState. A PC worker with admin rights can change the
        ruleset or read the App's key, so the Passed words say so, and they
        say it is not known when the read did not say no-admin. The line
        stays Passed: the rules of GitHub are there, and the line Worker
        admin rights is Missing or Not known beside it. The words that send
        the owner to action 14 say that it waits for that line: each Missing
        line that names the merge GitHub App (no-rule, nobody, others)
        carries $steps (review round 1 of SF-WORKER-ADMIN-TOKEN-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Branch, [System.Collections.IDictionary]$Protection, [AllowNull()][System.Collections.IDictionary]$WorkerAdmin)
    $check = 'Merge identity'
    $state = $null
    if ($Protection -and $Protection['MergeIdentity'] -is [System.Collections.IDictionary]) { $state = $Protection['MergeIdentity'] }
    if ($null -eq $state) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail 'GitHub did not say who can change the default branch past its rules. It was not read.') }
    $open = 'Any account with write access, also a worker, can merge past the guard. The guard is a rule of the factory, not a rule of GitHub.'
    $steps = 'The factory''s docs/owner-actions.md, action 14, gives the steps. Start action 14 only when the line Worker admin rights is Passed.'
    $appId = $state['AppId']
    switch -CaseSensitive ([string]$state['State']) {
        'merge-app' {
            if (-not (Test-SfGitHubAppId $appId)) { break }
            $adminState = if ($WorkerAdmin) { [string]$WorkerAdmin['State'] } else { '' }
            $adminWords = if ($adminState -ceq 'no-admin') { '' }
            elseif ($adminState -ceq 'admin') { ' The account that gh used for this check can read the Actions settings of the target, so it can have admin rights. A PC worker with the same sign-in of gh can then change this ruleset or read the App''s key. Then the App protects nothing.' }
            else { ' The factory does not know if a PC worker has admin rights on the target. Such a worker can change this ruleset or read the App''s key.' }
            return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "Only the GitHub App with id $appId can change $Branch, and only by a pull request. Make sure that this App is the factory's merge GitHub App. No sandbox run has measured yet that GitHub refuses a merge by another account.$adminWords")
        }
        'no-rule' {
            $first = if ($state['Plan'] -eq $true) { "GitHub answered that the rules of $Branch need GitHub Pro or a public repository." } else { "No ruleset rule limits who can change $Branch." }
            return (New-SfReadyLine -Check $check -Result 'Missing' -Detail "$first $open $steps")
        }
        'nobody' {
            return (New-SfReadyLine -Check $check -Result 'Missing' -Detail "A ruleset rule limits who can change $Branch, and no account can bypass it. GitHub says that then no account can push to $Branch. No sandbox run has measured yet that this also stops each merge, also of the factory's merge GitHub App. Let only the merge GitHub App bypass it, for pull requests only. $steps")
        }
        'others' {
            $named = @($state['Others'] | Where-Object { $_ } | ForEach-Object { [string]$_ })
            return (New-SfReadyLine -Check $check -Result 'Missing' -Detail ((@($named) + "Only the factory's merge GitHub App may bypass the rule that limits who can change $Branch, and only for pull requests. $steps") -join ' '))
        }
        'not-known' {
            $why = if ($state['Reason']) { [string]$state['Reason'] } else { 'GitHub did not say who can change the default branch past its rules.' }
            return (New-SfReadyLine -Check $check -Result 'Not known' -Detail $why)
        }
    }
    New-SfReadyLine -Check $check -Result 'Not known' -Detail 'The factory cannot read the answer about who can change the default branch past its rules.'
}

function Get-SfReviewerIdentityLine {
    <#
        The readiness line about the reviewer's identity (SF-READY-PROOF-1,
        review finding SR-01; design section 5, One identity for each role).
        -Settings: what Read-SfTargetSettings read, or $null when it was not
        read (Not known).

        Missing when the settings file has no reviewer or no security
        reviewer source, or when such a source uses a login that a builder,
        the coordinator or the decider can also post as (Get-SfOtherRoleLogin:
        each owner, github-actions[bot], each coordinator login and each
        decider login; the decider since SF-DECIDER-SOURCE-1). The compare ignores
        case, as the guard's does. With the test record check on, the same
        holds for the test record source. Passed otherwise. This line refuses
        nothing: the guard's own rule (factoryMergesByItself) is unchanged.
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$Settings)
    $check = 'Reviewer identity'
    if ($null -eq $Settings) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail 'The settings file was not read.') }
    $sources = @(@($Settings.trustedSources) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -cin 'reviewer', 'securityReviewer' })
    $words = [System.Collections.Generic.List[string]]::new()

    $lacking = @(foreach ($kind in 'reviewer', 'securityReviewer') {
            if (-not @($sources | Where-Object { $_['kind'] -ceq $kind }).Count) { if ($kind -ceq 'reviewer') { 'the reviewer' } else { 'the security reviewer' } }
        })
    if ($lacking.Count) {
        $whose = if ($lacking.Count -gt 1) { 'their' } else { 'its' }
        $words.Add("The settings file has no trusted source for $($lacking -join ' and '). No comment counts as $whose verdict.")
    }

    $otherRoles = @(Get-SfOtherRoleLogin -Settings $Settings)
    $logins = @($sources | ForEach-Object { [string]$_['login'] } | Sort-Object -Unique)
    $shared = @($logins | Where-Object { $otherRoles -contains $_ })
    if ($shared.Count) {
        $that = if ($shared.Count -gt 1) { 'those accounts' } else { 'that account' }
        $words.Add("The reviewer or the security reviewer posts as $($shared -join ' and '). A builder, the coordinator or the decider can also post as $that.")
        $words.Add("Make one GitHub App for the reviewer and the security reviewer. The factory's docs/owner-actions.md, action 11, gives the steps.")
    }
    # SF-FAIL-BEFORE-PASS-AFTER-1, review round 1: with the test record check
    # on (Test-SfTestRecordOn), the test record source is held to the same
    # rule, and a check with no source is said. With the check off, a test
    # record source counts for nothing.
    if (Test-SfTestRecordOn -Settings $Settings) {
        $testLogins = @(@($Settings.trustedSources) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'testRecord' } | ForEach-Object { [string]$_['login'] } | Sort-Object -Unique)
        if (-not $testLogins.Count) {
            $words.Add('The test record check is on, and the settings file has no trusted source for the test record. No comment counts as a test record.')
        }
        $sharedTest = @($testLogins | Where-Object { $otherRoles -contains $_ })
        if ($sharedTest.Count) {
            $thatTest = if ($sharedTest.Count -gt 1) { 'those accounts' } else { 'that account' }
            $words.Add("The test record source posts as $($sharedTest -join ' and '). A builder, the coordinator or the decider can also post as $thatTest. Give the part that writes the test record a GitHub App of its own.")
        }
    }
    if ($words.Count) { return (New-SfReadyLine -Check $check -Result 'Missing' -Detail ($words -join ' ')) }
    $that = if ($logins.Count -gt 1) { 'those accounts' } else { 'that account' }
    New-SfReadyLine -Check $check -Result 'Passed' -Detail "The settings file trusts $($logins -join ' and ') for the reviewer and the security reviewer. It gives $that to no builder, coordinator or decider."
}
