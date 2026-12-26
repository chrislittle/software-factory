#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ROUTE-PIN-1: the check of the work type label of a job at Ready (design
# section 7, The check of the work type label). A label that names a type that
# is off, not accepted, not in the registry or that cannot take the job gives
# a true reason. A type that is only off, or not built, gives a plain wait; each
# other cause waits for the owner, and its reason says to remove the label
# factory:needs-owner. A fact that nobody could read is Not known (hard rule
# 13), and a type that is right still starts.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:settings = InModuleScope SoftwareFactory -Parameters @{ t = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) } { param($t) Read-SfTargetSettings -Json $t }
    $script:itemPath = 'docs/backlog/sf-demo-1-a-demo-item.md'
    $script:pc = 'claude-code-pc-builder'
    $script:agent = 'copilot-coding-agent'
    $script:cloud = 'claude-cloud-builder'

    function New-SfPinRegistry {
        <# The sample registry with changes @{ '<key>' = @{ field = value } }, through the reader. #>
        param([hashtable]$Changes = @{})
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        foreach ($k in $Changes.Keys) {
            $entry = @($doc.workTypes | Where-Object { $_.key -ceq $k })
            if ($entry.Count -ne 1) { throw "The test data has no single entry '$k'." }
            foreach ($field in $Changes[$k].Keys) { $entry[0][$field] = $Changes[$k][$field] }
            if ($entry[0].proof -eq 'not-built') { $entry[0].Remove('measuredBy') }
        }
        $r = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 10) } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        if ($r.Result -ne 'ok') { throw "The test registry is not accepted: $($r.Reason)" }
        $r.Registry
    }
    function New-SfPinItem {
        param([AllowNull()][object]$Paths = 'docs/demo.md', [AllowNull()][object]$Needs = 'none')
        $lines = @('# SF-DEMO-1: a demo item', '')
        if ($null -ne $Paths) { $lines += "> **Paths** | $Paths |" }
        if ($null -ne $Needs) { $lines += "> **Needs** | $Needs |" }
        @{ path = $script:itemPath; found = $true; text = ($lines -join "`n") }
    }
    function Get-SfPin {
        param([string]$Type, [hashtable]$Changes = @{}, [AllowNull()][object]$Item = (New-SfPinItem), [string[]]$Labels = @(), [AllowNull()][object]$Settings = $script:settings, [AllowNull()][object]$Registry = (New-SfPinRegistry $Changes))
        $issue = @{ number = 7; title = 'SF-DEMO-1: x'; body = "The item file is $script:itemPath."; labels = @((@('factory:ready', "worker:$Type") + $Labels) | ForEach-Object { @{ name = $_ } }) }
        InModuleScope SoftwareFactory -Parameters @{ r = $Registry; w = $Type; i = $issue; f = $Item; s = $Settings } {
            param($r, $w, $i, $f, $s) Get-SfWorkTypeLabelAnswer -Registry $r -WorkType $w -Issue $i -ItemFile $f -Settings $s
        }
    }
    $script:label = 'The work type label of the job ticket names'
    $script:other = 'replace the label with the label of another builder.'
    $script:own = ' Then remove the label factory:needs-owner from the job ticket. The job waits for the owner.'
    $script:placeWords = "The job is risky, and the builder of its work type runs on a GitHub-hosted runner. A risky job runs only on the owner's PC or in Anthropic's cloud. Replace the work type label of the job ticket with one of a builder there."
}

AfterAll { Unblock-SfExternalCalls }

