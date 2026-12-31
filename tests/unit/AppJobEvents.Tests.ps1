#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-APP-ONE-JOB-1: what happened to one job, for the app (design section 11,
# One job from its start to its merge). Get-SfAppJobEvent turns the records on
# a job ticket into the events of the app snapshot.
#
# The fixture is the first real job, with its times kept and every login, id,
# token and commit replaced. tests/js/app-one-job.test.js shows the same events.
#
# What is proven here:
# - the events of the real job are the events of the fixture, and the
#   app-snapshot schema takes them;
# - only the accounts of the settings file make an event: a stranger's comment
#   in the exact form of a record makes none;
# - a record that changed after it was made is unreadable, never its new words;
# - the findings are counted, or not known, never a lower count;
# - the session link is one strict form, from a claim that counts.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    $script:fixtureText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-events/job-11.json'))
    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:link = 'https://claude.ai/code/session_Example01ABCDEF'

    # -NoEnumerate: a list with one item stays a list. Times stay as
    # ConvertFrom-Json gives them, as in the real read.
    function Get-SfFixture { $script:fixtureText | ConvertFrom-Json -AsHashtable -NoEnumerate }
    function Get-SfEvents {
        param([Parameter(Mandatory)][hashtable]$Fixture, [string]$Now = '2026-12-30T22:00:00Z', [switch]$NoRegistry, [switch]$NoSettings, [switch]$Raw)
        $settings = if ($NoSettings) { $null } else { @{ trustedSources = $Fixture.trustedSources; owners = $Fixture.owners } }
        $answer = InModuleScope SoftwareFactory -Parameters @{ f = $Fixture; s = $settings; r = $(if ($NoRegistry) { $null } else { $script:registryText }); now = $Now } {
            param($f, $s, $r, $now)
            $registry = if ($r) { (ConvertFrom-SfWorkTypeRegistry -Json $r).Registry } else { $null }
            Get-SfAppJobEvent -Comments $f.comments -Issue $f.issue -Title $f.title -Settings $s -Registry $registry -Now ([DateTimeOffset]$now)
        }
        if ($Raw) { return $answer }
        $answer.Events
    }
    function Get-SfKinds { param([object[]]$Events) @($Events | ForEach-Object { "$($_.kind) $($_.worker) $($_.round)".Trim() }) }
    function Add-SfFixtureComment {
        param([hashtable]$Fixture, [string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][string]$App = 'claude', [string]$At = '2026-12-30T21:20:00Z', [string]$Changed)
        $time = ([datetime]$At).ToUniversalTime()
        $Fixture.comments = @($Fixture.comments) + @{
            id = 9000 + @($Fixture.comments).Count; html_url = 'https://github.com/contoso/link-check/issues/11#issuecomment-9000'
            user = @{ login = $Login }; performed_via_github_app = $(if ($App) { @{ slug = $App } } else { $null })
            created_at = $time; updated_at = $(if ($Changed) { ([datetime]$Changed).ToUniversalTime() } else { $time }); body = $Body
        }
    }
    function Get-SfFindings {
        param([string]$Body, [string]$Verdict = 'FIX FIRST')
        $out = InModuleScope SoftwareFactory -Parameters @{ b = $Body; v = $Verdict } { param($b, $v) @{ List = (Get-SfAppRecordFinding -Body $b -Verdict $v) } }
        if ($null -eq $out.List) { return 'not known' }
        (@($out.List | ForEach-Object { "$(if ($_.part) { "$($_.part) " })$($_.impact)=$($_.text)" }) -join '|')
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the events of the first real job' {

    It 'are the events of the fixture, which the page shows too' {
        $f = Get-SfFixture
        $events = Get-SfEvents $f
        @($events).Count | Should -Be 14
        (ConvertTo-Json -InputObject @($events) -Depth 10) | Should -BeExactly (ConvertTo-Json -InputObject @($f.events | ForEach-Object {
                    $copy = [ordered]@{}
                    foreach ($k in $events[0].Keys) { $copy[$k] = InModuleScope SoftwareFactory -Parameters @{ v = $_[$k] } { param($v) ConvertTo-SfAppPlainValue $v } }
                    $copy
                }) -Depth 10)
    }

    It 'say who worked when, that one session was extra, and what the review found' {
        $events = Get-SfEvents (Get-SfFixture)
        Get-SfKinds $events | Should -Be @('sorted decider', 'started builder 1', 'claimed builder 1', 'ended builder 1', 'started reviewer 1', 'claimed reviewer 1', 'verdict reviewer 1',
            'started builder 2', 'claimed builder 2', 'extra-session builder 2', 'ended builder 2', 'started reviewer 2', 'claimed reviewer 2', 'verdict reviewer 2')
        $events[0].facts.complexity | Should -BeExactly 'simple'
        $events[3].startedAt | Should -BeExactly '2026-12-30T20:59:04Z'
        $events[3].at | Should -BeExactly '2026-12-30T21:02:30Z'
        # The page puts the claims and the end of one worker in one row by this
        # time: a second worker of the same round has another one.
        $events[2].startedAt | Should -BeExactly $events[1].at
        $events[9].startedAt | Should -BeExactly $events[7].at
        $events[3].tests | Should -BeLike 'passed.*110 tests passed*'
        $events[6].verdict | Should -BeExactly 'FIX FIRST'
        @($events[6].findings.impact) | Should -Be @('Medium', 'Low')
        $events[13].verdict | Should -BeExactly 'SHIP'
        @($events | Where-Object session).Count | Should -Be 0 -Because 'this job is from before the session line'
    }

    It 'go into the snapshot, and the schema takes them' {
        $f = Get-SfFixture
        $entry = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-snapshot.json')) | ConvertFrom-Json -AsHashtable
        $entry.repositories[0].jobs[0].events = @(Get-SfEvents $f)
        $json = InModuleScope SoftwareFactory -Parameters @{ e = $entry.repositories[0] } { param($e) Merge-SfAppSnapshot -ExistingJson $null -Entry (ConvertTo-SfAppPlainValue $e) }
        $json | Should -BeLike '*extra-session*'
    }
}

