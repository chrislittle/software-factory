#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-BOOTSTRAP-1: the bootstrap's external part and its run (design section
# 13; CLAUDE.md hard rules 2 and 6). Every GitHub read and write goes through
# Invoke-SfGitHubRest in src/SoftwareFactory/Private/external/, and these
# tests mock it: what is proven is what the factory ASKS GitHub for. The run
# never pushes to the default branch, opens at most one pull request, makes
# nothing with -PlanOnly or when the plan stops, and waits for no keyboard.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # SF-RETRY-1: the boundary waits before a retry and between two writes.
    # No test here sleeps: the wait is mocked for the whole file.
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    function ConvertTo-SfB64 { param([string]$Text) [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text)) }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Invoke-SfGitHubRest: the one place the bootstrap calls gh' {

    It 'sends a GET with query fields, and gives back the parsed answer' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; $script:ghArgs = $args; '{"a": 1}' }
            $r = Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/app/issues' -Query @{ state = 'open' }
            $r.a | Should -Be 1
            $script:ghArgs | Should -Contain 'api'
            $script:ghArgs | Should -Contain 'repos/contoso/app/issues'
            ($script:ghArgs -join ' ') | Should -Match '--method GET'
            ($script:ghArgs -join ' ') | Should -Match '-f state=open'
        }
    }

    It 'reads every page and gives back one list' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; $script:ghArgs = $args; '[[{"name":"a"}],[{"name":"b"},{"name":"c"}]]' }
            $r = @(Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/app/labels' -Paginate)
            $r.Count | Should -Be 3
            $script:ghArgs | Should -Contain '--paginate'
            $script:ghArgs | Should -Contain '--slurp'
        }
    }

    It 'sends a body as a file, never on the command line' {
        InModuleScope SoftwareFactory {
            Mock gh {
                $global:LASTEXITCODE = 0
                $at = [Array]::IndexOf($args, '--input')
                $script:sent = [System.IO.File]::ReadAllText($args[$at + 1])
                '{}'
            }
            $null = Invoke-SfGitHubRest -Method POST -Path 'repos/contoso/app/labels' -Body @{ name = 'factory:ready' }
            ($script:sent | ConvertFrom-Json).name | Should -Be 'factory:ready'
        }
    }

    It 'throws with the HTTP status when gh fails' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 1; Write-Error 'gh: Git Repository is empty. (HTTP 409)' -ErrorAction Continue; '' }
            { Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/app/git/trees/main' } | Should -Throw '*HTTP 409*'
        }
    }

    It 'takes only a repository path: <_>' -ForEach @('users/contoso', 'user/repos', 'orgs/contoso/repos', 'repos/contoso') {
        $p0 = $_
        InModuleScope SoftwareFactory -Parameters @{ bad = $p0 } {
            param($bad)
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method GET -Path $bad } | Should -Throw
            Should -Invoke gh -Times 0 -Exactly
        }
    }

    It 'takes a repository path with and without more after it' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/app' } | Should -Not -Throw
            { Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/app/labels' } | Should -Not -Throw
            { Invoke-SfGitHubRest -Method GET -Path 'user' } | Should -Not -Throw
        }
    }
    It 'can never change or delete a reference' {
        # Changed on purpose by SF-COORDINATOR-1: PATCH and DELETE are open
        # for one issue comment and one issue label only
        # (tests/unit/GitHubRest.Tests.ps1 holds every pair). A reference path
        # is still refused for both.
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method PATCH -Path 'repos/contoso/app/git/refs/heads/main' } | Should -Throw
            { Invoke-SfGitHubRest -Method DELETE -Path 'repos/contoso/app/git/refs/heads/factory/bootstrap' } | Should -Throw
            Should -Invoke gh -Times 0 -Exactly
        }
    }
}

