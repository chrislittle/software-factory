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
    $reads = Read-SfAppSnapshotReads -Repository $Repository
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
        HostHeader, Origin, Cookie, ContentType, Body, BodyTooLarge).
        -Session: Port, Token, Repository and AppRoot (the folder src/app).
        Every answer carries the headers of Get-SfAppResponseHeaders, and no
        CORS header.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Request,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Session
    )
    $check = Get-SfAppRequestCheck -Request $Request -Session $Session
    switch ($check.Outcome) {
        'refuse' {
            return (New-SfAppTextAnswer -Status $check.Status -Text "Start-SfApp refused the request. $($check.Reason) Open the address that Start-SfApp printed.")
        }
        'exchange' {
            # The token leaves the address bar: the browser goes to / with
            # the cookie, which the page cannot read (HttpOnly).
            $answer = New-SfAppTextAnswer -Status 303 -Text 'Start-SfApp opens the app.'
            $answer.Headers['Location'] = '/'
            $answer.Headers['Set-Cookie'] = '{0}={1}; HttpOnly; SameSite=Strict; Path=/' -f (Get-SfAppCookieName -Port ([int]$Session['Port'])), $Session['Token']
            return $answer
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