Describe 'who can make an event' {

    It 'a stranger''s <What> makes no event' -ForEach @(
        @{ What = 'start record'; Body = 'start worker builder round 3 commit none type claude-cloud-builder' }
        @{ What = 'end record'; Body = 'end worker builder round 2 commit ac25ccc000000000000000000000000000000000 result failed' }
        @{ What = 'claim'; Body = "claim worker reviewer round 2 commit 73e8a08000000000000000000000000000000000 type claude-cloud-reviewer token $('7' * 32)`nSession: https://claude.ai/code/session_Stranger01" }
        @{ What = 'verdict'; Body = "Verdict: FIX FIRST`n- a.ps1:1 - Bad. Impact: High.`n<!-- software-factory:record kind=reviewer commit=73e8a08000000000000000000000000000000000 -->" }
        @{ What = 'decider answer'; Body = "<!-- software-factory:job-facts-answer -->`nx`n<!-- /software-factory:job-facts-answer -->" }
    ) {
        $f = Get-SfFixture
        $before = Get-SfKinds (Get-SfEvents $f)
        Add-SfFixtureComment $f -Body $Body -Login 'contoso-stranger' -App $null
        Get-SfKinds (Get-SfEvents $f) | Should -Be $before
    }

    It 'with no settings file the events are not known: null, never an empty list' {
        $null -eq (Get-SfEvents (Get-SfFixture) -NoSettings -Raw).Events | Should -BeTrue
    }

    It 'a job with no record has an empty list' {
        $f = Get-SfFixture
        $f.comments = @()
        $events = (Get-SfEvents $f -Raw).Events
        $null -eq $events | Should -BeFalse
        @($events).Count | Should -Be 0
    }

    It 'a comment with no id makes the events not known' {
        $f = Get-SfFixture
        $f.comments[1].Remove('id')
        $null -eq (Get-SfEvents $f -Raw).Events | Should -BeTrue
    }

    It 'a record with no time makes the events not known, so the snapshot stays valid' {
        $f = Get-SfFixture
        $f.comments[4].Remove('created_at')
        $null -eq (Get-SfEvents $f -Raw).Events | Should -BeTrue
    }
}

