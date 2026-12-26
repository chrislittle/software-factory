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
        $script:headId = 'b' * 40
        $script:treeId = '7' * 40
        $script:answers = @{
            'repos/contoso/app'                                        = @{ full_name = 'contoso/app'; default_branch = 'main' }
            'repos/contoso/app/git/ref/heads/main'                     = @{ object = @{ sha = $script:headId } }
            "repos/contoso/app/git/commits/$($script:headId)"          = @{ tree = @{ sha = $script:treeId } }
            "repos/contoso/app/git/trees/$($script:treeId)"            = @{ truncated = $false; tree = @(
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
                if ($Path -like 'repos/contoso/app/git/ref/heads/factory/bootstrap*') { throw 'GitHub answered HTTP 404 for GET.' }
                if (-not $ans.ContainsKey($Path)) { throw "The test has no answer for $Path." }
                $ans[$Path]
            }
            Read-SfBootstrapTarget -Repository 'contoso/app'
        }
        $target.defaultBranch | Should -Be 'main'
        $target.headCommit | Should -BeExactly $script:headId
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
        @($target.bootstrapBranches).Count | Should -Be 0
        $target.ghLogin | Should -Be 'contoso-owner'
    }

    It 'reads every page of the labels, the issues and the pull requests' {
        $answers = $script:answers
        InModuleScope SoftwareFactory -Parameters @{ ans = $answers } {
            param($ans)
            Mock Invoke-SfGitHubRest { if ($Path -like '*/git/ref/heads/factory/*') { throw 'GitHub answered HTTP 404.' }; $ans[$Path] }
            $null = Read-SfBootstrapTarget -Repository 'contoso/app'
            foreach ($p in 'repos/contoso/app/labels', 'repos/contoso/app/issues', 'repos/contoso/app/pulls') {
                Should -Invoke Invoke-SfGitHubRest -ParameterFilter { $Path -eq $p -and $Paginate } -Times 1 -Exactly
            }
        }
    }

    It 'reads the parent of the one commit as outside the default branch when <Case>' -ForEach @(
        @{ Case = 'the compare says diverged'; Commits = @(@{ sha = 'a' * 40; parents = @(@{ sha = 'p1' }) }); Status = 'diverged' }
        @{ Case = 'there are two commits'; Commits = @(@{ sha = 'd' * 40; parents = @(@{ sha = 'p1' }) }, @{ sha = 'a' * 40; parents = @(@{ sha = 'd' * 40 }) }); Status = 'ahead' }
        @{ Case = 'there are two commits, the head first'; Commits = @(@{ sha = 'a' * 40; parents = @(@{ sha = 'd' * 40 }) }, @{ sha = 'd' * 40; parents = @(@{ sha = 'p1' }) }); Status = 'ahead' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ c = $Commits; s = $Status } {
            param($c, $s)
            $script:cm = $c; $script:st = $s
            Mock Invoke-SfGitHubRest {
                switch -Wildcard ($Path) {
                    'repos/contoso/app' { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                    '*/git/ref/heads/main' { return @{ object = @{ sha = 'b' * 40 } } }
                    '*/git/commits/*' { return @{ tree = @{ sha = '7' * 40 } } }
                    '*/git/trees/*' { return @{ truncated = $false; tree = @() } }
                    '*/git/ref/heads/factory/bootstrap-*' { throw 'GitHub answered HTTP 404 for GET.' }
                    '*/git/ref/heads/factory/bootstrap' { return @{ object = @{ sha = 'h' } } }
                    'repos/contoso/app/pulls' { return @(@{ number = 9; html_url = 'u'; user = @{ login = 'contoso-owner' }; head = @{ sha = 'a' * 40; repo = @{ full_name = 'contoso/app' } } }) }
                    'user' { return @{ login = 'contoso-owner' } }
                    'repos/contoso/app/pulls/9/commits' { return $script:cm }
                    'repos/contoso/app/compare/*' { return @{ status = $script:st } }
                    default { return @() }
                }
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.openBootstrapPullRequest.parentInDefault | Should -BeFalse
            $t.openBootstrapPullRequest.commitCount | Should -Be @($c).Count
            if (@($c).Count -ne 1) { $t.openBootstrapPullRequest.headCommit | Should -BeNullOrEmpty }
        }
    }
    # SF-BOOTSTRAP-1 measured HTTP 409 for the tree of a repository with no
    # commit. What the head read answers there is not measured, so the tree
    # decides (SF-BOOTSTRAP-BASE-RACE-1).
    It 'says the target has no commit when the head read answers <_> and the tree answers 409' -ForEach @('HTTP 404', 'HTTP 409') {
        InModuleScope SoftwareFactory -Parameters @{ said = $_ } {
            param($said)
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { throw "GitHub answered $said for GET $Path." }
                if ($Path -like '*/git/trees/main') { throw "GitHub answered HTTP 409 for GET $Path." }
                @()
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.hasCommits | Should -BeFalse
            $t.headCommit | Should -BeNullOrEmpty
        }
    }

    It 'throws the failed head read, and never says "no commit", when <Case>' -ForEach @(
        @{ Case = 'the head read answers 404 and the tree is there'; Head = 'HTTP 404'; Tree = $null }
        @{ Case = 'the head read answers 409 and the tree is there'; Head = 'HTTP 409'; Tree = $null }
        @{ Case = 'the head read answers 404 and the tree read answers 502'; Head = 'HTTP 404'; Tree = 'HTTP 502' }
        @{ Case = 'the head read answers 502, whatever the tree says'; Head = 'HTTP 502'; Tree = 'HTTP 409' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ h = $Head; tr = $Tree } {
            param($h, $tr)
            $script:headSaid = $h; $script:treeSaid = $tr
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { throw "GitHub answered $script:headSaid for GET $Path." }
                if ($Path -like '*/git/trees/*') { if ($script:treeSaid) { throw "GitHub answered $script:treeSaid for GET $Path." }; return @{ truncated = $false; tree = @() } }
                @()
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw "*$h*"
        }
    }

    It 'reads the head once, and the tree and every file text at that commit' {
        $answers = $script:answers
        InModuleScope SoftwareFactory -Parameters @{ ans = $answers; h = $script:headId } {
            param($ans, $h)
            $script:refs = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-SfGitHubRest {
                if ($Path -like 'repos/contoso/app/git/ref/heads/factory/bootstrap*') { throw 'GitHub answered HTTP 404 for GET.' }
                if (-not $ans.ContainsKey($Path)) { throw "The test has no answer for $Path." }
                if ($Path -like '*/contents/*') { $script:refs.Add([string]$Query['ref']) }
                $ans[$Path]
            }
            $null = Read-SfBootstrapTarget -Repository 'contoso/app'
            $script:refs.Count | Should -Be 2
            @($script:refs | Select-Object -Unique) | Should -Be @($h)
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly -ParameterFilter { $Path -like '*/git/ref/heads/main' }
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly -ParameterFilter { $Path -like '*/git/trees/*' }
            # Without recursive, GitHub's list would leave out every file in a folder.
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly -ParameterFilter { $Path -like '*/git/trees/*' -and $Query['recursive'] -eq '1' }
        }
    }

    # A target with a commit and no file list is not an empty target: the plan
    # would add files that the target already has (review of
    # SF-BOOTSTRAP-BASE-RACE-1).
    It 'throws Not known when the commit is there and the file list is <Case>' -ForEach @(
        @{ Case = 'no answer'; Tree = $null }
        @{ Case = 'an answer with no field tree'; Tree = @{ truncated = $false } }
        @{ Case = 'a tree that is null'; Tree = @{ truncated = $false; tree = $null } }
        @{ Case = 'a tree that is text'; Tree = @{ truncated = $false; tree = 'README.md' } }
        @{ Case = 'a tree that is one object'; Tree = @{ truncated = $false; tree = @{ path = 'README.md'; type = 'blob' } } }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ tr = $Tree } {
            param($tr)
            $script:treeAnswer = $tr
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { return @{ object = @{ sha = 'b' * 40 } } }
                if ($Path -like '*/git/commits/*') { return @{ tree = @{ sha = '7' * 40 } } }
                if ($Path -like '*/git/trees/*') { return $script:treeAnswer }
                if ($Path -like '*/git/ref/heads/factory/bootstrap*') { throw 'GitHub answered HTTP 404 for GET.' }
                @()
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw '*Not known*file list*'
        }
    }

    It 'reads an empty file list as a commit with no files' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { return @{ object = @{ sha = 'b' * 40 } } }
                if ($Path -like '*/git/commits/*') { return @{ tree = @{ sha = '7' * 40 } } }
                if ($Path -like '*/git/trees/*') { return (ConvertFrom-Json '{"truncated": false, "tree": []}' -AsHashtable) }
                if ($Path -like '*/git/ref/heads/factory/bootstrap*') { throw 'GitHub answered HTTP 404 for GET.' }
                @()
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.hasCommits | Should -BeTrue
            $t.headCommit | Should -BeExactly ('b' * 40)
            @($t.paths).Count | Should -Be 0
        }
    }

    It 'throws Not known, and reads no file, when GitHub gives <Case>' -ForEach @(
        @{ Case = 'no answer for the head'; Ref = $null; Commit = @{ tree = @{ sha = '7' * 40 } } }
        @{ Case = 'no commit id for the head'; Ref = @{ object = @{} }; Commit = @{ tree = @{ sha = '7' * 40 } } }
        @{ Case = 'a short commit id for the head'; Ref = @{ object = @{ sha = 'abc1234' } }; Commit = @{ tree = @{ sha = '7' * 40 } } }
        @{ Case = 'no tree id for the commit'; Ref = @{ object = @{ sha = 'b' * 40 } }; Commit = @{ tree = @{} } }
        @{ Case = 'a tree id that is not an id'; Ref = @{ object = @{ sha = 'b' * 40 } }; Commit = @{ tree = @{ sha = 'main' } } }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ r = $Ref; c = $Commit } {
            param($r, $c)
            $script:refAnswer = $r; $script:commitAnswer = $c
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { return $script:refAnswer }
                if ($Path -like '*/git/commits/*') { return $script:commitAnswer }
                if ($Path -like '*/git/trees/*') { return @{ truncated = $false; tree = @() } }
                @()
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw '*Not known*'
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly -ParameterFilter { $Path -like '*/git/trees/*' }
        }
    }

    It 'throws, and never says "no commit", when the tree read answers <_>' -ForEach @('HTTP 404', 'HTTP 502') {
        InModuleScope SoftwareFactory -Parameters @{ said = $_ } {
            param($said)
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { return @{ object = @{ sha = 'b' * 40 } } }
                if ($Path -like '*/git/commits/*') { return @{ tree = @{ sha = '7' * 40 } } }
                if ($Path -like '*/git/trees/*') { throw "GitHub answered $said for GET $Path." }
                @()
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw "*$said*"
        }
    }
    It 'throws Not known when the tree is cut short' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { return @{ object = @{ sha = 'b' * 40 } } }
                if ($Path -like '*/git/commits/*') { return @{ tree = @{ sha = '7' * 40 } } }
                if ($Path -like '*/git/trees/*') { return @{ truncated = $true; tree = @() } }
                @()
            }
            { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw '*Not known*'
        }
    }

    It 'throws on any other failed read: a failed read is not an empty target' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -eq 'repos/contoso/app') { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                if ($Path -like '*/git/ref/heads/main') { return @{ object = @{ sha = 'b' * 40 } } }
                if ($Path -like '*/git/commits/*') { return @{ tree = @{ sha = '7' * 40 } } }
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
                    'repos/contoso/app' { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                    '*/git/ref/heads/main' { return @{ object = @{ sha = 'b' * 40 } } }
                    "*/git/commits/$('a' * 40)" { return @{ tree = @{ sha = '5' * 40 } } }
                    "*/git/commits/$('d' * 40)" { return @{ tree = @{ sha = '6' * 40 } } }
                    "*/git/trees/$('5' * 40)" { return @{ truncated = $false; tree = @(@{ path = '.factory'; mode = '040000'; type = 'tree'; sha = 't' }, @{ path = '.factory/settings.json'; mode = '100644'; type = 'blob'; sha = 's1' }, @{ path = 'same.txt'; mode = '100644'; type = 'blob'; sha = 's2' }) } }
                    "*/git/trees/$('6' * 40)" { return @{ truncated = $false; tree = @(@{ path = 'old.txt'; mode = '100644'; type = 'blob'; sha = 's3' }, @{ path = 'same.txt'; mode = '100644'; type = 'blob'; sha = 's2' }) } }
                    "*/git/commits/$('b' * 40)" { return @{ tree = @{ sha = '7' * 40 } } }
                    "*/git/trees/$('7' * 40)" { return @{ truncated = $false; tree = @() } }
                    '*/git/ref/heads/factory/bootstrap-*' { throw 'GitHub answered HTTP 404 for GET.' }
                    '*/git/ref/heads/factory/bootstrap' { return @{ object = @{ sha = 'abc' } } }
                    'repos/contoso/app/pulls' { return @(@{ number = 9; html_url = 'https://example.com/pull/9'; user = @{ login = 'someone' }; head = @{ sha = 'a' * 40; repo = @{ full_name = 'contoso/app' } } }) }
                    'user' { return @{ login = 'contoso-owner' } }
                    'repos/contoso/app/pulls/9/commits' { return @(@{ sha = 'a' * 40; parents = @(@{ sha = 'd' * 40 }) }) }
                    "repos/contoso/app/compare/$('d' * 40)...main" { return @{ status = 'ahead' } }
                    'repos/contoso/app/contents/.factory/settings.json' { if ($Query.ref -cne ('a' * 40)) { throw 'read at the wrong commit' }; return @{ content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{}')) } }
                    default { return @() }
                }
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.ghLogin | Should -Be 'contoso-owner'
            $t.openBootstrapPullRequest.author | Should -Be 'someone'
            $t.openBootstrapPullRequest.commitCount | Should -Be 1
            $t.openBootstrapPullRequest.headCommit | Should -BeExactly ('a' * 40)
            $t.openBootstrapPullRequest.parentInDefault | Should -BeTrue
            @($t.openBootstrapPullRequest.files).Count | Should -Be 2
            ($t.openBootstrapPullRequest.files | Where-Object path -eq '.factory/settings.json').text | Should -Be '{}'
            ($t.openBootstrapPullRequest.files | Where-Object path -eq 'old.txt').text | Should -BeNullOrEmpty
            $t.openBootstrapPullRequest.number | Should -Be 9
            @($t.bootstrapBranches | ForEach-Object { $_.name }) | Should -Be @('factory/bootstrap')
            $t.openBootstrapPullRequest.branch | Should -BeExactly 'factory/bootstrap'
            Should -Invoke Invoke-SfGitHubRest -ParameterFilter { $Path -eq 'repos/contoso/app/pulls' -and $Query.head -eq 'contoso:factory/bootstrap' -and $Query.state -eq 'open' } -Times 1 -Exactly
        }
    }
}

