#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-COPILOT-AGENT-START-NO-PC-1 (design section 7, How the Copilot cloud
# agent starts; the owner's decision of 2026-12-15): the coordinator adds the
# label start:copilot-cloud-agent after the start record, and the factory
# workflow factory-copilot-start.yml runs Invoke-SfCopilotAgentStart, whose
# start script assigns the job ticket to the Copilot cloud agent with the
# owner's fine-grained personal access token.
#
# What is proven here:
# - the start label of the Copilot cloud agent, and of no other work type;
# - the answer of the assignment call: started only when GitHub names the
#   assignee Copilot; a 4xx is failed; no answer or a 5xx is Not known;
# - the command uses the rules of the cloud start: the start record by its
#   author, no start with an end record, the pause, one claim, the end record
#   with failed after refused or failed, and a kill-resume test (hard rule 3);
# - the three script templates, run for real in a child pwsh against a stub
#   module, so no child process can reach GitHub;
# - the workflow template: one label, least permissions, the token in one
#   step only, pinned actions, and no event text in a run: block.
#
# The boundary functions are mocked with a small model of one job ticket.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    # The command needs GH_TOKEN, as the workflow sets it from the secret.
    # Here it is a placeholder: no call can leave the process.
    $script:savedToken = $env:GH_TOKEN
    $script:tokenValue = 'sf-test-placeholder-value'
    $env:GH_TOKEN = $script:tokenValue

    $script:repo = 'contoso/target'
    $script:copilot = 'copilot-coding-agent'
    $script:settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:templateDir = Join-Path $script:repoRoot "src/SoftwareFactory/Templates/bootstrap/work-types/$script:copilot"
    $script:workflowPath = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/factory-copilot-start.yml'
    $script:commitA = 'a' * 40

    function Get-SfTestTemplate { param([string]$Name) [System.IO.File]::ReadAllText((Join-Path $script:templateDir "$Name.ps1")) }
    function New-SfTestStartBody {
        <# A start record as the coordinator writes it (its own writer). #>
        param([string]$Kind = 'builder', [int]$Round = 1, [string]$StartCommit = '', [string]$WorkType = $script:copilot, [string]$RulesCommit = '')
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; w = $WorkType; u = $RulesCommit } {
            param($k, $r, $c, $w, $u)
            New-SfWorkerStartRecord -Issue 7 -Item 'SB-EXAMPLE-1' -Kind $k -Round $r -StartCommit $c -WorkType $w -StartScript ".factory/work-types/$w/start.ps1" -RulesCommit $u
        }
    }
    function New-SfTestEndBody {
        param([string]$Result = 'finished')
        InModuleScope SoftwareFactory -Parameters @{ x = $Result } { param($x) New-SfWorkerEndLine -Kind builder -Round 1 -StartCommit '' -Result $x }
    }
    function Copy-SfTestValue { param($Value) ($Value | ConvertTo-Json -Depth 10 -Compress | ConvertFrom-Json -AsHashtable -NoEnumerate) }
    function New-SfTestAnswer {
        <# An answer of Invoke-SfGitHubCall, as the boundary gives it. #>
        param([AllowNull()][object]$Status, [AllowNull()][string]$Text)
        [pscustomobject]@{ Ok = ($null -ne $Status -and [int]$Status -ge 200 -and [int]$Status -lt 300); Status = $Status; Headers = @{}; Text = $Text; Said = ''; Calls = 1 }
    }
    function New-SfTestAssignedText {
        <# The body of the measured answer: the issue, with its assignees. #>
        param([string[]]$Logins)
        @{ number = 7; assignees = @($Logins | ForEach-Object { @{ login = $_ } }) } | ConvertTo-Json -Depth 5 -Compress
    }

    # ---- a model of one target repository, for the boundary mocks ----
    function New-SfTestHub {
        @{
            nextId    = [long]5000
            files     = @{
                '.factory/settings.json'   = $script:settingsText
                '.factory/work-types.json' = $script:registryText
                ".factory/work-types/$script:copilot/start.ps1" = (Get-SfTestTemplate start)
            }
            issue     = [ordered]@{ number = 7; title = 'SB-EXAMPLE-1: an example item'; state = 'open'; labels = @('factory:building', "worker:$script:copilot", 'round:1', 'start:copilot-cloud-agent') }
            comments  = [System.Collections.Generic.List[object]]::new()
            # The workflow posts with the owner's fine-grained token: the
            # owner's login, with no GitHub App.
            poster    = @{ login = 'contoso-owner'; app = $null }
            steps     = 0
            killAt    = 0
            dead      = $false
            scriptRuns = [System.Collections.Generic.List[object]]::new()
            pause     = 'off'
            script    = { param($inputJson) New-SfTestScriptAnswer -InputJson $inputJson -Result 'started' }
            calls     = 0
            # 'settings' or 'claim': that call throws as the boundary does
            # when GitHub answers HTTP 401 (Invoke-SfGitHubRest).
            fail401   = ''
        }
    }
    function Add-SfTestComment {
        param($Hub, [string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][object]$App = 'claude')
        $Hub.nextId++
        $c = [ordered]@{
            id                       = $Hub.nextId
            body                     = $Body
            user                     = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            created_at               = '2026-12-15T10:00:00Z'
            updated_at               = '2026-12-15T10:00:00Z'
        }
        $Hub.comments.Add($c)
        $c
    }
    function New-SfTestScriptAnswer {
        param([string]$InputJson, [string]$Result = 'started', [string]$Reason = '', [int]$ExitCode = 0)
        $in = $InputJson | ConvertFrom-Json -AsHashtable
        $doc = [ordered]@{ schemaVersion = 1; script = $in.script; workType = $in.workType; job = $in.job; kind = $in.kind; round = $in.round; startCommit = $in.startCommit; result = $Result }
        if ($Reason) { $doc['reason'] = $Reason }
        [pscustomobject]@{ ExitCode = $ExitCode; Json = ($doc | ConvertTo-Json -Depth 5) }
    }
    function Step-SfTestHub {
        param($Hub, [string]$What)
        if ($Hub.dead) { throw "GitHub did not answer ${What}: the run stopped." }
        $Hub.steps++
        if ($Hub.killAt -and $Hub.steps -eq $Hub.killAt) { $Hub.dead = $true; throw "GitHub did not answer ${What}: the run stopped." }
    }
    function Use-SfTestHub {
        param($Hub)
        $script:hub = $Hub
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile {
            $h = $script:hub
            $h.calls++
            if ($h.calls -gt 500) { throw 'The model reached its call limit: the run does not stop.' }
            if ($h.dead) { throw "GitHub did not answer the read of ${Path}: the run stopped." }
            if ($h.fail401 -ceq 'settings') { throw 'GitHub answered HTTP 401 for GET repos/contoso/target.' }
            if (-not $h.files.ContainsKey($Path)) { throw "GitHub answered HTTP 404 for GET repos/contoso/target/contents/$Path." }
            [string]$h.files[$Path]
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorIssue {
            $h = $script:hub
            $h.calls++
            if ($h.calls -gt 500) { throw 'The model reached its call limit: the run does not stop.' }
            if ($h.dead) { throw 'GitHub did not answer the read of the issue: the run stopped.' }
            Copy-SfTestValue ([ordered]@{ number = $h.issue.number; title = $h.issue.title; state = $h.issue.state; labels = @($h.issue.labels | ForEach-Object { [ordered]@{ name = $_ } }) })
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorComments {
            $h = $script:hub
            $h.calls++
            if ($h.calls -gt 500) { throw 'The model reached its call limit: the run does not stop.' }
            if ($h.dead) { throw 'GitHub did not answer the read of the comments: the run stopped.' }
            , @($h.comments | ForEach-Object { Copy-SfTestValue $_ })
        }
        Mock -ModuleName SoftwareFactory Add-SfCoordinatorComment {
            $h = $script:hub
            Step-SfTestHub -Hub $h -What 'the post of a comment'
            if ($h.fail401 -ceq 'claim') { throw 'GitHub answered HTTP 401 for POST repos/contoso/target/issues/7/comments.' }
            Copy-SfTestValue (Add-SfTestComment -Hub $h -Body $Body -Login $h.poster.login -App $h.poster.app)
        }
        Mock -ModuleName SoftwareFactory Get-SfMergeProofList {
            $h = $script:hub
            if ($h.dead -or $h.pause -eq 'fail') { throw 'GitHub did not answer the read of the control issue: the run stopped.' }
            if ($Path -notmatch '/issues/1/(labels|events)$') { throw "The model does not know the list $Path." }
            if ($h.pause -ne 'on') { return , @() }
            if ($Matches[1] -ceq 'labels') { return , @([ordered]@{ name = 'factory:paused' }) }
            , @([ordered]@{ id = 1; event = 'labeled'; label = [ordered]@{ name = 'factory:paused' }; actor = [ordered]@{ login = 'contoso-owner' }; performed_via_github_app = $null; created_at = '2026-12-15T09:00:00Z' })
        }
        # 5 minutes after the comments (SF-WORKER-TIME-LIMIT-1).
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock { [DateTimeOffset]'2026-12-15T10:05:00Z' }
        Mock -ModuleName SoftwareFactory Wait-SfCoordinatorSeconds { }
        Mock -ModuleName SoftwareFactory Invoke-SfWorkerScript {
            $h = $script:hub
            Step-SfTestHub -Hub $h -What 'the start script'
            $h.scriptRuns.Add([pscustomobject]@{ InputJson = $InputJson; ScriptText = $ScriptText; Environment = $Environment })
            & $h.script $InputJson
        }
    }
    function Invoke-SfTestRun {
        param([string]$Issue = '7', [string]$WorkType = $script:copilot)
        Invoke-SfCopilotAgentStart -Repository $script:repo -Issue $Issue -WorkType $WorkType
    }
    function Get-SfTestFirstLines { param($Hub, [string]$Prefix) @($Hub.comments | ForEach-Object { ([string]$_.body).Split("`n")[0] } | Where-Object { $_.StartsWith($Prefix) }) }
    function New-SfTestInputJson {
        param([string]$Script = 'start', [string]$Kind = 'builder', [string]$WorkType = $script:copilot)
        $extra = if ($Kind -ne 'builder') { @{ StartCommit = $script:commitA; RulesCommit = ('b' * 40) } } else { @{} }
        $body = New-SfTestStartBody -Kind $Kind -WorkType $WorkType @extra
        InModuleScope SoftwareFactory -Parameters @{ s = $Script; b = $body } {
            param($s, $b)
            $record = ConvertFrom-SfWorkerStartRecord -Body $b
            New-SfWorkerScriptInput -ScriptName $s -Repository 'contoso/target' -Job 7 -StartRecord $record
        }
    }
}

AfterAll {
    $env:GH_TOKEN = $script:savedToken
    Unblock-SfExternalCalls
}

Describe 'which work type is the Copilot cloud agent, and its start label' {
    It 'the work type on a GitHub-hosted runner that needs the Copilot cloud agent is the one, and no other' {
        InModuleScope SoftwareFactory {
            Test-SfCopilotAgentWorkType -Entry @{ runsOn = 'github-hosted-runner'; needs = 'copilot-coding-agent' } | Should -BeTrue
            Test-SfCopilotAgentWorkType -Entry @{ runsOn = 'github-hosted-runner'; needs = 'copilot-plan' } | Should -BeFalse
            Test-SfCopilotAgentWorkType -Entry @{ runsOn = 'github-hosted-runner'; needs = 'none' } | Should -BeFalse
            Test-SfCopilotAgentWorkType -Entry @{ runsOn = 'pc'; needs = 'copilot-coding-agent' } | Should -BeFalse
            Test-SfCopilotAgentWorkType -Entry @{ runsOn = 'anthropic-cloud'; needs = 'copilot-coding-agent' } | Should -BeFalse
            Test-SfCopilotAgentWorkType -Entry $null | Should -BeFalse
            Test-SfCopilotAgentWorkType -Entry 'copilot-coding-agent' | Should -BeFalse
        }
    }

    It 'in the catalogue, only the entry copilot-coding-agent is the Copilot cloud agent' {
        $keys = InModuleScope SoftwareFactory { @((Get-SfBootstrapCatalog).workTypes | Where-Object { Test-SfCopilotAgentWorkType -Entry $_ } | ForEach-Object { $_['key'] }) }
        @($keys) | Should -Be @($script:copilot)
    }

    It 'its builder gets the label start:copilot-cloud-agent; other kinds and other work types on a runner get none' {
        InModuleScope SoftwareFactory {
            $agent = @{ runsOn = 'github-hosted-runner'; needs = 'copilot-coding-agent' }
            Get-SfWorkerStartLabel -Entry $agent -Kind builder | Should -BeExactly 'start:copilot-cloud-agent'
            Get-SfCopilotAgentStartLabel | Should -BeExactly 'start:copilot-cloud-agent'
            Get-SfWorkerStartLabel -Entry $agent -Kind reviewer | Should -BeNullOrEmpty
            Get-SfWorkerStartLabel -Entry $agent -Kind security-reviewer | Should -BeNullOrEmpty
            Get-SfWorkerStartLabel -Entry $agent -Kind coordinator | Should -BeNullOrEmpty
            Get-SfWorkerStartLabel -Entry @{ runsOn = 'github-hosted-runner'; needs = 'copilot-plan' } -Kind builder | Should -BeNullOrEmpty
            # The label of a worker in Anthropic's cloud stays as it was.
            Get-SfWorkerStartLabel -Entry @{ runsOn = 'anthropic-cloud'; needs = 'claude' } -Kind builder | Should -BeExactly 'start:builder'
        }
    }

    It 'the repair writes the start label for a running Copilot cloud agent with no label, and none when the label is there' {
        InModuleScope SoftwareFactory -Parameters @{ reg = $script:registryText } {
            param($reg)
            $registry = (ConvertFrom-SfWorkTypeRegistry -Json $reg).Registry
            $agent = [ordered]@{ kind = 'builder'; round = 1; startCommit = $null; state = 'running'; workType = 'copilot-coding-agent' }
            $ended = [ordered]@{ kind = 'builder'; round = 1; startCommit = $null; state = 'finished'; workType = 'copilot-coding-agent' }
            @(Get-SfStartLabelRepair -Workers @($agent) -Labels @('factory:building') -Registry $registry) | Should -Be @('start:copilot-cloud-agent')
            @(Get-SfStartLabelRepair -Workers @($agent) -Labels @('factory:building', 'start:copilot-cloud-agent') -Registry $registry).Count | Should -Be 0
            @(Get-SfStartLabelRepair -Workers @($ended) -Labels @('factory:building') -Registry $registry).Count | Should -Be 0
        }
    }
}

Describe 'the answer of the call that assigns the job ticket to Copilot (Get-SfCopilotAgentAssignResult)' {
    It '<Name>: <Result>' -ForEach @(
        @{ Name = 'HTTP 201 that names Copilot (measured 2026-12-15)'; Status = 201; Logins = @('Copilot', 'contoso-owner'); Result = 'started'; Words = $null }
        @{ Name = 'HTTP 201 with no assignee Copilot'; Status = 201; Logins = @('contoso-owner'); Result = 'failed'; Words = 'GitHub answered HTTP 201, and Copilot is not an assignee of the job ticket. The Copilot cloud agent did not start.' }
        @{ Name = 'HTTP 201 with a login that only looks like Copilot'; Status = 201; Logins = @('copilot'); Result = 'failed'; Words = 'GitHub answered HTTP 201, and Copilot is not an assignee of the job ticket. The Copilot cloud agent did not start.' }
        @{ Name = 'HTTP 403'; Status = 403; Logins = @(); Result = 'failed'; Words = 'GitHub refused the call that starts the Copilot cloud agent with HTTP 403. Check the token FACTORY_COPILOT_START_TOKEN and its expiry date.' }
        @{ Name = 'HTTP 422'; Status = 422; Logins = @(); Result = 'failed'; Words = 'GitHub refused the call that starts the Copilot cloud agent with HTTP 422. Check the token FACTORY_COPILOT_START_TOKEN and its expiry date.' }
        @{ Name = 'HTTP 502'; Status = 502; Logins = @(); Result = 'not-known'; Words = 'Not known: GitHub answered HTTP 502. GitHub can have taken the call that starts the Copilot cloud agent.' }
        @{ Name = 'HTTP 302'; Status = 302; Logins = @(); Result = 'not-known'; Words = 'Not known: GitHub answered HTTP 302. GitHub can have taken the call that starts the Copilot cloud agent.' }
        @{ Name = 'no answer'; Status = $null; Logins = @(); Result = 'not-known'; Words = 'Not known: GitHub did not answer. GitHub can have taken the call that starts the Copilot cloud agent.' }
    ) {
        $answer = New-SfTestAnswer -Status $Status -Text (New-SfTestAssignedText -Logins $Logins)
        $read = InModuleScope SoftwareFactory -Parameters @{ a = $answer } { param($a) Get-SfCopilotAgentAssignResult -Answer $a }
        $read.Result | Should -BeExactly $Result
        if ($Words) { $read.Reason | Should -BeExactly $Words } else { $read.Reason | Should -BeNullOrEmpty }
    }

    It 'an answer of HTTP 201 whose body is not JSON is Not known, never started' {
        $read = InModuleScope SoftwareFactory -Parameters @{ a = (New-SfTestAnswer -Status 201 -Text 'not json') } { param($a) Get-SfCopilotAgentAssignResult -Answer $a }
        $read.Result | Should -BeExactly 'not-known'
        $read.Reason | Should -BeExactly 'Not known: GitHub answered HTTP 201, and the factory could not read the answer.'
    }

    It 'the call is one POST of the measured assignee, through the REST boundary' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubCall { [pscustomobject]@{ Ok = $true; Status = 201; Text = '{}' } }
            $null = Add-SfCopilotAgentAssignee -Repository 'contoso/target' -Issue 7
            Should -Invoke Invoke-SfGitHubCall -Times 1 -Exactly -ParameterFilter {
                $Method -ceq 'POST' -and $Path -ceq 'repos/contoso/target/issues/7/assignees' -and
                (ConvertTo-Json -InputObject $Body -Compress) -ceq '{"assignees":["copilot-swe-agent[bot]"]}'
            }
            # A POST that is not a label add is made once: an error after it
            # can come after GitHub took it (design section 14.1).
            Test-SfGitHubCallRetrySafe -Method POST -Path 'repos/contoso/target/issues/7/assignees' | Should -BeFalse
        }
    }

    It 'the call refuses a repository or an issue that is not a GitHub name or a number' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubCall { throw 'no call' }
            { Add-SfCopilotAgentAssignee -Repository 'contoso/target/../x' -Issue 7 } | Should -Throw
            { Add-SfCopilotAgentAssignee -Repository 'contoso/target' -Issue 0 } | Should -Throw
            Should -Invoke Invoke-SfGitHubCall -Times 0 -Exactly
        }
    }
}

