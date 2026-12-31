#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-APP-LOCAL-1: Start-SfApp serves the app on 127.0.0.1 only (design section
# 11, The local server).
#
# The rules are pure functions, driven here with no listener and no network:
# - the request check: the Host, the Origin, the fixed list of paths, the
#   method and the media type; every /api/ request needs the session token in
#   the header X-Sf-Session (never a cookie: a cookie is not kept apart by
#   port, RFC 6265 section 8.5);
# - the launch token: it works once in a run, and a wrong one does not spend it;
# - the owner action: the request document (schema app-action), the fixed map
#   from an action to one GitHub REST call, the gate (the settings file and
#   owners) and the answer (schema app-action-answer), which says done only
#   when the control issue read again gives what the owner asked for;
# - the headers of every answer: no CORS header, no cookie;
# - the time limit of one request, in a second runspace.
# The boundary functions (Invoke-SfGitHubRest, Get-SfMergeProofFile,
# Get-SfMergeProofList, Set-SfCoordinatorLabels, the snapshot reads,
# the browser start) are mocked. The listener loop is driven with a stand-in
# listener.
#
# The data can disagree: the port is 50123 and the other port 50124; the
# session token is a1..., the launch token b2...; the control issue is 8,
# while the settings sample names issue 1.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # SF-RETRY-1: the boundary waits before a retry and between two writes.
    # No test here sleeps: the wait is mocked for the whole file.
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:port = 50123
    $script:token = 'a1' * 32
    $script:launch = 'b2' * 32
    $script:appRoot = Join-Path $script:repoRoot 'src/app'
    $script:actionSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/app-action.schema.json'))
    $script:answerSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/app-action-answer.schema.json'))
    $script:sessionSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/app-session.schema.json'))

    function New-SfSession {
        @{ Port = $script:port; Token = $script:token; LaunchToken = $script:launch; LaunchSpent = $false; Repository = 'contoso/factory-sandbox'; AppRoot = $script:appRoot }
    }
    $script:session = New-SfSession

    function New-SfReq {
        <# A request as the listener hands it over, good by default. #>
        param(
            [string]$Method = 'GET', [string]$RawUrl = '/', [AllowNull()][string]$HostHeader = '127.0.0.1:50123',
            [AllowNull()][string]$Origin = $null, [AllowNull()][string]$SessionHeader = ('a1' * 32),
            [AllowNull()][string]$LaunchHeader = $null, [AllowNull()][string]$Cookie = $null,
            [AllowNull()][string]$ContentType = $null, [AllowNull()][string]$Body = $null, [bool]$BodyTooLarge = $false
        )
        @{ Method = $Method; RawUrl = $RawUrl; HostHeader = $HostHeader; Origin = $Origin; SessionHeader = $SessionHeader; LaunchHeader = $LaunchHeader
            Cookie = $Cookie; ContentType = $ContentType; Body = $Body; BodyTooLarge = $BodyTooLarge }
    }

    function Get-SfCheck {
        param([hashtable]$Request)
        InModuleScope SoftwareFactory -Parameters @{ r = $Request; s = $script:session } { param($r, $s) Get-SfAppRequestCheck -Request $r -Session $s }
    }

    function Invoke-SfReq {
        param([hashtable]$Request, [hashtable]$Session = $script:session)
        InModuleScope SoftwareFactory -Parameters @{ r = $Request; s = $Session } { param($r, $s) Invoke-SfAppRequest -Request $r -Session $s }
    }

    function Test-SfSchemaJson {
        <# True when the schema accepts the text, with no error of any kind. #>
        param([string]$Json, [string]$Schema)
        $tjErrors = $null
        $ok = Test-Json -Json $Json -Schema $Schema -ErrorAction SilentlyContinue -ErrorVariable tjErrors
        $ok -and -not @($tjErrors).Count
    }

    function Test-SfAnswerJson { param([string]$Json) Test-SfSchemaJson -Json $Json -Schema $script:answerSchema }

    function Get-SfBodyText {
        param($Response)
        if ($Response.Body -is [byte[]]) { return [System.Text.Encoding]::UTF8.GetString($Response.Body) }
        [string]$Response.Body
    }

    $script:post = @{ Method = 'POST'; Origin = 'http://127.0.0.1:50123'; ContentType = 'application/json' }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Start-SfApp: the tokens' {

    It 'is 32 random bytes, written as 64 lower-case hex characters, new at each call' {
        $one = InModuleScope SoftwareFactory { New-SfAppSessionToken }
        $two = InModuleScope SoftwareFactory { New-SfAppSessionToken }
        $one | Should -MatchExactly '^[0-9a-f]{64}$'
        $two | Should -MatchExactly '^[0-9a-f]{64}$'
        $one | Should -Not -Be $two
    }

    It 'compares a given token with the session token: <What>' -ForEach @(
        @{ What = 'the same token';   Given = ('a1' * 32);       Want = $true }
        @{ What = 'another token';    Given = ('a2' * 32);       Want = $false }
        @{ What = 'a shorter token';  Given = ('a1' * 31);       Want = $false }
        @{ What = 'the token in capitals'; Given = ('A1' * 32);  Want = $false }
        @{ What = 'an empty token';   Given = '';                Want = $false }
        @{ What = 'no token';         Given = $null;             Want = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ g = $Given; t = ('a1' * 32) } { param($g, $t) Test-SfAppSessionToken -Given $g -Token $t } | Should -Be $Want
    }

    It 'the launch token works once, and then it is spent' {
        $s = New-SfSession
        $first = InModuleScope SoftwareFactory -Parameters @{ s = $s } { param($s) Use-SfAppLaunchToken -Session $s -Given ('b2' * 32) }
        $first.Ok | Should -BeTrue
        $s.LaunchSpent | Should -BeTrue
        $second = InModuleScope SoftwareFactory -Parameters @{ s = $s } { param($s) Use-SfAppLaunchToken -Session $s -Given ('b2' * 32) }
        $second.Ok | Should -BeFalse
        $second.Reason | Should -BeLike '*works once*'
        # SF-APP-STALL-1 (SR-10): a spent launch token can mean that another
        # program took the session, so the owner stops this run first.
        $second.Reason | Should -BeLike '*Another program can have taken the session.*'
        $second.Reason | Should -BeLike '*Stop Start-SfApp and start it again.'
    }

    It 'a wrong launch token is refused and does not spend the right one: <What>' -ForEach @(
        @{ What = 'another token';  Given = ('b3' * 32) }
        @{ What = 'the session token'; Given = ('a1' * 32) }
        @{ What = 'no token';       Given = $null }
    ) {
        $s = New-SfSession
        (InModuleScope SoftwareFactory -Parameters @{ s = $s; g = $Given } { param($s, $g) Use-SfAppLaunchToken -Session $s -Given $g }).Ok | Should -BeFalse
        $s.LaunchSpent | Should -BeFalse
        (InModuleScope SoftwareFactory -Parameters @{ s = $s } { param($s) Use-SfAppLaunchToken -Session $s -Given ('b2' * 32) }).Ok | Should -BeTrue
    }

    It 'the address the browser opens holds the launch token in the fragment only' {
        $url = InModuleScope SoftwareFactory { Get-SfAppLaunchUrl -Port 50123 -LaunchToken ('b2' * 32) }
        $url | Should -BeExactly ('http://127.0.0.1:50123/#launch=' + ('b2' * 32))
    }
}

