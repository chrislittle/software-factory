#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-RETRY-1: the boundary retries a safe GitHub call, and never a call that
# can act twice (design section 14.1).
#
# Every gh call of the module goes through Invoke-SfGitHubCall. These tests
# mock gh itself with a list of answers, the wait (Wait-SfGitHubSeconds) and
# the clock (Get-SfGitHubClock), so no test sleeps. The wait mock moves the
# clock on, as a real wait does. The gh mock has a hard stop: more than 8
# calls throws, so a retry loop with no end fails the test at once.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:start = [DateTimeOffset]::FromUnixTimeSeconds(1800000000)

    function New-SfTestOk {
        param([string]$Body = '{"ok":true}', [System.Collections.IDictionary]$Headers = @{})
        @{ Exit = 0; Status = 200; Headers = $Headers; Err = $null; Body = $Body }
    }
    function New-SfTestFail {
        param([int]$Status, [System.Collections.IDictionary]$Headers = @{}, [string]$Message = 'Server Error')
        @{ Exit = 1; Status = $Status; Headers = $Headers; Err = "gh: $Message (HTTP $Status)"; Body = "{`"message`":`"$Message`"}" }
    }
    function New-SfTestNoAnswer {
        @{ Exit = 1; Status = $null; Headers = @{}; Err = 'gh: connection reset by peer'; Body = $null }
    }

    function Set-SfTestGitHub {
        <# Sets the answers gh gives, in order, and resets the calls, the waits, the clock and the last write. #>
        param([object[]]$Answers)
        $script:queue = @($Answers)
        $script:ghCalls = [System.Collections.Generic.List[object]]::new()
        $script:waits = [System.Collections.Generic.List[double]]::new()
        $script:now = $script:start
        InModuleScope SoftwareFactory { $script:SfGitHubLastWrite = $null }
        Mock -ModuleName SoftwareFactory gh {
            $script:ghCalls.Add(@($args))
            if ($script:ghCalls.Count -gt 8) { throw 'Hard stop: gh was called more than 8 times.' }
            $a = $script:queue[[Math]::Min($script:ghCalls.Count, $script:queue.Count) - 1]
            $global:LASTEXITCODE = $a.Exit
            if ($a.Err) { Write-Error $a.Err -ErrorAction Continue }
            if ($a.Status -and ($args -contains '--include')) {
                "HTTP/2.0 $($a.Status) Status"
                foreach ($k in @($a.Headers.Keys)) { "${k}: $($a.Headers[$k])" }
                ''
            }
            if ($a.Body) { $a.Body }
        }
        Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { $script:waits.Add($Seconds); $script:now = $script:now.AddSeconds($Seconds) }
        Mock -ModuleName SoftwareFactory Get-SfGitHubClock { $script:now }
    }

    function Invoke-SfTestRest {
        param([string]$Method, [string]$Path, [object]$Body = $null, [switch]$Paginate)
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path; b = $Body; pg = [bool]$Paginate } {
            param($m, $pa, $b, $pg)
            Invoke-SfGitHubRest -Method $m -Path $pa -Body $b -Paginate:$pg
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'a safe call is retried at most 3 times' {

    It 'a GET with HTTP 502 twice, then an answer, makes 3 calls and gives the answer' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestFail 502), (New-SfTestOk '{"number":7}'))
        $r = Invoke-SfTestRest GET 'repos/contoso/app/issues/7'
        $r.number | Should -Be 7
        $script:ghCalls.Count | Should -Be 3
        @($script:waits) | Should -Be @(2, 4)
    }

    It 'a GET with 4 failures throws after 4 calls, with waits of 2, 4 and 8 seconds' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestFail 503), (New-SfTestFail 500), (New-SfTestFail 504))
        { Invoke-SfTestRest GET 'repos/contoso/app/issues/7' } | Should -Throw 'GitHub answered HTTP 504 for GET repos/contoso/app/issues/7.'
        $script:ghCalls.Count | Should -Be 4
        @($script:waits) | Should -Be @(2, 4, 8)
    }

    It 'no answer from GitHub is retried: no answer twice, then an answer, makes 3 calls' {
        Set-SfTestGitHub @((New-SfTestNoAnswer), (New-SfTestNoAnswer), (New-SfTestOk))
        (Invoke-SfTestRest GET 'repos/contoso/app').ok | Should -BeTrue
        $script:ghCalls.Count | Should -Be 3
    }

    It 'no answer 4 times throws "GitHub did not answer" after 4 calls' {
        Set-SfTestGitHub @((New-SfTestNoAnswer))
        { Invoke-SfTestRest GET 'repos/contoso/app' } | Should -Throw 'GitHub did not answer GET repos/contoso/app*'
        $script:ghCalls.Count | Should -Be 4
    }

    It 'a <What> with HTTP 502, then an answer, makes 2 calls' -ForEach @(
        @{ What = 'label add'; Method = 'POST'; Path = 'repos/contoso/app/issues/7/labels'; Body = @{ labels = @('factory:ci') } }
        @{ What = 'label removal'; Method = 'DELETE'; Path = 'repos/contoso/app/issues/7/labels/factory%3Aci'; Body = $null }
        @{ What = 'comment edit'; Method = 'PATCH'; Path = 'repos/contoso/app/issues/comments/9000000100'; Body = @{ body = 'State: CI.' } }
    ) {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestOk '{}'))
        { Invoke-SfTestRest $Method $Path $Body } | Should -Not -Throw
        $script:ghCalls.Count | Should -Be 2
    }

    It 'a failure that gh throws (not an answer) is not retried' {
        Set-SfTestGitHub @((New-SfTestOk))
        Mock -ModuleName SoftwareFactory gh { $script:ghCalls.Add(@($args)); throw 'gh is not installed.' }
        { Invoke-SfTestRest GET 'repos/contoso/app' } | Should -Throw '*gh is not installed*'
        $script:ghCalls.Count | Should -Be 1
    }
}