Describe 'the open pull request is read at one commit (SF-BOOTSTRAP-VOUCH-2)' {
    BeforeAll {
        function Read-SfPullFacts {
            <#
                The open pull request as the reader gives it. -Listed: the id
                of the one commit in the commit list. -New and -Old: the file
                trees of the head commit and of its parent. A read by the
                number of the pull request other than its commit list fails.
            #>
            param([string]$HeadId = ('a' * 40), [string]$Listed = ('a' * 40), [object[]]$New = @(), [object[]]$Old = @(), $Base = @{ ref = 'main' }, $NewCut = $false, $OldCut = $false)
            InModuleScope SoftwareFactory -Parameters @{ h = $HeadId; l = $Listed; n = $New; o = $Old; nc = $NewCut; oc = $OldCut; b = $Base } {
                param($h, $l, $n, $o, $nc, $oc, $b)
                $script:f = @{ head = $h; listed = $l; new = $n; old = $o; newCut = $nc; oldCut = $oc; base = $b }
                Mock Invoke-SfGitHubRest {
                    switch ($Path) {
                        'repos/contoso/app' { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                        'user' { return @{ login = 'contoso-owner' } }
                        'repos/contoso/app/git/ref/heads/main' { return @{ object = @{ sha = 'b' * 40 } } }
                        'repos/contoso/app/git/ref/heads/factory/bootstrap' { return @{} }
                        "repos/contoso/app/git/commits/$('b' * 40)" { return @{ tree = @{ sha = '7' * 40 } } }
                        "repos/contoso/app/git/trees/$('7' * 40)" { return @{ truncated = $false; tree = @() } }
                        'repos/contoso/app/labels' { return @() }
                        'repos/contoso/app/issues' { return @() }
                        'repos/contoso/app/pulls' { return @(@{ number = 9; html_url = 'https://example.com/pull/9'; user = @{ login = 'contoso-owner' }; head = @{ sha = $script:f.head; repo = @{ full_name = 'contoso/app' } }; base = $script:f.base }) }
                        'repos/contoso/app/pulls/9/commits' { return @(@{ sha = $script:f.listed; parents = @(@{ sha = 'd' * 40 }) }) }
                        "repos/contoso/app/compare/$('d' * 40)...main" { return @{ status = 'ahead' } }
                        "repos/contoso/app/git/commits/$('a' * 40)" { return @{ tree = @{ sha = '5' * 40 } } }
                        "repos/contoso/app/git/commits/$('d' * 40)" { return @{ tree = @{ sha = '6' * 40 } } }
                        "repos/contoso/app/git/trees/$('5' * 40)" { if ($Query['recursive'] -ne '1') { throw 'not recursive' }; return @{ truncated = $script:f.newCut; tree = $script:f.new } }
                        "repos/contoso/app/git/trees/$('6' * 40)" { return @{ truncated = $script:f.oldCut; tree = $script:f.old } }
                    }
                    if ($Path -like 'repos/contoso/app/contents/*' -and $Query['ref'] -ceq ('a' * 40)) { return @{ content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("text of $Path")) } }
                    if ($Path -like 'repos/contoso/app/git/ref/heads/factory/bootstrap-*') { throw 'GitHub answered HTTP 404 for GET.' }
                    throw "The test has no answer for $Path."
                }
                (Read-SfBootstrapTarget -Repository 'contoso/app').openBootstrapPullRequest
            }
        }
        function New-SfEntry { param([string]$Path, [string]$Sha = 's1', [string]$Mode = '100644', [string]$Type = 'blob') @{ path = $Path; mode = $Mode; type = $Type; sha = $Sha } }
    }

    It 'names the commit, and gives each added, changed and removed file, and no folder and no same file' {
        $open = Read-SfPullFacts -New @((New-SfEntry 'd' 't1' '040000' 'tree'), (New-SfEntry 'd/new.txt'), (New-SfEntry 'changed.txt' 's2'), (New-SfEntry 'same.txt')) -Old @((New-SfEntry 'changed.txt' 's1'), (New-SfEntry 'same.txt'), (New-SfEntry 'gone.txt'))
        $open.headCommit | Should -BeExactly ('a' * 40)
        @($open.files | ForEach-Object { "$($_.status) $($_.path)" } | Sort-Object) | Should -Be @('added d/new.txt', 'modified changed.txt', 'removed gone.txt')
        ($open.files | Where-Object path -eq 'd/new.txt').text | Should -BeExactly 'text of repos/contoso/app/contents/d/new.txt'
    }

    It 'a root file named <_> in both trees is no change, and one that the commit adds is a change' -ForEach @('Keys', 'Values', 'Count') {
        $name = $_
        $check = {
            param($open)
            InModuleScope SoftwareFactory -Parameters @{ o = $open } {
                param($o)
                Test-SfBootstrapPullRequestOwn -Open $o -Login 'contoso-owner' -DefaultBranch 'main' -Files @([pscustomobject]@{ path = 'x'; text = 'text of repos/contoso/app/contents/x'; change = 'add' })
            }
        }
        $same = & $check (Read-SfPullFacts -New @((New-SfEntry 'x'), (New-SfEntry $name)) -Old @(New-SfEntry $name))
        $same.Own | Should -BeTrue -Because ($same.Reasons -join ' ')
        $added = & $check (Read-SfPullFacts -New @((New-SfEntry 'x'), (New-SfEntry $name)))
        $added.Own | Should -BeFalse
        $added.Reasons | Should -Be @("It changes files the bootstrap did not plan: $name.")
        $gone = Read-SfPullFacts -New @(New-SfEntry 'x') -Old @((New-SfEntry 'y'), (New-SfEntry $name))
        @($gone.files | ForEach-Object { "$($_.status) $($_.path)" } | Sort-Object) | Should -Be @(@('added x', "removed $name", 'removed y') | Sort-Object)
    }

    It 'gives the branch it merges into, and an empty one when GitHub gives <Case>' -ForEach @(
        @{ Case = 'a branch'; Base = @{ ref = 'release' }; Want = 'release' }
        @{ Case = 'no base'; Base = $null; Want = '' }
        @{ Case = 'a base with no branch'; Base = @{}; Want = '' }
    ) {
        (Read-SfPullFacts -New @(New-SfEntry 'x') -Base $Base).base | Should -BeExactly $Want
    }

    It 'names no commit and no file when <Case>' -ForEach @(
        @{ Case = 'a push came between the pull request and its commit list'; HeadId = 'a' * 40; Listed = 'e' * 40 }
        @{ Case = 'the head is a short id'; HeadId = 'aaaaaaa'; Listed = 'aaaaaaa' }
        @{ Case = 'GitHub gave no head id'; HeadId = ''; Listed = '' }
    ) {
        $open = Read-SfPullFacts -HeadId $HeadId -Listed $Listed -New @(New-SfEntry 'x')
        $open.commitCount | Should -Be 1
        $open.headCommit | Should -BeNullOrEmpty
        $open.files | Should -BeNullOrEmpty
    }

    It 'says the files could not be read when the list of <Case> is not whole' -ForEach @(
        @{ Case = 'the head commit'; Cut = @{ NewCut = $true } }
        @{ Case = 'the parent'; Cut = @{ OldCut = $true } }
        @{ Case = 'the head commit, with no word from GitHub,'; Cut = @{ NewCut = $null } }
    ) {
        $open = Read-SfPullFacts -New @(New-SfEntry 'x') @Cut
        $null -eq $open.files | Should -BeTrue
        $open.headCommit | Should -BeExactly ('a' * 40)
    }

    It 'says the files could not be read when GitHub gives no file list for the <Which>' -ForEach @(@{ Which = 'head commit'; Id = '5' }, @{ Which = 'parent'; Id = '6' }) {
        InModuleScope SoftwareFactory -Parameters @{ i = $Id } {
            param($i)
            $script:noList = $i * 40
            Mock Invoke-SfGitHubRest {
                if ($Path -like "*/git/trees/$script:noList") { return @{ truncated = $false } }
                if ($Path -like '*/git/trees/*') { return @{ truncated = $false; tree = @() } }
                @{ tree = @{ sha = $(if ($Path -like "*/$('a' * 40)") { '5' * 40 } else { '6' * 40 }) } }
            }
            $null -eq (Read-SfBootstrapCommitChange -Repository 'contoso/app' -Commit ('a' * 40) -Parent ('d' * 40)) | Should -BeTrue
        }
    }

    It 'gives an empty list, not "could not be read", for a commit that changes nothing' {
        $open = Read-SfPullFacts -New @(New-SfEntry 'x') -Old @(New-SfEntry 'x')
        $null -eq $open.files | Should -BeFalse
        @($open.files).Count | Should -Be 0
    }

    It 'gives <Case>' -ForEach @(
        @{ Case = 'two files whose paths differ only in case'; New = @(@('A.txt', 's1', '100644', 'blob'), @('a.txt', 's1', '100644', 'blob')); Old = @(, @('a.txt', 's1', '100644', 'blob')); Want = @('added A.txt text') }
        @{ Case = 'a file whose mode alone changed, with no text'; New = @(, @('a.sh', 's1', '100755', 'blob')); Old = @(, @('a.sh', 's1', '100644', 'blob')); Want = @('modified a.sh ') }
        @{ Case = 'a symbolic link with no text'; New = @(, @('l', 's1', '120000', 'blob')); Old = @(); Want = @('added l ') }
        @{ Case = 'a submodule with no text'; New = @(, @('m', 's1', '160000', 'commit')); Old = @(); Want = @('added m ') }
    ) {
        $open = Read-SfPullFacts -New @($New | ForEach-Object { New-SfEntry @_ }) -Old @($Old | ForEach-Object { New-SfEntry @_ })
        @($open.files | ForEach-Object { "$($_.status) $($_.path) $(if ($_.text) { 'text' })" }) | Should -BeExactly $Want
    }
}