Describe 'Start-SfApp: the request check' {

    It 'serves <Path> from the fixed list with no token' -ForEach @(
        @{ Path = '/';                 File = 'index.html';       Type = 'text/html; charset=utf-8' }
        @{ Path = '/index.html';       File = 'index.html';       Type = 'text/html; charset=utf-8' }
        @{ Path = '/external/data.js'; File = 'external/data.js'; Type = 'text/javascript; charset=utf-8' }
    ) {
        $check = Get-SfCheck (New-SfReq -RawUrl $Path -SessionHeader $null)
        $check.Outcome | Should -Be 'file'
        $check.File | Should -BeExactly $File
        $check.ContentType | Should -BeExactly $Type
    }

    It 'refuses <Path> with <What>, HTTP 403' -ForEach @(
        @{ Path = '/api/snapshot'; What = 'no session token';             Header = $null;              Cookie = $null }
        @{ Path = '/api/snapshot'; What = 'another session token';        Header = ('a2' * 32);        Cookie = $null }
        @{ Path = '/api/snapshot'; What = 'the token in capitals';        Header = ('A1' * 32);        Cookie = $null }
        @{ Path = '/api/snapshot'; What = 'the launch token';             Header = ('b2' * 32);        Cookie = $null }
        @{ Path = '/api/snapshot'; What = 'the right token in a cookie only'; Header = $null;          Cookie = ('sf_session=' + ('a1' * 32)) }
        @{ Path = '/api/other';    What = 'no session token';             Header = $null;              Cookie = $null }
    ) {
        $check = Get-SfCheck (New-SfReq -RawUrl $Path -SessionHeader $Header -Cookie $Cookie)
        $check.Outcome | Should -Be 'refuse'
        $check.Status | Should -Be 403
        $check.Reason | Should -BeLike '*session token*'
    }

    It 'refuses POST /api/action with no session token, HTTP 403' {
        (Get-SfCheck (New-SfReq @script:post -RawUrl '/api/action' -SessionHeader $null)).Status | Should -Be 403
    }

    It 'refuses the Host <HostName>, HTTP 403' -ForEach @(
        @{ HostName = 'localhost:50123' }
        @{ HostName = '127.0.0.1:50124' }
        @{ HostName = '127.0.0.1' }
        @{ HostName = 'evil.example.com:50123' }
        @{ HostName = '[::1]:50123' }
        @{ HostName = '' }
        @{ HostName = $null }
    ) {
        foreach ($path in '/', '/api/snapshot') {
            $check = Get-SfCheck (New-SfReq -RawUrl $path -HostHeader $HostName)
            $check.Outcome | Should -Be 'refuse'
            $check.Status | Should -Be 403
            $check.Reason | Should -BeLike '*Host*'
        }
    }

    It 'refuses the Origin <OriginName>, HTTP 403' -ForEach @(
        @{ OriginName = 'https://evil.example.com' }
        @{ OriginName = 'http://127.0.0.1:50124' }
        @{ OriginName = 'http://localhost:50123' }
        @{ OriginName = 'null' }
        @{ OriginName = 'http://127.0.0.1:50123/' }
    ) {
        $check = Get-SfCheck (New-SfReq -Origin $OriginName)
        $check.Status | Should -Be 403
        $check.Reason | Should -BeLike '*Origin*'
    }

    It 'takes a request with its own Origin, and a GET with no Origin' {
        (Get-SfCheck (New-SfReq -Origin 'http://127.0.0.1:50123')).Outcome | Should -Be 'file'
        (Get-SfCheck (New-SfReq -Origin $null)).Outcome | Should -Be 'file'
    }

    It 'routes POST /api/session with the launch header and its own Origin to the session, with no session token' {
        $check = Get-SfCheck (New-SfReq @script:post -RawUrl '/api/session' -SessionHeader $null -LaunchHeader ('b2' * 32))
        $check.Outcome | Should -Be 'session'
    }

    It 'refuses POST /api/session with no Origin, HTTP 403' {
        $check = Get-SfCheck (New-SfReq -Method POST -RawUrl '/api/session' -SessionHeader $null -LaunchHeader ('b2' * 32))
        $check.Status | Should -Be 403
        $check.Reason | Should -BeLike '*Origin*'
    }

    It 'refuses GET /api/session, HTTP 405' {
        (Get-SfCheck (New-SfReq -RawUrl '/api/session' -SessionHeader $null -LaunchHeader ('b2' * 32))).Status | Should -Be 405
    }

    It 'checks the Host before the launch token' {
        $check = Get-SfCheck (New-SfReq @script:post -RawUrl '/api/session' -LaunchHeader ('b2' * 32) -HostHeader 'evil.example.com:50123')
        $check.Status | Should -Be 403
        $check.Reason | Should -BeLike '*Host*'
    }

    It 'refuses the path <Path>, HTTP 404' -ForEach @(
        @{ Path = '/snapshot.json' }
        @{ Path = '/external/' }
        @{ Path = '/external/../index.html' }
        @{ Path = '/../SoftwareFactory/SoftwareFactory.psd1' }
        @{ Path = '/%2e%2e/schemas/app-snapshot.schema.json' }
        @{ Path = '/external/data.js/' }
        @{ Path = '/INDEX.HTML' }
        @{ Path = '//index.html' }
        @{ Path = '/external%2fdata.js' }
        @{ Path = '/favicon.ico' }
        @{ Path = '/api/other' }
    ) {
        $check = Get-SfCheck (New-SfReq -RawUrl $Path)
        $check.Outcome | Should -Be 'refuse'
        $check.Status | Should -Be 404
    }

    It 'refuses an address that is not a path, HTTP 400' {
        (Get-SfCheck (New-SfReq -RawUrl 'http://127.0.0.1:50123/')).Status | Should -Be 400
        (Get-SfCheck (New-SfReq -RawUrl '')).Status | Should -Be 400
    }

    It 'routes GET /api/snapshot with the session token to the snapshot' {
        (Get-SfCheck (New-SfReq -RawUrl '/api/snapshot')).Outcome | Should -Be 'snapshot'
        (Get-SfCheck (New-SfReq -RawUrl '/api/snapshot?x=1')).Outcome | Should -Be 'snapshot'
    }

    It 'routes a POST of JSON with its own Origin and the session token to the action' {
        (Get-SfCheck (New-SfReq @script:post -RawUrl '/api/action')).Outcome | Should -Be 'action'
        (Get-SfCheck (New-SfReq -Method POST -RawUrl '/api/action' -Origin 'http://127.0.0.1:50123' -ContentType 'application/json; charset=utf-8')).Outcome | Should -Be 'action'
    }

    It 'refuses a POST with no Origin, HTTP 403' {
        $check = Get-SfCheck (New-SfReq -Method POST -RawUrl '/api/action' -ContentType 'application/json')
        $check.Status | Should -Be 403
        $check.Reason | Should -BeLike '*Origin*'
    }

    It 'refuses a POST of <Type>, HTTP 415' -ForEach @(
        @{ Type = 'text/plain' }
        @{ Type = 'application/x-www-form-urlencoded' }
        @{ Type = 'multipart/form-data; boundary=x' }
        @{ Type = 'application/jsonx' }
        @{ Type = $null }
    ) {
        (Get-SfCheck (New-SfReq -Method POST -RawUrl '/api/action' -Origin 'http://127.0.0.1:50123' -ContentType $Type)).Status | Should -Be 415
    }

    It 'refuses <Method> <Path>, HTTP 405' -ForEach @(
        @{ Method = 'POST';   Path = '/' }
        @{ Method = 'PUT';    Path = '/api/action' }
        @{ Method = 'GET';    Path = '/api/action' }
        @{ Method = 'POST';   Path = '/api/snapshot' }
        @{ Method = 'DELETE'; Path = '/external/data.js' }
        @{ Method = 'HEAD';   Path = '/' }
    ) {
        (Get-SfCheck (New-SfReq -Method $Method -RawUrl $Path -Origin 'http://127.0.0.1:50123' -ContentType 'application/json')).Status | Should -Be 405
    }
}

