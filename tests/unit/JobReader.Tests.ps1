#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-STEP-INPUT-1: the pure parts of the coordinator's job reader (design
# section 5, How the coordinator reads a job; section 4, the end record).
#
# Each function here turns what GitHub gave into one part of the step
# table's input. No call leaves the process: the boundary reads are proven
# with the model of GitHub in Coordinator.Tests.ps1. The comments, pull
# requests below have GitHub's field names (REST interface,
# docs.github.com/en/rest, read 2026-11-29), and the sandbox run of this item
# read the same fields from factory-sandbox-new. The workflow runs and jobs
# have the fields recorded in tests/fixtures/merge-proof/sandbox-pr16.json
# (SF-CI-RESULT-READ-1, 2026-12-11).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:headA = 'a' * 40
    $script:headB = 'b' * 40
    $script:sources = @(
        [ordered]@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        [ordered]@{ kind = 'reviewer'; login = 'contoso-reviewer'; performedViaGitHubApp = 'claude' }
        [ordered]@{ kind = 'securityReviewer'; login = 'contoso-security'; performedViaGitHubApp = $null }
    )
    $script:owners = @('contoso-owner')
    $script:settings = InModuleScope SoftwareFactory -Parameters @{ t = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) } { param($t) Read-SfTargetSettings -Json $t }
    $script:registry = InModuleScope SoftwareFactory -Parameters @{ t = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json')) } { param($t) (ConvertFrom-SfWorkTypeRegistry -Json $t).Registry }

    function New-SfComment {
        <# One issue comment in GitHub's shape. -Edited gives it an updated_at after its created_at. #>
        param([long]$Id, [string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][object]$App = $null, [switch]$Edited)
        [ordered]@{
            id                       = $Id
            body                     = $Body
            user                     = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            created_at               = '2026-11-29T12:00:00Z'
            updated_at               = $(if ($Edited) { '2026-11-29T12:05:00Z' } else { '2026-11-29T12:00:00Z' })
            html_url                 = "https://github.com/contoso/target/issues/7#issuecomment-$Id"
        }
    }
    function New-SfLabelEvent {
        <# One label event of the job ticket in GitHub's shape (SF-OWNER-LABEL-RULE-1), by the coordinator unless -Login and -App say otherwise. #>
        param([string]$Name, [string]$Kind = 'labeled', [string]$Login = 'contoso-owner', [AllowNull()][object]$App = 'claude', [string]$At = '2026-11-29T11:00:00Z')
        $script:eventId = 1 + [long]$script:eventId
        [ordered]@{
            id = [long]$script:eventId; event = $Kind; label = [ordered]@{ name = $Name }; actor = [ordered]@{ login = $Login }; created_at = $At
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
        }
    }
    function New-SfStart {
        param([long]$Id, [string]$Kind = 'builder', [int]$Round = 1, [string]$Commit = 'none')
        New-SfComment -Id $Id -Body "start worker $Kind round $Round commit $Commit type claude-code-pc-builder`n`nThe coordinator started the worker." -Login 'contoso-owner' -App 'claude'
    }
    function New-SfRecord {
        <# A verdict record as design section 5 gives it. #>
        param([long]$Id, [string]$Kind, [string]$Verdict, [string]$Commit, [string]$Login, [AllowNull()][object]$App, [switch]$Edited)
        New-SfComment -Id $Id -Body "Verdict: $Verdict`n`n<!-- software-factory:record kind=$Kind commit=$Commit -->" -Login $Login -App $App -Edited:$Edited
    }
    function New-SfPull {
        <# One item of GET repos/{owner}/{repo}/pulls, in GitHub's shape. #>
        param([long]$Number, [string]$State = 'open', [AllowNull()][string]$MergedAt = $null, [string]$Head = ('a' * 40), [string]$Ref = 'factory/job-7', [string]$Base = 'main')
        [ordered]@{
            number    = $Number
            state     = $State
            merged_at = $MergedAt
            html_url  = "https://github.com/contoso/target/pull/$Number"
            head      = [ordered]@{ ref = $Ref; sha = $Head; repo = [ordered]@{ full_name = 'contoso/target' } }
            base      = [ordered]@{ ref = $Base; repo = [ordered]@{ full_name = 'contoso/target'; default_branch = 'main' } }
        }
    }
    function New-SfCiJob {
        <#
            One item of jobs from GET actions/runs/{run_id}/jobs, in GitHub's
            shape (SF-CI-RESULT-READ-1; recorded in
            tests/fixtures/merge-proof/sandbox-pr16.json).
        #>
        param([long]$Run = 100, [string]$Commit = ('a' * 40), [string]$Status = 'completed', [AllowNull()][string]$Conclusion = 'success', [string]$Name = 'CI result', [long]$Id = 1, [long]$Attempt = 1)
        [ordered]@{ id = $Id; run_id = $Run; run_attempt = $Attempt; head_sha = $Commit; name = $Name; status = $Status; conclusion = $Conclusion; html_url = "https://github.com/contoso/target/actions/runs/$Run/job/$Id" }
    }
    function New-SfCiRead {
        <#
            The CI result read of one commit, as Read-SfCoordinatorCiResultRuns
            gives it: GitHub's workflow runs of the commit (each in GitHub's
            shape) and the jobs of each run, by run id as text. -Runs: one
            hashtable for each run, with Id and Event. -Jobs: New-SfCiJob items.
        #>
        param([object[]]$Jobs = @(), [object[]]$Runs = @(@{ Id = 100; Event = 'push' }), [string]$Commit = ('a' * 40))
        $workflowRuns = @(foreach ($r in $Runs) { [ordered]@{ id = [long]$r.Id; path = '.github/workflows/ci.yml'; event = $r.Event; head_sha = $Commit; status = 'completed'; conclusion = 'success'; run_attempt = [long]1 } })
        $runJobs = @{}
        foreach ($r in $Runs) { $runJobs[[string]$r.Id] = @($Jobs | Where-Object { $_.run_id -eq $r.Id }) }
        @{ workflowRuns = $workflowRuns; runJobs = $runJobs }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the end record: one writer, one reader (design section 4)' {
    It 'the start record gives the worker the exact end record line, and the reader reads it back' {
        InModuleScope SoftwareFactory {
            $body = New-SfWorkerStartRecord -Issue 7 -Item 'SF-DEMO-1' -Kind 'builder' -Round 2 -StartCommit ('a' * 40) -WorkType 'claude-code-pc-builder' -StartScript 's' -Findings @()
            $body | Should -Match ([regex]::Escape("End record: end worker builder round 2 commit $('a' * 40) result finished"))
            $line = New-SfWorkerEndLine -Kind 'builder' -Round 2 -StartCommit ('a' * 40) -Result 'finished'
            $line | Should -BeExactly "end worker builder round 2 commit $('a' * 40) result finished"
            $r = ConvertFrom-SfWorkerEndRecord -Body ($line + "`n`nThe builder pushed the branch.`nGenerated by Claude Code")
            $r.kind | Should -BeExactly 'builder'
            $r.round | Should -Be 2
            $r.startCommit | Should -BeExactly ('a' * 40)
            $r.result | Should -BeExactly 'finished'
            $none = ConvertFrom-SfWorkerEndRecord -Body (New-SfWorkerEndLine -Kind 'security-reviewer' -Round 1 -StartCommit $null -Result 'failed')
            $none.startCommit | Should -BeNullOrEmpty
            $none.kind | Should -BeExactly 'security-reviewer'
            $none.result | Should -BeExactly 'failed'
        }
    }

    It 'a line the reader does not know is no end record: <What>' -ForEach @(
        @{ What = 'round 4'; Body = 'end worker builder round 4 commit none result finished' }
        @{ What = 'a word outside the set'; Body = 'end worker builder round 1 commit none result done' }
        @{ What = 'not the first line'; Body = "Note.`nend worker builder round 1 commit none result finished" }
        @{ What = 'a short commit'; Body = 'end worker builder round 1 commit abc123 result finished' }
        @{ What = 'capital letters'; Body = 'End worker builder round 1 commit none result finished' }
        @{ What = 'an unknown kind'; Body = 'end worker planner round 1 commit none result finished' }
        @{ What = 'nothing'; Body = '' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ b = $Body } { param($b) ConvertFrom-SfWorkerEndRecord -Body $b | Should -BeNullOrEmpty }
    }
}

