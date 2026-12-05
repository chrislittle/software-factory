# What GitHub's answer to "get branch protection" means (SF-INSTALL-NOVICE-1).
# Pure: the boundary (Get-SfBranchProtectionState) reads the answer; this
# file says what it means.
#
# Measured 2026-11-29 on the three private sandbox repositories of a GitHub
# Free account: GET repos/<o>/<r>/branches/main/protection answers HTTP 403
# with the message "Upgrade to GitHub Pro or make this repository public to
# enable this feature." The plans page lists protected branches for private
# repositories under GitHub Pro and Team, not Free
# (https://docs.github.com/en/get-started/learning-about-github/githubs-plans,
# read 2026-11-29 by SF-ARCH-REVIEW-1).
# Not measured: the answer for a branch with no rule on a plan that allows
# rules. The code reads HTTP 404 with the message "Branch not protected" as
# not protected; any other answer is not known, so a wrong guess about that
# answer gives Not known, never "protected".
#
# SF-READY-PROOF-1 (review finding SR-02): a rule being there is not enough.
# Before, a classic HTTP 200 or any one ruleset rule (a rule that only blocks
# the deletion of main) read as protected. The factory needs three things of
# the rules of main, from either read (design section 13):
# - pullRequest: a pull request before each merge;
# - ciResult: the status check CI result;
# - noForcePush: a block on force pushes.
# Each need is $true, $false or $null (Not known) for each read; the joined
# answer is protected only when each need is $true from one read or the
# other. The field and type names are from GitHub's REST pages "Get branch
# protection" (docs.github.com/en/rest/branches/branch-protection) and "Get
# rules for a branch" (docs.github.com/en/rest/repos/rules), both read
# 2026-11-29. No sandbox answer with these rules is recorded yet
# (SF-READY-RULES-PROBE-1).
#
# SF-READY-BYPASS-1 (review finding SR-02): a rule that an account can
# bypass does not hold for that account. Each read also says who may bypass
# it (Bypass: Known, Reason, Entries; each entry a Sentence and the Needs it
# bypasses), and a need counts from a read only when no entry of that read
# bypasses it. Every bypass is Missing, except the bypass of the one merge
# GitHub App that ConvertTo-SfMergeIdentityState finds (-MergeAppId,
# SF-MERGE-IDENTITY-BYPASS-1; design section 5, The merge identity).
# SF-READY-MERGE-BYPASS-1 lets the settings file name that App. The field
# names are from GitHub's REST pages "Get branch protection"
# (enforce_admins, required_pull_request_reviews.bypass_pull_request_allowances,
# required_status_checks.checks[].app_id) and "Get all repository rulesets"
# (docs.github.com/en/rest/repos/rules: target, enforcement, bypass_actors,
# required_status_checks[].integration_id), both read 2026-11-30. On the
# rulesets page bypass_actors is not a required field, so a ruleset without
# it is Not known.

function Get-SfBranchNeedName {
    <# The three needs, in order, each with the plain words the owner reads. #>
    [CmdletBinding()]
    param()
    [ordered]@{
        pullRequest = 'a pull request before each merge'
        ciResult    = 'the status check CI result'
        noForcePush = 'a block on force pushes'
    }
}

function New-SfBranchNeed {
    <# One value for each of the three needs. #>
    [CmdletBinding()]
    param([AllowNull()][object]$PullRequest, [AllowNull()][object]$CiResult, [AllowNull()][object]$NoForcePush)
    [ordered]@{ pullRequest = $PullRequest; ciResult = $CiResult; noForcePush = $NoForcePush }
}

function Get-SfClassicRuleNeed {
    <#
        What one classic branch protection rule asks (-Body: the parsed 200
        answer). The page lists required_pull_request_reviews and
        required_status_checks as objects that are not always there; that
        an absent object means "not required" is not verified, and it reads
        as $false, which says Missing, never Passed. allow_force_pushes with
        no boolean enabled is $null (Not known). An answer that is not an
        object is $null for all three.
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$Body)
    if ($Body -isnot [System.Collections.IDictionary]) { return (New-SfBranchNeed $null $null $null) }
    $pullRequest = $Body['required_pull_request_reviews'] -is [System.Collections.IDictionary]
    $ciResult = $false
    $checks = $Body['required_status_checks']
    if ($checks -is [System.Collections.IDictionary]) {
        foreach ($context in @($checks['contexts'])) { if ($context -is [string] -and $context -ceq 'CI result') { $ciResult = $true } }
        foreach ($check in @($checks['checks'])) {
            if ($check -is [System.Collections.IDictionary] -and $check['context'] -is [string] -and $check['context'] -ceq 'CI result') { $ciResult = $true }
        }
    }
    $noForcePush = $null
    $force = $Body['allow_force_pushes']
    if ($force -is [System.Collections.IDictionary] -and $force['enabled'] -is [bool]) { $noForcePush = -not $force['enabled'] }
    New-SfBranchNeed $pullRequest $ciResult $noForcePush
}