Describe 'Read-SfBootstrapTarget' {
    BeforeAll {
        $script:answers = @{
            'repos/contoso/app'                                        = @{ default_branch = 'main' }
            'repos/contoso/app/git/trees/main'                         = @{ truncated = $false; tree = @(
                    @{ path = 'README.md'; type = 'blob' }
                    @{ path = '.github/workflows/ci.yml'; type = 'blob' }
                    @{ path = 'docs/backlog/my item.md'; type = 'blob' }
                    @{ path = 'docs'; type = 'tree' }
                    @{ path = 'src/app.ps1'; type = 'blob' }) }
            'repos/contoso/app/contents/.github/workflows/ci.yml'      = @{ content = (ConvertTo-SfB64 "on: pull_request`n") }
            'repos/contoso/app/contents/docs/backlog/my%20item.md'     = @{ content = (ConvertTo-SfB64 "# An item`n") }
            'repos/contoso/app/labels'                                 = @(@{ name = 'bug' }, @{ name = 'factory:ready' })
            'repos/contoso/app/issues'                                 = @(
                @{ number = 3; title = 'An issue'; html_url = 'https://example.com/3'; labels = @(@{ name = 'bug' }) }
                @{ number = 4; title = 'A pull request'; html_url = 'https://example.com/4'; labels = @(); pull_request = @{ url = 'x' } })
            'repos/contoso/app/pulls'                                  = @()
            'user'                                                     = @{ login = 'contoso-owner' }
        }
    }

    It 'reads the default branch, the paths, the files the plan needs, the labels and the open issues' {
        $answers = $script:answers
        $target = InModuleScope SoftwareFactory -Parameters @{ ans = $answers } {
            param($ans)
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app/git/ref/heads/factory/bootstrap') { throw 'GitHub answered HTTP 404 for GET.' }
                if (-not $ans.ContainsKey($Path)) { throw "The test has no answer for $Path." }
                $ans[$Path]
            }
            Read-SfBootstrapTarget -Repository 'contoso/app'
        }
        $target.defaultBranch | Should -Be 'main'
        $target.hasCommits | Should -BeTrue
        @($target.paths | Sort-Object) | Should -Be @(@('.github/workflows/ci.yml', 'README.md', 'docs/backlog/my item.md', 'src/app.ps1') | Sort-Object)
        $target.files['.github/workflows/ci.yml'] | Should -Be "on: pull_request`n"
        $target.files['docs/backlog/my item.md'] | Should -Be "# An item`n"
        $target.files.ContainsKey('src/app.ps1') | Should -BeFalse
        $target.labels | Should -Be @('bug', 'factory:ready')
        @($target.issues).Count | Should -Be 1
        $target.issues[0].number | Should -Be 3
        $target.issues[0].labels | Should -Be @('bug')
        $target.openBootstrapPullRequest | Should -BeNullOrEmpty
        $target.bootstrapBranchExists | Should -BeFalse
        $target.ghLogin | Should -Be 'contoso-owner'
    }

    It 'reads every page of the labels, the issues and the pull requests' {
        $answers = $script:answers
        InModuleScope SoftwareFactory -Parameters @{ ans = $answers } {
            param($ans)
            Mock Invoke-SfGitHubRest { if ($Path -like '*/git/ref/*') { throw 'GitHub answered HTTP 404.' }; $ans[$Path] }
            $null = Read-SfBootstrapTarget -Repository 'contoso/app'
            foreach ($p in 'repos/contoso/app/labels', 'repos/contoso/app/issues', 'repos/contoso/app/pulls') {
                Should -Invoke Invoke-SfGitHubRest -ParameterFilter { $Path -eq $p -and $Paginate } -Times 1 -Exactly
            }
        }
    }

    It 'reads the parent of the one commit as outside the default branch when <Case>' -ForEach @(
        @{ Case = 'the compare says diverged'; Commits = @(@{ sha = 'h'; parents = @(@{ sha = 'p1' }) }); Status = 'diverged' }
        @{ Case = 'there are two commits'; Commits = @(@{ sha = 'h'; parents = @(@{ sha = 'p1' }) }, @{ sha = 'h2'; parents = @(@{ sha = 'h' }) }); Status = 'ahead' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ c = $Commits; s = $Status } {
            param($c, $s)
            $script:cm = $c; $script:st = $s
            Mock Invoke-SfGitHubRest {
                switch -Wildcard ($Path) {
                    'repos/contoso/app' { return @{ default_branch = 'main' } }
                    '*/git/trees/*' { return @{ truncated = $false; tree = @() } }
                    '*/git/ref/heads/factory/bootstrap' { return @{ object = @{ sha = 'h' } } }
                    'repos/contoso/app/pulls' { return @(@{ number = 9; html_url = 'u'; user = @{ login = 'contoso-owner' }; head = @{ sha = 'h' } }) }
                    'user' { return @{ login = 'contoso-owner' } }
                    'repos/contoso/app/pulls/9/commits' { return $script:cm }
                    'repos/contoso/app/compare/*' { return @{ status = $script:st } }
                    default { return @() }
                }
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.openBootstrapPullRequest.parentInDefault | Should -BeFalse
            $t.openBootstrapPullRequest.commitCount | Should -Be @($c).Count
        }
    }
    It 'says the target has no commit when GitHub answers 409 for the tree' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ default_branch = 'main' } }
                if ($Path -like '*/git/trees/*') { throw 'GitHub answered HTTP 409 for GET repos/contoso/app/git/trees/main.' }
                @()
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.hasCommits | Should -BeFalse
        }
    }

    It 'throws, and never says "no commit", when the tree read answers <_>' -ForEach @('HTTP 404', 'HTTP 502') {
        InModuleScope SoftwareFactory -Parameters @{ said = $_ } {
            param($said)
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ default_branch = 'main' } }
                if ($Path -like '*/git/trees/*') { throw "GitHub answered $said for GET repos/contoso/app/git/trees/main." }
                @()
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw "*$said*"
        }
    }
    It 'throws Not known when the tree is cut short' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ default_branch = 'main' } }
                if ($Path -like '*/git/trees/*') { return @{ truncated = $true; tree = @() } }
                @()
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw '*Not known*'
        }
    }

    It 'throws on any other failed read: a failed read is not an empty target' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ default_branch = 'main' } }
                if ($Path -like '*/git/trees/*') { return @{ truncated = $false; tree = @() } }
                throw 'GitHub answered HTTP 502 for GET.'
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw '*502*'
        }
    }

    It 'finds an open bootstrap pull request and the bootstrap branch' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                switch -Wildcard ($Path) {
                    'repos/contoso/app' { return @{ default_branch = 'main' } }
                    '*/git/trees/*' { return @{ truncated = $false; tree = @() } }
                    '*/git/ref/heads/factory/bootstrap' { return @{ object = @{ sha = 'abc' } } }
                    'repos/contoso/app/pulls' { return @(@{ number = 9; html_url = 'https://example.com/pull/9'; user = @{ login = 'someone' }; head = @{ sha = 'head999' } }) }
                    'user' { return @{ login = 'contoso-owner' } }
                    'repos/contoso/app/pulls/9/commits' { return @(@{ sha = 'head999'; parents = @(@{ sha = 'base111' }) }) }
                    'repos/contoso/app/compare/base111...main' { return @{ status = 'ahead' } }
                    'repos/contoso/app/pulls/9/files' { return @(@{ filename = '.factory/settings.json'; status = 'added' }, @{ filename = 'old.txt'; status = 'removed' }) }
                    'repos/contoso/app/contents/.factory/settings.json' { if ($Query.ref -ne 'head999') { throw 'read at the wrong commit' }; return @{ content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{}')) } }
                    default { return @() }
                }
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.ghLogin | Should -Be 'contoso-owner'
            $t.openBootstrapPullRequest.author | Should -Be 'someone'
            $t.openBootstrapPullRequest.commitCount | Should -Be 1
            $t.openBootstrapPullRequest.parentInDefault | Should -BeTrue
            @($t.openBootstrapPullRequest.files).Count | Should -Be 2
            ($t.openBootstrapPullRequest.files | Where-Object path -eq '.factory/settings.json').text | Should -Be '{}'
            ($t.openBootstrapPullRequest.files | Where-Object path -eq 'old.txt').text | Should -BeNullOrEmpty
            $t.openBootstrapPullRequest.number | Should -Be 9
            $t.bootstrapBranchExists | Should -BeTrue
            Should -Invoke Invoke-SfGitHubRest -ParameterFilter { $Path -eq 'repos/contoso/app/pulls' -and $Query.head -eq 'contoso:factory/bootstrap' -and $Query.state -eq 'open' } -Times 1 -Exactly
        }
    }
}

