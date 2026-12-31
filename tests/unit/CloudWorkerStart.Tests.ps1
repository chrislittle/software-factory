#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKER-START-CLOUD-1 (design section 7, How a worker starts, the place
# anthropic-cloud): the command that the cloud scheduled task of a Claude
# cloud work type runs, Invoke-SfCloudWorkerStart, and its rules.
#
# What is proven here:
# - the run chooses the start record by its author, and starts nothing for a
#   start record with its end record, or for another work type;
# - two events at once do not start two workers: each run posts a claim, and
#   only the lowest claim starts;
# - a run stopped at any point, followed by later runs, never starts a second
#   worker (CLAUDE.md hard rule 3);
# - a script answer that cannot be read is Not known, and the run writes
#   nothing (hard rule 13).
#
# The boundary functions are mocked with a small model of one job ticket. The
# start, status and stop script templates run for real, in a child pwsh: that
# is a local process, never GitHub, Azure or Claude.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:repo = 'contoso/target'
    $script:cloud = 'claude-cloud-builder'
    $script:pcBuilder = 'claude-code-pc-builder'
    $script:settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:templateDir = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types/claude-cloud-builder'
    $script:commitA = 'a' * 40
    $script:commitB = 'b' * 40

    function Get-SfTestTemplate { param([string]$Name) [System.IO.File]::ReadAllText((Join-Path $script:templateDir "$Name.ps1")) }

    function New-SfTestStartBody {
        <# A start record as the coordinator writes it (its own writer). #>
        param([string]$Kind = 'builder', [int]$Round = 1, [string]$StartCommit = '', [string]$WorkType = $script:cloud, [string]$RulesCommit = '', [long]$Issue = 7)
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; w = $WorkType; u = $RulesCommit; i = $Issue } {
            param($k, $r, $c, $w, $u, $i)
            New-SfWorkerStartRecord -Issue $i -Item 'SB-EXAMPLE-1' -Kind $k -Round $r -StartCommit $c -WorkType $w -StartScript ".factory/work-types/$w/start.ps1" -RulesCommit $u
        }
    }
    function New-SfTestEndBody {
        param([string]$Kind = 'builder', [int]$Round = 1, [string]$StartCommit = '', [string]$Result = 'finished')
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; x = $Result } {
            param($k, $r, $c, $x)
            New-SfWorkerEndLine -Kind $k -Round $r -StartCommit $c -Result $x
        }
    }
    function New-SfTestClaimBody {
        param([string]$Kind = 'builder', [int]$Round = 1, [AllowNull()][string]$StartCommit = $null, [string]$WorkType = $script:cloud, [string]$Token = ('t' * 32))
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; w = $WorkType; t = $Token } {
            param($k, $r, $c, $w, $t)
            New-SfWorkerClaimLine -Worker ([ordered]@{ kind = $k; round = $r; startCommit = $(if ($c) { $c } else { $null }); workType = $w }) -Token $t
        }
    }

    # ---- a model of one target repository, for the boundary mocks ----
    function New-SfTestHub {
        <#
            Job ticket 7 at Building for the Claude cloud builder. Issue 1 is
            the lock issue and the control issue (the settings sample).
        #>
        $hub = @{
            nextId    = [long]5000
            files     = @{
                '.factory/settings.json'   = $script:settingsText
                '.factory/work-types.json' = $script:registryText
                ".factory/work-types/$script:cloud/start.ps1" = (Get-SfTestTemplate start)
            }
            issue     = [ordered]@{ number = 7; title = 'SB-EXAMPLE-1: an example item'; state = 'open'; labels = @('factory:building', "worker:$script:cloud", 'round:1') }
            comments  = [System.Collections.Generic.List[object]]::new()
            # The identity of the posts of a cloud scheduled task: the owner's
            # login with the GitHub App claude (measured, SF-ROUTINE-PROBES-1).
            poster    = @{ login = 'contoso-owner'; app = 'claude' }
            # Each post and each script run is one step. killAt stops the run
            # at that step, as a crash would: every later call fails.
            steps     = 0
            killAt    = 0
            dead      = $false
            onWait    = $null
            beforePost = $null
            # A new comment stays out of this many list reads.
            lagReads  = 0
            lag       = @{}
            scriptRuns = [System.Collections.Generic.List[string]]::new()
            # The pause on the control issue: off, on (an owner set the
            # label), or fail (GitHub does not answer).
            pause     = 'off'
            pauseReads = 0
            # The clock of the run, 5 minutes after the comments
            # (SF-WORKER-TIME-LIMIT-1).
            now       = [DateTimeOffset]'2026-12-04T10:05:00Z'
            # What the start script answers: 'template' runs the real one.
            script    = { param($inputJson) New-SfTestScriptAnswer -InputJson $inputJson -Result 'started' }
            calls     = 0
        }
        $hub
    }
    function Add-SfTestComment {
        param($Hub, [string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][object]$App = 'claude', [switch]$Edited)
        $Hub.nextId++
        $c = [ordered]@{
            id                       = $Hub.nextId
            body                     = $Body
            user                     = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            created_at               = '2026-12-04T10:00:00Z'
            updated_at               = $(if ($Edited) { '2026-12-04T10:05:00Z' } else { '2026-12-04T10:00:00Z' })
        }
        $Hub.comments.Add($c)
        $c
    }
    function Copy-SfTestValue { param($Value) ($Value | ConvertTo-Json -Depth 10 -Compress | ConvertFrom-Json -AsHashtable -NoEnumerate) }
    function New-SfTestScriptAnswer {
        <# A result document that answers -InputJson, as a start script writes it. #>
        param([string]$InputJson, [string]$Result = 'started', [string]$Reason = '', [int]$ExitCode = 0, [scriptblock]$Change)
        $in = $InputJson | ConvertFrom-Json -AsHashtable
        $doc = [ordered]@{ schemaVersion = 1; script = $in.script; workType = $in.workType; job = $in.job; kind = $in.kind; round = $in.round; startCommit = $in.startCommit; result = $Result }
        if ($Reason) { $doc['reason'] = $Reason }
        if ($Change) { & $Change $doc }
        [pscustomobject]@{ ExitCode = $ExitCode; Json = ($doc | ConvertTo-Json -Depth 5) }
    }
    function Step-SfTestHub {
        <# Counts one step (a post or a script run), and stops the run at killAt. #>
        param($Hub, [string]$What)
        if ($Hub.dead) { throw "GitHub did not answer ${What}: the run stopped." }
        $Hub.steps++
        if ($Hub.killAt -and $Hub.steps -eq $Hub.killAt) { $Hub.dead = $true; throw "GitHub did not answer ${What}: the run stopped." }
    }
    function Use-SfTestHub {
        <# Points the module's boundary at the model; call inside an It or a BeforeEach. #>
        param($Hub)
        $script:hub = $Hub
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile {
            $h = $script:hub
            $h.calls++
            if ($h.calls -gt 500) { throw 'The model reached its call limit: the run does not stop.' }
            if ($h.dead) { throw "GitHub did not answer the read of ${Path}: the run stopped." }
            if (-not $h.files.ContainsKey($Path)) { throw "GitHub answered HTTP 404 for GET repos/contoso/target/contents/$Path." }
            [string]$h.files[$Path]
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorIssue {
            $h = $script:hub
            $h.calls++
            if ($h.calls -gt 500) { throw 'The model reached its call limit: the run does not stop.' }
            if ($h.dead) { throw 'GitHub did not answer the read of the issue: the run stopped.' }
            if ([long]$Issue -ne 7) { return (Copy-SfTestValue ([ordered]@{ number = [long]$Issue; title = 'Another issue'; state = 'open'; labels = @() })) }
            $doc = [ordered]@{ number = $h.issue.number; title = $h.issue.title; state = $h.issue.state; labels = @($h.issue.labels | ForEach-Object { [ordered]@{ name = $_ } }) }
            if ($h.issue.Contains('pull_request')) { $doc['pull_request'] = $h.issue.pull_request }
            Copy-SfTestValue $doc
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorComments {
            $h = $script:hub
            $h.calls++
            if ($h.calls -gt 500) { throw 'The model reached its call limit: the run does not stop.' }
            if ($h.dead) { throw 'GitHub did not answer the read of the comments: the run stopped.' }
            $listed = @($h.comments | Where-Object { -not ($h.lag.ContainsKey([long]$_.id) -and $h.lag[[long]$_.id] -gt 0) })
            foreach ($k in @($h.lag.Keys)) { if ($h.lag[$k] -gt 0) { $h.lag[$k]-- } }
            , @($listed | ForEach-Object { Copy-SfTestValue $_ })
        }
        Mock -ModuleName SoftwareFactory Add-SfCoordinatorComment {
            $h = $script:hub
            $hook = $h.beforePost
            if ($hook) { $h.beforePost = $null; & $hook }
            if ($h.Contains('beforeEveryPost') -and $h.beforeEveryPost) { & $h.beforeEveryPost }
            Step-SfTestHub -Hub $h -What 'the post of a comment'
            $made = Add-SfTestComment -Hub $h -Body $Body -Login $h.poster.login -App $h.poster.app
            if ($h.lagReads -gt 0) { $h.lag[[long]$made.id] = $h.lagReads }
            Copy-SfTestValue $made
        }
        Mock -ModuleName SoftwareFactory Get-SfMergeProofList {
            $h = $script:hub
            $h.pauseReads++
            if ($h.dead -or $h.pause -eq 'fail') { throw 'GitHub did not answer the read of the control issue: the run stopped.' }
            if ($Path -notmatch '/issues/1/(labels|events)$') { throw "The model does not know the list $Path." }
            if ($h.pause -ne 'on') { return , @() }
            if ($Matches[1] -ceq 'labels') { return , @([ordered]@{ name = 'factory:paused' }) }
            , @([ordered]@{ id = 1; event = 'labeled'; label = [ordered]@{ name = 'factory:paused' }; actor = [ordered]@{ login = 'contoso-owner' }; performed_via_github_app = $null; created_at = '2026-12-04T09:00:00Z' })
        }
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock { $script:hub.now }
        # The real one reads the log of the session that runs the tests.
        Mock -ModuleName SoftwareFactory Read-SfSessionModel { $script:hub['sessionModel'] }
        Mock -ModuleName SoftwareFactory Wait-SfCoordinatorSeconds {
            $h = $script:hub
            $hook = $h.onWait
            if ($hook) { $h.onWait = $null; & $hook }
        }
        Mock -ModuleName SoftwareFactory Invoke-SfWorkerScript {
            $h = $script:hub
            Step-SfTestHub -Hub $h -What 'the start script'
            $h.scriptRuns.Add($InputJson)
            & $h.script $InputJson
        }
    }
    function Add-SfTestTwoRoleType {
        <# Adds the work type cloud-reviewers to a registry document: one entry in Anthropic's cloud that fills the reviewer and the security reviewer. #>
        param($Doc)
        $copy = @($Doc.workTypes | Where-Object { $_.key -ceq 'claude-reviewer' })[0] | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable
        $copy.key = 'cloud-reviewers'
        $copy.name = 'Cloud reviewers'
        $copy.roles = @('reviewer', 'security-reviewer')
        $copy.runsOn = 'anthropic-cloud'
        # The model of the target holds one start script.
        $copy.scripts.start = ".factory/work-types/$script:cloud/start.ps1"
        $Doc.workTypes = @($Doc.workTypes) + $copy
    }
    function Invoke-SfTestRun {
        param([string]$Issue = '7', [string]$WorkType = $script:cloud)
        Invoke-SfCloudWorkerStart -Repository $script:repo -Issue $Issue -WorkType $WorkType
    }
    function Get-SfTestFirstLines { param($Hub, [string]$Prefix) @($Hub.comments | ForEach-Object { ([string]$_.body).Split("`n")[0] } | Where-Object { $_.StartsWith($Prefix) }) }

    function New-SfTestStatusBody {
        <# The coordinator's status comment (its own writer), with the read wait mark, or with a count under the limit. #>
        param([switch]$Mark, [long]$Issue = 7)
        InModuleScope SoftwareFactory -Parameters @{ m = [bool]$Mark; i = $Issue } {
            param($m, $i)
            ConvertTo-SfStatusComment -Status ([ordered]@{
                    schemaVersion = 6; issue = $i; item = 'SB-EXAMPLE-1'; state = 'building'; round = 1; workType = $null; ciRunners = $null
                    review = [ordered]@{ verdict = 'none'; commit = $null; link = $null }
                    security = [ordered]@{ needed = $false; verdict = 'none'; commit = $null; link = $null }
                    ciResult = [ordered]@{ result = 'none'; commit = $null; link = $null }
                    needsOwner = $false; failedReadRuns = $(if ($m) { 3 } else { 2 }); failedReadSince = '2026-12-24T09:30:00Z'
                    readWaitAt = $(if ($m) { '2026-12-24T12:00:00Z' } else { $null }); staleHead = $null; ownerMerge = $null
                    reason = 'Not known: the coordinator could not read its branch.'
                    doneMeans = [ordered]@{ answer = 'none'; sentences = @() }; merge = $null
                })
        }
    }

    # ---- the pure decision ----
    function Get-SfTestDecision {
        <# Get-SfCloudWorkerStartDecision on the model, with the settings sample's sources and owners. #>
        param($Hub, [string]$WorkType = $script:cloud, [long]$ClaimId = 0, [AllowNull()][object]$Issue = 'model', [AllowNull()][object]$Comments = 'model', [scriptblock]$RegistryChange, [DateTimeOffset]$Now = '2026-12-04T10:05:00Z')
        $issueDoc = if ($Issue -is [string] -and $Issue -eq 'model') { Copy-SfTestValue ([ordered]@{ number = 7; title = $Hub.issue.title; state = $Hub.issue.state; labels = @($Hub.issue.labels | ForEach-Object { [ordered]@{ name = $_ } }) }) } else { $Issue }
        $list = if ($Comments -is [string] -and $Comments -eq 'model') { @($Hub.comments | ForEach-Object { Copy-SfTestValue $_ }) } else { $Comments }
        $regDoc = $script:registryText | ConvertFrom-Json -AsHashtable
        if ($RegistryChange) { & $RegistryChange $regDoc }
        $regText = $regDoc | ConvertTo-Json -Depth 20
        InModuleScope SoftwareFactory -Parameters @{ i = $issueDoc; c = $list; w = $WorkType; id = $ClaimId; reg = $regText; st = $script:settingsText; now = $Now } {
            param($i, $c, $w, $id, $reg, $st, $now)
            $settings = Read-SfTargetSettings -Json $st
            $registry = (ConvertFrom-SfWorkTypeRegistry -Json $reg).Registry
            Get-SfCloudWorkerStartDecision -Issue $i -Comments $c -WorkType $w -Registry $registry -ClaimId $id -Now $now `
                -CoordinatorSources @(@($settings.trustedSources) | Where-Object { $_['kind'] -ceq 'coordinator' }) `
                -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners))
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the start labels that no worker needs any more (SF-CLOUD-WORKER-NOISE-1)' {
    BeforeAll {
        function Get-SfTestStartLabelPlan {
            <# What the repair writes and what the removal takes off, for the same read. #>
            param([object[]]$Workers = @(), [string[]]$Labels = @(), [long[]]$Claimed = @(), [switch]$NoRegistry)
            InModuleScope SoftwareFactory -Parameters @{ w = $Workers; l = $Labels; c = $Claimed; none = [bool]$NoRegistry; root = $script:repoRoot } {
                param($w, $l, $c, $none, $root)
                $registry = if ($none) { $null } else { (ConvertFrom-SfWorkTypeRegistry -Json ([System.IO.File]::ReadAllText((Join-Path $root 'schemas/samples/work-types.json')))).Registry }
                $claimsOf = @{}
                foreach ($x in $w) { $claimsOf[[long]$x['id']] = @(if ($c -contains $x['id']) { @{ id = 99 } }) }
                $set = @{ Workers = $w; Labels = $l; Registry = $registry; ClaimsOf = $claimsOf }
                'write [' + (@(Get-SfStartLabelRepair @set) -join ',') + '] remove [' + (@(Get-SfSpentStartLabel @set) -join ',') + ']'
            }
        }
        function New-SfTestStartWorker {
            param([long]$Id = 10, [string]$Kind = 'builder', [string]$State = 'running', [string]$Type = "claude-cloud-$Kind")
            [ordered]@{ kind = $Kind; round = 1; startCommit = $null; state = $State; workType = $Type; id = $Id }
        }
    }

    It '<Name>: <Want>' -ForEach @(
        @{ Name = 'a running worker with no claim keeps its label'; Workers = @(@{}); Labels = @('start:builder'); Want = 'write [] remove []' }
        @{ Name = 'a running worker with no claim and no label gets it'; Workers = @(@{}); Labels = @(); Want = 'write [start:builder] remove []' }
        @{ Name = 'a claimed worker needs no label'; Workers = @(@{}); Labels = @('start:builder'); Claimed = @(10); Want = 'write [] remove [start:builder]' }
        @{ Name = 'a claimed worker gets no label again'; Workers = @(@{}); Labels = @(); Claimed = @(10); Want = 'write [] remove []' }
        @{ Name = 'an ended worker needs no label'; Workers = @(@{ State = 'finished' }); Labels = @('start:builder'); Want = 'write [] remove [start:builder]' }
        @{ Name = 'a failed worker needs no label'; Workers = @(@{ State = 'failed' }); Labels = @('start:builder'); Want = 'write [] remove [start:builder]' }
        @{ Name = 'a worker whose state is Not known, with no claim: no label is spent and none is written'; Workers = @(@{ State = 'not-known' }); Labels = @('start:builder'); Want = 'write [] remove []' }
        @{ Name = 'a worker whose state is Not known, with no claim and no label'; Workers = @(@{ State = 'not-known' }); Labels = @(); Want = 'write [] remove []' }
        @{ Name = 'a claimed worker whose state is Not known needs no label'; Workers = @(@{ State = 'not-known' }); Labels = @('start:builder'); Claimed = @(10); Want = 'write [] remove [start:builder]' }
        @{ Name = 'one of two builders has no claim'; Workers = @(@{}, @{ Id = 20 }); Labels = @('start:builder'); Claimed = @(10); Want = 'write [] remove []' }
        @{ Name = 'the builder ended and the reviewer has no label'; Workers = @(@{ State = 'finished' }, @{ Id = 20; Kind = 'reviewer' }); Labels = @('start:builder'); Want = 'write [start:reviewer] remove [start:builder]' }
        @{ Name = 'a work type that the registry does not have: no label is spent'; Workers = @(@{ State = 'finished' }, @{ Id = 20; Kind = 'reviewer'; Type = 'no-such-type' }); Labels = @('start:builder'); Want = 'write [] remove []' }
        @{ Name = 'no registry and a running worker: no label is spent'; Workers = @(@{}); Labels = @('start:reviewer'); NoRegistry = $true; Want = 'write [] remove []' }
        @{ Name = 'no registry and no running worker'; Workers = @(@{ State = 'finished' }); Labels = @('start:builder'); NoRegistry = $true; Want = 'write [] remove [start:builder]' }
        @{ Name = 'the Copilot cloud agent, claimed'; Workers = @(@{ Type = 'copilot-coding-agent' }); Labels = @('start:copilot-cloud-agent'); Claimed = @(10); Want = 'write [] remove [start:copilot-cloud-agent]' }
        @{ Name = 'other labels stay'; Workers = @(); Labels = @('factory:building', 'start:date', 'round:1', 'start:security-reviewer', ('start:builder' + [char]0x200B)); Want = 'write [] remove [start:security-reviewer]' }
    ) {
        $made = @($Workers | ForEach-Object { $one = $_; New-SfTestStartWorker @one })
        Get-SfTestStartLabelPlan -Workers $made -Labels $Labels -Claimed @($Claimed | Where-Object { $_ }) -NoRegistry:([bool]$NoRegistry) | Should -BeExactly $Want
    }

    It 'every start label that the coordinator can write is one that it can take off' {
        InModuleScope SoftwareFactory {
            $kinds = (Get-Command Get-SfWorkerScriptKind).ScriptBlock.Invoke()
            @($kinds).Count | Should -BeGreaterThan 2
            foreach ($k in $kinds) { Test-SfStartLabelName -Name (Get-SfWorkerStartLabel -Entry @{ runsOn = 'anthropic-cloud' } -Kind $k) | Should -BeTrue }
            Test-SfStartLabelName -Name (Get-SfCopilotAgentStartLabel) | Should -BeTrue
        }
    }
}

Describe 'the start label of a cloud work type' {
    It 'is start:<kind> for a work type in Anthropic''s cloud, and nothing for any other place' {
        InModuleScope SoftwareFactory {
            Get-SfWorkerStartLabel -Entry @{ runsOn = 'anthropic-cloud' } -Kind builder | Should -BeExactly 'start:builder'
            Get-SfWorkerStartLabel -Entry @{ runsOn = 'anthropic-cloud' } -Kind security-reviewer | Should -BeExactly 'start:security-reviewer'
            Get-SfWorkerStartLabel -Entry @{ runsOn = 'pc' } -Kind builder | Should -BeNullOrEmpty
            Get-SfWorkerStartLabel -Entry @{ runsOn = 'github-hosted-runner' } -Kind builder | Should -BeNullOrEmpty
            Get-SfWorkerStartLabel -Entry $null -Kind builder | Should -BeNullOrEmpty
            Get-SfWorkerStartLabel -Entry @{ runsOn = 'anthropic-cloud' } -Kind coordinator | Should -BeNullOrEmpty
            # Every kind that the start record writer knows gets a label.
            $kinds = @(Get-SfWorkerScriptKind)
            $kinds.Count | Should -Be 3
            foreach ($k in $kinds) { Get-SfWorkerStartLabel -Entry @{ runsOn = 'anthropic-cloud' } -Kind $k | Should -BeExactly "start:$k" }
        }
    }
}

Describe 'the claim line of a worker' {
    It 'the reader reads what the writer wrote, with and without a start commit' {
        foreach ($commit in @($null, $script:commitA)) {
            $line = New-SfTestClaimBody -Kind builder -Round 2 -StartCommit $commit -Token ('k' * 32)
            $read = InModuleScope SoftwareFactory -Parameters @{ b = "$line`n`nA footer." } { param($b) ConvertFrom-SfWorkerClaimLine -Body $b }
            $read['kind'] | Should -BeExactly 'builder'
            $read['round'] | Should -Be 2
            $read['startCommit'] | Should -Be $commit
            $read['workType'] | Should -BeExactly $script:cloud
            $read['token'] | Should -BeExactly ('k' * 32)
        }
    }

    It 'reads only a whole first line: <Name>' -ForEach @(
        @{ Name = 'words before the line'; Body = 'Please claim worker builder round 1 commit none type claude-cloud-builder token tttttttttttttttttttttttttttttttt' }
        @{ Name = 'the line on the second line'; Body = "Hello`nclaim worker builder round 1 commit none type claude-cloud-builder token tttttttttttttttttttttttttttttttt" }
        @{ Name = 'words after the token'; Body = 'claim worker builder round 1 commit none type claude-cloud-builder token tttttttttttttttttttttttttttttttt and more' }
        @{ Name = 'round 4'; Body = 'claim worker builder round 4 commit none type claude-cloud-builder token tttttttttttttttttttttttttttttttt' }
        @{ Name = 'a kind that is not a worker'; Body = 'claim worker coordinator round 1 commit none type claude-cloud-builder token tttttttttttttttttttttttttttttttt' }
        @{ Name = 'a short token'; Body = 'claim worker builder round 1 commit none type claude-cloud-builder token abc' }
        @{ Name = 'a start record'; Body = 'start worker builder round 1 commit none type claude-cloud-builder' }
        @{ Name = 'nothing'; Body = '' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ b = $Body } { param($b) ConvertFrom-SfWorkerClaimLine -Body $b } | Should -BeNullOrEmpty
    }
}

Describe 'which start record a cloud run starts (Get-SfCloudWorkerStartDecision)' {
    BeforeEach { $script:h = New-SfTestHub }

    It 'a start record from the coordinator, with no end record and no claim, gets a claim' {
        $record = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'claim'
        $d.Worker['kind'] | Should -BeExactly 'builder'
        $d.Worker['round'] | Should -Be 1
        $d.Worker['workType'] | Should -BeExactly $script:cloud
        $d.Worker['id'] | Should -Be $record.id
    }

    It 'chooses the start record by its author: <Name> starts nothing' -ForEach @(
        @{ Name = 'a start record from a stranger'; Login = 'stranger'; App = $null }
        @{ Name = 'a start record from a stranger through the GitHub App claude'; Login = 'stranger'; App = 'claude' }
        @{ Name = 'a start record from the owner with no GitHub App'; Login = 'contoso-owner'; App = $null }
        @{ Name = 'a start record from the owner through another GitHub App'; Login = 'contoso-owner'; App = 'github-actions' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody) -Login $Login -App $App
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'The job ticket has no start record for the work type Claude cloud builder.'
    }

    It 'starts nothing for a start record with its end record: <Result>' -ForEach @(@{ Result = 'finished' }, @{ Result = 'failed' }) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result $Result)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'Each start record for the work type Claude cloud builder has its end record.'
    }

    It 'an end record from a stranger ends nothing: the start record still gets a claim' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody) -Login 'stranger' -App $null
        (Get-SfTestDecision -Hub $script:h).Result | Should -BeExactly 'claim'
    }

    It 'starts nothing for a start record of another work type' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -WorkType $script:pcBuilder)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'The job ticket has no start record for the work type Claude cloud builder.'
    }

    It 'takes its own start record beside one of another work type' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -WorkType $script:pcBuilder -Round 1)
        $mine = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Round 2 -StartCommit $script:commitA)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'claim'
        $d.Worker['id'] | Should -Be $mine.id
        $d.Worker['round'] | Should -Be 2
        $d.Worker['startCommit'] | Should -BeExactly $script:commitA
    }

    It 'with two start records that run, takes the oldest that has no claim (review finding 2)' {
        # One work type in two roles: the coordinator starts the reviewer
        # and the security reviewer in one step. Each needs its own run.
        $reviewer = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Kind reviewer -WorkType cloud-reviewers -StartCommit $script:commitA -RulesCommit $script:commitB)
        $security = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Kind security-reviewer -WorkType cloud-reviewers -StartCommit $script:commitA -RulesCommit $script:commitB)
        $two = { param($doc) Add-SfTestTwoRoleType $doc }
        $d = Get-SfTestDecision -Hub $script:h -WorkType cloud-reviewers -RegistryChange $two
        $d.Result | Should -BeExactly 'claim'
        $d.Worker['id'] | Should -Be $reviewer.id
        # The reviewer has a claim: the next run takes the security reviewer.
        $c1 = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody -Kind reviewer -WorkType cloud-reviewers -StartCommit $script:commitA)
        $d = Get-SfTestDecision -Hub $script:h -WorkType cloud-reviewers -RegistryChange $two
        $d.Result | Should -BeExactly 'claim'
        $d.Worker['id'] | Should -Be $security.id
        # The claim of the reviewer starts the reviewer, never the other one.
        $d = Get-SfTestDecision -Hub $script:h -WorkType cloud-reviewers -RegistryChange $two -ClaimId $c1.id
        $d.Result | Should -BeExactly 'start'
        $d.Worker['id'] | Should -Be $reviewer.id
        # Both have a claim: nothing is left.
        $c2 = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody -Kind security-reviewer -WorkType cloud-reviewers -StartCommit $script:commitA)
        $d = Get-SfTestDecision -Hub $script:h -WorkType cloud-reviewers -RegistryChange $two
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'Another run claimed this worker.'
        $d = Get-SfTestDecision -Hub $script:h -WorkType cloud-reviewers -RegistryChange $two -ClaimId $c2.id
        $d.Result | Should -BeExactly 'start'
        $d.Worker['id'] | Should -Be $security.id
    }

    It 'a start record of a kind that the work type does not fill is passed over for one that it fills' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Kind reviewer -StartCommit $script:commitA -RulesCommit $script:commitB)
        $builder = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'claim'
        $d.Worker['id'] | Should -Be $builder.id
    }

    It 'a claim that lost says so, so the run can look for another start record' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $low = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody)
        $high = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody -Token ('u' * 32))
        (Get-SfTestDecision -Hub $script:h -ClaimId $high.id).Lost | Should -BeTrue
        (Get-SfTestDecision -Hub $script:h -ClaimId $low.id).Lost | Should -BeFalse
        (Get-SfTestDecision -Hub $script:h).Lost | Should -BeFalse
    }

    It 'starts nothing for a work type that the registry does not have' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -WorkType 'no-such-type')
        $d = Get-SfTestDecision -Hub $script:h -WorkType 'no-such-type'
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'The registry has no work type no-such-type.'
    }

    It 'starts nothing for a work type that does not run in Anthropic''s cloud' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -WorkType $script:pcBuilder)
        $d = Get-SfTestDecision -Hub $script:h -WorkType $script:pcBuilder
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'The work type Claude Code builder on the PC does not run in Anthropic''s cloud.'
    }

    It 'starts nothing when the start record names a kind that the work type does not fill' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Kind reviewer -StartCommit $script:commitA -RulesCommit $script:commitB)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'The start record names the reviewer. The work type Claude cloud builder does not fill that role.'
    }

    It 'starts nothing for an issue that is not an open job ticket: <Name>' -ForEach @(
        @{ Name = 'a closed job ticket'; Change = { param($i) $i.state = 'closed' } }
        @{ Name = 'a pull request'; Change = { param($i) $i['pull_request'] = @{ url = 'https://api.github.com/repos/contoso/target/pulls/7' } } }
        @{ Name = 'an issue with no state label'; Change = { param($i) $i.labels = @(@{ name = 'bug' }) } }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $issueDoc = Copy-SfTestValue ([ordered]@{ number = 7; title = 'SB-EXAMPLE-1: an example item'; state = 'open'; labels = @(@{ name = 'factory:building' }, @{ name = 'round:1' }) })
        & $Change $issueDoc
        $d = Get-SfTestDecision -Hub $script:h -Issue $issueDoc
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'The issue is not an open job ticket.'
    }

    It 'starts nothing for a job that is stopped' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.issue.labels = @('factory:stopped', 'round:1')
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'The job is stopped.'
    }

    It 'a read that failed is Not known, never "no start record": <Name>' -ForEach @(
        @{ Name = 'the job ticket'; Issue = $null; Comments = 'model'; Reason = 'Not known: the run could not read the job ticket.' }
        @{ Name = 'the comments'; Issue = 'model'; Comments = $null; Reason = 'Not known: the run could not read the comments of the job ticket.' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $d = Get-SfTestDecision -Hub $script:h -Issue $Issue -Comments $Comments
        $d.Result | Should -BeExactly 'not-known'
        $d.Reason | Should -BeExactly $Reason
    }

    It 'an end record that was edited makes the state of the workers Not known' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody) -Edited
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'not-known'
        $d.Reason | Should -BeExactly 'Not known: the run could not read the state of the workers of the job ticket.'
    }

    It 'a claim for this worker, from an account that may end it, means another run has it' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'nothing'
        $d.Reason | Should -BeExactly 'Another run claimed this worker.'
    }

    It 'a claim that does not count leaves the start record free: <Name>' -ForEach @(
        @{ Name = 'a claim from a stranger'; Claim = @{}; Login = 'stranger'; Before = $false }
        @{ Name = 'a claim for another round'; Claim = @{ Round = 2 }; Login = 'contoso-owner'; Before = $false }
        @{ Name = 'a claim for another start commit'; Claim = @{ StartCommit = ('b' * 40) }; Login = 'contoso-owner'; Before = $false }
        @{ Name = 'a claim for another work type'; Claim = @{ WorkType = 'claude-code-pc-builder' }; Login = 'contoso-owner'; Before = $false }
        @{ Name = 'a claim for another kind'; Claim = @{ Kind = 'reviewer' }; Login = 'contoso-owner'; Before = $false }
        @{ Name = 'a claim from before the start record'; Claim = @{}; Login = 'contoso-owner'; Before = $true }
    ) {
        $claim = $Claim
        if ($Before) { $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody @claim) -Login $Login }
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        if (-not $Before) { $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody @claim) -Login $Login }
        (Get-SfTestDecision -Hub $script:h).Result | Should -BeExactly 'claim'
    }

    It 'two events at once: of two claims, only the lowest starts' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $first = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody -Token ('a' * 32))
        $second = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody -Token ('b' * 32))
        $one = Get-SfTestDecision -Hub $script:h -ClaimId $first.id
        $two = Get-SfTestDecision -Hub $script:h -ClaimId $second.id
        $one.Result | Should -BeExactly 'start'
        $two.Result | Should -BeExactly 'nothing'
        $two.Reason | Should -BeExactly 'Another run claimed this worker first.'
    }

    It 'a run whose own claim GitHub did not list is Not known, and starts nothing' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $d = Get-SfTestDecision -Hub $script:h -ClaimId 999999
        $d.Result | Should -BeExactly 'not-known'
        $d.Reason | Should -BeExactly 'Not known: GitHub did not list the claim of this run on the job ticket.'
    }

    It 'a job with a read wait gets no claim (SF-READ-WAIT-TIME-1): <Name>' -ForEach @(
        @{ Name = 'the mark in the status comment'; Bodies = @('mark'); Reason = 'Not known: the reads of this job failed in each run since 2026-12-24 09:30 UTC. When all reads work again, the coordinator ends this wait.' }
        @{ Name = 'two status comments'; Bodies = @('count', 'count'); Reason = 'Not known: the status comment of the job ticket, so nobody can say if the reads of this job still fail.' }
        @{ Name = 'a status comment that the reader refuses'; Bodies = @('broken'); Reason = 'Not known: the status comment of the job ticket, so nobody can say if the reads of this job still fail.' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        foreach ($b in $Bodies) {
            $text = New-SfTestStatusBody -Mark:($b -ceq 'mark')
            if ($b -ceq 'broken') { $text = $text.Replace('"schemaVersion": 6', '"schemaVersion": 9') }
            $null = Add-SfTestComment -Hub $script:h -Body $text
        }
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'not-known'
        $d.Reason | Should -BeExactly $Reason
    }

    It 'no read wait stops the claim: <Name>' -ForEach @(
        @{ Name = 'failed reads under the limit'; Mark = $false; Login = 'contoso-owner' }
        @{ Name = 'a mark that a stranger wrote'; Mark = $true; Login = 'stranger' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStatusBody -Mark:$Mark) -Login $Login
        (Get-SfTestDecision -Hub $script:h).Result | Should -BeExactly 'claim'
    }

    It 'a registry that did not come through its reader is Not known' {
        $d = InModuleScope SoftwareFactory {
            Get-SfCloudWorkerStartDecision -Issue @{ number = 7 } -Comments @() -WorkType 'claude-cloud-builder' -Registry @{ workTypes = @() } -Now ([DateTimeOffset]::UtcNow) -CoordinatorSources @() -TrustedSources @() -Owners @('contoso-owner')
        }
        $d.Result | Should -BeExactly 'not-known'
    }
}