function Get-SfRulesetNeed {
    <#
        What the active ruleset rules of a branch ask (-Rules: every rule of
        every page). A rule of type pull_request, a rule of type
        required_status_checks whose parameters list the context CI result,
        and a rule of type non_fast_forward ("Prevent users with push access
        from force pushing to refs"). A rule that is not an object with a
        type makes all three $null. A required_status_checks rule with no
        list of checks makes ciResult $null, unless another rule names it.
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$Rules)
    if ($Rules -isnot [System.Collections.IList]) { return (New-SfBranchNeed $null $null $null) }
    $pullRequest = $false
    $ciResult = $false
    $ciUnread = $false
    $noForcePush = $false
    foreach ($rule in $Rules) {
        if ($rule -isnot [System.Collections.IDictionary] -or $rule['type'] -isnot [string]) { return (New-SfBranchNeed $null $null $null) }
        switch -CaseSensitive ($rule['type']) {
            'pull_request' { $pullRequest = $true }
            'non_fast_forward' { $noForcePush = $true }
            'required_status_checks' {
                $parameters = $rule['parameters']
                # A plain assignment, never $list = if (...): an if unrolls
                # a list of one check to the check, which is not a list.
                $list = $null
                if ($parameters -is [System.Collections.IDictionary]) { $list = $parameters['required_status_checks'] }
                if ($list -isnot [System.Collections.IList]) { $ciUnread = $true; continue }
                foreach ($check in $list) {
                    if ($check -is [System.Collections.IDictionary] -and $check['context'] -is [string] -and $check['context'] -ceq 'CI result') { $ciResult = $true }
                }
            }
        }
    }
    if (-not $ciResult -and $ciUnread) { $ciResult = $null }
    New-SfBranchNeed $pullRequest $ciResult $noForcePush
}

function New-SfBranchBypass {
    <#
        Who may bypass one read's rule: Known ($true when every field that
        says it was read), Reason (why it is not known, or $null) and
        Entries (each a Sentence the owner reads and the Needs, by key, that
        it bypasses).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][bool]$Known, [AllowNull()][string]$Reason, [AllowEmptyCollection()][object[]]$Entries = @())
    [ordered]@{ Known = $Known; Reason = $(if ($Reason) { $Reason } else { $null }); Entries = @($Entries) }
}

function New-SfBypassEntry {
    <# One account, or kind of account, that may bypass a rule: its sentence and the needs it bypasses. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Sentence, [Parameter(Mandatory)][string[]]$Need)
    [ordered]@{ Sentence = $Sentence; Needs = @($Need) }
}

function ConvertTo-SfOwnerText {
    <#
        A name that anybody with admin rights on the target can write (a
        ruleset name, a login), as one plain line: control characters become
        spaces, so the line the owner reads stays one line.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][object]$Value)
    ([string]$Value -replace '\p{C}', ' ').Trim()
}