Describe 'Start-SfApp: the fixed list of files' {

    It 'holds exactly the page and its data file, and each one is in src/app' {
        $map = InModuleScope SoftwareFactory { Get-SfAppServerFileMap }
        @($map.Keys) | Should -Be @('/', '/index.html', '/external/data.js')
        foreach ($key in $map.Keys) {
            Test-Path -LiteralPath (Join-Path $script:appRoot $map[$key].File) -PathType Leaf | Should -BeTrue -Because "$key names a file of src/app"
            $map[$key].File | Should -Not -Match '\.\.'
        }
    }
}

Describe 'Start-SfApp: the owner action document' {

    It 'reads <What>' -ForEach @(
        @{ What = 'the sample';     Body = $null;                                         Want = 'pause' }
        @{ What = 'resume';         Body = '{"schemaVersion":1,"action":"resume"}';     Want = 'resume' }
        @{ What = 'pause';          Body = '{"action":"pause","schemaVersion":1}';      Want = 'pause' }
    ) {
        $text = if ($Body) { $Body } else { [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-action.json')) }
        $read = InModuleScope SoftwareFactory -Parameters @{ b = $text } { param($b) ConvertFrom-SfAppActionRequest -Body $b }
        $read.Ok | Should -BeTrue
        $read.Action | Should -BeExactly $Want
        Test-Json -Json $text -Schema $script:actionSchema -ErrorAction SilentlyContinue | Should -BeTrue
    }

    It 'refuses <What>, as the schema does' -ForEach @(
        @{ What = 'an action not in the list';  Body = '{"schemaVersion":1,"action":"merge"}' }
        @{ What = 'a field it does not know';   Body = '{"schemaVersion":1,"action":"pause","issue":7}' }
        @{ What = 'another version';            Body = '{"schemaVersion":2,"action":"pause"}' }
        @{ What = 'a version as text';          Body = '{"schemaVersion":"1","action":"pause"}' }
        @{ What = 'no version';                 Body = '{"action":"pause"}' }
        @{ What = 'no action';                  Body = '{"schemaVersion":1}' }
        @{ What = 'a name in other capitals';   Body = '{"schemaVersion":1,"Action":"pause"}' }
        @{ What = 'an action in capitals';      Body = '{"schemaVersion":1,"action":"PAUSE"}' }
        @{ What = 'an action that is a list';   Body = '{"schemaVersion":1,"action":["pause"]}' }
        @{ What = 'a list';                     Body = '[{"schemaVersion":1,"action":"pause"}]' }
    ) {
        $read = InModuleScope SoftwareFactory -Parameters @{ b = $Body } { param($b) ConvertFrom-SfAppActionRequest -Body $b }
        $read.Ok | Should -BeFalse
        $read.Action | Should -BeNullOrEmpty
        Test-Json -Json $Body -Schema $script:actionSchema -ErrorAction SilentlyContinue | Should -BeFalse
    }

    It 'refuses a body that is not JSON, or no body' {
        (InModuleScope SoftwareFactory { ConvertFrom-SfAppActionRequest -Body '{ not json' }).Ok | Should -BeFalse
        (InModuleScope SoftwareFactory { ConvertFrom-SfAppActionRequest -Body '' }).Ok | Should -BeFalse
        (InModuleScope SoftwareFactory { ConvertFrom-SfAppActionRequest -Body $null }).Ok | Should -BeFalse
    }

    It 'refuses a field name given two times' {
        (InModuleScope SoftwareFactory { ConvertFrom-SfAppActionRequest -Body '{"schemaVersion":1,"action":"resume","action":"pause"}' }).Ok | Should -BeFalse
    }
}

Describe 'Start-SfApp: the action map' {

    It 'maps pause to adding the pause label, and resume to removing it' {
        $pause = InModuleScope SoftwareFactory { Get-SfAppActionPlan -Action 'pause' }
        $pause.Label | Should -BeExactly 'factory:paused'
        $pause.Write | Should -BeExactly 'add'
        $pause.Want | Should -BeTrue
        $resume = InModuleScope SoftwareFactory { Get-SfAppActionPlan -Action 'resume' }
        $resume.Label | Should -BeExactly 'factory:paused'
        $resume.Write | Should -BeExactly 'remove'
        $resume.Want | Should -BeFalse
    }

    It 'has exactly two actions, and gives nothing for any other name' {
        @(InModuleScope SoftwareFactory { Get-SfAppActionNames }) | Should -Be @('pause', 'resume')
        foreach ($name in 'merge', 'PAUSE', 'release-stop', '', 'add') {
            InModuleScope SoftwareFactory -Parameters @{ n = $name } { param($n) Get-SfAppActionPlan -Action $n } | Should -BeNullOrEmpty -Because "$name is not an action"
        }
    }

    It 'holds the same action names as the app-action schema' {
        $schemaNames = @(($script:actionSchema | ConvertFrom-Json -AsHashtable).properties.action.enum)
        @(InModuleScope SoftwareFactory { Get-SfAppActionNames }) | Should -Be $schemaNames
    }
}

Describe 'Start-SfApp: the headers of every answer' {

    It 'has no CORS header and no cookie, and keeps the page to itself' {
        $headers = InModuleScope SoftwareFactory { Get-SfAppResponseHeaders }
        @($headers.Keys | Where-Object { $_ -like 'Access-Control-*' -or $_ -eq 'Set-Cookie' }) | Should -BeNullOrEmpty
        $headers['X-Content-Type-Options'] | Should -BeExactly 'nosniff'
        $headers['Cache-Control'] | Should -BeExactly 'no-store'
        $headers['X-Frame-Options'] | Should -BeExactly 'DENY'
        $headers['Referrer-Policy'] | Should -BeExactly 'no-referrer'
        $headers['Content-Security-Policy'] | Should -BeLike "default-src 'none'*connect-src 'self'*frame-ancestors 'none'*"
    }

    It 'listens only on http://127.0.0.1:<port>/' {
        InModuleScope SoftwareFactory { Get-SfAppListenerPrefix -Port 50123 } | Should -BeExactly 'http://127.0.0.1:50123/'
    }

    It 'the listener code names no other address than the prefix it is given' {
        $code = Get-SfCodeOnly -Path (Join-Path $script:repoRoot 'src/SoftwareFactory/Private/external/AppServerListener.ps1') -Language PowerShell
        $code | Should -Not -Match '(?i)localhost|0\.0\.0\.0|http://\+|http://\*|IPAddress\]::Any|IPv6Any'
        $code | Should -Match 'Get-SfAppListenerPrefix'
        $code | Should -Match '\[System\.Net\.IPAddress\]::Loopback'
    }

    It 'no code of the server sets a cookie' {
        foreach ($rel in 'Private/app/AppServer.ps1', 'Private/app/AppServerRequest.ps1', 'Private/external/AppServerListener.ps1', 'Public/Start-SfApp.ps1') {
            $code = Get-SfCodeOnly -Path (Join-Path $script:repoRoot "src/SoftwareFactory/$rel") -Language PowerShell
            $code | Should -Not -Match '(?i)Set-Cookie|\.Cookies|HttpOnly' -Because "$rel must not put a token in a cookie"
        }
    }
}

Describe 'Start-SfApp: one request' {

    BeforeAll {
        Mock -ModuleName SoftwareFactory Get-SfAppSnapshotJson { '{"schemaVersion":2,"repositories":[]}' }
        Mock -ModuleName SoftwareFactory Invoke-SfAppOwnerAction {
            [ordered]@{ schemaVersion = 1; action = $Action; result = 'done'; paused = ($Action -eq 'pause'); lines = @('done') }
        }
    }

    It 'gives the session token once for the launch token, in an app-session document' {
        $s = New-SfSession
        $answer = Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/session' -SessionHeader $null -LaunchHeader ('b2' * 32)) -Session $s
        $answer.Status | Should -Be 200
        $text = Get-SfBodyText $answer
        Test-SfSchemaJson -Json $text -Schema $script:sessionSchema | Should -BeTrue
        ($text | ConvertFrom-Json).session | Should -BeExactly ('a1' * 32)
        $again = Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/session' -SessionHeader $null -LaunchHeader ('b2' * 32)) -Session $s
        $again.Status | Should -Be 403
        Get-SfBodyText $again | Should -BeLike '*works once*'
        Get-SfBodyText $again | Should -Not -Match ('a1' * 32)
    }

    It 'refuses a wrong launch token with HTTP 403, and gives no session token' {
        $s = New-SfSession
        $answer = Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/session' -SessionHeader $null -LaunchHeader ('b3' * 32)) -Session $s
        $answer.Status | Should -Be 403
        Get-SfBodyText $answer | Should -Not -Match ('a1' * 32)
        $s.LaunchSpent | Should -BeFalse
    }

    It 'refuses with HTTP 403 and a sentence, and reads nothing' {
        $answer = Invoke-SfReq (New-SfReq -RawUrl '/api/snapshot' -SessionHeader $null)
        $answer.Status | Should -Be 403
        Get-SfBodyText $answer | Should -BeLike 'Start-SfApp refused the request.*'
        Should -Invoke -ModuleName SoftwareFactory Get-SfAppSnapshotJson -Times 0 -Exactly
    }

    It 'serves the file of src/app itself' {
        $answer = Invoke-SfReq (New-SfReq -RawUrl '/external/data.js' -SessionHeader $null)
        $answer.Status | Should -Be 200
        $answer.ContentType | Should -BeExactly 'text/javascript; charset=utf-8'
        [System.Linq.Enumerable]::SequenceEqual([byte[]]$answer.Body, [System.IO.File]::ReadAllBytes((Join-Path $script:appRoot 'external/data.js'))) | Should -BeTrue
    }

    It 'builds the snapshot fresh for the repository of the run' {
        $answer = Invoke-SfReq (New-SfReq -RawUrl '/api/snapshot')
        $answer.Status | Should -Be 200
        $answer.ContentType | Should -BeExactly 'application/json; charset=utf-8'
        Should -Invoke -ModuleName SoftwareFactory Get-SfAppSnapshotJson -Times 1 -Exactly -ParameterFilter { $Repository -eq 'contoso/factory-sandbox' }
    }

    It 'gives HTTP 502 with a sentence when the snapshot cannot be built' {
        Mock -ModuleName SoftwareFactory Get-SfAppSnapshotJson { throw 'The app-snapshot schema refuses the snapshot.' }
        $answer = Invoke-SfReq (New-SfReq -RawUrl '/api/snapshot')
        $answer.Status | Should -Be 502
        Get-SfBodyText $answer | Should -BeLike 'Start-SfApp could not build the snapshot.*'
    }

    It 'runs the action the document names, and gives an answer the schema accepts' {
        $answer = Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/action' -Body '{"schemaVersion":1,"action":"resume"}')
        $answer.Status | Should -Be 200
        Test-SfAnswerJson (Get-SfBodyText $answer) | Should -BeTrue
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppOwnerAction -Times 1 -Exactly -ParameterFilter { $Action -eq 'resume' -and $Repository -eq 'contoso/factory-sandbox' }
    }

    It 'refuses an action document it cannot read with HTTP 400, writes nothing, and the schema accepts the answer' {
        Mock -ModuleName SoftwareFactory Invoke-SfAppOwnerAction { throw 'must not run' }
        $answer = Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/action' -Body '{"schemaVersion":1,"action":"merge"}')
        $answer.Status | Should -Be 400
        $text = Get-SfBodyText $answer
        Test-SfAnswerJson $text | Should -BeTrue
        ($text | ConvertFrom-Json).result | Should -Be 'refused'
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppOwnerAction -Times 0 -Exactly
    }

    It 'refuses a body over the limit with HTTP 413, and writes nothing' {
        Mock -ModuleName SoftwareFactory Invoke-SfAppOwnerAction { throw 'must not run' }
        $answer = Invoke-SfReq (New-SfReq @script:post -RawUrl '/api/action' -BodyTooLarge $true)
        $answer.Status | Should -Be 413
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppOwnerAction -Times 0 -Exactly
    }

    It 'puts the fixed headers on every answer, and never a cookie: <What>' -ForEach @(
        @{ What = 'a refusal';    Url = '/api/snapshot'; Header = $null; Post = $false }
        @{ What = 'the page';     Url = '/';             Header = $null; Post = $false }
        @{ What = 'the snapshot'; Url = '/api/snapshot'; Header = ('a1' * 32); Post = $false }
        @{ What = 'the session';  Url = '/api/session';  Header = $null; Post = $true }
    ) {
        $req = if ($Post) { New-SfReq @script:post -RawUrl $Url -SessionHeader $Header -LaunchHeader ('b2' * 32) } else { New-SfReq -RawUrl $Url -SessionHeader $Header }
        $answer = Invoke-SfReq $req -Session (New-SfSession)
        $answer.Headers['X-Content-Type-Options'] | Should -BeExactly 'nosniff'
        $answer.Headers['Cache-Control'] | Should -BeExactly 'no-store'
        @($answer.Headers.Keys | Where-Object { $_ -like 'Access-Control-*' -or $_ -eq 'Set-Cookie' }) | Should -BeNullOrEmpty
    }
}

Describe 'Start-SfApp: the snapshot' {

    It 'builds one repository from the boundary reads, and the app-snapshot schema accepts it' {
        $settings = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
        Mock -ModuleName SoftwareFactory Read-SfAppSnapshotReads {
            @{
                repository = 'contoso/factory-sandbox'; readAt = '2026-11-29T10:00:00Z'
                issues = @{ result = 'ok'; readAt = '2026-11-29T10:00:00Z'; reason = $null; items = @() }
                comments = @{}
                pulls = @{ result = 'ok'; readAt = '2026-11-29T10:00:00Z'; reason = $null; items = @() }
                ciResultRuns = @{ readAt = '2026-11-29T10:00:00Z'; bySha = @{} }
                settings = @{ result = 'ok'; readAt = '2026-11-29T10:00:00Z'; reason = $null; text = $settings }
                registry = @{ result = 'none'; readAt = '2026-11-29T10:00:00Z'; reason = $null; text = $null }
            }
        }
        $json = InModuleScope SoftwareFactory { Get-SfAppSnapshotJson -Repository 'contoso/factory-sandbox' }
        @(InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) Test-SfAppSnapshotDocument -Json $j }) | Should -BeNullOrEmpty
        $doc = $json | ConvertFrom-Json -AsHashtable
        @($doc.repositories).Count | Should -Be 1
        $doc.repositories[0].repository | Should -BeExactly 'contoso/factory-sandbox'
        # The reasons in the snapshot name who read it (review note c).
        Should -Invoke -ModuleName SoftwareFactory Read-SfAppSnapshotReads -Times 1 -Exactly -ParameterFilter { $Repository -eq 'contoso/factory-sandbox' -and $Reader -ceq 'Start-SfApp' }
    }
}

