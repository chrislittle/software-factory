#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-REGISTRY-1: the work-type registry (design section 7, design rules 9 and
# 10, section 3a and section 13). One document with the schema work-types: one
# entry for each choice of each role. The reader refuses a document it cannot
# read, by name. Routing picks a builder by the rules of section 7, from the
# entries' own data, so a new entry changes nothing else. The role check tells
# the bootstrap which role has no choice that is on.
#
# The test registries are built from schemas/samples/work-types.json and go
# through the reader, so every one of them is a document the schema accepts.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:copilotOnlyText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.copilot-only.json'))

    function Read-SfRegistryText { param([string]$Json) InModuleScope SoftwareFactory -Parameters @{ j = $Json } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j } }

    function Get-SfSampleDoc {
        param([string]$Text = $script:sampleText)
        $Text | ConvertFrom-Json -AsHashtable
    }

    function Get-SfEntry {
        param($Doc, [string]$Key)
        $found = @($Doc.workTypes | Where-Object { $_.key -eq $Key })
        if ($found.Count -ne 1) { throw "The test data has no single entry '$Key'." }
        $found[0]
    }

    function New-SfRegistry {
        <#
            The sample registry with changes: @{ '<key>' = @{ field = value } }.
            The result goes through the reader, and the test fails at once if
            the reader does not accept it.
        #>
        param([hashtable]$Changes = @{}, [string]$Text = $script:sampleText)
        $doc = Get-SfSampleDoc -Text $Text
        foreach ($k in $Changes.Keys) {
            $entry = Get-SfEntry -Doc $doc -Key $k
            foreach ($field in $Changes[$k].Keys) { $entry[$field] = $Changes[$k][$field] }
        }
        $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        if ($r.Result -ne 'ok') { throw "The test registry is not accepted: $($r.Reason)" }
        $r.Registry
    }

    # SF-JOB-FACTS-1: the settings give the places of each complexity. The
    # minimal sample has none, so the defaults of design section 9 apply.
    $script:settings = Read-SfTargetSettings -Json ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json')))

    function Select-SfType {
        param($Registry, [hashtable]$Job, [hashtable]$Running = @{})
        InModuleScope SoftwareFactory -Parameters @{ reg = $Registry; jb = $Job; run = $Running; set = $script:settings } {
            param($reg, $jb, $run, $set) Select-SfWorkType -Registry $reg -Job $jb -Settings $set -Running $run
        }
    }

    function New-SfJob {
        param([string]$Complexity = 'simple', [bool]$Risky = $false, [bool]$PcTool = $false, [bool]$Suite = $false)
        @{ scope = 'one-job'; complexity = $Complexity; risky = $Risky; needsPcTool = $PcTool; needsLocalSuite = $Suite }
    }

    function Test-SfRoles { param($Registry) InModuleScope SoftwareFactory -Parameters @{ reg = $Registry } { param($reg) Test-SfRegistryRoles -Registry $reg } }
    function Compare-SfRegistries {
        param($Before, $After, [hashtable]$Running)
        InModuleScope SoftwareFactory -Parameters @{ b = $Before; a = $After; run = $Running } {
            param($b, $a, $run) Compare-SfWorkTypeRegistry -Before $b -After $a -Running $run
        }
    }

    # The keys of the sample. A key is data, never a word in a sentence.
    $script:pcClaude = 'claude-code-pc-builder'
    $script:pcCopilot = 'copilot-cli-pc-builder'
    $script:agent = 'copilot-coding-agent'
    $script:cloud = 'claude-cloud-builder'
    # Copilot CLI on the PC and the Claude cloud builder are "to prove" in the
    # sample (design section 7). These changes make each one usable.
    $script:accept = @{ ownerAcceptsUnproven = $true }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'work-type registry: the reader' {

    It 'reads the sample, with every work type of design section 7 and every role of section 3a' {
        $r = Read-SfRegistryText $script:sampleText
        $r.Result | Should -Be 'ok'
        $keys = @($r.Registry.workTypes | ForEach-Object { $_.key })
        foreach ($k in @($script:pcClaude, $script:pcCopilot, $script:agent, $script:cloud,
                'claude-reviewer', 'claude-security-reviewer', 'copilot-code-review', 'copilot-cli-reviewer',
                'copilot-cli-security-reviewer', 'routines-coordinator', 'azure-functions-coordinator',
                'routine-decider', 'claude-api-decider', 'copilot-cli-decider',
                'claude-security-layer-2-scan', 'claude-security-release-scan', 'code-scanning-release-scan')) {
            $keys | Should -Contain $k
        }
        $roles = @($r.Registry.workTypes | ForEach-Object { $_.roles } | Sort-Object -Unique)
        @($roles) | Should -Be @('builder', 'coordinator', 'decider', 'layer-2-scan', 'release-security-scan', 'reviewer', 'security-reviewer')
    }

    # SF-JOB-FACTS-1: version 3 takes size-S, size-M and size-L out of canDo.
    # A version 1 or 2 document is read as version 3 with the sizes taken
    # out: the setting complexity of the settings file now says where a job
    # may go (design section 7).
    It 'reads a version <Version> registry whose canDo lists sizes, with the sizes taken out' -ForEach @(@{ Version = 2 }, @{ Version = 1 }) {
        $doc = Get-SfSampleDoc
        $doc['schemaVersion'] = $Version
        foreach ($entry in @($doc.workTypes)) {
            # Version 5 added the time limit (SF-WORKER-TIME-LIMIT-1).
            $entry.Remove('timeLimitMinutes')
            if ($Version -eq 1) {
                foreach ($f in 'needs', 'agentFile', 'measuredBy') { $entry.Remove($f) }
                # Version 1 has no proof not-built.
                if ($entry.proof -eq 'not-built') { $entry.proof = 'to-prove' }
            }
            if (@($entry.roles) -contains 'builder') { $entry.canDo = @(@($entry.canDo) + @('size-S', 'size-M')) }
        }
        (Get-SfEntry $doc $script:pcClaude).canDo += 'size-L'
        $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $r.Result | Should -Be 'ok'
        $r.Registry.schemaVersion | Should -Be 5
        $sizes = @($r.Registry.workTypes | ForEach-Object { @($_.canDo) } | Where-Object { $_ -like 'size-*' })
        $sizes.Count | Should -Be 0
        @((Get-SfEntry $r.Registry $script:pcClaude).canDo) | Should -Be @('pc-tools', 'local-suite', 'risky-path')
        @((Get-SfEntry $r.Registry $script:agent).canDo).Count | Should -Be 0
        # The sizes came out before routing: a simple job still goes to the
        # Copilot coding agent, as the settings allow.
        (Select-SfType $r.Registry (New-SfJob -Complexity 'simple')).WorkType | Should -Be $script:agent
    }

    It 'gives not-known for a version 5 registry whose canDo lists a size: the schema has none since version 3' {
        $doc = Get-SfSampleDoc
        (Get-SfEntry $doc $script:agent).canDo = @('size-S')
        $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $r.Result | Should -Be 'not-known'
        $r.Reason | Should -BeLike '*does not match the work-types schema*'
    }

    It 'reads a builder with an empty canDo list: it takes only a job that needs nothing special' {
        $doc = Get-SfSampleDoc
        @((Get-SfEntry $doc $script:agent).canDo).Count | Should -Be 0 -Because 'the sample gives the Copilot coding agent no canDo value'
        (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Result | Should -Be 'ok'
    }

    It 'reads the second sample (an owner with only GitHub Copilot)' {
        (Read-SfRegistryText $script:copilotOnlyText).Result | Should -Be 'ok'
    }

    It 'gives not-known, never a registry, for <What>' -ForEach @(
        @{ What = 'text that is not JSON'; Edit = { param($d) $null }; Raw = '{"schemaVersion":'; Want = '*not valid JSON*' }
        @{ What = 'a JSON array'; Edit = { param($d) $null }; Raw = '[1,2]'; Want = '*not one JSON object*' }
        @{ What = 'no schema version'; Edit = { param($d) $d.Remove('schemaVersion') }; Want = '*has no schema version*' }
        @{ What = 'a schema version that is text'; Edit = { param($d) $d['schemaVersion'] = '1' }; Want = '*not a whole number*' }
        @{ What = 'a schema version that is 1.0'; Edit = { param($d) $null }; Raw = '{"schemaVersion":1.0,"workTypes":[]}'; Want = '*not a whole number*' }
        @{ What = 'an unknown schema version'; Edit = { param($d) $d['schemaVersion'] = 4 }; Want = '*schema version 4. This factory reads versions 1, 2, 3 and 5.*' }
        @{ What = 'a version 1 document with a field of version 2'; Edit = { param($d) $d['schemaVersion'] = 1 }; Want = '*schema version 1, and*field*of version 2*' }
        @{ What = 'no workTypes list'; Edit = { param($d) $d.Remove('workTypes') }; Want = "*has no field 'workTypes'*" }
        @{ What = 'an entry with no key'; Edit = { param($d) $d.workTypes[0].Remove('key') }; Want = "*work type 1 has no field 'key'*" }
        @{ What = 'an entry with no on field'; Edit = { param($d) (Get-SfEntry $d 'claude-reviewer').Remove('on') }; Want = "*claude-reviewer has no field 'on'*" }
        @{ What = 'an entry with no scripts'; Edit = { param($d) (Get-SfEntry $d 'routine-decider').Remove('scripts') }; Want = "*routine-decider has no field 'scripts'*" }
        @{ What = 'a builder with no limit'; Edit = { param($d) (Get-SfEntry $d 'copilot-coding-agent').Remove('limit') }; Want = "*copilot-coding-agent has no field 'limit'*" }
        @{ What = 'a builder with no routing order'; Edit = { param($d) (Get-SfEntry $d 'claude-cloud-builder').Remove('order') }; Want = "*claude-cloud-builder has no field 'order'*" }
        @{ What = 'a builder with no canDo list'; Edit = { param($d) (Get-SfEntry $d 'claude-code-pc-builder').Remove('canDo') }; Want = "*claude-code-pc-builder has no field 'canDo'*" }
        @{ What = 'a reviewer with a limit'; Edit = { param($d) (Get-SfEntry $d 'claude-reviewer')['limit'] = @{ scope = 'each-job'; reason = 'x' } }; Want = '*does not match the work-types schema*' }
        @{ What = 'an unknown role'; Edit = { param($d) (Get-SfEntry $d 'claude-reviewer')['roles'] = @('tester') }; Want = '*does not match the work-types schema*' }
        @{ What = 'an unknown field'; Edit = { param($d) (Get-SfEntry $d 'claude-reviewer')['colour'] = 'red' }; Want = '*does not match the work-types schema*' }
        @{ What = 'two entries with one key'; Edit = { param($d) (Get-SfEntry $d 'claude-api-decider')['key'] = 'routine-decider' }; Want = '*two work types have the key routine-decider*' }
        @{ What = 'two builders with one routing order'; Edit = { param($d) (Get-SfEntry $d 'claude-cloud-builder')['order'] = (Get-SfEntry $d 'copilot-coding-agent')['order'] }; Want = '*two builders have the routing order 10*' }
        @{ What = 'one shared limit with two sizes'; Edit = { param($d) (Get-SfEntry $d 'copilot-cli-pc-builder').limit['max'] = 3 }; Want = '*shared limit pc has two sizes*' }
    ) {
        if ($Raw) { $json = $Raw }
        else {
            $doc = Get-SfSampleDoc
            & $Edit $doc
            $json = $doc | ConvertTo-Json -Depth 10
        }
        $r = Read-SfRegistryText $json
        $r.Result | Should -Be 'not-known'
        $r.Registry | Should -BeNullOrEmpty
        $r.Reason | Should -BeLike 'Not known:*'
        $r.Reason | Should -BeLike $Want
    }

    It 'the fields it asks for by name are the fields the schema requires (read from the schema, not written twice)' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/work-types.schema.json')) | ConvertFrom-Json -AsHashtable
        $asked = 0
        foreach ($field in @($schema['$defs']['workType']['required'])) {
            $doc = Get-SfSampleDoc
            (Get-SfEntry $doc 'claude-reviewer').Remove($field)
            # With no key, the reader names the entry by its place in the list.
            $who = if ($field -eq 'key') { 'work type [0-9]*' } else { 'claude-reviewer' }
            (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Reason | Should -BeLike "*$who has no field '$field'*"
            $asked++
        }
        $asked | Should -BeGreaterThan 10 -Because 'the schema names more than ten fields for each entry'
    }

    It 'the fields it asks of a builder by name are the fields the schema requires of a builder' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/work-types.schema.json')) | ConvertFrom-Json -AsHashtable
        $builderFields = @($schema['$defs']['workType']['then']['required'])
        $builderFields.Count | Should -BeGreaterThan 2
        foreach ($field in $builderFields) {
            $doc = Get-SfSampleDoc
            (Get-SfEntry $doc 'copilot-coding-agent').Remove($field)
            (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Reason | Should -BeLike "*copilot-coding-agent has no field '$field'*"
        }
    }
}

Describe 'work-type registry: routing (design section 7)' {

    # SF-ROUTE-BUILDER-HOST-1: a risky job is no longer a PC job only. It has
    # its own Context below; the PC needs stay here.
    Context 'rule 1: a tool only the PC has or a local suite run goes to a PC builder that is on' {

        It 'a job that needs <What> goes to the first PC builder, not to the Copilot coding agent' -ForEach @(
            @{ What = 'a tool only the PC has'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsPcTool = $true; needsLocalSuite = $false } }
            @{ What = 'a local suite run'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $true } }
            @{ What = 'a tool only the PC has, on a risky path'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $true; needsPcTool = $true; needsLocalSuite = $false } }
        ) {
            # The cloud builder is usable here, so only the rule keeps the job off it.
            $reg = New-SfRegistry @{ $script:cloud = $script:accept }
            $r = Select-SfType $reg $Job
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:pcClaude
        }

        It 'when the first PC builder is off, a job that needs <What> goes to the other PC builder that is on' -ForEach @(
            @{ What = 'a tool only the PC has'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsPcTool = $true; needsLocalSuite = $false } }
            @{ What = 'a local suite run'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $true } }
            @{ What = 'a local suite run, on a risky path'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $true; needsPcTool = $false; needsLocalSuite = $true } }
        ) {
            $reg = New-SfRegistry @{ $script:pcClaude = @{ on = $false }; $script:pcCopilot = $script:accept; $script:cloud = $script:accept }
            $r = Select-SfType $reg $Job
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:pcCopilot
        }

        Context 'when no type that can take the job is usable, the reason comes from each type''s two facts' {

            BeforeAll {
                # A registry with one PC builder only: the Copilot CLI builder
                # on the PC is taken out, then the Claude one is changed.
                # SF-ROUTE-BUILDER-HOST-1: a complex job may go to the Claude
                # cloud builder now, so it is taken out too: the PC builder is
                # the one type that can take a complex job.
                function New-SfOnePcRegistry {
                    param([hashtable]$Claude)
                    $doc = Get-SfSampleDoc
                    $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -notin @($script:pcCopilot, $script:cloud) })
                    $entry = Get-SfEntry -Doc $doc -Key $script:pcClaude
                    foreach ($field in $Claude.Keys) { $entry[$field] = $Claude[$field] }
                    $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
                    if ($r.Result -ne 'ok') { throw "The test registry is not accepted: $($r.Reason)" }
                    $r.Registry
                }
            }

            It 'one type, off and proven: the job waits without the owner and says to set it on' {
                $r = Select-SfType (New-SfOnePcRegistry @{ on = $false }) (New-SfJob -Complexity 'complex')
                $r.Result | Should -Be 'waits'
                $r.NeedsOwner | Should -BeFalse -Because 'setting it on is enough'
                $r.Reason | Should -BeExactly 'The job waits. Only the Claude Code builder on the PC can take it, and it is off. To start the job, set it on.'
            }

            It 'one type, off and not proven: the job waits for the owner and says both things it needs' {
                $r = Select-SfType (New-SfOnePcRegistry @{ on = $false; proof = 'to-prove' }) (New-SfJob -Complexity 'complex')
                $r.Result | Should -Be 'waits'
                $r.NeedsOwner | Should -BeTrue -Because 'set on, it would still wait for the owner''s acceptance'
                $r.Reason | Should -BeExactly 'The job waits for the owner. Only the Claude Code builder on the PC can take it, and it is off and not proven. To start the job, set it on, and the owner accepts it or its probe passes.'
            }

            It 'one type, off and not proven but accepted: setting it on is enough' {
                $r = Select-SfType (New-SfOnePcRegistry @{ on = $false; proof = 'to-prove'; ownerAcceptsUnproven = $true }) (New-SfJob -Complexity 'complex')
                $r.NeedsOwner | Should -BeFalse
                $r.Reason | Should -BeLike '*and it is off. To start the job, set it on.'
            }

            It 'one type, on and not proven: the job waits for the owner' {
                $r = Select-SfType (New-SfOnePcRegistry @{ proof = 'to-prove' }) (New-SfJob -Complexity 'complex')
                $r.Result | Should -Be 'waits'
                $r.NeedsOwner | Should -BeTrue
                $r.Reason | Should -BeExactly 'The job waits for the owner. Only the Claude Code builder on the PC can take it, and it is on but not proven. To start the job, the owner accepts it, or its probe passes.'
            }

            It 'mixed, an owner with only GitHub Copilot (<What>): each type with its own state and what it needs' -ForEach @(
                @{ What = 'a complex job'; Job = @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $false; needsLocalSuite = $false } }
                @{ What = 'a simple job on a risky path'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $true; needsPcTool = $false; needsLocalSuite = $false } }
            ) {
                # The second sample: the Claude cloud builder is off and to
                # prove; the Claude Code builder on the PC is off and proven;
                # the Copilot CLI builder on the PC is on and to prove.
                # SF-ROUTE-BUILDER-HOST-1: the Claude cloud builder can take a
                # risky job and a complex job now, so the reason names it first
                # (it is first in the routing order). The Copilot coding agent
                # is on a GitHub-hosted runner, so it is never named.
                $r = Select-SfType (New-SfRegistry -Text $script:copilotOnlyText) $Job
                $r.Result | Should -Be 'waits'
                $r.WorkType | Should -BeNullOrEmpty
                $r.NeedsOwner | Should -BeTrue -Because 'two of the three need the owner''s acceptance'
                $r.Reason | Should -BeExactly 'The job waits for the owner. The work types that can take it are the Claude cloud builder (off and not proven), the Claude Code builder on the PC (off), the GitHub Copilot CLI builder on the PC (on but not proven). To start the job, set the Claude cloud builder on, and the owner accepts it or its probe passes; or set the Claude Code builder on the PC on; or the owner accepts the GitHub Copilot CLI builder on the PC, or its probe passes.'
            }

            # SF-ROUTE-BUILDER-HOST-1: a risky job can now go to the Claude cloud
            # builder, so the job here needs a tool that only the PC has.
            It 'two types, both off and proven: the job waits without the owner, and never goes to a cloud type' {
                $reg = New-SfRegistry @{ $script:pcClaude = @{ on = $false }; $script:pcCopilot = @{ on = $false; ownerAcceptsUnproven = $true }; $script:cloud = $script:accept }
                $r = Select-SfType $reg (New-SfJob -Complexity 'simple' -PcTool $true)
                $r.Result | Should -Be 'waits'
                $r.NeedsOwner | Should -BeFalse
                $r.Reason | Should -BeExactly 'The job waits. The work types that can take it are the Claude Code builder on the PC (off), the GitHub Copilot CLI builder on the PC (off). To start the job, set the Claude Code builder on the PC on; or set the GitHub Copilot CLI builder on the PC on.'
            }
        }

        It 'the routing order in each entry decides between two PC builders, not their place in the file' {
            # Copilot CLI first by its order, while it stays second in the list.
            $reg = New-SfRegistry @{ $script:pcCopilot = @{ ownerAcceptsUnproven = $true; order = 25 } }
            $before = @($reg.workTypes.key).IndexOf($script:pcClaude) -lt @($reg.workTypes.key).IndexOf($script:pcCopilot)
            $before | Should -BeTrue -Because 'the test data must disagree with the order field'
            (Select-SfType $reg (New-SfJob -Complexity 'complex')).WorkType | Should -Be $script:pcCopilot
        }
    }

    Context 'rule 2: a simple job with no risky path goes to the Copilot coding agent, then the Claude cloud builder' {

        It 'a simple job goes to the Copilot coding agent' {
            $reg = New-SfRegistry @{ $script:cloud = $script:accept }
            $r = Select-SfType $reg (New-SfJob -Complexity 'simple')
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:agent
        }

        It 'when the Copilot coding agent is off, a simple job goes to the Claude cloud builder' {
            $reg = New-SfRegistry @{ $script:agent = @{ on = $false }; $script:cloud = $script:accept }
            $r = Select-SfType $reg (New-SfJob -Complexity 'simple')
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:cloud
        }

        It 'when both cloud types are off, a simple job goes to a PC builder' {
            $reg = New-SfRegistry @{ $script:agent = @{ on = $false }; $script:cloud = @{ on = $false } }
            $r = Select-SfType $reg (New-SfJob -Complexity 'simple')
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:pcClaude
        }
    }

    # SF-ROUTE-BUILDER-HOST-1 (decided 2026-12-15): the default of the setting
    # complexity lets a complex job run on the PC and in Anthropic's cloud.
    # The settings here are the minimal sample, which takes the defaults.
    Context 'rule 3: a complex job goes to a builder on the PC or in Anthropic''s cloud' {

        It 'a complex job goes to the Claude cloud builder when the owner accepts it, and never to the Copilot coding agent on a GitHub-hosted runner' {
            $reg = New-SfRegistry @{ $script:cloud = $script:accept }
            (Get-SfEntry $reg $script:agent).on | Should -BeTrue -Because 'the agent is on and first in order, so only the places keep it off'
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex')
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:cloud
        }

        It 'a complex job goes to a PC builder while the Claude cloud builder is not usable' {
            $r = Select-SfType (New-SfRegistry) (New-SfJob -Complexity 'complex')
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:pcClaude
        }

        It 'the default places of a complex job are the PC and Anthropic''s cloud' {
            @($script:settings.complexity.complex.runsOn) | Should -Be @('pc', 'anthropic-cloud')
        }

        It 'when the first PC builder is off, a complex job goes to the other PC builder' {
            $reg = New-SfRegistry @{ $script:pcClaude = @{ on = $false }; $script:pcCopilot = $script:accept }
            (Select-SfType $reg (New-SfJob -Complexity 'complex')).WorkType | Should -Be $script:pcCopilot
        }

        It 'when every builder on the PC and in Anthropic''s cloud is off, a complex job waits and names the types that can take it' {
            $reg = New-SfRegistry @{ $script:pcClaude = @{ on = $false }; $script:pcCopilot = @{ on = $false; ownerAcceptsUnproven = $true }; $script:cloud = @{ on = $false; ownerAcceptsUnproven = $true } }
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex')
            $r.Result | Should -Be 'waits'
            $r.NeedsOwner | Should -BeFalse -Because 'the job waits for a builder that is off, not for a decision'
            $r.Reason | Should -BeExactly 'The job waits. The work types that can take it are the Claude cloud builder (off), the Claude Code builder on the PC (off), the GitHub Copilot CLI builder on the PC (off). To start the job, set the Claude cloud builder on; or set the Claude Code builder on the PC on; or set the GitHub Copilot CLI builder on the PC on.'
        }

        # SF-JOB-FACTS-1: canDo has no size now, so a cloud builder can take a
        # complex job that needs nothing special. SF-ROUTE-BUILDER-HOST-1: with
        # no PC builder, the Claude cloud builder takes it, and the Copilot
        # coding agent never does by default.
        It 'when no PC builder is in the registry, a complex job goes to the Claude cloud builder, and waits for the owner while it is not accepted' {
            $doc = Get-SfSampleDoc
            $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -notin @($script:pcClaude, $script:pcCopilot) })
            $reg = (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Registry
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex')
            $r.Result | Should -Be 'waits'
            $r.NeedsOwner | Should -BeTrue
            $r.Reason | Should -BeExactly 'The job waits for the owner. Only the Claude cloud builder can take it, and it is on but not proven. To start the job, the owner accepts it, or its probe passes.'
            (Get-SfEntry $doc $script:cloud).ownerAcceptsUnproven = $true
            $accepted = (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Registry
            (Select-SfType $accepted (New-SfJob -Complexity 'complex')).WorkType | Should -Be $script:cloud
        }

        # SF-ROUTE-BUILDER-HOST-1: the Claude cloud builder can take a risky
        # job now, so the job that nothing can take needs a tool only the PC has.
        It 'when no entry in the registry can take the job at all, it waits for the owner' {
            $doc = Get-SfSampleDoc
            $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -notin @($script:pcClaude, $script:pcCopilot) })
            $reg = (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Registry
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex' -PcTool $true)
            $r.Result | Should -Be 'waits'
            $r.NeedsOwner | Should -BeTrue
            $r.Reason | Should -BeLike '*No work type in the registry can take a job like this*'
        }
    }

    # SF-ROUTE-BUILDER-HOST-1 (the owner's decision of 2026-12-15) and
    # SF-RISKY-PC-ONLY-1: a risky job goes only to a builder on the PC or in
    # Anthropic's cloud, whatever canDo and the settings say. One fixture
    # holds the module and the app to the same places.
    Context 'a risky job goes only to a builder on the PC or in Anthropic''s cloud' {

        BeforeAll {
            $script:riskyFixture = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/risky-job-places.json')) | ConvertFrom-Json -AsHashtable
            $script:runsOnEnum = @(([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/work-types.schema.json')) | ConvertFrom-Json -AsHashtable)['$defs']['workType']['properties']['runsOn']['enum'])
            # A registry where the Copilot coding agent is proven, lists
            # risky-path, and runs at the given place. Every other builder is
            # taken out (an off builder still counts as one that can take the
            # job), except the Claude Code builder on the PC with -WithPc. So
            # only the place can keep a risky job off the agent.
            function New-SfRiskyAgentRegistry {
                param([string]$RunsOn, [switch]$WithPc)
                $doc = Get-SfSampleDoc
                $gone = @($script:cloud, $script:pcCopilot) + @(if (-not $WithPc) { $script:pcClaude })
                $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -notin $gone })
                $entry = Get-SfEntry -Doc $doc -Key $script:agent
                $entry.runsOn = $RunsOn; $entry.canDo = @('risky-path'); $entry.proof = 'proven'
                $read = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
                if ($read.Result -ne 'ok') { throw "The test registry is not accepted: $($read.Reason)" }
                $read.Registry
            }
            # A settings object whose places allow every builder place, so the
            # setting complexity never keeps a builder off here.
            $everywhere = (Get-Content -Raw (Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json')) | ConvertFrom-Json -AsHashtable
            $everywhere['complexity'] = @{ simple = @{ runsOn = @('pc', 'github-hosted-runner', 'anthropic-cloud') }; complex = @{ runsOn = @('pc', 'github-hosted-runner', 'anthropic-cloud') } }
            $script:everywhere = Read-SfTargetSettings -Json ($everywhere | ConvertTo-Json -Depth 10)
            function Select-SfTypeEverywhere {
                param($Registry, [hashtable]$Job)
                InModuleScope SoftwareFactory -Parameters @{ reg = $Registry; jb = $Job; set = $script:everywhere } {
                    param($reg, $jb, $set) Select-SfWorkType -Registry $reg -Job $jb -Settings $set -Running @{}
                }
            }
        }

        It 'Get-SfRiskyJobPlace gives exactly the places of the fixture, in order' {
            $places = InModuleScope SoftwareFactory { Get-SfRiskyJobPlace }
            @($places) | Should -BeExactly @($script:riskyFixture['places'])
            @($places) | Should -BeExactly @('pc', 'anthropic-cloud')
        }

        It 'the fixture names each place of the work-types schema' {
            $script:runsOnEnum.Count | Should -Be 6 -Because 'the test must read the places of the schema'
            foreach ($place in $script:runsOnEnum) {
                @($script:riskyFixture['cases'] | Where-Object { $_['runsOn'] -ceq $place }).Count | Should -Be 1 -Because "the fixture holds $place"
            }
        }

        It 'a builder at <runsOn> that lists risky-path gets a risky job: <risky>' -ForEach @(
            ([System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '..' 'fixtures' 'risky-job-places.json')) | ConvertFrom-Json -AsHashtable)['cases'] | Where-Object { $_['runsOn'] -cmatch '^[a-z-]+$' }
        ) {
            $reg = New-SfRiskyAgentRegistry -RunsOn $runsOn
            $r = Select-SfTypeEverywhere $reg (New-SfJob -Complexity 'simple' -Risky $true)
            if ($risky) {
                $r.Result | Should -Be 'chosen'
                $r.WorkType | Should -Be $script:agent
            }
            else {
                $r.Result | Should -Be 'waits'
                $r.WorkType | Should -BeNullOrEmpty
                $r.NeedsOwner | Should -BeTrue
                $r.Reason | Should -BeExactly 'The job waits for the owner. A risky job runs only on the owner''s PC or in Anthropic''s cloud. No work type there can take it.'
            }
        }

        It 'the fixture cases run: six places, two of them risky' {
            $cases = @($script:riskyFixture['cases'] | Where-Object { $_['runsOn'] -cmatch '^[a-z-]+$' })
            $cases.Count | Should -Be 6
            @($cases | Where-Object { $_['risky'] }).Count | Should -Be 2
        }

        It 'the place alone keeps the job off: the same agent at Anthropic''s cloud takes it, and at a GitHub-hosted runner it takes a job that is not risky' {
            (Select-SfTypeEverywhere (New-SfRiskyAgentRegistry -RunsOn 'anthropic-cloud') (New-SfJob -Complexity 'simple' -Risky $true)).WorkType | Should -Be $script:agent
            (Select-SfTypeEverywhere (New-SfRiskyAgentRegistry -RunsOn 'github-hosted-runner') (New-SfJob -Complexity 'simple')).WorkType | Should -Be $script:agent
            (Select-SfTypeEverywhere (New-SfRiskyAgentRegistry -RunsOn 'github-hosted-runner') (New-SfJob -Complexity 'complex')).WorkType | Should -Be $script:agent
        }

        It 'a GitHub-hosted runner builder that lists risky-path, first in the routing order: a risky <Complexity> job goes to the PC builder that is on' -ForEach @(@{ Complexity = 'simple' }, @{ Complexity = 'complex' }) {
            $reg = New-SfRiskyAgentRegistry -RunsOn 'github-hosted-runner' -WithPc
            [long](Get-SfEntry $reg $script:agent).order | Should -BeLessThan ([long](Get-SfEntry $reg $script:pcClaude).order)
            $r = Select-SfTypeEverywhere $reg (New-SfJob -Complexity $Complexity -Risky $true)
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:pcClaude
        }

        It 'with the default settings, a risky <Complexity> job goes to the Claude cloud builder, first in the routing order, when the owner accepts it' -ForEach @(@{ Complexity = 'simple' }, @{ Complexity = 'complex' }) {
            $reg = New-SfRegistry @{ $script:cloud = $script:accept }
            @((Get-SfEntry $reg $script:cloud).canDo) | Should -Contain 'risky-path'
            $r = Select-SfType $reg (New-SfJob -Complexity $Complexity -Risky $true)
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:cloud
        }

        It 'a risky job goes to a PC builder while the Claude cloud builder is not usable' {
            $r = Select-SfType (New-SfRegistry) (New-SfJob -Complexity 'simple' -Risky $true)
            $r.WorkType | Should -Be $script:pcClaude
        }

        It 'the catalogue and both samples give risky-path to each builder in Anthropic''s cloud or on the PC, and to no builder anywhere else' {
            $files = @('schemas/samples/work-types.json', 'schemas/samples/work-types.copilot-only.json', 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json')
            $seen = 0
            foreach ($file in $files) {
                $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $file)) | ConvertFrom-Json -AsHashtable
                foreach ($entry in @($doc.workTypes | Where-Object { @($_.roles) -contains 'builder' })) {
                    $seen++
                    $want = @('pc', 'anthropic-cloud') -ccontains $entry.runsOn
                    (@($entry.canDo) -ccontains 'risky-path') | Should -Be $want -Because "$file, $($entry.key)"
                }
            }
            $seen | Should -Be 12 -Because 'four builders in each of three files'
        }
    }

    Context 'a type that is off or not proven' {

        It 'a type that is off never gets a new job' {
            $reg = New-SfRegistry @{ $script:agent = @{ on = $false } }
            foreach ($job in @((New-SfJob -Complexity 'simple'), (New-SfJob -Complexity 'complex'), (New-SfJob -Risky $true))) {
                (Select-SfType $reg $job).WorkType | Should -Not -Be $script:agent
            }
        }

        It 'a type that is on but not proven is skipped' {
            # The sample: the cloud builder is on and "to prove".
            $reg = New-SfRegistry @{ $script:agent = @{ on = $false } }
            (Get-SfEntry $reg $script:cloud).on | Should -BeTrue
            (Get-SfEntry $reg $script:cloud).proof | Should -Be 'to-prove'
            (Select-SfType $reg (New-SfJob -Complexity 'simple')).WorkType | Should -Be $script:pcClaude
        }

        It 'a type the owner set on knowingly, though not proven, is used' {
            $reg = New-SfRegistry @{ $script:agent = @{ on = $false }; $script:cloud = $script:accept }
            (Select-SfType $reg (New-SfJob -Complexity 'simple')).WorkType | Should -Be $script:cloud
        }

        It 'the owner''s knowing choice does not switch on a type that is off' {
            $reg = New-SfRegistry @{ $script:agent = @{ on = $false }; $script:cloud = @{ on = $false; ownerAcceptsUnproven = $true } }
            (Select-SfType $reg (New-SfJob -Complexity 'simple')).WorkType | Should -Be $script:pcClaude
        }

        It 'a non-builder entry never takes a build job' {
            # A reviewer entry that could match nothing it was not built for.
            $reg = New-SfRegistry
            $r = Select-SfType $reg (New-SfJob -Complexity 'simple')
            (Get-SfEntry $reg $r.WorkType).roles | Should -Contain 'builder'
        }
    }

    Context 'builder limits (the shared PC limit of 4)' {

        It 'with 3 PC builders at work, the next PC job starts' {
            $reg = New-SfRegistry @{ $script:pcCopilot = $script:accept }
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex') @{ $script:pcClaude = 2; $script:pcCopilot = 1 }
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:pcClaude
        }

        It 'with 4 PC builders at work across both PC types, the next PC job waits and says the limit' {
            $reg = New-SfRegistry @{ $script:pcCopilot = $script:accept }
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex') @{ $script:pcClaude = 3; $script:pcCopilot = 1 }
            $r.Result | Should -Be 'waits'
            $r.WorkType | Should -BeNullOrEmpty
            $r.NeedsOwner | Should -BeFalse
            $r.Reason | Should -BeLike '*The limit is 4, and 4 run.*'
        }

        It 'the jobs of a PC type that is off still count against the shared limit' {
            $reg = New-SfRegistry @{ $script:pcCopilot = @{ on = $false } }
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex') @{ $script:pcClaude = 2; $script:pcCopilot = 2 }
            $r.Result | Should -Be 'waits'
            $r.Reason | Should -BeLike '*The limit is 4, and 4 run.*'
        }

        It 'more running jobs than the limit (from before a change) also waits, never starts a fifth' {
            $reg = New-SfRegistry
            (Select-SfType $reg (New-SfJob -Complexity 'complex') @{ $script:pcClaude = 5 }).Result | Should -Be 'waits'
        }

        It 'a job at the limit waits for its chosen type; it does not move to a later type' {
            # The Claude PC builder is first and full; the Copilot CLI PC builder
            # has its own limit here, with room. The job still waits.
            $reg = New-SfRegistry @{
                $script:pcClaude  = @{ limit = @{ scope = 'type'; max = 1; reason = 'One at a time for this test.' } }
                $script:pcCopilot = @{ ownerAcceptsUnproven = $true; limit = @{ scope = 'type'; max = 2; reason = 'Two at a time for this test.' } }
            }
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex') @{ $script:pcClaude = 1 }
            $r.Result | Should -Be 'waits'
            $r.Reason | Should -BeLike '*Claude Code builder on the PC*The limit is 1, and 1 run.*'
        }

        It 'a limit of one type counts only that type' {
            $reg = New-SfRegistry @{ $script:pcClaude = @{ limit = @{ scope = 'type'; max = 2; reason = 'Two at a time for this test.' } } }
            (Select-SfType $reg (New-SfJob -Complexity 'complex') @{ $script:pcClaude = 1; $script:pcCopilot = 5 }).Result | Should -Be 'chosen'
            (Select-SfType $reg (New-SfJob -Complexity 'complex') @{ $script:pcClaude = 2 }).Result | Should -Be 'waits'
        }

        It 'a shared limit counts only the entries of its own group' {
            # A second shared group, full, beside the PC group with room.
            $reg = New-SfRegistry @{
                $script:agent = @{ limit = @{ scope = 'shared'; group = 'cloud'; max = 1; reason = 'One cloud job at a time for this test.' } }
                $script:cloud = @{ ownerAcceptsUnproven = $true; limit = @{ scope = 'shared'; group = 'cloud'; max = 1; reason = 'One cloud job at a time for this test.' } }
            }
            # SF-ROUTE-BUILDER-HOST-1: a complex job may go to the Claude cloud
            # builder now, so the PC job here needs a tool only the PC has.
            $r = Select-SfType $reg (New-SfJob -Complexity 'complex' -PcTool $true) @{ $script:pcClaude = 3; $script:agent = 1 }
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:pcClaude
            $s = Select-SfType $reg (New-SfJob -Complexity 'simple') @{ $script:pcClaude = 0; $script:cloud = 1 }
            $s.Result | Should -Be 'waits'
            $s.Reason | Should -BeLike '*GitHub Copilot cloud agent*The limit is 1, and 1 run.*'
        }

        It 'the PC limit does not hold back a job for the Copilot coding agent' {
            $reg = New-SfRegistry
            $r = Select-SfType $reg (New-SfJob -Complexity 'simple') @{ $script:pcClaude = 4; $script:agent = 9 }
            $r.Result | Should -Be 'chosen'
            $r.WorkType | Should -Be $script:agent
        }
    }

    Context 'unknown is its own answer' {

        It 'gives not-known for <What>' -ForEach @(
            @{ What = 'a job with no complexity'; Job = @{ scope = 'one-job'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Running = @{}; Want = '*complexity*' }
            @{ What = 'a job with an unknown complexity'; Job = @{ scope = 'one-job'; complexity = 'XL'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Running = @{}; Want = '*complexity*' }
            @{ What = 'a job with no scope'; Job = @{ complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Running = @{}; Want = '*scope*' }
            @{ What = 'a job with no risk answer'; Job = @{ scope = 'one-job'; complexity = 'simple'; needsPcTool = $false; needsLocalSuite = $false }; Running = @{}; Want = '*risky*' }
            @{ What = 'a job with no PC tool answer'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsLocalSuite = $false }; Running = @{}; Want = '*tool that only the PC has*' }
            @{ What = 'a job with no local suite answer'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsPcTool = $false }; Running = @{}; Want = '*local suite*' }
            @{ What = 'a risk answer that is text'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = 'no'; needsPcTool = $false; needsLocalSuite = $false }; Running = @{}; Want = '*risky*' }
            @{ What = 'a running count that could not be read'; Job = @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Running = @{ 'claude-code-pc-builder' = $null }; Want = '*could not read how many jobs run*' }
            @{ What = 'running jobs of a type the registry does not hold'; Job = @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Running = @{ 'old-builder' = 1 }; Want = '*not a builder in the registry*' }
        ) {
            $r = Select-SfType (New-SfRegistry) $Job $Running
            $r.Result | Should -Be 'not-known'
            $r.WorkType | Should -BeNullOrEmpty
            $r.NeedsOwner | Should -BeTrue
            $r.Reason | Should -BeLike 'Not known:*'
            $r.Reason | Should -BeLike $Want
        }

        It 'no running count at all means none run (a type with no jobs has no entry)' {
            (Select-SfType (New-SfRegistry) (New-SfJob -Complexity 'complex') @{}).Result | Should -Be 'chosen'
        }
    }

    It 'a reason names work types by name, never by key' {
        $reg = New-SfRegistry @{ $script:pcClaude = @{ on = $false } }
        foreach ($job in @((New-SfJob -Complexity 'simple'), (New-SfJob -Complexity 'complex'))) {
            $r = Select-SfType $reg $job
            foreach ($entry in $reg.workTypes) { $r.Reason | Should -Not -BeLike "*$($entry.key)*" }
        }
    }
}

