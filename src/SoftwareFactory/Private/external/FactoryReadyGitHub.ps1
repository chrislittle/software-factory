# The reads of the bootstrap's branch protection line and of
# Test-SfFactoryReady that Invoke-SfGitHubRest cannot give (SF-INSTALL-NOVICE-1;
# CLAUDE.md hard rule 2).
#
# Invoke-SfGitHubRest throws on a failed call with the HTTP status only. The
# answer to "get branch protection" needs GitHub's message too: HTTP 403 with
# the plan message means "not protected", and any other 403 is not known
# (BranchProtection.ps1). So this file calls gh itself, for those GETs.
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
    param([Parameter(Mandatory)][ValidatePattern('^repos/[^/]+/[^/]+/')][string]$Path)
    try {
        $allLines = @(& gh api --method GET -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' $Path 2>&1)
        $exit = $LASTEXITCODE
    }
    catch { return [ordered]@{ Status = 0; Message = ''; Body = $null } }
    $out = (@($allLines | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) -join "`n").Trim()
    $err = @($allLines | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() }) -join ' '
    $doc = $null
    try { if ($out) { $doc = ConvertFrom-Json -InputObject $out -AsHashtable -NoEnumerate -ErrorAction Stop } } catch { $doc = $null }
    if ($exit -eq 0) { return [ordered]@{ Status = 200; Message = ''; Body = $doc } }
    $message = if ($doc -is [System.Collections.IDictionary]) { [string]$doc['message'] } else { '' }
    $statusText = [regex]::Match("$err $out", 'HTTP (\d{3})').Groups[1].Value
    [ordered]@{ Status = $(if ($statusText) { [int]$statusText } else { 0 }); Message = $message; Body = $null }
}

function Get-SfBranchProtectionState {
    <#
    .SYNOPSIS
        Reads whether one branch of a repository is protected.
    .DESCRIPTION
        Two GETs through gh: the classic rule
        (repos/<o>/<r>/branches/<branch>/protection) and the active ruleset
        rules (repos/<o>/<r>/rules/branches/<branch>; review round 1). Only
        the first page of rules is read: one rule is enough to say
        protected. Returns State (protected, not-protected, not-known) and
        Reason. A call that fails in any way is not known, never "not
        protected" (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][string]$Branch
    )
    $branchPath = ($Branch -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $classicAnswer = Invoke-SfGhReadAnswer -Path "repos/$Repository/branches/$branchPath/protection"
    $classic = ConvertTo-SfBranchProtectionState -Status $classicAnswer.Status -Message $classicAnswer.Message
    $rulesAnswer = Invoke-SfGhReadAnswer -Path "repos/$Repository/rules/branches/$branchPath"
    $count = if ($rulesAnswer.Status -eq 200 -and $rulesAnswer.Body -is [System.Collections.IList]) { $rulesAnswer.Body.Count } else { -1 }
    $rules = ConvertTo-SfBranchRulesState -Status $rulesAnswer.Status -Message $rulesAnswer.Message -RuleCount $count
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
