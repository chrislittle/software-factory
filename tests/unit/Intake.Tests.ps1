#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-INTAKE-1: intake makes one job ticket for each OPEN item file in the
# target's docs/backlog (design section 4, Intake; "How a job moves", step 2).
# SF-JOB-TICKET-ITEM-PATH-1: the job ticket's text names the item file path
# in the form Get-SfJobTicketItemPath reads.
#
# Every GitHub call goes through Invoke-SfGitHubRest, and these tests mock it
# with a model of GitHub: the folder docs/backlog, the item files, the issues
# (each with its author), the lock issue's comments, and writes that can be
# stopped (a kill: the write and every call after it fail), lost (GitHub made
# the issue and the answer never came) or answered with the labels dropped
# (GitHub's page: labels are silently dropped for a user with no push access).
#
# What is proven: one job ticket for each OPEN item file with none, from the
# first run and from every run after it, after a stop at each write, and with
# a second coordinator run that holds the lock; a failed read makes nothing.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:repo = 'contoso/target'
    $script:coordinator = @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }

    function New-SfIntakeItemText {
        param([string]$Id, [string]$State = 'OPEN.', [string]$Sentence = 'a plain sentence')
        "# ${Id}: $Sentence`n`n**$State** Filed 2026-12-16. Kind: code.`n`n## What it must prove`n`n- A test.`n"
    }

    function New-SfIntakeFake {
        <# A model of one target repository on GitHub, for intake. Issue 1 is the lock issue. #>
        $gh = @{
            folder     = [System.Collections.Generic.List[string]]::new()
            files      = @{}
            issues     = [System.Collections.Generic.List[object]]::new()
            lock       = [System.Collections.Generic.List[object]]::new()
            nextNumber = [long]100
            nextId     = [long]9000
            clock      = [DateTimeOffset]::new(2026, 12, 16, 10, 0, 0, [TimeSpan]::Zero)
            writes     = 0
            killAt     = 0
            loseAt     = 0
            dead       = $false
            dropLabels = $false
            failOn     = $null
            calls      = [System.Collections.Generic.List[string]]::new()
            posts      = [System.Collections.Generic.List[object]]::new()
            # A loop that does not stop fails the test in seconds.
            callLimit  = 2000
            onClaim    = $null
            poster     = @{ login = 'contoso-owner'; app = 'claude' }
        }
        $gh.folder.Add('README.md')
        $gh.files['docs/backlog/README.md'] = "# The backlog`n"
        $gh
    }
    function Add-SfIntakeItem {
        param($Gh, [string]$Id, [string]$State = 'OPEN.', [string]$Name = '')
        if (-not $Name) { $Name = $Id.ToLowerInvariant() + '-a-slug.md' }
        $Gh.folder.Add($Name)
        $Gh.files["docs/backlog/$Name"] = New-SfIntakeItemText -Id $Id -State $State
        "docs/backlog/$Name"
    }
    function Add-SfIntakeIssue {
        param($Gh, [string]$Title, [string]$Body, [string[]]$Labels = @(), [string]$Login = 'contoso-owner', [AllowNull()][object]$App = $null, [string]$State = 'open', [switch]$PullRequest)
        $Gh.nextNumber++
        $i = [ordered]@{
            number = $Gh.nextNumber; title = $Title; body = $Body; state = $State
            labels = [System.Collections.Generic.List[string]]::new()
            user = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            pull = [bool]$PullRequest
        }
        foreach ($l in $Labels) { $i.labels.Add($l) }
        $Gh.issues.Add($i)
        $i
    }
    function ConvertTo-SfIntakeFakeIssue {
        param($Issue)
        $doc = [ordered]@{
            number = $Issue.number; title = $Issue.title; body = $Issue.body; state = $Issue.state
            labels = @($Issue.labels | ForEach-Object { [ordered]@{ name = $_ } })
            user = $Issue.user; performed_via_github_app = $Issue.performed_via_github_app
        }
        if ($Issue.pull) { $doc['pull_request'] = [ordered]@{ url = 'https://api.github.com/repos/contoso/target/pulls/' + $Issue.number } }
        $doc
    }
    function Add-SfIntakeLockComment {
        param($Gh, [string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][object]$App = 'claude')
        $Gh.nextId++
        $c = [ordered]@{
            id = $Gh.nextId; body = $Body; user = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            created_at = $Gh.clock.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
        $Gh.lock.Add($c)
        $c
    }

    function Invoke-SfIntakeFakeRest {
        param($Gh, [string]$Method, [string]$Path, $Query, $Body, [switch]$Paginate)
        $Gh.calls.Add("$Method $Path")
        if ($Gh.calls.Count -gt $Gh.callLimit) { $Gh.dead = $true; throw "The model of GitHub reached its call limit of $($Gh.callLimit)." }
        if ($Gh.dead) { throw "GitHub did not answer $Method ${Path}: the run stopped." }
        $lost = $false
        if ($Method -ne 'GET') {
            $Gh.writes++
            if ($Gh.killAt -and $Gh.writes -eq $Gh.killAt) { $Gh.dead = $true; throw "GitHub did not answer $Method ${Path}: the run stopped." }
            if ($Gh.loseAt -and $Gh.writes -eq $Gh.loseAt) { $lost = $true }
        }
        if ($Gh.failOn -and (& $Gh.failOn $Method $Path)) { throw "GitHub answered HTTP 500 for $Method $Path." }
        $base = "repos/$script:repo"
        $result = $null
        switch -Regex ($Path) {
            "^$base$" { $result = @{ default_branch = 'main' }; break }
            "^$base/contents/docs/backlog$" {
                if ($null -eq $Gh.folder) { throw "GitHub answered HTTP 404 for GET $Path." }
                if ([string]$Query.ref -cne 'main') { throw "The model gives the folder on main only: ref $($Query.ref)." }
                $result = @(foreach ($n in $Gh.folder) { [ordered]@{ type = $(if ($n -like '*.md') { 'file' } else { 'dir' }); name = $n; path = "docs/backlog/$n" } })
                break
            }
            "^$base/contents/(.+)$" {
                $file = [uri]::UnescapeDataString($Matches[1])
                if (-not $Gh.files.ContainsKey($file)) { throw "GitHub answered HTTP 404 for GET $Path." }
                $result = @{ type = 'file'; encoding = 'base64'; content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Gh.files[$file])) }
                break
            }
            "^$base/issues$" {
                if ($Method -eq 'POST') {
                    $Gh.posts.Add($Body)
                    $made = Add-SfIntakeIssue -Gh $Gh -Title ([string]$Body.title) -Body ([string]$Body.body) -Labels $(if ($Gh.dropLabels) { @() } else { @($Body.labels) }) -Login $Gh.poster.login -App $Gh.poster.app
                    $result = ConvertTo-SfIntakeFakeIssue $made
                    break
                }
                if ([string]$Query.state -cne 'all' -or -not $Paginate) { throw "The model lists issues only with state all and every page: $($Query.state)." }
                $result = @(foreach ($i in $Gh.issues) { ConvertTo-SfIntakeFakeIssue $i })
                break
            }
            "^$base/issues/1/comments$" {
                if ($Method -eq 'POST') {
                    $result = Add-SfIntakeLockComment -Gh $Gh -Body ([string]$Body.body) -Login $Gh.poster.login -App $Gh.poster.app
                    if ($Gh.onClaim -and ([string]$Body.body).StartsWith('claim ')) { $hook = $Gh.onClaim; $Gh.onClaim = $null; & $hook }
                    break
                }
                $result = @($Gh.lock)
                break
            }
            "^$base/issues/(\d+)/labels$" {
                $i = @($Gh.issues | Where-Object { $_.number -eq [long]$Matches[1] })[0]
                foreach ($l in @($Body.labels)) { if (-not $i.labels.Contains($l)) { $i.labels.Add($l) } }
                $result = @($i.labels | ForEach-Object { @{ name = $_ } })
                break
            }
            default { throw "The model does not know $Method $Path." }
        }
        if ($lost) { throw "GitHub did not answer $Method ${Path}: the answer was lost." }
        $result
    }

    function Use-SfIntakeFake {
        param($Gh)
        $script:gh = $Gh
        # How long ago the coordinator run started: its time limit is 420 seconds.
        $script:startedAgo = 0
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest { Invoke-SfIntakeFakeRest -Gh $script:gh -Method $Method -Path $Path -Query $Query -Body $Body -Paginate:$Paginate }
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock { $script:gh.clock }
        Mock -ModuleName SoftwareFactory Wait-SfCoordinatorSeconds { $script:gh.clock = $script:gh.clock.AddSeconds($Seconds) }
    }

    function New-SfIntakeContext {
        param([ValidateSet('none', 'comments')][string]$Lock = 'none')
        $limits = InModuleScope SoftwareFactory { Get-SfCoordinatorLimits }
        @{
            Repository = $script:repo
            Lock       = $Lock
            LockIssue  = [long]1
            Sources    = @($script:coordinator)
            Limits     = $limits
            Started    = $script:gh.clock.AddSeconds(-$script:startedAgo)
        }
    }
    function Invoke-SfIntake {
        param([ValidateSet('none', 'comments')][string]$Lock = 'none')
        $ctx = New-SfIntakeContext -Lock $Lock
        InModuleScope SoftwareFactory -Parameters @{ c = $ctx } { param($c) Invoke-SfCoordinatorIntake -Context $c }
    }
    function Get-SfTickets {
        <# The issues that name one item file. #>
        param($Gh, [string]$Path)
        @($Gh.issues | Where-Object { -not $_.pull -and ([string]$_.body).Contains($Path) })
    }
    function Get-SfIssuePosts { param($Gh) @($Gh.calls | Where-Object { $_ -ceq "POST repos/$script:repo/issues" }) }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'SF-JOB-TICKET-ITEM-PATH-1: the job ticket text names the item file path' {
    It 'the text names the path in the form Get-SfJobTicketItemPath reads, and the title gives the item ID' {
        InModuleScope SoftwareFactory {
            $t = New-SfJobTicketText -Id 'APP-12' -Sentence 'export the report as a file' -Path 'docs/backlog/app-12-export.md'
            Get-SfJobTicketItemPath -Issue @{ body = $t.body } | Should -BeExactly 'docs/backlog/app-12-export.md'
            $t.title | Should -BeExactly 'APP-12: export the report as a file'
            Get-SfJobItemId -Title $t.title | Should -BeExactly 'APP-12'
            @($t.labels) | Should -Be @('factory:to-sort')
        }
    }

    It 'a long sentence is cut, and the title keeps the ID' {
        InModuleScope SoftwareFactory {
            $t = New-SfJobTicketText -Id 'APP-12' -Sentence ('word ' * 100) -Path 'docs/backlog/app-12-export.md'
            $t.title.Length | Should -BeLessOrEqual (Get-SfIntakeLimits).TitleLength
            Get-SfJobItemId -Title $t.title | Should -BeExactly 'APP-12'
        }
    }

    It 'refuses a path that the reader would not read back' {
        InModuleScope SoftwareFactory {
            { New-SfJobTicketText -Id 'APP-12' -Sentence 'x' -Path 'docs/backlog/old/app-12.md' } | Should -Throw
            { New-SfJobTicketText -Id 'APP-12' -Sentence 'x' -Path 'docs/other/app-12.md' } | Should -Throw
        }
    }

    It 'one rule finds every item path in a text, for the reader and for intake' {
        InModuleScope SoftwareFactory {
            @(Get-SfItemPathsInText -Text 'See docs/backlog/a-1.md and docs/backlog/b-2.md. Again docs/backlog/a-1.md.') | Should -Be @('docs/backlog/a-1.md', 'docs/backlog/b-2.md')
            @(Get-SfItemPathsInText -Text 'other/docs/backlog/a-1.md docs/backlog/old/a.md docs/backlog/a.md.bak').Count | Should -Be 0
            @(Get-SfItemPathsInText -Text $null).Count | Should -Be 0
            Get-SfJobTicketItemPath -Issue @{ body = 'docs/backlog/a-1.md and docs/backlog/b-2.md' } | Should -BeNullOrEmpty
        }
    }
}