Describe 'Start-SfApp: the owner action against GitHub' {

    BeforeAll {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        $doc['controlIssue'] = 8
        $doc['owners'] = @('contoso-owner')
        $script:settingsText = ConvertTo-Json -InputObject $doc -Depth 20
        $doc['controlIssue'] = $null
        $script:settingsNoControl = ConvertTo-Json -InputObject $doc -Depth 20

        function New-SfLabelEvent {
            param([int]$Id, [string]$Kind, [string]$Login = 'contoso-owner', $App = $null, [string]$At = '2026-11-29T10:00:00Z')
            @{ id = $Id; event = $Kind; created_at = $At; actor = @{ login = $Login }; label = @{ name = 'factory:paused' }; performed_via_github_app = $App }
        }

        # One fake GitHub: what the reads give, and what the writes did.
        function Set-SfWorld {
            param(
                [AllowNull()][string]$Settings = $script:settingsText, [string]$Login = 'contoso-owner',
                [object[]]$LabelsAfter = @(), [object[]]$EventsAfter = @(),
                [switch]$UserFails, [switch]$SettingsFails, [switch]$WriteFails, [switch]$ReadBackFails
            )
            $script:world = @{
                Settings = $Settings; Login = $Login; LabelsAfter = $LabelsAfter; EventsAfter = $EventsAfter
                UserFails = [bool]$UserFails; SettingsFails = [bool]$SettingsFails; WriteFails = [bool]$WriteFails; ReadBackFails = [bool]$ReadBackFails
            }
        }

        Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest {
            if ($Path -eq 'user') {
                if ($script:world.UserFails) { throw 'GitHub answered HTTP 401 for GET user.' }
                return @{ login = $script:world.Login }
            }
            if ($Path -eq 'repos/contoso/factory-sandbox') { return @{ default_branch = 'trunk' } }
            throw "no fake answer for $Method $Path"
        }
        Mock -ModuleName SoftwareFactory Get-SfMergeProofFile {
            if ($script:world.SettingsFails) { throw 'GitHub answered HTTP 502 for GET.' }
            if ($FilePath -ne '.factory/settings.json' -or $Ref -ne 'trunk') { throw "no fake file $FilePath at $Ref" }
            if ($null -eq $script:world.Settings) { return @{ found = $false } }
            @{ found = $true; text = $script:world.Settings }
        }
        Mock -ModuleName SoftwareFactory Get-SfMergeProofList {
            if ($script:world.ReadBackFails) { throw 'GitHub answered HTTP 502 for GET.' }
            if ($Path -eq 'repos/contoso/factory-sandbox/issues/8/labels') { return , @($script:world.LabelsAfter) }
            if ($Path -eq 'repos/contoso/factory-sandbox/issues/8/events') { return , @($script:world.EventsAfter) }
            throw "no fake list $Path"
        }
        # SF-MERGE-COMMAND-WRITERS-1: the owner action writes the label with
        # the coordinator's one label writer.
        Mock -ModuleName SoftwareFactory Set-SfCoordinatorLabels { if ($script:world.WriteFails) { throw 'GitHub answered HTTP 502 for POST.' } }

        function Invoke-SfAction {
            param([string]$Action)
            $answer = InModuleScope SoftwareFactory -Parameters @{ a = $Action } { param($a) Invoke-SfAppOwnerAction -Repository 'contoso/factory-sandbox' -Action $a }
            $json = ConvertTo-Json -InputObject $answer -Depth 5
            Test-SfAnswerJson $json | Should -BeTrue -Because 'every answer the server writes has the shape of app-action-answer'
            $answer
        }
    }

    It 'takes no issue number, label or path from the caller' {
        $params = (InModuleScope SoftwareFactory { Get-Command Invoke-SfAppOwnerAction }).Parameters.Keys | Where-Object { $_ -notin [System.Management.Automation.PSCmdlet]::CommonParameters }
        @($params | Sort-Object) | Should -Be @('Action', 'Repository')
    }

    It 'pause: adds the pause label to the control issue the settings name, and is done when the proof reads it on' {
        Set-SfWorld -LabelsAfter @(@{ name = 'factory:paused' }) -EventsAfter @((New-SfLabelEvent -Id 1 -Kind 'labeled'))
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'done'
        $answer.paused | Should -BeTrue
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 1 -Exactly -ParameterFilter { $Repository -eq 'contoso/factory-sandbox' -and $Issue -eq 8 -and (@($Add) -join ',') -ceq 'factory:paused' -and -not @($Remove | Where-Object { $_ }).Count }
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 1 -Exactly
    }

    It 'resume: removes the pause label, and is done when the proof reads it off' {
        Set-SfWorld -LabelsAfter @() -EventsAfter @((New-SfLabelEvent -Id 1 -Kind 'labeled'), (New-SfLabelEvent -Id 2 -Kind 'unlabeled' -At '2026-11-29T10:05:00Z'))
        $answer = Invoke-SfAction 'resume'
        $answer.result | Should -Be 'done'
        $answer.paused | Should -BeFalse
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 1 -Exactly -ParameterFilter { $Repository -eq 'contoso/factory-sandbox' -and $Issue -eq 8 -and (@($Remove) -join ',') -ceq 'factory:paused' -and -not @($Add | Where-Object { $_ }).Count }
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 1 -Exactly
    }

    It 'refuses an account that is not in owners, and writes nothing' {
        Set-SfWorld -Login 'contoso-other'
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'refused'
        $answer.paused | Should -BeNullOrEmpty
        ($answer.lines -join ' ') | Should -BeLike '*contoso-other*not in owners*'
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 0 -Exactly
    }

    It 'compares the login with its case, as the merge proof does' {
        Set-SfWorld -Login 'Contoso-Owner'
        (Invoke-SfAction 'pause').result | Should -Be 'refused'
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 0 -Exactly
    }

    It 'refuses when the settings name no control issue, and writes nothing' {
        Set-SfWorld -Settings $script:settingsNoControl
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'refused'
        ($answer.lines -join ' ') | Should -BeLike '*no control issue*'
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 0 -Exactly
    }

    It 'refuses when the settings file is <What>, and writes nothing' -ForEach @(
        @{ What = 'not readable';           Fails = $true;  Settings = 'x' }
        @{ What = 'not there';              Fails = $false; Settings = $null }
        @{ What = 'refused by the reader';  Fails = $false; Settings = '{"schemaVersion":1}' }
    ) {
        Set-SfWorld -Settings $Settings -SettingsFails:$Fails
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'refused'
        $answer.paused | Should -BeNullOrEmpty
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 0 -Exactly
    }

    It 'refuses when the account that gh uses cannot be read, and writes nothing' {
        Set-SfWorld -UserFails
        $answer = Invoke-SfAction 'resume'
        $answer.result | Should -Be 'refused'
        # The owner gate would refuse too, with a false sentence about an
        # account that was never read (mutation M33 survived without this).
        ($answer.lines -join ' ') | Should -BeLike 'Not known: Start-SfApp could not read the GitHub account that gh uses.*'
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 0 -Exactly
    }

    It 'is Not known when the write fails: GitHub may have taken it' {
        Set-SfWorld -WriteFails
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'not-known'
        $answer.paused | Should -BeNullOrEmpty
    }

    It 'is Not known when the control issue cannot be read again after the write' {
        Set-SfWorld -ReadBackFails
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'not-known'
        $answer.paused | Should -BeNullOrEmpty
    }

    It 'is Not known when the proof does not count the write as the owner''s: made through a GitHub App' {
        Set-SfWorld -LabelsAfter @(@{ name = 'factory:paused' }) -EventsAfter @((New-SfLabelEvent -Id 1 -Kind 'labeled' -App @{ slug = 'claude' }))
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'not-known'
        $answer.paused | Should -BeNullOrEmpty
    }

    It 'is Not known when the read after the write gives the other answer' {
        Set-SfWorld -LabelsAfter @() -EventsAfter @((New-SfLabelEvent -Id 1 -Kind 'labeled'), (New-SfLabelEvent -Id 2 -Kind 'unlabeled' -At '2026-11-29T10:05:00Z'))
        $answer = Invoke-SfAction 'pause'
        $answer.result | Should -Be 'not-known'
        $answer.paused | Should -BeFalse
    }

    It 'refuses an action that is not in the map, and reads and writes nothing' {
        Set-SfWorld
        $answer = Invoke-SfAction 'merge'
        $answer.result | Should -Be 'refused'
        $answer.action | Should -BeNullOrEmpty
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfGitHubRest -Times 0 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 0 -Exactly
    }
}

