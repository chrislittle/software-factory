# The listener of Start-SfApp (SF-APP-LOCAL-1; design section 11, The local
# server). It opens a network port, so it lives in the boundary folder
# (CLAUDE.md hard rule 2). It is thin on purpose: it turns each request into a
# plain hashtable, hands it to the handler, and writes the answer back. Every
# rule is in Private/app/AppServer.ps1, where tests drive it with no network.
#
# ONE ADDRESS ONLY: http://127.0.0.1:<port>/ (Get-SfAppListenerPrefix). Never
# a name such as localhost, which can resolve to another address, and never
# all addresses. A free port comes from the system: a TcpListener on the
# loopback address and port 0, closed again before the HttpListener takes it.
#
# Measured on a Windows 11 PC with PowerShell 7.6.10 (2026-11-29): an
# HttpListener with the prefix http://127.0.0.1:<port>/ starts for an account
# that is not an administrator. Other systems are not measured.
#
# The loop stops at the time limit and on Ctrl+C: it waits for a request at
# most WaitMilliseconds at a time, so PowerShell can stop it between waits,
# and the caller closes the listener in a finally block.

function Get-SfAppFreePort {
    <# A port that is free now on the loopback address, from the system. #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    $probe = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    try {
        $probe.Start()
        ([System.Net.IPEndPoint]$probe.LocalEndpoint).Port
    }
    finally { $probe.Stop() }
}

function Open-SfAppListener {
    <#
        Starts an HttpListener on http://127.0.0.1:<port>/ and gives Listener
        and Port. With no -Port, it takes a free port from the system, and
        tries again (at most 5 times) when another program takes that port
        first. A port that is given and is in use throws.
    #>
    [CmdletBinding()]
    param([Parameter()][int]$Port = 0)
    $tries = if ($Port) { 1 } else { 5 }
    for ($try = 1; $try -le $tries; $try++) {
        $usePort = if ($Port) { $Port } else { Get-SfAppFreePort }
        $listener = [System.Net.HttpListener]::new()
        $listener.Prefixes.Add((Get-SfAppListenerPrefix -Port $usePort))
        try {
            $listener.Start()
            return [pscustomobject]@{ Listener = $listener; Port = $usePort }
        }
        catch {
            $listener.Close()
            if ($try -ge $tries) { throw "Start-SfApp could not listen on 127.0.0.1:${usePort}: $($_.Exception.Message)" }
        }
    }
}

function Close-SfAppListener {
    <# Stops and closes the listener. Safe to call with $null, and to call two times. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Listener)
    if ($Listener -is [System.Net.HttpListener]) {
        if ($Listener.IsListening) { $Listener.Stop() }
        $Listener.Close()
    }
}

function Read-SfAppHttpRequest {
    <#
        One request as a plain hashtable for Invoke-SfAppRequest, from its
        headers ONLY. It never reads the body (SF-APP-STALL-1): Body is $null,
        BodyTooLarge is false, and HasBody says whether the request announced
        one. The loop reads a body with Read-SfAppHttpBody, and only for a
        request that passed the checks.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Context)
    $req = $Context.Request
    @{
        Method        = $req.HttpMethod
        RawUrl        = $req.RawUrl
        HostHeader    = $req.Headers['Host']
        Origin        = $req.Headers['Origin']
        SessionHeader = $req.Headers['X-Sf-Session']
        LaunchHeader  = $req.Headers['X-Sf-Launch']
        ContentType   = $req.ContentType
        Body          = $null
        BodyTooLarge  = $false
        HasBody       = [bool]$req.HasEntityBody
    }
}

function Read-SfAppHttpBody {
    <#
        Reads the body of one request, with a size limit and a time limit
        (SF-APP-STALL-1, review finding SR-09). A body over MaxBodyBytes is
        TooLarge, with no text. A body that is not all there within
        -Milliseconds is TimedOut: the read is not waited for any longer, and
        the loop answers and closes the connection. Gives Body, TooLarge and
        TimedOut.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Context, [int]$MaxBodyBytes = 4096, [Parameter(Mandatory)][ValidateRange(1, 60000)][int]$Milliseconds)
    $req = $Context.Request
    $answer = { param($body, $tooLarge, $timedOut) [pscustomobject]@{ Body = $body; TooLarge = $tooLarge; TimedOut = $timedOut } }
    if (-not $req.HasEntityBody) { return (& $answer $null $false $false) }
    if ($req.ContentLength64 -gt $MaxBodyBytes) { return (& $answer $null $true $false) }
    $buffer = [byte[]]::new($MaxBodyBytes + 1)
    $total = 0
    # One deadline for the whole body, not for each read: a client that
    # sends one byte at a time cannot stretch it.
    $deadline = [DateTime]::UtcNow.AddMilliseconds($Milliseconds)
    while ($total -le $MaxBodyBytes) {
        $left = [int][Math]::Ceiling(($deadline - [DateTime]::UtcNow).TotalMilliseconds)
        if ($left -le 0) { return (& $answer $null $false $true) }
        $read = $req.InputStream.ReadAsync($buffer, $total, $buffer.Length - $total)
        if (-not $read.Wait($left)) { return (& $answer $null $false $true) }
        $n = $read.Result
        if ($n -le 0) { break }
        $total += $n
    }
    if ($total -gt $MaxBodyBytes) { return (& $answer $null $true $false) }
    & $answer ([System.Text.UTF8Encoding]::new($false).GetString($buffer, 0, $total)) $false $false
}

