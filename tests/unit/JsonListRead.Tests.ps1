#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-JSON-LIST-READ-1: ConvertFrom-Json gives the one object of a JSON list
# with one object in it, unless it gets -NoEnumerate. So a reader took a
# stored document wrapped in a list as the document itself. Each reader of a
# stored document is here, for each schema version it takes:
# - the document alone is read (so the refusal below is for the list);
# - a list with that one document in it is refused, or is Not known.
# The app's readers in JavaScript are in tests/js/app-data.test.js and
# tests/js/app-server.test.js.
BeforeDiscovery {
    $script:registryVersions = @(1, 2, 3, 5 | ForEach-Object { @{ Version = $_ } })
    $script:statusVersions = @(1, 2, 3, 4, 5, 6 | ForEach-Object { @{ Version = $_ } })
    $script:settingsVersions = @(2..10 | ForEach-Object { @{ Version = $_ } })
    $script:moveVersions = @(1..10 | ForEach-Object { @{ Version = $_ } })
}

BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    function Get-SfSample {
        param([string]$Name)
        [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas' 'samples' $Name))
    }
    function Get-SfListOfOne { param([string]$Json) "[$Json]" }

    function Get-SfRegistryText {
        <# The registry sample as one schema version: version 1 has no needs, agentFile, measuredBy or proof not-built, and only version 5 has timeLimitMinutes. #>
        param([int]$Version)
        $doc = Get-SfSample 'work-types.json' | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] = $Version
        if ($Version -lt 5) { foreach ($entry in $doc['workTypes']) { $entry.Remove('timeLimitMinutes') } }
        if ($Version -eq 1) {
            $doc['workTypes'] = @($doc['workTypes'] | Where-Object { $_['proof'] -cne 'not-built' })
            foreach ($entry in $doc['workTypes']) { foreach ($field in 'needs', 'agentFile', 'measuredBy') { $entry.Remove($field) } }
        }
        $doc | ConvertTo-Json -Depth 20
    }
    function Get-SfStatusText {
        <# The status sample as one schema version. #>
        param([int]$Version)
        $doc = Get-SfSample 'job-status.json' | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] = $Version
        if ($Version -lt 6) { $doc.Remove('ownerMerge') }
        if ($Version -lt 5) { $doc.Remove('staleHead') }
        if ($Version -lt 4) { foreach ($field in 'failedReadSince', 'readWaitAt') { $doc.Remove($field) } }
        if ($Version -lt 3) { $doc.Remove('doneMeans') }
        if ($Version -lt 2) { $doc.Remove('failedReadRuns') }
        $doc | ConvertTo-Json -Depth 10
    }
    function Get-SfStatusBody {
        param([string]$Json)
        $marker = InModuleScope SoftwareFactory { Get-SfJobStatusMarker }
        "State: Review.`n`n" + $marker.Start + "`n" + '```json' + "`n" + $Json + "`n" + '```' + "`n" + $marker.End + "`n"
    }
    function Get-SfSettingsText {
        <# The small settings sample as one schema version. Version 1 has no owners, controlIssue or versionInWork. #>
        param([int]$Version)
        $doc = Get-SfSample 'target-settings.minimal.json' | ConvertFrom-Json -AsHashtable
        $doc['schemaVersion'] = $Version
        if ($Version -eq 1) { foreach ($field in 'owners', 'controlIssue', 'versionInWork') { $doc.Remove($field) } }
        $doc | ConvertTo-Json -Depth 10
    }
    function New-SfFolder {
        param([hashtable]$Files = @{})
        $folder = Join-Path $TestDrive ('l-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($folder)
        foreach ($name in $Files.Keys) { [System.IO.File]::WriteAllText((Join-Path $folder $name), $Files[$name]) }
        $folder
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'a list of one: the files of the target and the status comment' {
    It 'the registry reader refuses a list with one version <Version> registry in it' -ForEach $registryVersions {
        $read = { param($j) InModuleScope SoftwareFactory -Parameters @{ j = $j } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j } }
        $text = Get-SfRegistryText -Version $Version
        (& $read $text).Result | Should -BeExactly 'ok'
        $list = & $read (Get-SfListOfOne $text)
        $list.Result | Should -BeExactly 'not-known'
        $list.Registry | Should -BeNullOrEmpty
        $list.Reason | Should -BeExactly 'Not known: the work-type registry is not one JSON object.'
    }

    It 'the status comment reader refuses a list with one version <Version> status in it' -ForEach $statusVersions {
        $read = { param($b) InModuleScope SoftwareFactory -Parameters @{ b = $b } { param($b) ConvertFrom-SfStatusComment -Body $b } }
        $text = Get-SfStatusText -Version $Version
        (& $read (Get-SfStatusBody $text)).Result | Should -BeExactly 'ok'
        $list = & $read (Get-SfStatusBody (Get-SfListOfOne $text))
        $list.Result | Should -BeExactly 'not-known'
        $list.Status | Should -BeNullOrEmpty
        $list.Reason | Should -BeExactly 'Not known: the status block is not one JSON object.'
    }

    It 'the settings reader refuses a list with one version <Version> settings file in it' -ForEach $settingsVersions {
        $text = Get-SfSettingsText -Version $Version
        (Read-SfTargetSettings -Json $text).owners | Should -Be 'contoso-owner'
        { Read-SfTargetSettings -Json (Get-SfListOfOne $text) } | Should -Throw -ExpectedMessage '*The settings file is not a JSON object.*'
    }

    It 'the merge proof takes no settings from a list with one version <Version> settings file in it' -ForEach $settingsVersions {
        $read = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) ConvertFrom-SfMergeProofSettingsFile -File @{ found = $true; text = $t } } }
        $text = Get-SfSettingsText -Version $Version
        (& $read $text).Read | Should -Not -BeNullOrEmpty
        $list = & $read (Get-SfListOfOne $text)
        $list.Document | Should -BeNullOrEmpty
        $list.Read | Should -BeNullOrEmpty
    }

    It 'the moves of the settings file refuse a list with one version <Version> settings file in it' -ForEach $moveVersions {
        $move = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' } }
        $text = Get-SfSettingsText -Version $Version
        ((& $move $text) | ConvertFrom-Json -AsHashtable)['schemaVersion'] | Should -Be 10
        { & $move (Get-SfListOfOne $text) } | Should -Throw -ExpectedMessage '*no schema version that the factory can move*'
    }

    It 'the bootstrap plan stops at a list with one version <Version> settings file in it' -ForEach @(@{ Version = 1 }, @{ Version = 10 }) {
        $plan = {
            param($t)
            $files = @{ 'README.md' = "# App`n"; '.factory/settings.json' = $t }
            $target = @{
                repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @($files.Keys); files = $files
                labels = @(); issues = @(); openBootstrapPullRequest = $null; bootstrapBranches = @(); ghLogin = 'contoso-owner'
            }
            InModuleScope SoftwareFactory -Parameters @{ t = $target } {
                param($t) New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $true; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude'; acceptUnproven = @('routines-coordinator', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') }
            }
        }
        $text = Get-SfSettingsText -Version $Version
        (& $plan $text).StopReasons | Should -BeNullOrEmpty
        $list = & $plan (Get-SfListOfOne $text)
        @($list.StopReasons) | Should -HaveCount 1
        $list.StopReasons[0] | Should -BeLike 'The settings file .factory/settings.json of contoso/app cannot be read.*is not a JSON object.*'
        @($list.Files) | Should -HaveCount 0
    }
}