Describe 'Start-SfApp: the start and the stop' {

    BeforeAll {
        Mock -ModuleName SoftwareFactory Open-SfAppListener { [pscustomobject]@{ Listener = 'stand-in'; Port = 50123 } }
        Mock -ModuleName SoftwareFactory Close-SfAppListener { }
        Mock -ModuleName SoftwareFactory New-SfAppWorker { 'worker' }
        Mock -ModuleName SoftwareFactory Close-SfAppWorker { }
        Mock -ModuleName SoftwareFactory Invoke-SfAppListenerLoop { }
        Mock -ModuleName SoftwareFactory Open-SfAppBrowser { $true }
        Mock -ModuleName SoftwareFactory Write-SfAppConsoleLine { }
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'a time limit of 0 minutes';   Splat = @{ Repository = 'contoso/factory-sandbox'; Minutes = 0 } }
        @{ What = 'a time limit over 480';       Splat = @{ Repository = 'contoso/factory-sandbox'; Minutes = 481 } }
        @{ What = 'a port below 1024';           Splat = @{ Repository = 'contoso/factory-sandbox'; Port = 80 } }
        @{ What = 'a repository that is not <owner>/<name>'; Splat = @{ Repository = 'contoso' } }
    ) {
        { Start-SfApp @Splat 6>$null } | Should -Throw
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppListener -Times 0 -Exactly
    }

    It 'opens the browser at the address with the launch token, and prints the address with no token' {
        $said = @(Start-SfApp -Repository 'contoso/factory-sandbox' -Minutes 5 6>&1 | ForEach-Object { [string]$_ })
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppBrowser -Times 1 -Exactly -ParameterFilter { $Url -match '^http://127\.0\.0\.1:50123/#launch=[0-9a-f]{64}$' }
        ($said -join ' ') | Should -Not -Match '[0-9a-f]{64}'
        ($said -join ' ') | Should -Match 'http://127\.0\.0\.1:50123/'
        ($said -join ' ') | Should -Not -Match '(?i)localhost'
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppConsoleLine -Times 0 -Exactly
    }

    It 'writes the address with the launch token to the console only when the browser does not open, and says so' {
        Mock -ModuleName SoftwareFactory Open-SfAppBrowser { $false }
        $said = @(Start-SfApp -Repository 'contoso/factory-sandbox' -Minutes 5 6>&1 | ForEach-Object { [string]$_ })
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppConsoleLine -Times 1 -Exactly -ParameterFilter { $Text -match '^http://127\.0\.0\.1:50123/#launch=[0-9a-f]{64}$' }
        ($said -join ' ') | Should -Not -Match '[0-9a-f]{64}'
        ($said -join ' ') | Should -BeLike '*could not open the browser*'
    }

    It 'with -NoBrowser, opens no browser and writes the address to the console' {
        Start-SfApp -Repository 'contoso/factory-sandbox' -Minutes 5 -NoBrowser 6>$null
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppBrowser -Times 0 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppConsoleLine -Times 1 -Exactly -ParameterFilter { $Text -match '#launch=[0-9a-f]{64}$' }
    }

    It 'makes a session with a launch token and a session token that differ, the launch token not spent' {
        $s = InModuleScope SoftwareFactory { New-SfAppServerSession -Port 50123 -Repository 'contoso/factory-sandbox' -AppRoot 'C:\app' }
        $s.Token | Should -MatchExactly '^[0-9a-f]{64}$'
        $s.LaunchToken | Should -MatchExactly '^[0-9a-f]{64}$'
        $s.Token | Should -Not -Be $s.LaunchToken
        $s.LaunchSpent | Should -BeFalse
        $s.Port | Should -Be 50123
    }
    It 'stops at the time limit: the loop gets the start time plus the minutes' {
        $before = [DateTime]::UtcNow
        Start-SfApp -Repository 'contoso/factory-sandbox' -Minutes 7 6>$null
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppListenerLoop -Times 1 -Exactly -ParameterFilter {
            $Until.Kind -eq [DateTimeKind]::Utc -and ($Until - $before).TotalMinutes -ge 7 -and ($Until - $before).TotalMinutes -lt 7.5
        }
    }

    It 'gives the loop the body rule of its own session (SF-APP-STALL-1)' {
        # The loop reads a body only when this rule says yes. Start-SfApp's
        # rule asks Test-SfAppRequestTakesBody with the session of this run.
        Mock -ModuleName SoftwareFactory Test-SfAppRequestTakesBody { $true }
        Mock -ModuleName SoftwareFactory Invoke-SfAppListenerLoop { $script:takesAnswer = & $TakesBody @{ RawUrl = '/api/action' } }
        $script:takesAnswer = $null
        Start-SfApp -Repository 'contoso/factory-sandbox' -Minutes 1 -NoBrowser 6>$null
        $script:takesAnswer | Should -BeTrue
        Should -Invoke -ModuleName SoftwareFactory Test-SfAppRequestTakesBody -Times 1 -Exactly -ParameterFilter {
            $Request.RawUrl -eq '/api/action' -and $Session.Port -eq 50123 -and $Session.Repository -eq 'contoso/factory-sandbox' -and $Session.Token -match '^[0-9a-f]{64}$'
        }
    }

    It 'passes the port it was given to the listener' {
        Start-SfApp -Repository 'contoso/factory-sandbox' -Port 50200 -Minutes 1 6>$null
        Should -Invoke -ModuleName SoftwareFactory Open-SfAppListener -Times 1 -Exactly -ParameterFilter { $Port -eq 50200 }
    }

    It 'closes the listener and the worker when the loop ends' {
        Start-SfApp -Repository 'contoso/factory-sandbox' -Minutes 1 6>$null
        Should -Invoke -ModuleName SoftwareFactory Close-SfAppListener -Times 1 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Close-SfAppWorker -Times 1 -Exactly
    }

    It 'closes the listener and the worker when the loop stops with an error, as Ctrl+C does' {
        # Ctrl+C stops the pipeline, and a finally block still runs. The test
        # throws another exception: a PipelineStoppedException here stops the
        # whole Pester run, not only Start-SfApp (measured 2026-11-29).
        Mock -ModuleName SoftwareFactory Invoke-SfAppListenerLoop { throw [System.OperationCanceledException]::new('stopped') }
        { Start-SfApp -Repository 'contoso/factory-sandbox' -Minutes 1 6>$null } | Should -Throw
        Should -Invoke -ModuleName SoftwareFactory Close-SfAppListener -Times 1 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Close-SfAppWorker -Times 1 -Exactly
    }
}