Describe 'a record that nobody can trust any more' {

    It 'a verdict that changed after it was made is unreadable, and every other event stays' {
        $f = Get-SfFixture
        $f.comments[16].updated_at = ([datetime]'2026-12-30T21:40:00Z').ToUniversalTime()
        $events = Get-SfEvents $f
        @($events).Count | Should -Be 14
        $events[13].kind | Should -BeExactly 'unreadable'
        $events[13].worker | Should -BeExactly 'reviewer'
        $events[13].verdict | Should -BeNullOrEmpty
        @($events | Where-Object kind -EQ 'verdict').Count | Should -Be 1
        ($events | Where-Object { $_.kind -eq 'started' } | Select-Object -Last 1).state | Should -BeExactly 'not-known' -Because 'the coordinator cannot read the workers of this job'
    }

    It 'an end record that changed after it was made is unreadable, and its worker has no end' {
        $f = Get-SfFixture
        $f.comments[6].updated_at = ([datetime]'2026-12-30T21:40:00Z').ToUniversalTime()
        $events = Get-SfEvents $f
        $events[3].kind | Should -BeExactly 'unreadable'
        $events[3].round | Should -Be 1
        $events[3].tests | Should -BeNullOrEmpty
        @($events | Where-Object kind -EQ 'ended').Count | Should -Be 1
    }

    It 'a decider answer that changed after it was made is unreadable' {
        $f = Get-SfFixture
        $f.comments[3].updated_at = ([datetime]'2026-12-30T21:40:00Z').ToUniversalTime()
        $events = Get-SfEvents $f
        $events[0].kind | Should -BeExactly 'unreadable'
        $events[0].worker | Should -BeExactly 'decider'
        $events[0].facts | Should -BeNullOrEmpty
    }

    It 'two verdicts on one commit that do not agree are both shown' {
        $f = Get-SfFixture
        Add-SfFixtureComment $f -Body "Verdict: FIX FIRST`n- a.ps1:1 - It breaks. Impact: High.`n<!-- software-factory:record kind=reviewer commit=73e8a08000000000000000000000000000000000 -->"
        $events = Get-SfEvents $f
        @($events | Select-Object -Last 2 | ForEach-Object verdict) | Should -Be @('SHIP', 'FIX FIRST')
    }
}

Describe 'the worker of a verdict' {

    It 'is the reviewer that started for that commit, also when a later reviewer started for another one' {
        $f = Get-SfFixture
        Add-SfFixtureComment $f -Body "Verdict: FIX FIRST`n- a.ps1:1 - It breaks. Impact: High.`n<!-- software-factory:record kind=reviewer commit=ac25ccc000000000000000000000000000000000 -->"
        $last = Get-SfEvents $f | Select-Object -Last 1
        $last.commit | Should -BeLike 'ac25ccc*'
        $last.round | Should -Be 1
        $last.startedAt | Should -BeExactly '2026-12-30T21:03:05Z'
    }
}

Describe 'the state of a worker that started' {

    BeforeAll {
        function Get-SfRunningFixture { $f = Get-SfFixture; $f.comments = @($f.comments | Select-Object -First 6); $f }
    }

    It 'is <State> when <What>' -ForEach @(
        @{ What = 'it has no end record and has time'; State = 'running'; Now = '2026-12-30T21:10:00Z' }
        @{ What = 'its time limit went by'; State = 'past-limit'; Now = '2027-01-09T21:10:00Z' }
        @{ What = 'the registry is not known'; State = 'not-known'; Now = '2026-12-30T21:10:00Z'; NoRegistry = $true }
    ) {
        $events = Get-SfEvents (Get-SfRunningFixture) -Now $Now -NoRegistry:([bool]$NoRegistry)
        ($events | Where-Object kind -EQ 'started').state | Should -BeExactly $State
    }

    It 'an end record with failed says failed' {
        $f = Get-SfRunningFixture
        Add-SfFixtureComment $f -Body 'end worker builder round 1 commit none result failed'
        $end = Get-SfEvents $f | Where-Object kind -EQ 'ended'
        $end.result | Should -BeExactly 'failed'
        $end.tests | Should -BeNullOrEmpty
    }
}

