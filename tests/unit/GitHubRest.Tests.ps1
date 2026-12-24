#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-COORDINATOR-1, SF-REST-POST-PATHS-1: the calls that the boundary sends to
# GitHub (CLAUDE.md hard rule 2; design section 14.1). A GET needs no list.
# Every other call must match one line of the list in Get-SfGitHubWriteShape:
# the exact method, and the exact path from its first to its last character.
# Both functions of the boundary, Invoke-SfGitHubRest and Invoke-SfGitHubCall,
# refuse any other call before gh runs.
#
# To add a call: add its line to the list, and one case to $allowed below.
BeforeDiscovery {
    # One case for each line of the list. A test below fails when a line of
    # the list has no case here, or when a case matches no line.
    $script:allowed = @(
        @{ Method = 'POST'; Path = 'repos/contoso/target/issues' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/issues/7/comments' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/issues/7/labels' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/issues/7/assignees' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/labels' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/pulls' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/git/trees' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/git/commits' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/git/refs' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/actions/workflows/factory-merge.yml/dispatches' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/actions/workflows/factory-test-record.yml/dispatches' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/actions/workflows/factory-decider.yml/dispatches' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/comments/7248866297' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/factory%3Aready' }
        @{ Method = 'PUT'; Path = 'repos/contoso/target/pulls/12/merge' }
    )
    # Every allowed path, changed in one way. No result is on the list.
    $script:changed = @(foreach ($c in $script:allowed) {
            @{ Method = $c.Method; What = 'a suffix'; Path = "$($c.Path)/x" }
            @{ Method = $c.Method; What = 'a last slash'; Path = "$($c.Path)/" }
            @{ Method = $c.Method; What = 'a last line break'; Path = "$($c.Path)`n" }
            @{ Method = $c.Method; What = 'a query string'; Path = "$($c.Path)?per_page=1" }
            @{ Method = $c.Method; What = 'a fragment'; Path = "$($c.Path)#x" }
            @{ Method = $c.Method; What = 'a slash first'; Path = "/$($c.Path)" }
            @{ Method = $c.Method; What = 'a prefix'; Path = "repos/contoso/$($c.Path)" }
            @{ Method = $c.Method; What = 'a host first'; Path = "https://example.com/$($c.Path)" }
            @{ Method = $c.Method; What = 'a line first'; Path = "x`n$($c.Path)" }
            @{ Method = $c.Method; What = 'REPOS'; Path = $c.Path -creplace '^repos', 'REPOS' }
            @{ Method = $c.Method; What = 'the owner ..'; Path = $c.Path -creplace '^repos/contoso/', 'repos/../' }
            @{ Method = $c.Method; What = 'the repository ..'; Path = $c.Path -creplace '^repos/contoso/target/', 'repos/contoso/../' }
            @{ Method = $c.Method; What = 'the repository .'; Path = $c.Path -creplace '^repos/contoso/target/', 'repos/contoso/./' }
            @{ Method = $c.Method; What = 'the repository %2E%2E'; Path = $c.Path -creplace '^repos/contoso/target/', 'repos/contoso/%2E%2E/' }
            @{ Method = $c.Method; What = 'a .. part in the middle'; Path = $c.Path -creplace '^repos/contoso/target/', 'repos/contoso/target/../target/' }
            @{ Method = $c.Method; What = 'two slashes'; Path = $c.Path -creplace '^repos/contoso/target/', 'repos/contoso/target//' }
            # The part after the repository in capital letters.
            @{ Method = $c.Method; What = 'another letter case'; Path = 'repos/contoso/target/' + $c.Path.Substring('repos/contoso/target/'.Length).ToUpperInvariant() }
            if ($c.Path -cmatch '/[0-9]+(/|$)') {
                @{ Method = $c.Method; What = 'a leading zero'; Path = $c.Path -creplace '/([0-9]+)(?=/|$)', '/0$1' }
                @{ Method = $c.Method; What = 'the number 0'; Path = $c.Path -creplace '/([0-9]+)(?=/|$)', '/0' }
                @{ Method = $c.Method; What = 'no number'; Path = $c.Path -creplace '/([0-9]+)(?=/|$)', '/x' }
            }
        })
    $script:refused = @(
        # POST calls that change a branch, or start something the factory does not start.
        @{ Method = 'POST'; Path = 'repos/contoso/target/merges' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/merge-upstream' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/pulls/7/merge' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/pulls/7' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/git/refs/heads/x' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/git/tags' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/actions/workflows/ci.yml/dispatches' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/actions/workflows/factory-mergeXyml/dispatches' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/actions/workflows/factory-test-recordXyml/dispatches' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/actions/workflows/factory-deciderXyml/dispatches' }
        @{ Method = 'POST'; Path = 'repos/contoso/target/dispatches' }
        @{ Method = 'POST'; Path = 'repos/contoso/target' }
        @{ Method = 'POST'; Path = 'repos/con.toso/target/issues' }
        @{ Method = 'POST'; Path = 'user' }
        # PATCH: only an issue comment, by its number.
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/7' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/7/comments' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/pulls/7' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/git/refs/heads/main' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/comments/7/reactions' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/pulls/comments/5' }
        @{ Method = 'PATCH'; Path = 'user' }
        # DELETE: only one label of one issue, by its name.
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/labels/factory%3Aready' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/comments/5' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/git/refs/heads/main' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/a/b' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/.' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/..' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/%2E%2E' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/.%2e' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/pulls/7/requested_reviewers' }
        @{ Method = 'DELETE'; Path = 'user' }
        # PUT: only the merge of one pull request.
        @{ Method = 'PUT'; Path = 'repos/contoso/target/pulls/7/merge-async' }
        @{ Method = 'PUT'; Path = 'repos/contoso/target/pulls/7/update-branch' }
        @{ Method = 'PUT'; Path = 'repos/contoso/target/issues/7/labels' }
        @{ Method = 'PUT'; Path = 'repos/contoso/target/contents/README.md' }
        @{ Method = 'PUT'; Path = 'repos/contoso/target/branches/main/protection' }
    )
    # Another spelling of a method, each on a path that the exact method may use.
    $script:spellings = @(
        @{ Method = 'post'; Path = 'repos/contoso/target/issues' }
        @{ Method = 'Post'; Path = 'repos/contoso/target/merges' }
        @{ Method = 'patch'; Path = 'repos/contoso/target/issues/comments/5' }
        @{ Method = 'delete'; Path = 'repos/contoso/target/issues/7/labels/bug' }
        @{ Method = 'put'; Path = 'repos/contoso/target/pulls/7/merge' }
        @{ Method = 'get'; Path = 'repos/contoso/target/issues' }
        @{ Method = 'XPOST'; Path = 'repos/contoso/target/issues' }
        @{ Method = "x`nPOST"; Path = 'repos/contoso/target/issues' }
        @{ Method = 'XGET'; Path = 'repos/contoso/target/merges' }
        @{ Method = 'GET '; Path = 'repos/contoso/target/merges' }
        @{ Method = "GET`n"; Path = 'repos/contoso/target/merges' }
        # A soft hyphen: PowerShell's -ceq can ignore this character.
        @{ Method = "G$([char]0xAD)ET"; Path = 'repos/contoso/target/merges' }
        @{ Method = "PO$([char]0xAD)ST"; Path = 'repos/contoso/target/issues' }
        @{ Method = 'HEAD'; Path = 'repos/contoso/target/issues' }
        @{ Method = 'POST repos/contoso/target/issues'; Path = 'x' }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # SF-RETRY-1: the boundary waits before a retry and between two writes.
    # No test here sleeps: the wait is mocked for the whole file.
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Invoke-SfGitHubRest: only the calls on the list' {

    It 'takes GET, POST, PATCH and DELETE as methods, and nothing else (PUT would be a merge)' {
        $cmd = InModuleScope SoftwareFactory { Get-Command Invoke-SfGitHubRest }
        $cmd.Parameters['Method'].Attributes.ValidValues | Sort-Object | Should -Be @('DELETE', 'GET', 'PATCH', 'POST')
    }

    It 'sends <Method> <Path>' -ForEach (@($allowed | Where-Object { $_.Method -cne 'PUT' }) + @(
            @{ Method = 'DELETE'; Path = 'repos/contoso/target.app/issues/12/labels/round%3A1' }
            @{ Method = 'POST'; Path = 'repos/contoso-1/_target.app-2/issues/120/comments' }
            @{ Method = 'GET'; Path = 'repos/contoso/target/issues/7/comments' }
            @{ Method = 'GET'; Path = 'user' }
        )) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path } {
            param($m, $pa)
            Mock gh { $global:LASTEXITCODE = 0; $script:ghArgs = $args; '{}' }
            { Invoke-SfGitHubRest -Method $m -Path $pa -Body @{ body = 'x' } } | Should -Not -Throw
            Should -Invoke gh -Times 1 -Exactly
            ($script:ghArgs -join ' ') | Should -MatchExactly "--method $m "
            $script:ghArgs[-1] | Should -BeExactly $pa
        }
    }

    # Invoke-SfGitHubCall is a stand-in here: the refusal must be
    # Invoke-SfGitHubRest's own, not the second check behind it.
    It 'refuses <Method> <Path> before it makes a call' -ForEach (@($refused + $changed | Where-Object { $_.Method -cne 'PUT' })) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path } {
            param($m, $pa)
            Mock Invoke-SfGitHubCall { [pscustomobject]@{ Ok = $true; Status = 200; Text = '{}' } }
            { Invoke-SfGitHubRest -Method $m -Path $pa } | Should -Throw
            Should -Invoke Invoke-SfGitHubCall -Times 0 -Exactly
        }
    }

    It 'the refusal names the list to extend and the test file' {
        InModuleScope SoftwareFactory {
            { Invoke-SfGitHubRest -Method POST -Path 'repos/contoso/target/merges' } |
                Should -Throw '*does not send POST repos/contoso/target/merges to GitHub*Get-SfGitHubWriteShape*GitHubRest.ps1*GitHubRest.Tests.ps1*'
        }
    }

    It 'reads another letter case of a method as that method: <Given> <Path>' -ForEach @(
        @{ Given = 'post'; Path = 'repos/contoso/target/issues'; Sent = $true }
        @{ Given = 'post'; Path = 'repos/contoso/target/merges'; Sent = $false }
        @{ Given = 'Post'; Path = 'repos/contoso/target/pulls/7/merge'; Sent = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Given; pa = $Path; sent = $Sent } {
            param($m, $pa, $sent)
            Mock gh { $global:LASTEXITCODE = 0; $script:ghArgs = $args; '{}' }
            if ($sent) {
                $null = Invoke-SfGitHubRest -Method $m -Path $pa
                ($script:ghArgs -join ' ') | Should -MatchExactly '--method POST '
            }
            else {
                { Invoke-SfGitHubRest -Method $m -Path $pa } | Should -Throw '*does not send POST*'
                Should -Invoke gh -Times 0 -Exactly
            }
        }
    }

    It 'refuses PUT, whatever the path: a merge call cannot go through here' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method PUT -Path 'repos/contoso/target/pulls/7/merge' } | Should -Throw
            Should -Invoke gh -Times 0 -Exactly
        }
    }
}

