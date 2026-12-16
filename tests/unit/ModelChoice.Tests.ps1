#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MODEL-CHOICE-1 (design section 7, The model and the effort of a work
# type): the model and the effort that the owner chose for a work type reach
# its tool, and are checked before use.
#
# - the registry (schema work-types v4) holds modelId and effort;
# - the start record names the model and the effort asked for;
# - the input of a worker script (schema worker-script-input v2) holds them;
# - the PC command passes --model and --effort (Claude Code) or --model and
#   --reasoning-effort (Copilot CLI); the Copilot cloud agent gets
#   agent_assignment.model in its assignment call;
# - the model list of a tool (schema model-list v1) is read from Copilot
#   CLI's ACP mode, and a chosen model is checked against it;
# - one small test request for each chosen model is built and read here,
#   and never sent: a test never calls Claude or GitHub.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:listSampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/model-list.json'))
    $script:commitA = 'a' * 40
    $script:commitD = 'd' * 40

    function Read-SfRegistryText { param([string]$Json) InModuleScope SoftwareFactory -Parameters @{ j = $Json } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j } }
    function Get-SfEntry {
        param($Doc, [string]$Key)
        $found = @($Doc.workTypes | Where-Object { $_.key -eq $Key })
        if ($found.Count -ne 1) { throw "The test data has no single entry '$Key'." }
        $found[0]
    }
    function New-SfTestRecord {
        param([string]$Kind = 'builder', [string]$Model, [string]$Effort, [string]$RulesCommit = '', [string]$WorkType = 'claude-code-pc-builder')
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; m = $Model; e = $Effort; u = $RulesCommit; w = $WorkType } {
            param($k, $m, $e, $u, $w)
            New-SfWorkerStartRecord -Issue 7 -Item 'SB-EXAMPLE-1' -Kind $k -Round 1 -StartCommit '' -WorkType $w -StartScript ".factory/work-types/$w/start.ps1" -RulesCommit $u -Model $m -Effort $e
        }
    }
    function Read-SfTestRecord { param([string]$Body) InModuleScope SoftwareFactory -Parameters @{ b = $Body } { param($b) ConvertFrom-SfWorkerStartRecord -Body $b } }
    function New-SfTestInputFor {
        param([System.Collections.IDictionary]$Record, [string]$Script = 'start')
        InModuleScope SoftwareFactory -Parameters @{ r = $Record; s = $Script } { param($r, $s) New-SfWorkerScriptInput -ScriptName $s -Repository 'contoso/target' -Job 7 -StartRecord $r }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the registry holds the model id and the effort (work-types v4)' {
    It 'reads the sample as version 4, and the sample asks the Copilot CLI builder for a model and an effort' {
        $r = Read-SfRegistryText $script:sampleText
        $r.Result | Should -BeExactly 'ok'
        $r.Registry.schemaVersion | Should -Be 4
        $e = Get-SfEntry $r.Registry 'copilot-cli-pc-builder'
        $ask = InModuleScope SoftwareFactory -Parameters @{ e = $e } { param($e) Get-SfWorkTypeModelAsk -Entry $e }
        $ask['model'] | Should -BeExactly 'gpt-6.1-sol'
        $ask['effort'] | Should -BeExactly 'high'
    }

    It 'an entry with neither field asks for nothing: the tool uses its own model' {
        $r = Read-SfRegistryText $script:sampleText
        $ask = InModuleScope SoftwareFactory -Parameters @{ e = (Get-SfEntry $r.Registry 'claude-reviewer') } { param($e) Get-SfWorkTypeModelAsk -Entry $e }
        $ask['model'] | Should -BeNullOrEmpty
        $ask['effort'] | Should -BeNullOrEmpty
        @($ask.Keys) | Should -Be @('model', 'effort')
    }

    It 'reads a version <Version> registry as version 4, with no model id and no effort' -ForEach @(@{ Version = 3 }, @{ Version = 2 }) {
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] = $Version
        foreach ($entry in @($doc.workTypes)) { $entry.Remove('modelId'); $entry.Remove('effort') }
        $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $r.Result | Should -BeExactly 'ok'
        $r.Registry.schemaVersion | Should -Be 4
        @($r.Registry.workTypes | Where-Object { $_.Contains('modelId') -or $_.Contains('effort') }).Count | Should -Be 0
    }

    It 'gives Not known for a version 3 registry with the field <Field> of version 4' -ForEach @(@{ Field = 'modelId' }, @{ Field = 'effort' }) {
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] = 3
        foreach ($entry in @($doc.workTypes)) { $entry.Remove('modelId'); $entry.Remove('effort') }
        (Get-SfEntry $doc 'copilot-cli-pc-builder')[$Field] = $(if ($Field -eq 'modelId') { 'gpt-6.1-sol' } else { 'high' })
        $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $r.Result | Should -BeExactly 'not-known'
        $r.Reason | Should -BeExactly "Not known: the work-type registry has schema version 3, and copilot-cli-pc-builder has the field '$Field' of version 4."
    }

    It 'gives Not known for <What>' -ForEach @(
        @{ What = 'a model id with a capital letter'; Key = 'copilot-cli-pc-builder'; Field = 'modelId'; Value = 'GPT-6.1-sol' }
        @{ What = 'a model id with a space'; Key = 'copilot-cli-pc-builder'; Field = 'modelId'; Value = 'gpt 6' }
        @{ What = 'an empty model id'; Key = 'copilot-cli-pc-builder'; Field = 'modelId'; Value = '' }
        @{ What = 'an effort the tools do not name'; Key = 'copilot-cli-pc-builder'; Field = 'effort'; Value = 'extreme' }
        @{ What = 'a model id on a Claude cloud scheduled task, whose model is set on the web'; Key = 'claude-cloud-builder'; Field = 'modelId'; Value = 'claude-opus-5-5' }
        @{ What = 'an effort on a Claude cloud scheduled task'; Key = 'claude-cloud-builder'; Field = 'effort'; Value = 'high' }
    ) {
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        (Get-SfEntry $doc $Key)[$Field] = $Value
        $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $r.Result | Should -BeExactly 'not-known'
        $r.Reason | Should -BeLike '*does not match the work-types schema*'
    }

    It 'the model family comes from the model id when the entry has one, not from the name the owner reads' {
        $r = Read-SfRegistryText $script:sampleText
        $e = (Get-SfEntry $r.Registry 'copilot-cli-pc-builder').Clone()
        $e['model'] = 'Claude Opus 5.5'
        InModuleScope SoftwareFactory -Parameters @{ e = $e } { param($e) Get-SfWorkTypeModelFamily -Entry $e } | Should -BeExactly 'GPT'
        $e.Remove('modelId')
        InModuleScope SoftwareFactory -Parameters @{ e = $e } { param($e) Get-SfWorkTypeModelFamily -Entry $e } | Should -BeExactly 'Claude'
    }
}

