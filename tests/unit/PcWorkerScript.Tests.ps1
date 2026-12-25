#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKER-START-PC-1 (design section 7, How a worker starts, the place pc):
# the scripts of the PC work types and what they answer
# (Invoke-SfPcWorkerScript), the worker process on the PC, the fixed prompt
# of the local scheduled task, and the rule that nothing here uses a call
# that only one operating system has.
#
# The process tests start real local processes: pwsh with a short command,
# never Claude Code, Copilot CLI, gh or git. That is a local process, never
# GitHub, Azure or Claude. Every wait has a fixed limit.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $script:manifest = Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1'
    Import-Module $script:manifest -Force
    Block-SfExternalCalls
    . (Join-Path $PSScriptRoot '_WorkerExit.ps1')

    $script:pwsh = [System.Environment]::ProcessPath
    $script:templates = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types'

    function New-SfTestInput {
        param([string]$Script = 'start', [string]$WorkType = 'claude-code-pc-builder', [string]$Kind = 'builder', [long]$Job = 7)
        InModuleScope SoftwareFactory -Parameters @{ s = $Script; w = $WorkType; k = $Kind; j = $Job } {
            param($s, $w, $k, $j)
            $record = [ordered]@{ kind = $k; round = 1; startCommit = $null; workType = $w; rulesCommit = $(if ($k -ne 'builder') { 'c' * 40 } else { $null }) }
            New-SfWorkerScriptInput -ScriptName $s -Repository 'contoso/target' -Job $j -StartRecord $record
        }
    }
    function New-SfTestFolder {
        <# A worker folder. -Clone: with the clone and the start record file that the command writes (job 7, start record 5001). #>
        param([switch]$Clone, [switch]$NoStartRecord)
        $folder = Join-Path $TestDrive ('w-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($folder)
        if ($Clone) { $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone')) }
        if ($Clone) {
            InModuleScope SoftwareFactory -Parameters @{ f = $folder } {
                param($f)
                Write-SfPcWorkerFolderFile -Folder $f -Repository 'contoso/target' -Job 7 -Worker ([ordered]@{ kind = 'builder'; round = 1; startCommit = $null; workType = 'claude-code-pc-builder'; id = 5001 })
            }
        }
        if ($Clone -and -not $NoStartRecord) { InModuleScope SoftwareFactory -Parameters @{ f = $folder } { param($f) Write-SfPcStartRecordFile -Folder $f -Job 7 -StartRecordId 5001 } }
        $folder
    }
    function Invoke-SfTestScript {
        <# Invoke-SfPcWorkerScript in this process; gives Exit and the result document. #>
        param([string]$Script = 'start', [string]$Folder, [string]$InputJson, [string]$WorkType = 'claude-code-pc-builder', [string]$Tool = 'claude-code')
        $inPath = Join-Path $Folder 'input.json'
        $outPath = Join-Path $Folder 'result.json'
        if (Test-Path -LiteralPath $outPath) { Remove-Item -LiteralPath $outPath }
        [System.IO.File]::WriteAllText($inPath, $InputJson)
        $code = Invoke-SfPcWorkerScript -Script $Script -WorkType $WorkType -Tool $Tool -AgentFile '.claude/agents/factory-builder.md' -InputPath $inPath -ResultPath $outPath -Folder $Folder
        $doc = if (Test-Path -LiteralPath $outPath) { [System.IO.File]::ReadAllText($outPath) | ConvertFrom-Json -AsHashtable } else { $null }
        [pscustomobject]@{ Exit = $code; Doc = $doc; Json = $(if ($doc) { [System.IO.File]::ReadAllText($outPath) } else { $null }) }
    }
    function Wait-SfTestFile {
        <# Waits for a file, at most -Seconds. #>
        param([string]$Path, [int]$Seconds = 30)
        $until = [DateTime]::UtcNow.AddSeconds($Seconds)
        while (-not [System.IO.File]::Exists($Path) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
        [System.IO.File]::Exists($Path)
    }
    function Write-SfTestRecord {
        param([string]$Folder, [int]$Id = 4242, [long]$StartTicks = 639003000000000000)
        [System.IO.File]::WriteAllText((Join-Path $Folder 'worker.json'), (@{ id = $Id; startTicks = $StartTicks; tool = 'claude-code' } | ConvertTo-Json))
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the start script answer (Invoke-SfPcWorkerScript -Script start)' {
    BeforeEach {
        # The program of the tool, as the sign-in read finds it
        # (SF-PC-TOOL-SIGNIN-1): the worker runs that full path.
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { [pscustomobject]@{ Path = "/example/bin/$Name"; Kind = 'program' } }
    }

    It 'starts the worker in the clone, writes worker.json and answers started' {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { [pscustomobject]@{ Id = 4242; StartTicks = [long]639003000000000000 } }
        $folder = New-SfTestFolder -Clone
        $r = Invoke-SfTestScript -Folder $folder -InputJson (New-SfTestInput)
        $r.Exit | Should -Be 0
        $r.Doc.result | Should -BeExactly 'started'
        $r.Doc.workerId | Should -BeExactly 'process 4242'
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 1 -Exactly -ParameterFilter {
            $FilePath -ceq '/example/bin/claude' -and $WorkingDirectory -ceq (Join-Path $folder 'clone') -and $Folder -ceq $folder -and $Arguments[0] -ceq '-p' -and
            $Arguments[1].Contains('Get-SfWorkerJobText -Repository contoso/target -Issue 7 -StartRecord 5001)')
        }
        $saved = [System.IO.File]::ReadAllText((Join-Path $folder 'worker.json')) | ConvertFrom-Json -AsHashtable
        $saved.id | Should -Be 4242
        $saved.startTicks | Should -Be 639003000000000000
        # The result is an answer for its input.
        $read = InModuleScope SoftwareFactory -Parameters @{ j = $r.Json; i = (New-SfTestInput) } { param($j, $i) ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode 0 -InputJson $i }
        $read.Result | Should -BeExactly 'ok'
    }

    It 'a module path that the brief cannot quote starts no worker, and the answer says why' {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'no start in this test' }
        Mock -ModuleName SoftwareFactory Get-SfPcModuleArgument { $null }
        $r = Invoke-SfTestScript -Folder (New-SfTestFolder -Clone) -InputJson (New-SfTestInput)
        $r.Doc.result | Should -BeExactly 'failed'
        $r.Doc.reason | Should -BeExactly 'The folder path of the factory module on this PC has a character that a command cannot hold safely. Move the module to a folder with letters, digits and spaces only. The script started no worker.'
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'the worker runs the program that the sign-in read finds: <Tool> runs /example/bin/<Program>' -ForEach @(
        @{ Tool = 'claude-code'; WorkType = 'claude-code-pc-builder'; Program = 'claude' }
        @{ Tool = 'copilot-cli'; WorkType = 'copilot-cli-pc-builder'; Program = 'copilot' }
    ) {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { [pscustomobject]@{ Id = 4242; StartTicks = [long]639003000000000000 } }
        $folder = New-SfTestFolder -Clone
        $script:wantProgram = $Program
        $r = Invoke-SfTestScript -Folder $folder -InputJson (New-SfTestInput -WorkType $WorkType) -WorkType $WorkType -Tool $Tool
        $r.Doc.result | Should -BeExactly 'started'
        Should -Invoke -ModuleName SoftwareFactory Resolve-SfPcToolProgram -Times 1 -Exactly -ParameterFilter { $Name -ceq $script:wantProgram }
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 1 -Exactly -ParameterFilter { $FilePath -ceq "/example/bin/$script:wantProgram" }
    }

    It 'a script found first runs by its own path: <Tool> runs /example/bin/<Program>.ps1' -ForEach @(
        @{ Tool = 'claude-code'; WorkType = 'claude-code-pc-builder'; Program = 'claude' }
        @{ Tool = 'copilot-cli'; WorkType = 'copilot-cli-pc-builder'; Program = 'copilot' }
    ) {
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { [pscustomobject]@{ Path = "/example/bin/$Name.ps1"; Kind = 'script' } }
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { [pscustomobject]@{ Id = 4242; StartTicks = [long]639003000000000000 } }
        $script:wantProgram = $Program
        $r = Invoke-SfTestScript -Folder (New-SfTestFolder -Clone) -InputJson (New-SfTestInput -WorkType $WorkType) -WorkType $WorkType -Tool $Tool
        $r.Doc.result | Should -BeExactly 'started'
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 1 -Exactly -ParameterFilter { $FilePath -ceq "/example/bin/$script:wantProgram.ps1" }
    }

    It 'a batch file answers failed, and starts nothing: <Tool>' -ForEach @(
        @{ Tool = 'claude-code'; WorkType = 'claude-code-pc-builder'; Program = 'claude' }
        @{ Tool = 'copilot-cli'; WorkType = 'copilot-cli-pc-builder'; Program = 'copilot' }
    ) {
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { [pscustomobject]@{ Path = "/example/bin/$Name.cmd"; Kind = 'batch' } }
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'must not start' }
        $r = Invoke-SfTestScript -Folder (New-SfTestFolder -Clone) -InputJson (New-SfTestInput -WorkType $WorkType) -WorkType $WorkType -Tool $Tool
        $r.Doc.result | Should -BeExactly 'failed'
        $r.Doc.reason | Should -BeExactly "The $Program command on this PC is a batch file (.cmd or .bat). A batch file cuts the brief at its first line break, so the script started no worker."
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'answers failed, and starts nothing, when the tool has no program file on PATH' {
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { throw 'Not known: the claude command on this PC is a PowerShell script with no program file beside it.' }
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'must not start' }
        $r = Invoke-SfTestScript -Folder (New-SfTestFolder -Clone) -InputJson (New-SfTestInput)
        $r.Doc.result | Should -BeExactly 'failed'
        $r.Doc.reason | Should -BeExactly 'The claude command has no program file on PATH. The script started no worker.'
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'refuses a start for <Name>, and starts nothing' -ForEach @(
        @{ Name = 'another work type'; WorkType = 'copilot-cli-pc-builder'; Kind = 'builder'; Reason = 'This script is for the work type claude-code-pc-builder only.' }
        @{ Name = 'a reviewer'; WorkType = 'claude-code-pc-builder'; Kind = 'reviewer'; Reason = 'This script is for a builder only.' }
    ) {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'must not start' }
        $folder = New-SfTestFolder -Clone
        $r = Invoke-SfTestScript -Folder $folder -InputJson (New-SfTestInput -WorkType $WorkType -Kind $Kind)
        $r.Doc.result | Should -BeExactly 'refused'
        $r.Doc.reason | Should -BeExactly $Reason
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'answers already-running when the worker of the folder runs, and starts no second one' {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'must not start' }
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $true }
        $folder = New-SfTestFolder -Clone
        Write-SfTestRecord -Folder $folder
        (Invoke-SfTestScript -Folder $folder -InputJson (New-SfTestInput)).Doc.result | Should -BeExactly 'already-running'
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'refuses a second start in a folder where a worker ran already' {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'must not start' }
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
        $folder = New-SfTestFolder -Clone
        Write-SfTestRecord -Folder $folder
        (Invoke-SfTestScript -Folder $folder -InputJson (New-SfTestInput)).Doc.result | Should -BeExactly 'refused'
    }

    It 'answers failed when the worker folder has no start record id from the command: <Name>' -ForEach @(
        @{ Name = 'no file'; Write = $null }
        @{ Name = 'the file of another job'; Write = @{ job = 8; startRecord = 5001 } }
        @{ Name = 'an id that is not a whole number'; Write = @{ job = 7; startRecord = 'newest' } }
        @{ Name = 'an id of 0'; Write = @{ job = 7; startRecord = 0 } }
    ) {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'must not start' }
        $folder = New-SfTestFolder -Clone -NoStartRecord
        if ($Write) { [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), ($Write | ConvertTo-Json)) }
        $r = Invoke-SfTestScript -Folder $folder -InputJson (New-SfTestInput)
        $r.Doc.result | Should -BeExactly 'failed'
        $r.Doc.reason | Should -BeExactly 'The worker folder has no start record id from the command.'
        Should -Invoke -ModuleName SoftwareFactory Start-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'answers failed with no clone, or when the process does not start' {
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { throw 'The worker process did not start.' }
        $noClone = New-SfTestFolder
        $r = Invoke-SfTestScript -Folder $noClone -InputJson (New-SfTestInput)
        $r.Doc.result | Should -BeExactly 'failed'
        $r.Doc.reason | Should -BeExactly 'The worker folder has no clone of the default branch.'
        $r2 = Invoke-SfTestScript -Folder (New-SfTestFolder -Clone) -InputJson (New-SfTestInput)
        $r2.Doc.result | Should -BeExactly 'failed'
        $r2.Doc.reason | Should -BeExactly 'The worker process did not start.'
    }

    It 'refuses its input with exit code 2: <Name>' -ForEach @(
        @{ Name = 'not JSON'; Text = 'not json' }
        @{ Name = 'an input for the status script'; Text = 'status' }
        @{ Name = 'a schema version it does not know'; Text = 'version' }
    ) {
        $folder = New-SfTestFolder -Clone
        $json = switch ($Text) {
            'status' { New-SfTestInput -Script status }
            'version' { (New-SfTestInput) -replace '"schemaVersion": 1', '"schemaVersion": 2' }
            default { $Text }
        }
        $r = Invoke-SfTestScript -Folder $folder -InputJson $json
        $r.Exit | Should -Be 2
        $r.Doc | Should -BeNullOrEmpty
    }
}

