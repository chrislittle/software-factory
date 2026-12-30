#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKTYPE-SCRIPTS-1 (design section 7, How a worker starts): one contract
# for the start, status and stop scripts of a work type, and a check that
# every work type that is on has its three scripts in the target.
#
# The contract: the part that runs a script writes one input document (schema
# worker-script-input) from the coordinator's start record, and reads one
# result document (schema worker-script-result) and the exit code. A result
# that cannot be read is Not known, never a pass and never a fail (CLAUDE.md
# hard rule 13). Nothing here runs a script or calls GitHub.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:sampleDir = Join-Path $script:repoRoot 'schemas/samples'
    function Get-SfSampleText { param([string]$Name) [System.IO.File]::ReadAllText((Join-Path $script:sampleDir $Name)) }

    $script:commitA = 'a' * 40
    $script:commitB = 'b' * 40

    function New-SfTestStartRecord {
        <# A start record as the coordinator writes and reads it (its own writer and reader). #>
        param([string]$Kind = 'builder', [int]$Round = 1, [string]$StartCommit = '', [string]$WorkType = 'claude-code-pc-builder', [string]$RulesCommit = '', [long]$Issue = 7)
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; w = $WorkType; u = $RulesCommit; i = $Issue } {
            param($k, $r, $c, $w, $u, $i)
            $body = New-SfWorkerStartRecord -Issue $i -Item 'SB-EXAMPLE-1' -Kind $k -Round $r -StartCommit $c -WorkType $w -StartScript ".factory/work-types/$w/start.ps1" -RulesCommit $u
            ConvertFrom-SfWorkerStartRecord -Body $body
        }
    }

    function New-SfTestInput {
        param([string]$Script = 'start', [System.Collections.IDictionary]$StartRecord = (New-SfTestStartRecord), [long]$Job = 7)
        InModuleScope SoftwareFactory -Parameters @{ s = $Script; rec = $StartRecord; j = $Job } {
            param($s, $rec, $j)
            New-SfWorkerScriptInput -ScriptName $s -Repository 'contoso/target' -Job $j -StartRecord $rec
        }
    }

    function Read-SfTestResult {
        param([AllowNull()][string]$Json, [AllowNull()]$ExitCode, [string]$InputJson)
        InModuleScope SoftwareFactory -Parameters @{ j = $Json; e = $ExitCode; i = $InputJson } {
            param($j, $e, $i)
            ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode $e -InputJson $i
        }
    }

    function New-SfTestResultJson {
        <# A result that answers -InputJson, with -Result, and then -Change on the document. #>
        param([string]$InputJson, [string]$Result = 'started', [scriptblock]$Change)
        $in = $InputJson | ConvertFrom-Json -AsHashtable
        $doc = [ordered]@{ schemaVersion = 1; script = $in.script; workType = $in.workType; job = $in.job; kind = $in.kind; round = $in.round; startCommit = $in.startCommit; result = $Result }
        if ($Change) { & $Change $doc }
        $doc | ConvertTo-Json -Depth 5
    }

    function New-SfTestRegistry {
        <# The sample registry through its reader, after -Change on the document. #>
        param([scriptblock]$Change)
        $doc = (Get-SfSampleText 'work-types.json') | ConvertFrom-Json -AsHashtable
        if ($Change) { & $Change $doc }
        $json = $doc | ConvertTo-Json -Depth 20
        $read = InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        if ($read.Result -ne 'ok') { throw "The test registry is refused: $($read.Reason)" }
        $read.Registry
    }

    function Get-SfTestScriptPaths {
        <# Every script path that the registry names, for every entry. #>
        param([System.Collections.IDictionary]$Registry)
        @(foreach ($e in @($Registry['workTypes'])) { foreach ($n in 'start', 'status', 'stop') { [string]$e['scripts'][$n] } })
    }

    function Get-SfTestProblems {
        param([System.Collections.IDictionary]$Registry, [AllowEmptyCollection()][string[]]$Paths)
        InModuleScope SoftwareFactory -Parameters @{ r = $Registry; l = $Paths } { param($r, $l) @(Get-SfWorkTypeScriptProblem -Registry $r -Paths $l) }
    }

    # A bootstrap target with one file, as the bootstrap tests give it.
    function New-SfTestTarget {
        param([string[]]$Paths = @('README.md'), [hashtable]$Files = @{ 'README.md' = "# A`n" })
        @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = $Paths; files = $Files; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'The worker script input (schema worker-script-input)' {

    It 'gives a builder''s start record as a document that the schema accepts' {
        $json = New-SfTestInput -Script 'start' -StartRecord (New-SfTestStartRecord -Kind builder -Round 2 -StartCommit $script:commitA -WorkType 'claude-cloud-builder' -Issue 31) -Job 31
        $doc = $json | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 1
        $doc.script | Should -Be 'start'
        $doc.repository | Should -Be 'contoso/target'
        $doc.job | Should -Be 31
        $doc.workType | Should -Be 'claude-cloud-builder'
        $doc.kind | Should -Be 'builder'
        $doc.round | Should -Be 2
        $doc.startCommit | Should -Be $script:commitA
        $doc.rulesCommit | Should -BeNullOrEmpty
        $doc.Contains('rulesCommit') | Should -BeTrue
        $doc.branch | Should -Be 'factory/job-31'
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/worker-script-input.schema.json'))
        Test-Json -Json $json -Schema $schema | Should -BeTrue
    }

    It 'carries the rules commit of a <Kind>, and the start commit apart from it' -ForEach @(
        @{ Kind = 'reviewer'; WorkType = 'claude-reviewer' }
        @{ Kind = 'security-reviewer'; WorkType = 'claude-security-reviewer' }
    ) {
        $rec = New-SfTestStartRecord -Kind $Kind -StartCommit $script:commitA -RulesCommit $script:commitB -WorkType $WorkType
        $doc = (New-SfTestInput -Script 'status' -StartRecord $rec) | ConvertFrom-Json -AsHashtable
        $doc.kind | Should -Be $Kind
        $doc.script | Should -Be 'status'
        $doc.startCommit | Should -Be $script:commitA
        $doc.rulesCommit | Should -Be $script:commitB
    }

    It 'writes a null start commit when the job branch has no commit' {
        $doc = (New-SfTestInput) | ConvertFrom-Json -AsHashtable
        $doc.Contains('startCommit') | Should -BeTrue
        $doc.startCommit | Should -BeNullOrEmpty
    }

    It 'refuses a <Kind> start record with no rules commit, as Not known' -ForEach @(
        @{ Kind = 'reviewer' }
        @{ Kind = 'security-reviewer' }
    ) {
        $rec = [ordered]@{ kind = $Kind; round = 1; startCommit = $script:commitA; workType = 'claude-reviewer'; rulesCommit = $null }
        { New-SfTestInput -StartRecord $rec } | Should -Throw -ExpectedMessage 'Not known:*no rules commit*'
    }

    It 'refuses a builder start record that has a rules commit' {
        $rec = [ordered]@{ kind = 'builder'; round = 1; startCommit = $script:commitA; workType = 'claude-code-pc-builder'; rulesCommit = $script:commitB }
        { New-SfTestInput -StartRecord $rec } | Should -Throw -ExpectedMessage 'Not known:*'
    }

    It 'refuses a start record with a field the schema refuses: <Case>' -ForEach @(
        @{ Case = 'a round of 4'; Field = 'round'; Value = 4 }
        @{ Case = 'a short commit id'; Field = 'startCommit'; Value = 'abc1234' }
        @{ Case = 'a work type that is not a key'; Field = 'workType'; Value = 'Claude Code' }
        @{ Case = 'a kind with no start record'; Field = 'kind'; Value = 'decider' }
    ) {
        $rec = [ordered]@{ kind = 'builder'; round = 1; startCommit = $script:commitA; workType = 'claude-code-pc-builder'; rulesCommit = $null }
        $rec[$Field] = $Value
        { New-SfTestInput -StartRecord $rec } | Should -Throw -ExpectedMessage 'Not known:*'
    }

    It 'has the samples that the writer gives for the same start records' {
        $made = (New-SfTestInput -Script 'start' -StartRecord (New-SfTestStartRecord)) | ConvertFrom-Json -AsHashtable
        $sample = (Get-SfSampleText 'worker-script-input.json') | ConvertFrom-Json -AsHashtable
        ($made | ConvertTo-Json -Depth 5) | Should -Be ($sample | ConvertTo-Json -Depth 5)
        $rec = New-SfTestStartRecord -Kind reviewer -Round 2 -StartCommit $script:commitA -RulesCommit $script:commitB -WorkType 'claude-reviewer'
        $made = (New-SfTestInput -Script 'status' -StartRecord $rec) | ConvertFrom-Json -AsHashtable
        $sample = (Get-SfSampleText 'worker-script-input.reviewer.json') | ConvertFrom-Json -AsHashtable
        ($made | ConvertTo-Json -Depth 5) | Should -Be ($sample | ConvertTo-Json -Depth 5)
    }

    It 'names the kinds of the start record, in both schemas and in the check' {
        $kinds = InModuleScope SoftwareFactory { @(Get-SfWorkerScriptKind) }
        $kinds | Should -Be @('builder', 'reviewer', 'security-reviewer')
        foreach ($name in 'worker-script-input', 'worker-script-result') {
            $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "schemas/$name.schema.json")) | ConvertFrom-Json -AsHashtable
            @($schema.properties.kind.enum) | Should -Be $kinds -Because $name
        }
    }
}

