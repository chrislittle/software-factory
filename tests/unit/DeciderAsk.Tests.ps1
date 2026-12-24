#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-DECIDER-FIRE-1: how the coordinator asks the decider at To sort (design
# section 6, How the coordinator asks the decider). The pure rules and
# the two GitHub calls. The step is in StepTable.Tests.ps1. The whole run, with
# stops at every write, is in Coordinator.Tests.ps1.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    # Every time here is minutes before now.
    $script:now = [DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero)
    function New-SfQ { param([long]$Id, [double]$Ago) [pscustomobject]@{ Id = $Id; At = $script:now.AddMinutes(-$Ago) } }
    function New-SfLabelEvent {
        param([long]$Id, [double]$Ago, [string]$Kind = 'unlabeled', [string]$Login = 'contoso-owner', [AllowNull()][object]$App = $null, [string]$Name = 'factory:needs-owner')
        [ordered]@{ id = $Id; event = $Kind; label = [ordered]@{ name = $Name }; actor = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            created_at = $script:now.AddMinutes(-$Ago).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') }
    }
    function New-SfDRun {
        <# One run of the decider workflow, -Ago minutes old. A completed, failed run counts as any other. #>
        param([double]$Ago, [string]$Title = 'Factory decider: job 7, question 11')
        @{ id = 1; display_title = $Title; status = 'completed'; conclusion = 'failure'; created_at = $script:now.AddMinutes(-$Ago).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ss.fffZ') }
    }
    function Get-SfState {
        <# Both rules as Read-SfDeciderAsk runs them: who ended the wait, then what to do. #>
        param([object[]]$Questions = @(), [object]$Events = @(), [AllowNull()][object]$WaitAgo = $null, [string[]]$Owners = @('contoso-owner'), [object[]]$Runs = @(), [bool]$Found = $true, [long]$Job = 7, [switch]$OwnLabel, [AllowNull()][object]$NoWaitAgo = 0)
        # -NoWaitAgo: when the status comment last showed no wait of the owner.
        $noWait = if ($null -eq $NoWaitAgo) { $null } else { $script:now.AddMinutes(-$NoWaitAgo) }
        $wait = if ($null -eq $WaitAgo) { $null } else { $script:now.AddMinutes(-$WaitAgo) }
        InModuleScope SoftwareFactory -Parameters @{ q = $Questions; e = $Events; o = $Owners; w = $wait; n = $script:now; wf = [pscustomobject]@{ Found = $Found; Runs = $Runs }; j = $Job; own = [bool]$OwnLabel; nw = $noWait } {
            param($q, $e, $o, $w, $n, $wf, $j, $own, $nw)
            $sources = @(@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'factory-app' })
            $series = Get-SfDeciderSeries -LabelEvents $e -Owners $o -OwnerWaitAt $w -Sources $sources -ReadWaitLabel:$own -NoWaitAt $nw
            if ($series.State -cne 'open') { return [pscustomobject]@{ Do = $series.State; Question = $null; Cause = $series.Cause } }
            Get-SfDeciderAskPlan -Questions $q -After $series.After -Workflow $wf -Job $j -Now $n
        }
    }
}

AfterAll { Unblock-SfExternalCalls }

