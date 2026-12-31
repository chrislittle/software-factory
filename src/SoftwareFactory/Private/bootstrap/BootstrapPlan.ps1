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
# SF-INSTALL-NOVICE-1 added: the -Tools choice, the proof not-built, the
# control issue (found here, made by the pull request step), the move of a
# version 1 settings file to the newest version (version 10 since
# SF-RISKY-GLOB-1), default trusted sources, and one Your
# actions line about branch protection. The catalogue entry's needs and
# agentFile replace the fixed lists this file held.
#
# It stops, and names why, when gh is missing, when the target has no commit
# (a pull request needs one), when a factory file of the target cannot be
# read, or when a role has no choice that is on (Test-SfRegistryRoles). A
# stopped plan makes nothing.
#
# A file the target already has is never planned again: a second run against
# a target that has everything plans nothing. Pure: no external call.

function Get-SfBootstrapTemplateText {
    <# One file of Templates/bootstrap, read from the module folder. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Name)
    $file = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'Templates' 'bootstrap' $Name))
    [System.IO.File]::ReadAllText($file)
}

function Test-SfBootstrapTemplate {
    <#
        True when the factory has the file -Name in Templates/bootstrap, of the
        module folder (SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: a
        script whose template is not there is not written).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Name)
    [System.IO.File]::Exists([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'Templates' 'bootstrap' $Name)))
}

function Get-SfFactoryLabel {
    <#
        The labels of design section 4 and 4b that do not depend on a job:
        the states, ready-to-merge, the job facts (scope, complexity and risk:risky; design
        section 4, The job facts), the priorities, and worker:<key> for each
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
    # For the owner's eye in the issue list (SF-READY-TO-MERGE-1). It has no
    # factory: prefix: each factory: label is a state (Get-SfJobLabelState).
    @{ name = (Get-SfReadyLabelName); color = '0e8a16'; description = 'The guard allowed the merge. The owner runs the merge command. This label is no proof.' }
    # The job facts (SF-JOB-FACTS-1). The coordinator writes them at intake.
    @{ name = 'scope:one-job'; color = 'c5def5'; description = 'The job is one job. One builder can do it.' }
    @{ name = 'scope:feature'; color = 'c5def5'; description = 'The job is a feature. It needs a design before a builder starts.' }
    @{ name = 'complexity:simple'; color = 'bfd4f2'; description = 'The job is simple. The settings file holds the definition.' }
    @{ name = 'complexity:complex'; color = 'bfd4f2'; description = 'The job is complex. The settings file holds the definition.' }
    @{ name = 'risk:risky'; color = 'd93f0b'; description = 'The rules, the decider or the changed files of the branch found that the job is risky.' }
    $priorities = [ordered]@{ top = 'b60205'; high = 'd93f0b'; normal = 'fbca04'; low = 'c2e0c6' }
    foreach ($k in $priorities.Keys) { @{ name = "priority:$k"; color = $priorities[$k]; description = "The owner set the priority $k." } }
    foreach ($k in $WorkerKeys) { @{ name = "worker:$k"; color = '5319e7'; description = "The work type $k builds this job." } }
}

function Get-SfBootstrapCatalog {
    <# The catalogue (Templates/bootstrap/work-types.catalog.json), parsed fresh on each call. #>
    [CmdletBinding()]
    param()
    (Get-SfBootstrapTemplateText -Name 'work-types.catalog.json') | ConvertFrom-Json -AsHashtable
}

function Get-SfBootstrapToolNeed {
    <#
        What the owner must have for one work type of the catalogue to be on:
        the entry's own needs field (schema work-types v2). A new catalogue
        entry names its needs there, so it needs no line of code here
        (SF-INSTALL-NOVICE-1; before, a fixed list gave the Azure Functions
        app the need "none"). A key the catalogue does not have throws.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Key, [System.Collections.IDictionary]$Catalog)
    if (-not $Catalog) { $Catalog = Get-SfBootstrapCatalog }
    $entry = @($Catalog['workTypes'] | Where-Object { $_['key'] -ceq $Key } | Select-Object -First 1)
    if (-not $entry.Count -or -not $entry[0]['needs']) { throw "The bootstrap does not know what the work type '$Key' needs." }
    [string]$entry[0]['needs']
}

function Get-SfToolProfileNeed {
    <#
        The needs that one -Tools choice of the bootstrap covers: claude (a
        Claude plan and Claude Code), copilot (GitHub Copilot), or both. The
        Azure Functions app belongs to the GitHub Copilot owner (design
        section 3a). none is GitHub's own and belongs to every choice.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][ValidateSet('claude', 'copilot', 'both')][string]$ToolChoice)
    $claude = @('claude', 'none')
    $copilot = @('copilot-cli', 'copilot-coding-agent', 'copilot-plan', 'azure', 'none')
    switch ($ToolChoice) {
        'claude' { return $claude }
        'copilot' { return $copilot }
        'both' { return @($claude + $copilot | Select-Object -Unique) }
    }
}

function Test-SfBootstrapToolPresent {
    <#
        True when the product of one need is there. With no -ToolChoice it
        reads the tools found on this PC and in the target. With -ToolChoice
        the owner says which tools he has: a need outside the choice is off,
        and a need inside it counts as there, except the Copilot coding agent,
        which GitHub must list for the target. azure is never there: the
        bootstrap does not read an Azure subscription.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Need, [Parameter(Mandatory)][System.Collections.IDictionary]$Tools, [string]$ToolChoice)
    if ($ToolChoice) {
        if ((Get-SfToolProfileNeed -ToolChoice $ToolChoice) -cnotcontains $Need) { return $false }
        switch ($Need) {
            'claude' { return $true }
            'copilot-cli' { return $true }
            'copilot-plan' { return $true }
        }
    }
    switch ($Need) {
        'claude' { return ($Tools['claudeCode'] -eq $true) }
        'copilot-cli' { return ($Tools['copilotCli'] -eq $true) }
        'copilot-coding-agent' { return ($Tools['copilotCodingAgent'] -eq 'found') }
        'copilot-plan' { return ($Tools['copilotCli'] -eq $true -or $Tools['copilotCodingAgent'] -eq 'found') }
        'azure' { return $false }
        'none' { return $true }
    }
    throw "The bootstrap does not know the need '$Need'."
}

function Get-SfToolChoiceAccept {
    <#
        The to-prove work types that one -Tools choice accepts for the owner:
        each entry of the starter set (on in the catalogue) whose needs the
        choice covers, and that a sandbox probe measured (measuredBy). A
        not-built entry is never accepted. An entry outside the starter set
        is never accepted, even when a probe measured it: the owner adds it
        with -AcceptUnproven (SF-WORKTYPE-STARTER-SET-1; before, -Tools claude
        set the cloud scheduled task coordinator on, and it won over the
        GitHub Actions coordinator of the starter set).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][string]$ToolChoice, [Parameter(Mandatory)][System.Collections.IDictionary]$Catalog)
    $covered = Get-SfToolProfileNeed -ToolChoice $ToolChoice
    @($Catalog['workTypes'] | Where-Object {
            $_['on'] -eq $true -and $_['proof'] -eq 'to-prove' -and @($_['measuredBy']).Count -gt 0 -and $null -ne $_['measuredBy'] -and $covered -ccontains [string]$_['needs']
        } | ForEach-Object { [string]$_['key'] })
}

function New-SfBootstrapRegistryText {
    <#
        The registry from the catalogue (Templates/bootstrap/work-types.catalog.json):
        a work type whose product is missing is off. A to-prove work type the
        owner accepts (-Accept) is set on, with ownerAcceptsUnproven, when its
        product is there; the catalogue never accepts one for the owner.
        Builders use the target's CI runners. Returns Text and Notes.

        -ToolChoice (claude, copilot or both; SF-INSTALL-NOVICE-1): only the
        work types of those tools can be on, and the to-prove ones a sandbox
        probe measured are accepted for the owner. Notes names each one as
        not proven. A not-built work type is always off.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Tools,
        [string[]]$Accept = @(),
        [Parameter(Mandatory)][string[]]$CiRunners,
        [string]$ToolChoice
    )
    $doc = Get-SfBootstrapCatalog
    $notes = [System.Collections.Generic.List[string]]::new()
    $byChoice = @(if ($ToolChoice) { Get-SfToolChoiceAccept -ToolChoice $ToolChoice -Catalog $doc })
    foreach ($entry in $doc['workTypes']) {
        $present = Test-SfBootstrapToolPresent -Need (Get-SfBootstrapToolNeed -Key $entry['key'] -Catalog $doc) -Tools $Tools -ToolChoice $ToolChoice
        $chosen = $byChoice -ccontains $entry['key']
        $accepted = ($Accept -ccontains $entry['key']) -or $chosen
        if ($entry['proof'] -eq 'not-built') {
            # No owner can accept it (the plan stops before this when the
            # owner names it), and it is never on.
            $entry['on'] = $false
            $entry['ownerAcceptsUnproven'] = $false
            if (@($entry['roles']) -contains 'builder') { $entry['ciRunners'] = @($CiRunners) }
            continue
        }
        # Two true sentences (review round 1): the owner named the choice
        # with -AcceptUnproven, or only his -Tools choice took it.
        if (($Accept -ccontains $entry['key']) -and -not $present) {
            $notes.Add("You accepted the $($entry['name']), but its product is missing. The bootstrap set it off.")
        }
        elseif ($chosen -and -not $present) {
            $notes.Add("You chose -Tools $ToolChoice. The bootstrap did not find the $($entry['name']), so it set it off.")
        }
        if ($accepted -and $present) {
            $entry['on'] = $true
            if ($entry['proof'] -eq 'to-prove') { $entry['ownerAcceptsUnproven'] = $true }
        }
        if (-not $present) { $entry['on'] = $false }
        if (@($entry['roles']) -contains 'builder') { $entry['ciRunners'] = @($CiRunners) }
    }

    # At most one coordinator is on (SF-ACTIONS-BOOTSTRAP-1, design section
    # 13): two hosts with two locks could act on one job at once, and a run
    # of either host does nothing while the other is on
    # (Get-SfCoordinatorHostProblem). The one the owner named with
    # -AcceptUnproven wins; else the first in catalogue order. A coordinator
    # that only the catalogue sets on (a proven one) counts like a chosen one.
    $coordinators = @($doc['workTypes'] | Where-Object { $_['on'] -eq $true -and @($_['roles']) -contains 'coordinator' })
    if ($coordinators.Count -gt 1) {
        $named = @($coordinators | Where-Object { $Accept -ccontains $_['key'] })
        $keep = if ($named.Count) { $named[0] } else { $coordinators[0] }
        foreach ($c in $coordinators) {
            if ([object]::ReferenceEquals($c, $keep)) { continue }
            $c['on'] = $false
            $c['ownerAcceptsUnproven'] = $false
            $notes.Add("The bootstrap set the $($c['name']) off. Only one coordinator can be on, and the $($keep['name']) is on.")
        }
    }
    # The -Tools note only for a choice that stayed on.
    foreach ($entry in @($doc['workTypes'] | Where-Object { $_['on'] -eq $true -and $byChoice -ccontains $_['key'] })) {
        $notes.Add("You chose -Tools $ToolChoice, so the bootstrap set the $($entry['name']) on. It is not proven. A sandbox probe measured it.")
    }
    [pscustomobject]@{ Text = (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"; Notes = $notes.ToArray() }
}

function New-SfBootstrapSettingsText {
    <#
        The settings file of a target that has none (design section 9). The
        defaults are the safe ones: no spend (0 allows none), the owner
        presses merge, the factory files and the CI as risky paths. Your
        actions lists each one for the owner to check. The owner is the
        account gh runs as (-Owner). The trusted sources are -TrustedSources
        (none unless the -Tools choice has defaults), and controlIssue is the
        issue found or null, for the pull request step to fill
        (SF-INSTALL-NOVICE-1). No version in work is named: null, never left
        out (SF-MERGE-PROOF-2).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string[]]$CiRunners,
        [Parameter(Mandatory)][string]$ReleaseWorkflow,
        [Parameter(Mandatory)][string]$Owner,
        # SF-INSTALL-NOVICE-1: the control issue the bootstrap found, or null
        # (the pull request step then makes one and writes its number), and
        # the default trusted sources of the owner's -Tools choice.
        [AllowNull()][object]$ControlIssue = $null,
        [object[]]$TrustedSources = @()
    )
    $doc = [ordered]@{
        # Version 8 (SF-ROUTE-BUILDER-HOST-1), with no gamingCheck: the
        # gaming check stays off until the owner switches it on. No
        # complexity: the defaults of design section 9 apply until the owner
        # writes one. No testRecord section: no install runs the test record
        # workflow yet, so the check stays off (design section 5, The test
        # record, Not in the install today; SF-TEST-RECORD-APP-1). No decider
        # source: no account that the bootstrap knows is the decider's own
        # (design section 6; SF-DECIDER-SOURCE-1). With no complexity, a
        # complex job may run on the PC and in Anthropic's cloud, the
        # default of version 8. Version 9 (SF-MERGE-WORKFLOW-1) added the
        # mergeCall value merge-workflow; the file gives no mergeCall, so it
        # is not decided until the owner chooses. Version 10
        # (SF-RISKY-GLOB-1) changed only which path patterns are refused.
        schemaVersion         = 10
        risk                  = [ordered]@{ securityPassPaths = @('.github/**', '.factory/**'); layer2ScanPaths = @() }
        paidTests             = @()
        ciRunners             = @($CiRunners)
        release               = [ordered]@{ workflow = $ReleaseWorkflow }
        factoryMergesByItself = $false
        spendLimits           = [ordered]@{ azureUsdPerMonth = 0; claudeApiUsdPerMonth = 0; paidReviewsPerMonth = 0; routineRunsPerHour = 0; paidTestUsdPerMonth = 0 }
        trustedSources        = @($TrustedSources)
        owners                = @($Owner)
        controlIssue          = $ControlIssue
        versionInWork         = $null
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function Get-SfControlIssueTitle {
    <# The title of the control issue the bootstrap makes and finds again (design section 13). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'Factory control'
}

function Get-SfControlIssueBody {
    <# The text of the control issue the bootstrap makes: what its two labels do. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    @(
        'The Software Factory reads the labels of this issue. It is not a job ticket.'
        ''
        '- factory:paused: the owner paused the factory. The guard refuses every merge.'
        '- factory:release-stop: merging stopped for a release.'
        ''
        'A label counts only when an owner in .factory/settings.json set it.'
    ) -join "`n"
}