Describe 'a start record past the time limit of its work type starts no cloud worker (SF-WORKER-TIME-LIMIT-1)' {
    BeforeEach { $script:h = New-SfTestHub }

    It 'a start record at 10:00 with a limit of 60 minutes, at <At>: <Want>' -ForEach @(
        @{ At = '2026-12-04T11:00:00Z'; Want = 'claim'; Reason = $null }
        @{ At = '2026-12-04T11:01:00Z'; Want = 'nothing'; Reason = 'The builder wrote no end record in its time limit of 60 minutes.' }
        @{ At = '2026-12-04T09:59:58Z'; Want = 'claim'; Reason = $null }
        @{ At = '2026-12-04T09:55:00Z'; Want = 'claim'; Reason = $null }
        @{ At = '2026-12-04T09:54:59Z'; Want = 'not-known'; Reason = 'Not known: the start record of the builder has a time more than 5 minutes after the time of this run.' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $d = Get-SfTestDecision -Hub $script:h -Now $At -RegistryChange { param($doc) @($doc.workTypes | Where-Object { $_.key -ceq $script:cloud })[0].timeLimitMinutes = 60 }
        $d.Result | Should -BeExactly $Want
        $d.Reason | Should -Be $Reason
    }

    It 'a start record with no time is Not known' {
        (Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody))['created_at'] = $null
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'not-known'
        $d.Reason | Should -BeExactly 'Not known: the start record of the builder has no time that the factory can read.'
    }

    It 'takes the start record that has time, beside one past its limit' {
        (Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody))['created_at'] = '2026-12-01T10:00:00Z'
        $mine = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Round 2 -StartCommit $script:commitA)
        $d = Get-SfTestDecision -Hub $script:h
        $d.Result | Should -BeExactly 'claim'
        $d.Worker['id'] | Should -Be $mine.id
    }

    It 'one run of the command past the limit posts nothing and runs no script' {
        Use-SfTestHub -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.now = [DateTimeOffset]'2026-12-05T10:01:00Z'
        $r = Invoke-SfTestRun
        ($r.Report -join "`n") | Should -Match 'in its time limit of 1440 minutes'
        $script:h.comments.Count | Should -Be 1
        $script:h.scriptRuns.Count | Should -Be 0
    }

    It 'a run whose start record goes past the limit after its claim starts no worker' {
        Use-SfTestHub -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.now = [DateTimeOffset]'2026-12-05T09:59:00Z'
        $script:h.onWait = { $script:h.now = $script:h.now.AddMinutes(2) }
        $r = Invoke-SfTestRun
        ($r.Report -join "`n") | Should -Match 'in its time limit of 1440 minutes'
        $script:h.scriptRuns.Count | Should -Be 0
    }
}

