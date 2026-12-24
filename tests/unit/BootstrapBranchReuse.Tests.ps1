#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-BOOTSTRAP-BRANCH-REUSE-1: the branch of a merged bootstrap run can stay
# in the target. A later run then opens its pull request from the next free
# name, and moves and deletes nothing. A branch whose commit the default
# branch does not have, or is not known to have, still stops the pull request.
# Every GitHub call is mocked at Invoke-SfGitHubRest.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:mainId = 'b' * 40
    $script:accepts = 'routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'

    function New-SfFakeGitHub {
        <#
            A small GitHub with state. Refs: branch -> commit id. Pulls: open
            pull requests. Compare: branch head -> the answer for its compare
            with the head of main, or a text to throw. A path that the fake
            does not know throws, so a compare with another commit fails.
        #>
        param([hashtable]$Refs = @{}, [object[]]$Pulls = @(), [hashtable]$Compare = @{})
        $state = @{ refs = $Refs; pulls = [System.Collections.Generic.List[object]]::new(); compare = $Compare; calls = [System.Collections.Generic.List[string]]::new(); onRefs = $null; nextPull = 20; files = @(); controlIssue = $false; fullName = 'contoso/app' }
        foreach ($one in $Pulls) { $state.pulls.Add($one) }
        InModuleScope SoftwareFactory -Parameters @{ s = $state } {
            param($s)
            $script:gitHub = $s
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $false } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Get-SfBranchProtectionState { @{ State = 'not-protected'; Reason = $null } }
            Mock Invoke-SfGitHubRest {
                $g = $script:gitHub
                $g.calls.Add("$Method $Path")
                $at = $Path.Substring('repos/contoso/app'.Length * [int]$Path.StartsWith('repos/contoso/app'))
                if ($Method -eq 'POST') {
                    switch ($at) {
                        '/labels' { return @{} }
                        '/issues' { $g.controlIssue = $true; return @{ number = 42 } }
                        '/git/trees' { $g.files = @($Body.tree); return @{ sha = '9' * 40 } }
                        '/git/commits' { return @{ sha = 'c' * 40 } }
                        '/git/refs' {
                            if ($g.onRefs) { & $g.onRefs $g }
                            $name = $Body.ref -replace '^refs/heads/', ''
                            if ($g.refs.ContainsKey($name)) { throw 'GitHub answered HTTP 422 for POST.' }
                            $g.refs[$name] = $Body.sha
                            return @{ ref = $Body.ref }
                        }
                        '/pulls' {
                            $g.nextPull++
                            $g.pulls.Add(@{ number = $g.nextPull; branch = $Body.head; author = 'contoso-owner'; sha = $g.refs[$Body.head] })
                            return @{ number = $g.nextPull; html_url = "https://example.com/pull/$($g.nextPull)" }
                        }
                    }
                    throw "The test has no answer for POST $Path."
                }
                if ($Method -ne 'GET') { throw "The bootstrap sent $Method $Path." }
                switch ($Path) {
                    'user' { return @{ login = 'contoso-owner' } }
                    'repos/contoso/app' { return @{ full_name = $g.fullName; default_branch = 'main'; private = $false } }
                }
                switch ($at) {
                    '/git/ref/heads/main' { return @{ object = @{ sha = 'b' * 40 } } }
                    "/git/commits/$('b' * 40)" { return @{ tree = @{ sha = '7' * 40 } } }
                    "/git/trees/$('7' * 40)" { return @{ truncated = $false; tree = @(@{ path = 'README.md'; mode = '100644'; type = 'blob'; sha = 'r1' }) } }
                    '/labels' { return @() }
                    '/issues' { return @(if ($g.controlIssue) { @{ number = 42; title = 'Factory control'; html_url = 'u'; user = @{ login = 'contoso-owner' }; labels = @() } }) }
                    '/pulls' {
                        if ($Query['state'] -ne 'open' -or -not $Paginate) { throw 'The search must read every open pull request.' }
                        return @($g.pulls | Where-Object { "contoso:$($_.branch)" -ceq $Query['head'] } | ForEach-Object { @{ number = $_.number; html_url = 'u'; base = @{ ref = 'main' }; head = @{ sha = $_.sha; repo = $(if ($_.ContainsKey('repo')) { $_.repo } else { @{ full_name = 'contoso/app' } }) }; user = @{ login = $_.author } } })
                    }
                }
                # The commit that the bootstrap made, c, from the head of main.
                switch ($at) {
                    '/pulls/21/commits' { return @(@{ sha = 'c' * 40; parents = @(@{ sha = 'b' * 40 }) }) }
                    "/compare/$('b' * 40)...main" { return @{ status = 'identical' } }
                    "/git/commits/$('c' * 40)" { return @{ tree = @{ sha = '9' * 40 } } }
                    "/git/trees/$('9' * 40)" { return @{ truncated = $false; tree = @(@{ path = 'README.md'; mode = '100644'; type = 'blob'; sha = 'r1' }) + @($g.files | ForEach-Object { @{ path = $_.path; mode = $_.mode; type = 'blob'; sha = "new $($_.path)" } }) } }
                }
                if ($at.StartsWith('/contents/') -and $Query['ref'] -ceq ('c' * 40)) {
                    $file = @($g.files | Where-Object { "/contents/$($_.path)" -ceq [uri]::UnescapeDataString($at) })[0]
                    return @{ content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($file.content)) }
                }
                if ($at -cmatch '^/pulls/\d+/commits$') { return @(@{ sha = 'e' * 40; parents = @() }, @{ sha = 'f' * 40; parents = @() }) }
                if ($at -cmatch '^/git/ref/heads/(factory/.+)$') {
                    $name = $Matches[1]
                    if (-not $g.refs.ContainsKey($name)) { throw "GitHub answered HTTP 404 for GET $Path." }
                    if ($g.refs[$name] -is [string] -and $g.refs[$name].StartsWith('HTTP')) { throw "GitHub answered $($g.refs[$name]) for GET $Path." }
                    return @{ object = @{ sha = $g.refs[$name] } }
                }
                if ($at -cmatch "^/compare/([0-9a-f]{40})\.\.\.$('b' * 40)$" -and $g.compare.ContainsKey($Matches[1])) {
                    $said = $g.compare[$Matches[1]]
                    if ($said -is [string]) { throw "GitHub answered $said for GET $Path." }
                    return $said
                }
                throw "The test has no answer for $Path."
            }
        }
        $state
    }

    function New-SfCompare {
        <# GitHub's compare of a branch head (the base) with the head of main. #>
        param([string]$Status, $MergeBase)
        @{ status = $Status; merge_base_commit = @{ sha = $MergeBase } }
    }

    function Invoke-SfRun { param([switch]$PlanOnly) InModuleScope SoftwareFactory -Parameters @{ a = $script:accepts; po = [bool]$PlanOnly } { param($a, $po) Invoke-SfBootstrap -Repository 'contoso/app' -AcceptUnproven $a -PlanOnly:$po } }
    function Get-SfWrites { param($State, [string]$Path) @($State.calls | Where-Object { $_ -ceq "POST repos/contoso/app/$Path" }).Count }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the history of a bootstrap branch: every answer of the compare' {

    It '<Case>: <Want>' -ForEach @(
        @{ Case = 'main is ahead of the branch, from its commit'; Status = 'ahead'; Base = '1' * 40; Want = 'in-default' }
        @{ Case = 'main is at the commit of the branch'; Status = 'identical'; Base = '1' * 40; Want = 'in-default' }
        @{ Case = 'main is behind the branch'; Status = 'behind'; Base = '2' * 40; Want = 'not-in-default' }
        @{ Case = 'the two have parted'; Status = 'diverged'; Base = '2' * 40; Want = 'not-in-default' }
        @{ Case = 'ahead, with the merge base of another commit'; Status = 'ahead'; Base = '2' * 40; Want = 'not-known' }
        @{ Case = 'diverged, with the branch head as the merge base'; Status = 'diverged'; Base = '1' * 40; Want = 'not-known' }
        @{ Case = 'a status in another letter case'; Status = 'Ahead'; Base = '1' * 40; Want = 'not-known' }
        @{ Case = 'a status that is new'; Status = 'unrelated'; Base = '2' * 40; Want = 'not-known' }
        @{ Case = 'no status'; Status = ''; Base = '1' * 40; Want = 'not-known' }
        @{ Case = 'no merge base, ahead'; Status = 'ahead'; Base = $null; Want = 'not-known' }
        @{ Case = 'no merge base, diverged'; Status = 'diverged'; Base = $null; Want = 'not-known' }
        @{ Case = 'a short merge base, diverged'; Status = 'diverged'; Base = '2222222'; Want = 'not-known' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ c = (New-SfCompare $Status $Base) } { param($c) Get-SfBootstrapBranchHistory -BranchHead ('1' * 40) -Compare $c } | Should -BeExactly $Want
    }

    It 'is not known for an answer that is <Case>' -ForEach @(@{ Case = 'empty'; Answer = $null }, @{ Case = 'text'; Answer = 'ahead' }, @{ Case = 'a list'; Answer = @(1, 2) }) {
        InModuleScope SoftwareFactory -Parameters @{ c = $Answer } { param($c) Get-SfBootstrapBranchHistory -BranchHead ('1' * 40) -Compare $c } | Should -BeExactly 'not-known'
    }

    It 'is not known, and compares nothing, when the branch has <Case>' -ForEach @(@{ Case = 'no commit id'; Head = $null }, @{ Case = 'a short commit id'; Head = '1111111' }) {
        InModuleScope SoftwareFactory -Parameters @{ h = $Head } {
            param($h)
            Mock Invoke-SfGitHubRest { @{ status = 'ahead'; merge_base_commit = @{ sha = $h } } }
            (Read-SfBootstrapBranchHistory -Repository 'contoso/app' -BranchHead $h -DefaultHead ('b' * 40)).history | Should -BeExactly 'not-known'
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly
        }
    }

    It 'the rule itself does not take a branch head that is not a full commit id' {
        InModuleScope SoftwareFactory { Get-SfBootstrapBranchHistory -BranchHead '1111111' -Compare @{ status = 'diverged'; merge_base_commit = @{ sha = '2' * 40 } } } | Should -BeExactly 'not-known'
    }
}