Describe 'the work of the scripts of the Copilot cloud agent (Invoke-SfCopilotAgentScript)' {
    BeforeEach {
        $script:folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        $null = New-Item -ItemType Directory -Path $script:folder
        $script:inPath = Join-Path $script:folder 'input.json'
        $script:outPath = Join-Path $script:folder 'result.json'
        Mock -ModuleName SoftwareFactory Add-SfCopilotAgentAssignee { $script:assignCalls++; $script:assignAnswer }
        $script:assignCalls = 0
        $script:assignAnswer = New-SfTestAnswer -Status 201 -Text (New-SfTestAssignedText -Logins @('Copilot', 'contoso-owner'))
        # The read of the job ticket before the call: no assignee yet.
        $script:issueDoc = @{ number = 7; assignees = @() }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorIssue { if ($null -eq $script:issueDoc) { throw 'GitHub did not answer GET repos/contoso/target/issues/7: the run stopped.' }; Copy-SfTestValue $script:issueDoc }
    }
    BeforeAll {
    function Invoke-SfTestScript {
        param([string]$Script, [string]$InputJson, [string]$WorkType = $script:copilot)
        [System.IO.File]::WriteAllText($script:inPath, $InputJson)
        $code = Invoke-SfCopilotAgentScript -Script $Script -WorkType $WorkType -InputPath $script:inPath -ResultPath $script:outPath
        $doc = if (Test-Path -LiteralPath $script:outPath) { [System.IO.File]::ReadAllText($script:outPath) } else { $null }
        [pscustomobject]@{ Code = $code; Json = $doc; Read = $(if ($doc) { InModuleScope SoftwareFactory -Parameters @{ j = $doc; c = $code; i = $InputJson } { param($j, $c, $i) ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode $c -InputJson $i } }) }
    }
    }

    It 'start: one assignment for a builder of its own work type, and the answer started' {
        $in = New-SfTestInputJson
        $r = Invoke-SfTestScript -Script start -InputJson $in
        $r.Code | Should -Be 0
        $r.Read.Result | Should -BeExactly 'ok'
        $r.Read.Document['result'] | Should -BeExactly 'started'
        $script:assignCalls | Should -Be 1
        Should -Invoke -ModuleName SoftwareFactory Add-SfCopilotAgentAssignee -Times 1 -Exactly -ParameterFilter { $Repository -ceq 'contoso/target' -and $Issue -eq 7 }
    }

    It 'start: reads the job ticket before the call, for its own repository and job ticket' {
        $null = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson)
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorIssue -Times 1 -Exactly -ParameterFilter { $Repository -ceq 'contoso/target' -and $Issue -eq 7 }
    }

    It 'start: Copilot is an assignee already, so an answer that names Copilot proves no start: Not known, and no call (round 2)' {
        $script:issueDoc = @{ number = 7; assignees = @(@{ login = 'contoso-owner' }, @{ login = 'Copilot' }) }
        $r = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson)
        $r.Read.Document['result'] | Should -BeExactly 'not-known'
        $r.Read.Document['reason'] | Should -BeExactly 'Not known: Copilot is an assignee of the job ticket already, so the answer of a new call cannot show a new start. The script made no call.'
        $script:assignCalls | Should -Be 0
    }

    It 'start: another assignee does not stop the call' {
        $script:issueDoc = @{ number = 7; assignees = @(@{ login = 'contoso-owner' }, @{ login = 'copilot' }) }
        $r = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson)
        $r.Read.Document['result'] | Should -BeExactly 'started'
        $script:assignCalls | Should -Be 1
    }

    It 'start: a read of the job ticket that fails is Not known, and makes no call' {
        $script:issueDoc = $null
        $r = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson)
        $r.Read.Document['result'] | Should -BeExactly 'not-known'
        $r.Read.Document['reason'] | Should -BeExactly 'Not known: the script could not read the assignees of the job ticket. It made no call.'
        $script:assignCalls | Should -Be 0
    }

    It 'start: a job ticket with no list of assignees is Not known, and makes no call' {
        $script:issueDoc = @{ number = 7 }
        $r = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson)
        $r.Read.Document['result'] | Should -BeExactly 'not-known'
        $script:assignCalls | Should -Be 0
    }

    It 'start: the answer of GitHub decides: <Name>' -ForEach @(
        @{ Name = 'a 403 is failed'; Status = 403; Result = 'failed' }
        @{ Name = 'no answer is not-known'; Status = $null; Result = 'not-known' }
    ) {
        $script:assignAnswer = New-SfTestAnswer -Status $Status -Text ''
        $r = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson)
        $r.Read.Document['result'] | Should -BeExactly $Result
        $r.Read.Document['reason'] | Should -Not -BeNullOrEmpty
    }

    It 'start: a call that throws (gh is not there) is Not known, never failed' {
        Mock -ModuleName SoftwareFactory Add-SfCopilotAgentAssignee { throw 'gh: the term is not recognized' }
        $r = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson)
        $r.Read.Document['result'] | Should -BeExactly 'not-known'
        $r.Read.Document['reason'] | Should -BeExactly 'Not known: the call that starts the Copilot cloud agent did not run to its end.'
    }

    It 'start: refuses <Name>, and makes no call' -ForEach @(
        @{ Name = 'another work type'; WorkType = 'claude-cloud-builder'; Kind = 'builder'; Words = 'This script starts only the work type copilot-coding-agent.' }
        @{ Name = 'a reviewer'; WorkType = 'copilot-coding-agent'; Kind = 'reviewer'; Words = 'This script starts only a builder.' }
    ) {
        $r = Invoke-SfTestScript -Script start -InputJson (New-SfTestInputJson -WorkType $WorkType -Kind $Kind)
        $r.Read.Document['result'] | Should -BeExactly 'refused'
        $r.Read.Document['reason'] | Should -BeExactly $Words
        $script:assignCalls | Should -Be 0
    }

    It 'status answers not-known, and stop answers failed, with no call' {
        $s = Invoke-SfTestScript -Script status -InputJson (New-SfTestInputJson -Script status)
        $s.Read.Document['result'] | Should -BeExactly 'not-known'
        $s.Read.Document['reason'] | Should -BeExactly 'The factory does not read the events of the Copilot cloud agent yet.'
        $t = Invoke-SfTestScript -Script stop -InputJson (New-SfTestInputJson -Script stop)
        $t.Read.Document['result'] | Should -BeExactly 'failed'
        $t.Read.Document['reason'] | Should -BeExactly 'The factory has no verified call that stops the Copilot cloud agent. The script stopped nothing.'
        $script:assignCalls | Should -Be 0
    }

    It 'refuses an input it does not know with exit code 2, writes no result, and makes no call: <Name>' -ForEach @(
        @{ Name = 'the input of another script'; Script = 'start'; InputScript = 'stop' }
        @{ Name = 'not JSON'; Script = 'start'; InputScript = '' }
    ) {
        $in = if ($InputScript) { New-SfTestInputJson -Script $InputScript } else { 'not json' }
        $r = Invoke-SfTestScript -Script $Script -InputJson $in
        $r.Code | Should -Be 2
        $r.Json | Should -BeNullOrEmpty
        $script:assignCalls | Should -Be 0
    }
}