Describe 'the session of a worker' {

    BeforeAll {
        function Get-SfSessionFixture {
            <# The real job, whose claims name a session: -Lines[n] is the second line of claim n. #>
            param([string[]]$Lines)
            $f = Get-SfFixture
            $n = 0
            foreach ($c in $f.comments) {
                if (-not $c.body.StartsWith('claim worker ')) { continue }
                if ($n -lt $Lines.Count -and $Lines[$n]) { $c.body = $c.body.Split("`n")[0] + "`n" + $Lines[$n] + "`n`n---`nA footer." }
                $n++
            }
            $f
        }
    }

    It 'comes from its first claim, and every event of that worker has it' {
        $events = Get-SfEvents (Get-SfSessionFixture -Lines "Session: $script:link")
        @($events | Where-Object { $_.session -ceq $script:link } | ForEach-Object kind) | Should -Be @('started', 'claimed', 'ended')
    }

    It 'the verdict of a reviewer has the session of the reviewer' {
        $events = Get-SfEvents (Get-SfSessionFixture -Lines '', "Session: $script:link")
        @($events | Where-Object { $_.session } | ForEach-Object kind) | Should -Be @('started', 'claimed', 'verdict')
    }

    It 'an extra session has its own link, and never the link of the worker' {
        $events = Get-SfEvents (Get-SfSessionFixture -Lines '', '', "Session: $script:link", 'Session: https://claude.ai/code/session_Extra00000001')
        ($events | Where-Object kind -EQ 'extra-session').session | Should -BeExactly 'https://claude.ai/code/session_Extra00000001'
        ($events | Where-Object { $_.kind -eq 'ended' } | Select-Object -Last 1).session | Should -BeExactly $script:link
    }

    It 'a session that lost one claim and works for another worker is not extra' {
        $events = Get-SfEvents (Get-SfSessionFixture -Lines '', '', "Session: $script:link", 'Session: https://claude.ai/code/session_Second0000001', 'Session: https://claude.ai/code/session_Second0000001')
        @($events | Where-Object kind -EQ 'extra-session').Count | Should -Be 0
    }

    It 'takes no link from <What>' -ForEach @(
        @{ What = 'another host'; Line = 'Session: https://claude.example.com/code/session_Example01ABCDEF' }
        @{ What = 'a host that starts the same'; Line = 'Session: https://claude.ai.example.com/code/session_Example01ABCDEF' }
        @{ What = 'http'; Line = 'Session: http://claude.ai/code/session_Example01ABCDEF' }
        @{ What = 'the cse_ form'; Line = 'Session: https://claude.ai/code/cse_Example01ABCDEF' }
        @{ What = 'a link with a query'; Line = 'Session: https://claude.ai/code/session_Example01ABCDEF?x=1' }
        @{ What = 'a link with markup'; Line = 'Session: https://claude.ai/code/session_Example01"onclick=x' }
        @{ What = 'words after the link'; Line = 'Session: https://claude.ai/code/session_Example01ABCDEF and more' }
        @{ What = 'words before it'; Line = 'The Session: https://claude.ai/code/session_Example01ABCDEF' }
        @{ What = 'the third line'; Line = "x`nSession: https://claude.ai/code/session_Example01ABCDEF" }
        @{ What = 'an id that is too short'; Line = 'Session: https://claude.ai/code/session_Abc' }
    ) {
        @(Get-SfEvents (Get-SfSessionFixture -Lines $Line) | Where-Object session).Count | Should -Be 0
    }

    It 'takes no link from a claim that changed after it was made' {
        $f = Get-SfSessionFixture -Lines "Session: $script:link"
        $f.comments[5].updated_at = ([datetime]'2026-12-30T21:40:00Z').ToUniversalTime()
        @(Get-SfEvents $f | Where-Object session).Count | Should -Be 0
    }

    It 'the reader takes what the writer writes' {
        $body = InModuleScope SoftwareFactory { New-SfWorkerClaimText -Worker @{ kind = 'builder'; round = 1; startCommit = $null; workType = 'claude-cloud-builder' } -Token ('5' * 32) -SessionId 'cse_Example01ABCDEF' }
        $f = Get-SfFixture
        $f.comments[5].body = $body
        (Get-SfEvents $f | Where-Object kind -EQ 'claimed' | Select-Object -First 1).session | Should -BeExactly $script:link
    }
}