Describe 'the start record names the model and the effort asked for' {
    It 'a record with a model and an effort gives both back' {
        $body = New-SfTestRecord -Model 'gpt-6.1-sol' -Effort 'high'
        $body | Should -Match '(?m)^Model: gpt-6\.1-sol$'
        $body | Should -Match '(?m)^Effort: high$'
        $rec = Read-SfTestRecord $body
        $rec['model'] | Should -BeExactly 'gpt-6.1-sol'
        $rec['effort'] | Should -BeExactly 'high'
        $rec['modelKnown'] | Should -BeTrue
    }

    It 'a record with neither says the tool chooses, and gives both back as none' {
        $body = New-SfTestRecord
        $body | Should -Match '(?m)^Model: the tool''s own default\. The factory asks for no model\.$'
        $body | Should -Match '(?m)^Effort: the tool''s own default\.$'
        $rec = Read-SfTestRecord $body
        $rec['model'] | Should -BeNullOrEmpty
        $rec['effort'] | Should -BeNullOrEmpty
        $rec['modelKnown'] | Should -BeTrue
    }

    It 'a record made before the lines (no Model line and no Effort line) asks for nothing, and is known' {
        $body = (New-SfTestRecord) -replace '(?m)^(Model|Effort): .*\n', ''
        $body | Should -Not -Match '(?m)^Model:'
        $rec = Read-SfTestRecord $body
        $rec['model'] | Should -BeNullOrEmpty
        $rec['modelKnown'] | Should -BeTrue
    }

    It 'a record whose model lines cannot be read is Not known, never "no model": <What>' -ForEach @(
        @{ What = 'two Model lines'; Edit = { param($b) $b + "Model: gpt-6-luna`n" } }
        @{ What = 'two Effort lines'; Edit = { param($b) $b + "Effort: low`n" } }
        @{ What = 'a Model line that is not an id'; Edit = { param($b) $b -replace '(?m)^Model: gpt-6\.1-sol$', 'Model: GPT 6.1 Sol' } }
        @{ What = 'an Effort line that is not a level'; Edit = { param($b) $b -replace '(?m)^Effort: high$', 'Effort: very high' } }
    ) {
        $body = & $Edit (New-SfTestRecord -Model 'gpt-6.1-sol' -Effort 'high')
        $rec = Read-SfTestRecord $body
        $rec | Should -Not -BeNullOrEmpty
        $rec['modelKnown'] | Should -BeFalse
        $rec['model'] | Should -BeNullOrEmpty
        $rec['effort'] | Should -BeNullOrEmpty
    }

    It 'the writer refuses a model that is not an id, and an effort the tools do not name' {
        { New-SfTestRecord -Model 'GPT 6' } | Should -Throw
        { New-SfTestRecord -Effort 'extreme' } | Should -Throw
    }

    It 'the workers of a job carry the model and the effort of their start record' {
        $body = New-SfTestRecord -Model 'gpt-6.1-sol' -Effort 'high'
        $read = InModuleScope SoftwareFactory -Parameters @{ b = $body } {
            param($b)
            $src = @(@{ kind = 'coordinator'; login = 'contoso-coordinator' })
            Get-SfJobWorkers -Comments @(@{ id = 11; body = $b; user = @{ login = 'contoso-coordinator' }; created_at = 'x'; updated_at = 'x' }) -CoordinatorSources $src -TrustedSources $src -Owners @()
        }
        $read.Known | Should -BeTrue
        @($read.Workers).Count | Should -Be 1
        $read.Workers[0]['model'] | Should -BeExactly 'gpt-6.1-sol'
        $read.Workers[0]['effort'] | Should -BeExactly 'high'
        $read.Workers[0]['modelKnown'] | Should -BeTrue
    }
}