Describe 'which question to the decider counts (Get-SfDeciderSeries, Get-SfDeciderAskPlan)' {

    It 'no question and no wait for the owner: ask' {
        (Get-SfState).Do | Should -BeExactly 'ask'
    }

    It 'the FIRST question gives the 30 minutes, whatever the order of the list: <First> minutes old gives <Do>' -ForEach @(
        @{ First = 29.9; Do = 'start' }
        @{ First = 30; Do = 'none' }
        @{ First = 45; Do = 'none' }
    ) {
        $r = Get-SfState -Questions @((New-SfQ 12 1), (New-SfQ 11 $First))
        $r.Do | Should -BeExactly $Do
        if ($Do -eq 'start') { $r.Question.Id | Should -Be 11 }
        else { $r.Cause | Should -BeExactly 'GitHub lists no run of the decider workflow for this job, 30 minutes after the question.' }
    }

    It 'an owner removed the label after a question that is past its limit: ask' {
        (Get-SfState -Questions @((New-SfQ 11 50)) -Events @((New-SfLabelEvent 1 20 'labeled' -App 'claude'), (New-SfLabelEvent 2 10))).Do | Should -BeExactly 'ask'
    }

    It 'an owner removed the label, and an older question is still inside its limit: that question counts, and no second one comes beside it' {
        $r = Get-SfState -Questions @((New-SfQ 11 40), (New-SfQ 12 15)) -Events @((New-SfLabelEvent 1 12 'labeled' -App 'claude'), (New-SfLabelEvent 2 10))
        $r.Do | Should -BeExactly 'start'
        $r.Question.Id | Should -Be 12
    }

    It 'the first question AFTER the owner removed the label gives the new 30 minutes: <First> minutes old gives <Do>' -ForEach @(@{ First = 29; Do = 'start' }, @{ First = 31; Do = 'none' }) {
        $r = Get-SfState -Questions @((New-SfQ 10 90), (New-SfQ 11 $First), (New-SfQ 12 2)) -Events @((New-SfLabelEvent 1 50 'labeled' -App 'claude'), (New-SfLabelEvent 2 35))
        $r.Do | Should -BeExactly $Do
        if ($Do -eq 'start') { $r.Question.Id | Should -Be 11 }
    }

    It 'the last removal of the label was by <Who>: no question counts, and nothing is asked' -ForEach @(
        @{ Who = 'an account that is not an owner'; Login = 'contoso-stranger'; App = $null }
        @{ Who = 'an owner''s login through a GitHub App'; Login = 'contoso-owner'; App = 'claude' }
    ) {
        foreach ($q in @(@(), @((New-SfQ 12 1)))) {
            $r = Get-SfState -Questions $q -Events @((New-SfLabelEvent 1 60), (New-SfLabelEvent 2 40 'labeled'), (New-SfLabelEvent 3 10 -Login $Login -App $App))
            $r.Do | Should -BeExactly 'none'
            $r.Cause | Should -BeExactly 'The job waited for the owner, and no owner ended that wait.'
        }
    }

    It 'the status shows a wait for the owner and no owner ended it (<Why>): no question counts' -ForEach @(
        @{ Why = 'no event at all'; Removed = $null }
        @{ Why = 'the owner''s removal is older than the wait'; Removed = 20 }
    ) {
        $e = @(if ($Removed) { New-SfLabelEvent 1 $Removed })
        (Get-SfState -Questions @((New-SfQ 12 1)) -Events $e -WaitAgo 10).Do | Should -BeExactly 'none'
    }

    It 'the status shows a wait that an owner ended after it: ask' {
        (Get-SfState -Events @((New-SfLabelEvent 1 10 'labeled'), (New-SfLabelEvent 2 5)) -WaitAgo 9).Do | Should -BeExactly 'ask'
    }

    # SF-READ-WAIT-TIME-1: only the end of a read wait removes the label for
    # the coordinator, so its own pair of events is no wait of the owner.
    It 'the coordinator set the label and removed it (<Pairs> times): ask' -ForEach @(@{ Pairs = 1 }, @{ Pairs = 2 }) {
        $e = @(foreach ($n in 1..$Pairs) {
                New-SfLabelEvent (10 * $n) (60 - 10 * $n) 'labeled' -App 'factory-app'
                New-SfLabelEvent (10 * $n + 1) (55 - 10 * $n) -App 'factory-app'
            })
        (Get-SfState -Events $e).Do | Should -BeExactly 'ask'
    }

    It 'a pair of the coordinator after <Before>: <Do>' -ForEach @(
        @{ Before = 'an owner''s removal'; Login = 'contoso-owner'; Do = 'ask' }
        @{ Before = 'a stranger''s removal'; Login = 'contoso-stranger'; Do = 'none' }
    ) {
        $e = @((New-SfLabelEvent 1 60 'labeled' -App 'factory-app'), (New-SfLabelEvent 2 50 -Login $Login),
            (New-SfLabelEvent 3 40 'labeled' -App 'factory-app'), (New-SfLabelEvent 4 30 -App 'factory-app'))
        (Get-SfState -Events $e).Do | Should -BeExactly $Do
    }

    It 'the owner''s removal before a pair of the coordinator still starts the series: a question from before it does not count' {
        $e = @((New-SfLabelEvent 1 60 'labeled' -App 'factory-app'), (New-SfLabelEvent 2 50),
            (New-SfLabelEvent 3 40 'labeled' -App 'factory-app'), (New-SfLabelEvent 4 30 -App 'factory-app'))
        (Get-SfState -Events $e -Questions @((New-SfQ 11 55))).Do | Should -BeExactly 'ask'
        (Get-SfState -Events $e -Questions @((New-SfQ 11 45))).Do | Should -BeExactly 'none' -Because 'the question of the series is past its 30 minutes'
    }

    It 'the label was set by <Setter> and removed by <Remover>: no question counts' -ForEach @(
        @{ Setter = 'an owner'; SetApp = $null; Remover = 'the coordinator'; RemoveApp = 'factory-app' }
        @{ Setter = 'the coordinator'; SetApp = 'factory-app'; Remover = 'another GitHub App'; RemoveApp = 'claude' }
    ) {
        $e = @((New-SfLabelEvent 1 20 'labeled' -App $SetApp), (New-SfLabelEvent 2 10 -App $RemoveApp))
        (Get-SfState -Events $e).Do | Should -BeExactly 'none'
    }

    It 'a pair of the coordinator, and the status shows another wait for the owner: no question counts' {
        $e = @((New-SfLabelEvent 1 20 'labeled' -App 'factory-app'), (New-SfLabelEvent 2 10 -App 'factory-app'))
        (Get-SfState -Events $e -WaitAgo 5).Do | Should -BeExactly 'none'
    }

    # Review round 3: a stop that throws sets only the label, and a worker with
    # the coordinator's login and GitHub App can remove it. A read wait leaves
    # its mark, or a status that was written after the removal.
    It 'a pair of the coordinator, removed 10 minutes ago, and <Status>: <Do>' -ForEach @(
        @{ Status = 'no status comment that can be read'; Ago = $null; Do = 'none' }
        @{ Status = 'the status is older than the removal'; Ago = 11; Do = 'none' }
        @{ Status = 'the status was written in the second of the removal'; Ago = 10; Do = 'ask' }
        @{ Status = 'the status is newer than the removal'; Ago = 9; Do = 'ask' }
    ) {
        $e = @((New-SfLabelEvent 1 20 'labeled' -App 'factory-app'), (New-SfLabelEvent 2 10 -App 'factory-app'))
        (Get-SfState -Events $e -NoWaitAgo $Ago).Do | Should -BeExactly $Do
    }

    It 'the label of a read wait is on the job ticket: ask when it is the read wait''s own, else Not known' {
        $e = @(New-SfLabelEvent 1 20 'labeled' -App 'factory-app')
        (Get-SfState -Events $e -OwnLabel).Do | Should -BeExactly 'ask'
        (Get-SfState -Events $e).Do | Should -BeExactly 'not-known'
    }

    It '<Why>: Not known, never an ask' -ForEach @(
        @{ Why = 'the newest event says the label is there (GitHub lists the removal late)'; Case = 'late' }
        @{ Why = 'the events were not read'; Case = 'noevents' }
        @{ Why = 'the settings name no owner'; Case = 'noowners' }
        @{ Why = 'an event with no time'; Case = 'notime' }
        @{ Why = 'an event with no id'; Case = 'noid' }
    ) {
        $labeled = New-SfLabelEvent 1 10 'labeled'
        $r = switch ($Case) {
            'late' { Get-SfState -Events @($labeled) }
            'noevents' { Get-SfState -Events $null }
            'noowners' { Get-SfState -Owners @() }
            'notime' { $labeled['created_at'] = 'x'; Get-SfState -Events @($labeled) }
            'noid' { $e = New-SfLabelEvent 2 5; $e['id'] = $null; Get-SfState -Events @($labeled, $e) }
        }
        $r.Do | Should -BeExactly 'not-known'
        $r.Question | Should -BeNullOrEmpty
    }

    It 'two events in the same second: the higher id is the newer one' {
        (Get-SfState -Events @((New-SfLabelEvent 2 5), (New-SfLabelEvent 1 5 'labeled'))).Do | Should -BeExactly 'ask'
    }

    It 'the events of another label say nothing' {
        (Get-SfState -Events @((New-SfLabelEvent 1 5 'labeled' -Name 'factory:to-sort'))).Do | Should -BeExactly 'ask'
    }
}