Describe 'SF-INTAKE-1: the head of an item file' {
    It 'reads <Case>' -ForEach @(
        @{ Case = 'an OPEN item'; Text = "# APP-12: export it`n`n**OPEN.** Filed 2026-01-01.`n"; Result = 'open'; Id = 'APP-12' }
        @{ Case = 'an OPEN item with a byte order mark and CRLF'; Text = ([char]0xFEFF) + "# APP-12: export it`r`n`r`n**OPEN.** Filed.`r`n"; Result = 'open'; Id = 'APP-12' }
        @{ Case = 'a DONE item'; Text = "# APP-12: export it`n`n**DONE 2026-01-02.** PR: x.`n"; Result = 'closed'; Id = 'APP-12' }
        @{ Case = 'a PARKED item'; Text = "# APP-12: export it`n`n**PARKED.**`n"; Result = 'closed'; Id = 'APP-12' }
        @{ Case = 'a DECIDED item'; Text = "# APP-12: export it`n`n**DECIDED.**`n"; Result = 'closed'; Id = 'APP-12' }
        @{ Case = 'a state the factory does not know'; Text = "# APP-12: export it`n`n**OPENED.**`n"; Result = 'not-known'; Id = $null }
        @{ Case = 'no state line before other text'; Text = "# APP-12: export it`n`nSome words.`n`n**OPEN.**`n"; Result = 'not-known'; Id = $null }
        @{ Case = 'a first line with no item ID'; Text = "# Export it`n`n**OPEN.**`n"; Result = 'not-known'; Id = $null }
        @{ Case = 'an empty file'; Text = ''; Result = 'not-known'; Id = $null }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ text = $Text; result = $Result; id = $Id } {
            param($text, $result, $id)
            $h = ConvertFrom-SfItemFileHead -Text $text
            $h.Result | Should -BeExactly $result
            if ($id) { $h.Id | Should -BeExactly $id }
            if ($result -eq 'not-known') { $h.Reason | Should -Not -BeNullOrEmpty }
        }
    }

    It 'the file name starts with the item ID in lower case: <Name> is <Ok>' -ForEach @(
        @{ Name = 'app-12-export.md'; Ok = $true }
        @{ Name = 'app-12.md'; Ok = $true }
        @{ Name = 'app-1-export.md'; Ok = $false }
        @{ Name = 'app-123-export.md'; Ok = $false }
        @{ Name = 'APP-12-export.md'; Ok = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ n = $Name; ok = $Ok } {
            param($n, $ok)
            Test-SfItemFileName -Name $n -Id 'APP-12' | Should -Be $ok
        }
    }
}