Describe 'the status and stop script answers' {
    It 'status: <Name> answers <Answer>' -ForEach @(
        @{ Name = 'no worker.json'; Record = $false; Alive = $false; Exit = $null; Answer = 'not-running' }
        @{ Name = 'a worker that runs'; Record = $true; Alive = $true; Exit = $null; Answer = 'running' }
        @{ Name = 'a worker that ended with exit code 0'; Record = $true; Alive = $false; Exit = 0; Answer = 'finished' }
        @{ Name = 'a worker that ended with exit code 3'; Record = $true; Alive = $false; Exit = 3; Answer = 'failed' }
        @{ Name = 'a worker gone with no exit.json'; Record = $true; Alive = $false; Exit = $null; Answer = 'not-running' }
    ) {
        $alive = $Alive
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $alive }.GetNewClosure()
        $folder = New-SfTestFolder -Clone
        if ($Record) { Write-SfTestRecord -Folder $folder }
        if ($null -ne $Exit) { [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), (@{ exitCode = $Exit } | ConvertTo-Json)) }
        $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
        $r.Exit | Should -Be 0
        $r.Doc.result | Should -BeExactly $Answer
    }

    It 'status: a worker.json it cannot read, or a process it cannot read, is not-known' {
        $folder = New-SfTestFolder -Clone
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ broken')
        (Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)).Doc.result | Should -BeExactly 'not-known'
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { throw 'Access is denied.' }
        $folder2 = New-SfTestFolder -Clone
        Write-SfTestRecord -Folder $folder2
        (Invoke-SfTestScript -Script status -Folder $folder2 -InputJson (New-SfTestInput -Script status)).Doc.result | Should -BeExactly 'not-known'
    }

    It 'stop: <Name> answers <Answer>' -ForEach @(
        @{ Name = 'no worker.json'; Record = $true; Stop = 'none'; Answer = 'not-running' }
        @{ Name = 'a worker that runs'; Record = $true; Stop = 'stopped'; Answer = 'stopped' }
        @{ Name = 'a worker that is gone'; Record = $true; Stop = 'not-running'; Answer = 'not-running' }
        @{ Name = 'a worker that does not end'; Record = $true; Stop = 'throw'; Answer = 'failed' }
    ) {
        $stopWord = $Stop
        Mock -ModuleName SoftwareFactory Stop-SfPcWorkerProcess { if ($stopWord -ceq 'throw') { throw 'did not end' }; $stopWord }.GetNewClosure()
        $folder = New-SfTestFolder -Clone
        if ($Stop -cne 'none') { Write-SfTestRecord -Folder $folder }
        $r = Invoke-SfTestScript -Script stop -Folder $folder -InputJson (New-SfTestInput -Script stop)
        $r.Doc.result | Should -BeExactly $Answer
        if ($Stop -ceq 'none') { Should -Invoke -ModuleName SoftwareFactory Stop-SfPcWorkerProcess -Times 0 -Exactly }
        else { Should -Invoke -ModuleName SoftwareFactory Stop-SfPcWorkerProcess -Times 1 -Exactly -ParameterFilter { $Id -eq 4242 -and $StartTicks -eq 639003000000000000 } }
    }
}

