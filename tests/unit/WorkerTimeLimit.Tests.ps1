#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKER-TIME-LIMIT-1 (design section 14.3): each work type that runs a
# worker with a start record has a time limit, and a worker past it reads as
# failed. One rule (WorkerTimeLimit.ps1) for the coordinator, the PC command
# and the cloud start. These tests hold the registry field and the pure rule;
# the tests of each reader are in its own file.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:startKinds = @('builder', 'reviewer', 'security-reviewer')

    function Get-SfDoc { $script:sampleText | ConvertFrom-Json -AsHashtable }
    function Get-SfDocEntry { param($Doc, [string]$Key) @($Doc.workTypes | Where-Object { $_['key'] -ceq $Key })[0] }
    function Read-SfDoc { param($Doc) InModuleScope SoftwareFactory -Parameters @{ j = ($Doc | ConvertTo-Json -Depth 20) } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j } }
    function ConvertTo-SfOldDoc {
        <# The sample as a registry of version 1, 2 or 3: none of them has the field. #>
        param([int]$Version)
        $doc = Get-SfDoc
        $doc['schemaVersion'] = $Version
        foreach ($e in $doc.workTypes) {
            $e.Remove('timeLimitMinutes')
            if ($Version -eq 1) {
                foreach ($f in 'needs', 'agentFile', 'measuredBy') { $e.Remove($f) }
                if ($e.proof -eq 'not-built') { $e.proof = 'to-prove' }
            }
        }
        $doc
    }
    function Get-SfState {
        param([AllowNull()][object]$StartedAt, [AllowNull()][object]$Entry = @{ timeLimitMinutes = 60 }, [AllowNull()][object]$Now = [DateTimeOffset]'2026-12-24T12:00:00Z', [string]$Kind = 'builder')
        InModuleScope SoftwareFactory -Parameters @{ s = $StartedAt; e = $Entry; n = $Now; k = $Kind } { param($s, $e, $n, $k) Get-SfWorkerTimeLimitState -StartedAt $s -Entry $e -Now $n -Kind $k }
    }
}

AfterAll { Unblock-SfExternalCalls }