function Find-SfControlIssue {
    <#
        The number of the open control issue that an owner made: the title
        is exactly the control issue title, and its author is one of -Logins.
        Anybody who can open an issue can choose that title, so an issue from
        another account is never taken (security-review skill, Kinds found).
        The lowest number wins; none gives $null.
    #>
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Issues = @(), [AllowEmptyCollection()][string[]]$Logins = @())
    $title = Get-SfControlIssueTitle
    $who = @($Logins | Where-Object { $_ })
    $found = @($Issues | Where-Object { $_ -and [string]$_['title'] -ceq $title -and $who -ccontains [string]$_['author'] } |
            Sort-Object { [long]$_['number'] } | Select-Object -First 1)
    if ($found.Count) { return [long]$found[0]['number'] }
    $null
}

function Get-SfDefaultTrustedSource {
    <#
        The trusted sources the bootstrap writes for a -Tools choice that
        includes Claude: a Claude Code routine comments as the owner's login
        with performed_via_github_app claude (measured, schema target-settings),
        so the coordinator, the reviewer and the security reviewer are that
        pair. The layer-2 scan record is the owner's own comment, with no
        GitHub App. These are the four sources factory-sandbox works with.
        No Copilot source is measured, so a Copilot-only choice gets none.

        The reviewer pair is the owner's login, which a builder uses too
        (SF-VERDICT-SOURCE-1, design section 5, One identity for each role).
        It stays: the bootstrap writes factoryMergesByItself false, and the
        owner's merge press is the check. The guard refuses it when the
        factory merges by itself; Your actions asks for a reviewer GitHub App
        before that.

        -ActionsHost (SF-ACTIONS-BOOTSTRAP-1): the GitHub Actions coordinator
        is on, so the coordinator's source is github-actions[bot] through the
        GitHub App github-actions (measured by probe 3 of SF-ACTIONS-HOST-1,
        design section 14.5), for every -Tools choice. The Claude coordinator
        source is then left out: no routine coordinator is on.
    #>
    [CmdletBinding()]
    param([string]$ToolChoice, [Parameter(Mandatory)][string]$Login, [switch]$ActionsHost)
    if ($ActionsHost) { [ordered]@{ kind = 'coordinator'; login = (Get-SfActionsHostLogin); performedViaGitHubApp = (Get-SfActionsHostApp) } }
    if ($ToolChoice -notin 'claude', 'both') { return }
    $kinds = if ($ActionsHost) { @('reviewer', 'securityReviewer') } else { @('coordinator', 'reviewer', 'securityReviewer') }
    foreach ($kind in $kinds) { [ordered]@{ kind = $kind; login = $Login; performedViaGitHubApp = 'claude' } }
    [ordered]@{ kind = 'layer2ScanRecord'; login = $Login; performedViaGitHubApp = $null }
}

function Set-SfSettingsControlIssue {
    <#
        The settings text with controlIssue set to -Number. Only the one line
        "controlIssue": null of the planned text changes, so the order of
        every other field stays as the plan wrote it, on every PowerShell 7
        version, and a second run that finds the issue plans the same text
        (Test-SfBootstrapPullRequestOwn; review round 1). A text with no such
        line, or more than one, is refused.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][long]$Number)
    $line = [regex]'(?m)^(\s*)"controlIssue": null(,?)$'
    $found = $line.Matches($Text)
    if ($found.Count -ne 1) { throw "The settings text has $($found.Count) lines ""controlIssue"": null, not one. The bootstrap does not write the control issue into it." }
    $line.Replace($Text, ('$1"controlIssue": ' + $Number + '$2'), 1)
}

function ConvertTo-SfSettingsVersion2 {
    <#
        A version 1 settings file moved to version 2 (SF-MERGE-PROOF-2 added
        three fields): owners is the account gh runs as, controlIssue the
        control issue found (or null for the pull request step to fill), and
        versionInWork null. An empty trustedSources list gets the defaults of
        the -Tools choice; a list with an entry stays as it is. Every other
        field stays as the owner wrote it, in the order he wrote it. The
        caller reads the result with Read-SfTargetSettings.

        -Text is read as objects, not as a hashtable: an object keeps the
        order of its fields on every PowerShell 7 version, so two runs write
        the same text (review round 1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string]$Owner,
        [AllowNull()][object]$ControlIssue = $null,
        [object[]]$TrustedSources = @()
    )
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $doc = [ordered]@{ schemaVersion = 2 }
    foreach ($prop in @($read.PSObject.Properties)) { if ($prop.Name -cne 'schemaVersion') { $doc[$prop.Name] = $prop.Value } }
    if (-not $doc.Contains('owners')) { $doc['owners'] = @($Owner) }
    if (-not $doc.Contains('controlIssue') -or $null -eq $doc['controlIssue']) { $doc['controlIssue'] = $ControlIssue }
    if (-not $doc.Contains('versionInWork')) { $doc['versionInWork'] = $null }
    if ($doc.Contains('trustedSources') -and @($doc['trustedSources']).Count -eq 0) { $doc['trustedSources'] = @($TrustedSources) }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion3 {
    <#
        A version 2 settings file moved to version 3
        (SF-FAIL-BEFORE-PASS-AFTER-1; design section 15, one move for each
        schema version step). Version 3 added two parts, both optional: the
        testRecord section and the trusted source kind testRecord. A version
        2 file has neither (Read-SfTargetSettings refuses one that has), and
        no rule gives a value for them, so the move changes the version
        number only. The test record check stays off: the section is its
        switch (design section 5, The test record).

        Every field stays as the owner wrote it, in the order he wrote it,
        and two runs give the same text, as ConvertTo-SfSettingsVersion2. A
        text that is not of version 2 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 2) {
        throw 'The settings text is not of schema version 2. The move to version 3 does not change it.'
    }
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 3 }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion4 {
    <#
        A version 3 settings file moved to version 4 (SF-GAMING-REVIEW-1;
        design section 15, one move for each schema version step). Version 4
        added one optional field, gamingCheck, with the default false. A
        version 3 file has none (Read-SfTargetSettings refuses one that
        has), and no rule gives a value for it, so the move changes the
        version number only. The gaming check stays off (design section 5,
        The gaming answer, The switch).

        Every field stays as the owner wrote it, in the order he wrote it,
        and two runs give the same text, as ConvertTo-SfSettingsVersion3. A
        text that is not of version 3 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 3) {
        throw 'The settings text is not of schema version 3. The move to version 4 does not change it.'
    }
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 4 }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion5 {
    <#
        A version 4 settings file moved to version 5 (SF-JOB-FACTS-1; design
        section 15, one move for each schema version step). Version 5 added
        one optional field, complexity, with a default for each value
        (design section 9). A version 4 file has none (Read-SfTargetSettings
        refuses one that has), and the defaults apply when it has none, so
        the move changes the version number only.

        Every field stays as the owner wrote it, in the order he wrote it,
        and two runs give the same text, as ConvertTo-SfSettingsVersion4. A
        text that is not of version 4 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 4) {
        throw 'The settings text is not of schema version 4. The move to version 5 does not change it.'
    }
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 5 }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion6 {
    <#
        A version 5 settings file moved to version 6 (SF-TEST-RECORD-WRITER-1;
        design section 15, one move for each schema version step). Version 6
        added two optional fields to the testRecord section, testCommand and
        testPaths. A version 5 file has neither (Read-SfTargetSettings
        refuses one that has), and no rule gives a value for them: the test
        command is the owner's. So the move changes the version number only,
        and a section that the file has stays as the owner wrote it.

        Every field stays as the owner wrote it, in the order he wrote it,
        and two runs give the same text, as ConvertTo-SfSettingsVersion5. A
        text that is not of version 5 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 5) {
        throw 'The settings text is not of schema version 5. The move to version 6 does not change it.'
    }
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 6 }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion7 {
    <#
        A version 6 settings file moved to version 7 (SF-DECIDER-1; design
        section 15, one move for each schema version step). Version 7 added
        the trusted source kind decider. A version 6 file has none
        (Read-SfTargetSettings refuses one that has), and no rule gives a
        decider source: the decider's identity is the owner's
        (SF-DECIDER-SOURCE-1). So the move changes the version number only.

        Every field stays as the owner wrote it, in the order he wrote it,
        and two runs give the same text, as ConvertTo-SfSettingsVersion6. A
        text that is not of version 6 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 6) {
        throw 'The settings text is not of schema version 6. The move to version 7 does not change it.'
    }
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 7 }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion8 {
    <#
        A version 7 settings file moved to version 8 (SF-ROUTE-BUILDER-HOST-1;
        design section 15, one move for each schema version step). Version 8
        changed one default: the places of a complex job
        (complexity.complex.runsOn) are the PC and Anthropic's cloud, not the
        PC only. A version 7 file that does not give them means the PC only,
        so the move writes that value into the file: the moved file means
        what the old file meant (Get-SfComplexPlaceDefault). The owner
        removes the value to take the new default.

        A file that gives the places keeps them, and the move changes the
        version number only. A complexity value that is not an object is
        left as it is, for the reader to refuse by name.

        Every field stays as the owner wrote it, in the order he wrote it;
        a complexity field that the file did not have comes last. Two runs
        give the same text, as ConvertTo-SfSettingsVersion7. A text that is
        not of version 7 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 7) {
        throw 'The settings text is not of schema version 7. The move to version 8 does not change it.'
    }
    $oldPlaces = Get-SfComplexPlaceDefault -SchemaVersion 7
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 8 }
    }
    if (-not $doc.Contains('complexity')) {
        $doc['complexity'] = [ordered]@{ complex = [ordered]@{ runsOn = $oldPlaces } }
    }
    elseif ($doc['complexity'] -is [pscustomobject]) {
        $complex = $doc['complexity'].PSObject.Properties['complex']
        if ($null -eq $complex) {
            $doc['complexity'] | Add-Member -NotePropertyName 'complex' -NotePropertyValue ([ordered]@{ runsOn = $oldPlaces })
        }
        elseif ($complex.Value -is [pscustomobject] -and $null -eq $complex.Value.PSObject.Properties['runsOn']) {
            $complex.Value | Add-Member -NotePropertyName 'runsOn' -NotePropertyValue $oldPlaces
        }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion9 {
    <#
        A version 8 settings file moved to version 9 (SF-MERGE-WORKFLOW-1;
        design section 15, one move for each schema version step). Version 9
        added the mergeCall value merge-workflow. A version 8 file does not
        have it (Read-SfTargetSettings refuses one that has), and no default
        changed. So the move changes the version number only.

        Every field stays as the owner wrote it, in the order he wrote it,
        and two runs give the same text, as ConvertTo-SfSettingsVersion7. A
        text that is not of version 8 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 8) {
        throw 'The settings text is not of schema version 8. The move to version 9 does not change it.'
    }
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 9 }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsVersion10 {
    <#
        A version 9 settings file moved to version 10 (SF-RISKY-GLOB-1;
        design section 15, one move for each schema version step). Version
        10 refuses a path pattern that holds !, {, } or a comma, and no default
        changed. So the move changes the version number only. It never rewrites
        such a pattern, because it cannot know which paths the owner meant:
        Read-SfTargetSettings refuses the moved file, and names the pattern.

        Every field stays as the owner wrote it, in the order they wrote it,
        and two runs give the same text, as ConvertTo-SfSettingsVersion7. A
        text that is not of version 9 is refused: the move never guesses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text)
    $read = ConvertFrom-Json -InputObject $Text -NoEnumerate -ErrorAction Stop
    $version = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    if ($null -eq $version -or ($version.Value -isnot [long] -and $version.Value -isnot [int]) -or $version.Value -ne 9) {
        throw 'The settings text is not of schema version 9. The move to version 10 does not change it.'
    }
    $doc = [ordered]@{}
    # Two plain assignments, not an if expression: an if expression unrolls
    # a list, so an empty list would become null and a list of one a text.
    foreach ($prop in @($read.PSObject.Properties)) {
        $doc[$prop.Name] = $prop.Value
        if ($prop.Name -ceq 'schemaVersion') { $doc[$prop.Name] = 10 }
    }
    (($doc | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
}

function ConvertTo-SfSettingsNewestVersion {
    <#
        Runs the moves of the settings file in order, from the version of
        the text to version 10, the version this factory writes (design
        section 15): version 1 to 2 (ConvertTo-SfSettingsVersion2, with the
        values its rules give), then 2 to 3 (ConvertTo-SfSettingsVersion3),
        then 3 to 4 (ConvertTo-SfSettingsVersion4, SF-GAMING-REVIEW-1),
        then 4 to 5 (ConvertTo-SfSettingsVersion5, SF-JOB-FACTS-1), then 5
        to 6 (ConvertTo-SfSettingsVersion6, SF-TEST-RECORD-WRITER-1), then
        6 to 7 (ConvertTo-SfSettingsVersion7, SF-DECIDER-1), then 7 to 8
        (ConvertTo-SfSettingsVersion8, SF-ROUTE-BUILDER-HOST-1), then 8 to 9
        (ConvertTo-SfSettingsVersion9, SF-MERGE-WORKFLOW-1), then 9 to 10
        (ConvertTo-SfSettingsVersion10, SF-RISKY-GLOB-1).
        A text of version 10 comes back as it is. A text of any other
        version, or of none, has no move: the function stops and names it.
        The caller reads the result with Read-SfTargetSettings.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string]$Owner,
        [AllowNull()][object]$ControlIssue = $null,
        [object[]]$TrustedSources = @()
    )
    # -NoEnumerate: a list with one object in it must stay a list, never
    # read as that object (SF-JSON-LIST-READ-1).
    $read = ConvertFrom-Json -InputObject $Text -NoEnumerate -ErrorAction Stop
    $field = if ($read -is [pscustomobject]) { $read.PSObject.Properties['schemaVersion'] } else { $null }
    $version = if ($null -ne $field -and ($field.Value -is [long] -or $field.Value -is [int])) { $field.Value } else { $null }
    if ($null -eq $version -or $version -lt 1 -or $version -gt 10) {
        throw 'The settings text has no schema version that the factory can move: no move goes from it to version 10.'
    }
    $moved = $Text
    if ($version -eq 1) {
        $moved = ConvertTo-SfSettingsVersion2 -Text $moved -Owner $Owner -ControlIssue $ControlIssue -TrustedSources $TrustedSources
        $version = 2
    }
    if ($version -eq 2) {
        $moved = ConvertTo-SfSettingsVersion3 -Text $moved
        $version = 3
    }
    if ($version -eq 3) {
        $moved = ConvertTo-SfSettingsVersion4 -Text $moved
        $version = 4
    }
    if ($version -eq 4) {
        $moved = ConvertTo-SfSettingsVersion5 -Text $moved
        $version = 5
    }
    if ($version -eq 5) {
        $moved = ConvertTo-SfSettingsVersion6 -Text $moved
        $version = 6
    }
    if ($version -eq 6) {
        $moved = ConvertTo-SfSettingsVersion7 -Text $moved
        $version = 7
    }
    if ($version -eq 7) {
        $moved = ConvertTo-SfSettingsVersion8 -Text $moved
        $version = 8
    }
    if ($version -eq 8) {
        $moved = ConvertTo-SfSettingsVersion9 -Text $moved
        $version = 9
    }
    if ($version -eq 9) { $moved = ConvertTo-SfSettingsVersion10 -Text $moved }
    $moved
}

