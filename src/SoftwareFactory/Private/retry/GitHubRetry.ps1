# The retry rule of the boundary's one GitHub call (SF-RETRY-1; design
# section 14.1). Pure logic: no call leaves the process here. The one call
# that runs gh is Invoke-SfGitHubCall (Private/external/GitHubRest.ps1).
#
# Facts from GitHub's pages, read 2026-11-29:
# - https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api
#   With retry-after, do not retry until that many seconds passed. With
#   x-ratelimit-remaining 0, do not retry until the time in x-ratelimit-reset.
#   With neither, wait at least one minute; if the limit goes on, wait
#   exponentially longer, and throw after a set number of retries. For many
#   POST, PATCH, PUT or DELETE calls, wait at least one second between them.
# - https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api
#   A primary or a secondary rate limit answers 403 or 429; a secondary one
#   has a message that says so. x-ratelimit-reset is UTC epoch seconds. An
#   integration that goes on while it is limited can be banned.
# - Neither page says what to do for a 5xx or for no answer: the 2, 4 and 8
#   second waits are the factory's choice (design section 14.1).

function Get-SfGitHubRetryLimits {
    <#
        The fixed limits of the retry (design section 14.1): at most 3
        retries (4 calls); no wait longer than 60 seconds, because a
        coordinator run has 420 seconds (Get-SfCoordinatorLimits); at least
        1 second between two writes.
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ MaxRetries = 3; MaxWaitSeconds = 60; WriteGapSeconds = 1 }
}

function Set-SfGitHubDeadline {
    <#
        Sets the time (UTC) after which the one GitHub call starts no retry
        wait, or clears it with $null. Start-SfApp sets it to the end of the
        request it answers (design section 11): a retry wait that would pass
        the request's time limit is not made, so the read ends Not known in
        time. It lives in the process only, like the time of the last write.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Sets a value in the module only; nothing outside the process changes.')]
    [CmdletBinding()]
    param([Parameter()][AllowNull()][Nullable[DateTimeOffset]]$Until)
    $script:SfGitHubDeadline = $Until
}

function Get-SfGitHubDeadline {
    <# The time that Set-SfGitHubDeadline set, or $null. #>
    [CmdletBinding()]
    param()
    $script:SfGitHubDeadline
}

function Get-SfGitHubClock {
    <# The time now, in UTC. One function, so tests can move the clock. #>
    [CmdletBinding()]
    [OutputType([DateTimeOffset])]
    param()
    [DateTimeOffset]::UtcNow
}

function Wait-SfGitHubSeconds {
    <# Waits a number of seconds, parts of a second too. One function, so tests never sleep. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][double]$Seconds)
    Start-Sleep -Milliseconds ([int][Math]::Ceiling($Seconds * 1000))
}

function Test-SfGitHubCallRetrySafe {
    <#
        True when one call gives the same result if GitHub gets it twice, so
        the boundary may retry it (design section 14.1): a GET; a label add
        (POST issues/<n>/labels adds to the labels the issue has); a label
        removal (DELETE issues/<n>/labels/<name>); a comment edit (PATCH
        issues/comments/<id>). Every other call is false: a new comment, a
        new issue, a new pull request, a new reference, the merge call.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Method, [Parameter(Mandatory)][string]$Path)
    $repo = 'repos/[^/]+/[^/]+'
    switch -CaseSensitive ($Method) {
        'GET' { return $true }
        'POST' { return ($Path -cmatch "^$repo/issues/[1-9][0-9]*/labels$") }
        'DELETE' { return ($Path -cmatch "^$repo/issues/[1-9][0-9]*/labels/[^/]+$") }
        'PATCH' { return ($Path -cmatch "^$repo/issues/comments/[1-9][0-9]*$") }
    }
    $false
}

