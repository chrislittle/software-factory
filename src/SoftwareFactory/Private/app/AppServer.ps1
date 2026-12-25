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
# - Two tokens, new at each start. The launch token is in the fragment of the
#   address Start-SfApp opens; the page trades it once at POST /api/session
#   (header X-Sf-Launch) for the session token. Every /api/ request needs the
#   session token in the header X-Sf-Session. No token is in a cookie: a
#   cookie is not kept apart by port (RFC 6265, section 8.5), so another
#   program on 127.0.0.1 could collect it (SF-APP-LOCAL-1 review).
# - The page and its script hold no data, so they need no token.
# - A fixed list of paths, compared exactly, with no decoding: no path can
#   reach a file outside the list.
# - No CORS header on any answer.
#
# The request hashtable: Method, RawUrl, HostHeader, Origin, SessionHeader,
# LaunchHeader, ContentType, Body (text or $null), BodyTooLarge, and HasBody
# (the request announced a body; the listener reads it only when
# Test-SfAppRequestTakesBody says yes, SF-APP-STALL-1). The session
# hashtable: Port, Token, LaunchToken, LaunchSpent, Repository, AppRoot, and
# Demo (true for Start-SfApp -Demo, SF-APP-DEMO-1: no repository, the example
# data in the list of files, and every /api/ read and write refused).
function Get-SfAppServerFileMap {
    <#
        The fixed list of paths Start-SfApp serves, each with its file under
        src/app and its media type. Nothing else under src/app is served: the
        snapshot file beside the page holds a target's data. With -Demo the
        list adds the example data of the demo mode (SF-APP-DEMO-1), which
        the page reads as a script.
    #>
    [CmdletBinding()]
    param([Parameter()][switch]$Demo)
    $page = @{ File = 'index.html'; ContentType = 'text/html; charset=utf-8' }
    $map = [ordered]@{
        '/'                 = $page
        '/index.html'       = $page
        '/external/data.js' = @{ File = 'external/data.js'; ContentType = 'text/javascript; charset=utf-8' }
    }
    if ($Demo) { $map['/demo/demo-snapshot.js'] = @{ File = 'demo/demo-snapshot.js'; ContentType = 'text/javascript; charset=utf-8' } }
    $map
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

function New-SfAppServerSession {
    <#
        The session of one run: a launch token and a session token, both new
        and different, the launch token not spent. A run for a repository
        names it. A demo run (-Demo, SF-APP-DEMO-1) has no repository, and
        Demo true makes the request rules refuse every read and write of
        GitHub.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Repository')]
    param(
        [Parameter(Mandatory)][int]$Port,
        [Parameter(Mandatory, ParameterSetName = 'Repository')][string]$Repository,
        [Parameter(Mandatory)][string]$AppRoot,
        [Parameter(Mandatory, ParameterSetName = 'Demo')][switch]$Demo
    )
    $token = New-SfAppSessionToken
    $launch = New-SfAppSessionToken
    while ($launch -ceq $token) { $launch = New-SfAppSessionToken }
    $name = if ($Demo) { $null } else { $Repository }
    @{ Port = $Port; Token = $token; LaunchToken = $launch; LaunchSpent = $false; Repository = $name; AppRoot = $AppRoot; Demo = [bool]$Demo }
}

function Get-SfAppLaunchUrl {
    <#
        The address Start-SfApp opens: the launch token in the fragment, which
        a browser never sends in a request. With -Demo the address has
        ?demo, which puts the page in the demo mode (SF-APP-DEMO-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][int]$Port, [Parameter(Mandatory)][string]$LaunchToken, [Parameter()][switch]$Demo)
    $query = if ($Demo) { '?demo' } else { '' }
    "$(Get-SfAppListenerPrefix -Port $Port)$query#launch=$LaunchToken"
}

function Use-SfAppLaunchToken {
    <#
        Spends the launch token of the session when the given token is it and
        it is not spent yet. A wrong token is refused and spends nothing, so a
        guess cannot lock the owner out. Gives Ok and Reason.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Session, [Parameter()][AllowNull()][AllowEmptyString()][string]$Given)
    if ($Session['LaunchSpent']) {
        # SF-APP-STALL-1 (review finding SR-10): another program can read the
        # address and spend the token first. That program then holds this
        # run's session, so the owner stops this run before a new one.
        return [pscustomobject]@{ Ok = $false; Reason = 'The address of Start-SfApp works once, and a program used it before. Another program can have taken the session. Stop Start-SfApp and start it again.' }
    }
    if (-not (Test-SfAppSessionToken -Given $Given -Token $Session['LaunchToken'])) {
        return [pscustomobject]@{ Ok = $false; Reason = 'The launch token is wrong.' }
    }
    $Session['LaunchSpent'] = $true
    [pscustomobject]@{ Ok = $true; Reason = $null }
}

function New-SfAppSessionAnswer {
    <# The answer to POST /api/session, in the shape of schemas/app-session.schema.json. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Token)
    [ordered]@{ schemaVersion = 1; session = $Token }
}