Describe 'ask, start or wait (Get-SfDeciderAskPlan)' {

    It 'a question 5 minutes old, and <What>: <Do>' -ForEach @(
        @{ What = 'its run is listed'; Titles = @('Factory decider: job 7, question 11'); Do = 'wait' }
        # Changed on purpose by the review: one start for each series, so a
        # run for another question of the job counts too.
        @{ What = 'a run for another question of the job is listed'; Titles = @('Factory decider: job 7, question 12'); Do = 'wait' }
        @{ What = 'only names that are not of this job are listed'; Titles = @('Factory decider: job 8, question 11', 'Factory decider: job 77, question 11', 'Factory decider: job 17, question 11', 'factory decider: job 7, question 11', 'Factory decider: job 7, question 11 b', 'x Factory decider: job 7, question 11', 'Factory decider: job 7, question '); Do = 'start' }
    ) {
        $r = Get-SfState -Questions @((New-SfQ 11 5)) -Runs @($Titles | ForEach-Object { New-SfDRun 4 $_ })
        $r.Do | Should -BeExactly $Do
        $r.Question.Id | Should -Be 11
    }

    It 'no run is listed and the question is <Ago> minutes old: <Do>' -ForEach @(@{ Ago = 1.9; Do = 'too-new' }, @{ Ago = 2; Do = 'start' }) {
        (Get-SfState -Questions @((New-SfQ 11 $Ago))).Do | Should -BeExactly $Do
    }

    It 'the question is gone and its run is <Ago> minutes old: <Do>, never an ask' -ForEach @(@{ Ago = 1; Do = 'wait' }, @{ Ago = 29.9; Do = 'wait' }, @{ Ago = 30; Do = 'none' }, @{ Ago = 90; Do = 'none' }) {
        $r = Get-SfState -Runs @((New-SfDRun $Ago))
        $r.Do | Should -BeExactly $Do
        if ($Do -eq 'none') { $r.Cause | Should -BeExactly 'The decider did not answer in 30 minutes.' }
    }

    It 'the 30 minutes go from the EARLIEST of the questions and the runs: question <Q>, runs 5 and <R> minutes old gives <Do>' -ForEach @(
        @{ Q = 3; R = 31; Do = 'none' }, @{ Q = 31; R = 4; Do = 'none' }, @{ Q = 3; R = 29; Do = 'wait' }
    ) {
        (Get-SfState -Questions @((New-SfQ 11 $Q)) -Runs @((New-SfDRun 5), (New-SfDRun $R))).Do | Should -BeExactly $Do
    }

    It 'a run from before the owner ended the wait does not count: ask' {
        (Get-SfState -Runs @((New-SfDRun 40)) -Events @((New-SfLabelEvent 1 8 'labeled'), (New-SfLabelEvent 2 5))).Do | Should -BeExactly 'ask'
    }

    It 'a run from the second of the owner''s answer counts' {
        (Get-SfState -Runs @((New-SfDRun 5)) -Events @((New-SfLabelEvent 1 8 'labeled'), (New-SfLabelEvent 2 5))).Do | Should -BeExactly 'wait'
    }

    It 'an older question that still counts: <What> gives <Do>' -ForEach @(
        @{ What = 'its own run from before the owner''s answer'; Q = 15; R = 14; Do = 'wait' }
        @{ What = 'its run sent after the owner''s answer'; Q = 15; R = 3; Do = 'wait' }
        @{ What = 'that run, when the question is 31 minutes old'; Q = 31; R = 3; Do = 'none' }
    ) {
        (Get-SfState -Questions @((New-SfQ 11 $Q)) -Runs @((New-SfDRun $R)) -Events @((New-SfLabelEvent 1 8 'labeled'), (New-SfLabelEvent 2 5))).Do | Should -BeExactly $Do
    }

    It 'a run list with <Why>: Not known, never "no run"' -ForEach @(
        @{ Why = 'a run of this job that has no time'; Run = @{ display_title = 'Factory decider: job 7, question 11' } }
        @{ Why = 'a run of this job with a time that is no time'; Run = @{ display_title = 'Factory decider: job 7, question 11'; created_at = 'x' } }
        @{ Why = 'a run with no name'; Run = @{ created_at = '2026-12-24T11:59:00Z' } }
        @{ Why = 'an item that is no run'; Run = 'x' }
    ) {
        (Get-SfState -Runs @($Run)).Do | Should -BeExactly 'not-known'
        (Get-SfState -Runs @($Run) -Questions @((New-SfQ 11 5))).Do | Should -BeExactly 'not-known'
    }

    It 'a run of another job with no time says nothing about this job' {
        (Get-SfState -Runs @(@{ display_title = 'Factory decider: job 8, question 11' })).Do | Should -BeExactly 'ask'
    }

    It 'GitHub has no decider workflow, <Count> questions: none, with the cause' -ForEach @(@{ Count = 0 }, @{ Count = 1 }) {
        $r = Get-SfState -Found $false -Questions @(if ($Count) { New-SfQ 11 5 })
        $r.Do | Should -BeExactly 'none'
        $r.Cause | Should -BeExactly 'GitHub does not have the decider workflow of the target.'
    }
}