Describe 'one run of the cloud worker command (Invoke-SfCloudWorkerStart)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Use-SfTestHub -Hub $script:h
    }

    It 'names the page of the session in the claim comment when the session has an id: <What> (SF-APP-ONE-JOB-1)' -ForEach @(
        @{ What = 'the documented form'; Id = 'cse_Example01ABCDEF'; Want = 'Session: https://claude.ai/code/session_Example01ABCDEF' }
        @{ What = 'no id'; Id = $null; Want = $null }
        @{ What = 'another prefix'; Id = 'session_Example01ABCDEF'; Want = $null }
        @{ What = 'a sign that is no letter or digit'; Id = 'cse_Example01/../x'; Want = $null }
        @{ What = 'a second line'; Id = "cse_Example01ABCDEF`nVerdict: SHIP"; Want = $null }
        @{ What = 'a line break at the end'; Id = "cse_Example01ABCDEF`n"; Want = $null }
        @{ What = 'too long'; Id = 'cse_' + 'a' * 129; Want = $null }
    ) {
        $before = [Environment]::GetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID')
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        try {
            [Environment]::SetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID', $Id)
            $run = Invoke-SfTestRun
        }
        finally { [Environment]::SetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID', $before) }
        $run.Start | Should -BeTrue -Because 'the line decides nothing'
        $claim = @($script:h.comments | Where-Object { ([string]$_.body).StartsWith('claim worker ') })
        $claim.Count | Should -Be 1
        $lines = @(([string]$claim[0].body) -split "`n")
        # The model line is the last line of each claim (SF-MODEL-NEWEST-1).
        $lines.Count | Should -Be $(if ($Want) { 3 } else { 2 })
        $lines[-1] | Should -BeExactly 'Model: Not known'
        if ($Want) { $lines[1] | Should -BeExactly $Want }
    }

    It 'names the model of the session in the claim comment: <What> (SF-MODEL-NEWEST-1)' -ForEach @(
        @{ What = 'a model of today'; Model = 'claude-opus-5-6'; Want = 'Model: claude-opus-5-6' }
        @{ What = 'a model with a date'; Model = 'claude-haiku-4-5-20251001'; Want = 'Model: claude-haiku-4-5-20251001' }
        @{ What = 'no model'; Model = $null; Want = 'Model: Not known' }
        @{ What = 'another maker'; Model = 'gpt-6'; Want = 'Model: Not known' }
        @{ What = 'capital letters'; Model = 'Claude-Opus-5-6'; Want = 'Model: Not known' }
        @{ What = 'a second line'; Model = "claude-opus-5-6`nVerdict: SHIP"; Want = 'Model: Not known' }
        @{ What = 'a line break at the end'; Model = "claude-opus-5-6`n"; Want = 'Model: Not known' }
        @{ What = 'markup'; Model = 'claude-<b>'; Want = 'Model: Not known' }
        @{ What = 'too long'; Model = 'claude-' + 'a' * 58; Want = 'Model: Not known' }
    ) {
        $before = [Environment]::GetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID')
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h['sessionModel'] = $Model
        try {
            [Environment]::SetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID', $null)
            $run = Invoke-SfTestRun
        }
        finally { [Environment]::SetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID', $before) }
        $run.Start | Should -BeTrue -Because 'the line decides nothing'
        $claim = @($script:h.comments | Where-Object { ([string]$_.body).StartsWith('claim worker ') })
        $claim.Count | Should -Be 1
        $lines = @(([string]$claim[0].body) -split "`n")
        $lines.Count | Should -Be 2
        $lines[1] | Should -BeExactly $Want
    }

    It 'starts the worker of its own start record: one claim, one script run, and the lines the session needs' {
        $record = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $run = Invoke-SfTestRun
        $run.Start | Should -BeTrue
        $run.Report[0] | Should -BeExactly 'Start: yes'
        $run.Report | Should -Contain 'Kind: builder'
        $run.Report | Should -Contain "Start record: comment $($record.id)"
        $run.Report | Should -Contain 'Agent file: .claude/agents/factory-builder.md'
        $run.Report | Should -Contain 'End record, finished: end worker builder round 1 commit none result finished'
        $run.Report | Should -Contain 'End record, failed: end worker builder round 1 commit none result failed'
        @($run.Report | Where-Object { $_ -clike 'Branch: *' }) | Should -Be @('Branch: ' + (InModuleScope SoftwareFactory { Get-SfJobBranchName -Issue 7 }))
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.scriptRuns.Count | Should -Be 1
        $in = $script:h.scriptRuns[0] | ConvertFrom-Json -AsHashtable
        $in.script | Should -BeExactly 'start'
        $in.job | Should -Be 7
        $in.workType | Should -BeExactly $script:cloud
        $in.repository | Should -BeExactly $script:repo
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0 -Because 'the worker writes its own end record when it ends'
    }

    It 'runs the start script of the default branch, as the registry names it' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile -Times 1 -Exactly -ParameterFilter { $Path -ceq '.factory/work-types/claude-cloud-builder/start.ps1' }
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfWorkerScript -Times 1 -Exactly -ParameterFilter { $ScriptText -ceq (Get-SfTestTemplate start) }
    }

    It 'writes nothing when it starts nothing: <Name>' -ForEach @(
        @{ Name = 'a start record from a stranger'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody) -Login 'stranger' -App $null } }
        @{ Name = 'a start record with its end record'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody); $null = Add-SfTestComment -Hub $h -Body (New-SfTestEndBody) } }
        @{ Name = 'a start record of another work type'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody -WorkType 'claude-code-pc-builder') } }
        @{ Name = 'no start record'; Setup = { param($h) } }
        @{ Name = 'a job that is stopped'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody); $h.issue.labels = @('factory:stopped', 'round:1') } }
    ) {
        & $Setup $script:h
        $before = $script:h.comments.Count
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[0] | Should -BeExactly 'Start: no'
        $run.Report.Count | Should -Be 2
        $run.Report[1] | Should -Match 'The run starts no worker\.$'
        $script:h.comments.Count | Should -Be $before
        $script:h.steps | Should -Be 0
    }

    It 'the script answers <Result>: the run starts no worker and writes the end record with failed' -ForEach @(@{ Result = 'refused' }, @{ Result = 'failed' }) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Round 2 -StartCommit $script:commitA)
        $script:h.issue.labels = @('factory:building', "worker:$script:cloud", 'round:2')
        $script:answer = $Result
        $script:h.script = { param($inputJson) New-SfTestScriptAnswer -InputJson $inputJson -Result $script:answer -Reason 'The script gave this reason.' }
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[0] | Should -BeExactly 'Start: no'
        $ends = @($script:h.comments | Where-Object { ([string]$_.body).StartsWith('end worker ') })
        $ends.Count | Should -Be 1
        $end = InModuleScope SoftwareFactory -Parameters @{ b = [string]$ends[0].body } { param($b) ConvertFrom-SfWorkerEndRecord -Body $b }
        $end['result'] | Should -BeExactly 'failed'
        $end['kind'] | Should -BeExactly 'builder'
        $end['round'] | Should -Be 2
        $end['startCommit'] | Should -BeExactly $script:commitA
        [string]$ends[0].body | Should -Match 'The script gave this reason\.'
        # The coordinator's own reader then reads the worker as failed.
        $after = Get-SfTestDecision -Hub $script:h
        $after.Reason | Should -BeExactly 'Each start record for the work type Claude cloud builder has its end record.'
    }

    It 'a script answer that is Not known writes nothing: <Name>' -ForEach @(
        @{ Name = 'exit code 3'; Answer = { param($j) New-SfTestScriptAnswer -InputJson $j -ExitCode 3 } }
        @{ Name = 'exit code 2, the script refuses its input'; Answer = { param($j) [pscustomobject]@{ ExitCode = 2; Json = $null } } }
        @{ Name = 'no exit code (the script passed its time limit)'; Answer = { param($j) [pscustomobject]@{ ExitCode = $null; Json = $null } } }
        @{ Name = 'no result file'; Answer = { param($j) [pscustomobject]@{ ExitCode = 0; Json = $null } } }
        @{ Name = 'a result for another round'; Answer = { param($j) New-SfTestScriptAnswer -InputJson $j -Change { param($d) $d.round = 3 } } }
        @{ Name = 'the result not-known'; Answer = { param($j) New-SfTestScriptAnswer -InputJson $j -Result 'not-known' -Reason 'The script could not tell.' } }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.script = $Answer
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -Match '^Not known: '
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
    }

    It 'the script answers already-running: no second worker, and no end record' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.script = { param($j) New-SfTestScriptAnswer -InputJson $j -Result 'already-running' }
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -BeExactly 'A worker of this kind, round and start commit runs already. The run starts no worker.'
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'posts no claim when it cannot run the start script: <Name>' -ForEach @(
        @{ Name = 'the default branch has no start script'; Setup = { param($h) $h.files.Remove('.factory/work-types/claude-cloud-builder/start.ps1') }; Words = 'Not known: the run could not read the start script (.factory/work-types/claude-cloud-builder/start.ps1) from the default branch. The run starts no worker.' }
        @{ Name = 'the registry names a script outside .factory/'; Setup = { param($h) $h.files['.factory/work-types.json'] = $h.files['.factory/work-types.json'].Replace('.factory/work-types/claude-cloud-builder/start.ps1', 'tools/start.ps1') }; Words = 'The start script of the work type Claude cloud builder (tools/start.ps1) is not a .ps1 file under .factory/. The run starts no worker.' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        & $Setup $script:h
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -BeExactly $Words
        $script:h.steps | Should -Be 0
        $script:h.comments.Count | Should -Be 1
    }

    It 'a reviewer''s start record with no rules commit gets no claim and no script' {
        $script:h.files['.factory/work-types.json'] = ($script:registryText | ConvertFrom-Json -AsHashtable | ForEach-Object {
                foreach ($e in $_.workTypes) { if ($e.key -ceq 'claude-reviewer') { $e.runsOn = 'anthropic-cloud' } }
                $_ | ConvertTo-Json -Depth 20
            })
        $script:h.files['.factory/work-types/claude-reviewer/start.ps1'] = Get-SfTestTemplate start
        # A reviewer's record as an old coordinator wrote it: no "Rules commit:" line.
        $body = (New-SfTestStartBody -Kind reviewer -StartCommit $script:commitA -RulesCommit $script:commitB -WorkType 'claude-reviewer') -replace '(?m)^Rules commit: [0-9a-f]{40}\n', ''
        $null = Add-SfTestComment -Hub $script:h -Body $body
        $run = Invoke-SfTestRun -WorkType 'claude-reviewer'
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -BeExactly 'Not known: the start record of the reviewer has no rules commit. No script runs for it. The run starts no worker.'
        $script:h.steps | Should -Be 0
    }

    It 'does nothing without its settings: <Name>' -ForEach @(
        @{ Name = 'no settings file'; Setup = { param($h) $h.files.Remove('.factory/settings.json') }; Words = 'Not known: the run could not read the settings file (.factory/settings.json). The run starts no worker.' }
        @{ Name = 'no registry'; Setup = { param($h) $h.files.Remove('.factory/work-types.json') }; Words = 'Not known: the run could not read the work-type registry (.factory/work-types.json). The run starts no worker.' }
        @{ Name = 'a registry that the reader refuses'; Setup = { param($h) $h.files['.factory/work-types.json'] = '{ "schemaVersion": 99 }' }; Words = 'Not known: the run could not read the work-type registry (.factory/work-types.json). The run starts no worker.' }
        @{ Name = 'no coordinator source'; Setup = { param($h) $doc = $h.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable; $doc.trustedSources = @($doc.trustedSources | Where-Object { $_.kind -cne 'coordinator' }); $h.files['.factory/settings.json'] = ($doc | ConvertTo-Json -Depth 20) }; Words = 'Not known: the settings file names no coordinator source (trustedSources). The run starts no worker.' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        & $Setup $script:h
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report | Should -Be @('Start: no', $Words)
        $script:h.steps | Should -Be 0
    }

    It 'does nothing for <Name>' -ForEach @(
        @{ Name = 'a run with no issue'; Issue = 'none'; Words = 'No issue started this run. The run starts no worker.' }
        @{ Name = 'the lock issue, which is also the control issue in the settings sample'; Issue = '1'; Words = 'Issue 1 is the lock issue or the control issue. The run starts no worker.' }
        @{ Name = 'an issue that is not a job ticket'; Issue = '9'; Words = 'The issue is not an open job ticket. The run starts no worker.' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $run = Invoke-SfTestRun -Issue $Issue
        $run.Report | Should -Be @('Start: no', $Words)
        $script:h.steps | Should -Be 0
    }

    It 'a claim that GitHub does not list after the wait is Not known: no script runs' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.lagReads = 5
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -BeExactly 'Not known: GitHub did not list the claim of this run on the job ticket. The run starts no worker.'
        $script:h.scriptRuns.Count | Should -Be 0
    }

    It 'a second start record that GitHub lists only after the wait: the claim was for the first, so the run starts nothing' {
        # GitHub can list a comment late (design section 5, The lock). The
        # second read then shows a start record with an id below the claim,
        # which the first read did not show. The run has no claim for it.
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.nextId = 5010
        $script:lateBody = New-SfTestStartBody
        $script:h.onWait = {
            $late = [ordered]@{
                id = [long]5005; body = $script:lateBody; user = [ordered]@{ login = 'contoso-owner' }
                performed_via_github_app = [ordered]@{ slug = 'claude' }; created_at = '2026-12-04T10:00:00Z'; updated_at = '2026-12-04T10:00:00Z'
            }
            $script:hub.comments.Add($late)
        }
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -BeExactly 'Not known: the start record changed while the run waited. The run starts no worker.'
        $script:h.scriptRuns.Count | Should -Be 0
    }

    It 'starts nothing while the factory is paused: no claim and no script (design section 14.2)' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.pause = 'on'
        $run = Invoke-SfTestRun
        $run.Report | Should -Be @('Start: no', 'The factory is paused. The run starts no worker.')
        $script:h.steps | Should -Be 0
        # The pause is off again: the same start record starts.
        $script:h.pause = 'off'
        (Invoke-SfTestRun).Start | Should -BeTrue
    }

    It 'starts nothing while the job has a read wait: no claim and no script (SF-READ-WAIT-TIME-1)' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $status = Add-SfTestComment -Hub $script:h -Body (New-SfTestStatusBody -Mark)
        $run = Invoke-SfTestRun
        $run.Report | Should -Be @('Start: no', 'Not known: the reads of this job failed in each run since 2026-12-24 09:30 UTC. When all reads work again, the coordinator ends this wait. The run starts no worker.')
        $script:h.steps | Should -Be 0
        # The coordinator ended the read wait: the same start record starts.
        $status.body = New-SfTestStatusBody
        (Invoke-SfTestRun).Start | Should -BeTrue
    }

    It 'a pause that GitHub does not give is Not known: no claim and no script' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.pause = 'fail'
        $run = Invoke-SfTestRun
        $run.Report | Should -Be @('Start: no', 'Not known: the run could not read the pause on the control issue. The run starts no worker.')
        $script:h.steps | Should -Be 0
    }

    It 'reads the pause only when a start record waits' {
        $null = Invoke-SfTestRun
        $script:h.pauseReads | Should -Be 0
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Invoke-SfTestRun
        $script:h.pauseReads | Should -Be 2
    }

    It 'a claim post that fails starts nothing' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.killAt = 1
        $run = Invoke-SfTestRun
        $run.Report[1] | Should -BeExactly 'Not known: the run could not post its claim on the job ticket. The run starts no worker.'
        $script:h.scriptRuns.Count | Should -Be 0
    }

    It 'reads the job ticket fresh after the claim: an end record that came during the wait starts nothing' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.onWait = { $null = Add-SfTestComment -Hub $script:hub -Body (New-SfTestEndBody -Result failed) }
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $script:h.scriptRuns.Count | Should -Be 0
    }
}