Describe 'Start-SfApp: the time limit of one request' {

    It 'the limit is 120 seconds, and never past the end of the run' {
        $now = [datetime]::new(2026, 11, 29, 10, 0, 0, [DateTimeKind]::Utc)
        InModuleScope SoftwareFactory -Parameters @{ n = $now } { param($n) Get-SfAppRequestDeadline -Until $n.AddMinutes(30) -Now $n } | Should -Be $now.AddSeconds(120)
        InModuleScope SoftwareFactory -Parameters @{ n = $now } { param($n) Get-SfAppRequestDeadline -Until $n.AddSeconds(30) -Now $n } | Should -Be $now.AddSeconds(30)
    }

    It 'a request past its limit gives Not known: <What>' -ForEach @(
        @{ What = 'the snapshot'; Url = '/api/snapshot'; Status = 504; Json = $false }
        @{ What = 'an action';    Url = '/api/action';   Status = 504; Json = $true }
    ) {
        $req = New-SfReq -Method $(if ($Json) { 'POST' } else { 'GET' }) -RawUrl $Url
        $answer = InModuleScope SoftwareFactory -Parameters @{ r = $req } { param($r) New-SfAppTimeoutAnswer -Request $r }
        $answer.Status | Should -Be $Status
        $text = Get-SfBodyText $answer
        if ($Json) {
            Test-SfAnswerJson $text | Should -BeTrue
            $doc = $text | ConvertFrom-Json
            $doc.result | Should -Be 'not-known'
            ($doc.lines -join ' ') | Should -BeLike '*can have happened*'
        }
        else { $text | Should -BeLike 'Not known:*time limit*' }
    }

    Context 'with a real worker runspace' {

        BeforeAll {
            $script:worker = InModuleScope SoftwareFactory { New-SfAppWorker }
        }

        AfterAll {
            InModuleScope SoftwareFactory -Parameters @{ w = $script:worker } { param($w) Close-SfAppWorker -Worker $w }
        }

        It 'runs a module function in the worker and gives its result' {
            $out = InModuleScope SoftwareFactory -Parameters @{ w = $script:worker } {
                param($w)
                Invoke-SfAppOnWorker -Worker $w -Script { param($p) & (Get-Module SoftwareFactory) { param($q) Get-SfAppListenerPrefix -Port $q } $p } -Arguments @(50123) -Until ([DateTime]::UtcNow.AddSeconds(30))
            }
            $out.TimedOut | Should -BeFalse
            $out.Result | Should -BeExactly 'http://127.0.0.1:50123/'
        }

        It 'stops a request at its limit, ends the child process in it, and the worker still answers after' {
            $mark = 'sf-app-local-1-' + [guid]::NewGuid().ToString('n')
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            $out = InModuleScope SoftwareFactory -Parameters @{ w = $script:worker; m = $mark } {
                param($w, $m)
                Invoke-SfAppOnWorker -Worker $w -Script { param($k) & pwsh -NoProfile -Command "Start-Sleep 60 # $k" } -Arguments @($m) -Until ([DateTime]::UtcNow.AddSeconds(3))
            }
            $watch.Stop()
            $out.TimedOut | Should -BeTrue
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 15
            Start-Sleep -Milliseconds 500
            @(Get-Process -Name pwsh -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like "*$mark*" }).Count | Should -Be 0
            $again = InModuleScope SoftwareFactory -Parameters @{ w = $script:worker } {
                param($w)
                Invoke-SfAppOnWorker -Worker $w -Script { 'still here' } -Arguments @() -Until ([DateTime]::UtcNow.AddSeconds(30))
            }
            $again.Result | Should -BeExactly 'still here'
        }

        It 'gives the error of a script that throws, not a time-out' {
            $out = InModuleScope SoftwareFactory -Parameters @{ w = $script:worker } {
                param($w)
                Invoke-SfAppOnWorker -Worker $w -Script { throw 'boom' } -Arguments @() -Until ([DateTime]::UtcNow.AddSeconds(30))
            }
            $out.TimedOut | Should -BeFalse
            $out.Error | Should -BeLike '*boom*'
        }
    }

    It 'answers one request through the worker, and a time-out with the Not known answer' {
        Mock -ModuleName SoftwareFactory Invoke-SfAppOnWorker { [pscustomobject]@{ TimedOut = $true; Result = $null; Error = $null } }
        $answer = InModuleScope SoftwareFactory -Parameters @{ r = (New-SfReq -RawUrl '/api/snapshot'); s = $script:session } {
            param($r, $s) Invoke-SfAppWorkerRequest -Worker 'w' -Request $r -Session $s -Until ([DateTime]::UtcNow.AddMinutes(5))
        }
        $answer.Status | Should -Be 504
        Mock -ModuleName SoftwareFactory Invoke-SfAppOnWorker { [pscustomobject]@{ TimedOut = $false; Result = @{ Status = 200; ContentType = 'text/plain; charset=utf-8'; Body = 'ok'; Headers = [ordered]@{} }; Error = $null } }
        $answer = InModuleScope SoftwareFactory -Parameters @{ r = (New-SfReq -RawUrl '/api/snapshot'); s = $script:session } {
            param($r, $s) Invoke-SfAppWorkerRequest -Worker 'w' -Request $r -Session $s -Until ([DateTime]::UtcNow.AddMinutes(5))
        }
        $answer.Status | Should -Be 200
        # Both calls of this test, each with a limit of at most 120 seconds.
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfAppOnWorker -Times 2 -Exactly -ParameterFilter { ($Until - [DateTime]::UtcNow).TotalSeconds -le 121 }
    }
}