Describe 'The worker script result (schema worker-script-result)' {

    BeforeAll {
        $script:startInput = New-SfTestInput -Script 'start' -StartRecord (New-SfTestStartRecord -StartCommit $script:commitA)
        $script:statusInput = New-SfTestInput -Script 'status' -StartRecord (New-SfTestStartRecord -StartCommit $script:commitA)
        $script:stopInput = New-SfTestInput -Script 'stop' -StartRecord (New-SfTestStartRecord -StartCommit $script:commitA)
    }

    It 'reads the result <Result> of the <Script> script' -ForEach @(
        @{ Script = 'start'; Result = 'started' }
        @{ Script = 'start'; Result = 'already-running' }
        @{ Script = 'start'; Result = 'refused'; Reason = 'The rules commit is not on the default branch.' }
        @{ Script = 'start'; Result = 'failed'; Reason = 'Claude Code did not start.' }
        @{ Script = 'start'; Result = 'not-known'; Reason = 'The script could not read the process list.' }
        @{ Script = 'status'; Result = 'running' }
        @{ Script = 'status'; Result = 'finished' }
        @{ Script = 'status'; Result = 'failed'; Reason = 'The process ended with exit code 1.' }
        @{ Script = 'status'; Result = 'not-running' }
        @{ Script = 'stop'; Result = 'stopped' }
        @{ Script = 'stop'; Result = 'not-running' }
    ) {
        $in = @{ start = $script:startInput; status = $script:statusInput; stop = $script:stopInput }[$Script]
        $why = $Reason
        $json = New-SfTestResultJson -InputJson $in -Result $Result -Change { param($d) if ($why) { $d.reason = $why } }
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson $in
        $read.Result | Should -Be 'ok' -Because $read.Reason
        $read.Document.result | Should -Be $Result
        $read.Document.script | Should -Be $Script
        $read.Reason | Should -BeNullOrEmpty
    }

    It 'reads the samples against the inputs they answer' {
        $read = Read-SfTestResult -Json (Get-SfSampleText 'worker-script-result.json') -ExitCode 0 -InputJson (Get-SfSampleText 'worker-script-input.json')
        $read.Result | Should -Be 'ok' -Because $read.Reason
        $read.Document.workerId | Should -Be '4242'
        $read = Read-SfTestResult -Json (Get-SfSampleText 'worker-script-result.status.json') -ExitCode 0 -InputJson (Get-SfSampleText 'worker-script-input.reviewer.json')
        $read.Result | Should -Be 'ok' -Because $read.Reason
        $read.Document.result | Should -Be 'not-known'
    }

    It 'says Not known for a good document with <Case>' -ForEach @(
        @{ Case = 'no exit code'; Code = $null; Words = 'gave no exit code' }
        @{ Case = 'exit code 1'; Code = 1; Words = 'failed, with exit code 1' }
        @{ Case = 'exit code 2'; Code = 2; Words = 'refused its input, with exit code 2' }
        @{ Case = 'exit code 3'; Code = 3; Words = 'failed, with exit code 3' }
        @{ Case = 'exit code -1'; Code = -1; Words = 'failed, with exit code -1' }
    ) {
        $json = New-SfTestResultJson -InputJson $script:startInput -Result 'started'
        $read = Read-SfTestResult -Json $json -ExitCode $Code -InputJson $script:startInput
        $read.Result | Should -Be 'not-known'
        $read.Document | Should -BeNullOrEmpty
        $read.Reason | Should -Match "^Not known: .*$([regex]::Escape($Words))"
    }

    It 'says Not known for <Case>, with exit code 0' -ForEach @(
        @{ Case = 'no result'; Json = '' ; Words = 'wrote no result' }
        @{ Case = 'text that is not JSON'; Json = 'started'; Words = 'not valid JSON' }
        @{ Case = 'a JSON list'; Json = '[{"result":"started"}]'; Words = 'not one JSON object' }
    ) {
        $read = Read-SfTestResult -Json $Json -ExitCode 0 -InputJson $script:startInput
        $read.Result | Should -Be 'not-known'
        $read.Document | Should -BeNullOrEmpty
        $read.Reason | Should -Match "^Not known: .*$([regex]::Escape($Words))"
    }

    It 'refuses a schema version it does not know, by name' {
        $json = New-SfTestResultJson -InputJson $script:startInput -Change { param($d) $d.schemaVersion = 2 }
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson $script:startInput
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'schema version 2\. This factory reads version 1\.'
        $json = New-SfTestResultJson -InputJson $script:startInput -Change { param($d) $d.Remove('schemaVersion') }
        (Read-SfTestResult -Json $json -ExitCode 0 -InputJson $script:startInput).Reason | Should -Match 'no schema version'
    }

    It 'says Not known for a document the schema refuses: <Case>' -ForEach @(
        @{ Case = 'a start result from the status script'; Script = 'status'; Result = 'started' }
        @{ Case = 'a status result from the start script'; Script = 'start'; Result = 'running' }
        @{ Case = 'a start result from the stop script'; Script = 'stop'; Result = 'already-running' }
        @{ Case = 'a stop result from the start script'; Script = 'start'; Result = 'stopped' }
        @{ Case = 'refused with no reason'; Script = 'start'; Result = 'refused' }
        @{ Case = 'failed with no reason'; Script = 'status'; Result = 'failed' }
        @{ Case = 'not-known with no reason'; Script = 'stop'; Result = 'not-known' }
        @{ Case = 'a result outside the set'; Script = 'start'; Result = 'ok' }
        @{ Case = 'a field the schema does not have'; Script = 'start'; Result = 'started'; Extra = 'verdict' }
    ) {
        $in = @{ start = $script:startInput; status = $script:statusInput; stop = $script:stopInput }[$Script]
        $extra = $Extra
        $json = New-SfTestResultJson -InputJson $in -Result $Result -Change { param($d) if ($extra) { $d[$extra] = 'SHIP' } }
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson $in
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'does not match the worker-script-result schema'
    }

    It 'says Not known for a result that names another worker: another <Field>' -ForEach @(
        @{ Field = 'script'; Value = 'status'; Result = 'failed' }
        @{ Field = 'workType'; Value = 'claude-cloud-builder' }
        @{ Field = 'job'; Value = 8 }
        @{ Field = 'kind'; Value = 'reviewer' }
        @{ Field = 'round'; Value = 2 }
        @{ Field = 'startCommit'; Value = ('b' * 40) }
        @{ Field = 'startCommit'; Value = $null }
    ) {
        # "failed" is in the set of every script, so only the name differs.
        $field = $Field; $value = $Value
        $json = New-SfTestResultJson -InputJson $script:startInput -Result 'failed' -Change { param($d) $d.reason = 'The tool did not start.'; $d[$field] = $value }
        $good = New-SfTestResultJson -InputJson $script:startInput -Result 'failed' -Change { param($d) $d.reason = 'The tool did not start.' }
        (Read-SfTestResult -Json $good -ExitCode 0 -InputJson $script:startInput).Result | Should -Be 'ok'
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson $script:startInput
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'names another worker'
    }

    It 'reads a null start commit as the same worker only when the input has none' {
        $noCommit = New-SfTestInput -Script 'start' -StartRecord (New-SfTestStartRecord)
        $json = New-SfTestResultJson -InputJson $noCommit -Result 'started'
        (Read-SfTestResult -Json $json -ExitCode 0 -InputJson $noCommit).Result | Should -Be 'ok'
        (Read-SfTestResult -Json $json -ExitCode 0 -InputJson $script:startInput).Result | Should -Be 'not-known'
    }

    It 'says Not known, and does not throw, for a job number that is too big: <Number>' -ForEach @(
        @{ Number = '10000000000' }
        @{ Number = '9223372036854775808' }
        @{ Number = '99999999999999999999999' }
        @{ Number = '1e30' }
    ) {
        # The number goes in as text: ConvertTo-Json cannot write it.
        $good = New-SfTestResultJson -InputJson $script:startInput -Result 'started'
        $json = $good -replace '"job":\s*7\b', ('"job": ' + $Number)
        $json | Should -Not -Be $good
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson $script:startInput
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'does not match the worker-script-result schema'
        # The same number in the input: the result has no worker to answer for.
        $bigInput = $script:startInput -replace '"job":\s*7\b', ('"job": ' + $Number)
        $bigInput | Should -Not -Be $script:startInput
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson $bigInput
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'input does not match the worker-script-input schema'
    }

    It 'takes the largest job number of the coordinator, 9999999999' {
        $rec = New-SfTestStartRecord -Issue 9999999999
        $in = New-SfTestInput -Script 'start' -StartRecord $rec -Job 9999999999
        $json = New-SfTestResultJson -InputJson $in -Result 'started'
        (Read-SfTestResult -Json $json -ExitCode 0 -InputJson $in).Result | Should -Be 'ok'
        { New-SfTestInput -Script 'start' -StartRecord (New-SfTestStartRecord) -Job 10000000000 } | Should -Throw -ExpectedMessage 'Not known:*'
    }

    It 'says Not known, and does not throw, for a number it cannot read when a schema lets it through: <Field>' -ForEach @(
        @{ Field = 'job'; Side = 'result' }
        @{ Field = 'round'; Side = 'result' }
        @{ Field = 'job'; Side = 'input' }
        @{ Field = 'round'; Side = 'input' }
    ) {
        # The schema is the first defence. This test takes it away, so the
        # reader's own rule shows: a value it cannot cast is Not known.
        $good = New-SfTestResultJson -InputJson $script:startInput -Result 'started'
        $pattern = '"' + $Field + '":\s*\d+\b'
        $big = '"' + $Field + '": 99999999999999999999999'
        $json = if ($Side -eq 'result') { $good -replace $pattern, $big } else { $good }
        $in = if ($Side -eq 'input') { $script:startInput -replace $pattern, $big } else { $script:startInput }
        ($json + $in) | Should -Match '99999999999999999999999'
        $read = InModuleScope SoftwareFactory -Parameters @{ j = $json; i = $in } {
            param($j, $i)
            Mock Test-SfWorkTypeDocument { @() }
            ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode 0 -InputJson $i
        }
        $read.Result | Should -Be 'not-known'
        $read.Document | Should -BeNullOrEmpty
        $read.Reason | Should -Match '^Not known: .*a number that the reader cannot read'
    }

    It 'says Not known, and does not throw, for an exit code that is too big' {
        $good = New-SfTestResultJson -InputJson $script:startInput -Result 'started'
        $read = Read-SfTestResult -Json $good -ExitCode ([bigint]::Parse('99999999999999999999999')) -InputJson $script:startInput
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'gave no exit code'
    }

    It 'says Not known when the input is not a worker script input' {
        $json = New-SfTestResultJson -InputJson $script:startInput -Result 'started'
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson '{"schemaVersion":1,"script":"start"}'
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'input does not match the worker-script-input schema'
        # A list with one good input in it is not an input.
        $read = Read-SfTestResult -Json $json -ExitCode 0 -InputJson ('[' + $script:startInput + ']')
        $read.Result | Should -Be 'not-known'
        $read.Reason | Should -Match 'input does not match the worker-script-input schema'
    }
}

