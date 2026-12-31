#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-APP-1: the app snapshot (schema app-snapshot). tools/Export-SfAppSnapshot.ps1
# reads a target with gh and writes the document the app's snapshot source
# reads. The pure part is in src/SoftwareFactory/Private/app/AppSnapshot.ps1;
# these tests drive it with GitHub-shaped records and check every document it
# writes against the schema (CLAUDE.md hard rule 1).
#
# What is proven here:
# - the sample's own documents are the real shapes: each status document is a
#   valid job-status, the settings file passes the settings reader;
# - a job ticket is an issue with a factory: label, never a pull request;
# - the status comment is the one comment with the status block that a
#   trusted coordinator account wrote; anything else is Not known (hard rule
#   13), and so is a status when the settings file was not read;
# - a read that failed is null with its reason, never an empty list;
# - the tool itself, run with a stand-in for gh, follows every page and writes
#   a document the schema accepts, and a failed gh call is Not known.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # SF-RETRY-1: the boundary waits before a retry and between two writes.
    # No test here sleeps: the wait is mocked for the whole file.
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:schemaText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/app-snapshot.schema.json'))
    $script:sample = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-snapshot.json')) | ConvertFrom-Json -AsHashtable
    $script:jobStatusText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json'))
    $script:settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:start = '<!-- software-factory:job-status -->'
    $script:end = '<!-- /software-factory:job-status -->'

    function Test-SfSnapshotJson {
        param([string]$Json)
        $tjErrors = $null
        $ok = Test-Json -Json $Json -Schema $script:schemaText -ErrorAction SilentlyContinue -ErrorVariable tjErrors
        $ok -and -not @($tjErrors).Count
    }
    function New-SfStatusBody {
        param([string]$Json = $script:jobStatusText)
        "State: Review.`n$script:start`n" + '```json' + "`n$Json`n" + '```' + "`n$script:end`n"
    }
    # The coordinator account of target-settings.json: a routine's comment
    # carries the owner's user with the claude GitHub App (design section 5).
    function New-SfComment {
        param([string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][string]$App = 'claude', [int]$Id = 1001)
        $comment = @{ id = $Id; body = $Body; user = @{ login = $Login }; html_url = "https://github.com/contoso/target/issues/42#issuecomment-$Id"; updated_at = '2026-11-28T11:40:00Z' }
        $comment['performed_via_github_app'] = if ($App) { @{ slug = $App; name = 'Claude' } } else { $null }
        $comment
    }
    function New-SfIssue {
        param([int]$Number, [string[]]$Labels, [switch]$PullRequest)
        $issue = @{ number = $Number; title = "Job $Number"; html_url = "https://github.com/contoso/target/issues/$Number"; state = 'open'; updated_at = '2026-11-28T11:00:00Z'
            labels = @($Labels | ForEach-Object { @{ name = $_ } }) }
        if ($PullRequest) { $issue['pull_request'] = @{ url = 'https://api.github.com/x' } }
        $issue
    }
    # The two ends of a pull request in GitHub's shape. -Repository: the
    # repository of the head branch, $null for a fork that is gone.
    function New-SfHead { param([string]$Branch, [string]$Sha, [AllowNull()][object]$Repository = 'contoso/target') @{ ref = $Branch; sha = $Sha; repo = $(if ($null -eq $Repository) { $null } else { @{ full_name = $Repository } }) } }
    function New-SfBase { param([string]$Branch = 'main') @{ ref = $Branch; repo = @{ full_name = 'contoso/target'; default_branch = 'main' } } }
    function New-SfReads {
        $sha = '2222222222222222222222222222222222222222'
        @{
            repository = 'contoso/target'
            readAt     = '2026-11-28T12:00:00Z'
            issues     = @{ result = 'ok'; readAt = '2026-11-28T12:00:01Z'; reason = $null; items = @(
                    (New-SfIssue -Number 42 -Labels 'factory:review', 'round:2'),
                    (New-SfIssue -Number 7 -Labels 'bug'),
                    (New-SfIssue -Number 50 -Labels 'factory:review' -PullRequest)) }
            comments   = @{ 42 = @{ result = 'ok'; reason = $null; items = @((New-SfComment -Body 'A builder note.' -Id 1000), (New-SfComment -Body (New-SfStatusBody))) } }
            pulls      = @{ result = 'ok'; readAt = '2026-11-28T12:00:02Z'; reason = $null; items = @(
                    @{ number = 50; title = 'SF-DEMO-1: one line'; html_url = 'https://github.com/contoso/target/pull/50'; state = 'open'; draft = $false; merged_at = $null; body = "The fix.`n`nCloses #42"; head = (New-SfHead 'factory/job-42' $sha); base = (New-SfBase) },
                    @{ number = 60; title = 'Not a job'; html_url = 'https://github.com/contoso/target/pull/60'; state = 'open'; draft = $false; merged_at = $null; body = 'Closes #7'; head = (New-SfHead 'fix/other' '6666666666666666666666666666666666666666'); base = (New-SfBase) }) }
            # SF-CI-RESULT-READ-1: the workflow runs of the head commit and
            # the jobs of each run, in GitHub's shape.
            ciResultRuns = @{ readAt = '2026-11-28T12:00:03Z'; bySha = @{ $sha = @{ result = 'ok'; reason = $null
                        workflowRuns = @(@{ id = [long]11; path = '.github/workflows/ci.yml'; event = 'pull_request'; head_sha = $sha; status = 'completed'; conclusion = 'failure'; run_attempt = [long]1 })
                        runJobs = @{ '11' = @(
                                @{ id = [long]1; run_id = [long]11; run_attempt = [long]1; head_sha = $sha; name = 'CI result'; status = 'completed'; conclusion = 'success'; html_url = 'https://github.com/contoso/target/actions/runs/11/job/1' },
                                @{ id = [long]2; run_id = [long]11; run_attempt = [long]1; head_sha = $sha; name = 'unit tests'; status = 'completed'; conclusion = 'failure'; html_url = 'https://github.com/contoso/target/actions/runs/11/job/2' }) } } } }
            settings   = @{ result = 'ok'; readAt = '2026-11-28T12:00:04Z'; reason = $null; text = $script:settingsText }
            registry   = @{ result = 'ok'; readAt = '2026-11-28T12:00:05Z'; reason = $null; text = $script:registryText }
        }
    }
    function ConvertTo-SfEntry { param($Reads) InModuleScope SoftwareFactory -Parameters @{ r = $Reads } { param($r) ConvertTo-SfAppSnapshotEntry -Reads $r } }
    function Merge-SfSnapshot { param($Existing, $Entry) InModuleScope SoftwareFactory -Parameters @{ e = $Existing; n = $Entry } { param($e, $n) Merge-SfAppSnapshot -ExistingJson $e -Entry $n } }
    function Select-SfStatus { param($Comments, $Sources, [int]$Issue = 42) InModuleScope SoftwareFactory -Parameters @{ c = $Comments; s = $Sources; i = $Issue } { param($c, $s, $i) Select-SfStatusComment -Comments $c -CoordinatorSources $s -Issue $i } }
    $script:coordinator = @(@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' })
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'app snapshot: the sample is the real shape' {

    It 'each status document the sample marks ok is one the factory''s reader accepts, of version 2 or 1' {
        # The snapshot holds the document as the reader accepted it. The
        # reader still reads version 1, a comment written before job-status
        # version 2 (SF-READ-WAIT-1), and leaves it as it was.
        $docs = @(foreach ($r in $script:sample.repositories) { foreach ($j in @($r.jobs)) { if ($j -and $j.status.result -eq 'ok') { $j.status.document } } })
        $docs.Count | Should -Be 3
        @($docs | ForEach-Object { $_.schemaVersion } | Sort-Object -Unique) | Should -Be @(1, 2)
        foreach ($d in $docs) {
            $body = "$script:start`n" + '```json' + "`n" + ($d | ConvertTo-Json -Depth 10) + "`n" + '```' + "`n$script:end`n"
            $read = InModuleScope SoftwareFactory -Parameters @{ b = $body } { param($b) ConvertFrom-SfStatusComment -Body $b }
            $read.Result | Should -Be 'ok' -Because $read.Reason
        }
    }

    It 'the settings file the sample marks ok passes the settings reader' {
        $doc = $script:sample.repositories[0].settings.document
        { Read-SfTargetSettings -Json ($doc | ConvertTo-Json -Depth 10) } | Should -Not -Throw
    }
}

Describe 'app snapshot: the schema refuses what it must' {

    It 'accepts the sample' {
        Test-SfSnapshotJson ($script:sample | ConvertTo-Json -Depth 30) | Should -BeTrue
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'a failed read with no reason'; Change = { param($d) $d.repositories[0].reads.registry.reason = $null } }
        @{ What = 'an ok read with a reason'; Change = { param($d) $d.repositories[0].reads.issues.reason = 'x' } }
        @{ What = 'an ok document that is null'; Change = { param($d) $d.repositories[0].settings.document = $null } }
        @{ What = 'a not-known document with no reason'; Change = { param($d) $d.repositories[0].registry.reason = $null } }
        @{ What = 'a none status with a document'; Change = { param($d) $d.repositories[0].jobs[3].status.document = @{ schemaVersion = 1 } } }
        @{ What = 'a field it does not know on a job'; Change = { param($d) $d.repositories[0].jobs[0]['stage'] = 'review' } }
        @{ What = 'another schemaVersion'; Change = { param($d) $d.schemaVersion = 5 } }
        @{ What = 'version 2, which has no events'; Change = { param($d) $d.schemaVersion = 2 } }
        @{ What = 'a job with no events field'; Change = { param($d) $d.repositories[0].jobs[0].Remove('events') } }
        @{ What = 'an event of a kind that nobody writes'; Change = { param($d) $d.repositories[0].jobs[0].events[0].kind = 'merged' } }
        @{ What = 'a session link to another host'; Change = { param($d) $d.repositories[0].jobs[0].events[1].session = 'https://example.com/code/session_Example01ABCDEF' } }
        @{ What = 'a finding with a text that is too long'; Change = { param($d) $d.repositories[0].jobs[0].events[0].findings = @(@{ impact = 'Low'; text = 'x' * 301 }) } }
        @{ What = 'version 1, which has no leftOutIssues'; Change = { param($d) $d.schemaVersion = 1 } }
        @{ What = 'an entry with no leftOutIssues'; Change = { param($d) $d.repositories[0].Remove('leftOutIssues') } }
        @{ What = 'an issue left out with no reason'; Change = { param($d) $d.repositories[0].leftOutIssues = @(@{ issue = 42; link = 'https://github.com/contoso/target/issues/42' }) } }
        @{ What = 'a pull request that closes issue 0'; Change = { param($d) $d.repositories[0].pullRequests[0].closesIssues = @(0) } }
        @{ What = 'a job that does not say which pull request is its own (SF-APP-ONE-JOB-1)'; Change = { param($d) $d.repositories[0].jobs[0].Remove('pullRequest') } }
        @{ What = 'a pull request of the job with no number'; Change = { param($d) $d.repositories[0].jobs[0].pullRequest = @{ result = 'one'; number = $null } } }
        @{ What = 'a number of a pull request that is not known'; Change = { param($d) $d.repositories[0].jobs[0].pullRequest = @{ result = 'not-known'; number = 50 } } }
        @{ What = 'a finding that does not say its part'; Change = { param($d) ($d.repositories[0].jobs[0].events | Where-Object kind -EQ 'verdict' | Select-Object -First 1).findings[0].Remove('part') } }
        @{ What = 'a time with an offset'; Change = { param($d) $d.repositories[0].readAt = '2026-11-28T12:00:00+01:00' } }
    ) {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-snapshot.json')) | ConvertFrom-Json -AsHashtable
        & $Change $doc
        Test-SfSnapshotJson ($doc | ConvertTo-Json -Depth 30) | Should -BeFalse
    }
}

