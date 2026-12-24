#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-OWNER-LABEL-RULE-1: who may clear the owner wait, change the round and
# change the work type of a job ticket (design section 4, The labels of a job
# ticket that gate a step; CLAUDE.md hard rules 12 and 13).
#
# The rules are pure functions on the labels and the issue events of the job
# ticket. The events here have the shape GitHub gives (measured on the control
# issue, tests/fixtures/merge-proof/sandbox-control.json). Coordinator.Tests.ps1
# drives the same rules through a whole coordinator run.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:wait = 'factory:needs-owner'
    $script:owners = @('contoso-owner')
    # A coordinator with an identity of its own, so that no two accounts here
    # are the same: a mixed-up author shows.
    $script:sources = @([ordered]@{ kind = 'coordinator'; login = 'contoso-coordinator[bot]'; performedViaGitHubApp = 'contoso-coordinator' })
    $script:who = @{
        owner            = @{ login = 'contoso-owner'; app = $null }
        # GITHUB_TOKEN or an App with the coordinator's own pair.
        coordinator      = @{ login = 'contoso-coordinator[bot]'; app = 'contoso-coordinator' }
        # The same App login with a null App field.
        coordinatorNoApp = @{ login = 'contoso-coordinator[bot]'; app = $null }
        # The coordinator's login through another GitHub App.
        coordinatorOther = @{ login = 'contoso-coordinator[bot]'; app = 'contoso-other' }
        worker           = @{ login = 'contoso-worker'; app = $null }
        # A GitHub App that uses the owner's login, as a cloud scheduled task.
        ownerApp         = @{ login = 'contoso-owner'; app = 'claude' }
        ownerCapitals    = @{ login = 'Contoso-Owner'; app = $null }
        deleted          = @{ login = $null; app = $null }
        noField          = @{ login = 'contoso-owner'; app = 'none' }
    }

    function New-SfRuleEvent {
        <# The events of a job ticket from lines "<who> +<label>" (labeled) or "<who> -<label>" (unlabeled), one second apart. #>
        param([AllowEmptyCollection()][string[]]$Lines = @(), [switch]$OneSecond)
        $n = 0
        , @(foreach ($line in $Lines) {
                $n++
                $m = [regex]::Match($line, '^(\w+) ([+-])(.+)$')
                if (-not $m.Success -or -not $script:who.ContainsKey($m.Groups[1].Value)) { throw "The test line '$line' names no event." }
                $by = $script:who[$m.Groups[1].Value]
                $e = @{
                    id         = [long](9000 + $n)
                    event      = $(if ($m.Groups[2].Value -eq '+') { 'labeled' } else { 'unlabeled' })
                    label      = @{ name = $m.Groups[3].Value }
                    actor      = $(if ($null -eq $by.login) { $null } else { @{ login = $by.login } })
                    created_at = '2026-12-24T10:00:{0:00}Z' -f $(if ($OneSecond) { 0 } else { $n })
                }
                if ($by.app -cne 'none') { $e.performed_via_github_app = $(if ($null -eq $by.app) { $null } else { @{ slug = $by.app } }) }
                $e
            })
    }
    function Get-SfRules {
        param([string[]]$Labels = @(), [AllowNull()]$Events, [string[]]$OwnLabels = @(), [AllowNull()]$Owners = $script:owners, [AllowNull()]$Sources = $script:sources)
        InModuleScope SoftwareFactory -Parameters @{ l = $Labels; e = $Events; o = $Owners; s = $Sources; w = $OwnLabels } {
            param($l, $e, $o, $s, $w)
            Get-SfJobLabelRules -Labels $l -Events $e -Owners $o -CoordinatorSources $s -OwnLabels $w
        }
    }
    function Get-SfWait {
        param([AllowNull()]$Labels = @(), [AllowNull()]$Events, [AllowNull()]$Owners = $script:owners)
        InModuleScope SoftwareFactory -Parameters @{ l = $Labels; e = $Events; o = $Owners } { param($l, $e, $o) Get-SfOwnerWaitState -Labels $l -Events $e -Owners $o }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the owner wait: only an owner''s own event clears it' {

    It '<What>: <Want>' -ForEach @(
        @{ What = 'the label was never set'; Lines = @(); On = $false; Want = $false }
        @{ What = 'the label is on'; Lines = @('coordinator +factory:needs-owner'); On = $true; Want = $true }
        @{ What = 'the label is on, and a worker set it'; Lines = @('worker +factory:needs-owner'); On = $true; Want = $true }
        @{ What = 'the label is on, and GitHub lists no event yet'; Lines = @(); On = $true; Want = $true }
        @{ What = 'an owner removed it'; Lines = @('coordinator +factory:needs-owner', 'owner -factory:needs-owner'); On = $false; Want = $false }
        @{ What = 'a worker removed it'; Lines = @('coordinator +factory:needs-owner', 'worker -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'a GitHub App removed it with the owner''s login'; Lines = @('coordinator +factory:needs-owner', 'ownerApp -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'the coordinator removed it'; Lines = @('coordinator +factory:needs-owner', 'coordinator -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'a deleted account removed it'; Lines = @('coordinator +factory:needs-owner', 'deleted -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'the owner''s login in other capitals removed it'; Lines = @('coordinator +factory:needs-owner', 'ownerCapitals -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'the wait was the owner''s, and a worker removed it'; Lines = @('owner +factory:needs-owner', 'worker -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'an account set the wait, and a worker removed it'; Lines = @('worker +factory:needs-owner', 'worker -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'a worker removed it, set it and removed it again'; Lines = @('coordinator +factory:needs-owner', 'worker -factory:needs-owner', 'worker +factory:needs-owner', 'worker -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'a worker removed it, the coordinator set it, and an owner removed it'; Lines = @('coordinator +factory:needs-owner', 'worker -factory:needs-owner', 'coordinator +factory:needs-owner', 'owner -factory:needs-owner'); On = $false; Want = $false }
        @{ What = 'an owner cleared one wait, and a worker removed the next'; Lines = @('coordinator +factory:needs-owner', 'owner -factory:needs-owner', 'coordinator +factory:needs-owner', 'worker -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'the label name is in capitals'; Lines = @('coordinator +Factory:Needs-Owner', 'worker -Factory:Needs-Owner'); On = $false; Want = $true }
        @{ What = 'only another label changed'; Lines = @('worker +factory:ready', 'worker -factory:ready'); On = $false; Want = $false }
        @{ What = 'the label is off, and no event removed it'; Lines = @('coordinator +factory:needs-owner'); On = $false; Want = $null }
        @{ What = 'the author of the removal is Not known'; Lines = @('coordinator +factory:needs-owner', 'noField -factory:needs-owner'); On = $false; Want = $null }
        @{ What = 'the author of the removal is Not known, and an owner removed it after that'; Lines = @('coordinator +factory:needs-owner', 'noField -factory:needs-owner', 'coordinator +factory:needs-owner', 'owner -factory:needs-owner'); On = $false; Want = $false }
    ) {
        Get-SfWait -Labels @(if ($On) { $script:wait } else { 'factory:ci' }) -Events (New-SfRuleEvent $Lines) | Should -Be $Want
    }

    It 'the order is by the time and then the id, never the order of the list' {
        $events = New-SfRuleEvent @('coordinator +factory:needs-owner', 'owner -factory:needs-owner', 'coordinator +factory:needs-owner', 'worker -factory:needs-owner') -OneSecond
        [array]::Reverse($events)
        Get-SfWait -Events $events | Should -BeTrue
        $events = New-SfRuleEvent @('coordinator +factory:needs-owner', 'worker -factory:needs-owner', 'coordinator +factory:needs-owner', 'owner -factory:needs-owner')
        [array]::Reverse($events)
        Get-SfWait -Events $events | Should -BeFalse
    }

    It 'is Not known, never a pass, when <What>' -ForEach @(
        @{ What = 'the events were not read'; Break = { $null } }
        @{ What = 'the events are not a list'; Break = { @{ message = 'x' } } }
        @{ What = 'an event is not an object'; Break = { param($e) , @($e + 'x') } }
        @{ What = 'an event has no label name'; Break = { param($e) $e[0].label = $null; , $e } }
        @{ What = 'the event has no id'; Break = { param($e) $e[0].Remove('id'); , $e } }
        @{ What = 'the event has no time'; Break = { param($e) $e[0].created_at = 'soon'; , $e } }
    ) {
        $events = & $Break (New-SfRuleEvent @('coordinator +factory:needs-owner', 'owner -factory:needs-owner'))
        $got = Get-SfWait -Events $events
        ($null -eq $got) | Should -BeTrue
    }

    It 'is Not known with no owners read, or with no labels read' {
        ($null -eq (Get-SfWait -Events (New-SfRuleEvent @()) -Owners $null)) | Should -BeTrue
        ($null -eq (Get-SfWait -Labels $null -Events (New-SfRuleEvent @()))) | Should -BeTrue
    }
}

Describe 'the round: only an owner lowers it, and the coordinator raises it by one' {

    It '<What>: counts' -ForEach @(
        @{ What = 'no round label'; Labels = @(); Lines = @() }
        @{ What = 'the coordinator started round 1'; Labels = @('round:1'); Lines = @('coordinator +round:1') }
        @{ What = 'the coordinator''s login with no GitHub App on the event'; Labels = @('round:1'); Lines = @('coordinatorNoApp +round:1') }
        @{ What = 'the coordinator raised the round to 3'; Labels = @('round:3'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'coordinator +round:3', 'coordinator -round:2') }
        @{ What = 'a stopped run left both labels'; Labels = @('round:1', 'round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2') }
        @{ What = 'the first round label that the coordinator set is round 2'; Labels = @('round:2'); Lines = @('coordinator +round:2') }
        @{ What = 'an owner set round 1 again after round 3'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'coordinator +round:3', 'coordinator -round:2', 'owner -round:3', 'owner +round:1') }
        @{ What = 'the coordinator went on from the round of an owner'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator +round:3', 'owner -round:3', 'owner -round:2', 'owner -round:1', 'owner +round:1', 'coordinator +round:2', 'coordinator -round:1') }
        @{ What = 'an owner removed the round, and the coordinator starts at 1'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'owner -round:2', 'coordinator +round:1') }
        @{ What = 'an owner put back what a worker changed'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'worker -round:2', 'worker +round:1', 'owner -round:1', 'owner +round:2') }
        @{ What = 'a worker removed an older round label'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'worker -round:1') }
        @{ What = 'a worker set the label that was on'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'worker +round:2') }
    ) {
        $rules = Get-SfRules -Labels $Labels -Events (New-SfRuleEvent $Lines)
        $rules.known | Should -BeTrue
        $rules.round | Should -BeNullOrEmpty
    }

    It '<What>: does not count' -ForEach @(
        @{ What = 'a worker reset the round to 1'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'worker -round:2', 'worker +round:1') }
        @{ What = 'a worker set the first round label'; Labels = @('round:1'); Lines = @('worker +round:1') }
        @{ What = 'a GitHub App with the owner''s login reset the round'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'ownerApp -round:2', 'ownerApp +round:1') }
        @{ What = 'the coordinator''s login through another GitHub App'; Labels = @('round:1'); Lines = @('coordinatorOther +round:1') }
        @{ What = 'the coordinator''s own identity lowered the round'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'coordinator +round:1', 'coordinator -round:2') }
        @{ What = 'the coordinator''s own identity jumped over a round'; Labels = @('round:3'); Lines = @('coordinator +round:1', 'coordinator +round:3', 'coordinator -round:1') }
        @{ What = 'a worker removed the round label'; Labels = @(); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'worker -round:2') }
        @{ What = 'a worker removed the round label and set the same one'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'worker -round:2', 'worker +round:2') }
        @{ What = 'a worker removed the round label, and the coordinator set round 1'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1', 'worker -round:2', 'coordinator +round:1') }
        @{ What = 'the label name is in capitals'; Labels = @('Round:1'); Lines = @('worker +Round:1') }
    ) {
        $rules = Get-SfRules -Labels $Labels -Events (New-SfRuleEvent $Lines)
        $rules.known | Should -BeTrue
        $rules.round | Should -BeLike 'Round: a change of the round label does not count.*'
        $rules.workType | Should -BeNullOrEmpty -Because 'the round says nothing about the work type'
    }
}