Describe 'The check of the scripts that the registry names (Get-SfWorkTypeScriptProblem)' {

    It 'finds no problem when every script of every work type is in the target' {
        $registry = New-SfTestRegistry
        @(Get-SfTestProblems -Registry $registry -Paths (Get-SfTestScriptPaths $registry)).Count | Should -Be 0
    }

    It 'names the work type, the script and the path when one script of a <Kind> that is on is missing' -ForEach @(
        @{ Kind = 'builder'; Key = 'claude-code-pc-builder'; Script = 'start' }
        @{ Kind = 'reviewer'; Key = 'claude-reviewer'; Script = 'status' }
        @{ Kind = 'security-reviewer'; Key = 'claude-security-reviewer'; Script = 'stop' }
    ) {
        $registry = New-SfTestRegistry
        $entry = @($registry['workTypes'] | Where-Object { $_['key'] -ceq $Key })[0]
        $entry['on'] | Should -BeTrue
        @($entry['roles']) | Should -Contain $Kind
        $gone = [string]$entry['scripts'][$Script]
        $paths = @(Get-SfTestScriptPaths $registry | Where-Object { $_ -cne $gone })
        $problems = @(Get-SfTestProblems -Registry $registry -Paths $paths)
        $problems.Count | Should -Be 1
        $problems[0].WorkType | Should -Be $Key
        $problems[0].Name | Should -Be ([string]$entry['name'])
        $problems[0].Script | Should -Be $Script
        $problems[0].Path | Should -Be $gone
        $problems[0].Problem | Should -Be 'missing'
    }

    It 'names all three scripts of one work type, in the order start, status, stop' {
        $registry = New-SfTestRegistry
        $entry = @($registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-code-pc-builder' })[0]
        $own = @('start', 'status', 'stop' | ForEach-Object { [string]$entry['scripts'][$_] })
        $paths = @(Get-SfTestScriptPaths $registry | Where-Object { $own -cnotcontains $_ })
        $problems = @(Get-SfTestProblems -Registry $registry -Paths $paths)
        @($problems.Script) | Should -Be @('start', 'status', 'stop')
        @($problems.WorkType | Sort-Object -Unique) | Should -Be @('claude-code-pc-builder')
    }

    It 'asks nothing of a work type that is off' {
        $registry = New-SfTestRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.on = $false } } }
        $entry = @($registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-code-pc-builder' })[0]
        $own = @('start', 'status', 'stop' | ForEach-Object { [string]$entry['scripts'][$_] })
        $paths = @(Get-SfTestScriptPaths $registry | Where-Object { $own -cnotcontains $_ })
        @(Get-SfTestProblems -Registry $registry -Paths $paths).Count | Should -Be 0
    }

    It 'asks nothing of an entry that gets no start record: <Role>' -ForEach @(
        @{ Role = 'coordinator' }
        @{ Role = 'decider' }
        @{ Role = 'layer-2-scan' }
        @{ Role = 'release-security-scan' }
    ) {
        $registry = New-SfTestRegistry
        $role = $Role
        $entries = @($registry['workTypes'] | Where-Object { $_['on'] -eq $true -and @($_['roles']) -contains $role })
        $entries.Count | Should -BeGreaterThan 0 -Because "the sample registry has a $Role that is on"
        $own = @(foreach ($e in $entries) { 'start', 'status', 'stop' | ForEach-Object { [string]$e['scripts'][$_] } })
        $paths = @(Get-SfTestScriptPaths $registry | Where-Object { $own -cnotcontains $_ })
        @(Get-SfTestProblems -Registry $registry -Paths $paths).Count | Should -Be 0
    }

    It 'reads a path with its case: a file with other capitals is not the script' {
        $registry = New-SfTestRegistry
        $entry = @($registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-code-pc-builder' })[0]
        $start = [string]$entry['scripts']['start']
        $paths = @(Get-SfTestScriptPaths $registry | ForEach-Object { if ($_ -ceq $start) { $_.Replace('start.ps1', 'Start.ps1') } else { $_ } })
        $problems = @(Get-SfTestProblems -Registry $registry -Paths $paths)
        $problems.Count | Should -Be 1
        $problems[0].Path | Should -Be $start
    }

    It 'refuses a script path that is not a .ps1 file under .factory/, though the file is there: <Path>' -ForEach @(
        @{ Path = 'tools/start.ps1' }
        @{ Path = '.factory/../tools/start.ps1' }
        @{ Path = '.factory/work-types/x/./start.ps1' }
        @{ Path = '/.factory/work-types/x/start.ps1' }
        @{ Path = '.factory\work-types\x\start.ps1' }
        @{ Path = '.factory/work-types/x/start.sh' }
        @{ Path = '.factory/work-types/x/start.ps1 ' }
        @{ Path = '.factory/work-types/x y/start.ps1' }
        @{ Path = '.factory//start.ps1' }
        @{ Path = '.Factory/work-types/x/start.ps1' }
        @{ Path = '.factory/start.ps1/' }
    ) {
        $bad = $Path
        $registry = New-SfTestRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.scripts.start = $bad } } }
        $problems = @(Get-SfTestProblems -Registry $registry -Paths (Get-SfTestScriptPaths $registry))
        $problems.Count | Should -Be 1
        $problems[0].WorkType | Should -Be 'claude-code-pc-builder'
        $problems[0].Script | Should -Be 'start'
        $problems[0].Path | Should -Be $Path
        $problems[0].Problem | Should -Be 'not-in-factory-folder'
    }

    It 'accepts a script anywhere under .factory/: <Path>' -ForEach @(
        @{ Path = '.factory/start.ps1' }
        @{ Path = '.factory/work-types/claude-code-pc-builder/start.ps1' }
        @{ Path = '.factory/scripts/a_b/c.d/Start-Worker.ps1' }
    ) {
        $good = $Path
        $registry = New-SfTestRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-code-pc-builder') { $e.scripts.start = $good } } }
        @(Get-SfTestProblems -Registry $registry -Paths (Get-SfTestScriptPaths $registry)).Count | Should -Be 0
    }

    It 'does not run on a registry that did not come through its reader' {
        $doc = (Get-SfSampleText 'work-types.json') | ConvertFrom-Json -AsHashtable
        { Get-SfTestProblems -Registry $doc -Paths @() } | Should -Throw -ExpectedMessage 'Not known:*did not come through its reader*'
    }

    It 'says one plain sentence group for each work type' {
        $registry = New-SfTestRegistry -Change { param($d) foreach ($e in $d.workTypes) { if ($e.key -ceq 'claude-reviewer') { $e.scripts.stop = 'tools/stop.ps1' } } }
        $builder = @($registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-code-pc-builder' })[0]
        $gone = @([string]$builder['scripts']['start'], [string]$builder['scripts']['stop'])
        $paths = @(Get-SfTestScriptPaths $registry | Where-Object { $gone -cnotcontains $_ })
        $problems = @(Get-SfTestProblems -Registry $registry -Paths $paths)
        $words = InModuleScope SoftwareFactory -Parameters @{ p = $problems } { param($p) @(Get-SfWorkTypeScriptSentence -Problems $p) }
        $words.Count | Should -Be 2
        $words[0] | Should -Be "Claude Code builder on the PC is on. The target has no start script ($($gone[0])) and no stop script ($($gone[1]))."
        $words[1] | Should -Be 'Claude reviewer is on. Its stop script (tools/stop.ps1) is not a .ps1 file under .factory/.'
    }
}