Describe 'work-type registry: a type turned off' {

    It 'its running jobs are not stopped: they are reported to finish' {
        $before = New-SfRegistry @{ $script:cloud = $script:accept }
        $after = New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true; on = $false } }
        $changes = @(Compare-SfRegistries $before $after @{ $script:cloud = 2; $script:agent = 1 })
        $changes.Count | Should -Be 1
        $changes[0].WorkType | Should -Be $script:cloud
        $changes[0].Running | Should -Be 2
        $changes[0].Stop | Should -BeFalse
        $changes[0].Reason | Should -BeLike 'The Claude cloud builder is off. It gets no new job. The 2 jobs that run on it finish.'
    }

    It 'a type taken out of the registry: its running jobs finish too' {
        $before = New-SfRegistry @{ $script:cloud = $script:accept }
        $doc = Get-SfSampleDoc
        $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -ne $script:cloud })
        $after = (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Registry
        $c = @(Compare-SfRegistries $before $after @{ $script:cloud = 1 })
        $c.Count | Should -Be 1
        $c[0].Stop | Should -BeFalse
        $c[0].Reason | Should -BeLike 'The Claude cloud builder is no longer in the registry. It gets no new job. The 1 job that runs on it finishes.'
    }

    It 'a running count that could not be read is said as not known, never as none' {
        $before = New-SfRegistry
        $after = New-SfRegistry @{ $script:agent = @{ on = $false } }
        $c = @(Compare-SfRegistries $before $after @{ $script:agent = $null })
        $c[0].Running | Should -BeNullOrEmpty
        $c[0].Reason | Should -BeLike '*How many run is not known.'
    }

    It 'a type that was on and stays on is not reported, and one turned on is not reported' {
        $before = New-SfRegistry @{ $script:agent = @{ on = $false } }
        $after = New-SfRegistry
        @(Compare-SfRegistries $before $after @{ $script:agent = 1 }).Count | Should -Be 0
    }

    It 'a type turned off with no running jobs says so' {
        $before = New-SfRegistry
        $after = New-SfRegistry @{ $script:agent = @{ on = $false } }
        $c = @(Compare-SfRegistries $before $after @{})
        $c[0].Running | Should -Be 0
        $c[0].Reason | Should -BeLike '*No job runs on it.'
    }

    It 'after the change, routing gives the turned-off type no new job while its jobs still run' {
        $after = New-SfRegistry @{ $script:agent = @{ on = $false } }
        $r = Select-SfType $after (New-SfJob -Complexity 'simple') @{ $script:agent = 3 }
        $r.WorkType | Should -Not -Be $script:agent
        $r.Result | Should -Be 'chosen'
    }
}