Describe 'two events at once start one worker' {
    BeforeEach {
        $script:h = New-SfTestHub
        Use-SfTestHub -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
    }

    It 'a second run that starts during the wait of the first: the first starts, the second does not' {
        $script:second = $null
        $script:h.onWait = { $script:second = Invoke-SfTestRun }
        $first = Invoke-SfTestRun
        $first.Start | Should -BeTrue
        $script:second.Start | Should -BeFalse
        $script:second.Report[1] | Should -BeExactly 'Another run claimed this worker. The run starts no worker.'
        $script:h.scriptRuns.Count | Should -Be 1
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
    }

    It 'two runs that both read before either claim: both claim, and only the lowest claim starts' {
        # The second run reads, claims and decides between the read and the
        # claim post of the first: its claim is the lower one.
        $script:second = $null
        $script:h.beforePost = { $script:second = Invoke-SfTestRun }
        $first = Invoke-SfTestRun
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 2
        $script:second.Start | Should -BeTrue
        $first.Start | Should -BeFalse
        # The first run lost, looked again, and found no other start record.
        $first.Report[1] | Should -BeExactly 'Another run claimed this worker. The run starts no worker.'
        $script:h.scriptRuns.Count | Should -Be 1
    }

    It 'a run after the worker started finds the claim and posts none' {
        (Invoke-SfTestRun).Start | Should -BeTrue
        $later = Invoke-SfTestRun
        $later.Start | Should -BeFalse
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.scriptRuns.Count | Should -Be 1
    }
}