Describe 'The readiness check: Work-type scripts (Test-SfFactoryReady)' {

    BeforeAll {
        # The target of the bootstrap, merged. The bootstrap writes no script
        # of the Claude reviewer on the PC: the factory has no template for it
        # (SF-REVIEWER-RULES-CHECKOUT-1), so the tests add them.
        $script:bootTarget = InModuleScope SoftwareFactory {
            $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
            $plan = New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $false; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude'; acceptUnproven = @('routines-coordinator', 'claude-code-pc-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer', 'claude-reviewer') }
            $files = @{ 'README.md' = "# A`n" }
            foreach ($f in $plan.Files) { $files[$f.path] = $f.text }
            @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @($files.Keys); files = $files; labels = @($plan.Labels | ForEach-Object name); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
        }
        $script:bootRegistry = InModuleScope SoftwareFactory -Parameters @{ j = $script:bootTarget.files['.factory/work-types.json'] } { param($j) (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry }

        function Get-SfScriptsLine {
            param($Target)
            $lines = InModuleScope SoftwareFactory -Parameters @{ t = $Target } { param($t) @(Get-SfFactoryReadiness -Target $t -Protection @{ State = 'protected'; Reason = $null } -ControlIssueState 'found') }
            @($lines | Where-Object Check -eq 'Work-type scripts')
        }
    }

    It 'says Missing, and names each work type and path, for the target that the bootstrap wrote' {
        $line = Get-SfScriptsLine $script:bootTarget
        $line.Count | Should -Be 1
        $line[0].Result | Should -Be 'Missing'
        # SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the bootstrap wrote the scripts of
        # the builders and the Claude cloud reviewers. No template of the
        # Claude reviewer on the PC exists yet.
        $line[0].Detail | Should -Match ([regex]::Escape('Claude reviewer is on. The target has no start script (.factory/work-types/claude-reviewer/start.ps1), no status script (.factory/work-types/claude-reviewer/status.ps1) and no stop script (.factory/work-types/claude-reviewer/stop.ps1).'))
        $line[0].Detail | Should -Not -Match 'builder|cloud'
        $line[0].Detail | Should -Match 'A work type with no start script starts no worker\.$'
    }

    It 'says Passed when every script is in the target' {
        $t = $script:bootTarget.Clone()
        $t.paths = @($script:bootTarget.paths) + @(Get-SfTestScriptPaths $script:bootRegistry)
        $line = Get-SfScriptsLine $t
        $line[0].Result | Should -Be 'Passed' -Because $line[0].Detail
        $line[0].Detail | Should -Be 'Each work type that is on has its start, status and stop script.'
    }

    It 'says Missing when only one script of one work type is not there' {
        $all = @(Get-SfTestScriptPaths $script:bootRegistry)
        $gone = '.factory/work-types/claude-cloud-security-reviewer/status.ps1'
        $all | Should -Contain $gone
        $t = $script:bootTarget.Clone()
        $t.paths = @(@($script:bootTarget.paths) + $all | Where-Object { $_ -cne $gone } | Sort-Object -Unique)
        $line = Get-SfScriptsLine $t
        $line[0].Result | Should -Be 'Missing'
        # Only the status script is missing: the work type can still start a
        # worker, so the line does not say that it cannot.
        $line[0].Detail | Should -Be "Claude cloud security reviewer is on. The target has no status script ($gone)."
    }

    It 'says that no worker starts only when a start script is among the problems: <Script>' -ForEach @(
        @{ Script = 'start'; Ends = $true }
        @{ Script = 'status'; Ends = $false }
        @{ Script = 'stop'; Ends = $false }
    ) {
        $all = @(Get-SfTestScriptPaths $script:bootRegistry)
        $gone = ".factory/work-types/claude-cloud-builder/$Script.ps1"
        $all | Should -Contain $gone
        $t = $script:bootTarget.Clone()
        # The bootstrap wrote the scripts of the cloud builder
        # (SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1), so the test takes one away.
        $t.paths = @(@($script:bootTarget.paths) + $all | Where-Object { $_ -cne $gone } | Sort-Object -Unique)
        $line = Get-SfScriptsLine $t
        $line[0].Result | Should -Be 'Missing'
        $words = "Claude cloud builder is on. The target has no $Script script ($gone)."
        if ($Ends) { $words += ' A work type with no start script starts no worker.' }
        $line[0].Detail | Should -Be $words
    }

    It 'says Not known when the registry was not read' {
        $t = $script:bootTarget.Clone(); $t.files = $script:bootTarget.files.Clone()
        $t.files['.factory/work-types.json'] = '{'
        $line = Get-SfScriptsLine $t
        $line[0].Result | Should -Be 'Not known'
        $line[0].Detail | Should -Be 'The check did not read the registry.'
    }

    It 'says Not known, never Missing, when the file list of the target was not read' {
        $line = InModuleScope SoftwareFactory -Parameters @{ r = $script:bootRegistry } { param($r) Get-SfWorkTypeScriptLine -Registry $r -Paths $null }
        $line.Result | Should -Be 'Not known'
        $line.Detail | Should -Be 'The check did not read the file list of the target.'
        # Through the readiness check, a target with no list has no registry
        # that was read either: the line is still Not known, never Missing.
        foreach ($case in 'gone', 'null') {
            $t = $script:bootTarget.Clone()
            if ($case -eq 'gone') { $t.Remove('paths') } else { $t.paths = $null }
            $viaReady = Get-SfScriptsLine $t
            $viaReady[0].Result | Should -Be 'Not known' -Because $case
        }
    }

    It 'says Passed, with its own words, when no work type that gets a start record is on' {
        $doc = $script:bootTarget.files['.factory/work-types.json'] | ConvertFrom-Json -AsHashtable
        foreach ($e in $doc.workTypes) { if (@($e.roles | Where-Object { $_ -in 'builder', 'reviewer', 'security-reviewer' }).Count) { $e.on = $false } }
        $registry = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 20) } { param($j) (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry }
        $line = InModuleScope SoftwareFactory -Parameters @{ r = $registry } { param($r) Get-SfWorkTypeScriptLine -Registry $r -Paths @('README.md') }
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -Be 'No builder, reviewer or security reviewer is on, so the target needs no script.'
    }

    It 'gives the line through the public cmdlet, after the coordinator line' {
        InModuleScope SoftwareFactory -Parameters @{ t = $script:bootTarget } {
            param($t)
            $script:wsTarget = $t
            Mock Read-SfBootstrapTarget { $script:wsTarget }
            Mock Get-SfBranchProtectionState { @{ State = 'protected'; Reason = $null } }
            Mock Get-SfIssueState { 'found' }
            # SF-WORKER-ADMIN-TOKEN-1: the read of the account that gh uses.
            Mock Get-SfWorkerAdminState { @{ State = 'no-admin'; Reason = '' } }
            Mock Invoke-SfGitHubRest { throw "Test-SfFactoryReady called GitHub directly: $Method $Path" }
            $lines = @(Test-SfFactoryReady -Repository 'contoso/app')
            $names = @($lines.Check)
            $names | Should -Contain 'Work-type scripts'
            $names.IndexOf('Work-type scripts') | Should -Be ($names.IndexOf('Coordinator') + 1)
            @($lines | Where-Object Check -eq 'Work-type scripts')[0].Result | Should -Be 'Missing'
        }
    }

    It 'says Not known for the line when the read of the target fails' {
        $lines = InModuleScope SoftwareFactory { @(Get-SfFactoryReadiness -Target $null -ReadError 'GitHub answered HTTP 502 for GET repos/contoso/app.') }
        $line = @($lines | Where-Object Check -eq 'Work-type scripts')
        $line.Count | Should -Be 1
        $line[0].Result | Should -Be 'Not known'
    }
}

