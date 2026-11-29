# The one call to the GitHub REST interface through gh (CLAUDE.md hard rule 2).
#
# REST only: GraphQL is refused from Claude Code routines (design section 5,
# measured 2026-11-29), so the factory uses one kind of call everywhere.
# Facts about gh come from `gh api --help` (gh 2.98.0, read 2026-11-28):
# --method GET sends -f fields as the query string; --paginate --slurp gives
# every page as one outer JSON array; --input <file> sends a body.
#
# GET and POST on a repository path (SF-BOOTSTRAP-1). PATCH and DELETE only
# for the two changes the coordinator makes that GET and POST cannot
# (SF-COORDINATOR-1): the edit of one issue comment (its one status comment)
# and the removal of one label from one issue. Nothing that goes through here
# can change or delete a git reference, and PUT (the merge call) is not a
# method here at all. A caller that needs more adds the method or the path
# shape here, with a test (tests/unit/GitHubRest.Tests.ps1 holds every pair).
#
# --include (gh api --help, gh 2.98.0): the status line and the headers come
# before the body, so the retry can read retry-after and x-ratelimit-*
# (SF-RETRY-1).

function Test-SfGitHubRestCall {
    <#
        True when one method and path pair may go through Invoke-SfGitHubRest.
        PATCH: repos/<owner>/<repo>/issues/comments/<id>. DELETE:
        repos/<owner>/<repo>/issues/<number>/labels/<name>, where the name is
        one escaped path part that is not . or .. (plain or escaped). The
        owner and the repository are GitHub names, never . or ..
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Method, [Parameter(Mandatory)][string]$Path)
    $repo = 'repos/(?!\.{1,2}/)[A-Za-z0-9-]+/(?!\.{1,2}/)[A-Za-z0-9._-]+'
    switch ($Method) {
        'GET' { return $true }
        'POST' { return $true }
        'PATCH' { return ($Path -cmatch "^$repo/issues/comments/[1-9][0-9]*$") }
        'DELETE' { return ($Path -cmatch "^$repo/issues/[1-9][0-9]*/labels/(?!(?:\.|%2[Ee]){1,2}$)[^/]+$") }
    }
    $false
}

# The ONE place that runs gh (SF-RETRY-1; design section 14.1).
# Invoke-SfGitHubCall makes the call, retries a safe call by the retry rule
# (Private/retry/GitHubRetry.ps1), and keeps 1 second between two writes.
# Invoke-SfGitHubRest, the merge call, the merge command's two issue writes,
# the branch protection read and the app snapshot reads all go through it;
# tests/unit/GitHubRetry.Tests.ps1 fails when any other function runs gh.
#
# The time of the last write lives in the module, for this process only: it
# spaces calls, and it is never the state of a job (CLAUDE.md hard rule 3).
$script:SfGitHubLastWrite = $null
# The deadline of Set-SfGitHubDeadline: the end of the app request that runs.
$script:SfGitHubDeadline = $null