Describe 'a second run after the first pull request is merged, with its branch still there' {

    It 'opens ONE pull request from factory/bootstrap-2, moves no branch, and says so' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = '1' * 40 } -Compare @{ ('1' * 40) = (New-SfCompare 'ahead' ('1' * 40)) }
        $r = Invoke-SfRun
        $r.Error | Should -BeNullOrEmpty
        $r.Applied | Should -BeTrue
        $g.pulls.Count | Should -Be 1
        $g.pulls[0].branch | Should -BeExactly 'factory/bootstrap-2'
        $g.refs['factory/bootstrap'] | Should -BeExactly ('1' * 40)
        $g.refs['factory/bootstrap-2'] | Should -BeExactly ('c' * 40)
        @($g.calls | Where-Object { $_ -notmatch '^(GET|POST) ' }).Count | Should -Be 0
        $text = $r.Report -join "`n"
        $text | Should -Match "The new pull request comes from the branch factory/bootstrap-2\. main has these commits: $('1' * 40) of factory/bootstrap\. Delete one of these branches only while GitHub shows that commit as its head\."
        $text | Should -Not -Match 'does not write over it'
    }

    It 'the run after that one finds the pull request of factory/bootstrap-2, and makes no second one' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = '1' * 40 } -Compare @{ ('1' * 40) = (New-SfCompare 'ahead' ('1' * 40)) }
        $null = Invoke-SfRun
        $again = Invoke-SfRun
        $again.Plan.StopReasons | Should -BeNullOrEmpty
        ($again.Report -join "`n") | Should -Match "Merge the bootstrap pull request #21 only when GitHub shows the commit $('c' * 40) as its head"
        $g.pulls.Count | Should -Be 1
        Get-SfWrites $g 'git/refs' | Should -Be 1
        # An open pull request needs no history.
        @($g.calls | Where-Object { $_ -match "/compare/$('1' * 40)" }).Count | Should -Be 1
    }

    It 'takes the first free name: with <Taken> there, it takes <Want>' -ForEach @(
        @{ Taken = @(); Want = 'factory/bootstrap' }
        @{ Taken = @('factory/bootstrap', 'factory/bootstrap-2'); Want = 'factory/bootstrap-3' }
        @{ Taken = @('factory/bootstrap-2'); Want = 'factory/bootstrap' }
        @{ Taken = @('factory/bootstrap') + @(2..8 | ForEach-Object { "factory/bootstrap-$_" }); Want = 'factory/bootstrap-9' }
    ) {
        $refs = @{}; foreach ($n in $Taken) { $refs[$n] = '1' * 40 }
        $null = New-SfFakeGitHub -Refs $refs -Compare @{ ('1' * 40) = (New-SfCompare 'identical' ('1' * 40)) }
        (Invoke-SfRun -PlanOnly).Plan.PullRequest.branch | Should -BeExactly $Want
    }

    It 'opens nothing when every name is there, and asks for the removal of the merged branches' {
        $refs = @{ 'factory/bootstrap' = '1' * 40 }; foreach ($n in 2..9) { $refs["factory/bootstrap-$n"] = '1' * 40 }
        $g = New-SfFakeGitHub -Refs $refs -Compare @{ ('1' * 40) = (New-SfCompare 'ahead' ('1' * 40)) }
        $r = Invoke-SfRun
        Get-SfWrites $g 'git/refs' | Should -Be 0
        Get-SfWrites $g 'pulls' | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'Every branch name of the bootstrap is in contoso/app, from factory/bootstrap to factory/bootstrap-9\. main has these commits: 1{40} of factory/bootstrap, .*1{40} of factory/bootstrap-9\. Delete one of these branches only while GitHub shows that commit as its head\. Then run'
    }
}

