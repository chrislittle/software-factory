#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-APP-DEMO-1: the demo mode of the app (design section 11, The demo mode).
#
# Start-SfApp -Demo serves the page with example data. It needs no gh and no
# repository, and it makes no call that leaves the process: the external
# guard blocks gh, git and the web cmdlets, and every boundary function that
# reads or writes GitHub is mocked to throw. It keeps every rule of the local
# server (127.0.0.1, the two tokens, the Host and Origin checks, the fixed
# list of files, the headers). Its fixed list adds demo/demo-snapshot.js, and
# it refuses api/snapshot and api/action, so no page can show the example
# data as a target's data.
#
# The example data: src/app/demo/demo-snapshot.json is an app snapshot, each
# document in it passes its own schema, it names only contoso, and the script
# file beside it is what tools/Update-SfAppDemo.ps1 writes from it.
#
# The data can disagree: the port is 50123, the session token a1..., the
# launch token b2....
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:appRoot = Join-Path $script:repoRoot 'src/app'
    $script:demoJsonPath = Join-Path $script:appRoot 'demo/demo-snapshot.json'
    $script:demoJsPath = Join-Path $script:appRoot 'demo/demo-snapshot.js'
    $script:tool = Join-Path $script:repoRoot 'tools/Update-SfAppDemo.ps1'
    $script:token = 'a1' * 32
    $script:launch = 'b2' * 32
    $script:post = @{ Method = 'POST'; Origin = 'http://127.0.0.1:50123'; ContentType = 'application/json' }

    function New-SfDemoSession {
        @{ Port = 50123; Token = $script:token; LaunchToken = $script:launch; LaunchSpent = $false; Repository = $null; AppRoot = $script:appRoot; Demo = $true }
    }
    function New-SfRealSession {
        @{ Port = 50123; Token = $script:token; LaunchToken = $script:launch; LaunchSpent = $false; Repository = 'contoso/factory-sandbox'; AppRoot = $script:appRoot }
    }
    function New-SfReq {
        param(
            [string]$Method = 'GET', [string]$RawUrl = '/', [AllowNull()][string]$HostHeader = '127.0.0.1:50123',
            [AllowNull()][string]$Origin = $null, [AllowNull()][string]$SessionHeader = ('a1' * 32),
            [AllowNull()][string]$LaunchHeader = $null, [AllowNull()][string]$ContentType = $null, [AllowNull()][string]$Body = $null
        )
        @{ Method = $Method; RawUrl = $RawUrl; HostHeader = $HostHeader; Origin = $Origin; SessionHeader = $SessionHeader; LaunchHeader = $LaunchHeader
            ContentType = $ContentType; Body = $Body; BodyTooLarge = $false }
    }
    function Invoke-SfReq {
        param([hashtable]$Request, [hashtable]$Session)
        InModuleScope SoftwareFactory -Parameters @{ r = $Request; s = $Session } { param($r, $s) Invoke-SfAppRequest -Request $r -Session $s }
    }
    function Get-SfBodyText {
        param($Response)
        if ($Response.Body -is [byte[]]) { return [System.Text.Encoding]::UTF8.GetString($Response.Body) }
        [string]$Response.Body
    }
    function Test-SfSchemaJson {
        <# True when the schema accepts the text, with no error of any kind. #>
        param([string]$Json, [string]$SchemaFile)
        $tjErrors = $null
        $ok = Test-Json -Json $Json -SchemaFile (Join-Path $script:repoRoot $SchemaFile) -ErrorAction SilentlyContinue -ErrorVariable tjErrors
        $ok -and -not @($tjErrors).Count
    }

    # Every boundary function that reads or writes GitHub, for the demo:
    # each one throws, and each test that runs the demo asks that none ran.
    $script:boundary = @('Get-SfAppSnapshotJson', 'Read-SfAppSnapshotReads', 'Invoke-SfAppOwnerAction', 'Invoke-SfGitHubRest', 'Set-SfCoordinatorLabels')
    function Set-SfBoundaryTrap {
        foreach ($name in $script:boundary) {
            Mock -ModuleName SoftwareFactory $name ([scriptblock]::Create("throw 'The demo called $name.'"))
        }
    }
    function Assert-SfNoBoundaryCall {
        foreach ($name in $script:boundary) { Should -Invoke -ModuleName SoftwareFactory $name -Times 0 -Exactly -Because "the demo calls no $name" }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Start-SfApp -Demo: the start and the stop' {

    BeforeAll {
        Mock -ModuleName SoftwareFactory Open-SfAppListener { [pscustomobject]@{ Listener = 'stand-in'; Port = 50123 } }
        Mock -ModuleName SoftwareFactory Close-SfAppListener { }
        Mock -ModuleName SoftwareFactory New-SfAppWorker { 'worker' }
        Mock -ModuleName SoftwareFactory Close-SfAppWorker { }
        Mock -ModuleName SoftwareFactory Invoke-SfAppListenerLoop { }
        Mock -ModuleName SoftwareFactory Open-SfAppBrowser { $true }
        Mock -ModuleName SoftwareFactory Write-SfAppConsoleLine { }
    }

    It 'refuses -Demo together with -Repository, and opens nothing' {
        { Start-SfApp -Demo -Repository 'contoso/factory-sandbox' 6>$null } | Should -Throw
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppListener -Times 0 -Exactly
    }

    It 'still needs -Repository when -Demo is not given' {
        (Get-Command Start-SfApp).ParameterSets | Where-Object IsDefault | ForEach-Object Name | Should -Be 'Repository'
        $demoSet = (Get-Command Start-SfApp).ParameterSets | Where-Object Name -EQ 'Demo'
        @($demoSet.Parameters | Where-Object IsMandatory | ForEach-Object Name) | Should -Be @('Demo')
        @($demoSet.Parameters | ForEach-Object Name) | Should -Not -Contain 'Repository'
    }

    It 'opens the browser at the demo address with the launch token, and prints no token' {
        $said = @(Start-SfApp -Demo -Minutes 5 6>&1 | ForEach-Object { [string]$_ })
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppBrowser -Times 1 -Exactly -ParameterFilter { $Url -match '^http://127\.0\.0\.1:50123/\?demo#launch=[0-9a-f]{64}$' }
        ($said -join ' ') | Should -Not -Match '[0-9a-f]{64}'
        ($said -join ' ') | Should -Match 'http://127\.0\.0\.1:50123/'
        ($said -join ' ') | Should -BeLike '*demo*example data*'
        ($said -join ' ') | Should -BeLike '*nothing on GitHub*'
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppConsoleLine -Times 0 -Exactly
    }

    It 'with -NoBrowser, writes the demo address with the launch token to the console only' {
        Start-SfApp -Demo -Minutes 5 -NoBrowser 6>$null
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppBrowser -Times 0 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppConsoleLine -Times 1 -Exactly -ParameterFilter { $Text -match '^http://127\.0\.0\.1:50123/\?demo#launch=[0-9a-f]{64}$' }
    }

    It 'keeps the time limit and the port, and closes the listener and the worker' {
        $before = [DateTime]::UtcNow
        Start-SfApp -Demo -Port 50200 -Minutes 7 6>$null
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppListener -Times 1 -Exactly -ParameterFilter { $Port -eq 50200 }
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppListenerLoop -Times 1 -Exactly -ParameterFilter {
            ($Until - $before).TotalMinutes -ge 7 -and ($Until - $before).TotalMinutes -lt 7.5
        }
        Should -Invoke -ModuleName SoftwareFactory Close-SfAppListener -Times 1 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Close-SfAppWorker -Times 1 -Exactly
    }
}