Describe 'Read-SfBootstrapFileText: a text that GitHub did not give is Not known, never empty' {

    It 'throws Not known for <Case>' -ForEach @(
        @{ Case = 'no answer'; Answer = $null }
        @{ Case = 'no field content'; Answer = @{ size = 3 } }
        @{ Case = 'a content that is null'; Answer = @{ size = 0; content = $null } }
        @{ Case = 'an empty content for a file that has a size'; Answer = @{ size = 2000000; content = '' } }
        @{ Case = 'an empty content with no size'; Answer = @{ content = '' } }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ a = $Answer } {
            param($a)
            $script:fileAnswer = $a
            Mock Invoke-SfGitHubRest { $script:fileAnswer }
            { Read-SfBootstrapFileText -Repository 'contoso/app' -Path 'docs/a.md' -Commit ('b' * 40) } | Should -Throw '*Not known*docs/a.md*'
        }
    }

    It 'gives an empty text for an empty file, and the text of any other file at the commit' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Query['ref'] -cne ('b' * 40)) { throw 'read at the wrong commit' }
                if ($Path -like '*/empty.md') { return @{ size = 0; content = '' } }
                @{ size = 3; content = "YW`nJj`n" }
            }
            Read-SfBootstrapFileText -Repository 'contoso/app' -Path 'docs/empty.md' -Commit ('b' * 40) | Should -BeExactly ''
            Read-SfBootstrapFileText -Repository 'contoso/app' -Path 'docs/my file.md' -Commit ('b' * 40) | Should -BeExactly 'abc'
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly -ParameterFilter { $Path -ceq 'repos/contoso/app/contents/docs/my%20file.md' }
        }
    }

    # The default branch: the run stops. The open pull request: $null, which
    # the plan refuses as not the bootstrap's own, and the rest of the target
    # is still read (re-check of SF-BOOTSTRAP-BASE-RACE-1). A failed read stops.
    It '<Case>: <Want>' -ForEach @(
        @{ Case = 'no text for a file of the default branch'; NoText = '.factory/settings.json'; Fail = $false; Want = 'stops' }
        @{ Case = 'no text for a file of the open pull request'; NoText = '.factory/work-types.json'; Fail = $false; Want = 'gives no text for that file only' }
        @{ Case = 'a failed read of a file of the open pull request'; NoText = '.factory/work-types.json'; Fail = $true; Want = 'stops' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ n = $NoText; f = $Fail; w = $Want } {
            param($n, $f, $w)
            $script:noText = $n
            $script:failRead = $f
            Mock Invoke-SfGitHubRest {
                switch -Wildcard ($Path) {
                    'repos/contoso/app' { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                    '*/git/ref/heads/main' { return @{ object = @{ sha = 'b' * 40 } } }
                    "*/git/commits/$('a' * 40)" { return @{ tree = @{ sha = '5' * 40 } } }
                    "*/git/trees/$('5' * 40)" { return @{ truncated = $false; tree = @(@{ path = '.factory/settings.json'; mode = '100644'; type = 'blob'; sha = 's1' }, @{ path = '.factory/work-types.json'; mode = '100644'; type = 'blob'; sha = 's2' }) } }
                    '*/git/commits/*' { return @{ tree = @{ sha = '7' * 40 } } }
                    '*/git/trees/*' { return @{ truncated = $false; tree = @(@{ path = '.factory/settings.json'; mode = '100644'; type = 'blob'; sha = 's1' }) } }
                    'repos/contoso/app/pulls' { return @(@{ number = 9; html_url = 'u'; user = @{ login = 'contoso-owner' }; head = @{ sha = 'a' * 40; repo = @{ full_name = 'contoso/app' } }; base = @{ ref = 'main' } }) }
                    'user' { return @{ login = 'contoso-owner' } }
                    '*/pulls/9/commits' { return @(@{ sha = 'a' * 40; parents = @(@{ sha = 'p1' }) }) }
                    '*/compare/*' { return @{ status = 'ahead' } }
                    '*/contents/*' { if ($Path.EndsWith($script:noText)) { if ($script:failRead) { throw "GitHub answered HTTP 502 for $Path." }; return @{ size = 5 } }; return @{ size = 2; content = 'e30=' } }
                    '*/git/ref/heads/factory/bootstrap-*' { throw 'GitHub answered HTTP 404 for GET.' }
                    '*/git/ref/heads/factory/bootstrap' { return @{ object = @{ sha = 'h' } } }
                    default { return @() }
                }
            }
            if ($w -eq 'stops') {
                { Read-SfBootstrapTarget -Repository 'contoso/app' } | Should -Throw "*$n*"
                return
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.files['.factory/settings.json'] | Should -BeExactly '{}'
            $file = @($t.openBootstrapPullRequest.files)[0]
            $file.path | Should -BeExactly $n
            $null -eq $file.text | Should -BeTrue
            # An empty planned text does not match a text that is not known.
            $own = Test-SfBootstrapPullRequestOwn -Open $t.openBootstrapPullRequest -Login 'contoso-owner' -DefaultBranch 'main' -Files @([pscustomobject]@{ path = $n; text = ''; change = 'add' })
            $own.Own | Should -BeFalse
            $own.Reasons | Should -Be @("The text of $n in it is not the text the bootstrap plans.")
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

    It 'makes one commit on a new branch from the commit the plan read, reads no newer head, and opens one pull request' {
        InModuleScope SoftwareFactory {
            $script:calls = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-SfGitHubRest {
                $script:calls.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
                switch ($Path) {
                    'repos/contoso/app/git/commits/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' { return @{ tree = @{ sha = '7777777777777777777777777777777777777777' } } }
                    'repos/contoso/app/git/trees' { return @{ sha = 'tree222' } }
                    'repos/contoso/app/git/commits' { return @{ sha = ('c' * 40) } }
                    'repos/contoso/app/git/refs' { return @{ ref = 'refs/heads/factory/bootstrap' } }
                    'repos/contoso/app/pulls' { return @{ number = 5; html_url = 'https://example.com/pull/5' } }
                }
            }
            $files = @([pscustomobject]@{ path = '.factory/settings.json'; text = '{}'; change = 'add' })
            $pr = New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch 'factory/bootstrap' -Files $files -Title 'T' -Body 'B'
            $pr.number | Should -Be 5
            $pr.commit | Should -BeExactly ('c' * 40)
            @($script:calls | ForEach-Object { "$($_.Method) $($_.Path)" }) | Should -Be @(
                'GET repos/contoso/app/git/commits/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
                'POST repos/contoso/app/git/trees'
                'POST repos/contoso/app/git/commits'
                'POST repos/contoso/app/git/refs'
                'POST repos/contoso/app/pulls')
            $tree = $script:calls[1].Body
            $tree.base_tree | Should -Be '7777777777777777777777777777777777777777'
            $tree.tree[0].path | Should -Be '.factory/settings.json'
            $tree.tree[0].content | Should -Be '{}'
            $tree.tree[0].mode | Should -Be '100644'
            $script:calls[2].Body.parents | Should -Be @('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')
            $script:calls[2].Body.tree | Should -Be 'tree222'
            $script:calls[3].Body.ref | Should -Be 'refs/heads/factory/bootstrap'
            $script:calls[3].Body.sha | Should -Be ('c' * 40)
            $script:calls[4].Body.head | Should -Be 'factory/bootstrap'
            $script:calls[4].Body.base | Should -Be 'main'
        }
    }

    It 'says how far it got when the call to <Fail> fails' -ForEach @(
        @{ Fail = 'repos/contoso/app/git/trees'; Step = 'write the files'; Kind = 'write'; Branch = $false }
        @{ Fail = 'repos/contoso/app/git/commits/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'; Step = 'read the commit bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb of main'; Kind = 'read'; Branch = $false }
        @{ Fail = 'repos/contoso/app/git/refs'; Step = 'make the branch factory/bootstrap'; Kind = 'write'; Branch = $false }
        @{ Fail = 'repos/contoso/app/pulls'; Step = 'open the pull request'; Kind = 'write'; Branch = $true }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ fail = $Fail; step = $Step; kind = $Kind; br = $Branch } {
            param($fail, $step, $kind, $br)
            $script:failAt = $fail
            Mock Invoke-SfGitHubRest {
                if ($Path -eq $script:failAt) { throw "GitHub answered HTTP 422 for $Method $Path." }
                switch ($Path) {
                    'repos/contoso/app/git/commits/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' { return @{ tree = @{ sha = '7777777777777777777777777777777777777777' } } }
                    'repos/contoso/app/git/trees' { return @{ sha = 'tree222' } }
                    'repos/contoso/app/git/commits' { return @{ sha = ('c' * 40) } }
                    default { return @{} }
                }
            }
            $progress = @{}
            { New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch 'factory/bootstrap' -Files @([pscustomobject]@{ path = 'a'; text = 'b' }) -Title 'T' -Body 'B' -Progress $progress } | Should -Throw '*422*'
            $progress.Step | Should -Be $step
            $progress.Kind | Should -Be $kind
            $progress.BranchMade | Should -Be $br
            $progress.PullRequestMade | Should -BeFalse
        }
    }

    It 'writes nothing, not even the control issue, when the commit the plan read is <Case>' -ForEach @(
        @{ Case = 'missing'; Commit = '' }
        @{ Case = 'a short id'; Commit = 'abc1234' }
        @{ Case = 'a branch name'; Commit = 'main' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ c = $Commit } {
            param($c)
            Mock Invoke-SfGitHubRest { @{ number = 1 } }
            $progress = @{}
            { New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit $c -Branch 'factory/bootstrap' -Files @([pscustomobject]@{ path = '.factory/settings.json'; text = '{}' }) -Title 'T' -Body 'B' -Progress $progress -ControlIssue @{ title = 'Factory control'; body = 'b' } } | Should -Throw '*Not known*'
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly
            $progress.Kind | Should -Be 'check'
            $progress.BranchMade | Should -BeFalse
        }
    }

    It 'when the commit to build on is not known, says a check failed, and not that a GitHub call failed' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest { throw 'no call' }
            $progress = @{}
            $said = ''
            try { $null = New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit '' -Branch 'factory/bootstrap' -Files @([pscustomobject]@{ path = 'a'; text = 'b' }) -Title 'T' -Body 'B' -Progress $progress }
            catch { $said = $_.Exception.Message }
            $plan = New-SfBootstrapStop -Repository 'contoso/app' -Reason 'x'
            $plan.Stop = $false
            $text = (ConvertTo-SfBootstrapReport -Plan $plan -Applied $false -Made @{ Error = $said; Step = $progress['Step']; Kind = $progress['Kind']; Labels = @() }) -join "`n"
            $text | Should -Match 'A check of the bootstrap failed at this step: check the plan before the pull request\.'
            $text | Should -Match 'The bootstrap said: Not known'
            $text | Should -Not -Match 'GitHub said|from GitHub failed|refused a write'
        }
    }

    It 'makes no tree when GitHub gives no tree id for the commit the plan read' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest { @{ sha = 'x' } }
            { New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch 'factory/bootstrap' -Files @([pscustomobject]@{ path = 'a'; text = 'b' }) -Title 'T' -Body 'B' } | Should -Throw '*Not known*'
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly -ParameterFilter { $Method -eq 'POST' }
        }
    }

    It 'makes no branch when GitHub gives no full id for the commit it made: <_>' -ForEach @('', 'c1c1c1c') {
        InModuleScope SoftwareFactory -Parameters @{ s = $_ } {
            param($s)
            $script:madeSha = $s
            Mock Invoke-SfGitHubRest { if ($Method -eq 'POST') { return @{ sha = $script:madeSha } }; @{ tree = @{ sha = '7' * 40 } } }
            $progress = @{}
            { New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch 'factory/bootstrap' -Files @([pscustomobject]@{ path = 'a'; text = 'b' }) -Title 'T' -Body 'B' -Progress $progress } | Should -Throw '*no commit id*'
            $progress.BranchMade | Should -BeFalse
            $progress.Kind | Should -Be 'check'
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly -ParameterFilter { $Path -like '*/git/refs' -or $Path -like '*/pulls' }
        }
    }

    It 'refuses to write to the default branch: <Branch>' -ForEach @(@{ Branch = 'main' }, @{ Branch = 'refs/heads/main' }, @{ Branch = '' }) {
        InModuleScope SoftwareFactory -Parameters @{ b = $Branch } {
            param($b)
            Mock Invoke-SfGitHubRest { @{} }
            { New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch $b -Files @([pscustomobject]@{ path = 'a'; text = 'b' }) -Title 'T' -Body 'B' } | Should -Throw
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly
        }
    }
}

