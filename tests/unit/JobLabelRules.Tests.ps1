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
        # Review round 2: a removal that no event of a set label comes before.
        @{ What = 'the only event is a removal by a worker'; Lines = @('worker -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'the only event is a removal by the coordinator'; Lines = @('coordinator -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'the only event is a removal by a Not known author'; Lines = @('noField -factory:needs-owner'); On = $false; Want = $null }
        @{ What = 'the only event is a removal by an owner'; Lines = @('owner -factory:needs-owner'); On = $false; Want = $false }
        @{ What = 'an owner cleared the wait, and a worker removed the label with no event that set it'; Lines = @('coordinator +factory:needs-owner', 'owner -factory:needs-owner', 'worker -factory:needs-owner'); On = $false; Want = $true }
        @{ What = 'an owner cleared the wait, and a Not known author removed the label with no event that set it'; Lines = @('coordinator +factory:needs-owner', 'owner -factory:needs-owner', 'noField -factory:needs-owner'); On = $false; Want = $null }
        @{ What = 'a Not known author removed it, and a worker removed the next one'; Lines = @('coordinator +factory:needs-owner', 'noField -factory:needs-owner', 'coordinator +factory:needs-owner', 'worker -factory:needs-owner'); On = $false; Want = $true }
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
        # Review round 3: an owner's own event settles an older label that left
        # the job ticket with no event, such as a label deleted from the
        # repository.
        @{ What = 'a worker set a round that is gone with no event, and an owner set the round'; Labels = @('round:2'); Lines = @('worker +round:3', 'owner +round:2') }
        @{ What = 'a Not known author set a round that is gone with no event, and an owner set the round'; Labels = @('round:2'); Lines = @('noField +round:3', 'owner +round:2') }
        @{ What = 'after that, the coordinator goes on to the next round'; Labels = @('round:3'); Lines = @('noField +round:1', 'owner +round:2', 'coordinator +round:3', 'coordinator -round:2') }
        @{ What = 'the coordinator removed the round and set the same one again'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'coordinator -round:1', 'coordinator +round:1') }
        @{ What = 'a worker set a round label and removed it'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'worker +round:3', 'worker -round:3') }
        @{ What = 'a Not known author set the label that was on'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'noField +round:1') }
        @{ What = 'a worker set the older round label again while it was on'; Labels = @('round:1', 'round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'worker +round:1') }
        @{ What = 'the coordinator set the oldest round label again while it was on'; Labels = @('round:1', 'round:2', 'round:3'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator +round:3', 'coordinator +round:1') }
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
        @{ What = 'a worker removed the round, and the coordinator set it, removed it and set it again'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'worker -round:1', 'coordinator +round:1', 'coordinator -round:1', 'coordinator +round:1') }
        @{ What = 'an owner lowered the round and removed one other label, and a worker removed the round of the owner'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'coordinator +round:3', 'owner -round:1', 'owner +round:1', 'owner -round:3', 'worker -round:1') }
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
        @{ What = 'a type is gone with no event, and an owner added the correct type and then removed another one'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'worker +worker:c', 'owner +worker:b', 'owner -worker:c') }
        @{ What = 'a type is gone with no event, and an owner set another one'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'owner +worker:b') }
        @{ What = 'an owner cleared the change of a worker with another label, and the coordinator routed again'; Labels = @('worker:b'); Lines = @('owner +worker:a', 'worker -worker:a', 'worker +worker:a', 'owner -worker:c', 'coordinator +worker:b', 'worker -worker:a') }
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
        @{ What = 'a worker set a type, and it is still on the job ticket after an owner set another one'; Labels = @('worker:a', 'worker:b'); Lines = @('worker +worker:a', 'owner +worker:b') }
        @{ What = 'a worker set a second type after the owner'; Labels = @('worker:a', 'worker:b'); Lines = @('worker +worker:a', 'worker -worker:a', 'owner +worker:b', 'worker +worker:a') }
        @{ What = 'the coordinator''s own identity set a second type'; Labels = @('worker:a', 'worker:b'); Lines = @('coordinator +worker:a', 'coordinator +worker:b') }
        @{ What = 'the coordinator''s own identity removed it'; Labels = @(); Lines = @('coordinator +worker:a', 'coordinator -worker:a') }
        @{ What = 'the coordinator''s own identity removed it, and GitHub does not list the next type yet'; Labels = @('worker:b'); Lines = @('coordinator +worker:a', 'coordinator -worker:a') }
        @{ What = 'an owner set two types, and a worker removed the older one'; Labels = @('worker:b'); Lines = @('owner +worker:a', 'owner +worker:b', 'worker -worker:a') }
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
        # Review round 2: events that do not agree with each other.
        @{ What = 'a Not known author set a round, and a worker removed it'; Labels = @(); Lines = @('noField +round:3', 'worker -round:3') }
        @{ What = 'a Not known author set a work type, and a worker removed it'; Labels = @(); Lines = @('noField +worker:a', 'worker -worker:a') }
        @{ What = 'a Not known author set a round, and it is gone with no event'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'noField +round:3') }
        @{ What = 'a worker set a round, and it is gone with no event'; Labels = @('round:1'); Lines = @('coordinator +round:1', 'worker +round:3') }
        @{ What = 'an owner set the first type, the coordinator set it again, and it is gone with no event'; Labels = @(); Lines = @('owner +worker:a', 'coordinator +worker:a') }
        # Review round 3: what an owner's event does not settle.
        @{ What = 'an owner set a type, and that type is gone with no event'; Labels = @(); Lines = @('coordinator +worker:a', 'owner +worker:b') }
        @{ What = 'an owner set a type and removed it, and the type before it is gone with no event'; Labels = @(); Lines = @('coordinator +worker:a', 'owner +worker:b', 'owner -worker:b') }
        @{ What = 'an owner removed another label, and the newest round is gone with no event'; Labels = @(); Lines = @('coordinator +round:1', 'coordinator +round:2', 'owner -round:1') }
        @{ What = 'a Not known author set a round after the owner did, and it is gone with no event'; Labels = @('round:2'); Lines = @('noField +round:3', 'owner +round:2', 'noField +round:3') }
        @{ What = 'the event of an older round is missing, and the coordinator went on'; Labels = @('round:3'); Lines = @('coordinator +round:1', 'coordinator -round:1', 'coordinator +round:3', 'coordinator -round:2') }
        @{ What = 'a Not known author set the older round again'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'noField +round:1', 'worker -round:1') }
        @{ What = 'a Not known author removed the type, the coordinator routed, and an owner set the first type'; Labels = @('worker:a', 'worker:b'); Lines = @('coordinator +worker:a', 'noField -worker:a', 'coordinator +worker:b', 'owner +worker:a') }
        @{ What = 'a removal that does not fit, and then a change of the coordinator that does'; Labels = @('round:1', 'round:2'); Lines = @('coordinator +round:1', 'coordinator +round:2', 'worker -round:3', 'coordinator -round:2', 'coordinator +round:2') }
        @{ What = 'a worker removed a round that no event set'; Labels = @(); Lines = @('worker -round:2') }
        @{ What = 'the coordinator removed a round that no event set'; Labels = @('round:3'); Lines = @('coordinator -round:2', 'coordinator +round:1', 'coordinator +round:2', 'coordinator +round:3', 'coordinator -round:2') }
        @{ What = 'a Not known author removed a round that no event set'; Labels = @(); Lines = @('noField -round:2') }
        @{ What = 'a worker removed a work type that no event set'; Labels = @('worker:a'); Lines = @('coordinator +worker:a', 'worker -worker:b') }
        @{ What = 'the coordinator removed the old round, and GitHub does not list the new one yet'; Labels = @('round:2'); Lines = @('coordinator +round:1', 'coordinator -round:1') }
        @{ What = 'the coordinator removed the newest round, and no round is left'; Labels = @(); Lines = @('coordinator +round:1', 'coordinator -round:1') }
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
        # The run raised the round, and a worker removed the old label before
        # the run did: GitHub does not list the new label yet.
        (Get-SfRules -Labels @('round:2') -Events (New-SfRuleEvent @('coordinator +round:1', 'worker -round:1')) -OwnLabels @('round:2')).round | Should -Not -BeNullOrEmpty
        (Get-SfRules -Labels @('worker:b') -Events (New-SfRuleEvent @('coordinator +worker:a', 'worker -worker:a')) -OwnLabels @('worker:b')).workType | Should -Not -BeNullOrEmpty
    }

    It 'a label the run wrote that is gone from the job ticket is Not known' {
        (Get-SfRules -Labels @('round:1') -Events (New-SfRuleEvent @('coordinator +round:1')) -OwnLabels @('round:2')).known | Should -BeFalse
    }

    It 'a run that wrote two rounds one after the other goes on with the newest' {
        $rules = Get-SfRules -Labels @('round:3') -Events (New-SfRuleEvent @('coordinator +round:1')) -OwnLabels @('round:2', 'round:3')
        $rules.known | Should -BeTrue
        $rules.round | Should -BeNullOrEmpty
    }

    It 'a label the run wrote does not make a Not known part of the events clear: <What>' -ForEach @(
        @{ What = 'a removal by a Not known author'; Lines = @('coordinator +round:1', 'noField -round:1') }
        @{ What = 'a removal that no event comes before'; Lines = @('worker -round:3') }
        @{ What = 'an event of that label by a Not known author'; Lines = @('coordinator +round:1', 'noField +round:2') }
    ) {
        (Get-SfRules -Labels @('round:2') -Events (New-SfRuleEvent $Lines) -OwnLabels @('round:2')).known | Should -BeFalse
    }

    It 'the coordinator moves from round <From> to round <To>, and GitHub lists any part of the two events: never a change of another account' -ForEach @(
        @{ From = 1; To = 2 }, @{ From = 2; To = 3 }
    ) {
        $before = @(if ($From -eq 2) { 'coordinator +round:1', 'coordinator +round:2', 'coordinator -round:1' } else { 'coordinator +round:1' })
        $new = @("coordinator +round:$To", "coordinator -round:$From")
        foreach ($listed in @(), @($new[0]), @($new[1]), $new) {
            foreach ($labels in @("round:$To"), @("round:$From", "round:$To")) {
                $events = New-SfRuleEvent (@($before) + @($listed))
                $because = "listed: $($listed -join ', '); labels: $($labels -join ', ')"
                (Get-SfRules -Labels $labels -Events $events).round | Should -BeNullOrEmpty -Because $because
                if ($labels.Count -eq 2 -and $listed -contains $new[1]) { continue }
                $own = Get-SfRules -Labels $labels -Events $events -OwnLabels @("round:$To")
                $own.round | Should -BeNullOrEmpty -Because $because
                $own.known | Should -BeTrue -Because "the run wrote round $To; $because"
            }
        }
        (Get-SfRules -Labels @("round:$To") -Events (New-SfRuleEvent (@($before) + @($new)))).known | Should -BeTrue
    }
}