Describe 'Start-SfApp -Demo: requests through the session it makes' {

    BeforeAll {
        Mock -ModuleName SoftwareFactory Open-SfAppListener { [pscustomobject]@{ Listener = 'stand-in'; Port = 50123 } }
        Mock -ModuleName SoftwareFactory Close-SfAppListener { }
        Mock -ModuleName SoftwareFactory New-SfAppWorker { 'worker' }
        Mock -ModuleName SoftwareFactory Close-SfAppWorker { }
        Mock -ModuleName SoftwareFactory Write-SfAppConsoleLine { }
        # The page takes the launch token from the address the browser opens.
        Mock -ModuleName SoftwareFactory Open-SfAppBrowser { $script:opened = $Url; $true }
        # The worker runspace is the same code in a second runspace: here the
        # request runs in this one, with the session Start-SfApp made.
        Mock -ModuleName SoftwareFactory Invoke-SfAppWorkerRequest {
            InModuleScope SoftwareFactory -Parameters @{ r = $Request; s = $Session } { param($r, $s) Invoke-SfAppRequest -Request $r -Session $s }
        }
    }

    It 'serves the page and the example data, keeps the session, refuses api/snapshot and api/action, and calls no boundary function' {
        Set-SfBoundaryTrap
        $script:answers = @{}
        Mock -ModuleName SoftwareFactory Invoke-SfAppListenerLoop {
            $launchToken = ($script:opened -split '#launch=')[1]
            $ask = { param($name, $req) $script:answers[$name] = & $Handler $req }
            & $ask 'page' @{ Method = 'GET'; RawUrl = '/?demo'; HostHeader = '127.0.0.1:50123'; Origin = $null; SessionHeader = $null; LaunchHeader = $null; ContentType = $null; Body = $null; BodyTooLarge = $false }
            & $ask 'data' @{ Method = 'GET'; RawUrl = '/demo/demo-snapshot.js'; HostHeader = '127.0.0.1:50123'; Origin = $null; SessionHeader = $null; LaunchHeader = $null; ContentType = $null; Body = $null; BodyTooLarge = $false }
            & $ask 'session' @{ Method = 'POST'; RawUrl = '/api/session'; HostHeader = '127.0.0.1:50123'; Origin = 'http://127.0.0.1:50123'; SessionHeader = $null; LaunchHeader = $launchToken; ContentType = $null; Body = $null; BodyTooLarge = $false }
            $sessionToken = ([string]$script:answers['session'].Body | ConvertFrom-Json).session
            & $ask 'snapshot' @{ Method = 'GET'; RawUrl = '/api/snapshot'; HostHeader = '127.0.0.1:50123'; Origin = $null; SessionHeader = $sessionToken; LaunchHeader = $null; ContentType = $null; Body = $null; BodyTooLarge = $false }
            & $ask 'action' @{ Method = 'POST'; RawUrl = '/api/action'; HostHeader = '127.0.0.1:50123'; Origin = 'http://127.0.0.1:50123'; SessionHeader = $sessionToken; LaunchHeader = $null; ContentType = 'application/json'; Body = '{"schemaVersion":1,"action":"pause"}'; BodyTooLarge = $false }
            & $ask 'host' @{ Method = 'GET'; RawUrl = '/demo/demo-snapshot.js'; HostHeader = 'demo.example.com'; Origin = $null; SessionHeader = $null; LaunchHeader = $null; ContentType = $null; Body = $null; BodyTooLarge = $false }
        }
        Start-SfApp -Demo -Minutes 5 6>$null

        $script:answers['page'].Status | Should -Be 200
        $script:answers['data'].Status | Should -Be 200
        $script:answers['data'].ContentType | Should -BeExactly 'text/javascript; charset=utf-8'
        [System.Linq.Enumerable]::SequenceEqual([byte[]]$script:answers['data'].Body, [System.IO.File]::ReadAllBytes($script:demoJsPath)) | Should -BeTrue
        $script:answers['session'].Status | Should -Be 200
        $script:answers['snapshot'].Status | Should -Be 403
        Get-SfBodyText $script:answers['snapshot'] | Should -BeLike '*demo*'
        $script:answers['action'].Status | Should -Be 403
        Get-SfBodyText $script:answers['action'] | Should -BeLike '*writes nothing*'
        $script:answers['host'].Status | Should -Be 403
        Assert-SfNoBoundaryCall
    }
}

