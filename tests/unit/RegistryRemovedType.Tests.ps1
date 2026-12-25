#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-REGISTRY-REMOVE-1: the owner takes a work type out of the registry while
# its jobs run (design section 7, A work type taken out of the registry while
# its jobs run). The jobs of that type can use a place of a shared limit, and
# nothing says which one. So a shared limit with free places is Not known, and
# a type with no shared limit still gets its jobs.
#
# tests/fixtures/shared-limit-room.json holds Get-SfWorkTypeRoom and the app's
# builderLimit (tests/js/app-removed-type.test.js) to one rule. The PC command
# has its tests in PcWorkerStart.Tests.ps1, and whole coordinator runs in
# Coordinator.Tests.ps1.
BeforeDiscovery {
    $script:roomCases = @(([System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '../fixtures/shared-limit-room.json')) | ConvertFrom-Json -AsHashtable).cases)
}
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:settings = Read-SfTargetSettings -Json ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json')))
    $script:pcClaude = 'claude-code-pc-builder'
    $script:pcCopilot = 'copilot-cli-pc-builder'
    $script:agent = 'copilot-coding-agent'

    function New-SfRegistry {
        <# The sample registry, through the reader: with entries taken out, and with another limit for one entry. #>
        param([string[]]$Without = @(), [string]$LimitKey, $Limit)
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        foreach ($k in $Without) { if (@($doc.workTypes | Where-Object { $_.key -eq $k }).Count -ne 1) { throw "The test data has no single entry '$k'." } }
        $doc.workTypes = @($doc.workTypes | Where-Object { $Without -cnotcontains $_.key })
        if ($Limit) { @($doc.workTypes | Where-Object { $_.key -eq $LimitKey })[0].limit = $Limit }
        $r = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 10) } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        if ($r.Result -ne 'ok') { throw "The test registry is not accepted: $($r.Reason)" }
        $r.Registry
    }
    function New-SfBuildingIssue {
        param([long]$Number, [string]$Type)
        @{ number = $Number; labels = @(@{ name = 'factory:building' }, @{ name = "worker:$Type" }) }
    }
    function Get-SfCounts {
        param($Registry, [object[]]$Issues)
        InModuleScope SoftwareFactory -Parameters @{ i = $Issues; r = $Registry } { param($i, $r) Get-SfRunningBuilderCount -Issues $i -Registry $r }
    }
    function Select-SfType {
        param($Registry, [hashtable]$Running, [string]$Complexity = 'simple')
        InModuleScope SoftwareFactory -Parameters @{ r = $Registry; n = $Running; s = $script:settings; c = $Complexity } {
            param($r, $n, $s, $c)
            Select-SfWorkType -Registry $r -Job @{ scope = 'one-job'; complexity = $c; risky = $false; needsPcTool = $false; needsLocalSuite = $false } -Settings $s -Running $n
        }
    }
    function Test-SfRoom {
        param($Registry, [string]$Type, [hashtable]$Running)
        InModuleScope SoftwareFactory -Parameters @{ r = $Registry; t = $Type; n = $Running } { param($r, $t, $n) Test-SfBuilderRoom -Registry $r -WorkType $t -Running $n }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the room of one builder''s limit (Get-SfWorkTypeRoom)' {
    It 'the fixture holds each answer' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/shared-limit-room.json')) | ConvertFrom-Json -AsHashtable
        @($doc.cases | ForEach-Object { $_.room } | Sort-Object -Unique) | Should -Be @('full', 'not-known', 'room')
    }

    It 'the fixture: <name>' -ForEach $script:roomCases {
        $reg = New-SfRegistry -LimitKey $workType -Limit $_['limitOf']
        $counts = if ($_['issues']) { Get-SfCounts $reg @($_['issues'] | ForEach-Object { @{ number = 9; labels = @($_ | ForEach-Object { @{ name = $_ } }) } }) } else { $_['running'] }
        $room = InModuleScope SoftwareFactory -Parameters @{ r = $reg; t = $workType; n = $counts } {
            param($r, $t, $n) Get-SfWorkTypeRoom -Registry $r -Entry @($r['workTypes'] | Where-Object { $_['key'] -ceq $t })[0] -Running $n
        }
        $room.Result | Should -BeExactly $_['room']
        $room.InUse | Should -Be $inUse
    }

    It 'a removed type with a count of 0 runs nothing: the places are known' {
        $reg = New-SfRegistry
        $room = InModuleScope SoftwareFactory -Parameters @{ r = $reg } { param($r) Get-SfWorkTypeRoom -Registry $r -Entry $r['workTypes'][0] -Running @{ 'old-pc-builder' = [long]0 } }
        $room.Result | Should -BeExactly 'room'
    }
}