function Get-SfBranchProtectionAction {
    <#
        The one Your actions line about branch protection of the default
        branch (SF-INSTALL-NOVICE-1). -Protection is the boundary's answer:
        State protected, incomplete, not-protected or not-known, Reason, and
        Missing (the plain names of the rules that are not there). No answer
        is not known. SF-READY-PROOF-1: protected means the rules require a
        pull request and the status check CI result, and block force pushes
        (design section 13); a rule without one of them is incomplete.
        SF-READY-BYPASS-1: Bypass (each account that can bypass a need) makes
        it incomplete too, and the line names each one; Notes (no GitHub App
        named for CI result) is added to the line.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Branch, [System.Collections.IDictionary]$Protection)
    $state = if ($Protection) { [string]$Protection['State'] } else { '' }
    $notes = if ($Protection) { @($Protection['Notes'] | Where-Object { $_ }) } else { @() }
    switch ($state) {
        'protected' {
            $line = "$Branch is protected. Its rules require a pull request and the status check CI result, and they block force pushes."
            foreach ($note in $notes) { $line += " $note" }
            return $line
        }
        'not-protected' { return "$Branch is not protected. Any account with write access can push to it. Branch protection needs GitHub Pro or Team, or a public repository." }
        'incomplete' {
            $missing = @($Protection['Missing'] | Where-Object { $_ })
            $bypass = @($Protection['Bypass'] | Where-Object { $_ })
            $line = "$Branch has a branch rule."
            if ($missing.Count -or -not $bypass.Count) { $line += " The rule does not have these: $($missing -join ', '). Add them to a branch rule of $Branch." }
            if ($bypass.Count) {
                $line += " $($bypass -join ' ') Only the factory's merge GitHub App may bypass the rules of $Branch, and only for pull requests. Remove each other bypass from the rules of $Branch."
                # SF-WORKER-ADMIN-TOKEN-1, review round 1: the merge GitHub
                # App waits until no PC worker has admin rights (action 14).
                $line += " The factory's docs/owner-actions.md, action 14, gives the steps for the merge GitHub App. Start action 14 only when the line Worker admin rights of Test-SfFactoryReady is Passed."
            }
            foreach ($note in $notes) { $line += " $note" }
            if ($Protection['Reason']) { $line += " Not known: $([string]$Protection['Reason'])" }
            return $line
        }
    }
    $why = if ($Protection -and $Protection['Reason']) { [string]$Protection['Reason'] } else { 'The bootstrap did not read it.' }
    "Branch protection of ${Branch}: Not known. $why"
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
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        # The control issue and the lock issue are the factory's own issues,
        # never backlog entries (SF-INSTALL-NOVICE-1).
        [long[]]$ExcludeIssues = @()
    )
    $paths = @($Target['paths'] | Where-Object { $_ -match '^docs/backlog/[^/]+\.md$' -and $_ -ine 'docs/backlog/README.md' } | Sort-Object)
    $imported = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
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
        if ($ExcludeIssues -contains [long]$issue['number']) { continue }
        $source = "#$($issue['number'])"
        if ($imported.ContainsKey($source)) { continue }
        [pscustomobject]@{ kind = 'issue'; source = $source; title = (ConvertTo-SfPlainTitle ([string]$issue['title'])) }
    }
}