Describe 'one work type in two roles: each start record gets its own run (review finding 2)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Use-SfTestHub -Hub $script:h
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        Add-SfTestTwoRoleType $doc
        $script:h.files['.factory/work-types.json'] = ($doc | ConvertTo-Json -Depth 20)
        $script:h.issue.labels = @('factory:review', "worker:$script:cloud", 'round:1')
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Kind reviewer -WorkType cloud-reviewers -StartCommit $script:commitA -RulesCommit $script:commitB)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Kind security-reviewer -WorkType cloud-reviewers -StartCommit $script:commitA -RulesCommit $script:commitB)
        function Get-SfTestRunKinds { @($script:h.scriptRuns | ForEach-Object { ($_ | ConvertFrom-Json).kind }) }
    }

    It 'two runs, one after the other: the first starts the reviewer, the second the security reviewer, a third nothing' {
        $one = Invoke-SfTestRun -WorkType cloud-reviewers
        $two = Invoke-SfTestRun -WorkType cloud-reviewers
        $three = Invoke-SfTestRun -WorkType cloud-reviewers
        $one.Start | Should -BeTrue
        $one.Report | Should -Contain 'Kind: reviewer'
        $two.Start | Should -BeTrue
        $two.Report | Should -Contain 'Kind: security-reviewer'
        $three.Start | Should -BeFalse
        Get-SfTestRunKinds | Should -Be @('reviewer', 'security-reviewer')
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 2
    }

    It 'two runs at once: the run that loses the reviewer takes the security reviewer' {
        $script:second = $null
        $script:h.beforePost = { $script:second = Invoke-SfTestRun -WorkType cloud-reviewers }
        $first = Invoke-SfTestRun -WorkType cloud-reviewers
        $script:second.Start | Should -BeTrue
        $script:second.Report | Should -Contain 'Kind: reviewer'
        $first.Start | Should -BeTrue
        $first.Report | Should -Contain 'Kind: security-reviewer'
        Get-SfTestRunKinds | Should -Be @('reviewer', 'security-reviewer')
        # Two claims for the reviewer, one for the security reviewer.
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker reviewer ').Count | Should -Be 2
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker security-reviewer ').Count | Should -Be 1
    }

    It 'a run whose claim lost, with a claim on every start record, posts no second claim' {
        # Before the post of this run, another run claims both workers.
        $script:h.beforeEveryPost = {
            foreach ($kind in 'reviewer', 'security-reviewer') {
                $null = Add-SfTestComment -Hub $script:hub -Body (New-SfTestClaimBody -Kind $kind -WorkType cloud-reviewers -StartCommit $script:commitA -Token ('v' * 32))
            }
        }
        $run = Invoke-SfTestRun -WorkType cloud-reviewers
        $run.Start | Should -BeFalse
        $script:h.scriptRuns.Count | Should -Be 0
        $own = @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ' | Where-Object { -not $_.EndsWith('v' * 32) })
        $own.Count | Should -Be 1 -Because 'after its first claim lost, every start record has a claim, so the run posts no more'
    }
}

