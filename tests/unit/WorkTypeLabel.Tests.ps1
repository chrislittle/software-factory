#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ROUTE-PIN-1: the check of the work type label of a job at Ready (design
# section 7, The check of the work type label). A label that names a type that
# is off, not accepted, not in the registry or that cannot take the job gives
# a true reason, and the job waits for the owner. A fact that nobody could
# read is Not known (hard rule 13), and a type that is right still starts.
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
        $a.reason | Should -BeExactly "$script:label a work type that is not in the registry. Replace the label with the label of a builder in the registry."
    }

    It 'a type that is a reviewer: the reason says it is not a builder' {
        $a = Get-SfPin -Type 'claude-reviewer'
        $a.result | Should -BeExactly 'cannot'
        $name = @(($script:registryText | ConvertFrom-Json -AsHashtable).workTypes | Where-Object { $_.key -ceq 'claude-reviewer' })[0].name
        $a.reason | Should -BeExactly "$script:label the $name. That work type is not a builder. Replace the label with the label of a builder."
    }

    It 'the state <State>: the reason names it and what starts the job' -ForEach @(
        @{ State = 'off'; Set = @{ on = $false; proof = 'proven' }; Todo = 'To start the job, set it on. Or ' }
        @{ State = 'off and not proven'; Set = @{ on = $false; proof = 'to-prove'; ownerAcceptsUnproven = $false }; Todo = 'To start the job, set it on, and the owner accepts it or its probe passes. Or ' }
        @{ State = 'on but not proven'; Set = @{ on = $true; proof = 'to-prove'; ownerAcceptsUnproven = $false }; Todo = 'To start the job, the owner accepts it, or its probe passes. Or ' }
    ) {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = $Set }
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "$script:label the Claude Code builder on the PC. That work type is $State. $Todo$script:other"
    }

    It 'a not-built type: the reason names no action that no owner can do' {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = @{ proof = 'not-built' } }
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "$script:label the Claude Code builder on the PC. That work type is not built. Replace the label with the label of another builder."
    }

    It 'a need that is not in canDo (<Needs>): the reason names the need' -ForEach @(
        @{ Needs = 'pc-tools'; Say = 'The job needs a tool that only the PC has.' }
        @{ Needs = 'local-suite'; Say = 'The job needs a local suite run.' }
        @{ Needs = 'pc-tools, local-suite'; Say = 'The job needs a tool that only the PC has. The job needs a local suite run.' }
    ) {
        $a = Get-SfPin -Type $script:cloud -Changes @{ $script:cloud = @{ ownerAcceptsUnproven = $true } } -Item (New-SfPinItem -Needs $Needs)
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "$Say $script:label the Claude cloud builder. That work type cannot take such a job. Replace the label with the label of a builder that can."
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
        $a.reason | Should -BeExactly $script:placeWords
    }

    It 'a risky job on a PC builder with no risky-path in canDo: the reason says the job is risky' {
        $a = Get-SfPin -Type $script:pc -Changes @{ $script:pc = @{ canDo = @('pc-tools', 'local-suite') } } -Labels @('risk:risky')
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeExactly "The job is risky. $script:label the Claude Code builder on the PC. That work type cannot take such a job. Replace the label with the label of a builder that can."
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
    }
}

Describe 'the check of the work type label: a fact that nobody could read is Not known (SF-ROUTE-PIN-1)' {
    It 'no registry, or one that did not come through its reader: Not known, never "not in the registry"' {
        foreach ($reg in @($null, @{ workTypes = @(@{ key = $script:pc; roles = @('builder') }) })) {
            $a = Get-SfPin -Type $script:pc -Registry $reg
            $a.result | Should -BeExactly 'not-known'
            $a.reason | Should -BeExactly 'Not known: the coordinator could not read the work-type registry.'
        }
    }

    It '<What>: Not known, with that cause' -ForEach @(
        @{ What = 'no item file was read'; Item = $null; Want = 'Not known: the coordinator could not read the item file.' }
        @{ What = 'no Needs line'; Item = @{ Needs = $null }; Want = 'Not known: the item file has no Needs line. Whether the job needs a tool that only the PC has, or a local suite run, is not known.' }
        @{ What = 'a need outside the fixed words'; Item = @{ Needs = 'a-robot' }; Want = 'Not known: the Needs line of the item file is not none, pc-tools or local-suite.' }
        @{ What = 'no Paths line'; Item = @{ Paths = $null }; Want = 'Not known: the item file has no Paths line. Whether the job changes a risky path is not known.' }
    ) {
        $file = if ($null -eq $Item) { $null } else { New-SfPinItem @Item }
        $a = Get-SfPin -Type $script:agent -Item $file
        $a.result | Should -BeExactly 'not-known'
        $a.reason | Should -BeExactly $Want
    }

    It 'a cause that is known comes before a fact that is not: <What>' -ForEach @(
        @{ What = 'the type is off'; Changes = @{ 'copilot-coding-agent' = @{ on = $false } }; Labels = @(); Item = $null; Want = '*That work type is off*' }
        @{ What = 'the risk label'; Changes = @{}; Labels = @('risk:risky'); Item = $null; Want = 'The job is risky, and*' }
        @{ What = 'a need'; Changes = @{}; Labels = @(); Item = @{ Needs = 'pc-tools'; Paths = $null }; Want = 'The job needs a tool that only the PC has.*' }
    ) {
        $file = if ($null -eq $Item) { $null } else { New-SfPinItem @Item }
        $a = Get-SfPin -Type $script:agent -Changes $Changes -Labels $Labels -Item $file
        $a.result | Should -BeExactly 'cannot'
        $a.reason | Should -BeLike $Want
    }
}