Describe 'the input of a worker script holds the model and the effort (worker-script-input v2)' {
    It 'a start record with a model gives a version 2 input that holds it, and the schema accepts it' {
        $json = New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Model 'gpt-6.1-sol' -Effort 'high'))
        $doc = $json | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] | Should -Be 2
        $doc['model'] | Should -BeExactly 'gpt-6.1-sol'
        $doc['effort'] | Should -BeExactly 'high'
    }

    It 'a start record with only an effort also gives version 2, with model null' {
        $doc = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Effort 'low'))) | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] | Should -Be 2
        $doc.Contains('model') | Should -BeTrue
        $doc['model'] | Should -BeNullOrEmpty
        $doc['effort'] | Should -BeExactly 'low'
    }

    It 'a start record with neither gives version 1, with no model field: the start scripts of a target that read only version 1 still run' {
        $doc = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord))) | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] | Should -Be 1
        $doc.Contains('model') | Should -BeFalse
        $doc.Contains('effort') | Should -BeFalse
    }

    It 'a start record whose model lines cannot be read gives no input: Not known' {
        $rec = Read-SfTestRecord ((New-SfTestRecord -Model 'gpt-6.1-sol') + "Model: gpt-6-luna`n")
        { New-SfTestInputFor -Record $rec } | Should -Throw 'Not known: the start record names its model or its effort in a form the factory cannot read. No script runs for it.'
    }

    It 'the schema refuses a version 2 input with no model field, and a version 1 input with one' {
        $schema = InModuleScope SoftwareFactory { Get-SfWorkerScriptSchemaText -Document input }
        $v2 = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Model 'gpt-6.1-sol'))) | ConvertFrom-Json -AsHashtable
        $v2.Remove('model')
        InModuleScope SoftwareFactory -Parameters @{ j = ($v2 | ConvertTo-Json); s = $schema } { param($j, $s) @(Test-SfWorkTypeDocument -Json $j -SchemaText $s).Count } | Should -BeGreaterThan 0
        $v1 = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord))) | ConvertFrom-Json -AsHashtable
        $v1['model'] = 'gpt-6.1-sol'
        $read = InModuleScope SoftwareFactory -Parameters @{ j = ($v1 | ConvertTo-Json) } { param($j) Test-SfPcWorkerScriptInput -Json $j -Script start }
        $read | Should -BeNullOrEmpty
    }

    It 'the PC scripts accept an input of version <V>, and refuse version 3' -ForEach @(@{ V = 1 }, @{ V = 2 }) {
        $rec = if ($V -eq 2) { Read-SfTestRecord (New-SfTestRecord -Model 'gpt-6.1-sol') } else { Read-SfTestRecord (New-SfTestRecord) }
        $json = New-SfTestInputFor -Record $rec
        $in = InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) Test-SfPcWorkerScriptInput -Json $j -Script start }
        $in | Should -Not -BeNullOrEmpty
        $in['schemaVersion'] | Should -Be $V
        $three = $json | ConvertFrom-Json -AsHashtable
        $three['schemaVersion'] = 3
        InModuleScope SoftwareFactory -Parameters @{ j = ($three | ConvertTo-Json) } { param($j) Test-SfPcWorkerScriptInput -Json $j -Script start } | Should -BeNullOrEmpty
    }

    It 'the result reader reads a result for a version 2 input' {
        $json = New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Model 'gpt-6.1-sol'))
        $result = [ordered]@{ schemaVersion = 1; script = 'start'; workType = 'claude-code-pc-builder'; job = 7; kind = 'builder'; round = 1; startCommit = $null; result = 'started' } | ConvertTo-Json
        $read = InModuleScope SoftwareFactory -Parameters @{ j = $result; i = $json } { param($j, $i) ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode 0 -InputJson $i }
        $read.Result | Should -BeExactly 'ok'
    }
}

Describe 'the PC command hands the model and the effort to its tool' {
    It 'Claude Code gets --model and --effort after the fixed words' {
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool claude-code -Brief 'the brief' -Model 'claude-opus-5-5' -Effort 'xhigh' }
        $c.Arguments | Should -Be @('-p', 'the brief', '--permission-mode', 'acceptEdits', '--allowedTools', 'Bash,PowerShell', '--permission-prompts', 'none', '--output-format', 'json', '--model', 'claude-opus-5-5', '--effort', 'xhigh')
    }

    It 'Copilot CLI gets --model and --reasoning-effort (copilot --help, 1.0.128)' {
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool copilot-cli -Brief 'the brief' -Model 'gpt-6.1-sol' -Effort 'high' }
        $c.Arguments | Should -Be @('-p', 'the brief', '--allow-all-tools', '--deny-tool', 'shell(curl)', '--model', 'gpt-6.1-sol', '--reasoning-effort', 'high')
    }

    It 'with no model and no effort, neither flag is there' {
        foreach ($tool in 'claude-code', 'copilot-cli') {
            $c = InModuleScope SoftwareFactory -Parameters @{ t = $tool } { param($t) Get-SfPcWorkerCommand -Tool $t -Brief 'the brief' }
            $c.Arguments | Should -Not -Contain '--model'
            $c.Arguments | Should -Not -Contain '--effort'
            $c.Arguments | Should -Not -Contain '--reasoning-effort'
        }
    }

    It 'only a model, or only an effort, gives only its own flag' {
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool claude-code -Brief 'b' -Model 'claude-opus-5-5' }
        $c.Arguments | Should -Contain '--model'
        $c.Arguments | Should -Not -Contain '--effort'
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool copilot-cli -Brief 'b' -Effort 'low' }
        $c.Arguments | Should -Not -Contain '--model'
        $c.Arguments | Should -Contain '--reasoning-effort'
    }

    It 'the command never passes --fallback-model: Claude Code would then switch the model with no record' {
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool claude-code -Brief 'b' -Model 'claude-opus-5-5' -Effort 'high' }
        $c.Arguments | Should -Not -Contain '--fallback-model'
    }

    It 'the effort levels of each tool: <Tool>' -ForEach @(
        @{ Tool = 'claude-code'; Want = @('low', 'medium', 'high', 'xhigh', 'max') }
        @{ Tool = 'copilot-cli'; Want = @('none', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max') }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ t = $Tool } { param($t) Get-SfToolEffortLevel -Tool $t } | Should -Be $Want
    }

    It 'the effort levels of the tools are all in the registry schema, and the schema has no other' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/work-types.schema.json')) | ConvertFrom-Json -AsHashtable
        $enum = @($schema['$defs']['workType']['properties']['effort']['enum'])
        $all = InModuleScope SoftwareFactory { @(Get-SfToolEffortLevel -Tool claude-code) + @(Get-SfToolEffortLevel -Tool copilot-cli) | Sort-Object -Unique }
        @($enum | Sort-Object) | Should -Be @($all)
    }
}