Describe 'Start-SfApp: the listener loop' {

    It 'ends at the time limit when no request comes' {
        $never = [System.Threading.Tasks.TaskCompletionSource[object]]::new().Task
        $listener = [pscustomobject]@{ Task = $never }
        $listener | Add-Member -MemberType ScriptMethod -Name GetContextAsync -Value { $this.Task }
        $script:handled = 0
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        InModuleScope SoftwareFactory -Parameters @{ l = $listener } {
            param($l)
            Invoke-SfAppListenerLoop -Listener $l -Until ([DateTime]::UtcNow.AddSeconds(1)) -TakesBody { $false } -Handler { $script:handled++ }
        }
        $watch.Stop()
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 5
        $watch.Elapsed.TotalSeconds | Should -BeGreaterOrEqual 0.9
        $script:handled | Should -Be 0
    }

    It 'hands each request to the handler and writes its answer, and one failed request does not stop the loop' {
        $contexts = [System.Collections.Generic.Queue[object]]::new()
        $contexts.Enqueue('first')
        $contexts.Enqueue('second')
        $listener = [pscustomobject]@{ Queue = $contexts; Never = [System.Threading.Tasks.TaskCompletionSource[object]]::new().Task }
        $listener | Add-Member -MemberType ScriptMethod -Name GetContextAsync -Value {
            if ($this.Queue.Count) { return [System.Threading.Tasks.Task]::FromResult([object]$this.Queue.Dequeue()) }
            $this.Never
        }
        Mock -ModuleName SoftwareFactory Read-SfAppHttpRequest { @{ RawUrl = "/$Context" } }
        Mock -ModuleName SoftwareFactory Write-SfAppHttpResponse { }
        InModuleScope SoftwareFactory -Parameters @{ l = $listener } {
            param($l)
            Invoke-SfAppListenerLoop -Listener $l -Until ([DateTime]::UtcNow.AddSeconds(1)) -TakesBody { $false } -Handler {
                param($request)
                if ($request.RawUrl -eq '/first') { throw 'one failed request' }
                @{ Status = 200; ContentType = 'text/plain; charset=utf-8'; Body = 'ok'; Headers = [ordered]@{} }
            }
        }
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppHttpResponse -Times 1 -Exactly -ParameterFilter { $Context -eq 'first' -and $Response.Status -eq 500 }
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppHttpResponse -Times 1 -Exactly -ParameterFilter { $Context -eq 'second' -and $Response.Status -eq 200 }
    }
}

