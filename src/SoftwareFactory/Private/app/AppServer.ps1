# The rules of Start-SfApp, the local server of the app (SF-APP-LOCAL-1;
# design section 11, The local server). Pure: no call leaves the process
# (CLAUDE.md hard rule 2). The listener in
# Private/external/AppServerListener.ps1 hands each request over as a plain
# hashtable, and Invoke-SfAppRequest (AppServerRequest.ps1) answers it with
# these rules.
#
# Why each rule (design section 11): any web page in the owner's browser can
# send a request to 127.0.0.1.
# - The Host must be exactly 127.0.0.1:<port>: a page that points its own name
#   at 127.0.0.1 sends its own name as the Host.
# - An Origin, when there is one, must be the server's own; a POST must have
#   one. A page of another site sends its own origin.
# - The session token, new at each start, is in the address that Start-SfApp
#   prints. The first request with it gets a cookie (HttpOnly, SameSite=Strict);
#   every other request needs that cookie. A page of another site has neither.
# - A fixed list of paths, compared exactly, with no decoding: no path can
#   reach a file outside the list.
# - No CORS header on any answer.
#
# The request hashtable: Method, RawUrl, HostHeader, Origin, Cookie,
# ContentType, Body (text or $null), BodyTooLarge.

function Get-SfAppServerFileMap {
    <#
        The fixed list of paths Start-SfApp serves, each with its file under
        src/app and its media type. Nothing else under src/app is served: the
        snapshot file beside the page holds a target's data.
    #>
    [CmdletBinding()]
    param()
    $page = @{ File = 'index.html'; ContentType = 'text/html; charset=utf-8' }
    [ordered]@{
        '/'                 = $page
        '/index.html'       = $page
        '/external/data.js' = @{ File = 'external/data.js'; ContentType = 'text/javascript; charset=utf-8' }
    }
}

function New-SfAppSessionToken {
    <# A new session token: 32 random bytes, as 64 lower-case hex characters. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $bytes = [System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)
    [System.Convert]::ToHexString($bytes).ToLowerInvariant()
}

function Test-SfAppSessionToken {
    <#
        True when the given token is the session token. The bytes compare in
        fixed time, so the time of an answer says nothing about how much of a
        guess was right.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Given, [Parameter(Mandatory)][string]$Token)
    if ([string]::IsNullOrEmpty($Given)) { return $false }
    $a = [System.Text.Encoding]::UTF8.GetBytes($Given)
    $b = [System.Text.Encoding]::UTF8.GetBytes($Token)
    [System.Security.Cryptography.CryptographicOperations]::FixedTimeEquals($a, $b)
}

function Get-SfAppCookieName {
    <# The name of the session cookie. It holds the port, so two runs on one PC do not mix. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][int]$Port)
    "sf_session_$Port"
}

function Get-SfAppCookieValue {
    <#
        The value of one cookie from a Cookie header, or $null. The name
        compares with its case. Two cookies with the name give $null: the
        server cannot say which one the browser means.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$CookieHeader, [Parameter(Mandatory)][string]$Name)
    if ([string]::IsNullOrEmpty($CookieHeader)) { return $null }
    $found = @(foreach ($pair in ($CookieHeader -split ';')) {
            $at = $pair.IndexOf('=')
            if ($at -lt 1) { continue }
            if ($pair.Substring(0, $at).Trim() -ceq $Name) { $pair.Substring($at + 1).Trim() }
        })
    if ($found.Count -ne 1) { return $null }
    $found[0]
}

function Get-SfAppListenerPrefix {
    <# The one address Start-SfApp listens on: 127.0.0.1 and the port, never a name or all addresses. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateRange(1, 65535)][int]$Port)
    "http://127.0.0.1:$Port/"
}

function Get-SfAppResponseHeaders {
    <#
        The headers of every answer. No CORS header, so a page of another
        origin cannot read an answer. The page loads only its own script and
        reads only its own server.
    #>
    [CmdletBinding()]
    param()
    [ordered]@{
        'Cache-Control'           = 'no-store'
        'X-Content-Type-Options'  = 'nosniff'
        'X-Frame-Options'         = 'DENY'
        'Referrer-Policy'         = 'no-referrer'
        # The page has its style and its main script inline (src/app/index.html).
        'Content-Security-Policy' = "default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
    }
}