# Review round 2: the review found sequences of events that no table held. So
# these tests build EVERY sequence of up to 4 events (the owner wait) or 3
# events (the round and the work type), with every author. The properties come
# from the design, not from the code.
Describe 'every short sequence of label events' {
    BeforeAll {
        # The parser has its own tests. Here it gives the sequence as it is, so
        # that thousands of sequences take seconds.
        function Invoke-SfAllSequences {
            param([Parameter(Mandatory)][string[]]$Labels, [Parameter(Mandatory)][int]$Longest, [Parameter(Mandatory)][scriptblock]$Do, [hashtable]$With = @{})
            InModuleScope SoftwareFactory -Parameters @{ names = $Labels; longest = $Longest; do = $Do; with = $With } {
                param($names, $longest, $do, $with)
                $script:sfSequence = @()
                function Get-SfLabelEventList { , @($script:sfSequence) }
                $letters = @(foreach ($kind in 'labeled', 'unlabeled') { foreach ($by in 'owner', 'coordinator', 'other', 'unknown') { foreach ($name in $names) {
                                [pscustomobject]@{ Kind = $kind; Label = $name; By = $by; Key = "$by $kind $name" } } } })
                $level = @(, @())
                $all = [System.Collections.Generic.List[object]]::new()
                $all.Add(@())
                foreach ($n in 1..$longest) {
                    $level = @(foreach ($s in $level) { foreach ($l in $letters) { , (@($s) + $l) } })
                    $all.AddRange([object[]]$level)
                }
                # A block made here runs in the module, where the rules are.
                . ([scriptblock]::Create($do.ToString())) $all $letters $with
            }
        }
    }

    It 'the owner wait: only no event, or an owner''s removal as the newest event, is a pass' {
        $out = Invoke-SfAllSequences -Labels @('factory:needs-owner') -Longest 4 -Do {
            param($all, $letters)
            $bad = [System.Collections.Generic.List[string]]::new()
            $count = 0
            $ownerRemoves = @($letters | Where-Object Key -CEQ 'owner unlabeled factory:needs-owner')
            foreach ($s in $all) {
                $script:sfSequence = $s
                $count++
                $off = Get-SfOwnerWaitState -Labels @('factory:ci') -Events @() -Owners @('contoso-owner')
                $on = Get-SfOwnerWaitState -Labels @('factory:needs-owner') -Events @() -Owners @('contoso-owner')
                $newest = if ($s.Count) { $s[-1] } else { $null }
                $want = if ($null -eq $newest) { $false }
                elseif ($newest.Kind -ceq 'labeled' -or $newest.By -ceq 'unknown') { $null }
                else { $newest.By -cne 'owner' }
                $same = if ($null -eq $want) { $null -eq $off } else { $off -is [bool] -and $off -eq $want }
                if (-not $same) { $bad.Add("off, $(@($s.Key) -join '; '): '$off', not '$want'") }
                if ($on -isnot [bool] -or -not $on) { $bad.Add("on, $(@($s.Key) -join '; '): '$on'") }
                # The way out: an owner's own removal always clears the wait.
                $script:sfSequence = @($s) + $ownerRemoves
                $cleared = Get-SfOwnerWaitState -Labels @() -Events @() -Owners @('contoso-owner')
                if ($cleared -isnot [bool] -or $cleared) { $bad.Add("an owner's removal after $(@($s.Key) -join '; '): '$cleared'") }
            }
            [pscustomobject]@{ Count = $count; Bad = @($bad) }
        }
        $out.Count | Should -Be 4681 -Because '1 + 8 + 64 + 512 + 4096 sequences'
        @($out.Bad | Select-Object -First 5) | Should -BeNullOrEmpty
    }

    # SF-CONTROL-LABEL-REMOVAL-1. The wanted answer is written from the design
    # (section 4, The control issue) as a pattern on one letter for each
    # event, not as a walk: the code walks the events.
    It 'the pause: a removal by another account that no event explains is never off, and only an owner''s own label is on' {
        $out = Invoke-SfAllSequences -Labels @('factory:paused') -Longest 4 -Do {
            param($all, $letters)
            $bad = [System.Collections.Generic.List[string]]::new()
            $counts = @{ total = 0; on = 0; off = 0; notKnown = 0 }
            $byKey = @{}
            foreach ($l in $letters) { $byKey[$l.Key] = $l }
            $ownerSets = $byKey['owner labeled factory:paused']
            $ownerRemoves = $byKey['owner unlabeled factory:paused']
            $ask = { param($sequence, $labels) $script:sfSequence = $sequence; Get-SfControlLabelState -Labels $labels -Events @() -Owners @('contoso-owner') -Name 'factory:paused' }
            $isSame = { param($got, $want) if ($null -eq $want) { $null -eq $got } else { $got -is [bool] -and $got -eq $want } }
            foreach ($s in $all) {
                $counts.total++
                # S and R: an owner sets and removes. s and r: another account.
                $text = -join @($s | ForEach-Object { if ($_.By -ceq 'owner') { if ($_.Kind -ceq 'labeled') { 'S' } else { 'R' } } elseif ($_.Kind -ceq 'labeled') { 's' } else { 'r' } })
                $unread = [bool]@($s | Where-Object { $_.By -ceq 'unknown' }).Count
                # What came after the owner's newest event.
                $tail = $text.Substring($text.LastIndexOfAny([char[]]'SR') + 1)
                $ownerLeftItOn = $text -cmatch 'S[sr]*$'
                $wantOff = if ($unread -or $ownerLeftItOn -or $tail -cmatch '^r' -or $tail -cmatch 'rr') { $null } else { $false }
                $wantOn = if (-not $unread -and $text -cmatch 'S$') { $true } else { $null }
                $off = & $ask $s @(@{ name = 'factory:ci' })
                $on = & $ask $s @(@{ name = 'factory:paused' })
                if (-not (& $isSame $off $wantOff)) { $bad.Add("off, $(@($s.Key) -join '; '): '$off', not '$wantOff'") }
                if (-not (& $isSame $on $wantOn)) { $bad.Add("on, $(@($s.Key) -join '; '): '$on', not '$wantOn'") }
                if ($null -eq $off) { $counts.notKnown++ } else { $counts.off++ }
                if ($on -eq $true) { $counts.on++ }
                # The way out: an owner's own removal, and the label set and
                # removed again. An event with a Not known author stays Not
                # known (SF-CONTROL-LABEL-AUTHOR-1).
                $wantClear = if ($unread) { $null } else { $false }
                foreach ($way in @(, @($ownerRemoves)), @(, @($ownerSets, $ownerRemoves))) {
                    $clear = & $ask (@($s) + @($way[0])) @()
                    if (-not (& $isSame $clear $wantClear)) { $bad.Add("the owner's way out after $(@($s.Key) -join '; '): '$clear', not '$wantClear'") }
                }
            }
            [pscustomobject]@{ Counts = $counts; Bad = @($bad) }
        }
        $out.Counts.total | Should -Be 4681 -Because '1 + 8 + 64 + 512 + 4096 sequences'
        foreach ($answer in 'on', 'off', 'notKnown') { $out.Counts[$answer] | Should -BeGreaterThan 100 -Because "a rule that never says $answer proves nothing" }
        @($out.Bad | Select-Object -First 5) | Should -BeNullOrEmpty
    }

    # Review of cf39e6bc: the code was correct, and the design's table gave a
    # wrong answer, or none, for ordinary sequences. So the test reads the
    # rows and their answers from docs/design.md. The model below says what
    # the words of each row mean, and no row may be in one place only. Every
    # row is compared with the code (review of c25adff6: the row of a failed
    # read was only counted as unused, so its answer could be wrong).
    It 'the table of the control issue in the design gives the answer of the code for every sequence and for a failed read' {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md'))
        $at = $text.IndexOf('| The label is | The events of the label say | The proof says |')
        $at | Should -BeGreaterThan 0
        $lines = @($text.Substring($at) -split '\r?\n')
        $rows = @(for ($i = 2; $lines[$i].StartsWith('|'); $i++) {
                $cells = @($lines[$i].Trim('|', ' ') -split ' \| ')
                $cells.Count | Should -Be 3
                @{ Label = $cells[0]; Events = $cells[1]; Says = $cells[2] }
            })
        $out = Invoke-SfAllSequences -Labels @('factory:paused') -Longest 4 -With @{ Rows = $rows } -Do {
            param($all, $letters, $with)
            $bad = [System.Collections.Generic.List[string]]::new()
            $says = @{ 'true' = $true; 'false' = $false; 'Not known' = $null }
            # What the words of each row mean. $e: the events. $o: the newest
            # event of an owner. $later: the events after it. $read: the
            # labels and the events were read.
            $explained = { param($later) for ($i = 0; $i -lt $later.Count; $i++) { if ($later[$i].Kind -ceq 'unlabeled' -and ($i -eq 0 -or $later[$i - 1].Kind -cne 'labeled')) { return $false } }; $true }
            $means = @{
                'a read failed, or `controlIssue` is null' = { param($e, $o, $later, $read) -not $read }
                'an event has a Not known author' = { param($e, $o, $later) @($e.By) -ccontains 'unknown' }
                'the newest event is an owner''s `labeled` event' = { param($e, $o, $later) $e.Count -and $e[-1].By -ceq 'owner' -and $e[-1].Kind -ceq 'labeled' }
                'anything else, or no event' = { param($e, $o, $later) $true }
                'the newest event of an owner is `labeled`' = { param($e, $o, $later) $null -ne $o -and $o.Kind -ceq 'labeled' }
                'the newest event of an owner is `unlabeled`, or no owner made one, and each later `unlabeled` event comes directly after a `labeled` event of another account' = { param($e, $o, $later) ($null -eq $o -or $o.Kind -ceq 'unlabeled') -and (& $explained $later) }
                'the newest event of an owner is `unlabeled`, or no owner made one, and a later `unlabeled` event does not come directly after a `labeled` event of another account' = { param($e, $o, $later) ($null -eq $o -or $o.Kind -ceq 'unlabeled') -and -not (& $explained $later) }
            }
            $compared = @{}
            foreach ($row in $with.Rows) {
                if (-not $means.ContainsKey($row.Events)) { $bad.Add("the test has no meaning for the row '$($row.Events)'") }
                if (-not $says.ContainsKey($row.Says)) { $bad.Add("the test does not know the answer '$($row.Says)'") }
                if ($row.Label -cnotin 'either', 'on the issue', 'not on the issue') { $bad.Add("the test does not know the label '$($row.Label)'") }
            }
            foreach ($words in $means.Keys) { if (@($with.Rows | Where-Object { $_.Events -ceq $words }).Count -ne 1) { $bad.Add("the design does not have the row '$words' one time") } }
            if ($bad.Count) { return [pscustomobject]@{ Count = @{}; NotCompared = @(); Bad = @($bad) } }
            $count = @{ 'all' = 0; 'no events' = 0; 'no labels' = 0 }
            foreach ($s in $all) {
                $s = @($s)
                $script:sfSequence = $s
                $ownerAt = -1
                for ($i = 0; $i -lt $s.Count; $i++) { if ($s[$i].By -ceq 'owner') { $ownerAt = $i } }
                $o = if ($ownerAt -ge 0) { $s[$ownerAt] } else { $null }
                $later = @($s | Select-Object -Skip ($ownerAt + 1))
                foreach ($place in 'on the issue', 'not on the issue') {
                    $labels = @(@{ name = $(if ($place -ceq 'on the issue') { 'factory:paused' } else { 'factory:ci' }) })
                    # A failed read, for each sequence of up to 1 event: the
                    # parser still gives the sequence, so an answer built on it shows.
                    foreach ($read in 'all', 'no events', 'no labels') {
                        if ($read -cne 'all' -and $s.Count -gt 1) { continue }
                        $count[$read]++
                        $got = Get-SfControlLabelState -Labels $(if ($read -ceq 'no labels') { $null } else { , $labels }) -Events $(if ($read -ceq 'no events') { $null } else { , @() }) -Owners @('contoso-owner') -Name 'factory:paused'
                        $row = $null
                        foreach ($r in $with.Rows) { if ($r.Label -cin 'either', $place -and (& $means[$r.Events] $s $o $later ($read -ceq 'all'))) { $row = $r; break } }
                        $case = "$place, read: $read, $(@($s.Key) -join '; ')"
                        if ($null -eq $row) { $bad.Add("no row fits: $case"); continue }
                        $want = $says[$row.Says]
                        $same = if ($null -eq $want) { $null -eq $got } else { $got -is [bool] -and $got -eq $want }
                        if (-not $same) { $bad.Add("${case}: the code says '$got', the row says '$($row.Says)'") }
                        $compared[$row.Events] = $true
                    }
                }
            }
            [pscustomobject]@{ Count = $count; NotCompared = @($with.Rows.Events | Where-Object { -not $compared.ContainsKey($_) }); Bad = @($bad) }
        }
        @($out.Bad | Select-Object -First 5) | Should -BeNullOrEmpty
        $out.Count['all'] | Should -Be (2 * 4681) -Because 'each sequence, with the label on and off'
        foreach ($read in 'no events', 'no labels') { $out.Count[$read] | Should -Be (2 * 9) -Because "$read, for each sequence of up to 1 event, with the label on and off" }
        $rows.Count | Should -Be 7
        $out.NotCompared | Should -BeNullOrEmpty -Because 'the answer of each row is compared with the code'
    }

    It 'the owner''s answer to a stop: an owner''s own removal counts, whatever came before it, and a removal by a Not known author after it is Not known' {
        $out = Invoke-SfAllSequences -Labels @('factory:needs-owner') -Longest 4 -Do {
            param($all, $letters)
            $bad = [System.Collections.Generic.List[string]]::new()
            $counts = @{ total = 0; time = 0; none = 0; notKnown = 0 }
            $start = [datetime]::new(2026, 12, 24, 10, 0, 0, [DateTimeKind]::Utc)
            $ownerRemoves = @($letters | Where-Object Key -CEQ 'owner unlabeled factory:needs-owner')
            $ask = {
                param($sequence)
                $n = 0
                # Each event gets its own time, so a wrong one shows.
                $script:sfSequence = @(foreach ($e in $sequence) { [pscustomobject]@{ Kind = $e.Kind; Label = $e.Label; By = $e.By; Time = $start.AddMinutes($n); Id = $n }; $n++ })
                Get-SfOwnerLabelRemovedTime -Events @() -Owners @('contoso-owner') -Name 'factory:needs-owner'
            }
            foreach ($s in $all) {
                $counts.total++
                # R: an owner's removal. u: a removal by a Not known author.
                $text = -join @($s | ForEach-Object { if ($_.Kind -ceq 'labeled') { '-' } elseif ($_.By -ceq 'owner') { 'R' } elseif ($_.By -ceq 'unknown') { 'u' } else { '-' } })
                $at = $text.LastIndexOf('R')
                $known = $text -cnotmatch 'u[^R]*$'
                $time = if ($known -and $at -ge 0) { $start.AddMinutes($at) } else { $null }
                $got = & $ask $s
                if ($got.Known -isnot [bool] -or $got.Known -ne $known -or $got.Time -ne $time) { $bad.Add("$(@($s.Key) -join '; '): Known '$($got.Known)' Time '$($got.Time)', not '$known' '$time'") }
                if (-not $got.Known) { $counts.notKnown++ } elseif ($null -eq $got.Time) { $counts.none++ } else { $counts.time++ }
                # The way out: an owner's own removal that comes last.
                $cleared = & $ask (@($s) + $ownerRemoves)
                if (-not $cleared.Known -or $cleared.Time -ne $start.AddMinutes($s.Count)) { $bad.Add("an owner's removal after $(@($s.Key) -join '; '): Known '$($cleared.Known)' Time '$($cleared.Time)'") }
            }
            [pscustomobject]@{ Counts = $counts; Bad = @($bad) }
        }
        $out.Counts.total | Should -Be 4681 -Because '1 + 8 + 64 + 512 + 4096 sequences'
        foreach ($answer in 'time', 'none', 'notKnown') { $out.Counts[$answer] | Should -BeGreaterThan 100 -Because "a rule that never says $answer proves nothing" }
        @($out.Bad | Select-Object -First 5) | Should -BeNullOrEmpty
    }

    It 'the <Kind>: a sequence that does not fit together, or holds a change that does not count, is never a pass' -ForEach @(
        @{ Kind = 'round'; Low = 'round:1'; High = 'round:2' }, @{ Kind = 'workType'; Low = 'worker:a'; High = 'worker:b' }
    ) {
        $out = Invoke-SfAllSequences -Labels @($Low, $High) -Longest 3 -With @{ Kind = $Kind; Low = $Low; High = $High } -Do {
            param($all, $letters, $with)
            $bad = [System.Collections.Generic.List[string]]::new()
            $pass = @{}
            $ask = { param($sequence, $labels) $script:sfSequence = $sequence; Get-SfTrustedLabelProblem -Kind $with.Kind -Labels $labels -Events @() -Owners @('contoso-owner') -CoordinatorSources @() }
            $byKey = @{}
            foreach ($l in $letters) { $byKey[$l.Key] = $l }
            $sets = @(@(), @($with.Low), @($with.High), @($with.Low, $with.High))
            foreach ($s in $all) {
                foreach ($labels in $sets) {
                    $a = & $ask $s $labels
                    $pass["$(@($s.Key) -join ';')|$($labels -join ',')"] = ($a.Known -and -not $a.Problem)
                }
            }
            foreach ($s in $all) {
                $key = @($s.Key) -join ';'
                # What GitHub's events say about each label, and what is wrong.
                # $counted: set by an owner, or by the coordinator with no
                # other label of the kind on. $counts: set by one of the two.
                # $settled: an owner set another label after its last event.
                $settled = @{}
                $on = @{}; $counts = @{}; $counted = @{}; $misfit = $false; $taken = $false
                foreach ($e in $s) {
                    if ($e.By -ceq 'owner') { $misfit = $false; $taken = $false }
                    if ($e.By -ceq 'owner' -and $e.Kind -ceq 'labeled') { foreach ($l in @($on.Keys)) { $settled[$l] = $true } }
                    $settled[$e.Label] = $false
                    if ($e.Kind -ceq 'labeled') {
                        if (-not $on[$e.Label]) { $on[$e.Label] = $true; $counts[$e.Label] = $false; $counted[$e.Label] = $false }
                        if ($e.By -ceq 'owner' -or ($e.By -ceq 'coordinator' -and @($on.Keys | Where-Object { $on[$_] }).Count -eq 1)) { $counted[$e.Label] = $true }
                        if ($e.By -cin 'owner', 'coordinator') { $counts[$e.Label] = $true }
                        continue
                    }
                    if ($e.By -cne 'owner') {
                        if (-not $on[$e.Label]) { $misfit = $true }
                        # The only label of the kind, and it counted.
                        elseif ($counted[$e.Label] -and @($on.Keys | Where-Object { $on[$_] }).Count -eq 1 -and $e.By -ceq 'other') { $taken = $true }
                    }
                    $on[$e.Label] = $false
                }
                foreach ($labels in $sets) {
                    if (-not $pass["$key|$($labels -join ',')"]) { continue }
                    $say = "$key with [$($labels -join ', ')]"
                    if ($misfit) { $bad.Add("a removal of a label that is not on: $say") }
                    if ($taken) { $bad.Add("another account removed the label that counted: $say") }
                    foreach ($l in $labels) {
                        if (-not $on[$l]) { $bad.Add("$l is on with no event: $say") }
                        elseif (-not $counts[$l]) { $bad.Add("nobody who may set $l set it: $say") }
                    }
                    # Off, and no event removed it. Only an older round may,
                    # or a label from before an owner set another one.
                    $stay = @($on.Keys | Where-Object { $on[$_] -and -not $settled[$_] -and $labels -cnotcontains $_ })
                    if ($stay.Count -and ($with.Kind -ceq 'workType' -or -not $labels.Count)) { $bad.Add("$($stay -join ', ') is off with no event: $say") }
                    # A Not known author is one of the three others. A pass
                    # must be a pass whoever each of them is.
                    $people = @(, @($s.Key))
                    for ($i = 0; $i -lt $s.Count; $i++) {
                        if ($s[$i].By -cne 'unknown') { continue }
                        $people = @(foreach ($keys in $people) { foreach ($by in 'owner', 'coordinator', 'other') {
                                    $named = @($keys); $named[$i] = $named[$i] -creplace '^unknown', $by; , $named } })
                    }
                    foreach ($keys in $people) {
                        if (-not $pass["$($keys -join ';')|$($labels -join ',')"]) { $bad.Add("not a pass when it is $($keys -join '; '): $say") }
                    }
                }
                # The way out that the words for the owner give, from every
                # job ticket: the owner removes each label that is ON THE JOB
                # TICKET (GitHub's page shows no other), then adds the correct
                # one. A sequence with one event missing is a sequence of this
                # list too. For the short ones, one removal by the owner is
                # also not listed. Then the job must go on, and for a round
                # the next round of the coordinator too.
                foreach ($labels in $sets) {
                    foreach ($correct in @(if ($s.Count -le 2) { $with.Low, $with.High } else { $with.Low })) {
                        $removes = @(foreach ($l in $labels) { $byKey["owner unlabeled $l"] })
                        $steps = @(, @($removes))
                        if ($s.Count -le 2) { foreach ($r in $removes) { $steps += , @($removes | Where-Object { $_ -ne $r }) } }
                        foreach ($step in $steps) {
                            $history = @($s) + @($step) + $byKey["owner labeled $correct"]
                            $say = "$key with [$($labels -join ', ')], then $(@($step.Key) -join '; '); owner labeled $correct"
                            $a = & $ask $history @($correct)
                            if (-not $a.Known -or $a.Problem) { $bad.Add("the owner cannot clear: $say") }
                            if ($with.Kind -ceq 'round' -and $correct -ceq $with.Low) {
                                $a = & $ask ($history + $byKey["coordinator labeled $($with.High)"] + $byKey["coordinator unlabeled $($with.Low)"]) @($with.High)
                                if (-not $a.Known -or $a.Problem) { $bad.Add("the next round stops again: $say") }
                            }
                        }
                    }
                }
            }
            [pscustomobject]@{ Count = $pass.Count; Passes = @($pass.Values | Where-Object { $_ }).Count; Bad = @($bad) }
        }
        $out.Count | Should -Be 17476 -Because '1 + 16 + 256 + 4096 sequences, each with 4 sets of labels'
        $out.Passes | Should -BeGreaterThan 100 -Because 'a rule that refuses everything proves nothing'
        @($out.Bad | Select-Object -First 5) | Should -BeNullOrEmpty
    }
}