Describe 'a call that can act twice is never retried' {

    It 'a <What> that fails with HTTP 502 makes 1 call and throws' -ForEach @(
        @{ What = 'new comment'; Path = 'repos/contoso/app/issues/7/comments'; Body = @{ body = 'x' } }
        @{ What = 'new pull request'; Path = 'repos/contoso/app/pulls'; Body = @{ title = 'x'; head = 'b'; base = 'main' } }
        @{ What = 'new issue'; Path = 'repos/contoso/app/issues'; Body = @{ title = 'x' } }
        @{ What = 'new repository label'; Path = 'repos/contoso/app/labels'; Body = @{ name = 'factory:ci' } }
        @{ What = 'new reference'; Path = 'repos/contoso/app/git/refs'; Body = @{ ref = 'refs/heads/b'; sha = 'a' } }
    ) {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestOk '{}'))
        { Invoke-SfTestRest POST $Path $Body } | Should -Throw '*HTTP 502*'
        $script:ghCalls.Count | Should -Be 1
        $script:waits.Count | Should -Be 0
    }

    It 'a new comment with no answer makes 1 call: the result is Not known, not a second comment' {
        Set-SfTestGitHub @((New-SfTestNoAnswer), (New-SfTestOk '{}'))
        { Invoke-SfTestRest POST 'repos/contoso/app/issues/7/comments' @{ body = 'x' } } | Should -Throw 'GitHub did not answer POST*'
        $script:ghCalls.Count | Should -Be 1
    }

    It 'the merge call with HTTP <Status> makes 1 call and gives <Want>' -ForEach @(
        @{ Status = 502; Want = 'not-known' }, @{ Status = 429; Want = 'not-known' }, @{ Status = 409; Want = 'refused' }
    ) {
        Set-SfTestGitHub @((New-SfTestFail $Status -Headers @{ 'retry-after' = '1' }), (New-SfTestOk '{"sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","merged":true}'))
        $r = InModuleScope SoftwareFactory { Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c' }
        $r.Outcome | Should -BeExactly $Want
        $script:ghCalls.Count | Should -Be 1
    }

    It 'the merge call with no answer makes 1 call and gives not-known' {
        Set-SfTestGitHub @((New-SfTestNoAnswer), (New-SfTestOk '{"sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","merged":true}'))
        $r = InModuleScope SoftwareFactory { Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c' }
        $r.Outcome | Should -BeExactly 'not-known'
        $script:ghCalls.Count | Should -Be 1
    }

    It 'the merge call reads a merged answer with the headers that --include gives' {
        Set-SfTestGitHub @((New-SfTestOk '{"sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","merged":true}' -Headers @{ 'x-ratelimit-remaining' = '4999' }))
        $r = InModuleScope SoftwareFactory { Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c' }
        $r.Outcome | Should -BeExactly 'merged'
        $r.MergeCommit | Should -BeExactly 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
        $script:ghCalls[0] | Should -Contain '--include'
    }

    It 'the safe list holds exactly the four kinds of call: <Method> <Path> is <Want>' -ForEach @(
        @{ Method = 'GET'; Path = 'repos/contoso/app/pulls/12'; Want = $true }
        @{ Method = 'GET'; Path = 'user'; Want = $true }
        @{ Method = 'POST'; Path = 'repos/contoso/app/issues/7/labels'; Want = $true }
        @{ Method = 'DELETE'; Path = 'repos/contoso/app/issues/7/labels/factory%3Aci'; Want = $true }
        @{ Method = 'PATCH'; Path = 'repos/contoso/app/issues/comments/9000000100'; Want = $true }
        @{ Method = 'POST'; Path = 'repos/contoso/app/issues/7/comments'; Want = $false }
        @{ Method = 'POST'; Path = 'repos/contoso/app/issues/7/labels/extra'; Want = $false }
        @{ Method = 'POST'; Path = 'repos/contoso/app/labels'; Want = $false }
        @{ Method = 'POST'; Path = 'repos/contoso/app/pulls'; Want = $false }
        @{ Method = 'PATCH'; Path = 'repos/contoso/app/issues/7'; Want = $false }
        @{ Method = 'DELETE'; Path = 'repos/contoso/app/git/refs/heads/main'; Want = $false }
        @{ Method = 'HEAD'; Path = 'repos/contoso/app/pulls/12/merge'; Want = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path } {
            param($m, $pa)
            Test-SfGitHubCallRetrySafe -Method $m -Path $pa
        } | Should -Be $Want
    }
}

Describe 'an answer that is not a rate limit, a 5xx or no answer is not retried' {

    It 'a GET with HTTP <Status> makes 1 call' -ForEach @(@{ Status = 404 }, @{ Status = 409 }, @{ Status = 422 }, @{ Status = 401 }, @{ Status = 400 }) {
        Set-SfTestGitHub @((New-SfTestFail $Status -Message 'Not Found'), (New-SfTestOk))
        { Invoke-SfTestRest GET 'repos/contoso/app/issues/7' } | Should -Throw "*HTTP $Status*"
        $script:ghCalls.Count | Should -Be 1
        $script:waits.Count | Should -Be 0
    }

    It 'a 403 with no sign of a rate limit makes 1 call' {
        Set-SfTestGitHub @((New-SfTestFail 403 -Headers @{ 'x-ratelimit-remaining' = '4000' } -Message 'Resource not accessible by integration'), (New-SfTestOk))
        { Invoke-SfTestRest GET 'repos/contoso/app/issues/7' } | Should -Throw '*HTTP 403*'
        $script:ghCalls.Count | Should -Be 1
    }
}

Describe 'the wait before a retry follows GitHub''s rate limit headers' {

    It 'HTTP <Status> with Retry-After 5 (gh writes header names in mixed case) waits 5 seconds, then retries' -ForEach @(@{ Status = 403 }, @{ Status = 429 }, @{ Status = 503 }) {
        Set-SfTestGitHub @((New-SfTestFail $Status -Headers @{ 'Retry-After' = '5' } -Message 'You have exceeded a secondary rate limit'), (New-SfTestOk))
        (Invoke-SfTestRest GET 'repos/contoso/app').ok | Should -BeTrue
        @($script:waits) | Should -Be @(5)
        $script:ghCalls.Count | Should -Be 2
    }

    It 'x-ratelimit-remaining 0 waits until 1 second after x-ratelimit-reset (<Status>)' -ForEach @(@{ Status = 403 }, @{ Status = 429 }) {
        $reset = $script:start.ToUnixTimeSeconds() + 30
        Set-SfTestGitHub @((New-SfTestFail $Status -Headers @{ 'X-Ratelimit-Remaining' = '0'; 'X-Ratelimit-Reset' = "$reset" } -Message 'API rate limit exceeded'), (New-SfTestOk))
        (Invoke-SfTestRest GET 'repos/contoso/app').ok | Should -BeTrue
        @($script:waits) | Should -Be @(31)
    }

    It 'retry-after comes before x-ratelimit-reset' {
        $reset = $script:start.ToUnixTimeSeconds() + 30
        Set-SfTestGitHub @((New-SfTestFail 403 -Headers @{ 'retry-after' = '7'; 'x-ratelimit-remaining' = '0'; 'x-ratelimit-reset' = "$reset" }), (New-SfTestOk))
        $null = Invoke-SfTestRest GET 'repos/contoso/app'
        @($script:waits) | Should -Be @(7)
    }

    It 'a rate limit with neither header waits 60 seconds; the next wait (120) is over the limit, so it stops after 2 calls' {
        Set-SfTestGitHub @((New-SfTestFail 429 -Message 'Too Many Requests'), (New-SfTestFail 429 -Message 'Too Many Requests'), (New-SfTestOk))
        { Invoke-SfTestRest GET 'repos/contoso/app' } | Should -Throw '*HTTP 429*'
        @($script:waits) | Should -Be @(60)
        $script:ghCalls.Count | Should -Be 2
    }

    It 'a 403 whose message says secondary rate limit, with neither header, waits 60 seconds and retries' {
        Set-SfTestGitHub @((New-SfTestFail 403 -Message 'You have exceeded a secondary rate limit'), (New-SfTestOk))
        (Invoke-SfTestRest GET 'repos/contoso/app').ok | Should -BeTrue
        @($script:waits) | Should -Be @(60)
    }

    It 'a wait over 60 seconds is not made: <Case> gives 1 call and no wait' -ForEach @(
        @{ Case = 'retry-after 61'; Headers = @{ 'retry-after' = '61' } }
        @{ Case = 'a reset in 10 minutes'; Headers = @{ 'x-ratelimit-remaining' = '0'; 'x-ratelimit-reset' = '1800000600' } }
    ) {
        Set-SfTestGitHub @((New-SfTestFail 403 -Headers $Headers -Message 'API rate limit exceeded'), (New-SfTestOk))
        { Invoke-SfTestRest GET 'repos/contoso/app' } | Should -Throw '*HTTP 403*'
        $script:ghCalls.Count | Should -Be 1
        $script:waits.Count | Should -Be 0
    }

    It 'a reset already past waits 1 second' {
        $reset = $script:start.ToUnixTimeSeconds() - 5
        Set-SfTestGitHub @((New-SfTestFail 403 -Headers @{ 'x-ratelimit-remaining' = '0'; 'x-ratelimit-reset' = "$reset" }), (New-SfTestOk))
        $null = Invoke-SfTestRest GET 'repos/contoso/app'
        @($script:waits) | Should -Be @(1)
    }

    It 'a paged read asks for no headers, and knows a rate limit from GitHub''s message' {
        Set-SfTestGitHub @((New-SfTestFail 403 -Message 'API rate limit exceeded for installation'), (New-SfTestOk '[[{"name":"a"}],[{"name":"b"}]]'))
        $r = @(Invoke-SfTestRest GET 'repos/contoso/app/labels' -Paginate)
        $r.Count | Should -Be 2
        $script:ghCalls[0] | Should -Not -Contain '--include'
        $script:ghCalls[0] | Should -Contain '--paginate'
        @($script:waits) | Should -Be @(60)
    }

    It 'a call that is not paged asks for the headers, and the answer has no header lines in it' {
        Set-SfTestGitHub @((New-SfTestOk '{"name":"app"}' -Headers @{ 'x-ratelimit-remaining' = '4999'; 'etag' = 'W/"1"' }))
        $r = Invoke-SfTestRest GET 'repos/contoso/app'
        $r.name | Should -BeExactly 'app'
        $script:ghCalls[0] | Should -Contain '--include'
    }
}

Describe 'two writes have at least 1 second between them' {

    It 'a second write at once waits 1 second; a GET does not wait' {
        Set-SfTestGitHub @((New-SfTestOk '{}'))
        $null = Invoke-SfTestRest PATCH 'repos/contoso/app/issues/comments/9000000100' @{ body = 'a' }
        $script:waits.Count | Should -Be 0
        $null = Invoke-SfTestRest GET 'repos/contoso/app'
        $script:waits.Count | Should -Be 0
        $null = Invoke-SfTestRest POST 'repos/contoso/app/issues/7/comments' @{ body = 'b' }
        @($script:waits) | Should -Be @(1)
        $script:ghCalls.Count | Should -Be 3
    }

    It 'a write 0.4 seconds after the last one waits 0.6 seconds' {
        Set-SfTestGitHub @((New-SfTestOk '{}'))
        $null = Invoke-SfTestRest POST 'repos/contoso/app/issues/7/labels' @{ labels = @('factory:ci') }
        $script:now = $script:now.AddMilliseconds(400)
        $null = Invoke-SfTestRest DELETE 'repos/contoso/app/issues/7/labels/factory%3Abuilding'
        $script:waits.Count | Should -Be 1
        [Math]::Round($script:waits[0], 3) | Should -Be 0.6
    }

    It 'a write 2 seconds after the last one does not wait' {
        Set-SfTestGitHub @((New-SfTestOk '{}'))
        $null = Invoke-SfTestRest POST 'repos/contoso/app/issues/7/labels' @{ labels = @('factory:ci') }
        $script:now = $script:now.AddSeconds(2)
        $null = Invoke-SfTestRest POST 'repos/contoso/app/issues/7/labels' @{ labels = @('factory:review') }
        $script:waits.Count | Should -Be 0
    }

    It 'the retry of a write is a write too: a label add with HTTP 502 waits 2 seconds, not 2 plus 1' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestOk '{}'))
        $null = Invoke-SfTestRest POST 'repos/contoso/app/issues/7/labels' @{ labels = @('factory:ci') }
        @($script:waits) | Should -Be @(2)
    }

    It 'the merge call is a write: it waits 1 second after a label write' {
        Set-SfTestGitHub @((New-SfTestOk '{"sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","merged":true}'))
        $null = Invoke-SfTestRest POST 'repos/contoso/app/issues/7/labels' @{ labels = @('factory:ci') }
        $null = InModuleScope SoftwareFactory { Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c' }
        @($script:waits) | Should -Be @(1)
    }
}