Describe 'the decider workflow of the registry (Test-SfDeciderWorkflowOn)' {
    It '<Why>: <Want>' -ForEach @(
        @{ Why = 'proven and on'; Change = @{ proof = 'proven' }; Want = $true }
        @{ Why = 'to prove, and the owner accepts it'; Change = @{ proof = 'to-prove'; ownerAcceptsUnproven = $true }; Want = $true }
        @{ Why = 'as the catalogue has it now'; Change = @{}; Want = $false }
        @{ Why = 'proven and off'; Change = @{ proof = 'proven'; on = $false }; Want = $false }
        @{ Why = 'another role'; Change = @{ proof = 'proven'; roles = @('builder') }; Want = $false }
        @{ Why = 'another decider'; Change = @{ proof = 'proven'; key = 'routine-decider' }; Want = $false }
    ) {
        $catalog = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json')) | ConvertFrom-Json -AsHashtable
        $entry = @($catalog.workTypes | Where-Object { $_.key -ceq 'decider-workflow' })[0]
        foreach ($k in $Change.Keys) { $entry[$k] = $Change[$k] }
        InModuleScope SoftwareFactory -Parameters @{ e = $entry } {
            param($e)
            Mock Test-SfWorkTypeRegistryMark { $true }
            Test-SfDeciderWorkflowOn -Registry @{ workTypes = @($e) }
        } | Should -Be $Want
    }

    It 'a registry that was not read, or that no reader checked: false' {
        InModuleScope SoftwareFactory {
            Test-SfDeciderWorkflowOn -Registry $null | Should -BeFalse
            Test-SfDeciderWorkflowOn -Registry @{ workTypes = @(@{ key = 'decider-workflow'; roles = @('decider'); on = $true; proof = 'proven' }) } | Should -BeFalse
        }
    }
}