function Invoke-SfGitHubCall {
    <#
    .SYNOPSIS
        Makes one GitHub REST call through gh, with the retry of design
        section 14.1, and gives back the answer. It never throws for an
        answer GitHub gave.
    .DESCRIPTION
        The answer has Ok, Status (or $null: GitHub did not answer), Headers,
        Text (the body), Said and Calls (how many gh calls were made).
        - A call that Test-SfGitHubCallRetrySafe names is retried at most 3
          times, after the wait Get-SfGitHubRetryWait gives. Any other call
          (a new comment, a new pull request, the merge call) is made once:
          an error after it can come after GitHub took it, so it is Not
          known, and the caller reads before it acts again.
        - Every call that is not a GET waits until 1 second has passed since
          the last write.
        - A call that is not paged asks gh for the headers (--include), so
          the wait can read retry-after and x-ratelimit-*. A paged call
          cannot: gh puts the headers into the JSON (measured with gh 2.98.0
          on 2026-11-29).
        - A retry wait that would pass the deadline of Set-SfGitHubDeadline
          (the end of an app request) is not made.
        - A failure that gh throws (gh is not there) is not an answer: it
          goes to the caller at once, with no retry.
        The caller checks the method and the path first: this function
        sends what it is given. Only Invoke-SfGitHubMergeCall sends PUT.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Method,
        [Parameter(Mandatory)][string]$Path,
        [System.Collections.IDictionary]$Query = @{},
        [object]$Body = $null,
        [switch]$Paginate
    )
    $limits = Get-SfGitHubRetryLimits
    $safe = Test-SfGitHubCallRetrySafe -Method $Method -Path $Path
    $isWrite = $Method -cne 'GET'
    $ghArgs = [System.Collections.Generic.List[string]]::new()
    foreach ($a in 'api', '--method', $Method, '-H', 'Accept: application/vnd.github+json', '-H', 'X-GitHub-Api-Version: 2022-11-28') { $ghArgs.Add($a) }
    foreach ($k in @($Query.Keys | Sort-Object)) { $ghArgs.Add('-f'); $ghArgs.Add("$k=$($Query[$k])") }
    if ($Paginate) { $ghArgs.Add('--paginate'); $ghArgs.Add('--slurp') } else { $ghArgs.Add('--include') }
    $bodyFile = $null
    try {
        if ($null -ne $Body) {
            $bodyFile = Join-Path ([System.IO.Path]::GetTempPath()) ('sf-gh-body-' + [guid]::NewGuid().ToString('n') + '.json')
            [System.IO.File]::WriteAllText($bodyFile, (ConvertTo-Json -InputObject $Body -Depth 20 -Compress), [System.Text.UTF8Encoding]::new($false))
            $ghArgs.Add('--input'); $ghArgs.Add($bodyFile)
        }
        $ghArgs.Add($Path)
        $calls = 0
        # A fixed limit: at most 1 + MaxRetries calls.
        while ($true) {
            if ($isWrite -and $null -ne $script:SfGitHubLastWrite) {
                $since = ((Get-SfGitHubClock) - $script:SfGitHubLastWrite).TotalSeconds
                if ($since -lt $limits.WriteGapSeconds) { Wait-SfGitHubSeconds -Seconds ($limits.WriteGapSeconds - $since) }
            }
            $calls++
            try { $allLines = @(& gh @ghArgs 2>&1) }
            finally { if ($isWrite) { $script:SfGitHubLastWrite = Get-SfGitHubClock } }
            $answer = ConvertFrom-SfGhAnswer -Lines $allLines -ExitCode $LASTEXITCODE
            $answer | Add-Member -NotePropertyName Calls -NotePropertyValue $calls
            if ($answer.Ok -or -not $safe -or $calls -gt $limits.MaxRetries) { return $answer }
            $wait = Get-SfGitHubRetryWait -Answer $answer -Retry $calls -Now (Get-SfGitHubClock)
            if ($null -eq $wait) { return $answer }
            # A wait that would pass the deadline (the end of an app request)
            # is not made: the call ends now, and the read is Not known.
            $deadline = Get-SfGitHubDeadline
            if ($null -ne $deadline -and (Get-SfGitHubClock).AddSeconds($wait) -ge $deadline) { return $answer }
            Wait-SfGitHubSeconds -Seconds $wait
        }
    }
    finally {
        if ($bodyFile -and (Test-Path -LiteralPath $bodyFile)) { Remove-Item -LiteralPath $bodyFile -Force }
    }
}

function Invoke-SfGitHubRest {
    <#
    .SYNOPSIS
        Calls the GitHub REST interface through gh and gives back the parsed JSON.
    .DESCRIPTION
        -Query: fields of a GET, sent as the query string. -Body: a document
        for a POST, sent through a file. -Paginate: read every page and give
        back one list. The call goes through Invoke-SfGitHubCall, which
        retries a safe call (design section 14.1). A call that still fails
        throws "GitHub answered HTTP <code> for <method> <path>." (or
        "GitHub did not answer" when gh gives no status): a failed read is
        never an empty answer (hard rule 13).
        PATCH and DELETE go through only for the path shapes
        Test-SfGitHubRestCall names; any other pair throws before gh runs.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('GET', 'POST', 'PATCH', 'DELETE')][string]$Method,
        # Only a repository path, or user (the account gh runs as): a caller
        # cannot reach another endpoint family (SF-BOOTSTRAP-1 review).
        [Parameter(Mandatory)][ValidatePattern('^(repos/[^/]+/[^/]+(/|$)|user$)')][string]$Path,
        [System.Collections.IDictionary]$Query = @{},
        [object]$Body = $null,
        [switch]$Paginate
    )
    if (-not (Test-SfGitHubRestCall -Method $Method -Path $Path)) {
        throw "The factory does not send $Method $Path to GitHub. PATCH and DELETE are only for an issue comment and an issue label."
    }
    $answer = Invoke-SfGitHubCall -Method $Method.ToUpperInvariant() -Path $Path -Query $Query -Body $Body -Paginate:$Paginate
    if (-not $answer.Ok) {
        if ($answer.Status) { throw "GitHub answered HTTP $($answer.Status) for $Method $Path." }
        throw "GitHub did not answer $Method ${Path}: $($answer.Said)"
    }
    $text = $answer.Text
    if (-not $text) { return $null }
    $parsed = ConvertFrom-Json -InputObject $text -AsHashtable -NoEnumerate -Depth 64
    if ($Paginate) {
        # --slurp gives an array of pages; a list endpoint gives each page as an array.
        return @(foreach ($page in $parsed) { foreach ($item in @($page)) { $item } })
    }
    $parsed
}