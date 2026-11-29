function Start-SfApp {
    <#
    .SYNOPSIS
        Serves the Software Factory app on this PC only, at
        http://127.0.0.1:<port>/, for one target repository, and opens it in
        the default browser.
    .DESCRIPTION
        SF-APP-LOCAL-1, design section 11 (The local server). The app as a
        Claude artifact needs a Claude account; Start-SfApp needs PowerShell
        7, this module, and gh signed in as the owner. It needs no Azure and
        puts nothing on the web.

        It opens the default browser at an address with a one-time launch
        token. The page trades that token once for a session token, which it
        keeps in sessionStorage and sends in a header. No token is in a
        cookie, and Start-SfApp prints no token. With -NoBrowser, or when the
        browser does not open, it writes the address straight to the console,
        where a transcript does not keep it.

        The page reads a fresh app snapshot from GitHub through gh, and can
        pause the factory or remove the pause (a label on the control issue).
        The page never gets a GitHub token.

        Every request needs the Host 127.0.0.1:<port> and, when it has one,
        the Origin http://127.0.0.1:<port>. Every /api/ request needs the
        session token. It serves only a fixed list of the files of src/app.

        It runs in this PowerShell window. It stops after -Minutes, or on
        Ctrl+C, and closes the port. Each request has a time limit of 120
        seconds and never runs past -Minutes. Nothing keeps running after it.
    .PARAMETER Repository
        The target, as <owner>/<name>.
    .PARAMETER Port
        The port to listen on, from 1024 to 65535. With no port, the system
        gives a free one.
    .PARAMETER Minutes
        How long it runs, from 1 to 480 minutes. Default 60.
    .PARAMETER NoBrowser
        Opens no browser. Start-SfApp writes the address to the console.
    .EXAMPLE
        Start-SfApp -Repository contoso/factory-sandbox
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter()][ValidateRange(1024, 65535)][int]$Port = 0,
        [Parameter()][ValidateRange(1, 480)][int]$Minutes = 60,
        [Parameter()][switch]$NoBrowser
    )
    # src/app in the same clone as the module.
    $appRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'app'))
    $map = Get-SfAppServerFileMap
    foreach ($key in $map.Keys) {
        $filePath = Join-Path $appRoot $map[$key].File
        if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) { throw "Start-SfApp cannot find the app file $filePath." }
    }

    $opened = $null
    $worker = $null
    try {
        $worker = New-SfAppWorker
        $opened = Open-SfAppListener -Port $Port
        $until = [DateTime]::UtcNow.AddMinutes($Minutes)
        $session = New-SfAppServerSession -Port $opened.Port -Repository $Repository -AppRoot $appRoot
        $launchUrl = Get-SfAppLaunchUrl -Port $opened.Port -LaunchToken $session.LaunchToken
        $browser = 'not-asked'
        if (-not $NoBrowser) { $browser = if (Open-SfAppBrowser -Url $launchUrl) { 'opened' } else { 'failed' } }
        # No line through Write-Host holds a token: a transcript keeps those.
        foreach ($line in (Get-SfAppStartLines -Repository $Repository -Port $opened.Port -Until $until -Browser $browser)) {
            Write-Host $line
        }
        if ($browser -ne 'opened') { Write-SfAppConsoleLine -Text $launchUrl }
        # The handler runs inside the loop's own call, so it finds $session,
        # $worker and $until in this function's scope. No GetNewClosure: a
        # closure gets a new module scope, which cannot see the module's
        # private functions.
        Invoke-SfAppListenerLoop -Listener $opened.Listener -Until $until -Handler {
            param($request)
            Invoke-SfAppWorkerRequest -Worker $worker -Request $request -Session $session -Until $until
        }
        Write-Host 'Start-SfApp reached its time limit.'
    }
    finally {
        Close-SfAppWorker -Worker $worker
        if ($null -ne $opened) {
            Close-SfAppListener -Listener $opened.Listener
            Write-Host 'Start-SfApp stopped. The port is closed.'
        }
    }
}