Describe 'the label repair goes through the label rules' {
    It '<What>: <Want>' -ForEach @(
        @{ What = 'the next round counted last'; Rules = @{ known = $true; round = $null; roundCounts = 'round:2' }; Want = 'round:1, factory:review' }
        @{ What = 'the old round counted last'; Rules = @{ known = $true; round = $null; roundCounts = 'round:1' }; Want = 'factory:review' }
        @{ What = 'no round counted'; Rules = @{ known = $true; round = $null; roundCounts = $null }; Want = 'factory:review' }
        @{ What = 'a change of another account'; Rules = @{ known = $true; round = 'words'; roundCounts = 'round:2' }; Want = 'factory:review' }
        @{ What = 'a part is Not known'; Rules = @{ known = $false; round = $null; roundCounts = 'round:2' }; Want = 'factory:review' }
        @{ What = 'the rules were not read'; Rules = $null; Want = 'factory:review' }
    ) {
        $got = InModuleScope SoftwareFactory -Parameters @{ r = $Rules } { param($r) @(Get-SfTrustedLabelRepair -Repair @('round:1', 'factory:review') -Rules $r) }
        $got -join ', ' | Should -BeExactly $Want
    }

    It 'nothing to repair gives an empty list' {
        InModuleScope SoftwareFactory { @(Get-SfTrustedLabelRepair -Repair @() -Rules $null).Count } | Should -Be 0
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
                # SF-ACTIONS-HOST-PR-1: the coordinator of this run opens pull requests.
                opensPullRequest = $true
                branchRisk = [ordered]@{ result = 'normal'; reason = $null }; builderPlace = 'pc'
                workerScripts = [ordered]@{ builder = [ordered]@{ result = 'present'; reason = $null } }
                # A Ready job needs the answer of the work type label check: a missing answer is
                # Not known and waits (SF-ROUTE-PIN-1).
                workTypeAnswer = [ordered]@{ result = 'can'; reason = $null }
                labelRules = $Rules
                # The coordinator gives the job facts at To sort (SF-OWNER-WAIT-REASON-1:
                # the reason behind a removed wait is found, and no facts is one).
                facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The job facts are on the job ticket.' }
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