Describe 'a folder with no worker.json (SF-PC-WORKER-FOLDER-MOVE-1)' {
    BeforeAll {
        $script:byHand = 'If you know that the worker does not run, post an end record. It counts only from an account in owners in the settings file. Post this line as a comment on issue 7: end worker builder round 1 commit none result failed'
        $script:types = @{ 'claude-code-pc-builder' = 'claude-code'; 'copilot-cli-pc-builder' = 'copilot-cli' }
        function Write-SfTestFile { param([string]$Folder, [string]$Name, [string]$Text = '# text') [System.IO.File]::WriteAllText((Join-Path $Folder $Name), $Text) }
    }

    It '<Script> of <WorkType>: <Name> answers <Answer>' -ForEach @(
        foreach ($t in 'claude-code-pc-builder', 'copilot-cli-pc-builder') {
            foreach ($s in 'status', 'stop') {
                @{ Script = $s; WorkType = $t; Name = 'no file of the command'; Files = @(); Answer = 'not-known'; Reason = 'The folder does not show if a worker started. The worker can still run and push.' }
                @{ Script = $s; WorkType = $t; Name = 'the names of the worker'; Files = @('worker-folder.json'); Answer = 'not-running'; Reason = 'No worker started in this folder on this PC.' }
                @{ Script = $s; WorkType = $t; Name = 'the file of a claim'; Files = @('claim-' + 't' * 32); Answer = 'not-running'; Reason = 'No worker started in this folder on this PC.' }
                @{ Script = $s; WorkType = $t; Name = 'the wrapper of a start'; Files = @('worker-folder.json', 'run-worker.ps1'); Answer = 'not-known'; Reason = 'The start script began a worker process, and the folder has no worker.json. The worker can still run and push.' }
            }
        }
    ) {
        Mock -ModuleName SoftwareFactory Stop-SfPcWorkerProcess { throw 'must not stop' }
        $folder = New-SfTestFolder
        foreach ($f in $Files) { Write-SfTestFile -Folder $folder -Name $f }
        $r = Invoke-SfTestScript -Script $Script -Folder $folder -WorkType $WorkType -Tool $script:types[$WorkType] -InputJson (New-SfTestInput -Script $Script -WorkType $WorkType)
        $r.Doc.result | Should -BeExactly $Answer
        $want = if ($Answer -ceq 'not-known') { "$Reason $script:byHand" } else { $Reason }
        $r.Doc.reason | Should -BeExactly $want
        Should -Invoke -ModuleName SoftwareFactory Stop-SfPcWorkerProcess -Times 0 -Exactly
    }

    It 'the end record by hand names who can post it: a <Kind>' -ForEach @(
        @{ Kind = 'builder'; Who = 'an account in owners in the settings file' }
        @{ Kind = 'reviewer'; Who = 'a trusted source of the kind reviewer in the settings file' }
        @{ Kind = 'security-reviewer'; Who = 'a trusted source of the kind securityReviewer in the settings file' }
    ) {
        $words = InModuleScope SoftwareFactory -Parameters @{ k = $Kind } { param($k) Get-SfPcWorkerEndByHandWords -Job 7 -Worker ([ordered]@{ kind = $k; round = 2; startCommit = 'a' * 40 }) }
        $words | Should -BeExactly "If you know that the worker does not run, post an end record. It counts only from $Who. Post this line as a comment on issue 7: end worker $Kind round 2 commit $('a' * 40) result failed"
    }

    It 'a wrapper that wrote its exit code <Code> ended: status <Status>, stop not-running' -ForEach @(
        @{ Code = 0; Status = 'finished' }, @{ Code = 3; Status = 'failed' }
    ) {
        $folder = New-SfTestFolder -Clone
        Write-SfTestFile -Folder $folder -Name 'run-worker.ps1'
        Write-SfTestFile -Folder $folder -Name 'exit.json' -Text "{ ""exitCode"": $Code }"
        (Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)).Doc.result | Should -BeExactly $Status
        $stop = (Invoke-SfTestScript -Script stop -Folder $folder -InputJson (New-SfTestInput -Script stop)).Doc
        $stop.result | Should -BeExactly 'not-running'
        $stop.reason | Should -BeExactly 'The script found no worker process that runs.'
    }

    It 'a start whose worker.json it cannot write: <Name>' -ForEach @(
        @{ Name = 'a worker that it stopped is failed, and the next status knows that nothing runs'; StopFails = $false; Answer = 'failed'; Reason = 'The script could not write worker.json. It stopped the worker.'; Next = 'not-running' }
        @{ Name = 'a worker that it could not stop is Not known'; StopFails = $true; Answer = 'not-known'; Reason = 'The script could not write worker.json, and it could not stop the worker. The worker can still run and push.'; Next = 'not-known' }
    ) {
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { [pscustomobject]@{ Path = "/example/bin/$Name"; Kind = 'program' } }
        # The wrapper is there, and a folder has the name of worker.json.
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess {
            [System.IO.File]::WriteAllText((Join-Path $Folder 'run-worker.ps1'), '# the wrapper')
            $null = [System.IO.Directory]::CreateDirectory((Join-Path $Folder 'worker.json'))
            [pscustomobject]@{ Id = 4242; StartTicks = [long]639003000000000000 }
        }
        $fails = $StopFails
        Mock -ModuleName SoftwareFactory Stop-SfPcWorkerProcess { if ($fails) { throw 'did not end' }; 'stopped' }.GetNewClosure()
        $folder = New-SfTestFolder -Clone
        $r = Invoke-SfTestScript -Folder $folder -InputJson (New-SfTestInput)
        $r.Doc.result | Should -BeExactly $Answer
        $r.Doc.reason | Should -BeExactly $Reason
        (Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)).Doc.result | Should -BeExactly $Next
    }

    It 'a start that fails after the process began is Not known, never failed' {
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { [pscustomobject]@{ Path = "/example/bin/$Name"; Kind = 'program' } }
        Mock -ModuleName SoftwareFactory Start-SfPcWorkerProcess { [System.IO.File]::WriteAllText((Join-Path $Folder 'run-worker.ps1'), '# the wrapper'); throw 'The start time cannot be read.' }
        $r = Invoke-SfTestScript -Folder (New-SfTestFolder -Clone) -InputJson (New-SfTestInput)
        $r.Doc.result | Should -BeExactly 'not-known'
        $r.Doc.reason | Should -BeExactly 'The script could not tell if the worker process started. The worker can still run and push.'
    }

    It 'the boundary keeps run-worker.ps1 only when a process began: <Name>' -ForEach @(
        @{ Name = 'no process'; Begins = $false }, @{ Name = 'a process, and then an error'; Begins = $true }
    ) {
        $script:processBegins = $Begins
        # The boundary throws, so it returns no process: the mock keeps the one
        # that $Action started, for the wait below.
        $script:begun = $null
        Mock -ModuleName SoftwareFactory Invoke-SfPcWithoutSessionVariable {
            if ($script:processBegins) {
                $null = & $Action
                $script:begun = & $Action.Module { [pscustomobject]@{ Id = [int]$began.Process.Id; StartTicks = [long]$began.Process.StartTime.ToUniversalTime().Ticks } }
            }
            throw 'planted'
        }
        $folder = New-SfTestFolder -Clone
        {
            InModuleScope SoftwareFactory -Parameters @{ f = $folder; e = $script:pwsh } {
                param($f, $e) Start-SfPcWorkerProcess -Folder $f -FilePath $e -Arguments @('-NoProfile', '-NonInteractive', '-Command', 'exit 0') -WorkingDirectory (Join-Path $f 'clone')
            }
        } | Should -Throw 'planted'
        [System.IO.File]::Exists((Join-Path $folder 'run-worker.ps1')) | Should -Be $Begins
        if ($Begins) { Wait-SfTestWorkerExit -Folder $folder -Process $script:begun | Should -Be 0 }
    }
}