Describe 'Invoke-SfBootstrap: the run' {
    BeforeAll {
        $script:newTarget = @{
            repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; headCommit = 'b' * 40; paths = @('README.md'); files = @{ 'README.md' = "# App`n" }
            labels = @(); issues = @(); openBootstrapPullRequest = $null; bootstrapBranches = @(); ghLogin = 'contoso-owner'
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
            Mock New-SfBootstrapPullRequest { [pscustomobject]@{ number = 5; url = 'https://example.com/pull/5'; commit = 'c' * 40 } }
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
            # SF-BOOTSTRAP-VOUCH-2: no commit is made, so none is named.
            @($r.Report | Where-Object { $_ -match 'Merge the bootstrap pull request\. Nothing starts until it is merged\.' }).Count | Should -Be 1
            ($r.Report -join "`n") | Should -Not -Match '[0-9a-f]{40}'
        }
    }

    It 'makes each missing label and opens ONE pull request from factory/bootstrap to the default branch' {
        InModuleScope SoftwareFactory {
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Applied | Should -BeTrue
            Should -Invoke New-SfGitHubLabel -Times @($r.Plan.Labels).Count -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 1 -Exactly -ParameterFilter { $Branch -eq 'factory/bootstrap' -and $Base -eq 'main' -and $BaseCommit -ceq ('b' * 40) -and $Repository -eq 'contoso/app' -and @($Files).Count -eq @($r.Plan.Files).Count }
            $r.PullRequestUrl | Should -Be 'https://example.com/pull/5'
            ($r.Report -join "`n") | Should -Match 'https://example.com/pull/5'
            # SF-BOOTSTRAP-VOUCH-2: the line names the commit this run made,
            # and the line with no commit is gone.
            $merge = @($r.Report | Where-Object { $_ -match 'Merge the bootstrap pull request' })
            $merge.Count | Should -Be 1
            $merge[0] | Should -Match "Merge the bootstrap pull request #5 only when GitHub shows the commit c{40} as its head\. The bootstrap made that commit\."
            $merge[0] | Should -Match 'gh pr view 5 --repo contoso/app --json headRefOid$'
        }
    }

    It 'prints no control character of an error from GitHub, and keeps the error on one line' {
        InModuleScope SoftwareFactory {
            Mock New-SfBootstrapPullRequest { throw "refused$([char]27)[2J`nIt opened the pull request." }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Report | Should -Contain 'GitHub said: refused[2J It opened the pull request.'
            @($r.Report | Where-Object { $_ -match '[\p{Cc}\p{Cf}]' }).Count | Should -Be 0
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
                $Progress['Step'] = 'read the commit bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb of main'; $Progress['Kind'] = 'read'; $Progress['BranchMade'] = $false
                throw 'GitHub answered HTTP 502 for GET.'
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $text = $r.Report -join "`n"
            $text | Should -Match 'A read from GitHub failed at this step: read the commit bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb of main'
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
            $files = [hashtable]::new([System.StringComparer]::Ordinal); foreach ($k in $script:runTarget.files.Keys) { $files[$k] = $script:runTarget.files[$k] }
            foreach ($f in $first.Files) { $files[$f.path] = $f.text }
            $script:runTarget = @{
                repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; headCommit = 'b' * 40; paths = @($files.Keys); files = $files
                labels = @($first.Labels | ForEach-Object name); issues = @(); openBootstrapPullRequest = $null; bootstrapBranches = @()
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app'
            $r.Plan.Stop | Should -BeFalse
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
        }
    }
}

Describe 'the default branch moves between the read and the write (SF-BOOTSTRAP-BASE-RACE-1)' {

    It 'the pull request is built on the commit the plan read, not on the push that came after it' {
        InModuleScope SoftwareFactory {
            # A fake GitHub with one moving branch: main is at the b commit
            # until the last read of the plan (the account gh runs as), and
            # at the e commit after it. The two commits have other trees.
            $script:mainHead = 'b' * 40
            $script:writes = @{}
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $false } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Get-SfBranchProtectionState { @{ State = 'not-protected'; Reason = $null } }
            Mock Invoke-SfGitHubRest {
                if ($Method -eq 'POST') {
                    $script:writes[$Path] = $Body
                    switch ($Path) {
                        'repos/contoso/app/issues' { return @{ number = 42 } }
                        'repos/contoso/app/git/trees' { return @{ sha = '9' * 40 } }
                        'repos/contoso/app/git/commits' { return @{ sha = 'c' * 40 } }
                        'repos/contoso/app/pulls' { return @{ number = 5; html_url = 'https://example.com/pull/5' } }
                    }
                    return @{}
                }
                switch ($Path) {
                    'repos/contoso/app' { return @{ full_name = 'contoso/app'; default_branch = 'main'; private = $false } }
                    'repos/contoso/app/git/ref/heads/main' { return @{ object = @{ sha = $script:mainHead } } }
                    "repos/contoso/app/git/commits/$('b' * 40)" { return @{ tree = @{ sha = '7' * 40 } } }
                    "repos/contoso/app/git/commits/$('e' * 40)" { return @{ tree = @{ sha = '8' * 40 } } }
                    "repos/contoso/app/git/trees/$('7' * 40)" { return @{ truncated = $false; tree = @(@{ path = 'README.md'; type = 'blob'; sha = 'r1' }) } }
                    # A read by the branch name gets the tree of its head now.
                    'repos/contoso/app/git/trees/main' { return @{ truncated = $false; tree = @(@{ path = 'README.md'; type = 'blob'; sha = 'r1' }) } }
                    'repos/contoso/app/labels' { return @() }
                    'repos/contoso/app/issues' { return @() }
                    'repos/contoso/app/pulls' { return @() }
                    'user' { $script:mainHead = 'e' * 40; return @{ login = 'contoso-owner' } }
                }
                if ($Path -like 'repos/contoso/app/git/ref/heads/factory/bootstrap*') { throw "GitHub answered HTTP 404 for GET $Path." }
                throw "The test has no answer for $Path."
            }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Error | Should -BeNullOrEmpty
            $r.Applied | Should -BeTrue
            # The branch did move, so this test can disagree.
            $script:mainHead | Should -BeExactly ('e' * 40)
            $script:writes['repos/contoso/app/git/trees'].base_tree | Should -BeExactly ('7' * 40)
            $script:writes['repos/contoso/app/git/commits'].parents | Should -Be @('b' * 40)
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