Describe 'the merge command''s writes go through the one call' {
    # SF-MERGE-COMMAND-WRITERS-1: the merge command writes with the
    # coordinator's writers, so these cases run them.

    It 'a label removal with HTTP 502, then 404, counts as removed after 2 calls' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestFail 404 -Message 'Label does not exist'))
        { InModuleScope SoftwareFactory { Set-SfCoordinatorLabels -Repository 'contoso/app' -Issue 7 -Remove @('factory:ci') } } | Should -Not -Throw
        $script:ghCalls.Count | Should -Be 2
    }

    It 'a status comment edit with HTTP 502, then an answer, makes 2 calls' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestOk '{}'))
        { InModuleScope SoftwareFactory { $null = Set-SfCoordinatorStatusComment -Repository 'contoso/app' -Issue 7 -CommentId 9000000100 -Body 'State: Merged.' } } | Should -Not -Throw
        $script:ghCalls.Count | Should -Be 2
    }

    It 'the branch protection read (Invoke-SfGhReadAnswer) retries a 502, then gives GitHub''s 403 answer as data' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestFail 403 -Message 'Upgrade to GitHub Pro or make this repository public to enable this feature.'))
        $r = InModuleScope SoftwareFactory { Invoke-SfGhReadAnswer -Path 'repos/contoso/app/branches/main/protection' }
        $r.Status | Should -Be 403
        $r.Message | Should -BeExactly 'Upgrade to GitHub Pro or make this repository public to enable this feature.'
        $script:ghCalls.Count | Should -Be 2
    }

    It 'only Invoke-SfGitHubCall runs gh in src/' {
        . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory') -Recurse -File -Include '*.ps1', '*.psm1')
        $files.Count | Should -BeGreaterThan 10
        # A run of gh is any of these (review of SF-RETRY-1):
        # - a command whose name is gh or gh.exe, with or without a folder
        #   (& gh, & 'C:\tools\gh.exe', & ./gh);
        # - & $v or . $v, where $v is set in the same file from a value that
        #   names gh ($v = 'gh', $v = (Get-Command gh).Source);
        # - Start-Process, or a .NET Start, given a value that names gh.
        # It cannot see a name built at run time ('g' + 'h'), or one set in
        # another file: review reads for those.
        $ghName = '(?i)(^|[\\/])gh(\.exe)?$'
        $findRunners = {
            param($ast)
            $isGhConstant = { param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $node.Value -match $ghName }
            $namesGh = { param($node) @($node.FindAll({ & $isGhConstant $args[0] }, $true)).Count -gt 0 }
            $ghVars = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left -is [System.Management.Automation.Language.VariableExpressionAst] }, $true) |
                    Where-Object { & $namesGh $_.Right } | ForEach-Object { $_.Left.VariablePath.UserPath.ToLowerInvariant() })
            $hits = @($ast.FindAll({
                        $n = $args[0]
                        if ($n -is [System.Management.Automation.Language.CommandAst]) {
                            $name = $n.GetCommandName()
                            if ($name -and $name -match $ghName) { return $true }
                            $first = $n.CommandElements[0]
                            if ($n.InvocationOperator -ne 'Unknown' -and $first -is [System.Management.Automation.Language.VariableExpressionAst] -and
                                $ghVars -contains $first.VariablePath.UserPath.ToLowerInvariant()) { return $true }
                            if ($name -eq 'Start-Process' -and (& $namesGh $n)) { return $true }
                        }
                        if ($n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and [string]$n.Member -eq 'Start' -and (& $namesGh $n)) { return $true }
                        $false
                    }, $true))
            foreach ($c in $hits) {
                $fn = $c.Parent
                while ($fn -and $fn -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $fn = $fn.Parent }
                if ($fn) { $fn.Name } else { '<file>' }
            }
        }
        $runners = [System.Collections.Generic.List[string]]::new()
        foreach ($f in $files) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
            foreach ($r in @(& $findRunners $ast)) { $runners.Add($r) }
        }
        (@($runners | Sort-Object -Unique) -join ', ') | Should -BeExactly 'Invoke-SfGitHubCall'
        # The matcher finds each planted form, so the check above can fail.
        foreach ($planted in @(
                'function X { & gh api user }'
                'function X { & ''C:\tools\gh.exe'' api user }'
                'function X { & ./gh api user }'
                'function X { $c = ''gh''; & $c api user }'
                'function X { $exe = (Get-Command gh).Source; & $exe api user }'
                'function X { Start-Process gh -ArgumentList ''api user'' }'
                'function X { [System.Diagnostics.Process]::Start(''gh.exe'', ''api user'') }'
            )) {
            $p2 = [System.Management.Automation.Language.Parser]::ParseInput($planted, [ref]$null, [ref]$null)
            @(& $findRunners $p2) | Should -Be @('X') -Because $planted
        }
        # And it leaves a script block call and a word in a sentence alone.
        foreach ($clean in @('function X { $try = { 1 }; & $try }', 'function X { Write-Host ''gh is the GitHub CLI'' }', 'function X { $n = ''high''; & $n }')) {
            $p3 = [System.Management.Automation.Language.Parser]::ParseInput($clean, [ref]$null, [ref]$null)
            @(& $findRunners $p3).Count | Should -Be 0 -Because $clean
        }
    }
}