function Write-SfAppHttpResponse {
    <#
        Writes one answer hashtable (Status, ContentType, Body, Headers) and
        closes the response. With Close true, the answer says
        Connection: close, so no byte left on the connection is read as a
        new request (SF-APP-STALL-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Context, [Parameter(Mandatory)][System.Collections.IDictionary]$Response)
    $resp = $Context.Response
    try {
        if ($Response['Close']) { $resp.KeepAlive = $false }
        $resp.StatusCode = [int]$Response.Status
        foreach ($name in @($Response.Headers.Keys)) { $resp.Headers[$name] = [string]$Response.Headers[$name] }
        $resp.ContentType = [string]$Response.ContentType
        $bytes = if ($Response.Body -is [byte[]]) { $Response.Body } else { [System.Text.UTF8Encoding]::new($false).GetBytes([string]$Response.Body) }
        $resp.ContentLength64 = $bytes.Length
        if ($bytes.Length) { $resp.OutputStream.Write($bytes, 0, $bytes.Length) }
    }
    finally { $resp.Close() }
}

function Invoke-SfAppListenerLoop {
    <#
        Answers requests one at a time until the time limit (-Until, UTC).
        Each request goes to -Handler, which gives the answer hashtable. A
        handler that throws gives HTTP 500 for that request only. One wait
        for a request is at most -WaitMilliseconds, so the loop stops on time
        and on Ctrl+C.

        SF-APP-STALL-1 (review finding SR-09): the loop reads a request's
        headers first, and reads its body only when -TakesBody says yes for
        those headers (Start-SfApp gives Test-SfAppRequestTakesBody: the Host,
        the Origin and the session token passed, and the path takes a body).
        The body read has the time limit -BodyMilliseconds. A body that does
        not come in time gets HTTP 408 and never reaches the handler. A
        request with a body that the loop did not read all of gets its answer
        with Connection: close.

        SF-APP-ONE-JOB-1: the page reads again by itself, and one read can
        take many seconds. So an owner action never waits behind a read. The
        handler gets a second argument, a script block that says whether an
        owner action waits: a request whose headers -TakesBody accepts. The
        handler can then stop a read, and the loop takes the owner actions
        that wait before every other request. A request that waits stays in
        its order otherwise.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Listener,
        [Parameter(Mandatory)][datetime]$Until,
        [Parameter(Mandatory)][scriptblock]$Handler,
        [Parameter(Mandatory)][scriptblock]$TakesBody,
        [int]$WaitMilliseconds = 250,
        # A few seconds: the page sends a body of a few bytes on this PC. Only
        # a holder of the session token gets a body read, so only the page can
        # hold the loop, and for this long at most.
        [ValidateRange(1, 60000)][int]$BodyMilliseconds = 3000
    )
    # The requests that came while a handler ran, and the wait for the next
    # one. One table, because the script block below changes it.
    $sfLine = @{ Listener = $Listener; Next = $null; Waiting = [System.Collections.Generic.List[object]]::new(); TakesBody = $TakesBody }
    $actionWaits = {
        # At most 64: a program on the PC that sends many requests must not
        # keep this check busy. The rest waits in the listener.
        while ($sfLine.Waiting.Count -lt 64) {
            if ($null -eq $sfLine.Next) { $sfLine.Next = $sfLine.Listener.GetContextAsync() }
            if (-not $sfLine.Next.IsCompleted) { break }
            $came = $sfLine.Next
            $sfLine.Next = $null
            $isAction = $false
            try { $isAction = [bool](& $sfLine.TakesBody (Read-SfAppHttpRequest -Context $came.Result)) }
            catch { Write-Verbose "Start-SfApp could not read a request that waits: $($_.Exception.Message)" }
            $sfLine.Waiting.Add([pscustomobject]@{ Came = $came; IsAction = $isAction })
        }
        [bool]@($sfLine.Waiting | Where-Object { $_.IsAction }).Count
    }
    while ([DateTime]::UtcNow -lt $Until) {
        if ($sfLine.Waiting.Count) {
            $first = @(@($sfLine.Waiting | Where-Object { $_.IsAction }) + @($sfLine.Waiting))[0]
            $null = $sfLine.Waiting.Remove($first)
            $context = $first.Came.Result
        }
        else {
            if ($null -eq $sfLine.Next) { $sfLine.Next = $Listener.GetContextAsync() }
            if (-not $sfLine.Next.Wait($WaitMilliseconds)) { continue }
            $context = $sfLine.Next.Result
            $sfLine.Next = $null
        }
        $answer = $null
        $unread = $false
        try {
            $request = Read-SfAppHttpRequest -Context $context
            $unread = [bool]$request['HasBody']
            if (& $TakesBody $request) {
                $body = Read-SfAppHttpBody -Context $context -Milliseconds $BodyMilliseconds
                if ($body.TimedOut) { $answer = New-SfAppBodyTimeoutAnswer }
                else {
                    $request['Body'] = $body.Body
                    $request['BodyTooLarge'] = [bool]$body.TooLarge
                    $unread = [bool]$body.TooLarge
                    $answer = & $Handler $request $actionWaits
                }
            }
            else { $answer = & $Handler $request $actionWaits }
        }
        catch { $answer = $null }
        if ($answer -isnot [System.Collections.IDictionary]) {
            $answer = @{ Status = 500; ContentType = 'text/plain; charset=utf-8'; Body = 'Start-SfApp could not answer the request.'; Headers = (Get-SfAppResponseHeaders) }
        }
        if ($unread) { $answer['Close'] = $true }
        try { Write-SfAppHttpResponse -Context $context -Response $answer }
        catch {
            Write-Verbose "Start-SfApp could not write an answer: $($_.Exception.Message)"
            # A connection that cannot take its answer is dropped, so it holds nothing.
            try { $context.Response.Abort() } catch { Write-Verbose 'Start-SfApp could not drop the connection.' }
        }
    }
}

