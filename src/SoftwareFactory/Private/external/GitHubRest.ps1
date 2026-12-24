# The one call to the GitHub REST interface through gh (CLAUDE.md hard rule 2).
#
# REST only: GraphQL is refused from Claude Code routines (design section 5,
# measured 2026-11-29), so the factory uses one kind of call everywhere.
# Facts about gh come from `gh api --help` (gh 2.98.0, read 2026-11-28):
# --method GET sends -f fields as the query string; --paginate --slurp gives
# every page as one outer JSON array; --input <file> sends a body.
#
# A GET changes nothing, so it needs no list. Every other call must be on the
# list in Get-SfGitHubWriteShape: its method and the exact shape of its path
# (SF-COORDINATOR-1 for PATCH and DELETE, SF-REST-POST-PATHS-1 for the rest;
# design section 14.1). Invoke-SfGitHubRest and Invoke-SfGitHubCall both
# check it before gh runs. The one line that changes a branch that exists is
# the merge call (PUT), and Invoke-SfGitHubRest does not take PUT at all.
#
# --include (gh api --help, gh 2.98.0): the status line and the headers come
# before the body, so the retry can read retry-after and x-ratelimit-*
# (SF-RETRY-1).

function Get-SfGitHubWriteShape {
    <#
        THE LIST: every call that is not a GET and that the factory sends to
        GitHub. Each line is a regular expression for one method, one space
        and one path. Test-SfGitHubRestCall holds a call to the whole line.

        A NEW CALL ADDS ONE LINE HERE AND ONE CASE IN
        tests/unit/GitHubRest.Tests.ps1. That file fails when a call in src/
        or tools/ is not on the list, and when the list has a line that no
        call uses. Make the line as narrow as the call: literal words, $number
        for a number, and never .* or [^/]+.

        Each POST and the PUT is in GitHub's own OpenAPI description of its
        REST interface (github/rest-api-description at commit 969698b,
        descriptions/api.github.com, read 2026-12-24). The page that the
        description names for each line is at docs.github.com/rest/ and the
        address after the line. The pages themselves were not read that day.

        NOT ON THE LIST, because each one changes a branch: POST
        /repos/{owner}/{repo}/merges ("Merge a branch",
        branches/branches#merge-a-branch) and POST
        /repos/{owner}/{repo}/merge-upstream ("Sync a fork branch with the
        upstream repository"), from the same description.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    # The owner and the repository are GitHub names, never . or .. (the name
    # of an owner has no dot at all).
    $repo = 'repos/[A-Za-z0-9-]+/(?!\.{1,2}/)[A-Za-z0-9._-]+'
    $number = '[1-9][0-9]*'
    # One escaped path part, as [uri]::EscapeDataString gives it, that is not
    # . or .. (plain or escaped).
    $label = '(?!(?:\.|%2[Ee]){1,2}\z)(?:[A-Za-z0-9_.~-]|%[0-9A-Fa-f]{2})+'

    "POST $repo/issues"                                                  # issues/issues#create-an-issue
    "POST $repo/issues/$number/comments"                                 # issues/comments#create-an-issue-comment
    "POST $repo/issues/$number/labels"                                   # issues/labels#add-labels-to-an-issue
    "POST $repo/issues/$number/assignees"                                # issues/assignees#add-assignees-to-an-issue
    "POST $repo/labels"                                                  # issues/labels#create-a-label
    "POST $repo/pulls"                                                   # pulls/pulls#create-a-pull-request
    "POST $repo/git/trees"                                               # git/trees#create-a-tree
    "POST $repo/git/commits"                                             # git/commits#create-a-commit
    "POST $repo/git/refs"                                                # git/refs#create-a-reference
    "POST $repo/actions/workflows/factory-merge\.yml/dispatches"         # actions/workflows#create-a-workflow-dispatch-event
    "POST $repo/actions/workflows/factory-test-record\.yml/dispatches"   # the same page
    "POST $repo/actions/workflows/factory-decider\.yml/dispatches"       # the same page
    "PATCH $repo/issues/comments/$number"                                # issues/comments, read 2026-11-29 (CoordinatorGitHub.ps1)
    "DELETE $repo/issues/$number/labels/$label"                          # issues/labels, read 2026-11-29 (CoordinatorGitHub.ps1)
    "PUT $repo/pulls/$number/merge"                                      # pulls/pulls#merge-a-pull-request; only Invoke-SfGitHubMergeCall
}

function Test-SfGitHubRestCall {
    <#
        True when the factory may send one method and path pair to GitHub: a
        GET, or a call that matches one whole line of Get-SfGitHubWriteShape.
        The method and the path are compared character by character: post is
        not POST. \A and \z are the true start and end of the text ($ also
        matches before a last line break). -cmatch reads GET, not -ceq:
        PowerShell compares two strings by the rules of a culture, which can
        ignore a character such as the soft hyphen.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Method, [Parameter(Mandatory)][string]$Path)
    if ($Method -cmatch '\AGET\z') { return $true }
    foreach ($shape in Get-SfGitHubWriteShape) {
        if ("$Method $Path" -cmatch "\A(?:$shape)\z") { return $true }
    }
    $false
}

function Assert-SfGitHubCallAllowed {
    <# Throws, with the name of the list to extend, when the factory does not send this call (Test-SfGitHubRestCall). #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Method, [Parameter(Mandatory)][string]$Path)
    if (Test-SfGitHubRestCall -Method $Method -Path $Path) { return }
    throw "The factory does not send $Method $Path to GitHub. The call is not on the list in Get-SfGitHubWriteShape (src/SoftwareFactory/Private/external/GitHubRest.ps1). A new call needs one line in that list and one case in tests/unit/GitHubRest.Tests.ps1."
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
        A call that is not a GET, and not on the list in
        Get-SfGitHubWriteShape, throws before gh runs. The method must be in
        capital letters. Only Invoke-SfGitHubMergeCall sends PUT.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Method,
        [Parameter(Mandatory)][string]$Path,
        [System.Collections.IDictionary]$Query = @{},
        [object]$Body = $null,
        [switch]$Paginate
    )
    Assert-SfGitHubCallAllowed -Method $Method -Path $Path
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
        A call that is not a GET, and not on the list in
        Get-SfGitHubWriteShape, throws before gh runs.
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
    Assert-SfGitHubCallAllowed -Method $Method.ToUpperInvariant() -Path $Path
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