Describe 'the check of the work type label: the type can take the job (SF-ROUTE-PIN-1)' {
    It 'a type that is right starts: <What>' -ForEach @(
        @{ What = 'the PC builder with every need'; Type = 'claude-code-pc-builder'; Needs = 'pc-tools, local-suite'; Paths = '.github/workflows/ci.yml' }
        @{ What = 'an accepted agent on a runner, no needs'; Type = 'copilot-coding-agent'; Needs = 'none'; Paths = 'docs/demo.md' }
        @{ What = 'the cloud builder with a risky path'; Type = 'claude-cloud-builder'; Needs = 'none'; Paths = '.github/workflows/ci.yml' }
    ) {
        $a = Get-SfPin -Type $Type -Changes @{ $script:cloud = @{ ownerAcceptsUnproven = $true } } -Item (New-SfPinItem -Needs $Needs -Paths $Paths)
        $a.result | Should -BeExactly 'can'
        $a.reason | Should -BeNullOrEmpty
    }

    It 'a type that can take every job starts with no item file and no settings: no fact is open' {
        (Get-SfPin -Type $script:pc -Item $null -Settings $null).result | Should -BeExactly 'can'
    }

    It 'the cloud builder takes a risky job, so its Paths line and the settings are not needed' {
        $a = Get-SfPin -Type $script:cloud -Changes @{ $script:cloud = @{ ownerAcceptsUnproven = $true } } -Item (New-SfPinItem -Paths $null) -Settings $null
        $a.result | Should -BeExactly 'can'
    }

    It 'the item file is needed for <Type>: <Want>' -ForEach @(
        @{ Type = 'claude-code-pc-builder'; Changes = @{}; Want = $false }
        @{ Type = 'claude-cloud-builder'; Changes = @{}; Want = $true }
        @{ Type = 'copilot-coding-agent'; Changes = @{}; Want = $true }
        # Every need is in canDo, and the place takes no risky job.
        @{ Type = 'copilot-coding-agent'; Changes = @{ 'copilot-coding-agent' = @{ canDo = @('pc-tools', 'local-suite', 'risky-path') } }; Want = $true }
        @{ Type = 'no-such-type'; Changes = @{}; Want = $false }
        @{ Type = 'claude-reviewer'; Changes = @{}; Want = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ r = (New-SfPinRegistry $Changes); w = $Type } { param($r, $w) Test-SfWorkTypeLabelNeedsItem -Registry $r -WorkType $w } | Should -Be $Want
    }
}