Describe 'a branch that main does not have still stops the pull request' {

    It '<Name>, <Status>: writes no file and names the commit' -ForEach @(
        @{ Name = 'factory/bootstrap'; Status = 'diverged' }
        @{ Name = 'factory/bootstrap'; Status = 'behind' }
        @{ Name = 'factory/bootstrap-2'; Status = 'diverged' }
        @{ Name = 'factory/bootstrap-9'; Status = 'diverged' }
    ) {
        # factory/bootstrap is merged when it is not the case itself.
        $refs = @{ 'factory/bootstrap' = '1' * 40 }; $refs[$Name] = '2' * 40
        $g = New-SfFakeGitHub -Refs $refs -Compare @{ ('1' * 40) = (New-SfCompare 'ahead' ('1' * 40)); ('2' * 40) = (New-SfCompare $Status ('3' * 40)) }
        $r = Invoke-SfRun
        foreach ($path in 'git/trees', 'git/commits', 'git/refs', 'pulls', 'issues') { Get-SfWrites $g $path | Should -Be 0 }
        $lines = @($r.Plan.YourActions | Where-Object { $_ -match 'with no open pull request' })
        $lines.Count | Should -Be 1
        $lines[0] | Should -BeExactly ("The branch $Name is in contoso/app, with no open pull request. main does not have its commit $('2' * 40). " +
            'A squash merge or a rebase merge of its pull request can leave the branch like this. ' +
            'If its pull request is not merged, look at the commit first. The commit can be lost when you delete the branch. ' +
            'Delete the branch, then run the bootstrap again. The bootstrap does not write over it.')
    }

    It 'names each branch that stops it' {
        $null = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = '2' * 40; 'factory/bootstrap-3' = '4' * 40 } -Compare @{ ('2' * 40) = (New-SfCompare 'diverged' ('3' * 40)); ('4' * 40) = (New-SfCompare 'diverged' ('3' * 40)) }
        @((Invoke-SfRun -PlanOnly).Plan.YourActions | Where-Object { $_ -match 'with no open pull request' }).Count | Should -Be 2
    }

    It 'says Not known, and opens nothing, when <Case>' -ForEach @(
        @{ Case = 'the history read fails'; Head = '2' * 40; Answer = 'HTTP 502'; Says = 'GitHub answered HTTP 502' }
        @{ Case = 'the history read finds nothing'; Head = '2' * 40; Answer = 'HTTP 404'; Says = 'GitHub answered HTTP 404' }
        @{ Case = 'the answer is odd'; Head = '2' * 40; Answer = @{ status = 'ahead' }; Says = 'GitHub gave an answer that the bootstrap cannot read' }
        @{ Case = 'the branch has no commit id'; Head = 'abc'; Answer = @{}; Says = 'GitHub gave no commit id for the branch' }
    ) {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = $Head } -Compare @{ ('2' * 40) = $Answer }
        $r = Invoke-SfRun
        Get-SfWrites $g 'git/refs' | Should -Be 0
        Get-SfWrites $g 'pulls' | Should -Be 0
        $line = @($r.Plan.YourActions | Where-Object { $_ -match '^Not known: the branch factory/bootstrap is in contoso/app' })
        $line.Count | Should -Be 1
        $line[0] | Should -Match ([regex]::Escape($Says))
        $line[0] | Should -Match 'It opens no pull request while this is not known'
    }

    It 'stops the whole run when the read of a branch name fails' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap-4' = 'HTTP 502' }
        $r = Invoke-SfRun
        $r.Plan.Stop | Should -BeTrue
        ($r.Report -join "`n") | Should -Match 'Not known: the bootstrap could not read contoso/app\. GitHub answered HTTP 502'
        @($g.calls | Where-Object { $_ -match '^POST' }).Count | Should -Be 0
    }
}