Describe 'The bootstrap says which scripts it does not write (New-SfBootstrapPlan)' {

    BeforeAll {
        function New-SfTestPlan {
            param($Target)
            InModuleScope SoftwareFactory -Parameters @{ t = $Target } {
                param($t)
                New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $false; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude'; acceptUnproven = @('routines-coordinator', 'claude-code-pc-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer', 'claude-reviewer') }
            }
        }
    }

    It 'adds one Your actions line that names each work type with no script, in the pull request too' {
        $plan = New-SfTestPlan (New-SfTestTarget)
        $plan.Stop | Should -BeFalse
        # SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the plan writes the scripts of the
        # two Claude builders and of the two Claude cloud reviewers
        # (SF-CLOUD-REVIEWERS-1), so the line names only the Claude reviewer on
        # the PC, whose templates the factory does not have yet.
        $mine = @($plan.YourActions | Where-Object { $_ -like 'The target and the bootstrap pull request do not hold these scripts.*' })
        $mine.Count | Should -Be 1
        $mine[0] | Should -Match ([regex]::Escape('Claude reviewer is on. The target has no start script (.factory/work-types/claude-reviewer/start.ps1)'))
        $mine[0] | Should -Not -Match 'Claude Code builder on the PC'
        $mine[0] | Should -Match 'A work type with no start script starts no worker\.$'
        $plan.PullRequest.body | Should -Match 'The target and the bootstrap pull request do not hold these scripts\.'
        @($plan.Files | Where-Object { $_.path -like '.factory/work-types/claude-code-pc-builder/*' }).Count | Should -Be 3
        @($plan.Files | Where-Object { $_.path -like '.factory/work-types/claude-cloud-reviewer/*' }).Count | Should -Be 3
        @($plan.Files | Where-Object { $_.path -like '.factory/work-types/claude-reviewer/*' }).Count | Should -Be 0
    }

    It 'adds no such line when the target has the scripts of its own registry' {
        $first = New-SfTestPlan (New-SfTestTarget)
        $files = @{ 'README.md' = "# A`n" }
        foreach ($f in $first.Files) { $files[$f.path] = $f.text }
        $registry = InModuleScope SoftwareFactory -Parameters @{ j = $files['.factory/work-types.json'] } { param($j) (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry }
        $paths = @($files.Keys) + @(Get-SfTestScriptPaths $registry)
        $plan = New-SfTestPlan (New-SfTestTarget -Paths $paths -Files $files)
        $plan.Stop | Should -BeFalse
        @($plan.YourActions | Where-Object { $_ -like '*no start, status or stop script*' }).Count | Should -Be 0
    }
}