Describe 'app snapshot: which issue is a job ticket' {

    It 'an issue with a factory: label is a job ticket; a pull request and another issue are not' {
        InModuleScope SoftwareFactory -Parameters @{ a = (New-SfIssue -Number 1 -Labels 'factory:ready'); b = (New-SfIssue -Number 2 -Labels 'factory:ready' -PullRequest); c = (New-SfIssue -Number 3 -Labels 'bug', 'factoryish') } {
            param($a, $b, $c)
            Test-SfAppJobIssue -Issue $a | Should -BeTrue
            Test-SfAppJobIssue -Issue $b | Should -BeFalse
            Test-SfAppJobIssue -Issue $c | Should -BeFalse
        }
    }

    It 'reads "Closes #<issue>" from a pull request text, and nothing else' {
        InModuleScope SoftwareFactory {
            @(Get-SfAppClosedIssue -Body "Text.`nCloses #42") | Should -Be @(42)
            @(Get-SfAppClosedIssue -Body 'closes #42 and Closes #43, closes #42') | Should -Be @(42, 43)
            @(Get-SfAppClosedIssue -Body 'Fixes #42. Refs #9. encloses #5') | Should -BeNullOrEmpty
            @(Get-SfAppClosedIssue -Body $null) | Should -BeNullOrEmpty
        }
    }

    It 'a number in a pull request text that is not an issue number is left out, never a throw (SF-COORDINATOR-EVENTS-1 review)' {
        # Any account can write a pull request text. A number past the range
        # once made an Int32 cast throw and stopped the whole coordinator run.
        InModuleScope SoftwareFactory {
            { Get-SfAppClosedIssue -Body 'Closes #99999999999999999999' } | Should -Not -Throw
            @(Get-SfAppClosedIssue -Body "Closes #99999999999999999999`nCloses #0`nCloses #42") | Should -Be @(42)
            # The app keeps its Int32 numbers: a number past Int32 is left out.
            @(Get-SfAppClosedIssue -Body "Closes #4294967296`nCloses #2147483647") | Should -Be @(2147483647)
            $one = @(Get-SfAppClosedIssue -Body 'Closes #42')
            $one[0] | Should -BeOfType [int]
            # The one reader of the line gives every number from 1 to
            # 9999999999 (the range of the coordinator's -Issue), as [long].
            @(Get-SfClosedIssueNumber -Body "Closes #9999999999`nCloses #10000000000`nCloses #4294967296`nCloses #00`nCloses #7") | Should -Be @(9999999999, 4294967296, 7)
            @(Get-SfClosedIssueNumber -Body 'Closes #7')[0] | Should -BeOfType [long]
            @(Get-SfClosedIssueNumber -Body $null).Count | Should -Be 0
        }
    }
}

Describe 'app snapshot: the status comment' {

    It 'no comment with the status block is none' {
        (Select-SfStatus -Comments @((New-SfComment -Body 'Hello.')) -Sources $script:coordinator).result | Should -Be 'none'
    }

    It 'the one status comment of the trusted coordinator is read' {
        $s = Select-SfStatus -Comments @((New-SfComment -Body 'Hello.' -Id 1000), (New-SfComment -Body (New-SfStatusBody))) -Sources $script:coordinator
        $s.result | Should -Be 'ok'
        $s.document['item'] | Should -Be 'SF-DEMO-1'
        $s.commentLink | Should -Be 'https://github.com/contoso/target/issues/42#issuecomment-1001'
        $s.updatedAt | Should -Be '2026-11-28T11:40:00Z'
    }

    It 'is Not known when <What>' -ForEach @(
        @{ What = 'another account wrote it'; Comments = { @((New-SfComment -Body (New-SfStatusBody) -Login 'someone-else')) }; Sources = 'coordinator'; Want = '*no status comment comes from a coordinator account*' }
        @{ What = 'the trusted login wrote it with no GitHub App'; Comments = { @((New-SfComment -Body (New-SfStatusBody) -App $null)) }; Sources = 'coordinator'; Want = '*no status comment comes from a coordinator account*' }
        @{ What = 'the coordinator wrote two'; Comments = { @((New-SfComment -Body (New-SfStatusBody) -Id 1), (New-SfComment -Body (New-SfStatusBody) -Id 2)) }; Sources = 'coordinator'; Want = '*2 status comments*' }
        @{ What = 'the settings file was not read'; Comments = { @((New-SfComment -Body (New-SfStatusBody))) }; Sources = 'none'; Want = '*did not read the settings file*' }
        @{ What = 'the settings file trusts no coordinator'; Comments = { @((New-SfComment -Body (New-SfStatusBody))) }; Sources = 'empty'; Want = '*no status comment comes from a coordinator account*' }
        @{ What = 'the block is broken'; Comments = { @((New-SfComment -Body (New-SfStatusBody -Json '{ broken'))) }; Sources = 'coordinator'; Want = '*not valid JSON*' }
        @{ What = 'the block names another issue'; Comments = { @((New-SfComment -Body (New-SfStatusBody -Json ($script:jobStatusText -replace '"issue": 42', '"issue": 43')))) }; Sources = 'coordinator'; Want = '*names issue #43*' }
        @{ What = 'only a reviewer source has that account'; Comments = { @((New-SfComment -Body (New-SfStatusBody))) }; Sources = 'reviewer'; Want = '*no status comment comes from a coordinator account*' }
    ) {
        # Not a switch: a switch gives back an empty array as nothing, which is $null.
        if ($Sources -eq 'reviewer') { $Sources = 'x'; $reviewer = , @(@{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }) }
        else { $reviewer = $null }
        $sources = if ($Sources -eq 'coordinator') { $script:coordinator } elseif ($Sources -eq 'empty') { , @() } elseif ($reviewer) { $reviewer } else { $null }
        $s = Select-SfStatus -Comments (& $Comments) -Sources $sources
        $s.result | Should -Be 'not-known'
        $s.document | Should -BeNullOrEmpty
        $s.reason | Should -BeLike $Want
        $s.reason | Should -BeLike 'Not known: *'
    }
}

