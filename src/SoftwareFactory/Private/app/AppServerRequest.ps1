# One request to Start-SfApp, answered (SF-APP-LOCAL-1; design section 11,
# The local server). Get-SfAppRequestCheck (AppServer.ps1) decides; this file
# does what it decided: the cookie, a file of src/app, the snapshot, or one
# owner action. It makes no call of its own: the snapshot reads and the
# GitHub writes are boundary functions (CLAUDE.md hard rule 2), so the tests
# mock them.
#
# The answer hashtable: Status, ContentType, Body (text or bytes), Headers.

function Get-SfAppSnapshotJson {
    <#
        The app snapshot of one repository (schema app-snapshot), read fresh
        from GitHub with the reads of tools/Export-SfAppSnapshot.ps1, as JSON
        text. It throws when the app-snapshot schema refuses the document.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository)
    # The reasons in the snapshot name Start-SfApp as the reader.
    $reads = Read-SfAppSnapshotReads -Repository $Repository -Reader 'Start-SfApp'
    $entry = ConvertTo-SfAppSnapshotEntry -Reads $reads
    Merge-SfAppSnapshot -ExistingJson $null -Entry $entry
}

function New-SfAppTextAnswer {
    <# A plain-text answer with the fixed headers. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Status, [Parameter(Mandatory)][string]$Text)
    @{ Status = $Status; ContentType = 'text/plain; charset=utf-8'; Body = $Text; Headers = (Get-SfAppResponseHeaders) }
}

function New-SfAppJsonAnswer {
    <# A JSON answer with the fixed headers. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Status, [Parameter(Mandatory)][string]$Json)
    @{ Status = $Status; ContentType = 'application/json; charset=utf-8'; Body = $Json; Headers = (Get-SfAppResponseHeaders) }
}

function Invoke-SfAppRequest {
    <#
    .SYNOPSIS
        Answers one request to Start-SfApp.
    .DESCRIPTION
        -Request: the hashtable the listener gives (Method, RawUrl,
        HostHeader, Origin, SessionHeader, LaunchHeader, ContentType, Body,
        BodyTooLarge). -Session: Port, Token, LaunchToken, LaunchSpent,
        Repository and AppRoot (the folder src/app). Every answer carries the
        headers of Get-SfAppResponseHeaders: no CORS header, and no cookie.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Request,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Session
    )
    $check = Get-SfAppRequestCheck -Request $Request -Session $Session
    switch ($check.Outcome) {
        'refuse' {
            return (New-SfAppTextAnswer -Status $check.Status -Text "Start-SfApp refused the request. $($check.Reason)")
        }
        'session' {
            # The launch token works once; the session token goes back in the
            # body, never in a cookie (design section 11).
            $used = Use-SfAppLaunchToken -Session $Session -Given $Request['LaunchHeader']
            if (-not $used.Ok) {
                return (New-SfAppTextAnswer -Status 403 -Text "Start-SfApp refused the request. $($used.Reason)")
            }
            return (New-SfAppJsonAnswer -Status 200 -Json (ConvertTo-Json -InputObject (New-SfAppSessionAnswer -Token $Session['Token']) -Compress))
        }
        'file' {
            $filePath = [System.IO.Path]::GetFullPath((Join-Path $Session['AppRoot'] $check.File))
            return @{ Status = 200; ContentType = $check.ContentType; Body = [System.IO.File]::ReadAllBytes($filePath); Headers = (Get-SfAppResponseHeaders) }
        }
        'snapshot' {
            try { $json = Get-SfAppSnapshotJson -Repository $Session['Repository'] }
            catch { return (New-SfAppTextAnswer -Status 502 -Text "Start-SfApp could not build the snapshot. $($_.Exception.Message)") }
            return (New-SfAppJsonAnswer -Status 200 -Json $json)
        }
        'action' {
            if ($Request['BodyTooLarge']) {
                $doc = New-SfAppActionAnswer -Action $null -Result 'refused' -Paused $null -Lines @('Start-SfApp refused the action. The request is too large. It wrote nothing.')
                return (New-SfAppJsonAnswer -Status 413 -Json (ConvertTo-Json -InputObject $doc -Depth 5 -Compress))
            }
            $read = ConvertFrom-SfAppActionRequest -Body $Request['Body']
            if (-not $read.Ok) {
                $doc = New-SfAppActionAnswer -Action $null -Result 'refused' -Paused $null -Lines @("Start-SfApp refused the action. $($read.Reason) It wrote nothing.")
                return (New-SfAppJsonAnswer -Status 400 -Json (ConvertTo-Json -InputObject $doc -Depth 5 -Compress))
            }
            $doc = Invoke-SfAppOwnerAction -Repository $Session['Repository'] -Action $read.Action
            return (New-SfAppJsonAnswer -Status 200 -Json (ConvertTo-Json -InputObject $doc -Depth 5 -Compress))
        }
    }
    New-SfAppTextAnswer -Status 500 -Text 'Start-SfApp could not answer the request.'
}

