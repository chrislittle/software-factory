# The reads of the bootstrap's branch protection line and of
# Test-SfFactoryReady that Invoke-SfGitHubRest cannot give (SF-INSTALL-NOVICE-1;
# CLAUDE.md hard rule 2).
#
# Invoke-SfGitHubRest throws on a failed call with the HTTP status only. The
# answer to "get branch protection" needs GitHub's message too: HTTP 403 with
# the plan message means "not protected", and any other 403 is not known
# (BranchProtection.ps1). So this file reads the answer of Invoke-SfGitHubCall,
# the one call that runs gh, for those GETs (SF-RETRY-1).
# Facts about gh (gh 2.98.0, measured 2026-11-29): on HTTP 403 it prints the
# answer's JSON on standard output, "gh: <message> (HTTP 403)" on standard
# error, and exits 1.
#
# The read of the admin rights of the account that gh uses
# (Get-SfWorkerAdminState, SF-WORKER-ADMIN-TOKEN-1) needs GitHub's message
# too: HTTP 403 with one message means "no admin rights", and any other 403
# is not known (WorkerAdmin.ps1).
#
# Reads only. Nothing here writes to GitHub.

function Invoke-SfGhReadAnswer {
    <#
        One GET through gh that gives back GitHub's answer as data, not a
        throw: Status (200 when gh succeeded, the HTTP status from gh's error
        line, or 0 when none came), Message (the answer's message field) and
        Body (the parsed answer of a 200, or $null).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^repos/[^/]+/[^/]+/')][string]$Path, [System.Collections.IDictionary]$Query = @{})
    # Through the one call that runs gh (SF-RETRY-1): a GET is retried by
    # the rule of design section 14.1, and the answer comes back as data.
    # -Query goes as gh -f fields, which gh sends as the query string of a GET.
    try { $answer = Invoke-SfGitHubCall -Method GET -Path $Path -Query $Query }
    catch { return [ordered]@{ Status = 0; Message = ''; Body = $null } }
    $doc = $null
    try { if ($answer.Text) { $doc = ConvertFrom-Json -InputObject $answer.Text -AsHashtable -NoEnumerate -ErrorAction Stop } } catch { $doc = $null }
    if ($answer.Ok) { return [ordered]@{ Status = 200; Message = ''; Body = $doc } }
    $message = if ($doc -is [System.Collections.IDictionary]) { [string]$doc['message'] } else { '' }
    [ordered]@{ Status = $(if ($answer.Status) { [int]$answer.Status } else { 0 }); Message = $message; Body = $null }
}
function Get-SfBranchProtectionState {
    <#
    .SYNOPSIS
        Reads whether one branch of a repository is protected.
    .DESCRIPTION
        GETs through gh: the classic rule
        (repos/<o>/<r>/branches/<branch>/protection) and every page of the
        active ruleset rules (repos/<o>/<r>/rules/branches/<branch>; review
        round 1). SF-READY-PROOF-1: what the rules ask decides, so every
        page is read: per_page 100 (the page's maximum, GitHub REST "Get
        rules for a branch", read 2026-11-29), page 1, 2 and on, until a
        page has fewer than 100 rules. Ten full pages are Not known, never a
        complete list. SF-READY-BYPASS-1: when a ruleset rule applies, it
        also reads every page of the rulesets (repos/<o>/<r>/rulesets), the
        same way, to read who may bypass them. Returns State (protected,
        incomplete, not-protected, not-known), Reason, Missing, Unknown,
        Bypass and Notes (Join-SfBranchProtectionState), and MergeIdentity
        (ConvertTo-SfMergeIdentityState; SF-MERGE-IDENTITY-BYPASS-1).
        A call that fails in any way is not known, never "not protected"
        (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][string]$Branch
    )
    $branchPath = ($Branch -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $classicAnswer = Invoke-SfGhReadAnswer -Path "repos/$Repository/branches/$branchPath/protection"
    $classic = ConvertTo-SfBranchProtectionState -Status $classicAnswer.Status -Message $classicAnswer.Message -Body $classicAnswer.Body
    $rulesRead = Read-SfGhAllPages -Path "repos/$Repository/rules/branches/$branchPath" -Noun 'ruleset rules'
    if (-not $rulesRead.Complete -and $rulesRead.Status -eq 200) {
        $rules = ConvertTo-SfBranchRulesState -Status 0 -Reason $rulesRead.Reason
        $mergeIdentity = ConvertTo-SfMergeIdentityState -Status 0 -Reason $rulesRead.Reason
    }
    elseif (-not $rulesRead.Complete) {
        $rules = ConvertTo-SfBranchRulesState -Status $rulesRead.Status -Message $rulesRead.Message -Rules $null
        $mergeIdentity = ConvertTo-SfMergeIdentityState -Status $rulesRead.Status -Message $rulesRead.Message -Rules $null
    }
    else {
        # SF-READY-BYPASS-1: who may bypass the ruleset rules. The read runs
        # only when a ruleset rule applies to the branch: with none, there is
        # nothing to bypass. includes_parents=true also gives the rulesets
        # of the organization; targets=branch leaves out tag and push
        # rulesets (GitHub REST "Get all repository rulesets", read
        # 2026-11-30). A failed or incomplete read is Not known.
        $sets = $null
        $setsReason = ''
        if ($rulesRead.Items.Count -gt 0) {
            $setsRead = Read-SfGhAllPages -Path "repos/$Repository/rulesets" -Noun 'rulesets' -Query ([ordered]@{ includes_parents = 'true'; targets = 'branch' })
            if ($setsRead.Complete) { $sets = $setsRead.Items }
            elseif ($setsRead.Status -eq 200) { $setsReason = $setsRead.Reason }
        }
        # SF-MERGE-IDENTITY-BYPASS-1: who can change the branch, from the
        # same two reads. The bypass of the merge GitHub App it finds does
        # not make the three needs Missing (ConvertTo-SfRulesetBypass).
        $mergeIdentity = ConvertTo-SfMergeIdentityState -Status 200 -Rules $rulesRead.Items -Rulesets $sets -RulesetsReason $setsReason
        $appId = if ($mergeIdentity['State'] -ceq 'merge-app') { [long]$mergeIdentity['AppId'] } else { 0 }
        $rules = ConvertTo-SfBranchRulesState -Status 200 -Rules $rulesRead.Items -Rulesets $sets -RulesetsReason $setsReason -MergeAppId $appId
    }
    $joined = Join-SfBranchProtectionState -Classic $classic -Rules $rules
    $joined['MergeIdentity'] = $mergeIdentity
    $joined
}

function Read-SfGhAllPages {
    <#
        Every page of one GitHub list read through gh: per_page 100 (the
        maximum of "Get rules for a branch" and "Get all repository
        rulesets", read 2026-11-29 and 2026-11-30), page 1, 2 and on, until
        a page has fewer than 100 items. -Query adds fields to each page.
        Ten full pages are not complete, never the whole list. Returns
        Complete ($true only when the last page was short), Items (every
        item, as an array, when complete), Status and Message (of the page
        that failed, 0 for a page that was not a list, or 200), and Reason
        (for ten full pages).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^repos/[^/]+/[^/]+/')][string]$Path, [Parameter(Mandatory)][string]$Noun, [System.Collections.IDictionary]$Query = @{})
    $pageSize = 100
    $pageLimit = 10
    $all = [System.Collections.Generic.List[object]]::new()
    # A fixed limit: at most $pageLimit reads.
    for ($page = 1; $page -le $pageLimit; $page++) {
        $fields = [ordered]@{}
        foreach ($key in $Query.Keys) { $fields[$key] = $Query[$key] }
        $fields['per_page'] = $pageSize
        $fields['page'] = $page
        $answer = Invoke-SfGhReadAnswer -Path $Path -Query $fields
        if ($answer.Status -ne 200 -or $answer.Body -isnot [System.Collections.IList]) {
            return [ordered]@{ Complete = $false; Items = $null; Status = $(if ($answer.Status -eq 200) { 0 } else { $answer.Status }); Message = $answer.Message; Reason = '' }
        }
        foreach ($item in $answer.Body) { $all.Add($item) }
        if ($answer.Body.Count -lt $pageSize) { return [ordered]@{ Complete = $true; Items = $all.ToArray(); Status = 200; Message = ''; Reason = '' } }
    }
    [ordered]@{ Complete = $false; Items = $null; Status = 200; Message = ''; Reason = "GitHub gave $pageLimit pages of $pageSize $Noun. The factory reads no more, so the list is not complete." }
}
function Get-SfWorkerAdminState {
    <#
        Whether the account that gh uses has admin rights on -Repository
        (SF-WORKER-ADMIN-TOKEN-1; design section 5, The worker's token on
        the PC). One GET through gh: repos/<o>/<r>/actions/permissions, the
        read the sandbox probe measured on 2026-12-11. The answer means
        what ConvertTo-SfWorkerAdminState says: admin, no-admin or
        not-known. It never reads the permissions field of the repository:
        that field shows the owner's role, not the token's limit.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository)
    $answer = Invoke-SfGhReadAnswer -Path "repos/$Repository/actions/permissions"
    ConvertTo-SfWorkerAdminState -Status $answer.Status -Message $answer.Message -Body $answer.Body -Repository $Repository
}

function Get-SfCommentLimitState {
    <#
        GitHub's limit on who can comment in -Repository (SF-STRANGER-RUNS-1;
        design section 13, The comment limit). One GET through gh:
        repos/<o>/<r>/interaction-limits. Returns Status, Message and Body,
        as Invoke-SfGhReadAnswer does, with one difference: GitHub says "If
        there are no restrictions, you will see an empty response" (npm
        @octokit/openapi-types 30.0.0, read 2026-12-24; design section 13
        names the page), so a success with no
        text is an empty Body, and a text that is no JSON is a null Body.
        Get-SfCommentLimitLine reads the answer. It writes nothing: the owner
        sets the limit.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository)
    try { $answer = Invoke-SfGitHubCall -Method GET -Path "repos/$Repository/interaction-limits" }
    catch { return [ordered]@{ Status = 0; Message = ''; Body = $null } }
    if (-not $answer.Ok) { return [ordered]@{ Status = $(if ($answer.Status) { [int]$answer.Status } else { 0 }); Message = ''; Body = $null } }
    if ([string]::IsNullOrWhiteSpace([string]$answer.Text)) { return [ordered]@{ Status = 200; Message = ''; Body = @{} } }
    $doc = $null
    try { $doc = ConvertFrom-Json -InputObject ([string]$answer.Text) -AsHashtable -NoEnumerate -ErrorAction Stop } catch { $doc = $null }
    [ordered]@{ Status = 200; Message = ''; Body = $doc }
}

