# The reads of the bootstrap's branch protection line and of
# Test-SfFactoryReady that Invoke-SfGitHubRest cannot give (SF-INSTALL-NOVICE-1;
# CLAUDE.md hard rule 2).
#
# Invoke-SfGitHubRest throws on a failed call with the HTTP status only. The
# answer to "get branch protection" needs GitHub's message too: HTTP 403 with
# the plan message means "not protected", and any other 403 is not known
# (BranchProtection.ps1). So this file calls gh itself, for that one GET.
# Facts about gh (gh 2.98.0, measured 2026-11-29): on HTTP 403 it prints the
# answer's JSON on standard output, "gh: <message> (HTTP 403)" on standard
# error, and exits 1.
#
# Reads only. Nothing here writes to GitHub.

function Get-SfBranchProtectionState {
    <#
    .SYNOPSIS
        Reads whether one branch of a repository has branch protection.
    .DESCRIPTION
        One GET of repos/<o>/<r>/branches/<branch>/protection through gh.
        Returns State (protected, not-protected, not-known) and Reason. A
        call that fails in any way is not known, never "not protected"
        (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][string]$Branch
    )
    $branchPath = ($Branch -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    try {
        $allLines = @(& gh api --method GET -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' "repos/$Repository/branches/$branchPath/protection" 2>&1)
        $exit = $LASTEXITCODE
    }
    catch {
        return [ordered]@{ State = 'not-known'; Reason = "GitHub did not answer. $($_.Exception.Message)" }
    }
    $out = (@($allLines | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) -join "`n").Trim()
    $err = @($allLines | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() }) -join ' '
    if ($exit -eq 0) { return (ConvertTo-SfBranchProtectionState -Status 200) }
    $message = ''
    try {
        $doc = ConvertFrom-Json -InputObject $out -AsHashtable -ErrorAction Stop
        if ($doc -is [System.Collections.IDictionary]) { $message = [string]$doc['message'] }
    }
    catch { $message = '' }
    $statusText = [regex]::Match("$err $out", 'HTTP (\d{3})').Groups[1].Value
    $status = if ($statusText) { [int]$statusText } else { 0 }
    ConvertTo-SfBranchProtectionState -Status $status -Message $message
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