Describe 'which job needs the decider (Test-SfJobFactsNeedDecider)' {
    It 'labels <Labels>: <Want>' -ForEach @(
        @{ Labels = @('factory:to-sort'); Want = $true }
        @{ Labels = @('complexity:simple'); Want = $true }
        @{ Labels = @('scope:one-job'); Want = $true }
        @{ Labels = @('scope:one-job', 'complexity:complex'); Want = $false }
        @{ Labels = @('scope:too-big'); Want = $false }
        @{ Labels = @('scope:one-job', 'scope:too-big'); Want = $false }
        @{ Labels = @('scope:other'); Want = $false }
        @{ Labels = @('complexity:other'); Want = $false }
        @{ Labels = @('complexity:simple', 'complexity:complex'); Want = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ l = $Labels } { param($l) Test-SfJobFactsNeedDecider -Labels $l } | Should -Be $Want
    }
}

Describe 'the GitHub calls (DeciderGitHub.ps1)' {
    BeforeAll {
        function Read-SfRunsWith {
            param([scriptblock]$Rest)
            InModuleScope SoftwareFactory -Parameters @{ r = $Rest } {
                param($r)
                $script:daRest = $r
                $script:daCalls = [System.Collections.Generic.List[object]]::new()
                Mock Invoke-SfGitHubRest { $script:daCalls.Add([pscustomobject]@{ Method = $Method; Path = $Path; Query = $Query; Body = $Body }); & $script:daRest }
                $out = $null; $threw = $null
                try { $out = Read-SfDeciderWorkflowRuns -Repository 'contoso/target' -Branch 'trunk' } catch { $threw = $_.Exception.Message }
                [pscustomobject]@{ Out = $out; Threw = $threw; Calls = @($script:daCalls) }
            }
        }
    }

    It 'reads the dispatch runs of factory-decider.yml on the branch' {
        $r = Read-SfRunsWith { @(, [ordered]@{ total_count = 1; workflow_runs = @(@{ id = 1; display_title = 'x' }) }) }
        $r.Threw | Should -BeNullOrEmpty
        $r.Out.Found | Should -BeTrue
        @($r.Out.Runs).Count | Should -Be 1
        $r.Calls[0].Path | Should -BeExactly 'repos/contoso/target/actions/workflows/factory-decider.yml/runs'
        $r.Calls[0].Query.event | Should -BeExactly 'workflow_dispatch'
        $r.Calls[0].Query.branch | Should -BeExactly 'trunk'
    }

    It 'HTTP 404: not found, with no throw' {
        $r = Read-SfRunsWith { throw 'GitHub answered HTTP 404 for GET x.' }
        $r.Threw | Should -BeNullOrEmpty
        $r.Out.Found | Should -BeFalse
    }

    It '<Why>: throws, never an empty list' -ForEach @(
        @{ Why = 'HTTP 500'; Rest = { throw 'GitHub answered HTTP 500 for GET x.' } }
        @{ Why = 'HTTP 403'; Rest = { throw 'GitHub answered HTTP 403 for GET x.' } }
        @{ Why = 'fewer runs than GitHub counts'; Rest = { @(, [ordered]@{ total_count = 2; workflow_runs = @(@{ id = 1; display_title = 'x' }) }) } }
    ) {
        $r = Read-SfRunsWith $Rest
        $r.Threw | Should -Not -BeNullOrEmpty
        $r.Out | Should -BeNullOrEmpty
    }

    It 'one dispatch: a POST with the branch, the job and the question as text' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest { }
            Send-SfDeciderDispatch -Repository 'contoso/target' -Branch 'trunk' -Job 7 -Question 5001
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly -ParameterFilter {
                $Method -ceq 'POST' -and $Path -ceq 'repos/contoso/target/actions/workflows/factory-decider.yml/dispatches' -and
                $Body.ref -ceq 'trunk' -and $Body.inputs.job -ceq '7' -and $Body.inputs.question -ceq '5001' -and $Body.inputs.Count -eq 2
            }
        }
    }
}

