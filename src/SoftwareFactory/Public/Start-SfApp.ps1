function Start-SfApp {
    <#
    .SYNOPSIS
        Serves the Software Factory app on this PC only, at
        http://127.0.0.1:<port>/, for one target repository or as a demo with
        example data, and opens it in the default browser.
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

        With -Demo (SF-APP-DEMO-1, design section 11, The demo mode), it needs
        no repository and no gh. The page shows example data and says so on
        every screen. The server reads nothing on GitHub and writes nothing on
        GitHub: it refuses every /api/ read and write except the session.

        Every request needs the Host 127.0.0.1:<port> and, when it has one,
        the Origin http://127.0.0.1:<port>. Every /api/ request needs the
        session token. It serves only a fixed list of the files of src/app.

        It runs in this PowerShell window. It stops after -Minutes, or on
        Ctrl+C, and closes the port. Each request has a time limit of 120
        seconds and never runs past -Minutes. Nothing keeps running after it.
    .PARAMETER Repository
        The target, as <owner>/<name>.
    .PARAMETER Demo
        Serves the demo: the page with example data, and no repository.
    .PARAMETER Port
        The port to listen on, from 1024 to 65535. With no port, the system
        gives a free one.
    .PARAMETER Minutes
        How long it runs, from 1 to 480 minutes. Default 60.
    .PARAMETER NoBrowser
        Opens no browser. Start-SfApp writes the address to the console.
    .EXAMPLE
        Start-SfApp -Repository contoso/factory-sandbox
    .EXAMPLE
        Start-SfApp -Demo
    #>
    [CmdletBinding(DefaultParameterSetName = 'Repository')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Repository')][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory, ParameterSetName = 'Demo')][switch]$Demo,
        [Parameter()][ValidateRange(1024, 65535)][int]$Port = 0,
        [Parameter()][ValidateRange(1, 480)][int]$Minutes = 60,
        [Parameter()][switch]$NoBrowser
    )
    # src/app of the factory. A file of the list that is not there stops the
    # start, and the error names it (SF-MODULE-PACKAGE-1).
    $appRoot = [System.IO.Path]::GetDirectoryName((Get-SfFactoryFilePath -Path 'src/app/index.html'))
    $map = Get-SfAppServerFileMap -Demo:$Demo
    foreach ($key in $map.Keys) { $null = Get-SfFactoryFilePath -Path "src/app/$($map[$key].File)" }
    # One splat for each mode, so the demo never carries a repository and a
    # run for a repository never carries the demo.
    $mode = if ($Demo) { @{ Demo = $true } } else { @{ Repository = $Repository } }

    $opened = $null
    $worker = $null
    try {
        $worker = New-SfAppWorker
        $opened = Open-SfAppListener -Port $Port
        $until = [DateTime]::UtcNow.AddMinutes($Minutes)
        $session = New-SfAppServerSession -Port $opened.Port -AppRoot $appRoot @mode
        $launchUrl = Get-SfAppLaunchUrl -Port $opened.Port -LaunchToken $session.LaunchToken -Demo:$Demo
        $browser = 'not-asked'
        if (-not $NoBrowser) { $browser = if (Open-SfAppBrowser -Url $launchUrl) { 'opened' } else { 'failed' } }
        # No line through Write-Host holds a token: a transcript keeps those.
        foreach ($line in (Get-SfAppStartLines -Port $opened.Port -Until $until -Browser $browser @mode)) {
            Write-Host $line
        }
        if ($browser -ne 'opened') { Write-SfAppConsoleLine -Text $launchUrl }
        # The handler runs inside the loop's own call, so it finds $session,
        # $worker and $until in this function's scope. No GetNewClosure: a
        # closure gets a new module scope, which cannot see the module's
        # private functions.
        # SF-APP-STALL-1: the loop reads a body only for a request whose
        # headers passed the checks of this run's session.
        Invoke-SfAppListenerLoop -Listener $opened.Listener -Until $until -TakesBody {
            param($request)
            Test-SfAppRequestTakesBody -Request $request -Session $session
        } -Handler {
            param($request, $actionWaits)
            Invoke-SfAppWorkerRequest -Worker $worker -Request $request -Session $session -Until $until -ActionWaits $actionWaits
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