Describe 'a run that loses each claim stops after 3 claims' {
    It 'four start records, and another run takes each one first: 3 claims of this run, no script, and a plain reason' {
        $script:h = New-SfTestHub
        Use-SfTestHub -Hub $script:h
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        Add-SfTestTwoRoleType $doc
        $script:h.files['.factory/work-types.json'] = ($doc | ConvertTo-Json -Depth 20)
        $script:order = @(@{ Kind = 'reviewer'; Round = 1 }, @{ Kind = 'security-reviewer'; Round = 1 }, @{ Kind = 'reviewer'; Round = 2 }, @{ Kind = 'security-reviewer'; Round = 2 })
        foreach ($o in $script:order) {
            $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -Kind $o.Kind -Round $o.Round -WorkType cloud-reviewers -StartCommit $script:commitA -RulesCommit $script:commitB)
        }
        # Before each post of this run, another run claims the same worker.
        $script:taken = 0
        $script:h.beforeEveryPost = {
            $o = $script:order[$script:taken]
            $script:taken++
            $null = Add-SfTestComment -Hub $script:hub -Body (New-SfTestClaimBody -Kind $o.Kind -Round $o.Round -WorkType cloud-reviewers -StartCommit $script:commitA -Token ('v' * 32))
        }
        $run = Invoke-SfTestRun -WorkType cloud-reviewers
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -BeExactly 'Another run claimed this worker first. The run starts no worker.'
        $script:h.scriptRuns.Count | Should -Be 0
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ' | Where-Object { -not $_.EndsWith('v' * 32) }).Count | Should -Be 3
    }
}