Describe 'the check of the work type label: the type cannot take the job (SF-ROUTE-PIN-1)' {
    It 'a type that is not in the registry: the reason says so, and is not "Not known"' {
        $a = Get-SfPin -Type 'no-such-type'
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "$script:label a work type that is not in the registry. Replace the label with the label of a builder in the registry.$script:own"
    }

    It 'a type that is a reviewer: the reason says it is not a builder' {
        $a = Get-SfPin -Type 'claude-reviewer'
        $a.result | Should -BeExactly 'cannot'
        $name = @(($script:registryText | ConvertFrom-Json -AsHashtable).workTypes | Where-Object { $_.key -ceq 'claude-reviewer' })[0].name
        $a.reason | Should -BeExactly "$script:label the $name. That work type is not a builder. Replace the label with the label of a builder.$script:own"
    }

    It 'the state <State>: the reason names it and what starts the job' -ForEach @(
        @{ State = 'off'; Result = 'waits'; Set = @{ on = $false; proof = 'proven' }; Todo = 'To start the job, set it on. Or ' }
        # Accepted, and off: only "on" is missing, as for a proven type.
        @{ State = 'off'; Result = 'waits'; Set = @{ on = $false; proof = 'to-prove'; ownerAcceptsUnproven = $true }; Todo = 'To start the job, set it on. Or ' }
        @{ State = 'off and not proven'; Result = 'cannot'; Set = @{ on = $false; proof = 'to-prove'; ownerAcceptsUnproven = $false }; Todo = 'To start the job, set it on, and the owner accepts it or its probe passes. Or ' }
        @{ State = 'on but not proven'; Result = 'cannot'; Set = @{ on = $true; proof = 'to-prove'; ownerAcceptsUnproven = $false }; Todo = 'To start the job, the owner accepts it, or its probe passes. Or ' }
    ) {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = $Set }
        $a.result | Should -BeExactly $Result
        $tail = if ($Result -ceq 'waits') { '' } else { $script:own }
        $a.reason | Should -BeExactly "$script:label the Claude Code builder on the PC. That work type is $State. $Todo$script:other$tail"
    }

    It 'a not-built type (on: <On>): not a wait for the owner, and the reason names no action that no owner can do' -ForEach @(@{ On = $true }, @{ On = $false }) {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = @{ proof = 'not-built'; on = $On } }
        $a.result | Should -BeExactly 'waits'
        $a.reason | Should -BeExactly "$script:label the Claude Code builder on the PC. That work type is not built. Replace the label with the label of another builder."
    }

    It 'a need that is not in canDo (<Needs>): the reason names the need' -ForEach @(
        @{ Needs = 'pc-tools'; Say = 'The job needs a tool that only the PC has.' }
        @{ Needs = 'local-suite'; Say = 'The job needs a local suite run.' }
        @{ Needs = 'pc-tools, local-suite'; Say = 'The job needs a tool that only the PC has. The job needs a local suite run.' }
    ) {
        $a = Get-SfPin -Type $script:cloud -Changes @{ $script:cloud = @{ ownerAcceptsUnproven = $true } } -Item (New-SfPinItem -Needs $Needs)
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "$Say $script:label the Claude cloud builder. That work type cannot take such a job. Replace the label with the label of a builder that can.$script:own"
    }

    It 'a type that can take one of two needs: the reason names only the other' {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = @{ canDo = @('pc-tools', 'risky-path') } } -Item (New-SfPinItem -Needs 'pc-tools, local-suite')
        $a.reason | Should -BeLike 'The job needs a local suite run. The work type label*'
    }

    It 'a risky job (<What>) on a runner: the reason names the places' -ForEach @(
        @{ What = 'a risk label'; Labels = @('risk:risky'); Paths = 'docs/demo.md'; CanDo = @() }
        @{ What = 'a risky path in the item'; Labels = @(); Paths = '.github/workflows/ci.yml'; CanDo = @() }
        @{ What = 'a risky path, with risky-path in canDo'; Labels = @(); Paths = '.github/workflows/ci.yml'; CanDo = @('pc-tools', 'local-suite', 'risky-path') }
    ) {
        $a = Get-SfPin -Type $script:agent -Changes @{ $script:agent = @{ canDo = $CanDo } } -Labels $Labels -Item (New-SfPinItem -Paths $Paths)
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "$script:placeWords$script:own"
    }

    It 'a risk label counts in any case, as the shared fixture says (SF-RISK-LABEL-CASE-1)' {
        $cases = @(([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/risk-labels.json')) | ConvertFrom-Json -AsHashtable)['cases'])
        $cases.Count | Should -Be 18
        $registry = New-SfPinRegistry
        foreach ($c in $cases) {
            # The item names no risky path, so only the label can make it risky.
            $a = Get-SfPin -Type $script:agent -Registry $registry -Labels @($c.label)
            $a.result | Should -BeExactly $(if ($c.risky) { 'cannot' } else { 'can' }) -Because "label '$($c.label)'"
            if ($c.risky) { $a.reason | Should -BeExactly "$script:placeWords$script:own" }
        }
    }

    It 'a risky job on a PC builder with no risky-path in canDo: the reason says the job is risky' {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = @{ canDo = @('pc-tools', 'local-suite') } } -Labels @('risk:risky')
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "The job is risky. $script:label the Claude Code builder on the PC. That work type cannot take such a job. Replace the label with the label of a builder that can.$script:own"
    }

    It 'a risky job on a runner that also needs a PC tool: the reason names both, so the owner does not choose a cloud builder' {
        $a = Get-SfPin -Type $script:agent -Labels @('risk:risky') -Item (New-SfPinItem -Needs 'pc-tools')
        $a.reason | Should -BeLike 'The job needs a tool that only the PC has. The job is risky. The work type label*'
    }

    It 'a type that is off and cannot take the job: the reason is the need, because "set it on" would not start the job' {
        $a = Get-SfPin -Type $script:agent -Changes @{ $script:agent = @{ on = $false } } -Item (New-SfPinItem -Needs 'pc-tools')
        $a.reason | Should -BeLike 'The job needs a tool that only the PC has.*'
    }

    It 'a long registry name is cut, so the reason fits the status comment' {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = @{ on = $false; name = ('n' * 2000) } }
        $a.reason.Length | Should -BeLessThan 400
        $a.reason | Should -BeLike '*nnn...*'
        # The longest reason with a name: three needs, and the owner's steps.
        $long = Get-SfPin -Type $script:pc -Labels @('risk:risky') -Item (New-SfPinItem -Needs 'pc-tools, local-suite') -Changes @{ $script:pc = @{ canDo = @(); name = ('n' * 2000) } }
        $long.reason | Should -BeLike '*tool*local suite*risky*nnn...*needs-owner*'
        $long.reason.Length | Should -BeLessThan 600
    }

    It 'the words for the label factory:needs-owner are the words of the room that is Not known' {
        $room = InModuleScope SoftwareFactory { Get-SfRoomNotKnownText }
        $room.EndsWith($script:own) | Should -BeTrue
    }
}