function Get-SfClassicBypass {
    <#
        Who may bypass one classic branch protection rule (-Body: the parsed
        200 answer). enforce_admins.enabled false lets admins bypass all
        three needs; with no boolean enabled it is Not known (the page marks
        enabled as required). The owner's sentence uses the setting's name
        on GitHub, "Do not allow bypassing the above settings"; by default
        "the restrictions of a branch protection rule do not apply to people
        with admin permissions" (GitHub Docs, "About protected branches" and
        "Managing a branch protection rule", read 2026-11-30). Each user,
        team or GitHub App in
        required_pull_request_reviews.bypass_pull_request_allowances can
        merge with no pull request: that bypasses the pull request need only
        ("Allow specific users, teams, or apps to bypass pull request
        requirements"). The allowances object and its lists are not
        required fields, so an absent one is nobody; one that is there and is
        not an object or a list is Not known.
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$Body)
    $adminsUnread = 'GitHub did not say whether the classic branch rule applies to admins.'
    if ($Body -isnot [System.Collections.IDictionary]) { return (New-SfBranchBypass -Known $false -Reason $adminsUnread) }
    $all = @(@(Get-SfBranchNeedName).Keys)
    $entries = [System.Collections.Generic.List[object]]::new()
    $reasons = [System.Collections.Generic.List[string]]::new()
    $admins = $Body['enforce_admins']
    if ($admins -is [System.Collections.IDictionary] -and $admins['enabled'] -is [bool]) {
        if (-not $admins['enabled']) { $entries.Add((New-SfBypassEntry -Sentence 'The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off.' -Need $all)) }
    }
    else { $reasons.Add($adminsUnread) }
    $reviews = $Body['required_pull_request_reviews']
    if ($reviews -is [System.Collections.IDictionary] -and $reviews.Contains('bypass_pull_request_allowances')) {
        $allowances = $reviews['bypass_pull_request_allowances']
        $allowUnread = 'GitHub did not say who can merge with no pull request past the classic branch rule.'
        if ($allowances -isnot [System.Collections.IDictionary]) { $reasons.Add($allowUnread) }
        else {
            foreach ($kind in @(@{ Key = 'users'; Field = 'login'; Word = 'user' }, @{ Key = 'teams'; Field = 'slug'; Word = 'team' }, @{ Key = 'apps'; Field = 'slug'; Word = 'GitHub App' })) {
                if ($null -eq $allowances[$kind.Key]) { continue }
                if ($allowances[$kind.Key] -isnot [System.Collections.IList]) { $reasons.Add($allowUnread); continue }
                foreach ($actor in $allowances[$kind.Key]) {
                    $name = if ($actor -is [System.Collections.IDictionary] -and $actor[$kind.Field] -is [string]) { ConvertTo-SfOwnerText $actor[$kind.Field] } else { '' }
                    $who = if ($name) { "the $($kind.Word) $name" } else { "a $($kind.Word)" }
                    $entries.Add((New-SfBypassEntry -Sentence "The classic branch rule lets $who merge with no pull request." -Need 'pullRequest'))
                }
            }
        }
    }
    New-SfBranchBypass -Known ($reasons.Count -eq 0) -Reason (@($reasons | Select-Object -Unique) -join ' ') -Entries $entries.ToArray()
}

function Get-SfRulesetBypassWho {
    <# The plain words for one bypass actor type of a ruleset (the enum of the page "Get all repository rulesets"). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Type, [AllowNull()][object]$Id)
    $withId = if ($Id -is [int] -or $Id -is [long]) { " with id $Id" } else { '' }
    switch -CaseSensitive ($Type) {
        'Integration' { return "the GitHub App$withId" }
        'OrganizationAdmin' { return 'organization admins' }
        'RepositoryRole' { return "the repository role$withId" }
        'Team' { return "the team$withId" }
        'DeployKey' { return 'deploy keys' }
        'User' { return "the user$withId" }
    }
    "an actor of type $(ConvertTo-SfOwnerText $Type)"
}

function ConvertTo-SfRulesetBypass {
    <#
        Who may bypass the ruleset rules of a branch (-Rulesets: every
        ruleset of every page of GET repos/<o>/<r>/rulesets, or $null when
        that read failed; -Reason says why). A ruleset counts when its
        enforcement is active and its target is branch (or not given); a
        disabled ruleset, one in evaluate mode, and a ruleset for tags or
        pushes do not. Each actor in bypass_actors of a ruleset that counts
        bypasses all three needs. A ruleset that counts and has no list of
        bypass actors, a ruleset that is not an object or has no enforcement,
        and an actor with no type are Not known.

        -MergeAppId (SF-MERGE-IDENTITY-BYPASS-1): the id of the merge GitHub
        App that ConvertTo-SfMergeIdentityState found, or 0 for none. An
        actor of type Integration with that id and bypass_mode pull_request
        is not an entry. That App can change main past every rule already
        (the rule of type update), and only the merge workflow holds its
        token, after the guard (design section 5, The merge identity). So
        its bypass of the three needs gives it nothing more.
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$Rulesets, [AllowEmptyString()][string]$Reason = '', [long]$MergeAppId = 0)
    if ($Rulesets -isnot [System.Collections.IList]) {
        return (New-SfBranchBypass -Known $false -Reason $(if ($Reason) { $Reason } else { 'GitHub did not answer the read of the rulesets of the repository.' }))
    }
    $all = @(@(Get-SfBranchNeedName).Keys)
    $entries = [System.Collections.Generic.List[object]]::new()
    $reasons = [System.Collections.Generic.List[string]]::new()
    foreach ($set in $Rulesets) {
        if ($set -isnot [System.Collections.IDictionary]) { $reasons.Add('GitHub gave a ruleset that the factory cannot read.'); continue }
        $label = if ($set['name'] -is [string]) { "the ruleset ""$(ConvertTo-SfOwnerText $set['name'])""" } else { 'a ruleset with no name' }
        if ($set['target'] -is [string] -and $set['target'] -cne 'branch') { continue }
        if ($set['enforcement'] -isnot [string]) { $reasons.Add("GitHub did not say whether $label is active."); continue }
        if ($set['enforcement'] -cne 'active') { continue }
        $actors = $set['bypass_actors']
        if ($actors -isnot [System.Collections.IList]) { $reasons.Add("GitHub did not give the bypass list of $label."); continue }
        foreach ($actor in $actors) {
            if ($actor -isnot [System.Collections.IDictionary] -or $actor['actor_type'] -isnot [string]) { $reasons.Add("GitHub gave a bypass actor of $label that the factory cannot read."); continue }
            if ($MergeAppId -gt 0 -and (Test-SfMergeAppActor -Actor $actor -AppId $MergeAppId)) { continue }
            $who = Get-SfRulesetBypassWho -Type $actor['actor_type'] -Id $actor['actor_id']
            $sentence = "$($label.Substring(0, 1).ToUpperInvariant())$($label.Substring(1)) lets $who bypass it."
            $entries.Add((New-SfBypassEntry -Sentence $sentence -Need $all))
        }
    }
    New-SfBranchBypass -Known ($reasons.Count -eq 0) -Reason (@($reasons | Select-Object -Unique) -join ' ') -Entries $entries.ToArray()
}