Describe 'the start script of a PC work type passes the model of its input' {
    BeforeEach {
        $script:folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $null = New-Item -ItemType Directory -Path (Join-Path $script:folder 'clone') -Force
        InModuleScope SoftwareFactory -Parameters @{ f = $script:folder } { param($f) Write-SfPcStartRecordFile -Folder $f -Job 7 -StartRecordId 5001 }
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { [pscustomobject]@{ Path = "C:\tools\$Name.exe"; Kind = 'program' } }
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { $script:started = $Arguments; [pscustomobject]@{ Id = 4242; StartTicks = 99 } }
        $script:started = $null
    }

    It 'a <Tool> builder starts with the model and the effort of the input' -ForEach @(
        @{ Tool = 'claude-code'; WorkType = 'claude-code-pc-builder'; Model = 'claude-opus-5-5'; Effort = 'max'; Flag = '--effort' }
        @{ Tool = 'copilot-cli'; WorkType = 'copilot-cli-pc-builder'; Model = 'gpt-6.1-sol'; Effort = 'minimal'; Flag = '--reasoning-effort' }
    ) {
        $in = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Model $Model -Effort $Effort -WorkType $WorkType))) | ConvertFrom-Json -AsHashtable
        $answer = InModuleScope SoftwareFactory -Parameters @{ i = $in; t = $Tool; w = $WorkType; f = $script:folder } {
            param($i, $t, $w, $f) Get-SfPcWorkerScriptAnswer -Script start -InputDocument $i -WorkType $w -Tool $t -AgentFile '.claude/agents/factory-builder.md' -Folder $f
        }
        $answer.Result | Should -BeExactly 'started'
        $i = [array]::IndexOf([string[]]$script:started, '--model')
        $i | Should -BeGreaterThan 0
        $script:started[$i + 1] | Should -BeExactly $Model
        $j = [array]::IndexOf([string[]]$script:started, $Flag)
        $script:started[$j + 1] | Should -BeExactly $Effort
    }

    It 'a Claude Code builder refuses an effort that Claude Code does not take, and starts nothing' {
        $in = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Effort 'minimal'))) | ConvertFrom-Json -AsHashtable
        $answer = InModuleScope SoftwareFactory -Parameters @{ i = $in; f = $script:folder } {
            param($i, $f) Get-SfPcWorkerScriptAnswer -Script start -InputDocument $i -WorkType 'claude-code-pc-builder' -Tool claude-code -AgentFile '.claude/agents/factory-builder.md' -Folder $f
        }
        $answer.Result | Should -BeExactly 'refused'
        $answer.Reason | Should -BeExactly 'Claude Code takes the effort low, medium, high, xhigh or max, and the work type asks for minimal. The script started no worker.'
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'a version 1 input starts the tool with no model flag' {
        $in = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord))) | ConvertFrom-Json -AsHashtable
        $null = InModuleScope SoftwareFactory -Parameters @{ i = $in; f = $script:folder } {
            param($i, $f) Get-SfPcWorkerScriptAnswer -Script start -InputDocument $i -WorkType 'claude-code-pc-builder' -Tool claude-code -AgentFile '.claude/agents/factory-builder.md' -Folder $f
        }
        $script:started | Should -Not -BeNullOrEmpty
        $script:started | Should -Not -Contain '--model'
        $script:started | Should -Not -Contain '--effort'
    }
}

Describe 'the Copilot cloud agent gets the model in its assignment call' {
    It 'the call carries agent_assignment.model when a model is asked for' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubCall { [pscustomobject]@{ Ok = $true; Status = 201; Text = '{}' } }
            $null = Add-SfCopilotAgentAssignee -Repository 'contoso/target' -Issue 7 -Model 'gemini-4-carbon'
            Should -Invoke Invoke-SfGitHubCall -Times 1 -Exactly -ParameterFilter {
                $Method -ceq 'POST' -and $Path -ceq 'repos/contoso/target/issues/7/assignees' -and
                (ConvertTo-Json -InputObject $Body -Compress -Depth 5) -ceq '{"assignees":["copilot-swe-agent[bot]"],"agent_assignment":{"model":"gemini-4-carbon"}}'
            }
        }
    }

    It 'the call has no agent_assignment when no model is asked for' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubCall { [pscustomobject]@{ Ok = $true; Status = 201; Text = '{}' } }
            $null = Add-SfCopilotAgentAssignee -Repository 'contoso/target' -Issue 7
            Should -Invoke Invoke-SfGitHubCall -Times 1 -Exactly -ParameterFilter { (ConvertTo-Json -InputObject $Body -Compress -Depth 5) -ceq '{"assignees":["copilot-swe-agent[bot]"]}' }
        }
    }

    It 'the call refuses a model that is not an id' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubCall { throw 'no call' }
            { Add-SfCopilotAgentAssignee -Repository 'contoso/target' -Issue 7 -Model 'Gemini 4 Carbon' } | Should -Throw
            Should -Invoke Invoke-SfGitHubCall -Times 0 -Exactly
        }
    }

    It 'the start script passes the model of its input to the call' {
        $in = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Model 'gemini-4-carbon' -WorkType 'copilot-coding-agent'))) | ConvertFrom-Json -AsHashtable
        InModuleScope SoftwareFactory -Parameters @{ i = $in } {
            param($i)
            Mock Read-SfCoordinatorIssue { @{ number = 7; assignees = @() } }
            Mock Add-SfCopilotAgentAssignee { [pscustomobject]@{ Ok = $true; Status = 201; Text = '{"assignees":[{"login":"Copilot"}]}' } }
            $a = Get-SfCopilotAgentScriptAnswer -Script start -InputDocument $i -WorkType 'copilot-coding-agent'
            $a.Result | Should -BeExactly 'started'
            Should -Invoke Add-SfCopilotAgentAssignee -Times 1 -Exactly -ParameterFilter { $Model -ceq 'gemini-4-carbon' }
        }
    }

    It 'the start script refuses an effort: the assignment call has no effort field that the factory measured' {
        $in = (New-SfTestInputFor -Record (Read-SfTestRecord (New-SfTestRecord -Model 'gemini-4-carbon' -Effort 'high' -WorkType 'copilot-coding-agent'))) | ConvertFrom-Json -AsHashtable
        InModuleScope SoftwareFactory -Parameters @{ i = $in } {
            param($i)
            Mock Read-SfCoordinatorIssue { @{ number = 7; assignees = @() } }
            Mock Add-SfCopilotAgentAssignee { throw 'no call' }
            $a = Get-SfCopilotAgentScriptAnswer -Script start -InputDocument $i -WorkType 'copilot-coding-agent'
            $a.Result | Should -BeExactly 'refused'
            $a.Reason | Should -BeExactly 'The call that starts the Copilot cloud agent takes no effort. Remove the effort of the work type copilot-coding-agent.'
            Should -Invoke Add-SfCopilotAgentAssignee -Times 0 -Exactly
        }
    }
}