Describe 'the permission denials of a Claude Code builder (SF-PC-BUILDER-GH-DENIED-1)' {
    BeforeAll {
        # The JSON result of claude -p --output-format json. Probe A
        # (2026-12-08) saw the field permission_denials, with an empty list.
        # The shape of one denial (tool_name, tool_use_id, tool_input) is
        # SDKPermissionDenial of the Agent SDK TypeScript page (read
        # 2026-12-08). The fourth sandbox run (2026-12-10) measured the key
        # command in tool_input of a PowerShell denial; for a Bash denial it
        # is still not measured.
        function New-SfTestResultJson {
            param([object[]]$Denials = @(), [string]$Type = 'result', [switch]$NoField)
            $doc = [ordered]@{ type = $Type; subtype = 'success'; is_error = $false; result = 'I could not read my start record.'; session_id = '<placeholder>' }
            if (-not $NoField) { $doc['permission_denials'] = @($Denials) }
            ConvertTo-Json -InputObject $doc -Depth 10 -Compress
        }
        function New-SfTestDenial {
            param([string]$Tool = 'Bash', [object]$Command = 'gh api repos/contoso/target/issues/comments/5001')
            $toolInput = [ordered]@{}
            if ($null -ne $Command) { $toolInput['command'] = $Command }
            [ordered]@{ tool_name = $Tool; tool_use_id = 'toolu_01'; tool_input = $toolInput }
        }
        function Read-SfTestDenials {
            param([AllowEmptyString()][AllowNull()][string]$Text)
            InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) ConvertFrom-SfPcWorkerDenials -Text $t }
        }
        function Get-SfTestDenialWords {
            param($Read)
            InModuleScope SoftwareFactory -Parameters @{ r = $Read } { param($r) Get-SfPcWorkerDenialWords -Read $r }
        }
        function Write-SfTestLog {
            param([string]$Folder, [string]$Text)
            [System.IO.File]::WriteAllText((Join-Path $Folder 'worker.log'), $Text)
        }
        function Write-SfTestExit {
            param([string]$Folder, [int]$Code)
            [System.IO.File]::WriteAllText((Join-Path $Folder 'exit.json'), (@{ exitCode = $Code } | ConvertTo-Json))
        }
    }

    Context 'the read of worker.log (ConvertFrom-SfPcWorkerDenials)' {
        It 'one denial in the documented shape gives the tool and the command' {
            $read = Read-SfTestDenials -Text (New-SfTestResultJson -Denials @(New-SfTestDenial))
            $read.Known | Should -BeTrue
            @($read.Denials).Count | Should -Be 1
            $read.Denials[0].Tool | Should -BeExactly 'Bash'
            $read.Denials[0].Command | Should -BeExactly 'gh api repos/contoso/target/issues/comments/5001'
        }

        It 'a PowerShell denial in the shape that the fourth sandbox run measured gives the tool and the command' {
            # SF-PC-BUILDER-GH-DENIED-1, the fourth sandbox run (2026-12-10):
            # worker.log held this shape. tool_input had command and
            # description. Only the identifiers are changed here.
            $measured = '{"type":"result","subtype":"success","is_error":false,"result":"I could not run the tests.","permission_denials":[{"tool_name":"PowerShell","tool_use_id":"toolu_01","tool_input":{"command":"./tools/Invoke-SbTests.ps1 -TestsOnly -TestPath tests/unit/Limit-SbText.Tests.ps1","description":"Run new test file, expect failure"}}]}'
            $read = Read-SfTestDenials -Text $measured
            $read.Known | Should -BeTrue
            @($read.Denials).Count | Should -Be 1
            $read.Denials[0].Tool | Should -BeExactly 'PowerShell'
            $read.Denials[0].Command | Should -BeExactly './tools/Invoke-SbTests.ps1 -TestsOnly -TestPath tests/unit/Limit-SbText.Tests.ps1'
        }

        It 'an empty list is known, with no denial' {
            $read = Read-SfTestDenials -Text (New-SfTestResultJson)
            $read.Known | Should -BeTrue
            @($read.Denials).Count | Should -Be 0
        }

        It 'a denial with no command (a file tool) gives the tool only' {
            $read = Read-SfTestDenials -Text (New-SfTestResultJson -Denials @(New-SfTestDenial -Tool 'Write' -Command $null))
            $read.Known | Should -BeTrue
            $read.Denials[0].Tool | Should -BeExactly 'Write'
            $read.Denials[0].Command | Should -BeNullOrEmpty
        }

        It 'a line on stderr before the result still finds the result: the wrapper sends both streams to worker.log' {
            $text = "Warning: a message on stderr`n" + (New-SfTestResultJson -Denials @(New-SfTestDenial)) + "`n"
            $read = Read-SfTestDenials -Text $text
            $read.Known | Should -BeTrue
            $read.Denials[0].Command | Should -BeExactly 'gh api repos/contoso/target/issues/comments/5001'
        }

        It 'a line on stderr after the result still finds the result' {
            $text = "{ a line on stderr that looks like JSON`n" + (New-SfTestResultJson -Denials @(New-SfTestDenial)) + "`nWarning: a message on stderr`n"
            $read = Read-SfTestDenials -Text $text
            $read.Known | Should -BeTrue
            $read.Denials[0].Command | Should -BeExactly 'gh api repos/contoso/target/issues/comments/5001'
        }

        It 'a result printed on many lines, after a line on stderr, still finds the result' {
            $doc = (New-SfTestResultJson -Denials @(New-SfTestDenial)) | ConvertFrom-Json
            $text = "Warning: a message on stderr`n" + ($doc | ConvertTo-Json -Depth 10) + "`n"
            $read = Read-SfTestDenials -Text $text
            $read.Known | Should -BeTrue
            @($read.Denials).Count | Should -Be 1
        }

        It 'is Not known, never "no denials", for <Name>' -ForEach @(
            @{ Name = 'no text'; Text = '' }
            @{ Name = 'blank text'; Text = "  `n " }
            @{ Name = 'plain text output'; Text = 'I could not run gh: permission denied.' }
            @{ Name = 'broken JSON'; Text = '{"type":"result","permission_denials":[' }
            @{ Name = 'a JSON list'; Text = '[{"type":"result","permission_denials":[]}]' }
            @{ Name = 'a JSON object that is not the result'; Text = 'other-type' }
            @{ Name = 'a result with no permission_denials'; Text = 'no-field' }
            @{ Name = 'permission_denials that is a text'; Text = '{"type":"result","permission_denials":"none"}' }
            @{ Name = 'permission_denials that is an object'; Text = '{"type":"result","permission_denials":{}}' }
            @{ Name = 'permission_denials that is null'; Text = '{"type":"result","permission_denials":null}' }
            @{ Name = 'a denial that is a text'; Text = '{"type":"result","permission_denials":["Bash"]}' }
            @{ Name = 'a denial with no tool_name'; Text = '{"type":"result","permission_denials":[{"tool_input":{"command":"gh api x"}}]}' }
            @{ Name = 'a denial with an empty tool_name'; Text = '{"type":"result","permission_denials":[{"tool_name":"","tool_input":{}}]}' }
            @{ Name = 'a denial with a tool_name that is a number'; Text = '{"type":"result","permission_denials":[{"tool_name":7,"tool_input":{}}]}' }
            @{ Name = 'a denial with no tool_input'; Text = '{"type":"result","permission_denials":[{"tool_name":"Bash"}]}' }
            @{ Name = 'a denial with a tool_input that is a text'; Text = '{"type":"result","permission_denials":[{"tool_name":"Bash","tool_input":"gh api x"}]}' }
            @{ Name = 'a command that is not a text'; Text = '{"type":"result","permission_denials":[{"tool_name":"Bash","tool_input":{"command":["gh","api"]}}]}' }
        ) {
            $t = switch ($Text) {
                'other-type' { New-SfTestResultJson -Type 'assistant' }
                'no-field' { New-SfTestResultJson -NoField }
                default { $Text }
            }
            $read = Read-SfTestDenials -Text $t
            $read.Known | Should -BeFalse
            $read.Why | Should -Not -BeNullOrEmpty
        }
    }

    Context 'one log cannot hold the command (SF-PC-OWN-END-DENIALS-1, review finding of 2026-12-24)' {
        BeforeEach {
            # The parses of one read, counted. The limit makes a test fail, and
            # never hang.
            $script:parses = 0
            Mock -ModuleName SoftwareFactory ConvertFrom-Json {
                $script:parses++
                if ($script:parses -gt 400) { throw 'The read of the log does not stop.' }
                Microsoft.PowerShell.Utility\ConvertFrom-Json -InputObject $InputObject -AsHashtable -NoEnumerate -ErrorAction Stop
            }
        }

        It 'a log of many lines that start with "{" is parsed one time, and is Not known' {
            $read = Read-SfTestDenials -Text ("{x`n" * 3000)
            $read.Known | Should -BeFalse
            $read.Why | Should -BeExactly 'worker.log does not hold the JSON result of Claude Code.'
            $script:parses | Should -Be 1
        }

        It 'a log with more than 100 lines that can be the result is Not known, with its reason' {
            $read = Read-SfTestDenials -Text ((New-SfTestResultJson) + "`n" + ('{ "result"' + "`n") * 300)
            $read.Known | Should -BeFalse
            $read.Why | Should -BeExactly 'worker.log has too many lines that can be the JSON result of Claude Code.'
            $script:parses | Should -Be 101
        }

        It 'the result with <Count> such lines after it is still found' -ForEach @(@{ Count = 0 }, @{ Count = 99 }) {
            $read = Read-SfTestDenials -Text ("Warning: x`n" + (New-SfTestResultJson -Denials @(New-SfTestDenial)) + "`n" + ('{ "result"' + "`n") * $Count)
            $read.Known | Should -BeTrue
            $read.Denials[0].Command | Should -BeExactly 'gh api repos/contoso/target/issues/comments/5001'
        }

        It 'the result after a very long run of other lines is found with one parse' {
            $read = Read-SfTestDenials -Text ("x`n" + ("{x`n" * 3000) + (New-SfTestResultJson -Denials @(New-SfTestDenial)) + "`r`n")
            $read.Known | Should -BeTrue
            $script:parses | Should -Be 1
        }

        It 'a named pipe as worker.log is never opened' {
            $mkfifo = Get-Command mkfifo -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -eq $mkfifo -or [System.IO.Path]::DirectorySeparatorChar -eq '\') { Set-ItResult -Skipped -Because 'the test makes its named pipe with mkfifo, and not on Windows'; return }
            $folder = New-SfTestFolder
            & $mkfifo.Source (Join-Path $folder 'worker.log')
            $LASTEXITCODE | Should -Be 0
            # In another process with a time limit: an open would wait with no end.
            # The one file of the reader is enough: an import of the module takes
            # many seconds on a busy machine.
            $reader = Join-Path $script:repoRoot 'src/SoftwareFactory/Private/workers/PcWorkerScript.ps1'
            $start = [System.Diagnostics.ProcessStartInfo]::new([System.Environment]::ProcessPath)
            foreach ($word in '-NoProfile', '-NonInteractive', '-Command', ". '$reader'; (Read-SfPcWorkerDenials -Folder '$folder').Why") { $start.ArgumentList.Add($word) }
            $start.UseShellExecute = $false
            $start.CreateNoWindow = $true
            $start.RedirectStandardOutput = $true
            $process = [System.Diagnostics.Process]::Start($start)
            try {
                $out = $process.StandardOutput.ReadToEndAsync()
                $ended = $process.WaitForExit(60000)
                if (-not $ended) { $process.Kill($true) }
                $ended | Should -BeTrue
                $out.Result.Trim() | Should -BeExactly 'worker.log is a link or no plain file, or the command cannot read it.'
            }
            finally { $process.Dispose() }
        }
    }

    Context 'the words (Get-SfPcWorkerDenialWords)' {
        It 'one denial names the tool and the command, in double quotes' {
            Get-SfTestDenialWords -Read (Read-SfTestDenials -Text (New-SfTestResultJson -Denials @(New-SfTestDenial))) |
                Should -BeExactly 'Claude Code denied 1 tool call: Bash "gh api repos/contoso/target/issues/comments/5001".'
        }

        It 'no denial says so, only from a result that was read' {
            Get-SfTestDenialWords -Read (Read-SfTestDenials -Text (New-SfTestResultJson)) | Should -BeExactly 'Claude Code denied no tool call.'
        }

        It 'a result that was not read is Not known, with the reason' {
            $words = Get-SfTestDenialWords -Read (Read-SfTestDenials -Text 'plain text')
            $words | Should -BeExactly 'Permission denials of Claude Code: Not known. worker.log does not hold the JSON result of Claude Code.'
        }

        It 'a denial with no command names the tool only' {
            Get-SfTestDenialWords -Read (Read-SfTestDenials -Text (New-SfTestResultJson -Denials @(New-SfTestDenial -Tool 'Write' -Command $null))) |
                Should -BeExactly 'Claude Code denied 1 tool call: Write.'
        }

        It 'names at most 3 denials, and counts the rest' {
            $list = @(1..5 | ForEach-Object { New-SfTestDenial -Command "gh api call-$_" })
            Get-SfTestDenialWords -Read (Read-SfTestDenials -Text (New-SfTestResultJson -Denials $list)) |
                Should -BeExactly 'Claude Code denied 5 tool calls: Bash "gh api call-1"; Bash "gh api call-2"; Bash "gh api call-3"; and 2 more.'
        }

        It 'a command is data: no control or format characters, no double quotes, line breaks as spaces, and at most 200 characters' {
            $esc = [string][char]27
            $command = 'gh api "x"' + $esc + '[31m red' + [string][char]0x202E + "`nrm -rf next-line`t" + ('z' * 400)
            $words = Get-SfTestDenialWords -Read (Read-SfTestDenials -Text (New-SfTestResultJson -Denials @(New-SfTestDenial -Tool ('Bash' + [string][char]0x200B) -Command $command)))
            $words | Should -Not -Match '[\p{Cc}\p{Cf}]'
            $words.StartsWith('Claude Code denied 1 tool call: Bash "gh api ''x''[31m red rm -rf next-line zzz') | Should -BeTrue
            $inner = $words.Substring('Claude Code denied 1 tool call: Bash "'.Length)
            $inner = $inner.Substring(0, $inner.Length - 2)
            $inner.Length | Should -Be 200
            $inner.EndsWith('...') | Should -BeTrue
        }

        It 'a tool name is cut at 60 characters' {
            $words = Get-SfTestDenialWords -Read (Read-SfTestDenials -Text (New-SfTestResultJson -Denials @(New-SfTestDenial -Tool ('T' * 500) -Command $null)))
            $words | Should -BeExactly ('Claude Code denied 1 tool call: ' + ('T' * 57) + '....')
        }
    }

    Context 'the status script reads the denials when the worker ended' {
        It 'a worker that ended with exit code 0: finished, and the reason names the denied command' {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
            $folder = New-SfTestFolder -Clone
            Write-SfTestRecord -Folder $folder
            Write-SfTestExit -Folder $folder -Code 0
            Write-SfTestLog -Folder $folder -Text (New-SfTestResultJson -Denials @(New-SfTestDenial))
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.result | Should -BeExactly 'finished'
            $r.Doc.reason | Should -BeExactly 'Claude Code denied 1 tool call: Bash "gh api repos/contoso/target/issues/comments/5001".'
            $read = InModuleScope SoftwareFactory -Parameters @{ j = $r.Json; i = (New-SfTestInput -Script status) } { param($j, $i) ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode 0 -InputJson $i }
            $read.Result | Should -BeExactly 'ok'
        }

        It 'a worker that ended with exit code 3: failed, with the exit code and the denials' {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
            $folder = New-SfTestFolder -Clone
            Write-SfTestRecord -Folder $folder
            Write-SfTestExit -Folder $folder -Code 3
            Write-SfTestLog -Folder $folder -Text (New-SfTestResultJson)
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.result | Should -BeExactly 'failed'
            $r.Doc.reason | Should -BeExactly 'The worker ended with exit code 3. Claude Code denied no tool call.'
        }

        It 'a worker gone with no exit.json: not-running, with the denials' {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
            $folder = New-SfTestFolder -Clone
            Write-SfTestRecord -Folder $folder
            Write-SfTestLog -Folder $folder -Text (New-SfTestResultJson -Denials @(New-SfTestDenial))
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.result | Should -BeExactly 'not-running'
            $r.Doc.reason | Should -BeExactly 'The worker process ended, and it wrote no exit code. Claude Code denied 1 tool call: Bash "gh api repos/contoso/target/issues/comments/5001".'
        }

        It 'a worker.log that is <Name> is Not known for the denials, never "no denials"' -ForEach @(
            @{ Name = 'missing'; Text = $null; Why = 'The worker folder has no worker.log.' }
            @{ Name = 'plain text'; Text = 'The command was denied.'; Why = 'worker.log does not hold the JSON result of Claude Code.' }
        ) {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
            $folder = New-SfTestFolder -Clone
            Write-SfTestRecord -Folder $folder
            Write-SfTestExit -Folder $folder -Code 0
            if ($null -ne $Text) { Write-SfTestLog -Folder $folder -Text $Text }
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.result | Should -BeExactly 'finished'
            $r.Doc.reason | Should -BeExactly "Permission denials of Claude Code: Not known. $Why"
            $r.Doc.reason | Should -Not -Match 'denied no tool call'
        }

        It 'a worker.log over the read limit is Not known' {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
            $folder = New-SfTestFolder -Clone
            Write-SfTestRecord -Folder $folder
            Write-SfTestExit -Folder $folder -Code 0
            $limit = InModuleScope SoftwareFactory { Get-SfPcWorkerLogLimit }
            $limit | Should -Be 8388608
            $fs = [System.IO.File]::Create((Join-Path $folder 'worker.log'))
            try { $fs.SetLength($limit + 1) } finally { $fs.Dispose() }
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.reason | Should -BeExactly 'Permission denials of Claude Code: Not known. worker.log is larger than the read limit of 8 MB.'
        }

        It 'a worker that runs: no read of worker.log, and no reason' {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $true }
            $folder = New-SfTestFolder -Clone
            Write-SfTestRecord -Folder $folder
            Write-SfTestLog -Folder $folder -Text (New-SfTestResultJson -Denials @(New-SfTestDenial))
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.result | Should -BeExactly 'running'
            $r.Doc.ContainsKey('reason') | Should -BeFalse
        }

        It 'the Copilot CLI builder: <Name> says that the denials are Not known' -ForEach @(
            @{ Name = 'exit code 0'; Exit = '{"exitCode":0}'; Answer = 'finished'; First = '' }
            @{ Name = 'exit code 3'; Exit = '{"exitCode":3}'; Answer = 'failed'; First = 'The worker ended with exit code 3. ' }
            @{ Name = 'no exit.json'; Exit = $null; Answer = 'not-running'; First = 'The worker process ended, and it wrote no exit code. ' }
            @{ Name = 'an exit.json that cannot be read'; Exit = '{ broken'; Answer = 'not-known'; First = 'The script could not read exit.json in the worker folder. ' }
        ) {
            # SF-PC-COPILOT-DENIALS-1: silence reads as "none denied" (CLAUDE.md
            # hard rule 13). worker.log holds a denial in the shape of Claude
            # Code: the script must not read it as output of Copilot CLI.
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
            Mock -ModuleName SoftwareFactory Read-SfPcWorkerDenials { throw 'no read of worker.log in this test' }
            $folder = New-SfTestFolder -Clone
            # A worker.json with no tool: the tool comes from the status script.
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{"id":4242,"startTicks":639003000000000000}')
            if ($null -ne $Exit) { [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), $Exit) }
            Write-SfTestLog -Folder $folder -Text (New-SfTestResultJson -Denials @(New-SfTestDenial))
            $in = New-SfTestInput -Script status -WorkType 'copilot-cli-pc-builder'
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson $in -WorkType 'copilot-cli-pc-builder' -Tool copilot-cli
            $r.Doc.result | Should -BeExactly $Answer
            $r.Doc.reason | Should -BeExactly ($First + 'Permission denials of Copilot CLI: Not known. The factory cannot read denied tool calls from the output of Copilot CLI.')
            Should -Invoke -ModuleName SoftwareFactory Read-SfPcWorkerDenials -Times 0 -Exactly
            $read = InModuleScope SoftwareFactory -Parameters @{ j = $r.Json; i = $in } { param($j, $i) ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode 0 -InputJson $i }
            $read.Result | Should -BeExactly 'ok' -Because $read.Reason
        }

        It 'the Copilot CLI builder: a worker that <Name> has no words about denials' -ForEach @(
            @{ Name = 'runs'; Record = $true; Answer = 'running'; Reason = $null }
            @{ Name = 'never started here'; Record = $false; Answer = 'not-running'; Reason = 'No worker started in this folder on this PC.' }
        ) {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $true }
            $folder = New-SfTestFolder -Clone
            if ($Record) { Write-SfTestRecord -Folder $folder }
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status -WorkType 'copilot-cli-pc-builder') -WorkType 'copilot-cli-pc-builder' -Tool copilot-cli
            $r.Doc.result | Should -BeExactly $Answer
            $r.Doc['reason'] | Should -BeExactly $Reason
        }

        It 'the longest reason fits the schema: 9 denials with long tool names and commands, and the longest exit code' {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
            $folder = New-SfTestFolder -Clone
            Write-SfTestRecord -Folder $folder
            Write-SfTestExit -Folder $folder -Code ([int]::MinValue)
            $list = @(1..9 | ForEach-Object { New-SfTestDenial -Tool ('T' * 5000) -Command ('"' * 5000) })
            Write-SfTestLog -Folder $folder -Text (New-SfTestResultJson -Denials $list)
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.result | Should -BeExactly 'failed'
            $r.Doc.reason.Length | Should -BeLessOrEqual 1000
            $r.Doc.reason | Should -Match 'and 6 more\.$'
            $read = InModuleScope SoftwareFactory -Parameters @{ j = $r.Json; i = (New-SfTestInput -Script status) } { param($j, $i) ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode 0 -InputJson $i }
            $read.Result | Should -BeExactly 'ok' -Because $read.Reason
        }

        It 'the real wrapper: a tool that writes a line on stderr and the JSON result on stdout gives the denied command' {
            $folder = New-SfTestFolder -Clone
            $json = New-SfTestResultJson -Denials @(New-SfTestDenial)
            $jsonFile = Join-Path $folder 'result-to-print.json'
            [System.IO.File]::WriteAllText($jsonFile, $json)
            $tool = "[Console]::Error.WriteLine('Warning: a message on stderr'); [Console]::Out.WriteLine([System.IO.File]::ReadAllText('$jsonFile')); exit 0"
            $proc = InModuleScope SoftwareFactory -Parameters @{ f = $folder; x = $script:pwsh; t = $tool } {
                param($f, $x, $t) Start-SfPcWorkerProcess -Folder $f -FilePath $x -Arguments @('-NoProfile', '-NonInteractive', '-Command', $t) -WorkingDirectory (Join-Path $f 'clone')
            }
            Wait-SfTestWorkerExit -Folder $folder -Process $proc | Should -Be 0
            $until = [DateTime]::UtcNow.AddSeconds(30)
            while ((InModuleScope SoftwareFactory -Parameters @{ i = $proc.Id; s = $proc.StartTicks } { param($i, $s) Test-SfPcWorkerProcess -Id $i -StartTicks $s }) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), (@{ id = $proc.Id; startTicks = $proc.StartTicks; tool = 'claude-code' } | ConvertTo-Json))
            $r = Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)
            $r.Doc.result | Should -BeExactly 'finished'
            $r.Doc.reason | Should -BeExactly 'Claude Code denied 1 tool call: Bash "gh api repos/contoso/target/issues/comments/5001".'
        }
    }
}