Describe 'the questions that Get-SfJobFactsAnswer gives' {
    It 'an ask record with no comment id is Not known: the coordinator could not name its run' {
        $settings = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        foreach ($id in $null, [long]77) {
            $r = InModuleScope SoftwareFactory -Parameters @{ s = $settings; i = $id; n = $script:now } {
                param($s, $i, $n)
                $at = $n.AddMinutes(-5).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ')
                $source = @($s.trustedSources | Where-Object { $_.kind -ceq 'coordinator' })[0]
                $c = [ordered]@{ id = $i; body = (New-SfDeciderAskRecord -Issue 7 -Item 'SF-DEMO-1'); user = @{ login = $source.login }; performed_via_github_app = @{ slug = $source.performedViaGitHubApp }; created_at = $at; updated_at = $at }
                Get-SfJobFactsAnswer -Comments @($c) -Job 7 -Item 'SF-DEMO-1' -TrustedSources $s.trustedSources -Owners $s.owners -CoordinatorSources @($source) -Now $n
            }
            if ($null -eq $id) { $r.Result | Should -BeExactly 'not-known'; $r.Questions | Should -BeNullOrEmpty }
            else { $r.Result | Should -BeExactly 'waits'; $r.Questions[0].Id | Should -Be 77 }
        }
    }
}
