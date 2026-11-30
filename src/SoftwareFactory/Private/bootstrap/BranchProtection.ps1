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
# (SF-READY-RULES-PROBE-1). Who may bypass the rules is not read
# (SF-READY-BYPASS-1).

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

function ConvertTo-SfBranchProtectionState {
    <#
        -Status: the HTTP status (200 when gh succeeded, 0 when none came).
        -Message: GitHub's message field, or empty. -Body: the parsed answer
        of a 200. Returns a dictionary: State (protected: a classic rule is
        there; not-protected; or not-known), Reason (a plain sentence for a
        state that is not known) and Needs (what the rule asks; all $false
        with no rule, all $null when not known).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Status, [AllowEmptyString()][string]$Message = '', [AllowNull()][object]$Body = $null)
    $answer = { param($state, $reason, $needs) [ordered]@{ State = $state; Reason = $reason; Needs = $needs } }
    if ($Status -eq 200) { return (& $answer 'protected' $null (Get-SfClassicRuleNeed -Body $Body)) }
    if ($Status -eq 403 -and $Message -like 'Upgrade to GitHub Pro*') { return (& $answer 'not-protected' $null (New-SfBranchNeed $false $false $false)) }
    if ($Status -eq 404 -and $Message -ceq 'Branch not protected') { return (& $answer 'not-protected' $null (New-SfBranchNeed $false $false $false)) }
    if ($Status -eq 0) { return (& $answer 'not-known' 'GitHub did not answer.' (New-SfBranchNeed $null $null $null)) }
    & $answer 'not-known' "GitHub answered HTTP $Status." (New-SfBranchNeed $null $null $null)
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
        Returns State (rules: at least one active rule; none: an empty list,
        or the plan answer, as a plan with no rulesets has none; not-known:
        any other answer), Reason (for not-known, or $null; -Reason gives it)
        and Needs (what the rules ask).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Status, [AllowEmptyString()][string]$Message = '', [AllowNull()][object]$Rules = $null, [AllowEmptyString()][string]$Reason = '')
    $answer = { param($state, $why, $needs) [ordered]@{ State = $state; Reason = $why; Needs = $needs } }
    $unread = if ($Reason) { $Reason } else { 'GitHub did not answer the read of the rulesets of the branch.' }
    if ($Status -eq 200 -and $Rules -is [System.Collections.IList]) {
        if ($Rules.Count -eq 0) { return (& $answer 'none' $null (New-SfBranchNeed $false $false $false)) }
        return (& $answer 'rules' $null (Get-SfRulesetNeed -Rules $Rules))
    }
    if ($Status -eq 403 -and $Message -like 'Upgrade to GitHub Pro*') { return (& $answer 'none' $null (New-SfBranchNeed $false $false $false)) }
    & $answer 'not-known' $unread (New-SfBranchNeed $null $null $null)
}

function Join-SfBranchProtectionState {
    <#
        One answer from the classic rule (-Classic) and the rulesets
        (-Rules), each with State, Reason and Needs. Each need counts when
        either read gives it. Returns State, Reason, Missing (the plain
        names of the needs both reads say are not there) and Unknown (the
        names no read can say):
        - protected: every need is there;
        - not-protected: neither read finds a rule;
        - incomplete: a rule is there, and at least one need is missing
          (Reason then names any need that is Not known);
        - not-known: no need is missing, and at least one is Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Classic, [Parameter(Mandatory)][System.Collections.IDictionary]$Rules)
    $names = Get-SfBranchNeedName
    $classicNeeds = if ($Classic['Needs'] -is [System.Collections.IDictionary]) { $Classic['Needs'] } else { New-SfBranchNeed $null $null $null }
    $rulesNeeds = if ($Rules['Needs'] -is [System.Collections.IDictionary]) { $Rules['Needs'] } else { New-SfBranchNeed $null $null $null }
    $missing = [System.Collections.Generic.List[string]]::new()
    $unknown = [System.Collections.Generic.List[string]]::new()
    foreach ($key in @($names.Keys)) {
        $fromClassic = $classicNeeds[$key]
        $fromRules = $rulesNeeds[$key]
        if ($fromClassic -eq $true -or $fromRules -eq $true) { continue }
        if ($fromClassic -is [bool] -and $fromRules -is [bool]) { $missing.Add($names[$key]) }
        else { $unknown.Add($names[$key]) }
    }
    $result = { param($state, $why) [ordered]@{ State = $state; Reason = $why; Missing = $missing.ToArray(); Unknown = $unknown.ToArray() } }
    if ($Classic['State'] -eq 'not-protected' -and $Rules['State'] -eq 'none') { return (& $result 'not-protected' $null) }
    if (-not $missing.Count -and -not $unknown.Count) { return (& $result 'protected' $null) }
    # Why a need is Not known: the read that failed, else the field no read gave.
    $why = if (-not $unknown.Count) { $null }
    elseif ($Classic['State'] -eq 'not-known' -and $Classic['Reason']) { [string]$Classic['Reason'] }
    elseif ($Rules['State'] -eq 'not-known' -and $Rules['Reason']) { [string]$Rules['Reason'] }
    else { "GitHub did not say whether the rules have these: $($unknown -join ', ')." }
    if ($missing.Count) { return (& $result 'incomplete' $why) }
    & $result 'not-known' $why
}