Describe 'the model list of a tool (schema model-list v1)' {
    BeforeAll {
        # The shape that copilot --acp gave on 2026-12-16 (SF-MODEL-CHOICE-1,
        # Measured): session/new answers models.availableModels, and
        # session/set_config_option answers the configOptions of one model.
        $script:sessionNew = @{
            sessionId = 's1'
            models    = @{
                currentModelId  = 'claude-sonnet-5.5'
                availableModels = @(
                    @{ modelId = 'auto'; name = 'Auto'; description = 'Let Copilot pick the best model' }
                    @{ modelId = 'claude-sonnet-5.5'; name = 'Claude Sonnet 5.5'; description = 'Versatile · Medium cost'; _meta = @{ copilotUsage = '1x'; copilotEnablement = 'enabled'; copilotPriceCategory = 'medium' } }
                    @{ modelId = 'claude-haiku-4.5'; name = 'Claude Haiku 4.5'; description = 'Lightweight · Low cost'; _meta = @{ copilotUsage = '0.33x'; copilotEnablement = 'enabled'; copilotPriceCategory = 'low' } }
                    @{ modelId = 'gpt-6.1-sol'; name = 'GPT-6.1 Sol'; description = 'Powerful · Medium cost'; _meta = @{ copilotUsage = '1x'; copilotEnablement = 'disabled'; copilotPriceCategory = 'medium' } }
                )
            }
        }
        function New-SfEffortAnswer { param([string]$Current, [string[]]$Levels) @{ configOptions = @(@{ id = 'model'; currentValue = 'x' }, @{ id = 'reasoning_effort'; currentValue = $Current; options = @($Levels | ForEach-Object { @{ value = $_; name = $_ } }) }) } }
        $script:effortAnswers = @{
            'claude-sonnet-5.5' = (New-SfEffortAnswer -Current 'medium' -Levels @('low', 'medium', 'high', 'xhigh', 'max'))
            'claude-haiku-4.5'  = @{ configOptions = @(@{ id = 'model'; currentValue = 'claude-haiku-4.5' }) }
            'gpt-6.1-sol'       = (New-SfEffortAnswer -Current 'medium' -Levels @('low', 'medium', 'high'))
        }
        function ConvertFrom-SfTestAcp {
            param($SessionNew = $script:sessionNew, $Efforts = $script:effortAnswers)
            InModuleScope SoftwareFactory -Parameters @{ s = $SessionNew; e = $Efforts } { param($s, $e) ConvertFrom-SfCopilotAcpModelList -SessionNew $s -EffortAnswers $e -CapturedAt '2026-12-16T10:00:00Z' -ToolVersion '1.0.128' }
        }
    }

    It 'the sample is a list the reader accepts' {
        $r = InModuleScope SoftwareFactory -Parameters @{ j = $script:listSampleText } { param($j) ConvertFrom-SfModelList -Json $j }
        $r.Result | Should -BeExactly 'ok'
        $r.List['tool'] | Should -BeExactly 'copilot-cli'
    }

    It 'reads every model of the ACP answer, with its availability, cost words and effort levels' {
        $json = ConvertFrom-SfTestAcp
        $doc = $json | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] | Should -Be 1
        $doc['tool'] | Should -BeExactly 'copilot-cli'
        $doc['source'] | Should -BeExactly 'copilot-acp'
        $doc['defaultModel'] | Should -BeExactly 'claude-sonnet-5.5'
        @($doc['models'] | ForEach-Object { $_['id'] }) | Should -Be @('auto', 'claude-sonnet-5.5', 'claude-haiku-4.5', 'gpt-6.1-sol')
        $sonnet = $doc['models'][1]
        $sonnet['enabled'] | Should -BeTrue
        $sonnet['usage'] | Should -BeExactly '1x'
        $sonnet['priceCategory'] | Should -BeExactly 'medium'
        $sonnet['effortLevels'] | Should -Be @('low', 'medium', 'high', 'xhigh', 'max')
        $sonnet['defaultEffort'] | Should -BeExactly 'medium'
        # ACP gives no retiring mark and no group: Not known, never "no".
        $sonnet.Contains('retiring') | Should -BeTrue
        $sonnet['retiring'] | Should -BeNullOrEmpty
        $sonnet['group'] | Should -BeNullOrEmpty
        # A model whose options have no effort takes none: an empty list, not Not known.
        $haiku = $doc['models'][2]
        @($haiku['effortLevels']).Count | Should -Be 0
        $haiku['effortLevels'] -is [System.Collections.IList] | Should -BeTrue
        $doc['models'][3]['enabled'] | Should -BeFalse
        # Auto has no _meta: its availability is Not known.
        $doc['models'][0]['enabled'] | Should -BeNullOrEmpty
        $doc['models'][0]['effortLevels'] | Should -BeNullOrEmpty
    }

    It 'a model whose effort answer is missing has effort levels Not known (null), never none' {
        $e = $script:effortAnswers.Clone(); $e.Remove('gpt-6.1-sol')
        $doc = (ConvertFrom-SfTestAcp -Efforts $e) | ConvertFrom-Json -AsHashtable
        $doc['models'][3].Contains('effortLevels') | Should -BeTrue
        $doc['models'][3]['effortLevels'] | Should -BeNullOrEmpty
    }

    It 'an ACP answer with no list of models throws Not known' {
        { ConvertFrom-SfTestAcp -SessionNew @{ sessionId = 's1' } } | Should -Throw 'Not known: Copilot CLI gave no list of models.'
        { ConvertFrom-SfTestAcp -SessionNew @{ models = @{ availableModels = @(@{ name = 'x' }) } } } | Should -Throw 'Not known: Copilot CLI gave a model with no id that the factory can read.'
    }

    It 'the JSON-RPC lines of the read are one line each, with the ids and the methods of the protocol' {
        $lines = InModuleScope SoftwareFactory {
            New-SfAcpRequest -Id 1 -Method 'initialize' -Params @{ protocolVersion = 1 }
            New-SfAcpRequest -Id 5 -Method 'session/set_config_option' -Params ([ordered]@{ sessionId = 's1'; configId = 'model'; value = 'gpt-6.1-sol' })
        }
        @($lines).Count | Should -Be 2
        foreach ($l in $lines) { $l | Should -Not -Match "`n" }
        $one = $lines[1] | ConvertFrom-Json -AsHashtable
        $one['jsonrpc'] | Should -BeExactly '2.0'
        $one['id'] | Should -Be 5
        $one['method'] | Should -BeExactly 'session/set_config_option'
        $one['params']['value'] | Should -BeExactly 'gpt-6.1-sol'
    }

    It 'the read of the list never sends a prompt: no session/prompt line is ever built' {
        . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
        $code = Get-SfCodeOnly -Path (Join-Path $script:repoRoot 'src/SoftwareFactory/Private/external/ModelListProcess.ps1')
        $code | Should -Not -Match 'session/prompt'
        $code | Should -Match 'session/new'
        $code | Should -Match 'CreateNoWindow = \$true'
    }

    It 'Get-SfCopilotModelList reads through the boundary and gives the document' {
        $answers = @{ SessionNew = $script:sessionNew; EffortAnswers = $script:effortAnswers; ToolVersion = '1.0.128' }
        $json = InModuleScope SoftwareFactory -Parameters @{ a = $answers } {
            param($a)
            Mock Invoke-SfCopilotAcpModelRead { $a }
            Get-SfCopilotModelList -WorkingDirectory 'C:\x' -CapturedAt '2026-12-16T10:00:00Z'
        }
        ($json | ConvertFrom-Json -AsHashtable)['models'].Count | Should -Be 4
    }

    It 'the reader refuses <What>' -ForEach @(
        @{ What = 'text that is not JSON'; Json = '{'; Want = 'Not known: the model list is not valid JSON.' }
        @{ What = 'another schema version'; Json = '{"schemaVersion":2}'; Want = 'Not known: the model list has schema version 2. This factory reads version 1.' }
        @{ What = 'a document the schema refuses'; Json = '{"schemaVersion":1,"tool":"copilot-cli"}'; Want = 'Not known: the model list does not match the model-list schema.' }
    ) {
        $r = InModuleScope SoftwareFactory -Parameters @{ j = $Json } { param($j) ConvertFrom-SfModelList -Json $j }
        $r.Result | Should -BeExactly 'not-known'
        $r.Reason | Should -BeExactly $Want
    }
}