Describe 'one run of the Copilot start command (Invoke-SfCopilotAgentStart)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Use-SfTestHub -Hub $script:h
    }

    It 'starts the agent of its start record: one claim, one run of the start script of the default branch, with the module of the run' {
        $record = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $run = Invoke-SfTestRun
        $run.Start | Should -BeTrue
        $run.Report | Should -Be @('Start: yes', 'The Copilot cloud agent started for job ticket issue 7.', "Start record: comment $($record.id)")
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.scriptRuns.Count | Should -Be 1
        $script:h.scriptRuns[0].ScriptText | Should -BeExactly (Get-SfTestTemplate start)
        $in = $script:h.scriptRuns[0].InputJson | ConvertFrom-Json -AsHashtable
        $in.workType | Should -BeExactly $script:copilot
        $in.job | Should -Be 7
        $manifest = [System.IO.Path]::GetFullPath((Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1'))
        $script:h.scriptRuns[0].Environment['SF_MODULE_PATH'] | Should -BeExactly $manifest
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile -Times 1 -Exactly -ParameterFilter { $Path -ceq '.factory/work-types/copilot-coding-agent/start.ps1' }
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'the claim names no Claude session, whatever the environment holds (SF-APP-ONE-JOB-1)' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $before = [Environment]::GetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID')
        try {
            [Environment]::SetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID', 'cse_Example01ABCDEF')
            (Invoke-SfTestRun).Start | Should -BeTrue
        }
        finally { [Environment]::SetEnvironmentVariable('CLAUDE_CODE_REMOTE_SESSION_ID', $before) }
        $claim = @($script:h.comments | Where-Object { ([string]$_.body).StartsWith('claim worker ') })
        $claim.Count | Should -Be 1
        $claim[0].body | Should -Not -Match 'Session'
        # And no model: a claim names one only in Anthropic's cloud (SF-MODEL-NEWEST-1).
        @(([string]$claim[0].body) -split "`n").Count | Should -Be 1
    }

    It 'the claim of the run counts: it carries the owner''s login with no GitHub App, as the token posts it' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Invoke-SfTestRun
        # A second event for the same start record starts nothing.
        $again = Invoke-SfTestRun
        $again.Start | Should -BeFalse
        $again.Report | Should -Be @('Start: no', 'Another run claimed this worker. The run starts no worker.')
        $script:h.scriptRuns.Count | Should -Be 1
    }

    It 'writes nothing and starts nothing: <Name>' -ForEach @(
        @{ Name = 'a start record from a stranger'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody) -Login 'stranger' -App $null } }
        @{ Name = 'a start record with its end record'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody); $null = Add-SfTestComment -Hub $h -Body (New-SfTestEndBody) -App $null } }
        @{ Name = 'a start record of another work type'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody -WorkType 'claude-cloud-builder') } }
        @{ Name = 'no start record'; Setup = { param($h) } }
        @{ Name = 'a job that is stopped'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody); $h.issue.labels = @('factory:stopped', 'round:1') } }
        @{ Name = 'a closed job ticket'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody); $h.issue.state = 'closed' } }
        @{ Name = 'the factory is paused'; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody); $h.pause = 'on' } }
        @{ Name = 'the pause is Not known'; Exit = 1; Setup = { param($h) $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody); $h.pause = 'fail' } }
        @{ Name = 'the lock issue'; Issue = '1'; Setup = { param($h) } }
        @{ Name = 'no issue'; Issue = 'none'; Setup = { param($h) } }
    ) {
        & $Setup $script:h
        $before = $script:h.comments.Count
        $issueArg = if ($Issue) { $Issue } else { '7' }
        $run = Invoke-SfTestRun -Issue $issueArg
        $run.Start | Should -BeFalse
        $run.Report[0] | Should -BeExactly 'Start: no'
        $run.Report.Count | Should -Be 2
        $run.Report[1] | Should -Match 'The run starts no worker\.$'
        $script:h.comments.Count | Should -Be $before
        $script:h.steps | Should -Be 0
        # Nothing to start is a green run; a Not known read is a red run.
        $run.ExitCode | Should -Be $(if ($Exit) { $Exit } else { 0 })
    }

    It 'a run that started the agent ends green (exit code 0)' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        (Invoke-SfTestRun).ExitCode | Should -Be 0
    }

    It 'a run whose claim lost to another run ends green: nothing more to start' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $null = Invoke-SfTestRun
        (Invoke-SfTestRun).ExitCode | Should -Be 0
    }

    It 'the start script answers <Result>: the run ends red (exit code 1)' -ForEach @(@{ Result = 'refused' }, @{ Result = 'failed' }, @{ Result = 'not-known' }) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:answer = $Result
        $script:h.script = { param($inputJson) New-SfTestScriptAnswer -InputJson $inputJson -Result $script:answer -Reason 'GitHub refused the call.' }
        $run = Invoke-SfTestRun
        $run.ExitCode | Should -Be 1
        $run.Report -join ' ' | Should -Not -Match 'expired'
    }

    It 'a start script that exits with an error and writes no answer: the run ends red, with no end record' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.script = { param($inputJson) [pscustomobject]@{ ExitCode = 1; Json = $null } }
        $run = Invoke-SfTestRun
        $run.ExitCode | Should -Be 1
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'a start script whose path is not a .ps1 file under .factory/ ends red' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $reg = $script:h.files['.factory/work-types.json'] | ConvertFrom-Json -AsHashtable
        @($reg['workTypes'] | Where-Object { $_['key'] -ceq $script:copilot })[0]['scripts']['start'] = '.factory/work-types/copilot-coding-agent/start.sh'
        $script:h.files['.factory/work-types.json'] = $reg | ConvertTo-Json -Depth 20
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -Match 'is not a \.ps1 file under \.factory/\.'
        $run.ExitCode | Should -Be 1
        $script:h.steps | Should -Be 0
    }

    It 'the settings file cannot be read (HTTP 404): red, Not known, nothing posted, and no word about the token' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.files.Remove('.factory/settings.json')
        $run = Invoke-SfTestRun
        $run.ExitCode | Should -Be 1
        $run.Report[1] | Should -BeExactly 'Not known: the run could not read the settings file (.factory/settings.json). The run starts no worker.'
        $run.Report.Count | Should -Be 2
        $script:h.steps | Should -Be 0
    }

    It 'GitHub answers HTTP 401 at <Name>: red, no end record, and the log says the token can be expired or missing' -ForEach @(
        @{ Name = 'the read of the settings file'; Fail = 'settings' }
        @{ Name = 'the post of the claim'; Fail = 'claim' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.fail401 = $Fail
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $run.ExitCode | Should -Be 1
        $run.Report[-1] | Should -BeExactly 'GitHub answered HTTP 401. The secret FACTORY_COPILOT_START_TOKEN can hold a token that expired, or no token. Make a new token and save it in that secret.'
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        ($run.Report -join "`n").Contains($script:tokenValue) | Should -BeFalse
    }

    It 'the start script answers failed after HTTP 401: red, the end record with failed, and the log names the token' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.script = { param($inputJson) New-SfTestScriptAnswer -InputJson $inputJson -Result 'failed' -Reason 'GitHub refused the call that starts the Copilot cloud agent with HTTP 401. Check the token FACTORY_COPILOT_START_TOKEN and its expiry date.' }
        $run = Invoke-SfTestRun
        $run.ExitCode | Should -Be 1
        $run.Report[-1] | Should -Match '^GitHub answered HTTP 401\. '
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 1
    }

    It 'GH_TOKEN is <Name>: red, no call to GitHub, and the log names the secret' -ForEach @(
        @{ Name = 'empty'; Value = '' }
        @{ Name = 'blank'; Value = '   ' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        try {
            $env:GH_TOKEN = $Value
            $run = Invoke-SfTestRun
        }
        finally { $env:GH_TOKEN = $script:tokenValue }
        $run.Start | Should -BeFalse
        $run.ExitCode | Should -Be 1
        $run.Report | Should -Be @('Start: no', 'Not known: this run has no value in the secret FACTORY_COPILOT_START_TOKEN. The run starts no worker.')
        $script:h.calls | Should -Be 0
        $script:h.steps | Should -Be 0
    }

    It 'a work type that is not the Copilot cloud agent starts nothing, even with its own start record: <WorkType>' -ForEach @(
        @{ WorkType = 'claude-cloud-builder'; Words = 'The work type Claude cloud builder is not the Copilot cloud agent. The run starts no worker.' }
        @{ WorkType = 'copilot-code-review'; Words = 'The work type Copilot code review at Max is not the Copilot cloud agent. The run starts no worker.' }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody -WorkType $WorkType)
        $run = Invoke-SfTestRun -WorkType $WorkType
        $run.Start | Should -BeFalse
        $run.Report[1] | Should -BeExactly $Words
        $script:h.steps | Should -Be 0
    }

    It 'the start script answers <Result>: the run writes the end record with failed, as the owner, and the coordinator reads it' -ForEach @(@{ Result = 'refused' }, @{ Result = 'failed' }) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:answer = $Result
        $script:h.script = { param($inputJson) New-SfTestScriptAnswer -InputJson $inputJson -Result $script:answer -Reason 'GitHub refused the call.' }
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        $ends = @($script:h.comments | Where-Object { ([string]$_.body).StartsWith('end worker ') })
        $ends.Count | Should -Be 1
        $ends[0].user.login | Should -BeExactly 'contoso-owner'
        [string]$ends[0].body | Should -Match 'GitHub refused the call\.'
        $workers = InModuleScope SoftwareFactory -Parameters @{ c = @($script:h.comments | ForEach-Object { Copy-SfTestValue $_ }); st = $script:settingsText } {
            param($c, $st)
            $settings = Read-SfTargetSettings -Json $st
            (Get-SfJobWorkers -Comments $c -CoordinatorSources @(@($settings.trustedSources) | Where-Object { $_['kind'] -ceq 'coordinator' }) -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners))).Workers
        }
        @($workers).Count | Should -Be 1
        @($workers)[0]['state'] | Should -BeExactly 'failed'
    }

    It 'a start script answer that is Not known writes no end record' {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody)
        $script:h.script = { param($inputJson) New-SfTestScriptAnswer -InputJson $inputJson -Result 'not-known' -Reason 'GitHub did not answer.' }
        $run = Invoke-SfTestRun
        $run.Start | Should -BeFalse
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }
}