Describe 'the time limit in the work-type registry (work-types version 5)' {
    It 'the reader gives the limit of each entry that gets a start record, and no other entry has one: <File>' -ForEach @(
        @{ File = 'schemas/samples/work-types.json' }
        @{ File = 'schemas/samples/work-types.copilot-only.json' }
        @{ File = 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json' }
    ) {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $File)) | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 5
        $r = Read-SfDoc $doc
        $r.Result | Should -BeExactly 'ok'
        foreach ($e in $r.Registry.workTypes) {
            $starts = [bool]@($e.roles | Where-Object { $script:startKinds -ccontains $_ }).Count
            $e.Contains('timeLimitMinutes') | Should -Be $starts -Because $e.key
            if ($starts) { $e.timeLimitMinutes | Should -Be 1440 -Because $e.key }
        }
    }

    It 'the roles with a limit are the kinds of worker that get a start record' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/work-types.schema.json')) | ConvertFrom-Json -AsHashtable
        $rule = @($schema['$defs']['workType']['allOf'] | Where-Object { @($_['then']['required']) -ccontains 'timeLimitMinutes' })
        $rule.Count | Should -Be 1
        $kinds = InModuleScope SoftwareFactory { Get-SfWorkerScriptKind }
        @($rule[0]['if']['properties']['roles']['contains']['enum'] | Sort-Object) | Should -Be @($kinds | Sort-Object)
    }

    It 'keeps the limit that the owner wrote' {
        $doc = Get-SfDoc
        (Get-SfDocEntry $doc 'claude-cloud-builder')['timeLimitMinutes'] = 90
        $r = Read-SfDoc $doc
        (Get-SfDocEntry $r.Registry 'claude-cloud-builder')['timeLimitMinutes'] | Should -Be 90
    }

    It 'an entry with no limit is refused by name in version 5, never read as "no limit": <Key>' -ForEach @(@{ Key = 'claude-code-pc-builder' }, @{ Key = 'claude-reviewer' }, @{ Key = 'claude-security-reviewer' }) {
        $doc = Get-SfDoc
        (Get-SfDocEntry $doc $Key).Remove('timeLimitMinutes')
        $r = Read-SfDoc $doc
        $r.Result | Should -BeExactly 'not-known'
        $r.Reason | Should -BeLike "*$Key has no field 'timeLimitMinutes'*"
    }

    It 'refuses the limit <Value>' -ForEach @(@{ Value = 0 }, @{ Value = -5 }, @{ Value = 1.5 }, @{ Value = '60' }, @{ Value = $null }, @{ Value = 10081 }) {
        $doc = Get-SfDoc
        (Get-SfDocEntry $doc 'claude-reviewer')['timeLimitMinutes'] = $Value
        (Read-SfDoc $doc).Result | Should -BeExactly 'not-known'
    }

    It 'refuses a limit on an entry with no start record: nothing would read it' {
        $doc = Get-SfDoc
        (Get-SfDocEntry $doc 'routine-decider')['timeLimitMinutes'] = 60
        (Read-SfDoc $doc).Reason | Should -BeLike '*does not match the work-types schema*'
    }

    It 'a version <Version> registry has the one default for each such entry, never "no limit"' -ForEach @(@{ Version = 1 }, @{ Version = 2 }, @{ Version = 3 }) {
        $r = Read-SfDoc (ConvertTo-SfOldDoc -Version $Version)
        $r.Result | Should -BeExactly 'ok'
        $r.Registry.schemaVersion | Should -Be 5
        $default = InModuleScope SoftwareFactory { Get-SfWorkerTimeLimitDefault }
        $default | Should -Be 1440
        foreach ($e in $r.Registry.workTypes) {
            if (@($e.roles | Where-Object { $script:startKinds -ccontains $_ }).Count) { $e['timeLimitMinutes'] | Should -Be $default -Because $e.key }
            else { $e.Contains('timeLimitMinutes') | Should -BeFalse -Because $e.key }
        }
    }

    It 'refuses a version <Version> registry that has the field of version 5' -ForEach @(@{ Version = 1 }, @{ Version = 2 }, @{ Version = 3 }) {
        $doc = ConvertTo-SfOldDoc -Version $Version
        (Get-SfDocEntry $doc 'claude-reviewer')['timeLimitMinutes'] = 60
        $r = Read-SfDoc $doc
        $r.Result | Should -BeExactly 'not-known'
        $r.Reason | Should -BeLike "*schema version $Version, and claude-reviewer has the field 'timeLimitMinutes' of version 5*"
    }

    It 'refuses version <_> by name: no factory on main wrote it' -ForEach @(4, 6) {
        $doc = Get-SfDoc
        $doc['schemaVersion'] = $_
        (Read-SfDoc $doc).Reason | Should -BeLike "*schema version $_. This factory reads versions 1, 2, 3 and 5.*"
    }
}