Describe 'Get-SfCopilotCodingAgentState (to prove: how GitHub shows the agent)' {

    It 'answers <Expect> for <Case>' -ForEach @(
        @{ Case = 'Copilot in the assignees'; Logins = @('someone', 'Copilot'); Expect = 'found' }
        @{ Case = 'no Copilot'; Logins = @('someone'); Expect = 'not-found' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ l = $Logins; e = $Expect } {
            param($l, $e)
            Mock Invoke-SfGitHubRest { @($l | ForEach-Object { @{ login = $_ } }) }
            Get-SfCopilotCodingAgentState -Repository 'contoso/app' | Should -Be $e
            Should -Invoke Invoke-SfGitHubRest -ParameterFilter { $Path -eq 'repos/contoso/app/assignees' -and $Paginate } -Times 1 -Exactly
        }
    }

    It 'answers not-known when GitHub does not answer' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest { throw 'GitHub answered HTTP 502.' }
            Get-SfCopilotCodingAgentState -Repository 'contoso/app' | Should -Be 'not-known'
        }
    }
}

Describe 'Get-SfLocalTools' {

    It 'finds gh, claude and copilot on PATH, each alone' {
        InModuleScope SoftwareFactory {
            Mock Get-Command { if ($Name -in 'gh', 'copilot') { [pscustomobject]@{ Name = $Name } } }
            $t = Get-SfLocalTools
            $t.gh | Should -BeTrue
            $t.claudeCode | Should -BeFalse
            $t.copilotCli | Should -BeTrue
        }
    }
}