Describe 'an open pull request is found, whatever its branch, and never doubled' {

    It 'finds the one of factory/bootstrap-3 when the earlier branches are gone' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap-3' = 'f' * 40 } -Pulls @(@{ number = 8; branch = 'factory/bootstrap-3'; author = 'contoso-owner'; sha = 'f' * 40 })
        $r = Invoke-SfRun
        ($r.Report -join "`n") | Should -Match 'A pull request from factory/bootstrap-3 is open in contoso/app: #8\.'
        @($g.calls | Where-Object { $_ -match '^POST' }).Count | Should -Be 0
    }

    It 'finds the one of factory/bootstrap also when the read of that branch finds nothing' {
        $g = New-SfFakeGitHub -Pulls @(@{ number = 8; branch = 'factory/bootstrap'; author = 'contoso-owner'; sha = 'f' * 40 })
        $r = Invoke-SfRun
        ($r.Report -join "`n") | Should -Match 'A pull request from factory/bootstrap is open in contoso/app: #8\.'
        @($g.calls | Where-Object { $_ -match '^POST' }).Count | Should -Be 0
    }

    It 'stops when two are open, names both, and gives no merge line' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = 'f' * 40; 'factory/bootstrap-2' = 'e' * 40 } -Pulls @(
            @{ number = 8; branch = 'factory/bootstrap'; author = 'contoso-owner'; sha = 'f' * 40 }
            @{ number = 9; branch = 'factory/bootstrap-2'; author = 'someone-else'; sha = 'e' * 40 })
        $r = Invoke-SfRun
        $r.Plan.Stop | Should -BeTrue
        $text = $r.Report -join "`n"
        $text | Should -Match 'More than one bootstrap pull request is open in contoso/app: #8 from factory/bootstrap, #9 from factory/bootstrap-2\.'
        $text | Should -Not -Match 'Merge the bootstrap pull request'
        @($g.calls | Where-Object { $_ -match '^POST' }).Count | Should -Be 0
    }

    It 'when another run makes the same new branch first, opens no pull request, and the next run finds that branch' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = '1' * 40 } -Compare @{ ('1' * 40) = (New-SfCompare 'ahead' ('1' * 40)); ('d' * 40) = (New-SfCompare 'diverged' ('b' * 40)) }
        $g.onRefs = { param($state) $state.refs['factory/bootstrap-2'] = 'd' * 40 }
        $r = Invoke-SfRun
        $r.Applied | Should -BeFalse
        ($r.Report -join "`n") | Should -Match 'The branch factory/bootstrap-2 may now be in contoso/app'
        $g.pulls.Count | Should -Be 0
        $g.refs['factory/bootstrap-2'] | Should -BeExactly ('d' * 40)
        $g.onRefs = $null
        $next = Invoke-SfRun -PlanOnly
        $next.Plan.PullRequest | Should -BeNullOrEmpty
        ($next.Plan.YourActions -join "`n") | Should -Match 'The branch factory/bootstrap-2 is in contoso/app, with no open pull request'
    }

    It 'when a merged branch is deleted between the reads of two runs, two open, and the next run stops and names both' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = '1' * 40 } -Compare @{ ('1' * 40) = (New-SfCompare 'ahead' ('1' * 40)) }
        # Run B planned factory/bootstrap-2. Before its branch write, the
        # owner deletes the merged branch and run A runs from start to end.
        $g.onRefs = { param($state) $state.onRefs = $null; $state.refs.Remove('factory/bootstrap'); $null = & $state.otherRun }
        $g.otherRun = { Invoke-SfRun }
        (Invoke-SfRun).Applied | Should -BeTrue
        @($g.pulls | ForEach-Object { $_.branch }) | Should -Be @('factory/bootstrap', 'factory/bootstrap-2')
        $before = @($g.calls | Where-Object { $_ -match '^POST' }).Count
        $next = Invoke-SfRun
        $next.Plan.Stop | Should -BeTrue
        ($next.Report -join "`n") | Should -Match 'More than one bootstrap pull request is open in contoso/app: #21 from factory/bootstrap, #22 from factory/bootstrap-2\.'
        @($g.calls | Where-Object { $_ -match '^POST' }).Count | Should -Be $before
    }

    It 'a pull request from the same branch name of another repository of the owner does not count' {
        $null = New-SfFakeGitHub -Pulls @(@{ number = 8; branch = 'factory/bootstrap'; author = 'contoso-owner'; sha = 'f' * 40; repo = @{ full_name = 'contoso/app-fork' } })
        (Invoke-SfRun -PlanOnly).Plan.PullRequest.branch | Should -BeExactly 'factory/bootstrap'
    }

    It 'stops as Not known when GitHub gives <Case> for the pull request' -ForEach @(@{ Case = 'no head repository'; Repo = $null }, @{ Case = 'a head repository with no name'; Repo = @{ full_name = '' } }) {
        $g = New-SfFakeGitHub -Pulls @(@{ number = 8; branch = 'factory/bootstrap'; author = 'contoso-owner'; sha = 'f' * 40; repo = $Repo })
        $r = Invoke-SfRun
        $r.Plan.Stop | Should -BeTrue
        ($r.Report -join "`n") | Should -Match 'Not known: GitHub did not say which repository holds the branch factory/bootstrap of the pull request #8'
        @($g.calls | Where-Object { $_ -match '^POST' }).Count | Should -Be 0
    }

    # A renamed target: with the old name, its own open pull request did not
    # count, and the owner was told to delete its branch (re-check of round 1).
    It 'stops with <Want> when GitHub names the repository <Name>' -ForEach @(
        @{ Name = 'contoso/app-new'; Want = 'GitHub now gives contoso/app the name contoso/app-new\. Run this again with the name contoso/app-new' }
        @{ Name = ''; Want = 'Not known: GitHub gave no full name for contoso/app' }
    ) {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = 'f' * 40 } -Pulls @(@{ number = 8; branch = 'factory/bootstrap'; author = 'contoso-owner'; sha = 'f' * 40; repo = @{ full_name = 'contoso/app-new' } })
        $g.fullName = $Name
        $r = Invoke-SfRun
        $r.Plan.Stop | Should -BeTrue
        $report = $r.Report -join "`n"
        $report | Should -Match $Want
        $report | Should -Not -Match 'Delete the branch'
        @($g.calls | Where-Object { $_ -match '^POST' }).Count | Should -Be 0
    }

    It 'the letter case of the repository name does not matter' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = 'f' * 40 } -Pulls @(@{ number = 8; branch = 'factory/bootstrap'; author = 'contoso-owner'; sha = 'f' * 40; repo = @{ full_name = 'Contoso/App' } })
        $g.fullName = 'Contoso/App'
        $r = Invoke-SfRun -PlanOnly
        ($r.Report -join "`n") | Should -Match '#8'
        $r.Plan.PullRequest | Should -BeNullOrEmpty
    }

    It 'a pull request that opens between the two reads is found: the branches are read first' {
        $g = New-SfFakeGitHub -Refs @{ 'factory/bootstrap' = 'f' * 40 }
        $null = Invoke-SfRun -PlanOnly
        $lastRef = $g.calls.FindLastIndex([Predicate[string]] { param($c) $c -match '/git/ref/heads/factory/' })
        $firstPull = $g.calls.FindIndex([Predicate[string]] { param($c) $c -match '/pulls$' })
        $lastRef | Should -BeGreaterThan -1
        $firstPull | Should -BeGreaterThan $lastRef
    }
}

Describe 'the names' {
    It 'are one fixed list' {
        InModuleScope SoftwareFactory { Get-SfBootstrapBranchName } | Should -Be @('factory/bootstrap', 'factory/bootstrap-2', 'factory/bootstrap-3', 'factory/bootstrap-4', 'factory/bootstrap-5', 'factory/bootstrap-6', 'factory/bootstrap-7', 'factory/bootstrap-8', 'factory/bootstrap-9')
    }
}