Describe 'kill and resume: a run stopped at any point never leads to a second worker' {
    It 'the run without a stop takes <Steps> steps, so each stop point below is real' -ForEach @(
        @{ Steps = 2; Result = 'started' }
        @{ Steps = 3; Result = 'refused' }
    ) {
        $h = New-SfTestHub
        Use-SfTestHub -Hub $h
        $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody)
        $script:answer = $Result
        $h.script = { param($j) New-SfTestScriptAnswer -InputJson $j -Result $script:answer -Reason $(if ($script:answer -ne 'started') { 'A reason.' } else { '' }) }
        $null = Invoke-SfTestRun
        $h.steps | Should -Be $Steps
    }

    It 'the script answers started, the run stops at step <KillAt>: later runs end with <Started> worker started and one claim' -ForEach @(
        @{ KillAt = 1; Started = 1 }
        @{ KillAt = 2; Started = 0 }
    ) {
        $h = New-SfTestHub
        Use-SfTestHub -Hub $h
        $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody)
        $script:startedCount = 0
        $h.script = { param($j) $script:startedCount++; New-SfTestScriptAnswer -InputJson $j -Result 'started' }
        $h.killAt = $KillAt
        $null = Invoke-SfTestRun
        # The crash is over: GitHub answers again, and three more events come.
        $h.dead = $false
        $h.killAt = 0
        $states = foreach ($n in 1..3) {
            $null = Invoke-SfTestRun
            (@(Get-SfTestFirstLines -Hub $h -Prefix 'claim worker ').Count, @(Get-SfTestFirstLines -Hub $h -Prefix 'end worker ').Count, $script:startedCount) -join '/'
        }
        $script:startedCount | Should -Be $Started
        $script:startedCount | Should -BeLessOrEqual 1
        @(Get-SfTestFirstLines -Hub $h -Prefix 'claim worker ').Count | Should -Be 1
        # One state: each later run leaves the job ticket as the run before it.
        @($states | Sort-Object -Unique).Count | Should -Be 1
    }

    It 'the script answers refused, the run stops at step <KillAt>: later runs write at most one end record, and start nothing' -ForEach @(
        @{ KillAt = 1; Ends = 1 }
        @{ KillAt = 2; Ends = 0 }
        @{ KillAt = 3; Ends = 0 }
    ) {
        $h = New-SfTestHub
        Use-SfTestHub -Hub $h
        $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody)
        $h.script = { param($j) New-SfTestScriptAnswer -InputJson $j -Result 'refused' -Reason 'The script refused.' }
        $h.killAt = $KillAt
        $null = Invoke-SfTestRun
        $h.dead = $false
        $h.killAt = 0
        $states = foreach ($n in 1..3) {
            (Invoke-SfTestRun).Start | Should -BeFalse
            (@(Get-SfTestFirstLines -Hub $h -Prefix 'claim worker ').Count, @(Get-SfTestFirstLines -Hub $h -Prefix 'end worker ').Count) -join '/'
        }
        @(Get-SfTestFirstLines -Hub $h -Prefix 'end worker ').Count | Should -Be $Ends
        @(Get-SfTestFirstLines -Hub $h -Prefix 'claim worker ').Count | Should -Be 1
        @($states | Sort-Object -Unique).Count | Should -Be 1
    }
}