Describe 'New-SfGitHubLabel and New-SfBootstrapPullRequest: the writes' {

    It 'makes a label with one POST' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest { @{} }
            New-SfGitHubLabel -Repository 'contoso/app' -Label @{ name = 'factory:ready'; color = '1d76db'; description = 'd' }
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly -ParameterFilter { $Method -eq 'POST' -and $Path -eq 'repos/contoso/app/labels' -and $Body.name -eq 'factory:ready' -and $Body.color -eq '1d76db' }
        }
    }

    It 'makes one commit on a new branch from the head of the default branch, and opens one pull request' {
        InModuleScope SoftwareFactory {
            $script:calls = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-SfGitHubRest {
                $script:calls.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
                switch ($Path) {
                    'repos/contoso/app/git/ref/heads/main' { return @{ object = @{ sha = 'base111' } } }
                    'repos/contoso/app/git/commits/base111' { return @{ tree = @{ sha = 'tree111' } } }
                    'repos/contoso/app/git/trees' { return @{ sha = 'tree222' } }
                    'repos/contoso/app/git/commits' { return @{ sha = 'commit222' } }
                    'repos/contoso/app/git/refs' { return @{ ref = 'refs/heads/factory/bootstrap' } }
                    'repos/contoso/app/pulls' { return @{ number = 5; html_url = 'https://example.com/pull/5' } }
                }
            }
            $files = @([pscustomobject]@{ path = '.factory/settings.json'; text = '{}'; change = 'add' })
            $pr = New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -Branch 'factory/bootstrap' -Files $files -Title 'T' -Body 'B'
            $pr.number | Should -Be 5
            @($script:calls | ForEach-Object { "$($_.Method) $($_.Path)" }) | Should -Be @(
                'GET repos/contoso/app/git/ref/heads/main'
                'GET repos/contoso/app/git/commits/base111'
                'POST repos/contoso/app/git/trees'
                'POST repos/contoso/app/git/commits'
                'POST repos/contoso/app/git/refs'
                'POST repos/contoso/app/pulls')
            $tree = $script:calls[2].Body
            $tree.base_tree | Should -Be 'tree111'
            $tree.tree[0].path | Should -Be '.factory/settings.json'
            $tree.tree[0].content | Should -Be '{}'
            $tree.tree[0].mode | Should -Be '100644'
            $script:calls[3].Body.parents | Should -Be @('base111')
            $script:calls[3].Body.tree | Should -Be 'tree222'
            $script:calls[4].Body.ref | Should -Be 'refs/heads/factory/bootstrap'
            $script:calls[4].Body.sha | Should -Be 'commit222'
            $script:calls[5].Body.head | Should -Be 'factory/bootstrap'
            $script:calls[5].Body.base | Should -Be 'main'
        }
    }

    It 'says how far it got when the call to <Fail> fails' -ForEach @(
        @{ Fail = 'repos/contoso/app/git/trees'; Step = 'write the files'; Kind = 'write'; Branch = $false }
        @{ Fail = 'repos/contoso/app/git/ref/heads/main'; Step = 'read the head of main'; Kind = 'read'; Branch = $false }
        @{ Fail = 'repos/contoso/app/git/refs'; Step = 'make the branch factory/bootstrap'; Kind = 'write'; Branch = $false }
        @{ Fail = 'repos/contoso/app/pulls'; Step = 'open the pull request'; Kind = 'write'; Branch = $true }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ fail = $Fail; step = $Step; kind = $Kind; br = $Branch } {
            param($fail, $step, $kind, $br)
            $script:failAt = $fail
            Mock Invoke-SfGitHubRest {
                if ($Path -eq $script:failAt) { throw "GitHub answered HTTP 422 for $Method $Path." }
                switch ($Path) {
                    'repos/contoso/app/git/ref/heads/main' { return @{ object = @{ sha = 'base111' } } }
                    'repos/contoso/app/git/commits/base111' { return @{ tree = @{ sha = 'tree111' } } }
                    'repos/contoso/app/git/trees' { return @{ sha = 'tree222' } }
                    'repos/contoso/app/git/commits' { return @{ sha = 'commit222' } }
                    default { return @{} }
                }
            }
            $progress = @{}
            { New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -Branch 'factory/bootstrap' -Files @([pscustomobject]@{ path = 'a'; text = 'b' }) -Title 'T' -Body 'B' -Progress $progress } | Should -Throw '*422*'
            $progress.Step | Should -Be $step
            $progress.Kind | Should -Be $kind
            $progress.BranchMade | Should -Be $br
            $progress.PullRequestMade | Should -BeFalse
        }
    }
    It 'refuses to write to the default branch: <Branch>' -ForEach @(@{ Branch = 'main' }, @{ Branch = 'refs/heads/main' }, @{ Branch = '' }) {
        InModuleScope SoftwareFactory -Parameters @{ b = $Branch } {
            param($b)
            Mock Invoke-SfGitHubRest { @{} }
            { New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -Branch $b -Files @([pscustomobject]@{ path = 'a'; text = 'b' }) -Title 'T' -Body 'B' } | Should -Throw
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly
        }
    }
}