Describe 'a retry wait never passes the deadline of an app request' {

    AfterEach {
        InModuleScope SoftwareFactory { Set-SfGitHubDeadline -Until $null }
    }

    It 'with a deadline 10 seconds away, 502 every time waits 2 and 4, then stops after 3 calls (the wait of 8 would pass it)' {
        Set-SfTestGitHub @((New-SfTestFail 502))
        InModuleScope SoftwareFactory -Parameters @{ d = $script:start.AddSeconds(10) } { param($d) Set-SfGitHubDeadline -Until $d }
        { Invoke-SfTestRest GET 'repos/contoso/app' } | Should -Throw '*HTTP 502*'
        @($script:waits) | Should -Be @(2, 4)
        $script:ghCalls.Count | Should -Be 3
    }

    It 'a wait that ends exactly at the deadline is not made' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestOk))
        InModuleScope SoftwareFactory -Parameters @{ d = $script:start.AddSeconds(2) } { param($d) Set-SfGitHubDeadline -Until $d }
        { Invoke-SfTestRest GET 'repos/contoso/app' } | Should -Throw '*HTTP 502*'
        $script:waits.Count | Should -Be 0
        $script:ghCalls.Count | Should -Be 1
    }

    It 'an app snapshot read with a deadline 5 seconds away ends Not known after 2 calls, with GitHub''s reason' {
        Set-SfTestGitHub @((New-SfTestFail 502))
        InModuleScope SoftwareFactory -Parameters @{ d = $script:start.AddSeconds(5) } { param($d) Set-SfGitHubDeadline -Until $d }
        $r = InModuleScope SoftwareFactory { Invoke-SfAppSnapshotRead -Path 'repos/contoso/app/issues?state=all&per_page=100' -Paginate }
        $r.Ok | Should -BeFalse
        $r.Reason | Should -BeExactly 'GitHub refused the read: HTTP 502.'
        $script:ghCalls.Count | Should -Be 2
        @($script:waits) | Should -Be @(2)
    }

    It 'Start-SfApp gives the worker the request''s deadline, and clears it after the request' {
        $script:seenDeadline = 'none'
        Mock -ModuleName SoftwareFactory Invoke-SfAppOnWorker {
            $script:args3 = @($Arguments)
            $res = & $Script @Arguments
            [pscustomobject]@{ TimedOut = $false; Result = $res; Error = $null }
        }
        Mock -ModuleName SoftwareFactory Invoke-SfAppRequest {
            $script:seenDeadline = & (Get-Module SoftwareFactory) { Get-SfGitHubDeadline }
            @{ Status = 200; ContentType = 'text/plain; charset=utf-8'; Body = 'ok'; Headers = [ordered]@{} }
        }
        $until = [DateTime]::UtcNow.AddMinutes(30)
        $answer = InModuleScope SoftwareFactory -Parameters @{ u = $until } {
            param($u)
            Invoke-SfAppWorkerRequest -Worker 'w' -Request @{ RawUrl = '/api/snapshot' } -Session @{} -Until $u
        }
        $answer.Body | Should -BeExactly 'ok'
        $deadline = [datetime]$script:args3[2]
        ($deadline - [DateTime]::UtcNow).TotalSeconds | Should -BeLessOrEqual 121
        $script:seenDeadline | Should -BeOfType [DateTimeOffset]
        $script:seenDeadline.UtcDateTime | Should -Be ([DateTime]::SpecifyKind($deadline, [DateTimeKind]::Utc))
        InModuleScope SoftwareFactory { Get-SfGitHubDeadline } | Should -BeNullOrEmpty
    }
}