# SF-MERGE-IDENTITY-BYPASS-1 (review finding SR-02, part 2; design section 5,
# The merge identity). GitHub refuses a merge that the guard did not make only
# when a ruleset rule of type update applies to main ("Only allow users with
# bypass permission to update matching refs") and the one account that can
# bypass it is the factory's merge GitHub App, for pull requests only
# (bypass_mode pull_request: "an actor can only bypass rules on pull
# requests"; bypass_mode always is the default). Both from GitHub's REST page
# "Get all repository rulesets" (docs.github.com/en/rest/repos/rules), read
# 2026-12-05. That GitHub then refuses a merge by any other account is not
# measured: the sandbox probe of the item measures it.
#
# The read does not tie the rule of type update to its ruleset: the bypass
# actors of every active branch ruleset count, as in ConvertTo-SfRulesetBypass
# (SF-READY-BYPASS-SCOPE-1). That can say Missing for a bypass that does not
# reach main; it never says that only the App can change main when another
# account can.

function Test-SfMergeAppActor {
    <# True when one bypass actor is the GitHub App with id -AppId, in bypass mode pull_request. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][object]$Actor, [Parameter(Mandatory)][long]$AppId)
    $Actor -is [System.Collections.IDictionary] -and $Actor['actor_type'] -ceq 'Integration' -and
    (Test-SfGitHubAppId $Actor['actor_id']) -and [long]$Actor['actor_id'] -eq $AppId -and $Actor['bypass_mode'] -ceq 'pull_request'
}