Describe 'the work type: the coordinator sets it once, and only an owner replaces it' {

    It '<What>: counts' -ForEach @(
        @{ What = 'no work type label'; Labels = @(); Lines = @() }
        @{ What = 'the coordinator routed the job'; Labels = @('worker:a'); Lines = @('coordinator +worker:a') }
        @{ What = 'an owner set it before routing'; Labels = @('worker:a'); Lines = @('owner +worker:a') }
        @{ What = 'an owner replaced it'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'owner -worker:a', 'owner +worker:b') }
        @{ What = 'an owner added the new type and then removed the old one'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'owner +worker:b', 'owner -worker:a') }
        @{ What = 'an owner removed it, and the coordinator routed again'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'owner -worker:a', 'coordinator +worker:b') }
    ) {
        $rules = Get-SfRules -Labels $Labels -Events (New-SfRuleEvent $Lines)
        $rules.known | Should -BeTrue
        $rules.workType | Should -BeNullOrEmpty
    }

    It '<What>: does not count' -ForEach @(
        @{ What = 'a worker set it'; Labels = @('worker:a'); Lines = @('worker +worker:a') }
        @{ What = 'a worker replaced it'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'worker -worker:a', 'worker +worker:b') }
        @{ What = 'a worker replaced the type of the owner'; Labels = @('worker:b'); Lines = @('owner +worker:a', 'worker -worker:a', 'worker +worker:b') }
        @{ What = 'the coordinator''s own identity replaced it'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'coordinator +worker:b', 'coordinator -worker:a') }
        @{ What = 'a worker removed it'; Labels = @(); Lines = @('coordinator +worker:a', 'worker -worker:a') }
        @{ What = 'a worker removed it, and the coordinator routed again'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'worker -worker:a', 'coordinator +worker:b') }
    ) {
        $rules = Get-SfRules -Labels $Labels -Events (New-SfRuleEvent $Lines)
        $rules.known | Should -BeTrue
        $rules.workType | Should -BeLike 'Work type: a change of the work type label does not count.*'
        $rules.round | Should -BeNullOrEmpty -Because 'the work type says nothing about the round'
    }
}