Describe 'the app snapshot read goes through the one call' {

    It 'a paged read with HTTP 502, then an answer, gives the items of every page after 2 calls' {
        Set-SfTestGitHub @((New-SfTestFail 502), (New-SfTestOk '[[{"number":1}],[{"number":2}]]'))
        $r = InModuleScope SoftwareFactory { Invoke-SfAppSnapshotRead -Path 'repos/contoso/app/issues?state=all&per_page=100' -Paginate }
        $r.Ok | Should -BeTrue
        @($r.Data | ForEach-Object { $_['number'] }) | Should -Be @(1, 2)
        $script:ghCalls.Count | Should -Be 2
        $script:ghCalls[0] | Should -Contain '--paginate'
    }

    It 'a read with no answer says that GitHub did not answer, with what gh said, and is not NotFound' {
        Set-SfTestGitHub @((New-SfTestNoAnswer))
        $r = InModuleScope SoftwareFactory { Invoke-SfAppSnapshotRead -Path 'repos/contoso/app' }
        $r.Ok | Should -BeFalse
        $r.NotFound | Should -BeFalse
        $r.Reason | Should -BeExactly 'GitHub did not answer the read. gh: connection reset by peer'
        $script:ghCalls.Count | Should -Be 4
    }

    It 'refuses a path that is not a repository path before gh runs: <Bad>' -ForEach @(@{ Bad = 'user' }, @{ Bad = 'orgs/contoso/repos' }, @{ Bad = 'repos/contoso' }) {
        Set-SfTestGitHub @((New-SfTestOk))
        { InModuleScope SoftwareFactory -Parameters @{ b = $Bad } { param($b) Invoke-SfAppSnapshotRead -Path $b } } | Should -Throw
        $script:ghCalls.Count | Should -Be 0
    }
    It 'a file read that GitHub answers 404 is NotFound, after 1 call, and reads the body without the headers' {
        Set-SfTestGitHub @((New-SfTestFail 404 -Message 'Not Found'))
        $r = InModuleScope SoftwareFactory { Invoke-SfAppSnapshotRead -Path 'repos/contoso/app/contents/.factory/settings.json?ref=main' }
        $r.Ok | Should -BeFalse
        $r.NotFound | Should -BeTrue
        $r.Reason | Should -BeExactly 'GitHub refused the read: HTTP 404.'
        $script:ghCalls.Count | Should -Be 1
        Set-SfTestGitHub @((New-SfTestOk '{"default_branch":"main"}' -Headers @{ 'X-Ratelimit-Remaining' = '4999' }))
        $r = InModuleScope SoftwareFactory { Invoke-SfAppSnapshotRead -Path 'repos/contoso/app' }
        $r.Data['default_branch'] | Should -BeExactly 'main'
        $script:ghCalls[0] | Should -Contain '--include'
    }
}

