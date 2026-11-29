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