Describe 'the workers: start records and end records (design section 5)' {
    BeforeAll {
        function Get-SfWorkersOf {
            param([object[]]$Comments)
            InModuleScope SoftwareFactory -Parameters @{ c = $Comments; s = $script:sources; o = $script:owners } {
                param($c, $s, $o)
                Get-SfJobWorkers -Comments $c -CoordinatorSources @($s | Where-Object { $_['kind'] -ceq 'coordinator' }) -TrustedSources $s -Owners $o
            }
        }
    }

    It 'a start record with no end record is a worker that runs' {
        $w = Get-SfWorkersOf @(New-SfStart -Id 10)
        $w.Known | Should -BeTrue
        @($w.Workers).Count | Should -Be 1
        $w.Workers[0].kind | Should -BeExactly 'builder'
        $w.Workers[0].round | Should -Be 1
        $w.Workers[0].startCommit | Should -BeNullOrEmpty
        $w.Workers[0].state | Should -BeExactly 'running'
    }

    It 'an owner''s end record after the start record ends the builder: <Result>' -ForEach @(@{ Result = 'finished' }, @{ Result = 'failed' }) {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body "end worker builder round 1 commit none result $Result" -Login 'contoso-owner' -App $null))
        $w.Known | Should -BeTrue
        $w.Workers[0].state | Should -BeExactly $Result
    }

    It 'a builder''s end record through a GitHub App with an owner''s login counts (a routine builder)' {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished' -Login 'contoso-owner' -App 'claude'))
        $w.Workers[0].state | Should -BeExactly 'finished'
    }

    It 'an end record by an account that is not an owner counts for nothing: the builder still runs' {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished' -Login 'contoso-visitor'))
        $w.Known | Should -BeTrue
        $w.Workers[0].state | Should -BeExactly 'running'
    }

    It 'a login compares with its case: an owner''s login in other capitals is not an owner' {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished' -Login 'Contoso-Owner'))
        $w.Workers[0].state | Should -BeExactly 'running'
    }

    It 'a reviewer''s end record counts only from a trusted reviewer source, not from an owner' {
        $start = New-SfStart -Id 10 -Kind 'reviewer' -Commit $script:headA
        $byOwner = New-SfComment -Id 11 -Body "end worker reviewer round 1 commit $script:headA result failed" -Login 'contoso-owner'
        (Get-SfWorkersOf @($start, $byOwner)).Workers[0].state | Should -BeExactly 'running'
        $byReviewer = New-SfComment -Id 12 -Body "end worker reviewer round 1 commit $script:headA result failed" -Login 'contoso-reviewer' -App 'claude'
        (Get-SfWorkersOf @($start, $byReviewer)).Workers[0].state | Should -BeExactly 'failed'
        $secStart = New-SfStart -Id 20 -Kind 'security-reviewer' -Commit $script:headA
        $bySecurity = New-SfComment -Id 21 -Body "end worker security-reviewer round 1 commit $script:headA result finished" -Login 'contoso-security'
        (Get-SfWorkersOf @($secStart, $bySecurity)).Workers[0].state | Should -BeExactly 'finished'
        $secByReviewer = New-SfComment -Id 22 -Body "end worker security-reviewer round 1 commit $script:headA result finished" -Login 'contoso-reviewer' -App 'claude'
        (Get-SfWorkersOf @($secStart, $secByReviewer)).Workers[0].state | Should -BeExactly 'running' -Because 'a source of another kind does not count'
    }

    It 'a start record by an account that is not a coordinator source is no worker' {
        $w = Get-SfWorkersOf @(New-SfComment -Id 10 -Body 'start worker builder round 1 commit none type x' -Login 'contoso-visitor')
        @($w.Workers).Count | Should -Be 0
    }

    It 'an end record pairs only with a start of the same kind, round and commit: <What>' -ForEach @(
        @{ What = 'another round'; End = 'end worker builder round 2 commit none result finished' }
        @{ What = 'another commit'; End = "end worker builder round 1 commit $('b' * 40) result finished" }
        @{ What = 'another kind'; End = 'end worker reviewer round 1 commit none result finished' }
    ) {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body $End -Login 'contoso-reviewer' -App 'claude'), (New-SfComment -Id 12 -Body $End -Login 'contoso-owner'))
        @($w.Workers).Count | Should -Be 1
        $w.Workers[0].state | Should -BeExactly 'running'
    }

    It 'an end record before its start record counts for nothing, also when the list comes in another order' {
        $end = New-SfComment -Id 9 -Body 'end worker builder round 1 commit none result finished'
        (Get-SfWorkersOf @($end, (New-SfStart -Id 10))).Workers[0].state | Should -BeExactly 'running'
        (Get-SfWorkersOf @((New-SfStart -Id 10), $end)).Workers[0].state | Should -BeExactly 'running' -Because 'the order is by comment id'
    }

    It 'a second start of the same worker (after a CI failure) runs while only the first one has ended' {
        $w = Get-SfWorkersOf @(
            (New-SfStart -Id 10 -Commit $script:headA)
            (New-SfComment -Id 11 -Body "end worker builder round 1 commit $script:headA result finished")
            (New-SfStart -Id 12 -Commit $script:headA)
        )
        @($w.Workers | ForEach-Object { $_.state }) | Should -Be @('finished', 'running')
    }

    It 'a second end record of one worker changes nothing: the first one counts' {
        $w = Get-SfWorkersOf @(
            (New-SfStart -Id 10)
            (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished')
            (New-SfComment -Id 12 -Body 'end worker builder round 1 commit none result failed')
        )
        @($w.Workers).Count | Should -Be 1
        $w.Workers[0].state | Should -BeExactly 'finished'
    }

    It 'an end record that was edited after it was made is Not known' {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished' -Edited))
        $w.Known | Should -BeFalse
    }

    It 'an end record that does not say when it was made, or has no id, is Not known' {
        $noTime = New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished'
        $noTime.Remove('updated_at')
        (Get-SfWorkersOf @((New-SfStart -Id 10), $noTime)).Known | Should -BeFalse
        $noId = New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished'
        $noId['id'] = 'x'
        (Get-SfWorkersOf @((New-SfStart -Id 10), $noId)).Known | Should -BeFalse
    }

    It 'a reviewer''s trusted verdict record on its start commit ends the reviewer: finished (design section 5)' {
        $start = New-SfStart -Id 10 -Kind 'reviewer' -Commit $script:headA
        $record = New-SfRecord -Id 11 -Kind 'reviewer' -Verdict 'FIX FIRST' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude'
        (Get-SfWorkersOf @($start, $record)).Workers[0].state | Should -BeExactly 'finished'
        $secStart = New-SfStart -Id 20 -Kind 'security-reviewer' -Commit $script:headA
        $secRecord = New-SfRecord -Id 21 -Kind 'securityReviewer' -Verdict 'CLEAN' -Commit $script:headA -Login 'contoso-security' -App $null
        @((Get-SfWorkersOf @($secStart, $secRecord, $start)).Workers | ForEach-Object { $_.state }) | Should -Be @('running', 'finished') -Because 'the security record ends only the security reviewer'
    }

    It 'a verdict record that does not end the reviewer: <What>' -ForEach @(
        @{ What = 'on another commit'; Commit = ('b' * 40); Login = 'contoso-reviewer'; App = 'claude'; Kind = 'reviewer' }
        @{ What = 'from an account that is not trusted'; Commit = ('a' * 40); Login = 'contoso-visitor'; App = $null; Kind = 'reviewer' }
        @{ What = 'of the other kind'; Commit = ('a' * 40); Login = 'contoso-security'; App = $null; Kind = 'securityReviewer' }
    ) {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10 -Kind 'reviewer' -Commit $script:headA), (New-SfRecord -Id 11 -Kind $Kind -Verdict 'SHIP' -Commit $Commit -Login $Login -App $App))
        $w.Known | Should -BeTrue
        $w.Workers[0].state | Should -BeExactly 'running'
    }

    It 'an edited verdict record makes the state of the reviewer Not known' {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10 -Kind 'reviewer' -Commit $script:headA), (New-SfRecord -Id 11 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude' -Edited))
        $w.Known | Should -BeFalse
    }

    It 'an edited end record by an account that does not count is left out, never Not known' {
        $w = Get-SfWorkersOf @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished' -Login 'contoso-visitor' -Edited))
        $w.Known | Should -BeTrue
        $w.Workers[0].state | Should -BeExactly 'running'
    }
}