function ConvertTo-SfMergeIdentityState {
    <#
    .SYNOPSIS
        Says who can change a branch past its ruleset rules: the one merge
        GitHub App, or not.
    .DESCRIPTION
        -Status, -Message, -Rules and -Reason: the answer of "Get rules for a
        branch", as ConvertTo-SfBranchRulesState takes it. -Rulesets: every
        ruleset of every page of the rulesets read, or $null when that read
        failed or did not run (-RulesetsReason says why). Returns State,
        Reason, AppId, Plan and Others:
        - merge-app: a rule of type update applies, and the one bypass actor
          of all active branch rulesets is a GitHub App (AppId) in bypass
          mode pull_request;
        - no-rule: no rule of type update applies (Plan is true when GitHub
          answered that the plan has no rules for this repository);
        - nobody: a rule of type update applies, and nobody can bypass it;
        - others: another actor can bypass it, or the App can bypass it also
          with no pull request; Others has one sentence for each;
        - not-known: a read failed, or a rule, a ruleset or an actor cannot
          be read. Another actor that can bypass still gives others.

        A rule of type update with update_allows_fetch_and_merge true ("Branch
        can pull changes from its upstream repository") is never merge-app
        or nobody: it gives others, with a sentence for it. What it lets
        through is not verified (review of SF-MERGE-IDENTITY-BYPASS-1). The
        page marks the field required, so a rule with no boolean there gives
        not-known, never merge-app or nobody.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][int]$Status, [AllowEmptyString()][string]$Message = '', [AllowNull()][object]$Rules = $null, [AllowEmptyString()][string]$Reason = '',
        [AllowNull()][object]$Rulesets = $null, [AllowEmptyString()][string]$RulesetsReason = ''
    )
    $answer = { param($state, $why, $appId, $plan, $others) [ordered]@{ State = $state; Reason = $why; AppId = $appId; Plan = [bool]$plan; Others = @($others) } }
    if ($Status -eq 403 -and $Message -like 'Upgrade to GitHub Pro*') { return (& $answer 'no-rule' $null $null $true @()) }
    if ($Status -ne 200 -or $Rules -isnot [System.Collections.IList]) {
        return (& $answer 'not-known' $(if ($Reason) { $Reason } else { 'GitHub did not answer the read of the rulesets of the branch.' }) $null $false @())
    }
    $update = $false
    $fetch = $false
    $fetchUnread = $false
    foreach ($rule in $Rules) {
        if ($rule -isnot [System.Collections.IDictionary] -or $rule['type'] -isnot [string]) { return (& $answer 'not-known' 'GitHub gave a ruleset rule that the factory cannot read.' $null $false @()) }
        if ($rule['type'] -cne 'update') { continue }
        $update = $true
        $flag = if ($rule['parameters'] -is [System.Collections.IDictionary]) { $rule['parameters']['update_allows_fetch_and_merge'] } else { $null }
        if ($flag -isnot [bool]) { $fetchUnread = $true }
        elseif ($flag) { $fetch = $true }
    }
    if (-not $update) { return (& $answer 'no-rule' $null $null $false @()) }
    if ($Rulesets -isnot [System.Collections.IList]) {
        return (& $answer 'not-known' $(if ($RulesetsReason) { $RulesetsReason } else { 'GitHub did not answer the read of the rulesets of the repository.' }) $null $false @())
    }
    # Every bypass actor of every active branch ruleset, with its ruleset.
    $actors = [System.Collections.Generic.List[object]]::new()
    $reasons = [System.Collections.Generic.List[string]]::new()
    foreach ($set in $Rulesets) {
        if ($set -isnot [System.Collections.IDictionary]) { $reasons.Add('GitHub gave a ruleset that the factory cannot read.'); continue }
        $label = if ($set['name'] -is [string]) { "the ruleset ""$(ConvertTo-SfOwnerText $set['name'])""" } else { 'a ruleset with no name' }
        if ($set['target'] -is [string] -and $set['target'] -cne 'branch') { continue }
        if ($set['enforcement'] -isnot [string]) { $reasons.Add("GitHub did not say whether $label is active."); continue }
        if ($set['enforcement'] -cne 'active') { continue }
        if ($set['bypass_actors'] -isnot [System.Collections.IList]) { $reasons.Add("GitHub did not give the bypass list of $label."); continue }
        foreach ($actor in $set['bypass_actors']) {
            if ($actor -isnot [System.Collections.IDictionary] -or $actor['actor_type'] -isnot [string]) { $reasons.Add("GitHub gave a bypass actor of $label that the factory cannot read."); continue }
            $actors.Add(@{ Actor = $actor; Label = $label; Key = "$($actor['actor_type'])|$($actor['actor_id'])" })
        }
    }
    if ($fetchUnread) { $reasons.Add('GitHub did not say whether the rule that restricts updates lets the branch pull changes from its upstream repository.') }
    $why = if ($reasons.Count) { @($reasons | Select-Object -Unique) -join ' ' } else { $null }
    # Every other case names each actor once, with what it can do.
    $others = [System.Collections.Generic.List[string]]::new()
    if ($fetch) { $others.Add('A rule that restricts updates lets the branch pull changes from its upstream repository, so it does not limit every update.') }
    $keys = @($actors | ForEach-Object { $_.Key } | Select-Object -Unique)
    if (-not $actors.Count) {
        if ($fetch) { return (& $answer 'others' $why $null $false $others.ToArray()) }
        if ($why) { return (& $answer 'not-known' $why $null $false @()) }
        return (& $answer 'nobody' $null $null $false @())
    }
    # The one App: one actor, a GitHub App with an id, in bypass mode
    # pull_request in each ruleset that names it.
    $appId = if ($keys.Count -eq 1 -and $actors[0].Actor['actor_type'] -ceq 'Integration' -and (Test-SfGitHubAppId $actors[0].Actor['actor_id'])) { [long]$actors[0].Actor['actor_id'] } else { 0 }
    if ($appId -gt 0 -and @($actors | Where-Object { -not (Test-SfMergeAppActor -Actor $_.Actor -AppId $appId) }).Count -eq 0) {
        if ($fetch) { return (& $answer 'others' $why $null $false $others.ToArray()) }
        if ($why) { return (& $answer 'not-known' $why $null $false @()) }
        return (& $answer 'merge-app' $null $appId $false @())
    }
    foreach ($one in $actors) {
        # The one App: only a ruleset that lets it bypass with no pull request is named.
        if ($keys.Count -eq 1 -and $appId -gt 0 -and (Test-SfMergeAppActor -Actor $one.Actor -AppId $appId)) { continue }
        $who = Get-SfRulesetBypassWho -Type $one.Actor['actor_type'] -Id $one.Actor['actor_id']
        $start = "$($one.Label.Substring(0, 1).ToUpperInvariant())$($one.Label.Substring(1))"
        $sentence = if ($keys.Count -eq 1 -and $appId -gt 0) { "$start lets $who bypass it also with no pull request." } else { "$start lets $who bypass it." }
        if (-not $others.Contains($sentence)) { $others.Add($sentence) }
    }
    & $answer 'others' $why $null $false $others.ToArray()
}

