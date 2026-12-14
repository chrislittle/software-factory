# Whether the account that gh uses on the PC has admin rights on a target
# (SF-WORKER-ADMIN-TOKEN-1; design section 5, The worker's token on the PC).
# Pure: the boundary (Get-SfWorkerAdminState) reads the answer; this file
# says what it means, and the readiness line Worker admin rights.
#
# A PC worker runs gh with the account of the PC. With admin rights on the
# target, a worker can change a ruleset or the environment factory-merge,
# and then read the merge key (design section 5, The merge identity).
#
# Measured by the sandbox probe on 2026-12-11 (design section 5, Measured):
# GET repos/<o>/<r>/actions/permissions answers HTTP 200 to the owner's full
# OAuth token, and HTTP 403 with the message "Resource not accessible by
# personal access token" to a fine-grained token with no Administration
# permission (GitHub's X-Accepted-GitHub-Permissions header named
# Administration, read). The field permissions.admin of repos/<o>/<r> still
# said true for the fine-grained token: it shows the owner's role, not the
# token's limit, so the factory never reads it for this.
#
# Any other answer is not known, never "admin" and never "no admin"
# (CLAUDE.md hard rule 13). A 403 with another message (a SAML refusal, a
# rate limit) has another cause, and a 404 says only that the token cannot
# see the repository.

function Get-SfWorkerAdminRefusal {
    <# GitHub's message for a fine-grained token that lacks a permission, as the probe measured it. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'Resource not accessible by personal access token'
}

function ConvertTo-SfWorkerAdminState {
    <#
        What the answer of GET repos/<o>/<r>/actions/permissions says about
        the account that made the read. -Status: 200, the HTTP status of a
        failure, or 0 when GitHub did not answer. -Message: the message of a
        failure. -Body: the parsed answer of a 200.

        Returns State and Reason:
        - admin: HTTP 200 with a JSON object (the Actions settings);
        - no-admin: HTTP 403 with exactly the message of
          Get-SfWorkerAdminRefusal;
        - not-known: any other answer. Reason says what GitHub answered.
    #>
    [CmdletBinding()]
    param(
        [int]$Status,
        [AllowEmptyString()][string]$Message = '',
        [AllowNull()][object]$Body,
        [Parameter(Mandatory)][string]$Repository
    )
    $read = "the read of the Actions settings of $Repository"
    if ($Status -eq 200) {
        if ($Body -is [System.Collections.IDictionary]) { return [ordered]@{ State = 'admin'; Reason = '' } }
        return [ordered]@{ State = 'not-known'; Reason = "GitHub answered $read with no settings." }
    }
    if ($Status -eq 403 -and $Message -ceq (Get-SfWorkerAdminRefusal)) { return [ordered]@{ State = 'no-admin'; Reason = '' } }
    if ($Status -le 0) { return [ordered]@{ State = 'not-known'; Reason = "GitHub did not answer $read." } }
    $said = if ($Message) { " and the message `"$($Message.TrimEnd('.'))`"" } else { '' }
    [ordered]@{ State = 'not-known'; Reason = "GitHub answered $read with HTTP $Status$said." }
}

function Get-SfWorkerAdminLine {
    <#
        The readiness line Worker admin rights (SF-WORKER-ADMIN-TOKEN-1).
        -State: the answer of Get-SfWorkerAdminState, or $null when it was
        not read. Passed for no-admin, Missing for admin, and Not known for
        not-known, for a state it does not know, and for no state: never
        Passed (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [AllowNull()][System.Collections.IDictionary]$State)
    $check = 'Worker admin rights'
    $unknown = "So the factory does not know if a PC worker has admin rights on $Repository."
    $value = if ($State) { [string]$State['State'] } else { '' }
    switch -CaseSensitive ($value) {
        'no-admin' {
            # Review round 1: the check reads only the sign-in of the gh that
            # ran it. A worker started with another token is not covered
            # (SF-WORKER-ADMIN-SCOPE-1).
            return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "The account that gh used for this check has no admin rights on $Repository through its token. GitHub refused its token the read of the Actions settings, which needs the permission Administration. This check does not cover a worker that starts with another token or another account.")
        }
        'admin' {
            # Review round 1: a 200 proves the read (Administration, read)
            # only. That a token with read alone gets 200 is not measured.
            return (New-SfReadyLine -Check $check -Result 'Missing' -Detail "The account that gh used for this check can read the Actions settings of $Repository. That read needs the permission Administration, so the account can have admin rights. A PC worker with the same sign-in of gh can then change a ruleset or an environment, and read the merge key. Sign gh in with a fine-grained personal access token that has no Administration permission. The factory's docs/owner-actions.md, action 15, gives the steps.")
        }
        'not-known' {
            $why = if ($State['Reason']) { [string]$State['Reason'] } else { 'GitHub did not answer the read of the Actions settings.' }
            return (New-SfReadyLine -Check $check -Result 'Not known' -Detail "$why $unknown")
        }
    }
    $why = if ($null -eq $State) { 'It was not read.' } else { 'The factory cannot read the answer about the admin rights of the account that gh uses.' }
    New-SfReadyLine -Check $check -Result 'Not known' -Detail "$why $unknown"
}
