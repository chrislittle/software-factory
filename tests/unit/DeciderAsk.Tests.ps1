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
    function Get-SfState {
        param([object[]]$Questions = @(), [object]$Events = @(), [AllowNull()][object]$WaitAgo = $null, [string[]]$Owners = @('contoso-owner'))
        $wait = if ($null -eq $WaitAgo) { $null } else { $script:now.AddMinutes(-$WaitAgo) }
        InModuleScope SoftwareFactory -Parameters @{ q = $Questions; e = $Events; o = $Owners; w = $wait; n = $script:now } {
            param($q, $e, $o, $w, $n)
            Get-SfDeciderQuestionState -Questions $q -LabelEvents $e -Owners $o -OwnerWaitAt $w -Now $n
        }
    }
}

AfterAll { Unblock-SfExternalCalls }

Describe 'which question to the decider counts (Get-SfDeciderQuestionState)' {

    It 'no question and no wait for the owner: ask' {
        (Get-SfState).State | Should -BeExactly 'ask'
    }

    It 'the FIRST question gives the 30 minutes, whatever the order of the list: <First> minutes old gives <State>' -ForEach @(
        @{ First = 29.9; State = 'waits' }
        @{ First = 30; State = 'none' }
        @{ First = 45; State = 'none' }
    ) {
        $r = Get-SfState -Questions @((New-SfQ 12 1), (New-SfQ 11 $First))
        $r.State | Should -BeExactly $State
        if ($State -eq 'waits') { $r.Question.Id | Should -Be 11 }
        else { $r.Cause | Should -BeExactly 'The decider did not answer in 30 minutes.' }
    }

    It 'an owner removed the label after a question that is past its limit: ask' {
        (Get-SfState -Questions @((New-SfQ 11 50)) -Events @((New-SfLabelEvent 1 20 'labeled' -App 'claude'), (New-SfLabelEvent 2 10))).State | Should -BeExactly 'ask'
    }

    It 'an owner removed the label, and an older question is still inside its limit: that question counts, and no second one comes beside it' {
        $r = Get-SfState -Questions @((New-SfQ 11 40), (New-SfQ 12 15)) -Events @((New-SfLabelEvent 1 12 'labeled' -App 'claude'), (New-SfLabelEvent 2 10))
        $r.State | Should -BeExactly 'waits'
        $r.Question.Id | Should -Be 12
    }

    It 'the first question AFTER the owner removed the label gives the new 30 minutes: <First> minutes old gives <State>' -ForEach @(@{ First = 29; State = 'waits' }, @{ First = 31; State = 'none' }) {
        $r = Get-SfState -Questions @((New-SfQ 10 90), (New-SfQ 11 $First), (New-SfQ 12 2)) -Events @((New-SfLabelEvent 1 50 'labeled' -App 'claude'), (New-SfLabelEvent 2 35))
        $r.State | Should -BeExactly $State
        if ($State -eq 'waits') { $r.Question.Id | Should -Be 11 }
    }

    It 'the last removal of the label was by <Who>: no question counts, and nothing is asked' -ForEach @(
        @{ Who = 'an account that is not an owner'; Login = 'contoso-stranger'; App = $null }
        @{ Who = 'an owner''s login through a GitHub App'; Login = 'contoso-owner'; App = 'claude' }
    ) {
        foreach ($q in @(@(), @((New-SfQ 12 1)))) {
            $r = Get-SfState -Questions $q -Events @((New-SfLabelEvent 1 60), (New-SfLabelEvent 2 40 'labeled'), (New-SfLabelEvent 3 10 -Login $Login -App $App))
            $r.State | Should -BeExactly 'none'
            $r.Cause | Should -BeExactly 'The job waited for the owner, and no owner ended that wait.'
        }
    }

    It 'the status shows a wait for the owner and no owner ended it (<Why>): no question counts' -ForEach @(
        @{ Why = 'no event at all'; Removed = $null }
        @{ Why = 'the owner''s removal is older than the wait'; Removed = 20 }
    ) {
        $e = @(if ($Removed) { New-SfLabelEvent 1 $Removed })
        (Get-SfState -Questions @((New-SfQ 12 1)) -Events $e -WaitAgo 10).State | Should -BeExactly 'none'
    }

    It 'the status shows a wait that an owner ended after it: ask' {
        (Get-SfState -Events @((New-SfLabelEvent 1 10 'labeled'), (New-SfLabelEvent 2 5)) -WaitAgo 9).State | Should -BeExactly 'ask'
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
        $r.State | Should -BeExactly 'not-known'
        $r.Question | Should -BeNullOrEmpty
    }

    It 'two events in the same second: the higher id is the newer one' {
        (Get-SfState -Events @((New-SfLabelEvent 2 5), (New-SfLabelEvent 1 5 'labeled'))).State | Should -BeExactly 'ask'
    }

    It 'the events of another label say nothing' {
        (Get-SfState -Events @((New-SfLabelEvent 1 5 'labeled' -Name 'factory:to-sort'))).State | Should -BeExactly 'ask'
    }
}

Describe 'ask, start or wait (Get-SfDeciderAskPlan)' {
    BeforeAll {
        function Get-SfPlan {
            param([string]$State = 'waits', [double]$Ago = 5, [string[]]$Titles = @(), [bool]$Found = $true)
            $runs = @($Titles | ForEach-Object { @{ display_title = $_; status = 'completed'; conclusion = 'failure' } })
            $q = if ($State -eq 'waits') { New-SfQ 11 $Ago } else { $null }
            InModuleScope SoftwareFactory -Parameters @{ s = $State; q = $q; w = [pscustomobject]@{ Found = $Found; Runs = $runs }; n = $script:now } {
                param($s, $q, $w, $n) Get-SfDeciderAskPlan -State $s -Question $q -Workflow $w -Job 7 -Now $n
            }
        }
    }

    It 'the question waits, and <What>: <Do>' -ForEach @(
        @{ What = 'its run is listed, also a completed one'; Titles = @('Factory decider: job 7, question 11'); Ago = 5; Do = 'wait' }
        @{ What = 'only runs of other questions and jobs are listed'; Titles = @('Factory decider: job 7, question 12', 'Factory decider: job 8, question 11', 'Factory decider: job 7, question 111'); Ago = 5; Do = 'start' }
        @{ What = 'no run is listed and it is 1.9 minutes old'; Titles = @(); Ago = 1.9; Do = 'wait' }
        @{ What = 'no run is listed and it is 2 minutes old'; Titles = @(); Ago = 2; Do = 'start' }
    ) {
        (Get-SfPlan -Titles $Titles -Ago $Ago).Do | Should -BeExactly $Do
    }

    It 'no question: ask' { (Get-SfPlan -State 'ask').Do | Should -BeExactly 'ask' }

    It 'GitHub has no decider workflow, state <State>: none, with the cause' -ForEach @(@{ State = 'ask' }, @{ State = 'waits' }) {
        $r = Get-SfPlan -State $State -Found $false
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