function Get-SfAppRequestCheck {
    <#
    .SYNOPSIS
        Decides what Start-SfApp does with one request, by the rules of design
        section 11, in this order.
    .DESCRIPTION
        1. The Host must be exactly 127.0.0.1:<port> (403).
        2. An Origin, when there is one, must be http://127.0.0.1:<port> (403).
        3. The address must be a path (400).
        4. GET /?session=<token>: the right token gives the cookie (exchange,
           303); a wrong one is refused (403).
        5. Every other request needs the session cookie (403).
        6. The route: the fixed list of files (GET), /api/snapshot (GET),
           /api/action (POST, with an Origin and a JSON body; 403, 415). A
           known path with another method is 405; any other path is 404.
        Gives Outcome (refuse, exchange, file, snapshot or action), Status,
        Reason, and for a file its File and ContentType.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Request,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Session
    )
    $port = [int]$Session['Port']
    $refuse = {
        param([int]$Status, [string]$Reason)
        [pscustomobject]@{ Outcome = 'refuse'; Status = $Status; Reason = $Reason; File = $null; ContentType = $null }
    }
    $allow = {
        param([string]$Outcome, [int]$Status, [string]$File, [string]$ContentType)
        [pscustomobject]@{ Outcome = $Outcome; Status = $Status; Reason = $null; File = $File; ContentType = $ContentType }
    }

    $hostHeader = [string]$Request['HostHeader']
    if ($hostHeader -cne "127.0.0.1:$port") { return (& $refuse 403 'The Host of the request is not the address of Start-SfApp.') }
    $origin = $Request['Origin']
    $hasOrigin = -not [string]::IsNullOrEmpty($origin)
    if ($hasOrigin -and $origin -cne "http://127.0.0.1:$port") { return (& $refuse 403 'The Origin of the request is not Start-SfApp.') }

    $rawUrl = [string]$Request['RawUrl']
    if (-not $rawUrl.StartsWith('/')) { return (& $refuse 400 'The request does not name a path.') }
    $at = $rawUrl.IndexOf('?')
    $path = if ($at -ge 0) { $rawUrl.Substring(0, $at) } else { $rawUrl }
    $query = if ($at -ge 0) { $rawUrl.Substring($at + 1) } else { '' }
    $method = [string]$Request['Method']

    if ($path -ceq '/' -and $query -cmatch '^session=(.*)$') {
        if ($method -ceq 'GET' -and (Test-SfAppSessionToken -Given $Matches[1] -Token $Session['Token'])) {
            return (& $allow 'exchange' 303 $null $null)
        }
        return (& $refuse 403 'The session token in the address is wrong.')
    }

    $cookie = Get-SfAppCookieValue -CookieHeader $Request['Cookie'] -Name (Get-SfAppCookieName -Port $port)
    if (-not (Test-SfAppSessionToken -Given $cookie -Token $Session['Token'])) {
        return (& $refuse 403 'The request has no session token, or a wrong one.')
    }

    if ($path -ceq '/api/snapshot') {
        if ($method -cne 'GET') { return (& $refuse 405 'Start-SfApp reads the snapshot only with GET.') }
        return (& $allow 'snapshot' 200 $null $null)
    }
    if ($path -ceq '/api/action') {
        if ($method -cne 'POST') { return (& $refuse 405 'Start-SfApp takes an action only with POST.') }
        if (-not $hasOrigin) { return (& $refuse 403 'A POST must have the Origin of Start-SfApp.') }
        $mediaType = ([string]$Request['ContentType'] -split ';')[0].Trim()
        if ($mediaType -ne 'application/json') { return (& $refuse 415 'Start-SfApp takes an action only as JSON.') }
        return (& $allow 'action' 200 $null $null)
    }
    $map = Get-SfAppServerFileMap
    foreach ($key in $map.Keys) {
        if ($path -ceq $key) {
            if ($method -cne 'GET') { return (& $refuse 405 'Start-SfApp serves a file only with GET.') }
            return (& $allow 'file' 200 $map[$key].File $map[$key].ContentType)
        }
    }
    & $refuse 404 'Start-SfApp does not serve this path.'
}