Describe 'SF-INTAKE-1: intake makes one job ticket for each OPEN item file' {
    It 'makes exactly one job ticket at To sort that names the item path, and a second run makes none' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake
        $t = @(Get-SfTickets $gh -Path $path)
        $t.Count | Should -Be 1
        @($t[0].labels) | Should -Be @('factory:to-sort')
        $t[0].title | Should -BeLike 'APP-12: *'
        InModuleScope SoftwareFactory -Parameters @{ b = $t[0].body } { param($b) Get-SfJobTicketItemPath -Issue @{ body = $b } } | Should -BeExactly $path
        $line | Should -BeLike "Intake: It made job ticket #$($t[0].number) for $path.*"
        # No priority label: no priority is a default (design section 4b).
        @($t[0].labels | Where-Object { $_ -like 'priority:*' }).Count | Should -Be 0
        $null = Invoke-SfIntake
        @(Get-SfTickets $gh -Path $path).Count | Should -Be 1
        @(Get-SfIssuePosts $gh).Count | Should -Be 1
    }

    It 'a DONE, PARKED or DECIDED item, the README and a folder get no job ticket' {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-1' -State 'DONE 2026-01-02.'
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-2' -State 'PARKED.'
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-3' -State 'DECIDED.'
        $gh.folder.Add('images')
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
        $line | Should -BeExactly 'Intake: No item file needs a job ticket.'
        @($gh.calls | Where-Object { $_ -like '*README.md' }).Count | Should -Be 0
    }

    It 'an item file that a job ticket already names gets no issue, and its file is not read' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $null = Add-SfIntakeIssue -Gh $gh -Title 'APP-12: by hand' -Body "The item file is $path." -Labels @('factory:ready')
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
        @($gh.calls | Where-Object { $_ -like "GET */contents/$path" }).Count | Should -Be 0
    }

    It 'the decision for one item file it read: a job ticket that names the path gives skip, with no ID in its title' {
        # The run decides again on the issues it reads under the lock: the
        # decision holds the path rule itself (mutation M7 of SF-INTAKE-1).
        InModuleScope SoftwareFactory -Parameters @{ src = $script:coordinator } {
            param($src)
            $file = @{ found = $true; text = "# APP-12: x`n`n**OPEN.**`n" }
            $ticket = @{ number = 5; title = 'The job for the item'; state = 'open'; body = 'See docs/backlog/app-12-a.md.'; labels = @(@{ name = 'factory:ready' }) }
            (Get-SfIntakeItemDecision -Path 'docs/backlog/app-12-a.md' -Name 'app-12-a.md' -File $file -Issues @($ticket) -Sources @($src)).Action | Should -BeExactly 'skip'
            (Get-SfIntakeItemDecision -Path 'docs/backlog/app-12-a.md' -Name 'app-12-a.md' -File $file -Issues @() -Sources @($src)).Action | Should -BeExactly 'make'
        }
    }

    It 'a pull request that the coordinator opened and that names the path is not a job ticket: intake makes one' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $null = Add-SfIntakeIssue -Gh $gh -Title 'APP-12: the change' -Body "Closes #7. Changes $path." -App 'claude' -PullRequest
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 1
    }

    It '15 DONE item files before one OPEN file: the start moves with the hour, so two runs in a row reach it' {
        $gh = New-SfIntakeFake
        foreach ($n in 1..15) { $null = Add-SfIntakeItem -Gh $gh -Id "APP-$n" -State 'DONE 2026-01-02.' -Name ('app-{0}-done.md' -f $n) }
        $open = Add-SfIntakeItem -Gh $gh -Id 'APP-99' -Name 'app-99-open.md'
        Use-SfIntakeFake $gh
        foreach ($h in 0..1) {
            # Each hour from 0 to 15 after the start: two runs in a row reach it.
            $gh.clock = [DateTimeOffset]::new(2026, 12, 16, 0, 0, 0, [TimeSpan]::Zero).AddHours($h + 3)
            $null = Invoke-SfIntake
        }
        @(Get-SfTickets $gh -Path $open).Count | Should -Be 1
    }

    It 'a closed job ticket that the coordinator made for the item, with no label, still counts' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $null = Add-SfIntakeIssue -Gh $gh -Title 'APP-12: done' -Body "The item file is $path." -State 'closed' -App 'claude'
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
        $gh.writes | Should -Be 0
    }

    It 'an issue of another account with no factory label that names the path is not a job ticket: intake makes one' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $null = Add-SfIntakeIssue -Gh $gh -Title 'a question' -Body "What does $path mean?" -Login 'contoso-user'
        $null = Add-SfIntakeIssue -Gh $gh -Title 'APP-12: a pull request' -Body "Changes $path." -Labels @('factory:ready') -PullRequest
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 1
    }

    It 'an item ID that a job ticket has with another item path gets no issue, and the line says Not known' {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-12' -Name 'app-12-new-name.md'
        $old = Add-SfIntakeIssue -Gh $gh -Title 'APP-12: the old name' -Body 'The item file is docs/backlog/app-12-old-name.md.' -Labels @('factory:building')
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
        $line | Should -BeLike "*Not known: job ticket #$($old.number) has the item ID APP-12*"
    }

    It 'an item file whose name does not start with its ID, or whose state is not known, gets no issue' {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-12' -Name 'app-13-wrong.md'
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-14' -State 'OPENED.'
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
        $line | Should -BeLike '*Not known: the item file docs/backlog/app-13-wrong.md*'
        $line | Should -BeLike '*Not known: the item file docs/backlog/app-14-a-slug.md*'
    }

    It 'a folder with no docs/backlog makes nothing and says so' {
        $gh = New-SfIntakeFake
        $gh.folder = $null
        Use-SfIntakeFake $gh
        Invoke-SfIntake | Should -BeExactly 'Intake: The target has no folder docs/backlog on its default branch. It made no job ticket.'
        $gh.writes | Should -Be 0
    }
}