function Get-SfAgentFilePlan {
    <#
        The agent definitions of the work types that are on: Claude Code
        reads .claude/agents/, GitHub Copilot CLI reads .github/agents/ (to
        prove, SF-BOOTSTRAP-AGENTS-1). One file for each path, whichever
        entries need it. The path and the role come from the catalogue
        entry's agentFile (schema work-types v2), never from a fixed list, so
        a new catalogue entry needs no code here (SF-INSTALL-NOVICE-1). The
        target's own registry is not read for paths: the catalogue is the
        factory's own file.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object[]]$Entries, [System.Collections.IDictionary]$Catalog)
    if (-not $Catalog) { $Catalog = Get-SfBootstrapCatalog }
    $map = @{}
    foreach ($c in @($Catalog['workTypes'])) {
        if ($c['agentFile']) { $map[[string]$c['key']] = @([string]$c['agentFile']['path'], [string]$c['agentFile']['role']) }
    }
    $descriptions = @{
        'builder'           = 'Builds one backlog item of the Software Factory to a pushed branch, tests first.'
        'reviewer'          = 'Reviews one finished branch for the Software Factory. Read-only. First line: Verdict: SHIP or Verdict: FIX FIRST.'
        'security-reviewer' = 'Security pass over one branch that changes a risky path. Read-only. First line: Verdict: CLEAN or Verdict: FIX FIRST.'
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

function Find-SfTargetPath {
    <#
        Whether a target has one file of the factory at exactly its path:
        Found, and OtherCase, a sentence for the owner when it has only a file
        whose name differs in capital letters. Git holds such a file as
        another file, so the factory does not read it, and the bootstrap
        writes no second file beside it (SF-CI-CALLED-FILES-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowNull()][AllowEmptyCollection()][object[]]$Paths, [Parameter(Mandatory)][string]$Path)
    $like = @($Paths | Where-Object { [string]::Equals([string]$_, $Path, [System.StringComparison]::OrdinalIgnoreCase) })
    if (-not $like.Count) { return [pscustomobject]@{ Found = $false; OtherCase = $null } }
    if (@($like | Where-Object { Test-SfSameText $_ $Path }).Count) { return [pscustomobject]@{ Found = $true; OtherCase = $null } }
    [pscustomobject]@{ Found = $false; OtherCase = "The target has no $Path. It has $($like[0]), and the factory reads only the exact name. Change the name of that file to $Path." }
}

function Get-SfCiCaller {
    <#
        The workflows of a target whose calls count for the guard, each as
        Path and Tree: each one with a CI result job, or, when none has it,
        each one that runs on pull requests, because the bootstrap can add
        the job there. The bootstrap reads the actions that these call
        (SF-CI-CALLED-FILES-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Target)
    $all = @(foreach ($path in @($Target['paths'] | Where-Object { $_ -match '^\.github/workflows/[^/]+\.ya?ml$' } | Sort-Object)) {
            $text = Read-SfWorkflowText -Text ([string]$Target['files'][$path])
            [pscustomobject]@{ Path = $path; Tree = $text.Tree; OnPullRequest = $text.Read.OnPullRequest; HasJob = [bool](Find-SfCiResultJob -Tree $text.Tree).Jobs.Count }
        })
    $withJob = @($all | Where-Object HasJob)
    if ($withJob.Count) { $withJob } else { @($all | Where-Object { $_.OnPullRequest -and $_.Tree.Known }) }
}

function Get-SfCiTargetState {
    <# Get-SfCiResultJobState for one workflow text of a target, with the files that it calls when it has the job. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Target, [Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)]$Read)
    $tree = Read-SfWorkflowTree -Read $Read
    $called = if ((Find-SfCiResultJob -Tree $tree).Jobs.Count) { Read-SfTargetCalledFile -Target $Target -Path $Path -Tree $tree } else { $null }
    Get-SfCiResultJobState -Path $Path -Read $Read -Tree $tree -Called $called
}

function Get-SfCiPlan {
    <#
        What the bootstrap does to the target's CI. State is one of:
        present-complete, present-incomplete (a CI result job is there, and
        the guard refuses it; it is read, never changed), present-not-known
        (it is there, and the factory cannot read all that the guard needs;
        SF-CI-CONTINUE-ON-ERROR-1, SF-CI-RESULT-STEP-1), add (one workflow runs on pull requests and
        gets the job), new-workflow (none does), several-workflows (more than
        one does; the bootstrap changes none), not-known (a workflow it
        cannot read) and stop (an added job would fail on every pull request
        or not run on some, or no free name for a new workflow: the plan
        stops). Also the CI runners its jobs use, and for add and new-workflow
        the Action that the owner must do in a workflow, or $null. Unclear
        names each workflow that the guard cannot read, with what to do, or
        is $null: the guard then refuses each merge, whatever the state.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Target)
    $workflowPaths = @($Target['paths'] | Where-Object { $_ -match '^\.github/workflows/[^/]+\.ya?ml$' } | Sort-Object)
    $reads = @(foreach ($path in $workflowPaths) { [pscustomobject]@{ Path = $path; Read = (Read-SfWorkflowJobs -Text ([string]$Target['files'][$path])) } })

    $runners = @($reads | Where-Object { $_.Read.Readable } | ForEach-Object { $_.Read.Jobs } | ForEach-Object RunsOn |
            Where-Object { $_ -and -not $_.StartsWith('${{') -and -not $_.StartsWith('[') } | Sort-Object -Unique)
    if (-not $runners.Count) { $runners = @('ubuntu-latest') }
    $result = { param($state, $wf, $sentence, $file, $action) [pscustomobject]@{ State = $state; Workflow = $wf; Sentence = $sentence; File = $file; Runners = $runners; Action = $action; Unclear = $unclearText } }

    # The CI result job of each workflow, by the guard's own rule. A file that
    # the factory cannot read could hold the job, so the guard then does not
    # know which workflow is the CI (Get-SfMergeProofCiWorkflow).
    $states = @(foreach ($r in $reads) { [pscustomobject]@{ Path = $r.Path; Read = $r.Read; State = (Get-SfCiTargetState -Target $Target -Path $r.Path -Read $r.Read) } })
    $unclear = @($states | Where-Object { -not $_.State.Known })
    $unclearText = if ($unclear.Count) { @($unclear | ForEach-Object { $_.State.Sentence }) -join ' ' } else { $null }
    # The guard accepts only the factory's own job, so each advice to add it
    # names the place that shows it (SF-CI-RESULT-STEP-1, review round 1).
    $byHand = "add the CI result job by hand, as the section The CI result job of the factory's docs/agent-guide.md shows it"
    # The line reader's name is for the owner's words only: it says which file
    # he meant when the tree reader does not read that file.
    $withJob = @($states | Where-Object { $_.State.Count -or (-not $_.State.Known -and @($_.Read.Jobs | Where-Object { $_.Name -ceq 'CI result' }).Count) })
    if ($withJob.Count) {
        $first = $withJob[0]
        $sentences = @($first.State.Sentence) + @($unclear | Where-Object { $_.Path -cne $first.Path } | ForEach-Object { $_.State.Sentence })
        if ($withJob.Count -gt 1) { $sentences += "These workflows each have a job CI result: $(@($withJob | ForEach-Object Path) -join ', '). The guard then refuses each merge. Keep that job in one workflow." }
        $s = $first.State
        # What is known to be wrong comes before what is not known.
        # With two jobs of that name in the file, HasAlways is false.
        $wrong = $withJob.Count -gt 1 -or ($s.Known -and ($s.Missing.Count -or -not $s.HasAlways -or $s.Differences.Count -or ($null -ne $s.ContinueOnError -and $s.ContinueOnError.Count) -or ($null -ne $s.Called -and $s.Called.continueOnError.Count)))
        $name = if ($wrong) { 'present-incomplete' } elseif ($unclear.Count -or -not $s.Complete) { 'present-not-known' } else { 'present-complete' }
        return (& $result $name $first.Path ($sentences -join ' ') $null)
    }
    $unreadable = @($reads | Where-Object { -not $_.Read.Readable })
    if ($unreadable.Count) {
        $u = $unreadable[0]
        # $unclearText gives the reason: a file that this reader cannot read, the guard's reader cannot read.
        return (& $result 'not-known' $u.Path "CI: Not known. The bootstrap changed no workflow, because it cannot read $($u.Path). $unclearText" $null)
    }
    # A trigger this reader cannot read may run on pull requests, with
    # filters: the plan stops as not known (review round 2).
    $notRead = @($reads | Where-Object { $_.Read.TriggerNotRead })
    if ($notRead.Count) {
        $nr = $notRead[0]
        return (& $result 'stop' $nr.Path "CI: Not known. $($nr.Path): $($nr.Read.TriggerNotRead), and the bootstrap does not read that form. It cannot tell which pull requests start a run. Write the trigger as a block, or $byHand. $unclearText".TrimEnd() $null)
    }
    $onPr = @($reads | Where-Object { $_.Read.OnPullRequest })
    if ($onPr.Count -gt 1) {
        $names = ($onPr | ForEach-Object Path) -join ', '
        return (& $result 'several-workflows' $null "These workflows run on pull requests: $names. The bootstrap adds the CI result job to one workflow only, so it changed none. $unclearText".TrimEnd() $null)
    }
    if ($onPr.Count -eq 1) {
        # Shapes where an added CI result job fails on every pull request, or
        # does not run on some (SF-BOOTSTRAP-1 review). The plan stops, and the
        # owner changes the workflow. The job by hand is a way out only where
        # the guard then accepts it.
        $wf = $onPr[0]
        $why = [System.Collections.Generic.List[string]]::new()
        foreach ($j in @($wf.Read.Jobs | Where-Object { $_.If -and $_.If -notmatch '^\s*(\$\{\{\s*)?always\(\)(\s*\}\})?\s*$' })) {
            $why.Add("CI: Not known. The job $($j.Id) in $($wf.Path) has its own if: condition. On a pull request where it does not run, CI result fails. Remove the condition, or move the job to another workflow.")
        }
        foreach ($filter in @($wf.Read.PullRequestFilters)) {
            $why.Add("CI: Not known. The pull_request trigger in $($wf.Path) has the filter $filter. A pull request outside the filter gets no CI result, and the factory does not merge it. Remove the filter, or $byHand.")
        }
        if ($wf.Read.DefaultsWorkingDirectory) {
            $why.Add("CI: Not known. $($wf.Path) sets a working directory for every run step in its defaults. The CI result job has no checkout, so its step cannot start there. Move that working directory to the defaults of the jobs that use it.")
        }
        if ($why.Count) {
            if ($unclearText) { $why.Add($unclearText) }
            return (& $result 'stop' $wf.Path ($why -join ' ') $null)
        }
        $text = Add-SfCiResultJob -Read $onPr[0].Read
        # The job goes in, and the guard can still refuse each merge: a job, or
        # a file that it calls, has continue-on-error, or the workflow has env
        # at its top level. The owner reads it now, not at the first job. The
        # text with the job in it is what the guard reads, so that text is asked.
        $after = Get-SfCiTargetState -Target $Target -Path $onPr[0].Path -Read (Read-SfWorkflowJobs -Text $text)
        $action = @(if (-not $after.Complete) { $after.Sentence }) + @($unclear | Where-Object { $_.Path -cne $onPr[0].Path } | ForEach-Object { $_.State.Sentence }) -join ' '
        $added = "The bootstrap adds the job CI result to $($onPr[0].Path). It needs every other job."
        return (& $result 'add' $onPr[0].Path "$added $action".TrimEnd() ([pscustomobject]@{ path = $onPr[0].Path; text = $text; change = 'change' }) $(if ($action) { $action } else { $null }))
    }
    $free = @('.github/workflows/ci.yml', '.github/workflows/factory-ci.yml' | Where-Object { @($Target['paths']) -notcontains $_ })
    if (-not $free.Count) {
        return (& $result 'stop' $null "CI: Not known. No workflow runs on pull requests, and the names ci.yml and factory-ci.yml are both taken in .github/workflows. Free one of the names, or write a workflow that runs on pull requests and $byHand. $unclearText".TrimEnd() $null)
    }
    $newPath = $free[0]
    $text = New-SfCiWorkflowText -DefaultBranch $Target['defaultBranch']
    & $result 'new-workflow' $newPath "No workflow runs on pull requests. The bootstrap adds $newPath with the job CI result." ([pscustomobject]@{ path = $newPath; text = $text; change = 'add' }) $unclearText
}