Describe 'Invoke-SfGitHubCall: only the calls on the list (SF-REST-POST-PATHS-1; SR-11)' {

    It 'sends <Method> <Path>' -ForEach (@($allowed) + @(
            @{ Method = 'GET'; Path = 'repos/contoso/target/issues?state=all&per_page=100' }
            @{ Method = 'GET'; Path = 'user' }
        )) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path } {
            param($m, $pa)
            Mock gh { $global:LASTEXITCODE = 0; $script:ghArgs = $args; '{}' }
            (Invoke-SfGitHubCall -Method $m -Path $pa -Body @{ body = 'x' }).Ok | Should -BeTrue
            Should -Invoke gh -Times 1 -Exactly
            ($script:ghArgs -join ' ') | Should -MatchExactly "--method $m "
            $script:ghArgs[-1] | Should -BeExactly $pa
        }
    }

    It 'refuses <Method> <Path> before gh runs' -ForEach (@($refused) + @($changed) + @($spellings)) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path } {
            param($m, $pa)
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubCall -Method $m -Path $pa -Body @{ body = 'x' } } | Should -Throw '*does not send*Get-SfGitHubWriteShape*'
            Should -Invoke gh -Times 0 -Exactly
        }
    }

    It 'the merge call to a repository named .. sends nothing, and its result is Not known' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            $r = Invoke-SfGitHubMergeCall -Repository 'contoso/..' -PullRequest 12 -Commit ('a' * 40)
            $r.Outcome | Should -BeExactly 'not-known'
            $r.Said | Should -BeLike '*does not send PUT*'
            Should -Invoke gh -Times 0 -Exactly
        }
    }
}