Describe 'a chosen model is checked against the list of its tool before use' {
    BeforeAll {
        $script:list = (InModuleScope SoftwareFactory -Parameters @{ j = $script:listSampleText } { param($j) ConvertFrom-SfModelList -Json $j }).List
        $script:entryBase = (Get-SfEntry ((Read-SfRegistryText $script:sampleText).Registry) 'copilot-cli-pc-builder')
        function Test-SfChoice {
            param([hashtable]$Change = @{}, $List = $script:list, [string[]]$Remove = @())
            $e = $script:entryBase.Clone()
            foreach ($k in $Change.Keys) { $e[$k] = $Change[$k] }
            foreach ($k in $Remove) { $e.Remove($k) }
            InModuleScope SoftwareFactory -Parameters @{ e = $e; l = $List } { param($e, $l) Test-SfWorkTypeModelChoice -Entry $e -ModelList $l }
        }
    }

    It 'the tool of a work type: <Key> gives <Want>' -ForEach @(
        @{ Key = 'claude-code-pc-builder'; Want = 'claude-code' }
        @{ Key = 'copilot-cli-pc-builder'; Want = 'copilot-cli' }
        @{ Key = 'copilot-coding-agent'; Want = 'copilot-cloud-agent' }
        @{ Key = 'claude-cloud-builder'; Want = $null }
    ) {
        $e = Get-SfEntry ((Read-SfRegistryText $script:sampleText).Registry) $Key
        InModuleScope SoftwareFactory -Parameters @{ e = $e } { param($e) Get-SfWorkTypeModelTool -Entry $e } | Should -Be $Want
    }

    It 'a model in the list that is on, with an effort it takes, passes' {
        $r = Test-SfChoice
        $r.Result | Should -BeExactly 'ok'
        $r.Reasons | Should -Be @('GitHub Copilot CLI lists the model gpt-6.1-sol as available.')
    }

    It 'a work type that asks for no model and no effort passes with no list: the tool chooses' {
        $r = Test-SfChoice -Remove @('modelId', 'effort') -List $null
        $r.Result | Should -BeExactly 'ok'
        $r.Reasons | Should -Be @('The tool chooses its own model and effort.')
    }

    It '<What>' -ForEach @(
        @{ What = 'a model that is not in the list is refused'; Change = @{ modelId = 'gpt-9' }; Result = 'refused'; Reason = 'GitHub Copilot CLI has no model gpt-9 in its list of 2026-12-16. Choose a model from that list.' }
        @{ What = 'a model that the list marks off is refused'; Change = @{ modelId = 'gpt-6-luna' }; Result = 'refused'; Reason = 'GitHub Copilot CLI lists the model gpt-6-luna as not available to you.' }
        @{ What = 'an effort the model does not take is refused'; Change = @{ effort = 'max' }; Result = 'refused'; Reason = 'The model gpt-6.1-sol takes the effort low, medium, high or xhigh, and the work type asks for max.' }
        @{ What = 'an effort on a model that takes none is refused'; Change = @{ modelId = 'claude-haiku-4.5'; effort = 'low' }; Result = 'refused'; Reason = 'The model claude-haiku-4.5 takes no effort, and the work type asks for low.' }
        @{ What = 'a model whose availability is not in the list is Not known'; Change = @{ modelId = 'auto'; effort = $null }; Result = 'not-known'; Reason = 'Not known: the list of GitHub Copilot CLI does not say if the model auto is available to you.' }
        @{ What = 'an effort on a model whose levels are not in the list is Not known'; Change = @{ modelId = 'gemini-4-carbon' }; Result = 'not-known'; Reason = 'Not known: the list of GitHub Copilot CLI does not say which effort the model gemini-4-carbon takes.' }
    ) {
        $r = Test-SfChoice -Change $Change
        $r.Result | Should -BeExactly $Result
        $r.Reasons | Should -Contain $Reason
    }

    It 'with no list, a chosen model is Not known, never a pass' {
        $r = Test-SfChoice -List $null
        $r.Result | Should -BeExactly 'not-known'
        $r.Reasons | Should -Be @('Not known: the factory has no model list of GitHub Copilot CLI. Read the list first.')
    }

    It 'a list of another tool is Not known' {
        $other = $script:list.Clone(); $other['tool'] = 'claude-code'
        $r = Test-SfChoice -List $other
        $r.Result | Should -BeExactly 'not-known'
        $r.Reasons | Should -Be @('Not known: the model list is for Claude Code, and the work type runs GitHub Copilot CLI.')
    }

    It 'a model id on a work type with no tool the factory can give a model to is Not known' {
        $e = $script:entryBase.Clone(); $e['runsOn'] = 'github-hosted-runner'; $e['needs'] = 'copilot-plan'
        $r = InModuleScope SoftwareFactory -Parameters @{ e = $e; l = $script:list } { param($e, $l) Test-SfWorkTypeModelChoice -Entry $e -ModelList $l }
        $r.Result | Should -BeExactly 'not-known'
        $r.Reasons | Should -Be @('Not known: the factory gives the model to no tool of the work type copilot-cli-pc-builder.')
    }

    It 'a model marked Retiring passes, with a warning ahead' {
        $r = Test-SfChoice -Change @{ modelId = 'gpt-6-sol'; effort = 'high' }
        $r.Result | Should -BeExactly 'ok'
        $r.Warnings | Should -Be @('GitHub Copilot CLI marks the model gpt-6-sol as Retiring. Choose another model before it goes.')
    }

    It 'a model with no retiring mark gives no warning' {
        (Test-SfChoice).Warnings | Should -BeNullOrEmpty
    }
}