function New-SfBootstrapPlan {
    <#
    .SYNOPSIS
        Plans the bootstrap of one target.
    .DESCRIPTION
        -Target: what the boundary read (repository, defaultBranch,
        hasCommits, paths, files: path -> text, labels, issues,
        openBootstrapPullRequest, bootstrapBranches). -Tools: gh, claudeCode, copilotCli
        (true/false) and copilotCodingAgent (found, not-found, not-known).
        -Owner: acceptUnproven, the to-prove work types the owner sets on
        knowingly; tools, the owner's -Tools choice (claude, copilot, both,
        or none given). -Target may also hold branchProtection (State and
        Reason, from the boundary).

        Returns Stop, StopReasons, Labels, Files (path, text, change: add or
        change), CiResult, Import, PullRequest (branch, base, title, body, or
        null), ControlIssue (Number, Make, Title, Body), YourActions, Notes
        and RoleCheck.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Tools,
        [System.Collections.IDictionary]$Owner = @{},
        # SF-ACTIONS-BOOTSTRAP-1: what Read-SfFactoryModuleSource read from
        # the factory clone. Read only when the GitHub Actions coordinator is
        # on; none, or a failed read, is Not known.
        [AllowNull()][System.Collections.IDictionary]$FactorySource = $null,
        # SF-COPILOT-AGENT-START-BOOTSTRAP-1: the answers of
        # Get-SfCopilotStartEnvironmentState. Read only when the Copilot
        # cloud agent is on; none, or a read that threw, is Not known, and
        # the bootstrap then writes no Copilot start workflow.
        [AllowNull()][System.Collections.IDictionary]$CopilotStart = $null
    )
    $repo = [string]$Target['repository']
    $accept = @($Owner['acceptUnproven'] | Where-Object { $_ })
    $paths = @($Target['paths'])
    $stopReasons = [System.Collections.Generic.List[string]]::new()
    # One entry is one text (one line), or a list of texts (one for each
    # line). ConvertTo-SfPlainAction joins them, so a line break inside a name
    # from GitHub never makes a line (SF-BOOTSTRAP-VOUCH-2).
    $actions = [System.Collections.Generic.List[object]]::new()
    $notes = [System.Collections.Generic.List[string]]::new()
    # NeedsFactorySource: the GitHub Actions coordinator is on, so the
    # caller reads the factory source and plans again (SF-ACTIONS-BOOTSTRAP-1).
    $needsSource = $false
    # NeedsCopilotStart: the Copilot cloud agent is on, so the caller reads
    # the environment factory-copilot-start and plans again
    # (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
    $needsCopilotStart = $false
    $stopped = {
        param($roleCheck)
        [pscustomobject]@{
            Repository = $repo; Stop = $true; StopReasons = $stopReasons.ToArray(); Labels = @(); Files = @(); CiResult = $null
            Import = @(); PullRequest = $null; ControlIssue = $null; YourActions = @($actions | ForEach-Object { ConvertTo-SfPlainAction $_ }); Notes = $notes.ToArray(); RoleCheck = $roleCheck
            NeedsFactorySource = $needsSource; NeedsCopilotStart = $needsCopilotStart
        }
    }
    $toolChoice = [string]$Owner['tools']

    if ($Tools['gh'] -ne $true) {
        $stopReasons.Add('gh is not on PATH. The bootstrap reads and writes GitHub through gh.')
        return (& $stopped $null)
    }
    if ($Target['hasCommits'] -ne $true) {
        $stopReasons.Add("$repo has no commit. The bootstrap opens a pull request, and a pull request needs a commit on the default branch.")
        $actions.Add("Make a first commit on the default branch of $repo, for example a README. Then run the bootstrap again.")
        return (& $stopped $null)
    }
    if ($toolChoice -and $toolChoice -cnotin 'claude', 'copilot', 'both') {
        $stopReasons.Add("The bootstrap does not know the tools '$toolChoice'. Use -Tools claude, copilot or both.")
        return (& $stopped $null)
    }
    $catalog = Get-SfBootstrapCatalog
    $catalogKeys = @($catalog['workTypes'] | ForEach-Object { $_['key'] })
    foreach ($k in $accept) {
        if ($catalogKeys -cnotcontains $k) { $stopReasons.Add("The bootstrap does not know the work type '$k'. The work types it knows: $($catalogKeys -join ', ').") }
    }
    # A not-built work type has no code: no owner can accept it, not even
    # with -AcceptUnproven (SF-INSTALL-NOVICE-1). The stop names the role.
    foreach ($c in @($catalog['workTypes'] | Where-Object { $_['proof'] -eq 'not-built' -and $accept -ccontains $_['key'] })) {
        $roleWords = @(Get-SfRegistryRole | Where-Object { @($c['roles']) -contains $_.Role } | ForEach-Object Words) -join ' and '
        $stopReasons.Add("You accepted the $($c['name']) for $roleWords. It is not built, so no owner can accept it. Remove it from -AcceptUnproven.")
    }
    # Only one coordinator can be on (SF-ACTIONS-BOOTSTRAP-1): the plan does
    # not choose between two the owner named.
    $namedCoordinators = @($catalog['workTypes'] | Where-Object { @($_['roles']) -contains 'coordinator' -and $accept -ccontains $_['key'] })
    if ($namedCoordinators.Count -gt 1) {
        $stopReasons.Add("You accepted $($namedCoordinators.Count) coordinators: $(Join-SfWorkTypeName -Entries $namedCoordinators -Word 'and' -Article). Only one coordinator can be on. Name one in -AcceptUnproven.")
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
    $registryFile = Find-SfTargetPath -Paths $paths -Path $registryPath
    if ($registryFile.OtherCase) {
        $stopReasons.Add($registryFile.OtherCase)
        return (& $stopped $null)
    }
    if ($registryFile.Found) {
        $read = ConvertFrom-SfWorkTypeRegistry -Json ([string]$Target['files'][$registryPath])
        if ($read.Result -ne 'ok') {
            $stopReasons.Add("The registry $registryPath of $repo cannot be read. $($read.Reason)")
            return (& $stopped $null)
        }
        $registry = $read.Registry
        # The target's registry is the owner's: -Tools and -AcceptUnproven
        # change nothing in it, and the owner reads that (SF-ACTIONS-BOOTSTRAP-1).
        if ($toolChoice -or $accept.Count) {
            $notes.Add("$repo has its own $registryPath. The bootstrap does not change it, so -Tools and -AcceptUnproven change nothing in it.")
        }
    }
    else {
        $made = New-SfBootstrapRegistryText -Tools $Tools -Accept $accept -CiRunners $ci.Runners -ToolChoice $toolChoice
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

    # The Copilot start (SF-COPILOT-AGENT-START-BOOTSTRAP-1; design section 7,
    # How the Copilot cloud agent starts): when the Copilot cloud agent is on,
    # the pull request holds the workflow factory-copilot-start.yml, the three
    # scripts of the work type and the module copy, but only when the
    # environment that holds the token is ready. The flags are set before any
    # stop below, so the caller reads what the next plan needs.
    $copilotOn = Test-SfCopilotAgentOn -Registry $registry
    $copilotWorkflowPlan = $null
    $copilotScriptPlan = $null
    $copilotLine = $null
    if ($copilotOn) {
        $needsCopilotStart = $true
        $needsSource = $true
        $copilotDecision = Get-SfCopilotStartEnvironmentDecision -State $CopilotStart -DefaultBranch ([string]$Target['defaultBranch']) -Private $Target['private']
        $copilotWorkflowPlan = Get-SfCopilotStartWorkflowPlan -Target $Target -Decision $copilotDecision
        if ($copilotWorkflowPlan.State -eq 'refused') {
            # The words of the readiness line Copilot start, so the report
            # and Test-SfFactoryReady say the same.
            $copilotLine = Get-SfCopilotStartLine -Registry $registry -State $CopilotStart -DefaultBranch ([string]$Target['defaultBranch']) -Private $Target['private']
        }
        else { $copilotScriptPlan = Get-SfCopilotAgentScriptPlan -Target $Target -Registry $registry -Catalog $catalog }
    }
    # The scripts of every other work type that is on and gets a start record
    # (SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1; design section 13, step 5): from the
    # templates the catalogue names, only at the catalogue's paths, never
    # over a script the target has. The Copilot cloud agent is left out: its
    # scripts keep the gate of the Copilot start above.
    $scriptPlan = Get-SfWorkTypeScriptPlan -Target $Target -Registry $registry -Catalog $catalog -Entries { param($entry) -not (Test-SfCopilotAgentWorkType -Entry $entry) }

    # The GitHub Actions coordinator (SF-ACTIONS-BOOTSTRAP-1, design section
    # 14.5): when it is on in the registry, new or the target's own, the pull
    # request holds its workflow and the module copy it runs.
    $actionsKey = 'github-actions-coordinator'
    $actionsOn = [bool]@($registry['workTypes'] | Where-Object { $_['key'] -ceq $actionsKey -and (Test-SfWorkTypeUsable -Entry $_) }).Count
    $workflowPlan = $null
    $copyPlan = $null
    $mergeWorkflowPlan = $null
    if ($actionsOn) {
        $needsSource = $true
        # The Copilot start workflow runs the same copy when this pull request
        # writes it (its environment is ready), and the sentences name both.
        $copyFor = @('actions'; if ($copilotWorkflowPlan -and $copilotWorkflowPlan.State -ne 'refused') { 'copilot' })
        $copyPlan = Get-SfModuleCopyPlan -Target $Target -Source $FactorySource -For $copyFor
        if ($copyPlan.Stop) {
            $stopReasons.Add($copyPlan.Sentence)
            return (& $stopped $roleCheck)
        }
        # SF-MERGE-WORKFLOW-1 (design section 5, The merge identity): the
        # merge workflow runs the merge command from the same module copy.
        $mergeWorkflowPlan = Get-SfMergeWorkflowPlan -Target $Target
    }
    # The Copilot start workflow runs the module copy too. With the GitHub
    # Actions coordinator off, a copy the plan cannot make does not stop the
    # bootstrap: the pull request then holds no Copilot start file, and Your
    # actions says why (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
    $copilotCopyStop = $null
    if ($copilotWorkflowPlan -and $copilotWorkflowPlan.State -ne 'refused' -and -not $copyPlan) {
        $copyPlan = Get-SfModuleCopyPlan -Target $Target -Source $FactorySource -For 'copilot'
        if ($copyPlan.Stop) {
            $copilotCopyStop = $copyPlan.Sentence
            $copilotCopyWay = if ($copyPlan.State -ceq 'other-case') { 'Then run' } else { 'Correct the factory clone, then run' }
            $copyPlan = $null
            $copilotWorkflowPlan = $null
            $copilotScriptPlan = $null
        }
    }

    # The settings file: the target's own when it has one, else a new one.
    # A version 1 file is moved to version 10 in the pull request, through
    # versions 2, 3, 4, 5, 6, 7, 8 and 9 (SF-INSTALL-NOVICE-1; the moves run in order,
    # ConvertTo-SfSettingsNewestVersion): every reader refuses version 1,
    # and the three new fields of version 2 have values the bootstrap knows.
    # A version 2, 3, 4, 5, 6, 7, 8, 9 or 10 file is the owner's, and the bootstrap
    # never changes it: the reader reads versions 2 to 10, and the update job of
    # design section 15 runs the moves (SF-FACTORY-UPDATE-JOB-1).
    $settingsPath = '.factory/settings.json'
    $settingsFile = Find-SfTargetPath -Paths $paths -Path $settingsPath
    if ($settingsFile.OtherCase) {
        $stopReasons.Add($settingsFile.OtherCase)
        return (& $stopped $roleCheck)
    }
    $newSettings = -not $settingsFile.Found
    $ownerLogin = [string]$Target['ghLogin']
    $proposed = $false
    $settingsChange = 'add'
    $existingDoc = $null
    if (-not $newSettings) {
        $settingsText = [string]$Target['files'][$settingsPath]
        try { $existingDoc = ConvertFrom-Json -InputObject $settingsText -AsHashtable -NoEnumerate -ErrorAction Stop } catch { $existingDoc = $null }
    }
    $isVersion1 = ($existingDoc -is [System.Collections.IDictionary]) -and ($existingDoc['schemaVersion'] -is [long] -or $existingDoc['schemaVersion'] -is [int]) -and $existingDoc['schemaVersion'] -eq 1
    # The control issue: an open issue with the control issue title that the
    # account gh runs as, or an owner of the file, made. The pull request
    # step makes one when a proposed settings file has none (Make).
    $ownerLogins = @($ownerLogin) + @(if ($existingDoc -is [System.Collections.IDictionary]) { @($existingDoc['owners'] | Where-Object { $_ -is [string] }) })
    $foundControl = Find-SfControlIssue -Issues @($Target['issues']) -Logins $ownerLogins
    $trusted = @(if ($ownerLogin) { Get-SfDefaultTrustedSource -ToolChoice $toolChoice -Login $ownerLogin -ActionsHost:$actionsOn })
    if ($newSettings -or $isVersion1) {
        # The owner of a proposed settings file is the account gh runs as.
        # With no account, the file would name nobody, so the bootstrap stops.
        if (-not $ownerLogin) {
            $stopReasons.Add("The bootstrap could not read the account gh runs as. It names that account as the owner in $settingsPath, so it makes no settings file. Run the bootstrap again.")
            return (& $stopped $roleCheck)
        }
        $proposed = $true
    }
    if ($newSettings) {
        $release = @($paths | Where-Object { $_ -match '^\.github/workflows/release[^/]*\.ya?ml$' } | Sort-Object | Select-Object -First 1)
        $releaseWorkflow = if ($release.Count) { $release[0] -replace '^.*/', '' } else { 'release.yml' }
        $settingsText = New-SfBootstrapSettingsText -CiRunners $ci.Runners -ReleaseWorkflow $releaseWorkflow -Owner $ownerLogin -ControlIssue $foundControl -TrustedSources $trusted
    }
    elseif ($isVersion1) {
        $settingsText = ConvertTo-SfSettingsNewestVersion -Text $settingsText -Owner $ownerLogin -ControlIssue $foundControl -TrustedSources $trusted
        $settingsChange = 'change'
    }
    try { $settings = Read-SfTargetSettings -Json $settingsText }
    catch {
        if ($newSettings) { throw "The bootstrap made a settings file its reader refuses: $($_.Exception.Message)" }
        if ($isVersion1) {
            $stopReasons.Add("The settings file $settingsPath of $repo has schema version 1. The bootstrap moves it to version 10, but the reader refuses the result. $($_.Exception.Message)")
        }
        else { $stopReasons.Add("The settings file $settingsPath of $repo cannot be read. $($_.Exception.Message)") }
        return (& $stopped $roleCheck)
    }
    if ($proposed) { $files.Add([pscustomobject]@{ path = $settingsPath; text = $settingsText; change = $settingsChange }) }
    # The coordinator workflow names the owners and the trusted sources of
    # the settings file, so its plan comes after that file (SF-STRANGER-RUNS-1).
    if ($actionsOn) {
        $workflowPlan = Get-SfCoordinatorWorkflowPlan -Target $Target -Ci $ci -Settings $settings -CopyState $copyPlan.State
        if ($workflowPlan.State -eq 'stop') {
            $stopReasons.Add($workflowPlan.Sentence)
            return (& $stopped $roleCheck)
        }
    }

    $entries = @($registry['workTypes'])
    $usable = @($entries | Where-Object { Test-SfWorkTypeUsable -Entry $_ })

    # The backlog README, when the target has no backlog folder.
    # A file that is there with other capital letters gets no second file
    # beside it. Your actions names it (Find-SfTargetPath).
    $otherCase = [System.Collections.Generic.List[string]]::new()
    $backlog = @($paths | Where-Object { $_ -like 'docs/backlog/*' })
    if ($backlog.Count -and -not @($backlog | Where-Object { $_ -clike 'docs/backlog/*' }).Count) {
        $otherCase.Add((Find-SfTargetPath -Paths $backlog -Path ('docs/backlog/' + ([string]$backlog[0]).Substring('docs/backlog/'.Length))).OtherCase)
    }
    if (-not $backlog.Count) {
        $files.Add([pscustomobject]@{ path = 'docs/backlog/README.md'; text = (Get-SfBootstrapTemplateText -Name 'backlog-README.md'); change = 'add' })
    }
    foreach ($a in @(Get-SfAgentFilePlan -Entries $entries)) {
        $there = Find-SfTargetPath -Paths $paths -Path $a.path
        if ($there.OtherCase) { $otherCase.Add($there.OtherCase) }
        elseif (-not $there.Found) { $files.Add([pscustomobject]@{ path = $a.path; text = $a.text; change = 'add' }) }
    }
    if ($ci.File) { $files.Add($ci.File) }
    if ($workflowPlan -and $workflowPlan.File) { $files.Add($workflowPlan.File) }
    if ($copyPlan) { foreach ($f in $copyPlan.Files) { $files.Add($f) } }
    if ($mergeWorkflowPlan -and $mergeWorkflowPlan.File) { $files.Add($mergeWorkflowPlan.File) }
    # SF-DECIDER-WORKFLOW-1: the decider workflow runs the same module copy.
    $deciderWorkflowPlan = Get-SfDeciderWorkflowPlan -Target $Target -Registry $registry -CopyState $(if ($copyPlan) { $copyPlan.State })
    if ($deciderWorkflowPlan.File) { $files.Add($deciderWorkflowPlan.File) }
    if ($copilotWorkflowPlan -and $copilotWorkflowPlan.File) { $files.Add($copilotWorkflowPlan.File) }
    if ($copilotScriptPlan) { foreach ($f in $copilotScriptPlan.Files) { $files.Add($f) } }
    foreach ($f in $scriptPlan.Files) { $files.Add($f) }

    $ownIssues = @($foundControl, $settings.controlIssue, $settings.coordinator.lockIssue | Where-Object { $null -ne $_ } | ForEach-Object { [long]$_ })
    $import = @(Get-SfBacklogImport -Target $Target -ExcludeIssues $ownIssues)
    $workerKeys = @($entries | Where-Object { $_['on'] -eq $true -and @($_['roles']) -contains 'builder' } | ForEach-Object { $_['key'] })
    # -notcontains ignores case: a label the target wrote as Factory:Ready is
    # the same label to the owner, so the bootstrap makes no second one.
    $have = @($Target['labels'] | ForEach-Object { [string]$_ })
    $labels = @(Get-SfFactoryLabel -WorkerKeys $workerKeys | Where-Object { $have -notcontains $_.name })

    # One pull request, never a second one while the first is open.
    $open = $Target['openBootstrapPullRequest']
    $pullRequest = $null
    $branchPlan = Get-SfBootstrapBranchPlan -Repository $repo -DefaultBranch ([string]$Target['defaultBranch']) -Branches $Target['bootstrapBranches']
    $branchInTheWay = (-not $open) -and (-not $branchPlan.Name)
    if ($open) {
        # Two open pull requests can both be merged, and the merge line names
        # one commit only (SF-BOOTSTRAP-BRANCH-REUSE-1).
        $others = @($open['others'] | Where-Object { $_ })
        if ($others.Count) {
            $listed = @(@{ number = $open['number']; branch = $open['branch'] }) + $others | ForEach-Object { "#$($_.number) from $($_.branch)" }
            $stopReasons.Add("More than one bootstrap pull request is open in ${repo}: $($listed -join ', ').")
            $stopReasons.Add('Check them, and close each one that you do not merge. The bootstrap makes nothing while more than one is open.')
            return (& $stopped $roleCheck)
        }
        # The bootstrap vouches only for a pull request it made, unchanged:
        # anyone with write access can open one from a bootstrap branch whose
        # settings name them as a trusted source (security pass).
        $own = Test-SfBootstrapPullRequestOwn -Open $open -Login ([string]$Target['ghLogin']) -DefaultBranch ([string]$Target['defaultBranch']) -Files $files.ToArray()
        if (-not $own.Own) {
            $stopReasons.Add("A pull request from $($open['branch']) is open in ${repo}: #$($open['number']). The bootstrap did not make it, or it changed after the bootstrap made it.")
            foreach ($r in $own.Reasons) { $stopReasons.Add($r) }
            $stopReasons.Add('Check that pull request before any merge. The bootstrap makes nothing while it is open.')
            return (& $stopped $roleCheck)
        }
    }
    if ($open -or $branchInTheWay) {
        $files.Clear()
    }

    # Your actions (design section 13, step 6).
    # SF-WORKER-ADMIN-TOKEN-1: this App is the merge GitHub App of
    # docs/owner-actions.md, action 14. While a PC worker uses an account
    # with admin rights, it can change the ruleset or read the App's key, so
    # the step waits for the readiness line Worker admin rights.
    $actions.Add(@(
            "Make the factory's GitHub App, or use the one you have, and install it on $repo only."
            "Do not start this step yet. It waits until no PC worker uses an account with admin rights on $repo."
            "Run Test-SfFactoryReady -Repository $repo. Start this step only when its line Worker admin rights is Passed."
            "The factory's docs/owner-actions.md, action 14, gives the steps."
            'To make it: select your profile picture, then Settings, Developer settings, GitHub Apps, New GitHub App.'
            'Give it a name and a homepage URL. Clear Active under Webhook.'
            'Repository permissions: Contents: Read and write. Pull requests: Read and write. Metadata: Read-only.'
            'Issues: Read and write is to prove. The App probe measures whether labels need it.'
            "To install it: open the App, select Install App, then Only select repositories, then $repo."
            'The bootstrap cannot read whether the App is installed. The factory does not merge until it is.'
        ))
    foreach ($sentence in $otherCase) { $actions.Add($sentence) }
    # The needs come from the catalogue; an entry of the target's own
    # registry that the catalogue does not have has no need here.
    $catalogNeed = @{}
    foreach ($c in @($catalog['workTypes'])) { $catalogNeed[[string]$c['key']] = [string]$c['needs'] }
    if (@($entries | Where-Object { $_['on'] -eq $true -and $catalogNeed[[string]$_['key']] -eq 'claude' }).Count) {
        $actions.Add("Install the Claude GitHub App on ${repo}: run /install-github-app in Claude Code, or open https://github.com/apps/claude. Approve the connection of the factory's routines to GitHub. These steps are to prove.")
    }
    $pcTypes = @($entries | Where-Object { $_['on'] -eq $true -and $_['runsOn'] -eq 'pc' })
    if ($pcTypes.Count) {
        $actions.Add("Confirm the PC work types: $(Join-SfWorkTypeName -Entries $pcTypes -Word 'and'). The PC that ran the bootstrap is not always the builder PC. If it is not, set them off in $registryPath.")
        # The PC task starts the workers of every PC work type (design
        # section 7, the owner's PC; SF-WORKER-START-PC-1).
        $pcNeeds = [string[]]@($pcTypes | ForEach-Object { $catalogNeed[[string]$_['key']] } | Where-Object { $_ })
        $actions.Add(@((Get-SfPcWorkerTaskAction -Repository $repo -Needs $pcNeeds) -split "`n"))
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
        'present-incomplete' { $actions.Add("$($ci.Sentence) Change the workflow by hand. The bootstrap does not change it.") }
        'present-not-known' { $actions.Add("$($ci.Sentence) Change the workflow by hand. The bootstrap does not change it.") }
        'add' { if ($ci.Action) { $actions.Add($ci.Action) } }
        'several-workflows' { $actions.Add("$($ci.Sentence) In one workflow, add the job that the section The CI result job of the factory's docs/agent-guide.md shows. The guard accepts no other.") }
        'not-known' { $actions.Add("$($ci.Sentence) Then add the job that the section The CI result job of the factory's docs/agent-guide.md shows. The guard accepts no other.") }
        'new-workflow' { $actions.Add("The new workflow $($ci.Workflow) checks only the factory files. Add the tests of $repo as jobs in it. CI result must need each one."); if ($ci.Action) { $actions.Add($ci.Action) } }
    }
    if ($newSettings) {
        if ($releaseWorkflow -eq 'release.yml' -and -not $release.Count) { $actions.Add("$repo has no release workflow. Write its name in $settingsPath before the first release.") }
        # The spend limits name Azure, the Claude API, paid reviews, routine
        # runs and paid tests. None covers GitHub Actions minutes, which the
        # CI workflow uses, and the coordinator workflow when it is on
        # (SF-ACTIONS-BOOTSTRAP-1 review; SF-ACTIONS-SPEND-1).
        $actions.Add("Check the settings in ${settingsPath}: every spend limit is 0, also the routine runs an hour. The owner presses merge. The risky paths are .github and .factory.")
        $actions.Add('The spend limits do not cover GitHub Actions minutes. The CI workflow uses them on each pull request and each push to main.')
    }
    # SF-REVIEWER-SOURCE-MATCH-1: does the place of each reviewer that is on
    # match its trusted source? The rule of the readiness line Reviewer source.
    $sourceMatch = Get-SfReviewerSourceMatch -Registry $registry -Settings $settings
    if (@($settings.trustedSources).Count -eq 0) {
        $actions.Add("Add the trusted sources to $settingsPath after the GitHub App is installed. Until then, no comment counts as the coordinator's or a reviewer's.")
    }
    elseif ($proposed -and -not $branchInTheWay -and $trusted.Count -and @($settings.trustedSources).Count -eq $trusted.Count) {
        $wrote = [System.Collections.Generic.List[string]]::new()
        if ($actionsOn) { $wrote.Add("The bootstrap wrote $(Get-SfActionsHostLogin) through the GitHub App $(Get-SfActionsHostApp) for the coordinator.") }
        if (@($trusted | Where-Object { $_['performedViaGitHubApp'] -eq 'claude' }).Count) {
            $who = if ($actionsOn) { 'It wrote' } else { 'The bootstrap wrote' }
            $for = if ($actionsOn) { 'the reviewer and the security reviewer' } else { 'the coordinator, the reviewer and the security reviewer' }
            $wrote.Add("$who $ownerLogin through the Claude GitHub App for $for. It wrote $ownerLogin with no GitHub App for the layer-2 scan record.")
        }
        $actions.Add("Check the trusted sources in ${settingsPath}. " + ($wrote -join ' '))
    }
    if (@($settings.trustedSources).Count) {
        # SF-ACTIONS-BOOTSTRAP-1: a -Tools copilot file names the coordinator
        # only, because no Copilot reviewer source is measured.
        # SF-VERDICT-SOURCE-1 review: one GitHub App serves the reviewer and
        # the security reviewer (design section 5, One identity for each
        # role), so the line names both kinds.
        if (-not @($settings.trustedSources | Where-Object { $_.kind -eq 'reviewer' }).Count) {
            $actions.Add((@(
                        "Add trusted sources for the reviewer and the security reviewer to $settingsPath. Until then, no comment counts as a review or a security pass."
                        'Use one GitHub App for both, with its login and its GitHub App name.'
                        'If the factory merges by itself, do not use your own login: builders post as it.'
                    ) -join ' '))
        }
        # SF-VERDICT-SOURCE-1: a reviewer or security reviewer source on an
        # account that a builder, the coordinator or the decider uses works
        # while the owner presses merge; the guard refuses it when the factory
        # merges by itself (the decider: SF-DECIDER-SOURCE-1).
        $otherRoles = @(Get-SfOtherRoleLogin -Settings $settings)
        $sharedLogins = @(@($settings.trustedSources | Where-Object { $_['kind'] -cin 'reviewer', 'securityReviewer' -and $otherRoles -contains [string]$_['login'] }) |
                ForEach-Object { [string]$_['login'] } | Sort-Object -Unique)
        if ($sharedLogins.Count) {
            $now = if ($settings.factoryMergesByItself -eq $true) { 'The factory merges by itself, so the guard refuses their verdicts.' }
            elseif (@($sourceMatch.Items | Where-Object Result -CNE 'match').Count) { 'While you press merge, the guard does not refuse that account.' }
            else { 'While you press merge, this works.' }
            $actions.Add((@(
                        "The reviewer and the security reviewer post as $($sharedLogins -join ' and '), which a builder, the coordinator or the decider also uses. $now"
                        'Before you let the factory merge by itself, make one GitHub App for the reviewer and the security reviewer.'
                        "Put its login and its GitHub App name in both sources. The factory's docs/owner-actions.md, action 11, gives the steps."
                    ) -join ' '))
        }
        # SF-FAIL-BEFORE-PASS-AFTER-1, review round 1: with the test record
        # check on, the test record source is held to the same rule.
        if (Test-SfTestRecordOn -Settings $settings) {
            $sharedTest = @(@($settings.trustedSources | Where-Object { $_['kind'] -ceq 'testRecord' -and $otherRoles -contains [string]$_['login'] }) |
                    ForEach-Object { [string]$_['login'] } | Sort-Object -Unique)
            if ($sharedTest.Count) {
                $now = if ($settings.factoryMergesByItself -eq $true) { 'The factory merges by itself, so the guard refuses its test records.' } else { 'While you press merge, this works.' }
                $actions.Add("The test record source posts as $($sharedTest -join ' and '), which a builder, the coordinator or the decider also uses. $now Before you let the factory merge by itself, give the part that writes the test record a GitHub App of its own.")
            }
        }
        if ($actionsOn -and -not @($settings.trustedSources | Where-Object { $_.kind -eq 'coordinator' -and $_.login -ceq (Get-SfActionsHostLogin) -and $_.performedViaGitHubApp -ceq (Get-SfActionsHostApp) }).Count) {
            $actions.Add("Add $(Get-SfActionsHostLogin) through the GitHub App $(Get-SfActionsHostApp) as the coordinator's trusted source in $settingsPath. Until then, no comment of the GitHub Actions coordinator counts as its own.")
        }
    }
    # With no reviewer source at all, a line above says it for both kinds.
    $noReviewerSource = -not @($settings.trustedSources | Where-Object { $_.kind -eq 'reviewer' }).Count
    foreach ($s in @(Get-SfReviewerSourceSentence -Match $sourceMatch -SkipNoSource:$noReviewerSource)) { $actions.Add($s) }
    # SF-DECIDER-SOURCE-1 (design section 5, The decider's identity): the
    # bootstrap writes no decider source, because the decider needs a GitHub
    # App of its own that only the owner can make. Your actions says when
    # the settings file has none, and when a decider source posts as an
    # account that another role uses: the reader's own rule
    # (Get-SfDeciderRefusedLogin), so the words and the coordinator agree.
    $deciderGo = "Make a decider GitHub App of its own. The factory's docs/owner-actions.md, action 16, gives the steps."
    $deciderLogins = @(@($settings.trustedSources) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'decider' } | ForEach-Object { [string]$_['login'] } | Select-Object -Unique)
    if (-not $deciderLogins.Count) {
        $actions.Add("$settingsPath has no trusted source for the decider. No comment counts as an answer of the decider. Each new job waits for you, also when all its job facts are on labels. $deciderGo")
    }
    else {
        $deciderRefused = @(Get-SfDeciderRefusedLogin -TrustedSources @($settings.trustedSources) -Owners @($settings.owners))
        $deciderShared = @($deciderLogins | Where-Object { $deciderRefused -contains $_ })
        if ($deciderShared.Count) {
            $them = if ($deciderShared.Count -gt 1) { 'them' } else { 'it' }
            $actions.Add("The decider source posts as $($deciderShared -join ' and '), which another role of the factory also uses. The coordinator counts no answer from $them. $deciderGo")
        }
    }
    if ($actionsOn) {
        # SF-ACTIONS-HOST-IDENTITY-1 stays visible to the owner (design
        # section 14.5, The coordinator's identity on this host).
        # Plain sentences of 20 words or fewer (SF-ACTIONS-BOOTSTRAP-1
        # review): the risk, then what the owner does before builders work.
        $actions.Add((@(
                    "The coordinator trusts comments from $(Get-SfActionsHostLogin)."
                    "Any workflow in $repo can write as that account, also a workflow that a builder adds."
                    "Before a builder starts in $repo, stop builders from pushing workflow files."
                    'If you cannot, start no builder in this repository until the factory closes this risk (SF-ACTIONS-HOST-IDENTITY-1).'
                ) -join ' '))
        # GitHub Actions minutes (design section 14.5, Cost). The workflow
        # has no schedule: the hourly backstop is the owner's choice.
        # A workflow that is held back has no lines to add a schedule to.
        if ($workflowPlan.State -cne 'held') {
            $actions.Add(@(
                        'The GitHub Actions coordinator runs on GitHub events, and each run uses GitHub Actions minutes.'
                        'In a private repository, these minutes count against the minutes that your GitHub plan includes.'
                        "The coordinator workflow has no hourly backstop. To add one, put these lines under on: in $(Get-SfCoordinatorWorkflowPath):"
                        ((Get-SfCoordinatorScheduleText).TrimEnd("`n") -split "`n")
                        'The backstop starts about 720 short runs each month.'
                    ))
        }
        switch ($workflowPlan.State) {
            'differs' { $actions.Add($workflowPlan.Sentence) }
            'held' { $actions.Add($workflowPlan.Sentence) }
        }
        # The merge workflow merges nothing until the owner gives it the
        # merge GitHub App and chooses it in the settings file (design
        # section 5, The merge identity; SF-MERGE-WORKFLOW-1).
        $actions.Add((@(
                    "The bootstrap adds the merge workflow $(Get-SfMergeWorkflowPath). It holds the token of the merge GitHub App."
                    'It merges nothing until you do action 14 of the factory''s docs/owner-actions.md.'
                    'Then set factoryMergesByItself to true in .factory/settings.json.'
                    'Then set mergeCall to merge-workflow, with schemaVersion 10.'
                ) -join ' '))
        switch ($mergeWorkflowPlan.State) {
            'differs' { $actions.Add($mergeWorkflowPlan.Sentence) }
        }
    }
    if ($deciderWorkflowPlan.Sentence) { $actions.Add($deciderWorkflowPlan.Sentence) }
    # The module copy: for the GitHub Actions coordinator, the Copilot start
    # workflow, or both (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
    if ($copyPlan) {
        switch ($copyPlan.State) {
            'add' { $notes.Add($copyPlan.Sentence) }
            'update' { $notes.Add($copyPlan.Sentence) }
            'not-older' { $actions.Add($copyPlan.Sentence) }
            'changed' { $actions.Add($copyPlan.Sentence) }
            'not-known' { $actions.Add($copyPlan.Sentence) }
        }
    }
    # The Copilot start (SF-COPILOT-AGENT-START-BOOTSTRAP-1). The owner makes
    # the token and puts it in the environment secret. The factory never asks
    # for the token and never reads it.
    if ($copilotLine) {
        # Each reason of a failed read starts with "Not known:", and the
        # line says Not known once.
        $copilotDetail = ([string]$copilotLine.Detail) -creplace '^Not known: ', ''
        $actions.Add("Copilot start: $($copilotLine.Result). $copilotDetail")
        if ($copilotLine.Result -ceq 'Not known') {
            $actions.Add("Until the Copilot start is known, the bootstrap does not write $(Get-SfCopilotStartWorkflowPath). Run the bootstrap again.")
        }
        $actions.Add(@((Get-SfCopilotStartTokenAction -Repository $repo -DefaultBranch (ConvertTo-SfPlainText ([string]$Target['defaultBranch']))) -split "`n"))
    }
    elseif ($copilotCopyStop) {
        # The environment is ready, so the readiness line Copilot start says
        # Passed: this line says only what failed, the module copy, and what
        # the owner does (SF-COPILOT-AGENT-START-BOOTSTRAP-1 review).
        $actions.Add("$copilotCopyStop The bootstrap does not write $(Get-SfCopilotStartWorkflowPath) and the scripts of the Copilot cloud agent. $copilotCopyWay the bootstrap again.")
    }
    elseif ($copilotWorkflowPlan) {
        switch ($copilotWorkflowPlan.State) {
            'add' { $notes.Add("The environment $(Get-SfCopilotStartEnvironmentName) is ready. The pull request adds $(Get-SfCopilotStartWorkflowPath) and the scripts of the Copilot cloud agent.") }
            'differs' { $actions.Add($copilotWorkflowPlan.Sentence) }
        }
        foreach ($s in @($copilotScriptPlan.Sentences)) { $actions.Add($s) }
    }
    $usableCoordinators = @($usable | Where-Object { @($_['roles']) -contains 'coordinator' })
    if ($usableCoordinators.Count -gt 1) {
        $actions.Add("More than one coordinator is on in ${registryPath}: $(Join-SfWorkTypeName -Entries $usableCoordinators -Word 'and'). A coordinator run does nothing while two are on. Set one off.")
    }
    # SF-WORKTYPE-SCRIPTS-1 (design section 7, How a worker starts): the
    # owner reads which work types cannot start, from the same check as
    # Test-SfFactoryReady, on the files of the default branch and the scripts
    # of the bootstrap pull request (SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1). An own
    # open bootstrap pull request holds exactly the planned files
    # (Test-SfBootstrapPullRequestOwn), so its scripts count. A branch in
    # the way holds no pull request, so then no planned script counts.
    # A script the target has with another text gets its own line first.
    foreach ($s in @($scriptPlan.Sentences)) { $actions.Add($s) }
    $plannedScripts = @(if (-not $branchInTheWay) { @(@(if ($copilotScriptPlan) { $copilotScriptPlan.Files }) + @($scriptPlan.Files)) | ForEach-Object { [string]$_.path } })
    $scriptProblems = @(Get-SfWorkTypeScriptProblem -Registry $registry -Paths ([string[]]@(@($Target['paths'] | ForEach-Object { [string]$_ }) + $plannedScripts)))
    if ($scriptProblems.Count) {
        # SF-WORKTYPE-STARTER-SET-1: the owner reads why the bootstrap did not
        # write a missing script: the factory has no template of it at the
        # catalogue's path (the Claude reviewers on the PC, SF-REVIEWER-RULES-CHECKOUT-1).
        $noTemplate = [System.Collections.Generic.List[object]]::new()
        foreach ($problem in @($scriptProblems | Where-Object { $_.Problem -ceq 'missing' })) {
            if (@($noTemplate | Where-Object { $_['key'] -ceq $problem.WorkType }).Count) { continue }
            $known = @(@($catalog['workTypes']) | Where-Object { [string]$_['key'] -ceq $problem.WorkType })
            if (-not $known.Count -or [string]$known[0]['scripts'][$problem.Script] -cne $problem.Path) { continue }
            $template = Get-SfWorkTypeScriptTemplateName -Path $problem.Path
            if ($template -and -not (Test-SfBootstrapTemplate -Name $template)) { $noTemplate.Add(@{ key = $problem.WorkType; name = $problem.Name }) }
        }
        $why = if ($noTemplate.Count) { " The factory has no script templates for $(Join-SfWorkTypeName -Entries $noTemplate.ToArray() -Word 'and' -Article) yet. The bootstrap cannot write these scripts." } else { '' }
        $actions.Add('The target and the bootstrap pull request do not hold these scripts. ' + (@(Get-SfWorkTypeScriptSentence -Problems $scriptProblems) -join ' ') + $why + (Get-SfWorkTypeScriptCaseSentence -Problems $scriptProblems -Paths $Target['paths']) + (Get-SfWorkTypeScriptEnding -Problems $scriptProblems))
    }
    if ($proposed) {
        $actions.Add("Write the version the factory works on as versionInWork in $settingsPath, such as 1.2.0. While it is null, only items with no version merge.")
    }
    if ($isVersion1) {
        # Say which pull request moves it: none while the branch is in the way.
        $mover = if ($open) { "The bootstrap pull request #$($open['number'])" } elseif ($branchInTheWay) { 'The next bootstrap pull request' } else { 'The pull request' }
        $notes.Add("The settings file $settingsPath has schema version 1. $mover moves it to version 10. The owner is $ownerLogin, and no version is in work.")
    }

    # The control issue (SF-INSTALL-NOVICE-1): the pull request step makes
    # it when a proposed settings file names none, so the owner edits no
    # number by hand. A version 2 file the owner keeps is never changed.
    $controlTitle = Get-SfControlIssueTitle
    $makeControl = $proposed -and ($null -eq $settings.controlIssue) -and -not ($open -or $branchInTheWay)
    # A proposed settings file that waits for the branch to go: the next
    # pull request makes the control issue, so the owner makes none by hand.
    $controlLater = $proposed -and ($null -eq $settings.controlIssue) -and $branchInTheWay
    if ($null -eq $settings.controlIssue -and -not $makeControl -and -not $controlLater) {
        if ($null -ne $foundControl) {
            $actions.Add("Write $foundControl as controlIssue in $settingsPath. Issue #$foundControl, '$controlTitle', is the control issue. Until then, the guard refuses every merge.")
        }
        else {
            $actions.Add("Make one issue for the labels factory:paused and factory:release-stop, and write its number as controlIssue in $settingsPath. It can be the lock issue. Until then, the guard refuses every merge.")
        }
    }
    $actions.Add((Get-SfBranchProtectionAction -Branch ([string]$Target['defaultBranch']) -Protection $Target['branchProtection']))
    # SF-STRANGER-RUNS-1 (design section 13, The comment limit).
    $limitAction = Get-SfCommentLimitAction -Repository $repo -Private $Target['private']
    if ($limitAction) { $actions.Add($limitAction) }
    foreach ($c in @($usable | Where-Object { @($_['roles']) -contains 'coordinator' })) {
        if ($c['key'] -cin 'routines-coordinator', 'azure-functions-coordinator') {
            foreach ($problem in @(Get-SfCoordinatorSettingsProblem -Settings $settings -Coordinator $c['key'])) { $actions.Add("$problem Add it to $settingsPath.") }
        }
    }
    if ($open) {
        $actions.Add((Get-SfBootstrapMergeAction -Repository $repo -Number $open['number'] -Commit ([string]$open['headCommit'])))
    }
    elseif ($branchInTheWay) {
        foreach ($line in $branchPlan.Actions) { $actions.Add($line) }
    }
    elseif ($files.Count) {
        $actions.Add((Get-SfBootstrapMergeAction -Repository $repo))
        if ($branchPlan.Note) { $notes.Add($branchPlan.Note) }
        $controlLines = @(if ($makeControl) { "The bootstrap made the issue '$controlTitle' for the labels factory:paused and factory:release-stop. Its number is controlIssue in $settingsPath."; '' })
        $fileLines = @(Get-SfBootstrapFileLine -Files $files.ToArray() | ForEach-Object { "- $(ConvertTo-SfPlainText $_)" })
        $body = @(
            @(
                'The Software Factory bootstrap made this pull request. It writes only factory files and the CI result job. It changes no other file.'
                ''
                '## Files'
                $fileLines
                ''
            ) + $controlLines + @(
                '## Your actions'
                ($actions | ForEach-Object { '- ' + ((ConvertTo-SfPlainAction $_) -replace "`n", ' ') })
            )
        ) -join "`n"
        $pullRequest = [pscustomobject]@{ branch = $branchPlan.Name; base = [string]$Target['defaultBranch']; title = 'Put the Software Factory into this repository'; body = $body }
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
        ControlIssue = [pscustomobject]@{ Number = $(if ($null -ne $settings.controlIssue) { [long]$settings.controlIssue } else { $foundControl }); Make = [bool]($makeControl -and $pullRequest); Later = [bool]$controlLater; Title = $controlTitle; Body = (Get-SfControlIssueBody) }
        YourActions = @($actions | ForEach-Object { ConvertTo-SfPlainAction $_ })
        Notes       = $notes.ToArray()
        RoleCheck   = $roleCheck
        NeedsFactorySource = $needsSource
        NeedsCopilotStart = $needsCopilotStart
    }
}