Describe 'the model of a worker (SF-MODEL-NEWEST-1)' {

    BeforeAll {
        function Get-SfModelFixture {
            <# The real job, whose claims have more lines: -Rest[n] is the text after the first line of claim n. #>
            param([string[]]$Rest)
            $f = Get-SfFixture
            $n = 0
            foreach ($c in $f.comments) {
                if (-not $c.body.StartsWith('claim worker ')) { continue }
                if ($n -lt $Rest.Count -and $Rest[$n]) { $c.body = $c.body.Split("`n")[0] + "`n" + $Rest[$n] + "`n`n---`nA footer." }
                $n++
            }
            $f
        }
    }

    It 'comes from its first claim, and every event of that worker has it: <What>' -ForEach @(
        @{ What = 'after the session line'; Rest = "Session: https://claude.ai/code/session_Example01ABCDEF`nModel: claude-opus-5-6" }
        @{ What = 'with no session line'; Rest = 'Model: claude-opus-5-6' }
    ) {
        $events = Get-SfEvents (Get-SfModelFixture -Rest $Rest)
        @($events | Where-Object { $_.model -ceq 'claude-opus-5-6' } | ForEach-Object kind) | Should -Be @('started', 'claimed', 'ended')
        @($events | Where-Object { $_.model }).Count | Should -Be 3
    }

    It 'the verdict of a reviewer has the model of the reviewer, and each worker has its own' {
        $events = Get-SfEvents (Get-SfModelFixture -Rest 'Model: claude-opus-5-5', 'Model: claude-opus-5-6')
        ($events | Where-Object kind -EQ 'verdict' | Select-Object -First 1).model | Should -BeExactly 'claude-opus-5-6'
        ($events | Where-Object kind -EQ 'ended' | Select-Object -First 1).model | Should -BeExactly 'claude-opus-5-5'
        ($events | Where-Object kind -EQ 'verdict' | Select-Object -Last 1).model | Should -BeNullOrEmpty
    }

    It 'an extra session has its own model, and never the model of the worker' {
        $events = Get-SfEvents (Get-SfModelFixture -Rest '', '', 'Model: claude-opus-5-6', 'Model: claude-opus-5-5')
        ($events | Where-Object kind -EQ 'extra-session').model | Should -BeExactly 'claude-opus-5-5'
        ($events | Where-Object kind -EQ 'ended' | Select-Object -Last 1).model | Should -BeExactly 'claude-opus-5-6'
    }

    It 'takes no model from <What>' -ForEach @(
        @{ What = 'Not known'; Rest = 'Model: Not known' }
        @{ What = 'another maker'; Rest = 'Model: gpt-6' }
        @{ What = 'capital letters'; Rest = 'Model: Claude Opus 5.6' }
        @{ What = 'words after it'; Rest = 'Model: claude-opus-5-6 and more' }
        @{ What = 'words before it'; Rest = 'The Model: claude-opus-5-6' }
        @{ What = 'another name of the same length'; Rest = 'Other: claude-opus-5-6' }
        @{ What = 'the name in small letters'; Rest = 'model: claude-opus-5-6' }
        @{ What = 'markup'; Rest = 'Model: claude-opus-5-6<b>' }
        @{ What = 'two dashes'; Rest = 'Model: claude--opus' }
        @{ What = 'an id that is too long'; Rest = 'Model: claude-' + 'a' * 58 }
        @{ What = 'the third line after another text'; Rest = "x`nModel: claude-opus-5-6" }
        @{ What = 'the third line after a bad session line'; Rest = "Session: https://claude.example.com/x`nModel: claude-opus-5-6" }
        @{ What = 'the fourth line'; Rest = "Session: https://claude.ai/code/session_Example01ABCDEF`n`nModel: claude-opus-5-6" }
    ) {
        @(Get-SfEvents (Get-SfModelFixture -Rest $Rest) | Where-Object { $_.model }).Count | Should -Be 0
    }

    It 'takes no model from a claim that changed after it was made' {
        $f = Get-SfModelFixture -Rest 'Model: claude-opus-5-6'
        $f.comments[5].updated_at = ([datetime]'2026-12-30T21:40:00Z').ToUniversalTime()
        @(Get-SfEvents $f | Where-Object { $_.model }).Count | Should -Be 0
    }

    It 'the reader takes what the writer writes, with a session line and with none' -ForEach @(@{ Id = 'cse_Example01ABCDEF' }, @{ Id = $null }) {
        $f = Get-SfFixture
        $f.comments[5].body = InModuleScope SoftwareFactory -Parameters @{ i = $Id } { param($i) New-SfWorkerClaimText -Worker @{ kind = 'builder'; round = 1; startCommit = $null; workType = 'claude-cloud-builder' } -Token ('5' * 32) -SessionId $i -Model 'claude-opus-5-6' }
        $claimed = Get-SfEvents $f | Where-Object kind -EQ 'claimed' | Select-Object -First 1
        $claimed.model | Should -BeExactly 'claude-opus-5-6'
        [bool]$claimed.session | Should -Be ([bool]$Id)
    }

    It 'goes into the snapshot, and the schema takes no other form' {
        $entry = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/app-snapshot.json')) | ConvertFrom-Json -AsHashtable
        $entry.repositories[0].jobs[0].events = @(Get-SfEvents (Get-SfModelFixture -Rest 'Model: claude-opus-5-6'))
        $merge = { InModuleScope SoftwareFactory -Parameters @{ e = $entry.repositories[0] } { param($e) Merge-SfAppSnapshot -ExistingJson $null -Entry (ConvertTo-SfAppPlainValue $e) } }
        & $merge | Should -BeLike '*"model": "claude-opus-5-6"*'
        foreach ($bad in 'Claude Opus 5.6', 'claude', 'claude-<b>', ('claude-' + 'a' * 58)) {
            $entry.repositories[0].jobs[0].events[1].model = $bad
            $merge | Should -Throw '*app-snapshot schema refuses*' -Because $bad
        }
    }
}