function Test-SfGitHubAppId {
    <# True for a GitHub App id: a whole number above 0. The page says app_id -1 lets any app set the status. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][object]$Value)
    ($Value -is [int] -or $Value -is [long]) -and $Value -gt 0
}

function Get-SfClassicCiApp {
    <#
        True when the classic rule names the GitHub App that must report CI
        result: a checks entry for CI result with an app_id above 0. A
        check with app_id null or -1, or CI result only in contexts, names
        no app ("Pass -1 to explicitly allow any app to set the status").
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][object]$Body)
    if ($Body -isnot [System.Collections.IDictionary] -or $Body['required_status_checks'] -isnot [System.Collections.IDictionary]) { return $false }
    foreach ($check in @($Body['required_status_checks']['checks'])) {
        if ($check -is [System.Collections.IDictionary] -and $check['context'] -is [string] -and $check['context'] -ceq 'CI result' -and (Test-SfGitHubAppId $check['app_id'])) { return $true }
    }
    $false
}

function Get-SfRulesetCiApp {
    <#
        True when a ruleset rule names the GitHub App that must report CI
        result: a required_status_checks entry for CI result with an
        integration_id above 0 ("The optional integration ID that this
        status check must originate from").
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][object]$Rules)
    if ($Rules -isnot [System.Collections.IList]) { return $false }
    foreach ($rule in $Rules) {
        if ($rule -isnot [System.Collections.IDictionary] -or $rule['type'] -cne 'required_status_checks' -or $rule['parameters'] -isnot [System.Collections.IDictionary]) { continue }
        foreach ($check in @($rule['parameters']['required_status_checks'])) {
            if ($check -is [System.Collections.IDictionary] -and $check['context'] -is [string] -and $check['context'] -ceq 'CI result' -and (Test-SfGitHubAppId $check['integration_id'])) { return $true }
        }
    }
    $false
}

function ConvertTo-SfBranchProtectionState {
    <#
        -Status: the HTTP status (200 when gh succeeded, 0 when none came).
        -Message: GitHub's message field, or empty. -Body: the parsed answer
        of a 200. Returns a dictionary: State (protected: a classic rule is
        there; not-protected; or not-known), Reason (a plain sentence for a
        state that is not known), Needs (what the rule asks; all $false
        with no rule, all $null when not known), Bypass (who may bypass the
        rule, SF-READY-BYPASS-1; nobody when there is no rule) and CiApp
        (true when the rule names the GitHub App of CI result).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Status, [AllowEmptyString()][string]$Message = '', [AllowNull()][object]$Body = $null)
    $nobody = New-SfBranchBypass -Known $true -Reason $null
    $answer = { param($state, $reason, $needs, $bypass, $ciApp) [ordered]@{ State = $state; Reason = $reason; Needs = $needs; Bypass = $bypass; CiApp = $ciApp } }
    if ($Status -eq 200) { return (& $answer 'protected' $null (Get-SfClassicRuleNeed -Body $Body) (Get-SfClassicBypass -Body $Body) (Get-SfClassicCiApp -Body $Body)) }
    if ($Status -eq 403 -and $Message -like 'Upgrade to GitHub Pro*') { return (& $answer 'not-protected' $null (New-SfBranchNeed $false $false $false) $nobody $false) }
    if ($Status -eq 404 -and $Message -ceq 'Branch not protected') { return (& $answer 'not-protected' $null (New-SfBranchNeed $false $false $false) $nobody $false) }
    if ($Status -eq 0) { return (& $answer 'not-known' 'GitHub did not answer.' (New-SfBranchNeed $null $null $null) $nobody $false) }
    & $answer 'not-known' "GitHub answered HTTP $Status." (New-SfBranchNeed $null $null $null) $nobody $false
}