Describe 'the tool and the brief of a PC worker' {
    It 'Claude Code runs with -p and no prompt that waits for a person' {
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool claude-code -Brief 'the brief' }
        $c.FilePath | Should -BeExactly 'claude'
        # --output-format json (SF-PC-BUILDER-GH-DENIED-1): the result in
        # worker.log names each permission denial, so the status script can
        # say which command Claude Code refused.
        # --allowedTools Bash,PowerShell (SF-PC-BUILDER-GH-DENIED-1): on
        # Windows Claude Code has a PowerShell tool beside Bash. The fourth
        # sandbox run (2026-12-10) measured that Bash alone denied the
        # builder's PowerShell test runs.
        $c.Arguments | Should -Be @('-p', 'the brief', '--permission-mode', 'acceptEdits', '--allowedTools', 'Bash,PowerShell', '--permission-prompts', 'none', '--output-format', 'json')
    }

    It 'Claude Code allows both shell tools, Bash and PowerShell, and no other tool by name' {
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool claude-code -Brief 'the brief' }
        $i = [array]::IndexOf($c.Arguments, '--allowedTools')
        $i | Should -BeGreaterThan 0
        @($c.Arguments | Where-Object { $_ -eq '--allowedTools' }).Count | Should -Be 1
        $tools = @($c.Arguments[$i + 1] -split ',')
        $tools | Should -Be @('Bash', 'PowerShell')
    }

    It 'GitHub Copilot CLI runs with -p, every tool, and no curl' {
        $c = InModuleScope SoftwareFactory { Get-SfPcWorkerCommand -Tool copilot-cli -Brief 'the brief' }
        $c.FilePath | Should -BeExactly 'copilot'
        $c.Arguments | Should -Be @('-p', 'the brief', '--allow-all-tools', '--deny-tool', 'shell(curl)')
    }

    It 'the brief names the job, the branch, the agent file and both end record lines, and only fields of the input' {
        $in = (New-SfTestInput -Job 12) | ConvertFrom-Json -AsHashtable
        $brief = InModuleScope SoftwareFactory -Parameters @{ i = $in } { param($i) Get-SfPcWorkerBrief -InputDocument $i -AgentFile '.claude/agents/factory-builder.md' -StartRecordId 5001 }
        $brief | Should -Match 'builder for job ticket issue 12 of contoso/target, round 1 of 3\.'
        $brief | Should -Match 'Read the file \.claude/agents/factory-builder\.md'
        $brief | Should -Match 'Work only on the branch factory/job-12\. Push only to that branch\.'
        $brief | Should -Match '"end worker builder round 1 commit none result finished"'
        $brief | Should -Match '"end worker builder round 1 commit none result failed"'
        # The start record by its comment id only, as the cloud worker reads
        # it: a newer comment with the same first line is never the task.
        $brief | Should -Match 'Get-SfWorkerJobText -Repository contoso/target -Issue 12 -StartRecord 5001\)'
        $brief | Should -Not -Match 'newest'
        $brief | Should -Not -Match 'issues/12/comments'
        $brief | Should -Not -Match 'start worker '
    }

    It 'the brief of a <Kind> asks for one record comment with the record line of its start record, and the end record failed only when it cannot finish' -ForEach @(
        @{ Kind = 'reviewer'; Words = 'Verdict: SHIP|Verdict: FIX FIRST' }
        @{ Kind = 'security-reviewer'; Words = 'Verdict: CLEAN|Verdict: FIX FIRST' }
    ) {
        $in = (New-SfTestInput -Kind $Kind -WorkType 'claude-reviewer') | ConvertFrom-Json -AsHashtable
        $in['startCommit'] = 'a' * 40
        $brief = InModuleScope SoftwareFactory -Parameters @{ i = $in } { param($i) Get-SfPcWorkerBrief -InputDocument $i -AgentFile '.claude/agents/factory-reviewer.md' -StartRecordId 5002 }
        $brief | Should -Match 'Get-SfWorkerJobText -Repository contoso/target -Issue [0-9]+ -StartRecord 5002\)'
        foreach ($w in $Words.Split('|')) { $brief | Should -Match ([regex]::Escape($w)) }
        $brief | Should -Match 'Record line:'
        $brief | Should -Match 'Post no end record after it\.'
        $brief | Should -Match ([regex]::Escape("end worker $Kind round 1 commit $('a' * 40) result failed"))
        $brief | Should -Not -Match 'result finished'
    }
}