Describe 'SF-INTAKE-1: a failed read makes nothing (CLAUDE.md hard rule 13)' {
    It 'a failed read of <What> is Not known, and intake makes no issue' -ForEach @(
        @{ What = 'the issues'; Fail = { param($m, $p) $m -eq 'GET' -and $p -eq 'repos/contoso/target/issues' } }
        @{ What = 'the folder'; Fail = { param($m, $p) $m -eq 'GET' -and $p -eq 'repos/contoso/target/contents/docs/backlog' } }
        @{ What = 'the default branch'; Fail = { param($m, $p) $m -eq 'GET' -and $p -eq 'repos/contoso/target' } }
    ) {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $gh.failOn = $Fail
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake
        $gh.writes | Should -Be 0
        $line | Should -BeLike 'Intake: Not known:*It made no job ticket.'
    }

    It 'a failed read of one item file makes no issue for it, and the others get theirs' {
        $gh = New-SfIntakeFake
        $bad = Add-SfIntakeItem -Gh $gh -Id 'APP-1'
        $good = Add-SfIntakeItem -Gh $gh -Id 'APP-2'
        $gh.failOn = { param($m, $p) $m -eq 'GET' -and $p -eq "repos/contoso/target/contents/$bad" }
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake
        @(Get-SfTickets $gh -Path $bad).Count | Should -Be 0
        @(Get-SfTickets $gh -Path $good).Count | Should -Be 1
        $line | Should -BeLike "*Not known: the coordinator could not read the item file $bad.*"
    }

    It 'a folder of 1000 entries can be cut short: Not known, and nothing is made' {
        $gh = New-SfIntakeFake
        foreach ($n in 1..999) { $gh.folder.Add("app-$n-x.md") }
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake
        $gh.writes | Should -Be 0
        $line | Should -BeLike 'Intake: Not known: the folder docs/backlog has 1000 entries or more*'
    }
}