Describe 'work-type registry: every role has a choice (the bootstrap check, design section 13)' {

    It 'the sample has a choice that is on for every role' {
        $r = Test-SfRoles (New-SfRegistry)
        $r.Complete | Should -BeTrue
        @($r.MissingRoles).Count | Should -Be 0
    }

    It 'names the missing role <Role> and the tools that can fill it, when every choice for it is off' -ForEach @(
        @{ Role = 'coordinator'; Off = @('routines-coordinator', 'azure-functions-coordinator'); Words = 'the coordinator'; Names = @('Claude Code cloud scheduled tasks', 'Azure Functions app') }
        @{ Role = 'builder'; Off = @('claude-code-pc-builder', 'copilot-cli-pc-builder', 'copilot-coding-agent', 'claude-cloud-builder'); Words = 'a builder'; Names = @('GitHub Copilot cloud agent') }
        @{ Role = 'reviewer'; Off = @('claude-reviewer', 'copilot-code-review', 'copilot-cli-reviewer'); Words = 'a reviewer'; Names = @('Copilot code review') }
        @{ Role = 'release-security-scan'; Off = @('claude-security-release-scan', 'code-scanning-release-scan'); Words = 'the release security scan'; Names = @('code scanning') }
    ) {
        $changes = @{}
        foreach ($k in $Off) { $changes[$k] = @{ on = $false } }
        $r = Test-SfRoles (New-SfRegistry $changes)
        $r.Complete | Should -BeFalse
        @($r.MissingRoles) | Should -Be @($Role)
        $r.Reasons -join ' ' | Should -BeLike "*No choice is on for $Words.*"
        foreach ($n in $Names) { $r.Reasons -join ' ' | Should -BeLike "*$n*" }
    }

    It 'a role whose only choice that is on is not proven is missing' {
        $r = Test-SfRoles (New-SfRegistry @{ 'claude-reviewer' = @{ on = $false }; 'copilot-cli-reviewer' = @{ on = $true } })
        @($r.MissingRoles) | Should -Be @('reviewer')
    }

    It 'a role filled only by a choice the owner set on knowingly is complete, and the check says it is unproven' {
        $r = Test-SfRoles (New-SfRegistry @{ 'claude-reviewer' = @{ on = $false }; 'copilot-cli-reviewer' = @{ on = $true; ownerAcceptsUnproven = $true } })
        $r.Complete | Should -BeTrue
        # The sample's coordinator and decider are "to prove" choices the owner
        # accepts; the reviewer joins them only after the change.
        @((Test-SfRoles (New-SfRegistry)).UnprovenRoles) | Should -Be @('coordinator', 'decider')
        @($r.UnprovenRoles) | Should -Be @('coordinator', 'decider', 'reviewer')
        $r.Reasons -join ' ' | Should -BeLike '*a reviewer*not proven*'
    }

    It 'a missing <Role> does not stop the bootstrap: jobs that need it wait for the owner' -ForEach @(
        @{ Role = 'security-reviewer'; Off = @('claude-security-reviewer', 'copilot-cli-security-reviewer'); Words = 'the security reviewer' }
        @{ Role = 'layer-2-scan'; Off = @('claude-security-layer-2-scan'); Words = 'the layer-2 scan' }
        # Changed on purpose by SF-WORKTYPE-STARTER-SET-1: the decider waits.
        # Its one choice that counts, the decider workflow, is not proven, and
        # each job with a missing job fact already waited for the owner.
        @{ Role = 'decider'; Off = @('routine-decider', 'claude-api-decider', 'copilot-cli-decider'); Words = 'the decider' }
    ) {
        $changes = @{}
        foreach ($k in $Off) { $changes[$k] = @{ on = $false } }
        $r = Test-SfRoles (New-SfRegistry $changes)
        $r.Complete | Should -BeTrue
        @($r.MissingRoles).Count | Should -Be 0
        @($r.WaitingRoles) | Should -Be @($Role)
        $r.Reasons -join ' ' | Should -BeLike "*No choice is on for $Words. Each job that needs it waits for the owner.*"
    }

    It 'the second sample (only GitHub Copilot) names every role it has no proven choice for' {
        $reg = (Read-SfRegistryText $script:copilotOnlyText).Registry
        $r = Test-SfRoles $reg
        $r.Complete | Should -BeFalse
        # SF-WORKTYPE-STARTER-SET-1: the decider waits, and does not stop the bootstrap.
        @($r.MissingRoles | Sort-Object) | Should -Be @('coordinator', 'release-security-scan', 'reviewer')
        @($r.WaitingRoles | Sort-Object) | Should -Be @('decider', 'layer-2-scan', 'security-reviewer')
    }
}