Describe 'a list of one: the app snapshot' {
    It 'the snapshot shows a registry of version <Version> in a list as Not known, never as the registry' -ForEach $registryVersions {
        $read = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) (ConvertTo-SfAppDocumentRead -Read @{ result = 'ok'; text = $t } -Kind registry).Document } }
        $text = Get-SfRegistryText -Version $Version
        (& $read $text).result | Should -BeExactly 'ok'
        $list = & $read (Get-SfListOfOne $text)
        $list.result | Should -BeExactly 'not-known'
        $list.document | Should -BeNullOrEmpty
    }

    It 'the snapshot shows a settings file of version <Version> in a list as Not known, with no coordinator source' -ForEach $settingsVersions {
        $read = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) ConvertTo-SfAppDocumentRead -Read @{ result = 'ok'; text = $t } -Kind settings } }
        $text = Get-SfSettingsText -Version $Version
        (& $read $text).Document.result | Should -BeExactly 'ok'
        $list = & $read (Get-SfListOfOne $text)
        $list.Document.result | Should -BeExactly 'not-known'
        $list.Document.document | Should -BeNullOrEmpty
        $list.CoordinatorSources | Should -BeNullOrEmpty
    }

    It 'the snapshot tool does not write over a file that holds a list with one snapshot in it' {
        $text = Get-SfSample 'app-snapshot.json'
        $entry = ($text | ConvertFrom-Json -AsHashtable)['repositories'][0]
        $merge = { param($e, $n) InModuleScope SoftwareFactory -Parameters @{ e = $e; n = $n } { param($e, $n) Merge-SfAppSnapshot -ExistingJson $e -Entry (ConvertTo-SfAppPlainValue $n) } }
        ((& $merge $text $entry) | ConvertFrom-Json -AsHashtable)['schemaVersion'] | Should -Be 3
        { & $merge (Get-SfListOfOne $text) $entry } | Should -Throw -ExpectedMessage 'The snapshot file is not one JSON object. The tool does not write over it.'
    }

    It 'Start-SfApp refuses a list with one owner action in it' {
        $read = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) ConvertFrom-SfAppActionRequest -Body $t } }
        $text = Get-SfSample 'app-action.json'
        (& $read $text).Ok | Should -BeTrue
        $list = & $read (Get-SfListOfOne $text)
        $list.Ok | Should -BeFalse
        $list.Action | Should -BeNullOrEmpty
    }
}

