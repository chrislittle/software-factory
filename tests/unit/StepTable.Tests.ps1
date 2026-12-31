#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-STEP-TABLE-1: the step table (design section 5), CLAUDE.md hard rules 3,
# 12 and 13. Get-SfNextStep is a pure function: it takes a job's state read
# from GitHub as one document and gives back the one next step - its ordered
# actions (label change, worker start, pull request, guard, merge, status
# write) - or a wait with its reason.
#
# Test data can disagree: three commits (A, B, C), two CI result runs on one
# commit (push and pull_request, measured in factory-sandbox), verdicts and CI
# runs on an older commit beside the head.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:A = 'a' * 40
    $script:B = 'b' * 40
    $script:C = 'c' * 40
    $script:link = 'https://github.com/contoso/target/issues/7#issuecomment-'
    $script:runLink = 'https://github.com/contoso/target/actions/runs/'

    function New-SfJob {
        <# A job state document with every field the step table reads. #>
        param([hashtable]$Change = @{})
        $job = [ordered]@{
            issue         = 7
            item          = 'SF-DEMO-1'
            labels        = @('factory:ready', 'worker:pc-claude')
            statusComment = $null
            branch        = @{ head = $null }
            pullRequest   = $null
            ciRuns        = @()
            verdicts      = @()
            workers       = @()
            builderRoom   = $true
            ciRunners     = 'fixed'
            lock          = 'held'
            guardDecision = $null
            readErrors    = @()
            mergeCall     = 'allowed'
            paused        = $false
            failedReads   = @()
            # SF-ACTIONS-HOST-PR-1: the coordinator of this run opens pull requests.
            opensPullRequest = $true
            # SF-READ-WAIT-TIME-1: the time of the run.
            now           = [DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero)
            # SF-OWNER-LABEL-RULE-1: the owner or the coordinator set each label.
            labelRules    = [ordered]@{ ownerWait = $false; round = $null; workType = $null }
            # SF-ROUTE-RISK-LABEL-1: the branch risk step reads the changed
            # files of the branch; by default they are on no risky path.
            branchRisk    = [ordered]@{ result = 'normal'; reason = $null }
            # SF-ROUTE-RISK-LABEL-1: where the builder of the job's work type
            # runs; the PC takes a risky job.
            builderPlace  = 'pc'
            # SF-ROUTE-PIN-1: the type of the work type label can take the job.
            workTypeAnswer = [ordered]@{ result = 'can'; reason = $null }
            # SF-WORKTYPE-SCRIPTS-GATE-1: the coordinator read the scripts
            # of each kind of worker; by default each kind has all three.
            workerScripts = (New-SfScriptsAnswers)
        }
        foreach ($k in $Change.Keys) { $job[$k] = $Change[$k] }
        $job
    }
    function New-SfScriptsAnswers {
        <# The answers of the scripts check for each kind: present, with -Change for some kinds. #>
        param([hashtable]$Change = @{})
        $all = [ordered]@{}
        foreach ($kind in 'builder', 'reviewer', 'security-reviewer') { $all[$kind] = [ordered]@{ result = 'present'; reason = $null } }
        foreach ($k in $Change.Keys) { if ($null -eq $Change[$k]) { $all.Remove($k) } else { $all[$k] = $Change[$k] } }
        $all
    }
    # The reason of a risky job whose builder runs at a place that takes no
    # risky job (design section 7; SF-ROUTE-RISK-LABEL-1).
    $script:runnerPlaceWords = "The job is risky, and the builder of its work type runs on a GitHub-hosted runner. A risky job runs only on the owner's PC or in Anthropic's cloud. Replace the work type label of the job ticket with one of a builder there."
    $script:noPlaceWords = "Not known: the coordinator could not read where the builder of the job's work type runs. A risky job runs only on the owner's PC or in Anthropic's cloud."
    function New-SfRun {
        param([string]$Commit, [string]$Conclusion = 'success', [string]$RunEvent = 'pull_request', [string]$Status = 'completed', [string]$Name = 'CI result', [int]$Id = 1)
        @{ name = $Name; event = $RunEvent; commit = $Commit; status = $Status; conclusion = $(if ($Status -eq 'completed') { $Conclusion } else { $null }); link = "$script:runLink$Id" }
    }
    function New-SfVerdict {
        param([string]$Kind = 'reviewer', [string]$Verdict = 'ship', [string]$Commit, [int]$Id = 1, [object]$Trusted = $true)
        @{ kind = $Kind; verdict = $Verdict; commit = $Commit; link = "$script:link$Id"; source = "$Kind worker"; trusted = $Trusted }
    }
    function New-SfWorker {
        param([string]$Kind = 'builder', [int]$Round = 1, $StartCommit = $null, [string]$State = 'finished')
        @{ kind = $Kind; round = $Round; startCommit = $StartCommit; state = $State }
    }
    # The guard's answer, built from the real schema and samples in schemas/:
    # the commit is headCommit, and each reason is an object with its text.
    # There is no copy to fall back to, so a missing file fails the tests that
    # read it (SF-STEP-GUARD-JOIN-1).
    function Get-SfGuardFile {
        param([ValidateSet('schema', 'allow', 'refuse')][string]$Which)
        $real = @{ schema = 'schemas/guard-decision.schema.json'; allow = 'schemas/samples/guard-decision.json'; refuse = 'schemas/samples/guard-decision.refuse.json' }[$Which]
        [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $real))
    }
    function Test-SfGuardSchema {
        <# True when the real guard-decision schema accepts the guard answer. #>
        param($Guard)
        Test-Json -Json (ConvertTo-Json -InputObject $Guard -Depth 5) -Schema (Get-SfGuardFile 'schema') -ErrorAction SilentlyContinue
    }
    function New-SfGuard {
        param([string]$Decision, [AllowNull()][object]$Commit, [object[]]$Reasons = @(), [string]$Outcome = 'refused', [string]$Check = 'mainGreen')
        $doc = (Get-SfGuardFile 'allow') | ConvertFrom-Json -AsHashtable
        foreach ($k in 'decision', 'headCommit', 'reasons') { if (-not $doc.Contains($k)) { throw "the guard-decision sample has no field $k" } }
        $doc.decision = $Decision
        $doc.headCommit = $Commit
        $doc.reasons = @($Reasons | ForEach-Object { [ordered]@{ check = $Check; outcome = $Outcome; text = [string]$_ } })
        $doc
    }
    function Get-SfStep {
        param($Job)
        InModuleScope SoftwareFactory -Parameters @{ j = $Job } { param($j) Get-SfNextStep -Job $j }
    }
    function Get-SfDo {
        <# The actions of one kind, in order. #>
        param($Out, [string]$Do)
        # Returned whole: one action alone would unroll, and [0] on an ordered
        # dictionary is its first VALUE, not the action.
        , @($Out.Actions | Where-Object { $_.do -eq $Do })
    }
    function Get-SfDoOrder { param($Out) @($Out.Actions | ForEach-Object { $_.do }) -join ',' }
    function Read-SfBody { param($Body) InModuleScope SoftwareFactory -Parameters @{ b = $Body } { param($b) ConvertFrom-SfStatusComment -Body $b } }
    function Write-SfBody { param($Status) InModuleScope SoftwareFactory -Parameters @{ s = $Status } { param($s) ConvertTo-SfStatusComment -Status $s } }

    function Get-SfJobLabelStateFromTest {
        <# The state and round the job's labels give, read by the factory's one label reader. #>
        param($Job)
        InModuleScope SoftwareFactory -Parameters @{ l = @($Job.labels) } { param($l) Get-SfJobLabelState -Labels $l }
    }
    # A job in CI with every proof for commit C: two passing CI result runs,
    # SHIP on C, main merged in, an open pull request at C.
    function New-SfCiJob {
        param([hashtable]$Change = @{})
        $base = @{
            labels      = @('factory:ci', 'worker:pc-claude', 'round:2')
            branch      = @{ head = $script:C }
            pullRequest = @{ number = 11; state = 'open'; head = $script:C; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' }
            ciRuns      = @((New-SfRun -Commit $script:C -RunEvent 'push' -Id 31), (New-SfRun -Commit $script:C -RunEvent 'pull_request' -Id 32))
            verdicts    = @((New-SfVerdict -Commit $script:C -Id 21))
            workers     = @((New-SfWorker -Round 2 -StartCommit $script:B), (New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:C))
        }
        foreach ($k in $Change.Keys) { $base[$k] = $Change[$k] }
        New-SfJob $base
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the step table: one test for each row' {

    It 'Ready, a builder has room: starts the builder and moves to Building, round 1' {
        $out = Get-SfStep (New-SfJob)
        $out.Step | Should -Be 'start-builder'
        $out.Wait | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'labels,start-worker,write-status'
        $l = (Get-SfDo $out 'labels')[0]
        @($l.remove) | Should -Be @('factory:ready')
        @($l.add) | Should -Be @('factory:building', 'round:1')
        $w = (Get-SfDo $out 'start-worker')[0]
        $w.kind | Should -Be 'builder'
        $w.round | Should -Be 1
        $w.startCommit | Should -BeNullOrEmpty
        $out.Status.state | Should -Be 'building'
        $out.Status.round | Should -Be 1
        $out.Status.workType | Should -Be 'pc-claude'
    }

    It 'Building, the builder finished and pushed: starts the reviewer and moves to Review' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:A }; workers = @((New-SfWorker -Round 1 -StartCommit $null)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-reviewers'
        Get-SfDoOrder $out | Should -Be 'labels,start-worker,write-status'
        @((Get-SfDo $out 'labels')[0].remove) | Should -Be @('factory:building')
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:review')
        $w = (Get-SfDo $out 'start-worker')[0]
        $w.kind | Should -Be 'reviewer'
        $w.startCommit | Should -Be $script:A
        $out.Status.security.needed | Should -BeFalse
    }

    It 'Building on a risky path: starts the reviewer AND the security reviewer' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:A }; workers = @((New-SfWorker -Round 1)) }
        $out = Get-SfStep $job
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('reviewer', 'security-reviewer')
        $out.Status.security.needed | Should -BeTrue
    }

    It 'Review, the verdict is SHIP: opens the pull request and moves to CI' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:A -Id 1), (New-SfVerdict -Commit $script:B -Id 2)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'open-pull-request'
        Get-SfDoOrder $out | Should -Be 'labels,open-pull-request,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:ci')
        $out.Status.state | Should -Be 'ci'
        $out.Status.review.verdict | Should -Be 'ship'
        $out.Status.review.link | Should -Be "${script:link}2"
    }

    It 'Review on a risky path: SHIP alone does not move; SHIP and the security pass do' {
        $base = @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B), (New-SfWorker -Kind 'security-reviewer' -StartCommit $script:B -State 'running')); verdicts = @((New-SfVerdict -Commit $script:B)) }
        $out = Get-SfStep (New-SfJob $base)
        $out.Wait | Should -BeTrue
        (Get-SfDo $out 'open-pull-request').Count | Should -Be 0
        $base.verdicts += (New-SfVerdict -Kind 'security-reviewer' -Verdict 'pass' -Commit $script:B -Id 3)
        $base.workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B), (New-SfWorker -Kind 'security-reviewer' -StartCommit $script:B))
        (Get-SfStep (New-SfJob $base)).Step | Should -Be 'open-pull-request'
    }

    It 'Review, the verdict is fix: back to the same builder with the findings, round + 1' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B -Id 5)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'back-to-builder'
        Get-SfDoOrder $out | Should -Be 'labels,start-worker,write-status'
        $l = (Get-SfDo $out 'labels')[0]
        @($l.remove | Sort-Object) | Should -Be @('factory:review', 'round:1')
        @($l.add | Sort-Object) | Should -Be @('factory:building', 'round:2')
        $w = (Get-SfDo $out 'start-worker')[0]
        $w.kind | Should -Be 'builder'
        $w.round | Should -Be 2
        $w.startCommit | Should -Be $script:B
        @($w.findings) | Should -Be @("${script:link}5")
        $out.Status.round | Should -Be 2
        $out.Status.state | Should -Be 'building'
    }

    It 'Review, the security verdict is fix: back to the builder with the security findings' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:2', 'risk:guard'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B -Id 5), (New-SfVerdict -Kind 'security-reviewer' -Verdict 'fix' -Commit $script:B -Id 6)); workers = @((New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:B), (New-SfWorker -Kind 'security-reviewer' -Round 2 -StartCommit $script:B)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'back-to-builder'
        @((Get-SfDo $out 'start-worker')[0].findings) | Should -Be @("${script:link}6")
        (Get-SfDo $out 'start-worker')[0].round | Should -Be 3
    }

    It 'Review, both reviewers say fix: the builder gets both findings' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B -Id 5), (New-SfVerdict -Kind 'security-reviewer' -Verdict 'fix' -Commit $script:B -Id 6)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B), (New-SfWorker -Kind 'security-reviewer' -StartCommit $script:B)) }
        @((Get-SfDo (Get-SfStep $job) 'start-worker')[0].findings) | Should -Be @("${script:link}5", "${script:link}6")
    }

    It 'Review, fix on the head while a CI result on the head failed: the same findings with or without a stop after the label write' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B -Id 5)); ciRuns = @((New-SfRun -Commit $script:B -RunEvent 'push' -Conclusion 'failure' -Id 41)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
        $direct = Get-SfStep $job
        $direct.Step | Should -Be 'back-to-builder'
        $want = @("${script:link}5", "${script:runLink}41")
        @((Get-SfDo $direct 'start-worker')[0].findings) | Should -Be $want
        # The run stopped after the label write: Building, round 2, no builder.
        $job.labels = @('factory:building', 'worker:pc-claude', 'round:2')
        $resumed = Get-SfStep $job
        $resumed.Step | Should -Be 'start-builder'
        @((Get-SfDo $resumed 'start-worker')[0].findings) | Should -Be $want
        (Get-SfDo $resumed 'start-worker')[0].round | Should -Be 2
    }

    It 'Review, the verdict is fix in round 3: waits for the owner; round 4 never starts' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:3'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)); workers = @((New-SfWorker -Kind 'reviewer' -Round 3 -StartCommit $script:B)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        @((Get-SfDo $out 'labels')[0].remove).Count | Should -Be 0
        $out.Status.round | Should -Be 3
        $out.Status.state | Should -Be 'review'
        $out.Status.needsOwner | Should -BeTrue
        $out.Reason | Should -BeLike '*round 3 of 3*Round 4 does not start*'
    }

    It 'CI, CI result passed on the head, main merged in, the guard allows the head: merges, then moves to Merged' {
        $job = New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'merge'
        Get-SfDoOrder $out | Should -Be 'merge,labels,write-status' -Because 'the label says Merged only after the merge call'
        (Get-SfDo $out 'merge')[0].commit | Should -Be $script:C
        @((Get-SfDo $out 'labels')[0].remove) | Should -Be @('factory:ci')
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:merged')
        $out.Status.state | Should -Be 'merged'
        $out.Status.merge.commit | Should -Be $script:C
        $out.Status.merge.reviewLink | Should -Be "${script:link}21"
        $out.Status.merge.ciRunLink | Should -Be "${script:runLink}32" -Because 'the pull_request run is the one linked'
    }

    It 'CI, CI result failed: back to the builder with the failing test, same round' {
        $job = New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -RunEvent 'push' -Id 31), (New-SfRun -Commit $script:C -Conclusion 'failure' -Id 33)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'back-to-builder'
        Get-SfDoOrder $out | Should -Be 'labels,start-worker,write-status'
        @((Get-SfDo $out 'labels')[0].remove) | Should -Be @('factory:ci')
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:building')
        $w = (Get-SfDo $out 'start-worker')[0]
        $w.round | Should -Be 2
        $w.startCommit | Should -Be $script:C
        @($w.findings) | Should -Be @("${script:runLink}33")
        $out.Status.ciResult.result | Should -Be 'failed'
    }

    It 'wait: no row applies (the builder runs), so no label change and no worker start' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'running')) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -BeFalse
        (Get-SfDo $out 'labels').Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.Reason | Should -Be 'The builder runs for round 1 of 3.'
    }
}

Describe 'the step table: a merge needs the guard''s allow for the head commit' {

    It 'no guard decision: asks the guard for the head commit, and does not merge' {
        $out = Get-SfStep (New-SfCiJob)
        $out.Step | Should -Be 'ask-guard'
        (Get-SfDo $out 'ask-guard')[0].commit | Should -Be $script:C
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    It 'an allow for an older commit: asks the guard again, and does not merge' {
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:B -Reasons @()) })
        $out.Step | Should -Be 'ask-guard'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    # Rewritten by SF-SECURITY-PASS-STALL-1: a refusal waits at CI only when
    # each reason clears by itself (design section 5, Which refusals clear by
    # themselves). A refusal of mainGreen other than "did not finish" now
    # waits for the owner, so this test uses the pause, which clears.
    It 'a refuse for the head that clears by itself: waits with the guard''s reason, and does not merge' {
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons @('Main is not green.') -Check 'factoryPaused') })
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'The guard refused the merge. Main is not green.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    # A routine cannot make the merge call with default settings (design
    # section 5 "Who makes the merge call", branch feat/sf-routine-probes-1).
    # The job stays at CI; whoever makes the merge call runs this step with
    # mergeCall = allowed and the guard's answer for the head at that moment.
    It 'the guard allows the head, and another part makes the merge call: stays at CI, waits for the merge call' {
        $out = Get-SfStep (New-SfCiJob @{ mergeCall = 'not-allowed'; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'The guard allowed the merge at commit ccccccc. The job waits for the merge call.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
        $out.Status.state | Should -Be 'ci'
    }

    It 'who makes the merge call is not known (<Value>): Not known, no merge call' -ForEach @(@{ Value = 'not-known' }, @{ Value = $null }, @{ Value = 'yes' }) {
        $out = Get-SfStep (New-SfCiJob @{ mergeCall = $Value; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'Not known: the settings do not say who makes the merge call.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    # SF-COORDINATOR-GUARD-1 (design section 5, How the coordinator asks the
    # guard): with mergeCall owner-command or not-decided, the owner makes
    # the merge call with the merge command. The job waits at CI with no
    # needs-owner label (the guard refuses a job with that label, so the
    # merge command would refuse), and the reason names the full commit the
    # guard allowed and the exact command.
    It 'the guard allows the head, and the owner makes the merge call: waits at CI with no owner label, and the reason names the command and the commit' {
        $out = Get-SfStep (New-SfCiJob @{ mergeCall = 'owner-command'; repository = 'contoso/target'; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -BeExactly 'wait'
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeExactly ("The guard allowed the merge at commit $script:C. The owner makes the merge call with the merge command. " +
            'Run: tools/Merge-SfJob.ps1 -Repository contoso/target -Job 7 -PullRequest 11')
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0 -Because 'a needs-owner label would make the guard of the merge command refuse'
        $out.Status.state | Should -BeExactly 'ci'
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.merge | Should -BeNullOrEmpty
        # SF-READY-TO-MERGE-1: the same commit and command as data, for the app.
        $out.Status.ownerMerge | ConvertTo-Json -Compress | Should -BeExactly ('{"commit":"' + $script:C + '","pullRequest":11,"command":"tools/Merge-SfJob.ps1 -Repository contoso/target -Job 7 -PullRequest 11"}')
        $out.Reason | Should -BeLike "*Run: $($out.Status.ownerMerge.command)"
    }

    It 'a version 5 comment with the same reason is written once more with ownerMerge, and then never again (SF-READY-TO-MERGE-1, hard rule 3)' {
        $change = @{ mergeCall = 'owner-command'; repository = 'contoso/target'; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $first = Get-SfStep (New-SfCiJob $change)
        $old = [ordered]@{}
        foreach ($k in $first.Status.Keys) { if ($k -cne 'ownerMerge') { $old[$k] = $first.Status[$k] } }
        $old.schemaVersion = 5
        $change.statusComment = "<!-- software-factory:job-status -->`n" + '```json' + "`n" + ($old | ConvertTo-Json -Depth 10) + "`n" + '```' + "`n<!-- /software-factory:job-status -->`n"
        $again = Get-SfStep (New-SfCiJob $change)
        Get-SfDoOrder $again | Should -BeExactly 'write-status'
        $change.statusComment = Write-SfBody $again.Status
        @((Get-SfStep (New-SfCiJob $change)).Actions).Count | Should -Be 0
    }

    # SF-READY-TO-MERGE-1: the field says "run the merge command now". Each
    # other answer of the step table takes it away, also from a status comment
    # that had it.
    It 'ownerMerge is null when <What>, also after a status that had it' -ForEach @(
        @{ What = 'the guard refuses, and the job waits at CI'; Change = { param($j) $j.guardDecision = New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons @('CI result on main: failed.') } }
        @{ What = 'the guard has not answered'; Change = { param($j) $j.guardDecision = $null } }
        @{ What = 'the CI result of a new commit runs'; Change = { param($j) $j.branch = @{ head = $script:A }; $j.pullRequest.head = $script:A; $j.guardDecision = $null; $j.ciRuns = @(New-SfRun -Commit $script:A -Status 'in_progress') } }
        @{ What = 'the CI result failed'; Change = { param($j) $j.ciRuns = @(New-SfRun -Commit $script:C -Conclusion 'failure') } }
        @{ What = 'another part makes the merge call'; Change = { param($j) $j.mergeCall = 'not-allowed' } }
        @{ What = 'the merge workflow makes the merge call'; Change = { param($j) $j.mergeCall = 'merge-workflow' } }
        @{ What = 'the coordinator may not make the merge call'; Change = { param($j) $j.mergeCall = 'refused' } }
        @{ What = 'a read failed'; Change = { param($j) $j.failedReads = @('the CI result runs') } }
        @{ What = 'the pull request is merged'; Change = { param($j) $j.pullRequest.state = 'merged' } }
        @{ What = 'the coordinator stops the job'; Change = { param($j) $j.stopReason = 'The coordinator could not do a step. The step stopped.' } }
    ) {
        $ready = @{ mergeCall = 'owner-command'; repository = 'contoso/target'; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $first = Get-SfStep (New-SfCiJob $ready)
        $first.Status.ownerMerge | Should -Not -BeNullOrEmpty
        $ready.statusComment = Write-SfBody $first.Status
        $job = New-SfCiJob $ready
        & $Change $job
        $out = Get-SfStep $job
        $out.Status | Should -Not -BeNullOrEmpty
        $out.Status.Contains('ownerMerge') | Should -BeTrue
        $out.Status.ownerMerge | Should -BeNullOrEmpty
        { Write-SfBody $out.Status } | Should -Not -Throw
    }

    It 'the owner makes the merge call, and the command cannot be named (<What>): Not known, no merge call' -ForEach @(
        @{ What = 'no repository'; Change = @{} }
        @{ What = 'a repository with a space'; Change = @{ repository = 'contoso/target x' } }
        @{ What = 'a repository with no owner'; Change = @{ repository = 'target' } }
        @{ What = 'no pull request number'; Change = @{ repository = 'contoso/target'; prNumber = $null } }
    ) {
        $job = New-SfCiJob @{ mergeCall = 'owner-command'; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        foreach ($k in $Change.Keys) { if ($k -eq 'prNumber') { $job.pullRequest.number = $Change[$k] } else { $job[$k] = $Change[$k] } }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not name the repository and the pull request for the merge command.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    # SF-MERGE-WORKFLOW-1 (design section 5, The merge identity): on the
    # GitHub Actions coordinator, mergeCall merge-workflow gives the step
    # table merge-workflow. The coordinator asks the merge workflow for the
    # merge call with one dispatch, and the job stays at CI with no owner
    # label: the merge job runs the guard again and merges.
    It 'the guard allows the head, and the merge workflow makes the merge call: asks the merge workflow, stays at CI, no merge call of its own' {
        $out = Get-SfStep (New-SfCiJob @{ mergeCall = 'merge-workflow'; paused = $false; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -BeExactly 'ask-merge-run'
        $out.Wait | Should -BeFalse
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeExactly "The guard allowed the merge at commit $script:C. The coordinator asks the merge workflow for the merge call."
        Get-SfDoOrder $out | Should -BeExactly 'ask-merge-run,write-status'
        $ask = (Get-SfDo $out 'ask-merge-run')[0]
        $ask.commit | Should -BeExactly $script:C
        $ask.pullRequest | Should -Be 11
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0 -Because 'a needs-owner label would make the guard of the merge job refuse'
        $out.Status.state | Should -BeExactly 'ci'
        $out.Status.merge | Should -BeNullOrEmpty
    }

    It 'the merge workflow makes the merge call, and the pull request has no number: Not known, no ask' {
        $job = New-SfCiJob @{ mergeCall = 'merge-workflow'; paused = $false; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $job.pullRequest.number = $null
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not name the pull request for the merge workflow.'
        (Get-SfDo $out 'ask-merge-run').Count | Should -Be 0
    }

    It 'the merge workflow makes the merge call, and the pause is <What>: no ask' -ForEach @(@{ What = 'on'; Paused = $true; Step = 'wait' }, @{ What = 'not known'; Paused = $null; Step = 'wait-for-owner' }) {
        $out = Get-SfStep (New-SfCiJob @{ mergeCall = 'merge-workflow'; paused = $Paused; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -BeExactly $Step
        (Get-SfDo $out 'ask-merge-run').Count | Should -Be 0
    }

    It 'the guard allows the head, and the settings say the coordinator makes the merge call: it does not, and the job waits for the owner' {
        $out = Get-SfStep (New-SfCiJob @{ mergeCall = 'refused'; repository = 'contoso/target'; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly ('The guard allowed the merge at commit ccccccc. The settings file says that the coordinator makes the merge call. ' +
            'The coordinator does not make the merge call. Set mergeCall in the settings file to owner-command.')
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'labels')[0].add | Should -Be @('factory:needs-owner')
        $out.Status.state | Should -BeExactly 'ci'
    }

    It 'a refusal whose reasons are longer than the status comment holds: the whole reasons that fit, then how many more' {
        $texts = @(1..20 | ForEach-Object { "CI result on main: Not known. Reason number $_ of twenty, with words so that the text is long enough to count." })
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons $texts -Outcome 'notKnown') })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason.Length | Should -BeLessOrEqual 1000
        $out.Reason | Should -BeLike 'The guard refused the merge. CI result on main: Not known. Reason number 1 of twenty,*'
        $kept = ([regex]::Matches($out.Reason, 'Reason number [0-9]+ of twenty')).Count
        $kept | Should -BeGreaterThan 0
        $out.Reason | Should -BeLike "* The guard gave $(20 - $kept) more reasons."
        $out.Reason | Should -Not -Match "Reason number $($kept + 1) of"
        $out.Status | Should -Not -BeNullOrEmpty -Because 'the status comment can be written'
        (Get-SfDo $out 'write-status').Count | Should -Be 1
    }

    # Review of SF-COORDINATOR-GUARD-1: a cut must never drop a Not known
    # reason, the one that makes the job wait for the owner. When the words
    # must be cut, the Not known reasons go first, then the refused ones,
    # each group in the guard's order.
    It 'a refusal too long for the status comment keeps its Not known reason, even when the guard gave it last' {
        $refused = @(1..20 | ForEach-Object { "Main merged in: refused reason number $_ of twenty, with words so that the text is long enough." })
        $guard = New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons $refused
        $guard.reasons = @($guard.reasons) + @([ordered]@{ check = 'factoryPaused'; outcome = 'notKnown'; text = 'Factory pause: Not known. The guard could not read if the factory is paused.' })
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason.Length | Should -BeLessOrEqual 1000
        $out.Reason | Should -BeLike 'The guard refused the merge. Factory pause: Not known. The guard could not read if the factory is paused. Main merged in: refused reason number 1 of twenty,*'
        $out.Reason | Should -Match ' The guard gave [0-9]+ more reasons\.$'
    }

    It 'a refusal that fits keeps the guard''s order, Not known or not' {
        $guard = New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons @('Main is not green.')
        $guard.reasons = @($guard.reasons) + @([ordered]@{ check = 'factoryPaused'; outcome = 'notKnown'; text = 'Factory pause: Not known.' })
        (Get-SfStep (New-SfCiJob @{ guardDecision = $guard })).Reason | Should -BeExactly 'The guard refused the merge. Main is not green. Factory pause: Not known.'
    }

    It 'a refusal whose reasons fit: every reason, with no count' {
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons @('Main is not green.', 'The factory is paused.')) })
        $out.Reason | Should -BeExactly 'The guard refused the merge. Main is not green. The factory is paused.'
    }

    It 'the head moved after an allow (a push while the job waits for the merge call): no merge call, CI starts again' {
        $job = New-SfCiJob @{ mergeCall = 'allowed'; guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $job.branch = @{ head = $script:A }
        $job.pullRequest.head = $script:A
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'CI result: no result yet on the head commit.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    It 'the guard answers this test builds are documents its schema accepts (<What>)' -ForEach @(
        @{ What = 'allow'; Guard = { New-SfGuard -Decision 'allow' -Commit $script:C } }
        @{ What = 'refuse'; Guard = { New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons @('Main is not green.') } }
        @{ What = 'refuse, a check that is Not known'; Guard = { New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons @('CI result on main: Not known.') -Outcome 'notKnown' } }
        @{ What = 'refuse, no commit'; Guard = { New-SfGuard -Decision 'refuse' -Commit $null -Reasons @('Proof: Not known.') -Outcome 'notKnown' } }
    ) {
        $tjErrors = $null
        Test-Json -Json (ConvertTo-Json -InputObject (& $Guard) -Depth 5) -Schema (Get-SfGuardFile 'schema') -ErrorVariable tjErrors -ErrorAction SilentlyContinue | Should -BeTrue
        @($tjErrors).Count | Should -Be 0
    }

    # SF-STEP-GUARD-JOIN-1: a new word or a new version in the schema is one
    # the step table was not written for. Change the step table, then this.
    It 'the step table knows the version, each decision word and each outcome of the merged guard-decision schema' {
        $fields = (ConvertFrom-Json -InputObject (Get-SfGuardFile 'schema') -AsHashtable).properties
        @($fields.decision.enum) | Should -BeExactly @('allow', 'refuse')
        @($fields.reasons.items.properties.outcome.enum) | Should -BeExactly @('refused', 'notKnown')
        $fields.schemaVersion.const | Should -BeOfType [long]
        $g = New-SfGuard -Decision 'allow' -Commit $script:C
        $g.schemaVersion = $fields.schemaVersion.const
        (Get-SfStep (New-SfCiJob @{ guardDecision = $g })).Step | Should -BeExactly 'merge'
        $g.schemaVersion = $fields.schemaVersion.const + 1
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = $g })
        $out.Step | Should -BeExactly 'wait-for-owner'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    # Changed by SF-CI-CALLED-FILES-1: the sample has 12 reasons, 1489
    # characters with the first sentence, and the status comment holds 1000. So
    # the sample as it is gets the rule of design section 5 (the Not known
    # reasons first, whole reasons only, then a count), and the test after it
    # still compares each reason of the sample in full.
    It 'the guard''s own refuse sample: waits for the owner (it holds a Not known check), and the reason is each Not known text, the first other one, and how many more' {
        $refuse = (Get-SfGuardFile 'refuse') | ConvertFrom-Json -AsHashtable
        $refuse.headCommit = $script:C
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = $refuse })
        $out.Step | Should -Be 'wait-for-owner'
        $texts = @($refuse.reasons | Where-Object { $_.outcome -ceq 'notKnown' } | ForEach-Object { $_.text }) + $refuse.reasons[0].text
        $refuse.reasons.Count | Should -Be 12
        $texts.Count | Should -Be 6
        $out.Reason | Should -BeExactly ('The guard refused the merge. ' + ($texts -join ' ') + ' The guard gave 6 more reasons.')
        $out.Reason | Should -Not -Match 'Hashtable|Dictionary'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    It 'the guard''s own refuse sample, four reasons at a time: waits for the owner, and the reason is each reason''s text, in the guard''s order' {
        $refuse = (Get-SfGuardFile 'refuse') | ConvertFrom-Json -AsHashtable
        $refuse.headCommit = $script:C
        $all = @($refuse.reasons)
        $seen = 0
        for ($i = 0; $i -lt $all.Count; $i += 4) {
            $refuse.reasons = @($all | Select-Object -Skip $i -First 4)
            # Each four hold a Not known check, so each one waits for the owner.
            @($refuse.reasons | Where-Object { $_.outcome -ceq 'notKnown' }).Count | Should -BeGreaterThan 0
            $out = Get-SfStep (New-SfCiJob @{ guardDecision = $refuse })
            $out.Step | Should -Be 'wait-for-owner'
            $out.Reason | Should -Be ('The guard refused the merge. ' + (@($refuse.reasons | ForEach-Object { $_.text }) -join ' '))
            $out.Reason | Should -Not -Match 'Hashtable|Dictionary'
            (Get-SfDo $out 'merge').Count | Should -Be 0
            $seen += $refuse.reasons.Count
        }
        $seen | Should -Be 12
    }

    It 'the guard''s own allow sample, for the head: merges at the head' {
        $allow = (Get-SfGuardFile 'allow') | ConvertFrom-Json -AsHashtable
        $allow.headCommit = $script:C
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = $allow })
        $out.Step | Should -Be 'merge'
        (Get-SfDo $out 'merge')[0].commit | Should -Be $script:C
    }

    It 'the guard''s own allow sample as it is (another commit): asks the guard again, no merge call' {
        $allow = (Get-SfGuardFile 'allow') | ConvertFrom-Json -AsHashtable
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = $allow })
        $out.Step | Should -Be 'ask-guard'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    It 'a guard decision with no commit (the guard could not read it): Not known, waits for the owner' {
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'refuse' -Commit $null -Reasons @('Proof: Not known. The guard could not read the head commit.') -Outcome 'notKnown') })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'The guard refused the merge. Proof: Not known. The guard could not read the head commit.'
        (Get-SfDo $out 'ask-guard').Count | Should -Be 0
    }

    # SF-STEP-GUARD-JOIN-1: each case makes one change, and the real schema and
    # the step table must both refuse it. The document before the change must
    # pass the schema: a schema that refuses everything proves nothing.
    It 'a guard decision that does not match the guard-decision schema (<What>): Not known, no merge call' -ForEach @(
        # SF-FAIL-BEFORE-PASS-AFTER-1: the guard decision is version 2 now.
        # SF-GAMING-REVIEW-1: version 3 now.
        @{ What = 'schema version 1'; From = 'allow'; Change = { param($g) $g.schemaVersion = 1 } }
        @{ What = 'schema version 2'; From = 'allow'; Change = { param($g) $g.schemaVersion = 2 } }
        @{ What = 'schema version 4'; From = 'allow'; Change = { param($g) $g.schemaVersion = 4 } }
        @{ What = 'the schema version as text'; From = 'allow'; Change = { param($g) $g.schemaVersion = [string]$g.schemaVersion } }
        @{ What = 'no schema version'; From = 'allow'; Change = { param($g) $g.Remove('schemaVersion') } }
        @{ What = 'no commit field'; From = 'allow'; Change = { param($g) $g.Remove('headCommit') } }
        @{ What = 'the commit as commit'; From = 'allow'; Change = { param($g) $g.Remove('headCommit'); $g['commit'] = $script:C } }
        @{ What = 'a short commit'; From = 'allow'; Change = { param($g) $g.headCommit = 'c' * 7 } }
        @{ What = 'a commit id of 64 characters'; From = 'allow'; Change = { param($g) $g.headCommit = 'c' * 64 } }
        # PowerShell compares a list item by item, so without the type check a
        # list that holds the head commit would merge.
        @{ What = 'the commit in a list'; From = 'allow'; Change = { param($g) $g.headCommit = @($script:C) } }
        @{ What = 'no reasons field'; From = 'allow'; Change = { param($g) $g.Remove('reasons') } }
        @{ What = 'the reasons as one text'; From = 'refuse'; Change = { param($g) $g.reasons = 'Main is not green.' } }
        @{ What = 'a reason as plain text'; From = 'refuse'; Change = { param($g) $g.reasons = @('Main is not green.') } }
        @{ What = 'a reason with no text'; From = 'refuse'; Change = { param($g) $g.reasons[0].Remove('text') } }
        @{ What = 'a reason with an empty text'; From = 'refuse'; Change = { param($g) $g.reasons[0].text = '' } }
        @{ What = 'a reason whose text is a whole number'; From = 'refuse'; Change = { param($g) $g.reasons[0].text = 7 } }
        @{ What = 'a reason with no outcome'; From = 'refuse'; Change = { param($g) $g.reasons[0].Remove('outcome') } }
        @{ What = 'a reason outcome outside the set'; From = 'refuse'; Change = { param($g) $g.reasons[0].outcome = 'maybe' } }
    ) {
        $g = New-SfGuard -Decision $From -Commit $script:C -Reasons @(if ($From -ceq 'refuse') { 'Main is not green.' })
        Test-SfGuardSchema $g | Should -BeTrue -Because 'the document has no fault before the change'
        & $Change $g
        Test-SfGuardSchema $g | Should -BeFalse
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = $g })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'Not known: the guard decision does not match the guard-decision schema.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    It 'a guard answer that is not allow or refuse (<What>): Not known, waits for the owner' -ForEach @(
        @{ What = 'another word'; From = 'refuse'; Change = { param($g) $g.decision = 'yes' } }
        # From an allow: with no decision, the schema applies its rule for an
        # allow, so a reason would be a second fault.
        @{ What = 'no decision'; From = 'allow'; Change = { param($g) $g.Remove('decision') } }
    ) {
        $g = New-SfGuard -Decision $From -Commit $script:C -Reasons @(if ($From -ceq 'refuse') { 'Main is not green.' })
        Test-SfGuardSchema $g | Should -BeTrue -Because 'the document has no fault before the change'
        & $Change $g
        Test-SfGuardSchema $g | Should -BeFalse
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = $g })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the guard decision is not allow or refuse.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    It 'main not merged into the branch: waits for the owner; no guard, no merge' {
        $job = New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $job.pullRequest.mainMergedIn = $false
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'Main is not merged into the branch.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'ask-guard').Count | Should -Be 0
    }

    It 'main merged in not known: Not known, no merge' {
        $job = New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $job.pullRequest.mainMergedIn = $null
        $out = Get-SfStep $job
        $out.Reason | Should -BeLike 'Not known:*main*'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    It 'SHIP only on an older commit: Not known, no merge, even with an allow for the head' {
        $out = Get-SfStep (New-SfCiJob @{ verdicts = @((New-SfVerdict -Commit $script:B)); guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'Not known: the head commit has no SHIP verdict.'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    # Rewritten by SF-COORDINATOR-GUARD-1: before it, a reason too long for
    # the status comment made the job wait for the owner with no status
    # written. The coordinator now gives the guard a real merge proof, and a
    # real refusal can have more text than the reason field holds, so the
    # words keep the whole reasons that fit and count the rest
    # (Get-SfGuardRefusalWords). The refusal stays a plain refusal: its check
    # is one that clears by itself (SF-SECURITY-PASS-STALL-1).
    It 'a guard reason too long for the status comment: the whole reasons that fit and a count, the status written, no merge' {
        $long = @(1..80 | ForEach-Object { 'The guard refused this one.' })
        $out = Get-SfStep (New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons $long -Check 'releaseStop') })
        $out.Step | Should -Be 'wait'
        $out.Reason.Length | Should -BeLessOrEqual 1000
        $out.Reason | Should -Match ' The guard gave [0-9]+ more reasons\.$'
        (Get-SfDo $out 'write-status').Count | Should -Be 1
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    It 'the refusal words: one reason left out says reason, not reasons, and a reason is never cut' {
        $words = InModuleScope SoftwareFactory { Get-SfGuardRefusalWords -Reasons @(@{ outcome = 'refused'; text = 'aaaa' }, @{ outcome = 'refused'; text = 'bbbb' }, @{ outcome = 'refused'; text = ('c' * 40) }) -Limit 70 }
        $words | Should -BeExactly 'The guard refused the merge. aaaa bbbb The guard gave 1 more reason.'
        InModuleScope SoftwareFactory { Get-SfGuardRefusalWords -Reasons @(@{ outcome = 'refused'; text = 'aaaa' }, @{ outcome = 'notKnown'; text = 'bbbb' }, @{ outcome = 'refused'; text = 'cccc' }) -Limit 43 } | Should -BeExactly 'The guard refused the merge. aaaa bbbb cccc'
        # A cut puts the Not known reasons first (review of SF-COORDINATOR-GUARD-1).
        InModuleScope SoftwareFactory { Get-SfGuardRefusalWords -Reasons @(@{ outcome = 'refused'; text = 'aaaa' }, @{ outcome = 'refused'; text = ('c' * 40) }, @{ outcome = 'notKnown'; text = 'bbbb' }) -Limit 70 } | Should -BeExactly 'The guard refused the merge. bbbb aaaa The guard gave 1 more reason.'
        InModuleScope SoftwareFactory { Get-SfGuardRefusalWords -Reasons @() } | Should -BeExactly 'The guard refused the merge.'
    }
}

Describe 'the step table: the CI result runs on the head commit' {

    It 'two runs on the head, one push success and one pull_request failure: failed' {
        $out = Get-SfStep (New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -RunEvent 'push' -Id 31), (New-SfRun -Commit $script:C -RunEvent 'pull_request' -Conclusion 'failure' -Id 32)) })
        $out.Step | Should -Be 'back-to-builder'
    }

    It 'CI result failed while a worker still runs for the job: no builder starts' {
        $job = New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -Conclusion 'failure' -Id 33)) }
        $job.workers = @($job.workers) + @((New-SfWorker -Kind 'security-reviewer' -Round 2 -StartCommit $script:C -State 'running'))
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'A worker runs for this job.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'a failed run on an older commit does not count; the head passed' {
        $out = Get-SfStep (New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:B -Conclusion 'failure' -Id 30), (New-SfRun -Commit $script:C -Id 32)) })
        $out.Step | Should -Be 'ask-guard'
    }

    It 'a passed run on an older commit does not count; nothing on the head yet: waits' {
        $out = Get-SfStep (New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:B -Id 30)) })
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'CI result: no result yet on the head commit.'
        $out.Status.ciResult.result | Should -Be 'none'
    }

    # SF-CONFLICT-NO-CI-1 (design section 14.3): GitHub runs no pull_request
    # workflow while the pull request has a merge conflict, so no CI result
    # comes. With main not merged in, the answer is the one for a branch that
    # does not hold main, never a plain wait.
    It 'no CI result on the head and main not merged in: the main-merge answer, the same as with a passed CI result (SF-CONFLICT-NO-CI-1)' {
        $passed = New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }
        $passed.pullRequest.mainMergedIn = $false
        $mainAnswer = Get-SfStep $passed
        $job = New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:B -Id 30)) }
        $job.pullRequest.mainMergedIn = $false
        $out = Get-SfStep $job
        $out.Step | Should -Be $mainAnswer.Step
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeExactly $mainAnswer.Reason
        $out.NeedsOwner | Should -BeTrue
        $labelActions = Get-SfDo $out 'labels'
        $labelActions.Count | Should -Be 1
        @($labelActions[0]['add']) | Should -Contain 'factory:needs-owner'
        (Get-SfDo $out 'ask-guard').Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.Status.ciResult.result | Should -Be 'none'
    }

    It 'no CI result on the head with main merged in <What>: it stays a wait (SF-CONFLICT-NO-CI-1)' -ForEach @(
        @{ What = 'true'; Merged = $true }
        @{ What = 'Not known'; Merged = $null }
    ) {
        $job = New-SfCiJob @{ ciRuns = @() }
        $job.pullRequest.mainMergedIn = $Merged
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'CI result: no result yet on the head commit.'
        $out.NeedsOwner | Should -BeFalse
    }

    It 'one run passed and one still runs on the head: waits' {
        $out = Get-SfStep (New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -RunEvent 'push' -Id 31), (New-SfRun -Commit $script:C -Status 'in_progress' -Id 32)) })
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'CI runs on the head commit.'
        $out.Status.ciResult.result | Should -Be 'running'
    }

    It 'a run that is not success or failure (<Conclusion>): Not known, never a pass or a fail' -ForEach @(
        @{ Conclusion = 'cancelled' }, @{ Conclusion = 'timed_out' }, @{ Conclusion = 'skipped' }
    ) {
        $out = Get-SfStep (New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -RunEvent 'push' -Id 31), (New-SfRun -Commit $script:C -Conclusion $Conclusion -Id 32)) })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeLike 'Not known:*'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.Status.ciResult.result | Should -Be 'not-known'
    }

    It 'a failed run of another name is not the CI result' {
        $out = Get-SfStep (New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -Name 'unit tests' -Conclusion 'failure' -Id 30), (New-SfRun -Commit $script:C -Id 32)) })
        $out.Step | Should -Be 'ask-guard'
    }

    It 'the pull request head is not the branch head: Not known' {
        $job = New-SfCiJob
        $job.pullRequest.head = $script:B
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeLike 'Not known:*'
    }

    It 'no pull request yet at CI: opens it, with no label change' {
        $out = Get-SfStep (New-SfCiJob @{ pullRequest = $null })
        $out.Step | Should -Be 'open-pull-request'
        Get-SfDoOrder $out | Should -Be 'open-pull-request,write-status'
    }

    It 'the pull request is merged: moves to Merged, with no second merge call' {
        $job = New-SfCiJob
        $job.pullRequest.state = 'merged'
        $out = Get-SfStep $job
        $out.Step | Should -Be 'record-merge'
        (Get-SfDo $out 'merge').Count | Should -Be 0
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:merged')
        $out.Status.merge.commit | Should -Be $script:C
    }

    It 'the pull request is closed and not merged: waits for the owner' {
        $job = New-SfCiJob
        $job.pullRequest.state = 'closed'
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'The pull request is closed and not merged.'
    }
}

Describe 'the step table: Review' {

    It 'the security reviewer has not started (a run stopped after the reviewer start): starts only the security reviewer' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B -State 'running')) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-reviewers'
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('security-reviewer')
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    It 'SHIP only on an older commit: the head has no review, so the reviewer starts for the head' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:A)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:A)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-reviewers'
        (Get-SfDo $out 'start-worker')[0].startCommit | Should -Be $script:B
    }

    It 'a reviewer still runs for an older commit: no second reviewer starts' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:A -State 'running')) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'the verdict is fix while a worker still runs for the job: no builder starts' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B), (New-SfWorker -Round 1 -StartCommit $script:A -State 'running')) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'A worker runs for this job.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    It 'the reviewer runs: waits' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B -State 'running')) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.Reason | Should -Be 'The reviewer runs on the head commit.'
    }

    It 'the reviewer <State> and wrote no verdict: waits for the owner' -ForEach @(@{ State = 'finished' }, @{ State = 'failed' }) {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B -State $State)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'The reviewer stopped and wrote no verdict on the head commit. The job can go on only after that verdict, or after a new commit on the branch. After one of them, remove the label "Waits for the owner" (factory:needs-owner) from the job ticket.'
    }

    It 'two reviewer verdicts on the head that do not agree: Not known' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B -Id 1), (New-SfVerdict -Verdict 'fix' -Commit $script:B -Id 2)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeLike 'Not known:*'
    }

    It 'a verdict on the head from a source the boundary did not trust (<Trusted>): Not known, never SHIP' -ForEach @(
        @{ Trusted = $false }, @{ Trusted = $null }, @{ Trusted = 'yes' }
    ) {
        # Routine comments carry the owner's GitHub user, so the account alone
        # does not prove which reviewer wrote a verdict (security pass on
        # another branch, 2026-11-29). The boundary says trusted; nothing else
        # counts.
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B -Trusted $Trusted)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'Not known: a reviewer verdict on the head commit comes from a source that the factory does not trust.'
        (Get-SfDo $out 'open-pull-request').Count | Should -Be 0
        $out.Status.review.verdict | Should -Be 'not-known'
    }

    It 'an untrusted SHIP on the head at CI: no merge, even with an allow' {
        $out = Get-SfStep (New-SfCiJob @{ verdicts = @((New-SfVerdict -Commit $script:C -Id 21 -Trusted $false)); guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) })
        $out.Step | Should -Be 'wait-for-owner'
        (Get-SfDo $out 'merge').Count | Should -Be 0
    }

    It 'an untrusted verdict on an older commit does not count' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:A -Trusted $false), (New-SfVerdict -Commit $script:B -Id 2)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
        (Get-SfStep $job).Step | Should -Be 'open-pull-request'
    }

    It 'a verdict word outside the fixed set: Not known' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'looks good' -Commit $script:B)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
        (Get-SfStep $job).Reason | Should -Be 'Not known: the reviewer verdicts on the head commit do not give one answer.'
    }

    It 'the branch has no commit at Review: Not known' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1') }
        (Get-SfStep $job).Reason | Should -BeLike 'Not known:*no commit*'
    }

    It 'SHIP with a pull request already open (a second pass after a CI failure): moves to CI, opens no second pull request' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)); pullRequest = @{ number = 11; state = 'open'; head = $script:B; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' } }
        $out = Get-SfStep $job
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
    }
}

Describe 'the step table: Building' {

    It 'the builder <State> without a push: waits for the owner' -ForEach @(
        @{ State = 'failed'; Want = 'The builder stopped with an error.' }
        @{ State = 'finished'; Want = 'The builder finished, and the branch did not change.' }
    ) {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:2'); branch = @{ head = $script:A }; workers = @((New-SfWorker -Round 2 -StartCommit $script:A -State $State)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be $Want
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'no builder for this round (a run stopped after the label write): starts the builder, no label change' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:2'); branch = @{ head = $script:A }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:A -Id 9)); workers = @((New-SfWorker -Round 1)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-builder'
        Get-SfDoOrder $out | Should -Be 'start-worker,write-status'
        $w = (Get-SfDo $out 'start-worker')[0]
        $w.round | Should -Be 2
        $w.startCommit | Should -Be $script:A
        @($w.findings) | Should -Be @("${script:link}9")
    }

    It 'CI result failed on the head and no builder started from it: starts the builder with the failing test' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; ciRuns = @((New-SfRun -Commit $script:B -Conclusion 'failure' -Id 40)); workers = @((New-SfWorker -Round 1)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-builder'
        (Get-SfDo $out 'start-worker')[0].startCommit | Should -Be $script:B
        @((Get-SfDo $out 'start-worker')[0].findings) | Should -Be @("${script:runLink}40")
    }

    It 'never starts a builder while another worker runs for the job' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:2'); branch = @{ head = $script:A }; workers = @((New-SfWorker -Kind 'security-reviewer' -Round 1 -StartCommit $script:A -State 'running')) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.Reason | Should -Be 'A worker runs for this job.'
    }
}

Describe 'the step table: Ready' {

    It 'no builder of its work type has room: waits' {
        $out = Get-SfStep (New-SfJob @{ builderRoom = $false })
        $out.Step | Should -Be 'wait'
        (Get-SfDo $out 'labels').Count | Should -Be 0
        $out.Reason | Should -Be 'No builder of this work type has room.'
    }

    # SF-ROUTE-PIN-1: the check of the work type label (design section 7).
    It 'the type of the label <Result>: the job waits for the owner with that reason, and no builder starts' -ForEach @(
        @{ Result = 'cannot'; Why = 'The work type label of the job ticket names a type. That work type is off.' }
        @{ Result = 'not-known'; Why = 'Not known: the item file has no Needs line.' }
    ) {
        # The room and the place are not known too, as for a type outside the
        # registry, and the job is risky: the check's reason comes first.
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude', 'risk:risky'); builderRoom = $null; builderPlace = $null; workTypeAnswer = [ordered]@{ result = $Result; reason = $Why } })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly $Why
        $out.Status.reason | Should -BeExactly $Why
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        @((Get-SfDo $out 'labels')[0].remove).Count | Should -Be 0 -Because 'the work type label stays: the owner replaces it'
    }

    It 'the type of the label is only off or not built: a plain wait with that reason, no owner label and no start' {
        $why = 'The work type label of the job ticket names a type. That work type is off. To start the job, set it on.'
        $out = Get-SfStep (New-SfJob @{ workTypeAnswer = [ordered]@{ result = 'waits'; reason = $why } })
        $out.Step | Should -BeExactly 'wait'
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeExactly $why
        $out.Status.reason | Should -BeExactly $why
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    It 'no answer that the step table can read (<What>): Not known, and no builder starts' -ForEach @(
        @{ What = 'no key'; Answer = '<missing>' }
        @{ What = 'null'; Answer = $null }
        @{ What = 'a result outside the set'; Answer = @{ result = 'CAN'; reason = $null } }
        @{ What = 'cannot with no reason'; Answer = @{ result = 'cannot'; reason = $null } }
        @{ What = 'waits with no reason'; Answer = @{ result = 'waits'; reason = '' } }
    ) {
        $job = New-SfJob @{ workTypeAnswer = $Answer }
        if ($Answer -is [string]) { $job.Remove('workTypeAnswer') }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator did not read whether the work type of the job can take the job. Remove the label factory:needs-owner from the job ticket, and the coordinator reads it again. The job waits for the owner.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'a job that is already at Building goes on: the check of the label is for Ready' {
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workTypeAnswer = [ordered]@{ result = 'cannot'; reason = 'x' } })
        $out.Step | Should -BeExactly 'start-builder'
    }

    It 'the free builders are not known: Not known' {
        $out = Get-SfStep (New-SfJob @{ builderRoom = $null })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not count the free builders.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    # SF-REGISTRY-REMOVE-1, review: the job reader knows the cause.
    It 'the free builders are not known, and the reader gives the cause: the reason is the cause' {
        $out = Get-SfStep (New-SfJob @{ builderRoom = $null; builderRoomWhy = 'Not known: an example cause.' })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: an example cause.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    # SF-ROUTE-1 changed this row on purpose: a job at Ready with no work type
    # label is routed (design section 7, How the coordinator routes a job).
    # Before, it waited for the owner with "Not known: the job ticket has no
    # work type label." (measured on job 41 in factory-sandbox, 2026-11-29).
    It 'no work type label and no routing answer given: Not known' {
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready') })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator did not choose a work type for the job.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        @((Get-SfDo $out 'labels') | Where-Object { @($_.add) -like 'worker:*' }).Count | Should -Be 0
    }

    It 'a worker already runs for the job at Ready: waits for the owner; no second worker' {
        $out = Get-SfStep (New-SfJob @{ workers = @((New-SfWorker -State 'running')) })
        $out.Step | Should -Be 'wait-for-owner'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'keeps a round label the job already has' {
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude', 'round:2') })
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:building')
        (Get-SfDo $out 'start-worker')[0].round | Should -Be 2
    }
}

Describe 'the step table: Ready with no work type label is routed (SF-ROUTE-1)' {

    It 'a chosen type: writes its worker label, then the status; the job stays at Ready and no worker starts' {
        $routing = [ordered]@{ result = 'chosen'; workType = 'copilot-coding-agent'; needsOwner = $false; reason = 'The GitHub Copilot cloud agent takes the job.' }
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready', 'scope:one-job', 'complexity:simple'); routing = $routing })
        $out.Step | Should -Be 'route'
        $out.Wait | Should -BeFalse
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
        $l = (Get-SfDo $out 'labels')[0]
        @($l.add) | Should -Be @('worker:copilot-coding-agent')
        @($l.remove).Count | Should -Be 0
        $out.Reason | Should -BeExactly 'The GitHub Copilot cloud agent takes the job.'
        $out.Status.state | Should -Be 'ready'
        $out.Status.workType | Should -Be 'copilot-coding-agent'
        $out.Status.needsOwner | Should -BeFalse
    }

    It 'a chosen type while the factory is paused: the label is written; the pause stops only the worker start' {
        $routing = [ordered]@{ result = 'chosen'; workType = 'claude-code-pc-builder'; needsOwner = $false; reason = 'x takes the job.' }
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready', 'scope:one-job', 'complexity:complex'); routing = $routing; paused = $true })
        $out.Step | Should -Be 'route'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('worker:claude-code-pc-builder')
    }

    It 'a work type label on the job is never replaced: routing is not read, and the builder of that type starts' {
        # The owner's pin (SF-ROUTE-PIN-1): routing would choose another type.
        $routing = [ordered]@{ result = 'chosen'; workType = 'copilot-coding-agent'; needsOwner = $false; reason = 'x' }
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude', 'scope:one-job', 'complexity:simple'); routing = $routing })
        $out.Step | Should -Be 'start-builder'
        @((Get-SfDo $out 'labels') | ForEach-Object { @($_.add) + @($_.remove) } | Where-Object { $_ -like 'worker:*' }).Count | Should -Be 0
        $out.Status.workType | Should -Be 'pc-claude'
    }

    It 'routing waits for the owner (<What>): the job waits for the owner with that reason; no label' -ForEach @(
        @{ What = 'a type needs the owner''s acceptance'; Result = 'waits'; Reason = 'The job waits for the owner. Only a type can take it.' }
        @{ What = 'a fact is not known'; Result = 'not-known'; Reason = 'Not known: the job ticket has no complexity label.' }
    ) {
        $routing = [ordered]@{ result = $Result; workType = $null; needsOwner = $true; reason = $Reason }
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready'); routing = $routing })
        $out.Step | Should -Be 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly $Reason
        @((Get-SfDo $out 'labels') | Where-Object { @($_.add) -like 'worker:*' }).Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'routing waits without the owner (a limit, or a type that is not built): the job waits with that reason' {
        $routing = [ordered]@{ result = 'waits'; workType = $null; needsOwner = $false; reason = 'The factory cannot build this job yet.' }
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready'); routing = $routing })
        $out.Step | Should -Be 'wait'
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeExactly 'The factory cannot build this job yet.'
        Get-SfDoOrder $out | Should -Be 'write-status'
    }

    It 'a not-known answer with needsOwner false still waits for the owner' {
        $routing = [ordered]@{ result = 'not-known'; workType = $null; needsOwner = $false; reason = 'Not known: x.' }
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready'); routing = $routing })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: x.'
    }

    It 'a routing answer the step table cannot read (<What>): Not known' -ForEach @(
        @{ What = 'not a document'; Routing = 'chosen' }
        @{ What = 'an unknown result'; Routing = [ordered]@{ result = 'maybe'; workType = 'x'; needsOwner = $false; reason = 'r' } }
        @{ What = 'a result in other case'; Routing = [ordered]@{ result = 'Chosen'; workType = 'pc-claude'; needsOwner = $false; reason = 'r' } }
        @{ What = 'chosen with no type'; Routing = [ordered]@{ result = 'chosen'; workType = $null; needsOwner = $false; reason = 'r' } }
        @{ What = 'chosen with a type that is not a key'; Routing = [ordered]@{ result = 'chosen'; workType = 'Bad Key'; needsOwner = $false; reason = 'r' } }
        @{ What = 'chosen with no reason'; Routing = [ordered]@{ result = 'chosen'; workType = 'pc-claude'; needsOwner = $false; reason = '' } }
        @{ What = 'a wait with no owner answer'; Routing = [ordered]@{ result = 'waits'; workType = $null; needsOwner = $null; reason = 'r' } }
        @{ What = 'a wait with no reason'; Routing = [ordered]@{ result = 'waits'; workType = $null; needsOwner = $false; reason = $null } }
    ) {
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready'); routing = $Routing })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator did not choose a work type for the job.'
        @((Get-SfDo $out 'labels') | Where-Object { @($_.add) -like 'worker:*' }).Count | Should -Be 0
    }

    It 'a worker runs for the job at Ready with no work type label: waits for the owner; no label, no route' {
        $routing = [ordered]@{ result = 'chosen'; workType = 'pc-claude'; needsOwner = $false; reason = 'x' }
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready'); routing = $routing; workers = @((New-SfWorker -State 'running')) })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'A worker runs for this job, and the job is at Ready.'
        @((Get-SfDo $out 'labels') | Where-Object { @($_.add) -like 'worker:*' }).Count | Should -Be 0
    }
}

# SF-ROUTE-INPUTS-1 (design section 4, The intake step): at To sort the step
# table writes the job fact labels that Get-SfJobFactsWrite gives. The job
# stays at To sort. A facts document that says ready moves it (SF-INTAKE-READY-1).
Describe 'the step table: To sort writes the job facts (SF-ROUTE-INPUTS-1)' {
    BeforeAll {
        $script:factsDone = 'The decider runs. The job waits for its answer.'
        function New-SfFacts { param([string[]]$Add = @(), [bool]$Owner = $false, [string]$Reason = 'The coordinator wrote the job facts. Scope: one job.') [ordered]@{ add = $Add; needsOwner = $Owner; reason = $Reason } }
        # SF-DONE-MEANS-INTAKE-1: a status comment at To sort with one doneMeans field.
        $script:doneWritten = [ordered]@{ answer = 'written'; sentences = @('The page shows the count of open job tickets.', 'A test proves the count.') }
        function New-SfSortStatus {
            param($DoneMeans)
            $d = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
            $d.issue = 7; $d.item = 'SF-DEMO-1'; $d.state = 'to-sort'; $d.round = 1; $d.workType = $null; $d.reason = 'x'; $d.doneMeans = $DoneMeans
            Write-SfBody $d
        }
        function New-SfSortJob { param($Facts, [string[]]$Labels = @('factory:to-sort'), [hashtable]$Change = @{}) $c = @{ labels = $Labels; facts = $Facts }; foreach ($k in $Change.Keys) { $c[$k] = $Change[$k] }; New-SfJob $c }
    }

    It 'facts to add and no owner: one label call with the facts, then the status; the job stays at To sort' {
        $out = Get-SfStep (New-SfSortJob (New-SfFacts -Add @('scope:one-job', 'complexity:simple', 'risk:risky') -Reason 'The coordinator wrote the job facts. Scope: one job.'))
        $out.Step | Should -BeExactly 'write-facts'
        $out.Wait | Should -BeFalse
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
        $l = (Get-SfDo $out 'labels')[0]
        @($l.add) | Should -Be @('scope:one-job', 'complexity:simple', 'risk:risky')
        @($l.remove).Count | Should -Be 0
        $out.Status.state | Should -BeExactly 'to-sort'
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.reason | Should -BeExactly 'The coordinator wrote the job facts. Scope: one job.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'the owner is needed: the facts it can write go in the same label call as the owner flag, after it' {
        $out = Get-SfStep (New-SfSortJob (New-SfFacts -Add @('risk:risky') -Owner $true -Reason 'Scope: Not known. The decider gave no answer.'))
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner', 'risk:risky')
        $out.Status.needsOwner | Should -BeTrue
        $out.Status.reason | Should -BeExactly 'Scope: Not known. The decider gave no answer.'
    }

    # Review of SF-ROUTE-INPUTS-1: the status written in the same step was
    # built from the labels before the label call, so it said that a risky
    # job needs no security pass, and no later run at To sort wrote it again.
    It 'the status written with the facts says the security pass is needed when the step adds risk:risky (<Path>)' -ForEach @(
        @{ Path = 'the write-facts step'; Owner = $false; Step = 'write-facts' }
        @{ Path = 'the owner wait'; Owner = $true; Step = 'wait-for-owner' }
    ) {
        $risky = Get-SfStep (New-SfSortJob (New-SfFacts -Add @('scope:one-job', 'risk:risky') -Owner $Owner -Reason 'r'))
        $risky.Step | Should -BeExactly $Step
        $risky.Status.security.needed | Should -BeTrue
        (Get-SfDo $risky 'write-status')[0].status.security.needed | Should -BeTrue
        # With no risk label added, and none on the job ticket: not needed.
        $plain = Get-SfStep (New-SfSortJob (New-SfFacts -Add @('scope:one-job') -Owner $Owner -Reason 'r'))
        $plain.Status.security.needed | Should -BeFalse
    }

    It 'the owner is needed and there is nothing to add: only the owner flag' {
        $out = Get-SfStep (New-SfSortJob (New-SfFacts -Owner $true -Reason 'Not known: the job ticket has more than one scope label.'))
        $out.Step | Should -BeExactly 'wait-for-owner'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
    }

    It 'nothing to add, no owner and not ready: a wait with no write; the pause does not matter' {
        foreach ($paused in $false, $true) {
            $out = Get-SfStep (New-SfSortJob (New-SfFacts -Reason $script:factsDone) -Change @{ paused = $paused })
            $out.Step | Should -BeExactly 'wait'
            $out.NeedsOwner | Should -BeFalse
            $out.Reason | Should -BeExactly $script:factsDone
            @($out.Actions).Count | Should -Be 0
        }
    }

    It 'nothing to add, and the status comment still shows the owner wait: the status is written without it' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
        $doc.issue = 7; $doc.item = 'SF-DEMO-1'; $doc.state = 'to-sort'; $doc.round = 1; $doc.workType = $null; $doc.needsOwner = $true; $doc.reason = 'Scope: Not known. The decider is not sure.'
        $out = Get-SfStep (New-SfSortJob (New-SfFacts -Reason $script:factsDone) -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple') -Change @{ statusComment = (Write-SfBody $doc) })
        $out.Step | Should -BeExactly 'wait'
        Get-SfDoOrder $out | Should -Be 'write-status'
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.reason | Should -BeExactly $script:factsDone
    }

    # Found by mutation M29: To sort reads the status comment and the labels
    # as the moving states do.
    It 'a status comment or labels that cannot be read (<What>): Not known, and no fact label is written' -ForEach @(
        @{ What = 'a status comment the reader refuses'; Change = @{ statusComment = (@('<!-- software-factory:job-status -->', '```json', '{"schemaVersion": 3,', '```', '<!-- /software-factory:job-status -->') -join [char]10) }; Labels = @('factory:to-sort') }
        @{ What = 'two round labels'; Change = @{}; Labels = @('factory:to-sort', 'round:1', 'round:2') }
    ) {
        $out = Get-SfStep (New-SfSortJob (New-SfFacts -Add @('scope:one-job')) -Labels $Labels -Change $Change)
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeLike 'Not known*'
        @((Get-SfDo $out 'labels') | ForEach-Object { @($_.add) } | Where-Object { $_ -ne 'factory:needs-owner' }).Count | Should -Be 0
    }

    It 'the owner flag is on the job ticket: nothing moves, and no fact label is written' {
        $out = Get-SfStep (New-SfSortJob (New-SfFacts -Add @('scope:one-job') -Owner $false) -Labels @('factory:to-sort', 'factory:needs-owner'))
        $out.NeedsOwner | Should -BeTrue
        @($out.Actions | Where-Object { $_.do -eq 'labels' }).Count | Should -Be 0
    }

    It 'a facts document the step table cannot read (<What>): Not known, and no fact label' -ForEach @(
        @{ What = 'none given'; Facts = 'missing' }
        @{ What = 'not a document'; Facts = 'scope:one-job' }
        @{ What = 'no reason'; Facts = [ordered]@{ add = @('scope:one-job'); needsOwner = $false; reason = '' } }
        @{ What = 'an owner answer that is not true or false'; Facts = [ordered]@{ add = @(); needsOwner = 'yes'; reason = 'r' } }
        @{ What = 'a label that is not a job fact label'; Facts = [ordered]@{ add = @('worker:pc-claude'); needsOwner = $false; reason = 'r' } }
        @{ What = 'a label in other case'; Facts = [ordered]@{ add = @('Scope:one-job'); needsOwner = $false; reason = 'r' } }
        @{ What = 'two labels of one kind'; Facts = [ordered]@{ add = @('scope:one-job', 'scope:feature'); needsOwner = $false; reason = 'r' } }
        # SF-INTAKE-READY-1: ready is a plain true, alone.
        @{ What = 'ready with a label to add'; Facts = [ordered]@{ add = @('scope:one-job'); needsOwner = $false; reason = 'r'; ready = $true } }
        @{ What = 'ready with the owner needed'; Facts = [ordered]@{ add = @(); needsOwner = $true; reason = 'r'; ready = $true } }
        @{ What = 'ready with a question to the decider'; Facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'r'; ready = $true; ask = [ordered]@{ do = 'wait'; question = $null; branch = 'trunk' } } }
        @{ What = 'ready that is a word'; Facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'r'; ready = 'true' } }
        @{ What = 'ready that is false'; Facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'r'; ready = $false } }
        @{ What = 'an add that is not a list'; Facts = [ordered]@{ add = 'scope:one-job'; needsOwner = $false; reason = 'r' } }
    ) {
        $job = if ($Facts -eq 'missing') { New-SfJob @{ labels = @('factory:to-sort') } } else { New-SfSortJob $Facts }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator did not read the job facts.'
        @((Get-SfDo $out 'labels') | ForEach-Object { @($_.add) } | Where-Object { $_ -ne 'factory:needs-owner' }).Count | Should -Be 0
    }

    # SF-INTAKE-READY-1 (design section 4, The intake answer).
    It 'ready: one label action from To sort to Ready, then the status at Ready with no owner wait; no worker starts; paused <Paused>' -ForEach @(@{ Paused = $false }, @{ Paused = $true }) {
        $facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The words.'; ready = $true }
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
        $doc.issue = 7; $doc.item = 'SF-DEMO-1'; $doc.state = 'to-sort'; $doc.round = 1; $doc.workType = $null; $doc.needsOwner = $true; $doc.failedReadRuns = 2; $doc.reason = 'x'
        $out = Get-SfStep (New-SfSortJob $facts -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple', 'risk:risky') -Change @{ statusComment = (Write-SfBody $doc); paused = $Paused })
        $out.Step | Should -BeExactly 'move-to-ready'
        $out.Wait | Should -BeFalse
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
        $l = (Get-SfDo $out 'labels')[0]
        @($l.add) | Should -Be @('factory:ready')
        @($l.remove) | Should -Be @('factory:to-sort')
        $out.Status.state | Should -BeExactly 'ready'
        $out.Status.round | Should -Be 1
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.failedReadRuns | Should -Be 0
        $out.Status.security.needed | Should -BeTrue
        $out.Status.reason | Should -BeExactly 'The words.'
    }

    It 'ready does not move the job with <What>' -ForEach @(
        @{ What = 'the owner flag'; Labels = @('factory:to-sort', 'factory:needs-owner'); Change = @{} }
        @{ What = 'a failed read'; Labels = @('factory:to-sort'); Change = @{ failedReads = @('the item file') } }
        @{ What = 'a part that is Not known'; Labels = @('factory:to-sort'); Change = @{ readErrors = @('the start records') } }
        @{ What = 'the lock not held'; Labels = @('factory:to-sort'); Change = @{ lock = 'not-held' } }
        @{ What = 'the state Stopped'; Labels = @('factory:stopped'); Change = @{} }
        @{ What = 'two state labels'; Labels = @('factory:to-sort', 'factory:stopped'); Change = @{} }
    ) {
        # SF-DONE-MEANS-INTAKE-1: the sentences are stored, so only the case
        # stops the move.
        $Change = $Change.Clone()
        $Change['statusComment'] = New-SfSortStatus $script:doneWritten
        $out = Get-SfStep (New-SfSortJob ([ordered]@{ add = @(); needsOwner = $false; reason = 'The words.'; ready = $true }) -Labels $Labels -Change $Change)
        $out.Step | Should -Not -BeExactly 'move-to-ready'
        @((Get-SfDo $out 'labels') | ForEach-Object { @($_.add) + @($_.remove) } | Where-Object { $_ -cin 'factory:ready', 'factory:to-sort' }).Count | Should -Be 0
    }

    # SF-DONE-MEANS-INTAKE-1 (design section 4, What "done" means, The step at intake).
    Context 'what "done" means is stored before Ready (SF-DONE-MEANS-INTAKE-1)' {
        It 'ready does not move the job while the status comment holds <What>' -ForEach @(
            @{ What = 'no status comment'; Body = { $null } }
            @{ What = 'the answer none'; Body = { New-SfSortStatus ([ordered]@{ answer = 'none'; sentences = @() }) } }
            @{ What = 'the answer not sure'; Body = { New-SfSortStatus ([ordered]@{ answer = 'not-sure'; sentences = @() }) } }
        ) {
            $facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The words.'; ready = $true }
            $body = & $Body
            $out = Get-SfStep (New-SfSortJob $facts -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple') -Change @{ statusComment = $body })
            $out.Step | Should -BeExactly 'wait-for-owner'
            $out.Reason | Should -BeExactly 'Not known: the coordinator did not read the job facts.'
            # A feature has no builder, so it needs no sentences.
            (Get-SfStep (New-SfSortJob $facts -Labels @('factory:to-sort', 'scope:feature') -Change @{ statusComment = $body })).Step | Should -BeExactly 'move-to-ready'
        }

        It 'only the sentences to store: one status write at To sort, and no label' {
            $facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The words.'; doneMeans = [ordered]@{ answer = 'written'; sentences = $script:doneWritten.sentences } }
            $out = Get-SfStep (New-SfSortJob $facts -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple'))
            $out.Step | Should -BeExactly 'store-done-means'
            $out.Wait | Should -BeFalse
            Get-SfDoOrder $out | Should -BeExactly 'write-status'
            $out.Status.state | Should -BeExactly 'to-sort'
            $out.Status.doneMeans.answer | Should -BeExactly 'written'
            @($out.Status.doneMeans.sentences) | Should -BeExactly $script:doneWritten.sentences
        }

        # The merge with SF-READ-WAIT-TIME-1: the read wait comes first.
        It 'the sentences are not stored while a read fails, and are stored after the read wait ends (mark there: <Mark>)' -ForEach @(@{ Mark = $false }, @{ Mark = $true }) {
            $facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The words.'; doneMeans = [ordered]@{ answer = 'written'; sentences = $script:doneWritten.sentences } }
            $labels = @('factory:to-sort', 'scope:one-job', 'complexity:simple')
            $doc = (Read-SfBody (New-SfSortStatus ([ordered]@{ answer = 'none'; sentences = @() }))).Status
            if ($Mark) { $doc.failedReadRuns = 3; $doc.failedReadSince = '2026-12-24T09:30:00Z'; $doc.readWaitAt = '2026-12-24T11:30:00Z' }
            $fails = Get-SfStep (New-SfSortJob $facts -Labels $labels -Change @{ statusComment = (Write-SfBody $doc); failedReads = @('the branch') })
            $fails.Step | Should -BeExactly 'read-wait'
            Get-SfDoOrder $fails | Should -BeExactly 'write-status'
            $fails.Status.doneMeans.answer | Should -BeExactly 'none'
            $body = Write-SfBody $fails.Status
            if ($Mark) {
                $end = Get-SfStep (New-SfSortJob $facts -Labels $labels -Change @{ statusComment = $body })
                $end.Step | Should -BeExactly 'end-read-wait'
                $end.Status.doneMeans.answer | Should -BeExactly 'none'
                $body = Write-SfBody $end.Status
            }
            $out = Get-SfStep (New-SfSortJob $facts -Labels $labels -Change @{ statusComment = $body })
            $out.Step | Should -BeExactly 'store-done-means'
            @($out.Status.doneMeans.sentences) | Should -BeExactly $script:doneWritten.sentences
            $out.Status.failedReadRuns | Should -Be 0
            $out.Status.failedReadSince | Should -BeNullOrEmpty
            $out.Status.readWaitAt | Should -BeNullOrEmpty
            { Write-SfBody $out.Status } | Should -Not -Throw
        }

        It 'facts to add with the sentences: the labels, then one status with the sentences' {
            $facts = [ordered]@{ add = @('scope:one-job', 'risk:risky'); needsOwner = $false; reason = 'The words.'; doneMeans = [ordered]@{ answer = 'written'; sentences = $script:doneWritten.sentences } }
            $out = Get-SfStep (New-SfSortJob $facts)
            Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
            @($out.Status.doneMeans.sentences) | Should -BeExactly $script:doneWritten.sentences
            $out.Status.security.needed | Should -BeTrue
        }

        It 'a wait for the owner with the answer not sure: the flag, then one status with the answer and the whole reason' {
            $facts = [ordered]@{ add = @('scope:one-job'); needsOwner = $true; reason = 'The whole reason.'; doneMeans = [ordered]@{ answer = 'not sure'; sentences = @('A test proves the count.') } }
            $out = Get-SfStep (New-SfSortJob $facts)
            Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
            $out.Status.doneMeans.answer | Should -BeExactly 'not-sure'
            @($out.Status.doneMeans.sentences) | Should -BeExactly @('A test proves the count.')
            $out.Status.reason | Should -BeExactly 'The whole reason.'
            $out.Status.needsOwner | Should -BeTrue
        }

        It 'an answer is stored already (<Stored>): the first answer stays' -ForEach @(@{ Stored = 'written' }, @{ Stored = 'not-sure' }) {
            $first = [ordered]@{ answer = $Stored; sentences = @('The first sentence.', 'The second sentence.') }
            $facts = [ordered]@{ add = @('scope:one-job'); needsOwner = $true; reason = 'The words.'; doneMeans = [ordered]@{ answer = 'written'; sentences = $script:doneWritten.sentences } }
            $out = Get-SfStep (New-SfSortJob $facts -Change @{ statusComment = (New-SfSortStatus $first) })
            $out.Status.doneMeans.answer | Should -BeExactly $Stored
            @($out.Status.doneMeans.sentences) | Should -BeExactly $first.sentences
        }

        It 'a facts document the step does not read (<What>) is Not known, and nothing is stored' -ForEach @(
            @{ What = 'not sure with no wait for the owner'; Done = [ordered]@{ answer = 'not sure'; sentences = @() }; More = @{} }
            @{ What = 'written with a bad sentence and no wait'; Done = [ordered]@{ answer = 'written'; sentences = @('One sentence.', 'Tell @contoso.') }; More = @{} }
            @{ What = 'another word'; Done = [ordered]@{ answer = 'maybe'; sentences = @() }; More = @{ needsOwner = $true } }
            @{ What = 'no object'; Done = 'written'; More = @{} }
            @{ What = 'the sentences beside a question to the decider'; Done = [ordered]@{ answer = 'written'; sentences = @('One sentence.', 'Two sentences.') }; More = @{ ask = [ordered]@{ do = 'ask'; question = $null; branch = 'main' } } }
            @{ What = 'the sentences beside ready'; Done = [ordered]@{ answer = 'written'; sentences = @('One sentence.', 'Two sentences.') }; More = @{ ready = $true } }
        ) {
            $facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The words.'; doneMeans = $Done }
            foreach ($k in $More.Keys) { $facts[$k] = $More[$k] }
            $out = Get-SfStep (New-SfSortJob $facts -Labels @('factory:to-sort', 'scope:feature'))
            $out.Step | Should -BeExactly 'wait-for-owner'
            $out.Reason | Should -BeExactly 'Not known: the coordinator did not read the job facts.'
            $out.Status.doneMeans.answer | Should -BeExactly 'none'
        }
    }

    Context 'kill and resume (hard rule 3), with the real writer' {
        BeforeAll {
            function Invoke-SfFactsLife {
                <#
                    Runs a job at To sort as the coordinator does: each run
                    gives the step table the facts of Get-SfJobFactsWrite on
                    the labels as they are, and does the actions in order. The
                    action numbered -KillAt (over the whole life) is not done,
                    and that run stops. Ends when a run has no action, or when
                    the job is at Ready; at most 6 runs, then it throws.
                #>
                param([int]$KillAt = 0, [AllowNull()][object]$Answer, [string]$Paths = '.github/workflows/ci.yml')
                $world = @{ labels = [System.Collections.Generic.List[string]]::new(); statusComment = $null; actions = 0; writes = 0 }
                $world.labels.Add('factory:to-sort')
                $itemFile = @{ path = 'docs/backlog/sf-demo-1-a-demo-item.md'; found = $true; text = "# SF-DEMO-1: x`n`n> **Paths** | $Paths |`n> **Needs** | none |`n" }
                $settings = InModuleScope SoftwareFactory -Parameters @{ t = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) } { param($t) Read-SfTargetSettings -Json $t }
                $killed = $false
                for ($run = 0; $run -lt 6; $run++) {
                    if (-not $world.labels.Contains('factory:to-sort')) { return $world }
                    $issue = @{ number = 7; title = 'SF-DEMO-1: a demo item'; body = 'The item file is docs/backlog/sf-demo-1-a-demo-item.md.'; labels = @($world.labels | ForEach-Object { @{ name = $_ } }) }
                    $stored = if ($world.statusComment) { (Read-SfBody $world.statusComment).Status.doneMeans } else { $null }
                    $facts = InModuleScope SoftwareFactory -Parameters @{ i = $issue; f = $itemFile; s = $settings; a = $Answer; d = $stored } { param($i, $f, $s, $a, $d) Get-SfJobFactsWrite -Issue $i -ItemFile $f -Settings $s -Answer $a -StoredDoneMeans $d }
                    $out = Get-SfStep (New-SfJob @{ labels = @($world.labels); statusComment = $world.statusComment; facts = $facts })
                    if (-not @($out.Actions).Count) { $world['last'] = $out; return $world }
                    foreach ($a in @($out.Actions)) {
                        $world.actions++
                        if (-not $killed -and $world.actions -eq $KillAt) { $killed = $true; break }
                        switch ($a.do) {
                            'labels' { foreach ($n in @($a.add)) { if (-not $world.labels.Contains($n)) { $world.labels.Add($n) } }; foreach ($n in @($a.remove)) { $null = $world.labels.Remove($n) } }
                            'write-status' { $world.statusComment = Write-SfBody $a.status; $world.writes++ }
                            default { throw "the job at To sort must not $($a.do)" }
                        }
                    }
                }
                throw "the job did not settle after the stop at action $KillAt"
            }
            $answer = '{"schemaVersion":3,"issue":7,"item":"SF-DEMO-1","intake":{"answer":"eligible","reason":"r"},"scope":{"answer":"one-job","reason":"r"},"complexity":{"answer":"complex","reason":"r"},"risk":{"answer":"normal","reason":"r"},"doneMeans":{"answer":"written","sentences":["The page shows the count of open job tickets.","A test proves the count."],"reason":"r"}}'
            $script:factsAnswer = $answer
            $script:intakeUnknown = 'Intake: Not known. The decider gave no answer. To build the job, the owner writes the scope and complexity labels that the job still needs. Then the owner changes its state label to Ready, and removes the label that makes the job wait. To stop the job, the owner closes the job ticket.'
            $script:factsClean = Invoke-SfFactsLife -Answer $answer
            $script:factsOwnerClean = Invoke-SfFactsLife -Answer $null
        }

        # Changed on purpose by SF-INTAKE-READY-1: the job goes on to Ready.
        It 'the clean life with an answer: the facts, the status, the move to Ready, the status' {
            $w = $script:factsClean
            $w.actions | Should -Be 4
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly 'complexity:complex,factory:ready,risk:risky,scope:one-job'
            $st = (Read-SfBody $w.statusComment).Status
            $st.state | Should -BeExactly 'ready'
            $st.reason | Should -BeExactly 'The decider says that the factory can do the job. The job facts are known. The job is at Ready.'
        }

        It 'a life with an answer, stopped before action <K>, ends with the same labels and one label of each kind' -ForEach @(@{ K = 1 }, @{ K = 2 }, @{ K = 3 }, @{ K = 4 }) {
            $w = Invoke-SfFactsLife -KillAt $K -Answer $script:factsAnswer
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly (@($script:factsClean.labels | Sort-Object) -join ',')
            # A stop before the last status write: the job is at Ready, and
            # the next step at Ready writes the status (Coordinator.Tests.ps1).
            if ($K -lt 4) { $w.statusComment | Should -BeExactly $script:factsClean.statusComment }
        }

        # SF-INTAKE-OWNER-REASON-1: the labels of the first call must not hide
        # the doubt from the next run. The rules say normal here.
        It 'the decider is not sure of the risk: a life stopped before action <K> ends with the flag and the reason that names the risk' -ForEach @(@{ K = 0 }, @{ K = 1 }, @{ K = 2 }) {
            $w = Invoke-SfFactsLife -KillAt $K -Paths 'none' -Answer $script:factsAnswer.Replace('"risk":{"answer":"normal"', '"risk":{"answer":"not-sure"')
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly 'complexity:complex,factory:needs-owner,factory:to-sort,scope:one-job'
            $st = (Read-SfBody $w.statusComment).Status
            $st.needsOwner | Should -BeTrue
            $st.reason | Should -BeLike 'Risk: Not known. The decider is not sure.*'
        }

        It 'the clean life with no answer: the owner flag and risk:risky in one call, then the status; then nothing moves' {
            $w = $script:factsOwnerClean
            $w.actions | Should -Be 2
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly 'factory:needs-owner,factory:to-sort,risk:risky'
            $st = (Read-SfBody $w.statusComment).Status
            $st.needsOwner | Should -BeTrue
            $st.reason | Should -BeExactly ('Scope: Not known. The decider gave no answer. Complexity: Not known. The decider gave no answer. The coordinator wrote the other job facts. ' + $script:intakeUnknown)
        }

        It 'a life with no answer, stopped before action <K>, ends with the flag and the same labels' -ForEach @(@{ K = 1 }, @{ K = 2 }) {
            $w = Invoke-SfFactsLife -KillAt $K -Answer $null
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly (@($script:factsOwnerClean.labels | Sort-Object) -join ',')
            $st = (Read-SfBody $w.statusComment).Status
            $st.needsOwner | Should -BeTrue
            if ($K -eq 2) {
                # A stop after the label call and before the status write: the
                # next run sees the flag, works out the step without it, and
                # writes the reason of that owner wait. risk:risky is on the
                # job ticket by then, so the reason no longer says it wrote it.
                $st.reason | Should -BeExactly ('Scope: Not known. The decider gave no answer. Complexity: Not known. The decider gave no answer. ' + $script:intakeUnknown)
            }
            else { $st.reason | Should -BeExactly (Read-SfBody $script:factsOwnerClean.statusComment).Status.reason }
        }
    }
}

Describe 'the step table: unknown is its own answer' {

    It 'something could not be read: Not known, waits for the owner, starts nothing' {
        $out = Get-SfStep (New-SfJob @{ readErrors = @('the CI result runs') })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -Be 'Not known: the coordinator could not read the CI result runs.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        $out.Status.needsOwner | Should -BeTrue
        $out.Status.state | Should -Be 'ready' -Because 'the state does not move'
    }

    It 'a field of the job state is missing (<Key>): Not known, starts nothing' -ForEach @(
        @{ Key = 'workers' }, @{ Key = 'ciRuns' }, @{ Key = 'verdicts' }, @{ Key = 'guardDecision' }, @{ Key = 'labels' }, @{ Key = 'mergeCall' }
    ) {
        $job = New-SfJob
        $job.Remove($Key)
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeLike 'Not known:*'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        (Get-SfDo $out 'write-status').Count | Should -Be 0
    }

    It 'a worker state outside the fixed set: Not known, starts nothing' {
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'maybe')) })
        $out.Reason | Should -BeLike 'Not known:*'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'a status comment that cannot be read: Not known, and it is not written over' {
        $out = Get-SfStep (New-SfJob @{ statusComment = 'State: Ready. No block here.' })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Reason | Should -BeLike 'Not known:*'
        (Get-SfDo $out 'write-status').Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'a status comment of an unknown schema version: Not known, not written over' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
        $body = Write-SfBody $doc
        # Version 6 is the version this factory writes (SF-READY-TO-MERGE-1),
        # so the unknown version is 7.
        $body2 = $body -replace '"schemaVersion": 6', '"schemaVersion": 7'
        $body2 | Should -Not -Be $body
        $out = Get-SfStep (New-SfJob @{ statusComment = $body2 })
        $out.Reason | Should -BeLike 'Not known:*schema version 7*'
        (Get-SfDo $out 'write-status').Count | Should -Be 0
    }

    It '<What>: Not known, no status written' -ForEach @(
        @{ What = 'no state label';     Labels = @('worker:pc-claude'); Want = 'Not known: the job ticket has no state label.' }
        @{ What = 'two state labels';   Labels = @('factory:ready', 'factory:building', 'worker:pc-claude'); Want = 'Not known: the job ticket has more than one state label.' }
        @{ What = 'an unknown state label'; Labels = @('factory:flying', 'worker:pc-claude'); Want = 'Not known: the job ticket has a state label that the step table does not know.' }
        @{ What = 'no round label after Ready'; Labels = @('factory:review', 'worker:pc-claude'); Want = 'Not known: the job ticket has no round label.' }
        @{ What = 'round 4';            Labels = @('factory:review', 'worker:pc-claude', 'round:4'); Want = 'Not known: the round label is not round 1, 2 or 3.' }
        @{ What = 'two round labels';   Labels = @('factory:review', 'worker:pc-claude', 'round:1', 'round:2'); Want = 'Not known: the job ticket has more than one round label.' }
        @{ What = 'two work type labels'; Labels = @('factory:ready', 'worker:pc-claude', 'worker:cloud'); Want = 'Not known: the job ticket has more than one work type label.' }
    ) {
        $out = Get-SfStep (New-SfJob @{ labels = $Labels; branch = @{ head = $script:A } })
        $out.Step | Should -Be 'wait-for-owner'
        # The exact reason: the status write's own catch also gives a Not known.
        $out.Reason | Should -Be $Want
        (Get-SfDo $out 'write-status').Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    # A run that stopped after the needs-owner label and before the status
    # write left a status that does not show the wait (review finding). The
    # next run writes that status, and nothing else.
    It 'the job waits for the owner and its status does not show it: writes the status with the reason, and nothing else' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:3'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)); workers = @((New-SfWorker -Kind 'reviewer' -Round 3 -StartCommit $script:B)) }
        $before = Get-SfStep $job
        $job.statusComment = Write-SfBody (Get-SfStep (New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:3'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -Round 3 -StartCommit $script:B -State 'running')) })).Status
        $job.labels = @($job.labels) + 'factory:needs-owner'
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.NeedsOwner | Should -BeTrue
        Get-SfDoOrder $out | Should -Be 'write-status'
        $out.Status.needsOwner | Should -BeTrue
        $out.Reason | Should -Be $before.Reason
        (Write-SfBody $out.Status) | Should -BeExactly (Write-SfBody $before.Status) -Because 'the same status as the run that did not stop'
    }

    It 'the job waits for the owner and its status shows it: no action at all' {
        $job = New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude'); readErrors = @('the CI result runs') }
        $job.statusComment = Write-SfBody (Get-SfStep $job).Status
        $job.labels = @($job.labels) + 'factory:needs-owner'
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        @($out.Actions).Count | Should -Be 0
    }

    # SF-OWNER-WAIT-REASON-1, review round 1: while the builder runs, a later
    # run can still find the reason of a wait that a stopped run did not
    # write. So the status says the true sentence, and needsOwner stays false
    # until the answer no longer changes by itself.
    It 'the owner set the label by hand while a worker runs: one status write, then nothing until the job changes' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'factory:needs-owner'); workers = @((New-SfWorker -State 'running')) }
        $out = Get-SfStep $job
        Get-SfDoOrder $out | Should -Be 'write-status'
        $out.NeedsOwner | Should -BeTrue
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.state | Should -Be 'building'
        $out.Reason | Should -Be 'The job waits for the owner.'
        $out.Status.reason | Should -Be 'The job waits for the owner.'
        $job.statusComment = Write-SfBody $out.Status
        @((Get-SfStep $job).Actions).Count | Should -Be 0
        # The builder stopped with an error: the reason is known now.
        $job.workers = @((New-SfWorker -State 'failed'))
        $out = Get-SfStep $job
        $out.Status.needsOwner | Should -BeTrue
        $out.Reason | Should -Be 'The builder stopped with an error.'
        Get-SfDoOrder $out | Should -Be 'write-status'
    }

    # A status that shows the wait keeps the reason the owner was asked for,
    # even when that cause is gone on a later run (second review finding).
    It 'a read error asked the owner, and on the next run the read works: nothing is written, the reason stays' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'running')); readErrors = @('the CI result runs') }
        $first = Get-SfStep $job
        foreach ($a in $first.Actions) { if ($a.do -eq 'write-status') { $job.statusComment = Write-SfBody $a.status } }
        $job.labels = @($job.labels) + 'factory:needs-owner'
        $job.readErrors = @()
        $out = Get-SfStep $job
        @($out.Actions).Count | Should -Be 0
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -Be 'Not known: the coordinator could not read the CI result runs.'
        (Read-SfBody $job.statusComment).Status.reason | Should -Be $out.Reason
    }

    It 'a guard refusal with a Not known check asked the owner, and the next run has no guard answer: nothing is written, the reason stays' {
        $refuse = (Get-SfGuardFile 'refuse') | ConvertFrom-Json -AsHashtable
        $refuse.headCommit = $script:C
        $job = New-SfCiJob @{ guardDecision = $refuse }
        $first = Get-SfStep $job
        $first.Step | Should -Be 'wait-for-owner'
        foreach ($a in $first.Actions) { if ($a.do -eq 'write-status') { $job.statusComment = Write-SfBody $a.status } }
        $job.labels = @($job.labels) + 'factory:needs-owner'
        $job.guardDecision = $null
        $out = Get-SfStep $job
        @($out.Actions).Count | Should -Be 0
        $out.Reason | Should -Be $first.Reason
        (Read-SfBody $job.statusComment).Status.reason | Should -BeLike 'The guard refused the merge.*'
    }

    It 'the owner flag is not a second state label' {
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'factory:needs-owner'); workers = @((New-SfWorker -State 'running')) })
        $out.Reason | Should -Not -BeLike 'Not known*'
    }

    It 'the lock is <Lock>: no action at all' -ForEach @(
        @{ Lock = 'not-held'; Want = 'Another coordinator run holds the lock for this job.' }
        @{ Lock = 'not-known'; Want = 'Not known: the coordinator could not read the lock for this job.' }
        @{ Lock = 'yes'; Want = 'Not known: the coordinator could not read the lock for this job.' }
    ) {
        $out = Get-SfStep (New-SfJob @{ lock = $Lock })
        $out.Step | Should -Be 'wait'
        @($out.Actions).Count | Should -Be 0
        $out.Reason | Should -Be $Want
    }

    It 'the job is <State>: waits, moves nothing' -ForEach @(
        # Changed on purpose by SF-ROUTE-INPUTS-1: at To sort the step table
        # writes the job facts. With every fact on the job ticket it waits.
        @{ State = 'to-sort'; Want = 'The decider runs. The job waits for its answer.' }
        @{ State = 'merged'; Want = 'The job is merged.' }
        @{ State = 'stopped'; Want = 'The job is stopped.' }
    ) {
        $facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The decider runs. The job waits for its answer.' }
        $out = Get-SfStep (New-SfJob @{ labels = @("factory:$State", 'worker:pc-claude', 'round:1'); facts = $facts })
        $out.Step | Should -Be 'wait'
        @($out.Actions).Count | Should -Be 0
        $out.Reason | Should -Be $Want
    }
}

Describe 'the step table: the coordinator''s stop reason (SF-COORDINATOR-1)' {

    It 'a stop reason makes the job wait for the owner with that reason, and nothing else moves' {
        $job = New-SfJob @{ stopReason = 'The coordinator could not change the labels. The step stopped.' }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly 'The coordinator could not change the labels. The step stopped.'
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        $out.Status.reason | Should -BeExactly 'The coordinator could not change the labels. The step stopped.'
    }

    It 'a stop reason writes the status again when the job already waits for the owner, so the owner reads this cause' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'factory:needs-owner') }
        $old = (Get-SfStep (New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); readErrors = @('the labels') })).Status
        $job.statusComment = Write-SfBody $old
        $job['stopReason'] = 'The coordinator stopped after 5 steps in one run. The step table did not give a wait.'
        $out = Get-SfStep $job
        (Get-SfDo $out 'write-status').Count | Should -Be 1
        (Get-SfDo $out 'write-status')[0].status.reason | Should -BeLike 'The coordinator stopped after 5 steps*'
    }

    It 'a run that does not hold the lock does nothing, even with a stop reason' {
        $out = Get-SfStep (New-SfJob @{ stopReason = 'x'; lock = 'not-held' })
        @($out.Actions).Count | Should -Be 0
    }

    It 'an empty stop reason changes nothing' {
        (Get-SfStep (New-SfJob @{ stopReason = '' })).Step | Should -Be 'start-builder'
    }
}

Describe 'the step table: a job ticket that names no backlog item (SF-STATUS-NO-ITEM-1)' {

    It 'at <State>: the comment first, then the needs-owner label, and no worker starts' -ForEach @(
        @{ State = 'to-sort' }, @{ State = 'ready' }, @{ State = 'building' }, @{ State = 'review' }, @{ State = 'ci' }
    ) {
        $out = Get-SfStep (New-SfJob @{ item = $null; noItemNote = 'missing'; labels = @("factory:$State", 'worker:pc-claude', 'round:1') })
        $out.Step | Should -Be 'wait-for-owner'
        $out.Wait | Should -BeTrue
        $out.Reason | Should -BeExactly 'Not known: the job ticket names no backlog item.'
        Get-SfDoOrder $out | Should -Be 'say-no-item,labels'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        $out.Status | Should -BeNullOrEmpty
    }

    It 'note <Note>, needs-owner label <Labeled>: the actions are "<Want>"' -ForEach @(
        @{ Note = 'posted'; Labeled = $false; Want = 'labels' }
        @{ Note = 'posted'; Labeled = $true; Want = '' }
        @{ Note = 'missing'; Labeled = $true; Want = 'say-no-item' }
        @{ Note = 'late'; Labeled = $false; Want = '' }
        @{ Note = 'late'; Labeled = $true; Want = '' }
        @{ Note = 'another word'; Labeled = $false; Want = '' }
    ) {
        $labels = @('factory:ready', 'worker:pc-claude') + @(if ($Labeled) { 'factory:needs-owner' })
        $out = Get-SfStep (New-SfJob @{ item = $null; noItemNote = $Note; labels = $labels })
        Get-SfDoOrder $out | Should -Be $Want
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -Be ($Labeled -or $Note -in 'posted', 'missing')
    }

    # Changed on purpose in review round 1: the stored reason came first, so a
    # job whose owner had solved it never gave the title as the reason.
    It 'the reason of a job that waits for the owner, one rule with the app: <name>' -ForEach @(
        ([System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' 'fixtures' 'job-ticket-titles.json'))) | ConvertFrom-Json -AsHashtable)['reasons']
    ) {
        # A case with no status key has a status comment that shows the wait.
        $words = [System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' 'fixtures' 'job-ticket-titles.json'))) | ConvertFrom-Json -AsHashtable
        $kind = [string]$_['status']
        $old = (Get-SfStep (New-SfJob @{ stopReason = $(if ($statusReason) { $statusReason } else { 'x' }) })).Status
        $old.state = $(if ($kind -cin 'merged', 'ci') { $kind } else { $state })
        if ($kind) { $old.needsOwner = [bool]$_['waits'] }
        if ($old.state -ceq 'merged') { $old.merge = @{ commit = ('3' * 40); reviewLink = 'https://github.com/contoso/target/issues/42#issuecomment-1003'; ciRunLink = 'https://github.com/contoso/target/actions/runs/9001' } }
        if ($statusReason) { $old.reason | Should -BeExactly $statusReason }
        $change = @{ labels = @("factory:$state", 'worker:pc-claude', 'round:1', 'factory:needs-owner'); statusComment = (Write-SfBody $old) }
        $change['item'] = InModuleScope SoftwareFactory -Parameters @{ t = $title } { param($t) Get-SfJobItemId -Title $t }
        if (-not $change['item']) { $change['noItemNote'] = 'posted' }
        if ($kind -ceq 'none') { $change['statusComment'] = $null }
        if ($kind -ceq 'not-known') { $change['statusComment'] = ([string]$change['statusComment']).Replace('"schemaVersion"', '"other"') }
        if ($state -ceq 'merged') {
            $change['pullRequest'] = @{ number = 11; state = 'merged'; head = $script:C; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' }
        }
        $out = Get-SfStep $(if ($state -ceq 'merged') { New-SfCiJob $change } else { New-SfJob $change })
        @($out.Actions).Count | Should -Be 0
        # The exact reason of a label set by hand is SF-MERGED-HAND-LABEL-1.
        if ($null -eq $reason) { $out.Reason | Should -Not -BeNullOrEmpty; $out.Reason | Should -Not -BeExactly $words.words }
        else { $out.Reason | Should -BeExactly $reason }
    }

    It 'a stop reason writes only the label: a comment that failed is not sent again in the run' {
        $out = Get-SfStep (New-SfJob @{ item = $null; noItemNote = 'missing'; stopReason = 'The step stopped.' })
        Get-SfDoOrder $out | Should -Be 'labels'
    }

    It 'a failed read of the branch does not hide the title, and a read wait mark in the status comment does not change (owner label on: <On>)' -ForEach @(@{ On = $false }, @{ On = $true }) {
        $doc = (Get-SfStep (New-SfJob)).Status
        $doc.failedReadRuns = 3; $doc.failedReadSince = '2026-12-24T09:30:00Z'; $doc.readWaitAt = '2026-12-24T11:30:00Z'
        $body = InModuleScope SoftwareFactory -Parameters @{ s = $doc } { param($s) ConvertTo-SfStatusComment -Status $s }
        foreach ($failed in @('the branch'), @()) {
            $out = Get-SfStep (New-SfJob @{ item = $null; noItemNote = 'missing'; failedReads = $failed; statusComment = $body; labels = @('factory:ready', 'worker:pc-claude') + @(if ($On) { 'factory:needs-owner' }) })
            Get-SfDoOrder $out | Should -Be $(if ($On) { 'say-no-item' } else { 'say-no-item,labels' })
            $out.Reason | Should -BeExactly 'Not known: the job ticket names no backlog item.'
        }
    }

    It 'a stop reason beside two round labels writes only the label: no status comment changes while the title has no item ID (SF-READ-WAIT-TIME-1)' {
        $body = (Get-SfStep (New-SfJob)).Status
        $body = InModuleScope SoftwareFactory -Parameters @{ s = $body } { param($s) ConvertTo-SfStatusComment -Status $s }
        $out = Get-SfStep (New-SfJob @{ item = $null; noItemNote = 'missing'; stopReason = 'The step stopped.'; statusComment = $body; labels = @('factory:building', 'worker:pc-claude', 'round:1', 'round:2') })
        Get-SfDoOrder $out | Should -Be 'labels'
        $out.Reason | Should -BeExactly 'The step stopped.'
    }

    It 'a run that does not hold the lock writes nothing' {
        @((Get-SfStep (New-SfJob @{ item = $null; noItemNote = 'missing'; lock = 'not-held' })).Actions).Count | Should -Be 0
    }

    It 'a merge that the status comment does not show yet gives the owner the reason too' {
        $out = Get-SfStep (New-SfCiJob @{
                item = $null; noItemNote = 'missing'; labels = @('factory:merged', 'worker:pc-claude', 'round:2')
                pullRequest = @{ number = 11; state = 'merged'; head = $script:C; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' }
            })
        Get-SfDoOrder $out | Should -Be 'say-no-item,labels'
    }

    It 'the item ID of a title, one rule with the app: <name>' -ForEach @(
        ([System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' 'fixtures' 'job-ticket-titles.json'))) | ConvertFrom-Json -AsHashtable)['cases']
    ) {
        $got = InModuleScope SoftwareFactory -Parameters @{ t = $title } { param($t) Get-SfJobItemId -Title $t }
        if ($null -eq $item) { $got | Should -BeNullOrEmpty } else { $got | Should -BeExactly $item }
        # The app reads the title as the snapshot gives it: the same answer.
        $shown = InModuleScope SoftwareFactory -Parameters @{ t = $title } { param($t) Get-SfJobItemId -Title (Get-SfAppShortText -Text $t -Max 300) }
        if ($null -eq $item) { $shown | Should -BeNullOrEmpty } else { $shown | Should -BeExactly $item }
    }
}

Describe 'the step table: the status write' {

    It 'a wait whose status is already written writes nothing' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'running')) }
        $first = Get-SfStep $job
        (Get-SfDo $first 'write-status').Count | Should -Be 1
        $job.statusComment = Write-SfBody (Get-SfDo $first 'write-status')[0].status
        @((Get-SfStep $job).Actions).Count | Should -Be 0
    }

    It 'a status comment with Windows line ends that holds the same document writes nothing' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'running')) }
        $first = Get-SfStep $job
        $job.statusComment = (Write-SfBody (Get-SfDo $first 'write-status')[0].status) -replace "`n", "`r`n"
        @((Get-SfStep $job).Actions).Count | Should -Be 0
    }

    It 'a footer after the end marker (Claude Code adds one to every routine comment) does not make a new write' {
        # Measured in the routine probes, 2026-11-29: a footer is added to
        # every comment. A compare of the whole body would write the status
        # again on every run.
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'running')) }
        $first = Get-SfStep $job
        $job.statusComment = (Write-SfBody (Get-SfDo $first 'write-status')[0].status) + "`n---`nA footer line.`n"
        @((Get-SfStep $job).Actions).Count | Should -Be 0
        (Read-SfBody $job.statusComment).Result | Should -Be 'ok'
    }

    It 'a changed status is written even when the old comment has a footer' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'running')) }
        $first = Get-SfStep $job
        $old = (Get-SfDo $first 'write-status')[0].status
        $old.reason = 'An older reason.'
        $job.statusComment = (Write-SfBody $old) + "`n---`nA footer line.`n"
        (Get-SfDo (Get-SfStep $job) 'write-status').Count | Should -Be 1
    }

    It 'the Merged state writes the merge record when the status comment still shows CI (a run stopped before the last write)' {
        $job = New-SfCiJob
        $job.pullRequest.state = 'merged'
        $job.labels = @('factory:merged', 'worker:pc-claude', 'round:2')
        $out = Get-SfStep $job
        $out.Step | Should -Be 'record-merge'
        Get-SfDoOrder $out | Should -Be 'write-status'
        $out.Status.merge.commit | Should -Be $script:C
        $job.statusComment = Write-SfBody $out.Status
        @((Get-SfStep $job).Actions).Count | Should -Be 0
    }

    It 'every status the step table writes is accepted by the writer (schema job-status)' {
        $jobs = @(
            (New-SfJob), (New-SfCiJob), (New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'allow' -Commit $script:C -Reasons @()) }),
            (New-SfJob @{ readErrors = @('the labels') })
        )
        foreach ($j in $jobs) {
            foreach ($a in (Get-SfDo (Get-SfStep $j) 'write-status')) { { Write-SfBody $a.status } | Should -Not -Throw }
        }
    }
}

Describe 'the step table: kill and resume (hard rule 3)' {

    BeforeAll {
        # A model of GitHub and the workers for one job, and of the coordinator's
        # step: it does the step table's actions in order. -KillAt N stops the
        # run before its Nth action (counted over the whole life of the job),
        # as a crash would. The next run reads the state fresh.
        function New-SfWorld {
            param([switch]$Risky, [ValidateSet('merge', 'owner')][string]$Script = 'merge')
            $labels = [System.Collections.Generic.List[string]]::new()
            foreach ($l in @('factory:ready', 'worker:pc-claude')) { $labels.Add($l) }
            if ($Risky) { $labels.Add('risk:guard') }
            @{
                labels = $labels; statusComment = $null; head = $null; pr = $null
                ciRuns = [System.Collections.Generic.List[object]]::new()
                verdicts = [System.Collections.Generic.List[object]]::new()
                workers = [System.Collections.Generic.List[object]]::new()
                guard = $null; starts = [System.Collections.Generic.List[string]]::new()
                merges = 0; commits = 0; reviews = 0; ciRounds = 0; actionCount = 0; writes = 0; script = $Script
            }
        }
        function Get-SfWorldJob {
            param($World, [string]$Lock = 'held', [string]$MergeCall = 'allowed')
            New-SfJob @{
                labels = @($World.labels); statusComment = $World.statusComment; branch = @{ head = $World.head }
                pullRequest = $(if ($World.pr) { @{ number = 11; state = $World.pr.state; head = $World.head; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' } } else { $null })
                ciRuns = @($World.ciRuns); verdicts = @($World.verdicts); workers = @($World.workers | ForEach-Object { @{} + $_ })
                guardDecision = $World.guard; lock = $Lock; mergeCall = $MergeCall
            }
        }
        function Invoke-SfWorldAction {
            param($World, $Action)
            switch ($Action.do) {
                'labels' { foreach ($r in @($Action.remove)) { [void]$World.labels.Remove($r) }; foreach ($a in @($Action.add)) { if (-not $World.labels.Contains($a)) { $World.labels.Add($a) } } }
                'start-worker' {
                    $World.starts.Add(('{0}/{1}/{2}/{3}' -f $Action.kind, $Action.round, $Action.startCommit, (@($Action.findings) -join '+')))
                    $World.workers.Add(@{ kind = $Action.kind; round = $Action.round; startCommit = $Action.startCommit; state = 'running' })
                }
                'open-pull-request' { $World.pr = @{ state = 'open' } }
                'ask-guard' { $World.guard = (New-SfGuard -Decision 'allow' -Commit $Action.commit -Reasons @()) }
                'merge' { if ($Action.commit -ne $World.head) { throw 'merge at a commit that is not the head' }; $World.merges++; $World.pr.state = 'merged' }
                'write-status' { $World.statusComment = Write-SfBody $Action.status; $World.writes++ }
                default { throw "unknown action $($Action.do)" }
            }
        }
        function Step-SfWorldEvent {
            <#
                What happens outside the coordinator while it waits: a worker
                finishes, CI ends. The script: review round 1 says fix; review
                round 2 says SHIP (and the security pass); the first CI fails,
                the builder fixes it, the second review says SHIP, CI passes.
                Returns $false when nothing is left to happen.
            #>
            param($World)
            $running = @($World.workers | Where-Object { $_.state -eq 'running' })
            if ($running.Count) {
                $w = $running[0]
                if ($w.kind -eq 'builder') {
                    $World.commits++
                    $World.head = ([string]$World.commits) * 40
                }
                else {
                    $World.reviews++
                    # The owner life: the reviewer says fix in every round.
                    $kindVerdict = if ($w.kind -eq 'reviewer') { if ($w.round -eq 1 -or $World.script -eq 'owner') { 'fix' } else { 'ship' } } else { 'pass' }
                    # A push CI result on the reviewed commit fails while the round 1
                    # review runs: the builder must get both findings (review finding).
                    if ($w.kind -eq 'reviewer' -and $w.round -eq 1) { $World.ciRuns.Add((New-SfRun -Commit $w.startCommit -RunEvent 'push' -Conclusion 'failure' -Id 300)) }
                    $World.verdicts.Add(@{ kind = $w.kind; verdict = $kindVerdict; commit = $w.startCommit; link = "$script:link$($World.reviews)"; source = "$($w.kind) worker"; trusted = $true })
                }
                $w.state = 'finished'
                return $true
            }
            if ($World.pr -and $World.pr.state -eq 'open' -and -not @($World.ciRuns | Where-Object { $_.commit -eq $World.head }).Count) {
                $World.ciRounds++
                $conclusion = if ($World.ciRounds -eq 1) { 'failure' } else { 'success' }
                $World.ciRuns.Add((New-SfRun -Commit $World.head -RunEvent 'push' -Id (100 + $World.ciRounds)))
                $World.ciRuns.Add((New-SfRun -Commit $World.head -RunEvent 'pull_request' -Conclusion $conclusion -Id (200 + $World.ciRounds)))
                return $true
            }
            $false
        }
        function Invoke-SfWorldLife {
            <# Runs the job to its end. Returns the world. #>
            param([int]$KillAt = 0, [switch]$Risky, [string]$Script = 'merge')
            $world = New-SfWorld -Risky:$Risky -Script $Script
            $killed = $false
            for ($i = 0; $i -lt 300; $i++) {
                $out = Get-SfStep (Get-SfWorldJob $world)
                if (@($out.Actions).Count) {
                    foreach ($a in $out.Actions) {
                        $world.actionCount++
                        if (-not $killed -and $world.actionCount -eq $KillAt) { $killed = $true; break }
                        Invoke-SfWorldAction $world $a
                    }
                    continue
                }
                if ($out.Step -ne 'wait' -or ($out.NeedsOwner -and $Script -ne 'owner')) { throw "the job stopped at $($out.Step): $($out.Reason)" }
                if (-not (Step-SfWorldEvent $world)) { $world['last'] = $out; return $world }
            }
            throw 'the job did not end in 300 runs'
        }
        $script:clean = Invoke-SfWorldLife -Risky
        $script:cleanActions = $script:clean.actionCount
        $script:cleanOwner = Invoke-SfWorldLife -Risky -Script 'owner'
    }

    It 'a run with no stop ends Merged, with one merge at the head and the expected workers' {
        $script:clean.labels | Should -Contain 'factory:merged'
        $script:clean.labels | Should -Not -Contain 'factory:needs-owner'
        $script:clean.merges | Should -Be 1
        # Round 1: builder, reviewer, security reviewer (fix). Round 2: builder,
        # reviewer, security reviewer (SHIP), CI fails, builder, reviewer,
        # security reviewer, CI passes.
        $script:clean.starts.Count | Should -Be 9
        @($script:clean.starts | Where-Object { $_ -like 'builder/*' }).Count | Should -Be 3
        (Read-SfBody $script:clean.statusComment).Status.state | Should -Be 'merged'
        $script:cleanActions | Should -BeGreaterThan 20
    }

    It 'a run stopped before any one action ends in the same state, with no worker started twice' {
        # Every action of the clean run is a stop point: before the label
        # write, after it, after the worker start, before the status write.
        $problems = [System.Collections.Generic.List[string]]::new()
        $tried = 0
        for ($k = 1; $k -le $script:cleanActions; $k++) {
            $tried++
            $w = Invoke-SfWorldLife -KillAt $k -Risky
            if ((@($w.labels | Sort-Object) -join ',') -ne (@($script:clean.labels | Sort-Object) -join ',')) { $problems.Add("stop $k : labels $(@($w.labels) -join ',')") }
            if ($w.merges -ne 1) { $problems.Add("stop $k : $($w.merges) merges") }
            if ((@($w.starts) -join ' ') -ne (@($script:clean.starts) -join ' ')) { $problems.Add("stop $k : starts $(@($w.starts) -join ' ')") }
            if ($w.statusComment -cne $script:clean.statusComment) {
                $got = (Read-SfBody $w.statusComment).Status | ConvertTo-Json -Depth 5 -Compress
                $problems.Add("stop $k : another status comment: $got")
            }
            if ($w.last.Step -ne 'wait') { $problems.Add("stop $k : ended at $($w.last.Step)") }
        }
        $tried | Should -Be $script:cleanActions
        $problems -join '; ' | Should -BeNullOrEmpty
    }

    It 'the clean life gives the round 2 builder both findings: the review and the CI result that failed during it' {
        $round2 = @($script:clean.starts | Where-Object { $_ -like 'builder/2/*' })[0]
        $round2 | Should -BeLike "*/${script:link}1+${script:runLink}300"
    }

    It 'a life where every review says fix ends at Waits for the owner after round 3, with a status that shows it' {
        $o = $script:cleanOwner
        $o.labels | Should -Contain 'factory:needs-owner'
        $o.labels | Should -Contain 'factory:review'
        $o.labels | Should -Contain 'round:3'
        $o.merges | Should -Be 0
        @($o.starts | Where-Object { $_ -like 'builder/*' }).Count | Should -Be 3 -Because 'round 4 never starts'
        $st = (Read-SfBody $o.statusComment).Status
        $st.needsOwner | Should -BeTrue
        $st.reason | Should -Be 'The review asked for changes in round 3 of 3. Round 4 does not start.'
    }

    It 'the owner life stopped before any one action ends in the same state, with the same worker inputs' {
        $problems = [System.Collections.Generic.List[string]]::new()
        $total = $script:cleanOwner.actionCount
        for ($k = 1; $k -le $total; $k++) {
            $w = Invoke-SfWorldLife -KillAt $k -Risky -Script 'owner'
            if ((@($w.labels | Sort-Object) -join ',') -ne (@($script:cleanOwner.labels | Sort-Object) -join ',')) { $problems.Add("stop $k : labels $(@($w.labels) -join ',')") }
            if ((@($w.starts) -join ' ') -ne (@($script:cleanOwner.starts) -join ' ')) { $problems.Add("stop $k : starts $(@($w.starts) -join ' ')") }
            if ($w.statusComment -cne $script:cleanOwner.statusComment) { $problems.Add("stop $k : another status comment: $((Read-SfBody $w.statusComment).Status.reason)") }
        }
        $total | Should -BeGreaterThan 15
        $problems -join '; ' | Should -BeNullOrEmpty
    }

    It 'a stop really stops the run: the run after it does the action that was cut' {
        # Proves the model: with a stop at the first action (the label write
        # of Ready), the world after that one run still says Ready.
        $world = New-SfWorld
        $out = Get-SfStep (Get-SfWorldJob $world)
        $out.Actions[0].do | Should -Be 'labels'
        $world.labels | Should -Contain 'factory:ready'
        Invoke-SfWorldAction $world $out.Actions[0]
        $again = Get-SfStep (Get-SfWorldJob $world)
        $again.Step | Should -Be 'start-builder'
        Get-SfDoOrder $again | Should -Be 'start-worker,write-status'
    }

    It 'a coordinator that may not make the merge call stops at CI after the allow; after the owner merges, the job moves to Merged' {
        $world = New-SfWorld
        $merged = $false
        for ($i = 0; $i -lt 300; $i++) {
            $out = Get-SfStep (Get-SfWorldJob $world -MergeCall 'not-allowed')
            if (@($out.Actions).Count) { foreach ($a in $out.Actions) { Invoke-SfWorldAction $world $a }; continue }
            if (Step-SfWorldEvent $world) { continue }
            if (-not $merged) {
                $world.labels | Should -Contain 'factory:ci'
                $world.merges | Should -Be 0 -Because 'this coordinator never makes the merge call'
                (Read-SfBody $world.statusComment).Status.reason | Should -BeLike 'The guard allowed the merge at commit*The job waits for the merge call.'
                $world.pr.state = 'merged'   # the owner presses merge at the commit the guard named
                $merged = $true
                continue
            }
            break
        }
        $merged | Should -BeTrue
        $world.labels | Should -Contain 'factory:merged'
        $world.labels | Should -Not -Contain 'factory:ci'
        (Read-SfBody $world.statusComment).Status.state | Should -Be 'merged'
    }

    It 'two coordinator runs at once: only the run that holds the lock acts' {
        $world = New-SfWorld
        $a = Get-SfStep (Get-SfWorldJob $world -Lock 'held')
        $b = Get-SfStep (Get-SfWorldJob $world -Lock 'not-held')
        foreach ($act in @($a.Actions) + @($b.Actions)) { Invoke-SfWorldAction $world $act }
        $world.starts.Count | Should -Be 1
        @($b.Actions).Count | Should -Be 0
    }

    It 'a life with the fact, stopped before any one action, ends as the life with no stop, with no extra status write' {
        # The kill-resume model of hard rule 3, with the model families of a
        # Claude builder and a Claude reviewer in every run.
        function Invoke-SfFamilyLife {
            param([int]$KillAt = 0, $Families)
            $world = New-SfWorld -Risky
            $killed = $false
            $reasons = [System.Collections.Generic.List[string]]::new()
            for ($i = 0; $i -lt 300; $i++) {
                $job = Get-SfWorldJob $world
                if ($null -ne $Families) { $job['modelFamilies'] = $Families }
                $out = Get-SfStep $job
                if (@($out.Actions).Count) {
                    foreach ($a in $out.Actions) {
                        $world.actionCount++
                        if (-not $killed -and $world.actionCount -eq $KillAt) { $killed = $true; break }
                        if ($a.do -eq 'write-status') { $reasons.Add([string]$a.status.state + ': ' + [string]$a.status.reason) }
                        Invoke-SfWorldAction $world $a
                    }
                    continue
                }
                if (-not (Step-SfWorldEvent $world)) { $world['reasons'] = $reasons; return $world }
            }
            throw 'the job did not end in 300 runs'
        }
        $families = [ordered]@{ builder = 'Claude'; reviewer = 'Claude' }
        $plain = Invoke-SfFamilyLife
        $clean = Invoke-SfFamilyLife -Families $families
        $clean.labels | Should -Contain 'factory:merged'
        $clean.writes | Should -Be $plain.writes -Because 'the fact adds no status write'
        @($clean.reasons | Where-Object { $_ -like 'review:*' -or $_ -like 'ci:*' } | Where-Object { $_ -notlike '*The builder and the reviewer are of one model family: Claude.' }).Count | Should -Be 0
        @($clean.reasons | Where-Object { $_ -like 'building:*' -or $_ -like 'merged:*' } | Where-Object { $_ -like '*model family*' }).Count | Should -Be 0
        $problems = [System.Collections.Generic.List[string]]::new()
        for ($k = 1; $k -le $clean.actionCount; $k++) {
            $w = Invoke-SfFamilyLife -KillAt $k -Families $families
            if ((@($w.labels | Sort-Object) -join ',') -ne (@($clean.labels | Sort-Object) -join ',')) { $problems.Add("stop $k : labels") }
            if ((@($w.starts) -join ' ') -ne (@($clean.starts) -join ' ')) { $problems.Add("stop $k : starts") }
            if ($w.statusComment -cne $clean.statusComment) { $problems.Add("stop $k : status") }
            if ($w.merges -ne 1) { $problems.Add("stop $k : $($w.merges) merges") }
        }
        $problems -join '; ' | Should -BeNullOrEmpty
    }
}

Describe 'step table: the labels, one rule with the app (SF-APP-1 review)' {

    BeforeAll {
        $script:labelCases = @(([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-labels.json')) | ConvertFrom-Json -AsHashtable)['cases'])
    }

    It 'reads the fixture' {
        $script:labelCases.Count | Should -BeGreaterThan 15
    }

    It 'Get-SfJobLabelState gives each fixture case its answer' {
        $checked = 0
        foreach ($case in $script:labelCases) {
            $got = InModuleScope SoftwareFactory -Parameters @{ l = $case['labels'] } { param($l) Get-SfJobLabelState -Labels $l }
            ($null -eq $got.Problem) | Should -Be $case['known'] -Because $case['name']
            $got.NeedsOwner | Should -Be $case['needsOwner'] -Because $case['name']
            if ($case['known']) {
                $got.State | Should -BeExactly $case['state'] -Because $case['name']
                $got.Round | Should -Be $case['round'] -Because $case['name']
            }
            $checked++
        }
        $checked | Should -Be $script:labelCases.Count
    }

    It 'Get-SfNextStep reads the labels through Get-SfJobLabelState' {
        # Two state labels, one of them unknown to the step table: the job
        # waits for the owner, as the fixture says.
        $job = New-SfJob
        $job.labels = @('factory:ready', 'factory:paused')
        $r = Get-SfStep $job
        $r.NeedsOwner | Should -BeTrue
        $r.Reason | Should -BeLike 'Not known: *more than one state label*'
    }
}

Describe 'the step table: the pause stops new workers (SF-PAUSE-WORKERS-1, design section 14.2)' {

    BeforeAll {
        $script:pausedWords = 'The factory is paused. The coordinator starts no worker.'
    }

    It 'with no pause, each case starts its worker (<Name>)' -ForEach @(
        @{ Name = 'Ready: the builder'; Step = 'start-builder'; Job = { New-SfJob } }
        @{ Name = 'Building: the reviewers'; Step = 'start-reviewers'; Job = { New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }; workers = @((New-SfWorker -StartCommit $script:A)) } } }
        @{ Name = 'Review: a reviewer'; Step = 'start-reviewers'; Job = { New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B)) } } }
        @{ Name = 'Review: back to the builder'; Step = 'back-to-builder'; Job = { New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)) } } }
        @{ Name = 'CI: back to the builder'; Step = 'back-to-builder'; Job = { New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -Conclusion 'failure')) } } }
    ) {
        # Proves each case below reaches a worker start: a pause test on a
        # step that starts nothing would prove nothing.
        $out = Get-SfStep (& $Job)
        $out.Step | Should -Be $Step
        (Get-SfDo $out 'start-worker').Count | Should -BeGreaterThan 0
    }

    It 'a pause set by an owner starts no worker, writes no label, and the job keeps its state (<Name>)' -ForEach @(
        @{ Name = 'Ready: the builder'; Job = { New-SfJob } }
        @{ Name = 'Building: the reviewers'; Job = { New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }; workers = @((New-SfWorker -StartCommit $script:A)) } } }
        @{ Name = 'Review: a reviewer'; Job = { New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B)) } } }
        @{ Name = 'Review: back to the builder'; Job = { New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)) } } }
        @{ Name = 'CI: back to the builder'; Job = { New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -Conclusion 'failure')) } } }
    ) {
        $job = & $Job
        $job.paused = $true
        $before = Get-SfJobLabelStateFromTest $job
        $out = Get-SfStep $job
        $out.Step | Should -Be 'wait'
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeExactly $script:pausedWords
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
        Get-SfDoOrder $out | Should -Be 'write-status'
        $out.Status.state | Should -Be $before.State
        $out.Status.round | Should -Be $before.Round
        $out.Status.reason | Should -BeExactly $script:pausedWords
        $out.Status.needsOwner | Should -BeFalse
    }

    It 'a pause that is Not known starts no worker, and the job waits for the owner (<Name>)' -ForEach @(
        @{ Name = 'Ready: the builder'; Job = { New-SfJob } }
        @{ Name = 'Review: back to the builder'; Job = { New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)) } } }
    ) {
        # Not known with no failed read: a label that an owner did not set
        # (through a GitHub App), or no control issue. Never read as false.
        $job = & $Job
        $job.paused = $null
        $out = Get-SfStep $job
        $out.NeedsOwner | Should -BeTrue
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
        (Get-SfDo $out 'labels')[0].add | Should -Be @('factory:needs-owner')
        $out.Reason | Should -BeLike 'Pause: Not known.*The coordinator starts no worker.'
        $out.Status.state | Should -Be (Get-SfJobLabelStateFromTest $job).State
    }

    It 'a pause value that is not true, false or null is Not known: no worker starts' {
        $job = New-SfJob
        $job.paused = 'no'
        $out = Get-SfStep $job
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.NeedsOwner | Should -BeTrue
    }

    It 'a job document with no pause is Not known: no worker starts' {
        $job = New-SfJob
        $job.Remove('paused')
        $out = Get-SfStep $job
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.Reason | Should -BeExactly 'Not known: the coordinator did not read every part of the job.'
    }

    It 'a step that starts no worker still moves while paused: Review to CI' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B)); pullRequest = @{ number = 11; state = 'open'; head = $script:B; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' } }
        $job.paused = $true
        $out = Get-SfStep $job
        $out.Step | Should -Be 'open-pull-request'
        (Get-SfDo $out 'labels')[0].add | Should -Contain 'factory:ci'
    }

    It 'a wait with no worker start is the same with the pause on: no builder room' {
        $job = New-SfJob @{ builderRoom = $false }
        $job.paused = $true
        (Get-SfStep $job).Reason | Should -BeExactly 'No builder of this work type has room.'
    }

    It 'the pause off: the builder starts' {
        $job = New-SfJob
        $job.paused = $false
        (Get-SfStep $job).Step | Should -Be 'start-builder'
    }
}

Describe 'the step table: a failed read waits for the next run (SF-READ-WAIT-1, design section 14.1)' {

    BeforeAll {
        # A status comment the step table wrote, with a count of failed reads.
        function New-SfCountedBody {
            # -Since: the first failed read, 2 hours and 30 minutes before the
            # time of the run (New-SfJob), so only the count can hold the job.
            param([int]$Count, [string[]]$Labels = @('factory:ready', 'worker:pc-claude'), [switch]$NeedsOwner, [AllowNull()][object]$Since = '2026-12-24T09:30:00Z', [AllowNull()][object]$Mark = $null, [string]$Reason)
            $doc = (Get-SfStep (New-SfJob @{ labels = $Labels; builderRoom = $false })).Status
            $doc.failedReadRuns = $Count
            $doc.needsOwner = [bool]$NeedsOwner
            $doc.failedReadSince = $(if ($Count) { $Since } else { $null })
            $doc.readWaitAt = $Mark
            if ($Reason) { $doc.reason = $Reason }
            Write-SfBody $doc
        }
        function Get-SfCount { param($Out) $Out.Status.failedReadRuns }
    }

    It 'one failed read: the job waits for the next run with no owner flag; the status comment is the one write, with the count 1' {
        $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch') })
        $out.Step | Should -Be 'read-wait'
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'write-status'
        Get-SfCount $out | Should -Be 1
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.state | Should -Be 'ready'
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not read the branch. The coordinator counts the time of the failed reads from 2026-12-24 12:00 UTC. Run 1 of 3 in a row has a failed read. The job waits for the next run.'
        # SF-READ-WAIT-TIME-1: the time of the first failed read, and no mark.
        $out.Status.failedReadSince | Should -BeExactly '2026-12-24T12:00:00Z'
        $out.Status.readWaitAt | Should -BeNullOrEmpty
    }

    It 'a second failed read in a row: count 2, still no owner flag' {
        $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = (New-SfCountedBody 1) })
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'write-status'
        Get-SfCount $out | Should -Be 2
        $out.Reason | Should -BeLike '*run 2 of 3*'
    }

    It 'a third failed read in a row, over 2 hours: the read wait mark goes on in the one status write, and the owner label is never set' {
        $out = Get-SfStep (New-SfJob @{ failedReads = @('the open job tickets', 'the branch'); statusComment = (New-SfCountedBody 2) })
        $out.Step | Should -Be 'read-wait'
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'write-status'
        Get-SfCount $out | Should -Be 3
        $out.Status.needsOwner | Should -BeFalse
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not read the open job tickets and the branch. The reads of this job failed in each run since 2026-12-24 09:30 UTC. The factory starts no worker and merges nothing for this job. When GitHub answers and all reads work, the job goes on by itself.'
        $out.Status.failedReadSince | Should -BeExactly '2026-12-24T09:30:00Z'
        $out.Status.readWaitAt | Should -BeExactly '2026-12-24T12:00:00Z'
    }

    It 'the read of who changed the labels can fail also when GitHub answers: past the limit, the reason gives the owner''s way out (section 4)' {
        $name = 'who changed the labels of the job ticket'
        # Changed on purpose (review of 46f07441): with this read failed, it is
        # Not known that the job goes on by itself, so the reason does not say it.
        $unread = [ordered]@{ ownerWait = $false; round = $null; workType = $null; known = $false }
        $out = Get-SfStep (New-SfJob @{ failedReads = @($name); statusComment = (New-SfCountedBody 2); labelRules = $unread })
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeLike "*could not read $name.*merges nothing for this job. If this read still fails when GitHub answers, do these steps on the GitHub page of the job ticket. Add the label `"Waits for the owner`". Remove each round label and each work type label. Add the correct ones. Then remove the label `"Waits for the owner`"."
        # Not before the limit, and not for another read.
        (Get-SfStep (New-SfJob @{ failedReads = @($name) })).Reason | Should -Not -BeLike '*do these steps*'
        (Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = (New-SfCountedBody 2) })).Reason | Should -Not -BeLike '*do these steps*'
    }

    It 'a good read after two failed reads starts the count again: the step writes 0 and moves the job' {
        $out = Get-SfStep (New-SfJob @{ statusComment = (New-SfCountedBody 2) })
        $out.Step | Should -Be 'start-builder'
        Get-SfCount $out | Should -Be 0
    }

    It 'a good read writes the count 0 even when the step''s words do not change' {
        $body = New-SfCountedBody 2
        $out = Get-SfStep (New-SfJob @{ builderRoom = $false; statusComment = $body })
        $out.Reason | Should -BeExactly 'No builder of this work type has room.'
        Get-SfDoOrder $out | Should -Be 'write-status'
        Get-SfCount $out | Should -Be 0
    }

    It 'a failed read is never a pass (hard rule 13): no worker starts and no label moves on it' {
        foreach ($name in 'the job ticket', 'the branch', 'the open job tickets', 'the pause on the control issue') {
            $out = Get-SfStep (New-SfJob @{ failedReads = @($name) })
            (Get-SfDo $out 'start-worker').Count | Should -Be 0 -Because $name
            (Get-SfDo $out 'labels').Count | Should -Be 0 -Because $name
            $out.Reason | Should -BeLike "*could not read $name.*" -Because $name
        }
    }

    It 'a failed read comes before the pause' {
        $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); paused = $true })
        $out.Step | Should -Be 'read-wait'
        $out.Reason | Should -BeLike '*the branch*'
    }

    It 'a part that cannot be read comes before a failed read: the job waits for the owner at once (review finding 1)' {
        # Two status comments (readErrors 'the status comment') and a failed
        # read: the coordinator cannot write the count to a status comment it
        # does not know, so a read wait would count nothing in every run and
        # never reach the owner. Design section 14.1: the owner at once.
        $out = Get-SfStep (New-SfJob @{ failedReads = @('the pause on the control issue'); readErrors = @('the status comment') })
        $out.Step | Should -Be 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        (Get-SfDo $out 'labels')[0].add | Should -Be @('factory:needs-owner')
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not read the status comment.'
        $other = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); readErrors = @('the CI result') })
        $other.Step | Should -Be 'wait-for-owner'
    }

    It 'a good read writes the count 0 at <State>, a state the step table does not move, and keeps the rest (review finding 2)' -ForEach @(
        @{ State = 'to-sort' }
        @{ State = 'stopped' }
        @{ State = 'merged' }
    ) {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $(if ($State -eq 'merged') { 'schemas/samples/job-status.merged.json' } else { 'schemas/samples/job-status.json' }))) | ConvertFrom-Json -AsHashtable
        $doc.issue = 7; $doc.item = 'SF-DEMO-1'; $doc.state = $State; $doc.round = 1; $doc.failedReadRuns = 2
        $body = Write-SfBody $doc
        $labels = @("factory:$State", 'worker:pc-claude')
        # SF-ROUTE-INPUTS-1: at To sort the step table reads the job facts; every fact is on the job ticket here.
        $done = [ordered]@{ add = @(); needsOwner = $false; reason = 'The decider runs. The job waits for its answer.' }
        $out = Get-SfStep (New-SfJob @{ labels = $labels; statusComment = $body; facts = $done; branch = @{ head = $(if ($State -eq 'merged') { $doc.merge.commit } else { $null }) } })
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -Be 'write-status'
        $w = (Get-SfDo $out 'write-status')[0].status
        $w.failedReadRuns | Should -Be 0
        $w.state | Should -Be $State
        # Changed on purpose (review of bda2da90): with a count, the old reason
        # is the one of a failed read, and all reads work now.
        $w.reason | Should -BeExactly $(switch ($State) { 'merged' { 'The job is merged.' } 'stopped' { 'The job is stopped.' } default { $done.reason } })
        ($w.merge | ConvertTo-Json -Compress) | Should -BeExactly ($doc.merge | ConvertTo-Json -Compress)
        { Write-SfBody $w } | Should -Not -Throw
        # With the count already 0, nothing is written.
        $doc.failedReadRuns = 0
        @((Get-SfStep (New-SfJob @{ labels = $labels; statusComment = (Write-SfBody $doc); facts = $done; branch = @{ head = $(if ($State -eq 'merged') { $doc.merge.commit } else { $null }) } })).Actions).Count | Should -Be 0
    }

    # Review of bda2da90: at Merged, and at Stopped with no item ID in the
    # title, a new status document is refused, so a stop wrote no status. The
    # one place left is a title with no item ID, where the title is the reason.
    It 'a stop at <State> (item ID in the title: <Titled>, the comment shows <Shown>, label on: <On>): <What>' -ForEach @(
        foreach ($s in 'to-sort', 'ready', 'building', 'review', 'ci', 'merged', 'stopped') {
            foreach ($t in $true, $false) {
                foreach ($shown in $(if ($s -ceq 'merged') { 'ci', 'merged' } else { $s })) {
                    foreach ($on in $false, $true) {
                        $none = (-not $t -and $s -cne 'stopped' -and $shown -cne 'merged')
                        @{ State = $s; Titled = $t; Shown = $shown; On = $on; None = $none; What = $(if ($none) { 'only the label' } else { 'the status gives the reason of the stop, with no count' }) }
                    }
                }
            }
        }
    ) {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $(if ($Shown -ceq 'merged') { 'schemas/samples/job-status.merged.json' } else { 'schemas/samples/job-status.json' }))) | ConvertFrom-Json -AsHashtable
        $doc.issue = 7; $doc.item = 'SF-DEMO-1'; $doc.state = $Shown; $doc.round = 1; $doc.needsOwner = $false
        $doc.failedReadRuns = 3; $doc.failedReadSince = '2026-12-24T09:30:00Z'; $doc.readWaitAt = '2026-12-24T11:30:00Z'
        # The merged sample has no sentences: the ones of the other sample.
        $doc.doneMeans = ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable).doneMeans
        $change = @{ labels = @("factory:$State", 'round:1', 'worker:pc-claude') + @(if ($On) { 'factory:needs-owner' }); statusComment = (Write-SfBody $doc) }
        if (-not $Titled) { $change.item = $null; $change.noItemNote = 'posted' }
        foreach ($cause in 'stop', 'part') {
            $out = Get-SfStep (New-SfJob ($change + $(if ($cause -ceq 'stop') { @{ stopReason = 'The step stopped.' } } else { @{ readErrors = @('the state of the workers') } })))
            if ($None) { @($out.Actions | Where-Object { $_['do'] -ceq 'write-status' }).Count | Should -Be 0; continue }
            $w = (Get-SfDo $out 'write-status')[0].status
            $w.reason | Should -BeExactly $(if ($cause -ceq 'stop') { 'The step stopped.' } else { 'Not known: the coordinator could not read the state of the workers.' })
            $out.Reason | Should -BeExactly $w.reason
            $w.needsOwner | Should -BeTrue
            $w.failedReadRuns | Should -Be 0
            $w.failedReadSince | Should -BeNullOrEmpty
            $w.readWaitAt | Should -BeNullOrEmpty
            $w.state | Should -BeExactly $Shown
            $w.item | Should -BeExactly 'SF-DEMO-1'
            ($w.merge | ConvertTo-Json -Compress) | Should -BeExactly ($doc.merge | ConvertTo-Json -Compress)
            # A title that was read and has no item ID drops the sentences
            # (design section 4; DoneMeans.Tests.ps1 holds the same rule).
            $doc.doneMeans.answer | Should -BeExactly 'written'
            $w.doneMeans.answer | Should -BeExactly $(if ($Titled) { 'written' } else { 'none' })
            { Write-SfBody $w } | Should -Not -Throw
        }
    }

    It 'a work type label that no status document can hold: the job waits for the owner, the status comment says it, and the count goes away' {
        $body = New-SfCountedBody 2 -Labels @('factory:building', 'round:1', 'worker:pc-claude')
        $job = New-SfJob @{ labels = @('factory:building', 'round:1', 'worker:PC Claude'); statusComment = $body; workers = @((New-SfWorker -State 'running')) }
        $out = Get-SfStep $job
        Get-SfDoOrder $out | Should -Be 'labels,write-status'
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Status.reason | Should -BeExactly 'Not known: the coordinator could not make a new status document from what it read of the job.'
        $out.Status.needsOwner | Should -BeTrue
        $out.Status.failedReadRuns | Should -Be 0
        $out.Status.workType | Should -BeExactly 'pc-claude'
        # With no status comment there is no document to keep.
        $job.statusComment = $null
        $none = Get-SfStep $job
        Get-SfDoOrder $none | Should -Be 'labels'
        $none.Reason | Should -BeExactly 'Not known: the coordinator could not write the status comment.'
    }

    It 'a step that starts a worker, and a status document that is refused: no worker starts, with or without a status comment' {
        $good = New-SfJob @{ statusComment = (New-SfCountedBody 0 -Labels @('factory:ready', 'worker:pc-claude')) }
        Get-SfDoOrder (Get-SfStep $good) | Should -Match 'start-worker'
        $good.labels = @('factory:ready', 'worker:PC Claude')
        Get-SfDoOrder (Get-SfStep $good) | Should -Be 'labels,write-status'
        @((Get-SfDo (Get-SfStep $good) 'labels')[0].add) | Should -Be @('factory:needs-owner')
        $good.statusComment = $null
        Get-SfDoOrder (Get-SfStep $good) | Should -Be 'labels'
    }

    It 'a stop at Merged with a reason that no status document can hold: the job still gets the label' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.merged.json')) | ConvertFrom-Json -AsHashtable
        $doc.issue = 7; $doc.item = 'SF-DEMO-1'; $doc.round = 1
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:merged', 'worker:pc-claude'); statusComment = (Write-SfBody $doc); stopReason = ('x' * 1001) })
        Get-SfDoOrder $out | Should -Be 'labels'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not write the status comment.'
    }

    It 'the owner removed the label at <State>: the status comment shows no wait for the owner any more, one time' -ForEach @(@{ State = 'merged' }, @{ State = 'stopped' }) {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $(if ($State -eq 'merged') { 'schemas/samples/job-status.merged.json' } else { 'schemas/samples/job-status.json' }))) | ConvertFrom-Json -AsHashtable
        $doc.issue = 7; $doc.item = 'SF-DEMO-1'; $doc.state = $State; $doc.round = 1; $doc.needsOwner = $true; $doc.reason = 'The step stopped.'
        $job = New-SfJob @{ labels = @("factory:$State", 'worker:pc-claude'); statusComment = (Write-SfBody $doc) }
        $out = Get-SfStep $job
        Get-SfDoOrder $out | Should -Be 'write-status'
        $out.NeedsOwner | Should -BeFalse
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.reason | Should -BeExactly $out.Reason
        $job.statusComment = Write-SfBody $out.Status
        @((Get-SfStep $job).Actions).Count | Should -Be 0
    }

    It 'labels that could not be read: the count is written from the status comment as it was, and the state is kept' {
        $body = New-SfCountedBody 1 -Labels @('factory:ready', 'worker:pc-claude')
        $out = Get-SfStep (New-SfJob @{ labels = @(); failedReads = @('the job ticket'); statusComment = $body })
        Get-SfDoOrder $out | Should -Be 'write-status'
        Get-SfCount $out | Should -Be 2
        $out.Status.state | Should -Be 'ready'
        # Version 6 since SF-READY-TO-MERGE-1.
        $out.Status.schemaVersion | Should -Be 6
        { Write-SfBody $out.Status } | Should -Not -Throw
    }

    It 'a version 1 status comment counts as 0: the first failed read writes the newest version with the count 1' {
        $v1 = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-status/version-1.json')) | ConvertFrom-Json -AsHashtable
        $v1.issue = 7; $v1.item = 'SF-DEMO-1'
        $body = "<!-- software-factory:job-status -->`n" + '```json' + "`n" + ($v1 | ConvertTo-Json -Depth 10) + "`n" + '```' + "`n<!-- /software-factory:job-status -->`n"
        (Read-SfBody $body).Result | Should -Be 'ok'
        $out = Get-SfStep (New-SfJob @{ labels = @(); failedReads = @('the job ticket'); statusComment = $body })
        Get-SfCount $out | Should -Be 1
        # Version 6 since SF-READY-TO-MERGE-1, with the doneMeans answer none.
        $out.Status.schemaVersion | Should -Be 6
        $out.Status.doneMeans.answer | Should -BeExactly 'none'
        { Write-SfBody $out.Status } | Should -Not -Throw
    }

    It 'labels that could not be read and no status comment: the count cannot be written, so nothing is written' {
        $out = Get-SfStep (New-SfJob @{ labels = @(); failedReads = @('the job ticket') })
        $out.Step | Should -Be 'read-wait'
        @($out.Actions).Count | Should -Be 0
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeLike 'Not known: the coordinator could not read the job ticket.*wrote nothing*'
    }

    It 'a status comment that cannot be read: the count cannot be read, so nothing is written' {
        $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = 'no block here' })
        @($out.Actions).Count | Should -Be 0
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -BeLike '*could not read the count*'
    }

    It 'a job that waits for the owner, with a status that shows it, writes nothing on a failed read' {
        $body = New-SfCountedBody 1 -NeedsOwner
        $out = Get-SfStep (New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude', 'factory:needs-owner'); failedReads = @('the branch'); statusComment = $body })
        @($out.Actions).Count | Should -Be 0
    }

    It 'every status the read wait writes is accepted by the writer' {
        foreach ($c in 0..3) {
            $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = $(if ($c) { New-SfCountedBody $c } else { $null }) })
            foreach ($a in (Get-SfDo $out 'write-status')) { { Write-SfBody $a.status } | Should -Not -Throw }
        }
    }

    Context 'the limit is a time (SF-READ-WAIT-TIME-1)' {
        BeforeAll {
            $script:t0 = [DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero)
            $script:waits = @('factory:ready', 'worker:pc-claude', 'factory:needs-owner')
            function Get-SfReadLife {
                # One run at each minute given, each on the status the run before wrote.
                param([int[]]$Minutes)
                $body = $null
                foreach ($m in $Minutes) {
                    $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = $body; now = $script:t0.AddMinutes($m) })
                    $w = Get-SfDo $out 'write-status'
                    if ($w.Count) { $body = Write-SfBody $w[0].status }
                    $out
                }
            }
        }

        It 'five failed reads in two minutes: no run sets the read wait mark or the owner label' {
            # The times are 30 seconds apart: 0, 0.5, 1, 1.5 and 2 minutes.
            $body = $null
            foreach ($s in 0, 30, 60, 90, 120) {
                $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = $body; now = $script:t0.AddSeconds($s) })
                $out.NeedsOwner | Should -BeFalse -Because "$s seconds"
                (Get-SfDo $out 'labels').Count | Should -Be 0 -Because "$s seconds"
                $w = Get-SfDo $out 'write-status'
                if ($w.Count) { $body = Write-SfBody $w[0].status }
            }
            (Read-SfBody $body).Status.failedReadRuns | Should -Be 3
            (Read-SfBody $body).Status.readWaitAt | Should -BeNullOrEmpty
        }

        It 'failed reads at minutes <Minutes>: the last run sets the read wait mark is <Mark>, and no run waits for the owner' -ForEach @(
            @{ Minutes = @(0, 60, 119); Mark = $false }
            @{ Minutes = @(0, 60, 120); Mark = $true }
            @{ Minutes = @(0, 1, 2, 3, 121); Mark = $true }
            # Two short faults that are far apart are 2 runs, not one long fault.
            @{ Minutes = @(0, 600); Mark = $false }
            @{ Minutes = @(0, 600, 601); Mark = $true }
        ) {
            $outs = @(Get-SfReadLife -Minutes $Minutes)
            ($null -ne $outs[-1].Status.readWaitAt) | Should -Be $Mark
            @($outs[0..($outs.Count - 2)] | Where-Object { $null -ne $_.Status.readWaitAt }).Count | Should -Be 0
            @($outs | Where-Object NeedsOwner).Count | Should -Be 0
        }

        It 'an old count with <What>: the time is Not known, starts at this run, and the mark is not set' -ForEach @(
            @{ What = 'no time (a version 3 comment)'; Since = $null; Version3 = $true }
            @{ What = 'a first time after the time now'; Since = '2026-12-24T12:00:01Z' }
            @{ What = 'a first time that is no time'; Since = '2026-13-45T10:00:00Z' }
        ) {
            $body = New-SfCountedBody 3 -Since $Since
            if ($Version3) {
                $doc = (Read-SfBody $body).Status
                $doc.schemaVersion = 3; $doc.Remove('staleHead'); $doc.Remove('ownerMerge'); $doc.Remove('failedReadSince'); $doc.Remove('readWaitAt')
                $body = "<!-- software-factory:job-status -->`n" + '```json' + "`n" + ($doc | ConvertTo-Json -Depth 10) + "`n" + '```' + "`n<!-- /software-factory:job-status -->`n"
            }
            (Read-SfBody $body).Result | Should -Be 'ok'
            $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = $body })
            $out.Status.readWaitAt | Should -BeNullOrEmpty
            Get-SfCount $out | Should -Be 3
            $out.Status.failedReadSince | Should -BeExactly '2026-12-24T12:00:00Z'
            $out.Reason | Should -BeLike '*Not known: the time of the first failed read.*'
            # The next runs measure it.
            $later = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = (Write-SfBody $out.Status); now = $script:t0.AddMinutes(120) })
            $later.Status.readWaitAt | Should -BeExactly '2026-12-24T14:00:00Z'
        }

        It 'a failed read with no time of the run: nothing is written, and it is no wait for the owner' {
            $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = (New-SfCountedBody 3); now = $null })
            $out.Step | Should -Be 'read-wait'
            $out.NeedsOwner | Should -BeFalse
            @($out.Actions).Count | Should -Be 0
            $out.Reason | Should -BeLike 'Not known:*no time for the failed read, so it wrote nothing.'
        }

        It 'a second run in the same wait writes nothing, before and after the limit: the words and the mark do not move with the clock' {
            foreach ($since in '2026-12-24T11:00:00Z', '2026-12-24T09:30:00Z') {
                $first = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = (New-SfCountedBody 3 -Since $since) })
                @($first.Actions).Count | Should -Be 1
                $again = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = (Write-SfBody $first.Status); now = $script:t0.AddMinutes(9) })
                @($again.Actions).Count | Should -Be 0 -Because $since
            }
        }

        # Review of SF-READ-WAIT-TIME-1: only a run whose reads all work takes
        # the mark away. A clock that went back measures nothing.
        It 'the mark is there, a read still fails, and <What>: the mark stays, and the wait still ends only when the reads work' -ForEach @(
            @{ What = 'the clock is before the first failed read'; Since = '2026-12-24T13:00:00Z'; Mark = '2026-12-24T15:00:00Z'; WantSince = '2026-12-24T13:00:00Z'; WantMark = '2026-12-24T15:00:00Z'; Says = 'The reads of this job failed in each run since 2026-12-24 13:00 UTC.' }
            @{ What = 'the clock is less than 2 hours after it'; Since = '2026-12-24T11:00:00Z'; Mark = '2026-12-24T13:00:00Z'; WantSince = '2026-12-24T11:00:00Z'; WantMark = '2026-12-24T13:00:00Z'; Says = 'The reads of this job failed in each run since 2026-12-24 11:00 UTC.' }
            @{ What = 'the first time is no real date'; Since = '2026-13-45T09:30:00Z'; Mark = '2026-12-24T11:30:00Z'; WantSince = '2026-12-24T12:00:00Z'; WantMark = '2026-12-24T11:30:00Z'; Says = 'Not known: the time of the first failed read. The coordinator counts the time of the failed reads from 2026-12-24 12:00 UTC.' }
            @{ What = 'the mark is no real date'; Since = '2026-12-24T09:30:00Z'; Mark = '2026-13-45T09:30:00Z'; WantSince = '2026-12-24T09:30:00Z'; WantMark = '2026-12-24T12:00:00Z'; Says = 'The reads of this job failed in each run since 2026-12-24 09:30 UTC.' }
        ) {
            $out = Get-SfStep (New-SfJob @{ failedReads = @('the branch'); statusComment = (New-SfCountedBody 3 -Since $Since -Mark $Mark) })
            $out.Step | Should -Be 'read-wait'
            $out.Status.readWaitAt | Should -BeExactly $WantMark
            $out.Status.failedReadSince | Should -BeExactly $WantSince
            $out.Reason | Should -BeExactly "Not known: the coordinator could not read the branch. $Says The factory starts no worker and merges nothing for this job. When GitHub answers and all reads work, the job goes on by itself."
        }

        It 'another read fails while the mark is there: the reason changes, and the mark and the first time stay' {
            $out = Get-SfStep (New-SfJob @{ failedReads = @('the open job tickets'); statusComment = (New-SfCountedBody 3 -Mark '2026-12-24T11:30:00Z') })
            Get-SfDoOrder $out | Should -Be 'write-status'
            $out.Status.readWaitAt | Should -BeExactly '2026-12-24T11:30:00Z'
            $out.Status.failedReadSince | Should -BeExactly '2026-12-24T09:30:00Z'
            $out.Reason | Should -BeLike '*the open job tickets*'
        }
    }

    Context 'the end of a read wait (SF-READ-WAIT-TIME-1)' {
        BeforeAll {
            $script:marked = New-SfCountedBody 3 -Mark '2026-12-24T11:30:00Z' -Reason 'Not known: the coordinator could not read the branch.'
        }

        It 'all reads work: one status write takes the mark, the count and the time away, and the next step is the job''s own' {
            $out = Get-SfStep (New-SfJob @{ statusComment = $script:marked })
            $out.Step | Should -Be 'end-read-wait'
            $out.Wait | Should -BeFalse
            $out.NeedsOwner | Should -BeFalse
            $out.Reason | Should -BeExactly 'All reads of this job work again. The job goes on.'
            Get-SfDoOrder $out | Should -Be 'write-status'
            $w = $out.Status
            $w.failedReadRuns | Should -Be 0
            $w.failedReadSince | Should -BeNullOrEmpty
            $w.readWaitAt | Should -BeNullOrEmpty
            $w.needsOwner | Should -BeFalse
            $w.state | Should -Be 'ready'
            (Get-SfStep (New-SfJob @{ statusComment = (Write-SfBody $w) })).Step | Should -Be 'start-builder'
        }

        # The reason stays in the status comment when no step comes after it, so
        # it must be true at the state (review of SF-READ-WAIT-TIME-1).
        It 'at <State> (<What>), the mark goes first too, and the reason is true there' -ForEach @(
            @{ State = 'to-sort'; What = 'a step comes next'; Facts = [ordered]@{ add = @('scope:one-job'); needsOwner = $false; reason = 'The decider gave the job facts.' }; Want = 'All reads of this job work again. The job goes on.' }
            @{ State = 'to-sort'; What = 'nothing to do'; Facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The decider runs. The job waits for its answer.' }; Want = 'The decider runs. The job waits for its answer.' }
            @{ State = 'building'; What = 'a step comes next'; Want = 'All reads of this job work again. The job goes on.' }
            @{ State = 'review'; What = 'a step comes next'; Want = 'All reads of this job work again. The job goes on.' }
            @{ State = 'ci'; What = 'a step comes next'; Want = 'All reads of this job work again. The job goes on.' }
            @{ State = 'stopped'; What = 'no step comes'; Want = 'The job is stopped.' }
            @{ State = 'merged'; What = 'no step comes'; Want = 'The job is merged.' }
        ) {
            $doc = (Read-SfBody $script:marked).Status; $doc.state = $(if ($State -eq 'merged') { 'ci' } else { $State })
            $change = @{ labels = @("factory:$State", 'worker:pc-claude', 'round:1'); statusComment = (Write-SfBody $doc); branch = @{ head = ('a' * 40) } }
            if ($Facts) { $change.facts = $Facts }
            $out = Get-SfStep (New-SfJob $change)
            $out.Step | Should -Be 'end-read-wait'
            Get-SfDoOrder $out | Should -Be 'write-status'
            $out.Status.readWaitAt | Should -BeNullOrEmpty
            $out.Status.reason | Should -BeExactly $Want
            $out.Reason | Should -BeExactly $Want
        }

        It 'a merge that the status comment does not show yet: the end says that the job is merged, and the next step records the merge' {
            $doc = (Read-SfBody $script:marked).Status; $doc.state = 'ci'
            $job = New-SfCiJob @{ labels = @('factory:merged', 'worker:pc-claude', 'round:2'); statusComment = (Write-SfBody $doc) }
            $job.pullRequest.state = 'merged'
            $out = Get-SfStep $job
            $out.Step | Should -Be 'end-read-wait'
            $out.Status.reason | Should -BeExactly 'The job is merged.'
            $job.statusComment = Write-SfBody $out.Status
            (Get-SfStep $job).Step | Should -Be 'record-merge'
        }

        It 'a failed read at <State>, <When>: the reason names the read and the state, and never says that the job waits or goes on' -ForEach @(
            @{ State = 'stopped'; When = 'under the limit'; Count = 0; Labels = $true; Says = 'The job is stopped.' }
            @{ State = 'stopped'; When = 'past the limit'; Count = 3; Labels = $true; Says = 'The job is stopped.' }
            @{ State = 'merged'; When = 'under the limit'; Count = 0; Labels = $true; Says = 'The job is merged.' }
            @{ State = 'merged'; When = 'past the limit'; Count = 3; Labels = $true; Says = 'The job is merged.' }
            @{ State = 'merged'; When = 'with no labels read'; Count = 3; Labels = $false; Says = 'The job is merged.' }
        ) {
            $body = if ($Labels) { $(if ($Count) { $script:marked } else { $null }) }
            else {
                $doc = (Read-SfBody $script:marked).Status; $doc.state = 'merged'
                $doc.merge = [ordered]@{ commit = ('a' * 40); reviewLink = 'https://github.com/contoso/target/issues/7#issuecomment-1'; ciRunLink = 'https://github.com/contoso/target/actions/runs/1' }
                Write-SfBody $doc
            }
            # The labels come with the job ticket: with labels, another read failed.
            $name = if ($Labels) { 'the branch' } else { 'the job ticket' }
            $out = Get-SfStep (New-SfJob @{ labels = @(if ($Labels) { "factory:$State"; 'worker:pc-claude'; 'round:1' }); failedReads = @($name); statusComment = $body })
            $out.Step | Should -Be 'read-wait'
            # At Merged with no merge on record the writer refuses the status,
            # so the run line alone has the reason.
            $reasons = @($out.Reason) + @(if ($State -eq 'stopped' -or -not $Labels) { $out.Status.reason })
            foreach ($reason in $reasons) {
                $reason | Should -BeLike "Not known: the coordinator could not read $name.* $Says*"
                $reason | Should -Not -Match 'goes on|job waits'
            }
        }

        It 'only the title was not read: the status comment that is there holds the count, its item and what "done" means; with none, nothing is written' {
            $doc = (Read-SfBody (New-SfCountedBody 1)).Status
            $doc.item = 'SF-DEMO-1'
            $doc.doneMeans = [ordered]@{ answer = 'written'; sentences = @('The list shows ten rows.', 'A test proves it.') }
            $job = @{ item = $null; failedReads = @('the title of the job ticket'); statusComment = (Write-SfBody $doc) }
            $out = Get-SfStep (New-SfJob $job)
            $out.Step | Should -Be 'read-wait'
            Get-SfDoOrder $out | Should -Be 'write-status'
            $out.Status.failedReadRuns | Should -Be 2
            $out.Status.item | Should -BeExactly 'SF-DEMO-1'
            ($out.Status.doneMeans | ConvertTo-Json -Compress) | Should -BeExactly ($doc.doneMeans | ConvertTo-Json -Compress)
            $job.statusComment = $null
            $none = Get-SfStep (New-SfJob $job)
            $none.Step | Should -Be 'read-wait'
            @($none.Actions).Count | Should -Be 0
            $none.Reason | Should -BeLike '*The job ticket has no status comment that can hold the count, so the coordinator wrote nothing.'
        }

        It 'the next step starts a worker and its scripts are not read yet: the step asks for them and writes nothing; a failed read of them keeps the mark and its time' {
            $change = @{ statusComment = $script:marked; workerScripts = $null }
            $ask = Get-SfStep (New-SfJob $change)
            $ask.Step | Should -Be 'ask-scripts'
            @($ask.Actions | Where-Object { $_.do -ne 'ask-scripts' }).Count | Should -Be 0
            $still = Get-SfStep (New-SfJob ($change + @{ failedReads = @('the scripts of the work type') }))
            $still.Step | Should -Be 'read-wait'
            $still.Status.readWaitAt | Should -BeExactly '2026-12-24T11:30:00Z'
            $still.Status.failedReadSince | Should -BeExactly '2026-12-24T09:30:00Z'
        }

        It 'another reason to wait for the owner comes before the end (<What>): the label goes on, and the status comment has that reason and no mark' -ForEach @(
            @{ What = 'a stop'; Change = @{ stopReason = 'The coordinator could not do a step.' }; Want = 'The coordinator could not do a step.' }
            @{ What = 'a part that cannot be read'; Change = @{ readErrors = @('the CI result') }; Want = 'Not known: the coordinator could not read the CI result.' }
            @{ What = 'another account removed the owner''s label'; Change = @{ labelRules = [ordered]@{ ownerWait = $true; round = $null; workType = $null; known = $true } }; Want = 'An account that is not an owner removed the label*' }
        ) {
            $out = Get-SfStep (New-SfJob (@{ statusComment = $script:marked } + $Change))
            $out.Step | Should -Be 'wait-for-owner'
            Get-SfDoOrder $out | Should -Be 'labels,write-status'
            (Get-SfDo $out 'labels')[0].add | Should -Be @('factory:needs-owner')
            $out.Status.needsOwner | Should -BeTrue
            $out.Status.readWaitAt | Should -BeNullOrEmpty
            $out.Status.reason | Should -BeLike $Want
        }

        It 'another reason to wait for the owner while a read still fails: the label goes on, and the mark and its time stay' {
            $out = Get-SfStep (New-SfJob @{ statusComment = $script:marked; failedReads = @('the branch'); stopReason = 'The coordinator could not do a step.' })
            Get-SfDoOrder $out | Should -Be 'labels,write-status'
            $out.Status.needsOwner | Should -BeTrue
            $out.Status.readWaitAt | Should -BeExactly '2026-12-24T11:30:00Z'
            $out.Status.failedReadSince | Should -BeExactly '2026-12-24T09:30:00Z'
            $out.Status.failedReadRuns | Should -Be 3
            { Write-SfBody $out.Status } | Should -Not -Throw
        }
    }

    Context 'a label of the owner beside a read wait (SF-READ-WAIT-TIME-1, SF-OWNER-LABEL-RULE-1)' {
        BeforeAll {
            $script:waits = @('factory:ready', 'worker:pc-claude', 'factory:needs-owner')
            $script:marked = New-SfCountedBody 3 -Mark '2026-12-24T11:30:00Z' -Reason 'Not known: the coordinator could not read the branch.'
        }

        # Changed on purpose at the merge with SF-OWNER-WAIT-REASON-1: with a
        # failed read, needsOwner stays false, so the search for the reason
        # goes on when the reads work.
        It 'the owner sets the label (a read fails is <Fails>): the status says that wait, the label stays, and the mark is there only while a read fails' -ForEach @(@{ Fails = $true }, @{ Fails = $false }) {
            $out = Get-SfStep (New-SfJob @{ labels = $script:waits; statusComment = $script:marked; failedReads = @(if ($Fails) { 'the branch' }) })
            $out.Step | Should -Be $(if ($Fails) { 'read-wait' } else { 'wait' })
            $out.NeedsOwner | Should -BeTrue
            Get-SfDoOrder $out | Should -Be 'write-status'
            $out.Status.needsOwner | Should -Be (-not $Fails)
            if ($Fails) { $out.Status.reason | Should -BeExactly 'Not known: the coordinator could not read the branch. The reads of this job failed in each run since 2026-12-24 09:30 UTC. The job also waits for the owner. When all reads work, the next run for the job looks for the reason of that wait.' }
            else { $out.Status.reason | Should -BeExactly 'The job waits for the owner.' }
            ($null -ne $out.Status.readWaitAt) | Should -Be $Fails
            # The next run writes nothing: with the wait shown whatever the
            # reads do, and else while the same read fails.
            foreach ($f in @($true) + @(if (-not $Fails) { $false })) {
                @((Get-SfStep (New-SfJob @{ labels = $script:waits; statusComment = (Write-SfBody $out.Status); failedReads = @(if ($f) { 'the branch' }) })).Actions).Count | Should -Be 0
            }
        }

        It 'the read of who changed the labels fails with the label on: the steps for the owner stay in the reason' {
            $out = Get-SfStep (New-SfJob @{ labels = $script:waits; statusComment = $script:marked; failedReads = @('who changed the labels of the job ticket') })
            $out.Status.reason | Should -BeLike '*The job also waits for the owner.*do these steps on the GitHub page of the job ticket.*Then remove the label "Waits for the owner".'
        }

        It 'the owner removes the label again: a read that still fails gives the read wait back with its times, and reads that work end it' {
            $body = New-SfCountedBody 3 -NeedsOwner -Mark '2026-12-24T11:30:00Z' -Reason 'The job waits for the owner.'
            $still = Get-SfStep (New-SfJob @{ statusComment = $body; failedReads = @('the branch') })
            Get-SfDoOrder $still | Should -Be 'write-status'
            $still.Status.needsOwner | Should -BeFalse
            $still.Status.readWaitAt | Should -BeExactly '2026-12-24T11:30:00Z'
            $still.Status.reason | Should -BeLike 'Not known: the coordinator could not read the branch.*'
            $end = Get-SfStep (New-SfJob @{ statusComment = $body })
            $end.Step | Should -Be 'end-read-wait'
            $end.Status.needsOwner | Should -BeFalse
        }

        It 'a wait for the owner with no mark stays when all reads work (<What>)' -ForEach @(
            @{ What = 'a version 4 wait for another reason'; Old = $false }
            @{ What = 'a version 3 wait after 3 failed reads'; Old = $true }
        ) {
            $body = New-SfCountedBody $(if ($Old) { 3 } else { 0 }) -NeedsOwner -Reason 'The reviewer asked for a fix in round 3.'
            if ($Old) {
                $doc = (Read-SfBody $body).Status
                $doc.schemaVersion = 3; $doc.Remove('staleHead'); $doc.Remove('ownerMerge'); $doc.Remove('failedReadSince'); $doc.Remove('readWaitAt')
                $body = "<!-- software-factory:job-status -->`n" + '```json' + "`n" + ($doc | ConvertTo-Json -Depth 10) + "`n" + '```' + "`n<!-- /software-factory:job-status -->`n"
            }
            $out = Get-SfStep (New-SfJob @{ labels = $script:waits; statusComment = $body })
            $out.NeedsOwner | Should -BeTrue
            @($out.Actions).Count | Should -Be 0
            $out.Reason | Should -BeExactly 'The reviewer asked for a fix in round 3.'
        }

        # Review of 46f07441, finding 1: "goes on by itself" only when the
        # labels and the label rules of this run stop nothing.
        It 'a failed read <When>, and <What>: the reason does not say that the job goes on by itself' -ForEach @(
            foreach ($w in @{ When = 'under the limit'; Count = 0 }, @{ When = 'past the limit'; Count = 2 }) {
                $w + @{ What = 'another account removed the label'; Change = @{ labelRules = [ordered]@{ ownerWait = $true; round = $null; workType = $null; known = $true } }; Owner = $true }
                $w + @{ What = 'the labels were not read'; Change = @{ labels = @(); labelRules = $null; failedReads = @('the job ticket') } }
                $w + @{ What = 'the events of the labels were not read'; Change = @{ labelRules = $null; failedReads = @('the label events of the job ticket') } }
                $w + @{ What = 'who removed the label is Not known'; Change = @{ labelRules = [ordered]@{ ownerWait = $null; round = $null; workType = $null; known = $false } } }
                $w + @{ What = 'a change of the round label does not count'; Change = @{ labelRules = [ordered]@{ ownerWait = $false; round = 'Round: x.'; workType = $null; known = $true } } }
                $w + @{ What = 'the job ticket has two work type labels'; Change = @{ labels = @('factory:ready', 'worker:pc-claude', 'worker:cloud') } }
            }
        ) {
            $job = New-SfJob (@{ failedReads = @('the branch'); statusComment = (New-SfCountedBody $Count) } + @{})
            foreach ($k in $Change.Keys) { $job[$k] = $Change[$k] }
            $out = Get-SfStep $job
            $out.Step | Should -Be 'read-wait'
            Get-SfDoOrder $out | Should -Be 'write-status'
            $out.Status.needsOwner | Should -BeFalse
            $name = $job.failedReads[0]
            $base = if ($Count) { "Not known: the coordinator could not read $name. The reads of this job failed in each run since 2026-12-24 09:30 UTC." }
            else { "Not known: the coordinator could not read $name. The coordinator counts the time of the failed reads from 2026-12-24 12:00 UTC. Run 1 of 3 in a row has a failed read." }
            $next = if ($Owner) { ' The job also waits for the owner. When all reads work, the next run for the job looks for the reason of that wait.' }
            elseif ($Count) { ' The factory starts no worker and merges nothing for this job.' } else { '' }
            $out.Status.reason | Should -BeExactly "$base$next"
            # The same fault again: nothing new is written.
            if ($Count) { $job.statusComment = Write-SfBody $out.Status; @((Get-SfStep $job).Actions).Count | Should -Be 0 }
        }

        # Review of 46f07441, finding 2: the first run whose reads all work
        # takes the mark away also when the labels do not fit.
        It 'all reads work and the job ticket has <What> (owner label on: <Label>): the status names that problem, with the wait and no mark, and keeps its state and round' -ForEach @(
            foreach ($label in $false, $true) {
                foreach ($at in 'to-sort', 'ready', 'building', 'review', 'ci') {
                    @{ Label = $label; What = "two round labels at $at"; Labels = @("factory:$at", 'worker:pc-claude', 'round:1', 'round:2'); Want = 'Not known: the job ticket has more than one round label.' }
                    @{ Label = $label; What = "two work type labels at $at"; Labels = @("factory:$at", 'worker:pc-claude', 'worker:cloud', 'round:1'); Want = 'Not known: the job ticket has more than one work type label.' }
                }
                @{ Label = $label; What = 'no round label at Review'; Labels = @('factory:review', 'worker:pc-claude'); Want = 'Not known: the job ticket has no round label.' }
                @{ Label = $label; What = 'two state labels'; Labels = @('factory:ready', 'factory:stopped', 'worker:pc-claude'); Want = 'Not known: the job ticket has more than one state label.' }
                @{ Label = $label; What = 'no state label'; Labels = @('worker:pc-claude'); Want = 'Not known: the job ticket has no state label.' }
            }
        ) {
            $job = New-SfJob @{ labels = @($Labels) + @(if ($Label) { 'factory:needs-owner' }); statusComment = $script:marked }
            $out = Get-SfStep $job
            $out.NeedsOwner | Should -BeTrue
            Get-SfDoOrder $out | Should -Be $(if ($Label) { 'write-status' } else { 'labels,write-status' }) -Because 'the label goes on first'
            $out.Status.reason | Should -BeExactly $Want
            $out.Status.needsOwner | Should -BeTrue
            $out.Status.readWaitAt | Should -BeNullOrEmpty
            $out.Status.failedReadSince | Should -BeNullOrEmpty
            $out.Status.failedReadRuns | Should -Be 0
            $was = (Read-SfBody $script:marked).Status
            $out.Status.state | Should -BeExactly $was.state
            $out.Status.round | Should -Be $was.round
            # A run that stops after the label: the next run writes the same status. After it, nothing.
            $job.labels = @($Labels) + 'factory:needs-owner'
            $again = Get-SfStep $job
            Get-SfDoOrder $again | Should -Be 'write-status'
            Write-SfBody $again.Status | Should -BeExactly (Write-SfBody $out.Status)
            $job.statusComment = Write-SfBody $out.Status
            @((Get-SfStep $job).Actions).Count | Should -Be 0
        }

        It 'all reads work at <State> with the owner''s label on (<What>): the mark and the words of the failed read go, and nothing else moves' -ForEach @(
            foreach ($at in 'merged', 'stopped') {
                @{ State = $at; What = 'one of each label'; More = @(); Mark = $true }
                @{ State = $at; What = 'two round labels'; More = @('round:2'); Mark = $true }
                @{ State = $at; What = 'two round labels, and a count under the limit'; More = @('round:2'); Mark = $false }
            }
        ) {
            $job = New-SfJob @{ labels = @("factory:$State", 'worker:pc-claude', 'round:1', 'factory:needs-owner') + $More
                statusComment = $(if ($Mark) { $script:marked } else { New-SfCountedBody 1 -Reason 'Not known: the coordinator could not read the branch.' }) }
            $out = Get-SfStep $job
            $out.Step | Should -Be 'wait'
            $out.NeedsOwner | Should -BeTrue
            Get-SfDoOrder $out | Should -Be 'write-status'
            $out.Status.readWaitAt | Should -BeNullOrEmpty
            $out.Status.failedReadRuns | Should -Be 0
            $out.Status.reason | Should -BeExactly $(if ($State -eq 'stopped' -and -not $More) { 'The job waits for the owner.' } else { "The job is $State." })
            $job.statusComment = Write-SfBody $out.Status
            @((Get-SfStep $job).Actions).Count | Should -Be 0
        }

        It 'a round change that does not count beside two round labels: the status has the steps for the owner, and no mark' {
            $rules = [ordered]@{ ownerWait = $false; round = 'Round: a change does not count.'; workType = $null; known = $true }
            $out = Get-SfStep (New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'round:2'); statusComment = $script:marked; labelRules = $rules })
            Get-SfDoOrder $out | Should -Be 'labels,write-status'
            $out.Status.reason | Should -BeExactly 'Round: a change does not count.'
            $out.Status.needsOwner | Should -BeTrue
            $out.Status.readWaitAt | Should -BeNullOrEmpty
        }

        It 'a step that failed beside two round labels: the status has the cause of the stop, and not the end of the read wait' {
            $body = New-SfCountedBody 0 -Reason 'All reads of this job work again. The job goes on.'
            $out = Get-SfStep (New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'round:2'); statusComment = $body; stopReason = 'The coordinator could not do a step.' })
            Get-SfDoOrder $out | Should -Be 'labels,write-status'
            $out.Status.reason | Should -BeExactly 'The coordinator could not do a step.'
            $out.Status.needsOwner | Should -BeTrue
        }

        It 'labels that could not be read beside a status comment that shows a wait for the owner: nothing is written over that wait' {
            $out = Get-SfStep (New-SfJob @{ labels = @(); failedReads = @('the job ticket'); statusComment = (New-SfCountedBody 0 -NeedsOwner -Reason 'The reviewer asked for a fix in round 3.') })
            @($out.Actions).Count | Should -Be 0
            $out.Reason | Should -BeExactly 'The reviewer asked for a fix in round 3.'
        }
    }
}

Describe 'the step table: Review moves to CI only with an open pull request or none (SF-STEP-INPUT-1 review)' {
    # The reader gives the newest merged or closed pull request of the branch
    # when none is open (design section 5). Before this fix, Review moved to
    # CI for any of them, with the false reason "The pull request is open."
    BeforeAll {
        $script:revHead = 'a' * 40
        function New-SfShipAtReview {
            param([AllowNull()][string]$PullState)
            $pr = if ($PullState) { @{ number = 11; state = $PullState; head = $script:revHead; mainMergedIn = $null; link = 'https://github.com/contoso/target/pull/11' } } else { $null }
            New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:revHead }; pullRequest = $pr
                verdicts = @(New-SfVerdict -Commit $script:revHead) }
        }
    }

    It 'an open pull request: the job goes to CI, and the reason says it is open' {
        $r = Get-SfStep (New-SfShipAtReview -PullState 'open')
        $r.Step | Should -BeExactly 'open-pull-request'
        $r.Reason | Should -BeExactly 'The review said SHIP. The pull request is open.'
        @($r.Actions | Where-Object { $_['do'] -eq 'labels' })[0]['add'] | Should -Be @('factory:ci')
    }

    It 'a <State> pull request: the job stays at Review and waits for the owner with the true state' -ForEach @(
        @{ State = 'merged'; Want = 'The review said SHIP. The pull request of the branch is merged, and the job is at Review.' }
        @{ State = 'closed'; Want = 'The review said SHIP. The pull request of the branch is closed and not merged.' }
    ) {
        $r = Get-SfStep (New-SfShipAtReview -PullState $State)
        $r.Step | Should -BeExactly 'wait-for-owner'
        $r.Reason | Should -BeExactly $Want
        @($r.Actions | Where-Object { $_['do'] -eq 'labels' -and @($_['add']) -contains 'factory:ci' }).Count | Should -Be 0
        @($r.Actions | Where-Object { $_['do'] -eq 'open-pull-request' }).Count | Should -Be 0
        $r.Status.state | Should -BeExactly 'review'
    }

    It 'a pull request state outside open, merged and closed is Not known' {
        $r = Get-SfStep (New-SfShipAtReview -PullState 'draft')
        $r.Step | Should -BeExactly 'wait-for-owner'
        $r.Reason | Should -BeExactly 'Not known: the pull request state is not open, merged or closed.'
    }

    It 'no pull request: the job goes to CI and the coordinator opens one' {
        $r = Get-SfStep (New-SfShipAtReview -PullState $null)
        $r.Reason | Should -BeExactly 'The review said SHIP. The coordinator opened the pull request.'
        @($r.Actions | ForEach-Object { $_['do'] }) | Should -Contain 'open-pull-request'
    }
}

Describe 'the step table: a host whose coordinator opens no pull request (SF-ACTIONS-HOST-PR-1; design section 14.5)' {
    BeforeAll {
        $script:ownerSteps = 'The branch factory/job-7 has no pull request. The coordinator on GitHub Actions does not open one. ' +
            'Open a pull request from the branch factory/job-7 to the default branch. Write the line "Closes #7" in its text. ' +
            'Then remove the label "Waits for the owner" (factory:needs-owner) from the job ticket. Do not merge the pull request by hand.'
        function New-SfNoPullJob {
            param([string]$State, [hashtable]$Change = @{})
            $job = New-SfJob @{ labels = @("factory:$State", 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }
                verdicts = @((New-SfVerdict -Commit $script:B)); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)); opensPullRequest = $false }
            foreach ($k in $Change.Keys) { $job[$k] = $Change[$k] }
            $job
        }
    }

    It 'at <State> with no pull request: no POST, no state label moves, and the reason says what the owner does' -ForEach @(
        @{ State = 'review'; Lead = 'The review said SHIP. ' }, @{ State = 'ci'; Lead = 'The job is at CI. ' }
    ) {
        $out = Get-SfStep (New-SfNoPullJob $State)
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly ($Lead + $script:ownerSteps)
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        @((Get-SfDo $out 'labels')[0].remove).Count | Should -Be 0
        $out.Status.state | Should -BeExactly $State
        $out.Status.needsOwner | Should -BeTrue
    }

    It 'at <State>, an answer that is <Name> is Not known: no pull request opens' -ForEach @(
        foreach ($s in 'review', 'ci') {
            @{ State = $s; Name = 'missing'; Value = $null; Drop = $true }
            @{ State = $s; Name = 'empty'; Value = $null; Drop = $false }
            @{ State = $s; Name = 'a text'; Value = 'true'; Drop = $false }
        }
    ) {
        $job = New-SfNoPullJob $State @{ opensPullRequest = $Value }
        if ($Drop) { $job.Remove('opensPullRequest') }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator did not read if it opens the pull request on its host.'
        (Get-SfDo $out 'open-pull-request').Count | Should -Be 0
        $out.Status.state | Should -BeExactly $State
    }

    It 'the owner opened the pull request and removed the label: the job goes on from Review to CI with no POST' {
        $out = Get-SfStep (New-SfNoPullJob 'review' @{ pullRequest = @{ number = 11; state = 'open'; head = $script:B; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' } })
        $out.Step | Should -BeExactly 'open-pull-request'
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        $out.Status.state | Should -BeExactly 'ci'
    }

    # SF-CI-AFTER-REVIEW-1: the session of the last reviewer opens the pull
    # request after its record. The comment of the record starts a coordinator
    # run at the same moment, so that run waits and does not call the owner.
    It 'the newest needed verdict is <Name>: <Want>' -ForEach @(
        @{ Name = '1 minute old'; Minutes = 1; Want = 'wait' }
        @{ Name = '15 minutes old'; Minutes = 15; Want = 'wait' }
        @{ Name = '2 minutes after the clock of the run'; Minutes = -2; Want = 'wait' }
        @{ Name = '16 minutes old'; Minutes = 16; Want = 'wait-for-owner' }
        @{ Name = '3 days after the clock: Not known, and never a wait with no end'; Minutes = -4320; Want = 'wait-for-owner' }
        @{ Name = 'without a time'; Minutes = $null; Want = 'wait-for-owner' }
    ) {
        $job = New-SfNoPullJob 'review'
        if ($null -ne $Minutes) { $job.verdicts[0]['at'] = $job.now.AddMinutes(-$Minutes).ToString('yyyy-MM-ddTHH:mm:ssZ') }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly $Want
        $out.Status.state | Should -BeExactly 'review' -Because 'no pull request, no CI'
        (Get-SfDo $out 'open-pull-request').Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0 -Because 'the recovery starts no session'
        if ($Want -ceq 'wait') {
            $out.NeedsOwner | Should -BeFalse
            $out.Reason | Should -BeExactly ('The review said SHIP. The session of the last reviewer opens the pull request. If the branch factory/job-7 has no pull request 15 minutes after the review, ' +
                'do these steps. Open a pull request from the branch factory/job-7 to the default branch. Write the line "Closes #7" in its text. Do not merge the pull request by hand.')
        }
        else { $out.Reason | Should -BeExactly ('The review said SHIP. ' + $script:ownerSteps) }
    }

    It 'a risky job counts the time from the newer of its two verdicts' {
        foreach ($case in @(@(60, 1, 'wait'), @(1, 60, 'wait'), @(60, 60, 'wait-for-owner'))) {
            $job = New-SfNoPullJob 'review'
            $job.labels = @($job.labels) + 'risk:risky'
            $job.verdicts = @((New-SfVerdict -Commit $script:B), (New-SfVerdict -Kind 'security-reviewer' -Verdict 'pass' -Commit $script:B -Id 2))
            $job.verdicts[0]['at'] = $job.now.AddMinutes(-$case[0]).ToString('yyyy-MM-ddTHH:mm:ssZ')
            $job.verdicts[1]['at'] = $job.now.AddMinutes(-$case[1]).ToString('yyyy-MM-ddTHH:mm:ssZ')
            (Get-SfStep $job).Step | Should -BeExactly $case[2] -Because "$case"
        }
    }

    It 'a newer verdict that the job does not need, or of another commit, does not make the wait longer' {
        $old = New-SfNoPullJob 'review'
        $old.verdicts[0]['at'] = $old.now.AddMinutes(-60).ToString('yyyy-MM-ddTHH:mm:ssZ')
        (Get-SfStep $old).Step | Should -BeExactly 'wait-for-owner'
        foreach ($more in (New-SfVerdict -Kind 'security-reviewer' -Verdict 'pass' -Commit $script:B -Id 2), (New-SfVerdict -Commit $script:A -Id 3)) {
            $job = New-SfNoPullJob 'review'
            $job.verdicts[0]['at'] = $job.now.AddMinutes(-60).ToString('yyyy-MM-ddTHH:mm:ssZ')
            $more['at'] = $job.now.AddMinutes(-1).ToString('yyyy-MM-ddTHH:mm:ssZ')
            $job.verdicts = @($job.verdicts) + $more
            (Get-SfStep $job).Step | Should -BeExactly 'wait-for-owner' -Because "$($more['kind']) $($more['commit'])"
        }
    }

    It 'a risky job counts only the note of the session whose verdict is the newest one: <Name>' -ForEach @(
        # Minutes before the clock of the run: the reviewer, the security
        # reviewer, then the notes.
        @{ Name = 'the other session, before the newest verdict'; Reviewer = 5; Security = 1; Notes = @('reviewer 3'); Want = 'wait' }
        @{ Name = 'the other session, after it'; Reviewer = 5; Security = 2; Notes = @('reviewer 1'); Want = 'wait' }
        @{ Name = 'the last session'; Reviewer = 5; Security = 2; Notes = @('security-reviewer 1'); Want = 'wait-for-owner' }
        @{ Name = 'the last session, in the same second as its verdict'; Reviewer = 5; Security = 2; Notes = @('security-reviewer 2'); Want = 'wait-for-owner' }
        @{ Name = 'the last session, before its verdict'; Reviewer = 5; Security = 2; Notes = @('security-reviewer 3'); Want = 'wait' }
        @{ Name = 'the last session, at a time that is Not known'; Reviewer = 5; Security = 2; Notes = @('security-reviewer '); Want = 'wait' }
        @{ Name = 'two verdicts in the same second, and the note of one session'; Reviewer = 2; Security = 2; Notes = @('reviewer 1'); Want = 'wait' }
        @{ Name = 'two verdicts in the same second, and the notes of both'; Reviewer = 2; Security = 2; Notes = @('reviewer 1', 'security-reviewer 1'); Want = 'wait-for-owner' }
    ) {
        $job = New-SfNoPullJob 'review'
        $at = { param($m) $job.now.AddMinutes(-$m).ToString('yyyy-MM-ddTHH:mm:ssZ') }
        $job.labels = @($job.labels) + 'risk:risky'
        $job.verdicts = @((New-SfVerdict -Commit $script:B), (New-SfVerdict -Kind 'security-reviewer' -Verdict 'pass' -Commit $script:B -Id 2))
        $job.verdicts[0]['at'] = & $at $Reviewer
        $job.verdicts[1]['at'] = & $at $Security
        $job.pullRequestNotes = @($Notes | ForEach-Object { $kind, $minutes = $_.Split(' '); @{ kind = $kind; at = $(if ($minutes) { & $at ([int]$minutes) }) } })
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly $Want
        ($out.Reason -clike '*could not open the pull request*') | Should -Be ($Want -cne 'wait')
    }

    It 'the session says that it could not open one: the owner gets the job at once' {
        $job = New-SfNoPullJob 'review'
        $job.verdicts[0]['at'] = $job.now.AddMinutes(-1).ToString('yyyy-MM-ddTHH:mm:ssZ')
        $job.pullRequestNotes = @(@{ kind = 'reviewer'; at = $job.now.ToString('yyyy-MM-ddTHH:mm:ssZ') })
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly ('The review said SHIP. The session of the reviewer could not open the pull request. ' + $script:ownerSteps)
        # With a pull request, that comment is old.
        $job.pullRequest = @{ number = 11; state = 'open'; head = $script:B; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' }
        (Get-SfStep $job).Status.state | Should -BeExactly 'ci'
    }

    It 'the wait writes the status one time: a second run on what the first one wrote writes nothing' {
        $job = New-SfNoPullJob 'review'
        $job.verdicts[0]['at'] = $job.now.AddMinutes(-1).ToString('yyyy-MM-ddTHH:mm:ssZ')
        $first = Get-SfStep $job
        Get-SfDoOrder $first | Should -BeExactly 'write-status'
        $job.statusComment = Write-SfBody $first.Status
        @((Get-SfStep $job).Actions).Count | Should -Be 0
    }

    It 'a coordinator that opens pull requests does not wait for the session: one POST is enough, and the other one finds it' {
        $job = New-SfNoPullJob 'review' @{ opensPullRequest = $true }
        $job.verdicts[0]['at'] = $job.now.ToString('yyyy-MM-ddTHH:mm:ssZ')
        $job.pullRequestNotes = @(@{ kind = 'reviewer'; at = $job.verdicts[0]['at'] })
        Get-SfDoOrder (Get-SfStep $job) | Should -BeExactly 'labels,open-pull-request,write-status'
    }

    It 'the answer changes nothing before the SHIP, or with a pull request: <Name>' -ForEach @(
        @{ Name = 'a reviewer that runs, with an open pull request'; Verdict = $null; Running = $true; Want = 'wait' }
        @{ Name = 'a fix verdict, with an open pull request'; Verdict = 'fix'; Running = $false; Want = 'back-to-builder' }
    ) {
        $change = @{ pullRequest = @{ number = 11; state = 'open'; head = $script:B; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' }
            verdicts = @(if ($Verdict) { New-SfVerdict -Verdict $Verdict -Commit $script:B }); workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B -State $(if ($Running) { 'running' } else { 'finished' }))) }
        foreach ($opens in $true, $false) {
            $out = Get-SfStep (New-SfNoPullJob 'review' ($change + @{ opensPullRequest = $opens }))
            $out.Step | Should -BeExactly $Want
            (Get-SfDo $out 'open-pull-request').Count | Should -Be 0
        }
    }
}

# SF-SECURITY-PASS-STALL-1 (design section 5, The guard's answer, Which
# refusals clear by themselves). Finding SR-06 of the independent review: a
# job that changes a risky path with no risk: label reaches CI with no
# security reviewer. The guard refuses it with "no security pass is on
# record" in every run. Before this item that was a plain wait: the job stood
# still, and Your actions did not list it. A refusal that no later run can
# clear by itself now makes the job wait for the owner, with the guard's
# reason. The guard decisions here come from the real guard
# (Test-SfMergeAllowed) on the merge-proof sample, so a change of a guard
# text that the table reads makes these tests fail.
Describe 'the step table: a guard refusal that needs the owner (SF-SECURITY-PASS-STALL-1)' {

    BeforeAll {
        $script:proofText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/merge-proof.json'))
        $script:H = (ConvertFrom-Json -InputObject $script:proofText -AsHashtable).headCommit
        $script:stallText = 'Security pass: the branch changes a risky path, and no security pass is on record.'

        function New-SfRealGuard {
            <# The real guard's decision on the merge-proof sample after -Change, with the job's labels in the proof. #>
            param([scriptblock]$Change = $null, [string[]]$Labels = @('factory:ci', 'worker:pc-claude', 'round:2'))
            $proof = ConvertFrom-Json -InputObject $script:proofText -AsHashtable
            $proof.labels = @($Labels)
            if ($Change) { & $Change $proof }
            Test-SfMergeAllowed -ProofJson (ConvertTo-Json -InputObject $proof -Depth 30) | ConvertFrom-Json -AsHashtable
        }
        # The SR-06 proof: the branch changes a risky path (the sample changes
        # a guard file), and no security pass is on record.
        $script:noPass = { param($pr) $pr.securityPass = @{ found = $false } }

        function New-SfStallJob {
            <#
                A job at CI with every proof the step table reads for the
                sample's head commit, NO risk: label, and no security reviewer:
                the SR-06 job. -Change replaces fields.
            #>
            param([hashtable]$Change = @{})
            $base = @{
                labels      = @('factory:ci', 'worker:pc-claude', 'round:2')
                branch      = @{ head = $script:H }
                pullRequest = @{ number = 42; state = 'open'; head = $script:H; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/42' }
                ciRuns      = @((New-SfRun -Commit $script:H -RunEvent 'push' -Id 41), (New-SfRun -Commit $script:H -RunEvent 'pull_request' -Id 42))
                verdicts    = @((New-SfVerdict -Commit $script:H -Id 51))
                workers     = @((New-SfWorker -Round 2 -StartCommit $script:B), (New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:H))
            }
            foreach ($k in $Change.Keys) { $base[$k] = $Change[$k] }
            New-SfJob $base
        }
        function Test-SfNeedsOwnerFromTest {
            param($Reason, [switch]$SecurityReviewerRuns)
            InModuleScope SoftwareFactory -Parameters @{ r = $Reason; s = [bool]$SecurityReviewerRuns } { param($r, $s) Test-SfGuardRefusalNeedsOwner -Reason $r -SecurityReviewerRuns:$s }
        }
    }

    It 'the SR-06 job: the guard refuses with no security pass, and the job waits for the owner with the guard''s reason' {
        $guard = New-SfRealGuard -Change $script:noPass
        @($guard.reasons | ForEach-Object { $_.text }) | Should -Be @($script:stallText) -Because 'the real guard makes exactly this one refusal'
        $out = Get-SfStep (New-SfStallJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly "The guard refused the merge. $script:stallText"
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status' -Because 'the flag first, then the status (hard rule 3)'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        @((Get-SfDo $out 'labels')[0].remove).Count | Should -Be 0
        (Get-SfDo $out 'merge').Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.Status.state | Should -BeExactly 'ci'
        $out.Status.needsOwner | Should -BeTrue
        $out.Status.reason | Should -BeExactly $out.Reason
        $out.Status.security.needed | Should -BeFalse -Because 'the job has no risk: label'
    }

    It 'a security reviewer that runs on the head commit: the same refusal clears by itself, and the job waits at CI' {
        $guard = New-SfRealGuard -Change $script:noPass
        $workers = @((New-SfWorker -Round 2 -StartCommit $script:B), (New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:H), (New-SfWorker -Kind 'security-reviewer' -Round 2 -StartCommit $script:H -State 'running'))
        $out = Get-SfStep (New-SfStallJob @{ guardDecision = $guard; workers = $workers })
        $out.Step | Should -BeExactly 'wait'
        $out.NeedsOwner | Should -BeFalse
        (Get-SfDo $out 'labels').Count | Should -Be 0
        $out.Reason | Should -BeExactly "The guard refused the merge. $script:stallText"
    }

    It 'a security reviewer that <What>: the job waits for the owner' -ForEach @(
        @{ What = 'runs on an older commit'; Start = 'older'; State = 'running'; Kind = 'security-reviewer' }
        @{ What = 'finished on the head commit with no pass on record'; Start = 'head'; State = 'finished'; Kind = 'security-reviewer' }
        @{ What = 'failed on the head commit'; Start = 'head'; State = 'failed'; Kind = 'security-reviewer' }
        @{ What = 'is a reviewer, not a security reviewer, and runs on the head commit'; Start = 'head'; State = 'running'; Kind = 'reviewer' }
    ) {
        $guard = New-SfRealGuard -Change $script:noPass
        $startAt = if ($Start -eq 'head') { $script:H } else { $script:B }
        $workers = @((New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:H), (New-SfWorker -Kind $Kind -Round 2 -StartCommit $startAt -State $State))
        $out = Get-SfStep (New-SfStallJob @{ guardDecision = $guard; workers = $workers })
        $out.Step | Should -BeExactly 'wait-for-owner'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
    }

    It 'a refusal that clears by itself stays a plain wait at CI: <What>' -ForEach @(
        @{ What = 'a CI result run on the head did not finish'; Change = { param($pr) $pr.ciResult.runs[0].status = 'in_progress'; $pr.ciResult.runs[0].conclusion = $null } }
        @{ What = 'a run of the CI workflow on the head did not finish'; Change = { param($pr) $pr.ciResult.workflowRuns[0].status = 'queued'; $pr.ciResult.workflowRuns[0].conclusion = $null } }
        @{ What = 'CI result on main did not finish'; Change = { param($pr) $pr.mainCiResult.runs[0].status = 'in_progress'; $pr.mainCiResult.runs[0].conclusion = $null } }
        @{ What = 'main moved, and the guard reads it first'; Change = { param($pr) $pr.mergeBaseCommit = ('9' * 40); $pr.testRecord.baseCommit = ('9' * 40) } }
        @{ What = 'the factory is paused'; Change = { param($pr) $pr.factoryPaused = $true } }
        @{ What = 'merging stopped for a release'; Change = { param($pr) $pr.mergingStoppedForRelease = $true } }
        @{ What = 'the item is for a later version'; Change = { param($pr) $pr.version.itemVersion = '1.2.0' } }
        @{ What = 'the pause and the release stop together'; Change = { param($pr) $pr.factoryPaused = $true; $pr.mergingStoppedForRelease = $true } }
    ) {
        $guard = New-SfRealGuard -Change $Change
        $guard.decision | Should -BeExactly 'refuse'
        @($guard.reasons | Where-Object { $_.outcome -cne 'refused' }).Count | Should -Be 0 -Because 'each reason is a refusal of a check the guard read'
        $out = Get-SfStep (New-SfStallJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'wait'
        $out.NeedsOwner | Should -BeFalse
        (Get-SfDo $out 'labels').Count | Should -Be 0
        $out.Status.needsOwner | Should -BeFalse
        $out.Reason | Should -BeExactly ('The guard refused the merge. ' + (@($guard.reasons | ForEach-Object { $_.text }) -join ' '))
    }

    It 'a refusal that no later run clears waits for the owner: <What>' -ForEach @(
        @{ What = 'a CI result run on the head did not pass'; Change = { param($pr) $pr.ciResult.runs[1].conclusion = 'failure' } }
        @{ What = 'the CI result job does not need every job'; Change = { param($pr) $pr.ciResultJob.missingNeeds = @('lint') } }
        @{ What = 'the review is not SHIP'; Change = { param($pr) $pr.review.verdict = 'FIX FIRST' } }
        @{ What = 'the review is for an older commit'; Change = { param($pr) $pr.review.commit = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a' } }
        @{ What = 'the security pass is not CLEAN'; Change = { param($pr) $pr.securityPass.verdict = '1 to fix' } }
        @{ What = 'the job needs a layer-2 scan, and none is on record'; Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $false } } }
        @{ What = 'CI result on main did not pass'; Change = { param($pr) $pr.mainCiResult.runs[0].conclusion = 'failure' } }
        @{ What = 'no run of the CI workflow on the head of main'; Change = { param($pr) $pr.mainCiResult.runs[0].commit = '5e8b2d4f6a1c3e7b9d0f2a4c6e8b1d3f5a7c9e0b' } }
        @{ What = 'the pause (clears) and no security pass (needs the owner) together'; Change = { param($pr) $pr.factoryPaused = $true; $pr.securityPass = @{ found = $false } } }
        @{ What = 'the item is for an earlier version than the version in work'; Change = { param($pr) $pr.version.itemVersion = '1.1.0' } }
    ) {
        $guard = New-SfRealGuard -Change $Change
        $guard.decision | Should -BeExactly 'refuse'
        @($guard.reasons | Where-Object { $_.outcome -cne 'refused' }).Count | Should -Be 0 -Because 'each reason is a refusal of a check the guard read'
        $out = Get-SfStep (New-SfStallJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        $out.Reason | Should -BeExactly ('The guard refused the merge. ' + (@($guard.reasons | ForEach-Object { $_.text }) -join ' '))
    }

    It 'a refused reason that the table does not know needs the owner: <What>' -ForEach @(
        @{ What = 'a new text of a check with a one-reason row'; Check = 'ciResult'; Text = 'CI result: a reason the table does not know.' }
        @{ What = 'a check whose reasons are only Not known today (proof)'; Check = 'proof'; Text = 'Merge proof: a refusal the table does not know.' }
        @{ What = 'a check whose reasons are only Not known today (pullRequest)'; Check = 'pullRequest'; Text = 'Pull request: a refusal the table does not know.' }
        @{ What = 'a check whose reasons are only Not known today (settings)'; Check = 'settings'; Text = 'Settings: a refusal the table does not know.' }
        @{ What = 'a check the schema does not know'; Check = 'somethingNew'; Text = 'A check the table does not know.' }
        @{ What = 'the security pass text with a word more'; Check = 'securityPass'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record. Now.' }
    ) {
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = $Check; outcome = 'refused'; text = $Text }) -SecurityReviewerRuns | Should -BeTrue
    }

    It 'the classifier: a Not known reason needs the owner, whatever its check; the classes of the rows with one reason' {
        foreach ($c in 'factoryPaused', 'mainMergedIn', 'waitsForOwner', 'version', 'releaseStop') {
            Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = $c; outcome = 'notKnown'; text = 'Not known.' }) -SecurityReviewerRuns | Should -BeTrue -Because $c
        }
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'factoryPaused'; outcome = 'refused'; text = 'The factory is paused.' }) | Should -BeFalse
        Test-SfNeedsOwnerFromTest -Reason $null | Should -BeTrue -Because 'a reason that is not an object is not known'
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'factoryPaused'; outcome = 'Refused'; text = 'The factory is paused.' }) | Should -BeTrue -Because 'an outcome outside the fixed set is not known'
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'FactoryPaused'; outcome = 'refused'; text = 'The factory is paused.' }) | Should -BeTrue -Because 'a check compares with its case'
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'ciResult'; outcome = 'refused'; text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not finish.' }) | Should -BeFalse
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'ciResult'; outcome = 'refused'; text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not pass.' }) | Should -BeTrue
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'mainGreen'; outcome = 'refused'; text = 'CI result on main: 1 of 1 runs on commit c7d2e8f did not finish.' }) | Should -BeFalse
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'securityPass'; outcome = 'refused'; text = $script:stallText }) | Should -BeTrue
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'securityPass'; outcome = 'refused'; text = $script:stallText }) -SecurityReviewerRuns | Should -BeFalse
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'securityPass'; outcome = 'refused'; text = 'Security pass: the result is not CLEAN.' }) -SecurityReviewerRuns | Should -BeTrue
    }

    # Review of SF-SECURITY-PASS-STALL-1: the guard refuses a version in
    # either direction. A later item version clears when the version in work
    # moves up; an earlier one never clears (nothing moves it back), and a
    # text the classifier cannot compare is not known.
    It 'the version row: <What>' -ForEach @(
        @{ What = 'a later item version clears'; Text = 'Version: the item is for version 1.2.0, and the factory works on version 1.1.2.'; Want = $false }
        @{ What = 'a later item version by its numbers clears'; Text = 'Version: the item is for version 1.10.0, and the factory works on version 1.9.0.'; Want = $false }
        @{ What = 'a later item version in the patch number clears'; Text = 'Version: the item is for version 1.1.3, and the factory works on version 1.1.2.'; Want = $false }
        @{ What = 'an earlier item version needs the owner'; Text = 'Version: the item is for version 1.1.0, and the factory works on version 1.1.2.'; Want = $true }
        @{ What = 'an earlier item version by its numbers needs the owner'; Text = 'Version: the item is for version 1.9.0, and the factory works on version 1.10.0.'; Want = $true }
        @{ What = 'an earlier major version needs the owner'; Text = 'Version: the item is for version 0.9.9, and the factory works on version 1.0.0.'; Want = $true }
        @{ What = 'an earlier minor version with numbers of one length needs the owner'; Text = 'Version: the item is for version 1.2.5, and the factory works on version 1.3.0.'; Want = $true }
        @{ What = 'a later minor version with numbers of one length clears'; Text = 'Version: the item is for version 1.3.0, and the factory works on version 1.2.5.'; Want = $false }
        @{ What = 'the same two versions (the guard never refuses them) need the owner'; Text = 'Version: the item is for version 1.1.2, and the factory works on version 1.1.2.'; Want = $true }
        @{ What = 'a version that is not x.y.z needs the owner'; Text = 'Version: the item is for version 1.2, and the factory works on version 1.1.2.'; Want = $true }
        @{ What = 'a text of another shape needs the owner'; Text = 'Version: the item is later.'; Want = $true }
        @{ What = 'a later version with text after it needs the owner'; Text = 'Version: the item is for version 1.2.0, and the factory works on version 1.1.2. More.'; Want = $true }
        @{ What = 'a number larger than a 32-bit number still compares, and a later one clears'; Text = 'Version: the item is for version 99999999999.0.0, and the factory works on version 1.1.2.'; Want = $false }
        @{ What = 'a leading zero does not make a number larger'; Text = 'Version: the item is for version 009.0.0, and the factory works on version 10.0.0.'; Want = $true }
        @{ What = 'a later minor version clears when the patch number is lower'; Text = 'Version: the item is for version 1.2.0, and the factory works on version 1.1.9.'; Want = $false }
    ) {
        Test-SfNeedsOwnerFromTest -Reason ([ordered]@{ check = 'version'; outcome = 'refused'; text = $Text }) | Should -Be $Want
    }

    It 'a refuse with no reason names nothing that clears: the job waits for the owner' {
        $guard = New-SfRealGuard -Change $script:noPass
        $guard.reasons = @()
        $out = Get-SfStep (New-SfStallJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'The guard refused the merge.'
    }

    It 'the table is data, and it has a row for every check of the guard-decision schema' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/guard-decision.schema.json')) | ConvertFrom-Json -AsHashtable
        $checks = @($schema.properties.reasons.items.properties.check.enum)
        $checks.Count | Should -BeGreaterThan 10 -Because 'the schema read found the checks'
        $rows = @(InModuleScope SoftwareFactory { Get-SfGuardRefusalRows })
        $rows.Count | Should -BeGreaterThan 10
        foreach ($r in $rows) {
            $r.check | Should -BeIn $checks -Because 'a row names a check of the guard'
            $r.clears | Should -BeIn @('always', 'never', 'while-security-reviewer-runs', 'while-item-version-is-later', 'test-record-step')
            $r.why | Should -Not -BeNullOrEmpty
        }
        foreach ($c in $checks) { @($rows | Where-Object { $_.check -ceq $c }).Count | Should -BeGreaterThan 0 -Because "the check $c has its class" }
    }

    It 'a cut of the words puts the reasons that need the owner first: Not known, then the other owner reasons, then the rest' {
        $words = InModuleScope SoftwareFactory {
            Get-SfGuardRefusalWords -Limit 140 -Reasons @(
                [ordered]@{ check = 'factoryPaused'; outcome = 'refused'; text = 'The factory is paused.' }
                [ordered]@{ check = 'review'; outcome = 'refused'; text = 'Review: the verdict is not SHIP.' }
                [ordered]@{ check = 'releaseStop'; outcome = 'notKnown'; text = 'Release stop: Not known.' }
                [ordered]@{ check = 'mainMergedIn'; outcome = 'refused'; text = ('v' * 60) })
        }
        $words | Should -BeExactly 'The guard refused the merge. Release stop: Not known. Review: the verdict is not SHIP. The factory is paused. The guard gave 1 more reason.'
    }

    It 'the shared fixture tests/fixtures/job-status/security-pass-stall.json is what the step table writes for the SR-06 job' {
        $out = Get-SfStep (New-SfStallJob @{ guardDecision = (New-SfRealGuard -Change $script:noPass) })
        $labels = [System.Collections.Generic.List[string]]::new()
        foreach ($l in @((New-SfStallJob).labels)) { $labels.Add($l) }
        foreach ($l in @((Get-SfDo $out 'labels')[0].add)) { $labels.Add($l) }
        $want = [ordered]@{ labels = @($labels); status = $out.Status } | ConvertTo-Json -Depth 10
        $fixture = Join-Path $script:repoRoot 'tests/fixtures/job-status/security-pass-stall.json'
        Test-Path -LiteralPath $fixture | Should -BeTrue
        $got = [System.IO.File]::ReadAllText($fixture) | ConvertFrom-Json -AsHashtable | ConvertTo-Json -Depth 10
        $got | Should -BeExactly $want
        # The node test (tests/js/app.test.js) reads this fixture through the
        # app's Your actions.
        $statusSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/job-status.schema.json'))
        Test-Json -Json ($out.Status | ConvertTo-Json -Depth 10) -Schema $statusSchema -ErrorAction SilentlyContinue | Should -BeTrue
    }

    # SF-OWNER-WAIT-REASON-1 (design section 5, Waits for the owner): a run
    # that stopped after the flag and before the status write at the guard
    # step. The step table asks for the guard again, and the status gets the
    # guard's reason. Nothing else may move while the flag is set. The
    # decisions come from the real guard, with the flag in the proof.
    Context 'the flag is set, and the status does not show the wait (SF-OWNER-WAIT-REASON-1)' {
        BeforeAll {
            $script:flagged = @('factory:ci', 'worker:pc-claude', 'round:2', 'factory:needs-owner')
            $script:byHandWords = 'The job waits for the owner.'
            function Assert-SfOnlyStatus {
                param($Out, [string]$Reason)
                $Out.Step | Should -BeExactly 'wait'
                $Out.NeedsOwner | Should -BeTrue
                $Out.Reason | Should -BeExactly $Reason
                Get-SfDoOrder $Out | Should -BeExactly 'write-status' -Because 'the flag stays, and nothing else moves'
                $Out.Status.needsOwner | Should -BeTrue
                $Out.Status.state | Should -BeExactly 'ci'
                $Out.Status.round | Should -Be 2
                $Out.Status.merge | Should -BeNullOrEmpty
                $Out.Status.reason | Should -BeExactly $Reason
            }
        }

        It 'with no decision: asks for the guard on the head commit, and gives no other action' {
            $out = Get-SfStep (New-SfStallJob @{ labels = $script:flagged })
            $out.Step | Should -BeExactly 'ask-guard'
            Get-SfDoOrder $out | Should -BeExactly 'ask-guard'
            $out.Actions[0].commit | Should -BeExactly $script:H
            $out.Status | Should -BeNullOrEmpty -Because 'no status is written before the answer'
        }

        It 'a status that shows the wait: the guard is not asked again' {
            $job = New-SfStallJob @{ labels = $script:flagged; guardDecision = (New-SfRealGuard -Change $script:noPass -Labels $script:flagged) }
            $job.statusComment = Write-SfBody (Get-SfStep $job).Status
            $job.guardDecision = $null
            $out = Get-SfStep $job
            $out.Step | Should -BeExactly 'wait'
            @($out.Actions).Count | Should -Be 0
            $out.Reason | Should -BeExactly "The guard refused the merge. $script:stallText"
        }

        It 'a refusal that needs the owner: the guard''s reason, without the refusal for the flag itself' {
            $guard = New-SfRealGuard -Change $script:noPass -Labels $script:flagged
            @($guard.reasons | ForEach-Object { $_.text }) | Should -Contain $script:byHandWords -Because 'the real guard refuses a job with the flag'
            @($guard.reasons).Count | Should -Be 2
            Assert-SfOnlyStatus (Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })) "The guard refused the merge. $script:stallText"
            @($guard.reasons).Count | Should -Be 2 -Because 'the decision itself is not changed'
        }

        It 'the owner set the flag by hand, and the guard''s answer is no owner wait (<What>): the reason does not name the guard' -ForEach @(
            @{ What = 'only the flag'; Change = $null }
            @{ What = 'the flag and the pause'; Change = { param($pr) $pr.factoryPaused = $true } }
            @{ What = 'the flag and a release stop'; Change = { param($pr) $pr.mergingStoppedForRelease = $true } }
            @{ What = 'the flag and no test record: no run is asked for'; Change = { param($pr) $pr.testRecord = @{ found = $false } } }
        ) {
            $guard = New-SfRealGuard -Change $Change -Labels $script:flagged
            $guard.decision | Should -BeExactly 'refuse'
            $job = New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard }
            $job.testRecord = @{ found = $false }
            Assert-SfOnlyStatus (Get-SfStep $job) $script:byHandWords
        }

        It 'an allow while the flag is set (mergeCall <Call>): no merge, no dispatch, and the flag stays' -ForEach @(
            @{ Call = 'allowed' }, @{ Call = 'merge-workflow' }, @{ Call = 'owner-command' }, @{ Call = 'not-allowed' }
        ) {
            # The flag was off when the proof was read, and on at the job read.
            $guard = New-SfRealGuard
            $guard.decision | Should -BeExactly 'allow'
            $job = New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard; mergeCall = $Call }
            $job.repository = 'contoso/target'
            Assert-SfOnlyStatus (Get-SfStep $job) $script:byHandWords
        }

        It 'a decision for another commit is never used: the step table asks again' {
            foreach ($change in $null, $script:noPass) {
                $guard = New-SfRealGuard -Change $change -Labels $script:flagged
                $guard.headCommit = 'e' * 40
                $out = Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })
                Get-SfDoOrder $out | Should -BeExactly 'ask-guard'
            }
        }

        It 'a guard that could not read the labels: that Not known reason stays' {
            $guard = New-SfRealGuard -Change { param($pr) $pr.labels = $null }
            $text = @($guard.reasons | Where-Object { $_.check -ceq 'waitsForOwner' -and $_.outcome -ceq 'notKnown' })[0].text
            $text | Should -Not -BeNullOrEmpty
            Assert-SfOnlyStatus (Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })) "The guard refused the merge. $text"
        }

        It 'a guard that could not read the head commit: the same reason as without the flag' {
            $noHead = { param($pr) $pr.headCommit = $null }
            $clean = Get-SfStep (New-SfStallJob @{ guardDecision = (New-SfRealGuard -Change $noHead) })
            $clean.Step | Should -BeExactly 'wait-for-owner'
            $guard = New-SfRealGuard -Change $noHead -Labels $script:flagged
            $guard.headCommit | Should -BeNullOrEmpty
            Assert-SfOnlyStatus (Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })) $clean.Reason
        }

        It 'a wait that a later run can change does not end the search for the reason: <What>' -ForEach @(
            @{ What = 'CI runs again on the head'; Change = @{ ciRuns = 'running' } }
            @{ What = 'no CI result yet on the head'; Change = @{ ciRuns = 'none' } }
            @{ What = 'no builder has room at Ready'; Change = @{ labels = @('factory:ready', 'worker:pc-claude', 'factory:needs-owner'); builderRoom = $false; workers = @() } }
            @{ What = 'the pause stops a start at Ready'; Change = @{ labels = @('factory:ready', 'worker:pc-claude', 'factory:needs-owner'); paused = $true; workers = @() } }
            @{ What = 'the reviewer runs at Review'; Change = @{ labels = @('factory:review', 'worker:pc-claude', 'round:2', 'factory:needs-owner'); verdicts = @(); workers = 'reviewer' } }
        ) {
            $c = @{ labels = $script:flagged }
            foreach ($k in $Change.Keys) { $c[$k] = $Change[$k] }
            if ($c.ciRuns -is [string]) { $c.ciRuns = @(if ($c.ciRuns -eq 'running') { @{ name = 'CI result'; event = 'push'; commit = $script:H; status = 'in_progress'; conclusion = $null; link = 'https://github.com/contoso/target/actions/runs/41' } }) }
            if ($c.workers -is [string]) { $c.workers = @((New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:H -State 'running')) }
            if ($c.labels -ccontains 'factory:review') { $c.branchRisk = @{ result = 'normal'; reason = 'x' } }
            $job = New-SfStallJob $c
            $out = Get-SfStep $job
            $out.Step | Should -BeExactly 'wait'
            $out.NeedsOwner | Should -BeTrue
            $out.Reason | Should -BeExactly $script:byHandWords
            Get-SfDoOrder $out | Should -BeExactly 'write-status'
            $out.Status.reason | Should -BeExactly $script:byHandWords
            $out.Status.needsOwner | Should -BeFalse -Because 'needsOwner true ends the search for the reason'
            $job.statusComment = Write-SfBody $out.Status
            @((Get-SfStep $job).Actions).Count | Should -Be 0 -Because 'nothing changed, so nothing is written again'
        }

        It 'a guard refusal that a run, a worker or the next read ends does not end the search: <What>' -ForEach @(
            @{ What = 'CI result on main did not finish'; Change = { param($pr) $pr.mainCiResult.runs[0].status = 'in_progress'; $pr.mainCiResult.runs[0].conclusion = $null } }
            @{ What = 'the same, and the pause'; Change = { param($pr) $pr.factoryPaused = $true; $pr.mainCiResult.runs[0].status = 'in_progress'; $pr.mainCiResult.runs[0].conclusion = $null } }
            @{ What = 'main moved'; Change = { param($pr) $pr.mergeBaseCommit = ('9' * 40); $pr.testRecord.baseCommit = ('9' * 40) } }
        ) {
            $job = New-SfStallJob @{ labels = $script:flagged; guardDecision = (New-SfRealGuard -Change $Change -Labels $script:flagged) }
            $out = Get-SfStep $job
            $out.Reason | Should -BeExactly $script:byHandWords
            $out.Status.needsOwner | Should -BeFalse
            Get-SfDoOrder $out | Should -BeExactly 'write-status'
            $job.statusComment = Write-SfBody $out.Status
            @((Get-SfStep $job).Actions).Count | Should -Be 0
            $job.guardDecision = $null
            (Get-SfStep $job).Step | Should -BeExactly 'ask-guard'
        }

        It 'an item for a later version ends the search: it can wait for days, and the guard is not asked in each run' {
            $guard = New-SfRealGuard -Change { param($pr) $pr.version.itemVersion = '1.2.0' } -Labels $script:flagged
            Assert-SfOnlyStatus (Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })) $script:byHandWords
        }

        It 'a state that the step table does not move (<State>) ends the search' -ForEach @(@{ State = 'to-sort' }, @{ State = 'stopped' }) {
            $job = New-SfStallJob @{ labels = @("factory:$State", 'worker:pc-claude', 'factory:needs-owner') }
            $job.facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The job facts are on the job ticket. The job waits for the intake answer of the decider.' }
            $out = Get-SfStep $job
            $out.Reason | Should -BeExactly $script:byHandWords
            $out.Status.needsOwner | Should -BeTrue
        }

        It 'a step that nothing does while the flag is on (<Step>) ends the search' -ForEach @(
            @{ Step = 'open-pull-request'; State = 'review'; Pull = 'open' }
            @{ Step = 'record-merge'; State = 'ci'; Pull = 'merged' }
        ) {
            $job = New-SfStallJob @{ labels = @("factory:$State", 'worker:pc-claude', 'round:2') }
            $job.pullRequest.state = $Pull
            $job.branchRisk = @{ result = 'normal'; reason = 'x' }
            (Get-SfStep $job).Step | Should -BeExactly $Step -Because 'without the flag this is the step'
            $job.labels = @($job.labels) + 'factory:needs-owner'
            $out = Get-SfStep $job
            $out.Reason | Should -BeExactly $script:byHandWords
            Get-SfDoOrder $out | Should -BeExactly 'write-status'
            $out.Status.needsOwner | Should -BeTrue
            $out.Status.state | Should -BeExactly $State
            $out.Status.merge | Should -BeNullOrEmpty
        }

        It 'at Merged nothing is written: the status needs its merge record' {
            $out = Get-SfStep (New-SfStallJob @{ labels = @('factory:merged', 'worker:pc-claude', 'round:2', 'factory:needs-owner') })
            $out.Step | Should -BeExactly 'wait'
            @($out.Actions).Count | Should -Be 0
        }

        # Changed on purpose by SF-READ-WAIT-TIME-1: past its limit a failed
        # read sets its own mark. It never sets needsOwner, so it never ends
        # the search for the reason.
        It 'failed reads under and past their limit: the count and the mark are written, needsOwner stays false, and a good read asks the guard and gives its reason' {
            $job = New-SfStallJob @{ labels = $script:flagged; failedReads = @('the branch') }
            $began = $job.now
            foreach ($n in 1..4) {
                $job.now = $began.AddMinutes(61 * ($n - 1))
                $out = Get-SfStep $job
                $out.Step | Should -BeExactly 'read-wait'
                $out.Wait | Should -BeTrue
                $out.NeedsOwner | Should -BeTrue -Because 'the label is on'
                $out.Status.failedReadRuns | Should -Be ([Math]::Min($n, 3))
                $out.Status.needsOwner | Should -BeFalse
                [bool]$out.Status.readWaitAt | Should -Be ($n -ge 3)
                $out.Reason | Should -BeLike '*could not read the branch.*The job also waits for the owner. When all reads work, the next run for the job looks for the reason of that wait.'
                $out.Reason | Should -Not -BeLike '*goes on by itself*'
                $out.Reason | Should -Not -BeLike '*waits for the next run*'
                if ($n -lt 4) { Get-SfDoOrder $out | Should -BeExactly 'write-status' } else { @($out.Actions).Count | Should -Be 0 }
                $job.statusComment = Write-SfBody $out.Status
                # A good read after each of them goes on with the search.
                $good = New-SfStallJob @{ labels = $script:flagged; statusComment = $job.statusComment }
                Get-SfDoOrder (Get-SfStep $good) | Should -BeExactly 'ask-guard'
                $good.guardDecision = New-SfRealGuard -Change $script:noPass -Labels $script:flagged
                $kept = Get-SfStep $good
                Assert-SfOnlyStatus $kept "The guard refused the merge. $script:stallText"
                $kept.Status.failedReadRuns | Should -Be 0
                $kept.Status.failedReadSince | Should -BeNullOrEmpty
                $kept.Status.readWaitAt | Should -BeNullOrEmpty
            }
        }

        It 'the reads work after the mark, and the answer is a wait that a later run can change: the mark goes in one write, and the search goes on' {
            $job = New-SfStallJob @{ labels = $script:flagged; failedReads = @('the branch'); now = [DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero) }
            foreach ($n in 1..3) { $job.statusComment = Write-SfBody (Get-SfStep $job).Status; $job.now = $job.now.AddMinutes(61) }
            (Read-SfBody $job.statusComment).Status.readWaitAt | Should -Not -BeNullOrEmpty
            $job.failedReads = @()
            $job.ciRuns = @()
            $out = Get-SfStep $job
            Get-SfDoOrder $out | Should -BeExactly 'write-status'
            $out.Status.needsOwner | Should -BeFalse
            $out.Status.readWaitAt | Should -BeNullOrEmpty
            $out.Status.reason | Should -BeExactly $script:byHandWords
            $job.statusComment = Write-SfBody $out.Status
            @((Get-SfStep $job).Actions).Count | Should -Be 0
        }

        It 'a part that the coordinator cannot read is no failed read: beside a failed read it is the reason of the wait' {
            $out = Get-SfStep (New-SfStallJob @{ labels = $script:flagged; failedReads = @('the branch'); readErrors = @('the verdict records') })
            Assert-SfOnlyStatus $out 'Not known: the coordinator could not read the verdict records.'
        }

        It 'another refusal of the check waitsForOwner stays: only the refusal for the flag itself is left out' {
            $guard = New-SfRealGuard -Change $script:noPass -Labels $script:flagged
            foreach ($r in $guard.reasons) { if ($r.check -ceq 'waitsForOwner') { $r.text = 'Another text.' } }
            (Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })).Reason | Should -BeLike '*Another text.*'
        }

        # The merge with SF-OWNER-LABEL-RULE-1. The label is off, and another
        # account removed it: the guard says so in its second text.
        Context 'another account removed the label, and the status does not show the wait' {
            BeforeAll {
                $script:notice = InModuleScope SoftwareFactory { Get-SfOwnerWaitRemovedWords }
                $script:removedRules = [ordered]@{ ownerWait = $true; round = $null; workType = $null }
                $script:removedPass = { param($pr) $pr.securityPass = @{ found = $false }; $pr.ownerWait = $true }
                function Assert-SfSetAgain {
                    param($Out, [string]$Reason)
                    $Out.Step | Should -BeExactly 'wait-for-owner'
                    Get-SfDoOrder $Out | Should -BeExactly 'labels,write-status' -Because 'the label goes on again, and nothing else moves'
                    @($Out.Actions[0].add) | Should -Be @('factory:needs-owner')
                    @($Out.Actions[0].remove).Count | Should -Be 0
                    $Out.Status.needsOwner | Should -BeTrue
                    $Out.Status.merge | Should -BeNullOrEmpty
                    $Out.Status.reason | Should -BeExactly $Reason
                }
            }

            It 'the guard is asked first, and the notice and the guard''s reason are there one time each' {
                $job = New-SfStallJob @{ labelRules = $script:removedRules }
                $ask = Get-SfStep $job
                $ask.Step | Should -BeExactly 'ask-guard'
                Get-SfDoOrder $ask | Should -BeExactly 'ask-guard'
                $ask.Actions[0].commit | Should -BeExactly $script:H
                $job.guardDecision = New-SfRealGuard -Change $script:removedPass
                @($job.guardDecision.reasons).Count | Should -Be 2 -Because 'the real guard also refuses for the removed label'
                $out = Get-SfStep $job
                Assert-SfSetAgain $out "$script:notice The reason was: The guard refused the merge. $script:stallText"
                # A second removal, now with the wait in the status comment.
                $job.statusComment = Write-SfBody $out.Status
                $job.guardDecision = $null
                $again = Get-SfStep $job
                Get-SfDoOrder $again | Should -BeExactly 'labels' -Because 'the text of the status comment is the same, and the guard is not asked'
            }

            It 'no other reason (<What>): the notice alone, and no merge' -ForEach @(
                @{ What = 'the guard refuses only for the removed label'; Change = { param($pr) $pr.ownerWait = $true } }
                @{ What = 'the guard allows'; Change = $null }
            ) {
                $job = New-SfStallJob @{ labelRules = $script:removedRules; guardDecision = (New-SfRealGuard -Change $Change); mergeCall = 'merge-workflow' }
                Assert-SfSetAgain (Get-SfStep $job) $script:notice
            }

            It 'the reason needs the scripts: they are asked for first, then the reason stays after the notice' {
                $job = New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude'); labelRules = $script:removedRules }
                $job.Remove('workerScripts')
                Get-SfDoOrder (Get-SfStep $job) | Should -BeExactly 'ask-scripts'
                $job.workerScripts = @{ builder = @{ result = 'missing'; reason = 'A script is missing.' } }
                $plain = New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude'); workerScripts = $job.workerScripts }
                $why = (Get-SfStep $plain).Reason
                (Get-SfStep $plain).Step | Should -BeExactly 'wait-for-owner'
                Assert-SfSetAgain (Get-SfStep $job) "$script:notice The reason was: $why"
            }

            It 'an owner wait that is Not known (<Value>) is no removal by another account: the guard is not asked' -ForEach @(@{ Value = $null }, @{ Value = 'true' }) {
                $out = Get-SfStep (New-SfStallJob @{ labelRules = [ordered]@{ ownerWait = $Value; round = $null; workType = $null } })
                $out.Step | Should -BeExactly 'wait-for-owner'
                $out.Reason | Should -BeLike 'Not known:*who changed the labels*'
            }

            It 'the label was on at the job read and off at the proof: the guard''s words for the removal are left out' {
                $job = New-SfStallJob @{ labels = $script:flagged; guardDecision = (New-SfRealGuard -Change $script:removedPass) }
                Assert-SfOnlyStatus (Get-SfStep $job) "The guard refused the merge. $script:stallText"
                $job.guardDecision = New-SfRealGuard -Change { param($pr) $pr.ownerWait = $true }
                Assert-SfOnlyStatus (Get-SfStep $job) $script:byHandWords
            }
        }

        It 'a decision in another shape, or with another decision word, is Not known, also when its only refusal is the flag' {
            $guard = New-SfRealGuard -Labels $script:flagged
            @($guard.reasons).Count | Should -Be 1
            $guard.schemaVersion = 2
            Assert-SfOnlyStatus (Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })) 'Not known: the guard decision does not match the guard-decision schema.'
            $guard = New-SfRealGuard -Labels $script:flagged
            $guard.decision = 'maybe'
            Assert-SfOnlyStatus (Get-SfStep (New-SfStallJob @{ labels = $script:flagged; guardDecision = $guard })) 'Not known: the guard decision is not allow or refuse.'
        }

        It 'a failed test record would start a builder: no builder, no ask for the scripts, and the flag stays' {
            # An ask for the scripts after the guard's decision would not end:
            # the scripts step drops the decision (SF-GUARD-SCRIPTS-LOOP-1).
            $record = @{ found = $true; verdict = 'FAILS ON HEAD'; commit = $script:H; link = 'https://github.com/contoso/target/issues/7#issuecomment-901' }
            $guard = New-SfRealGuard -Change { param($pr) $pr.testRecord.verdict = 'FAILS ON HEAD' } -Labels $script:flagged
            $job = New-SfStallJob @{ guardDecision = $guard }
            $job.testRecord = $record
            $job.Remove('workerScripts')
            (Get-SfStep $job).Step | Should -BeExactly 'ask-scripts' -Because 'without the flag this job starts a builder'
            $job.labels = $script:flagged
            Assert-SfOnlyStatus (Get-SfStep $job) $script:byHandWords
        }
    }

    Context 'kill and resume at the flag write (hard rule 3)' {
        BeforeAll {
            function Invoke-SfStallLife {
                <#
                    Runs the SR-06 job at CI as the coordinator does: each run
                    reads the job fresh with no guard decision, asks the real
                    guard when the step table asks for it (with the job's
                    labels in the proof), and does the actions in order. The
                    action numbered -KillAt (over the whole life) is not done,
                    and the run stops there. Ends when a run has no action; at
                    most 6 runs, then it throws.
                #>
                param([int]$KillAt = 0)
                $world = @{ labels = [System.Collections.Generic.List[string]]::new(); statusComment = $null; actions = 0; writes = 0; asks = 0 }
                foreach ($l in @('factory:ci', 'worker:pc-claude', 'round:2')) { $world.labels.Add($l) }
                $killed = $false
                for ($run = 0; $run -lt 6; $run++) {
                    $job = New-SfStallJob @{ labels = @($world.labels); statusComment = $world.statusComment }
                    $out = Get-SfStep $job
                    if (@($out.Actions | Where-Object { $_.do -eq 'ask-guard' }).Count) {
                        $world.asks++
                        $job.guardDecision = New-SfRealGuard -Change $script:noPass -Labels @($world.labels)
                        $out = Get-SfStep $job
                    }
                    $todo = @($out.Actions | Where-Object { $_.do -ne 'ask-guard' })
                    if (-not $todo.Count) { $world['last'] = $out; return $world }
                    foreach ($a in $todo) {
                        $world.actions++
                        if (-not $killed -and $world.actions -eq $KillAt) { $killed = $true; break }
                        switch ($a.do) {
                            'labels' { foreach ($r in @($a.remove)) { [void]$world.labels.Remove($r) }; foreach ($n in @($a.add)) { if (-not $world.labels.Contains($n)) { $world.labels.Add($n) } } }
                            'write-status' { $world.statusComment = Write-SfBody $a.status; $world.writes++ }
                            default { throw "the SR-06 job must not $($a.do)" }
                        }
                    }
                }
                throw "the job did not settle after the stop at action $KillAt"
            }
            $script:stallClean = Invoke-SfStallLife
        }

        It 'the clean life: one run writes the flag, then the status; the next run writes nothing' {
            $w = $script:stallClean
            $w.actions | Should -Be 2
            $w.writes | Should -Be 1
            @($w.labels) | Should -Contain 'factory:needs-owner'
            $st = (Read-SfBody $w.statusComment).Status
            $st.needsOwner | Should -BeTrue
            $st.state | Should -BeExactly 'ci'
            $st.reason | Should -BeExactly "The guard refused the merge. $script:stallText"
            $w.last.Step | Should -BeExactly 'wait'
            $w.last.NeedsOwner | Should -BeTrue
        }

        It 'a life stopped before action <K> ends with the flag, the state CI and a status that shows the wait' -ForEach @(@{ K = 1 }, @{ K = 2 }) {
            $w = Invoke-SfStallLife -KillAt $K
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly (@($script:stallClean.labels | Sort-Object) -join ',')
            $w.writes | Should -Be 1 -Because 'one status write, wherever the run stopped'
            $st = (Read-SfBody $w.statusComment).Status
            $clean = (Read-SfBody $script:stallClean.statusComment).Status
            $st.needsOwner | Should -BeTrue
            $st.state | Should -BeExactly 'ci'
            # SF-OWNER-WAIT-REASON-1: a stop after the flag and before the
            # status write (K 2) keeps the guard's reason too.
            $st.reason | Should -BeExactly "The guard refused the merge. $script:stallText"
            ($st | ConvertTo-Json -Depth 5 -Compress) | Should -BeExactly ($clean | ConvertTo-Json -Depth 5 -Compress)
            $w.last.Step | Should -BeExactly 'wait'
        }
    }
}

# SF-TEST-RECORD-WRITER-1 (design section 5, The test record step): when the
# guard refuses only for reasons that clear, and one reason is of the class
# "the test record step", the step table asks for the test record run on the
# head commit, or sends the job back to the builder with the test record.
# The guard decisions come from the real guard on the merge-proof sample, so
# a change of a guard text that the table reads makes these tests fail.
Describe 'the step table: the test record step (SF-TEST-RECORD-WRITER-1)' {

    BeforeAll {
        $script:trProof = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/merge-proof.json'))
        $script:TH = (ConvertFrom-Json -InputObject $script:trProof -AsHashtable).headCommit
        $script:TBase = (ConvertFrom-Json -InputObject $script:trProof -AsHashtable).mergeBaseCommit
        $script:TOld = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a'
        $script:trLink = 'https://github.com/contoso/target/issues/7#issuecomment-901'

        function New-SfTrGuard {
            <# The real guard's decision on the merge-proof sample after -Change, with the job's labels in the proof. #>
            param([scriptblock]$Change = $null, [string[]]$Labels = @('factory:ci', 'worker:pc-claude', 'round:2'))
            $proof = ConvertFrom-Json -InputObject $script:trProof -AsHashtable
            $proof.labels = @($Labels)
            if ($Change) { & $Change $proof }
            Test-SfMergeAllowed -ProofJson (ConvertTo-Json -InputObject $proof -Depth 30) | ConvertFrom-Json -AsHashtable
        }
        function New-SfTrRecord {
            <# A test record as Get-SfJobRecord gives it. #>
            param([string]$Verdict, [string]$Commit = $script:TH)
            [ordered]@{ found = $true; verdict = $Verdict; commit = $Commit; base = $script:TBase; login = 'contoso-test-runner[bot]'; app = 'contoso-test-runner'; id = 901; link = $script:trLink }
        }
        function New-SfTrJob {
            <# A job at CI with every proof the step table reads for the sample's head commit. #>
            param([hashtable]$Change = @{})
            $base = @{
                labels      = @('factory:ci', 'worker:pc-claude', 'round:2')
                branch      = @{ head = $script:TH }
                pullRequest = @{ number = 42; state = 'open'; head = $script:TH; mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/42' }
                ciRuns      = @((New-SfRun -Commit $script:TH -RunEvent 'push' -Id 41), (New-SfRun -Commit $script:TH -RunEvent 'pull_request' -Id 42))
                verdicts    = @((New-SfVerdict -Commit $script:TH -Id 51))
                workers     = @((New-SfWorker -Round 2 -StartCommit $script:B), (New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:TH))
                testRecord  = [ordered]@{ found = $false }
            }
            foreach ($k in $Change.Keys) { $base[$k] = $Change[$k] }
            New-SfJob $base
        }
        # The guard's proof with a test record of -Verdict on -Commit.
        function Get-SfTrChange {
            param([string]$Verdict, [string]$Commit = $script:TH)
            { param($pr) $pr.testRecord.verdict = $Verdict; $pr.testRecord.commit = $Commit }.GetNewClosure()
        }
        $script:trNone = { param($pr) $pr.testRecord = @{ found = $false } }
        $script:askTail = ' The coordinator asks for the test record run on the head commit.'
        function Test-SfNeedsOwnerFromTrTest {
            param($Reason)
            InModuleScope SoftwareFactory -Parameters @{ r = $Reason } { param($r) Test-SfGuardRefusalNeedsOwner -Reason $r }
        }
        function Test-SfTrStepFromTest {
            param($Reason)
            InModuleScope SoftwareFactory -Parameters @{ r = $Reason } { param($r) Test-SfGuardRefusalIsTestRecordStep -Reason $r }
        }
    }

    It 'no test record: asks for the test record run on the head commit, once, and the job stays at CI with no label change' {
        $guard = New-SfTrGuard -Change $script:trNone
        @($guard.reasons | ForEach-Object { "$($_.check):$($_.outcome)" }) | Should -Be @('testRecord:refused') -Because 'the real guard makes exactly this one refusal'
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'ask-test-run'
        $out.Wait | Should -BeFalse
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -BeExactly 'ask-test-run,write-status'
        (Get-SfDo $out 'ask-test-run')[0].commit | Should -BeExactly $script:TH
        $out.Reason | Should -BeExactly ("The guard refused the merge. $($guard.reasons[0].text)" + $script:askTail)
        $out.Status.state | Should -BeExactly 'ci'
        $out.Status.round | Should -Be 2
        $out.Status.needsOwner | Should -BeFalse
    }

    It 'a test record on an older commit never sends the job back, it asks for the run on the head: <Verdict>' -ForEach @(
        @{ Verdict = 'PROVEN' }, @{ Verdict = 'PASSES ON BASE' }, @{ Verdict = 'FAILS ON HEAD' }, @{ Verdict = 'NO TEST' }
    ) {
        $guard = New-SfTrGuard -Change (Get-SfTrChange -Verdict $Verdict -Commit $script:TOld)
        $guard.decision | Should -BeExactly 'refuse'
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict $Verdict -Commit $script:TOld) })
        $out.Step | Should -BeExactly 'ask-test-run' -Because 'old evidence never moves the job'
        (Get-SfDo $out 'ask-test-run')[0].commit | Should -BeExactly $script:TH
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    It 'a test record on the head commit that says <Verdict>: back to the builder with the record, round + 1' -ForEach @(
        @{ Verdict = 'PASSES ON BASE' }, @{ Verdict = 'FAILS ON HEAD' }, @{ Verdict = 'NO TEST' }
    ) {
        $guard = New-SfTrGuard -Change (Get-SfTrChange -Verdict $Verdict)
        @($guard.reasons | ForEach-Object { "$($_.check):$($_.outcome)" }) | Should -Be @('testRecord:refused')
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict $Verdict) })
        $out.Step | Should -BeExactly 'back-to-builder'
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -BeExactly 'labels,start-worker,write-status' -Because 'the labels first, then the worker, then the status (hard rule 3)'
        $labelsDo = (Get-SfDo $out 'labels')[0]
        @($labelsDo.add) | Should -Be @('factory:building', 'round:3')
        @($labelsDo.remove) | Should -Be @('factory:ci', 'round:2')
        $start = (Get-SfDo $out 'start-worker')[0]
        $start.kind | Should -BeExactly 'builder'
        $start.round | Should -Be 3
        $start.startCommit | Should -BeExactly $script:TH
        @($start.findings) | Should -Be @($script:trLink)
        $out.Reason | Should -BeExactly "The test record on the head commit says $Verdict. The coordinator started the builder for round 3 of 3."
        $out.Status.state | Should -BeExactly 'building'
        $out.Status.round | Should -Be 3
    }

    It 'the builder starts with every finding on the head commit: each fix verdict first, then the test record' {
        $findings = InModuleScope SoftwareFactory -Parameters @{ h = $script:TH; rec = (New-SfTrRecord -Verdict 'FAILS ON HEAD'); l = $script:link } {
            param($h, $rec, $l)
            Get-SfFindingsOnCommit -Verdicts @(@{ kind = 'reviewer'; verdict = 'fix'; commit = $h; link = "${l}5"; trusted = $true }) -Runs @() -Kinds @('reviewer') -Commit $h -TestRecord $rec
        }
        @($findings) | Should -Be @("$($script:link)5", $script:trLink)
        $none = InModuleScope SoftwareFactory -Parameters @{ h = $script:TH; rec = (New-SfTrRecord -Verdict 'PROVEN') } { param($h, $rec) Get-SfFindingsOnCommit -Verdicts @() -Runs @() -Kinds @('reviewer') -Commit $h -TestRecord $rec }
        @($none).Count | Should -Be 0 -Because 'a PROVEN record is no finding'
        $old = InModuleScope SoftwareFactory -Parameters @{ h = $script:TH; rec = (New-SfTrRecord -Verdict 'NO TEST' -Commit $script:TOld) } { param($h, $rec) Get-SfFindingsOnCommit -Verdicts @() -Runs @() -Kinds @('reviewer') -Commit $h -TestRecord $rec }
        @($old).Count | Should -Be 0 -Because 'a record on another commit is no finding for this commit'
    }

    It 'a test record that is not PROVEN in round 3: the job waits for the owner, and round 4 does not start' {
        $guard = New-SfTrGuard -Change (Get-SfTrChange -Verdict 'FAILS ON HEAD') -Labels @('factory:ci', 'worker:pc-claude', 'round:3')
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict 'FAILS ON HEAD'); labels = @('factory:ci', 'worker:pc-claude', 'round:3') })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'The test record on the head commit says FAILS ON HEAD in round 3 of 3. Round 4 does not start.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
    }

    It 'a worker that runs for the job: the job waits, and no builder starts' {
        $guard = New-SfTrGuard -Change (Get-SfTrChange -Verdict 'NO TEST')
        $workers = @((New-SfWorker -Round 2 -StartCommit $script:B), (New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:TH -State 'running'))
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict 'NO TEST'); workers = $workers })
        $out.Step | Should -BeExactly 'wait'
        $out.Reason | Should -BeExactly 'A worker runs for this job.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    # SF-RUNNING-WORKER-NO-END-1: this wait ends at the time limit of the
    # worker. A reviewer pushes nothing, so past its limit the builder starts.
    # A builder past its limit can still push, so the job waits for the owner.
    It 'a <Kind> past its time limit does not keep that wait: the step is <Step>' -ForEach @(
        @{ Kind = 'reviewer'; Step = 'back-to-builder'; Starts = 1 }
        @{ Kind = 'security-reviewer'; Step = 'back-to-builder'; Starts = 1 }
        @{ Kind = 'builder'; Step = 'wait-for-owner'; Starts = 0 }
    ) {
        $guard = New-SfTrGuard -Change (Get-SfTrChange -Verdict 'NO TEST')
        $late = New-SfWorker -Kind $Kind -Round 2 -StartCommit $script:TH -State 'running'
        $job = New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict 'NO TEST'); workers = @((New-SfWorker -Round 2 -StartCommit $script:B), $late) }
        (Get-SfStep $job).Step | Should -BeExactly 'wait'
        # The reader's words for a worker past its limit (Add-SfWorkerTimeLimit).
        $late['state'] = 'failed'; $late['pastLimit'] = $true; $late['limitMinutes'] = 1440
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly $Step
        (Get-SfDo $out 'start-worker').Count | Should -Be $Starts
    }

    It 'a risky job whose builder runs on a GitHub-hosted runner: the test record sends it back to no builder, and the job waits for the owner (SF-ROUTE-RISK-LABEL-1)' {
        # The guard's decision comes from the labels with no risk label, so
        # its one refusal is the test record. The job's own labels hold
        # risk:risky: the branch risk step wrote it after routing.
        $guard = New-SfTrGuard -Change (Get-SfTrChange -Verdict 'NO TEST')
        $labels = @('factory:ci', 'worker:pc-claude', 'round:2', 'risk:risky')
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict 'NO TEST'); labels = $labels; builderPlace = 'github-hosted-runner' })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly $script:runnerPlaceWords
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        # The same job with its builder on the PC goes back to the builder.
        (Get-SfStep (New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict 'NO TEST'); labels = $labels; builderPlace = 'pc' })).Step | Should -BeExactly 'back-to-builder'
    }

    It 'the test record sends the job back to a builder only with its scripts (SF-WORKTYPE-SCRIPTS-GATE-1)' {
        $guard = New-SfTrGuard -Change (Get-SfTrChange -Verdict 'NO TEST')
        $base = @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict 'NO TEST') }
        (Get-SfStep (New-SfTrJob $base)).Step | Should -BeExactly 'back-to-builder'
        # No answer: the step asks for the builder's scripts, and writes nothing.
        $job = New-SfTrJob $base
        $job.Remove('workerScripts')
        $ask = Get-SfStep $job
        $ask.Step | Should -BeExactly 'ask-scripts'
        @($ask.Actions).Count | Should -Be 1
        @($ask.Actions[0].kinds) | Should -Be @('builder')
        # A missing script: the job waits for the owner, and no builder starts.
        $missing = [ordered]@{ result = 'missing'; reason = 'The coordinator starts no builder. M.' }
        $out = Get-SfStep (New-SfTrJob ($base + @{ workerScripts = (New-SfScriptsAnswers @{ builder = $missing }) }))
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'The coordinator starts no builder. M.'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        $out.Status.state | Should -BeExactly 'ci'
    }

    It 'a test record the coordinator could not read: the job waits for the owner: <What>' -ForEach @(
        @{ What = 'the reader gave $null'; Record = $null; Drop = $false }
        @{ What = 'the job has no testRecord key'; Record = $null; Drop = $true }
        @{ What = 'found is text'; Record = @{ found = 'true' }; Drop = $false }
        @{ What = 'the record is a list'; Record = @(1, 2); Drop = $false }
    ) {
        $guard = New-SfTrGuard -Change $script:trNone
        $job = New-SfTrJob @{ guardDecision = $guard; testRecord = $Record }
        if ($Drop) { $job.Remove('testRecord') }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly 'Not known: the coordinator could not read the test record of the job ticket.'
        (Get-SfDo $out 'ask-test-run').Count | Should -Be 0
    }

    It 'a record on the head commit that came after the guard read: <What>' -ForEach @(
        @{ What = 'PROVEN waits, and the next run asks the guard again'; Verdict = 'PROVEN'; Step = 'wait'; Reason = 'The test record on the head commit says PROVEN. The next run asks the guard again.' }
        @{ What = 'a verdict outside the four is Not known'; Verdict = 'proven'; Step = 'wait-for-owner'; Reason = 'Not known: the test record on the head commit gives a verdict that the step table does not know.' }
    ) {
        $guard = New-SfTrGuard -Change $script:trNone
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard; testRecord = (New-SfTrRecord -Verdict $Verdict) })
        $out.Step | Should -BeExactly $Step
        $out.Reason | Should -BeExactly $Reason
        (Get-SfDo $out 'ask-test-run').Count | Should -Be 0
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'a reason that needs the owner beside a test record reason: the job waits for the owner, and asks for no run' {
        $guard = New-SfTrGuard -Change { param($pr) $pr.testRecord = @{ found = $false }; $pr.review.verdict = 'FIX FIRST' }
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'wait-for-owner'
        (Get-SfDo $out 'ask-test-run').Count | Should -Be 0
    }

    It 'a reason that clears by itself beside a test record reason: the step table still asks for the run' {
        $guard = New-SfTrGuard -Change { param($pr) $pr.testRecord = @{ found = $false }; $pr.mergingStoppedForRelease = $true }
        @($guard.reasons).Count | Should -Be 2
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = $guard })
        $out.Step | Should -BeExactly 'ask-test-run'
    }

    It 'the pause stops the ask for the run as it stops a worker start: <What>' -ForEach @(
        @{ What = 'paused'; Paused = $true; Step = 'wait'; Reason = 'The factory is paused. The coordinator asks for no test record run.' }
        @{ What = 'pause Not known'; Paused = $null; Step = 'wait-for-owner'; Reason = 'Pause: Not known. The pause counts only from a label change by an owner, on the control issue that the settings file names. The coordinator asks for no test record run.' }
    ) {
        $out = Get-SfStep (New-SfTrJob @{ guardDecision = (New-SfTrGuard -Change $script:trNone); paused = $Paused })
        $out.Step | Should -BeExactly $Step
        $out.Reason | Should -BeExactly $Reason
        (Get-SfDo $out 'ask-test-run').Count | Should -Be 0
    }

    It 'the classes of the test record reasons: <What>' -ForEach @(
        @{ What = 'no record'; Text = 'Test record: the branch changes a path that needs a test record, and the job ticket has none.'; Step = $true }
        @{ What = 'PROVEN for another commit'; Text = 'Test record: the PROVEN verdict is for commit 9a1e5c7, not for the head commit 3f6c1a9.'; Step = $true }
        @{ What = 'PASSES ON BASE'; Text = 'Test record: each new or changed test passed on the base commit c7d2e8f. At least one must fail on that commit.'; Step = $true }
        @{ What = 'FAILS ON HEAD'; Text = 'Test record: a new or changed test failed on commit 3f6c1a9.'; Step = $true }
        @{ What = 'NO TEST'; Text = 'Test record: commit 3f6c1a9 adds or changes no test, and the branch changes a path that needs a test record.'; Step = $true }
        @{ What = 'another base commit'; Text = 'Test record: the record is for the base commit 5e8b2d4, not for the merge base c7d2e8f of the pull request.'; Step = $false }
        @{ What = 'a verdict outside the four'; Text = 'Test record: the verdict is not PROVEN.'; Step = $false }
        @{ What = 'a source that is not trusted'; Text = 'Test record: the record is not from a trusted test record source.'; Step = $false }
        @{ What = 'the start of PROVEN for another commit with another start'; Text = 'Text record: the PROVEN verdict is for commit 9a1e5c7, not for the head commit 3f6c1a9.'; Step = $false }
        @{ What = 'the start of FAILS ON HEAD with text after it'; Text = 'Test record: a new or changed test failed on commit 3f6c1a9. More.'; Step = $false }
        @{ What = 'the end of PASSES ON BASE with another start'; Text = 'Other: each new or changed test passed. At least one must fail on that commit.'; Step = $false }
    ) {
        $reason = [ordered]@{ check = 'testRecord'; outcome = 'refused'; text = $Text }
        Test-SfTrStepFromTest -Reason $reason | Should -Be $Step
        Test-SfNeedsOwnerFromTrTest -Reason $reason | Should -Be (-not $Step)
    }

    It 'a test record text under another check, or a Not known outcome, is not the test record step' {
        Test-SfTrStepFromTest -Reason ([ordered]@{ check = 'review'; outcome = 'refused'; text = 'Test record: the branch changes a path that needs a test record, and the job ticket has none.' }) | Should -BeFalse
        Test-SfTrStepFromTest -Reason ([ordered]@{ check = 'testRecord'; outcome = 'notKnown'; text = 'Test record: the branch changes a path that needs a test record, and the job ticket has none.' }) | Should -BeFalse
        Test-SfTrStepFromTest -Reason $null | Should -BeFalse
    }

    Context 'kill and resume (hard rule 3)' {
        BeforeAll {
            function Invoke-SfTrLife {
                <#
                    Runs the job at CI as the coordinator does. Each run reads
                    the job fresh, asks the real guard when the step table asks
                    for it, and does the actions in order. ask-test-run sends a
                    dispatch only when no run for the head commit is in the
                    list. After each run the test record run ends and posts its
                    record (-Verdict on the head) if it was asked for. The
                    action numbered -KillAt (over the whole life) is not done,
                    and the run stops there. Ends when a run has no action
                    other than a status write; at most 8 runs.
                #>
                param([int]$KillAt = 0, [string]$Verdict = 'PASSES ON BASE')
                $world = @{ labels = [System.Collections.Generic.List[string]]::new(); statusComment = $null; actions = 0; dispatches = 0; starts = 0; runs = 0; record = $null; builders = [System.Collections.Generic.List[object]]::new() }
                foreach ($l in @('factory:ci', 'worker:pc-claude', 'round:2')) { $world.labels.Add($l) }
                $killed = $false
                for ($run = 0; $run -lt 8; $run++) {
                    $rec = if ($world.record) { $world.record } else { [ordered]@{ found = $false } }
                    $workers = @((New-SfWorker -Round 2 -StartCommit $script:B), (New-SfWorker -Kind 'reviewer' -Round 2 -StartCommit $script:TH)) + @($world.builders)
                    $job = New-SfTrJob @{ labels = @($world.labels); statusComment = $world.statusComment; testRecord = $rec; workers = $workers }
                    $out = Get-SfStep $job
                    if (@($out.Actions | Where-Object { $_.do -eq 'ask-guard' }).Count) {
                        $change = if ($world.record) { Get-SfTrChange -Verdict $Verdict } else { $script:trNone }
                        $job.guardDecision = New-SfTrGuard -Change $change -Labels @($world.labels)
                        $out = Get-SfStep $job
                    }
                    $todo = @($out.Actions | Where-Object { $_.do -ne 'ask-guard' })
                    if (-not @($todo | Where-Object { $_.do -ne 'write-status' }).Count -and $out.Wait) {
                        foreach ($a in $todo) { $world.statusComment = Write-SfBody $a.status }
                        $world['last'] = $out
                        return $world
                    }
                    foreach ($a in $todo) {
                        $world.actions++
                        if (-not $killed -and $world.actions -eq $KillAt) { $killed = $true; break }
                        switch ($a.do) {
                            'labels' { foreach ($r in @($a.remove)) { [void]$world.labels.Remove($r) }; foreach ($n in @($a.add)) { if (-not $world.labels.Contains($n)) { $world.labels.Add($n) } } }
                            'write-status' { $world.statusComment = Write-SfBody $a.status }
                            'ask-test-run' { if ($world.runs -eq 0) { $world.runs++; $world.dispatches++ } }
                            'start-worker' { $world.starts++; $world.builders.Add((New-SfWorker -Round ([int]$a.round) -StartCommit $a.startCommit -State 'running')) }
                            default { throw "the job must not $($a.do)" }
                        }
                    }
                    if ($world.runs -gt 0 -and -not $world.record) { $world.record = New-SfTrRecord -Verdict $Verdict }
                }
                throw "the job did not settle after the stop at action $KillAt"
            }
            $script:trClean = Invoke-SfTrLife
        }

        It 'the clean life: one dispatch, then the record, then one builder start in round 3' {
            $w = $script:trClean
            $w.dispatches | Should -Be 1
            $w.starts | Should -Be 1
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly 'factory:building,round:3,worker:pc-claude'
            $st = (Read-SfBody $w.statusComment).Status
            $st.state | Should -BeExactly 'building'
            $st.round | Should -Be 3
            $w.last.Step | Should -BeExactly 'wait'
        }

        It 'a life stopped before action <K> ends in the same state, with one dispatch and one builder start' -ForEach @(1..5 | ForEach-Object { @{ K = $_ } }) {
            $w = Invoke-SfTrLife -KillAt $K
            (@($w.labels | Sort-Object) -join ',') | Should -BeExactly (@($script:trClean.labels | Sort-Object) -join ',')
            $w.dispatches | Should -Be 1
            $w.starts | Should -Be 1
            @($w.builders | ForEach-Object { $_.round }) | Should -Be @(3)
            (Read-SfBody $w.statusComment).Status.state | Should -BeExactly 'building'
        }
    }
}

# SF-GAMING-REVIEW-1 (design section 7, The model family of a work type):
# at Review and at CI, the status comment says when the builder and the
# reviewer are of one model family, or that the family is Not known. A fact
# for the owner: the step, the labels and the returned reason do not change.
Describe 'the step table: the model family of the builder and the reviewer (SF-GAMING-REVIEW-1)' {

    BeforeAll {
        $script:sameFamily = 'The builder and the reviewer are of one model family: Claude.'
        $script:familyNotKnown = 'Not known: whether the builder and the reviewer are of one model family.'
        function New-SfReviewJob {
            param($Families, [switch]$NoKey)
            $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B -State 'running')) }
            if (-not $NoKey) { $job['modelFamilies'] = $Families }
            $job
        }
        function Get-SfWrittenReason {
            param($Out)
            $writes = Get-SfDo $Out 'write-status'
            if ($writes.Count -ne 1) { throw "expected one status write, got $($writes.Count)" }
            $writes[0].status.reason
        }
    }

    It 'at Review, <What>: the status reason <Says>' -ForEach @(
        @{ What = 'both are Claude'; Families = [ordered]@{ builder = 'Claude'; reviewer = 'Claude' }; Says = 'adds the fact'; Want = "The reviewer runs on the head commit. The builder and the reviewer are of one model family: Claude." }
        # Review round 1: GitHub Copilot is a product, never a model family. Two GPT
        # families give the fact; two GitHub Copilot words give Not known.
        @{ What = 'both are GPT'; Families = [ordered]@{ builder = 'GPT'; reviewer = 'GPT' }; Says = 'names GPT'; Want = "The reviewer runs on the head commit. The builder and the reviewer are of one model family: GPT." }
        @{ What = 'both are the product GitHub Copilot'; Families = [ordered]@{ builder = 'GitHub Copilot'; reviewer = 'GitHub Copilot' }; Says = 'says Not known'; Want = "The reviewer runs on the head commit. Not known: whether the builder and the reviewer are of one model family." }
        @{ What = 'the families differ'; Families = [ordered]@{ builder = 'GPT'; reviewer = 'Claude' }; Says = 'adds nothing'; Want = 'The reviewer runs on the head commit.' }
        @{ What = 'the builder family is Not known'; Families = [ordered]@{ builder = $null; reviewer = 'Claude' }; Says = 'says Not known'; Want = "The reviewer runs on the head commit. Not known: whether the builder and the reviewer are of one model family." }
        @{ What = 'the reviewer family is Not known'; Families = [ordered]@{ builder = 'Claude'; reviewer = $null }; Says = 'says Not known'; Want = "The reviewer runs on the head commit. Not known: whether the builder and the reviewer are of one model family." }
        @{ What = 'the families are not a document'; Families = 'Claude'; Says = 'says Not known'; Want = "The reviewer runs on the head commit. Not known: whether the builder and the reviewer are of one model family." }
        @{ What = 'a family is a word outside the two'; Families = [ordered]@{ builder = 'Contoso'; reviewer = 'Contoso' }; Says = 'says Not known'; Want = "The reviewer runs on the head commit. Not known: whether the builder and the reviewer are of one model family." }
    ) {
        $out = Get-SfStep (New-SfReviewJob -Families $Families)
        $out.Step | Should -Be 'wait'
        # The returned reason, the labels and the step stay as they were.
        $out.Reason | Should -BeExactly 'The reviewer runs on the head commit.'
        (Get-SfDo $out 'labels').Count | Should -Be 0
        Get-SfWrittenReason $out | Should -BeExactly $Want
    }

    It 'with no modelFamilies key, the status reason has no sentence about the family' {
        Get-SfWrittenReason (Get-SfStep (New-SfReviewJob -NoKey)) | Should -BeExactly 'The reviewer runs on the head commit.'
    }

    It 'at Building, the status reason has no sentence about the family' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); workers = @((New-SfWorker -State 'running')); modelFamilies = [ordered]@{ builder = 'Claude'; reviewer = 'Claude' } }
        $reason = Get-SfWrittenReason (Get-SfStep $job)
        $reason | Should -Not -Match 'model family'
    }

    It 'at the start of the review, the status of state Review has the sentence' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfWorker -StartCommit $script:A -State 'finished')); modelFamilies = [ordered]@{ builder = 'Claude'; reviewer = 'Claude' } }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-reviewers'
        $out.Status.state | Should -Be 'review'
        $out.Status.reason | Should -BeExactly "$($out.Reason) $script:sameFamily"
    }

    It 'at CI, the status reason has the sentence' {
        $out = Get-SfStep (New-SfCiJob @{ modelFamilies = [ordered]@{ builder = 'Claude'; reviewer = 'Claude' } })
        $out.Step | Should -Be 'ask-guard'
        $out.Status.reason | Should -BeExactly "$($out.Reason) $script:sameFamily"
    }

    It 'two jobs with builders of two families and one reviewer: each status says its own fact' {
        $claude = Get-SfStep (New-SfReviewJob -Families ([ordered]@{ builder = 'Claude'; reviewer = 'Claude' }))
        $copilot = New-SfReviewJob -Families ([ordered]@{ builder = 'GPT'; reviewer = 'Claude' })
        $copilot.issue = 8
        $copilot.labels = @('factory:review', 'worker:pc-copilot', 'round:1')
        $other = Get-SfStep $copilot
        Get-SfWrittenReason $claude | Should -BeExactly "The reviewer runs on the head commit. $script:sameFamily"
        Get-SfWrittenReason $other | Should -BeExactly 'The reviewer runs on the head commit.'
        (Get-SfDo $other 'write-status')[0].status.issue | Should -Be 8
    }

    It 'a guard reason near the limit keeps the guard''s words, and the status stays writable' {
        # The reason field holds at most 1000 characters: the guard's reasons
        # come first, and the fact is left out when it does not fit.
        # Four reasons of 241 characters: with the first sentence, 996.
        $one = 'CI result on main: Not known.' + (' The guard could not read the CI result runs on main.' * 4)
        $long = @(1..4 | ForEach-Object { $one })
        $job = New-SfCiJob @{ guardDecision = (New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons $long -Outcome 'notKnown'); modelFamilies = [ordered]@{ builder = 'Claude'; reviewer = 'Claude' } }
        $out = Get-SfStep $job
        $out.Reason.Length | Should -Be 996 -Because 'the case needs a reason that leaves no room for the fact'
        $out.Reason | Should -Not -Match 'more reason'
        $out.Status | Should -Not -BeNullOrEmpty
        $out.Status.reason | Should -BeExactly $out.Reason
        { Write-SfBody $out.Status } | Should -Not -Throw
        # One reason less leaves room: the fact is added.
        $job.guardDecision = New-SfGuard -Decision 'refuse' -Commit $script:C -Reasons @($long | Select-Object -First 3) -Outcome 'notKnown'
        $out = Get-SfStep $job
        $out.Status.reason | Should -BeExactly "$($out.Reason) $script:sameFamily"
    }

    It 'the same families give the same status, so a second run writes nothing (hard rule 3)' {
        $job = New-SfReviewJob -Families ([ordered]@{ builder = 'Claude'; reviewer = 'Claude' })
        $first = Get-SfStep $job
        $job.statusComment = Write-SfBody (Get-SfDo $first 'write-status')[0].status
        @((Get-SfStep $job).Actions).Count | Should -Be 0
        # A change of the registry that changes the fact writes once.
        $job.modelFamilies = [ordered]@{ builder = 'GPT'; reviewer = 'Claude' }
        (Get-SfDo (Get-SfStep $job) 'write-status').Count | Should -Be 1
    }
}

Describe 'the step table: the branch risk step (SF-ROUTE-RISK-LABEL-1)' {
    # Design section 5, The branch risk step. A branch can change a risky
    # path that the item did not name, so the job has no risk label. The
    # coordinator gives the step table its read of the changed files
    # (branchRisk); the step table writes risk:risky before any reviewer
    # starts, and the next step starts the security reviewer.

    BeforeAll {
        $script:riskWords = 'The branch changes a risky path, so the job needs the security pass. The coordinator wrote the risk label.'
        $script:risky = [ordered]@{ result = 'risky'; reason = $null }
        $script:unread = [ordered]@{ result = 'not-known'; reason = 'Not known: the branch changes 300 files or more. The factory reads at most 300 changed files, so it cannot see the whole list.' }
        function New-SfBuiltJob {
            <# Building, round 1: the builder finished and pushed commit A. #>
            param([hashtable]$Change = @{})
            $base = @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:A }; workers = @((New-SfWorker -Round 1 -StartCommit $null)) }
            foreach ($k in $Change.Keys) { $base[$k] = $Change[$k] }
            New-SfJob $base
        }
        function New-SfReviewJob {
            <# Review, round 1, head B: the reviewer said SHIP on B. #>
            param([hashtable]$Change = @{})
            $base = @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; verdicts = @((New-SfVerdict -Commit $script:B -Id 3)); workers = @((New-SfWorker -Round 1), (New-SfWorker -Kind 'reviewer' -StartCommit $script:B)) }
            foreach ($k in $Change.Keys) { $base[$k] = $Change[$k] }
            New-SfJob $base
        }
    }

    It 'Building, the branch changes a risky path and the job has no risk label: writes risk:risky, then the status; the job stays at Building, and no worker starts' {
        $out = Get-SfStep (New-SfBuiltJob @{ branchRisk = $script:risky })
        $out.Step | Should -BeExactly 'write-risk'
        $out.Wait | Should -BeFalse
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        $l = (Get-SfDo $out 'labels')[0]
        @($l.add) | Should -Be @('risk:risky')
        @($l.remove).Count | Should -Be 0
        $out.Reason | Should -BeExactly $script:riskWords
        $out.Status.state | Should -BeExactly 'building'
        $out.Status.security.needed | Should -BeTrue
        $out.Status.needsOwner | Should -BeFalse
    }

    It 'Building, after the label: the reviewer and the security reviewer start on the head commit, and the job goes to Review' {
        # The read still says risky: the label wins, and nothing writes it twice.
        $out = Get-SfStep (New-SfBuiltJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:risky'); branchRisk = $script:risky })
        $out.Step | Should -BeExactly 'start-reviewers'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:review')
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('reviewer', 'security-reviewer')
        @((Get-SfDo $out 'start-worker') | ForEach-Object startCommit) | Should -Be @($script:A, $script:A)
    }

    It 'Building, the branch changes no risky path: the reviewer alone starts' {
        $out = Get-SfStep (New-SfBuiltJob)
        $out.Step | Should -BeExactly 'start-reviewers'
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('reviewer')
    }

    It 'Building, <What>: the job waits for the owner, and no reviewer starts' -ForEach @(
        @{ What = 'the changed files are Not known'; Risk = 'unread'; Want = 'Not known: the branch changes 300 files or more. The factory reads at most 300 changed files, so it cannot see the whole list.' }
        @{ What = 'the coordinator gave no read of the changed files'; Risk = 'missing'; Want = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a read with a result outside the three'; Risk = 'odd'; Want = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a Not known read with no reason'; Risk = 'noreason'; Want = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a read that is not a document'; Risk = 'text'; Want = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
    ) {
        $job = New-SfBuiltJob
        switch ($Risk) {
            'unread' { $job.branchRisk = $script:unread }
            'missing' { $job.Remove('branchRisk') }
            'odd' { $job.branchRisk = [ordered]@{ result = 'maybe'; reason = $null } }
            'noreason' { $job.branchRisk = [ordered]@{ result = 'not-known'; reason = '' } }
            'text' { $job.branchRisk = 'risky' }
        }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly $Want
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
    }

    It 'Building with a risk label: the changed files are not needed, so a read that is not there changes nothing' {
        $job = New-SfBuiltJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:guard') }
        $job.Remove('branchRisk')
        @((Get-SfDo (Get-SfStep $job) 'start-worker') | ForEach-Object kind) | Should -Be @('reviewer', 'security-reviewer')
    }

    # SF-REVIEW-READS-ALL-1: a review of 300 files or more gives no record, also
    # for a job with a risk label. Such a review does not start.
    It '<State> with a risk label, and 300 files or more: the job waits for the owner, and no reviewer starts' -ForEach @(@{ State = 'building' }, @{ State = 'review' }) {
        $large = [ordered]@{ result = 'not-known'; reason = 'Not known: too many files. Split the item.'; tooLarge = $true }
        $job = if ($State -ceq 'building') { New-SfBuiltJob @{ branchRisk = $large } } else { New-SfReviewJob @{ branchRisk = $large } }
        $job.labels = @($job.labels) + 'risk:risky'
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly $large.reason
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'with a risk label, another Not known read stops nothing: the label is the owner''s way on' {
        $other = [ordered]@{ result = 'not-known'; reason = 'Not known: x.'; tooLarge = $false }
        (Get-SfStep (New-SfBuiltJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:risky'); branchRisk = $other })).Step | Should -BeExactly 'start-reviewers'
    }

    It 'Review with a risk label and both verdicts there: 300 files stop no job whose review is done' {
        $large = [ordered]@{ result = 'not-known'; reason = 'Not known: x.'; tooLarge = $true }
        $job = New-SfReviewJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:risky'); branchRisk = $large
            verdicts = @((New-SfVerdict -Commit $script:B -Id 3), (New-SfVerdict -Kind 'security-reviewer' -Verdict 'pass' -Commit $script:B -Id 4)) }
        (Get-SfStep $job).Step | Should -BeExactly 'open-pull-request'
    }

    It 'Building while the builder runs: the step waits for the builder, and a Not known read does not make the owner wait' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:A }; workers = @((New-SfWorker -State 'running')); branchRisk = $script:unread }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait'
        $out.NeedsOwner | Should -BeFalse
    }

    It 'a risk label in any case is a risk label (SF-RISK-LABEL-CASE-1): both reviewers start, and no second risk label is written; <Label>' -ForEach @(@{ Label = 'RISK:risky' }, @{ Label = 'Risk:risky' }, @{ Label = 'RISK:src' }) {
        # Before this item the compare was with its case, and the step wrote risk:risky.
        $out = Get-SfStep (New-SfBuiltJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', $Label); branchRisk = $script:risky })
        $out.Step | Should -BeExactly 'start-reviewers'
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('reviewer', 'security-reviewer')
        @((Get-SfDo $out 'labels') | ForEach-Object { $_.add }) | Should -Be @('factory:review')
        @((Get-SfDo $out 'labels') | ForEach-Object { $_.remove }) | Should -Not -Contain 'risk:risky'
        $out.Status.security.needed | Should -BeTrue
    }

    It 'the security pass is needed for each label that the shared fixture calls risky, and for no other (SF-RISK-LABEL-CASE-1)' {
        $cases = @(([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/risk-labels.json')) | ConvertFrom-Json -AsHashtable)['cases'])
        $cases.Count | Should -Be 18
        foreach ($c in $cases) {
            $out = Get-SfStep (New-SfBuiltJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', $c.label) })
            $out.Step | Should -BeExactly 'start-reviewers' -Because "label '$($c.label)'"
            $want = @('reviewer') + @(if ($c.risky) { 'security-reviewer' })
            @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be $want -Because "label '$($c.label)'"
        }
    }

    It 'Review, the reviewer said SHIP and the head changes a risky path: writes risk:risky; the job does not go to CI' {
        $out = Get-SfStep (New-SfReviewJob @{ branchRisk = $script:risky })
        $out.Step | Should -BeExactly 'write-risk'
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('risk:risky')
        (Get-SfDo $out 'open-pull-request').Count | Should -Be 0
        $out.Status.state | Should -BeExactly 'review'
        $out.Status.security.needed | Should -BeTrue
    }

    It 'Review, after the label: the security reviewer starts on the head commit; the reviewer''s SHIP stays' {
        $out = Get-SfStep (New-SfReviewJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:risky'); branchRisk = $script:risky })
        $out.Step | Should -BeExactly 'start-reviewers'
        $s = @(Get-SfDo $out 'start-worker')
        $s.Count | Should -Be 1
        $s[0].kind | Should -BeExactly 'security-reviewer'
        $s[0].startCommit | Should -BeExactly $script:B
        (Get-SfDo $out 'labels').Count | Should -Be 0
    }

    It 'Review, a push after the SHIP adds a risky file (old evidence): the SHIP on the old commit moves nothing, and the risk label comes first' {
        $job = New-SfReviewJob @{ branch = @{ head = $script:C }; branchRisk = $script:risky }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'write-risk'
        # With the label, both reviewers start on the new head commit.
        $job.labels = @($job.labels) + 'risk:risky'
        $next = Get-SfStep $job
        @((Get-SfDo $next 'start-worker') | ForEach-Object kind) | Should -Be @('reviewer', 'security-reviewer')
        @((Get-SfDo $next 'start-worker') | ForEach-Object startCommit) | Should -Be @($script:C, $script:C)
    }

    It 'Review, the changed files are Not known: the job waits for the owner and does not go to CI' {
        $out = Get-SfStep (New-SfReviewJob @{ branchRisk = $script:unread })
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly $script:unread.reason
        (Get-SfDo $out 'open-pull-request').Count | Should -Be 0
        @($out.Actions | Where-Object { $_.do -eq 'labels' -and @($_.add) -contains 'factory:ci' }).Count | Should -Be 0
    }

    It 'Review, the reviewer asked for a fix and the head is risky: the label comes before the builder starts again' {
        $out = Get-SfStep (New-SfReviewJob @{ verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B -Id 4)); branchRisk = $script:risky })
        $out.Step | Should -BeExactly 'write-risk'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It 'Review, the changed files are normal: the job goes to CI as before' {
        $out = Get-SfStep (New-SfReviewJob)
        $out.Step | Should -BeExactly 'open-pull-request'
    }

    It 'CI reads no changed files: the job asks the guard with no read of them, and the guard reads the pull request''s files at the merge' {
        $job = New-SfCiJob
        $job.Remove('branchRisk')
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'ask-guard'
    }

    It 'the pause stops no label write: write-risk starts no worker' {
        $out = Get-SfStep (New-SfBuiltJob @{ branchRisk = $script:risky; paused = $true })
        $out.Step | Should -BeExactly 'write-risk'
    }

    Context 'kill and resume at the label write (hard rule 3)' {

        It 'at <State>, a run that stops after action <Stop> of write-risk: the next run starts the security reviewer once, and the job ends with one risk label' -ForEach @(
            @{ State = 'building'; Stop = 0 }
            @{ State = 'building'; Stop = 1 }
            @{ State = 'building'; Stop = 2 }
            @{ State = 'review'; Stop = 0 }
            @{ State = 'review'; Stop = 1 }
            @{ State = 'review'; Stop = 2 }
        ) {
            $job = if ($State -eq 'building') { New-SfBuiltJob @{ branchRisk = $script:risky } } else { New-SfReviewJob @{ branchRisk = $script:risky } }
            $labels = [System.Collections.Generic.List[string]]::new()
            foreach ($l in @($job.labels)) { $labels.Add($l) }
            $starts = [System.Collections.Generic.List[string]]::new()
            $done = 0
            # Each run: read fresh, do the actions in order; the first run
            # stops after action $Stop (0: before any action).
            for ($run = 0; $run -lt 6; $run++) {
                $job.labels = @($labels)
                $out = Get-SfStep $job
                if ($out.Wait) { break }
                $n = 0
                $stopped = $false
                foreach ($a in @($out.Actions)) {
                    if ($run -eq 0 -and $n -ge $Stop -and $out.Step -eq 'write-risk') { $stopped = $true; break }
                    $n++
                    switch ($a.do) {
                        'labels' { foreach ($r in @($a.remove)) { [void]$labels.Remove($r) }; foreach ($x in @($a.add)) { if (-not $labels.Contains($x)) { $labels.Add($x) } } }
                        'write-status' { $job.statusComment = Write-SfBody $a.status }
                        'start-worker' {
                            $starts.Add($a.kind)
                            $job.workers = @($job.workers) + @(@{ kind = $a.kind; round = $a.round; startCommit = $a.startCommit; state = 'running' })
                        }
                    }
                }
                if ($stopped) { continue }
                $done++
                if (@($out.Actions | Where-Object { $_.do -eq 'start-worker' }).Count) { break }
            }
            @($labels | Where-Object { $_ -clike 'risk:*' }) | Should -Be @('risk:risky')
            @($starts | Where-Object { $_ -eq 'security-reviewer' }).Count | Should -Be 1
            if ($State -eq 'building') { @($starts) | Should -Be @('reviewer', 'security-reviewer') } else { @($starts) | Should -Be @('security-reviewer') }
            (Read-SfBody $job.statusComment).Status.security.needed | Should -BeTrue
        }
    }
}

Describe 'the step table: a risky job starts no builder at a place that takes no risky job (SF-ROUTE-RISK-LABEL-1)' {
    # Design section 7, Which builder takes a risky job: a builder at a place
    # outside Get-SfRiskyJobPlace never gets a risky job. Routing reads the
    # rule once. The branch risk step can make a job risky after routing, and
    # the work type label stays. So each builder start reads the place again
    # (builderPlace, the runsOn of the job's work type). The job waits for the
    # owner; the step table never replaces the work type label.

    BeforeAll {
        $script:placeRisky = @('risk:risky')
        function Get-SfPlaceCase {
            <# One job for each builder start of the step table, with the risk label and -Place. #>
            param([string]$Start, [AllowNull()][object]$Place, [string[]]$Risk = $script:placeRisky)
            $job = switch ($Start) {
                'ready' { New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude') + $Risk } }
                'building-first' { New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1') + $Risk; branch = @{ head = $null } } }
                'building-ci-failed' {
                    New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1') + $Risk; branch = @{ head = $script:A }
                        workers = @((New-SfWorker -Round 1 -StartCommit $null)); ciRuns = @((New-SfRun -Commit $script:A -Conclusion 'failure'))
                    }
                }
                'review-fix' {
                    New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1') + $Risk; branch = @{ head = $script:B }
                        verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B -Id 3), (New-SfVerdict -Kind 'security-reviewer' -Verdict 'pass' -Commit $script:B -Id 4))
                        workers = @((New-SfWorker -Round 1), (New-SfWorker -Kind 'reviewer' -StartCommit $script:B), (New-SfWorker -Kind 'security-reviewer' -StartCommit $script:B))
                    }
                }
                'ci-failed' { New-SfCiJob @{ labels = @('factory:ci', 'worker:pc-claude', 'round:2') + $Risk; ciRuns = @((New-SfRun -Commit $script:C -Conclusion 'failure' -Id 33)) } }
            }
            if ($Place -ceq '<missing>') { $job.Remove('builderPlace') } else { $job.builderPlace = $Place }
            $job
        }
    }
    # Read at discovery: -ForEach takes its cases before BeforeAll runs.
    $placeStarts = @(
        @{ Start = 'ready'; Step = 'start-builder' }
        @{ Start = 'building-first'; Step = 'start-builder' }
        @{ Start = 'building-ci-failed'; Step = 'start-builder' }
        @{ Start = 'review-fix'; Step = 'back-to-builder' }
        @{ Start = 'ci-failed'; Step = 'back-to-builder' }
    )

    It '<Start>: the builder at the place <Place> may take the risky job, so it starts' -ForEach @(
        @{ Start = 'ready'; Step = 'start-builder'; Place = 'pc' }
        @{ Start = 'ready'; Step = 'start-builder'; Place = 'anthropic-cloud' }
        @{ Start = 'building-first'; Step = 'start-builder'; Place = 'pc' }
        @{ Start = 'building-ci-failed'; Step = 'start-builder'; Place = 'anthropic-cloud' }
        @{ Start = 'review-fix'; Step = 'back-to-builder'; Place = 'pc' }
        @{ Start = 'ci-failed'; Step = 'back-to-builder'; Place = 'anthropic-cloud' }
    ) {
        $out = Get-SfStep (Get-SfPlaceCase -Start $Start -Place $Place)
        $out.Step | Should -BeExactly $Step
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('builder')
    }

    It '<Start>: the builder runs on a GitHub-hosted runner: the job waits for the owner, no builder starts, and no state label moves' -ForEach $placeStarts {
        $job = Get-SfPlaceCase -Start $Start -Place 'github-hosted-runner'
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly $script:runnerPlaceWords
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        @((Get-SfDo $out 'labels')[0].remove).Count | Should -Be 0 -Because 'the work type label stays: the owner replaces it'
        $out.Status.state | Should -BeExactly (Get-SfJobLabelStateFromTest $job).State
    }

    It '<Start>: where the builder runs is Not known (<What>): the job waits for the owner, and no builder starts' -ForEach @(
        foreach ($s in @('ready', 'building-first', 'building-ci-failed', 'review-fix', 'ci-failed')) {
            @{ Start = $s; What = 'no place'; Place = $null }
            @{ Start = $s; What = 'no builderPlace key'; Place = '<missing>' }
            @{ Start = $s; What = 'a place the factory has no words for'; Place = 'mars' }
        }
    ) {
        $out = Get-SfStep (Get-SfPlaceCase -Start $Start -Place $Place)
        $out.Step | Should -BeExactly 'wait-for-owner'
        $want = if ($Place -ceq 'mars') { "The job is risky, and the builder of its work type runs on a place that is Not known. A risky job runs only on the owner's PC or in Anthropic's cloud. Replace the work type label of the job ticket with one of a builder there." } else { $script:noPlaceWords }
        $out.Reason | Should -BeExactly $want
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It '<Start>: a job with no risk label starts the builder of a GitHub-hosted runner as before' -ForEach $placeStarts {
        $out = Get-SfStep (Get-SfPlaceCase -Start $Start -Place 'github-hosted-runner' -Risk @())
        $out.Step | Should -BeExactly $Step
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('builder')
    }

    It '<Start>: a job with no risk label needs no place: a place that is Not known starts the builder' -ForEach $placeStarts {
        $out = Get-SfStep (Get-SfPlaceCase -Start $Start -Place '<missing>' -Risk @())
        $out.Step | Should -BeExactly $Step
    }

    It 'any risk label counts, as routing reads it: risk:github on a runner builder waits for the owner' {
        $out = Get-SfStep (Get-SfPlaceCase -Start 'review-fix' -Place 'github-hosted-runner' -Risk @('risk:github'))
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly $script:runnerPlaceWords
    }

    It 'the reviewers still start on a risky job whose builder runs on a runner: the place rule is for a builder start only' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:risky'); branch = @{ head = $script:A }; workers = @((New-SfWorker -Round 1 -StartCommit $null)); builderPlace = 'github-hosted-runner' }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'start-reviewers'
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('reviewer', 'security-reviewer')
    }

    It 'the owner replaces the work type label with one of a builder on the PC, and removes the needs-owner label: the builder starts' {
        $job = Get-SfPlaceCase -Start 'review-fix' -Place 'github-hosted-runner'
        $first = Get-SfStep $job
        $first.Step | Should -BeExactly 'wait-for-owner'
        $job.statusComment = Write-SfBody $first.Status
        $job.builderPlace = 'pc'
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'back-to-builder'
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('builder')
    }

    Context 'kill and resume (hard rule 3)' {

        It '<Start>: a run that stops after action <Stop> of the wait: the next runs write the reason once, and no builder ever starts' -ForEach @(
            foreach ($s in @('ready', 'building-first', 'building-ci-failed', 'review-fix', 'ci-failed')) {
                @{ Start = $s; Stop = 0 }
                @{ Start = $s; Stop = 1 }
                @{ Start = $s; Stop = 2 }
            }
        ) {
            $job = Get-SfPlaceCase -Start $Start -Place 'github-hosted-runner'
            $labels = [System.Collections.Generic.List[string]]::new()
            foreach ($l in @($job.labels)) { $labels.Add($l) }
            $before = @($labels) -join ','
            $starts = 0
            $settled = $false
            for ($run = 0; $run -lt 6; $run++) {
                $job.labels = @($labels)
                $out = Get-SfStep $job
                $n = 0
                foreach ($a in @($out.Actions)) {
                    if ($run -eq 0 -and $n -ge $Stop) { break }
                    $n++
                    switch ($a.do) {
                        'labels' { foreach ($r in @($a.remove)) { [void]$labels.Remove($r) }; foreach ($x in @($a.add)) { if (-not $labels.Contains($x)) { $labels.Add($x) } } }
                        'write-status' { $job.statusComment = Write-SfBody $a.status }
                        'start-worker' { $starts++ }
                    }
                }
                if ($run -gt 0 -and $out.Wait -and @($out.Actions).Count -eq 0) { $settled = $true; break }
            }
            $settled | Should -BeTrue -Because 'the job settles in one state'
            $starts | Should -Be 0
            @($labels) -join ',' | Should -BeExactly ($before + ',factory:needs-owner')
            $st = (Read-SfBody $job.statusComment).Status
            $st.needsOwner | Should -BeTrue
            $st.reason | Should -BeExactly $script:runnerPlaceWords
        }
    }
}

Describe 'a builder pushes a head whose tests fail (SF-CLOUD-TEST-TOOLS-1)' {
    # The cloud worker prompt (step 10) makes a builder push also when a test
    # still fails, and end with finished: the work is never kept back, and the
    # round loop of a red head sends the job back to a builder. This pins the
    # loop that the prompt names ("If CI fails, the factory starts a builder
    # again with the failing test"). The builder started from commit A and
    # pushed commit B.

    It 'at Building, CI result failed on the pushed head: a builder starts again, same round, and no reviewer' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; ciRuns = @((New-SfRun -Commit $script:B -Conclusion 'failure' -Id 44)); workers = @((New-SfWorker -Round 1 -StartCommit $script:A)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-builder'
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be @('builder')
        $w = (Get-SfDo $out 'start-worker')[0]
        $w.round | Should -Be 1
        $w.startCommit | Should -Be $script:B
        @($w.findings) | Should -Be @("${script:runLink}44")
        $out.Wait | Should -BeFalse
    }

    It 'at Building, CI on the pushed head has no result yet: the reviewers start, and the review does not wait for CI (SF-REVIEW-AFTER-CI-1)' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; ciRuns = @((New-SfRun -Commit $script:B -Status 'in_progress' -Id 45)); workers = @((New-SfWorker -Round 1 -StartCommit $script:A)) }
        $out = Get-SfStep $job
        $out.Step | Should -Be 'start-reviewers'
    }

    It 'at CI, CI result failed on the head: back to a builder with the failing test, same round' {
        $out = Get-SfStep (New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -Conclusion 'failure' -Id 46)) })
        $out.Step | Should -Be 'back-to-builder'
        $w = (Get-SfDo $out 'start-worker')[0]
        $w.kind | Should -Be 'builder'
        $w.round | Should -Be 2
        @($w.findings) | Should -Contain "${script:runLink}46"
    }
}

Describe 'the step table: a worker past its time limit (SF-WORKER-TIME-LIMIT-1, design section 14.3)' {
    BeforeAll {
        # The reader gives a worker past its limit as failed with pastLimit,
        # and one whose time is Not known as not-known with why.
        function New-SfLateWorker {
            param([string]$Kind = 'builder', [int]$Round = 1, $StartCommit = $null)
            $w = New-SfWorker -Kind $Kind -Round $Round -StartCommit $StartCommit -State 'failed'
            $w['pastLimit'] = $true
            $w['limitMinutes'] = 1440
            $w
        }
        $script:lateBuilderWords = 'The builder wrote no end record in its time limit of 1440 minutes. The coordinator starts no other worker before that record is on the job ticket. Make sure that the builder stopped. If the job ticket has no end record for it, post one. Then remove the label "Waits for the owner" (factory:needs-owner) from the job ticket. If the branch has no new commit, the job then waits for you again.'
        function Assert-SfOwnerWait {
            param($Out, [string]$Reason)
            $Out.Step | Should -BeExactly 'wait-for-owner'
            $Out.NeedsOwner | Should -BeTrue
            (Get-SfDo $Out 'start-worker').Count | Should -Be 0
            $Out.Reason | Should -BeExactly $Reason
            $Out.Status.reason | Should -BeExactly $Reason
            $l = (Get-SfDo $Out 'labels')
            @($l | ForEach-Object { $_.add }) | Should -Be @('factory:needs-owner')
            @($l | ForEach-Object { $_.remove }).Count | Should -Be 0
        }
    }

    It 'Building, <Name>: the job waits for the owner, and no worker starts' -ForEach @(
        @{ Name = 'no push'; Head = $null; Ci = $null }
        @{ Name = 'a late push'; Head = ('b' * 40); Ci = $null }
        @{ Name = 'a late push whose CI result failed'; Head = ('b' * 40); Ci = 'failure' }
        @{ Name = 'a late push whose CI result passed'; Head = ('b' * 40); Ci = 'success' }
    ) {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $Head }; workers = @((New-SfLateWorker))
            ciRuns = @(if ($Ci) { New-SfRun -Commit $Head -Conclusion $Ci }) }
        Assert-SfOwnerWait (Get-SfStep $job) $script:lateBuilderWords
    }

    It 'a builder of an earlier round past its limit still blocks: the finished builder of this round starts no reviewer' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:2'); branch = @{ head = $script:B }
            workers = @((New-SfLateWorker -Round 1), (New-SfWorker -Round 2 -StartCommit $script:A)) }
        Assert-SfOwnerWait (Get-SfStep $job) $script:lateBuilderWords
    }

    It 'a builder past its limit blocks each worker start in every other state: <Name>' -ForEach @(
        @{ Name = 'Ready'; Change = @{} }
        @{ Name = 'Review, a new head'; Change = @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = ('b' * 40) } } }
        @{ Name = 'Review, FIX FIRST'; Fix = $true; Change = @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = ('b' * 40) } } }
        @{ Name = 'CI failed'; Ci = $true; Change = @{ labels = @('factory:ci', 'worker:pc-claude', 'round:1'); branch = @{ head = ('b' * 40) }; pullRequest = @{ number = 11; state = 'open'; head = ('b' * 40); mainMergedIn = $true; link = 'https://github.com/contoso/target/pull/11' } } }
        @{ Name = 'Ready while the factory is paused'; Change = @{ paused = $true } }
    ) {
        $c = $Change.Clone()
        if ($Fix) { $c['verdicts'] = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)) }
        if ($Ci) { $c['ciRuns'] = @((New-SfRun -Commit $script:B -Conclusion 'failure')) }
        # The same job with a builder that has its end record starts a worker,
        # so the limit alone makes the difference.
        $c['workers'] = @((New-SfWorker -State 'failed'))
        if (-not $c.ContainsKey('paused')) { (Get-SfDo (Get-SfStep (New-SfJob $c)) 'start-worker').Count | Should -Be 1 }
        $c['workers'] = @((New-SfLateWorker))
        Assert-SfOwnerWait (Get-SfStep (New-SfJob $c)) $script:lateBuilderWords
    }

    # SF-READ-WAIT-TIME-1: with a part of the job not read, no worker is
    # called late, and the owner gets nothing. The good read says it.
    It 'a failed read comes before the time limit, <Name>: no wait for the owner, no start, and the words say nothing of the builder' -ForEach @(
        @{ Name = 'the first one'; Runs = 1; Mark = $false }
        @{ Name = 'past the limit of the reads'; Runs = 3; Mark = $true }
    ) {
        $change = @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $null }; workers = @((New-SfLateWorker)); failedReads = @('the branch') }
        if ($Mark) {
            $doc = (Get-SfStep (New-SfJob @{ builderRoom = $false })).Status
            $doc.failedReadRuns = 3; $doc.failedReadSince = '2026-12-24T09:00:00Z'; $doc.readWaitAt = '2026-12-24T11:30:00Z'
            $change['statusComment'] = Write-SfBody $doc
        }
        $out = Get-SfStep (New-SfJob $change)
        $out.Step | Should -BeExactly 'read-wait'
        $out.NeedsOwner | Should -BeFalse
        $out.Reason | Should -Not -BeLike '*builder*'
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        (Get-SfDo $out 'labels').Count | Should -Be 0
        if ($out.Status) {
            $out.Status.needsOwner | Should -BeFalse
            $out.Status.failedReadRuns | Should -Be $Runs
            [bool]$out.Status.readWaitAt | Should -Be $Mark
        }
        # All reads work: the mark goes first, and then the time limit counts.
        $change['failedReads'] = @()
        $out = Get-SfStep (New-SfJob $change)
        if ($Mark) {
            $out.Step | Should -BeExactly 'end-read-wait'
            $change['statusComment'] = Write-SfBody $out.Status
            $out = Get-SfStep (New-SfJob $change)
        }
        Assert-SfOwnerWait $out $script:lateBuilderWords
    }

    It 'a late end record gives the step table its usual answer: finished with a push starts the reviewer, failed waits for the owner' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfWorker)) }
        (Get-SfStep $job).Step | Should -BeExactly 'start-reviewers'
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $null }; workers = @((New-SfWorker -State 'failed')) }
        (Get-SfStep $job).Reason | Should -BeExactly 'The builder stopped with an error.'
    }

    It 'Review: a <Kind> past its limit on the head commit makes the job wait for the owner' -ForEach @(@{ Kind = 'reviewer'; Word = 'reviewer' }, @{ Kind = 'security-reviewer'; Word = 'security reviewer' }) {
        $other = @('reviewer', 'security-reviewer') | Where-Object { $_ -ne $Kind }
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }
            workers = @((New-SfLateWorker -Kind $Kind -StartCommit $script:B), (New-SfWorker -Kind $other -StartCommit $script:B)); verdicts = @((New-SfVerdict -Kind $other -Verdict $(if ($other -eq 'reviewer') { 'ship' } else { 'pass' }) -Commit $script:B)) }
        Assert-SfOwnerWait (Get-SfStep $job) "The $Word wrote no verdict on the head commit in its time limit of 1440 minutes. The job can go on only after that verdict, or after a new commit on the branch. After one of them, remove the label ""Waits for the owner"" (factory:needs-owner) from the job ticket."
    }

    It 'Review: a late verdict counts as any verdict, and the job goes on' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfWorker -Kind 'reviewer' -StartCommit $script:B)); verdicts = @((New-SfVerdict -Commit $script:B)) }
        (Get-SfStep $job).Step | Should -BeExactly 'open-pull-request'
    }

    It 'Review: a reviewer past its limit on an older commit does not hold a new head: it pushes nothing, so a new reviewer starts' {
        $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @((New-SfLateWorker -Kind 'reviewer' -StartCommit $script:A)) }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'start-reviewers'
        (Get-SfDo $out 'start-worker')[0].startCommit | Should -BeExactly $script:B
    }

    It 'a worker whose time is Not known makes the job wait for the owner with the reason: <State>' -ForEach @(@{ State = 'ready' }, @{ State = 'building' }, @{ State = 'review' }, @{ State = 'ci' }) {
        $w = New-SfWorker -State 'not-known'
        $w['why'] = 'Not known: the start record of the builder has no time that the factory can read.'
        $job = New-SfJob @{ labels = @("factory:$State", 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @($w) }
        Assert-SfOwnerWait (Get-SfStep $job) $w['why']
    }

    # SF-RUNNING-WORKER-NO-END-1: at Building the worker start reads the time
    # too, but the risk label comes before it. The wait comes first.
    It 'Building: a builder whose time is Not known holds the job before the risk label is written' {
        $w = New-SfWorker -StartCommit $script:A -State 'not-known'
        $w['why'] = 'Not known: the start record of the builder has no time that the factory can read.'
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }
            workers = @((New-SfWorker), $w); branchRisk = [ordered]@{ result = 'risky' } }
        $out = Get-SfStep $job
        Assert-SfOwnerWait $out $w['why']
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        # The same job with that builder ended writes the risk label.
        $w['state'] = 'finished'
        (Get-SfStep $job).Step | Should -BeExactly 'write-risk'
    }

    It 'Review: the ways on that the reason names are true: a verdict, or a new commit, moves the job; the label alone does not (<Kind>)' -ForEach @(@{ Kind = 'reviewer' }, @{ Kind = 'security-reviewer' }) {
        $other = @('reviewer', 'security-reviewer') | Where-Object { $_ -ne $Kind }
        $words = @{ 'reviewer' = 'ship'; 'security-reviewer' = 'pass' }
        $make = {
            param($Head, $Late)
            New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $Head }
                workers = @($Late, (New-SfWorker -Kind $other -StartCommit $script:A)); verdicts = @((New-SfVerdict -Kind $other -Verdict $words[$other] -Commit $script:A)) }
        }
        # The label is not on the job here, and the job waits again.
        (Get-SfStep (& $make $script:A (New-SfLateWorker -Kind $Kind -StartCommit $script:A))).Step | Should -BeExactly 'wait-for-owner'
        (Get-SfStep (& $make $script:B (New-SfLateWorker -Kind $Kind -StartCommit $script:A))).Step | Should -BeExactly 'start-reviewers'
        $job = & $make $script:A (New-SfWorker -Kind $Kind -StartCommit $script:A)
        $job['verdicts'] = @($job['verdicts']) + @((New-SfVerdict -Kind $Kind -Verdict $words[$Kind] -Commit $script:A))
        (Get-SfStep $job).Step | Should -BeExactly 'open-pull-request'
    }

    Context 'a reviewer of an older commit whose time is Not known' {
        BeforeAll {
            $script:oldWhy = 'Not known: the start record of the reviewer has no time that the factory can read.'
            function New-SfUnreadReviewer { param($Commit) $w = New-SfWorker -Kind 'reviewer' -StartCommit $Commit -State 'not-known'; $w['why'] = $script:oldWhy; $w }
        }

        It 'does not hold the job beside a SHIP on the head commit' {
            $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }
                workers = @((New-SfUnreadReviewer $script:A), (New-SfWorker -Kind 'reviewer' -StartCommit $script:B)); verdicts = @((New-SfVerdict -Commit $script:B)) }
            (Get-SfStep $job).Step | Should -BeExactly 'open-pull-request'
        }

        It 'holds each worker start, because it can still run: <Name>' -ForEach @(
            @{ Name = 'the reviewer of the new head'; Fix = $false }
            @{ Name = 'the builder of the next round'; Fix = $true }
        ) {
            $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }; workers = @(New-SfUnreadReviewer $script:A) }
            if ($Fix) { $job['verdicts'] = @((New-SfVerdict -Verdict 'fix' -Commit $script:B)) }
            Assert-SfOwnerWait (Get-SfStep $job) $script:oldWhy
        }

        It 'on the head commit it makes the job wait for the owner, also beside a security reviewer that runs' {
            $job = New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:guard'); branch = @{ head = $script:B }
                workers = @((New-SfUnreadReviewer $script:B), (New-SfWorker -Kind 'security-reviewer' -StartCommit $script:B -State 'running')) }
            Assert-SfOwnerWait (Get-SfStep $job) $script:oldWhy
        }
    }

    It 'a job that is <State> stays as it is, whatever its workers say' -ForEach @(@{ State = 'stopped' }, @{ State = 'merged' }) {
        $w = New-SfWorker -State 'not-known'
        $w['why'] = 'Not known: x.'
        $out = Get-SfStep (New-SfJob @{ labels = @("factory:$State", 'worker:pc-claude', 'round:1'); workers = @($w, (New-SfLateWorker)) })
        $out.NeedsOwner | Should -BeFalse
        @($out.Actions).Count | Should -Be 0
    }

    It 'kill and resume: a run that stopped after the needs-owner label writes the same reason, once' {
        $job = New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'factory:needs-owner'); workers = @((New-SfLateWorker)) }
        $out = Get-SfStep $job
        (Get-SfDo $out 'labels').Count | Should -Be 0
        $out.Status.reason | Should -BeExactly $script:lateBuilderWords
        $job['statusComment'] = Write-SfBody $out.Status
        @((Get-SfStep $job).Actions).Count | Should -Be 0
    }
}

Describe 'the step table: no worker starts without its scripts (SF-WORKTYPE-SCRIPTS-GATE-1)' {
    # Design section 5, The scripts check before a worker start: every start
    # of a builder, a reviewer or a security reviewer reads the answer of the
    # scripts check for that kind (workerScripts, from the coordinator). With
    # no answer, the step asks for one (ask-scripts) and writes nothing. A
    # missing script, or an answer that is Not known, makes the job wait for
    # the owner, with no worker start and no state label move.

    BeforeAll {
        $script:gateMissing = [ordered]@{ result = 'missing'; reason = 'The coordinator starts no builder. The work type X has no start script (.factory/x/start.ps1) on the default branch. Add each script that is not there to the default branch.' }
        $script:gateUnknown = [ordered]@{ result = 'not-known'; reason = 'Not known: the coordinator could not read the scripts of the work type X. The coordinator starts no builder.' }
        function Get-SfGateCase {
            <# One job for each worker start of the step table, with -Scripts as its answers ('<missing>': no key). #>
            param([string]$Start, [AllowNull()][object]$Scripts)
            $job = switch ($Start) {
                'ready' { New-SfJob @{ labels = @('factory:ready', 'worker:pc-claude') } }
                'building-first' { New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $null } } }
                'building-ci-failed' {
                    New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:A }
                        workers = @((New-SfWorker -Round 1 -StartCommit $null)); ciRuns = @((New-SfRun -Commit $script:A -Conclusion 'failure'))
                    }
                }
                'building-reviewers' { New-SfJob @{ labels = @('factory:building', 'worker:pc-claude', 'round:1', 'risk:risky'); branch = @{ head = $script:A }; workers = @((New-SfWorker -Round 1 -StartCommit $null)) } }
                'review-start' {
                    New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1', 'risk:risky'); branch = @{ head = $script:B }
                        verdicts = @((New-SfVerdict -Commit $script:B -Id 3)); workers = @((New-SfWorker -Round 1), (New-SfWorker -Kind 'reviewer' -StartCommit $script:B))
                    }
                }
                'review-fix' {
                    New-SfJob @{ labels = @('factory:review', 'worker:pc-claude', 'round:1'); branch = @{ head = $script:B }
                        verdicts = @((New-SfVerdict -Verdict 'fix' -Commit $script:B -Id 3)); workers = @((New-SfWorker -Round 1), (New-SfWorker -Kind 'reviewer' -StartCommit $script:B))
                    }
                }
                'ci-failed' { New-SfCiJob @{ ciRuns = @((New-SfRun -Commit $script:C -Conclusion 'failure' -Id 33)) } }
            }
            if ($Scripts -is [string] -and $Scripts -ceq '<missing>') { $job.Remove('workerScripts') } else { $job.workerScripts = $Scripts }
            $job
        }
    }
    # Read at discovery: -ForEach takes its cases before BeforeAll runs.
    # Kinds: the kinds that the start starts, in its order; Other: a kind it
    # does not start.
    $gateStarts = @(
        @{ Start = 'ready'; Step = 'start-builder'; Kinds = @('builder'); Other = 'reviewer' }
        @{ Start = 'building-first'; Step = 'start-builder'; Kinds = @('builder'); Other = 'reviewer' }
        @{ Start = 'building-ci-failed'; Step = 'start-builder'; Kinds = @('builder'); Other = 'security-reviewer' }
        @{ Start = 'building-reviewers'; Step = 'start-reviewers'; Kinds = @('reviewer', 'security-reviewer'); Other = 'builder' }
        @{ Start = 'review-start'; Step = 'start-reviewers'; Kinds = @('security-reviewer'); Other = 'reviewer' }
        @{ Start = 'review-fix'; Step = 'back-to-builder'; Kinds = @('builder'); Other = 'security-reviewer' }
        @{ Start = 'ci-failed'; Step = 'back-to-builder'; Kinds = @('builder'); Other = 'reviewer' }
    )

    It '<Start>: each kind it starts has its scripts, so the step starts the worker' -ForEach $gateStarts {
        $out = Get-SfStep (Get-SfGateCase -Start $Start -Scripts (New-SfScriptsAnswers))
        $out.Step | Should -BeExactly $Step
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be $Kinds
        (Get-SfDo $out 'ask-scripts').Count | Should -Be 0
    }

    It '<Start>: with no answer, the step asks for the scripts of the kinds it starts, and writes nothing' -ForEach $gateStarts {
        $out = Get-SfStep (Get-SfGateCase -Start $Start -Scripts '<missing>')
        $out.Step | Should -BeExactly 'ask-scripts'
        $out.Wait | Should -BeFalse
        $out.NeedsOwner | Should -BeFalse
        $out.Status | Should -BeNullOrEmpty
        @($out.Actions).Count | Should -Be 1 -Because 'no label, no start and no status before the answer'
        $out.Actions[0].do | Should -BeExactly 'ask-scripts'
        @($out.Actions[0].kinds) | Should -Be $Kinds
    }

    It '<Start>: answers for other kinds only: the step asks for the kinds it starts' -ForEach $gateStarts {
        $answers = [ordered]@{ $Other = [ordered]@{ result = 'present'; reason = $null } }
        $out = Get-SfStep (Get-SfGateCase -Start $Start -Scripts $answers)
        $out.Step | Should -BeExactly 'ask-scripts'
        @($out.Actions[0].kinds) | Should -Be $Kinds
    }

    It '<Start>: a missing script of a kind it starts: the job waits for the owner with that reason, no worker starts, and no state label moves' -ForEach $gateStarts {
        $kind = $Kinds[-1]
        $job = Get-SfGateCase -Start $Start -Scripts (New-SfScriptsAnswers @{ $kind = $script:gateMissing })
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly $script:gateMissing.reason
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        @((Get-SfDo $out 'labels')[0].add) | Should -Be @('factory:needs-owner')
        @((Get-SfDo $out 'labels')[0].remove).Count | Should -Be 0
        $out.Status.state | Should -BeExactly (Get-SfJobLabelStateFromTest $job).State
        $out.Status.reason | Should -BeExactly $script:gateMissing.reason
    }

    It '<Start>: an answer that is Not known: the job waits for the owner with that reason, and no worker starts' -ForEach $gateStarts {
        $out = Get-SfStep (Get-SfGateCase -Start $Start -Scripts (New-SfScriptsAnswers @{ $Kinds[0] = $script:gateUnknown }))
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -BeExactly $script:gateUnknown.reason
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It '<Start>: an answer in a shape the step table does not know is Not known' -ForEach $gateStarts {
        $out = Get-SfStep (Get-SfGateCase -Start $Start -Scripts (New-SfScriptsAnswers @{ $Kinds[0] = [ordered]@{ result = 'present-ish'; reason = $null } }))
        $out.Step | Should -BeExactly 'wait-for-owner'
        $out.Reason | Should -Match '^Not known: the coordinator could not read the scripts of the '
        (Get-SfDo $out 'start-worker').Count | Should -Be 0
    }

    It '<Start>: a missing script of a kind it does not start stops nothing' -ForEach $gateStarts {
        $out = Get-SfStep (Get-SfGateCase -Start $Start -Scripts (New-SfScriptsAnswers @{ $Other = $script:gateMissing }))
        $out.Step | Should -BeExactly $Step
        @((Get-SfDo $out 'start-worker') | ForEach-Object kind) | Should -Be $Kinds
    }

    It '<Start>: a paused factory asks for no scripts: the pause answers first' -ForEach $gateStarts {
        $job = Get-SfGateCase -Start $Start -Scripts '<missing>'
        $job.paused = $true
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait'
        $out.Reason | Should -BeExactly 'The factory is paused. The coordinator starts no worker.'
        (Get-SfDo $out 'ask-scripts').Count | Should -Be 0
    }

    It 'Ready with no builder room asks for no scripts: no worker would start' {
        $job = Get-SfGateCase -Start 'ready' -Scripts '<missing>'
        $job.builderRoom = $false
        (Get-SfStep $job).Step | Should -BeExactly 'wait'
    }

    It 'a job that waits for the owner, whose status comment does not show the wait, asks for the scripts and then writes their reason' {
        # A run stopped after the needs-owner label and before the status:
        # the next run reads the scripts again, and the owner reads why.
        $job = Get-SfGateCase -Start 'ready' -Scripts '<missing>'
        $job.labels = @($job.labels) + 'factory:needs-owner'
        $ask = Get-SfStep $job
        $ask.Step | Should -BeExactly 'ask-scripts'
        @($ask.Actions[0].kinds) | Should -Be @('builder')
        $job.workerScripts = New-SfScriptsAnswers @{ builder = $script:gateMissing }
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'wait'
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeExactly $script:gateMissing.reason
        Get-SfDoOrder $out | Should -BeExactly 'write-status'
        # With the scripts there, the owner's label alone keeps the job.
        $job.workerScripts = New-SfScriptsAnswers
        $kept = Get-SfStep $job
        $kept.Reason | Should -BeExactly 'The job waits for the owner.'
        $kept.Status.needsOwner | Should -BeTrue -Because 'the start does not change while the label is on (SF-OWNER-WAIT-REASON-1)'
        (Get-SfDo $kept 'start-worker').Count | Should -Be 0
    }

    It 'the owner adds the script and removes the needs-owner label: the next run starts the builder' {
        $job = Get-SfGateCase -Start 'ready' -Scripts (New-SfScriptsAnswers @{ builder = $script:gateMissing })
        $first = Get-SfStep $job
        $job.statusComment = Write-SfBody $first.Status
        $job.workerScripts = New-SfScriptsAnswers
        $out = Get-SfStep $job
        $out.Step | Should -BeExactly 'start-builder'
    }

    Context 'kill and resume (hard rule 3)' {

        It '<Start>: a run that stops after action <Stop> of the wait: the next runs read the scripts again, write the reason once, and no worker ever starts' -ForEach @(
            foreach ($s in @(@('ready', 'builder'), @('building-first', 'builder'), @('building-ci-failed', 'builder'), @('building-reviewers', 'security-reviewer'), @('review-start', 'security-reviewer'), @('review-fix', 'builder'), @('ci-failed', 'builder'))) {
                @{ Start = $s[0]; Kind = $s[1]; Stop = 0 }
                @{ Start = $s[0]; Kind = $s[1]; Stop = 1 }
                @{ Start = $s[0]; Kind = $s[1]; Stop = 2 }
            }
        ) {
            $job = Get-SfGateCase -Start $Start -Scripts '<missing>'
            $labels = [System.Collections.Generic.List[string]]::new()
            foreach ($l in @($job.labels)) { $labels.Add($l) }
            $before = @($labels) -join ','
            $starts = 0
            $asks = 0
            $settled = $false
            for ($run = 0; $run -lt 6; $run++) {
                $job.labels = @($labels)
                # Each run reads fresh: no answer, then the coordinator's
                # read, which finds every kind's start script missing.
                $job.Remove('workerScripts')
                $out = Get-SfStep $job
                if ($out.Step -ceq 'ask-scripts') {
                    $asks++
                    $job.workerScripts = New-SfScriptsAnswers @{ $Kind = $script:gateMissing }
                    $out = Get-SfStep $job
                }
                $n = 0
                foreach ($a in @($out.Actions)) {
                    if ($run -eq 0 -and $n -ge $Stop) { break }
                    $n++
                    switch ($a.do) {
                        'labels' { foreach ($r in @($a.remove)) { [void]$labels.Remove($r) }; foreach ($x in @($a.add)) { if (-not $labels.Contains($x)) { $labels.Add($x) } } }
                        'write-status' { $job.statusComment = Write-SfBody $a.status }
                        'start-worker' { $starts++ }
                    }
                }
                if ($run -gt 0 -and $out.Wait -and @($out.Actions).Count -eq 0) { $settled = $true; break }
            }
            $settled | Should -BeTrue -Because 'the job settles in one state'
            $starts | Should -Be 0
            $asks | Should -BeGreaterThan 0
            @($labels) -join ',' | Should -BeExactly ($before + ',factory:needs-owner')
            $st = (Read-SfBody $job.statusComment).Status
            $st.needsOwner | Should -BeTrue
            $st.reason | Should -BeExactly $script:gateMissing.reason
        }
    }
}

Describe 'the step table: a stale head that stays (SF-GUARD-STALE-LOOP-1, design section 5)' {
    # The guard's decision is for commit A, the job read gives commit C, and
    # the coordinator read the branch again: it still shows C (staleHeadStays).
    BeforeAll {
        $script:t0 = [DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero)
        $script:shortC = $script:C.Substring(0, 7)
        $script:shortA = $script:A.Substring(0, 7)
        $script:staleWhat = "Not known: which commit is the head of the pull request. The head commit of the job is $script:shortC, and the pull request gives the guard the head commit $script:shortA."
        function Get-SfStaleStep {
            param([AllowNull()][object]$Status, [DateTimeOffset]$Now = $script:t0, [string]$GuardCommit = $script:A, [hashtable]$Change = @{})
            $c = @{ guardDecision = (New-SfGuard -Decision 'allow' -Commit $GuardCommit); staleHeadStays = $true; now = $Now; statusComment = $(if ($null -ne $Status) { Write-SfBody $Status } else { $null }) }
            foreach ($k in $Change.Keys) { $c[$k] = $Change[$k] }
            Get-SfStep (New-SfCiJob $c)
        }
        # A status with a stale head of -Runs runs, as the step table writes it.
        function New-SfStaleStatus {
            param([int]$Runs, [string]$Since = '2026-12-24T09:30:00Z', [string]$Job = $script:C, [string]$Guard = $script:A)
            $doc = (Get-SfStaleStep).Status
            $doc.staleHead = [ordered]@{ jobCommit = $Job; guardCommit = $Guard; runs = $Runs; since = $Since }
            $doc
        }
    }

    It 'the first run: the job waits at CI with no owner flag, and the one write is the status with the count, the time and the two commits' {
        $out = Get-SfStaleStep
        $out.Step | Should -BeExactly 'stale-head'
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -BeFalse
        Get-SfDoOrder $out | Should -BeExactly 'write-status'
        $out.Status.state | Should -BeExactly 'ci'
        $out.Status.needsOwner | Should -BeFalse
        $out.Status.staleHead | ConvertTo-Json -Compress | Should -BeExactly ('{"jobCommit":"' + $script:C + '","guardCommit":"' + $script:A + '","runs":1,"since":"2026-12-24T12:00:00Z"}')
        $out.Reason | Should -BeExactly "$script:staleWhat The coordinator counts the time from 2026-12-24 12:00 UTC. Run 1 of 3 in a row found these two commits. The job waits for the next run. If the two commits differ for 2 hours, the job waits for the owner."
        (Read-SfBody (Write-SfBody $out.Status)).Result | Should -BeExactly 'ok'
    }

    It '<What>: run <Want> of 3, and the owner flag is <Owner>' -ForEach @(
        @{ What = 'a second run after 2 hours and 30 minutes'; Runs = 1; Since = '2026-12-24T09:30:00Z'; Want = 2; Owner = $false }
        @{ What = 'a third run one second before 2 hours'; Runs = 2; Since = '2026-12-24T10:00:01Z'; Want = 3; Owner = $false }
        @{ What = 'a third run at 2 hours'; Runs = 2; Since = '2026-12-24T10:00:00Z'; Want = 3; Owner = $true }
        @{ What = 'a later run past the limit'; Runs = 3; Since = '2026-12-24T09:30:00Z'; Want = 3; Owner = $true }
    ) {
        $out = Get-SfStaleStep (New-SfStaleStatus $Runs $Since)
        $out.Status.staleHead.runs | Should -Be $Want
        $out.Status.staleHead.since | Should -BeExactly $Since
        $out.NeedsOwner | Should -Be $Owner
        $out.Status.needsOwner | Should -Be $Owner
    }

    It 'past the limit: the status comment first, then the owner label; the reason names the two commits and tells the owner what to do' {
        $out = Get-SfStaleStep (New-SfStaleStatus 2)
        Get-SfDoOrder $out | Should -BeExactly 'write-status,labels'
        (Get-SfDo $out 'labels')[0].add | Should -Be @('factory:needs-owner')
        @((Get-SfDo $out 'labels')[0].remove).Count | Should -Be 0
        $out.Reason | Should -BeExactly "$script:staleWhat The two commits differ for 2 hours or more, since 2026-12-24 09:30 UTC. Look at the head commit of the pull request on GitHub. When the branch and the pull request show the same commit, remove the label factory:needs-owner."
    }

    It 'five runs in two minutes do not reach the owner, and the words do not move with the clock after run 3' {
        $status = $null
        foreach ($n in 0..4) {
            $out = Get-SfStaleStep $status -Now $script:t0.AddSeconds(30 * $n)
            $out.NeedsOwner | Should -BeFalse
            $status = $out.Status
        }
        $status.staleHead.runs | Should -Be 3
        @($out.Actions).Count | Should -Be 0 -Because 'the status comment shows this wait already'
    }

    It 'another pair of commits is not the same stale head (<What>): the count and the time start again' -ForEach @(
        @{ What = 'another commit of the job'; Pair = 'job' }
        @{ What = 'another commit of the guard'; Pair = 'guard' }
    ) {
        $old = if ($Pair -eq 'job') { New-SfStaleStatus 3 -Job $script:B } else { New-SfStaleStatus 3 -Guard $script:B }
        $out = Get-SfStaleStep $old
        $out.NeedsOwner | Should -BeFalse
        $out.Status.staleHead.runs | Should -Be 1
        $out.Status.staleHead.since | Should -BeExactly '2026-12-24T12:00:00Z'
        $out.Status.staleHead.jobCommit | Should -BeExactly $script:C
        $out.Status.staleHead.guardCommit | Should -BeExactly $script:A
    }

    It 'a first time after the time now is Not known: the time starts at this run, the count stays, and the owner is not asked' {
        $out = Get-SfStaleStep (New-SfStaleStatus 3 -Since '2026-12-24T12:00:01Z')
        $out.NeedsOwner | Should -BeFalse
        $out.Status.staleHead.runs | Should -Be 3
        $out.Status.staleHead.since | Should -BeExactly '2026-12-24T12:00:00Z'
        $out.Reason | Should -BeLike '*Not known: the time of the first run with these two commits.*'
    }

    It 'with no time of the run it is Not known: the job waits for the owner' {
        $out = Get-SfStaleStep -Change @{ now = $null }
        $out.NeedsOwner | Should -BeTrue
        $out.Reason | Should -BeLike 'Not known:*no time*'
    }

    It 'with staleHeadStays <Given>, a decision for another commit is only stale: the step table asks the guard' -ForEach @(
        @{ Given = 'missing'; Value = $null }, @{ Given = 'false'; Value = $false }, @{ Given = 'a word'; Value = 'yes' }
    ) {
        (Get-SfStaleStep -Change @{ staleHeadStays = $Value }).Step | Should -BeExactly 'ask-guard'
    }

    It 'a decision for the head of the job is never a stale head: the guard''s allow stands, and the count goes' {
        $out = Get-SfStaleStep (New-SfStaleStatus 2) -GuardCommit $script:C -Change @{ mergeCall = 'not-allowed' }
        $out.Reason | Should -BeLike 'The guard allowed the merge at commit*'
        $out.Status.staleHead | Should -BeNullOrEmpty
        $out.Status.Contains('staleHead') | Should -BeTrue
    }

    It 'a run whose CI result runs again takes the count away' {
        $out = Get-SfStaleStep (New-SfStaleStatus 2) -Change @{ guardDecision = $null; ciRuns = @(New-SfRun -Commit $script:C -Status 'in_progress') }
        $out.Reason | Should -BeExactly 'CI runs on the head commit.'
        $out.Status.staleHead | Should -BeNullOrEmpty
    }

    It 'a failed read (<What>) proves nothing about the two heads: the stale head stays as it was, and the failed read is counted' -ForEach @(
        @{ What = 'the branch'; Labels = $true }, @{ What = 'the job ticket'; Labels = $false }
    ) {
        $change = @{ guardDecision = $null; failedReads = @($What) }
        if (-not $Labels) { $change.labels = @() }
        $out = Get-SfStaleStep (New-SfStaleStatus 2) -Change $change
        $out.Step | Should -BeExactly 'read-wait'
        $out.Status.failedReadRuns | Should -Be 1
        $out.Status.staleHead.runs | Should -Be 2
        $out.Status.staleHead.since | Should -BeExactly '2026-12-24T09:30:00Z'
        { Write-SfBody $out.Status } | Should -Not -Throw
    }

    It 'a failed read with a stale head whose time is no time still writes its count: the bad stale head goes' {
        $out = Get-SfStaleStep (New-SfStaleStatus 2 -Since '2026-13-45T09:30:00Z') -Change @{ guardDecision = $null; failedReads = @('the branch') }
        Get-SfDoOrder $out | Should -BeExactly 'write-status'
        $out.Status.failedReadRuns | Should -Be 1
        $out.Status.staleHead | Should -BeNullOrEmpty
    }

    It 'past the limit with no branch in the second read: the owner restores the branch or stops the job (<Given>)' -ForEach @(
        @{ Given = 'true'; Value = $true; None = $true }, @{ Given = 'false'; Value = $false; None = $false }, @{ Given = 'a word'; Value = 'yes'; None = $false }
    ) {
        $out = Get-SfStaleStep (New-SfStaleStatus 2) -Change @{ staleHeadNoBranch = $Value }
        $out.NeedsOwner | Should -BeTrue
        $end = if ($None) { "The branch factory/job-$($out.Status.issue) is not on GitHub. Restore the branch at the head commit of the job. When the pull request shows the same commit, remove the label factory:needs-owner. To stop the job, close the job ticket." }
        else { 'Look at the head commit of the pull request on GitHub. When the branch and the pull request show the same commit, remove the label factory:needs-owner.' }
        $out.Reason | Should -BeExactly "$script:staleWhat The two commits differ for 2 hours or more, since 2026-12-24 09:30 UTC. $end"
    }

    It 'a status document that the schema refuses, <Runs> runs before: the writes are <Order>, one label write' -ForEach @(
        @{ Runs = 0; Order = 'labels,write-status'; Want = 'Not known: the coordinator could not make a new status document from what it read of the job.'; Count = 0 }
        @{ Runs = 2; Order = 'write-status,labels'; Want = $null; Count = 3 }
    ) {
        $status = if ($Runs) { New-SfStaleStatus $Runs } else { (Get-SfStaleStep).Status }
        $out = Get-SfStaleStep $status -Change @{ labels = @('factory:ci', 'round:2', 'worker:PC Claude') }
        Get-SfDoOrder $out | Should -BeExactly $Order
        $out.NeedsOwner | Should -BeTrue
        $out.Status.needsOwner | Should -BeTrue
        $out.Status.reason | Should -BeExactly $(if ($Want) { $Want } else { (Get-SfStaleStep $status).Reason })
        $out.Reason | Should -BeExactly $out.Status.reason
        if ($Count) { $out.Status.staleHead.runs | Should -Be $Count } else { $out.Status.staleHead | Should -BeNullOrEmpty }
    }

    It 'another account removed the label, and the schema refuses the new status document: the count stays with its wait' {
        $first = Get-SfStaleStep (New-SfStaleStatus 2)
        $out = Get-SfStaleStep $first.Status -Change @{ guardDecision = $null; labels = @('factory:ci', 'round:2', 'worker:PC Claude'); labelRules = [ordered]@{ ownerWait = $true; round = $null; workType = $null; known = $true } }
        $out.Status.reason | Should -BeLike 'An account that is not an owner removed the label*The two commits differ*'
        $out.Status.staleHead.runs | Should -Be 3
    }

    It 'another account removed the label of <What>: the label comes back and the count stays (<Runs> runs)' -ForEach @(
        @{ What = 'a wait that the status shows'; Before = 2; Shown = $true; Runs = 3 }
        @{ What = 'a wait that the status does not show, past the limit'; Before = 2; Shown = $false; Runs = 3 }
        @{ What = 'a wait that the status does not show, under the limit'; Before = 0; Shown = $false; Runs = 1 }
    ) {
        $status = if ($Before) { New-SfStaleStatus $Before } else { $null }
        if ($Shown) { $status = (Get-SfStaleStep $status).Status }
        $removed = @{ labelRules = [ordered]@{ ownerWait = $true; round = $null; workType = $null; known = $true } }
        if ($Shown) { $removed.guardDecision = $null }
        $out = Get-SfStaleStep $status -Change $removed
        $out.Reason | Should -BeLike 'An account that is not an owner removed the label*'
        Get-SfDoOrder $out | Should -BeExactly 'labels,write-status'
        $out.Status.needsOwner | Should -BeTrue
        $out.Status.staleHead.runs | Should -Be $Runs
        $out.Status.staleHead.guardCommit | Should -BeExactly $script:A
    }

    It 'another account changed the round after a wait for a stale head ended: that wait is another one, and the count goes' {
        $first = Get-SfStaleStep (New-SfStaleStatus 2)
        $out = Get-SfStaleStep $first.Status -Change @{ guardDecision = $null; labelRules = [ordered]@{ ownerWait = $false; round = 'The round changed.'; workType = $null; known = $true } }
        $out.Reason | Should -BeExactly 'The round changed.'
        $out.Status.staleHead | Should -BeNullOrEmpty
    }

    It 'the owner removed the label, and the two commits still differ: the job waits for the owner again' {
        $first = Get-SfStaleStep (New-SfStaleStatus 2)
        $out = Get-SfStaleStep $first.Status -Now $script:t0.AddMinutes(5)
        $out.NeedsOwner | Should -BeTrue
        Get-SfDoOrder $out | Should -BeExactly 'labels' -Because 'the status comment shows this wait already'
        $out.Reason | Should -BeExactly $first.Reason
    }

    It 'the owner label is on and the status does not show the wait, run <Run>: only the status is written, needsOwner <Owner>' -ForEach @(
        @{ Run = 1; Owner = $false; Want = 'The job waits for the owner.' }
        @{ Run = 3; Owner = $true; Want = 'Not known: which commit is the head of the pull request.*2 hours or more*' }
    ) {
        $old = if ($Run -gt 1) { New-SfStaleStatus ($Run - 1) } else { $null }
        $out = Get-SfStaleStep $old -Change @{ labels = @('factory:ci', 'worker:pc-claude', 'round:2', 'factory:needs-owner') }
        $out.Wait | Should -BeTrue
        $out.NeedsOwner | Should -BeTrue
        Get-SfDoOrder $out | Should -BeExactly 'write-status'
        $out.Status.needsOwner | Should -Be $Owner
        $out.Status.staleHead.runs | Should -Be $Run
        $out.Status.reason | Should -BeLike $Want
    }

    It 'the job is merged with the owner label on: the old count goes with the sentence of the state' {
        $out = Get-SfStaleStep (New-SfStaleStatus 2) -Change @{ guardDecision = $null; labels = @('factory:merged', 'worker:pc-claude', 'round:2', 'factory:needs-owner') }
        Get-SfDoOrder $out | Should -BeExactly 'write-status'
        $out.Status.staleHead | Should -BeNullOrEmpty
        $out.Status.reason | Should -BeExactly 'The job is merged.'
    }

    It 'a worker past its time limit comes before the guard: no stale head is counted, and the old count goes (SF-WORKER-TIME-LIMIT-1)' {
        $late = [ordered]@{ kind = 'builder'; round = 2; startCommit = $script:A; state = 'failed'; pastLimit = $true; limitMinutes = 1440 }
        $out = Get-SfStaleStep (New-SfStaleStatus 2) -Change @{ guardDecision = $null; ciRuns = @(New-SfRun -Commit $script:C -Status 'in_progress'); workers = @($late) }
        $out.Step | Should -Not -BeExactly 'stale-head'
        $out.Status.Contains('staleHead') | Should -BeTrue
        $out.Status.staleHead | Should -BeNullOrEmpty
    }

    It 'the reason of a stale head never accepts a risk that the decider was not sure of' {
        $reason = (Get-SfStaleStep (New-SfStaleStatus 2)).Reason
        InModuleScope SoftwareFactory -Parameters @{ r = $reason } {
            param($r)
            $series = [pscustomobject]@{ State = 'open'; After = [DateTimeOffset]::new(2026, 12, 24, 13, 0, 0, [TimeSpan]::Zero) }
            Get-SfRiskAccepted -ShownReason $r -Series $series -AnswerAt ([DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero)) | Should -BeFalse
        }
    }

    It 'the job has the owner label: nothing is written, and the reason with the two commits stays' {
        $first = Get-SfStaleStep (New-SfStaleStatus 2)
        $out = Get-SfStaleStep $first.Status -Change @{ guardDecision = $null; labels = @('factory:ci', 'worker:pc-claude', 'round:2', 'factory:needs-owner') }
        @($out.Actions).Count | Should -Be 0
        $out.Reason | Should -BeExactly $first.Reason
    }
}

# SF-DECIDER-FIRE-1 (design section 6, How the coordinator asks the decider).
Describe 'the step at To sort (Get-SfDeciderAskStep)' {
    BeforeAll {
        function Get-SfAskNext {
            param([AllowNull()][object]$Ask, [AllowNull()][object]$Paused = $false, [string[]]$Add = @(), [bool]$Owner = $false)
            Get-SfStep (New-SfJob @{ labels = @('factory:to-sort'); paused = $Paused; facts = [ordered]@{ add = $Add; needsOwner = $Owner; reason = 'The words.'; ask = $Ask } })
        }
    }

    It 'ask and start: the action, then the status; the job does not wait for the owner' -ForEach @(@{ Do = 'ask'; Question = $null }, @{ Do = 'start'; Question = [long]55 }) {
        $n = Get-SfAskNext ([ordered]@{ do = $Do; question = $Question; branch = 'trunk' })
        $n.Step | Should -BeExactly 'ask-decider'
        $n.Wait | Should -BeFalse
        $n.NeedsOwner | Should -BeFalse
        @($n.Actions | ForEach-Object { $_.do }) | Should -Be @('ask-decider', 'write-status')
        $n.Actions[0].question | Should -Be $Question
        $n.Actions[0].branch | Should -BeExactly 'trunk'
        $n.Status.reason | Should -BeExactly 'The words.'
    }

    It 'wait: no action but the status' {
        $n = Get-SfAskNext ([ordered]@{ do = 'wait'; question = $null; branch = 'trunk' })
        $n.Wait | Should -BeTrue
        @($n.Actions | ForEach-Object { $_.do }) | Should -Be @('write-status')
    }

    It 'too-new: nothing is written, also when the status shows an old wait, and the reason says Not known' {
        $n = Get-SfAskNext ([ordered]@{ do = 'too-new'; question = $null; branch = 'trunk' })
        $n.Wait | Should -BeTrue
        $n.NeedsOwner | Should -BeFalse
        @($n.Actions).Count | Should -Be 0
        $n.Reason | Should -BeExactly 'Not known: GitHub lists no run of the decider workflow for the new question yet. A later run reads the list again.'
    }

    # The reads of this run all worked, so the count starts again (design
    # section 14.1; review round 3). The status is written without the wait:
    # an old wait with a new time would undo the owner's answer (round 2).
    It 'too-new, and the status shows <Count> failed reads and a wait for the owner: <What>' -ForEach @(
        @{ Count = 3; What = 'the status, with the count 0 and no wait'; Writes = 1 }
        @{ Count = 1; What = 'the status, with the count 0 and no wait'; Writes = 1 }
        @{ Count = 0; What = 'nothing is written'; Writes = 0 }
    ) {
        $doc = (Get-SfAskNext ([ordered]@{ do = 'wait'; question = $null; branch = 'trunk' })).Status
        $doc.failedReadRuns = $Count
        $doc.needsOwner = $true
        $n = Get-SfStep (New-SfJob @{ labels = @('factory:to-sort'); paused = $false; statusComment = (Write-SfBody $doc)
                facts = [ordered]@{ add = @(); needsOwner = $false; reason = 'The words.'; ask = [ordered]@{ do = 'too-new'; question = $null; branch = 'trunk' } } })
        $n.Wait | Should -BeTrue
        $n.NeedsOwner | Should -BeFalse
        @($n.Actions).Count | Should -Be $Writes
        $n.Reason | Should -BeLike 'Not known: GitHub lists no run of the decider workflow*'
        if ($Writes) {
            $n.Actions[0].do | Should -BeExactly 'write-status'
            $n.Status.failedReadRuns | Should -Be 0
            $n.Status.needsOwner | Should -BeFalse
            $n.Status.reason | Should -BeExactly $n.Reason
        }
        else { $n.Status | Should -BeNullOrEmpty }
    }

    It 'the pause is <Paused>: nothing is asked' -ForEach @(@{ Paused = $true; Step = 'wait'; Words = 'The factory is paused. The coordinator does not ask the decider.' }, @{ Paused = $null; Step = 'wait-for-owner'; Words = 'Pause: Not known. *' }) {
        $n = Get-SfAskNext ([ordered]@{ do = 'ask'; question = $null; branch = 'trunk' }) -Paused $Paused
        $n.Step | Should -BeExactly $Step
        $n.Reason | Should -BeLike $Words
        @($n.Actions | Where-Object { $_.do -ceq 'ask-decider' }).Count | Should -Be 0
    }

    It '<Why>: Not known, the job waits for the owner, and nothing is asked' -ForEach @(
        @{ Why = 'no document'; Ask = 'ask' }
        @{ Why = 'an unknown word'; Ask = @{ do = 'other'; question = $null; branch = 'trunk' } }
        @{ Why = 'ask with a question id'; Ask = @{ do = 'ask'; question = [long]5; branch = 'trunk' } }
        @{ Why = 'start with no question id'; Ask = @{ do = 'start'; question = $null; branch = 'trunk' } }
        @{ Why = 'start with the id 0'; Ask = @{ do = 'start'; question = [long]0; branch = 'trunk' } }
        @{ Why = 'no branch'; Ask = @{ do = 'ask'; question = $null; branch = '' } }
        @{ Why = 'a label to add beside the ask'; Ask = @{ do = 'ask'; question = $null; branch = 'trunk' }; Add = @('scope:one-job') }
        @{ Why = 'the owner is needed beside the ask'; Ask = @{ do = 'ask'; question = $null; branch = 'trunk' }; Owner = $true }
    ) {
        $n = Get-SfAskNext $Ask -Add @($Add | Where-Object { $_ }) -Owner ([bool]$Owner)
        $n.Step | Should -BeExactly 'wait-for-owner'
        @($n.Actions | Where-Object { $_.do -ceq 'ask-decider' }).Count | Should -Be 0
    }
}