Describe 'the worker process on this PC (real local processes)' {
    It 'a worker ends, and exit.json holds its exit code: the status script reads failed' {
        $folder = New-SfTestFolder -Clone
        $proc = InModuleScope SoftwareFactory -Parameters @{ f = $folder; p = $script:pwsh } {
            param($f, $p) Start-SfPcWorkerProcess -Folder $f -FilePath $p -Arguments @('-NoProfile', '-NonInteractive', '-Command', 'Write-Output worker-ran; exit 3') -WorkingDirectory (Join-Path $f 'clone')
        }
        $proc.Id | Should -BeGreaterThan 0
        Wait-SfTestWorkerExit -Folder $folder -Process $proc | Should -Be 3
        [System.IO.File]::ReadAllText((Join-Path $folder 'worker.log')) | Should -Match 'worker-ran'
        # The wrapper ends after the tool.
        $until = [DateTime]::UtcNow.AddSeconds(30)
        while ((InModuleScope SoftwareFactory -Parameters @{ i = $proc.Id; s = $proc.StartTicks } { param($i, $s) Test-SfPcWorkerProcess -Id $i -StartTicks $s }) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), (@{ id = $proc.Id; startTicks = $proc.StartTicks; tool = 'claude-code' } | ConvertTo-Json))
        (Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)).Doc.result | Should -BeExactly 'failed'
    }

    It 'a worker that runs reads as running, and the stop ends it and the processes it started' {
        $folder = New-SfTestFolder -Clone
        $proc = InModuleScope SoftwareFactory -Parameters @{ f = $folder; p = $script:pwsh } {
            # The tool starts one more process, writes its id, and sleeps.
            # -NoNewWindow: the child shares the hidden console of the worker.
            # Without it, Windows gives the child a console window of its own
            # on the owner's screen.
            $tool = '$c = Start-Process -FilePath ([System.Environment]::ProcessPath) -ArgumentList ''-NoProfile'', ''-NonInteractive'', ''-Command'', ''Start-Sleep -Seconds 120'' -NoNewWindow -PassThru; [System.IO.File]::WriteAllText((Join-Path (Get-Location).ProviderPath ''child.txt''), [string]$c.Id); Start-Sleep -Seconds 120'
            Start-SfPcWorkerProcess -Folder $f -FilePath $p -Arguments @('-NoProfile', '-NonInteractive', '-Command', $tool) -WorkingDirectory (Join-Path $f 'clone')
        }
        $childFile = Join-Path $folder 'clone/child.txt'
        try {
            Wait-SfTestFile -Path $childFile -Seconds 60 | Should -BeTrue
            $children = @([int][System.IO.File]::ReadAllText($childFile))
            if ($IsWindows) {
                # The worker shows no window on the owner's screen: no process
                # of it (the wrapper, the tool, its child, their console host)
                # has a visible main window. Get-CimInstance is in this test
                # only, never in the module (the scan below).
                $tree = @($proc.Id) + $children
                $tree += @(Get-CimInstance Win32_Process | Where-Object { $tree -contains [int]$_.ParentProcessId } | ForEach-Object { [int]$_.ProcessId })
                $tree.Count | Should -BeGreaterThan 2
                foreach ($id in $tree) {
                    $one = Get-Process -Id $id -ErrorAction SilentlyContinue
                    if ($one) { $one.MainWindowHandle | Should -Be ([IntPtr]::Zero) -Because "process $id ($($one.ProcessName)) of the worker" }
                }
            }
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), (@{ id = $proc.Id; startTicks = $proc.StartTicks; tool = 'claude-code' } | ConvertTo-Json))
            (Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)).Doc.result | Should -BeExactly 'running'

            (Invoke-SfTestScript -Script stop -Folder $folder -InputJson (New-SfTestInput -Script stop)).Doc.result | Should -BeExactly 'stopped'
            (Invoke-SfTestScript -Script status -Folder $folder -InputJson (New-SfTestInput -Script status)).Doc.result | Should -BeExactly 'not-running'
            $children.Count | Should -Be 1
            $until = [DateTime]::UtcNow.AddSeconds(15)
            while ((Get-Process -Id $children[0] -ErrorAction SilentlyContinue) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
            Get-Process -Id $children[0] -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
        finally {
            try { (Get-Process -Id $proc.Id -ErrorAction Stop).Kill($true) } catch { $null = $_ }
            if ([System.IO.File]::Exists($childFile)) { try { (Get-Process -Id ([int][System.IO.File]::ReadAllText($childFile)) -ErrorAction Stop).Kill($true) } catch { $null = $_ } }
        }
    }

    It 'a process id that another process has now is not the worker' {
        $other = [System.Diagnostics.Process]::GetCurrentProcess()
        InModuleScope SoftwareFactory -Parameters @{ i = $other.Id } { param($i) Test-SfPcWorkerProcess -Id $i -StartTicks 1 } | Should -BeFalse
        InModuleScope SoftwareFactory -Parameters @{ i = $other.Id } { param($i) Stop-SfPcWorkerProcess -Id $i -StartTicks 1 } | Should -BeExactly 'not-running'
    }

    It 'the run of a start script ends while the worker it started still runs (measured hang of 2026-12-05)' {
        # A start script that starts a worker that sleeps 60 seconds.
        $folder = New-SfTestFolder -Clone
        $script = @'
param([string]$InputPath, [string]$ResultPath)
Import-Module $env:SF_MODULE_PATH
$folder = (Get-Location).ProviderPath
$p = & (Get-Module SoftwareFactory) { param($f, $x) Start-SfPcWorkerProcess -Folder $f -FilePath $x -Arguments @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 60') -WorkingDirectory (Join-Path $f 'clone') } $folder ([System.Environment]::ProcessPath)
[System.IO.File]::WriteAllText((Join-Path $folder 'pid.txt'), "$($p.Id)")
$in = [System.IO.File]::ReadAllText($InputPath) | ConvertFrom-Json -AsHashtable
$doc = [ordered]@{ schemaVersion = 1; script = 'start'; workType = $in.workType; job = $in.job; kind = $in.kind; round = $in.round; startCommit = $in.startCommit; result = 'started' }
[System.IO.File]::WriteAllText($ResultPath, ($doc | ConvertTo-Json))
exit 0
'@
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $ran = InModuleScope SoftwareFactory -Parameters @{ s = $script; i = (New-SfTestInput); f = $folder; m = $script:manifest } {
            param($s, $i, $f, $m) Invoke-SfWorkerScript -ScriptText $s -InputJson $i -TimeoutSeconds 60 -WorkingDirectory $f -Environment @{ SF_MODULE_PATH = $m }
        }
        $watch.Stop()
        try {
            $ran.ExitCode | Should -Be 0
            $ran.Json | Should -Match '"started"'
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 40
        }
        finally {
            $pidFile = Join-Path $folder 'pid.txt'
            if ([System.IO.File]::Exists($pidFile)) { try { (Get-Process -Id ([int][System.IO.File]::ReadAllText($pidFile)) -ErrorAction Stop).Kill($true) } catch { $null = $_ } }
        }
    }

    It 'the script runner reads the answer when the script ends, also while a process that the script started holds its output open' {
        # The child inherits the output of the script (Start-Process with
        # -NoNewWindow, so it also shares the script's console and opens no
        # window). A wait for the end of that output would last 45 seconds.
        $folder = New-SfTestFolder -Clone
        $script = @'
param([string]$InputPath, [string]$ResultPath)
$folder = (Get-Location).ProviderPath
$c = Start-Process -FilePath ([System.Environment]::ProcessPath) -ArgumentList '-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 45' -NoNewWindow -PassThru
[System.IO.File]::WriteAllText((Join-Path $folder 'pid.txt'), "$($c.Id)")
$in = [System.IO.File]::ReadAllText($InputPath) | ConvertFrom-Json -AsHashtable
$doc = [ordered]@{ schemaVersion = 1; script = 'start'; workType = $in.workType; job = $in.job; kind = $in.kind; round = $in.round; startCommit = $in.startCommit; result = 'started' }
[System.IO.File]::WriteAllText($ResultPath, ($doc | ConvertTo-Json))
exit 0
'@
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $ran = InModuleScope SoftwareFactory -Parameters @{ s = $script; i = (New-SfTestInput); f = $folder } {
                param($s, $i, $f) Invoke-SfWorkerScript -ScriptText $s -InputJson $i -TimeoutSeconds 60 -WorkingDirectory $f
            }
            $watch.Stop()
            $ran.ExitCode | Should -Be 0
            $ran.Json | Should -Match '"started"'
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 30
        }
        finally {
            $pidFile = Join-Path $folder 'pid.txt'
            if ([System.IO.File]::Exists($pidFile)) { try { (Get-Process -Id ([int][System.IO.File]::ReadAllText($pidFile)) -ErrorAction Stop).Kill($true) } catch { $null = $_ } }
        }
    }
}