function New-SfBootstrapStop {
    <# A plan that stops before anything was read, with one reason: it makes nothing. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Reason)
    [pscustomobject]@{
        Repository = $Repository; Stop = $true; StopReasons = @($Reason); Labels = @(); Files = @(); CiResult = $null
        Import = @(); PullRequest = $null; ControlIssue = $null; YourActions = @(); Notes = @(); RoleCheck = $null
    }
}

function Get-SfBootstrapBranchName {
    <#
        THE LIST of the branch names the bootstrap may use, in the order it
        takes them (SF-BOOTSTRAP-BRANCH-REUSE-1): factory/bootstrap, then
        factory/bootstrap-2 to factory/bootstrap-9. The list is fixed: two
        runs at one time take the same name, and GitHub refuses to make a
        branch that is there, so only one of them opens a pull request. That
        holds only while no bootstrap branch is deleted between the reads of
        the two runs. After such a deletion they can take two names and open
        two pull requests. The next run finds both and stops.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    'factory/bootstrap'
    foreach ($n in 2..9) { "factory/bootstrap-$n" }
}

function Get-SfBootstrapBranchHistory {
    <#
        in-default, not-in-default or not-known: whether the default branch
        holds the head commit of a bootstrap branch. -Compare is GitHub's
        compare with the branch head as the base and the head commit of the
        default branch as the head. The two facts it gives must agree: the
        status (ahead or identical, against behind or diverged) and the merge
        base, which is the branch head only when the default branch holds it
        (the guard's rule for "main is merged in"). Anything else is
        not-known. The status words and merge_base_commit are in GitHub's
        OpenAPI description (github/rest-api-description at commit 969698b,
        "Compare two commits", read 2026-12-24).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$BranchHead, [Parameter(Mandatory)][AllowNull()][object]$Compare)
    $mergeBase = Get-SfMergeProofValue -Object $Compare -Keys 'merge_base_commit', 'sha'
    if (-not (Test-SfCommitId $BranchHead) -or -not (Test-SfCommitId $mergeBase)) { return 'not-known' }
    $status = Get-SfMergeProofValue -Object $Compare -Keys 'status'
    $isBase = $mergeBase -ceq $BranchHead
    if ($isBase -and $status -cin 'ahead', 'identical') { return 'in-default' }
    if (-not $isBase -and $status -cin 'behind', 'diverged') { return 'not-in-default' }
    'not-known'
}

