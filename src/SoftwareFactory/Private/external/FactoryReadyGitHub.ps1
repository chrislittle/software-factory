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
        complete list. Returns State (protected, incomplete, not-protected,
        not-known), Reason, Missing and Unknown (Join-SfBranchProtectionState).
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
    $pageSize = 100
    $pageLimit = 10
    $all = [System.Collections.Generic.List[object]]::new()
    $rules = $null
    # A fixed limit: at most $pageLimit reads.
    for ($page = 1; $page -le $pageLimit; $page++) {
        $rulesAnswer = Invoke-SfGhReadAnswer -Path "repos/$Repository/rules/branches/$branchPath" -Query ([ordered]@{ per_page = $pageSize; page = $page })
        if ($rulesAnswer.Status -ne 200 -or $rulesAnswer.Body -isnot [System.Collections.IList]) {
            $rules = ConvertTo-SfBranchRulesState -Status $rulesAnswer.Status -Message $rulesAnswer.Message -Rules $null
            break
        }
        foreach ($rule in $rulesAnswer.Body) { $all.Add($rule) }
        if ($rulesAnswer.Body.Count -lt $pageSize) {
            $rules = ConvertTo-SfBranchRulesState -Status 200 -Rules $all.ToArray()
            break
        }
    }
    if ($null -eq $rules) {
        $rules = ConvertTo-SfBranchRulesState -Status 0 -Reason "GitHub gave $pageLimit pages of $pageSize ruleset rules. The factory reads no more, so the list is not complete."
    }
    Join-SfBranchProtectionState -Classic $classic -Rules $rules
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