Describe 'the round and the work type: Not known is its own answer' {

    It '<What>: Not known' -ForEach @(
        @{ What = 'a round label with no event'; Labels = @('round:1'); Lines = @() }
        @{ What = 'a work type label with no event'; Labels = @('worker:a'); Lines = @('coordinator +round:1') }
        @{ What = 'a label on the job ticket that the events removed'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'owner -round:1') }
        @{ What = 'the newest round label is gone, and no event removed it'; Labels = @(); Lines = @('coordinator +round:1') }
        @{ What = 'the author of the label is Not known'; Labels = @('round:1'); Lines = @('noField +round:1') }
        @{ What = 'the author of the removal is Not known'; Labels = @(); Lines = @('coordinator +worker:a', 'noField -worker:a') }
        @{ What = 'the owner wait is Not known'; Labels = @(); Lines = @('coordinator +factory:needs-owner') }
    ) {
        (Get-SfRules -Labels $Labels -Events (New-SfRuleEvent $Lines)).known | Should -BeFalse
    }

    It 'an owner''s own event clears a Not known author' {
        (Get-SfRules -Labels @('round:1') -Events (New-SfRuleEvent @('noField +round:1', 'owner -round:1', 'owner +round:1'))).known | Should -BeTrue
        (Get-SfRules -Labels @('worker:a') -Events (New-SfRuleEvent @('coordinator +worker:a', 'noField -worker:a', 'owner +worker:a'))).known | Should -BeTrue
    }

    It 'a rule that says no comes before a part that is Not known' {
        $rules = Get-SfRules -Labels @('round:1', 'worker:a') -Events (New-SfRuleEvent @('worker +round:1'))
        $rules.known | Should -BeFalse
        $rules.round | Should -Not -BeNullOrEmpty
    }

    It 'with <What>, nothing is known' -ForEach @(
        @{ What = 'no events'; Change = @{ Events = $null } }
        @{ What = 'no owners'; Change = @{ Owners = $null } }
        @{ What = 'no coordinator sources'; Change = @{ Sources = $null } }
    ) {
        $with = @{ Labels = @('round:1', 'worker:a'); Events = (New-SfRuleEvent @('coordinator +round:1', 'coordinator +worker:a')) }
        foreach ($k in $Change.Keys) { $with[$k] = $Change[$k] }
        (Get-SfRules @with).known | Should -BeFalse
    }

    It 'a settings file with no coordinator source trusts only the owner' {
        $rules = Get-SfRules -Labels @('round:1') -Events (New-SfRuleEvent @('coordinator +round:1')) -Sources @()
        $rules.known | Should -BeTrue
        $rules.round | Should -Not -BeNullOrEmpty
    }

    It 'a label the run itself wrote counts before GitHub lists its event, and one that it did not write does not' {
        $events = New-SfRuleEvent @('coordinator +round:1', 'coordinator +worker:a')
        $rules = Get-SfRules -Labels @('round:2', 'worker:a') -Events $events -OwnLabels @('round:2')
        $rules.known | Should -BeTrue
        $rules.round | Should -BeNullOrEmpty
        (Get-SfRules -Labels @('round:2', 'worker:a') -Events $events -OwnLabels @('round:3')).known | Should -BeFalse
    }

    It 'a label the run wrote does not hide the change of another account' {
        (Get-SfRules -Labels @('round:1') -Events (New-SfRuleEvent @('coordinator +round:1', 'worker -round:1', 'worker +round:1')) -OwnLabels @('round:1')).round | Should -Not -BeNullOrEmpty
        (Get-SfRules -Labels @('round:1') -Events (New-SfRuleEvent @('worker +round:1')) -OwnLabels @('round:1')).round | Should -Not -BeNullOrEmpty
    }
}

