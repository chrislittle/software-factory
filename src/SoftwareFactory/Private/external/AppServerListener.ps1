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
        One request as a plain hashtable for Invoke-SfAppRequest. The body is
        read only up to MaxBodyBytes; a larger body is BodyTooLarge, with no
        text.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Context, [int]$MaxBodyBytes = 4096)
    $req = $Context.Request
    $body = $null
    $tooLarge = $false
    if ($req.HasEntityBody) {
        if ($req.ContentLength64 -gt $MaxBodyBytes) { $tooLarge = $true }
        else {
            $buffer = [byte[]]::new($MaxBodyBytes + 1)
            $total = 0
            while ($total -le $MaxBodyBytes) {
                $n = $req.InputStream.Read($buffer, $total, $buffer.Length - $total)
                if ($n -le 0) { break }
                $total += $n
            }
            if ($total -gt $MaxBodyBytes) { $tooLarge = $true }
            else { $body = [System.Text.UTF8Encoding]::new($false).GetString($buffer, 0, $total) }
        }
    }
    @{
        Method       = $req.HttpMethod
        RawUrl       = $req.RawUrl
        HostHeader   = $req.Headers['Host']
        Origin       = $req.Headers['Origin']
        Cookie       = $req.Headers['Cookie']
        ContentType  = $req.ContentType
        Body         = $body
        BodyTooLarge = $tooLarge
    }
}

function Write-SfAppHttpResponse {
    <# Writes one answer hashtable (Status, ContentType, Body, Headers) and closes the response. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Context, [Parameter(Mandatory)][System.Collections.IDictionary]$Response)
    $resp = $Context.Response
    try {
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
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Listener,
        [Parameter(Mandatory)][datetime]$Until,
        [Parameter(Mandatory)][scriptblock]$Handler,
        [int]$WaitMilliseconds = 250
    )
    $pending = $null
    while ([DateTime]::UtcNow -lt $Until) {
        if ($null -eq $pending) { $pending = $Listener.GetContextAsync() }
        if (-not $pending.Wait($WaitMilliseconds)) { continue }
        $context = $pending.Result
        $pending = $null
        $answer = $null
        try {
            $request = Read-SfAppHttpRequest -Context $context
            $answer = & $Handler $request
        }
        catch { $answer = $null }
        if ($answer -isnot [System.Collections.IDictionary]) {
            $answer = @{ Status = 500; ContentType = 'text/plain; charset=utf-8'; Body = 'Start-SfApp could not answer the request.'; Headers = (Get-SfAppResponseHeaders) }
        }
        try { Write-SfAppHttpResponse -Context $context -Response $answer }
        catch { Write-Verbose "Start-SfApp could not write an answer: $($_.Exception.Message)" }
    }
}