Describe 'one small test request for each chosen model (built here, never sent)' {
    It 'Claude Code: <What>' -ForEach @(
        @{ What = 'model and effort'; Model = 'claude-opus-5-5'; Effort = 'low'; Want = @('-p', 'Answer with the word OK only.', '--model', 'claude-opus-5-5', '--effort', 'low', '--tools', '', '--no-session-persistence', '--permission-prompts', 'none', '--output-format', 'json') }
        @{ What = 'model only'; Model = 'claude-opus-5-5'; Effort = $null; Want = @('-p', 'Answer with the word OK only.', '--model', 'claude-opus-5-5', '--tools', '', '--no-session-persistence', '--permission-prompts', 'none', '--output-format', 'json') }
    ) {
        $c = InModuleScope SoftwareFactory -Parameters @{ m = $Model; e = $Effort } { param($m, $e) Get-SfModelAnswerCommand -Tool claude-code -Model $m -Effort $e }
        $c.FilePath | Should -BeExactly 'claude'
        $c.Arguments | Should -Be $Want
    }

    It 'Copilot CLI: model and effort, silent, and no question to a person' {
        $c = InModuleScope SoftwareFactory { Get-SfModelAnswerCommand -Tool copilot-cli -Model 'gpt-6.1-sol' -Effort 'low' }
        $c.FilePath | Should -BeExactly 'copilot'
        $c.Arguments | Should -Be @('-p', 'Answer with the word OK only.', '--model', 'gpt-6.1-sol', '--reasoning-effort', 'low', '-s', '--no-ask-user')
    }

    It 'the answer of a run: <What>' -ForEach @(
        @{ What = 'exit code 0 with text is an answer'; Run = [pscustomobject]@{ ExitCode = 0; Output = 'OK' }; Result = 'answered'; Reason = $null }
        @{ What = 'exit code 0 with no text is Not known'; Run = [pscustomobject]@{ ExitCode = 0; Output = '  ' }; Result = 'not-known'; Reason = 'Not known: the tool ended with exit code 0 and gave no answer.' }
        @{ What = 'another exit code is a failure, with the code'; Run = [pscustomobject]@{ ExitCode = 1; Output = 'Error: model not available' }; Result = 'failed'; Reason = 'The tool did not answer with this model. It ended with exit code 1.' }
        @{ What = 'no run is Not known'; Run = $null; Result = 'not-known'; Reason = 'Not known: the tool did not run to its end.' }
    ) {
        $r = InModuleScope SoftwareFactory -Parameters @{ r = $Run } { param($r) ConvertFrom-SfModelAnswer -Run $r }
        $r.Result | Should -BeExactly $Result
        if ($Reason) { $r.Reason | Should -BeExactly $Reason } else { $r.Reason | Should -BeNullOrEmpty }
    }

    It 'Test-SfModelAnswer runs the command through the boundary once, and reads its answer' {
        InModuleScope SoftwareFactory {
            Mock Resolve-SfPcToolProgram { [pscustomobject]@{ Path = 'C:\tools\copilot.exe'; Kind = 'program' } }
            Mock Invoke-SfPcToolCommand { [pscustomobject]@{ ExitCode = 0; Output = 'OK' } }
            $r = Test-SfModelAnswer -Tool copilot-cli -Model 'gpt-6.1-sol' -Effort 'low'
            $r.Result | Should -BeExactly 'answered'
            Should -Invoke Invoke-SfPcToolCommand -Times 1 -Exactly -ParameterFilter { $FilePath -ceq 'C:\tools\copilot.exe' -and $Arguments -contains 'gpt-6.1-sol' -and $TimeoutSeconds -eq 120 }
        }
    }

    It 'Test-SfModelAnswer: a tool that does not end is Not known, never a fail' {
        InModuleScope SoftwareFactory {
            Mock Resolve-SfPcToolProgram { [pscustomobject]@{ Path = 'C:\tools\claude.exe'; Kind = 'program' } }
            Mock Invoke-SfPcToolCommand { throw 'The claude command did not end within 120 seconds.' }
            (Test-SfModelAnswer -Tool claude-code -Model 'claude-opus-5-5').Result | Should -BeExactly 'not-known'
        }
    }

    It 'Test-SfModelAnswer refuses to run a batch file, as the worker start does' {
        InModuleScope SoftwareFactory {
            Mock Resolve-SfPcToolProgram { [pscustomobject]@{ Path = 'C:\tools\claude.cmd'; Kind = 'batch' } }
            Mock Invoke-SfPcToolCommand { throw 'no run' }
            $r = Test-SfModelAnswer -Tool claude-code -Model 'claude-opus-5-5'
            $r.Result | Should -BeExactly 'not-known'
            Should -Invoke Invoke-SfPcToolCommand -Times 0 -Exactly
        }
    }
}