Describe 'Invoke-SfBootstrap: the run' {
    BeforeAll {
        $script:newTarget = @{
            repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# App`n" }
            labels = @(); issues = @(); openBootstrapPullRequest = $null; bootstrapBranchExists = $false; ghLogin = 'contoso-owner'
        }
    }

    BeforeEach {
        $target = $script:newTarget
        InModuleScope SoftwareFactory -Parameters @{ t = $target } {
            param($t)
            $script:runTarget = $t
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $false } }
            Mock Read-SfBootstrapTarget { $script:runTarget }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock New-SfGitHubLabel { }
            Mock New-SfBootstrapPullRequest { [pscustomobject]@{ number = 5; url = 'https://example.com/pull/5' } }
        }
    }

    It 'with -PlanOnly, plans and writes nothing' {
        InModuleScope SoftwareFactory {
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer' -PlanOnly
            $r.Plan.Stop | Should -BeFalse
            @($r.Plan.Labels).Count | Should -BeGreaterThan 0
            $r.Applied | Should -BeFalse
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
            ($r.Report -join "`n") | Should -Match 'did not make'
        }
    }

    It 'makes each missing label and opens ONE pull request from factory/bootstrap to the default branch' {
        InModuleScope SoftwareFactory {
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Applied | Should -BeTrue
            Should -Invoke New-SfGitHubLabel -Times @($r.Plan.Labels).Count -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 1 -Exactly -ParameterFilter { $Branch -eq 'factory/bootstrap' -and $Base -eq 'main' -and $Repository -eq 'contoso/app' -and @($Files).Count -eq @($r.Plan.Files).Count }
            $r.PullRequestUrl | Should -Be 'https://example.com/pull/5'
            ($r.Report -join "`n") | Should -Match 'https://example.com/pull/5'
        }
    }

    It 'writes nothing when the plan stops' {
        InModuleScope SoftwareFactory {
            $r = Invoke-SfBootstrap -Repository 'contoso/app'
            $r.Plan.Stop | Should -BeTrue
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
        }
    }

    It 'writes nothing for a stopped plan, even one that still lists labels and a pull request' {
        InModuleScope SoftwareFactory {
            Mock New-SfBootstrapPlan {
                [pscustomobject]@{
                    Repository = 'contoso/app'; Stop = $true; StopReasons = @('A reason.'); Labels = @(@{ name = 'factory:ready'; color = '1d76db'; description = 'd' })
                    Files = @([pscustomobject]@{ path = 'a'; text = 'b'; change = 'add' }); CiResult = $null; Import = @()
                    PullRequest = [pscustomobject]@{ branch = 'factory/bootstrap'; base = 'main'; title = 'T'; body = 'B' }; YourActions = @(); Notes = @(); RoleCheck = $null
                }
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app'
            $r.Applied | Should -BeFalse
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
        }
    }

    It 'reads nothing when gh is missing' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $false; claudeCode = $true; copilotCli = $false } }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Plan.Stop | Should -BeTrue
            Should -Invoke Read-SfBootstrapTarget -Times 0 -Exactly
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
        }
    }

    It 'stops with Not known when the read fails, and writes nothing' {
        InModuleScope SoftwareFactory {
            Mock Read-SfBootstrapTarget { throw 'GitHub answered HTTP 502 for GET.' }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Plan.Stop | Should -BeTrue
            ($r.Plan.StopReasons -join ' ') | Should -Match 'Not known'
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
        }
    }

    It 'opens no pull request when a label write fails, and says what failed' {
        InModuleScope SoftwareFactory {
            Mock New-SfGitHubLabel { throw 'GitHub answered HTTP 403 for POST.' }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Error | Should -Match '403'
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
            ($r.Report -join "`n") | Should -Match '403'
        }
    }

    It 'after the labels, when the pull request POST fails, counts what it made and says the branch is there' {
        InModuleScope SoftwareFactory {
            Mock New-SfBootstrapPullRequest {
                $Progress['Step'] = 'open the pull request'; $Progress['Kind'] = 'write'; $Progress['BranchMade'] = $true; $Progress['PullRequestMade'] = $false
                throw 'GitHub answered HTTP 422 for POST repos/contoso/app/pulls.'
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Applied | Should -BeFalse
            $count = @($r.Plan.Labels).Count
            $count | Should -BeGreaterThan 0
            @($r.Made.Labels).Count | Should -Be $count
            $r.Made.BranchMade | Should -BeTrue
            $text = $r.Report -join "`n"
            $text | Should -Match 'GitHub refused a write at this step: open the pull request'
            $text | Should -Match "It made $count of $count labels"
            $text | Should -Match 'It made the branch factory/bootstrap'
            $text | Should -Not -Match 'It made nothing'
            $text | Should -Not -Match 'did not make'
        }
    }

    It 'when the branch write fails, says the branch may now be there' {
        InModuleScope SoftwareFactory {
            Mock New-SfBootstrapPullRequest {
                $Progress['Step'] = 'make the branch factory/bootstrap'; $Progress['Kind'] = 'write'; $Progress['BranchMade'] = $false
                throw 'GitHub did not answer POST repos/contoso/app/git/refs: timeout'
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            ($r.Report -join "`n") | Should -Match 'The branch factory/bootstrap may now be in contoso/app'
        }
    }

    It 'when a read inside the pull request step fails, says it was a read and that no branch was made' {
        InModuleScope SoftwareFactory {
            Mock New-SfBootstrapPullRequest {
                $Progress['Step'] = 'read the head of main'; $Progress['Kind'] = 'read'; $Progress['BranchMade'] = $false
                throw 'GitHub answered HTTP 502 for GET.'
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $text = $r.Report -join "`n"
            $text | Should -Match 'A read from GitHub failed at this step: read the head of main'
            $text | Should -Match 'It made no branch and opened no pull request'
        }
    }

    It 'when the second label write fails, counts one label made' {
        InModuleScope SoftwareFactory {
            $script:labelCalls = 0
            Mock New-SfGitHubLabel { $script:labelCalls++; if ($script:labelCalls -eq 2) { throw 'GitHub answered HTTP 403 for POST.' } }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            @($r.Made.Labels).Count | Should -Be 1
            $text = $r.Report -join "`n"
            $text | Should -Match "It made 1 of $(@($r.Plan.Labels).Count) labels"
            $text | Should -Match ('at this step: make the label ' + [regex]::Escape($r.Plan.Labels[1].name))
            $text | Should -Match 'It made no branch'
        }
    }
    It 'writes nothing on a second run against a target that has everything' {
        InModuleScope SoftwareFactory {
            $first = New-SfBootstrapPlan -Target $script:runTarget -Tools @{ gh = $true; claudeCode = $true; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ acceptUnproven = @('routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') }
            $files = @{}; foreach ($k in $script:runTarget.files.Keys) { $files[$k] = $script:runTarget.files[$k] }
            foreach ($f in $first.Files) { $files[$f.path] = $f.text }
            $script:runTarget = @{
                repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @($files.Keys); files = $files
                labels = @($first.Labels | ForEach-Object name); issues = @(); openBootstrapPullRequest = $null; bootstrapBranchExists = $false
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app'
            $r.Plan.Stop | Should -BeFalse
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
        }
    }
}

Describe 'tools/Install-SfFactory.ps1' {
    BeforeAll {
        $script:toolPath = Join-Path $script:repoRoot 'tools/Install-SfFactory.ps1'
        $script:ast = [System.Management.Automation.Language.Parser]::ParseFile($script:toolPath, [ref]$null, [ref]$null)
        $script:commands = @($script:ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
    }

    It 'runs the bootstrap through the module' {
        $script:commands | Should -Contain 'Invoke-SfBootstrap'
    }

    It 'waits for no keyboard and calls no external command itself (hard rules 2 and 6)' {
        $script:commands.Count | Should -BeGreaterThan 2
        foreach ($c in $script:commands) { $c | Should -Not -BeIn @('Read-Host', 'gh', 'git', 'az', 'Invoke-RestMethod', 'Invoke-WebRequest', 'curl') }
    }

    It 'takes -Repository, -AcceptUnproven and -PlanOnly' {
        $params = @($script:ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
        @($params | Sort-Object) | Should -Be @('AcceptUnproven', 'PlanOnly', 'Repository', 'Tools')
    }
}