Describe 'who added the label: only an owner or the coordinator gets the token (Test-SfCopilotStartSender)' {
    BeforeAll {
        # The settings with three different logins, so each rule can fail
        # alone: the owner, the coordinator source and a reviewer source.
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        $doc['owners'] = @('contoso-owner')
        foreach ($s in $doc['trustedSources']) {
            if ($s['kind'] -ceq 'coordinator') { $s['login'] = 'contoso-coordinator' }
            else { $s['login'] = 'contoso-reviewer' }
        }
        $script:senderSettings = Join-Path $TestDrive 'sender-settings.json'
        [System.IO.File]::WriteAllText($script:senderSettings, ($doc | ConvertTo-Json -Depth 20))
    }

    It 'the sample settings with three logins is a valid settings file' {
        { InModuleScope SoftwareFactory -Parameters @{ t = [System.IO.File]::ReadAllText($script:senderSettings) } { param($t) $null = Read-SfTargetSettings -Json $t } } | Should -Not -Throw
    }

    It 'allows <Login>: <Name>' -ForEach @(
        @{ Name = 'an owner'; Login = 'contoso-owner' }
        @{ Name = 'the login of the coordinator source'; Login = 'contoso-coordinator' }
    ) {
        $check = Test-SfCopilotStartSender -SettingsPath $script:senderSettings -Login $Login
        $check.Allowed | Should -BeTrue
        $check.ExitCode | Should -Be 0
        $check.Report | Should -Be @("$Login added the label. The run starts the next step.")
    }

    It 'refuses <Login>, and the run stays green: <Name>' -ForEach @(
        @{ Name = 'an account that can only add labels'; Login = 'contoso-triage' }
        @{ Name = 'the login of a reviewer source'; Login = 'contoso-reviewer' }
        @{ Name = 'an owner login in another case (logins compare with their case, as the trusted sources do)'; Login = 'Contoso-Owner' }
    ) {
        $check = Test-SfCopilotStartSender -SettingsPath $script:senderSettings -Login $Login
        $check.Allowed | Should -BeFalse
        $check.ExitCode | Should -Be 0
        $check.Report | Should -Be @('Start: no', "$Login added the label. That account is not an owner or the coordinator. The run does not use the token and starts no worker.")
    }

    It 'Not known, and a red run: <Name>' -ForEach @(
        @{ Name = 'no sender'; Login = ''; File = 'good'; Words = 'Not known: the event names no account that added the label.' }
        @{ Name = 'no settings file'; Login = 'contoso-owner'; File = 'none'; Words = 'Not known: the run could not read the settings file (.factory/settings.json).' }
        @{ Name = 'a settings file that is not valid'; Login = 'contoso-owner'; File = 'bad'; Words = 'Not known: the run could not read the settings file (.factory/settings.json).' }
    ) {
        $path = switch ($File) {
            'good' { $script:senderSettings }
            'none' { Join-Path $TestDrive 'no-such-settings.json' }
            'bad' { $b = Join-Path $TestDrive 'bad-settings.json'; [System.IO.File]::WriteAllText($b, '{ "schemaVersion": 1 }'); $b }
        }
        $check = Test-SfCopilotStartSender -SettingsPath $path -Login $Login
        $check.Allowed | Should -BeFalse
        $check.ExitCode | Should -Be 1
        $check.Report | Should -Be @('Start: no', "$Words The run does not use the token and starts no worker.")
    }
}