Describe 'the wait and the clock' {

    It 'Wait-SfGitHubSeconds sleeps the time in milliseconds' {
        Mock -ModuleName SoftwareFactory Start-Sleep { $script:slept = $Milliseconds }
        InModuleScope SoftwareFactory { Wait-SfGitHubSeconds -Seconds 0.6 }
        $script:slept | Should -Be 600
    }

    It 'what gh said holds the error line and the body, never the header lines' {
        $lines = @('HTTP/2.0 404 Not Found', 'X-Ratelimit-Remaining: 4999', '', '{"message":"Not Found"}')
        $a = InModuleScope SoftwareFactory -Parameters @{ l = $lines } { param($l) ConvertFrom-SfGhAnswer -Lines $l -ExitCode 1 }
        $a.Status | Should -Be 404
        $a.Headers['x-ratelimit-remaining'] | Should -BeExactly '4999'
        $a.Said | Should -BeExactly '{"message":"Not Found"}'
        $a.Text | Should -BeExactly '{"message":"Not Found"}'
    }

    It 'the limits are 3 retries, a 60 second longest wait and 1 second between writes' {
        $limits = InModuleScope SoftwareFactory { Get-SfGitHubRetryLimits }
        $limits.MaxRetries | Should -Be 3
        $limits.MaxWaitSeconds | Should -Be 60
        $limits.WriteGapSeconds | Should -Be 1
    }
}