function ConvertFrom-SfGhAnswer {
    <#
        Reads what one gh api call gave (its output lines, with the error
        lines as ErrorRecords, and its exit code) into one answer:
        - Ok: the exit code is 0;
        - Status: the HTTP status from the status line that --include gives,
          else from the "(HTTP nnn)" that gh writes to standard error on a
          failure, else $null (GitHub did not answer);
        - Headers: the response headers, with lower-case names (empty when
          the call did not ask for them);
        - Text: the response body alone;
        - Said: the error lines and the body, never the header lines, for a
          message.
        Measured with gh 2.98.0 on 2026-11-29: --include writes the status
        line, the headers and one empty line before the body, on a failure
        too; a failure writes "gh: <message> (HTTP <status>)" to standard
        error.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Lines,
        [Parameter(Mandatory)][int]$ExitCode
    )
    $out = @(@($Lines) | Where-Object { $null -ne $_ -and $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { [string]$_ })
    $errorLines = @(@($Lines) | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() })
    $headers = @{}
    $status = $null
    $at = 0
    # A redirect can give more than one block of headers: read each, keep the last.
    while ($at -lt $out.Count -and $out[$at] -cmatch '^HTTP/[0-9.]+ ([0-9]{3})\b') {
        $status = [int]$Matches[1]
        $headers = @{}
        $at++
        while ($at -lt $out.Count -and $out[$at].Trim() -ne '') {
            $colon = $out[$at].IndexOf(':')
            if ($colon -gt 0) { $headers[$out[$at].Substring(0, $colon).Trim().ToLowerInvariant()] = $out[$at].Substring($colon + 1).Trim() }
            $at++
        }
        $at++
    }
    $body = @(if ($at -lt $out.Count) { $out[$at..($out.Count - 1)] })
    # Said: the error lines and the body, never the header lines.
    $said = ($errorLines + $body) -join ' '
    if ($null -eq $status) {
        $named = [regex]::Match(($errorLines -join ' '), '\(HTTP ([0-9]{3})\)')
        if (-not $named.Success) { $named = [regex]::Match($said, 'HTTP ([0-9]{3})') }
        if ($named.Success) { $status = [int]$named.Groups[1].Value }
    }
    [pscustomobject]@{
        Ok      = ($ExitCode -eq 0)
        Status  = $status
        Headers = $headers
        Text    = ($body -join "`n").Trim()
        Said    = $said
    }
}

function Get-SfGitHubRetryWait {
    <#
        The seconds to wait before retry number -Retry (1, 2 or 3) of a
        failed safe call, or $null when the answer is not retried (design
        section 14.1):
        - a retry follows no answer, a 5xx, a 429, or a 403 for a rate
          limit; every other answer gives $null (404, 409, 422 ...);
        - the wait is retry-after; else, with x-ratelimit-remaining 0, the
          time to 1 second after x-ratelimit-reset; else, for a rate limit,
          60, 120, 240 seconds; else (no answer, a 5xx) 2, 4, 8 seconds;
        - a wait longer than the longest wait gives $null: the call fails
          now, and the next run tries again.
        A 403 is for a rate limit when x-ratelimit-remaining is 0, when it
        has retry-after, or when GitHub's message says "rate limit".
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Answer,
        [Parameter(Mandatory)][ValidateRange(1, 3)][int]$Retry,
        [Parameter(Mandatory)][DateTimeOffset]$Now
    )
    if ($Answer.Ok) { return $null }
    $limits = Get-SfGitHubRetryLimits
    $headers = $Answer.Headers
    $retryAfter = $null
    $seconds = 0
    if ($headers -and $headers.Contains('retry-after') -and [int]::TryParse([string]$headers['retry-after'], [ref]$seconds) -and $seconds -ge 0) { $retryAfter = $seconds }
    $remainingZero = $headers -and $headers.Contains('x-ratelimit-remaining') -and ([string]$headers['x-ratelimit-remaining']).Trim() -ceq '0'
    $reset = $null
    [long]$epoch = 0
    if ($headers -and $headers.Contains('x-ratelimit-reset') -and [long]::TryParse([string]$headers['x-ratelimit-reset'], [ref]$epoch)) { $reset = $epoch }
    $status = $Answer.Status
    $rateLimit = ($status -eq 429) -or ($status -eq 403 -and ($remainingZero -or $null -ne $retryAfter -or [string]$Answer.Said -match '(?i)rate limit'))
    $serverOrNone = ($null -eq $status) -or ($status -ge 500 -and $status -le 599)
    if (-not ($rateLimit -or $serverOrNone)) { return $null }
    $wait = if ($null -ne $retryAfter) {
        [double]$retryAfter
    }
    elseif ($remainingZero -and $null -ne $reset) {
        [Math]::Max(1.0, [double]($reset - $Now.ToUnixTimeSeconds() + 1))
    }
    elseif ($rateLimit) {
        60.0 * [Math]::Pow(2, $Retry - 1)
    }
    else {
        [Math]::Pow(2, $Retry)
    }
    if ($wait -gt $limits.MaxWaitSeconds) { return $null }
    [double]$wait
}