Describe 'work-type registry: only a registry the reader accepted is read' {

    It 'routing gives not-known, never "no work type can take it", for <What>' -ForEach @(
        @{ What = 'an empty hashtable'; Make = { @{} } }
        @{ What = 'a hand-built registry with no entries'; Make = { @{ schemaVersion = 1; workTypes = @() } } }
        @{ What = 'a copy of a registry the reader accepted'; Make = { (New-SfRegistry).Clone() } }
    ) {
        $r = Select-SfType (& $Make) (New-SfJob -Complexity 'complex')
        $r.Result | Should -Be 'not-known'
        $r.WorkType | Should -BeNullOrEmpty
        $r.NeedsOwner | Should -BeTrue
        $r.Reason | Should -BeLike 'Not known: the work-type registry did not come through its reader.*'
    }

    It 'the role check refuses to answer for a registry that did not come through the reader' {
        { Test-SfRoles @{ schemaVersion = 1; workTypes = @() } } | Should -Throw '*did not come through its reader*'
    }

    It 'the comparison refuses a registry that did not come through the reader, before or after' {
        $good = New-SfRegistry
        { Compare-SfRegistries @{ workTypes = @() } $good @{} } | Should -Throw '*did not come through its reader*'
        { Compare-SfRegistries $good @{ workTypes = @() } @{} } | Should -Throw '*did not come through its reader*'
    }

    It 'a registry the reader accepted is read' {
        (Select-SfType (New-SfRegistry) (New-SfJob -Complexity 'complex')).Result | Should -Be 'chosen'
    }
}