Describe 'a list of one: the merge proof, the test run result and the answer of the decider' {
    It 'the guard refuses a list with one merge proof in it' {
        $text = Get-SfSample 'merge-proof.json'
        (Test-SfMergeAllowed -ProofJson $text | ConvertFrom-Json -AsHashtable)['decision'] | Should -BeExactly 'allow'
        (Test-SfMergeAllowed -ProofJson (Get-SfListOfOne $text) | ConvertFrom-Json -AsHashtable)['decision'] | Should -BeExactly 'refuse'
    }

    It 'the test run result reader refuses a list with one result in it' {
        $read = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) ConvertFrom-SfTestRunResult -Json $t } }
        $text = Get-SfSample 'test-run-result.json'
        (& $read $text).Result | Should -BeExactly 'ok'
        $list = & $read (Get-SfListOfOne $text)
        $list.Result | Should -BeExactly 'not-known'
        $list.Document | Should -BeNullOrEmpty
        $list.Reason | Should -BeExactly 'Not known: the test run result is not one JSON object.'
    }

    It 'the reader of the job facts refuses a list with one answer in it' {
        $read = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) ConvertFrom-SfJobFactsAnswer -Json $t -Issue 41 -Item 'SB-DEMO-1' } }
        $text = Get-SfSample 'job-facts-answer.json'
        (& $read $text).Scope | Should -BeExactly 'one-job'
        $list = & $read (Get-SfListOfOne $text)
        $list.Scope | Should -BeExactly 'not-sure'
        $list.Complexity | Should -BeExactly 'not-sure'
        $list.Risk | Should -BeExactly 'not-sure'
    }

    It 'the reader of the decider comments refuses a list with one answer in it' {
        $read = {
            param($t)
            $marker = InModuleScope SoftwareFactory { Get-SfJobFactsAnswerMarker }
            $made = [DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero)
            $comment = @{
                id = [long]10; user = @{ login = 'contoso-decider[bot]' }; performed_via_github_app = @{ slug = 'contoso-decider' }
                created_at = $made; updated_at = $made
                body = $marker.Start + "`n" + '```json' + "`n" + $t.Trim() + "`n" + '```' + "`n" + $marker.End
            }
            $sources = @(
                @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
                @{ kind = 'decider'; login = 'contoso-decider[bot]'; performedViaGitHubApp = 'contoso-decider' }
            )
            InModuleScope SoftwareFactory -Parameters @{ c = $comment; s = $sources; n = $made.AddMinutes(5) } {
                param($c, $s, $n)
                Get-SfJobFactsAnswer -Comments @($c) -Job 41 -Item 'SB-DEMO-1' -TrustedSources $s -Owners @('contoso-owner') -CoordinatorSources @($s[0]) -Now $n
            }
        }
        $text = Get-SfSample 'job-facts-answer.json'
        (& $read $text).Result | Should -BeExactly 'answer'
        $list = & $read (Get-SfListOfOne $text)
        $list.Result | Should -BeExactly 'not-known'
        $list.Text | Should -BeNullOrEmpty
    }
}

