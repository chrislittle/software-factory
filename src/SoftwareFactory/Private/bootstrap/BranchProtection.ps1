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

function ConvertTo-SfBranchProtectionState {
    <#
        -Status: the HTTP status (200 when gh succeeded, 0 when none came).
        -Message: GitHub's message field, or empty. Returns a dictionary: State (protected,
        not-protected or not-known) and Reason (a plain sentence for a
        state that is not known).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Status, [AllowEmptyString()][string]$Message = '')
    $answer = { param($state, $reason) [ordered]@{ State = $state; Reason = $reason } }
    if ($Status -eq 200) { return (& $answer 'protected' $null) }
    if ($Status -eq 403 -and $Message -like 'Upgrade to GitHub Pro*') { return (& $answer 'not-protected' $null) }
    if ($Status -eq 404 -and $Message -ceq 'Branch not protected') { return (& $answer 'not-protected' $null) }
    if ($Status -eq 0) { return (& $answer 'not-known' 'GitHub did not answer.') }
    & $answer 'not-known' "GitHub answered HTTP $Status."
}

# Review round 1: a branch can be protected by a repository ruleset alone,
# and the classic endpoint may then answer 404 "Branch not protected" (not
# measured). So the boundary also reads GET repos/<o>/<r>/rules/branches/<b>,
# the active rules for the branch. Measured 2026-11-29 on factory-sandbox and
# factory-sandbox-new: it answers HTTP 403 with the same plan message. The
# owner reads "not protected" only when both reads say so.

function ConvertTo-SfBranchRulesState {
    <#
        What the answer to "get rules for a branch" means: rules (at least one
        active rule), none (an empty list, or the plan answer: a plan with no
        rulesets has none), or not-known (any other answer). -RuleCount is
        the number of rules in a 200 answer, or -1 when it was not a list.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][int]$Status, [AllowEmptyString()][string]$Message = '', [int]$RuleCount = -1)
    if ($Status -eq 200 -and $RuleCount -gt 0) { return 'rules' }
    if ($Status -eq 200 -and $RuleCount -eq 0) { return 'none' }
    if ($Status -eq 403 -and $Message -like 'Upgrade to GitHub Pro*') { return 'none' }
    'not-known'
}

function Join-SfBranchProtectionState {
    <#
        One answer from the classic rule (-Classic: State and Reason) and the
        rulesets (-Rules). Either one that protects the branch is protected.
        Not protected only when the classic read says not protected and the
        rulesets read says none. Anything else is not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Classic, [Parameter(Mandatory)][string]$Rules)
    if ($Classic['State'] -eq 'protected' -or $Rules -eq 'rules') { return [ordered]@{ State = 'protected'; Reason = $null } }
    if ($Classic['State'] -eq 'not-protected' -and $Rules -eq 'none') { return [ordered]@{ State = 'not-protected'; Reason = $null } }
    $why = if ($Classic['State'] -eq 'not-known') { [string]$Classic['Reason'] } else { 'GitHub did not answer the read of the rulesets of the branch.' }
    [ordered]@{ State = 'not-known'; Reason = $why }
}