Describe 'the check of the work type label: a fact that nobody could read is Not known (SF-ROUTE-PIN-1)' {
    It 'no registry, or one that did not come through its reader: Not known, never "not in the registry"' {
        foreach ($reg in @($null, @{ workTypes = @(@{ key = $script:pc; roles = @('builder') }) })) {
            $a = Get-SfPin -Type $script:pc -Registry $reg
            $a.result | Should -BeExactly 'not-known'
            $a.reason | Should -BeExactly "Not known: the coordinator could not read the work-type registry. Correct the file .factory/work-types.json on the default branch.$script:own"
        }
    }

    It '<What>: Not known, with that cause' -ForEach @(
        @{ What = 'no item file was read'; Item = $null; Want = 'Not known: the coordinator could not read the item file. Write the path of one item file in the job ticket text. Put that file on the default branch.' }
        @{ What = 'no Needs line'; Item = @{ Needs = $null }; Want = 'Not known: the item file has no Needs line. Whether the job needs a tool that only the PC has, or a local suite run, is not known. Put one Needs line in the item file on the default branch, with none, pc-tools or local-suite.' }
        @{ What = 'a need outside the fixed words'; Item = @{ Needs = 'a-robot' }; Want = 'Not known: the Needs line of the item file is not none, pc-tools or local-suite. Put one Needs line in the item file on the default branch, with none, pc-tools or local-suite.' }
        @{ What = 'no Paths line'; Item = @{ Paths = $null }; Want = 'Not known: the item file has no Paths line. Whether the job changes a risky path is not known. Put one Paths line in the item file on the default branch, with the plain paths that the job changes.' }
        # Each fact, not only the first: the owner corrects them in one step.
        @{ What = 'no Paths line and no Needs line'; Item = @{ Paths = $null; Needs = $null }; Want = 'Not known: the item file has no Paths line. Whether the job changes a risky path is not known. Not known: the item file has no Needs line. Whether the job needs a tool that only the PC has, or a local suite run, is not known. Put one Paths line in the item file on the default branch, with the plain paths that the job changes. Put one Needs line in the item file on the default branch, with none, pc-tools or local-suite.' }
    ) {
        $file = if ($null -eq $Item) { $null } else { New-SfPinItem @Item }
        $a = Get-SfPin -Type $script:agent -Item $file
        $a.result | Should -BeExactly 'not-known'
        $a.reason | Should -BeExactly "$Want$script:own"
        $a.reason.Length | Should -BeLessThan 1000 -Because 'the status reason holds 1000 characters'
    }

    It 'no settings: Not known, and the step names the settings file, not the Paths line' {
        $a = Get-SfPin -Type $script:agent -Settings $null
        $a.result | Should -BeExactly 'not-known'
        $a.reason | Should -BeExactly "Not known: the coordinator could not read the risky paths of the settings file. Correct the settings file .factory/settings.json on the default branch.$script:own"
    }

    # Changed in the fix round: "set it on" is not true while a fact of the job
    # is Not known, because the job would not start after it.
    It 'a type that is <State>, and a fact that is Not known: the reason is the fact' -ForEach @(
        @{ State = 'only off'; Set = @{ on = $false } }
        @{ State = 'not accepted'; Set = @{ ownerAcceptsUnproven = $false; proof = 'to-prove' } }
    ) {
        $a = Get-SfPin -Type $script:agent -Changes @{ $script:agent = $Set } -Item $null
        $a.result | Should -BeExactly 'not-known'
        $a.reason | Should -BeLike 'Not known: the coordinator could not read the item file.*'
    }

    It 'a cause that is known comes before a fact that is not: <What>' -ForEach @(
        @{ What = 'the type is not built'; Result = 'waits'; Changes = @{ 'copilot-coding-agent' = @{ proof = 'not-built' } }; Labels = @(); Item = $null; Want = '*That work type is not built*' }
        @{ What = 'the risk label'; Result = 'cannot'; Changes = @{}; Labels = @('risk:risky'); Item = $null; Want = 'The job is risky, and*' }
        @{ What = 'a need'; Result = 'cannot'; Changes = @{}; Labels = @(); Item = @{ Needs = 'pc-tools'; Paths = $null }; Want = 'The job needs a tool that only the PC has.*' }
    ) {
        $file = if ($null -eq $Item) { $null } else { New-SfPinItem @Item }
        $a = Get-SfPin -Type $script:agent -Changes $Changes -Labels $Labels -Item $file
        $a.result | Should -BeExactly $Result
        $a.reason | Should -BeLike $Want
    }
}