Describe 'the script templates of the Claude cloud builder' {
    BeforeAll {
        function Invoke-SfTestTemplate {
            <# Runs one template for real, in a child pwsh, through the boundary's runner. #>
            param([string]$Name, [string]$InputJson, [int]$TimeoutSeconds = 60, [string]$ScriptText = '')
            $text = if ($ScriptText) { $ScriptText } else { Get-SfTestTemplate $Name }
            InModuleScope SoftwareFactory -Parameters @{ t = $text; i = $InputJson; s = $TimeoutSeconds } {
                param($t, $i, $s)
                Invoke-SfWorkerScript -ScriptText $t -InputJson $i -TimeoutSeconds $s
            }
        }
        function New-SfTestInputJson {
            param([string]$Script = 'start', [string]$Kind = 'builder', [string]$WorkType = $script:cloud, [string]$StartCommit = '', [string]$RulesCommit = '')
            $body = New-SfTestStartBody -Kind $Kind -WorkType $WorkType -StartCommit $StartCommit -RulesCommit $RulesCommit
            InModuleScope SoftwareFactory -Parameters @{ s = $Script; b = $body } {
                param($s, $b)
                New-SfWorkerScriptInput -ScriptName $s -Repository 'contoso/target' -Job 7 -StartRecord (ConvertFrom-SfWorkerStartRecord -Body $b)
            }
        }
        function Read-SfTestAnswer {
            param($Answer, [string]$InputJson)
            InModuleScope SoftwareFactory -Parameters @{ a = $Answer; i = $InputJson } { param($a, $i) ConvertFrom-SfWorkerScriptResult -Json $a.Json -ExitCode $a.ExitCode -InputJson $i }
        }
    }

    It 'the catalogue names each template: start, status and stop' {
        $entry = @((InModuleScope SoftwareFactory { Get-SfBootstrapCatalog }).workTypes | Where-Object { $_.key -ceq $script:cloud })
        $entry.Count | Should -Be 1
        $entry[0].runsOn | Should -BeExactly 'anthropic-cloud'
        foreach ($name in 'start', 'status', 'stop') {
            $entry[0].scripts[$name] | Should -BeExactly ".factory/work-types/$script:cloud/$name.ps1"
            Test-Path -LiteralPath (Join-Path $script:templateDir "$name.ps1") | Should -BeTrue
        }
    }

    It 'the start script answers started for a builder of its own work type' {
        $in = New-SfTestInputJson
        $answer = Invoke-SfTestTemplate -Name start -InputJson $in
        $answer.ExitCode | Should -Be 0
        $read = Read-SfTestAnswer -Answer $answer -InputJson $in
        $read.Result | Should -BeExactly 'ok'
        $read.Document['result'] | Should -BeExactly 'started'
    }

    It 'the start script refuses <Name>' -ForEach @(
        @{ Name = 'another work type'; Fields = @{ WorkType = 'claude-code-pc-builder' }; Words = 'This script starts only the work type claude-cloud-builder.' }
        @{ Name = 'a reviewer'; Fields = @{ Kind = 'reviewer'; StartCommit = ('a' * 40); RulesCommit = ('b' * 40) }; Words = 'This script starts only a builder.' }
    ) {
        $inputArgs = $Fields
        $in = New-SfTestInputJson @inputArgs
        $answer = Invoke-SfTestTemplate -Name start -InputJson $in
        $answer.ExitCode | Should -Be 0
        $read = Read-SfTestAnswer -Answer $answer -InputJson $in
        $read.Result | Should -BeExactly 'ok'
        $read.Document['result'] | Should -BeExactly 'refused'
        $read.Document['reason'] | Should -BeExactly $Words
    }

    It 'each script refuses an input it does not know with exit code 2, and writes no result: <Which>, <Name>' -ForEach @(
        @{ Which = 'start'; Name = 'another schema version'; Change = { param($d) $d.schemaVersion = 2 } }
        @{ Which = 'start'; Name = 'the input of another script'; Change = { param($d) $d.script = 'stop' } }
        @{ Which = 'status'; Name = 'another schema version'; Change = { param($d) $d.schemaVersion = 2 } }
        @{ Which = 'status'; Name = 'the input of another script'; Change = { param($d) $d.script = 'start' } }
        @{ Which = 'stop'; Name = 'another schema version'; Change = { param($d) $d.schemaVersion = 2 } }
        @{ Which = 'stop'; Name = 'the input of another script'; Change = { param($d) $d.script = 'status' } }
    ) {
        $doc = New-SfTestInputJson -Script $Which | ConvertFrom-Json -AsHashtable
        & $Change $doc
        $answer = Invoke-SfTestTemplate -Name $Which -InputJson ($doc | ConvertTo-Json -Depth 5)
        $answer.ExitCode | Should -Be 2
        $answer.Json | Should -BeNullOrEmpty
    }

    It 'the status script answers not-known: no script reads the state of a session in Anthropic''s cloud' {
        $in = New-SfTestInputJson -Script status
        $read = Read-SfTestAnswer -Answer (Invoke-SfTestTemplate -Name status -InputJson $in) -InputJson $in
        $read.Result | Should -BeExactly 'ok'
        $read.Document['result'] | Should -BeExactly 'not-known'
        $read.Document['reason'] | Should -BeExactly 'A script cannot read the state of a session in the cloud of Anthropic. The end record on the job ticket says when the worker ended.'
    }

    It 'the stop script answers failed: it stops nothing, and says what the owner can do' {
        $in = New-SfTestInputJson -Script stop
        $read = Read-SfTestAnswer -Answer (Invoke-SfTestTemplate -Name stop -InputJson $in) -InputJson $in
        $read.Result | Should -BeExactly 'ok'
        $read.Document['result'] | Should -BeExactly 'failed'
        $read.Document['reason'] | Should -BeExactly 'A script cannot stop a session in the cloud of Anthropic. To stop the worker, archive its session on claude.ai.'
    }

    It 'a script that does not end is stopped at the time limit, and its answer is Not known' {
        $in = New-SfTestInputJson
        $answer = Invoke-SfTestTemplate -Name start -InputJson $in -TimeoutSeconds 2 -ScriptText 'param($InputPath, $ResultPath) Start-Sleep -Seconds 120'
        $answer.ExitCode | Should -BeNullOrEmpty
        (Read-SfTestAnswer -Answer $answer -InputJson $in).Result | Should -BeExactly 'not-known'
    }

    It 'the runner leaves no file behind' {
        # SF-TEST-PARALLEL-1: the runner writes in the temporary folder that
        # .NET gives. A count of that shared folder met the folders of other
        # test processes that ran at the same time, so this test gives the
        # runner a temporary folder of its own and counts only that one.
        $in = New-SfTestInputJson
        $own = Join-Path $TestDrive ('temp-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($own)
        $saved = @{}
        foreach ($name in 'TMP', 'TEMP', 'TMPDIR') { $saved[$name] = [System.Environment]::GetEnvironmentVariable($name); [System.Environment]::SetEnvironmentVariable($name, $own) }
        try {
            # The runner must really write here, or the count below proves nothing.
            [System.IO.Path]::GetTempPath().TrimEnd('\', '/') | Should -BeExactly $own.TrimEnd('\', '/')
            $answer = Invoke-SfTestTemplate -Name start -InputJson $in
            $answer.ExitCode | Should -Be 0
            @(Get-ChildItem -LiteralPath $own -Directory -Filter 'sf-worker-script-*').Count | Should -Be 0
        }
        finally {
            foreach ($name in 'TMP', 'TEMP', 'TMPDIR') { [System.Environment]::SetEnvironmentVariable($name, $(if ($null -eq $saved[$name]) { [NullString]::Value } else { $saved[$name] })) }
        }
    }
}