Describe 'the rule: a worker inside, past, or Not known (Get-SfWorkerTimeLimitState)' {
    It 'a limit of 60 minutes, <Name>: <Want>' -ForEach @(
        @{ Name = 'a start 59 minutes ago'; At = '2026-12-24T11:01:00Z'; Want = 'inside' }
        @{ Name = 'a start exactly 60 minutes ago'; At = '2026-12-24T11:00:00Z'; Want = 'inside' }
        @{ Name = 'a start 60 minutes and 1 second ago'; At = '2026-12-24T10:59:59Z'; Want = 'past' }
        @{ Name = 'a start 61 minutes ago'; At = '2026-12-24T10:59:00Z'; Want = 'past' }
        @{ Name = 'a start at this moment'; At = '2026-12-24T12:00:00Z'; Want = 'inside' }
        @{ Name = 'a start 2 seconds after now: the clock of this machine is behind GitHub'; At = '2026-12-24T12:00:02Z'; Want = 'inside' }
        @{ Name = 'a start exactly 5 minutes after now'; At = '2026-12-24T12:05:00Z'; Want = 'inside' }
        @{ Name = 'a start 5 minutes and 1 second after now'; At = '2026-12-24T12:05:01Z'; Want = 'not-known' }
        @{ Name = 'a start a year after now'; At = '2027-12-24T12:00:00Z'; Want = 'not-known' }
    ) {
        $s = Get-SfState -StartedAt $At
        $s.State | Should -BeExactly $Want
        if ($Want -ceq 'not-known') { $s.Reason | Should -BeExactly 'Not known: the start record of the builder has a time more than 5 minutes after the time of this run.' } else { $s.Minutes | Should -Be 60 }
    }

    It 'reads the time that ConvertFrom-Json gives (a DateTime) as the text' {
        (Get-SfState -StartedAt ('{"t":"2026-12-24T10:59:00Z"}' | ConvertFrom-Json).t).State | Should -BeExactly 'past'
        (Get-SfState -StartedAt ('{"t":"2026-12-24T11:01:00Z"}' | ConvertFrom-Json).t).State | Should -BeExactly 'inside'
    }

    It 'a start record with <Name> is Not known, never inside and never past' -ForEach @(
        @{ Name = 'no time'; At = $null }
        @{ Name = 'an empty time'; At = '' }
        @{ Name = 'a time that is not a time'; At = 'yesterday-ish' }
        @{ Name = 'a number as its time'; At = 5 }
    ) {
        $s = Get-SfState -StartedAt $At -Kind 'security-reviewer'
        $s.State | Should -BeExactly 'not-known'
        $s.Reason | Should -BeExactly 'Not known: the start record of the security reviewer has no time that the factory can read.'
    }

    It 'with <Name> the limit is Not known' -ForEach @(
        @{ Name = 'no registry entry'; Entry = $null }
        @{ Name = 'an entry with no limit'; Entry = @{ key = 'x' } }
        @{ Name = 'a limit of 0'; Entry = @{ timeLimitMinutes = 0 } }
        @{ Name = 'a limit that is text'; Entry = @{ timeLimitMinutes = '60' } }
    ) {
        $s = Get-SfState -StartedAt '2026-12-24T11:59:00Z' -Entry $Entry
        $s.State | Should -BeExactly 'not-known'
        $s.Reason | Should -BeExactly 'Not known: the work-type registry has no time limit for the work type of the builder.'
    }

    It 'with no clock it is Not known' {
        (Get-SfState -StartedAt '2026-12-24T11:59:00Z' -Now $null).State | Should -BeExactly 'not-known'
    }
}