Describe 'the owner takes the Claude PC builder out while its jobs run' {
    BeforeAll {
        $script:reg = New-SfRegistry -Without $script:pcClaude
        # The jobs of the removed type, counted from the job tickets.
        $script:counts = Get-SfCounts $script:reg @((New-SfBuildingIssue 2 $script:pcClaude), (New-SfBuildingIssue 3 $script:pcClaude))
    }

    It 'the running jobs of the removed type are in the counts' {
        $script:counts[$script:pcClaude] | Should -Be 2
    }

    It 'the next job for a type with no shared limit still gets its builder' {
        $r = Select-SfType $script:reg $script:counts
        $r.Result | Should -BeExactly 'chosen'
        $r.WorkType | Should -BeExactly $script:agent
        $r.NeedsOwner | Should -BeFalse
        Test-SfRoom $script:reg $script:agent $script:counts | Should -BeTrue
    }

    It 'a job for a builder on the shared limit gets no builder, and the reason says why' {
        # The Copilot CLI PC builder is the one usable PC builder: the shared
        # limit has 2 known places at most, and the factory cannot count them.
        $reg = New-SfRegistry -Without $script:pcClaude
        foreach ($e in $reg.workTypes) { if ($e.key -eq $script:pcCopilot) { $e.ownerAcceptsUnproven = $true } }
        $r = Select-SfType $reg $script:counts -Complexity 'complex'
        $r.Result | Should -BeExactly 'not-known'
        $r.WorkType | Should -BeNullOrEmpty
        $r.NeedsOwner | Should -BeTrue
        $r.Reason | Should -BeExactly 'Not known: jobs run on a work type that is not a builder in the registry. The free places of the shared limit are not known. Put the work type back and set it to off, or let those jobs finish. Then remove the label factory:needs-owner from the job ticket. The job waits for the owner.'
        $room = Test-SfRoom $reg $script:pcCopilot $script:counts
        $null -eq $room | Should -BeTrue -Because 'the room is Not known, never yes or no'
        # A job with the work type label gets the same words.
        InModuleScope SoftwareFactory -Parameters @{ r = $reg; t = $script:pcCopilot; n = $script:counts } { param($r, $t, $n) (Get-SfBuilderRoom -Registry $r -WorkType $t -Running $n).Why } | Should -BeExactly $r.Reason
    }

    It 'the builder room gives no cause of a removed type when <What>' -ForEach @(
        @{ What = 'a count was not read'; Type = 'copilot-cli-pc-builder'; Count = $null; Room = $null }
        @{ What = 'the type is no builder in the registry'; Type = 'claude-code-pc-builder'; Count = [long]1; Room = $null }
        @{ What = 'the type has a limit for each job'; Type = 'copilot-coding-agent'; Count = [long]1; Room = $true }
    ) {
        $got = InModuleScope SoftwareFactory -Parameters @{ r = $script:reg; t = $Type; n = @{ 'claude-code-pc-builder' = $Count } } { param($r, $t, $n) Get-SfBuilderRoom -Registry $r -WorkType $t -Running $n }
        $got.Room | Should -Be $Room
        $got.Why | Should -BeNullOrEmpty
    }

    It 'the known jobs fill the shared limit: the job waits for a place, and not for the owner' {
        $reg = New-SfRegistry -Without $script:pcClaude
        foreach ($e in $reg.workTypes) { if ($e.key -eq $script:pcCopilot) { $e.ownerAcceptsUnproven = $true } }
        $running = @{ $script:pcCopilot = [long]4; $script:pcClaude = [long]1 }
        $r = Select-SfType $reg $running -Complexity 'complex'
        $r.Result | Should -BeExactly 'waits'
        $r.NeedsOwner | Should -BeFalse
        $r.Reason | Should -BeLike '*The limit is 4, and at least 4 run.*'
        $room = Test-SfRoom $reg $script:pcCopilot $running
        $room | Should -BeOfType [bool]
        $room | Should -BeFalse
    }
}