Describe 'a list of one: the documents of a worker' {
    It 'the PC worker script refuses a list with one input in it' {
        $read = { param($t) InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) Test-SfPcWorkerScriptInput -Json $t -Script start } }
        $text = Get-SfSample 'worker-script-input.json'
        (& $read $text)['job'] | Should -Be 7
        & $read (Get-SfListOfOne $text) | Should -BeNullOrEmpty
    }

    It 'the result reader refuses a list with one <What> in it' -ForEach @(
        @{ What = 'result'; ListInput = $false; Want = '*the result of the start script is not one JSON object.' }
        @{ What = 'input'; ListInput = $true; Want = '*the script input does not match the worker-script-input schema*' }
    ) {
        $read = { param($t, $i) InModuleScope SoftwareFactory -Parameters @{ t = $t; i = $i } { param($t, $i) ConvertFrom-SfWorkerScriptResult -Json $t -ExitCode 0 -InputJson $i } }
        $inputText = Get-SfSample 'worker-script-input.json'
        $in = $inputText | ConvertFrom-Json -AsHashtable
        $doc = [ordered]@{ schemaVersion = 1 }
        foreach ($field in 'script', 'workType', 'job', 'kind', 'round', 'startCommit') { $doc[$field] = $in[$field] }
        $doc['result'] = 'started'
        $text = $doc | ConvertTo-Json
        (& $read $text $inputText).Result | Should -BeExactly 'ok'
        $list = if ($ListInput) { & $read $text (Get-SfListOfOne $inputText) } else { & $read (Get-SfListOfOne $text) $inputText }
        $list.Result | Should -BeExactly 'not-known'
        $list.Document | Should -BeNullOrEmpty
        $list.Reason | Should -BeLike $Want
    }

    It 'worker.json: a list with one worker process in it is not-known' {
        $read = { param($f) InModuleScope SoftwareFactory -Parameters @{ f = $f } { param($f) Read-SfPcWorkerRecord -Folder $f } }
        $text = '{ "id": 4242, "startTicks": 639003000000000000, "tool": "claude-code" }'
        (& $read (New-SfFolder @{ 'worker.json' = $text })).Id | Should -Be 4242
        & $read (New-SfFolder @{ 'worker.json' = (Get-SfListOfOne $text) }) | Should -BeExactly 'not-known'
    }

    It 'exit.json: a list with one exit code in it is not-known, never exit code 0' {
        $read = { param($f) InModuleScope SoftwareFactory -Parameters @{ f = $f } { param($f) Read-SfPcWorkerExit -Folder $f } }
        & $read (New-SfFolder @{ 'exit.json' = '{ "exitCode": 0 }' }) | Should -Be 0
        & $read (New-SfFolder @{ 'exit.json' = '[{ "exitCode": 0 }]' }) | Should -BeExactly 'not-known'
    }

    It 'start-record.json: a list with one start record in it gives no start record' {
        $read = { param($f) InModuleScope SoftwareFactory -Parameters @{ f = $f } { param($f) Read-SfPcStartRecordFile -Folder $f -Job 7 } }
        $text = '{ "job": 7, "startRecord": 5001 }'
        & $read (New-SfFolder @{ 'start-record.json' = $text }) | Should -Be 5001
        & $read (New-SfFolder @{ 'start-record.json' = (Get-SfListOfOne $text) }) | Should -BeNullOrEmpty
    }

    It 'worker-command.json: the wrapper runs no tool from a list with one command in it' {
        # The real wrapper in a real local process. The tool is pwsh, which
        # writes one file: the file says that the tool ran.
        $pwsh = [System.Environment]::ProcessPath
        $run = {
            param([bool]$InList)
            $folder = New-SfFolder @{ 'run-worker.ps1' = (InModuleScope SoftwareFactory { Get-SfPcWorkerWrapperText }) }
            $ran = Join-Path $folder 'ran.txt'
            $command = [ordered]@{ filePath = $pwsh; arguments = @('-NoProfile', '-NonInteractive', '-Command', "[System.IO.File]::WriteAllText('$ran', 'ran')"); workingDirectory = $folder } | ConvertTo-Json -Depth 5
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker-command.json'), $(if ($InList) { Get-SfListOfOne $command } else { $command }))
            $null = & $pwsh -NoProfile -NonInteractive -File (Join-Path $folder 'run-worker.ps1')
            [pscustomobject]@{ Ran = [System.IO.File]::Exists($ran); Exit = ([System.IO.File]::ReadAllText((Join-Path $folder 'exit.json')) | ConvertFrom-Json).exitCode; Log = [System.IO.File]::ReadAllText((Join-Path $folder 'worker.log')) }
        }
        $alone = & $run $false
        $alone.Ran | Should -BeTrue
        $alone.Exit | Should -Be 0
        $list = & $run $true
        $list.Ran | Should -BeFalse
        $list.Exit | Should -Be 1
        $list.Log | Should -Match 'The wrapper could not run the tool: worker-command.json is not one JSON object\.'
    }
}