Describe 'SF-INTAKE-1: safe to run again (CLAUDE.md hard rule 3)' {
    It 'a stop at write <At> (<What>), then two more runs: one job ticket, at To sort, and no second issue' -ForEach @(
        @{ At = 1; What = 'the issue write, before GitHub took it'; Drop = $false; Lose = $false }
        @{ At = 1; What = 'the issue write, GitHub made it and the answer was lost'; Drop = $false; Lose = $true }
        @{ At = 2; What = 'the label write after GitHub dropped the labels'; Drop = $true; Lose = $false }
    ) {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $gh.dropLabels = $Drop
        if ($Lose) { $gh.loseAt = $At } else { $gh.killAt = $At }
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake
        $gh.dead = $false; $gh.killAt = 0; $gh.loseAt = 0; $gh.dropLabels = $false
        $null = Invoke-SfIntake
        $null = Invoke-SfIntake
        $t = @(Get-SfTickets $gh -Path $path)
        $t.Count | Should -Be 1
        @($t[0].labels) | Should -Be @('factory:to-sort')
        @($gh.posts).Count | Should -Be 1
    }

    It 'a run past its time limit makes no job ticket, and says the next run goes on' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        Use-SfIntakeFake $gh
        $script:startedAgo = 421
        $line = Invoke-SfIntake
        $gh.writes | Should -Be 0
        $line | Should -BeLike '*The run reached its time limit. The next run goes on.*'
        $script:startedAgo = 0
        $null = Invoke-SfIntake
        @(Get-SfTickets $gh -Path $path).Count | Should -Be 1
    }

    It 'labels that GitHub dropped are added in the same run with the one label writer' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $gh.dropLabels = $true
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake
        $t = @(Get-SfTickets $gh -Path $path)
        @($t[0].labels) | Should -Be @('factory:to-sort')
        @($gh.calls | Where-Object { $_ -ceq "POST repos/contoso/target/issues/$($t[0].number)/labels" }).Count | Should -Be 1
    }

    It 'an open job ticket of another account with no factory label is never given one' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $i = Add-SfIntakeIssue -Gh $gh -Title 'APP-12: mine' -Body "The item file is $path." -Login 'contoso-user'
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake
        $i.labels.Count | Should -Be 0
        @(Get-SfIssuePosts $gh).Count | Should -Be 1
    }

    It '15 OPEN items: a run reads at most <Max> item files, and the next hour reaches the rest, with no second issue' -ForEach @(@{ Max = 10 }) {
        $gh = New-SfIntakeFake
        $paths = foreach ($n in 1..15) { Add-SfIntakeItem -Gh $gh -Id "APP-$n" }
        Use-SfIntakeFake $gh
        (InModuleScope SoftwareFactory { (Get-SfIntakeLimits).MaxItemReads }) | Should -Be $Max
        $line = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be $Max
        $line | Should -BeLike '*5 item files wait for the next run.*'
        $gh.clock = $gh.clock.AddHours(1)
        $null = Invoke-SfIntake
        @(Get-SfIssuePosts $gh).Count | Should -Be 15
        foreach ($p in $paths) { @(Get-SfTickets $gh -Path $p).Count | Should -Be 1 }
    }
}