function Get-SfAppRequestDeadline {
    <# The time limit of one request: 120 seconds from now, and never past the end of the run. #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param([Parameter(Mandatory)][datetime]$Until, [Parameter()][datetime]$Now = [DateTime]::UtcNow, [int]$Seconds = 120)
    $limit = $Now.AddSeconds($Seconds)
    if ($Until -lt $limit) { return $Until }
    $limit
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
        4. POST /api/session, with an Origin: the session (the dispatcher
           checks the launch token, which works once).
        5. Any other /api/ path needs the session token in the header
           X-Sf-Session (403). A demo session refuses every one of them
           (403, SF-APP-DEMO-1). Then /api/snapshot (GET) and /api/action
           (POST, with an Origin and a JSON body; 403, 415).
        6. The fixed list of files (GET), with no token. A demo session adds
           the example data.
        A known path with another method is 405; any other path is 404.
        Gives Outcome (refuse, session, file, snapshot or action), Status,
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
    $method = [string]$Request['Method']

    if ($path -ceq '/api/session') {
        if ($method -cne 'POST') { return (& $refuse 405 'Start-SfApp gives a session only with POST.') }
        if (-not $hasOrigin) { return (& $refuse 403 'A POST must have the Origin of Start-SfApp.') }
        return (& $allow 'session' 200 $null $null)
    }
    if ($path.StartsWith('/api/', [System.StringComparison]::Ordinal)) {
        # Every data read and every write needs the session token, in its
        # header, before anything else is said about the request.
        if (-not (Test-SfAppSessionToken -Given $Request['SessionHeader'] -Token $Session['Token'])) {
            return (& $refuse 403 'The request has no session token, or a wrong one.')
        }
        # SF-APP-DEMO-1: the demo reads its example data from a script file.
        # It reads no snapshot and takes no action, so no page can show the
        # example data as a target's data, and nothing reaches GitHub.
        if ($Session['Demo']) {
            return (& $refuse 403 'Start-SfApp runs the demo. The demo reads nothing from GitHub and writes nothing to GitHub.')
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
        return (& $refuse 404 'Start-SfApp does not serve this path.')
    }
    # The page and its script hold no data, so they need no token. The
    # example data of the demo is no target's data.
    $map = Get-SfAppServerFileMap -Demo:([bool]$Session['Demo'])
    foreach ($key in $map.Keys) {
        if ($path -ceq $key) {
            if ($method -cne 'GET') { return (& $refuse 405 'Start-SfApp serves a file only with GET.') }
            return (& $allow 'file' 200 $map[$key].File $map[$key].ContentType)
        }
    }
    & $refuse 404 'Start-SfApp does not serve this path.'
}
function Test-SfAppRequestTakesBody {
    <#
        True only when the listener may read the body of the request: the
        request passed every check of Get-SfAppRequestCheck from its headers
        (the Host, the Origin, the session token, the path, the method and the
        media type), and its path takes a body. Only POST /api/action takes
        one. SF-APP-STALL-1 (review finding SR-09): a body read before the
        checks let any program on the PC hold the one loop of Start-SfApp
        with a body that never came.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Request,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Session
    )
    $check = Get-SfAppRequestCheck -Request $Request -Session $Session
    $check.Outcome -ceq 'action'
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
    <#
        What Start-SfApp prints at the start, for the owner. It never holds a
        token: Write-Host output goes into a transcript (measured 2026-11-29).
        Opened says whether the browser opened.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Repository')]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Repository')][string]$Repository,
        [Parameter(Mandatory, ParameterSetName = 'Demo')][switch]$Demo,
        [Parameter(Mandatory)][int]$Port,
        [Parameter(Mandatory)][datetime]$Until,
        [Parameter(Mandatory)][ValidateSet('opened', 'failed', 'not-asked')][string]$Browser
    )
    $stop = $Until.ToUniversalTime().ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    $lines = [System.Collections.Generic.List[string]]::new()
    if ($Demo) {
        $lines.Add("Start-SfApp serves the demo of the Software Factory app on this PC only, at $(Get-SfAppListenerPrefix -Port $Port).")
        $lines.Add('The demo shows example data. It reads nothing on GitHub and writes nothing on GitHub.')
    }
    else {
        $lines.Add("Start-SfApp serves the Software Factory app for $Repository on this PC only, at $(Get-SfAppListenerPrefix -Port $Port).")
    }
    if ($Browser -eq 'opened') {
        $lines.Add('Start-SfApp opened the app in your browser. Its address works once.')
    }
    else {
        if ($Browser -eq 'failed') { $lines.Add('Start-SfApp could not open the browser.') }
        $lines.Add('Open the address below these lines in a browser on this PC. It works once.')
        $lines.Add('Do not give it to another person. A transcript of this window does not keep it.')
    }
    $lines.Add("Start-SfApp stops at $stop UTC. Press Ctrl+C to stop it before then.")
    $lines.ToArray()
}