Describe 'one parser of the label events' {

    It '<Reader> reads the events with Get-SfLabelEventList' -ForEach @(
        @{ Reader = 'Get-SfControlLabelState'; Call = { Get-SfControlLabelState -Labels @() -Events @() -Owners @('contoso-owner') -Name 'factory:paused' } }
        @{ Reader = 'Get-SfOwnerLabelRemovedTime'; Call = { Get-SfOwnerLabelRemovedTime -Events @() -Owners @('contoso-owner') -Name 'factory:needs-owner' } }
        @{ Reader = 'Get-SfOwnerWaitState'; Call = { Get-SfOwnerWaitState -Labels @() -Events @() -Owners @('contoso-owner') } }
        @{ Reader = 'Get-SfTrustedLabelProblem'; Call = { Get-SfTrustedLabelProblem -Kind round -Labels @() -Events @() -Owners @('contoso-owner') -CoordinatorSources @() } }
    ) {
        Mock -ModuleName SoftwareFactory Get-SfLabelEventList { , @() }
        $null = InModuleScope SoftwareFactory $Call
        Should -Invoke -ModuleName SoftwareFactory Get-SfLabelEventList -Times 1 -Exactly
    }
}

Describe 'the step table: the labels that gate a step' {
    BeforeAll {
        $script:C = 'c' * 40
        function New-SfRuleJob {
            <# A job at a state that the step table would move or wait on with no owner; -Rules gives labelRules. #>
            param([string]$State = 'ready', [AllowNull()]$Rules = [ordered]@{ ownerWait = $false; round = $null; workType = $null }, [string[]]$More = @(), [AllowNull()][string]$StatusBody = $null, [hashtable]$Change = @{})
            $job = [ordered]@{
                issue = 7; item = 'SF-DEMO-1'; labels = @("factory:$State", 'worker:pc-claude', 'round:1') + $More; statusComment = $(if ($StatusBody) { $StatusBody } else { $null })
                branch = @{ head = $script:C }; pullRequest = $null; ciRuns = @(); verdicts = @()
                workers = @($(if ($State -eq 'building') { @{ kind = 'builder'; round = 1; startCommit = $null; state = 'running' } } elseif ($State -eq 'review') { @{ kind = 'reviewer'; round = 1; startCommit = $script:C; state = 'running' } }))
                builderRoom = $true; ciRunners = 'fixed'; lock = 'held'; guardDecision = $null; readErrors = @(); mergeCall = 'allowed'; paused = $false; failedReads = @()
                branchRisk = [ordered]@{ result = 'normal'; reason = $null }; builderPlace = 'pc'
                workerScripts = [ordered]@{ builder = [ordered]@{ result = 'present'; reason = $null } }
                labelRules = $Rules
            }
            foreach ($k in $Change.Keys) { $job[$k] = $Change[$k] }
            $job
        }
        function Get-SfStep { param($Job) InModuleScope SoftwareFactory -Parameters @{ j = $Job } { param($j) Get-SfNextStep -Job $j } }
        function New-SfRuleStatus {
            <# The status comment of job 7 with a reason, and the wait shown or not. #>
            param([string]$Reason, [bool]$NeedsOwner = $true, [string]$State = 'ready')
            $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
            $doc.issue = 7; $doc.item = 'SF-DEMO-1'; $doc.state = $State; $doc.round = 1; $doc.reason = $Reason; $doc.needsOwner = $NeedsOwner
            InModuleScope SoftwareFactory -Parameters @{ s = $doc } { param($s) ConvertTo-SfStatusComment -Status $s }
        }
        $script:notice = InModuleScope SoftwareFactory { Get-SfOwnerWaitRemovedWords }
    }

    It 'with every label as the rules want it, a Ready job starts its builder' {
        (Get-SfStep (New-SfRuleJob)).Step | Should -BeExactly 'start-builder'
    }

    It 'at <State>, a removed owner wait still waits: the label goes on again and nothing else moves' -ForEach @(
        @{ State = 'to-sort' }, @{ State = 'ready' }, @{ State = 'building' }, @{ State = 'review' }, @{ State = 'ci' }
    ) {
        $out = Get-SfStep (New-SfRuleJob -State $State -Rules ([ordered]@{ ownerWait = $true; round = $null; workType = $null }))
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        @($out.Actions | ForEach-Object { $_.do }) | Should -Be @('labels', 'write-status')
        @($out.Actions[0].add) | Should -Be @('factory:needs-owner')
        @($out.Actions[0].remove).Count | Should -Be 0
        $out.Status.reason | Should -BeExactly $script:notice
        $out.Status.state | Should -BeExactly $State
    }

    It 'the reason that the status comment had stays after the notice, and a second removal does not add the notice again' {
        $rules = [ordered]@{ ownerWait = $true; round = $null; workType = $null }
        $first = Get-SfStep (New-SfRuleJob -Rules $rules -StatusBody (New-SfRuleStatus -Reason 'The builder stopped with an error.'))
        $first.Status.reason | Should -BeExactly "$script:notice The reason was: The builder stopped with an error."
        $second = Get-SfStep (New-SfRuleJob -Rules $rules -StatusBody (New-SfRuleStatus -Reason $first.Status.reason))
        $second.Reason | Should -BeExactly $first.Reason
    }

    # Review round 1: the writer adds the sentence about the model family to
    # the written reason at Review and at CI. The test reads the written
    # document of each pass, and gives it to the next pass.
    It 'at <State>, with families <First> then <Then>, three removals keep one notice, one old reason and one family sentence' -ForEach @(
        foreach ($st in 'review', 'ci') {
            @{ State = $st; First = 'Claude'; Then = 'Claude' }
            @{ State = $st; First = 'GPT'; Then = 'GPT' }
            @{ State = $st; First = $null; Then = $null }
            @{ State = $st; First = 'Claude'; Then = $null }
            @{ State = $st; First = $null; Then = 'Claude' }
        }
    ) {
        $sentence = @{}
        foreach ($f in $First, $Then) {
            $sentence["$f"] = InModuleScope SoftwareFactory -Parameters @{ f = [ordered]@{ builder = $f; reviewer = $f } } { param($f) Get-SfModelFamilySentence -Families $f }
        }
        $rules = [ordered]@{ ownerWait = $true; round = $null; workType = $null }
        $body = New-SfRuleStatus -State $State -Reason "The builder stopped with an error. $($sentence["$First"])"
        foreach ($pass in 1..3) {
            $now = if ($pass -eq 1) { $First } else { $Then }
            $out = Get-SfStep (New-SfRuleJob -State $State -Rules $rules -StatusBody $body -Change @{ modelFamilies = [ordered]@{ builder = $now; reviewer = $now } })
            $out.Status.reason | Should -BeExactly "$script:notice The reason was: The builder stopped with an error. $($sentence["$now"])" -Because "this is pass $pass"
            $body = InModuleScope SoftwareFactory -Parameters @{ s = $out.Status } { param($s) ConvertTo-SfStatusComment -Status $s }
        }
    }

    It 'at <State>, a wait with no old reason keeps one notice and one family sentence over three removals' -ForEach @(@{ State = 'review' }, @{ State = 'ci' }) {
        $body = $null
        foreach ($pass in 1..3) {
            $out = Get-SfStep (New-SfRuleJob -State $State -Rules ([ordered]@{ ownerWait = $true; round = $null; workType = $null }) -StatusBody $body -Change @{ modelFamilies = [ordered]@{ builder = 'Claude'; reviewer = 'Claude' } })
            $out.Status.reason | Should -BeExactly "$script:notice The builder and the reviewer are of one model family: Claude." -Because "this is pass $pass"
            $body = InModuleScope SoftwareFactory -Parameters @{ s = $out.Status } { param($s) ConvertTo-SfStatusComment -Status $s }
        }
    }

    It 'the writer adds nothing else to the written reason: at <State> with no families, two removals write the same document' -ForEach @(
        @{ State = 'to-sort' }, @{ State = 'ready' }, @{ State = 'building' }, @{ State = 'review' }, @{ State = 'ci' }
    ) {
        $rules = [ordered]@{ ownerWait = $true; round = $null; workType = $null }
        $first = Get-SfStep (New-SfRuleJob -State $State -Rules $rules -StatusBody (New-SfRuleStatus -State $State -Reason 'The builder stopped with an error.'))
        $first.Status.reason | Should -BeExactly $first.Reason
        $body = InModuleScope SoftwareFactory -Parameters @{ s = $first.Status } { param($s) ConvertTo-SfStatusComment -Status $s }
        $second = Get-SfStep (New-SfRuleJob -State $State -Rules $rules -StatusBody $body)
        ($second.Status ?? $first.Status).reason | Should -BeExactly $first.Status.reason
        @($second.Actions | ForEach-Object { $_.do }) | Should -Be @('labels') -Because 'the text of the status comment is the same'
    }

    It 'a status comment that did not show the wait gives no old reason' {
        $out = Get-SfStep (New-SfRuleJob -Rules ([ordered]@{ ownerWait = $true; round = $null; workType = $null }) -StatusBody (New-SfRuleStatus -Reason 'The coordinator started the builder.' -NeedsOwner $false))
        $out.Reason | Should -BeExactly $script:notice
    }

    It 'a long old reason is cut, so the status can be written (1000 characters)' {
        $out = Get-SfStep (New-SfRuleJob -Rules ([ordered]@{ ownerWait = $true; round = $null; workType = $null }) -StatusBody (New-SfRuleStatus -Reason ('x' * 1000)))
        $out.Status.reason.Length | Should -Be 1000
        $out.Status.reason | Should -BeLike "$script:notice*x..."
    }

    It 'at <State>, a <Kind> change that does not count waits for the owner with its reason' -ForEach @(
        foreach ($st in 'to-sort', 'ready', 'building', 'review', 'ci') { foreach ($k in 'round', 'workType') { @{ State = $st; Kind = $k } } }
    ) {
        $rules = [ordered]@{ ownerWait = $false; round = $null; workType = $null }
        $rules[$Kind] = "A test reason for $Kind."
        $out = Get-SfStep (New-SfRuleJob -State $State -Rules $rules)
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly "A test reason for $Kind."
        @($out.Actions | Where-Object { $_.do -ceq 'start-worker' }).Count | Should -Be 0
    }

    It '<What> is Not known, and the job waits for the owner' -ForEach @(
        @{ What = 'no answer of the rules'; Rules = $null }
        @{ What = 'an owner wait that is null'; Rules = [ordered]@{ ownerWait = $null; round = $null; workType = $null } }
        @{ What = 'an owner wait that is a text'; Rules = [ordered]@{ ownerWait = 'false'; round = $null; workType = $null } }
        @{ What = 'an answer with no round'; Rules = [ordered]@{ ownerWait = $false; workType = $null } }
        @{ What = 'an answer with no work type'; Rules = [ordered]@{ ownerWait = $false; round = $null } }
    ) {
        $out = Get-SfStep (New-SfRuleJob -Rules $Rules)
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeLike 'Not known:*'
    }

    It 'a job with no labelRules key at all is Not known' {
        $job = New-SfRuleJob
        $job.Remove('labelRules')
        (Get-SfStep $job).Reason | Should -BeLike 'Not known:*'
    }

    It 'a job at <State> is not checked: nothing moves there' -ForEach @(@{ State = 'merged' }, @{ State = 'stopped' }) {
        $out = Get-SfStep (New-SfRuleJob -State $State -Rules $null)
        $out.Step | Should -BeExactly 'wait'
        $out.NeedsOwner | Should -BeFalse
    }

    It 'with the wait label on, the status gets the reason of a round change, not the notice of a removal' {
        $out = Get-SfStep (New-SfRuleJob -More @('factory:needs-owner') -Rules ([ordered]@{ ownerWait = $true; round = 'A test reason.'; workType = $null }))
        $out.Step | Should -BeExactly 'wait'
        $out.Reason | Should -BeExactly 'A test reason.'
        $out.Status.needsOwner | Should -BeTrue
    }

    It 'the words for the owner say what to do on GitHub, in sentences of 25 words at most' {
        $words = @($script:notice) + @(InModuleScope SoftwareFactory { foreach ($k in 'round', 'workType') { Get-SfTrustedLabelWords -Kind $k } })
        $words.Count | Should -Be 3
        foreach ($text in $words) {
            $text | Should -BeLike '*on the GitHub page of the job ticket*'
            foreach ($sentence in @($text -split '(?<=\.)\s+')) { @($sentence -split '\s+').Count | Should -BeLessOrEqual 25 -Because $sentence }
        }
    }
}
