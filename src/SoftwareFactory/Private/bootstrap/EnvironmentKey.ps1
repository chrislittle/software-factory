# The rule for a GitHub Actions environment that holds one secret: the token
# of the Copilot start (SF-COPILOT-AGENT-START-NO-PC-1) and the key of the
# merge GitHub App (the security pass of SF-MERGE-WORKFLOW-1). Any account
# with write access can read a repository secret (design section 14.5), and
# a worker can push a workflow to its own branch. So the secret lives only
# in an environment that allows only the default branch. Pure: no external
# call.

function Get-SfEnvironmentKeyDecision {
    <#
    .SYNOPSIS
        Says if the target keeps one secret where only a run of the default
        branch can get it: ready, missing or not-known.
    .DESCRIPTION
        -State: the answers of Get-SfActionsEnvironmentState, or $null when
        that read threw. -Private: the private field of the repository, or
        $null when it was not read. -EnvironmentName and -SecretName: the names.
        -Holds: the word for the secret (token or key). -PrivateLimit: the
        sentence that says what cannot work in a private target on GitHub
        Free.

        ready      the environment uses selected branches and tags, with one
                   rule: the default branch, of the type branch, with its
                   case; it holds the secret; and the repository has no
                   secret of that name.
        missing    GitHub answered, and one of those is not so. Reasons says
                   each one. A missing piece wins over a failed read: the
                   owner can act on it.
        not-known  a read failed, or the rules fill more than one page.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][System.Collections.IDictionary]$State,
        [Parameter(Mandatory)][string]$DefaultBranch,
        [Parameter()][AllowNull()][object]$Private,
        [Parameter(Mandatory)][string]$EnvironmentName,
        [Parameter(Mandatory)][string]$SecretName,
        [Parameter(Mandatory)][ValidateSet('token', 'key')][string]$Holds,
        [Parameter(Mandatory)][string]$PrivateLimit
    )
    $envName = $EnvironmentName
    $secret = $SecretName
    $missing = [System.Collections.Generic.List[string]]::new()
    $unknown = [System.Collections.Generic.List[string]]::new()
    $status = { param($answer) if ($answer -is [System.Collections.IDictionary] -and $null -ne $answer['Status']) { [int]$answer['Status'] } else { 0 } }
    $setRule = "Set its deployment branches to Selected branches and tags, with only the branch $DefaultBranch."
    if ($null -eq $State) {
        $unknown.Add('Not known: GitHub did not answer the read of the environment.')
    }
    else {
        $environment = $State['Environment']
        switch (& $status $environment) {
            404 {
                $missing.Add("The target has no GitHub Actions environment $envName.")
                if ($Private -is [bool] -and $Private) {
                    $missing.Add("The target is private. On GitHub Free, a private repository has no environment secrets. $PrivateLimit A public target, or GitHub Pro, Team or Enterprise, has them.")
                }
            }
            200 {
                $rule = if ($environment['Body'] -is [System.Collections.IDictionary]) { $environment['Body']['deployment_branch_policy'] } else { $null }
                if ($rule -isnot [System.Collections.IDictionary]) { $missing.Add("The environment $envName lets every branch use it. $setRule") }
                elseif ($rule['protected_branches'] -eq $true -or $rule['custom_branch_policies'] -ne $true) { $missing.Add("The environment $envName lets every protected branch use it. $setRule") }
                else {
                    $policies = $State['Policies']
                    if ((& $status $policies) -ne 200 -or $policies['Body'] -isnot [System.Collections.IDictionary]) { $unknown.Add("Not known: GitHub did not answer the read of the branch rules of the environment $envName.") }
                    else {
                        $items = @(@($policies['Body']['branch_policies']) | Where-Object { $_ -is [System.Collections.IDictionary] })
                        $total = $policies['Body']['total_count']
                        if ($null -eq $total -or [long]$total -ne $items.Count) { $unknown.Add("Not known: the environment $envName has more branch rules than the factory read.") }
                        elseif (-not ($items.Count -eq 1 -and [string]$items[0]['name'] -ceq $DefaultBranch -and [string]$items[0]['type'] -ceq 'branch')) {
                            $names = @($items | ForEach-Object { "$([string]$_['type']) $([string]$_['name'])" }) -join ', '
                            $missing.Add("The environment $envName allows these branches and tags: $names. It must allow only the branch $DefaultBranch.")
                        }
                    }
                }
            }
            default { $unknown.Add("Not known: GitHub did not answer the read of the environment $envName.") }
        }
        if ((& $status $environment) -eq 200) {
            switch (& $status $State['EnvironmentSecret']) {
                200 { }
                404 { $missing.Add("The environment $envName has no secret $secret.") }
                default { $unknown.Add("Not known: GitHub did not answer the read of the secret of the environment $envName.") }
            }
        }
        switch (& $status $State['RepositorySecret']) {
            404 { }
            200 { $missing.Add("The target has a repository secret $secret. Any account with write access can read it. Delete it, and keep the $Holds only in the environment.") }
            default { $unknown.Add("Not known: GitHub did not answer the read of the repository secret $secret.") }
        }
    }
    $result = if ($missing.Count) { 'missing' } elseif ($unknown.Count) { 'not-known' } else { 'ready' }
    [pscustomobject]@{ Result = $result; Reasons = [string[]]@($missing) + [string[]]@($unknown) }
}