function Get-SfIssueState {
    <#
        Whether issue -Number of a repository is there: found (an issue,
        open or closed), missing (GitHub answered 404, or the number is a pull
        request), or not-known (any other failure).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Number)
    try { $issue = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/issues/$Number" }
    catch {
        if ($_.Exception.Message -match 'HTTP 404') { return 'missing' }
        return 'not-known'
    }
    if ($issue -isnot [System.Collections.IDictionary]) { return 'not-known' }
    if ($issue.ContainsKey('pull_request')) { return 'missing' }
    'found'
}

function Get-SfCopilotStartEnvironmentState {
    <#
        What GitHub says of the GitHub Actions environment that holds the
        token of the Copilot start (SF-COPILOT-AGENT-START-NO-PC-1; design
        section 7, How the Copilot cloud agent starts, The environment).
        GETs through gh, each answer as data (Invoke-SfGhReadAnswer):
          Environment        repos/<o>/<r>/environments/<name>
          Policies           .../deployment-branch-policies, per_page 100,
                             read only when the environment uses selected
                             branches (custom_branch_policies true; GitHub
                             REST "Get an environment" and "List deployment
                             branch policies", read 2026-12-15); else $null
          EnvironmentSecret  .../environments/<name>/secrets/<secret>
          RepositorySecret   repos/<o>/<r>/actions/secrets/<secret>
        Get-SfCopilotStartEnvironmentDecision reads the answers. It writes
        nothing, and it never reads a secret's value: GitHub gives none.
        The reads are those of Get-SfActionsEnvironmentState, which the merge
        environment uses too (the security pass of SF-MERGE-WORKFLOW-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository)
    Get-SfActionsEnvironmentState -Repository $Repository -Environment (Get-SfCopilotStartEnvironmentName) -Secret 'FACTORY_COPILOT_START_TOKEN'
}

function Get-SfMergeEnvironmentState {
    <#
        What GitHub says of the GitHub Actions environment factory-merge that
        holds the key of the merge GitHub App (design section 5, The merge
        identity; the security pass of SF-MERGE-WORKFLOW-1). The reads of
        Get-SfActionsEnvironmentState. Get-SfMergeEnvironmentLine reads the
        answers. It writes nothing, and it never reads the key: GitHub gives
        no secret's value.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository)
    Get-SfActionsEnvironmentState -Repository $Repository -Environment (Get-SfMergeEnvironmentName) -Secret (Get-SfMergeKeySecretName)
}

function Get-SfActionsEnvironmentState {
    <#
        What GitHub says of one GitHub Actions environment that holds one
        secret. GETs through gh, each answer as data (Invoke-SfGhReadAnswer):
          Environment        repos/<o>/<r>/environments/<name>
          Policies           .../deployment-branch-policies, per_page 100,
                             read only when the environment uses selected
                             branches (custom_branch_policies true; GitHub
                             REST "Get an environment" and "List deployment
                             branch policies", read 2026-12-15); else $null
          EnvironmentSecret  .../environments/<name>/secrets/<secret>
          RepositorySecret   repos/<o>/<r>/actions/secrets/<secret>
        Get-SfEnvironmentKeyDecision reads the answers.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9._-]+$')][string]$Environment,
        [Parameter(Mandatory)][ValidatePattern('^[A-Z0-9_]+$')][string]$Secret
    )
    $envName = $Environment
    $secretName = $Secret
    $environmentAnswer = Invoke-SfGhReadAnswer -Path "repos/$Repository/environments/$envName"
    $policies = $null
    $rule = if ($environmentAnswer.Status -eq 200 -and $environmentAnswer.Body -is [System.Collections.IDictionary]) { $environmentAnswer.Body['deployment_branch_policy'] } else { $null }
    if ($rule -is [System.Collections.IDictionary] -and $rule['custom_branch_policies'] -eq $true) {
        $policies = Invoke-SfGhReadAnswer -Path "repos/$Repository/environments/$envName/deployment-branch-policies" -Query @{ per_page = '100' }
    }
    [ordered]@{
        Environment       = $environmentAnswer
        Policies          = $policies
        EnvironmentSecret = (Invoke-SfGhReadAnswer -Path "repos/$Repository/environments/$envName/secrets/$secretName")
        RepositorySecret  = (Invoke-SfGhReadAnswer -Path "repos/$Repository/actions/secrets/$secretName")
    }
}