Describe 'the brief reaches the tool whole (real files on a planted PATH, the real wrapper)' {
    # Re-review finding of 2026-12-08 (SF-PC-TOOL-SIGNIN-1): a batch file
    # (.cmd) cuts its arguments at the first line break, so a worker started
    # through claude.cmd got only the first line of its brief. An npm install
    # puts claude.ps1 beside claude.cmd, and PowerShell finds the script
    # first. The worker must run that script, and never the batch file.
    BeforeAll {
        function New-SfTestNpmFolder {
            <#
                A folder that is the whole PATH. claude.ps1 writes the
                arguments it got to ps1-args.json. -Batch: claude.cmd beside
                it writes cmd-ran.txt (Windows). -BatchOnly: claude.cmd and
                no script.
            #>
            param([switch]$Batch, [switch]$BatchOnly)
            $dir = Join-Path $TestDrive ('npm-' + [guid]::NewGuid().ToString('n'))
            $null = [System.IO.Directory]::CreateDirectory($dir)
            if (-not $BatchOnly) {
                $argsFile = Join-Path $dir 'ps1-args.json'
                [System.IO.File]::WriteAllText((Join-Path $dir 'claude.ps1'), "[System.IO.File]::WriteAllText('$argsFile', (ConvertTo-Json -InputObject @(`$args) -Compress)); exit 0")
            }
            if ($Batch -or $BatchOnly) {
                $cmdMarker = Join-Path $dir 'cmd-ran.txt'
                [System.IO.File]::WriteAllText((Join-Path $dir 'claude.cmd'), "@echo %*> `"$cmdMarker`"`r`n")
            }
            $dir
        }
        function Invoke-SfTestOnPath {
            <# Runs -Action with PATH set to -Dir only, and the guard's claude function out of the way; puts both back. #>
            param([string]$Dir, [scriptblock]$Action)
            $oldPath = $env:PATH
            Remove-Item -LiteralPath 'function:claude' -ErrorAction SilentlyContinue
            try {
                $env:PATH = $Dir
                & $Action
            }
            finally {
                $env:PATH = $oldPath
                Block-SfExternalCalls
            }
        }
    }

    It 'the start script runs the claude.ps1 that PowerShell finds first, and the tool gets every line of the brief' {
        $dir = New-SfTestNpmFolder -Batch:$IsWindows
        $folder = New-SfTestFolder -Clone
        $inputJson = New-SfTestInput
        $r = Invoke-SfTestOnPath -Dir $dir -Action { Invoke-SfTestScript -Folder $folder -InputJson $inputJson }
        $r.Doc.result | Should -BeExactly 'started'
        # worker.json holds the id and the start time of the worker.
        $proc = [System.IO.File]::ReadAllText((Join-Path $folder 'worker.json')) | ConvertFrom-Json
        Wait-SfTestWorkerExit -Folder $folder -Process $proc | Should -Be 0
        [System.IO.File]::Exists((Join-Path $dir 'cmd-ran.txt')) | Should -BeFalse -Because 'the batch file must never get the brief'
        $argsFile = Join-Path $dir 'ps1-args.json'
        [System.IO.File]::Exists($argsFile) | Should -BeTrue -Because 'the worker runs claude.ps1'
        $got = [string[]]([System.IO.File]::ReadAllText($argsFile) | ConvertFrom-Json)
        $want = InModuleScope SoftwareFactory -Parameters @{ j = $inputJson } {
            param($j)
            $in = ConvertFrom-Json -InputObject $j -AsHashtable
            (Get-SfPcWorkerCommand -Tool claude-code -Brief (Get-SfPcWorkerBrief -InputDocument $in -AgentFile '.claude/agents/factory-builder.md' -StartRecordId 5001)).Arguments
        }
        $want[1].Contains("`n") | Should -BeTrue -Because 'the brief has more than one line'
        $got.Count | Should -Be $want.Count
        for ($i = 0; $i -lt $want.Count; $i++) { $got[$i] | Should -BeExactly $want[$i] }
    }

    It 'a brief with line breaks, quotes and an ampersand reaches the resolved program whole, as the wrapper runs it' {
        $dir = New-SfTestNpmFolder -Batch:$IsWindows
        $folder = New-SfTestFolder -Clone
        $brief = "line one`nline two with `"double`" and 'single' quotes & an ampersand`nline three: the end"
        $resolved = Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Resolve-SfPcToolProgram -Name claude } }
        $resolved.Kind | Should -BeExactly 'script'
        $proc = InModuleScope SoftwareFactory -Parameters @{ f = $folder; p = $resolved.Path; b = $brief } {
            param($f, $p, $b) Start-SfPcWorkerProcess -Folder $f -FilePath $p -Arguments @('-p', $b, '--permission-mode', 'acceptEdits') -WorkingDirectory (Join-Path $f 'clone')
        }
        Wait-SfTestWorkerExit -Folder $folder -Process $proc | Should -Be 0
        $got = [string[]]([System.IO.File]::ReadAllText((Join-Path $dir 'ps1-args.json')) | ConvertFrom-Json)
        $got | Should -Be @('-p', $brief, '--permission-mode', 'acceptEdits')
        [System.IO.File]::Exists((Join-Path $dir 'cmd-ran.txt')) | Should -BeFalse
    }

    # On Windows only: only Windows finds a claude.cmd as the claude command.
    It 'a claude.cmd with no script beside it starts no worker: the start answers failed, and says why' -Skip:(-not $IsWindows) {
        $dir = New-SfTestNpmFolder -BatchOnly
        $folder = New-SfTestFolder -Clone
        $inputJson = New-SfTestInput
        $r = Invoke-SfTestOnPath -Dir $dir -Action { Invoke-SfTestScript -Folder $folder -InputJson $inputJson }
        $r.Doc.result | Should -BeExactly 'failed'
        $r.Doc.reason | Should -BeExactly 'The claude command on this PC is a batch file (.cmd or .bat). A batch file cuts the brief at its first line break, so the script started no worker.'
        [System.IO.File]::Exists((Join-Path $folder 'worker.json')) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $dir 'cmd-ran.txt')) | Should -BeFalse
    }
}