Describe 'kill and resume: a run stopped at any point never assigns the job ticket twice (hard rule 3)' {
    It 'the run without a stop takes 2 steps (the claim, the start script), so each stop point below is real' {
        $h = New-SfTestHub
        Use-SfTestHub -Hub $h
        $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody)
        $null = Invoke-SfTestRun
        $h.steps | Should -Be 2
    }

    It 'the run stops at step <KillAt>: later runs end with <Started> assignment and one claim' -ForEach @(
        @{ KillAt = 1; Started = 1 }
        @{ KillAt = 2; Started = 0 }
    ) {
        $h = New-SfTestHub
        Use-SfTestHub -Hub $h
        $null = Add-SfTestComment -Hub $h -Body (New-SfTestStartBody)
        $script:assigned = 0
        $h.script = { param($j) $script:assigned++; New-SfTestScriptAnswer -InputJson $j -Result 'started' }
        $h.killAt = $KillAt
        $null = Invoke-SfTestRun
        $h.dead = $false
        $h.killAt = 0
        $states = foreach ($n in 1..3) {
            $null = Invoke-SfTestRun
            (@(Get-SfTestFirstLines -Hub $h -Prefix 'claim worker ').Count, $script:assigned) -join '/'
        }
        $script:assigned | Should -Be $Started
        @(Get-SfTestFirstLines -Hub $h -Prefix 'claim worker ').Count | Should -Be 1
        @($states | Sort-Object -Unique).Count | Should -Be 1
    }
}