Describe 'SF-INTAKE-1: two coordinator runs at once, with the comment lock' {
    It 'claims the lock only when it has an issue to make, and releases it' {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-1' -State 'DONE 2026-01-02.'
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake -Lock comments
        $gh.lock.Count | Should -Be 0
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $null = Invoke-SfIntake -Lock comments
        @(Get-SfIssuePosts $gh).Count | Should -Be 1
        $gh.lock[0].body | Should -BeLike 'claim job 1 token *'
        $gh.lock[-1].body | Should -BeExactly 'release job 1'
        # The claim comes before the issue write.
        $gh.calls.IndexOf('POST repos/contoso/target/issues/1/comments') | Should -BeLessThan $gh.calls.IndexOf('POST repos/contoso/target/issues')
    }

    It 'another run holds the lock: this run makes nothing' {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $null = Add-SfIntakeLockComment -Gh $gh -Body 'claim job 1 token aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
        Use-SfIntakeFake $gh
        $line = Invoke-SfIntake -Lock comments
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
        $line | Should -BeLike '*Another coordinator run holds the intake lock. It made no job ticket.'
    }

    It 'the other run made the job ticket while this run waited for the lock: this run reads the issues again and makes none' {
        $gh = New-SfIntakeFake
        $path = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        Use-SfIntakeFake $gh
        # The other run makes the job ticket after this run's first read and
        # before this run holds the lock.
        $script:hookPath = $path
        $gh.onClaim = { $null = Add-SfIntakeIssue -Gh $script:gh -Title 'The job for the item' -Body "The item file is $script:hookPath." -Labels @('factory:to-sort') -App 'claude' }
        $null = Invoke-SfIntake -Lock comments
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
        @(Get-SfTickets $gh -Path $path).Count | Should -Be 1
    }

    It 'a stale claim of a stopped run is taken over once' {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        $old = Add-SfIntakeLockComment -Gh $gh -Body 'claim job 1 token aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
        $gh.clock = $gh.clock.AddHours(2)
        Use-SfIntakeFake $gh
        $null = Invoke-SfIntake -Lock comments
        @(Get-SfIssuePosts $gh).Count | Should -Be 1
        @($gh.lock | Where-Object { $_.body -ceq "release job 1 stale $($old.id)" }).Count | Should -Be 1
    }

    It 'a release after the claim of this run, before the issue write: this run stops and makes nothing' {
        $gh = New-SfIntakeFake
        $null = Add-SfIntakeItem -Gh $gh -Id 'APP-12'
        Use-SfIntakeFake $gh
        $script:readsSeen = 0
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorLock {
            $script:readsSeen++
            if ($script:readsSeen -ge 2) { return [pscustomobject]@{ Result = 'not-held'; Winner = $null; Reason = 'A release came after the claim of this run.'; LastClaim = 0 } }
            [pscustomobject]@{ Result = 'held'; Winner = $ClaimId; Reason = $null; LastClaim = $ClaimId }
        }
        $null = Invoke-SfIntake -Lock comments
        @(Get-SfIssuePosts $gh).Count | Should -Be 0
    }
}