Describe 'Start-SfApp: an owner action does not wait behind a read (SF-APP-ONE-JOB-1)' {

    BeforeAll {
        function New-SfQueueListener {
            <# A stand-in for the listener: it gives each name as one request, then none. #>
            param([string[]]$Names)
            $contexts = [System.Collections.Generic.Queue[object]]::new()
            foreach ($n in $Names) { $contexts.Enqueue($n) }
            $listener = [pscustomobject]@{ Queue = $contexts; Never = [System.Threading.Tasks.TaskCompletionSource[object]]::new().Task }
            $listener | Add-Member -MemberType ScriptMethod -Name GetContextAsync -Value {
                if ($this.Queue.Count) { return [System.Threading.Tasks.Task]::FromResult([object]$this.Queue.Dequeue()) }
                $this.Never
            }
            $listener
        }
        function Invoke-SfQueueRun {
            <# The order in which the loop gives the requests to a handler that asks if an action waits. #>
            param([string[]]$Names)
            Mock -ModuleName SoftwareFactory Read-SfAppHttpRequest { if ($Context -eq 'broken') { throw 'no headers' }; @{ RawUrl = "/$Context"; Body = $null; BodyTooLarge = $false; HasBody = $false } }
            Mock -ModuleName SoftwareFactory Read-SfAppHttpBody { [pscustomobject]@{ Body = '{}'; TooLarge = $false; TimedOut = $false } }
            Mock -ModuleName SoftwareFactory Write-SfAppHttpResponse { }
            $seen = [System.Collections.Generic.List[string]]::new()
            InModuleScope SoftwareFactory -Parameters @{ l = (New-SfQueueListener $Names); s = $seen } {
                param($l, $s)
                Invoke-SfAppListenerLoop -Listener $l -Until ([DateTime]::UtcNow.AddSeconds(1)) -TakesBody { param($request) $request.RawUrl -like '/action*' } -Handler {
                    param($request, $actionWaits)
                    $s.Add("$($request.RawUrl) $(& $actionWaits)")
                    @{ Status = 200; ContentType = 'text/plain; charset=utf-8'; Body = 'ok'; Headers = [ordered]@{} }
                }
            }
            $seen.ToArray()
        }
    }

    It 'tells the handler that an action waits, and takes it before the other requests' {
        Invoke-SfQueueRun -Names 'snapshot', 'page', 'action1', 'other' | Should -Be @('/snapshot True', '/action1 False', '/page False', '/other False')
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppHttpResponse -Times 4 -Exactly
    }

    It 'says no when no action waits, and keeps the order' {
        Invoke-SfQueueRun -Names 'snapshot', 'page', 'other' | Should -Be @('/snapshot False', '/page False', '/other False')
    }

    It 'a waiting request that it cannot read stops nothing, and gets its answer' {
        Invoke-SfQueueRun -Names 'snapshot', 'broken', 'page' | Should -Be @('/snapshot False', '/page False')
        Should -Invoke -ModuleName SoftwareFactory Write-SfAppHttpResponse -Times 1 -Exactly -ParameterFilter { $Context -eq 'broken' -and $Response.Status -eq 500 }
    }

    It 'looks at 64 waiting requests at most, and still answers each one' {
        $names = @('snapshot') + @(1..70 | ForEach-Object { "page$_" }) + @('action1')
        $order = Invoke-SfQueueRun -Names $names
        $order[0] | Should -BeExactly '/snapshot False' -Because 'the action is the request 71'
        $order.Count | Should -Be 72
    }

    It 'gives the check to the worker for a read of the snapshot, and never for <What>' -ForEach @(
        @{ What = 'an owner action'; Url = '/api/action'; Json = $true }
        @{ What = 'a file of the page'; Url = '/'; Json = $false }
    ) {
        Mock -ModuleName SoftwareFactory Invoke-SfAppOnWorker { $script:stopWhen = $StopWhen; [pscustomobject]@{ TimedOut = $false; Stopped = $false; Result = @{ Status = 200 }; Error = $null } }
        $run = { param($r) InModuleScope SoftwareFactory -Parameters @{ r = $r; s = $script:session } { param($r, $s) $null = Invoke-SfAppWorkerRequest -Worker 'w' -Request $r -Session $s -Until ([DateTime]::UtcNow.AddMinutes(5)) -ActionWaits { $true } } }
        & $run (New-SfReq -RawUrl '/api/snapshot')
        $script:stopWhen | Should -Not -BeNullOrEmpty
        & $run (New-SfReq -Method $(if ($Json) { 'POST' } else { 'GET' }) -RawUrl $Url)
        $script:stopWhen | Should -BeNullOrEmpty
    }

    It 'a read that stopped for an action is HTTP 503 and Not known' {
        Mock -ModuleName SoftwareFactory Invoke-SfAppOnWorker { [pscustomobject]@{ TimedOut = $false; Stopped = $true; Result = $null; Error = $null } }
        $answer = InModuleScope SoftwareFactory -Parameters @{ r = (New-SfReq -RawUrl '/api/snapshot'); s = $script:session } { param($r, $s) Invoke-SfAppWorkerRequest -Worker 'w' -Request $r -Session $s -Until ([DateTime]::UtcNow.AddMinutes(5)) -ActionWaits { $true } }
        $answer.Status | Should -Be 503
        Get-SfBodyText $answer | Should -BeLike 'Not known: Start-SfApp stopped the read*'
    }

    It 'the worker stops the script as soon as an action waits, and works again after' {
        $worker = InModuleScope SoftwareFactory { New-SfAppWorker }
        try {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            $out = InModuleScope SoftwareFactory -Parameters @{ w = $worker } { param($w) Invoke-SfAppOnWorker -Worker $w -Script { Start-Sleep 60 } -Until ([DateTime]::UtcNow.AddSeconds(30)) -StopWhen { $true } }
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 15
            $out.Stopped | Should -BeTrue
            $out.TimedOut | Should -BeFalse
            $again = InModuleScope SoftwareFactory -Parameters @{ w = $worker } { param($w) Invoke-SfAppOnWorker -Worker $w -Script { Start-Sleep 1; 'done' } -Until ([DateTime]::UtcNow.AddSeconds(30)) -StopWhen { $false } }
            $again.Result | Should -BeExactly 'done'
            $again.Stopped | Should -BeFalse
        }
        finally { InModuleScope SoftwareFactory -Parameters @{ w = $worker } { param($w) Close-SfAppWorker -Worker $w } }
    }

    It 'Start-SfApp gives the check of the loop to the worker request' {
        $code = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Public/Start-SfApp.ps1'))
        $code | Should -Match 'param\(\$request, \$actionWaits\)\s+Invoke-SfAppWorkerRequest [^\r\n]*-ActionWaits \$actionWaits'
    }
}

Describe 'Start-SfApp: the reasons name who read' {

    It 'a file read that could not start names <Reader> as the reader' -ForEach @(
        @{ Reader = 'Start-SfApp' }
        @{ Reader = 'The snapshot tool' }
    ) {
        $read = InModuleScope SoftwareFactory -Parameters @{ w = $Reader } { param($w) Read-SfAppFactoryFile -Repository 'contoso/factory-sandbox' -FilePath '.factory/settings.json' -Branch $null -BranchReason 'GitHub did not answer.' -Reader $w }
        $read.result | Should -Be 'failed'
        $read.reason | Should -BeLike "$Reader did not read .factory/settings.json, because the default branch is not known.*"
    }
}