Describe 'the script templates of the Copilot cloud agent' {
    BeforeAll {
        # A stub module in place of the factory module: the child pwsh then
        # cannot reach GitHub, whatever the template does. The stub records
        # each call to the factory command.
        $script:stubDir = Join-Path $TestDrive 'stub'
        $null = New-Item -ItemType Directory -Path $script:stubDir -Force
        $script:stubLog = Join-Path $script:stubDir 'calls.txt'
        $stubText = @'
function Invoke-SfCopilotAgentScript {
    param([string]$Script, [string]$WorkType, [string]$InputPath, [string]$ResultPath)
    [System.IO.File]::AppendAllText($env:SF_TEST_STUB_LOG, "$Script|$WorkType|$([System.IO.File]::Exists($InputPath))|$ResultPath`n")
    [System.IO.File]::WriteAllText($ResultPath, 'stub')
    0
}
Export-ModuleMember -Function Invoke-SfCopilotAgentScript
'@
        [System.IO.File]::WriteAllText((Join-Path $script:stubDir 'stub.psm1'), $stubText)
        function Invoke-SfTestTemplate {
            param([string]$Name, [string]$InputJson, [string]$ModulePath)
            InModuleScope SoftwareFactory -Parameters @{ t = (Get-SfTestTemplate $Name); i = $InputJson; m = $ModulePath; l = $script:stubLog } {
                param($t, $i, $m, $l)
                Invoke-SfWorkerScript -ScriptText $t -InputJson $i -TimeoutSeconds 60 -Environment @{ SF_MODULE_PATH = $m; SF_TEST_STUB_LOG = $l }
            }
        }
    }

    It 'the catalogue names each template: start, status and stop' {
        $entry = @((InModuleScope SoftwareFactory { Get-SfBootstrapCatalog }).workTypes | Where-Object { $_.key -ceq $script:copilot })
        $entry.Count | Should -Be 1
        foreach ($name in 'start', 'status', 'stop') {
            $entry[0].scripts[$name] | Should -BeExactly ".factory/work-types/$script:copilot/$name.ps1"
            Test-Path -LiteralPath (Join-Path $script:templateDir "$name.ps1") | Should -BeTrue
        }
    }

    It '<Name> imports the module of SF_MODULE_PATH and calls the factory command with its own script and work type' -ForEach @(
        @{ Name = 'start' }, @{ Name = 'status' }, @{ Name = 'stop' }
    ) {
        if (Test-Path -LiteralPath $script:stubLog) { Remove-Item -LiteralPath $script:stubLog }
        $answer = Invoke-SfTestTemplate -Name $Name -InputJson (New-SfTestInputJson -Script $Name) -ModulePath (Join-Path $script:stubDir 'stub.psm1')
        $answer.ExitCode | Should -Be 0
        $answer.Json | Should -BeExactly 'stub'
        $lines = @([System.IO.File]::ReadAllLines($script:stubLog))
        $lines.Count | Should -Be 1
        $parts = $lines[0].Split('|')
        $parts[0] | Should -BeExactly $Name
        $parts[1] | Should -BeExactly $script:copilot
        $parts[2] | Should -BeExactly 'True'
    }

    It '<Name> exits with 1 when the module cannot be imported, and writes no result' -ForEach @(
        @{ Name = 'start' }, @{ Name = 'status' }, @{ Name = 'stop' }
    ) {
        $answer = Invoke-SfTestTemplate -Name $Name -InputJson (New-SfTestInputJson -Script $Name) -ModulePath (Join-Path $TestDrive 'no-such-module.psd1')
        $answer.ExitCode | Should -Be 1
        $answer.Json | Should -BeNullOrEmpty
    }
}