Describe 'the list of calls and the source code agree (SF-REST-POST-PATHS-1)' {
    BeforeAll {
        $script:shapes = @(InModuleScope SoftwareFactory { Get-SfGitHubWriteShape })

        function Get-SfTestWriteCall {
            <#
                Every call of the two boundary functions in one script text
                that is not a GET: Where, Call (method and example path) and
                Problem. A call that this function cannot read is a problem,
                never a call that is left out.
            #>
            param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][string]$File)
            $examples = @{
                '$Repository' = 'contoso/target'; '$Issue' = '7'; '$PullRequest' = '12'; '$([long]$CommentId)' = '9000000100'
                '$([uri]::EscapeDataString($name))' = 'factory%3Aready'
            }
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$null)
            $isCall = { $args[0] -is [System.Management.Automation.Language.CommandAst] -and $args[0].GetCommandName() -in 'Invoke-SfGitHubRest', 'Invoke-SfGitHubCall' }
            foreach ($cmd in @($ast.FindAll($isCall, $true))) {
                $fn = $cmd.Parent
                while ($fn -and $fn -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $fn = $fn.Parent }
                $where = "$File, $(if ($fn) { $fn.Name } else { 'no function' }), line $($cmd.Extent.StartLineNumber)"
                # Invoke-SfGitHubRest hands its own method and path on, after its check.
                if ($fn -and $fn.Name -ceq 'Invoke-SfGitHubRest' -and $File -clike '*/external/GitHubRest.ps1') { continue }
                $value = @{}
                for ($i = 1; $i -lt $cmd.CommandElements.Count; $i++) {
                    $e = $cmd.CommandElements[$i]
                    if ($e -isnot [System.Management.Automation.Language.CommandParameterAst]) { continue }
                    $value[$e.ParameterName] = if ($e.Argument) { $e.Argument } elseif ($i + 1 -lt $cmd.CommandElements.Count) { $cmd.CommandElements[$i + 1] }
                }
                $method = $value['Method']
                if ($method -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    [pscustomobject]@{ Where = $where; Call = $null; Problem = 'the method is not one constant' }; continue
                }
                if ($method.Value -ceq 'GET') { continue }
                $pathAst = $value['Path']
                if ($pathAst -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $path = $pathAst.Value }
                elseif ($pathAst -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
                    $path = $pathAst.Value
                    $unread = @(foreach ($part in @($pathAst.NestedExpressions)) {
                            $source = $part.Extent.Text
                            $with = $examples[$source]
                            if (-not $with -and $source -ceq '$file' -and $fn) {
                                # The workflow file name comes from the module's own function.
                                $set = @($fn.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -ceq '$file' }, $true))
                                if ($set.Count -eq 1 -and $set[0].Right.Extent.Text -cmatch '^Get-Sf[A-Za-z]+WorkflowFile$') {
                                    $with = InModuleScope SoftwareFactory -Parameters @{ reader = $set[0].Right.Extent.Text } { param($reader) & $reader }
                                }
                            }
                            if ($with) { $path = $path.Replace($source, $with) } else { $source }
                        })
                    if ($unread) { [pscustomobject]@{ Where = $where; Call = $null; Problem = "the path has $($unread -join ', '), which this test cannot read" }; continue }
                }
                else { [pscustomobject]@{ Where = $where; Call = $null; Problem = 'the path is not one string' }; continue }
                $ok = InModuleScope SoftwareFactory -Parameters @{ m = $method.Value; pa = $path } { param($m, $pa) Test-SfGitHubRestCall -Method $m -Path $pa }
                [pscustomobject]@{ Where = $where; Call = "$($method.Value) $path"; Problem = if ($ok) { $null } else { "$($method.Value) $path is not on the list" } }
            }
        }

        $files = @(foreach ($folder in 'src', 'tools') { Get-ChildItem -LiteralPath (Join-Path $script:repoRoot $folder) -Recurse -File -Include '*.ps1', '*.psm1' })
        $script:writeCalls = @(foreach ($f in $files) {
                $rel = [System.IO.Path]::GetRelativePath($script:repoRoot, $f.FullName) -replace '\\', '/'
                Get-SfTestWriteCall -Text ([System.IO.File]::ReadAllText($f.FullName)) -File $rel
            })
    }

    It 'every call in src/ and tools/ that is not a GET is on the list' {
        $script:writeCalls.Count | Should -BeGreaterThan 0
        @($script:writeCalls | Where-Object Problem | ForEach-Object { "$($_.Where): $($_.Problem)" }) -join '; ' | Should -BeExactly ''
    }

    It 'every line of the list is one call that the source code makes, so the list holds no spare line' {
        $script:shapes.Count | Should -BeGreaterThan 0
        $spare = @($script:shapes | Where-Object { $shape = $_; -not @($script:writeCalls | Where-Object { $_.Call -cmatch "\A(?:$shape)\z" }).Count })
        $spare -join '; ' | Should -BeExactly ''
    }

    It 'every line of the list has exactly one case in this file, and every case has one line' -ForEach @(@{ Cases = $allowed }) {
        $script:shapes.Count | Should -Be $Cases.Count
        foreach ($shape in $script:shapes) {
            @($Cases | Where-Object { "$($_.Method) $($_.Path)" -cmatch "\A(?:$shape)\z" }).Count | Should -Be 1 -Because $shape
        }
    }

    It 'the search finds a planted call: <Planted>' -ForEach @(
        @{ Planted = 'function A { Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/merges" }'; Want = '*repos/contoso/target/merges is not on the list' }
        @{ Planted = 'function A { Invoke-SfGitHubCall -Method:POST -Path ''repos/contoso/target/merges'' }'; Want = '*is not on the list' }
        @{ Planted = 'function A { Invoke-SfGitHubCall -Method $m -Path x }'; Want = 'the method is not one constant' }
        @{ Planted = 'function A { Invoke-SfGitHubRest @call }'; Want = 'the method is not one constant' }
        @{ Planted = 'function A { Invoke-SfGitHubRest -Method post -Path "repos/$Repository/issues" }'; Want = '*is not on the list' }
        @{ Planted = 'function A { Invoke-SfGitHubRest -Method POST -Path $path }'; Want = 'the path is not one string' }
        @{ Planted = 'function A { Invoke-SfGitHubRest -Method POST -Path "repos/$Repository/$what" }'; Want = '*cannot read' }
    ) {
        $found = @(Get-SfTestWriteCall -Text $Planted -File 'planted.ps1')
        $found.Count | Should -Be 1
        $found[0].Problem | Should -BeLike $Want
    }
}