# Review round 1: a branch can be protected by a repository ruleset alone,
# and the classic endpoint may then answer 404 "Branch not protected" (not
# measured). So the boundary also reads GET repos/<o>/<r>/rules/branches/<b>,
# the active rules for the branch. Measured 2026-11-29 on factory-sandbox and
# factory-sandbox-new: it answers HTTP 403 with the same plan message. The
# owner reads "not protected" only when both reads say so.

function ConvertTo-SfBranchRulesState {
    <#
        What the answer to "get rules for a branch" means. -Rules is every
        rule of every page of a 200 answer, or $null when it was not a list.
        -Rulesets is every ruleset of every page of the rulesets read, or
        $null when that read failed or did not run (-RulesetsReason says
        why). Returns State (rules: at least one active rule; none: an empty
        list, or the plan answer, as a plan with no rulesets has none;
        not-known: any other answer), Reason (for not-known, or $null;
        -Reason gives it), Needs (what the rules ask), Bypass (who may bypass
        them, from -Rulesets; nobody when no rule applies) and CiApp.
        -MergeAppId goes to ConvertTo-SfRulesetBypass (SF-MERGE-IDENTITY-BYPASS-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][int]$Status, [AllowEmptyString()][string]$Message = '', [AllowNull()][object]$Rules = $null, [AllowEmptyString()][string]$Reason = '',
        [AllowNull()][object]$Rulesets = $null, [AllowEmptyString()][string]$RulesetsReason = '', [long]$MergeAppId = 0
    )
    $nobody = New-SfBranchBypass -Known $true -Reason $null
    $answer = { param($state, $why, $needs, $bypass, $ciApp) [ordered]@{ State = $state; Reason = $why; Needs = $needs; Bypass = $bypass; CiApp = $ciApp } }
    $unread = if ($Reason) { $Reason } else { 'GitHub did not answer the read of the rulesets of the branch.' }
    if ($Status -eq 200 -and $Rules -is [System.Collections.IList]) {
        if ($Rules.Count -eq 0) { return (& $answer 'none' $null (New-SfBranchNeed $false $false $false) $nobody $false) }
        return (& $answer 'rules' $null (Get-SfRulesetNeed -Rules $Rules) (ConvertTo-SfRulesetBypass -Rulesets $Rulesets -Reason $RulesetsReason -MergeAppId $MergeAppId) (Get-SfRulesetCiApp -Rules $Rules))
    }
    if ($Status -eq 403 -and $Message -like 'Upgrade to GitHub Pro*') { return (& $answer 'none' $null (New-SfBranchNeed $false $false $false) $nobody $false) }
    & $answer 'not-known' $unread (New-SfBranchNeed $null $null $null) $nobody $false
}

function Get-SfReadBypass {
    <# The Bypass of one read, or Not known when the read carries none: a read that does not say who may bypass it is never "nobody". #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Read)
    $bypass = $Read['Bypass']
    if ($bypass -is [System.Collections.IDictionary] -and $bypass['Known'] -is [bool]) { return $bypass }
    New-SfBranchBypass -Known $false -Reason 'GitHub did not say who can bypass the rules.'
}

function Get-SfNeedThroughBypass {
    <#
        What one read gives for one need, after its bypass: yes (the rule
        asks it, and nobody can bypass it), no (the rule does not ask it),
        bypassed (an entry of the read bypasses it) or unknown (the read
        cannot say the need, or cannot say who may bypass it).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][object]$Value, [Parameter(Mandatory)][System.Collections.IDictionary]$Bypass, [Parameter(Mandatory)][string]$Need)
    if ($Value -is [bool] -and -not $Value) { return 'no' }
    if ($Value -isnot [bool]) { return 'unknown' }
    foreach ($entry in @($Bypass['Entries'])) { if ($entry -is [System.Collections.IDictionary] -and @($entry['Needs']) -ccontains $Need) { return 'bypassed' } }
    if ($Bypass['Known'] -eq $true) { return 'yes' }
    'unknown'
}