Describe 'the workflow template factory-copilot-start.yml' {
    BeforeAll {
        $script:wf = InModuleScope SoftwareFactory { Get-SfCopilotStartWorkflowText }
        $script:wfFile = [System.IO.File]::ReadAllText($script:workflowPath) -replace "`r`n", "`n"
        function Get-SfTestRunBlocks {
            <# The lines of each run: block of the workflow. #>
            param([string]$Text)
            $lines = $Text.Split("`n")
            $blocks = [System.Collections.Generic.List[string]]::new()
            for ($i = 0; $i -lt $lines.Count; $i++) {
                if ($lines[$i] -match '^(\s*)run: \|\s*$') {
                    $indent = $Matches[1].Length
                    $body = [System.Collections.Generic.List[string]]::new()
                    for ($j = $i + 1; $j -lt $lines.Count; $j++) {
                        if ($lines[$j].Trim() -and ($lines[$j].Length - $lines[$j].TrimStart().Length) -le $indent) { break }
                        $body.Add($lines[$j])
                    }
                    $blocks.Add(($body -join "`n"))
                }
            }
            $blocks.ToArray()
        }
        function Get-SfTestJobs {
            <# The text of each job under jobs:, by its key, in file order. #>
            param([string]$Text)
            $body = $Text.Substring($Text.IndexOf("`njobs:`n") + 7)
            $jobs = [ordered]@{}
            $name = $null
            foreach ($line in $body.Split("`n")) {
                if ($line -match '^  ([a-z][a-z0-9-]*):\s*$') { $name = $Matches[1]; $jobs[$name] = ''; continue }
                if ($name) { $jobs[$name] += $line + "`n" }
            }
            $jobs
        }
    }

    It 'the text is the template file, with LF line ends, and the label of the start label writer' {
        $script:wf.Contains("`r") | Should -BeFalse
        $label = InModuleScope SoftwareFactory { Get-SfCopilotAgentStartLabel }
        $script:wf | Should -Match ([regex]::Escape("github.event.label.name == '$label'"))
        $script:wfFile.Contains('<start-label>') | Should -BeTrue -Because 'the label is written once, by the module'
        $script:wf.Contains('<start-label>') | Should -BeFalse
    }

    It 'runs only on an issue label event' {
        $on = [regex]::Match($script:wf, '(?ms)^on:\n(.*?)\n(?=\S)').Groups[1].Value
        $on | Should -Not -BeNullOrEmpty
        @($on.Split("`n") | Where-Object { $_ -match '^  \S' }) | Should -Be @('  issues:')
        $on | Should -Match '(?m)^    types: \[labeled\]$'
    }

    It 'the job token has contents: read and nothing more' {
        $perm = [regex]::Match($script:wf, '(?ms)^permissions:\n(.*?)\n(?=\S)').Groups[1].Value
        @($perm.Split("`n") | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }) | Should -Be @('  contents: read')
        @([regex]::Matches($script:wf, '(?m)^\s*permissions:')).Count | Should -Be 1 -Because 'no job widens the permissions'
    }

    It 'the token secret is named once, in the env of the one step that runs the command' {
        @([regex]::Matches($script:wf, 'secrets\.')).Count | Should -Be 1
        $script:wf | Should -Match '(?m)^          GH_TOKEN: \$\{\{ secrets\.FACTORY_COPILOT_START_TOKEN \}\}$'
        $script:wf | Should -Not -Match 'github\.token'
        # The checkout keeps no credential in the folder.
        $script:wf | Should -Match '(?m)^          persist-credentials: false$'
    }

    It 'every action is pinned by a full commit SHA, with its version as a comment' {
        $uses = @([regex]::Matches($script:wf, '(?m)^\s*(?:-\s*)?uses:\s*(\S+)(.*)$'))
        $uses.Count | Should -BeGreaterThan 0
        foreach ($u in $uses) {
            $u.Groups[1].Value | Should -Match '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[0-9a-f]{40}$'
            $u.Groups[2].Value | Should -Match '^\s*#\s*v\d'
        }
    }

    It 'the job check holds the sender step, with no environment and no token; only its answer true lets the job start run' {
        $jobs = Get-SfTestJobs -Text $script:wf
        @($jobs.Keys) | Should -Be @('check', 'start')
        $check = $jobs['check']
        $check | Should -Match 'Test-SfCopilotStartSender'
        $check | Should -Match '(?m)^        id: sender$'
        $check | Should -Not -Match 'secrets\.|GH_TOKEN|environment:'
        $check | Should -Match '(?m)^          SF_SENDER: \$\{\{ github\.event\.sender\.login \}\}$'
        $check | Should -Match '(?m)^      allowed: \$\{\{ steps\.sender\.outputs\.allowed \}\}$'
        $start = $jobs['start']
        $start | Should -Match 'Invoke-SfCopilotAgentStart'
        $start | Should -Match '(?m)^    needs: check$'
        $start | Should -Match '(?m)^    if: needs\.check\.outputs\.allowed == ''true''$'
        # Each job checks out the settings file and the module copy.
        @([regex]::Matches($script:wf, '(?m)^          sparse-checkout: \.factory$')).Count | Should -Be 2
    }

    It 'the token is a secret of the environment factory-copilot-start: only the job that references it names the secret' {
        $jobs = Get-SfTestJobs -Text $script:wf
        $env = InModuleScope SoftwareFactory { Get-SfCopilotStartEnvironmentName }
        $jobs['start'] | Should -Match ('(?m)^    environment: ' + [regex]::Escape($env) + '$')
        $jobs['start'] | Should -Match 'secrets\.FACTORY_COPILOT_START_TOKEN'
        foreach ($name in @($jobs.Keys | Where-Object { $_ -cne 'start' })) { $jobs[$name] | Should -Not -Match 'secrets\.' }
        # The environment is set on the job, never only on a step.
        @([regex]::Matches($script:wf, '(?m)^\s*environment:')).Count | Should -Be 1
    }
    It 'the sender step writes allowed=true only when the check allows, and ends with the exit code of the check' {
        $blocks = @(Get-SfTestRunBlocks -Text $script:wf)
        $check = @($blocks | Where-Object { $_ -match 'Test-SfCopilotStartSender' })[0]
        $check | Should -Match 'Test-SfCopilotStartSender -SettingsPath \./\.factory/settings\.json -Login \$env:SF_SENDER'
        $check | Should -Match 'if \(\$check\.Allowed -eq \$true\) \{ ''allowed=true'' \| Add-Content -LiteralPath \$env:GITHUB_OUTPUT \}'
        $check | Should -Match '(?m)^\s*exit \$check\.ExitCode\s*$'
    }

    It 'the start step ends with the exit code of the run, so a run that is Not known or failed is red' {
        $blocks = @(Get-SfTestRunBlocks -Text $script:wf)
        $start = @($blocks | Where-Object { $_ -match 'Invoke-SfCopilotAgentStart' })[0]
        $start | Should -Match '(?m)^\s*exit \$run\.ExitCode\s*$'
    }

    It 'no run: block holds event text: the issue number reaches the command only through an environment variable' {
        $blocks = @(Get-SfTestRunBlocks -Text $script:wf)
        $blocks.Count | Should -Be 2
        foreach ($b in $blocks) { $b | Should -Not -Match '\$\{\{' }
        ($blocks -join "`n") | Should -Match 'Invoke-SfCopilotAgentStart -Repository \$env:SF_REPOSITORY -Issue \$env:SF_EVENT_ISSUE -WorkType copilot-coding-agent'
        $script:wf | Should -Match '(?m)^          SF_EVENT_ISSUE: \$\{\{ github\.event\.issue\.number \}\}$'
        # The workflow reads no pull request and no text of the issue.
        $script:wf | Should -Not -Match 'pull_request|issue\.title|issue\.body|comment\.body|head_ref'
    }

    It 'one run at a time for each job ticket, and a run in progress is never cancelled' {
        $script:wf | Should -Match '(?m)^  group: factory-copilot-start-\$\{\{ github\.repository \}\}-\$\{\{ github\.event\.issue\.number \}\}$'
        $script:wf | Should -Match '(?m)^  cancel-in-progress: false$'
        $script:wf | Should -Match '(?m)^    timeout-minutes: \d+$'
    }

    It 'the work type in the run is the one entry of the catalogue that is the Copilot cloud agent' {
        $key = InModuleScope SoftwareFactory { @((Get-SfBootstrapCatalog).workTypes | Where-Object { Test-SfCopilotAgentWorkType -Entry $_ })[0]['key'] }
        $script:wf | Should -Match ([regex]::Escape("-WorkType $key"))
    }
}