function New-SfAppTimeoutAnswer {
    <#
        The answer to a request that Start-SfApp stopped at its time limit
        (HTTP 504). For an action it is an app-action-answer that says Not
        known: the write can have reached GitHub before the stop.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Request)
    $path = ([string]$Request['RawUrl'] -split '\?')[0]
    if ($path -ceq '/api/action') {
        $doc = New-SfAppActionAnswer -Action $null -Result 'not-known' -Paused $null -Lines @(
            'Not known: Start-SfApp stopped the action at its time limit. The write can have happened.',
            'Reload the page to read GitHub again.')
        return (New-SfAppJsonAnswer -Status 504 -Json (ConvertTo-Json -InputObject $doc -Depth 5 -Compress))
    }
    New-SfAppTextAnswer -Status 504 -Text 'Not known: Start-SfApp stopped the read at its time limit. GitHub did not answer in time.'
}

function New-SfAppBodyTimeoutAnswer {
    <#
        The answer to an owner action whose body did not come in time
        (SF-APP-STALL-1): HTTP 408, an app-action-answer that says nothing was
        written, and Close, so the listener closes the connection after it.
        The action never reached the handler, so no write started.
    #>
    [CmdletBinding()]
    param()
    $doc = New-SfAppActionAnswer -Action $null -Result 'refused' -Paused $null -Lines @('Start-SfApp refused the action. The body of the request did not come in time. It wrote nothing.')
    $answer = New-SfAppJsonAnswer -Status 408 -Json (ConvertTo-Json -InputObject $doc -Depth 5 -Compress)
    $answer['Close'] = $true
    $answer
}

function Invoke-SfAppWorkerRequest {
    <#
        Answers one request in the worker runspace, with the time limit of
        Get-SfAppRequestDeadline. At the limit the worker stops the request,
        and the answer is New-SfAppTimeoutAnswer. A request that throws gives
        HTTP 500.
        -ActionWaits says whether an owner action waits (the loop gives it).
        It stops GET /api/snapshot only: a read can start again at any time.
        An owner action never stops, or nobody would know what it wrote
        (SF-APP-ONE-JOB-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Worker,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Request,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Session,
        [Parameter(Mandatory)][datetime]$Until,
        [Parameter()][AllowNull()][scriptblock]$ActionWaits
    )
    $stopWhen = if ((Get-SfAppRequestCheck -Request $Request -Session $Session).Outcome -ceq 'snapshot') { $ActionWaits } else { $null }
    $deadline = Get-SfAppRequestDeadline -Until $Until
    # The worker's GitHub call gets the same deadline (SF-RETRY-1): a retry
    # wait that would pass it is not made, so the read ends Not known before
    # the limit stops the request.
    $run = Invoke-SfAppOnWorker -Worker $Worker -Until $deadline -StopWhen $stopWhen -Arguments @($Request, $Session, $deadline) -Script {
        param($r, $s, $d)
        & (Get-Module SoftwareFactory) {
            param($r, $s, $d)
            Set-SfGitHubDeadline -Until ([DateTimeOffset]::new([DateTime]::SpecifyKind($d, [DateTimeKind]::Utc)))
            try { Invoke-SfAppRequest -Request $r -Session $s }
            finally { Set-SfGitHubDeadline -Until $null }
        } $r $s $d
    }
    if ($run.Stopped) { return (New-SfAppTextAnswer -Status 503 -Text 'Not known: Start-SfApp stopped the read, because an owner action came first. Read again.') }
    if ($run.TimedOut) { return (New-SfAppTimeoutAnswer -Request $Request) }
    if ($run.Result -is [System.Collections.IDictionary]) { return $run.Result }
    New-SfAppTextAnswer -Status 500 -Text 'Start-SfApp could not answer the request.'
}