function Get-SfBootstrapBranchPlan {
    <#
        The branch for the next bootstrap pull request, from the branches
        that are there (bootstrapBranches of Read-SfBootstrapTarget): Name
        (the first free name, or $null when none may be used), Actions (what
        the owner does when Name is $null) and Note (why the name is not the
        first one). One branch whose commit is not in the default branch, or
        not known to be, stops every name: it can be the work of a run that
        stopped, and a second branch would be a second bootstrap
        (SF-BOOTSTRAP-BRANCH-REUSE-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$DefaultBranch,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Branches
    )
    $actions = @(foreach ($b in $Branches) {
            if ($b['history'] -ceq 'in-default') { continue }
            if ($b['history'] -ceq 'not-in-default') {
                @(
                    "The branch $($b['name']) is in $Repository, with no open pull request. $DefaultBranch does not have its commit $($b['commit'])."
                    'A squash merge or a rebase merge of its pull request can leave the branch like this.'
                    'If its pull request is not merged, look at the commit first. The commit can be lost when you delete the branch.'
                    'Delete the branch, then run the bootstrap again. The bootstrap does not write over it.'
                ) -join ' '
                continue
            }
            @(
                "Not known: the branch $($b['name']) is in $Repository, and the bootstrap could not read if $DefaultBranch has its commit."
                [string]$b['reason']
                'Run the bootstrap again. It opens no pull request while this is not known.'
                'If the answer stays the same, look at the commits of the branch. Delete the branch when you do not need them.'
            ) -join ' '
        })
    if ($actions.Count) { return [pscustomobject]@{ Name = $null; Actions = $actions; Note = $null } }
    $names = @(Get-SfBootstrapBranchName)
    $taken = @($Branches | ForEach-Object { [string]$_['name'] })
    $free = @($names | Where-Object { $taken -cnotcontains $_ })
    # The commit that was read, not the branch: a push can come after the read.
    $merged = "$DefaultBranch has these commits: $(@($Branches | ForEach-Object { "$($_['commit']) of $($_['name'])" }) -join ', '). Delete one of these branches only while GitHub shows that commit as its head."
    if (-not $free.Count) {
        $full = "Every branch name of the bootstrap is in $Repository, from $($names[0]) to $($names[-1]). $merged Then run the bootstrap again."
        return [pscustomobject]@{ Name = $null; Actions = @($full); Note = $null }
    }
    $note = if ($taken.Count) { "The new pull request comes from the branch $($free[0]). $merged" } else { $null }
    [pscustomobject]@{ Name = $free[0]; Actions = @(); Note = $note }
}