function Join-SfBranchProtectionState {
    <#
        One answer from the classic rule (-Classic) and the rulesets
        (-Rules), each with State, Reason, Needs, Bypass and CiApp. A need
        counts when either read gives it and nobody can bypass that read for
        it (SF-READY-BYPASS-1). Returns State, Reason, Missing (the plain
        names of the needs both reads say are not there), Unknown (the names
        no read can say), Bypass (the sentences of each bypass that leaves a
        need with no rule that holds) and Notes (a sentence when no rule
        that holds names the GitHub App of CI result):
        - protected: every need is there, and nobody can bypass it;
        - not-protected: neither read finds a rule;
        - incomplete: a rule is there, and at least one need is missing or
          bypassed (Reason then names any need that is Not known);
        - not-known: no need is missing or bypassed, and one is Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Classic, [Parameter(Mandatory)][System.Collections.IDictionary]$Rules)
    $names = Get-SfBranchNeedName
    $classicNeeds = if ($Classic['Needs'] -is [System.Collections.IDictionary]) { $Classic['Needs'] } else { New-SfBranchNeed $null $null $null }
    $rulesNeeds = if ($Rules['Needs'] -is [System.Collections.IDictionary]) { $Rules['Needs'] } else { New-SfBranchNeed $null $null $null }
    $reads = @(
        @{ Read = $Classic; Needs = $classicNeeds; Bypass = (Get-SfReadBypass -Read $Classic) }
        @{ Read = $Rules; Needs = $rulesNeeds; Bypass = (Get-SfReadBypass -Read $Rules) }
    )
    $missing = [System.Collections.Generic.List[string]]::new()
    $unknown = [System.Collections.Generic.List[string]]::new()
    $unknownField = [System.Collections.Generic.List[string]]::new()
    $bypassed = [System.Collections.Generic.List[string]]::new()
    $bypassWhy = [System.Collections.Generic.List[string]]::new()
    $notes = [System.Collections.Generic.List[string]]::new()
    foreach ($key in @($names.Keys)) {
        $through = @($reads | ForEach-Object { Get-SfNeedThroughBypass -Value $_.Needs[$key] -Bypass $_.Bypass -Need $key })
        if ($through -ccontains 'yes') {
            # The GitHub App of CI result counts only from a read that holds.
            if ($key -ceq 'ciResult') {
                $named = $false
                for ($i = 0; $i -lt $reads.Count; $i++) { if ($through[$i] -ceq 'yes' -and $reads[$i].Read['CiApp'] -eq $true) { $named = $true } }
                if (-not $named) { $notes.Add('No rule names the GitHub App that must report the status check CI result, so any GitHub App can report it.') }
            }
            continue
        }
        if ($through -cnotcontains 'unknown') {
            if ($through -cnotcontains 'bypassed') { $missing.Add($names[$key]); continue }
            for ($i = 0; $i -lt $reads.Count; $i++) {
                if ($through[$i] -cne 'bypassed') { continue }
                foreach ($entry in @($reads[$i].Bypass['Entries'])) {
                    if (@($entry['Needs']) -ccontains $key -and -not $bypassed.Contains([string]$entry['Sentence'])) { $bypassed.Add([string]$entry['Sentence']) }
                }
            }
            continue
        }
        $unknown.Add($names[$key])
        for ($i = 0; $i -lt $reads.Count; $i++) {
            if ($through[$i] -cne 'unknown') { continue }
            if ($reads[$i].Needs[$key] -is [bool]) {
                # The need is there, and who may bypass it is Not known.
                $because = if ($reads[$i].Bypass['Reason']) { [string]$reads[$i].Bypass['Reason'] } else { 'GitHub did not say who can bypass the rules.' }
                if (-not $bypassWhy.Contains($because)) { $bypassWhy.Add($because) }
            }
            elseif (-not $unknownField.Contains($names[$key])) { $unknownField.Add($names[$key]) }
        }
    }
    $result = { param($state, $why) [ordered]@{ State = $state; Reason = $why; Missing = $missing.ToArray(); Unknown = $unknown.ToArray(); Bypass = $bypassed.ToArray(); Notes = $notes.ToArray() } }
    if ($Classic['State'] -eq 'not-protected' -and $Rules['State'] -eq 'none') { return (& $result 'not-protected' $null) }
    if (-not $missing.Count -and -not $unknown.Count -and -not $bypassed.Count) { return (& $result 'protected' $null) }
    # Why a need is Not known: the read that failed, else the field no read
    # gave; then why who may bypass a rule is Not known.
    $reasons = [System.Collections.Generic.List[string]]::new()
    if ($unknownField.Count) {
        if ($Classic['State'] -eq 'not-known' -and $Classic['Reason']) { $reasons.Add([string]$Classic['Reason']) }
        elseif ($Rules['State'] -eq 'not-known' -and $Rules['Reason']) { $reasons.Add([string]$Rules['Reason']) }
        else { $reasons.Add("GitHub did not say whether the rules have these: $($unknownField -join ', ').") }
    }
    foreach ($because in $bypassWhy) { $reasons.Add($because) }
    $why = if ($reasons.Count) { $reasons -join ' ' } else { $null }
    if ($missing.Count -or $bypassed.Count) { return (& $result 'incomplete' $why) }
    & $result 'not-known' $why
}
