#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-APP-STALL-1: one connection that sends its headers and never its body
# must not stop Start-SfApp from answering every other request (independent
# review finding SR-09, measured: GET / got no answer for 20 seconds).
#
# The rules:
# - The listener checks the Host, the Origin and the session token from the
#   headers FIRST. It reads a body only for a request that passed them, and
#   only for a path that takes one (POST /api/action).
# - It reads a body with a time limit and a size limit. A body that does not
#   come in time gets HTTP 408, and the loop goes on.
#
# These tests run the real listener loop on a real HttpListener on 127.0.0.1,
# with raw TCP clients in a second runspace. No call leaves the PC. Every
# socket has a receive time limit, the client script closes every socket at
# its own hard limit, and the loop has its own end time, so no test can hang
# (writing-tests skill: a mutation that removes a limit must fail, not hang).
#
# The pure rules (which request takes a body, the 408 answer) are driven with
# no network.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }
    $script:appRoot = Join-Path $script:repoRoot 'src/app'

    # The client side: raw requests over TCP, each with a receive time limit.
    # Gives one result per named step: Status (the status code, or 0 when no
    # answer came) and Ms (from the send to the status line). Every socket is
    # closed at the end, which also ends any read the server still waits on.
    $script:clientScript = {
        param([int]$Port, [object[]]$Steps, [int]$ReceiveMs)
        $open = [System.Collections.Generic.List[object]]::new()
        $results = [ordered]@{}
        try {
            foreach ($step in $Steps) {
                if ($step.Pause) { Start-Sleep -Milliseconds $step.Pause }
                $client = [System.Net.Sockets.TcpClient]::new()
                $open.Add($client)
                $client.ReceiveTimeout = $ReceiveMs
                $client.SendTimeout = $ReceiveMs
                $client.Connect([System.Net.IPAddress]::Loopback, $Port)
                $stream = $client.GetStream()
                $bytes = [System.Text.Encoding]::ASCII.GetBytes([string]$step.Text)
                $watch = [System.Diagnostics.Stopwatch]::StartNew()
                $stream.Write($bytes, 0, $bytes.Length)
                $stream.Flush()
                # A drip sends the body one byte at a time, and stops when an
                # answer is there or the write fails. At most 40 bytes.
                if ($step.Drip) {
                    for ($i = 0; $i -lt [Math]::Min([int]$step.Drip, 40); $i++) {
                        if ($client.Available -gt 0) { break }
                        Start-Sleep -Milliseconds 250
                        if ($client.Available -gt 0) { break }
                        try { $stream.WriteByte([byte]0x20) } catch { break }
                    }
                }
                if (-not $step.Read) { continue }
                $status = 0
                $head = ''
                try {
                    # The status line and the headers, at most 4096 bytes.
                    $buffer = [byte[]]::new(4096)
                    $got = 0
                    while ($got -lt $buffer.Length) {
                        $n = $stream.Read($buffer, $got, $buffer.Length - $got)
                        if ($n -le 0) { break }
                        $got += $n
                        $head = [System.Text.Encoding]::ASCII.GetString($buffer, 0, $got)
                        if ($head.Contains([string][char]13 + [char]10 + [char]13 + [char]10)) { break }
                    }
                    if ($head -match '^HTTP/1\.[01] (\d{3})') { $status = [int]$Matches[1] }
                }
                catch { $status = 0 }
                $watch.Stop()
                $results[$step.Name] = [pscustomobject]@{ Status = $status; Ms = $watch.ElapsedMilliseconds; Head = $head }
            }
        }
        finally {
            foreach ($c in $open) { try { $c.Close() } catch { $null = $_ } }
        }
        $results
    }

    function New-SfRawRequest {
        <#
            The text of one raw HTTP request. -Body goes after the headers as
            it is; with -Chunked it goes as one chunk and the last chunk. The
            stall cases send no body.
        #>
        param(
            [string]$Method = 'GET', [string]$Path = '/', [string]$HostHeader,
            [string]$Origin = $null, [string]$Session = $null, [string]$ContentType = $null,
            [int]$ContentLength = -1, [switch]$Close, [string]$Body = '', [switch]$Chunked
        )
        $crlf = [string][char]13 + [char]10
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("$Method $Path HTTP/1.1")
        $lines.Add("Host: $HostHeader")
        if ($Origin) { $lines.Add("Origin: $Origin") }
        if ($Session) { $lines.Add("X-Sf-Session: $Session") }
        if ($ContentType) { $lines.Add("Content-Type: $ContentType") }
        if ($ContentLength -ge 0) { $lines.Add("Content-Length: $ContentLength") }
        if ($Chunked) { $lines.Add('Transfer-Encoding: chunked') }
        if ($Close) { $lines.Add('Connection: close') }
        $text = ($lines -join $crlf) + $crlf + $crlf
        if ($Chunked) { return $text + ('{0:x}' -f $Body.Length) + $crlf + $Body + $crlf + '0' + $crlf + $crlf }
        $text + $Body
    }

    function Invoke-SfStallRun {
        <#
            Runs the real listener loop for LoopSeconds on a real HttpListener,
            while the client script sends Steps from a second runspace. Gives
            the client results and the paths the handler was given.
        #>
        param([scriptblock]$Steps, [int]$LoopSeconds = 4,[int]$BodyMilliseconds = 0, [int]$ReceiveMs = 5000)
        $opened = InModuleScope SoftwareFactory { Open-SfAppListener }
        $client = $null
        $handle = $null
        try {
            $session = InModuleScope SoftwareFactory -Parameters @{ port = $opened.Port; root = $script:appRoot } {
                param($port, $root) New-SfAppServerSession -Port $port -Repository 'contoso/factory-sandbox' -AppRoot $root
            }
            $stepList = @(& $Steps $opened.Port $session.Token)
            $client = [System.Management.Automation.PowerShell]::Create()
            $null = $client.AddScript($script:clientScript.ToString()).AddArgument($opened.Port).AddArgument($stepList).AddArgument($ReceiveMs)
            $handle = $client.BeginInvoke()
            $handled = [System.Collections.Generic.List[string]]::new()
            $bodies = [System.Collections.Generic.List[object]]::new()
            InModuleScope SoftwareFactory -Parameters @{ l = $opened.Listener; s = $session; h = $handled; b = $bodies; secs = $LoopSeconds; bodyMs = $BodyMilliseconds } {
                param($l, $s, $h, $b, $secs, $bodyMs)
                $loop = @{
                    Listener  = $l
                    Until     = [DateTime]::UtcNow.AddSeconds($secs)
                    TakesBody = { param($request) Test-SfAppRequestTakesBody -Request $request -Session $s }
                    Handler   = {
                        param($request)
                        $h.Add([string]$request.RawUrl)
                        $b.Add([pscustomobject]@{ RawUrl = [string]$request.RawUrl; Body = $request.Body; TooLarge = [bool]$request.BodyTooLarge })
                        Invoke-SfAppRequest -Request $request -Session $s
                    }
                }
                if ($bodyMs) { $loop['BodyMilliseconds'] = $bodyMs }
                Invoke-SfAppListenerLoop @loop
            }
            # The client closes every socket at its own limits; this wait has
            # a hard limit too.
            if (-not $handle.AsyncWaitHandle.WaitOne(20000)) { throw 'The test client did not end in 20 seconds.' }
            $out = @($client.EndInvoke($handle))
            [pscustomobject]@{ Results = $out[0]; Handled = @($handled); Bodies = @($bodies) }
        }
        finally {
            if ($null -ne $client) {
                if ($null -ne $handle -and -not $handle.IsCompleted) { $client.Stop() }
                $client.Dispose()
            }
            InModuleScope SoftwareFactory -Parameters @{ l = $opened.Listener } { param($l) Close-SfAppListener -Listener $l }
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Start-SfApp: a request body never stalls the listener (SF-APP-STALL-1)' {

    It 'answers a second request within 2 seconds while another connection holds back the body it announced' {
        # SR-09 as measured: a program with no session token sends the headers
        # of POST /api/action with a Content-Length, and never the body.
        $run = Invoke-SfStallRun -Steps {
            param($port, $token)
            $hostName = "127.0.0.1:$port"
            [pscustomobject]@{ Name = 'stall'; Pause = 0; Read = $false
                Text = (New-SfRawRequest -Method POST -Path '/api/action' -HostHeader $hostName -Origin "http://$hostName" -ContentType 'application/json' -ContentLength 40) }
            [pscustomobject]@{ Name = 'page'; Pause = 300; Read = $true
                Text = (New-SfRawRequest -HostHeader $hostName -Close) }
        }
        $run.Results['page'].Status | Should -Be 200
        $run.Results['page'].Ms | Should -BeLessThan 2000
        $run.Handled | Should -Contain '/'
    }

    It 'answers 403 at once to a request with a wrong Host, and never waits for its body' {
        # The body never comes. A listener that read the body before the
        # checks would answer late (at the body time limit) or never.
        $run = Invoke-SfStallRun -Steps {
            param($port, $token)
            [pscustomobject]@{ Name = 'wrong-host'; Pause = 0; Read = $true
                Text = (New-SfRawRequest -Method POST -Path '/api/action' -HostHeader 'stall.example.com' -Origin "http://127.0.0.1:$port" -Session $token -ContentType 'application/json' -ContentLength 40) }
        }
        # The .NET HttpListener on Linux matches the Host to its prefix
        # itself, and answers another Host with its own refusal before the
        # loop sees the request. Measured in CI on ubuntu-latest on
        # 2026-11-30: 404. 400 is kept for other .NET versions (not
        # verified). Either way the answer comes at once and no body is read.
        if ($IsLinux) {
            $run.Results['wrong-host'].Status | Should -BeIn @(400, 403, 404)
        }
        else {
            $run.Results['wrong-host'].Status | Should -Be 403
            # The body was not read, so the connection closes after the answer.
            $run.Results['wrong-host'].Head | Should -Match '(?im)^Connection: close'
        }
        $run.Results['wrong-host'].Ms | Should -BeLessThan 1000
        # The handler refuses the request; it gets no body.
        foreach ($seen in @($run.Bodies)) { $seen.Body | Should -BeNullOrEmpty }
    }

    It 'answers 403 at once to a request with no session token, and never waits for its body' {
        $run = Invoke-SfStallRun -Steps {
            param($port, $token)
            $hostName = "127.0.0.1:$port"
            [pscustomobject]@{ Name = 'no-token'; Pause = 0; Read = $true
                Text = (New-SfRawRequest -Method POST -Path '/api/action' -HostHeader $hostName -Origin "http://$hostName" -ContentType 'application/json' -ContentLength 40) }
        }
        $run.Results['no-token'].Status | Should -Be 403
        $run.Results['no-token'].Ms | Should -BeLessThan 1000
        $run.Results['no-token'].Head | Should -Match '(?im)^Connection: close'
    }

    It 'the time limit is for the whole body: a body sent one byte at a time gets 408 at the limit' {
        # 40 bytes, one each 250 ms, take 10 seconds. A time limit for each
        # read, not for the whole body, would wait for all of them.
        $run = Invoke-SfStallRun -BodyMilliseconds 1000 -Steps {
            param($port, $token)
            $hostName = "127.0.0.1:$port"
            [pscustomobject]@{ Name = 'drip'; Pause = 0; Read = $true; Drip = 40
                Text = (New-SfRawRequest -Method POST -Path '/api/action' -HostHeader $hostName -Origin "http://$hostName" -Session $token -ContentType 'application/json' -ContentLength 40) }
        }
        $run.Results['drip'].Status | Should -Be 408
        $run.Results['drip'].Ms | Should -BeLessThan 3000
        $run.Handled | Should -Not -Contain '/api/action'
    }

    It 'answers 408 to a request with the session token whose body does not come in time, and the loop goes on' {
        # Only the page holds the session token. Its body still has a time
        # limit: here 1 second, so the next request is answered after it.
        $run = Invoke-SfStallRun -BodyMilliseconds 1000 -Steps {
            param($port, $token)
            $hostName = "127.0.0.1:$port"
            [pscustomobject]@{ Name = 'slow-body'; Pause = 0; Read = $true
                Text = (New-SfRawRequest -Method POST -Path '/api/action' -HostHeader $hostName -Origin "http://$hostName" -Session $token -ContentType 'application/json' -ContentLength 40) }
            [pscustomobject]@{ Name = 'page'; Pause = 0; Read = $true
                Text = (New-SfRawRequest -HostHeader $hostName -Close) }
        }
        $run.Results['slow-body'].Status | Should -Be 408
        $run.Results['slow-body'].Ms | Should -BeGreaterOrEqual 900
        $run.Results['slow-body'].Ms | Should -BeLessThan 3000
        $run.Results['slow-body'].Head | Should -Match '(?im)^Connection: close'
        $run.Results['page'].Status | Should -Be 200
        $run.Results['page'].Ms | Should -BeLessThan 2000
        # The action never reached the handler: nothing was written.
        $run.Handled | Should -Not -Contain '/api/action'
        $run.Handled | Should -Contain '/'
    }

    It 'hands a complete action body to the handler with its exact text, and the action runs' {
        # Review round 1 (M-A): a body that comes in full must reach the
        # handler at once, not end at the time limit with 408.
        Mock -ModuleName SoftwareFactory Invoke-SfAppOwnerAction {
            [ordered]@{ schemaVersion = 1; action = 'pause'; result = 'done'; paused = $true; lines = @('The factory is paused.') }
        }
        $json = '{"schemaVersion":1,"action":"pause"}'
        $run = Invoke-SfStallRun -Steps {
            param($port, $token)
            $hostName = "127.0.0.1:$port"
            [pscustomobject]@{ Name = 'action'; Pause = 0; Read = $true
                Text = (New-SfRawRequest -Method POST -Path '/api/action' -HostHeader $hostName -Origin "http://$hostName" -Session $token -ContentType 'application/json' -ContentLength $json.Length -Body $json) }
        }
        $run.Results['action'].Status | Should -Be 200
        $run.Results['action'].Ms | Should -BeLessThan 2000
        @($run.Bodies).Count | Should -Be 1
        $run.Bodies[0].Body | Should -BeExactly $json
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppOwnerAction -Times 1 -Exactly -ParameterFilter { $Action -ceq 'pause' -and $Repository -eq 'contoso/factory-sandbox' }
    }

    It 'answers 413 with Connection: close to <What>, and the owner action never runs' -ForEach @(
        @{ What = 'a Content-Length of 5000'; Chunked = $false }
        @{ What = 'a chunked body of 5000 bytes'; Chunked = $true }
    ) {
        # Review round 1 (M-B): a body over the size limit is not read in
        # full, so the connection closes after the answer.
        Mock -ModuleName SoftwareFactory Invoke-SfAppOwnerAction { throw 'the owner action must not run' }
        $script:bigChunked = $Chunked
        $run = Invoke-SfStallRun -Steps {
            param($port, $token)
            $hostName = "127.0.0.1:$port"
            $big = '{"schemaVersion":1,"action":"pause","pad":"' + ('x' * 4950) + '"}'
            $text = if ($script:bigChunked) {
                New-SfRawRequest -Method POST -Path '/api/action' -HostHeader $hostName -Origin "http://$hostName" -Session $token -ContentType 'application/json' -Body $big -Chunked
            }
            else {
                # The headers say 5000 bytes; the body is not sent.
                New-SfRawRequest -Method POST -Path '/api/action' -HostHeader $hostName -Origin "http://$hostName" -Session $token -ContentType 'application/json' -ContentLength 5000
            }
            [pscustomobject]@{ Name = 'big'; Pause = 0; Read = $true; Text = $text }
        }
        $run.Results['big'].Status | Should -Be 413
        $run.Results['big'].Ms | Should -BeLessThan 2000
        $run.Results['big'].Head | Should -Match '(?im)^Connection: close'
        @($run.Bodies).Count | Should -Be 1
        $run.Bodies[0].TooLarge | Should -BeTrue
        $run.Bodies[0].Body | Should -BeNullOrEmpty
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppOwnerAction -Times 0 -Exactly
    }
}

Describe 'Start-SfApp: the listener reads a body only when the checks passed (SF-APP-STALL-1)' {

    BeforeAll {
        $script:port = 50123
        $script:session = @{ Port = 50123; Token = ('a1' * 32); LaunchToken = ('b2' * 32); LaunchSpent = $false; Repository = 'contoso/factory-sandbox'; AppRoot = $script:appRoot; Demo = $false }
        function New-SfHeadReq {
            param(
                [string]$Method = 'POST', [string]$RawUrl = '/api/action', [AllowNull()][string]$HostHeader = '127.0.0.1:50123',
                [AllowNull()][string]$Origin = 'http://127.0.0.1:50123', [AllowNull()][string]$SessionHeader = ('a1' * 32),
                [AllowNull()][string]$ContentType = 'application/json'
            )
            @{ Method = $Method; RawUrl = $RawUrl; HostHeader = $HostHeader; Origin = $Origin; SessionHeader = $SessionHeader
                LaunchHeader = $null; ContentType = $ContentType; Body = $null; BodyTooLarge = $false }
        }
        function Test-SfTakes {
            param([hashtable]$Request, [hashtable]$Session = $script:session)
            InModuleScope SoftwareFactory -Parameters @{ r = $Request; s = $Session } { param($r, $s) Test-SfAppRequestTakesBody -Request $r -Session $s }
        }
    }

    It 'takes the body of POST /api/action with the right Host, Origin, session token and media type' {
        Test-SfTakes (New-SfHeadReq) | Should -BeTrue
    }

    It 'takes no body for <What>' -ForEach @(
        @{ What = 'a wrong Host';             Splat = @{ HostHeader = 'stall.example.com' } }
        @{ What = 'no Host';                  Splat = @{ HostHeader = $null } }
        @{ What = 'a wrong Origin';           Splat = @{ Origin = 'http://127.0.0.1:50124' } }
        @{ What = 'no Origin';                Splat = @{ Origin = $null } }
        @{ What = 'no session token';         Splat = @{ SessionHeader = $null } }
        @{ What = 'a wrong session token';    Splat = @{ SessionHeader = ('c3' * 32) } }
        @{ What = 'another media type';       Splat = @{ ContentType = 'text/plain' } }
        @{ What = 'GET /api/action';          Splat = @{ Method = 'GET' } }
        @{ What = 'POST /api/session';        Splat = @{ RawUrl = '/api/session' } }
        @{ What = 'POST /api/snapshot';       Splat = @{ RawUrl = '/api/snapshot' } }
        @{ What = 'POST /';                   Splat = @{ RawUrl = '/' } }
        @{ What = 'a path not in the list';   Splat = @{ RawUrl = '/api/other' } }
    ) {
        $req = New-SfHeadReq @Splat
        Test-SfTakes $req | Should -BeFalse
    }

    It 'takes no body in the demo, which refuses every action' {
        $demo = $script:session.Clone()
        $demo['Demo'] = $true
        $demo['Repository'] = $null
        Test-SfTakes (New-SfHeadReq) -Session $demo | Should -BeFalse
    }

    It 'the loop does not read the body of a request that fails the checks, and hands the request on with no body' {
        $contexts = [System.Collections.Generic.Queue[object]]::new()
        $contexts.Enqueue('refused')
        $contexts.Enqueue('taken')
        $listener = [pscustomobject]@{ Queue = $contexts; Never = [System.Threading.Tasks.TaskCompletionSource[object]]::new().Task }
        $listener | Add-Member -MemberType ScriptMethod -Name GetContextAsync -Value {
            if ($this.Queue.Count) { return [System.Threading.Tasks.Task]::FromResult([object]$this.Queue.Dequeue()) }
            $this.Never
        }
        Mock -ModuleName SoftwareFactory Read-SfAppHttpRequest { @{ RawUrl = "/$Context"; Body = $null; BodyTooLarge = $false; HasBody = $true } }
        Mock -ModuleName SoftwareFactory Read-SfAppHttpBody { [pscustomobject]@{ Body = '{"schemaVersion":1,"action":"pause"}'; TooLarge = $false; TimedOut = $false } }
        Mock -ModuleName SoftwareFactory Write-SfAppHttpResponse { }
        $script:seen = [System.Collections.Generic.List[object]]::new()
        InModuleScope SoftwareFactory -Parameters @{ l = $listener; seen = $script:seen } {
            param($l, $seen)
            Invoke-SfAppListenerLoop -Listener $l -Until ([DateTime]::UtcNow.AddSeconds(1)) -TakesBody { param($request) $request.RawUrl -eq '/taken' } -Handler {
                param($request)
                $seen.Add(@{ RawUrl = $request.RawUrl; Body = $request.Body })
                @{ Status = 200; ContentType = 'text/plain; charset=utf-8'; Body = 'ok'; Headers = [ordered]@{} }
            }
        }
        Should -Invoke -ModuleName SoftwareFactory Read-SfAppHttpBody -Times 1 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Read-SfAppHttpBody -Times 1 -Exactly -ParameterFilter { $Context -eq 'taken' }
        $script:seen.Count | Should -Be 2
        $script:seen[0].RawUrl | Should -Be '/refused'
        $script:seen[0].Body | Should -BeNullOrEmpty
        $script:seen[1].Body | Should -Be '{"schemaVersion":1,"action":"pause"}'
        # The refused request had a body the loop did not read: its connection
        # closes after the answer, so no unread byte is read as a new request.
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppHttpResponse -Times 1 -Exactly -ParameterFilter { $Context -eq 'refused' -and $Response.Close -eq $true }
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppHttpResponse -Times 1 -Exactly -ParameterFilter { $Context -eq 'taken' -and -not $Response.Close }
    }

    It 'the loop answers 408 and does not call the handler when the body does not come in time' {
        $contexts = [System.Collections.Generic.Queue[object]]::new()
        $contexts.Enqueue('slow')
        $listener = [pscustomobject]@{ Queue = $contexts; Never = [System.Threading.Tasks.TaskCompletionSource[object]]::new().Task }
        $listener | Add-Member -MemberType ScriptMethod -Name GetContextAsync -Value {
            if ($this.Queue.Count) { return [System.Threading.Tasks.Task]::FromResult([object]$this.Queue.Dequeue()) }
            $this.Never
        }
        Mock -ModuleName SoftwareFactory Read-SfAppHttpRequest { @{ RawUrl = '/api/action'; Body = $null; BodyTooLarge = $false; HasBody = $true } }
        Mock -ModuleName SoftwareFactory Read-SfAppHttpBody { [pscustomobject]@{ Body = $null; TooLarge = $false; TimedOut = $true } }
        Mock -ModuleName SoftwareFactory Write-SfAppHttpResponse { }
        $script:calls = 0
        InModuleScope SoftwareFactory -Parameters @{ l = $listener } {
            param($l)
            Invoke-SfAppListenerLoop -Listener $l -Until ([DateTime]::UtcNow.AddSeconds(1)) -TakesBody { $true } -Handler { $script:calls++; @{ Status = 200 } }
        }
        $script:calls | Should -Be 0
        Should -Invoke -ModuleName SoftwareFactory Read-SfAppHttpBody -Times 1 -Exactly -ParameterFilter { $Milliseconds -gt 0 -and $Milliseconds -le 5000 }
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppHttpResponse -Times 1 -Exactly -ParameterFilter { $Response.Status -eq 408 -and $Response.Close -eq $true }
    }

    It 'the 408 answer to an action is an app-action-answer that says nothing was written' {
        $answer = InModuleScope SoftwareFactory { New-SfAppBodyTimeoutAnswer }
        $answer.Status | Should -Be 408
        $answer.Close | Should -BeTrue
        $answer.Headers['Cache-Control'] | Should -Be 'no-store'
        $doc = [string]$answer.Body | ConvertFrom-Json
        $doc.schemaVersion | Should -Be 1
        $doc.result | Should -Be 'refused'
        ($doc.lines -join ' ') | Should -BeLike '*wrote nothing*'
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/app-action-answer.schema.json'))
        Test-Json -Json ([string]$answer.Body) -Schema $schema -ErrorAction SilentlyContinue | Should -BeTrue
    }

    It 'the default time limit of a body is a few seconds: more than 0 and at most 5' {
        $cmd = InModuleScope SoftwareFactory { Get-Command Invoke-SfAppListenerLoop }
        $ast = $cmd.ScriptBlock.Ast
        $param = $ast.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'BodyMilliseconds' }
        @($param).Count | Should -Be 1
        $value = [int]$param.DefaultValue.SafeGetValue()
        $value | Should -BeGreaterThan 0
        $value | Should -BeLessOrEqual 5000
    }
}