# ---- The worker: each request runs in a second runspace, with a time limit ----
#
# A gh call that hangs must not keep Start-SfApp past its time limit
# (SF-APP-LOCAL-1 review). The calls the server makes through the factory's
# boundary functions have no time limit of their own, so the whole request
# runs in a second runspace, and the loop stops it at its limit. Measured
# 2026-11-29 (PowerShell 7.6.10, Windows 11): PowerShell.Stop() on a pipeline
# that runs a native command ended that child process at once. The wait is in
# slices of 250 ms, so Ctrl+C still stops the server during a request.

function New-SfAppWorker {
    <# A second runspace with this module in it, for the requests of one run. #>
    [CmdletBinding()]
    param()
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $state.ImportPSModule([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'SoftwareFactory.psd1')))
    $worker = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($state)
    $worker.Open()
    $worker
}

function Close-SfAppWorker {
    <# Closes the worker runspace. Safe to call with $null. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Worker)
    if ($Worker -is [System.Management.Automation.Runspaces.Runspace]) { $Worker.Dispose() }
}

function Invoke-SfAppOnWorker {
    <#
        Runs -Script with -Arguments in the worker, until -Until (UTC). Gives
        TimedOut, Stopped, Result and Error. At the limit, or on Ctrl+C, it
        stops the script; the worker stays open for the next request. When
        -StopWhen says yes, it stops the script too, and Stopped is true
        (SF-APP-ONE-JOB-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Worker,
        [Parameter(Mandatory)][scriptblock]$Script,
        [Parameter()][object[]]$Arguments = @(),
        [Parameter(Mandatory)][datetime]$Until,
        [Parameter()][AllowNull()][scriptblock]$StopWhen
    )
    $shell = [System.Management.Automation.PowerShell]::Create()
    $shell.Runspace = $Worker
    # As text: a script block belongs to the runspace that made it.
    $null = $shell.AddScript($Script.ToString())
    foreach ($argument in $Arguments) { $null = $shell.AddArgument($argument) }
    $handle = $null
    $finished = $false
    try {
        $handle = $shell.BeginInvoke()
        $stop = $false
        while (-not $stop -and -not $handle.IsCompleted -and [DateTime]::UtcNow -lt $Until) {
            $null = $handle.AsyncWaitHandle.WaitOne(250)
            if ($null -ne $StopWhen -and -not $handle.IsCompleted) { $stop = [bool](& $StopWhen) }
        }
        if (-not $handle.IsCompleted) {
            return [pscustomobject]@{ TimedOut = -not $stop; Stopped = $stop; Result = $null; Error = $null }
        }
        $finished = $true
        try {
            $output = @($shell.EndInvoke($handle))
            # PowerShell hands each item over without its PSObject wrapper.
            $result = if ($output.Count -eq 1) { $output[0] } else { $output }
            [pscustomobject]@{ TimedOut = $false; Stopped = $false; Result = $result; Error = $null }
        }
        catch {
            [pscustomobject]@{ TimedOut = $false; Stopped = $false; Result = $null; Error = $_.Exception.Message }
        }
    }
    finally {
        if (-not $finished -and $null -ne $handle -and -not $handle.IsCompleted) { $shell.Stop() }
        $shell.Dispose()
    }
}

function Open-SfAppBrowser {
    <#
        Opens the default browser at the address. Gives $true when the system
        took the address, $false when it did not. That the browser kept the
        fragment is not seen here: the page says so when it has no session.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Url)
    try { Start-Process -FilePath $Url -ErrorAction Stop; $true }
    catch { $false }
}

function Write-SfAppConsoleLine {
    <#
        Writes one line straight to the console, not through PowerShell's
        host output. Measured 2026-11-29 (PowerShell 7.6.10): a transcript
        did not keep such a line, and did keep a Write-Host line. Only the
        address with the launch token goes here.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Text)
    [System.Console]::WriteLine($Text)
}