function Get-SfBootstrapMergeAction {
    <#
        The Your actions line that asks for the merge of the bootstrap pull
        request (SF-BOOTSTRAP-VOUCH-2). With a full commit id it names the
        commit the bootstrap checked, or made (-Made: this run opened the pull
        request), so a later push does not get the owner's merge. With no full
        id it names none: a plan has made no commit yet. gh pr view --help
        (gh 2.89.0) lists the field headRefOid.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository, [AllowNull()][object]$Number = $null, [AllowEmptyString()][string]$Commit = '', [switch]$Made)
    if (-not (Test-SfCommitId $Commit)) {
        return 'Merge the bootstrap pull request. Nothing starts until it is merged. The report of the run that opens it names the commit to merge.'
    }
    @(
        "Merge the bootstrap pull request #$Number only when GitHub shows the commit $Commit as its head."
        if ($Made) { 'The bootstrap made that commit.' } else { 'The bootstrap checked that commit.' }
        'Compare the full commit id. If GitHub shows another commit, do not merge. Run the bootstrap again.'
        'Nothing starts until it is merged.'
        if (-not $Made) { 'The bootstrap opens no second pull request.' }
        "To see the head, run: gh pr view $Number --repo $Repository --json headRefOid"
    ) -join ' '
}

function ConvertTo-SfPlainText {
    <#
        One line of text that can hold a name from GitHub (a path, a title, a
        label, a login, an error), safe to print: a line break or a tab
        becomes one space, and every other control and format character goes
        out (SF-BOOTSTRAP-VOUCH-2). \p{Cf} does not match a character above
        U+FFFF, which .NET holds as two chars, so each pair is looked up.
        It is for text that a person reads, never for a value that is compared
        or written as a file.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $Text -replace '[\t\r\n\f\v\u0085\u2028\u2029]+', ' ' -replace '[\p{Cc}\p{Cf}]', '' -replace '[\uD800-\uDBFF][\uDC00-\uDFFF]', {
        if ([System.Globalization.CharUnicodeInfo]::GetUnicodeCategory([char]::ConvertToUtf32($_.Value, 0)) -eq [System.Globalization.UnicodeCategory]::Format) { '' } else { $_.Value }
    }
}

function ConvertTo-SfPlainAction {
    <# One entry of Your actions as text: each of its lines goes through ConvertTo-SfPlainText. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$Action)
    @(@($Action) | ForEach-Object { ConvertTo-SfPlainText ([string]$_) }) -join "`n"
}

function ConvertTo-SfPlainTitle {
    <#
        A title from an issue or a backlog file as plain text
        (ConvertTo-SfPlainText), with no space at its ends, so text anybody
        can write cannot change the terminal or the report (security pass).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    (ConvertTo-SfPlainText $Text).Trim()
}

function Test-SfBootstrapPullRequestOwn {
    <#
    .SYNOPSIS
        Says whether an open pull request from a bootstrap branch is the one
        the bootstrap made, unchanged.
    .DESCRIPTION
        Own only when all hold: its author is the account gh runs as
        (-Login); it merges into the default branch (-DefaultBranch); it has
        exactly one commit, headCommit, whose one parent is
        in the default branch's history; and the files of that commit are
        exactly the planned paths, each added or modified, with exactly the
        planned text. A fact that could not be read is not a match, and
        without headCommit the facts belong to no known commit
        (SF-BOOTSTRAP-VOUCH-2). Returns Own and Reasons (a plain sentence for
        each failed check). A commit that fails gets no check of its files.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Open,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Login,
        [Parameter(Mandatory)][AllowEmptyString()][string]$DefaultBranch,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Files
    )
    $reasons = [System.Collections.Generic.List[string]]::new()
    $author = [string]$Open['author']
    if (-not $Login -or -not $author -or $author -ne $Login) {
        $reasons.Add("Its author is $(if ($author) { $author } else { 'not known' }), not the account gh runs as ($(if ($Login) { $Login } else { 'not known' })).")
    }
    $into = [string]$Open['base']
    if (-not $into) { $reasons.Add('The branch it merges into is Not known. GitHub did not give it.') }
    elseif (-not $DefaultBranch) { $reasons.Add('The default branch is Not known, so the branch it merges into cannot be checked.') }
    elseif (-not [string]::Equals($into, $DefaultBranch, [System.StringComparison]::Ordinal)) { $reasons.Add("It merges into the branch $into, not into the default branch $DefaultBranch.") }
    if ($Open['commitCount'] -ne 1) { $reasons.Add("It has $(if ($null -ne $Open['commitCount']) { $Open['commitCount'] } else { 'a count that is not known of' }) commits, not one.") }
    elseif (-not (Test-SfCommitId $Open['headCommit'])) { $reasons.Add('The commit to check is Not known. A push can have changed the pull request during the read. Run the bootstrap again.') }
    elseif ($Open['parentInDefault'] -ne $true) { $reasons.Add('Its commit does not start from a commit of the default branch.') }
    elseif ($null -eq $Open['files']) { $reasons.Add('Its files could not be read.') }
    else {
        $prFiles = $Open['files']
        # Paths keep their case: Git holds two paths that differ only in
        # case as two files. get_Keys(), not .Keys: PowerShell reads .Keys as
        # the entry of a file named Keys.
        $byPath = [hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($pf in @($prFiles)) { $byPath[[string]$pf['path']] = $pf }
        $planned = [hashtable]::new([System.StringComparer]::Ordinal)
        $deleted = [hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($f in $Files) {
            $planned[[string]$f.path] = [string]$f.text
            # SF-ACTIONS-BOOTSTRAP-1: an update of the module copy removes
            # the files the newer factory commit no longer has.
            if ($f.change -eq 'delete') { $deleted[[string]$f.path] = $true }
        }
        $extra = @($byPath.get_Keys() | Where-Object { -not $planned.ContainsKey($_) } | Sort-Object)
        $missing = @($planned.get_Keys() | Where-Object { -not $byPath.ContainsKey($_) } | Sort-Object)
        if ($extra.Count) { $reasons.Add("It changes files the bootstrap did not plan: $($extra -join ', ').") }
        if ($missing.Count) { $reasons.Add("It lacks files the bootstrap plans: $($missing -join ', ').") }
        foreach ($path in @($planned.get_Keys() | Where-Object { $byPath.ContainsKey($_) } | Sort-Object)) {
            $pf = $byPath[$path]
            if ($deleted.ContainsKey($path)) {
                if ($pf['status'] -cne 'removed') { $reasons.Add("It keeps $path, which the bootstrap plans to remove.") }
                continue
            }
            # Not -cne: PowerShell's text compare skips characters such as a
            # zero-width joiner or an escape, so a changed text would pass.
            if ($pf['status'] -notin 'added', 'modified' -or $null -eq $pf['text'] -or -not [string]::Equals([string]$pf['text'], $planned[$path], [System.StringComparison]::Ordinal)) {
                $reasons.Add("The text of $path in it is not the text the bootstrap plans.")
            }
        }
    }
    [pscustomobject]@{ Own = ($reasons.Count -eq 0); Reasons = $reasons.ToArray() }
}