Describe 'the rule on the workers of a job (Add-SfWorkerTimeLimit)' {
    BeforeAll {
        function New-SfW { param([string]$State = 'running', [AllowNull()][object]$At, [string]$Kind = 'builder', [string]$Type = 'claude-code-pc-builder') [ordered]@{ kind = $Kind; round = 1; startCommit = $null; state = $State; workType = $Type; rulesCommit = $null; id = [long]10; startedAt = $At } }
        function Add-SfLimit {
            param([object[]]$Workers, [int]$Minutes = 60, [switch]$NoRegistry)
            $doc = Get-SfDoc
            foreach ($e in $doc.workTypes) { if ($e.Contains('timeLimitMinutes')) { $e['timeLimitMinutes'] = $Minutes } }
            (Get-SfDocEntry $doc 'claude-reviewer')['timeLimitMinutes'] = 5
            $reg = if ($NoRegistry) { $null } else { (Read-SfDoc $doc).Registry }
            , @(InModuleScope SoftwareFactory -Parameters @{ w = $Workers; r = $reg } { param($w, $r) Add-SfWorkerTimeLimit -Workers $w -Registry $r -Now ([DateTimeOffset]'2026-12-24T12:00:00Z') })
        }
    }

    It 'two workers with different start times against one clock: only the one past its limit reads as failed' {
        $out = Add-SfLimit -Workers @((New-SfW -At '2026-12-24T10:59:00Z'), (New-SfW -At '2026-12-24T11:01:00Z'))
        @($out | ForEach-Object { $_['state'] }) | Should -Be @('failed', 'running')
        $out[0]['pastLimit'] | Should -BeTrue
        $out[0]['limitMinutes'] | Should -Be 60
        $out[1].Contains('pastLimit') | Should -BeFalse
    }

    It 'each worker has the limit of its own work type' {
        $out = Add-SfLimit -Workers @((New-SfW -At '2026-12-24T11:50:00Z'), (New-SfW -Kind 'reviewer' -Type 'claude-reviewer' -At '2026-12-24T11:50:00Z'))
        @($out | ForEach-Object { $_['state'] }) | Should -Be @('running', 'failed')
        $out[1]['limitMinutes'] | Should -Be 5
    }

    It 'a worker with an end record keeps its state, whatever its time: <State>, <At>' -ForEach @(
        @{ State = 'finished'; At = '2026-12-01T00:00:00Z' }, @{ State = 'failed'; At = '2026-12-01T00:00:00Z' }, @{ State = 'finished'; At = $null }
    ) {
        $out = Add-SfLimit -Workers @(New-SfW -State $State -At $At)
        $out[0]['state'] | Should -BeExactly $State
        $out[0].Contains('pastLimit') | Should -BeFalse
    }

    It 'Not known has its own state and its reason: <Name>' -ForEach @(
        @{ Name = 'no time'; At = $null; Type = 'claude-code-pc-builder'; None = $false; Want = '*has no time that the factory can read.' }
        @{ Name = 'no registry'; At = '2026-12-24T11:50:00Z'; Type = 'claude-code-pc-builder'; None = $true; Want = '*has no time limit for the work type of the builder.' }
    ) {
        $out = Add-SfLimit -Workers @(New-SfW -At $At -Type $Type) -NoRegistry:$None
        $out[0]['state'] | Should -BeExactly 'not-known'
        $out[0]['why'] | Should -BeLike $Want
    }

    # SF-REGISTRY-REMOVE-1: the owner can take a type out of the registry, and
    # its jobs finish. The registry of these tests has a limit of 60 minutes
    # for each type, so the default (1440) is not a limit of an entry.
    It 'a worker whose work type is not in the registry gets the default limit: a start <Name> reads as <Want>' -ForEach @(
        @{ Name = '1440 minutes ago'; At = '2026-12-23T12:00:00Z'; Want = 'running' }
        @{ Name = '1441 minutes ago'; At = '2026-12-23T11:59:00Z'; Want = 'failed' }
        @{ Name = 'with no time'; At = $null; Want = 'not-known' }
    ) {
        $out = Add-SfLimit -Workers @(New-SfW -At $At -Type 'gone-builder')
        $out[0]['state'] | Should -BeExactly $Want
        if ($Want -ceq 'failed') { $out[0]['limitMinutes'] | Should -Be 1440 }
    }

    It 'a work type that no longer has the role of the worker counts as taken out: the default limit' {
        # The reviewer entry has a limit of 5 minutes, and it is no builder.
        $out = Add-SfLimit -Workers @(New-SfW -At '2026-12-24T11:50:00Z' -Type 'claude-reviewer')
        $out[0]['state'] | Should -BeExactly 'running'
    }

    It 'an entry with a broken limit stays Not known, and never gets the default' {
        $reg = (Read-SfDoc (Get-SfDoc)).Registry
        (Get-SfDocEntry $reg 'claude-code-pc-builder')['timeLimitMinutes'] = 0
        $w = New-SfW -At '2026-12-24T11:50:00Z'
        $out = @(InModuleScope SoftwareFactory -Parameters @{ w = $w; r = $reg } { param($w, $r) Add-SfWorkerTimeLimit -Workers @($w) -Registry $r -Now ([DateTimeOffset]'2026-12-24T12:00:00Z') })
        $out[0]['state'] | Should -BeExactly 'not-known'
    }

    It 'no workers stay no workers' { (Add-SfLimit -Workers @()).Count | Should -Be 0 }
}