Describe 'the script templates of the PC builders' {
    It 'each template of <Key> runs in a child pwsh and imports the module from SF_MODULE_PATH' -ForEach @(
        @{ Key = 'claude-code-pc-builder' }, @{ Key = 'copilot-cli-pc-builder' }
    ) {
        $other = if ($Key -ceq 'claude-code-pc-builder') { 'copilot-cli-pc-builder' } else { 'claude-code-pc-builder' }
        foreach ($name in 'start', 'status', 'stop') {
            $text = [System.IO.File]::ReadAllText((Join-Path $script:templates "$Key/$name.ps1"))
            # A start for another work type is refused, so no tool starts; a
            # status or a stop in a folder where nothing started answers
            # not-running.
            $in = if ($name -ceq 'start') { New-SfTestInput -Script start -WorkType $other } else { New-SfTestInput -Script $name -WorkType $Key }
            $folder = New-SfTestFolder -Clone
            $ran = InModuleScope SoftwareFactory -Parameters @{ s = $text; i = $in; f = $folder; m = $script:manifest } {
                param($s, $i, $f, $m) Invoke-SfWorkerScript -ScriptText $s -InputJson $i -TimeoutSeconds 120 -WorkingDirectory $f -Environment @{ SF_MODULE_PATH = $m }
            }
            $read = InModuleScope SoftwareFactory -Parameters @{ j = $ran.Json; c = $ran.ExitCode; i = $in } { param($j, $c, $i) ConvertFrom-SfWorkerScriptResult -Json $j -ExitCode $c -InputJson $i }
            $read.Result | Should -BeExactly 'ok' -Because "the $name script of $Key answers: $($read.Reason)"
            $expected = if ($name -ceq 'start') { 'refused' } else { 'not-running' }
            $read.Document['result'] | Should -BeExactly $expected
        }
    }

    It 'each template names its own work type, tool and agent file, as the catalogue does' {
        $catalog = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json')) | ConvertFrom-Json -AsHashtable
        $tools = @{ 'claude-code-pc-builder' = 'claude-code'; 'copilot-cli-pc-builder' = 'copilot-cli' }
        $checked = 0
        foreach ($key in $tools.Keys) {
            $entry = @($catalog.workTypes | Where-Object { $_.key -ceq $key })[0]
            foreach ($name in 'start', 'status', 'stop') {
                $entry.scripts[$name] | Should -BeExactly ".factory/work-types/$key/$name.ps1"
                $code = Get-SfCodeOnly -Language PowerShell -Text ([System.IO.File]::ReadAllText((Join-Path $script:templates "$key/$name.ps1")))
                $code | Should -Match ([regex]::Escape("Invoke-SfPcWorkerScript -Script $name -WorkType '$key' -Tool $($tools[$key]) -AgentFile '$($entry.agentFile.path)'"))
                $checked++
            }
        }
        $checked | Should -Be 6
    }
}

Describe 'no call that only one operating system has' {
    BeforeAll {
        $script:osFiles = @(
            'src/SoftwareFactory/Public/Invoke-SfPcWorkerRun.ps1'
            'src/SoftwareFactory/Public/Invoke-SfPcWorkerScript.ps1'
            'src/SoftwareFactory/Private/workers/PcWorkerStart.ps1'
            'src/SoftwareFactory/Private/workers/PcWorkerScript.ps1'
            'src/SoftwareFactory/Private/workers/PcWorkerDenialReport.ps1'
            'src/SoftwareFactory/Private/workers/PcWorkerFolder.ps1'
            'src/SoftwareFactory/Private/external/PcWorkerProcess.ps1'
            'src/SoftwareFactory/Private/external/PcWorkerGitHub.ps1'
            'src/SoftwareFactory/Private/external/PcToolSignInProcess.ps1'
            'src/SoftwareFactory/Private/workers/PcToolSignIn.ps1'
            'src/SoftwareFactory/Templates/pc-worker-task.prompt.md'
        ) + @(foreach ($k in 'claude-code-pc-builder', 'copilot-cli-pc-builder') { foreach ($n in 'start', 'status', 'stop') { "src/SoftwareFactory/Templates/bootstrap/work-types/$k/$n.ps1" } })
        $script:osPatterns = @(
            'ScheduledTask', 'schtasks', 'launchctl', 'launchd', 'crontab', 'systemctl', 'HKLM:', 'HKCU:', 'Registry::', 'Microsoft\.Win32',
            '[A-Za-z]:\\', '\\\\', 'LOCALAPPDATA', 'APPDATA', 'USERPROFILE', '/Users/', '/home/', '/Library/', 'cmd\.exe', 'powershell\.exe',
            '\.exe\b', 'Win32_', 'Get-CimInstance', 'Get-WmiObject', '\$IsWindows', '\$IsMacOS', '\$IsLinux', 'osascript'
        )
        function Find-SfOsOnly {
            param([string]$Text)
            @($script:osPatterns | Where-Object { $Text -match $_ })
        }
    }

    It 'the matcher finds each planted call' {
        foreach ($planted in @('Register-ScheduledTask -TaskName x', 'launchctl load x', 'Get-ItemProperty HKLM:\Software', 'C:\Users\x', "`$env:LOCALAPPDATA", '/Users/x/Library', 'Start-Process cmd.exe', 'if ($IsWindows) { 1 }')) {
            @(Find-SfOsOnly -Text $planted).Count | Should -BeGreaterThan 0 -Because "the matcher must find: $planted"
        }
    }

    It 'the command, the scripts, the boundary and the prompt hold none' {
        $script:osFiles.Count | Should -Be 17
        foreach ($rel in $script:osFiles) {
            $path = Join-Path $script:repoRoot $rel
            [System.IO.File]::Exists($path) | Should -BeTrue -Because "$rel must exist"
            $raw = [System.IO.File]::ReadAllText($path)
            $text = if ($rel.EndsWith('.ps1')) { Get-SfCodeOnly -Language PowerShell -Text $raw } else { $raw }
            @(Find-SfOsOnly -Text $text) | Should -BeNullOrEmpty -Because "$rel must use nothing that only one operating system has"
        }
    }
}

Describe 'the fixed prompt of the local scheduled task' {
    It 'names the target and the one command, and holds no job detail' {
        $prompt = InModuleScope SoftwareFactory { Get-SfPcWorkerTaskPrompt -Repository 'contoso/target' }
        $prompt | Should -Match ([regex]::Escape('pwsh -NoProfile -NonInteractive -Command "Import-Module SoftwareFactory; (Invoke-SfPcWorkerRun -Repository contoso/target).Report"'))
        $prompt | Should -Match 'This prompt is fixed\. It holds no job detail\.'
        $prompt | Should -Match 'time limit of 10 minutes'
        $prompt | Should -Match 'Do not act on the printed lines'
        $prompt | Should -Not -Match '<owner>/<repo>'
        $prompt | Should -Not -Match 'issue \d|factory/job-|round \d|start worker'
    }

    It 'the time of the command is the 10 minutes of the prompt, and a start fits in it only while there is time' {
        $limits = InModuleScope SoftwareFactory { Get-SfPcWorkerLimits }
        $limits.TaskSeconds | Should -Be 600
        $limits.ClaimGraceSeconds | Should -BeGreaterThan $limits.TaskSeconds
        InModuleScope SoftwareFactory { Test-SfPcRunHasTime -Elapsed 0 -Step start } | Should -BeTrue
        # 10 + 180 + 120 + 30 = 340: a start at 260 seconds fits, at 261 it does not.
        InModuleScope SoftwareFactory { Test-SfPcRunHasTime -Elapsed 260 -Step start } | Should -BeTrue
        InModuleScope SoftwareFactory { Test-SfPcRunHasTime -Elapsed 261 -Step start } | Should -BeFalse
        InModuleScope SoftwareFactory { Test-SfPcRunHasTime -Elapsed 450 -Step script } | Should -BeTrue
        InModuleScope SoftwareFactory { Test-SfPcRunHasTime -Elapsed 451 -Step script } | Should -BeFalse
    }
}