Describe 'the review verdicts: the merge proof''s own record reader (design section 5)' {
    BeforeAll {
        function Get-SfVerdictsOf {
            param([object[]]$Comments, [AllowNull()][string]$Head = $script:headA)
            InModuleScope SoftwareFactory -Parameters @{ c = $Comments; s = $script:sources; h = $Head } {
                param($c, $s, $h)
                Get-SfJobVerdicts -Comments $c -TrustedSources $s -HeadCommit $h
            }
        }
    }

    It 'a trusted record maps to the step table''s word: <Kind> <Word> is <Want>' -ForEach @(
        @{ Kind = 'reviewer'; Word = 'SHIP'; Want = 'ship'; Login = 'contoso-reviewer'; App = 'claude'; StepKind = 'reviewer' }
        @{ Kind = 'reviewer'; Word = 'FIX FIRST'; Want = 'fix'; Login = 'contoso-reviewer'; App = 'claude'; StepKind = 'reviewer' }
        @{ Kind = 'securityReviewer'; Word = 'CLEAN'; Want = 'pass'; Login = 'contoso-security'; App = $null; StepKind = 'security-reviewer' }
        @{ Kind = 'securityReviewer'; Word = 'FIX FIRST'; Want = 'fix'; Login = 'contoso-security'; App = $null; StepKind = 'security-reviewer' }
    ) {
        $v = Get-SfVerdictsOf @(New-SfRecord -Id 30 -Kind $Kind -Verdict $Word -Commit $script:headA -Login $Login -App $App)
        $v.Known | Should -BeTrue
        @($v.Verdicts).Count | Should -Be 1
        $v.Verdicts[0].kind | Should -BeExactly $StepKind
        $v.Verdicts[0].verdict | Should -BeExactly $Want
        $v.Verdicts[0].commit | Should -BeExactly $script:headA
        $v.Verdicts[0].trusted | Should -BeTrue
        $v.Verdicts[0].link | Should -BeExactly 'https://github.com/contoso/target/issues/7#issuecomment-30'
    }

    It 'a word the guard does not pass never maps to a pass: <Kind> <Word>' -ForEach @(
        @{ Kind = 'reviewer'; Word = 'ship'; Login = 'contoso-reviewer'; App = 'claude' }
        @{ Kind = 'reviewer'; Word = 'CLEAN'; Login = 'contoso-reviewer'; App = 'claude' }
        @{ Kind = 'securityReviewer'; Word = 'SHIP'; Login = 'contoso-security'; App = $null }
        @{ Kind = 'securityReviewer'; Word = 'PASS'; Login = 'contoso-security'; App = $null }
    ) {
        $v = Get-SfVerdictsOf @(New-SfRecord -Id 30 -Kind $Kind -Verdict $Word -Commit $script:headA -Login $Login -App $App)
        $v.Verdicts[0].verdict | Should -Not -BeIn @('ship', 'pass', 'fix')
        $kindWord = if ($Kind -eq 'reviewer') { 'reviewer' } else { 'security-reviewer' }
        $answer = InModuleScope SoftwareFactory -Parameters @{ v = @($v.Verdicts); k = $kindWord; h = $script:headA } { param($v, $k, $h) Get-SfVerdictOnCommit -Verdicts $v -Kind $k -Commit $h }
        $answer.Verdict | Should -BeExactly 'not-known' -Because 'the step table reads a word outside its set as Not known'
    }

    It 'a record by an account that is not trusted counts for nothing' {
        $v = Get-SfVerdictsOf @(New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-owner' -App $null)
        $v.Known | Should -BeTrue
        @($v.Verdicts).Count | Should -Be 0
    }

    It 'an edited trusted record is Not known, as the merge proof reads it' {
        $v = Get-SfVerdictsOf @(New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude' -Edited)
        $v.Known | Should -BeFalse
    }

    It 'two trusted records on the head that do not agree are Not known' {
        $v = Get-SfVerdictsOf @(
            (New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude')
            (New-SfRecord -Id 31 -Kind 'reviewer' -Verdict 'FIX FIRST' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude')
        )
        $v.Known | Should -BeFalse
    }

    It 'a record on an older commit goes in for its own commit, and the step table does not count it on the head' {
        $v = Get-SfVerdictsOf @(New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headB -Login 'contoso-reviewer' -App 'claude')
        $v.Verdicts[0].commit | Should -BeExactly $script:headB
        $answer = InModuleScope SoftwareFactory -Parameters @{ v = @($v.Verdicts); h = $script:headA } { param($v, $h) Get-SfVerdictOnCommit -Verdicts $v -Kind 'reviewer' -Commit $h }
        $answer.Verdict | Should -BeExactly 'none'
    }

    It 'with no head commit, no verdict counts and nothing is Not known' {
        $v = Get-SfVerdictsOf -Comments @(New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude') -Head $null
        $v.Known | Should -BeTrue
        @($v.Verdicts).Count | Should -Be 0
    }

    It 'the merge proof reads the same record the same way: one reader (Get-SfJobRecord)' {
        $comments = @(New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude')
        $got = InModuleScope SoftwareFactory -Parameters @{ c = $comments; s = $script:sources; h = $script:headA } {
            param($c, $s, $h)
            @{ Proof = (Get-SfMergeProofRecord -Comments $c -TrustedSources $s -Kind reviewer -HeadCommit $h); Job = (Get-SfJobRecord -Comments $c -TrustedSources $s -Kind reviewer -HeadCommit $h) }
        }
        $got.Proof.verdict | Should -BeExactly 'SHIP'
        $got.Proof.commit | Should -BeExactly $script:headA
        @($got.Proof.Keys) | Should -Be @('found', 'verdict', 'commit', 'source') -Because 'the merge proof document keeps its schema shape'
        $got.Job.verdict | Should -BeExactly $got.Proof.verdict
        $got.Job.link | Should -BeExactly 'https://github.com/contoso/target/issues/7#issuecomment-30'
    }
}

Describe 'the pull request of the job branch (design section 5)' {
    BeforeAll {
        function Select-SfPullOf {
            param($Pulls)
            InModuleScope SoftwareFactory -Parameters @{ l = $Pulls } { param($l) Select-SfJobPullRequest -Pulls $l -Branch 'factory/job-7' }
        }
    }

    It 'no pull request: none' {
        (Select-SfPullOf @()).Result | Should -BeExactly 'none'
    }

    It 'one open pull request is the job''s, in the step table''s shape' {
        $r = Select-SfPullOf @(New-SfPull -Number 11)
        $r.Result | Should -BeExactly 'one'
        $r.PullRequest.number | Should -Be 11
        $r.PullRequest.state | Should -BeExactly 'open'
        $r.PullRequest.head | Should -BeExactly $script:headA
        $r.PullRequest.base | Should -BeExactly 'main'
        $r.PullRequest.link | Should -BeExactly 'https://github.com/contoso/target/pull/11'
        $r.PullRequest.Contains('mainMergedIn') | Should -BeTrue
        $r.PullRequest.mainMergedIn | Should -BeNullOrEmpty
    }

    It 'the open one goes before a merged or a closed one' {
        $r = Select-SfPullOf @((New-SfPull -Number 9 -State 'closed' -MergedAt '2026-11-28T10:00:00Z' -Head $script:headB), (New-SfPull -Number 11))
        $r.PullRequest.number | Should -Be 11
    }

    It 'with none open, the newest merged one counts, then the newest closed one' {
        $r = Select-SfPullOf @(
            (New-SfPull -Number 12 -State 'closed' -Head $script:headB)
            (New-SfPull -Number 9 -State 'closed' -MergedAt '2026-11-28T10:00:00Z')
            (New-SfPull -Number 10 -State 'closed' -MergedAt '2026-11-28T11:00:00Z')
        )
        $r.PullRequest.number | Should -Be 10
        $r.PullRequest.state | Should -BeExactly 'merged'
        $c = Select-SfPullOf @((New-SfPull -Number 8 -State 'closed'), (New-SfPull -Number 12 -State 'closed' -Head $script:headB))
        $c.PullRequest.number | Should -Be 12
        $c.PullRequest.state | Should -BeExactly 'closed'
        $c.PullRequest.head | Should -BeExactly $script:headB
    }

    It 'merged_at as a date (ConvertFrom-Json reads GitHub''s time as a DateTime) is merged' {
        $pull = New-SfPull -Number 9 -State 'closed'
        $pull['merged_at'] = [datetime]::new(2026, 11, 29, 11, 0, 0, [DateTimeKind]::Utc)
        (Select-SfPullOf @($pull)).PullRequest.state | Should -BeExactly 'merged'
        $json = (@(New-SfPull -Number 9 -State 'closed' -MergedAt '2026-11-29T11:00:00Z') | ConvertTo-Json -Depth 5 -AsArray) | ConvertFrom-Json -AsHashtable -NoEnumerate
        (Select-SfPullOf $json).PullRequest.state | Should -BeExactly 'merged' -Because 'the boundary parses GitHub''s answer with ConvertFrom-Json'
    }

    It 'two open pull requests of the branch are Not known' {
        (Select-SfPullOf @((New-SfPull -Number 11), (New-SfPull -Number 12))).Result | Should -BeExactly 'not-known'
    }

    It 'a pull request from another branch, or a merged or closed one to another base, is left out' {
        (Select-SfPullOf @(New-SfPull -Number 11 -Ref 'factory/job-70')).Result | Should -BeExactly 'none'
        (Select-SfPullOf @(New-SfPull -Number 11 -Base 'release' -State 'closed')).Result | Should -BeExactly 'none'
        (Select-SfPullOf @(New-SfPull -Number 11 -Base 'release' -State 'closed' -MergedAt '2026-11-29T11:00:00Z')).Result | Should -BeExactly 'none'
    }

    It 'an open pull request from the job branch to another base is Not known (review of SF-COORDINATOR-2)' {
        # Rewritten from "left out": the coordinator then opened a second
        # pull request beside it. Now the job waits for the owner.
        (Select-SfPullOf @(New-SfPull -Number 11 -Base 'release')).Result | Should -BeExactly 'not-known'
        (Select-SfPullOf @((New-SfPull -Number 11), (New-SfPull -Number 12 -Base 'release'))).Result | Should -BeExactly 'not-known'
    }

    It 'a pull request GitHub did not give in its shape is Not known: <What>' -ForEach @(
        @{ What = 'no head commit'; Field = 'head'; Value = @{ ref = 'factory/job-7'; sha = 'abc' } }
        @{ What = 'no number'; Field = 'number'; Value = 'x' }
        @{ What = 'a state outside open and closed'; Field = 'state'; Value = 'draft' }
    ) {
        $pull = New-SfPull -Number 11
        $pull[$Field] = $Value
        (Select-SfPullOf @($pull)).Result | Should -BeExactly 'not-known'
    }

    It 'a list that is not a list is Not known' {
        (InModuleScope SoftwareFactory { Select-SfJobPullRequest -Pulls $null -Branch 'factory/job-7' }).Result | Should -BeExactly 'not-known'
    }
}

Describe 'the CI result runs of the head commit (design section 5)' {
    # SF-CI-RESULT-READ-1: the CI result runs are the jobs named CI result of
    # the workflow runs of the head commit, read through the merge proof's
    # one reader (Get-SfCiResultJobList).
    It 'each CI result job of the runs of the commit, in the step table''s shape, with the event of its run' {
        $read = New-SfCiRead -Runs @(@{ Id = 100; Event = 'push' }, @{ Id = 200; Event = 'pull_request' }) -Jobs @((New-SfCiJob -Run 100 -Id 1), (New-SfCiJob -Run 200 -Id 2 -Conclusion 'failure'))
        $runs = InModuleScope SoftwareFactory -Parameters @{ r = $read } { param($r) ConvertTo-SfJobCiRun -WorkflowRuns $r.workflowRuns -RunJobs $r.runJobs }
        @($runs).Count | Should -Be 2
        $runs[0].name | Should -BeExactly 'CI result'
        $runs[0].commit | Should -BeExactly $script:headA
        $runs[0].status | Should -BeExactly 'completed'
        $runs[0].conclusion | Should -BeExactly 'success'
        $runs[0].event | Should -BeExactly 'push'
        $runs[0].link | Should -BeExactly 'https://github.com/contoso/target/actions/runs/100/job/1'
        $runs[1].conclusion | Should -BeExactly 'failure'
        $runs[1].event | Should -BeExactly 'pull_request'
    }

    It 'the link of a passed CI result is the pull request run''s, from the event of its run' {
        $read = New-SfCiRead -Runs @(@{ Id = 100; Event = 'push' }, @{ Id = 200; Event = 'pull_request' }) -Jobs @((New-SfCiJob -Run 100 -Id 1), (New-SfCiJob -Run 200 -Id 2))
        $runs = InModuleScope SoftwareFactory -Parameters @{ r = $read } { param($r) ConvertTo-SfJobCiRun -WorkflowRuns $r.workflowRuns -RunJobs $r.runJobs }
        $answer = InModuleScope SoftwareFactory -Parameters @{ r = @($runs); h = $script:headA } { param($r, $h) Get-SfCiResultOnCommit -Runs $r -Commit $h }
        $answer.Result | Should -BeExactly 'passed'
        $answer.Link | Should -BeExactly 'https://github.com/contoso/target/actions/runs/200/job/2'
    }

    It 'a job of another name does not count' {
        $read = New-SfCiRead -Jobs @((New-SfCiJob -Id 1 -Name 'lint' -Conclusion 'failure'), (New-SfCiJob -Id 2 -Name 'CI result (old)' -Conclusion 'failure'))
        $runs = InModuleScope SoftwareFactory -Parameters @{ r = $read } { param($r) ConvertTo-SfJobCiRun -WorkflowRuns $r.workflowRuns -RunJobs $r.runJobs }
        @($runs).Count | Should -Be 0
        $answer = InModuleScope SoftwareFactory -Parameters @{ r = @($runs); h = $script:headA } { param($r, $h) Get-SfCiResultOnCommit -Runs $r -Commit $h }
        $answer.Result | Should -BeExactly 'none' -Because 'a failed job of another name never sends the job back to the builder'
    }

    It 'a running job has no conclusion yet' {
        $read = New-SfCiRead -Jobs @(New-SfCiJob -Status 'in_progress' -Conclusion $null)
        $runs = InModuleScope SoftwareFactory -Parameters @{ r = $read } { param($r) ConvertTo-SfJobCiRun -WorkflowRuns $r.workflowRuns -RunJobs $r.runJobs }
        $runs[0].status | Should -BeExactly 'in_progress'
        $runs[0].conclusion | Should -BeNullOrEmpty
    }

    It 'a read not in GitHub''s shape gives no list: <What>' -ForEach @(
        @{ What = 'no runs list'; Change = { param($r) $r.workflowRuns = $null } }
        @{ What = 'no jobs'; Change = { param($r) $r.runJobs = $null } }
        @{ What = 'a run with no jobs list'; Change = { param($r) $r.runJobs.Remove('100') } }
        @{ What = 'a job with a short commit'; Change = { param($r) $r.runJobs['100'][0].head_sha = 'abc' } }
        @{ What = 'a job with no status'; Change = { param($r) $r.runJobs['100'][0].status = $null } }
        @{ What = 'a job that is not an object'; Change = { param($r) $r.runJobs['100'] = @('CI result') } }
        @{ What = 'a job of an older attempt than its run'; Change = { param($r) $r.workflowRuns[0].run_attempt = [long]2 } }
        @{ What = 'a job of another run'; Change = { param($r) $r.runJobs['100'][0].run_id = [long]7 } }
    ) {
        $read = New-SfCiRead -Jobs @(New-SfCiJob)
        & $Change $read
        InModuleScope SoftwareFactory -Parameters @{ r = $read } { param($r) ConvertTo-SfJobCiRun -WorkflowRuns $r.workflowRuns -RunJobs $r.runJobs } | Should -BeNullOrEmpty
    }
}
Describe 'main merged in: the guard''s rule (design section 5)' {
    It 'true when the merge base is main''s head, false when it is another commit, Not known otherwise' {
        InModuleScope SoftwareFactory -Parameters @{ m = ('c' * 40); o = ('e' * 40) } {
            param($m, $o)
            Get-SfMainMergedIn -MainBranch @{ commit = @{ sha = $m } } -Compare @{ merge_base_commit = @{ sha = $m } } | Should -BeTrue
            Get-SfMainMergedIn -MainBranch @{ commit = @{ sha = $m } } -Compare @{ merge_base_commit = @{ sha = $o } } | Should -BeFalse
            Get-SfMainMergedIn -MainBranch @{ commit = @{ sha = $m } } -Compare @{ merge_base_commit = @{ sha = 'abc' } } | Should -BeNullOrEmpty
            Get-SfMainMergedIn -MainBranch @{ commit = @{ sha = 'abc' } } -Compare @{ merge_base_commit = @{ sha = 'abc' } } | Should -BeNullOrEmpty
            Get-SfMainMergedIn -MainBranch $null -Compare @{ merge_base_commit = @{ sha = $m } } | Should -BeNullOrEmpty
            Get-SfMainMergedIn -MainBranch @{ commit = @{ sha = $m } } -Compare $null | Should -BeNullOrEmpty
        }
    }
}

Describe 'which parts the reader reads for a state (design section 5)' {
    It 'the pull request is read at <State>: <Want>' -ForEach @(
        @{ State = 'ready'; Want = $false; Merged = $false }
        @{ State = 'building'; Want = $false; Merged = $false }
        @{ State = 'review'; Want = $true; Merged = $false }
        @{ State = 'ci'; Want = $true; Merged = $false }
        @{ State = 'merged'; Want = $true; Merged = $false }
        @{ State = 'merged'; Want = $false; Merged = $true }
        @{ State = 'stopped'; Want = $false; Merged = $false }
    ) {
        $need = InModuleScope SoftwareFactory -Parameters @{ st = $State; m = $Merged } {
            param($st, $m)
            Get-SfJobReadNeed -State $st -StatusMerged $m
        }
        $need.PullRequest | Should -Be $Want
    }

    It 'the CI result is read at every state the step table moves, and at Merged while the merge is not recorded' {
        InModuleScope SoftwareFactory {
            foreach ($st in 'ready', 'building', 'review', 'ci') { (Get-SfJobReadNeed -State $st -StatusMerged $false).CiResult | Should -BeTrue -Because $st }
            (Get-SfJobReadNeed -State 'merged' -StatusMerged $false).CiResult | Should -BeTrue
            (Get-SfJobReadNeed -State 'merged' -StatusMerged $true).CiResult | Should -BeFalse
            (Get-SfJobReadNeed -State 'to-sort' -StatusMerged $false).CiResult | Should -BeFalse
            (Get-SfJobReadNeed -State 'ci' -StatusMerged $false).MainMergedIn | Should -BeTrue
            (Get-SfJobReadNeed -State 'review' -StatusMerged $false).MainMergedIn | Should -BeFalse
        }
    }
}

Describe 'the step table''s input from the reads (ConvertTo-SfCoordinatorJob)' {
    BeforeAll {
        function New-SfRead {
            <# What Read-SfCoordinatorJob gives ConvertTo-SfCoordinatorJob, for a job at a state. #>
            param([string]$State = 'building', [object[]]$Comments = @(), [AllowNull()][string]$Head = ('a' * 40))
            @{
                number = 7; sources = @($script:sources | Where-Object { $_['kind'] -ceq 'coordinator' }); trustedSources = $script:sources; owners = $script:owners
                # SF-WORKER-TIME-LIMIT-1: the registry and the clock, one hour after the comments.
                registry = $script:registry; now = [DateTimeOffset]'2026-11-29T13:00:00Z'; mergeCall = 'not-allowed'
                issue = @{ title = 'SF-DEMO-1: x'; labels = @(@{ name = "factory:$State" }, @{ name = 'worker:claude-code-pc-builder' }, @{ name = 'round:1' }) }
                comments = $Comments; branchHead = $Head; branchError = $false; running = $null; runningError = $false; paused = $false; pauseError = $false
                pulls = @(); pullsError = $false; ciResultRuns = @{ workflowRuns = @(); runJobs = @{} }; ciError = $false; mainBranch = $null; compare = $null; mergedInError = $false
                # SF-ROUTE-RISK-LABEL-1: main's settings and the compare of the branch, on no risky path.
                settings = $script:settings; riskCompare = @{ files = @(@{ filename = 'docs/readme.md' }) }; riskError = $false
                # SF-OWNER-LABEL-RULE-1: the coordinator set each label of the job ticket.
                labelEvents = @(foreach ($n in "factory:$State", 'worker:claude-code-pc-builder', 'round:1') { New-SfLabelEvent -Name $n })
            }
        }
        function ConvertTo-SfJobOf { param($Read) InModuleScope SoftwareFactory -Parameters @{ r = $Read } { param($r) ConvertTo-SfCoordinatorJob -Read $r } }
    }

    It 'the parts the step table needs are read: no readErrors for a clean job at <State>' -ForEach @(@{ State = 'building' }, @{ State = 'review' }, @{ State = 'ci' }) {
        $built = ConvertTo-SfJobOf (New-SfRead -State $State -Comments @(New-SfStart -Id 10))
        @($built.Job.readErrors).Count | Should -Be 0
        @($built.Job.failedReads).Count | Should -Be 0
        @($built.Job.workers).Count | Should -Be 1
        $built.Job.workers[0].state | Should -BeExactly 'running'
    }

    # SF-WORKER-TIME-LIMIT-1 (design section 14.3): the reader applies the
    # time limit of the work type to a worker with no end record.
    It 'the time limit, with a start record at 12:00 and a clock at <Now>: the worker reads as <Want>' -ForEach @(
        @{ Now = '2026-11-30T12:00:00Z'; Want = 'running' }
        @{ Now = '2026-11-30T12:01:00Z'; Want = 'failed' }
        @{ Now = '2026-11-29T11:55:00Z'; Want = 'running' }
        @{ Now = '2026-11-29T11:54:59Z'; Want = 'not-known' }
    ) {
        $rd = New-SfRead -Comments @(New-SfStart -Id 10)
        $rd.now = [DateTimeOffset]$Now
        (ConvertTo-SfJobOf $rd).Job.workers[0].state | Should -BeExactly $Want
    }

    It 'a start record with <Name> is Not known, and the step table makes the job wait for the owner' -ForEach @(
        @{ Name = 'no time'; Change = { param($rd) $rd.comments[0].Remove('created_at') } }
        @{ Name = 'an unreadable time'; Change = { param($rd) $rd.comments[0]['created_at'] = 'soon' } }
        @{ Name = 'no clock in the read'; Change = { param($rd) $rd.Remove('now') } }
        @{ Name = 'no registry in the read'; Change = { param($rd) $rd.registry = $null } }
    ) {
        $rd = New-SfRead -Comments @(New-SfStart -Id 10)
        & $Change $rd
        $built = ConvertTo-SfJobOf $rd
        $built.Job.workers[0].state | Should -BeExactly 'not-known'
        $next = InModuleScope SoftwareFactory -Parameters @{ j = $built.Job } { param($j) Get-SfNextStep -Job $j }
        $next.Step | Should -BeExactly 'wait-for-owner'
        $next.NeedsOwner | Should -BeTrue
        $next.Reason | Should -BeLike 'Not known: *'
        @($next.Actions | Where-Object { $_['do'] -eq 'start-worker' }).Count | Should -Be 0
    }

    It 'a late record that counts comes before the clock: <Name> reads as <Want>' -ForEach @(
        @{ Name = 'an end record finished'; Kind = 'builder'; Late = 'finished'; Want = 'finished' }
        @{ Name = 'an end record failed'; Kind = 'builder'; Late = 'failed'; Want = 'failed' }
        @{ Name = 'a verdict on the start commit'; Kind = 'reviewer'; Late = 'verdict'; Want = 'finished' }
    ) {
        $start = if ($Kind -eq 'builder') { New-SfStart -Id 10 } else { New-SfStart -Id 10 -Kind reviewer -Commit $script:headA }
        $late = if ($Late -eq 'verdict') { New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude' } else { New-SfComment -Id 11 -Body "end worker builder round 1 commit none result $Late" }
        $rd = New-SfRead -State $(if ($Kind -eq 'builder') { 'building' } else { 'review' }) -Comments @($start, $late)
        $rd.now = [DateTimeOffset]'2026-12-20T12:00:00Z'
        $w = (ConvertTo-SfJobOf $rd).Job.workers[0]
        $w.state | Should -BeExactly $Want
        $w.Contains('pastLimit') | Should -BeFalse
    }

    It 'a late end record that does not count changes nothing: the worker stays past its limit' {
        $rd = New-SfRead -Comments @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished' -Login 'stranger'))
        $rd.now = [DateTimeOffset]'2026-12-20T12:00:00Z'
        $w = (ConvertTo-SfJobOf $rd).Job.workers[0]
        $w.state | Should -BeExactly 'failed'
        $w.pastLimit | Should -BeTrue
    }

    It 'a cloud worker past its limit gets no start label again; one inside its limit does' {
        $start = New-SfComment -Id 10 -Body "start worker builder round 1 commit none type claude-cloud-builder`n`nx" -App 'claude'
        $rd = New-SfRead -Comments @($start)
        @((ConvertTo-SfJobOf $rd).StartLabels) | Should -Be @('start:builder')
        $rd.now = [DateTimeOffset]'2026-12-20T12:00:00Z'
        @((ConvertTo-SfJobOf $rd).StartLabels).Count | Should -Be 0
    }

    It 'names the start label that no worker needs: after the claim and past the limit, and none when a read is Not known (SF-CLOUD-WORKER-NOISE-1)' {
        $start = New-SfComment -Id 10 -Body "start worker builder round 1 commit none type claude-cloud-builder`n`nx" -App 'claude'
        $claim = New-SfComment -Id 11 -Body "claim worker builder round 1 commit none type claude-cloud-builder token $('t' * 32)"
        $spentOf = { param($comments, $change) $rd = New-SfRead -Comments $comments; $rd.issue.labels = @($rd.issue.labels) + @(@{ name = 'start:builder' }); if ($change) { & $change $rd }; $j = ConvertTo-SfJobOf $rd; "write [$(@($j.StartLabels) -join ',')] remove [$(@($j.SpentStartLabels) -join ',')]" }
        & $spentOf @($start) | Should -BeExactly 'write [] remove []'
        & $spentOf @($start, $claim) | Should -BeExactly 'write [] remove [start:builder]'
        & $spentOf @($start) { param($r) $r.now = [DateTimeOffset]'2026-12-20T12:00:00Z' } | Should -BeExactly 'write [] remove [start:builder]'
        # A start record from after the clock of the run: that worker is Not
        # known, so its label stays until a run claims it.
        $early = { param($r) $r.now = [DateTimeOffset]::Parse([string]$start.created_at).AddMinutes(-6) }
        & $spentOf @($start) $early | Should -BeExactly 'write [] remove []'
        & $spentOf @($start, $claim) $early | Should -BeExactly 'write [] remove [start:builder]'
        # An end record that was edited: the state of the workers is Not known.
        $edited = New-SfComment -Id 12 -Body 'end worker builder round 1 commit none result finished'
        $edited.updated_at = '2026-12-19T12:00:00Z'
        & $spentOf @($start, $claim, $edited) | Should -BeExactly 'write [] remove []'
        # A stopped job starts no worker, whatever its records say.
        & $spentOf @($start, $edited) { param($r) $r.issue.labels = @(@{ name = 'factory:stopped' }, @{ name = 'start:builder' }) } | Should -BeExactly 'write [] remove [start:builder]'
        & $spentOf $null { param($r) $r.comments = $null } | Should -BeExactly 'write [] remove []'
        & $spentOf @($start, $claim) { param($r) $r.trustedSources = $null } | Should -BeExactly 'write [] remove []'
        & $spentOf @($start, $claim) { param($r) $r.issue = $null } | Should -BeExactly 'write [] remove []'
    }

    It 'every key of the step table is there, and the step table answers on it' {
        $rd = New-SfRead -State 'building' -Comments @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished'))
        $built = ConvertTo-SfJobOf $rd
        # Changed on purpose by SF-WORKTYPE-SCRIPTS-GATE-1: the reader reads
        # no script. The step table first asks for the reviewer's scripts
        # (the coordinator reads them on its lock), then starts the reviewer
        # on their answer.
        $ask = InModuleScope SoftwareFactory -Parameters @{ j = $built.Job } { param($j) Get-SfNextStep -Job $j }
        $ask.Step | Should -BeExactly 'ask-scripts'
        @($ask.Actions[0]['kinds']) | Should -Be @('reviewer')
        $built.Job['workerScripts'] = @{ reviewer = [ordered]@{ result = 'present'; reason = $null } }
        $next = InModuleScope SoftwareFactory -Parameters @{ j = $built.Job } { param($j) Get-SfNextStep -Job $j }
        $next.Step | Should -BeExactly 'start-reviewers'
        @($next.Actions | Where-Object { $_['do'] -eq 'start-worker' } | ForEach-Object { $_['kind'] }) | Should -Be @('reviewer')
    }

    It 'a failed read of <What> is a failed read, never an empty list' -ForEach @(
        @{ What = 'the pull requests'; Key = 'pullsError'; State = 'review'; Want = 'the pull request' }
        @{ What = 'the CI result runs'; Key = 'ciError'; State = 'building'; Want = 'the CI result' }
        @{ What = 'main and the compare'; Key = 'mergedInError'; State = 'ci'; Want = 'whether main is merged into the branch' }
    ) {
        $rd = New-SfRead -State $State
        $rd[$Key] = $true
        if ($Key -eq 'mergedInError') { $rd.pulls = @(New-SfPull -Number 11) }
        $built = ConvertTo-SfJobOf $rd
        @($built.Job.failedReads) | Should -Be @($Want)
        @($built.Job.readErrors).Count | Should -Be 0
    }

    It 'a part the reader was not given is Not known, never "none": <What>' -ForEach @(
        @{ What = 'the pull requests at Review'; Key = 'pulls'; State = 'review'; Want = 'the pull request' }
        @{ What = 'the CI result runs with a head'; Key = 'ciResultRuns'; State = 'building'; Want = 'the CI result' }
    ) {
        $rd = New-SfRead -State $State
        $rd.Remove($Key)
        $built = ConvertTo-SfJobOf $rd
        @($built.Job.readErrors) | Should -Contain $Want
    }

    It 'a document the reader cannot read is Not known: <What>' -ForEach @(
        @{ What = 'two open pull requests'; Want = 'the pull request' }
        @{ What = 'an edited end record'; Want = 'the state of the workers' }
        @{ What = 'an edited verdict record'; Want = 'the review verdicts' }
        @{ What = 'CI result jobs not in GitHub''s shape'; Want = 'the CI result' }
        @{ What = 'CI result read that is not a hashtable'; Want = 'the CI result' }
    ) {
        $rd = New-SfRead -State 'review' -Comments @(New-SfStart -Id 10)
        switch ($What) {
            'two open pull requests' { $rd.pulls = @((New-SfPull -Number 11), (New-SfPull -Number 12)) }
            'an edited end record' { $rd.comments = @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished' -Edited)) }
            'an edited verdict record' { $rd.comments = @(New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude' -Edited) }
            'CI result read that is not a hashtable' { $rd.ciResultRuns = @('x') }
            default { $rd.ciResultRuns = @{ workflowRuns = @('x'); runJobs = @{} } }
        }
        $built = ConvertTo-SfJobOf $rd
        @($built.Job.readErrors) | Should -Contain $Want
    }

    It 'with no <What>, whose records count is Not known, never "nobody is trusted" (SF-STEP-INPUT-1 review)' -ForEach @(
        @{ What = 'trusted sources'; Key = 'trustedSources'; Remove = $true }
        @{ What = 'trusted sources ($null)'; Key = 'trustedSources'; Remove = $false }
        @{ What = 'owners'; Key = 'owners'; Remove = $true }
        @{ What = 'owners ($null)'; Key = 'owners'; Remove = $false }
    ) {
        $rd = New-SfRead -State 'building' -Comments @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished'))
        if ($Remove) { $rd.Remove($Key) } else { $rd[$Key] = $null }
        $built = ConvertTo-SfJobOf $rd
        @($built.Job.readErrors) | Should -Contain 'the trusted sources and the owners of the settings file'
        $next = InModuleScope SoftwareFactory -Parameters @{ j = $built.Job } { param($j) Get-SfNextStep -Job $j }
        $next.Step | Should -BeExactly 'wait-for-owner'
        @($next.Actions | Where-Object { $_['do'] -eq 'start-worker' }).Count | Should -Be 0
    }

    It 'an empty list of owners is a known answer: nobody ends a builder' {
        $rd = New-SfRead -State 'building' -Comments @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished'))
        $rd.owners = @()
        $built = ConvertTo-SfJobOf $rd
        @($built.Job.readErrors).Count | Should -Be 0
        $built.Job.workers[0].state | Should -BeExactly 'running'
    }

    It 'the open pull request carries main merged in from the compare' {
        $rd = New-SfRead -State 'ci'
        $rd.pulls = @(New-SfPull -Number 11)
        $rd.mainBranch = @{ commit = @{ sha = 'c' * 40 } }
        $rd.compare = @{ merge_base_commit = @{ sha = 'c' * 40 } }
        (ConvertTo-SfJobOf $rd).Job.pullRequest.mainMergedIn | Should -BeTrue
        $rd.compare = @{ merge_base_commit = @{ sha = 'e' * 40 } }
        (ConvertTo-SfJobOf $rd).Job.pullRequest.mainMergedIn | Should -BeFalse
    }

    Context 'the labels that gate a step (SF-OWNER-LABEL-RULE-1)' {

        It 'at <State>, labels that the coordinator set give the step table a clean answer' -ForEach @(@{ State = 'building' }, @{ State = 'review' }, @{ State = 'ci' }) {
            $rules = (ConvertTo-SfJobOf (New-SfRead -State $State)).Job.labelRules
            $rules.ownerWait | Should -BeFalse
            $rules.ownerWait | Should -BeOfType [bool]
            $rules.round | Should -BeNullOrEmpty
            $rules.workType | Should -BeNullOrEmpty
        }

        It 'events that were not read are a failed read, and events not given are Not known' {
            $rd = New-SfRead
            $rd.labelEventsError = $true
            @((ConvertTo-SfJobOf $rd).Job.failedReads) | Should -Be @('the label events of the job ticket')
            $rd = New-SfRead
            $rd.Remove('labelEvents')
            @((ConvertTo-SfJobOf $rd).Job.readErrors) | Should -Be @('the label events of the job ticket')
        }

        It 'a label with no event is a failed read, and a change by another account is an answer' {
            $rd = New-SfRead
            $rd.labelEvents = @()
            @((ConvertTo-SfJobOf $rd).Job.failedReads) | Should -Be @('who changed the labels of the job ticket')
            $rd = New-SfRead
            $rd.labelEvents = @($rd.labelEvents[0], $rd.labelEvents[1], (New-SfLabelEvent -Name 'round:1' -Login 'contoso-worker' -App $null))
            $built = ConvertTo-SfJobOf $rd
            @($built.Job.failedReads).Count | Should -Be 0
            $built.Job.labelRules.round | Should -Not -BeNullOrEmpty
        }

        It 'a removed wait is an answer also when another part is Not known' {
            $rd = New-SfRead
            $rd.labelEvents = @($rd.labelEvents[0], $rd.labelEvents[1], (New-SfLabelEvent -Name 'factory:needs-owner'), (New-SfLabelEvent -Name 'factory:needs-owner' -Kind unlabeled -Login 'contoso-worker' -App $null))
            $built = ConvertTo-SfJobOf $rd
            @($built.Job.failedReads).Count | Should -Be 0
            $built.Job.labelRules.ownerWait | Should -BeTrue
        }

        It 'the events are needed: <What>: <Want>' -ForEach @(
            @{ What = 'at To sort'; Labels = @('factory:to-sort'); Status = $null; Want = $true }
            @{ What = 'at Ready'; Labels = @('factory:ready'); Status = $null; Want = $true }
            @{ What = 'at CI'; Labels = @('factory:ci', 'round:1'); Status = $null; Want = $true }
            @{ What = 'at Merged'; Labels = @('factory:merged'); Status = $null; Want = $false }
            @{ What = 'at Stopped'; Labels = @('factory:stopped'); Status = $null; Want = $false }
            @{ What = 'with no state'; Labels = @('round:1'); Status = $null; Want = $false }
            @{ What = 'with the wait label and a status that shows the wait'; Labels = @('factory:ready', 'factory:needs-owner'); Status = $true; Want = $false }
            @{ What = 'with the wait label and a status that does not show it'; Labels = @('factory:ready', 'factory:needs-owner'); Status = $false; Want = $true }
            @{ What = 'with no wait label and a status that shows the wait: somebody removed it'; Labels = @('factory:ready'); Status = $true; Want = $true }
            @{ What = 'with the wait label and no status'; Labels = @('factory:ready', 'factory:needs-owner'); Status = $null; Want = $true }
            # The status shows Review and round 1: the label repair would
            # remove round:1 here, so who set the rounds is needed.
            @{ What = 'with two state labels and two rounds of a stopped step'; Labels = @('factory:review', 'factory:building', 'round:1', 'round:2'); Status = $false; Want = $true }
            @{ What = 'with two state labels and one round'; Labels = @('factory:review', 'factory:building', 'round:1'); Status = $false; Want = $false }
            @{ What = 'with a wait that the status shows, and two rounds of a stopped step'; Labels = @('factory:building', 'round:1', 'round:2', 'factory:needs-owner'); Status = $true; Want = $true }
        ) {
            $body = $null
            if ($null -ne $Status) {
                $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
                $doc.needsOwner = $Status
                $doc.state = 'review'
                $doc.round = 1
                $body = InModuleScope SoftwareFactory -Parameters @{ s = $doc } { param($s) ConvertTo-SfStatusComment -Status $s }
            }
            InModuleScope SoftwareFactory -Parameters @{ l = $Labels; b = $body } { param($l, $b) Test-SfLabelRuleNeed -Labels $l -StatusBody $b } | Should -Be $Want
        }
    }

    It 'a deleted head branch with a <State> pull request gives the branch head from the pull request' -ForEach @(@{ State = 'open'; Merged = $null }, @{ State = 'closed'; Merged = '2026-11-29T12:00:00Z' }) {
        $rd = New-SfRead -State 'ci' -Head $null
        $rd.pulls = @(New-SfPull -Number 11 -State $State -MergedAt $Merged -Head $script:headB)
        $built = ConvertTo-SfJobOf $rd
        $built.Job.branch.head | Should -BeExactly $script:headB
    }

    It 'a deleted head branch with only a closed, unmerged pull request has no head' {
        $rd = New-SfRead -State 'ci' -Head $null
        $rd.pulls = @(New-SfPull -Number 11 -State 'closed' -Head $script:headB)
        (ConvertTo-SfJobOf $rd).Job.branch.head | Should -BeNullOrEmpty
    }

    It 'a branch with a commit keeps its own head, also when the pull request names another' {
        $rd = New-SfRead -State 'ci' -Head $script:headA
        $rd.pulls = @(New-SfPull -Number 11 -Head $script:headB)
        $built = ConvertTo-SfJobOf $rd
        $built.Job.branch.head | Should -BeExactly $script:headA
        $built.Job.pullRequest.head | Should -BeExactly $script:headB
    }

    It 'the verdicts and the CI runs reach the step table on the head commit' {
        $rd = New-SfRead -State 'review' -Comments @(New-SfRecord -Id 30 -Kind 'reviewer' -Verdict 'SHIP' -Commit $script:headA -Login 'contoso-reviewer' -App 'claude')
        $rd.pulls = @(New-SfPull -Number 11)
        $rd.ciResultRuns = New-SfCiRead -Jobs @(New-SfCiJob -Id 5)
        $built = ConvertTo-SfJobOf $rd
        $built.Job.verdicts[0].verdict | Should -BeExactly 'ship'
        $built.Job.ciRuns[0].conclusion | Should -BeExactly 'success'
        $next = InModuleScope SoftwareFactory -Parameters @{ j = $built.Job } { param($j) Get-SfNextStep -Job $j }
        $next.Step | Should -BeExactly 'open-pull-request'
        $next.Reason | Should -BeExactly 'The review said SHIP. The pull request is open.'
    }

    Context 'the changed files of the branch (SF-ROUTE-RISK-LABEL-1)' {

        It 'at <State>, a branch that changes a risky path gives branchRisk risky, and the step table writes the risk label' -ForEach @(@{ State = 'building' }, @{ State = 'review' }) {
            $rd = New-SfRead -State $State -Comments @((New-SfStart -Id 10), (New-SfComment -Id 11 -Body 'end worker builder round 1 commit none result finished'))
            $rd.riskCompare = @{ files = @(@{ filename = 'docs/readme.md' }, @{ filename = '.github/workflows/ci.yml' }) }
            $built = ConvertTo-SfJobOf $rd
            $built.Job.branchRisk.result | Should -BeExactly 'risky'
            $next = InModuleScope SoftwareFactory -Parameters @{ j = $built.Job } { param($j) Get-SfNextStep -Job $j }
            $next.Step | Should -BeExactly 'write-risk'
        }

        It 'a failed read of the changed files is a failed read, never "not risky"' {
            $rd = New-SfRead -State 'review'
            $rd.riskError = $true
            $rd.Remove('riskCompare')
            $built = ConvertTo-SfJobOf $rd
            @($built.Job.failedReads) | Should -Be @('the changed files of the branch')
        }

        It 'a compare the reader was not given is Not known' {
            $rd = New-SfRead -State 'building'
            $rd.Remove('riskCompare')
            $built = ConvertTo-SfJobOf $rd
            $built.Job.branchRisk.result | Should -BeExactly 'not-known'
            $built.Job.branchRisk.reason | Should -BeExactly 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.'
        }

        It 'settings that were not read are Not known' {
            $rd = New-SfRead -State 'review'
            $rd.settings = $null
            (ConvertTo-SfJobOf $rd).Job.branchRisk.result | Should -BeExactly 'not-known'
        }

        It 'a job with a risk label has the read too: a branch with 300 files is too large to review (SF-REVIEW-READS-ALL-1)' {
            $rd = New-SfRead -State 'review'
            $rd.issue.labels = @($rd.issue.labels) + @{ name = 'risk:risky' }
            $rd.riskCompare = @{ files = @(1..300 | ForEach-Object { @{ filename = "f$_" } }) }
            (ConvertTo-SfJobOf $rd).Job.branchRisk.tooLarge | Should -BeTrue
        }

        It 'no read and no key where the step table does not need one: <What>' -ForEach @(
            @{ What = 'a job at CI'; State = 'ci'; Head = ('a' * 40) }
            @{ What = 'a job with no head commit'; State = 'building'; Head = $null }
        ) {
            $rd = New-SfRead -State $State -Head $Head
            $rd.riskError = $true
            $built = ConvertTo-SfJobOf $rd
            $built.Job.Contains('branchRisk') | Should -BeFalse
            @($built.Job.failedReads) | Should -Not -Contain 'the changed files of the branch'
        }

        It 'builderPlace is the runsOn of the job''s own builder work type in the registry: <What>' -ForEach @(
            @{ What = 'a PC builder'; Type = 'claude-code-pc-builder'; Want = 'pc' }
            @{ What = 'a builder on a GitHub-hosted runner'; Type = 'copilot-coding-agent'; Want = 'github-hosted-runner' }
            @{ What = 'a builder in Anthropic''s cloud'; Type = 'claude-cloud-builder'; Want = 'anthropic-cloud' }
            @{ What = 'a type that is not in the registry'; Type = 'no-such-builder'; Want = $null }
            @{ What = 'a type that is a reviewer, not a builder'; Type = 'claude-reviewer'; Want = $null }
        ) {
            # Review of SF-ROUTE-RISK-LABEL-1: each builder start of a risky
            # job reads the place again (design section 7).
            $rd = New-SfRead -State 'review'
            $rd.issue.labels = @(@{ name = 'factory:review' }, @{ name = "worker:$Type" }, @{ name = 'round:1' })
            $rd.registry = InModuleScope SoftwareFactory -Parameters @{ t = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json')) } { param($t) (ConvertFrom-SfWorkTypeRegistry -Json $t).Registry }
            $built = ConvertTo-SfJobOf $rd
            $built.Job.Contains('builderPlace') | Should -BeTrue
            $built.Job.builderPlace | Should -Be $Want
        }

        It 'a registry the reader refused gives no place: Not known' {
            $rd = New-SfRead -State 'review'
            $rd.registry = @{ workTypes = @(@{ key = 'claude-code-pc-builder'; roles = @('builder'); runsOn = 'pc' }) }
            $built = ConvertTo-SfJobOf $rd
            $built.Job.builderPlace | Should -BeNullOrEmpty
        }
    }
}