Describe 'the findings of a verdict record' {

    It '<What>' -ForEach @(
        @{ What = 'one finding with an Impact word at its end'; Body = "Verdict: x`n- src/a.ps1:3 - It breaks. When: always. Impact: High."; Want = 'High=It breaks.' }
        @{ What = 'the short form of the skill'; Body = '- src/a.ps1:3 - medium - Somebody can write. More.'; Want = 'Medium=Somebody can write.' }
        @{ What = 'a file name does not end the sentence'; Body = '- src/a.ps1:3: the file b.md is wrong. Impact: Low'; Want = 'Low=the file b.md is wrong.' }
        @{ What = 'a finding on more than one line'; Body = "1. ``src/a.ps1:3-9`` - It`n   breaks here. Why.`n   **Impact**: Low"; Want = 'Low=It breaks here.' }
        @{ What = 'a list item with no impact is no finding'; Body = "- One is checked.`n- src/a.ps1:3 - It breaks. Impact: Low."; Want = 'Low=It breaks.' }
        @{ What = 'a FIX FIRST with no finding that the reader can read'; Body = 'Something is wrong.'; Want = 'not known' }
        @{ What = 'an impact outside a list item'; Body = "- src/a.ps1:3 - It breaks. Impact: Low.`n`nThe other one. Impact: High."; Want = 'not known' }
        # A finding with no impact makes the count not known, never lower.
        @{ What = 'one of two findings with no impact'; Body = "- src/a.ps1:3 - It breaks. Impact: Low.`n- src/b.ps1:9 - It breaks too."; Want = 'not known' }
        @{ What = 'a finding with two places and no impact'; Body = "- src/a.ps1:3 - It breaks. Impact: Low.`n- src/b.ps1:78, 87-88: it breaks too."; Want = 'not known' }
        @{ What = 'a place in brackets and no impact'; Body = "- src/a.ps1:3 - It breaks. Impact: Low.`n- [src/b.ps1:9](https://example.com/x) It breaks too."; Want = 'not known' }
        @{ What = 'a finding with no impact that is no list item'; Body = "- src/a.ps1:3 - It breaks. Impact: Low.`n`nsrc/b.ps1:9 - It breaks too."; Want = 'not known' }
        @{ What = 'a sentence that is not met, with no impact'; Body = "- src/a.ps1:3 - It breaks. Impact: Low.`n- Sentence 2: no test proves it."; Want = 'not known' }
        @{ What = 'a sentence that is met is no finding'; Body = "- Sentence 1: met. The test proves it.`n- src/a.ps1:3 - It breaks. Impact: Low."; Want = 'Low=It breaks.' }
        @{ What = 'two places, and the text after them'; Body = '- src/a.ps1:78, 87-88: It breaks. Impact: Low.'; Want = 'Low=It breaks.' }
        # The headings of the review-rules skill say what must change.
        @{ What = 'the headings of the report'; Body = "MUST FIX`n- a.ps1:1 - One. Impact: High.`n`n## Note`n`n- b.ps1:2 - Two. Impact: Low.`n`n**ALREADY THERE BEFORE (1):**`n- c.ps1:3 - Three. Impact: Medium.`n`nCHECKED, CLEAN`n- d.ps1:4 is correct.`n`nNEW TRAP KINDS`n- e.ps1:5 is one kind."; Want = 'must-fix High=One.|note Low=Two.|already-there Medium=Three.' }
        @{ What = 'the other headings of the security pass'; Body = "MUST FIX`n- a.ps1:1 - One. Impact: High.`nDROPPED`n- b.ps1:2 is not a defect.`nPERMISSIONS`n- c.yml:3 reads only."; Want = 'must-fix High=One.' }
        @{ What = 'a heading that the reader does not know ends the part'; Body = "MUST FIX`n- a.ps1:1 - One. Impact: High.`n`n## More`n- b.ps1:2 - Two. Impact: Low."; Want = 'must-fix High=One.|Low=Two.' }
        @{ What = 'Findings: ends the part'; Body = "CHECKED, CLEAN`n- a.ps1:1 is correct.`n`nFindings:`n- b.ps1:2 - Two. Impact: Low."; Want = 'Low=Two.' }
        @{ What = 'an item with no place and no impact under MUST FIX'; Body = "MUST FIX`n- a.ps1:1 - One. Impact: High.`n- The page stops."; Want = 'not known' }
        @{ What = 'None under a heading'; Body = "MUST FIX`n- a.ps1:1 - One. Impact: High.`nNOTE`n- None."; Want = 'must-fix High=One.' }
        @{ What = 'a finding on the line of its heading'; Body = "- a.ps1:1 - One. Impact: High.`nMUST FIX: the page stops."; Want = 'not known' }
        @{ What = 'none on the line of its heading'; Body = "MUST FIX`n- a.ps1:1 - One. Impact: High.`n`nNOTE: none."; Want = 'must-fix High=One.' }
        @{ What = 'an impact in a part that holds no finding'; Body = "- a.ps1:1 - One. Impact: High.`nCHECKED, CLEAN`n- b.ps1:2 - Two. Impact: Low."; Want = 'not known' }
    ) {
        Get-SfFindings -Body $Body | Should -BeExactly $Want
    }

    It 'a SHIP with two notes that name no impact is not known, never "no findings"' {
        Get-SfFindings -Body "Verdict: SHIP`n0 to fix, 2 notes.`n`nNOTE`n- src/a.ps1:3 - One.`n- src/b.ps1:4 - Two." -Verdict 'SHIP' | Should -BeExactly 'not known'
    }

    It 'a SHIP with no finding has an empty list, and not a list that is not known' {
        Get-SfFindings -Body "Verdict: SHIP`nAll good." -Verdict 'SHIP' | Should -BeExactly ''
    }

    It 'the tables of what the reviewer read are no findings, also with a file name that holds the words of one' {
        # SF-REVIEW-READS-ALL-1. No empty line before the tables: a row must
        # not become text of the last finding.
        $fence = '`' * 3
        $tables = "${fence}files-read`nfull docs/Impact: High. MUST FIX: x.md`n$fence`n${fence}claims`nproved src/a.ps1:3 <- src/b.ps1:4`n$fence"
        Get-SfFindings -Body "Verdict: SHIP`nAll good.`n$tables" -Verdict 'SHIP' | Should -BeExactly ''
        Get-SfFindings -Body "- a.ps1:1 - One. Impact: Low.`n$tables" | Should -BeExactly 'Low=One.'
    }

    It 'a text is one short line with no control character' {
        $long = Get-SfFindings -Body ('- a.ps1:1 - ' + ('word' + [char]27 + ' ') * 200 + 'Impact: Low.')
        $long.Length | Should -BeLessOrEqual 304
        $long.Contains([char]27) | Should -BeFalse
    }
}