Describe 'SF-INTAKE-1: the coordinator run does intake in the run with no issue' {
    BeforeEach {
        $script:intakeCalls = 0
        Mock -ModuleName SoftwareFactory Invoke-SfCoordinatorIntake { $script:intakeCalls++; 'Intake: No item file needs a job ticket.' }
        $settings = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
        $registry = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
        $script:targetFiles = @{ '.factory/settings.json' = $settings; '.factory/work-types.json' = $registry }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile { $script:targetFiles[$Path] }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorOpenIssues { , @() }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorIssue { @{ number = $Issue; state = 'open'; title = 'a question'; labels = @() } }
    }

    It 'the run with no issue does intake first, and its line ends the summary' {
        $r = Invoke-SfCoordinatorRun -Repository $script:repo -Issue none
        $script:intakeCalls | Should -Be 1
        $r.Summary | Should -BeExactly 'No open job ticket needs a step. Intake: No item file needs a job ticket.'
    }

    It 'intake comes before the read of the open issues, and its line stays when that read fails' {
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorOpenIssues { if ($script:intakeCalls -ne 1) { throw 'intake did not come first' }; throw 'GitHub answered HTTP 500.' }
        $r = Invoke-SfCoordinatorRun -Repository $script:repo -Issue none
        $r.Summary | Should -BeExactly 'Not known: the coordinator could not read the open issues. It stepped no job. Intake: No item file needs a job ticket.'
    }

    It 'a run for one issue does no intake' {
        $null = Invoke-SfCoordinatorRun -Repository $script:repo -Issue 8
        $script:intakeCalls | Should -Be 0
    }
}