function Get-SfAppActionNames {
    <# The owner actions Start-SfApp knows, in the order of the app-action schema. #>
    [CmdletBinding()]
    param()
    @('pause', 'resume')
}

function Get-SfAppActionPlan {
    <#
        The one GitHub REST call of one owner action, or $null for a name
        that is not in the list. Label is the label on the control issue,
        Write is add or remove, and Want is what the merge proof must read
        after the write for the action to be done.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Action)
    if ($Action -ceq 'pause') { return [pscustomobject]@{ Action = 'pause'; Label = 'factory:paused'; Write = 'add'; Want = $true } }
    if ($Action -ceq 'resume') { return [pscustomobject]@{ Action = 'resume'; Label = 'factory:paused'; Write = 'remove'; Want = $false } }
    $null
}

function ConvertFrom-SfAppActionRequest {
    <#
        Reads the body of POST /api/action as an app-action document
        (schemas/app-action.schema.json): exactly the fields schemaVersion (1)
        and action (a name from Get-SfAppActionNames). Gives Ok and Action,
        or Ok false with the reason. A field name given two times is
        refused: ConvertFrom-Json keeps the last value with no error.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    $no = { param($why) [pscustomobject]@{ Ok = $false; Action = $null; Reason = $why } }
    if ([string]::IsNullOrWhiteSpace($Body)) { return (& $no 'The request has no body.') }
    if (Test-SfJsonDuplicateName -Json $Body) { return (& $no 'The request names one field two times.') }
    try { $doc = ConvertFrom-Json -InputObject $Body -AsHashtable -NoEnumerate -Depth 5 -ErrorAction Stop }
    catch { return (& $no 'The request is not valid JSON.') }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $no 'The request is not one JSON object.') }
    $keys = @($doc.Keys | ForEach-Object { [string]$_ } | Sort-Object -CaseSensitive)
    if (($keys -join ',') -cne 'action,schemaVersion') { return (& $no 'The request must have exactly the fields schemaVersion and action.') }
    $version = $doc['schemaVersion']
    if (($version -isnot [int] -and $version -isnot [long]) -or $version -ne 1) { return (& $no 'The request is not app-action version 1.') }
    $action = $doc['action']
    if ($action -isnot [string] -or (Get-SfAppActionNames) -cnotcontains $action) { return (& $no 'Start-SfApp knows only the actions pause and resume.') }
    [pscustomobject]@{ Ok = $true; Action = $action; Reason = $null }
}

function New-SfAppActionAnswer {
    <# One answer to an owner action, in the shape of schemas/app-action-answer.schema.json. #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Action,
        [Parameter(Mandatory)][ValidateSet('done', 'refused', 'not-known')][string]$Result,
        [Parameter()][AllowNull()][object]$Paused,
        [Parameter(Mandatory)][string[]]$Lines
    )
    $known = if ((Get-SfAppActionNames) -ccontains $Action) { $Action } else { $null }
    $pausedValue = if ($Paused -is [bool]) { $Paused } else { $null }
    [ordered]@{ schemaVersion = 1; action = $known; result = $Result; paused = $pausedValue; lines = @($Lines) }
}

function Get-SfAppStartLines {
    <# What Start-SfApp prints at the start, for the owner. #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][int]$Port,
        [Parameter(Mandatory)][string]$Token,
        [Parameter(Mandatory)][datetime]$Until
    )
    $stop = $Until.ToUniversalTime().ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    @(
        "Start-SfApp serves the Software Factory app for $Repository on this PC only."
        'Open this address in your browser:'
        "$(Get-SfAppListenerPrefix -Port $Port)?session=$Token"
        'Do not give this address to another person. It holds the session token.'
        "Start-SfApp stops at $stop UTC. Press Ctrl+C to stop it before then."
    )
}