Describe 'Start-SfApp -Demo: the rules of one request' {

    BeforeAll { Set-SfBoundaryTrap }

    It 'serves demo/demo-snapshot.js only in the demo; a real session gives HTTP 404' {
        (Invoke-SfReq (New-SfReq -RawUrl '/demo/demo-snapshot.js' -SessionHeader $null) (New-SfDemoSession)).Status | Should -Be 200
        (Invoke-SfReq (New-SfReq -RawUrl '/demo/demo-snapshot.js' -SessionHeader $null) (New-SfRealSession)).Status | Should -Be 404
    }

    It 'has exactly the real list of files plus the example data in the demo' {
        $real = InModuleScope SoftwareFactory { Get-SfAppServerFileMap }
        @($real.Keys) | Should -Be @('/', '/index.html', '/external/data.js')
        $demo = InModuleScope SoftwareFactory { Get-SfAppServerFileMap -Demo }
        @($demo.Keys) | Should -Be @('/', '/index.html', '/external/data.js', '/demo/demo-snapshot.js')
        $demo['/demo/demo-snapshot.js'].File | Should -BeExactly 'demo/demo-snapshot.js'
        $demo['/demo/demo-snapshot.js'].ContentType | Should -BeExactly 'text/javascript; charset=utf-8'
    }

    It 'refuses GET /api/snapshot with the session token, HTTP 403, and reads nothing' {
        $answer = Invoke-SfReq (New-SfReq -RawUrl '/api/snapshot') (New-SfDemoSession)
        $answer.Status | Should -Be 403
        Get-SfBodyText $answer | Should -BeLike 'Start-SfApp refused the request.*demo*'
        Assert-SfNoBoundaryCall
    }

    It 'refuses POST /api/action with the session token, HTTP 403, and writes nothing' {
        $answer = Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/action' -Body '{"schemaVersion":1,"action":"pause"}') (New-SfDemoSession)
        $answer.Status | Should -Be 403
        Get-SfBodyText $answer | Should -BeLike 'Start-SfApp refused the request.*writes nothing*'
        Assert-SfNoBoundaryCall
    }

    It 'keeps the session rule: <What>, HTTP 403' -ForEach @(
        @{ What = 'api/snapshot with no session token';  Req = @{ RawUrl = '/api/snapshot'; SessionHeader = $null } }
        @{ What = 'api/snapshot with a wrong token';      Req = @{ RawUrl = '/api/snapshot'; SessionHeader = ('c3' * 32) } }
        @{ What = 'api/action with no session token';    Req = @{ Method = 'POST'; RawUrl = '/api/action'; Origin = 'http://127.0.0.1:50123'; ContentType = 'application/json'; SessionHeader = $null; Body = '{"schemaVersion":1,"action":"pause"}' } }
        @{ What = 'another Host';                         Req = @{ RawUrl = '/'; HostHeader = 'localhost:50123'; SessionHeader = $null } }
        @{ What = 'another Origin';                       Req = @{ RawUrl = '/demo/demo-snapshot.js'; Origin = 'http://127.0.0.1:50124'; SessionHeader = $null } }
    ) {
        $answer = Invoke-SfReq (New-SfReq @Req) (New-SfDemoSession)
        $answer.Status | Should -Be 403
        Get-SfBodyText $answer | Should -Not -BeLike '*demo*'
    }

    It 'gives the session token once for the launch token, as the real server does' {
        $s = New-SfDemoSession
        (Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/session' -SessionHeader $null -LaunchHeader $script:launch) $s).Status | Should -Be 200
        (Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/session' -SessionHeader $null -LaunchHeader $script:launch) $s).Status | Should -Be 403
    }

    It 'puts the same fixed headers on every demo answer, with the same Content-Security-Policy' {
        $headers = InModuleScope SoftwareFactory { Get-SfAppResponseHeaders }
        foreach ($req in @((New-SfReq -RawUrl '/?demo' -SessionHeader $null), (New-SfReq -RawUrl '/demo/demo-snapshot.js' -SessionHeader $null), (New-SfReq -RawUrl '/api/snapshot'))) {
            $answer = Invoke-SfReq $req (New-SfDemoSession)
            ($answer.Headers | ConvertTo-Json -Compress) | Should -BeExactly ($headers | ConvertTo-Json -Compress)
            $answer.Headers.Keys | Should -Not -Contain 'Set-Cookie'
        }
        $headers['Content-Security-Policy'] | Should -BeExactly "default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
    }

    It 'a demo session from New-SfAppServerSession needs no repository, and a real one is not a demo' {
        $demo = InModuleScope SoftwareFactory { New-SfAppServerSession -Port 50123 -AppRoot 'C:\app' -Demo }
        $demo.Demo | Should -BeTrue
        $demo.Repository | Should -BeNullOrEmpty
        $real = InModuleScope SoftwareFactory { New-SfAppServerSession -Port 50123 -Repository 'contoso/factory-sandbox' -AppRoot 'C:\app' }
        $real.Demo | Should -BeFalse
        # Read, not called: a call with no -Repository asks for one
        # (SF-TEST-ONE-FILE-PROMPT-1).
        $repositorySet = InModuleScope SoftwareFactory { (Get-Command New-SfAppServerSession).ParameterSets } | Where-Object IsDefault
        @($repositorySet.Parameters | Where-Object IsMandatory | ForEach-Object Name) | Should -Be @('Port', 'Repository', 'AppRoot')
    }

    It 'the launch address has ?demo only in the demo' {
        InModuleScope SoftwareFactory { Get-SfAppLaunchUrl -Port 50123 -LaunchToken ('b2' * 32) -Demo } | Should -BeExactly ('http://127.0.0.1:50123/?demo#launch=' + ('b2' * 32))
        InModuleScope SoftwareFactory { Get-SfAppLaunchUrl -Port 50123 -LaunchToken ('b2' * 32) } | Should -BeExactly ('http://127.0.0.1:50123/#launch=' + ('b2' * 32))
    }
}

Describe 'the example data of the demo' {

    BeforeAll {
        $script:demoText = [System.IO.File]::ReadAllText($script:demoJsonPath)
        $script:demoDoc = $script:demoText | ConvertFrom-Json -Depth 50
    }

    It 'is an app snapshot that the schema accepts' {
        Test-SfSchemaJson -Json $script:demoText -SchemaFile 'schemas/app-snapshot.schema.json' | Should -BeTrue
    }

    It 'each status comment, the settings file and the registry in it pass their own schema' {
        $entry = $script:demoDoc.repositories[0]
        $checked = 0
        foreach ($job in $entry.jobs) {
            if ($job.status.result -ne 'ok') { continue }
            Test-SfSchemaJson -Json ($job.status.document | ConvertTo-Json -Depth 20) -SchemaFile 'schemas/job-status.schema.json' | Should -BeTrue -Because "job $($job.issue)"
            $checked++
        }
        $checked | Should -BeGreaterThan 10
        Test-SfSchemaJson -Json ($entry.settings.document | ConvertTo-Json -Depth 20) -SchemaFile 'schemas/target-settings.schema.json' | Should -BeTrue
        Test-SfSchemaJson -Json ($entry.registry.document | ConvertTo-Json -Depth 20) -SchemaFile 'schemas/work-types.schema.json' | Should -BeTrue
    }

    It 'names only contoso: every repository, owner, login and GitHub link' {
        # "target" and "public" are the place of a later release step (schema target-settings), not a repository name.
        $repos = @([regex]::Matches($script:demoText, '"(?:repository|publicRepository)": "([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -cnotin 'target', 'public' })
        $repos.Count | Should -BeGreaterThan 1
        foreach ($r in $repos) { $r | Should -BeLike 'contoso/*' }
        $logins = @([regex]::Matches($script:demoText, '"login": "([^"]+)"') | ForEach-Object { $_.Groups[1].Value }) + @($script:demoDoc.repositories[0].settings.document.owners)
        $logins.Count | Should -BeGreaterThan 1
        foreach ($l in $logins) { $l | Should -BeLike 'contoso-*' }
        $owners = @([regex]::Matches($script:demoText, 'https://github\.com/([^/"]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $owners | Should -Be @('contoso')
    }

    It 'the script file is what tools/Update-SfAppDemo.ps1 writes (run the tool)' {
        $out = Join-Path $TestDrive 'demo-snapshot.js'
        & $script:tool -Root $script:repoRoot -OutPath $out
        [System.IO.File]::ReadAllText($script:demoJsPath) | Should -BeExactly ([System.IO.File]::ReadAllText($out)) -Because 'run tools/Update-SfAppDemo.ps1 and commit the result'
    }

    It 'the tool writes the data of a planted JSON file, and the script file sets one global name' {
        $root = Join-Path $TestDrive 'planted'
        $null = New-Item -ItemType Directory -Force (Join-Path $root 'src/app/demo'), (Join-Path $root 'schemas')
        Copy-Item (Join-Path $script:repoRoot 'schemas/app-snapshot.schema.json') (Join-Path $root 'schemas')
        [System.IO.File]::WriteAllText((Join-Path $root 'src/app/demo/demo-snapshot.json'), '{"schemaVersion":2,"repositories":[]}')
        & $script:tool -Root $root
        $js = [System.IO.File]::ReadAllText((Join-Path $root 'src/app/demo/demo-snapshot.js'))
        $js | Should -Match "(?m)^window\.SF_DEMO_SNAPSHOT = \{`"schemaVersion`":2,`"repositories`":\[\]\};$"
        $js | Should -Not -Match "`r"
    }

    It 'the tool refuses a JSON file that the app-snapshot schema refuses, and writes nothing' {
        $root = Join-Path $TestDrive 'bad'
        $null = New-Item -ItemType Directory -Force (Join-Path $root 'src/app/demo'), (Join-Path $root 'schemas')
        Copy-Item (Join-Path $script:repoRoot 'schemas/app-snapshot.schema.json') (Join-Path $root 'schemas')
        [System.IO.File]::WriteAllText((Join-Path $root 'src/app/demo/demo-snapshot.json'), '{"schemaVersion":3,"repositories":[]}')
        { & $script:tool -Root $root } | Should -Throw '*app-snapshot*'
        Test-Path (Join-Path $root 'src/app/demo/demo-snapshot.js') | Should -BeFalse
    }
}

Describe 'the page that opens the demo as a local file' {

    It 'demo.html only sends the browser to index.html?demo, and holds no script' {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:appRoot 'demo.html'))
        $text | Should -Match '<meta http-equiv="refresh" content="0; url=index\.html\?demo">'
        $text | Should -Match '<a href="index\.html\?demo">'
        $text | Should -Not -Match '(?i)<script'
    }
}