Describe 'the coordinator writes the model of the work type into the start record' {
    It 'the start-worker action names the model id and the effort of the job''s work type, from the registry' {
        $read = [pscustomobject]@{ Job = [ordered]@{ item = 'SF-DEMO-1'; labels = @('factory:ready', 'worker:copilot-cli-pc-builder'); statusComment = $null }; StatusCommentId = $null; StatusKnown = $false }
        $null = InModuleScope SoftwareFactory -Parameters @{ reg = $script:sampleText; r = $read } {
            param($reg, $r)
            Mock Add-SfCoordinatorComment { [ordered]@{ id = [long]901; body = $Body } }
            $ctx = @{ Repository = 'contoso/target'; Registry = (ConvertFrom-SfWorkTypeRegistry -Json $reg).Registry; Posted = @{} }
            Invoke-SfCoordinatorAction -Context $ctx -Job 7 -Read $r -Action ([ordered]@{ do = 'start-worker'; kind = 'builder'; round = 1; startCommit = $null; findings = @() })
        }
        Should -Invoke -ModuleName SoftwareFactory Add-SfCoordinatorComment -Times 1 -Exactly -ParameterFilter {
            ($Body.Split("`n") -ccontains 'Model: gpt-6.1-sol') -and ($Body.Split("`n") -ccontains 'Effort: high')
        }
    }

    It 'a work type with no model id gives the line that the tool chooses' {
        $read = [pscustomobject]@{ Job = [ordered]@{ item = 'SF-DEMO-1'; labels = @('factory:ready', 'worker:claude-code-pc-builder'); statusComment = $null }; StatusCommentId = $null; StatusKnown = $false }
        $null = InModuleScope SoftwareFactory -Parameters @{ reg = $script:sampleText; r = $read } {
            param($reg, $r)
            Mock Add-SfCoordinatorComment { [ordered]@{ id = [long]901; body = $Body } }
            $ctx = @{ Repository = 'contoso/target'; Registry = (ConvertFrom-SfWorkTypeRegistry -Json $reg).Registry; Posted = @{} }
            Invoke-SfCoordinatorAction -Context $ctx -Job 7 -Read $r -Action ([ordered]@{ do = 'start-worker'; kind = 'builder'; round = 1; startCommit = $null; findings = @() })
        }
        Should -Invoke -ModuleName SoftwareFactory Add-SfCoordinatorComment -Times 1 -Exactly -ParameterFilter {
            ($Body.Split("`n") -ccontains 'Model: the tool''s own default. The factory asks for no model.') -and -not ($Body -match '(?m)^Model: [a-z]')
        }
    }
}