Describe 'app snapshot: one repository from the reads' {

    It 'writes the jobs, the pull requests that close them and their CI result runs' {
        $entry = ConvertTo-SfEntry (New-SfReads)
        @($entry.jobs).Count | Should -Be 1 -Because 'issue 7 has no factory: label and 50 is a pull request'
        $entry.jobs[0].issue | Should -Be 42
        @($entry.jobs[0].labels) | Should -Be @('factory:review', 'round:2')
        $entry.jobs[0].status.result | Should -Be 'ok'
        @($entry.pullRequests).Count | Should -Be 1 -Because 'pull request 60 closes an issue that is not a job ticket'
        $entry.pullRequests[0].closesIssues | Should -Be @(42)
        @($entry.pullRequests[0].ciResultRuns).Count | Should -Be 1 -Because 'only the run named CI result counts'
        $entry.pullRequests[0].ciResultRuns[0].conclusion | Should -Be 'success'
        $entry.settings.result | Should -Be 'ok'
        $entry.registry.result | Should -Be 'ok'
        $json = Merge-SfSnapshot $null $entry
        Test-SfSnapshotJson $json | Should -BeTrue
    }

    It 'the pull request of a job is the one of its own branch in the target itself: <What> (SF-APP-ONE-JOB-1)' -ForEach @(
        @{ What = 'a stranger''s pull request says Closes too'; Add = { @(New-SfPull 99 -Branch 'patch-1' -From 'contoso-stranger/target'; New-SfPull 98 -Branch 'fix/x') }; Want = 'one 50'; Shown = @(50, 99, 98) }
        @{ What = 'a fork has a branch of the same name'; Add = { New-SfPull 99 -From 'contoso-stranger/target' }; Want = 'one 50'; Shown = @(50, 99) }
        @{ What = 'only a fork has the branch'; Only = $true; Add = { New-SfPull 99 -From 'contoso-stranger/target' }; Want = 'none'; Shown = @(99) }
        @{ What = 'only a fork that is gone has the branch'; Only = $true; Add = { New-SfPull 99 -From $null }; Want = 'none'; Shown = @(99) }
        @{ What = 'the branch of another job'; Only = $true; Add = { New-SfPull 99 -Branch 'factory/job-420' }; Want = 'none'; Shown = @(99) }
        @{ What = 'its text closes no issue'; Only = $true; Add = { New-SfPull 50 -Body 'No word.' }; Want = 'one 50'; Shown = @(50) }
        @{ What = 'the newest merged one when none is open'; Only = $true; Add = { @(New-SfPull 51 -Merged; New-SfPull 52 -Merged) }; Want = 'one 52'; Shown = @(51, 52) }
        @{ What = 'two are open'; Add = { New-SfPull 51 }; Want = 'not-known'; Shown = @(50, 51) }
        @{ What = 'one item has no head branch'; Add = { $q = New-SfPull 99; $q.head.Remove('ref'); $q }; Want = 'not-known'; Shown = @(50, 99) }
        @{ What = 'one item does not say its head repository'; Add = { $q = New-SfPull 99; $q.head.Remove('repo'); $q }; Want = 'not-known'; Shown = @(50, 99) }
        @{ What = 'one item has a head repository with no name'; Add = { $q = New-SfPull 99; $q.head.repo.Remove('full_name'); $q }; Want = 'not-known'; Shown = @(50, 99) }
        @{ What = 'there is no pull request'; Only = $true; Add = { }; Want = 'none'; Shown = @() }
    ) {
        function New-SfPull {
            param([int]$Number, [string]$Branch = 'factory/job-42', [AllowNull()][object]$From = 'contoso/target', [string]$Body = 'Closes #42', [switch]$Merged)
            @{ number = $Number; title = 't'; html_url = "https://github.com/contoso/target/pull/$Number"; state = $(if ($Merged) { 'closed' } else { 'open' }); draft = $false
                merged_at = $(if ($Merged) { '2026-11-28T11:00:00Z' } else { $null }); body = $Body; head = (New-SfHead $Branch '2222222222222222222222222222222222222222' $From); base = (New-SfBase) }
        }
        $reads = New-SfReads
        $reads.pulls.items = @(@(if (-not $Only) { $reads.pulls.items[0] }) + @(& $Add))
        $entry = ConvertTo-SfEntry $reads
        "$($entry.jobs[0].pullRequest.result) $($entry.jobs[0].pullRequest.number)".Trim() | Should -BeExactly $Want
        @($entry.pullRequests | ForEach-Object number) | Should -Be $Shown
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'with no pull requests read, the pull request of the job is Not known, never none (SF-APP-ONE-JOB-1)' {
        $reads = New-SfReads
        $reads.pulls = @{ result = 'failed'; readAt = '2026-11-28T12:00:02Z'; reason = 'x'; items = $null }
        (ConvertTo-SfEntry $reads).jobs[0].pullRequest.result | Should -BeExactly 'not-known'
    }

    It 'a title that is only an ISO time, which ConvertFrom-Json gives as a [datetime], names no item (SF-STATUS-NO-ITEM-1)' {
        $given = ('{ "title": "2026-12-24T10:00:00Z" }' | ConvertFrom-Json -AsHashtable)['title']
        $given | Should -BeOfType [datetime]
        $reads = New-SfReads
        $reads.issues.items[0].title = $given
        $entry = ConvertTo-SfEntry $reads
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
        $shown = $entry.jobs[0].title
        $shown | Should -Not -BeNullOrEmpty
        InModuleScope SoftwareFactory -Parameters @{ t = $shown } { param($t) Get-SfJobItemId -Title $t } | Should -BeNullOrEmpty
    }

    It 'a failed issues read is null with its reason, never an empty list' {
        $reads = New-SfReads
        $reads.issues = @{ result = 'failed'; readAt = '2026-11-28T12:00:01Z'; reason = 'GitHub refused the read: HTTP 403.'; items = $null }
        $entry = ConvertTo-SfEntry $reads
        $null -eq $entry.jobs | Should -BeTrue
        $entry.reads.issues.result | Should -Be 'failed'
        $entry.reads.issues.reason | Should -Be 'GitHub refused the read: HTTP 403.'
        @($entry.pullRequests).Count | Should -Be 2 -Because 'with no job list, every pull request that closes an issue is kept'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'a failed comments read makes that status Not known' {
        $reads = New-SfReads
        $reads.comments[42] = @{ result = 'failed'; reason = 'GitHub refused the read: HTTP 502.'; items = $null }
        $entry = ConvertTo-SfEntry $reads
        $entry.jobs[0].status.result | Should -Be 'not-known'
        $entry.jobs[0].status.reason | Should -Be 'Not known: GitHub did not give the comments of issue #42. GitHub refused the read: HTTP 502.'
    }

    It 'a failed CI result runs read is null, and the read says which pull request' {
        $reads = New-SfReads
        $reads.ciResultRuns.bySha['2222222222222222222222222222222222222222'] = @{ result = 'failed'; reason = 'GitHub refused the read: HTTP 502.'; workflowRuns = $null; runJobs = $null }
        $entry = ConvertTo-SfEntry $reads
        $null -eq $entry.pullRequests[0].ciResultRuns | Should -BeTrue
        $entry.reads.ciResultRuns.result | Should -Be 'failed'
        $entry.reads.ciResultRuns.reason | Should -Be 'GitHub did not give the CI result runs of pull request #50.'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'a CI result read that the reader cannot read is null, and the read says which pull request: <What>' -ForEach @(
        @{ What = 'a job of another attempt than its run (SF-CI-RESULT-READ-1)'; Change = { param($r) $r['runJobs']['11'][0].run_attempt = [long]2 } }
        @{ What = 'a run with no jobs list'; Change = { param($r) $r['runJobs'].Remove('11') } }
        @{ What = 'a CI result job with no link'; Change = { param($r) $r['runJobs']['11'][0].html_url = $null } }
    ) {
        $reads = New-SfReads
        & $Change $reads.ciResultRuns.bySha['2222222222222222222222222222222222222222']
        $entry = ConvertTo-SfEntry $reads
        $null -eq $entry.pullRequests[0].ciResultRuns | Should -BeTrue
        $entry.reads.ciResultRuns.result | Should -Be 'failed'
        $entry.reads.ciResultRuns.reason | Should -Be 'GitHub gave the CI result runs of pull request #50 in a form that the app cannot read.'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'a workflow run whose CI result job is not listed yet gives no CI result run, and the read is ok' {
        # SF-CI-RESULT-READ-1: an empty list is an answer, never Not known
        # (an if statement that gives @() gives $null).
        $reads = New-SfReads
        $runRead = $reads.ciResultRuns.bySha['2222222222222222222222222222222222222222']
        $runRead['runJobs']['11'] = @($runRead['runJobs']['11'][1])
        $entry = ConvertTo-SfEntry $reads
        $null -eq $entry.pullRequests[0].ciResultRuns | Should -BeFalse
        @($entry.pullRequests[0].ciResultRuns).Count | Should -Be 0
        $entry.reads.ciResultRuns.result | Should -Be 'ok'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'a failed pull requests read is null, and the runs were not read' {
        $reads = New-SfReads
        $reads.pulls = @{ result = 'failed'; readAt = '2026-11-28T12:00:02Z'; reason = 'GitHub refused the read: HTTP 502.'; items = $null }
        $entry = ConvertTo-SfEntry $reads
        $null -eq $entry.pullRequests | Should -BeTrue
        $entry.reads.ciResultRuns.result | Should -Be 'failed'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'a settings file that is not there is none; its status comments are then Not known' {
        $reads = New-SfReads
        $reads.settings = @{ result = 'none'; readAt = '2026-11-28T12:00:04Z'; reason = $null; text = $null }
        $entry = ConvertTo-SfEntry $reads
        $entry.settings.result | Should -Be 'none'
        $entry.reads.settings.result | Should -Be 'ok'
        $entry.jobs[0].status.result | Should -Be 'not-known'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'takes only the coordinator sources of the settings file' {
        # target-settings.json trusts one login for the coordinator, the
        # reviewer and the security reviewer: only the coordinator entry counts.
        $read = @{ result = 'ok'; readAt = '2026-11-28T12:00:04Z'; reason = $null; text = $script:settingsText }
        $out = InModuleScope SoftwareFactory -Parameters @{ r = $read } { param($r) ConvertTo-SfAppDocumentRead -Read $r -Kind settings }
        @($out.CoordinatorSources).Count | Should -Be 1
        $out.CoordinatorSources[0]['kind'] | Should -Be 'coordinator'
    }

    It 'a settings file that trusts no coordinator makes every status comment Not known' {
        $reads = New-SfReads
        $reads.settings.text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json'))
        $entry = ConvertTo-SfEntry $reads
        $entry.settings.result | Should -Be 'ok'
        $entry.jobs[0].status.result | Should -Be 'not-known'
        $entry.jobs[0].status.reason | Should -BeLike '*no status comment comes from a coordinator account*'
    }

    It 'a settings file the reader refuses is Not known with the reader''s reason' {
        $reads = New-SfReads
        $reads.settings.text = '{ "schemaVersion": 9 }'
        $entry = ConvertTo-SfEntry $reads
        $entry.settings.result | Should -Be 'not-known'
        $entry.settings.reason | Should -BeLike 'The factory refuses the settings file.*'
        $entry.jobs[0].status.result | Should -Be 'not-known'
    }

    It 'a registry the reader refuses is Not known with the reader''s reason' {
        $reads = New-SfReads
        $reads.registry.text = '{ "schemaVersion": 9 }'
        $entry = ConvertTo-SfEntry $reads
        $entry.registry.result | Should -Be 'not-known'
        $entry.registry.reason | Should -BeLike 'Not known: *schema version 9*'
    }

    It 'the end of a CI result job is GitHub''s completed_at, or null while it runs (SF-APP-ONE-JOB-1)' {
        $sha = '2222222222222222222222222222222222222222'
        $run = { param($at) @{ result = 'ok'; reason = $null
                workflowRuns = @(@{ id = 5; path = '.github/workflows/ci.yml'; event = 'pull_request'; head_sha = $sha; status = 'completed'; conclusion = 'success'; run_attempt = 1 })
                runJobs = @{ '5' = @(@{ id = 9; run_id = 5; run_attempt = 1; head_sha = $sha; name = 'CI result'; status = 'completed'; conclusion = 'success'; html_url = 'https://github.com/contoso/target/actions/runs/5/job/9'; completed_at = $at }) } } }
        foreach ($at in '2026-11-28T11:58:00Z', $null) {
            $reads = New-SfReads
            $reads.ciResultRuns.bySha = @{ $sha = (& $run $at) }
            $entry = ConvertTo-SfEntry $reads
            $entry.pullRequests[0].ciResultRuns[0].completedAt | Should -Be $at
            Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
        }
    }

    It 'the events come from the comments with the trusted sources and the registry of the target (SF-APP-ONE-JOB-1)' {
        $reads = New-SfReads
        $reads.registry.text = $script:registryText
        $start = New-SfComment -Id 1002 -Body 'start worker builder round 1 commit none type claude-cloud-builder'
        $start['created_at'] = [DateTime]::UtcNow.AddMinutes(-5)
        $reads.comments[42].items = @($reads.comments[42].items) + @($start)
        $entry = ConvertTo-SfEntry $reads
        @($entry.jobs[0].events).Count | Should -Be 1
        $entry.jobs[0].events[0].kind | Should -BeExactly 'started'
        $entry.jobs[0].events[0].state | Should -BeExactly 'running' -Because 'the registry gives the time limit'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'a failed settings read is a failed read and a Not known document' {
        $reads = New-SfReads
        $reads.settings = @{ result = 'failed'; readAt = '2026-11-28T12:00:04Z'; reason = 'GitHub refused the read: HTTP 500.'; text = $null }
        $entry = ConvertTo-SfEntry $reads
        $entry.reads.settings.result | Should -Be 'failed'
        $entry.settings.result | Should -Be 'not-known'
        $entry.settings.reason | Should -Be 'GitHub refused the read: HTTP 500.'
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }
}

# SF-CONTROL-ISSUE-JOBS-1: the control issue holds the owner's switches as
# factory: labels (design section 4, The control issue), and the lock issue
# holds the coordinator's lock. Neither is ever a job ticket. Their numbers
# come from the settings file, as in the coordinator's run.
Describe 'app snapshot: the control issue and the lock issue are no job tickets (SF-CONTROL-ISSUE-JOBS-1)' {

    BeforeAll {
        # The control issue is 8 and the lock issue is 9: two numbers, so a
        # reader that leaves out only one of them fails.
        function New-SfControlSettings {
            param([AllowNull()][object]$Control = 8, [AllowNull()][object]$Lock = 9)
            $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
            $doc['controlIssue'] = $Control
            if ($null -eq $Lock) { $doc['coordinator'].Remove('lockIssue') } else { $doc['coordinator']['lockIssue'] = $Lock }
            $doc | ConvertTo-Json -Depth 20
        }
        # Jobs 42 and 43, the control issue with the pause, and the lock
        # issue with a label of a real state. Pull request 70 closes the
        # control issue, and 71 closes the lock issue and job 43.
        function New-SfControlReads {
            param([string]$Settings = (New-SfControlSettings))
            $reads = New-SfReads
            $reads.settings.text = $Settings
            $reads.issues.items = @($reads.issues.items) + @(
                (New-SfIssue -Number 43 -Labels 'factory:ready'),
                (New-SfIssue -Number 8 -Labels 'factory:paused', 'factory:release-stop'),
                (New-SfIssue -Number 9 -Labels 'factory:ready'))
            foreach ($n in 43, 8, 9) { $reads.comments[$n] = @{ result = 'ok'; reason = $null; items = @() } }
            $pull = { param($n, $body) @{ number = $n; title = "Pull $n"; html_url = "https://github.com/contoso/target/pull/$n"; state = 'open'; draft = $false; merged_at = $null; body = $body; head = (New-SfHead "fix/$n" ([string]$n).PadLeft(40, '0')); base = (New-SfBase) } }
            $reads.pulls.items = @($reads.pulls.items) + @((& $pull 70 'Closes #8'), (& $pull 71 "Closes #9`nCloses #43"))
            $reads
        }
    }

    It 'a paused factory shows no job for the control issue or the lock issue, and shows each real job' {
        $entry = ConvertTo-SfEntry (New-SfControlReads)
        @($entry.jobs.issue) | Should -Be @(42, 43)
        # The page shows the pull requests of the jobs: none for issue 8 or 9.
        @($entry.pullRequests.number) | Should -Be @(50, 71)
        @($entry.pullRequests[1].closesIssues) | Should -Be @(43)
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'leaves out only the issues that the settings file names: control <Control>, lock <Lock>' -ForEach @(
        @{ Control = 8; Lock = $null; Want = @(42, 43, 9) }
        @{ Control = $null; Lock = 9; Want = @(42, 43, 8) }
        @{ Control = 8; Lock = 8; Want = @(42, 43, 9) }
        @{ Control = $null; Lock = $null; Want = @(42, 43, 8, 9) }
    ) {
        $entry = ConvertTo-SfEntry (New-SfControlReads -Settings (New-SfControlSettings -Control $Control -Lock $Lock))
        $entry.settings.result | Should -Be 'ok' -Because $entry.settings.reason
        @($entry.jobs.issue) | Should -Be $Want
    }

    It 'with no issues read, a pull request that closes only the control issue is still left out' {
        $reads = New-SfControlReads
        $reads.issues = @{ result = 'failed'; readAt = '2026-11-28T12:00:01Z'; reason = 'GitHub refused the read: HTTP 403.'; items = $null }
        $entry = ConvertTo-SfEntry $reads
        $null -eq $entry.jobs | Should -BeTrue
        @($entry.pullRequests.number) | Should -Be @(50, 60, 71)
        @($entry.pullRequests[2].closesIssues) | Should -Be @(43)
    }

    It 'a correct control issue and lock issue give no word: <What>' -ForEach @(
        # The bootstrap makes the control issue with no label
        # (New-SfBootstrapPullRequest), and an owner sets only the two
        # switches on it (design section 4). Nothing sets a label on the lock
        # issue. factory:needs-owner is a flag, never a state.
        @{ What = 'no label'; Labels = @() }
        @{ What = 'the pause'; Labels = @('factory:paused') }
        @{ What = 'both switches'; Labels = @('factory:paused', 'factory:release-stop') }
        @{ What = 'the flag and a label of the owner'; Labels = @('factory:needs-owner', 'round:1', 'keep') }
    ) {
        $reads = New-SfControlReads
        $reads.issues.items = @($reads.issues.items | Where-Object { $_.number -notin 8, 9 }) + @((New-SfIssue -Number 8 -Labels $Labels), (New-SfIssue -Number 9 -Labels @()))
        $entry = ConvertTo-SfEntry $reads
        @($entry.jobs.issue) | Should -Be @(42, 43)
        $null -eq $entry.leftOutIssues | Should -BeFalse -Because 'the issues were read'
        @($entry.leftOutIssues).Count | Should -Be 0
    }

    It 'an issue that is left out with the label <Label> is named with the field to correct: <What>' -ForEach @(
        @{ What = 'the control issue'; Label = 'factory:review'; Control = 42; Lock = 9; Words = 'as the control issue,'; Fix = 'correct controlIssue in that file' }
        @{ What = 'the lock issue'; Label = 'factory:building'; Control = 8; Lock = 42; Words = 'as the lock issue,'; Fix = 'correct coordinator.lockIssue in that file' }
        @{ What = 'both'; Label = 'factory:to-sort'; Control = 42; Lock = 42; Words = 'as the control issue and the lock issue,'; Fix = 'correct controlIssue and coordinator.lockIssue in that file' }
        @{ What = 'with the pause beside the state'; Label = 'factory:ci'; Also = 'factory:paused'; Control = 42; Lock = 8; Words = 'as the control issue,'; Fix = 'correct controlIssue in that file' }
        @{ What = 'a closed job'; Label = 'factory:merged'; Closed = $true; Control = 42; Lock = 9; Words = 'as the control issue,'; Fix = 'correct controlIssue in that file' }
        @{ What = 'ready'; Label = 'factory:ready'; Control = 42; Lock = 8; Words = 'as the control issue,'; Fix = 'correct controlIssue in that file' }
        @{ What = 'stopped'; Label = 'factory:stopped'; Control = 42; Lock = 8; Words = 'as the control issue,'; Fix = 'correct controlIssue in that file' }
    ) {
        # The skip stays the coordinator's: the job is not in the snapshot.
        # The snapshot says so, so no job disappears in silence.
        $reads = New-SfControlReads -Settings (New-SfControlSettings -Control $Control -Lock $Lock)
        $job = New-SfIssue -Number 42 -Labels @(@($Label, $Also) | Where-Object { $_ })
        if ($Closed) { $job.state = 'closed' }
        $reads.issues.items = @($job) + @($reads.issues.items | Where-Object { $_.number -notin 42, 9 })
        $entry = ConvertTo-SfEntry $reads
        @($entry.jobs.issue) | Should -Not -Contain 42
        @($entry.leftOutIssues).Count | Should -Be 1
        $entry.leftOutIssues[0].issue | Should -Be 42
        $entry.leftOutIssues[0].link | Should -BeExactly 'https://github.com/contoso/target/issues/42'
        $entry.leftOutIssues[0].reason | Should -BeExactly ("Issue #42 has the label of a job state. The settings file (.factory/settings.json) names it $Words so the factory does not step it. " +
            "The app does not show it as a job, or a pull request that closes only it. If it is a job ticket, $Fix.")
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'with no issues read, the issues left out are not known: null, never an empty list' {
        $reads = New-SfControlReads
        $reads.issues = @{ result = 'failed'; readAt = '2026-11-28T12:00:01Z'; reason = 'GitHub refused the read: HTTP 403.'; items = $null }
        $entry = ConvertTo-SfEntry $reads
        $entry.Contains('leftOutIssues') | Should -BeTrue
        $null -eq $entry.leftOutIssues | Should -BeTrue
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'when the settings file is not known, no issue is left out: <What>' -ForEach @(
        @{ What = 'the read failed'; Read = @{ result = 'failed'; readAt = '2026-11-28T12:00:04Z'; reason = 'GitHub refused the read: HTTP 500.'; text = $null } }
        @{ What = 'there is no file'; Read = @{ result = 'none'; readAt = '2026-11-28T12:00:04Z'; reason = $null; text = $null } }
        @{ What = 'the reader refuses the file'; Read = @{ result = 'ok'; readAt = '2026-11-28T12:00:04Z'; reason = $null; text = '{ "schemaVersion": 10, "controlIssue": 42, "coordinator": { "lockIssue": 43 } }' } }
    ) {
        # Hard rule 13: a real job never disappears in silence. The refused
        # file names real jobs, so a reader that trusts it loses them.
        $reads = New-SfControlReads
        $reads.settings = $Read
        $entry = ConvertTo-SfEntry $reads
        $entry.settings.result | Should -Not -Be 'ok'
        @($entry.jobs.issue) | Should -Be @(42, 43, 8, 9)
        @($entry.leftOutIssues).Count | Should -Be 0
        Test-SfSnapshotJson (Merge-SfSnapshot $null $entry) | Should -BeTrue
    }

    It 'the reads ask GitHub for no comments of the two issues, and for no CI result of a pull request that closes only them' {
        # The lock issue holds the claim and release comments of every run.
        $script:control = New-SfControlReads
        $script:asked = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName SoftwareFactory Invoke-SfAppSnapshotRead {
            $script:asked.Add($Path)
            $ok = $true
            $data = if ($Path -ceq 'repos/contoso/target') { @{ default_branch = 'trunk' } }
            elseif ($Path -like '*/contents/.factory/settings.json*') { @{ encoding = 'base64'; content = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($script:control.settings.text)) } }
            elseif ($Path -like '*/contents/*') { $ok = $false; $null }
            elseif ($Path -like '*/issues[?]*') { $ok = $null -ne $script:control.issues.items; $script:control.issues.items }
            elseif ($Path -like '*/pulls[?]*') { $script:control.pulls.items }
            else { @() }
            [pscustomobject]@{ Ok = $ok; Data = $data; Reason = $(if (-not $ok) { 'GitHub refused the read: HTTP 403.' }); NotFound = $false }
        }
        $heads = { @($script:asked | Where-Object { $_ -like '*actions/runs[?]head_sha=*' } | ForEach-Object { $_ -replace '.*head_sha=0*([0-9]+)&.*', '$1' }) }
        $null = InModuleScope SoftwareFactory { Read-SfAppSnapshotReads -Repository 'contoso/target' }
        @($script:asked | Where-Object { $_ -like '*/comments[?]*' }) | Should -Be @(
            'repos/contoso/target/issues/42/comments?per_page=100', 'repos/contoso/target/issues/43/comments?per_page=100')
        & $heads | Should -Be @('2222222222222222222222222222222222222222', '71')
        # With no issues read, the rule for the pull requests stays.
        $script:asked.Clear()
        $script:control.issues.items = $null
        $null = InModuleScope SoftwareFactory { Read-SfAppSnapshotReads -Repository 'contoso/target' }
        & $heads | Should -Be @('2222222222222222222222222222222222222222', '6666666666666666666666666666666666666666', '71')
    }

    It 'the count of requests starts again at each read: Start-SfApp makes many reads in one process (SF-APP-ONE-JOB-1)' {
        Mock -ModuleName SoftwareFactory Invoke-SfAppSnapshotRead {
            # The counter is the module's own, as the real read counts.
            InModuleScope SoftwareFactory { $script:SfAppReadRequests++ }
            [pscustomobject]@{ Ok = $false; Data = $null; Reason = 'GitHub refused the read: HTTP 403.'; NotFound = $false }
        }
        $counts = @(1..2 | ForEach-Object { InModuleScope SoftwareFactory { (Read-SfAppSnapshotReads -Repository 'contoso/target').gitHubRequests } })
        $counts[0] | Should -BeGreaterThan 2
        $counts[1] | Should -Be $counts[0]
    }
}

Describe 'app snapshot: one file for several repositories' {

    It 'adds a new repository and replaces the same one' {
        $first = ConvertTo-SfEntry (New-SfReads)
        $json = Merge-SfSnapshot $null $first
        $other = ConvertTo-SfEntry (New-SfReads)
        $other.repository = 'contoso/second-target'
        $json = Merge-SfSnapshot $json $other
        $again = ConvertTo-SfEntry (New-SfReads)
        $again.repository = 'Contoso/Target'
        $again.readAt = '2026-11-28T13:00:00Z'
        $json = Merge-SfSnapshot $json $again
        $doc = $json | ConvertFrom-Json -AsHashtable
        @($doc.repositories.repository) | Should -Be @('Contoso/Target', 'contoso/second-target')
        # The file is read again on each merge, and ConvertFrom-Json makes a
        # [datetime] of each time: the text written must still be the schema's.
        $json | Should -Match '"readAt": "2026-11-28T13:00:00Z"'
        $json | Should -Match '"readAt": "2026-11-28T12:00:00Z"' -Because 'the entry kept from the old file keeps its time as text'
        $json | Should -Not -Match '\.0000000'
    }

    It 'turns a [datetime] of any kind back into the schema''s UTC text' {
        # ConvertFrom-Json makes a local [datetime] of a time with an offset;
        # ConvertTo-Json would then write the offset, which the schema refuses.
        InModuleScope SoftwareFactory {
            $local = [datetimeoffset]::Parse('2026-11-28T14:00:00+02:00').LocalDateTime
            $out = ConvertTo-SfAppPlainValue @{ a = @(@{ t = $local }) }
            $out['a'][0]['t'] | Should -Be '2026-11-28T12:00:00Z'
        }
    }

    It 'refuses to write over a file of another schema version, by name' {
        { Merge-SfSnapshot '{ "schemaVersion": 5, "repositories": [] }' (ConvertTo-SfEntry (New-SfReads)) } | Should -Throw '*schema version 5. This tool writes version 4*'
    }

    It 'moves a version 1 file to version 4, and keeps its other repositories (SF-CONTROL-ISSUE-JOBS-1)' {
        # The tool that wrote version 1 left no issue out: an empty list where
        # the jobs are known, and null where the issues were not read.
        $old = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-snapshot.json')) | ConvertFrom-Json -AsHashtable
        $old.schemaVersion = 1
        foreach ($r in $old.repositories) { $r.Remove('leftOutIssues') }
        $entry = ConvertTo-SfEntry (New-SfReads)
        $entry.repository = 'contoso/third-target'
        $json = Merge-SfSnapshot ($old | ConvertTo-Json -Depth 40) $entry
        Test-SfSnapshotJson $json | Should -BeTrue
        $doc = $json | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 4
        @($doc.repositories.repository) | Should -Be @('contoso/target', 'contoso/second-target', 'contoso/third-target')
        @($doc.repositories[0].jobs).Count | Should -Be 8
        $null -eq $doc.repositories[0].leftOutIssues | Should -BeFalse
        @($doc.repositories[0].leftOutIssues).Count | Should -Be 0
        $null -eq $doc.repositories[1].leftOutIssues | Should -BeTrue
    }

    It 'keeps the issues left out of another repository in a file of this version' {
        $first = ConvertTo-SfEntry (New-SfReads)
        $first.leftOutIssues = @([ordered]@{ issue = 9; link = 'https://github.com/contoso/target/issues/9'; reason = 'Why.' })
        $other = ConvertTo-SfEntry (New-SfReads)
        $other.repository = 'contoso/second-target'
        $doc = (Merge-SfSnapshot (Merge-SfSnapshot $null $first) $other) | ConvertFrom-Json -AsHashtable
        @($doc.repositories[0].leftOutIssues.issue) | Should -Be @(9)
    }

    It 'moves a version 2 file to version 4: what that version did not hold is null, and an entry of this version keeps it (SF-APP-ONE-JOB-1)' {
        $sample = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-snapshot.json'))
        $old = $sample | ConvertFrom-Json -AsHashtable
        $old.schemaVersion = 2
        foreach ($r in $old.repositories) {
            $r.Remove('gitHubRequests')
            foreach ($j in @($r.jobs)) { if ($j) { $j.Remove('events'); $j.Remove('pullRequest') } }
            foreach ($q in @($r.pullRequests)) { if ($q) { foreach ($run in @($q.ciResultRuns)) { if ($run) { $run.Remove('completedAt') } } } }
        }
        $entry = ConvertTo-SfEntry (New-SfReads)
        $entry.repository = 'contoso/third-target'
        $json = Merge-SfSnapshot ($old | ConvertTo-Json -Depth 40) $entry
        Test-SfSnapshotJson $json | Should -BeTrue
        $doc = $json | ConvertFrom-Json -AsHashtable
        $doc.repositories[0].Contains('gitHubRequests') | Should -BeTrue
        $doc.repositories[0].gitHubRequests | Should -BeNullOrEmpty
        @($doc.repositories[0].jobs | Where-Object { $null -ne $_.events }).Count | Should -Be 0
        @($doc.repositories[0].jobs.pullRequest.result | Select-Object -Unique) | Should -Be @('not-known')
        @($doc.repositories[0].pullRequests.ciResultRuns | Where-Object { $null -ne $_.completedAt }).Count | Should -Be 0
        $kept = (Merge-SfSnapshot $sample $entry) | ConvertFrom-Json -AsHashtable
        @($kept.repositories[0].jobs[0].events).Count | Should -BeGreaterThan 5
        $kept.repositories[0].gitHubRequests | Should -Be 27
    }

    It 'moves a version 3 file to version 4: the model of each event is null, and the rest stays (SF-MODEL-NEWEST-1)' {
        $sample = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-snapshot.json'))
        $old = $sample | ConvertFrom-Json -AsHashtable
        $old.schemaVersion = 3
        foreach ($r in $old.repositories) { foreach ($j in @($r.jobs)) { if ($j) { foreach ($e in @($j.events)) { if ($e) { $e.Remove('model') } } } } }
        $old.repositories[0].jobs[1].events = $null
        $entry = ConvertTo-SfEntry (New-SfReads)
        $entry.repository = 'contoso/third-target'
        $json = Merge-SfSnapshot ($old | ConvertTo-Json -Depth 40) $entry
        Test-SfSnapshotJson $json | Should -BeTrue
        $doc = $json | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 4
        $doc.repositories[0].gitHubRequests | Should -Be 27
        @($doc.repositories[0].jobs[0].events).Count | Should -Be @($old.repositories[0].jobs[0].events).Count
        @($doc.repositories[0].jobs[0].events | Where-Object { $_.session }).Count | Should -BeGreaterThan 0
        @($doc.repositories[0].jobs[0].events | Where-Object { $_.model }).Count | Should -Be 0
        $null -eq $doc.repositories[0].jobs[1].events | Should -BeTrue
        $kept = (Merge-SfSnapshot $sample $entry) | ConvertFrom-Json -AsHashtable
        @($kept.repositories[0].jobs[0].events | Where-Object { $_.model }).Count | Should -BeGreaterThan 0
    }

    It 'refuses to write over a file that is not JSON' {
        { Merge-SfSnapshot '{ broken' (ConvertTo-SfEntry (New-SfReads)) } | Should -Throw '*not valid JSON*'
    }

    It 'refuses to write a document the schema refuses' {
        $entry = ConvertTo-SfEntry (New-SfReads)
        $entry.readAt = 'yesterday'
        { Merge-SfSnapshot $null $entry } | Should -Throw '*app-snapshot schema refuses*'
    }
}

Describe 'app snapshot: the tool, with a stand-in for gh' {

    BeforeAll {
        $script:tool = Join-Path $script:repoRoot 'tools/Export-SfAppSnapshot.ps1'
        $sha = '2222222222222222222222222222222222222222'
        $b64 = { param($t) [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($t)) }
        $issue42 = New-SfIssue -Number 42 -Labels 'factory:review'
        $issue43 = New-SfIssue -Number 43 -Labels 'factory:ready'
        # Each answer by the path gh is asked for. A paged list answers with
        # two pages, so a tool that reads one page loses job #43.
        $script:pullText = 'Closes #42'
        $script:answers = @{
            'repos/contoso/target/issues?state=all&per_page=100'           = @{ code = 0; out = (ConvertTo-Json -Depth 10 -InputObject @(@($issue42), @($issue43))) }
            'repos/contoso/target/issues/42/comments?per_page=100'         = @{ code = 0; out = (ConvertTo-Json -Depth 10 -InputObject @(, @((New-SfComment -Body (New-SfStatusBody))))) }
            'repos/contoso/target/issues/43/comments?per_page=100'         = @{ code = 1; err = 'gh: Resource not accessible by integration (HTTP 403)' }
            'repos/contoso/target/pulls?state=all&per_page=100'            = @{ code = 0; out = (ConvertTo-Json -Depth 10 -InputObject @(, @(@{ number = 50; title = 't'; html_url = 'https://github.com/contoso/target/pull/50'; state = 'open'; draft = $true; merged_at = $null; body = $script:pullText; head = (New-SfHead 'factory/job-42' $sha); base = (New-SfBase) }))) }
            # SF-CI-RESULT-READ-1: the workflow runs of the head, then the jobs of each run.
            "repos/contoso/target/actions/runs?head_sha=$sha&per_page=100" = @{ code = 0; out = (ConvertTo-Json -Depth 10 -InputObject @(@{ total_count = 1; workflow_runs = @(@{ id = 5; path = '.github/workflows/ci.yml'; event = 'pull_request'; head_sha = $sha; status = 'in_progress'; conclusion = $null; run_attempt = 1 }) })) }
            'repos/contoso/target/actions/runs/5/jobs?filter=latest&per_page=100' = @{ code = 0; out = (ConvertTo-Json -Depth 10 -InputObject @(@{ total_count = 1; jobs = @(@{ id = 9; run_id = 5; run_attempt = 1; head_sha = $sha; name = 'CI result'; status = 'in_progress'; conclusion = $null; html_url = 'https://github.com/contoso/target/actions/runs/5/job/9' }) })) }
            # The default branch is not named main here, so a tool that reads
            # another branch, or none, finds no answer.
            'repos/contoso/target'                                         = @{ code = 0; out = (@{ full_name = 'contoso/target'; default_branch = 'trunk' } | ConvertTo-Json) }
            'repos/contoso/target/contents/.factory/settings.json?ref=trunk' = @{ code = 0; out = (@{ encoding = 'base64'; content = (& $b64 $script:settingsText) } | ConvertTo-Json) }
            'repos/contoso/target/contents/.factory/work-types.json?ref=trunk' = @{ code = 1; err = 'gh: Not Found (HTTP 404)' }
        }
        $global:SfFakeGhAnswers = $script:answers
        $global:SfFakeGhAsked = [System.Collections.Generic.List[string]]::new()
        # The stand-in takes the place of the guard's gh for this block only.
        function global:gh {
            # A real gh writes its error to stderr, which 2>&1 turns into a
            # record and never into a stop. The reads now run in the module
            # (SF-APP-LOCAL-1), where this global function does not see the
            # caller's Continue, so it says Continue itself, as gh behaves.
            $ErrorActionPreference = 'Continue'
            $path = [string]$args[-1]
            $global:SfFakeGhAsked.Add((($args | ForEach-Object { [string]$_ }) -join ' '))
            $answer = $global:SfFakeGhAnswers[$path]
            if (-not $answer) { $global:LASTEXITCODE = 1; Write-Error "gh: no stand-in answer for $path"; return }
            if ($answer.code) { $global:LASTEXITCODE = $answer.code; Write-Error $answer.err; return }
            $global:LASTEXITCODE = 0
            $answer.out
        }
        $script:out = Join-Path $TestDrive 'snapshot.json'
        & $script:tool -Repository 'contoso/target' -OutFile $script:out
        $script:written = [System.IO.File]::ReadAllText($script:out)
        $script:doc = $script:written | ConvertFrom-Json -AsHashtable
    }

    AfterAll {
        Remove-Item -Path function:global:gh -ErrorAction Ignore
        Remove-Variable -Name SfFakeGhAnswers, SfFakeGhAsked -Scope Global -ErrorAction Ignore
        Block-SfExternalCalls
    }

    It 'writes a document the schema accepts' {
        Test-SfSnapshotJson $script:written | Should -BeTrue
    }

    It 'asks for every page of each list' {
        @($global:SfFakeGhAsked | Where-Object { $_ -like '*issues?state=all*' }) | Should -BeLike '*--paginate --slurp*'
        @($script:doc.repositories[0].jobs.issue) | Should -Be @(42, 43)
    }

    It 'counts the requests to GitHub, one for each page (SF-APP-ONE-JOB-1)' {
        # The issues list has two pages, so one request more than gh calls.
        $script:doc.repositories[0].gitHubRequests | Should -Be 10
    }

    It 'gives the events of each job, and null when GitHub did not give its comments (SF-APP-ONE-JOB-1)' {
        $jobs = $script:doc.repositories[0].jobs
        $null -eq $jobs[0].events | Should -BeFalse
        @($jobs[0].events).Count | Should -Be 0
        $null -eq $jobs[1].events | Should -BeTrue
    }

    It 'reads only GitHub: every call is gh api with a GET' {
        # SF-RETRY-1: the reads go through Invoke-SfGitHubCall, which names
        # the method GET and asks for the headers of a read that is not paged.
        @($global:SfFakeGhAsked).Count | Should -BeGreaterThan 5
        @($global:SfFakeGhAsked | Where-Object { $_ -notlike 'api --method GET *' }) | Should -BeNullOrEmpty
        @($global:SfFakeGhAsked | Where-Object { $_ -match '(?i)-X |--method (?!GET )|-f |--field|--input' }) | Should -BeNullOrEmpty
    }

    It 'reads the settings file and the registry from the default branch the repository names' {
        @($global:SfFakeGhAsked | Where-Object { $_ -like '*contents/.factory/*' }) | Should -Be @(
            'api --method GET -H Accept: application/vnd.github+json -H X-GitHub-Api-Version: 2022-11-28 --include repos/contoso/target/contents/.factory/settings.json?ref=trunk',
            'api --method GET -H Accept: application/vnd.github+json -H X-GitHub-Api-Version: 2022-11-28 --include repos/contoso/target/contents/.factory/work-types.json?ref=trunk')
    }

    It 'with no default branch name, the files are a failed read, never a guess' {
        $global:SfFakeGhAnswers = $script:answers.Clone()
        # SF-RETRY-1: a status the boundary does not retry, because the tool
        # imports the module again and so the wait cannot be mocked here.
        $global:SfFakeGhAnswers['repos/contoso/target'] = @{ code = 1; err = 'gh: Resource not accessible by integration (HTTP 403)' }
        $other = Join-Path $TestDrive 'no-branch.json'
        try { & $script:tool -Repository 'contoso/target' -OutFile $other }
        finally { $global:SfFakeGhAnswers = $script:answers }
        $doc = [System.IO.File]::ReadAllText($other) | ConvertFrom-Json -AsHashtable
        $doc.repositories[0].reads.settings.result | Should -Be 'failed'
        $doc.repositories[0].reads.settings.reason | Should -BeLike '*default branch is not known*HTTP 403*'
        $doc.repositories[0].settings.result | Should -Be 'not-known'
    }

    It 'reads the CI result runs of the pull request of a job also when its text closes no issue (SF-APP-ONE-JOB-1)' {
        # The answers of this block have the text of pull request 50 in one line.
        $global:SfFakeGhAnswers = $script:answers.Clone()
        $page = $global:SfFakeGhAnswers['repos/contoso/target/pulls?state=all&per_page=100'].out
        $page.Contains($script:pullText) | Should -BeTrue
        $global:SfFakeGhAnswers['repos/contoso/target/pulls?state=all&per_page=100'] = @{ code = 0; out = $page.Replace($script:pullText, 'No word.') }
        $other = Join-Path $TestDrive 'no-closes.json'
        try { & $script:tool -Repository 'contoso/target' -OutFile $other }
        finally { $global:SfFakeGhAnswers = $script:answers }
        $doc = [System.IO.File]::ReadAllText($other) | ConvertFrom-Json -AsHashtable
        $doc.repositories[0].jobs[0].pullRequest.number | Should -Be 50
        $doc.repositories[0].pullRequests[0].ciResultRuns[0].status | Should -Be 'in_progress'
    }

    It 'a failed read of the jobs of one workflow run makes the CI result runs of that pull request a failed read, never a part (SF-CI-RESULT-READ-1)' {
        $global:SfFakeGhAnswers = $script:answers.Clone()
        $global:SfFakeGhAnswers['repos/contoso/target/actions/runs/5/jobs?filter=latest&per_page=100'] = @{ code = 1; err = 'gh: Resource not accessible by integration (HTTP 403)' }
        $other = Join-Path $TestDrive 'no-jobs.json'
        try { & $script:tool -Repository 'contoso/target' -OutFile $other }
        finally { $global:SfFakeGhAnswers = $script:answers }
        $doc = [System.IO.File]::ReadAllText($other) | ConvertFrom-Json -AsHashtable
        $null -eq $doc.repositories[0].pullRequests[0].ciResultRuns | Should -BeTrue
        $doc.repositories[0].reads.ciResultRuns.result | Should -Be 'failed'
        $doc.repositories[0].reads.ciResultRuns.reason | Should -Be 'GitHub did not give the CI result runs of pull request #50.'
    }

    It 'a jobs page with no jobs field makes the CI result runs of that pull request a failed read, never "no CI result job yet" (SF-APP-CI-READ-WORDS-1)' {
        $global:SfFakeGhAnswers = $script:answers.Clone()
        $global:SfFakeGhAnswers['repos/contoso/target/actions/runs/5/jobs?filter=latest&per_page=100'] = @{ code = 0; out = (ConvertTo-Json -Depth 10 -InputObject @(, @{ total_count = 0 })) }
        $other = Join-Path $TestDrive 'no-jobs-field.json'
        try {
            & $script:tool -Repository 'contoso/target' -OutFile $other
            # The read itself must fail by the paged-list rule, at the jobs
            # page. A read that failed for another cause further on (a
            # workflow run with no id) would give the same document, so the
            # document alone cannot show which rule refused (review of
            # SF-APP-CI-READ-WORDS-1).
            $read = InModuleScope SoftwareFactory { Read-SfAppCiResultRuns -Repository 'contoso/target' -Commit '2222222222222222222222222222222222222222' }
        }
        finally { $global:SfFakeGhAnswers = $script:answers }
        $read.result | Should -Be 'failed'
        $read.reason | Should -BeExactly 'GitHub gave a page with no jobs for GET repos/contoso/target/actions/runs/5/jobs?filter=latest&per_page=100.'
        $doc = [System.IO.File]::ReadAllText($other) | ConvertFrom-Json -AsHashtable
        $null -eq $doc.repositories[0].pullRequests[0].ciResultRuns | Should -BeTrue
        $doc.repositories[0].reads.ciResultRuns.result | Should -Be 'failed'
        $doc.repositories[0].reads.ciResultRuns.reason | Should -Be 'GitHub did not give the CI result runs of pull request #50.'
    }

    It 'counts no control issue as a job ticket, and says so when the settings file is not known (SF-CONTROL-ISSUE-JOBS-1)' {
        # target-settings.json names issue 1 as the control and the lock issue.
        $global:SfFakeGhAnswers = $script:answers.Clone()
        $page = ConvertTo-Json -Depth 10 -InputObject @(@((New-SfIssue -Number 42 -Labels 'factory:review')), @((New-SfIssue -Number 1 -Labels 'factory:paused')))
        $global:SfFakeGhAnswers['repos/contoso/target/issues?state=all&per_page=100'] = @{ code = 0; out = $page }
        $global:SfFakeGhAnswers['repos/contoso/target/issues/1/comments?per_page=100'] = @{ code = 0; out = '[[]]' }
        $other = Join-Path $TestDrive 'control.json'
        $unknown = Join-Path $TestDrive 'control-not-known.json'
        try {
            $said = (& $script:tool -Repository 'contoso/target' -OutFile $other 6>&1) -join "`n"
            $global:SfFakeGhAnswers['repos/contoso/target/contents/.factory/settings.json?ref=trunk'] = @{ code = 1; err = 'gh: Not Found (HTTP 404)' }
            $saidUnknown = (& $script:tool -Repository 'contoso/target' -OutFile $unknown 6>&1) -join "`n"
        }
        finally { $global:SfFakeGhAnswers = $script:answers }
        $said | Should -BeLike '*Job tickets: 1.*'
        $said | Should -Not -BeLike '*Control issue and lock issue: Not known.*'
        $saidUnknown | Should -BeLike '*Job tickets: 2.*'
        $saidUnknown | Should -BeLike '*Control issue and lock issue: Not known.*'
        $doc = [System.IO.File]::ReadAllText($unknown) | ConvertFrom-Json -AsHashtable
        @($doc.repositories[0].jobs.issue) | Should -Be @(42, 1)
        $said | Should -Not -BeLike '*label of a job state*' -Because 'the pause is no job state'
    }

    It 'does not write over a damaged version 1 file, and says that the schema refuses it: <What> (SF-CONTROL-ISSUE-JOBS-1)' -ForEach @(
        # The move to version 2 sets a field on each entry it keeps. An entry
        # that is no object gave a raw PowerShell error there.
        @{ What = 'no repositories'; Text = '{"schemaVersion":1}' }
        @{ What = 'repositories is null'; Text = '{"schemaVersion":1,"repositories":null}' }
        @{ What = 'an entry that is null'; Text = '{"schemaVersion":1,"repositories":[null]}' }
        @{ What = 'an entry that is text'; Text = '{"schemaVersion":1,"repositories":["contoso/other"]}' }
        @{ What = 'an entry that is a list'; Text = '{"schemaVersion":1,"repositories":[["contoso/other"]]}' }
        @{ What = 'an entry that is an empty list'; Text = '{"schemaVersion":1,"repositories":[[]]}' }
    ) {
        $damaged = Join-Path $TestDrive 'damaged.json'
        [System.IO.File]::WriteAllText($damaged, $Text)
        { & $script:tool -Repository 'contoso/target' -OutFile $damaged 6>$null } | Should -Throw -ExpectedMessage 'The app-snapshot schema refuses the snapshot. The tool writes nothing: *'
        [System.IO.File]::ReadAllText($damaged) | Should -BeExactly $Text
    }

    It 'names a real job that the settings file names as the control issue (SF-CONTROL-ISSUE-JOBS-1)' {
        $settings = $script:settingsText | ConvertFrom-Json -AsHashtable
        $settings['controlIssue'] = 42
        $global:SfFakeGhAnswers = $script:answers.Clone()
        $global:SfFakeGhAnswers['repos/contoso/target/contents/.factory/settings.json?ref=trunk'] = @{ code = 0; out = (@{ encoding = 'base64'; content = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes(($settings | ConvertTo-Json -Depth 20))) } | ConvertTo-Json) }
        $other = Join-Path $TestDrive 'wrong-control.json'
        try { $said = (& $script:tool -Repository 'contoso/target' -OutFile $other 6>&1) -join "`n" }
        finally { $global:SfFakeGhAnswers = $script:answers }
        $doc = [System.IO.File]::ReadAllText($other) | ConvertFrom-Json -AsHashtable
        @($doc.repositories[0].leftOutIssues.issue) | Should -Be @(42)
        $said | Should -BeLike '*Job tickets: 1.*'
        $said.Contains($doc.repositories[0].leftOutIssues[0].reason) | Should -BeTrue
    }

    It 'says nothing of the control issue when it counts no job ticket: <What> (SF-CONTROL-ISSUE-JOBS-1)' -ForEach @(
        @{ What = 'the issues were not read'; Answer = @{ code = 1; err = 'gh: Resource not accessible by integration (HTTP 403)' }; Count = 'Not known' }
        @{ What = 'there is no issue'; Answer = @{ code = 0; out = '[[]]' }; Count = '0' }
    ) {
        $global:SfFakeGhAnswers = $script:answers.Clone()
        $global:SfFakeGhAnswers['repos/contoso/target/issues?state=all&per_page=100'] = $Answer
        $global:SfFakeGhAnswers['repos/contoso/target/contents/.factory/settings.json?ref=trunk'] = @{ code = 1; err = 'gh: Not Found (HTTP 404)' }
        # With no issues read, the tool asks for the pull request's runs too.
        try { $said = (& $script:tool -Repository 'contoso/target' -OutFile (Join-Path $TestDrive 'no-job.json') 6>&1) -join "`n" }
        finally { $global:SfFakeGhAnswers = $script:answers }
        $said | Should -BeLike "*Job tickets: $Count.*"
        $said | Should -Not -BeLike '*Control issue and lock issue*'
    }

    It 'turns a failed gh call into Not known with its reason' {
        $job43 = $script:doc.repositories[0].jobs | Where-Object issue -eq 43
        $job43.status.result | Should -Be 'not-known'
        $job43.status.reason | Should -BeLike '*HTTP 403*'
    }

    It 'reads a file that is not there as none, and decodes the settings file' {
        $script:doc.repositories[0].registry.result | Should -Be 'none'
        $script:doc.repositories[0].settings.result | Should -Be 'ok'
        ($script:doc.repositories[0].jobs | Where-Object issue -eq 42).status.result | Should -Be 'ok'
    }

    It 'reads the CI result runs of each pull request, from the jobs of the workflow runs of its head, and no check runs' {
        $script:doc.repositories[0].pullRequests[0].ciResultRuns[0].status | Should -Be 'in_progress'
        $script:doc.repositories[0].pullRequests[0].ciResultRuns[0].link | Should -BeExactly 'https://github.com/contoso/target/actions/runs/5/job/9'
        @($global:SfFakeGhAsked | Where-Object { $_ -like '*check-runs*' }) | Should -BeNullOrEmpty
        @($global:SfFakeGhAsked | Where-Object { $_ -like '*actions/runs/5/jobs?filter=latest*' }) | Should -BeLike '*--paginate --slurp*'
        $script:doc.repositories[0].pullRequests[0].draft | Should -BeTrue
    }
}
