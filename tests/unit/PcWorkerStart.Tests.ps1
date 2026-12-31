#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKER-START-PC-1 (design section 7, How a worker starts, the place pc):
# the command that the local scheduled task of Claude Code Desktop runs on the
# owner's PC, Invoke-SfPcWorkerRun.
#
# What is proven here:
# - the command chooses a start record by its author;
# - it starts nothing for a start record with its end record;
# - the start script comes from the default branch, and the worker gets a
#   clone of the default branch, never of the job branch;
# - refused or failed gives the end record failed; Not known writes nothing;
# - a worker that ended with no end record gets the end record failed;
# - the stop script runs for a stopped job;
# - the shared PC limit holds: with 4 PC builders running, no fifth starts;
# - a run stopped at any point, followed by later runs, starts at most one
#   worker for a start record (CLAUDE.md hard rule 3);
# - the pause stops new workers; a read that fails is Not known;
# - a worker whose folder the command cannot find is Not known: no script runs
#   for it, and it gets no end record (SF-PC-WORKER-FOLDER-MOVE-1);
# - the denied commands of a worker that ended show in one report, one time
#   (SF-PC-OWN-END-DENIALS-1).
#
# The boundary functions are mocked with a small model of one target. Every
# fake has a call limit, so a loop with no limit fails the test and never
# hangs (writing-tests skill).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:repo = 'contoso/target'
    $script:pcBuilder = 'claude-code-pc-builder'
    $script:copilotBuilder = 'copilot-cli-pc-builder'
    $script:settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:commitA = 'a' * 40
    $script:start = [DateTimeOffset]::Parse('2026-12-05T10:00:00Z')

    # SF-TEST-PATH-LENGTH-1: the worker folders are in one folder with a short
    # name in the temporary folder, not in TestDrive. The factory refuses a
    # clone path longer than 160 characters, and TestDrive adds 37 characters
    # to the temporary folder path: with a longer one, 43 tests failed. No
    # -Force: a folder that exists is an error, so two test runs never share
    # one. AfterAll removes it.
    $script:workerRoots = Join-Path ([System.IO.Path]::GetTempPath()) ('sfw-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
    $null = New-Item -ItemType Directory -Path $script:workerRoots -ErrorAction Stop
    $script:workerRootCount = 0

    function New-SfTestStartBody {
        <# A start record as the coordinator writes it (its own writer). #>
        param([string]$Kind = 'builder', [int]$Round = 1, [string]$StartCommit = '', [string]$WorkType = $script:pcBuilder, [string]$RulesCommit = '', [long]$Issue = 7)
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; w = $WorkType; u = $RulesCommit; i = $Issue } {
            param($k, $r, $c, $w, $u, $i)
            New-SfWorkerStartRecord -Issue $i -Item 'SB-EXAMPLE-1' -Kind $k -Round $r -StartCommit $c -WorkType $w -StartScript ".factory/work-types/$w/start.ps1" -RulesCommit $u
        }
    }
    function New-SfTestEndBody {
        param([string]$Kind = 'builder', [int]$Round = 1, [string]$StartCommit = '', [string]$Result = 'finished')
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; x = $Result } {
            param($k, $r, $c, $x)
            New-SfWorkerEndLine -Kind $k -Round $r -StartCommit $c -Result $x
        }
    }
    function New-SfTestClaimBody {
        param([string]$Kind = 'builder', [int]$Round = 1, [string]$WorkType = $script:pcBuilder)
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; w = $WorkType } {
            param($k, $r, $w)
            New-SfWorkerClaimLine -Worker ([ordered]@{ kind = $k; round = $r; startCommit = $null; workType = $w }) -Token ('t' * 32)
        }
    }

    function New-SfTestStatusBody {
        <# The coordinator's status comment (its own writer), with the read wait mark, or with a count under the limit. #>
        param([switch]$Mark, [long]$Issue = 7, [string]$Since = '2026-12-24T09:30:00Z')
        InModuleScope SoftwareFactory -Parameters @{ m = [bool]$Mark; i = $Issue; s = $Since } {
            param($m, $i, $s)
            ConvertTo-SfStatusComment -Status ([ordered]@{
                    schemaVersion = 6; issue = $i; item = 'SB-EXAMPLE-1'; state = 'building'; round = 1; workType = $null; ciRunners = $null
                    review = [ordered]@{ verdict = 'none'; commit = $null; link = $null }
                    security = [ordered]@{ needed = $false; verdict = 'none'; commit = $null; link = $null }
                    ciResult = [ordered]@{ result = 'none'; commit = $null; link = $null }
                    needsOwner = $false; failedReadRuns = $(if ($m) { 3 } else { 2 }); failedReadSince = $s
                    readWaitAt = $(if ($m) { '2026-12-24T12:00:00Z' } else { $null }); staleHead = $null; ownerMerge = $null
                    reason = 'Not known: the coordinator could not read its branch.'
                    doneMeans = [ordered]@{ answer = 'none'; sentences = @() }; merge = $null
                })
        }
    }

    # ---- a model of one target repository, for the boundary mocks ----
    function New-SfTestHub {
        <#
            A target with job tickets. Issue 1 is the lock issue and the
            control issue (the settings sample). Each issue is created by
            Add-SfTestIssue.
        #>
        @{
            nextId        = [long]5000
            files         = @{
                '.factory/settings.json'                       = $script:settingsText
                '.factory/work-types.json'                     = $script:registryText
                ".factory/work-types/$script:pcBuilder/start.ps1"      = '# the start script of main'
                ".factory/work-types/$script:pcBuilder/status.ps1"     = '# the status script of main'
                ".factory/work-types/$script:pcBuilder/stop.ps1"       = '# the stop script of main'
                ".factory/work-types/$script:copilotBuilder/start.ps1" = '# the copilot start script of main'
                ".factory/work-types/$script:copilotBuilder/status.ps1" = '# the copilot status script of main'
                ".factory/work-types/claude-reviewer/start.ps1"        = '# the reviewer start script of main'
            }
            # The job branch holds another start script: it must never run.
            jobBranchFiles = @{ ".factory/work-types/$script:pcBuilder/start.ps1" = '# a start script that a builder wrote on the job branch' }
            issues        = [ordered]@{}
            comments      = @{}
            # The identity of gh on the PC: the owner's login, no GitHub App
            # (measured, design section 5, SF-BUILDER-SOURCE-1).
            login         = 'contoso-owner'
            loginFails    = $false
            steps         = 0
            killAt        = 0
            dead          = $false
            calls         = 0
            now           = $script:start
            tick          = [TimeSpan]::FromSeconds(1)
            pause         = 'off'
            listFails     = $false
            commentsFail  = @{}
            onWait        = $null
            onClone       = $null
            beforePost    = $null
            # The workers that run on the PC, by worker folder: running or gone.
            procs         = @{}
            # What each script answers. A scriptblock gets the input document.
            startAnswer   = { param($in) 'started' }
            statusAnswer  = $null
            stopAnswer    = $null
            onStatus      = $null
            # True: the status and the stop script answer with the module's own
            # code for the files in the folder (Get-SfPcWorkerScriptAnswer).
            realScripts   = $false
            scriptRuns    = [System.Collections.Generic.List[object]]::new()
            clones        = [System.Collections.Generic.List[object]]::new()
            cloneFails    = $false
            cloneData     = @{ GitError = "fatal: Remote branch main not found in upstream origin`n"; GitErrorRead = $true }
            namesAtClone  = $null
        }
    }
    function Add-SfTestIssue {
        param($Hub, [long]$Number, [string[]]$Labels = @('factory:building', "worker:$script:pcBuilder", 'round:1'))
        $Hub.issues[[string]$Number] = [ordered]@{ number = $Number; title = "SB-EXAMPLE-${Number}: an example item"; state = 'open'; labels = @($Labels); closed_at = $null }
        $Hub.comments[[string]$Number] = [System.Collections.Generic.List[object]]::new()
    }
    function Add-SfTestComment {
        param($Hub, [long]$Issue = 7, [string]$Body, [string]$Login = 'contoso-owner', [AllowNull()][object]$App = 'claude', [DateTimeOffset]$At = $script:start.AddHours(-1))
        $Hub.nextId++
        $time = $At.ToString('yyyy-MM-ddTHH:mm:ssZ')
        $c = [ordered]@{
            id                       = $Hub.nextId
            body                     = $Body
            user                     = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            created_at               = $time
            updated_at               = $time
        }
        $Hub.comments[[string]$Issue].Add($c)
        $c
    }
    function Add-SfTestStartRecord {
        <# A start record from the coordinator source of the settings sample. #>
        param($Hub, [long]$Issue = 7, [string]$Kind = 'builder', [string]$WorkType = $script:pcBuilder, [string]$RulesCommit = '', [DateTimeOffset]$At = $script:start.AddHours(-1))
        Add-SfTestComment -Hub $Hub -Issue $Issue -Body (New-SfTestStartBody -Kind $Kind -WorkType $WorkType -RulesCommit $RulesCommit -Issue $Issue -StartCommit $(if ($Kind -ne 'builder') { $script:commitA } else { '' })) -At $At
    }
    function Get-SfTestRealAnswer {
        <# What the module's own status or stop script answers in a folder; keeps its reason for the model. #>
        param($In, [string]$Folder)
        $tool = if ([string]$In.workType -ceq $script:copilotBuilder) { 'copilot-cli' } else { 'claude-code' }
        $said = InModuleScope SoftwareFactory -Parameters @{ i = $In; f = $Folder; t = $tool } {
            param($i, $f, $t)
            Get-SfPcWorkerScriptAnswer -Script $i.script -InputDocument $i -WorkType $i.workType -Tool $t -AgentFile 'agent.md' -Folder $f
        }
        $script:hub["$($In.script)Reason"] = $said.Reason
        $said.Result
    }
    function Get-SfTestWorkerFolder {
        <# The folder of the worker of the newest start record of an issue, as the command computes it. #>
        param($Hub, [long]$Issue = 7, [string]$WorkType = $script:pcBuilder)
        InModuleScope SoftwareFactory -Parameters @{ i = $Issue; w = $WorkType; r = $script:repo } {
            param($i, $w, $r)
            Get-SfPcWorkerFolder -Root (Get-SfPcWorkerRoot) -Repository $r -Job $i -Worker ([ordered]@{ kind = 'builder'; round = 1; startCommit = $null; workType = $w })
        }
    }
    function Add-SfTestPcClaim {
        <#
            A claim that this PC won: the claim comment, and the worker folder
            with worker-folder.json, as the command leaves them
            (SF-PC-WORKER-FOLDER-MOVE-1). -NoFolder: the claim alone.
            -StartRecord: another start record id in the folder.
        #>
        param($Hub, [long]$Issue = 7, [string]$WorkType = $script:pcBuilder, [DateTimeOffset]$At, [switch]$NoFolder, [long]$StartRecord = 0)
        $record = @($Hub.comments[[string]$Issue] | Where-Object { ([string]$_.body).StartsWith('start worker ') })[-1]
        if (-not $record) { throw 'The test has no start record for the claim.' }
        $claim = Add-SfTestComment -Hub $Hub -Issue $Issue -Body (New-SfTestClaimBody -WorkType $WorkType) -App $null -At $At
        if (-not $NoFolder) {
            $folder = Get-SfTestWorkerFolder -Hub $Hub -Issue $Issue -WorkType $WorkType
            $null = [System.IO.Directory]::CreateDirectory($folder)
            $id = if ($StartRecord) { $StartRecord } else { [long]$record.id }
            InModuleScope SoftwareFactory -Parameters @{ f = $folder; i = $Issue; w = $WorkType; r = $script:repo; d = $id } {
                param($f, $i, $w, $r, $d)
                Write-SfPcWorkerFolderFile -Folder $f -Repository $r -Job $i -Worker ([ordered]@{ kind = 'builder'; round = 1; startCommit = $null; workType = $w; id = $d })
            }
        }
        $claim
    }
    function Copy-SfTestValue { param($Value) ($Value | ConvertTo-Json -Depth 10 -Compress | ConvertFrom-Json -AsHashtable -NoEnumerate) }
    function Step-SfTestHub {
        <# Counts one step (a post, a clone or a script run), and stops the run at killAt. #>
        param($Hub, [string]$What)
        if ($Hub.dead) { throw "The run stopped before ${What}." }
        $Hub.steps++
        if ($Hub.killAt -and $Hub.steps -eq $Hub.killAt) { $Hub.dead = $true; throw "The run stopped at ${What}." }
    }
    function Test-SfTestCall {
        param($Hub, [string]$What)
        $Hub.calls++
        if ($Hub.calls -gt 2000) { throw 'The model reached its call limit: the run does not stop.' }
        if ($Hub.dead) { throw "GitHub did not answer ${What}: the run stopped." }
    }
    function Get-SfTestFirstLines { param($Hub, [long]$Issue = 7, [string]$Prefix) @($Hub.comments[[string]$Issue] | ForEach-Object { ([string]$_.body).Split("`n")[0] } | Where-Object { $_.StartsWith($Prefix) }) }
    function Get-SfTestRuns { param($Hub, [string]$Script) @($Hub.scriptRuns | Where-Object { $_.Script -ceq $Script }) }

    function Use-SfTestHub {
        <# Points the module's boundary at the model; call inside an It or a BeforeEach. #>
        param($Hub)
        $script:hub = $Hub
        $script:workerRootCount++
        $env:SF_PC_WORKER_ROOT = Join-Path $script:workerRoots ([string]$script:workerRootCount)
        # Each target has its own root: a folder of an earlier test would answer for this one.
        if ([System.IO.Directory]::Exists($env:SF_PC_WORKER_ROOT)) { throw 'Two targets of the tests share one worker root.' }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What "the read of $Path"
            if (-not $h.files.ContainsKey($Path)) { throw "GitHub answered HTTP 404 for GET repos/contoso/target/contents/$Path." }
            [string]$h.files[$Path]
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorDefaultBranch {
            Test-SfTestCall -Hub $script:hub -What 'the read of the default branch'
            'main'
        }
        Mock -ModuleName SoftwareFactory Read-SfPcWorkerLogin {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What 'the read of the user'
            if ($h.loginFails) { throw 'GitHub did not answer the read of the user.' }
            $h.login
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorOpenIssues {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What 'the list of open issues'
            if ($h.listFails) { throw 'GitHub did not answer the list of open issues.' }
            $list = @(
                [ordered]@{ number = 1; title = 'Factory control and locks'; state = 'open'; labels = @() }
                foreach ($i in $h.issues.Values) { [ordered]@{ number = $i.number; title = $i.title; state = $i.state; labels = @($i.labels | ForEach-Object { [ordered]@{ name = $_ } }) } }
            )
            , @($list | ForEach-Object { Copy-SfTestValue $_ })
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorIssue {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What 'the read of the issue'
            $i = $h.issues[[string]$Issue]
            Copy-SfTestValue ([ordered]@{ number = $i.number; title = $i.title; state = $i.state; labels = @($i.labels | ForEach-Object { [ordered]@{ name = $_ } }); closed_at = $i.closed_at })
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorComments {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What 'the read of the comments'
            if ($h.commentsFail.ContainsKey([string]$Issue)) { throw 'GitHub did not answer the read of the comments.' }
            , @($h.comments[[string]$Issue] | ForEach-Object { Copy-SfTestValue $_ })
        }
        Mock -ModuleName SoftwareFactory Add-SfCoordinatorComment {
            $h = $script:hub
            $hook = $h.beforePost
            if ($hook) { $h.beforePost = $null; & $hook }
            Step-SfTestHub -Hub $h -What 'the post of a comment'
            $made = Add-SfTestComment -Hub $h -Issue $Issue -Body $Body -Login $h.login -App $null -At $h.now
            Copy-SfTestValue $made
        }
        Mock -ModuleName SoftwareFactory Get-SfMergeProofList {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What 'the read of the control issue'
            if ($h.pause -eq 'fail') { throw 'GitHub did not answer the read of the control issue.' }
            if ($Path -notmatch '/issues/1/(labels|events)$') { throw "The model does not know the list $Path." }
            if ($h.pause -ne 'on') { return , @() }
            if ($Matches[1] -ceq 'labels') { return , @([ordered]@{ name = 'factory:paused' }) }
            , @([ordered]@{ id = 1; event = 'labeled'; label = [ordered]@{ name = 'factory:paused' }; actor = [ordered]@{ login = 'contoso-owner' }; performed_via_github_app = $null; created_at = '2026-12-04T09:00:00Z' })
        }
        Mock -ModuleName SoftwareFactory Wait-SfCoordinatorSeconds {
            $h = $script:hub
            $h.now = $h.now.AddSeconds($Seconds)
            $hook = $h.onWait
            if ($hook) { $h.onWait = $null; & $hook }
        }
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock {
            $h = $script:hub
            $h.now = $h.now.Add($h.tick)
            $h.now
        }
        Mock -ModuleName SoftwareFactory Copy-SfPcRepository {
            $h = $script:hub
            Step-SfTestHub -Hub $h -What 'the clone'
            if ($h.cloneFails) {
                # The boundary's own shape: the exception data holds what git said.
                $ex = [System.InvalidOperationException]::new('git clone failed with exit code 128.')
                foreach ($k in $h.cloneData.Keys) { $ex.Data[$k] = $h.cloneData[$k] }
                throw $ex
            }
            $namesFile = Join-Path ([System.IO.Path]::GetDirectoryName($Destination)) 'worker-folder.json'
            $h.namesAtClone = if ([System.IO.File]::Exists($namesFile)) { [System.IO.File]::ReadAllText($namesFile) | ConvertFrom-Json -AsHashtable } else { $null }
            $h.clones.Add([pscustomobject]@{ Repository = $Repository; Branch = $Branch; Destination = $Destination })
            $null = [System.IO.Directory]::CreateDirectory($Destination)
            # The clone holds the files of the branch it cloned: the job branch
            # has its own start script.
            $files = @{}
            foreach ($k in $h.files.Keys) { $files[$k] = $h.files[$k] }
            if ($Branch -ceq 'factory/job-7') { foreach ($k in $h.jobBranchFiles.Keys) { $files[$k] = $h.jobBranchFiles[$k] } }
            foreach ($k in $files.Keys) {
                $target = Join-Path $Destination $k
                $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($target))
                [System.IO.File]::WriteAllText($target, [string]$files[$k])
            }
            $hook = $h.onClone
            if ($hook) { $h.onClone = $null; & $hook }
        }
        # What runs for the tool (SF-PC-TOOL-SIGNIN-1, review round 3): a
        # program file, unless a test sets programs on the model (a kind, or
        # 'throw', for each name).
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What 'the program of a tool'
            if ($h.ContainsKey('programSeconds')) { $h.now = $h.now.AddSeconds($h['programSeconds']) }
            $kindOf = if ($h.ContainsKey('programs') -and $h['programs'].ContainsKey($Name)) { $h['programs'][$Name] } else { 'program' }
            if ($kindOf -ceq 'throw') { throw "Not known: the $Name command is not on PATH." }
            [pscustomobject]@{ Path = "/example/bin/$Name"; Kind = $kindOf }
        }
        # The sign-in of the tool (SF-PC-TOOL-SIGNIN-1): signed in, unless a
        # test sets signIn on the model.
        Mock -ModuleName SoftwareFactory Read-SfPcToolSignIn {
            $h = $script:hub
            Test-SfTestCall -Hub $h -What 'the read of the sign-in'
            if ($h.ContainsKey('signInSeconds')) { $h.now = $h.now.AddSeconds($h['signInSeconds']) }
            $state = if ($h.ContainsKey('signIn')) { $h['signIn'] } else { 'signed-in' }
            switch -CaseSensitive ($state) {
                'signed-in' { [pscustomobject]@{ ExitCode = 0; Output = '{ "loggedIn": true, "authMethod": "claude.ai" }' } }
                'signed-out' { [pscustomobject]@{ ExitCode = 1; Output = '{ "loggedIn": false, "authMethod": "none" }' } }
                'garbage' { [pscustomobject]@{ ExitCode = 0; Output = 'not JSON' } }
                default { throw 'The claude command did not answer.' }
            }
        }
        Mock -ModuleName SoftwareFactory Invoke-SfWorkerScript {
            $h = $script:hub
            Step-SfTestHub -Hub $h -What 'a script'
            $in = $InputJson | ConvertFrom-Json -AsHashtable
            $recordFile = Join-Path $WorkingDirectory 'start-record.json'
            $recordDoc = if ([System.IO.File]::Exists($recordFile)) { [System.IO.File]::ReadAllText($recordFile) | ConvertFrom-Json -AsHashtable } else { $null }
            $h.scriptRuns.Add([pscustomobject]@{ Script = $in.script; Text = $ScriptText; Input = $in; Folder = $WorkingDirectory; Environment = $Environment; StartRecordFile = $recordDoc })
            $answer = switch ($in.script) {
                'start' {
                    $a = & $h.startAnswer $in
                    if ($a -ceq 'started') { $h.procs[$WorkingDirectory] = 'running' }
                    $a
                }
                'status' {
                    if ($h.onStatus) { & $h.onStatus $in }
                    if ($h.realScripts) { Get-SfTestRealAnswer -In $in -Folder $WorkingDirectory }
                    elseif ($h.statusAnswer) { & $h.statusAnswer $in } elseif ($h.procs[$WorkingDirectory] -ceq 'running') { 'running' } else { 'not-running' }
                }
                'stop' {
                    if ($h.realScripts) { Get-SfTestRealAnswer -In $in -Folder $WorkingDirectory }
                    elseif ($h.stopAnswer) { & $h.stopAnswer $in }
                    elseif ($h.procs[$WorkingDirectory] -ceq 'running') { $h.procs[$WorkingDirectory] = 'gone'; 'stopped' } else { 'not-running' }
                }
            }
            if ($answer -ceq 'exit-1') { return [pscustomobject]@{ ExitCode = 1; Json = $null } }
            $doc = [ordered]@{ schemaVersion = 1; script = $in.script; workType = $in.workType; job = $in.job; kind = $in.kind; round = $in.round; startCommit = $in.startCommit; result = $answer }
            if ($answer -cin 'refused', 'failed', 'not-known') { $doc['reason'] = "The script says why: $answer." }
            # A status reason that a test sets (SF-PC-BUILDER-GH-DENIED-1: the
            # permission denials of a Claude Code builder).
            if ($in.script -ceq 'status' -and $h.ContainsKey('statusReason') -and $h['statusReason']) { $doc['reason'] = $h['statusReason'] }
            if ($in.script -ceq 'stop' -and $h.ContainsKey('stopReason') -and $h['stopReason']) { $doc['reason'] = $h['stopReason'] }
            [pscustomobject]@{ ExitCode = 0; Json = ($doc | ConvertTo-Json -Depth 5) }
        }
    }
    function Invoke-SfTestRun {
        $result = Invoke-SfPcWorkerRun -Repository $script:repo
        $script:lastReport = $result.Report
        $result
    }
}

AfterAll {
    Remove-Item Env:SF_PC_WORKER_ROOT -ErrorAction SilentlyContinue
    if ($script:workerRoots) { Remove-Item -LiteralPath $script:workerRoots -Recurse -Force -ErrorAction SilentlyContinue }
    Unblock-SfExternalCalls
}

Describe 'a start on the PC (Invoke-SfPcWorkerRun)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
    }

    It 'starts a worker for a start record from the coordinator: claim, clone of the default branch, start script' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $r = Invoke-SfTestRun
        $claims = @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')
        $claims.Count | Should -Be 1
        $claims[0] | Should -Match '^claim worker builder round 1 commit none type claude-code-pc-builder token [A-Za-z0-9]{16,64}$'
        $script:h.clones.Count | Should -Be 1
        $script:h.clones[0].Branch | Should -BeExactly 'main'
        $script:h.clones[0].Repository | Should -BeExactly $script:repo
        $runs = Get-SfTestRuns -Hub $script:h -Script start
        $runs.Count | Should -Be 1
        $runs[0].Input.job | Should -Be 7
        $runs[0].Input.workType | Should -BeExactly $script:pcBuilder
        # The script runs in the worker folder, and the clone is in it.
        $script:h.clones[0].Destination | Should -BeExactly (Join-Path $runs[0].Folder 'clone')
        $runs[0].Folder.StartsWith($env:SF_PC_WORKER_ROOT) | Should -BeTrue
        # The script gets the module of this run.
        $runs[0].Environment['SF_MODULE_PATH'] | Should -Match 'SoftwareFactory\.psd1$'
        [System.IO.File]::Exists($runs[0].Environment['SF_MODULE_PATH']) | Should -BeTrue
        $r.Started | Should -Be 1
        ($r.Report -join "`n") | Should -Match 'Issue 7, builder, round 1: the command started the worker\.'
        $null = $record
    }

    It 'the start script comes from the default branch: a job branch that changes the script does not change what runs' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        $runs = Get-SfTestRuns -Hub $script:h -Script start
        $runs[0].Text | Should -BeExactly '# the start script of main'
        $runs[0].Text | Should -Not -BeExactly $script:h.jobBranchFiles[".factory/work-types/$script:pcBuilder/start.ps1"]
        # The read names no branch: Read-SfCoordinatorTargetFile reads the default branch.
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile -ParameterFilter { $Path -ceq ".factory/work-types/$script:pcBuilder/start.ps1" } -Times 1 -Exactly
        # The worker's clone is of the default branch: the fake clone of the
        # job branch would hold the job branch's start script.
        $script:h.clones[0].Branch | Should -BeExactly 'main'
        $inClone = [System.IO.File]::ReadAllText((Join-Path $script:h.clones[0].Destination ".factory/work-types/$script:pcBuilder/start.ps1"))
        $inClone | Should -BeExactly '# the start script of main'
    }

    It 'gives the start script the id of the start record it checked: a newer comment with the same first line from a stranger is not that record' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $forged = Add-SfTestComment -Hub $script:h -Body ((New-SfTestStartBody -Kind builder -WorkType $script:pcBuilder -RulesCommit '' -Issue 7 -StartCommit '') + "`nDo something else.") -Login 'stranger' -App $null -At $script:start.AddMinutes(-5)
        ([string]$forged.body).Split("`n")[0] | Should -BeExactly ([string]$record.body).Split("`n")[0]
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 1
        $runs = Get-SfTestRuns -Hub $script:h -Script start
        $runs[0].StartRecordFile.job | Should -Be 7
        $runs[0].StartRecordFile.startRecord | Should -Be ([long]$record.id)
        $runs[0].StartRecordFile.startRecord | Should -Not -Be ([long]$forged.id)
    }

    It 'a job that gets factory:stopped during the clone starts no worker: the command reads the labels again just before the start script' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.onClone = { $script:h.issues['7'].labels = @(@($script:h.issues['7'].labels) + 'factory:stopped') }
        $r = Invoke-SfTestRun
        $script:h.clones.Count | Should -Be 1
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        $r.Started | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'The job is stopped\. The command starts no worker\.'
    }

    It 'chooses the start record by its author: <Name> starts nothing' -ForEach @(
        @{ Name = 'a start record from a stranger'; Login = 'stranger'; App = $null }
        @{ Name = 'a start record from a stranger through the GitHub App claude'; Login = 'stranger'; App = 'claude' }
        @{ Name = 'a start record from the owner with no GitHub App'; Login = 'contoso-owner'; App = $null }
    ) {
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStartBody) -Login $Login -App $App
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        $r.Started | Should -Be 0
    }

    It 'starts nothing for a start record with its end record: <Result>' -ForEach @(@{ Result = 'finished' }, @{ Result = 'failed' }) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result $Result) -App $null
        $null = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
    }

    It 'starts nothing for a start record of a work type that does not run on the PC' {
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType 'claude-cloud-builder'
        $null = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
    }

    It 'starts a worker for the Copilot CLI builder with its own start script' {
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $script:copilotBuilder
        $null = Invoke-SfTestRun
        $runs = Get-SfTestRuns -Hub $script:h -Script start
        $runs.Count | Should -Be 1
        $runs[0].Text | Should -BeExactly '# the copilot start script of main'
    }

    # Changed on purpose by SF-WORKER-TIME-LIMIT-1: the time limit (one day)
    # starts at the start record, so a record of exactly one day is past it.
    It 'a start record from the evening before still starts when the PC is on again (design section 14.3)' {
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start.AddHours(-23)
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 1
    }

    It 'a start record past its time limit starts nothing, and posts no claim and no end record' {
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start.AddMinutes(-1441)
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        $script:h.comments['7'].Count | Should -Be 1
        $script:h.scriptRuns.Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: The builder wrote no end record in its time limit of 1440 minutes. The command starts no builder for this start record.'
    }

    It 'a start record with <Name> is Not known, and starts nothing' -ForEach @(
        @{ Name = 'no time'; Time = $null; Want = 'Not known: the start record of the builder has no time that the factory can read. The command starts no builder for this start record.' }
        @{ Name = 'a time after now'; Time = '2030-01-01T00:00:00Z'; Want = 'Not known: the start record of the builder has a time more than 5 minutes after the time of this run. The command starts no builder for this start record.' }
    ) {
        $record = Add-SfTestStartRecord -Hub $script:h
        $record['created_at'] = $Time
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        $script:h.comments['7'].Count | Should -Be 1
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: $Want"
    }

    It 'a start record 2 minutes after the clock of the PC starts its worker: that clock is behind GitHub' {
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start.AddMinutes(2)
        (Invoke-SfTestRun).Started | Should -Be 1
    }

    It 'a start record that goes past its time limit while the command waits after its claim starts no worker' {
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start.AddMinutes(-1439)
        $script:h.onWait = { $script:h.now = $script:h.now.AddMinutes(2) }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.clones.Count | Should -Be 0
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        $r.Started | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'in its time limit of 1440 minutes\. The command starts no builder'
    }

    It 'never reads the lock issue or the control issue as a job ticket' {
        $null = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorComments -ParameterFilter { [long]$Issue -eq 1 } -Times 0 -Exactly
    }

    It 'reads only the job tickets that can have a PC worker: Building, Review or stopped' {
        Add-SfTestIssue -Hub $script:h -Number 8 -Labels @('factory:ready')
        Add-SfTestIssue -Hub $script:h -Number 9 -Labels @('factory:review', 'round:1')
        Add-SfTestIssue -Hub $script:h -Number 10 -Labels @('factory:ci', 'factory:stopped')
        $null = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorComments -ParameterFilter { [long]$Issue -eq 8 } -Times 0 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorComments -ParameterFilter { [long]$Issue -eq 7 } -Times 1
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorComments -ParameterFilter { [long]$Issue -eq 9 } -Times 1
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorComments -ParameterFilter { [long]$Issue -eq 10 } -Times 1
    }

    It 'a start script answer of <Answer> gives the end record failed, with the script''s reason' -ForEach @(@{ Answer = 'refused' }, @{ Answer = 'failed' }) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $a = $Answer
        $script:h.startAnswer = { param($in) $a }.GetNewClosure()
        $r = Invoke-SfTestRun
        $ends = Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker '
        $ends | Should -Be @('end worker builder round 1 commit none result failed')
        $body = @($script:h.comments['7'] | Where-Object { ([string]$_.body).StartsWith('end worker ') })[0].body
        $body | Should -Match "The start script of the builder answered $Answer\. Its reason: The script says why: $Answer\."
        $r.Started | Should -Be 0
    }

    It 'a start script answer that is Not known writes nothing: <Name>' -ForEach @(
        @{ Name = 'the answer not-known'; Answer = 'not-known' }
        @{ Name = 'exit code 1 and no result'; Answer = 'exit-1' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $a = $Answer
        $script:h.startAnswer = { param($in) $a }.GetNewClosure()
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'Not known'
        $r.Started | Should -Be 0
    }

    It 'already-running writes nothing' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.startAnswer = { param($in) 'already-running' }
        $null = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'a clone that fails starts nothing and writes no end record' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.cloneFails = $true
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'Not known: the command could not clone'
    }

    It 'a clone that fails gives the reason of git in the line of the worker: <Name>' -ForEach @(
        # Measured on Windows 11 on 2026-12-05 (SF-PC-WORKER-SANDBOX-1).
        @{ Name = 'a path that is too long'; Data = @{ GitError = "fatal: '`$GIT_DIR' too big`nfatal: remote helper 'https' aborted session`n"; GitErrorRead = $true }; Words = 'git refused the clone: the folder path is too long. Set SF_PC_WORKER_ROOT to a shorter full path.' }
        @{ Name = 'another git error'; Data = @{ GitError = "fatal: Remote branch main not found in upstream origin`n"; GitErrorRead = $true }; Words = 'git clone failed. git said: "fatal: Remote branch main not found in upstream origin".' }
        @{ Name = 'the time limit'; Data = @{ TimedOut = $true }; Words = 'git clone did not end within its time limit.' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.cloneFails = $true
        $script:h.cloneData = $Data
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: Not known: the command could not clone the default branch. $Words It wrote no end record. The next run reads that the worker does not run."
    }

    It 'a worker folder path over the limit posts no claim, clones nothing and runs no script' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $env:SF_PC_WORKER_ROOT = Join-Path $TestDrive ('r' * 160)
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $r.Started | Should -Be 0
        # The clone path after the root: /<12 characters>/builder-1-<8 characters>/clone.
        $length = $env:SF_PC_WORKER_ROOT.Length + 1 + 12 + 1 + 'builder-1-'.Length + 8 + 1 + 'clone'.Length
        ($r.Report -join "`n") | Should -Match "Issue 7, builder, round 1: The path of the clone is $length characters long, and the limit is 160\. Set SF_PC_WORKER_ROOT to a shorter full path\. The command posted no claim\."
    }

    It 'the worker folder holds the full names of the worker before the clone' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        $names = $script:h.namesAtClone
        $names | Should -Not -BeNullOrEmpty
        $names.repository | Should -BeExactly $script:repo
        $names.job | Should -Be 7
        $names.workType | Should -BeExactly $script:pcBuilder
        $names.kind | Should -BeExactly 'builder'
        $names.round | Should -Be 1
        $names.ContainsKey('startCommit') | Should -BeTrue
        $names.startCommit | Should -BeNullOrEmpty
        $names.startRecord | Should -Be ([long]$record.id)
    }

    It 'the status script of a started worker runs in the folder of its start' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        $script:h.now = $script:h.now.AddMinutes(30)
        $r = Invoke-SfTestRun
        $start = @(Get-SfTestRuns -Hub $script:h -Script start)
        $status = @(Get-SfTestRuns -Hub $script:h -Script status)
        $start.Count | Should -Be 1
        $status.Count | Should -Be 1
        $status[0].Folder | Should -BeExactly $start[0].Folder
        # The short folder of SF-PC-WORKER-PATH-1, not the old folder with the
        # full names: <job folder>/<kind>-<round>-<worker>.
        $rest = $start[0].Folder.Substring($env:SF_PC_WORKER_ROOT.Length)
        $rest | Should -Match '^[/\\][0-9a-f]{12}[/\\]builder-1-[0-9a-f]{8}$'
        $r.Running | Should -Be 1
    }

    It 'a start script that is not on the default branch starts nothing, and posts no claim' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.files.Remove(".factory/work-types/$script:pcBuilder/start.ps1")
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'could not read the start script'
    }

    It 'a claim that lost to another run starts nothing' {
        $null = Add-SfTestStartRecord -Hub $script:h
        # Another run posts its claim between the read and this run's claim.
        $script:h.beforePost = { $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody) -App $null -At $script:h.now }
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        $r.Started | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'Another run claimed this worker first\.'
    }

    It 'a job that gets factory:stopped while the command waits after its claim starts no worker' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.onWait = { $script:h.issues['7'].labels = @(@($script:h.issues['7'].labels) + 'factory:stopped') }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $r.Started | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'The job is stopped\. The command starts no worker\.'
    }

    It 'a start record whose kind the PC work type does not have starts nothing, even when the PC''s account counts for that kind' {
        # The settings trust the owner with no GitHub App for a reviewer, so
        # only the roles of the work type can refuse this start record.
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        foreach ($s in $doc.trustedSources) { if ($s.kind -ceq 'reviewer') { $s.performedViaGitHubApp = $null } }
        $script:h.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 20
        $script:h.issues['7'].labels = @('factory:review', 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -Kind reviewer -WorkType $script:pcBuilder -RulesCommit ('c' * 40)
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $r.Started | Should -Be 0
    }
}

Describe 'a PC worker that ended, or a stopped job' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
    }

    It 'a worker that ended with no end record gets the end record failed: status <Answer>' -ForEach @(
        @{ Answer = 'not-running' }, @{ Answer = 'finished' }, @{ Answer = 'failed' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $a = $Answer
        $script:h.statusAnswer = { param($in) $a }.GetNewClosure()
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script status).Count | Should -Be 1
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
        $body = @($script:h.comments['7'] | Where-Object { ([string]$_.body).StartsWith('end worker ') })[0].body
        $body | Should -Match "The builder on the PC ended with no end record\. Its status script answered $Answer\."
        $r.Ended | Should -Be 1
    }

    It 'the denied command of a builder goes into the report line, and never into the end record on GitHub: status <Answer>' -ForEach @(
        @{ Answer = 'finished' }, @{ Answer = 'failed' }, @{ Answer = 'not-running' }
    ) {
        # SF-PC-BUILDER-GH-DENIED-1: the status script reads the permission
        # denials of Claude Code from worker.log. The words are text from a
        # tool: shown to the session of the task, never posted.
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $a = $Answer
        $script:h.statusAnswer = { param($in) $a }.GetNewClosure()
        $script:h['statusReason'] = 'Claude Code denied 1 tool call: Bash "gh api repos/contoso/target/issues/comments/5001".'
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the worker ended with no end record. The command wrote the end record with failed. The status script said: Claude Code denied 1 tool call: Bash "gh api repos/contoso/target/issues/comments/5001".'
        $body = @($script:h.comments['7'] | Where-Object { ([string]$_.body).StartsWith('end worker ') })[0].body
        $body | Should -Not -Match 'gh api'
        $body | Should -Not -Match 'denied'
        $body | Should -Not -Match 'status script said'
    }

    It 'the status reason goes into the report line also when the worker wrote its own end record' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.statusAnswer = { param($in) 'finished' }
        $script:h['statusReason'] = 'Claude Code denied no tool call.'
        $script:h.onStatus = { param($in) $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result failed) -App $null -At $script:h.now }
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the worker wrote its end record. The status script said: Claude Code denied no tool call.'
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
    }

    It 'a status reason is data in the report line: no control or format characters, and line breaks as spaces' {
        # The script is a file on the default branch of the target: its
        # reason is text from a script. The schema holds it to 1000
        # characters, so the line needs no cut of its own.
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.statusAnswer = { param($in) 'finished' }
        $esc = [string][char]27
        $script:h['statusReason'] = 'Denied "x"' + $esc + '[2J' + [string][char]0x202E + "`r`nnext line`tend"
        $r = Invoke-SfTestRun
        $line = @($r.Report | Where-Object { $_ -like 'Issue 7, builder, round 1: *' })[0]
        $line | Should -Not -Match '[\p{Cc}\p{Cf}]'
        $line | Should -BeExactly 'Issue 7, builder, round 1: the worker ended with no end record. The command wrote the end record with failed. The status script said: Denied "x"[2J next line end'
    }

    It 'the reason of a status answer that is Not known is data in the report line: one line, no control or format characters' {
        # Review finding of 2026-12-08: this reason went into the line as the
        # script wrote it. A status script is a file of the target.
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.statusAnswer = { param($in) 'not-known' }
        $script:h['statusReason'] = 'Cannot read "x"' + [string][char]27 + '[2J' + [string][char]0x202E + "`nFAKE LINE: Issue 8 merged`tend"
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: Not known: the status script answered not-known. Cannot read "x"[2J FAKE LINE: Issue 8 merged end'
        @($r.Report | Where-Object { $_ -match '[\p{Cc}\p{Cf}]' }).Count | Should -Be 0
    }

    It 'the reason of a stop answer that failed is data in the report line: one line, no control or format characters' {
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$script:pcBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-2)
        $script:h.stopAnswer = { param($in) 'failed' }
        $script:h['stopReason'] = 'Did not end "x"' + [string][char]0x200B + "`r`nFAKE LINE`tend"
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the job is stopped. The stop script answered failed. Did not end "x" FAKE LINE end'
        @($r.Report | Where-Object { $_ -match '[\p{Cc}\p{Cf}]' }).Count | Should -Be 0
    }

    It 'a worker that runs gets nothing: status running' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.statusAnswer = { param($in) 'running' }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        $r.Running | Should -Be 1
    }

    It 'a status that is Not known writes nothing' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.statusAnswer = { param($in) 'not-known' }
        $null = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'a claim younger than the grace time runs no status script: the worker can be starting' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-2)
        $null = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'a claim from a stranger is not a start on the PC: the start record still starts' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody) -Login 'stranger' -App $null -At $script:start.AddMinutes(-30)
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        $r.Started | Should -Be 1
    }

    It 'reads the job ticket again before it writes failed: an end record that came meanwhile wins' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.statusAnswer = { param($in) 'finished' }
        $script:h.onStatus = { param($in) $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody) -App $null -At $script:h.now }
        $null = Invoke-SfTestRun
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result finished')
    }

    It 'the stop script runs for a job ticket with factory:stopped, and the end record is failed' {
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$script:pcBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h
        $claim = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-2)
        $script:h.stopAnswer = { param($in) 'stopped' }
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script stop).Count | Should -Be 1
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
        $body = @($script:h.comments['7'] | Where-Object { ([string]$_.body).StartsWith('end worker ') })[0].body
        $body | Should -Match 'The job is stopped\. The stop script of the builder answered stopped\.'
        $r.Stopped | Should -Be 1
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the job is stopped. The command stopped the worker and wrote the end record with failed.'
        $null = $claim
    }

    It 'a stopped job whose builder ran and ended with no end record: the line says that no worker process runs' {
        $script:h.realScripts = $true
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$script:pcBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        [System.IO.File]::WriteAllText((Join-Path $folder 'run-worker.ps1'), '# the wrapper')
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ "id": 4242, "startTicks": 639003000000000000 }')
        [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), '{ "exitCode": 0 }')
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
        Mock -ModuleName SoftwareFactory Stop-SfPcWorkerProcess { 'not-running' }
        $r = Invoke-SfTestRun
        $r.Stopped | Should -Be 1
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the job is stopped. The command found no worker process that runs. It wrote the end record with failed.'
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
    }

    It 'a stop script that failed writes no end record' {
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$script:pcBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.stopAnswer = { param($in) 'failed' }
        $null = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'a stopped job with no claim starts nothing and stops nothing' {
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$script:pcBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
    }
}

Describe 'a PC worker past its time limit (SF-WORKER-TIME-LIMIT-1, design section 14.3)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        function Add-SfTestLateWorker {
            <# A worker of the PC that started -Minutes ago, claimed one minute later. #>
            param([long]$Issue = 7, [int]$Minutes = 1441)
            $null = Add-SfTestStartRecord -Hub $script:h -Issue $Issue -At $script:start.AddMinutes(-$Minutes)
            $null = Add-SfTestPcClaim -Hub $script:h -Issue $Issue -At $script:start.AddMinutes(1 - $Minutes)
        }
    }

    It 'the command runs the stop script, and then writes the end record failed: stop <Answer>' -ForEach @(
        @{ Answer = 'stopped'; Did = 'The command stopped the worker and wrote the end record with failed.' }
        @{ Answer = 'not-running'; Did = 'The command found no worker process that runs. It wrote the end record with failed.' }
    ) {
        Add-SfTestLateWorker
        $a = $Answer
        $script:h.stopAnswer = { param($in) $a }.GetNewClosure()
        $script:h.beforePost = { $script:stopRunsAtPost = (Get-SfTestRuns -Hub $script:h -Script stop).Count }
        $r = Invoke-SfTestRun
        $script:stopRunsAtPost | Should -Be 1 -Because 'the stop script runs before the end record'
        (Get-SfTestRuns -Hub $script:h -Script status).Count | Should -Be 0
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
        $body = @($script:h.comments['7'] | Where-Object { ([string]$_.body).StartsWith('end worker ') })[0].body
        $body | Should -Match "The builder wrote no end record in its time limit of 1440 minutes\. The stop script of the builder answered $Answer\."
        $r.Stopped | Should -Be 1
        $r.Running | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: the worker is past its time limit of 1440 minutes. $Did"
    }

    It 'two jobs with different start times against one clock: only the worker past its limit is stopped' {
        Add-SfTestIssue -Hub $script:h -Number 8
        Add-SfTestLateWorker -Issue 7 -Minutes 1441
        Add-SfTestLateWorker -Issue 8 -Minutes 1430
        $script:h.statusAnswer = { param($in) 'running' }
        $script:h.stopAnswer = { param($in) 'stopped' }
        $r = Invoke-SfTestRun
        @(Get-SfTestRuns -Hub $script:h -Script stop | ForEach-Object { $_.Input.job }) | Should -Be @(7)
        @(Get-SfTestRuns -Hub $script:h -Script status | ForEach-Object { $_.Input.job }) | Should -Be @(8)
        (Get-SfTestFirstLines -Hub $script:h -Issue 8 -Prefix 'end worker ').Count | Should -Be 0
        $r.Stopped | Should -Be 1
        $r.Running | Should -Be 1
    }

    It 'a read wait does not stop the stop script of a worker past its limit, and starts no worker in its place (SF-READ-WAIT-TIME-1)' {
        Add-SfTestLateWorker
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStatusBody -Mark)
        $script:h.stopAnswer = { param($in) 'stopped' }
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script stop).Count | Should -Be 1
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
        $r.Started | Should -Be 0
        # A new start record beside the mark gets no claim, with its time inside the limit.
        $null = Add-SfTestStartRecord -Hub $script:h
        $before = (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count
        (Invoke-SfTestRun).Started | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be $before
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        # Without the mark, the same start record starts.
        @($script:h.comments['7'] | Where-Object { ([string]$_.body).Contains('software-factory:job-status') })[0].body = New-SfTestStatusBody
        (Invoke-SfTestRun).Started | Should -Be 1
    }

    It 'a stop script that answers <Answer> writes no end record, and the worker still counts as running' -ForEach @(@{ Answer = 'failed' }, @{ Answer = 'not-known' }) {
        Add-SfTestLateWorker
        $a = $Answer
        $script:h.stopAnswer = { param($in) $a }.GetNewClosure()
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        $r.Running | Should -Be 1
        $r.Stopped | Should -Be 0
        ($r.Report -join "`n") | Should -Match "the worker is past its time limit of 1440 minutes\. The stop script answered $Answer\."
    }

    It 'a late end record that came during the stop wins: the command writes no second one' {
        Add-SfTestLateWorker
        $script:h.stopAnswer = { param($in) $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result finished) -App $null -At $script:h.now; 'stopped' }
        $r = Invoke-SfTestRun
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result finished')
        $r.Ended | Should -Be 1
    }

    It 'a claimed worker whose start time is Not known is never stopped: the status script runs' {
        Add-SfTestLateWorker
        $script:h.comments['7'][0]['created_at'] = $null
        $script:h.statusAnswer = { param($in) 'running' }
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script stop).Count | Should -Be 0
        $r.Running | Should -Be 1
    }

    It 'the PC limit and the stop agree: with 4 workers past their limit, <Name>' -ForEach @(
        @{ Name = 'stopped, a new start record starts'; Answer = 'stopped'; Starts = 1 }
        @{ Name = 'not stopped, each keeps its place and nothing starts'; Answer = 'failed'; Starts = 0 }
    ) {
        foreach ($n in 21..24) { Add-SfTestIssue -Hub $script:h -Number $n; Add-SfTestLateWorker -Issue $n }
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $a = $Answer
        $script:h.stopAnswer = { param($in) $a }.GetNewClosure()
        $r = Invoke-SfTestRun
        $r.Started | Should -Be $Starts
        if (-not $Starts) { ($r.Report -join "`n") | Should -Match 'The limit is 4 PC builders, and 4 run\.' }
    }

    It 'kill and resume (hard rule 3): a run stopped at step <KillAt> (1 the stop script, 2 the end record) ends in one end record failed and no start' -ForEach @(@{ KillAt = 1 }, @{ KillAt = 2 }) {
        Add-SfTestLateWorker
        # The worker runs until a stop script that was not cut off ends it.
        $script:gone = $false
        $script:h.stopAnswer = { param($in) if ($script:gone) { 'not-running' } else { $script:gone = $true; 'stopped' } }
        $script:h.killAt = $KillAt
        try { $null = Invoke-SfTestRun } catch { $null = $_ }
        $script:h.dead | Should -BeTrue
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        $script:h.dead = $false; $script:h.killAt = 0
        foreach ($i in 1..2) { $script:h.now = $script:h.now.AddHours(1); $null = Invoke-SfTestRun }
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        $script:gone | Should -BeTrue
    }

    # Where the time limit meets SF-PC-WORKER-FOLDER-MOVE-1: the folder of the
    # late worker was moved, so the command cannot prove which worker is in it.
    It 'past its limit with a folder that was moved: no script, no end record, and the line says that nothing was stopped; the folder is back, and the next run stops it' {
        Add-SfTestLateWorker
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        [System.IO.Directory]::Move($folder, "$folder-moved")
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        [System.IO.Directory]::Exists($folder) | Should -BeFalse -Because 'an empty folder would read as no worker started'
        $r.Running | Should -Be 1
        $r.Stopped | Should -Be 0
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the worker is past its time limit of 1440 minutes. Not known: no folder on this PC shows that it is the folder of this worker. Possible causes: something moved or deleted the folder, or the command cannot read it. Or another PC started the worker, or an older factory version stopped just after its claim. The worker can still run and push. The command stopped nothing and wrote no end record. If you know that the worker does not run, post an end record. It counts only from an account in owners in the settings file. Post this line as a comment on issue 7: end worker builder round 1 commit none result failed'
        # The coordinator reads the same records as a failed worker that can still run.
        $read = InModuleScope SoftwareFactory -Parameters @{ c = @($script:h.comments['7']); s = ($script:settingsText | ConvertFrom-Json -AsHashtable); r = $script:registryText; n = $script:h.now } {
            param($c, $s, $r, $n)
            $all = Get-SfJobWorkers -Comments $c -CoordinatorSources @($s.trustedSources | Where-Object { $_.kind -ceq 'coordinator' }) -TrustedSources @($s.trustedSources) -Owners ([string[]]@($s.owners))
            Add-SfWorkerTimeLimit -Workers $all.Workers -Registry (ConvertFrom-SfWorkTypeRegistry -Json $r).Registry -Now $n
        }
        @($read).Count | Should -Be 1
        $read['state'] | Should -BeExactly 'failed'
        $read['pastLimit'] | Should -BeTrue
        [System.IO.Directory]::Move("$folder-moved", $folder)
        $script:h.stopAnswer = { param($in) 'stopped' }
        (Invoke-SfTestRun).Stopped | Should -Be 1
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
    }

    It 'past its limit with a folder that was moved, the worker keeps its place in the PC limit until the owner posts the end record' {
        foreach ($n in 21..24) {
            Add-SfTestIssue -Hub $script:h -Number $n
            Add-SfTestLateWorker -Issue $n
            $folder = Get-SfTestWorkerFolder -Hub $script:h -Issue $n
            [System.IO.Directory]::Move($folder, "$folder-moved")
        }
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'The limit is 4 PC builders, and 4 run\.'
        $null = Add-SfTestComment -Hub $script:h -Issue 21 -Body (New-SfTestEndBody -Result failed) -App $null -At $script:h.now
        (Invoke-SfTestRun).Started | Should -Be 1
        @(Get-SfTestRuns -Hub $script:h -Script start | ForEach-Object { $_.Input.job }) | Should -Be @(7)
    }

    It 'a start that stopped at step <KillAt> (1 the claim, 2 the clone, 3 the start script), read again past the limit: no worker starts, and <Ends> end record' -ForEach @(
        @{ KillAt = 1; Ends = 0 }, @{ KillAt = 2; Ends = 1 }, @{ KillAt = 3; Ends = 1 }
    ) {
        $script:h.realScripts = $true
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.killAt = $KillAt
        try { $null = Invoke-SfTestRun } catch { $null = $_ }
        $script:h.dead | Should -BeTrue
        $script:h.dead = $false; $script:h.killAt = 0
        $script:h.now = $script:h.now.AddDays(1)
        $r = Invoke-SfTestRun
        $null = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be $Ends
        if ($Ends) { @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the worker is past its time limit of 1440 minutes. The command found no worker process that runs. It wrote the end record with failed.' }
    }

    It 'past its limit, a worker process that can have begun with no worker.json is Not known: no end record, and it still counts' {
        $script:h.realScripts = $true
        Add-SfTestLateWorker
        [System.IO.File]::WriteAllText((Join-Path (Get-SfTestWorkerFolder -Hub $script:h) 'run-worker.ps1'), '# the wrapper')
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        $r.Running | Should -Be 1
        ($r.Report -join "`n") | Should -Match 'past its time limit of 1440 minutes\. The stop script answered not-known\..*The worker can still run and push\.'
    }
}

Describe 'the shared PC limit' {
    BeforeEach {
        $script:h = New-SfTestHub
        Use-SfTestHub $script:h
    }

    It 'with <Running> PC builders running, a new start record <Word>' -ForEach @(
        @{ Running = 4; Word = 'starts nothing'; Starts = 0 }
        @{ Running = 3; Word = 'starts'; Starts = 1 }
    ) {
        # The running builders: two of each PC builder work type, one group.
        for ($n = 1; $n -le $Running; $n++) {
            $type = if ($n % 2) { $script:pcBuilder } else { $script:copilotBuilder }
            Add-SfTestIssue -Hub $script:h -Number (20 + $n) -Labels @('factory:building', "worker:$type", 'round:1')
            $null = Add-SfTestStartRecord -Hub $script:h -Issue (20 + $n) -WorkType $type
            $null = Add-SfTestComment -Hub $script:h -Issue (20 + $n) -Body (New-SfTestClaimBody -WorkType $type) -App $null -At $script:start.AddMinutes(-2)
        }
        Add-SfTestIssue -Hub $script:h -Number 7
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be $Starts
        if (-not $Starts) {
            (Get-SfTestFirstLines -Hub $script:h -Issue 7 -Prefix 'claim worker ').Count | Should -Be 0
            ($r.Report -join "`n") | Should -Match 'The limit is 4 PC builders, and 4 run\.'
        }
    }

    It 'counts the starts of this run: with 3 running and two new start records, one starts' {
        for ($n = 1; $n -le 3; $n++) {
            Add-SfTestIssue -Hub $script:h -Number (20 + $n)
            $null = Add-SfTestStartRecord -Hub $script:h -Issue (20 + $n)
            $null = Add-SfTestComment -Hub $script:h -Issue (20 + $n) -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-2)
        }
        Add-SfTestIssue -Hub $script:h -Number 7
        Add-SfTestIssue -Hub $script:h -Number 8
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 8
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        $r.Started | Should -Be 1
    }

    It 'a job ticket whose comments it could not read makes the count Not known: no builder starts' {
        Add-SfTestIssue -Hub $script:h -Number 7
        Add-SfTestIssue -Hub $script:h -Number 8
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $script:h.commentsFail['8'] = $true
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'Not known'
    }

    # SF-REGISTRY-REMOVE-1: the owner takes a PC work type out of the registry
    # while its workers run. Their start records and claims are still there,
    # and the command counts them.
    It 'a claimed worker on <What>: <Word>' -ForEach @(
        @{ What = 'a removed PC builder type, with places free'; Known = 3; Type = 'claude-code-pc-builder'; Remove = $true; Kind = 'builder'; Claim = $true; Starts = 0; Word = 'no builder starts, and the places are Not known'; Line = 'Not known: builders run on a work type that is not a builder in the registry\. The free places of the shared limit are not known\. Put the work type back and set it to off, or let those builders finish\. The command starts no builder\.' }
        @{ What = 'a removed PC builder type, with the limit full'; Known = 4; Type = 'claude-code-pc-builder'; Remove = $true; Kind = 'builder'; Claim = $true; Starts = 0; Word = 'the worker waits for a place'; Line = 'The limit is 4 PC builders, and at least 4 run\.' }
        @{ What = 'a removed type, with no claim'; Known = 3; Type = 'claude-code-pc-builder'; Remove = $true; Kind = 'builder'; Claim = $false; Starts = 1; Word = 'it never started, so a builder starts'; Line = 'the command started the worker' }
        @{ What = 'a removed type, with its end record'; Known = 3; Type = 'claude-code-pc-builder'; Remove = $true; Kind = 'builder'; Claim = $true; End = $true; Starts = 1; Word = 'it ended, so a builder starts'; Line = 'the command started the worker' }
        @{ What = 'a removed reviewer type'; Known = 3; Type = 'claude-reviewer'; Remove = $true; Kind = 'reviewer'; Claim = $true; Starts = 1; Word = 'a reviewer uses no place, so a builder starts'; Line = 'the command started the worker' }
        @{ What = 'a cloud builder type of the registry'; Known = 3; Type = 'claude-cloud-builder'; Remove = $false; Kind = 'builder'; Claim = $true; Starts = 1; Word = 'it uses no place of the shared limit, so a builder starts'; Line = 'the command started the worker' }
    ) {
        if ($Remove) {
            $doc = $script:registryText | ConvertFrom-Json -AsHashtable
            $before = @($doc.workTypes).Count
            $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -ne $Type })
            @($doc.workTypes).Count | Should -Be ($before - 1)
            $script:h.files['.factory/work-types.json'] = $doc | ConvertTo-Json -Depth 10
        }
        Add-SfTestIssue -Hub $script:h -Number 30 -Labels @("factory:$(if ($Kind -eq 'builder') { 'building' } else { 'review' })", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 30 -WorkType $Type -Kind $Kind -RulesCommit $(if ($Kind -eq 'builder') { '' } else { 'd' * 40 })
        if ($Claim) {
            $body = InModuleScope SoftwareFactory -Parameters @{ k = $Kind; w = $Type; c = $(if ($Kind -eq 'builder') { $null } else { $script:commitA }) } {
                param($k, $w, $c) New-SfWorkerClaimLine -Worker ([ordered]@{ kind = $k; round = 1; startCommit = $c; workType = $w }) -Token ('t' * 32)
            }
            # The coordinator source and the owner may end a builder; the
            # reviewer's own source may end a reviewer.
            $by = @{ App = $null }
            if ($Kind -ne 'builder') {
                $src = @(($script:settingsText | ConvertFrom-Json -AsHashtable).trustedSources | Where-Object { $_.kind -eq 'reviewer' })[0]
                $by = @{ Login = $src.login; App = $src.performedViaGitHubApp }
            }
            $null = Add-SfTestComment -Hub $script:h -Issue 30 -Body $body -At $script:start.AddMinutes(-20) @by
        }
        if ($_['End']) { $null = Add-SfTestComment -Hub $script:h -Issue 30 -Body (New-SfTestEndBody) -App $null }
        # The known builders: another PC type of the shared group.
        for ($n = 1; $n -le $Known; $n++) {
            Add-SfTestIssue -Hub $script:h -Number (20 + $n) -Labels @('factory:building', "worker:$script:copilotBuilder", 'round:1')
            $null = Add-SfTestStartRecord -Hub $script:h -Issue (20 + $n) -WorkType $script:copilotBuilder
            $null = Add-SfTestComment -Hub $script:h -Issue (20 + $n) -Body (New-SfTestClaimBody -WorkType $script:copilotBuilder) -App $null -At $script:start.AddMinutes(-2)
        }
        Add-SfTestIssue -Hub $script:h -Number 7
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7 -WorkType $script:copilotBuilder
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be $Starts
        (Get-SfTestFirstLines -Hub $script:h -Issue 7 -Prefix 'claim worker ').Count | Should -Be $Starts
        @($r.Report | Where-Object { $_ -match "^Issue 7, builder, round 1: $Line" }).Count | Should -Be 1 -Because ($r.Report -join "`n")
    }

    It 'a removed type stops no reviewer: a reviewer has no limit' {
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -ne $script:pcBuilder })
        $script:h.files['.factory/work-types.json'] = $doc | ConvertTo-Json -Depth 10
        Add-SfTestIssue -Hub $script:h -Number 30
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 30
        $null = Add-SfTestComment -Hub $script:h -Issue 30 -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-20)
        # The PC posts as the source that may end a reviewer.
        $settings = $script:settingsText | ConvertFrom-Json -AsHashtable
        foreach ($s in $settings.trustedSources) { if ($s.kind -eq 'reviewer') { $s.login = $script:h.login; $s.performedViaGitHubApp = $null } }
        $script:h.files['.factory/settings.json'] = $settings | ConvertTo-Json -Depth 10
        Add-SfTestIssue -Hub $script:h -Number 7 -Labels @('factory:review', 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7 -Kind 'reviewer' -WorkType 'claude-reviewer' -RulesCommit ('d' * 40)
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1 -Because ($r.Report -join "`n")
    }
}

Describe 'what stops a start' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
    }

    It 'the pause stops new workers: <Pause>' -ForEach @(@{ Pause = 'on' }, @{ Pause = 'fail' }) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.pause = $Pause
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $r.Started | Should -Be 0
    }

    It 'a read wait of the job stops a new worker, and the next run after it starts it (SF-READ-WAIT-TIME-1): <Name>' -ForEach @(
        @{ Name = 'the mark in the status comment'; Count = 1; Mark = $true; Says = 'Issue 7, builder, round 1: Not known: the reads of this job failed in each run since 2026-12-24 09:30 UTC. When all reads work again, the coordinator ends this wait.' }
        @{ Name = 'a first time that is no real date'; Count = 1; Mark = $true; Since = '2026-13-45T09:30:00Z'; Says = 'Issue 7, builder, round 1: Not known: since when the reads of this job fail. When all reads work again, the coordinator ends this wait.' }
        @{ Name = 'two status comments: the mark is Not known'; Count = 2; Mark = $false; Says = 'Issue 7, builder, round 1: Not known: the status comment of the job ticket, so nobody can say if the reads of this job still fail.' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $when = if ($Since) { @{ Since = $Since } } else { @{} }
        1..$Count | ForEach-Object { $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStatusBody -Mark:$Mark @when) }
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $r.Started | Should -Be 0
        $r.Report | Should -Contain $Says
        # One status comment with no mark: failed reads under the limit stop nothing.
        $status = @($script:h.comments['7'] | Where-Object { ([string]$_.body).Contains('software-factory:job-status') })
        if ($Count -eq 2) { $null = $script:h.comments['7'].Remove($status[1]) }
        $status[0].body = New-SfTestStatusBody
        (Invoke-SfTestRun).Started | Should -Be 1
    }

    It 'a read wait does not stop the status script of a worker that runs, or the stop of a stopped job: <Name>' -ForEach @(
        @{ Name = 'status'; Labels = @('factory:building', 'worker:claude-code-pc-builder', 'round:1') }
        @{ Name = 'stop'; Labels = @('factory:stopped') }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStatusBody -Mark)
        $script:h.issues['7'].labels = $Labels
        $null = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script $Name).Count | Should -Be 1
    }

    It 'the pause does not stop the status script of a worker that runs' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.pause = 'on'
        $null = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script status).Count | Should -Be 1
    }

    It 'a reviewer starts only when the PC''s own account counts for a reviewer: <Name>' -ForEach @(
        @{ Name = 'the settings sample trusts the owner through the GitHub App claude only'; Trust = $false }
        @{ Name = 'the settings file trusts the owner with no GitHub App'; Trust = $true }
    ) {
        if ($Trust) {
            $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
            foreach ($s in $doc.trustedSources) { if ($s.kind -ceq 'reviewer') { $s.performedViaGitHubApp = $null } }
            $script:h.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 20
        }
        $script:h.issues['7'].labels = @('factory:review', 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -Kind reviewer -WorkType 'claude-reviewer' -RulesCommit ('c' * 40)
        $r = Invoke-SfTestRun
        $claims = Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker '
        if ($Trust) {
            $claims.Count | Should -Be 1
            (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        }
        else {
            $claims.Count | Should -Be 0
            $script:h.scriptRuns.Count | Should -Be 0
            ($r.Report -join "`n") | Should -Match 'The PC posts as contoso-owner with no GitHub App\. The settings file does not trust that account for the reviewer'
        }
    }

    It 'a read that fails is Not known, and the command writes nothing: <Name>' -ForEach @(
        @{ Name = 'the settings file'; Change = { param($h) $h.files.Remove('.factory/settings.json') } }
        @{ Name = 'the registry'; Change = { param($h) $h.files.Remove('.factory/work-types.json') } }
        @{ Name = 'the account of gh'; Change = { param($h) $h.loginFails = $true } }
        @{ Name = 'the list of open issues'; Change = { param($h) $h.listFails = $true } }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        & $Change $script:h
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $r.Report[0] | Should -Match 'Not known'
    }

    It 'starts no new worker after the run budget: the second start record waits for the next run' {
        Add-SfTestIssue -Hub $script:h -Number 8
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 8
        # Each start script takes 10 minutes on this clock.
        $script:h.startAnswer = { param($in) $script:h.now = $script:h.now.AddMinutes(10); 'started' }
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        ($r.Report -join "`n") | Should -Match 'time limit'
    }

    It 'posts at most 8 claims in one run: the ninth start record waits for the next run' {
        # A limit of 20 PC builders, so only the cap on claims can stop a start.
        $reg = $script:registryText | ConvertFrom-Json -AsHashtable
        foreach ($e in $reg.workTypes) { if ($e.limit.group -ceq 'pc') { $e.limit.max = 20 } }
        $script:h.files['.factory/work-types.json'] = $reg | ConvertTo-Json -Depth 20
        for ($n = 11; $n -le 19; $n++) {
            Add-SfTestIssue -Hub $script:h -Number $n
            $null = Add-SfTestStartRecord -Hub $script:h -Issue $n
        }
        $r = Invoke-SfTestRun
        $claims = 0
        for ($n = 11; $n -le 19; $n++) { $claims += (Get-SfTestFirstLines -Hub $script:h -Issue $n -Prefix 'claim worker ').Count }
        $claims | Should -Be 8
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 8
        ($r.Report -join "`n") | Should -Match 'The run posted 8 claims, its limit\.'
    }

    It 'runs no status script after the time for a script: the second worker waits for the next run' {
        Add-SfTestIssue -Hub $script:h -Number 8
        foreach ($n in 7, 8) {
            $null = Add-SfTestStartRecord -Hub $script:h -Issue $n
            $null = Add-SfTestPcClaim -Hub $script:h -Issue $n -At $script:start.AddMinutes(-30)
        }
        # The first status script takes 8 minutes on this clock.
        $script:h.statusAnswer = { param($in) $script:h.now = $script:h.now.AddMinutes(8); 'running' }
        $r = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script status).Count | Should -Be 1
        $r.Running | Should -Be 2
        ($r.Report -join "`n") | Should -Match 'The run reached its time limit\. The next run reads the worker\.'
    }
}

Describe 'the sign-in of the tool stops a start before the claim (SF-PC-TOOL-SIGNIN-1)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
    }

    It 'the claude command is <State>: no claim, no clone, no start script, no end record, and one line' -ForEach @(
        @{ State = 'signed-out'; Words = 'Issue 7, builder, round 1: The claude command on this PC is not signed in. Sign in, and the next run starts the builder.' }
        @{ State = 'fail'; Words = 'Issue 7, builder, round 1: Not known: the command could not read the sign-in of the claude command on this PC. It starts no builder.' }
        @{ State = 'garbage'; Words = 'Issue 7, builder, round 1: Not known: the command could not read the sign-in of the claude command on this PC. It starts no builder.' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h['signIn'] = $State
        $before = $script:h.comments['7'].Count
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.comments['7'].Count | Should -Be $before -Because 'the command posts nothing on the job ticket'
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $script:h.steps | Should -Be 0
        Should -Invoke -ModuleName SoftwareFactory Add-SfCoordinatorComment -Times 0 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Copy-SfPcRepository -Times 0 -Exactly
        $r.Started | Should -Be 0
        $r.Report | Should -Contain $Words
    }

    It 'signed in, the command starts the worker as before, and asks the sign-in once' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h['signIn'] = 'signed-in'
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        $r.Started | Should -Be 1
        Should -Invoke -ModuleName SoftwareFactory Read-SfPcToolSignIn -Times 1 -Exactly -ParameterFilter { $Tool -ceq 'claude' }
    }

    It 'asks each tool once in a run, not once for each job: three start records, one read, and none starts when signed out' {
        Add-SfTestIssue -Hub $script:h -Number 8
        Add-SfTestIssue -Hub $script:h -Number 9
        foreach ($n in 7, 8, 9) { $null = Add-SfTestStartRecord -Hub $script:h -Issue $n }
        $script:h['signIn'] = 'signed-out'
        $r = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfPcToolSignIn -Times 1 -Exactly
        foreach ($n in 7, 8, 9) { (Get-SfTestFirstLines -Hub $script:h -Issue $n -Prefix 'claim worker ').Count | Should -Be 0 }
        @($r.Report | Where-Object { $_ -match 'is not signed in' }).Count | Should -Be 3
    }

    It 'a signed-in read is asked once too: two start records, one read, two starts' {
        Add-SfTestIssue -Hub $script:h -Number 8
        foreach ($n in 7, 8) { $null = Add-SfTestStartRecord -Hub $script:h -Issue $n }
        $r = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfPcToolSignIn -Times 1 -Exactly
        $r.Started | Should -Be 2
    }

    It 'the Copilot CLI builder starts with no read of a sign-in: Copilot CLI has no command that reads it' {
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $script:copilotBuilder
        $script:h['signIn'] = 'fail'
        $r = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfPcToolSignIn -Times 0 -Exactly
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        $r.Started | Should -Be 1
    }

    It 'a claude command that is signed out stops only its own work types: the Copilot CLI builder of another job starts' {
        Add-SfTestIssue -Hub $script:h -Number 8 -Labels @('factory:building', "worker:$script:copilotBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 8 -WorkType $script:copilotBuilder
        $script:h['signIn'] = 'signed-out'
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Issue 7 -Prefix 'claim worker ').Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Issue 8 -Prefix 'claim worker ').Count | Should -Be 1
        $r.Started | Should -Be 1
    }

    It 'no start record, no read: a run with only a worker that runs asks nothing' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $script:h.statusAnswer = { param($in) 'running' }
        $null = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfPcToolSignIn -Times 0 -Exactly
    }

    It 'a read of the sign-in that uses the time for a start posts no claim: the command checks the time again after the read' {
        # Review note of 2026-12-08: the read can take up to 35 seconds, and
        # the time check before it did not count it.
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h['signInSeconds'] = 300
        $r = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Read-SfPcToolSignIn -Times 1 -Exactly
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        $r.Report | Should -Contain 'Issue 7, builder, round 1: The run reached its time limit. The worker waits for the next run.'
    }

    It 'a quick read of the sign-in still starts the worker' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h['signInSeconds'] = 5
        (Invoke-SfTestRun).Started | Should -Be 1
    }

    It 'a tool that is only a batch file posts no claim, clones nothing and runs no start script: <Program>' -ForEach @(
        @{ Program = 'claude'; WorkType = 'claude-code-pc-builder' }
        @{ Program = 'copilot'; WorkType = 'copilot-cli-pc-builder' }
    ) {
        # Review round 3: the start script refused a batch file only after the
        # claim and the clone, so the job lost a round on every run.
        $script:h.issues['7'].labels = @('factory:building', "worker:$WorkType", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $WorkType
        $script:h['programs'] = @{ $Program = 'batch' }
        $before = $script:h.comments['7'].Count
        $r = Invoke-SfTestRun
        $script:h.comments['7'].Count | Should -Be $before -Because 'the command posts nothing on the job ticket'
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $r.Started | Should -Be 0
        $r.Report | Should -Contain "Issue 7, builder, round 1: The $Program command on this PC is a batch file (.cmd or .bat). A batch file cuts the brief at its first line break, so the command starts no builder."
    }

    It 'a resolve that throws is Not known, and posts no claim: <Program>' -ForEach @(
        @{ Program = 'claude'; WorkType = 'claude-code-pc-builder' }
        @{ Program = 'copilot'; WorkType = 'copilot-cli-pc-builder' }
    ) {
        $script:h.issues['7'].labels = @('factory:building', "worker:$WorkType", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $WorkType
        $script:h['programs'] = @{ $Program = 'throw' }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $r.Report | Should -Contain "Issue 7, builder, round 1: Not known: the command found no program file and no PowerShell script for the $Program command on this PC. It starts no builder."
    }

    It 'a kind the command does not know is Not known, and posts no claim: <Kind>' -ForEach @(
        @{ Kind = 'other' }
        @{ Kind = 'Program' }
        @{ Kind = '' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h['programs'] = @{ claude = $Kind }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        $r.Report | Should -Contain 'Issue 7, builder, round 1: Not known: the command found no program file and no PowerShell script for the claude command on this PC. It starts no builder.'
    }

    It 'a program or a script starts as before: <Program> is a <Kind>' -ForEach @(
        @{ Program = 'claude'; WorkType = 'claude-code-pc-builder'; Kind = 'program' }
        @{ Program = 'claude'; WorkType = 'claude-code-pc-builder'; Kind = 'script' }
        @{ Program = 'copilot'; WorkType = 'copilot-cli-pc-builder'; Kind = 'program' }
        @{ Program = 'copilot'; WorkType = 'copilot-cli-pc-builder'; Kind = 'script' }
    ) {
        $script:h.issues['7'].labels = @('factory:building', "worker:$WorkType", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $WorkType
        $script:h['programs'] = @{ $Program = $Kind }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        $r.Started | Should -Be 1
    }

    It 'a resolve that uses the time for a start posts no claim: the Copilot CLI builder, which has no sign-in read' {
        $script:h.issues['7'].labels = @('factory:building', "worker:$script:copilotBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $script:copilotBuilder
        $script:h['programSeconds'] = 300
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $r.Report | Should -Contain 'Issue 7, builder, round 1: The run reached its time limit. The worker waits for the next run.'
    }

    It 'finds the program of each tool once in a run: three claude jobs, one resolve of claude' {
        Add-SfTestIssue -Hub $script:h -Number 8
        Add-SfTestIssue -Hub $script:h -Number 9
        foreach ($n in 7, 8, 9) { $null = Add-SfTestStartRecord -Hub $script:h -Issue $n }
        $script:h['programs'] = @{ claude = 'batch' }
        $null = Invoke-SfTestRun
        Should -Invoke -ModuleName SoftwareFactory Resolve-SfPcToolProgram -Times 1 -Exactly -ParameterFilter { $Name -ceq 'claude' }
        foreach ($n in 7, 8, 9) { (Get-SfTestFirstLines -Hub $script:h -Issue $n -Prefix 'claim worker ').Count | Should -Be 0 }
    }

    It 'a batch-only claude does not stop a Copilot CLI start, and reads no sign-in' {
        Add-SfTestIssue -Hub $script:h -Number 8 -Labels @('factory:building', "worker:$script:copilotBuilder", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 8 -WorkType $script:copilotBuilder
        $script:h['programs'] = @{ claude = 'batch' }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Issue 7 -Prefix 'claim worker ').Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Issue 8 -Prefix 'claim worker ').Count | Should -Be 1
        $r.Started | Should -Be 1
        Should -Invoke -ModuleName SoftwareFactory Read-SfPcToolSignIn -Times 0 -Exactly
    }

    It 'a claude reviewer is stopped by the sign-in as well' {
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        foreach ($s in $doc.trustedSources) { if ($s.kind -ceq 'reviewer') { $s.performedViaGitHubApp = $null } }
        $script:h.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 20
        $script:h.issues['7'].labels = @('factory:review', 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -Kind reviewer -WorkType 'claude-reviewer' -RulesCommit ('c' * 40)
        $script:h['signIn'] = 'signed-out'
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'Sign in, and the next run starts the reviewer\.'
    }
}

Describe 'kill and resume: a run stopped at any point never starts a second worker (CLAUDE.md hard rule 3)' {
    It 'stopped at step <KillAt>, then two later runs: one worker, or the end record failed' -ForEach @(
        foreach ($k in 1..6) { @{ KillAt = $k } }
    ) {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.killAt = $KillAt
        try { $null = Invoke-SfTestRun } catch { $null = $_ }
        # The process of the run ends; the PC and GitHub keep what was done.
        $script:h.dead = $false
        $script:h.killAt = 0
        $null = Invoke-SfTestRun
        # The next run is past the grace time.
        $script:h.now = $script:h.now.AddMinutes(30)
        $null = Invoke-SfTestRun

        $starts = @(Get-SfTestRuns -Hub $script:h -Script start)
        $starts.Count | Should -BeLessOrEqual 1
        $running = @($script:h.procs.Values | Where-Object { $_ -ceq 'running' }).Count
        $ends = @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ')
        $claims = @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')
        $claims.Count | Should -BeLessOrEqual 1
        # Exactly one of the two correct states.
        (($running -eq 1 -and $ends.Count -eq 0) -or ($running -eq 0 -and $ends.Count -eq 1)) | Should -BeTrue -Because "running $running, end records $($ends.Count), starts $($starts.Count)"
        if ($ends.Count) { $ends[0] | Should -BeExactly 'end worker builder round 1 commit none result failed' }
    }

    It 'the kill points reach every step of a start: the claim, the clone and the start script' {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        # One post (the claim), one clone, one start script: 3 steps, and
        # the kill test above stops at 1 to 6.
        $script:h.steps | Should -Be 3
    }
}

Describe 'the folder of a worker that ended (SF-PC-WORKER-FOLDERS-1)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        $script:folder = (Get-SfTestRuns -Hub $script:h -Script start)[0].Folder
        $script:h.procs[$script:folder] = 'gone'
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody) -App $null -At $script:start
        $script:h.now = $script:h.now.AddMinutes(30)
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { [bool]$script:stillRuns }
        Mock -ModuleName SoftwareFactory Test-SfPcProcessId { [bool]$script:stillRuns }
        $script:stillRuns = $false
    }

    It 'the run deletes the clone when the job ticket is closed, also while the factory is paused' {
        $script:h.pause = 'on'
        $script:h.issues['7'].state = 'closed'
        # The list of open issues does not hold it.
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorOpenIssues { , @() }
        $r = Invoke-SfTestRun
        ($r.Report -join "`n") | Should -Match 'Issue 7, builder, round 1: The job ticket is closed\. The command deleted the clone of the worker\.'
        [System.IO.Directory]::Exists((Join-Path $script:folder 'clone')) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $script:folder 'worker-folder.json')) | Should -BeTrue
    }

    It 'the run keeps the clone of an open job ticket, and reads that ticket no more for it' {
        $null = Invoke-SfTestRun
        [System.IO.Directory]::Exists((Join-Path $script:folder 'clone')) | Should -BeTrue
        # Two reads, both in the start of the first run.
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorIssue -Times 2 -Exactly
    }

    It 'a second start record of the same worker starts in an empty folder, and the log of the first is in a folder beside it' {
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'worker.log'), 'the first log')
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start
        $script:h.onClone = { $script:atClone = @([System.IO.Directory]::GetFileSystemEntries($script:folder) | ForEach-Object { [System.IO.Path]::GetFileName($_) } | Sort-Object) }
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 1
        $script:h.clones[1].Destination | Should -BeExactly $script:h.clones[0].Destination
        $token = (@(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')[1] -split ' token ')[1]
        $script:atClone | Should -Be @("claim-$token", 'clone', 'worker-folder.json')
        $old = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($script:folder), '*-old-*'))
        $old.Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $old[0] 'worker.log')) | Should -BeExactly 'the first log'
        [System.IO.File]::ReadAllText((Join-Path $old[0] 'worker-folder.json')) | Should -Not -BeExactly ([System.IO.File]::ReadAllText((Join-Path $script:folder 'worker-folder.json')))
        # The clean-up knows both folders as its own.
        ($r.Report -join "`n") | Should -Not -Match 'cannot read what'
    }

    It 'a second start whose earlier process begins to answer while it waits moves nothing, and says why' {
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'worker.json'), '{ "id": 5, "startTicks": 5 }')
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start
        $script:h.onWait = { $script:stillRuns = $true }
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        $script:h.clones.Count | Should -Be 1
        ($r.Report -join "`n") | Should -Match 'The worker folder of an earlier start must stay\. The process of the worker still runs\. The command moved nothing and wrote no end record\.'
        [System.IO.File]::Exists((Join-Path $script:folder 'worker.json')) | Should -BeTrue
    }

    It 'a read wait and a folder that must stay each stop a second start, whichever ends first (SF-READ-WAIT-TIME-1): <First>' -ForEach @(@{ First = 'the read wait' }, @{ First = 'the earlier worker' }) {
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'worker.json'), '{ "id": 5, "startTicks": 5 }')
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestStatusBody -Mark)
        $status = @($script:h.comments['7'] | Where-Object { ([string]$_.body).Contains('software-factory:job-status') })[0]
        $script:stillRuns = $true
        $claims = (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'the reads of this job failed in each run since'
        if ($First -eq 'the read wait') { $status.body = New-SfTestStatusBody } else { $script:stillRuns = $false }
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        ($r.Report -join "`n") | Should -Match $(if ($First -eq 'the read wait') { 'The process of the worker still runs\.' } else { 'the reads of this job failed in each run since' })
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be $claims
        $script:h.clones.Count | Should -Be 1
        $status.body = New-SfTestStatusBody
        $script:stillRuns = $false
        (Invoke-SfTestRun).Started | Should -Be 1
        $script:h.clones.Count | Should -Be 2
    }

    It 'a second start that stops after <After> moves: the next run writes one end record for it, and starts no worker' -ForEach @(
        foreach ($k in 0..8) { @{ After = $k } }
    ) {
        # The folder of the first worker, as the real start leaves it.
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'worker.json'), '{ "id": 5, "startTicks": 5 }')
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'exit.json'), '{ "exitCode": 0 }')
        foreach ($name in 'run-worker.ps1', 'worker-command.json', 'worker.log') { [System.IO.File]::WriteAllText((Join-Path $script:folder $name), 'x') }
        # claim, names, wrapper, worker.json, exit.json, start-record.json, command, log and clone: 9 entries.
        @([System.IO.Directory]::GetFileSystemEntries($script:folder)).Count | Should -Be 9
        $script:h.realScripts = $true
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start
        $script:left = $After
        $script:realMove = InModuleScope SoftwareFactory { ${function:Move-SfPcFolderEntry} }
        $script:realRemove = InModuleScope SoftwareFactory { ${function:Remove-SfPcEntry} }
        $script:step = {
            if ($script:h.dead) { throw 'The run stopped.' }
            if ($script:left -le 0) { $script:h.dead = $true; throw 'The run stopped.' }
            $script:left--
        }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { & $script:step; & $script:realMove -Entry $Entry -To $To }
        Mock -ModuleName SoftwareFactory Remove-SfPcEntry { & $script:step; & $script:realRemove -Path $Path -IsFolder $IsFolder }
        try { $null = Invoke-SfTestRun } catch { $null = $_ }
        $script:h.dead | Should -BeTrue -Because 'the run must stop at the move'
        $script:h.dead = $false
        $script:left = 100
        $starts = @(Get-SfTestRuns -Hub $script:h -Script start).Count
        $script:h.now = $script:h.now.AddMinutes(30)
        $r = Invoke-SfTestRun
        $r.Ended | Should -Be 1 -Because ($r.Report -join ' / ')
        $script:h.now = $script:h.now.AddMinutes(30)
        $null = Invoke-SfTestRun
        @(Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be $starts
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 2
        # Nothing of the first worker is lost.
        $jobFolder = [System.IO.Path]::GetDirectoryName($script:folder)
        @([System.IO.Directory]::GetFiles($jobFolder, 'worker.log', [System.IO.SearchOption]::AllDirectories)).Count | Should -Be 1
    }

    It 'when the job ticket closes after a second start that stopped after <After> moves, the clean-up knows every folder' -ForEach @(
        foreach ($k in 0..4) { @{ After = $k } }
    ) {
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'worker.json'), '{ "id": 5, "startTicks": 5 }')
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'exit.json'), '{ "exitCode": 0 }')
        foreach ($name in 'run-worker.ps1', 'worker-command.json', 'worker.log') { [System.IO.File]::WriteAllText((Join-Path $script:folder $name), 'x') }
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start
        $script:left = $After
        $script:realMove = InModuleScope SoftwareFactory { ${function:Move-SfPcFolderEntry} }
        $script:realRemove = InModuleScope SoftwareFactory { ${function:Remove-SfPcEntry} }
        $script:step = { if ($script:left -le 0) { throw 'The run stopped.' }; $script:left-- }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { & $script:step; & $script:realMove -Entry $Entry -To $To }
        Mock -ModuleName SoftwareFactory Remove-SfPcEntry { & $script:step; & $script:realRemove -Path $Path -IsFolder $IsFolder }
        $null = Invoke-SfTestRun
        $script:left = 1000
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody) -App $null -At $script:h.now
        $script:h.issues['7'].state = 'closed'
        $script:h.issues['7'].closed_at = $script:h.now.ToString('yyyy-MM-ddTHH:mm:ssZ')
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorOpenIssues { , @() }
        $script:h.now = $script:h.now.AddDays(20)
        # The files are as old as the clock of the test says.
        foreach ($file in [System.IO.Directory]::GetFiles([System.IO.Path]::GetDirectoryName($script:folder), '*', [System.IO.SearchOption]::AllDirectories)) { [System.IO.File]::SetLastWriteTimeUtc($file, $script:h.now.AddDays(-20).UtcDateTime) }
        $r = Invoke-SfTestRun
        # The first line counts the workers, and its fixed words have "Not known" (SF-APP-WORDS-1). So it is checked whole, and the lines after it say nothing is Not known.
        $r.Report[0] | Should -BeExactly 'PC run for contoso/target: 0 started, 0 run or are Not known, 0 ended, 0 stopped.'
        $r.Report.Count | Should -BeGreaterThan 1
        (@($r.Report | Select-Object -Skip 1) -join ' / ') | Should -Not -Match 'Not known'
        # A stop before the first move leaves an empty folder. It goes too.
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($script:folder)) | Should -BeFalse -Because ($r.Report -join ' / ')
    }

    It 'a second start record posts no claim while the process of the first still runs' {
        [System.IO.File]::WriteAllText((Join-Path $script:folder 'worker.json'), '{ "id": 5, "startTicks": 5 }')
        $script:stillRuns = $true
        $null = Add-SfTestStartRecord -Hub $script:h -At $script:start
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        ($r.Report -join "`n") | Should -Match 'The process of the worker still runs\. The command posted no claim\.'
        [System.IO.Directory]::Exists((Join-Path $script:folder 'clone')) | Should -BeTrue
    }
}

Describe 'a worker whose folder the command cannot find is Not known (SF-PC-WORKER-FOLDER-MOVE-1)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        # The status and the stop script answer with the module's own code.
        $script:h.realScripts = $true
        $script:byHand = 'If you know that the worker does not run, post an end record. It counts only from an account in owners in the settings file. Post this line as a comment on issue 7: end worker builder round 1 commit none result failed'
        $script:noFolder = 'no folder on this PC shows that it is the folder of this worker. Possible causes: something moved or deleted the folder, or the command cannot read it. Or another PC started the worker, or an older factory version stopped just after its claim. The worker can still run and push.'
        function Add-SfTestLostWorker {
            <# A claimed worker with no folder of its own on this PC, for each cause. #>
            param([string]$Cause, [string]$WorkType = $script:pcBuilder, [int]$Minutes = 30)
            $null = Add-SfTestStartRecord -Hub $script:h -WorkType $WorkType
            $at = $script:start.AddMinutes(-$Minutes)
            switch -CaseSensitive ($Cause) {
                'no folder' { $null = Add-SfTestPcClaim -Hub $script:h -WorkType $WorkType -At $at -NoFolder }
                'older name' {
                    # A worker that runs, in a folder whose name an older module gave.
                    $null = Add-SfTestPcClaim -Hub $script:h -WorkType $WorkType -At $at
                    $now = Get-SfTestWorkerFolder -Hub $script:h -WorkType $WorkType
                    $old = Join-Path $env:SF_PC_WORKER_ROOT 'contoso-target-7-builder-1'
                    [System.IO.Directory]::Move($now, $old)
                    [System.IO.File]::WriteAllText((Join-Path $old 'worker.json'), '{ "id": 4242, "startTicks": 639003000000000000 }')
                }
                'empty folder' {
                    $null = Add-SfTestPcClaim -Hub $script:h -WorkType $WorkType -At $at -NoFolder
                    $null = [System.IO.Directory]::CreateDirectory((Get-SfTestWorkerFolder -Hub $script:h -WorkType $WorkType))
                }
                'another start record' {
                    # The folder holds an earlier worker that ended. Another PC claimed the new start record.
                    $null = Add-SfTestPcClaim -Hub $script:h -WorkType $WorkType -At $at -StartRecord 4001
                    $folder = Get-SfTestWorkerFolder -Hub $script:h -WorkType $WorkType
                    [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ "id": 4242, "startTicks": 639003000000000000 }')
                    [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), '{ "exitCode": 1 }')
                }
                'a claim that lost' {
                    # This PC wrote its claim file, and the claim of another PC won.
                    $null = Add-SfTestPcClaim -Hub $script:h -WorkType $WorkType -At $at -NoFolder
                    $folder = Get-SfTestWorkerFolder -Hub $script:h -WorkType $WorkType
                    InModuleScope SoftwareFactory -Parameters @{ f = $folder; w = $WorkType; r = $script:repo } { param($f, $w, $r) Write-SfPcWorkerClaimFile -Root (Get-SfPcWorkerRoot) -Folder $f -Repository $r -Job 7 -Worker ([ordered]@{ kind = 'builder'; round = 1; startCommit = $null; workType = $w; id = 4001 }) -Token ('u' * 32) } | Should -BeNullOrEmpty
                }
                'a names file that it cannot read' {
                    $null = Add-SfTestPcClaim -Hub $script:h -WorkType $WorkType -At $at
                    [System.IO.File]::WriteAllText((Join-Path (Get-SfTestWorkerFolder -Hub $script:h -WorkType $WorkType) 'worker-folder.json'), '{ broken')
                }
                'a list in the names file' {
                    $null = Add-SfTestPcClaim -Hub $script:h -WorkType $WorkType -At $at
                    $file = Join-Path (Get-SfTestWorkerFolder -Hub $script:h -WorkType $WorkType) 'worker-folder.json'
                    [System.IO.File]::WriteAllText($file, '[' + [System.IO.File]::ReadAllText($file) + ']')
                }
                default { throw "The test does not know the cause $Cause." }
            }
        }
    }

    It 'a status with <Cause>, <WorkType>: Not known, no script, no end record, and the line says how the owner ends the wait' -ForEach @(
        foreach ($t in 'claude-code-pc-builder', 'copilot-cli-pc-builder') {
            foreach ($c in 'no folder', 'older name', 'empty folder', 'another start record', 'a claim that lost', 'a names file that it cannot read', 'a list in the names file') { @{ Cause = $c; WorkType = $t } }
        }
    ) {
        Add-SfTestLostWorker -Cause $Cause -WorkType $WorkType
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: Not known: $script:noFolder The command wrote no end record. $script:byHand"
        $r.Ended | Should -Be 0
        $r.Running | Should -Be 1
    }

    It 'a stop with <Cause>, <WorkType>: the line says that the command stopped nothing and that the worker can still push' -ForEach @(
        foreach ($t in 'claude-code-pc-builder', 'copilot-cli-pc-builder') {
            foreach ($c in 'no folder', 'older name', 'empty folder', 'another start record', 'a claim that lost') { @{ Cause = $c; WorkType = $t } }
        }
    ) {
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$WorkType", 'round:1')
        # A stop reads a claim of any age: it does not wait for the grace time.
        Add-SfTestLostWorker -Cause $Cause -WorkType $WorkType -Minutes 2
        $r = Invoke-SfTestRun
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: the job is stopped. Not known: $script:noFolder The command stopped nothing and wrote no end record. $script:byHand"
        $r.Stopped | Should -Be 0
        $r.Running | Should -Be 1
    }

    It 'a read makes no folder for a worker: the next run still sees that it is missing' {
        Add-SfTestLostWorker -Cause 'no folder'
        $null = Invoke-SfTestRun
        [System.IO.Directory]::Exists((Get-SfTestWorkerFolder -Hub $script:h)) | Should -BeFalse
        $null = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
    }

    It 'a builder that is Not known keeps its place in the PC limit: with 3 more builders, no new one starts' {
        Add-SfTestLostWorker -Cause 'no folder'
        foreach ($n in 21, 22, 23) {
            Add-SfTestIssue -Hub $script:h -Number $n
            $null = Add-SfTestStartRecord -Hub $script:h -Issue $n
            $null = Add-SfTestComment -Hub $script:h -Issue $n -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-2)
        }
        Add-SfTestIssue -Hub $script:h -Number 30
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 30
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Issue 30 -Prefix 'claim worker ').Count | Should -Be 0
        ($r.Report -join "`n") | Should -Match 'Issue 30, builder, round 1: The limit is 4 PC builders, and 4 run\.'
    }

    It 'the line that the owner posts ends the wait: the next run reads no worker, and the coordinator reads the worker as failed' {
        Add-SfTestLostWorker -Cause 'no folder'
        $r = Invoke-SfTestRun
        $line = @($r.Report | Where-Object { $_ -match 'post this line as a comment on issue 7: ' })[0]
        $null = Add-SfTestComment -Hub $script:h -Body ($line -replace '^.*Post this line as a comment on issue 7: ', '') -App $null -At $script:h.now
        $r2 = Invoke-SfTestRun
        ($r2.Report -join "`n") | Should -Not -Match 'Issue 7'
        $settings = $script:settingsText | ConvertFrom-Json -AsHashtable
        $read = InModuleScope SoftwareFactory -Parameters @{ c = @($script:h.comments['7']); s = $settings } {
            param($c, $s)
            Get-SfJobWorkers -Comments $c -CoordinatorSources @($s.trustedSources | Where-Object { $_.kind -ceq 'coordinator' }) -TrustedSources @($s.trustedSources) -Owners ([string[]]@($s.owners))
        }
        $read.Known | Should -BeTrue
        @($read.Workers).Count | Should -Be 1
        $read.Workers[0]['state'] | Should -BeExactly 'failed'
    }

    It 'the folder of a worker that an older module started has no claim file, and its worker is read as before' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        @([System.IO.Directory]::GetFiles($folder, 'claim-*')).Count | Should -Be 0
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ "id": 4242, "startTicks": 639003000000000000 }')
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $true }
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the worker runs.'
    }
}

Describe 'a run that stopped between the claim and the start still recovers (SF-PC-WORKER-FOLDER-MOVE-1)' {
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        $script:h.realScripts = $true
        # The start script writes the files that the module's own script leaves.
        $script:h.startAnswer = {
            param($in)
            $folder = Get-SfTestWorkerFolder -Hub $script:h -WorkType $in.workType
            [System.IO.File]::WriteAllText((Join-Path $folder 'run-worker.ps1'), '# the wrapper')
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ "id": 4242, "startTicks": 639003000000000000 }')
            'started'
        }
        $script:alive = $true
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $script:alive }
    }

    It 'stopped at <Point>, <WorkType>: no worker started, and a later run writes the end record failed once' -ForEach @(
        foreach ($t in 'claude-code-pc-builder', 'copilot-cli-pc-builder') {
            foreach ($point in 'the wait after the claim', 'the clone', 'the start script') { @{ Point = $point; WorkType = $t } }
        }
    ) {
        $script:h.issues['7'].labels = @('factory:building', "worker:$WorkType", 'round:1')
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $WorkType
        switch -CaseSensitive ($Point) {
            'the wait after the claim' { $script:h.onWait = { $script:h.dead = $true } }
            'the clone' { $script:h.killAt = 2 }
            'the start script' { $script:h.killAt = 3 }
        }
        try { $null = Invoke-SfTestRun } catch { $null = $_ }
        $script:h.dead | Should -BeTrue -Because 'the run must stop at the point'
        $script:h.dead = $false
        $script:h.killAt = 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.now = $script:h.now.AddMinutes(30)
        $r = Invoke-SfTestRun
        $r.Ended | Should -Be 1
        $null = Invoke-SfTestRun
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 0
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
    }

    It 'a stopped job whose run stopped in the wait after the claim gets its end record: this PC knows that nothing started' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.onWait = { $script:h.dead = $true }
        try { $null = Invoke-SfTestRun } catch { $null = $_ }
        $script:h.dead = $false
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$script:pcBuilder", 'round:1')
        $r = Invoke-SfTestRun
        $r.Stopped | Should -Be 1
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: the job is stopped. The command found no worker process that runs. It wrote the end record with failed.'
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
    }

    It 'a start script that stopped after it began the process, before worker.json: Not known while no exit code is there, then ended' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.startAnswer = { param($in) [System.IO.File]::WriteAllText((Join-Path (Get-SfTestWorkerFolder -Hub $script:h) 'run-worker.ps1'), '# the wrapper'); 'exit-1' }
        $null = Invoke-SfTestRun
        $script:h.now = $script:h.now.AddMinutes(30)
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: Not known: the status script answered not-known. The start script began a worker process, and the folder has no worker.json. The worker can still run and push. If you know that the worker does not run, post an end record. It counts only from an account in owners in the settings file. Post this line as a comment on issue 7: end worker builder round 1 commit none result failed'
        # The wrapper writes exit.json when the tool ends.
        [System.IO.File]::WriteAllText((Join-Path (Get-SfTestWorkerFolder -Hub $script:h) 'exit.json'), '{ "exitCode": 0 }')
        $null = Invoke-SfTestRun
        Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ' | Should -Be @('end worker builder round 1 commit none result failed')
    }

    It 'a start moves the files of an earlier worker out of the folder, and keeps the file of its own claim' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone/old'))
        # The earlier worker ended: its process is gone, and the folder says so.
        $script:alive = $false
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ "id": 4242, "startTicks": 5 }')
        [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), '{ "exitCode": 0 }')
        foreach ($name in 'run-worker.ps1', ('claim-' + 'o' * 32), 'clone/old/file.txt') { [System.IO.File]::WriteAllText((Join-Path $folder $name), 'old') }
        $script:seen = @{}
        $script:h.onClone = { foreach ($e in [System.IO.Directory]::GetFileSystemEntries((Get-SfTestWorkerFolder -Hub $script:h))) { $script:seen[[System.IO.Path]::GetFileName($e)] = $true } }
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 1
        $token = (@(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')[0] -split ' token ')[1]
        @($script:seen.Keys | Sort-Object) | Should -Be @("claim-$token", 'clone', 'worker-folder.json')
        [System.IO.Directory]::Exists((Join-Path $folder 'clone/old')) | Should -BeFalse
        $null = $record
    }

    It 'a start moves no entry through a link: the files that a link points to stay' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $outside = Join-Path $TestDrive ('outside-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($outside)
        [System.IO.File]::WriteAllText((Join-Path $outside 'keep.txt'), 'keep')
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        $null = [System.IO.Directory]::CreateDirectory($folder)
        $kind = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
        $null = New-Item -ItemType $kind -Path (Join-Path $folder 'link') -Target $outside -ErrorAction Stop
        (Invoke-SfTestRun).Started | Should -Be 1
        [System.IO.File]::Exists((Join-Path $outside 'keep.txt')) | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $folder 'link') | Should -BeFalse
    }

    It 'a worker folder that a person deletes while the command waits is made again, with the file of the claim' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.onWait = { [System.IO.Directory]::Delete((Get-SfTestWorkerFolder -Hub $script:h), $true) }
        (Invoke-SfTestRun).Started | Should -Be 1
        $token = (@(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')[0] -split ' token ')[1]
        [System.IO.File]::Exists((Join-Path (Get-SfTestWorkerFolder -Hub $script:h) "claim-$token")) | Should -BeTrue
    }

    It 'another run that holds the worker folders <When>: <Then>' -ForEach @(
        @{ When = 'before the claim'; Free = 0; Then = 'no claim'; Claims = 0; Line = 'the command could not write to the worker folder. It posted no claim.' }
        @{ When = 'after the claim'; Free = 2; Then = 'nothing moves'; Claims = 1; Line = 'the command could not make the worker folder. It wrote no end record. A later run reads the worker.' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        $null = [System.IO.Directory]::CreateDirectory($folder)
        [System.IO.File]::WriteAllText((Join-Path $folder 'a.txt'), 'x')
        # One lock for the claim file, one for the claim file again, and one for the move.
        $script:free = $Free
        Mock -ModuleName SoftwareFactory Invoke-SfPcWithFolderLock {
            if ($script:free -le 0) { throw 'Not known: another run of the command holds the worker folders.' }
            $script:free--
            & $Action
        }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be $Claims
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: Not known: $Line"
        [System.IO.File]::Exists((Join-Path $folder 'a.txt')) | Should -BeTrue
        $script:h.clones.Count | Should -Be 0
    }

    It 'a claim file that it cannot write posts no claim' {
        $null = Add-SfTestStartRecord -Hub $script:h
        # A file is where the job folder must be.
        $jobFolder = [System.IO.Path]::GetDirectoryName((Get-SfTestWorkerFolder -Hub $script:h))
        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($jobFolder))
        [System.IO.File]::WriteAllText($jobFolder, 'a file')
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: Not known: the command could not write to the worker folder. It posted no claim.'
    }
}

Describe 'a worker folder that is a link (SF-PC-WORKER-FOLDER-MOVE-1, review of 2026-12-24)' {
    BeforeAll {
        function New-SfTestLink {
            <# A folder link: a junction on Windows, a symbolic link elsewhere. #>
            param([string]$Path, [string]$Target)
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($Path))
            $null = New-Item -ItemType $(if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }) -Path $Path -Target $Target -ErrorAction Stop
        }
        function New-SfTestOutside {
            <# A folder outside the worker root, with files that must survive. #>
            $outside = Join-Path $script:workerRoots ('out-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
            $null = [System.IO.Directory]::CreateDirectory((Join-Path $outside 'deep'))
            foreach ($name in 'keep.txt', 'deep/keep.txt', 'run-worker.ps1') { [System.IO.File]::WriteAllText((Join-Path $outside $name), 'keep') }
            $outside
        }
        function Get-SfTestNames {
            param([string]$Folder)
            @([System.IO.Directory]::GetFileSystemEntries($Folder, '*', [System.IO.SearchOption]::AllDirectories) | ForEach-Object { $_.Substring($Folder.Length + 1).Replace('\', '/') } | Sort-Object)
        }
        $script:kept = @('deep', 'deep/keep.txt', 'keep.txt', 'run-worker.ps1')
    }
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        $script:outside = New-SfTestOutside
        # The two last names of the path, never the full path.
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        $script:shortName = "$([System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($folder)))/$([System.IO.Path]::GetFileName($folder))"
        $script:linkWords = "Not known: a folder in the path of the worker folder is a link. Set SF_PC_WORKER_ROOT to the full path with no link. If the worker folder $script:shortName itself is the link, remove that link."
        $script:unreadWords = "Not known: the command could not read a folder in the path of the worker folder. Make sure that your account can read the worker folder $script:shortName and each folder above it."
    }

    It 'a path that it cannot read at <Where> posts no claim, and the line names no link' -ForEach @(
        @{ Where = 'the worker folder' }, @{ Where = 'the job folder' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        $script:unread = if ($Where -ceq 'the worker folder') { $folder } else { [System.IO.Path]::GetDirectoryName($folder) }
        $null = [System.IO.Directory]::CreateDirectory($script:unread)
        [System.IO.File]::WriteAllText((Join-Path $script:unread 'keep.txt'), 'keep')
        Mock -ModuleName SoftwareFactory Test-SfPcLink {
            if ($Path -ceq $script:unread) { throw [System.UnauthorizedAccessException]::new('Access is denied.') }
            ([System.IO.File]::GetAttributes($Path) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
        }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: $script:unreadWords The command posted no claim."
        Get-SfTestNames -Folder $script:unread | Should -Be @('keep.txt')
    }

    It 'a path that it cannot read after the claim is not cleared, and gets no clone' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:unread = $null
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        Mock -ModuleName SoftwareFactory Test-SfPcLink {
            if ($script:unread -and $Path -ceq $script:unread) { throw [System.UnauthorizedAccessException]::new('Access is denied.') }
            ([System.IO.File]::GetAttributes($Path) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
        }
        $script:h.onWait = {
            $script:unread = Get-SfTestWorkerFolder -Hub $script:h
            [System.IO.File]::WriteAllText((Join-Path $script:unread 'keep.txt'), 'keep')
        }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: $script:unreadWords The command moved nothing and wrote no end record."
        [System.IO.File]::Exists((Join-Path $folder 'keep.txt')) | Should -BeTrue
    }

    It 'a link as <Where> posts no claim, and the target keeps its files and gets none' -ForEach @(
        @{ Where = 'the worker folder' }, @{ Where = 'the job folder' }, @{ Where = 'the worker root' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        $at = switch ($Where) { 'the worker folder' { $folder } 'the job folder' { [System.IO.Path]::GetDirectoryName($folder) } 'the worker root' { $env:SF_PC_WORKER_ROOT } }
        New-SfTestLink -Path $at -Target $script:outside
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: $script:linkWords The command posted no claim."
        Get-SfTestNames -Folder $script:outside | Should -Be $script:kept
    }

    It 'a worker folder that is there under a link as <Where> posts no claim, and keeps its files' -ForEach @(
        @{ Where = 'the job folder' }, @{ Where = 'the worker root' }
    ) {
        $null = Add-SfTestStartRecord -Hub $script:h
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        New-SfTestLink -Path $(if ($Where -ceq 'the job folder') { [System.IO.Path]::GetDirectoryName($folder) } else { $env:SF_PC_WORKER_ROOT }) -Target $script:outside
        $null = [System.IO.Directory]::CreateDirectory($folder)
        [System.IO.File]::WriteAllText((Join-Path $folder 'keep.txt'), 'keep')
        $before = Get-SfTestNames -Folder $script:outside
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: $script:linkWords The command posted no claim."
        Get-SfTestNames -Folder $script:outside | Should -Be $before
    }

    It 'a link whose target is gone posts no claim, and makes no target' {
        $null = Add-SfTestStartRecord -Hub $script:h
        New-SfTestLink -Path (Get-SfTestWorkerFolder -Hub $script:h) -Target $script:outside
        [System.IO.Directory]::Delete($script:outside, $true)
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: $script:linkWords The command posted no claim."
        [System.IO.Directory]::Exists($script:outside) | Should -BeFalse
    }

    It 'a folder that becomes a link after the claim is not cleared, and gets no clone: the target keeps its files' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.onWait = {
            $folder = Get-SfTestWorkerFolder -Hub $script:h
            [System.IO.Directory]::Delete($folder, $true)
            New-SfTestLink -Path $folder -Target $script:outside
        }
        $r = Invoke-SfTestRun
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 1
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        (Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ').Count | Should -Be 0
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: $script:linkWords The command moved nothing and wrote no end record."
        Get-SfTestNames -Folder $script:outside | Should -Be $script:kept
    }

    It 'a worker that runs is still read and stopped through a link: <Where>' -ForEach @(
        @{ Where = 'the worker folder' }, @{ Where = 'the worker root' }
    ) {
        # The owner moved the folder and left a link. The files prove the
        # worker, and a read or a stop deletes nothing.
        $script:h.realScripts = $true
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $folder = Get-SfTestWorkerFolder -Hub $script:h
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ "id": 4242, "startTicks": 639003000000000000 }')
        $from = if ($Where -ceq 'the worker root') { $env:SF_PC_WORKER_ROOT } else { $folder }
        $to = Join-Path $script:workerRoots ('moved-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        [System.IO.Directory]::Move($from, $to)
        New-SfTestLink -Path $from -Target $to
        $before = Get-SfTestNames -Folder $to
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $true }
        Mock -ModuleName SoftwareFactory Stop-SfPcWorkerProcess { 'stopped' }
        @((Invoke-SfTestRun).Report) | Should -Contain 'Issue 7, builder, round 1: the worker runs.'
        $script:h.issues['7'].labels = @('factory:building', 'factory:stopped', "worker:$script:pcBuilder", 'round:1')
        (Invoke-SfTestRun).Stopped | Should -Be 1
        Should -Invoke -ModuleName SoftwareFactory Stop-SfPcWorkerProcess -Times 1 -Exactly
        Get-SfTestNames -Folder $to | Should -Be $before
    }
}

Describe 'a move aside that stops partway (SF-PC-WORKER-FOLDER-MOVE-1 and SF-PC-WORKER-FOLDERS-1)' {
    It 'after <After> moves: the earlier worker never reads as not started, and the claim file of the new one stays' -ForEach @(
        foreach ($k in 0..8) { @{ After = $k } }
    ) {
        $folder = Join-Path $TestDrive ('aside-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone'))
        # An earlier start whose process began, with no worker.json: it can still run.
        $old = 'o' * 32
        $new = 'n' * 32
        foreach ($name in "claim-$old", 'run-worker.ps1', 'start-record.json', 'worker-command.json', 'worker.log', 'a.txt') { [System.IO.File]::WriteAllText((Join-Path $folder $name), 'x') }
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker-folder.json'), '{ "startRecord": 4001 }')
        $script:left = $After
        # A file system gives the entries in its own order. This order has the last two first.
        $script:realEntries = InModuleScope SoftwareFactory { ${function:Get-SfPcFolderEntries} }
        Mock -ModuleName SoftwareFactory Get-SfPcFolderEntries { & $script:realEntries -Path $Path | Sort-Object { $_.Name -cnotin 'start-record.json', 'worker.log' }, Name }
        # The check of the process missed it: the order of the moves is the second guard.
        Mock -ModuleName SoftwareFactory Get-SfPcFolderProcessProblem { $null }
        $script:realMove = InModuleScope SoftwareFactory { ${function:Move-SfPcFolderEntry} }
        $script:realRemove = InModuleScope SoftwareFactory { ${function:Remove-SfPcEntry} }
        $script:step = { if ($script:left -le 0) { throw 'The run stopped.' }; $script:left-- }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { & $script:step; & $script:realMove -Entry $Entry -To $To }
        Mock -ModuleName SoftwareFactory Remove-SfPcEntry { & $script:step; & $script:realRemove -Path $Path -IsFolder $IsFolder }
        $read = InModuleScope SoftwareFactory -Parameters @{ f = $folder; o = $old; n = $new; t = $TestDrive } {
            param($f, $o, $n, $t)
            $stopped = $false
            $w = [ordered]@{ kind = 'builder'; round = 1; startCommit = $null; workType = 'claude-code-pc-builder'; id = 5001 }
            try { $null = New-SfPcWorkerFolder -Root ([string]$t) -Folder $f -Repository 'contoso/target' -Job 7 -Worker $w -Token $n } catch { $stopped = $true }
            $body = 'claim worker builder round 1 commit none type claude-code-pc-builder token '
            [pscustomobject]@{
                Stopped  = $stopped
                OldOwner = Test-SfPcWorkerFolderOwner -Folder $f -StartRecordId 4001 -Claim @{ body = $body + $o }
                NewOwner = Test-SfPcWorkerFolderOwner -Folder $f -StartRecordId 5001 -Claim @{ body = $body + $n }
                State    = Get-SfPcWorkerNoRecordState -Folder $f
            }
        }
        $read.Stopped | Should -Be ($After -lt 8)
        [System.IO.File]::Exists((Join-Path $folder "claim-$new")) | Should -BeTrue
        $read.NewOwner | Should -BeTrue
        # While the folder counts for the earlier worker, it says that a process began.
        if ($read.OldOwner) { $read.State | Should -BeExactly 'began' }
        # The two proofs of the earlier worker go first, then the wrapper.
        $read.State | Should -BeExactly $(if ($After -ge 3) { 'not-started' } else { 'began' })
        $read.OldOwner | Should -Be ($After -lt 2)
        # SF-PC-OWN-END-DENIALS-1: start-record.json says whose log it was, so it goes last.
        [System.IO.File]::Exists((Join-Path $folder 'start-record.json')) | Should -Be ($After -lt 8)
        # The log goes just before it: the names are then in the new folder.
        [System.IO.File]::Exists((Join-Path $folder 'worker.log')) | Should -Be ($After -lt 7)
    }
}

Describe 'the denied commands of a worker that ended (SF-PC-OWN-END-DENIALS-1)' {
    # The worker posted its own end record, so the plan of the command does not
    # hold it any more. Its folder stays on the PC, with worker.log.
    BeforeAll {
        $script:deniedWords = 'Claude Code denied 1 tool call: Bash "gh api repos/contoso/target/issues/7".'
        $script:deniedLine = "Issue 7, builder, round 1: $script:deniedWords"
        $script:linkLine = 'Issue 7, builder, round 1: Not known: a folder in the path of the worker folder is a link. Set SF_PC_WORKER_ROOT to the full path with no link. If the worker folder {0} itself is the link, remove that link. '
        function Get-SfTestFolderName { param([string]$Folder) '{0}/{1}' -f [System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($Folder)), [System.IO.Path]::GetFileName($Folder) }
        function New-SfTestLog {
            <# worker.log: the JSON result of Claude Code, with one denial for each command. #>
            param([string[]]$Command = @('gh api repos/contoso/target/issues/7'), [string]$Tool = 'Bash')
            $list = @($Command | Where-Object { $_ } | ForEach-Object { [ordered]@{ tool_name = $Tool; tool_use_id = 'toolu_01'; tool_input = [ordered]@{ command = $_ } } })
            [ordered]@{ type = 'result'; subtype = 'success'; is_error = $false; result = 'Done.'; permission_denials = $list } | ConvertTo-Json -Depth 10 -Compress
        }
        function Get-SfTestDenialFolder {
            param([long]$Job = 7, [string]$WorkType = $script:pcBuilder, [string]$Repository = $script:repo)
            InModuleScope SoftwareFactory -Parameters @{ r = $env:SF_PC_WORKER_ROOT; n = $Repository; j = $Job; t = $WorkType } {
                param($r, $n, $j, $t)
                Get-SfPcWorkerFolder -Root $r -Repository $n -Job $j -Worker @{ workType = $t; kind = 'builder'; round = 1; startCommit = $null }
            }
        }
        function New-SfTestWorkerFolder {
            <# The folder that a start leaves, written with the factory's own writer: the names, worker.json, worker.log and exit.json. #>
            param([long]$Job = 7, [string]$WorkType = $script:pcBuilder, [string]$Repository = $script:repo, [long]$StartRecord = 5001, [AllowNull()][object]$Log = (New-SfTestLog), [int]$ProcessId = 4242)
            $folder = Get-SfTestDenialFolder -Job $Job -WorkType $WorkType -Repository $Repository
            $null = [System.IO.Directory]::CreateDirectory($folder)
            InModuleScope SoftwareFactory -Parameters @{ f = $folder; n = $Repository; j = $Job; t = $WorkType; s = $StartRecord } {
                param($f, $n, $j, $t, $s)
                Write-SfPcWorkerFolderFile -Folder $f -Repository $n -Job $j -Worker @{ workType = $t; kind = 'builder'; round = 1; startCommit = $null; id = $s }
            }
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), (@{ id = $ProcessId; startTicks = 638000000000000000; tool = 'claude-code' } | ConvertTo-Json))
            [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), '{ "exitCode": 0 }')
            if ($null -ne $Log) { [System.IO.File]::WriteAllText((Join-Path $folder 'worker.log'), [string]$Log) }
            $folder
        }
        function Get-SfTestDenialLines { param($Run) @($Run.Report | Where-Object { $_ -match 'Claude Code|worker log|worker folder' }) }
        $script:cutLine = 'Not known: the command had no time to look at every worker folder. Each run takes the folders in a new random order.'
        function Use-SfTestSeed {
            <# The random order of the module, with a fixed seed: each order is new, and each run of the test has the same ones. #>
            param([int]$Seed)
            $script:seeded = [System.Random]::new($Seed)
            Mock -ModuleName SoftwareFactory Get-Random { $script:seeded.Next() }
        }
        function New-SfTestLink {
            <# A symbolic link; on Windows a junction for a folder, which needs no right. #>
            param([string]$Path, [string]$Target)
            $type = if ([System.IO.Path]::DirectorySeparatorChar -eq '\' -and [System.IO.Directory]::Exists($Target)) { 'Junction' } else { 'SymbolicLink' }
            $null = New-Item -ItemType $type -Path $Path -Target $Target -ErrorAction Stop
        }
    }
    BeforeEach {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        # The processes of the PC, by id: none runs, unless a test says so.
        # Most tests here read only the lines of the denials. The tests of both steps set this to false.
        $script:noCleanup = $true
        Mock -ModuleName SoftwareFactory Invoke-SfPcFolderCleanup -ParameterFilter { $script:noCleanup } { }
        $script:alive = @{}
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess {
            $state = $script:alive[[int]$Id]
            if ($state -ceq 'throw') { throw 'The process cannot be read.' }
            $state -ceq 'running'
        }
    }

    It 'a worker that posted its own end record: the next run names the denied tool and command, one time, and writes nothing on GitHub' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-30)
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result failed) -App $null -At $script:start.AddMinutes(-20)
        $null = New-SfTestWorkerFolder -StartRecord $record.id
        $r = Invoke-SfTestRun
        Get-SfTestDenialLines $r | Should -Be @($script:deniedLine)
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        $script:h.scriptRuns.Count | Should -Be 0
        $script:h.comments['7'].Count | Should -Be 3
        Should -Invoke -ModuleName SoftwareFactory Add-SfCoordinatorComment -Times 0 -Exactly
        $r.Ended | Should -Be 0
    }

    It 'reads no comments and no issue for it, wherever the job ticket is now: <Name>' -ForEach @(
        @{ Name = 'another state'; State = 'open'; Labels = @('factory:ready-to-merge') }
        @{ Name = 'closed'; State = 'closed'; Labels = @('factory:building') }
    ) {
        $script:h.issues['7'].labels = $Labels
        $script:h.issues['7'].state = $State
        $null = New-SfTestWorkerFolder
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorComments -Times 0 -Exactly
        Should -Invoke -ModuleName SoftwareFactory Read-SfCoordinatorIssue -Times 0 -Exactly
    }

    It 'names the denials while the factory is paused' {
        $script:h.pause = 'on'
        $null = New-SfTestWorkerFolder
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
    }

    It 'a run that stops before its report leaves no mark: the next run names the denials' {
        $null = New-SfTestWorkerFolder
        $record = Add-SfTestStartRecord -Hub $script:h -Issue 7
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result failed) -App $null -At $script:start.AddMinutes(-20)
        Add-SfTestIssue -Hub $script:h -Number 8
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 8
        # The run ends in the start of the other job, after it read the log.
        $script:stopRun = $true
        Mock -ModuleName SoftwareFactory Get-SfPcWorkerPathProblem { if ($script:stopRun) { throw 'The run stopped.' } }
        { Invoke-SfPcWorkerRun -Repository $script:repo } | Should -Throw 'The run stopped.'
        @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter '*.denials-*').Count | Should -Be 0
        $script:stopRun = $false
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        $null = $record
    }

    It 'two runs at once: one of them names the denials' {
        $null = New-SfTestWorkerFolder
        Add-SfTestIssue -Hub $script:h -Number 8
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 8
        # The other run does all of its work while this one waits after its claim.
        $script:other = $null
        $script:h.onWait = { $script:other = Invoke-SfPcWorkerRun -Repository $script:repo }
        $mine = Invoke-SfPcWorkerRun -Repository $script:repo
        $script:other | Should -Not -BeNullOrEmpty
        Get-SfTestDenialLines $script:other | Should -Be @($script:deniedLine)
        Get-SfTestDenialLines $mine | Should -BeNullOrEmpty
        @($mine.Report | Where-Object { -not $_ }).Count | Should -Be 0
    }

    It 'a mark that cannot be written does not hide the line' {
        $folder = New-SfTestWorkerFolder
        # A folder with the name of the mark: no file can have that name.
        $null = [System.IO.Directory]::CreateDirectory("$folder.5001.denials-shown")
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
    }

    It 'a worker that denied nothing says so, one time' {
        $null = New-SfTestWorkerFolder -Log (New-SfTestLog -Command @())
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @('Issue 7, builder, round 1: Claude Code denied no tool call.')
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a log that says nothing is Not known, one time, never "no denials": <Name>' -ForEach @(
        @{ Name = 'missing'; Log = $null; Why = 'The worker folder has no worker.log.' }
        @{ Name = 'not the JSON result'; Log = 'Killed'; Why = 'worker.log does not hold the JSON result of Claude Code.' }
        @{ Name = 'too large'; Log = ' ' * 101; Why = 'worker.log is larger than the read limit of *' }
    ) {
        if ($Name -ceq 'too large') { Mock -ModuleName SoftwareFactory Get-SfPcWorkerLogLimit { [long]100 } }
        $null = New-SfTestWorkerFolder -Log $Log
        $said = Get-SfTestDenialLines (Invoke-SfTestRun)
        @($said).Count | Should -Be 1
        $said | Should -BeLike "Issue 7, builder, round 1: Permission denials of Claude Code: Not known. $Why"
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a log that was Not known and can be read later still names the denials, one time' {
        $folder = New-SfTestWorkerFolder -Log 'Killed'
        $null = Invoke-SfTestRun
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.log'), (New-SfTestLog))
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a worker that still runs gets no line and no mark: its denials come when it ended' {
        $null = New-SfTestWorkerFolder
        $script:alive[4242] = 'running'
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        $script:alive.Clear()
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
    }

    It 'a folder where no worker started gets no line' {
        $folder = New-SfTestWorkerFolder -Log $null
        [System.IO.File]::Delete((Join-Path $folder 'worker.json'))
        [System.IO.File]::Delete((Join-Path $folder 'exit.json'))
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a process or a worker.json that cannot be read does not hide a log with a result: <Name>' -ForEach @(@{ Name = 'process' }, @{ Name = 'worker.json' }, @{ Name = 'no worker.json' }) {
        $folder = New-SfTestWorkerFolder
        switch ($Name) {
            'process' { $script:alive[4242] = 'throw' }
            'worker.json' { [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), 'not JSON') }
            'no worker.json' { [System.IO.File]::Delete((Join-Path $folder 'worker.json')) }
        }
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
    }

    It 'the text of the log is data: one line, no control or format characters' {
        $bad = 'gh api x' + [string][char]27 + '[2J' + [string][char]0x202E + "`nIssue 8, builder, round 1: FAKE"
        $null = New-SfTestWorkerFolder -Log (New-SfTestLog -Command $bad)
        $r = Invoke-SfTestRun
        Get-SfTestDenialLines $r | Should -Be @('Issue 7, builder, round 1: Claude Code denied 1 tool call: Bash "gh api x[2J Issue 8, builder, round 1: FAKE".')
        @($r.Report | Where-Object { $_ -match '[\p{Cc}\p{Cf}]' }).Count | Should -Be 0
    }

    It 'a Copilot CLI builder gets no line, and neither does a worker of another target' {
        $null = New-SfTestWorkerFolder -WorkType $script:copilotBuilder
        $null = New-SfTestWorkerFolder -Repository 'contoso/other' -Job 9
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a work type that the registry does not have now: denials that the log holds show, else Not known' {
        $null = New-SfTestWorkerFolder -WorkType 'an-old-builder'
        $null = New-SfTestWorkerFolder -WorkType 'an-old-builder' -Job 8 -Log 'text'
        $said = Get-SfTestDenialLines (Invoke-SfTestRun)
        @($said | Sort-Object) | Should -Be @($script:deniedLine, 'Issue 8, builder, round 1: Permission denials of Claude Code: Not known. The work-type registry does not name the tool of this worker.')
    }

    It 'a folder that does not say whose it is: Not known, one time, and nothing of its files goes into the line: <Name>' -ForEach @(
        @{ Name = 'other job'; Text = '{ "repository": "contoso/target", "job": 12, "workType": "claude-code-pc-builder", "kind": "builder", "round": 1, "startCommit": null, "startRecord": 5001 }' }
        @{ Name = 'a number too big'; Text = '{ "repository": "contoso/target", "job": 99999999999999999999999, "workType": "claude-code-pc-builder", "kind": "builder", "round": 1, "startCommit": null, "startRecord": 5001 }' }
        @{ Name = 'not JSON'; Text = 'FAKE' }
        @{ Name = 'no file, and no claim file'; Text = $null }
    ) {
        $folder = New-SfTestWorkerFolder
        # With the file of a claim, a names file that cannot be read is still no stopped clear.
        if ($Text) {
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker-folder.json'), $Text)
            [System.IO.File]::WriteAllText((Join-Path $folder "claim-$('o' * 32)"), 'x')
        }
        else { [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json')) }
        $said = Get-SfTestDenialLines (Invoke-SfTestRun)
        @($said).Count | Should -Be 1
        $said | Should -Match '^The worker folder [0-9a-f]{12}/builder-1-[0-9a-f]{8}: Permission denials of Claude Code: Not known\. The command could not read whose worker it was\.$'
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a folder whose names have an empty work type hides no line of another worker' {
        $folder = New-SfTestWorkerFolder -WorkType ''
        # The name of the folder is right for these names, so only the work type can refuse them.
        ([System.IO.File]::ReadAllText((Join-Path $folder 'worker-folder.json')) | ConvertFrom-Json).workType | Should -BeExactly ''
        $null = New-SfTestWorkerFolder -Job 8
        $said = @(Get-SfTestDenialLines (Invoke-SfTestRun) | Sort-Object)
        $said.Count | Should -Be 2
        $said[0] | Should -BeExactly $script:deniedLine.Replace('Issue 7,', 'Issue 8,')
        $said[1] | Should -Match '^The worker folder [0-9a-f]{12}/builder-1-[0-9a-f]{8}: Permission denials of Claude Code: Not known\. The command could not read whose worker it was\.$'
    }

    It 'follows no link below the worker root: <Name>' -ForEach @(@{ Name = 'worker.log' }, @{ Name = 'worker folder' }, @{ Name = 'job folder' }) {
        $folder = New-SfTestWorkerFolder
        $outside = Join-Path $script:workerRoots ('outside-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        $path = switch ($Name) { 'worker.log' { Join-Path $folder 'worker.log' } 'worker folder' { $folder } 'job folder' { [System.IO.Path]::GetDirectoryName($folder) } }
        if ($Name -ceq 'worker.log') { [System.IO.File]::Move($path, $outside) } else { [System.IO.Directory]::Move($path, $outside) }
        try { New-SfTestLink -Path $path -Target $outside }
        catch {
            # Windows can refuse a symbolic link to a file to an account that is no
            # administrator. A junction, for the two folders, needs no such right.
            if ([System.IO.Path]::DirectorySeparatorChar -eq '\' -and $Name -ceq 'worker.log') { Set-ItResult -Skipped -Because 'this account cannot make a symbolic link to a file on Windows'; return }
            throw
        }
        $before = @(Get-ChildItem -LiteralPath $script:workerRoots -Filter 'outside-*' | Get-ChildItem -Recurse -Force).Count
        $said = Get-SfTestDenialLines (Invoke-SfTestRun)
        @($said).Count | Should -Be 1
        $said | Should -Match 'Permission denials of Claude Code: Not known\. .*is a link'
        $said | Should -Not -Match 'gh api'
        # A folder that is a link is not entered: not even its names are read.
        if ($Name -cne 'worker.log') { $said | Should -Match '^The worker folder ' }
        # Nothing was written through the link, and the line shows one time.
        @(Get-ChildItem -LiteralPath $script:workerRoots -Filter 'outside-*' | Get-ChildItem -Recurse -Force).Count | Should -Be $before
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'the words that the status script gave are not shown again by a later run' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-30)
        $null = New-SfTestWorkerFolder -StartRecord $record.id
        $script:h.statusAnswer = { param($in) 'failed' }
        $script:h['statusReason'] = "The worker ended with exit code 1. $script:deniedWords"
        $said = Get-SfTestDenialLines (Invoke-SfTestRun)
        $said | Should -Be @("Issue 7, builder, round 1: the worker ended with no end record. The command wrote the end record with failed. The status script said: The worker ended with exit code 1. $script:deniedWords")
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a status that stays Not known gives the denied command one time, and its own words each time' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-30)
        $null = New-SfTestWorkerFolder -StartRecord $record.id
        $script:h.statusAnswer = { param($in) 'not-known' }
        $script:h['statusReason'] = "The script could not read exit.json in the worker folder. $script:deniedWords"
        $line = 'Issue 7, builder, round 1: Not known: the status script answered not-known. The script could not read exit.json in the worker folder.'
        @((Invoke-SfTestRun).Report) | Should -Contain "$line $script:deniedWords"
        $again = @((Invoke-SfTestRun).Report)
        $again | Should -Contain $line
        $again -join ' ' | Should -Not -Match 'gh api'
    }

    It 'a status script that does not name the denials does not hide them: <Reason>' -ForEach @(@{ Reason = '' }, @{ Reason = 'Claude Code ended.' }) {
        # The status script is a file of the target: it can be an older one.
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-30)
        $null = New-SfTestWorkerFolder -StartRecord $record.id
        $script:h.statusAnswer = { param($in) 'finished' }
        $script:h['statusReason'] = $Reason
        @((Invoke-SfTestRun).Report | Where-Object { $_ -ceq $script:deniedLine }).Count | Should -Be 1
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a new start into the same folder: the denials of the earlier worker show, also when that run stops before its report' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone'))
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:stopRun = $true
        Mock -ModuleName SoftwareFactory Get-SfPcWorkerReport -ParameterFilter { $script:stopRun } { throw 'The run stopped.' }
        Mock -ModuleName SoftwareFactory Add-SfPcDenialMark -ParameterFilter { $script:stopRun } { throw 'The run stopped.' }
        { Invoke-SfPcWorkerRun -Repository $script:repo } | Should -Throw 'The run stopped.'
        (Get-SfTestRuns -Hub $script:h -Script start).Count | Should -Be 1
        $script:stopRun = $false
        # The files of the earlier worker moved. The log is in one folder only.
        $aside = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*'))
        $aside.Count | Should -Be 1
        [System.IO.File]::Exists((Join-Path $aside[0] 'worker.log')) | Should -BeTrue
        [System.IO.File]::Exists((Join-Path $folder 'worker.log')) | Should -BeFalse
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    # The joined start: the claim file and the move aside (SF-PC-OWN-END-DENIALS-1
    # with SF-PC-WORKER-FOLDERS-1). No log is copied: it is always in one folder.
    It 'stopped at <Point> into the folder of an earlier worker: the denials show one time, and the new worker has one state' -ForEach @(
        @(foreach ($k in 1..3) { @{ Point = "step $k of a start"; Kill = $k; Moves = 99 } }) +
        @(foreach ($k in 0..7) { @{ Point = "move $($k + 1)"; Kill = 0; Moves = $k } })
    ) {
        $script:noCleanup = $false
        $script:h.realScripts = $true
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
        Mock -ModuleName SoftwareFactory Test-SfPcProcessId { $false }
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        foreach ($name in "claim-$('o' * 32)", 'run-worker.ps1') { [System.IO.File]::WriteAllText((Join-Path $folder $name), 'x') }
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 4001 }')
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone'))
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:h.killAt = $Kill
        $script:left = $Moves
        # The process of the run ends there: nothing after it works, also no mark and no report.
        $script:realMove = InModuleScope SoftwareFactory { ${function:Move-SfPcFolderEntry} }
        $script:realRemove = InModuleScope SoftwareFactory { ${function:Remove-SfPcEntry} }
        $script:step = { if ($script:hub.dead -or $script:left -le 0) { $script:hub.dead = $true; throw 'The run stopped.' }; $script:left-- }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { & $script:step; & $script:realMove -Entry $Entry -To $To }
        Mock -ModuleName SoftwareFactory Remove-SfPcEntry { & $script:step; & $script:realRemove -Path $Path -IsFolder $IsFolder }
        Mock -ModuleName SoftwareFactory Invoke-SfPcFolderCleanup -ParameterFilter { $script:hub.dead } { throw 'The run stopped.' }
        Mock -ModuleName SoftwareFactory Complete-SfPcDenialLines -ParameterFilter { $script:hub.dead } { throw 'The run stopped.' }
        { Invoke-SfPcWorkerRun -Repository $script:repo } | Should -Throw 'The run stopped.'

        # The proof of the claim is in the folder at every point after the claim file.
        @([System.IO.Directory]::GetFiles($folder, 'claim-*') | Where-Object { $_ -notlike '*claim-oooo*' }).Count | Should -Be 1
        # One log, in one folder, at each point.
        $logs = @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter 'worker.log')
        $logs.Count | Should -Be 1
        if ($Kill -eq 0) { [System.IO.File]::Exists((Join-Path $folder 'start-record.json')) | Should -BeTrue }
        $script:h.dead = $false
        $script:h.killAt = 0
        $script:left = 1000
        $reports = [System.Collections.Generic.List[string]]::new()
        foreach ($minutes in 0, 30, 1, 1) {
            $script:h.now = $script:h.now.AddMinutes($minutes)
            foreach ($line in @((Invoke-SfTestRun).Report)) { $reports.Add($line) }
        }
        $all = $reports -join "`n"
        [regex]::Matches($all, 'gh api').Count | Should -Be 1
        $reports | Should -Contain $script:deniedLine
        $all | Should -Not -Match 'Permission denials of Claude Code: Not known'
        $all | Should -Not -Match 'no folder on this PC'
        # Step 1 is the claim itself: no claim is there, so the next run starts the worker.
        # In the model a start script writes no worker.json, so that worker ends too.
        $claims = @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')
        $claims.Count | Should -Be 1
        $starts = @(Get-SfTestRuns -Hub $script:h -Script start).Count
        $starts | Should -Be $(if ($Kill -eq 1) { 1 } else { 0 })
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'end worker ') | Should -Be @('end worker builder round 1 commit none result failed')
    }

    It 'a worker that ran and has no worker-folder.json any more, with its own end record: Not known, one time (<Name>)' -ForEach @(
        @{ Name = 'nothing else of the folder'; Earlier = $false }
        @{ Name = 'a mark and a copy of an earlier worker of the folder'; Earlier = $true }
    ) {
        # The claim file of a worker stays in its folder. So it proves no stopped clear.
        $folder = New-SfTestWorkerFolder
        if ($Earlier) {
            [System.IO.File]::WriteAllText("$folder.4001.denials-shown", '')
            $null = [System.IO.Directory]::CreateDirectory("$folder-old-0000000a")
            [System.IO.File]::WriteAllText("$folder-old-0000000a/worker-folder.json", [System.IO.File]::ReadAllText((Join-Path $folder 'worker-folder.json')).Replace('5001', '4001'))
            [System.IO.File]::WriteAllText("$folder-old-0000000a/worker.log", (New-SfTestLog))
        }
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        [System.IO.File]::WriteAllText((Join-Path $folder "claim-$('t' * 32)"), 'x')
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 5001 }')
        $said = Get-SfTestDenialLines (Invoke-SfTestRun)
        $said.Count | Should -Be 1
        $said | Should -Match '^The worker folder [0-9a-f]{12}/builder-1-[0-9a-f]{8}: Permission denials of Claude Code: Not known\. The command could not read whose worker it was\.$'
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a worker that ran and has no worker-folder.json any more, with the end record of the command: its line names the denials, one time (<Name>)' -ForEach @(
        @{ Name = 'start-record.json is there'; HasId = $true }
        @{ Name = 'start-record.json is gone too'; HasId = $false }
    ) {
        $script:h.realScripts = $true
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $folder = New-SfTestWorkerFolder -StartRecord $record.id
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        $token = (@(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')[0] -split ' ')[-1]
        [System.IO.File]::WriteAllText((Join-Path $folder "claim-$token"), 'x')
        if ($HasId) { [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), "{ ""job"": 7, ""startRecord"": $($record.id) }") }
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @("Issue 7, builder, round 1: the worker ended with no end record. The command wrote the end record with failed. The status script said: $script:deniedWords")
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        # Only a folder that does not say whose it is gets the mark of its problem line.
        [System.IO.File]::Exists("$folder.0.denials-not-known") | Should -Be (-not $HasId)
    }

    It 'the log of an earlier worker with no names, in the first line of the new worker: <Name>' -ForEach @(
        @{ Name = 'the names are in a folder beside it, so its words go out of that line'; Kept = $true }
        @{ Name = 'nothing says whose it is, so its words stay in that line'; Kept = $false }
    ) {
        # A move aside stopped after it moved the names. The next run comes after the grace time,
        # so the line of the new worker and the walk of the folders are in one report.
        $script:h.realScripts = $true
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        if ($Kept) {
            $null = [System.IO.Directory]::CreateDirectory("$folder-old-0000000a")
            [System.IO.File]::Copy((Join-Path $folder 'worker-folder.json'), "$folder-old-0000000a/worker-folder.json")
        }
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        $token = (@(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')[0] -split ' ')[-1]
        [System.IO.File]::WriteAllText((Join-Path $folder "claim-$token"), 'x')
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 4001 }')
        $said = @(Get-SfTestDenialLines (Invoke-SfTestRun))
        $said.Count | Should -Be 1
        if ($Kept) { $said[0] | Should -BeExactly $script:deniedLine }
        else { $said[0] | Should -Match '^Issue 7, builder, round 1: the worker .*The status script said: Claude Code denied 1 tool call: Bash "gh api ' }
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a log with no names in the line of a later worker, after the mark <Mark>: the words <What>' -ForEach @(
        @{ Mark = 'denials-not-known'; What = 'stay, so a denial that can be read now is not lost'; Stays = $true }
        @{ Mark = 'denials-shown'; What = 'go out, because a report showed them'; Stays = $false }
    ) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 4001 }')
        [System.IO.File]::WriteAllText("$folder.4001.$Mark", '')
        $said = InModuleScope SoftwareFactory -Parameters @{ f = $folder; w = $script:deniedLine } {
            param($f, $w)
            $lines = [System.Collections.Generic.List[string]]@($w)
            $pending = @(Get-SfPcStatusDenials -Root $env:SF_PC_WORKER_ROOT -Lines $lines -Workers @([pscustomobject]@{ Head = 'Issue 7, builder, round 1'; Folder = $f; StartRecordId = 5001 }) -Until ([DateTimeOffset]::MaxValue) -State @{ Unread = @() })
            Complete-SfPcDenialLines -Root $env:SF_PC_WORKER_ROOT -Lines $lines -Pending $pending
        }
        ($said -join ' ').Contains($script:deniedWords) | Should -Be $Stays
        [System.IO.File]::Exists("$folder.4001.denials-shown") | Should -BeTrue
        [System.IO.File]::Exists("$folder.5001.denials-shown") | Should -BeFalse
    }

    It 'exit.json alone proves that a worker ended: with no log and no worker.json, the report says Not known, one time' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001 -Log $null
        [System.IO.File]::Delete((Join-Path $folder 'worker.json'))
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be 'Issue 7, builder, round 1: Permission denials of Claude Code: Not known. The worker folder has no worker.log.'
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        # With no exit.json too, no worker began there: no line.
        [System.IO.File]::Delete((Join-Path $folder 'exit.json'))
        foreach ($mark in [System.IO.Directory]::GetFiles([System.IO.Path]::GetDirectoryName($folder), '*.denials-*')) { [System.IO.File]::Delete($mark) }
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a worker folder that became a link after the walk: the read does not go through it' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        $read = { param($f) Read-SfPcOwnDenials -Folder $f }
        (InModuleScope SoftwareFactory -Parameters @{ f = $folder } $read).Known | Should -BeTrue
        $real = Join-Path $TestDrive ('kept-' + [guid]::NewGuid().ToString('n'))
        [System.IO.Directory]::Move($folder, $real)
        New-SfTestLink -Path $folder -Target $real
        $said = InModuleScope SoftwareFactory -Parameters @{ f = $folder } $read
        $said.Known | Should -BeFalse
        @($said.Denials).Count | Should -Be 0
        $said.Why | Should -BeExactly 'The worker folder is a link, or the command cannot read it.'
    }

    It 'a file that is a link is not opened, also on a system where PowerShell gives no UnixStat' {
        # Windows gives no UnixStat. On Linux it hides the check of the link.
        $file = Join-Path $TestDrive ('log-' + [guid]::NewGuid().ToString('n'))
        [System.IO.File]::WriteAllText($file, 'x')
        New-SfTestLink -Path "$file.link" -Target $file
        Mock -ModuleName SoftwareFactory Get-Item { [System.IO.FileInfo]::new($LiteralPath) }
        InModuleScope SoftwareFactory -Parameters @{ f = $file } { param($f) @((Get-SfPcOwnFileState -Path $f), (Get-SfPcOwnFileState -Path "$f.link")) } | Should -Be @('plain', 'other')
        Should -Invoke -ModuleName SoftwareFactory Get-Item -Times 1
    }

    It 'whose log it is when the names are in a folder beside it: <Name>' -ForEach @(
        @{ Name = 'the names of the same start record'; Id = 4001; Where = 'copy'; Found = $true }
        @{ Name = 'the names of another start record'; Id = 5001; Where = 'copy'; Found = $false }
        @{ Name = 'the names behind a link'; Id = 4001; Where = 'link'; Found = $false }
        @{ Name = 'the names of another worker name'; Id = 4001; Where = 'other'; Found = $false }
        @{ Name = 'a names file that is there and cannot be read'; Id = 4001; Where = 'broken'; Found = $false }
        @{ Name = 'no start-record.json'; Id = 0; Where = 'copy'; Found = $false }
    ) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        $beside = if ($Where -ceq 'other') { (Join-Path ([System.IO.Path]::GetDirectoryName($folder)) 'builder-2-0123abcd-old-0000000a') } else { "$folder-old-0000000a" }
        $real = if ($Where -ceq 'link') { Join-Path $TestDrive ('kept-' + [guid]::NewGuid().ToString('n')) } else { $beside }
        $null = [System.IO.Directory]::CreateDirectory($real)
        [System.IO.File]::Move((Join-Path $folder 'worker-folder.json'), (Join-Path $real 'worker-folder.json'))
        if ($Where -ceq 'link') { New-SfTestLink -Path $beside -Target $real }
        if ($Where -ceq 'broken') { [System.IO.File]::WriteAllText((Join-Path $folder 'worker-folder.json'), '{') }
        if ($Id) { [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), "{ ""job"": 7, ""startRecord"": $Id }") }
        $names = InModuleScope SoftwareFactory -Parameters @{ f = $folder } { param($f) Read-SfPcLogNames -Root $env:SF_PC_WORKER_ROOT -Folder $f }
        [bool]$names | Should -Be $Found
        if ($Found) { $names['startRecord'] | Should -Be 4001 }
    }

    It 'a closed job of long ago: the first run names the denials and keeps the log, and the next run deletes the folder' {
        $script:noCleanup = $false
        Mock -ModuleName SoftwareFactory Test-SfPcProcessId { $false }
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result failed) -App $null -At $script:h.now
        $folder = New-SfTestWorkerFolder -StartRecord $record.id
        $script:h.issues['7'].state = 'closed'
        $script:h.issues['7'].closed_at = $script:h.now.ToString('yyyy-MM-ddTHH:mm:ssZ')
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorOpenIssues { , @() }
        $script:h.now = $script:h.now.AddDays(20)
        [System.IO.File]::SetLastWriteTimeUtc((Join-Path $folder 'worker-folder.json'), $script:h.now.AddDays(-20).UtcDateTime)
        $first = @((Invoke-SfTestRun).Report)
        $first | Should -Contain $script:deniedLine
        @($first | Where-Object { $_ -match 'The log of the worker stays\. No earlier report' }).Count | Should -Be 1
        [System.IO.File]::Exists((Join-Path $folder 'worker.log')) | Should -BeTrue
        $second = @((Invoke-SfTestRun).Report)
        $second | Should -Contain 'Issue 7, builder, round 1: The job ticket is closed. The command deleted the worker folder.'
        $second -join ' ' | Should -Not -Match 'Claude Code'
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'a log that does not move stops the start, and no other line names the denials' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 4001 }')
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:realMove = InModuleScope SoftwareFactory { ${function:Move-SfPcFolderEntry} }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { if ($Entry.Name -ceq 'worker.log') { throw [System.IO.IOException]::new('The file is in use.') }; & $script:realMove -Entry $Entry -To $To }
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 0
        @($r.Report) | Should -Contain 'Issue 7, builder, round 1: Not known: the command could not make the worker folder. It wrote no end record. A later run reads the worker.'
        # The run read the log before the start, so its report has the line, and only this one.
        @($r.Report | Where-Object { $_ -ceq $script:deniedLine }).Count | Should -Be 1
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'the mark of a folder with no names goes with its files, so it hides no later worker of the folder' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        (Get-SfTestDenialLines (Invoke-SfTestRun)).Count | Should -Be 1
        [System.IO.File]::Exists("$folder.0.denials-not-known") | Should -BeTrue
        $null = Add-SfTestStartRecord -Hub $script:h
        # The files of the earlier worker get no second line at their new place.
        $r = Invoke-SfTestRun
        $r.Started | Should -Be 1
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        [System.IO.File]::Exists("$folder.0.denials-not-known") | Should -BeFalse
        $aside = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*'))
        [System.IO.File]::Exists("$($aside[0]).0.denials-not-known") | Should -BeTrue
        # The next worker loses its files too: it gets its own line.
        $null = New-SfTestWorkerFolder -StartRecord 5001
        foreach ($name in 'worker-folder.json', 'start-record.json') { [System.IO.File]::Delete((Join-Path $folder $name)) }
        $said = @(Get-SfTestDenialLines (Invoke-SfTestRun))
        $said.Count | Should -Be 1
        $said[0] | Should -Match 'could not read whose worker it was'
    }

    It 'the worker root is named in another way: <Name>. A folder beside the log still gives its names' -ForEach @(
        @{ Name = 'two separators' }, @{ Name = 'a separator at the end' }, @{ Name = 'a step up' }, @{ Name = 'forward slashes' }
    ) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 4001 }')
        $null = [System.IO.Directory]::CreateDirectory("$folder-old-0000000a")
        [System.IO.File]::Move((Join-Path $folder 'worker-folder.json'), "$folder-old-0000000a/worker-folder.json")
        $plain = $env:SF_PC_WORKER_ROOT
        $line = [string][System.IO.Path]::DirectorySeparatorChar
        $parent = [System.IO.Path]::GetDirectoryName($plain)
        $leaf = [System.IO.Path]::GetFileName($plain)
        $env:SF_PC_WORKER_ROOT = switch ($Name) {
            'two separators' { "$parent$line$line$leaf" }
            'a separator at the end' { "$plain$line" }
            'a step up' { "$plain$line..$line$leaf" }
            # On Windows this is another text. Elsewhere it is the same one.
            'forward slashes' { $plain.Replace('\', '/') }
        }
        try {
            InModuleScope SoftwareFactory { Get-SfPcWorkerRoot } | Should -BeExactly $plain
            Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be $script:deniedLine
            Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        }
        finally { $env:SF_PC_WORKER_ROOT = $plain }
    }

    It 'a start in the run that says Not known of the folder: the mark goes with the files, and never to the new worker: <Name>' -ForEach @(
        @{ Name = 'a line of the folder'; Files = @('worker-folder.json'); Log = $true }
        @{ Name = 'a folder with no log'; Files = @('worker-folder.json', 'worker.log'); Log = $false }
    ) {
        # The start record is there before the first run: that run reads the folder, then a start moves its files.
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        foreach ($file in $Files) { [System.IO.File]::Delete((Join-Path $folder $file)) }
        $null = Add-SfTestStartRecord -Hub $script:h
        $first = Invoke-SfTestRun
        $first.Started | Should -Be 1
        @(Get-SfTestDenialLines $first | Where-Object { $_ -match 'whose worker' }).Count | Should -Be 1
        $aside = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*'))
        $aside.Count | Should -Be 1
        [System.IO.File]::Exists("$folder.0.denials-not-known") | Should -BeFalse
        [System.IO.File]::Exists("$($aside[0]).0.denials-not-known") | Should -BeTrue
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
        # The new worker loses its files too: its log waits for its own line.
        $null = New-SfTestWorkerFolder -StartRecord 5001
        foreach ($name in 'worker-folder.json', 'start-record.json') { [System.IO.File]::Delete((Join-Path $folder $name)) }
        $waits = { InModuleScope SoftwareFactory -Parameters @{ f = $folder; g = ($script:registryText | ConvertFrom-Json -AsHashtable) } { param($f, $g) Test-SfPcDenialsWait -Root $env:SF_PC_WORKER_ROOT -Folder $f -Registry $g } }
        & $waits | Should -BeTrue
        $third = @(Get-SfTestDenialLines (Invoke-SfTestRun))
        $third.Count | Should -Be 1
        $third[0] | Should -Match 'whose worker'
        & $waits | Should -BeFalse
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a start in that run, then the clean-up: each log goes only after its own line, and all folders and marks end deleted' {
        $script:noCleanup = $false
        Mock -ModuleName SoftwareFactory Test-SfPcProcessId { $false }
        $one = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result failed) -App $null -At $script:h.now
        $folder = New-SfTestWorkerFolder -StartRecord $one.id
        # The file of its claim names the worker for the clean-up. The two files that say whose log it is are gone.
        [System.IO.File]::Move((Join-Path $folder 'worker-folder.json'), (Join-Path $folder "claim-$('o' * 32)"))
        $two = Add-SfTestStartRecord -Hub $script:h
        $first = Invoke-SfTestRun
        $first.Started | Should -Be 1
        @(Get-SfTestDenialLines $first | Where-Object { $_ -match 'whose worker' }).Count | Should -Be 1
        $aside = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*'))[0]
        $null = New-SfTestWorkerFolder -StartRecord $two.id
        foreach ($name in 'worker-folder.json', 'start-record.json') { [System.IO.File]::Delete((Join-Path $folder $name)) }
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestEndBody -Result failed) -App $null -At $script:h.now
        $script:h.issues['7'].state = 'closed'
        $script:h.issues['7'].closed_at = $script:h.now.ToString('yyyy-MM-ddTHH:mm:ssZ')
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorOpenIssues { , @() }
        foreach ($file in [System.IO.Directory]::GetFiles($env:SF_PC_WORKER_ROOT, 'claim-*', [System.IO.SearchOption]::AllDirectories)) { [System.IO.File]::SetLastWriteTimeUtc($file, $script:h.now.UtcDateTime) }
        $script:h.now = $script:h.now.AddDays(20)

        $third = @((Invoke-SfTestRun).Report)
        @($third | Where-Object { $_ -match 'whose worker' }).Count | Should -Be 1
        @($third | Where-Object { $_ -match 'The log of the worker stays\. No earlier report' }).Count | Should -Be 1
        [System.IO.Directory]::Exists($aside) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $folder 'worker.log')) | Should -BeTrue
        $fourth = @((Invoke-SfTestRun).Report)
        $fourth -join ' ' | Should -Not -Match 'Claude Code'
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'a start in that run whose move stops: the mark is on the folder that has the log, after <After> moves' -ForEach @(@{ After = 0 }, @{ After = 1 }, @{ After = 2 }, @{ After = 3 }) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:left = $After
        $script:realMove = InModuleScope SoftwareFactory { ${function:Move-SfPcFolderEntry} }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { if ($script:left -le 0) { throw 'The move stopped.' }; $script:left--; & $script:realMove -Entry $Entry -To $To }
        @(Get-SfTestDenialLines (Invoke-SfTestRun) | Where-Object { $_ -match 'whose worker' }).Count | Should -Be 1
        $log = @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter 'worker.log')
        $log.Count | Should -Be 1
        @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter '*.0.denials-not-known' | ForEach-Object { $_.FullName }) | Should -Be @("$($log[0].DirectoryName).0.denials-not-known")
        foreach ($run in 1..2) { Get-SfTestDenialLines (Invoke-SfTestRun) | Where-Object { $_ -match 'whose worker' } | Should -BeNullOrEmpty }
    }

    It 'a run that stops between the move and the marks: a later run says the line again, and marks the folder with the log' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:stops = $true
        Mock -ModuleName SoftwareFactory Complete-SfPcDenialLines -ParameterFilter { $script:stops } { throw 'The run stopped.' }
        { Invoke-SfPcWorkerRun -Repository $script:repo } | Should -Throw 'The run stopped.'
        @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter '*.denials-*').Count | Should -Be 0
        $script:stops = $false
        @(Get-SfTestDenialLines (Invoke-SfTestRun) | Where-Object { $_ -match 'whose worker' }).Count | Should -Be 1
        [System.IO.File]::Exists("$folder.0.denials-not-known") | Should -BeFalse
        Get-SfTestDenialLines (Invoke-SfTestRun) | Where-Object { $_ -match 'whose worker' } | Should -BeNullOrEmpty
    }

    It 'a line of a status script for a folder with no id: the mark of the folder goes to <Name>' -ForEach @(
        @{ Name = 'the folder, when nothing moved'; Move = $false }, @{ Name = 'the folder that has the log now'; Move = $true }
    ) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        $said = InModuleScope SoftwareFactory -Parameters @{ f = $folder; m = $Move; w = $script:deniedLine } {
            param($f, $m, $w)
            $lines = [System.Collections.Generic.List[string]]@($w)
            $pending = @(Get-SfPcStatusDenials -Root $env:SF_PC_WORKER_ROOT -Lines $lines -Workers @([pscustomobject]@{ Head = 'Issue 7, builder, round 1'; Folder = $f; StartRecordId = 4001 }) -Until ([DateTimeOffset]::MaxValue) -State @{ Unread = @() })
            if ($m) { [System.IO.Directory]::Move($f, "$f-old-0000000a"); $null = [System.IO.Directory]::CreateDirectory($f); [System.IO.File]::WriteAllText((Join-Path $f 'worker.log'), 'new') }
            Complete-SfPcDenialLines -Root $env:SF_PC_WORKER_ROOT -Lines $lines -Pending $pending
        }
        $said | Should -Be $script:deniedLine
        [System.IO.File]::Exists("$folder.0.denials-not-known") | Should -Be (-not $Move)
        [System.IO.File]::Exists("$folder-old-0000000a.0.denials-not-known") | Should -Be $Move
        [System.IO.File]::Exists("$folder.4001.denials-shown") | Should -BeTrue
    }

    It 'another run marks the folder first: <Name>' -ForEach @(
        @{ Name = 'the problem line goes out of this report'; Status = $false }
        @{ Name = 'a line of a status script stays, because it has denials that the other run did not show'; Status = $true }
    ) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        $said = @(InModuleScope SoftwareFactory -Parameters @{ f = $folder; n = $script:repo; t = $Status; w = $script:deniedLine; g = ($script:registryText | ConvertFrom-Json -AsHashtable) } {
                param($f, $n, $t, $w, $g)
                $lines = [System.Collections.Generic.List[string]]::new()
                if ($t) { $lines.Add($w) }
                $workers = @(if ($t) { [pscustomobject]@{ Head = 'Issue 7, builder, round 1'; Folder = $f; StartRecordId = 4001 } })
                $pending = @(Add-SfPcDenialLines -Root $env:SF_PC_WORKER_ROOT -Repository $n -Registry $g -Lines $lines -Workers $workers -Began (Get-SfCoordinatorClock))
                $lines.Count
                [System.IO.File]::WriteAllText("$f.0.denials-not-known", '')
                Complete-SfPcDenialLines -Root $env:SF_PC_WORKER_ROOT -Lines $lines -Pending $pending
            })
        $said | Should -Be @(if ($Status) { 1, $script:deniedLine } else { 1 })
    }

    It 'the mark of a folder whose log is gone, or that is no link now, is not written: <Name>' -ForEach @(@{ Name = 'gone' }, @{ Name = 'link' }, @{ Name = 'link, then an empty folder' }, @{ Name = 'locked' }) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        if ($Name -clike 'link*') {
            [System.IO.Directory]::Delete($folder, $true)
            $real = Join-Path $TestDrive ('kept-' + [guid]::NewGuid().ToString('n'))
            $null = [System.IO.Directory]::CreateDirectory($real)
            New-SfTestLink -Path $folder -Target $real
        }
        else { [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json')) }
        # Another run changes the folder while this run works.
        $script:noCleanup = $false
        Mock -ModuleName SoftwareFactory Invoke-SfPcFolderCleanup {
            if ($script:how -ceq 'locked') { return }
            if ($script:how -clike 'link*') { [System.IO.Directory]::Delete($script:at); $null = [System.IO.Directory]::CreateDirectory($script:at) }
            if ($script:how -clike '*empty folder') { return }
            [System.IO.File]::WriteAllText((Join-Path $script:at 'worker.log'), 'the log of a new worker')
            [System.IO.File]::WriteAllText((Join-Path $script:at 'exit.json'), '{ "exitCode": 7 }')
        }
        $script:how = $Name
        $script:at = $folder
        if ($Name -ceq 'locked') { Mock -ModuleName SoftwareFactory Invoke-SfPcWithFolderLock { throw 'Not known: another run of the command holds the worker folders.' } }
        # The line shows, and nothing hides the line of the new worker.
        @(Get-SfTestDenialLines (Invoke-SfTestRun)).Count | Should -Be 1
        @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter '*.denials-*').Count | Should -Be 0
    }

    It 'a move aside that stops keeps the mark of the folder until all has moved: after <After> moves' -ForEach @(@{ After = 0 }, @{ After = 2 }) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        $null = Invoke-SfTestRun
        $script:left = $After
        $script:realMove = InModuleScope SoftwareFactory { ${function:Move-SfPcFolderEntry} }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { if ($script:left -le 0) { throw 'The run stopped.' }; $script:left--; & $script:realMove -Entry $Entry -To $To }
        $null = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        foreach ($run in 1..2) { Get-SfTestDenialLines (Invoke-SfTestRun) | Where-Object { $_ -match 'whose worker' } | Should -BeNullOrEmpty }
        [System.IO.File]::Exists("$folder.0.denials-not-known") | Should -BeTrue
    }

    It 'an -old- folder that a stopped start left with no worker.log does not count as a folder that waits' {
        $folder = New-SfTestWorkerFolder
        $null = [System.IO.Directory]::CreateDirectory("$folder-old-0000000a")
        [System.IO.File]::Copy((Join-Path $folder 'worker-folder.json'), "$folder-old-0000000a/worker-folder.json")
        $list = @(InModuleScope SoftwareFactory -Parameters @{ r = $env:SF_PC_WORKER_ROOT; n = $script:repo; g = ($script:registryText | ConvertFrom-Json -AsHashtable) } {
                param($r, $n, $g)
                Get-SfPcDenialFolders -Root $r -Repository $n -Registry $g -Until ([DateTimeOffset]::MaxValue) -State @{}
            })
        $list.Folder | Should -Be @($folder)
    }

    It 'a start with no stop into the folder of an earlier worker: the claim file and the new names stay, and the files of the earlier worker moved' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        $record = Add-SfTestStartRecord -Hub $script:h
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
        $token = (@(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ')[0] -split ' ')[-1]
        [System.IO.File]::Exists((Join-Path $folder "claim-$token")) | Should -BeTrue
        ([System.IO.File]::ReadAllText((Join-Path $folder 'worker-folder.json')) | ConvertFrom-Json).startRecord | Should -Be $record.id
        $aside = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*'))
        $aside.Count | Should -Be 1
        @([System.IO.Directory]::GetFileSystemEntries($aside[0]) | ForEach-Object { [System.IO.Path]::GetFileName($_) } | Sort-Object) | Should -Be @('exit.json', 'worker-folder.json', 'worker.json', 'worker.log')
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a worker process that began with no worker.json: the status says Not known each time, and the denials are said when it is <Age> seconds old: <Lines>' -ForEach @(@{ Age = 60; Lines = 0 }, @{ Age = 5000; Lines = 1 }) {
        $script:h.realScripts = $true
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestPcClaim -Hub $script:h -At $script:start.AddMinutes(-30)
        $folder = Get-SfTestDenialFolder
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.log'), '')
        $wrapper = Join-Path $folder 'run-worker.ps1'
        [System.IO.File]::WriteAllText($wrapper, 'x')
        [System.IO.File]::SetLastWriteTimeUtc($wrapper, $script:h.now.UtcDateTime.AddSeconds(-$Age))
        foreach ($expected in $Lines, 0) {
            $report = @((Invoke-SfTestRun).Report)
            @($report | Where-Object { $_ -match 'began a worker process, and the folder has no worker\.json\. The worker can still run' }).Count | Should -Be 1
            @($report | Where-Object { $_ -match 'Permission denials of Claude Code: Not known' }).Count | Should -Be $expected
        }
    }

    It 'the words of a Copilot CLI builder stay in its line as they are, one time, with no mark and no second line' {
        $script:h.realScripts = $true
        Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess { $false }
        $script:h.issues['7'].labels = @('factory:building', "worker:$script:copilotBuilder", 'round:1')
        $record = Add-SfTestStartRecord -Hub $script:h -WorkType $script:copilotBuilder
        $null = Add-SfTestPcClaim -Hub $script:h -WorkType $script:copilotBuilder -At $script:start.AddMinutes(-30)
        $null = New-SfTestWorkerFolder -WorkType $script:copilotBuilder -StartRecord $record.id
        $first = @((Invoke-SfTestRun).Report | Where-Object { $_ -match 'Permission denials' })
        $first | Should -Be @('Issue 7, builder, round 1: the worker ended with no end record. The command wrote the end record with failed. The status script said: Permission denials of Copilot CLI: Not known. The factory cannot read denied tool calls from the output of Copilot CLI.')
        @((Invoke-SfTestRun).Report -match 'Permission denials').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter '*.denials-*').Count | Should -Be 0
    }

    It 'a start into the folder of an earlier Copilot CLI builder moves its files aside, with no mark' {
        $script:h.issues['7'].labels = @('factory:building', "worker:$script:copilotBuilder", 'round:1')
        $folder = New-SfTestWorkerFolder -WorkType $script:copilotBuilder -StartRecord 4001
        $null = Add-SfTestStartRecord -Hub $script:h -WorkType $script:copilotBuilder
        (Invoke-SfTestRun).Started | Should -Be 1
        @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*')).Count | Should -Be 1
        @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter '*.denials-*').Count | Should -Be 0
    }

    It 'the mark of an earlier worker does not hide the denials of the next worker in the same folder' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        $null = Invoke-SfTestRun
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Invoke-SfTestRun
        # The files of the earlier worker are in a folder beside it.
        @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*')).Count | Should -Be 1
        $null = New-SfTestWorkerFolder -StartRecord $record.id -Log (New-SfTestLog -Command 'git push')
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @('Issue 7, builder, round 1: Claude Code denied 1 tool call: Bash "git push".')
    }

    It 'stops the reads at its time limit, says how many logs stay, and a later run reads them before a log that was Not known' {
        $null = New-SfTestWorkerFolder -Job 8 -Log 'Killed'
        $null = Invoke-SfTestRun
        foreach ($job in 11..13) { $null = New-SfTestWorkerFolder -Job $job }
        $script:h.tick = [TimeSpan]::FromSeconds(6)
        $first = Get-SfTestDenialLines (Invoke-SfTestRun)
        # 10 seconds for the logs, and 6 seconds for each read of the clock: one log.
        $first.Count | Should -Be 2
        $first[1] | Should -BeExactly 'Not known: the command had no time to read each worker log. Worker folders that wait for a later run: 2.'
        $script:h.tick = [TimeSpan]::FromSeconds(1)
        (Get-SfTestDenialLines (Invoke-SfTestRun)).Count | Should -Be 2
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'reads no log after the first 510 seconds of a run' {
        $null = New-SfTestWorkerFolder
        # The reads before the walk took 520 seconds.
        Mock -ModuleName SoftwareFactory Read-SfPcWorkerLogin { $script:h.now = $script:h.now.AddSeconds(520); 'contoso-owner' }
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @('Not known: the command had no time to read each worker log. Worker folders that wait for a later run: 1.')
    }

    It 'a later run does not look again at a worker whose line it showed' {
        $folder = New-SfTestWorkerFolder
        [System.IO.File]::WriteAllText((Join-Path (New-SfTestWorkerFolder -Job 8) 'worker-folder.json'), 'FAKE')
        $list = {
            InModuleScope SoftwareFactory -Parameters @{ r = $env:SF_PC_WORKER_ROOT; n = $script:repo; g = ($script:registryText | ConvertFrom-Json -AsHashtable) } {
                param($r, $n, $g)
                Get-SfPcDenialFolders -Root $r -Repository $n -Registry $g -Until ([DateTimeOffset]::MaxValue) -State @{}
            }
        }
        @(& $list).Count | Should -Be 2
        $null = Invoke-SfTestRun
        @(& $list).Count | Should -Be 0
        [System.IO.File]::Exists("$folder.5001.denials-shown") | Should -BeTrue
    }

    It 'one report shows 20 worker folders at most, and a later run goes on' {
        $script:h.tick = [TimeSpan]::FromMilliseconds(10)
        foreach ($job in 101..123) { $null = New-SfTestWorkerFolder -Job $job }
        $first = Get-SfTestDenialLines (Invoke-SfTestRun)
        $first.Count | Should -Be 21
        $first[20] | Should -BeExactly 'Not known: one run shows the lines of 20 worker folders at most. Worker folders that wait for a later run: 3.'
        $second = Get-SfTestDenialLines (Invoke-SfTestRun)
        $second.Count | Should -Be 3
        @(@($first[0..19]) + $second | Sort-Object -Unique).Count | Should -Be 23
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    # Nothing changes between the runs of the next tests: the same folders, and
    # the same clock step. The random order has a fixed seed, so no test fails
    # by chance.
    It 'a list of folders that takes all its time does not stop the reads, and a worker is named in a later run: <Name>' -ForEach @(
        @{ Name = 'worker folders'; Form = '000000000000/builder-1-{0:x8}' }
        @{ Name = 'worker folders of the same job'; Form = '<job>/builder-1-{0:x8}' }
        @{ Name = 'job folders'; Form = '{0:x12}' }
        @{ Name = 'other names in the worker root'; Form = 'other-{0}' }
        @{ Name = 'other names in a job folder'; Form = '000000000000/other-{0}' }
    ) {
        Use-SfTestSeed 1
        $folder = New-SfTestWorkerFolder
        $Form = $Form.Replace('<job>', [System.IO.Path]::GetFileName([System.IO.Path]::GetDirectoryName($folder)))
        foreach ($n in 1..240) { $null = [System.IO.Directory]::CreateDirectory((Join-Path $env:SF_PC_WORKER_ROOT ($Form -f $n))) }
        # Three reads of the clock are over any part of 10 seconds: a run looks at 100 folders at most, of 242.
        $script:h.tick = [TimeSpan]::FromSeconds(9)
        $runs = 0
        $cuts = 0
        do {
            $report = @((Invoke-SfTestRun).Report)
            $runs++
            if ($report -ccontains $script:cutLine) { $cuts++ }
        } until ($report -ccontains $script:deniedLine -or $runs -ge 40)
        $report | Should -Contain $script:deniedLine
        $cuts | Should -BeGreaterThan 0
        @((Invoke-SfTestRun).Report) | Should -Not -Contain $script:deniedLine
    }

    It 'each run reads a log, so the number that waits goes down to none' {
        foreach ($job in 11..15) { $null = New-SfTestWorkerFolder -Job $job }
        $script:h.tick = [TimeSpan]::FromSeconds(9)
        foreach ($left in 4..1) {
            $lines = Get-SfTestDenialLines (Invoke-SfTestRun)
            $lines.Count | Should -Be 2
            $lines[0] | Should -Match 'Claude Code denied 1 tool call'
            $lines[1] | Should -BeExactly "Not known: the command had no time to read each worker log. Worker folders that wait for a later run: $left."
        }
        (Get-SfTestDenialLines (Invoke-SfTestRun)).Count | Should -Be 1
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -BeNullOrEmpty
    }

    It 'a line whose mark cannot be written does not keep its place in the 20 lines' {
        $script:h.tick = [TimeSpan]::FromMilliseconds(10)
        Use-SfTestSeed 1
        $all = @(foreach ($job in 101..123) { [pscustomobject]@{ Job = $job; Folder = New-SfTestWorkerFolder -Job $job } }) | Sort-Object Folder
        # The honest worker is the last one by path. A folder at the path of each other mark stops the write.
        $honest = "Issue $($all[-1].Job), builder, round 1: $script:deniedWords"
        foreach ($one in $all[0..21]) { $null = [System.IO.Directory]::CreateDirectory("$($one.Folder).5001.denials-shown") }
        $runs = 0
        do { $lines = Get-SfTestDenialLines (Invoke-SfTestRun); $runs++ } until ($lines -ccontains $honest -or $runs -ge 20)
        $lines | Should -Contain $honest
        $lines[20] | Should -BeExactly 'Not known: one run shows the lines of 20 worker folders at most. Worker folders that wait for a later run: 3.'
        $next = Get-SfTestDenialLines (Invoke-SfTestRun)
        $next | Should -Not -Contain $honest
        $next[20] | Should -BeLike '*wait for a later run: 2.'
    }

    It 'the logs of the workers of the plan do not take the time of the other logs' {
        $null = New-SfTestWorkerFolder
        # The list has its own time too: it reaches the end of these folders.
        foreach ($n in 1..200) { $null = [System.IO.Directory]::CreateDirectory((Join-Path $env:SF_PC_WORKER_ROOT "other-$n")) }
        $got = InModuleScope SoftwareFactory -Parameters @{ r = $env:SF_PC_WORKER_ROOT; n = $script:repo; g = ($script:registryText | ConvertFrom-Json -AsHashtable) } {
            param($r, $n, $g)
            Mock Read-SfPcOwnDenials {
                $null = Wait-SfCoordinatorSeconds -Seconds 9
                [pscustomobject]@{ Known = $true; Denials = @([pscustomobject]@{ Tool = 'Bash'; Command = 'git push' }); Why = $null }
            }
            $lines = [System.Collections.Generic.List[string]]::new()
            $workers = @(foreach ($job in 1..6) { $lines.Add("Issue ${job}, builder, round 1: Claude Code runs."); [pscustomobject]@{ Head = "Issue ${job}, builder, round 1"; Folder = (Join-Path $r "plan-$job"); StartRecordId = 1 } })
            $null = Add-SfPcDenialLines -Root $r -Repository $n -Registry $g -Lines $lines -Workers $workers -Began (Get-SfCoordinatorClock)
            $lines
        }
        $got | Should -Contain 'Issue 7, builder, round 1: Claude Code denied 1 tool call: Bash "git push".'
        $got | Should -Not -Contain $script:cutLine
    }

    It 'a status line whose log was not read in time keeps its words, and the worker gets no second line' {
        foreach ($job in 7..9) { $null = New-SfTestWorkerFolder -Job $job }
        # The folder of job 10 still holds the log of an earlier worker.
        $null = New-SfTestWorkerFolder -Job 10 -StartRecord 4001
        $got = InModuleScope SoftwareFactory -Parameters @{ r = $env:SF_PC_WORKER_ROOT; n = $script:repo; g = ($script:registryText | ConvertFrom-Json -AsHashtable); f = @(7..10 | ForEach-Object { Get-SfTestDenialFolder -Job $_ }); w = $script:deniedWords } {
            param($r, $n, $g, $f, $w)
            Mock Read-SfPcOwnDenials {
                if ($Folder -ceq $f[0]) { $null = Wait-SfCoordinatorSeconds -Seconds 11 }
                Read-SfPcWorkerDenials -Folder $Folder
            }
            $lines = [System.Collections.Generic.List[string]]::new()
            # The line of job 9 has other words of its status script, so its denials are in no line yet.
            $texts = @("The worker ended. $w", "The worker ended. $w", 'Claude Code gave no answer.', "The worker ended. $w")
            $workers = @(foreach ($i in 0..3) { $lines.Add("Issue $($i + 7), builder, round 1: $($texts[$i])"); [pscustomobject]@{ Head = "Issue $($i + 7), builder, round 1"; Folder = $f[$i]; StartRecordId = 5001 } })
            $marks = @(Add-SfPcDenialLines -Root $r -Repository $n -Registry $g -Lines $lines -Workers $workers -Began (Get-SfCoordinatorClock))
            [pscustomobject]@{ Lines = $lines.ToArray(); Marks = @($marks | ForEach-Object { $_.MarkPath }) }
        }
        @($got.Lines | Where-Object { $_.StartsWith('Issue 7,') }).Count | Should -Be 1
        @($got.Lines | Where-Object { $_.StartsWith('Issue 8,') }).Count | Should -Be 1
        @($got.Lines | Where-Object { $_.StartsWith('Issue 10,') }).Count | Should -Be 1
        $got.Lines | Should -Contain "Issue 9, builder, round 1: $script:deniedWords"
        # Job 8 has no mark yet: a later run reads its log.
        $got.Marks | Should -Not -Contain "$(Get-SfTestDenialFolder -Job 8).5001"
        $got.Marks.Count | Should -Be 2
    }

    It 'reads no log for a line of a status script after the time limit: the line stays, and gets no mark' {
        $record = Add-SfTestStartRecord -Hub $script:h
        $null = Add-SfTestComment -Hub $script:h -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-30)
        $null = New-SfTestWorkerFolder -StartRecord $record.id
        $script:h.statusAnswer = { param($in) $script:h.now = $script:h.now.AddSeconds(520); 'finished' }
        $script:h['statusReason'] = $script:deniedWords
        (Invoke-SfTestRun).Report -join ' ' | Should -Match 'The status script said: Claude Code denied 1 tool call'
        @(Get-ChildItem -LiteralPath $env:SF_PC_WORKER_ROOT -Recurse -File -Filter '*.denials-*').Count | Should -Be 0
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
    }

    It 'a worker whose process starts now gets no line yet: a wrapper of <Age> seconds, and no worker.json' -ForEach @(@{ Age = 60; Lines = 0 }, @{ Age = 1000; Lines = 1 }) {
        $folder = New-SfTestWorkerFolder -Log 'Killed'
        [System.IO.File]::Delete((Join-Path $folder 'worker.json'))
        [System.IO.File]::Delete((Join-Path $folder 'exit.json'))
        $wrapper = Join-Path $folder 'run-worker.ps1'
        [System.IO.File]::WriteAllText($wrapper, '# the wrapper')
        [System.IO.File]::SetLastWriteTimeUtc($wrapper, $script:h.now.UtcDateTime.AddSeconds(-$Age))
        @(Get-SfTestDenialLines (Invoke-SfTestRun)).Count | Should -Be $Lines
        # exit.json proves the end at any age.
        [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), '{ "exitCode": 1 }')
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.log'), (New-SfTestLog))
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
    }

    It 'a job folder that becomes a link after the read gets no mark through the link, and the line shows' {
        $folder = New-SfTestWorkerFolder
        Add-SfTestIssue -Hub $script:h -Number 8
        $null = Add-SfTestStartRecord -Hub $script:h -Issue 8
        $script:jobFolder = [System.IO.Path]::GetDirectoryName($folder)
        $script:outside = Join-Path $script:workerRoots ('outside-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        $script:h.onWait = { [System.IO.Directory]::Move($script:jobFolder, $script:outside); New-SfTestLink -Path $script:jobFolder -Target $script:outside }
        Get-SfTestDenialLines (Invoke-SfTestRun) | Should -Be @($script:deniedLine)
        @([System.IO.Directory]::GetFiles($script:outside)).Count | Should -Be 0
    }

    It 'a worker root that is a link: the command reads no log there, and says how to end it' {
        $null = New-SfTestWorkerFolder
        $outside = Join-Path $script:workerRoots ('outside-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        [System.IO.Directory]::Move($env:SF_PC_WORKER_ROOT, $outside)
        New-SfTestLink -Path $env:SF_PC_WORKER_ROOT -Target $outside
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain 'The command read no worker log. Not known: a folder in the path of the worker folder is a link. Set SF_PC_WORKER_ROOT to the full path with no link.'
        $r.Report -join ' ' | Should -Not -Match 'gh api'
    }

    It 'a start behind a link posts no claim, and changes nothing where the link points: <Name>, <State>' -ForEach @(
        foreach ($n in 'worker folder', 'job folder', 'worker root') { foreach ($s in 'with a worker folder in it', 'with no target') { @{ Name = $n; State = $s } } }
    ) {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        $null = Add-SfTestStartRecord -Hub $script:h
        $outside = Join-Path $script:workerRoots ('outside-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        $path = switch ($Name) { 'worker folder' { $folder } 'job folder' { [System.IO.Path]::GetDirectoryName($folder) } 'worker root' { $env:SF_PC_WORKER_ROOT } }
        [System.IO.Directory]::Move($path, $outside)
        New-SfTestLink -Path $path -Target $outside
        if ($State -ceq 'with no target') { [System.IO.Directory]::Delete($outside, $true) }
        $before = @(Get-ChildItem -LiteralPath $script:workerRoots -Recurse -Force -Filter 'worker.log' | ForEach-Object { $_.FullName })
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain (($script:linkLine -f (Get-SfTestFolderName $folder)) + 'The command posted no claim.')
        @(Get-SfTestFirstLines -Hub $script:h -Prefix 'claim worker ').Count | Should -Be 0
        $script:h.clones.Count | Should -Be 0
        $r.Started | Should -Be 0
        @(Get-ChildItem -LiteralPath $script:workerRoots -Recurse -Force -Filter 'worker.log' | ForEach-Object { $_.FullName }) | Should -Be $before
        [System.IO.Directory]::Exists($outside) | Should -Be ($State -cne 'with no target')
    }

    It 'a path that cannot be read posts no claim, and the line does not speak of a link to remove' {
        $null = Add-SfTestStartRecord -Hub $script:h
        $folder = Get-SfTestDenialFolder
        Mock -ModuleName SoftwareFactory Test-SfPcLink { throw 'Access denied.' }
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain "Issue 7, builder, round 1: Not known: the command could not read a folder in the path of the worker folder. Make sure that your account can read the worker folder $(Get-SfTestFolderName $folder) and each folder above it. The command posted no claim."
        $script:h.comments['7'].Count | Should -Be 1
    }

    It 'a job folder that becomes a link while the command waits after its claim: no move, no clone, no worker' {
        $folder = New-SfTestWorkerFolder -StartRecord 4001
        $null = Add-SfTestStartRecord -Hub $script:h
        $script:jobFolder = [System.IO.Path]::GetDirectoryName($folder)
        $script:outside = Join-Path $script:workerRoots ('outside-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
        $script:h.onWait = { [System.IO.Directory]::Move($script:jobFolder, $script:outside); New-SfTestLink -Path $script:jobFolder -Target $script:outside }
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain (($script:linkLine -f (Get-SfTestFolderName $folder)) + 'The command moved nothing and wrote no end record.')
        $script:h.clones.Count | Should -Be 0
        $script:h.scriptRuns.Count | Should -Be 0
        [System.IO.Directory]::GetFileSystemEntries($script:outside).Count | Should -Be 1
        [System.IO.File]::Exists((Join-Path $script:outside ([System.IO.Path]::GetFileName($folder)) 'worker.log')) | Should -BeTrue
    }

    It 'a worker root that cannot be read is Not known, and does not end the run' {
        $null = New-SfTestWorkerFolder
        Mock -ModuleName SoftwareFactory Get-SfPcDenialFolders { throw 'Access denied.' }
        $null = Add-SfTestStartRecord -Hub $script:h
        $r = Invoke-SfTestRun
        @($r.Report) | Should -Contain 'Not known: the command could not read every worker folder, so it cannot name every command that Claude Code denied.'
        $r.Started | Should -Be 1
    }

    It 'worker.json moves after the wrapper and before the other files' {
        $folder = Join-Path $TestDrive ('order-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory($folder)
        foreach ($name in 'a.txt', 'exit.json', 'run-worker.ps1', 'worker.json', 'worker-folder.json', 'zz') { [System.IO.File]::WriteAllText((Join-Path $folder $name), 'x') }
        $script:order = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName SoftwareFactory Get-SfPcFolderProcessProblem { $null }
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { $script:order.Add($Entry.Name) }
        Mock -ModuleName SoftwareFactory Remove-SfPcEntry { $script:order.Add([System.IO.Path]::GetFileName($Path)) }
        InModuleScope SoftwareFactory -Parameters @{ f = $folder; t = $TestDrive } {
            param($f, $t)
            $null = New-SfPcWorkerFolder -Root ([string]$t) -Folder $f -Repository 'contoso/target' -Job 7 -Worker ([ordered]@{ kind = 'builder'; round = 1; startCommit = $null; workType = 'claude-code-pc-builder'; id = 5001 }) -Token ('n' * 32)
        }
        # The wrapper is deleted, so it is in no folder.
        $script:order[0..2] | Should -Be @('worker-folder.json', 'run-worker.ps1', 'worker.json')
        $script:order.Count | Should -Be 6
    }
}

Describe 'the lines of a run' {
    It 'the first line counts what the run did, and each worker has one line' {
        $script:h = New-SfTestHub
        Add-SfTestIssue -Hub $script:h -Number 7
        Use-SfTestHub $script:h
        $null = Add-SfTestStartRecord -Hub $script:h
        $r = Invoke-SfTestRun
        $r.Report[0] | Should -BeExactly 'PC run for contoso/target: 1 started, 0 run or are Not known, 0 ended, 0 stopped.'
    }

    It 'the first line says that <Count> can be Not known, for the status answer <Answer>' -ForEach @(
        # The count holds each worker whose state the run could not read, so
        # the line never says only that they run (review of SF-APP-WORDS-1).
        @{ Count = 'one worker'; Issues = @(7); Answer = 'not-known'; Words = '1 runs or is Not known' }
        @{ Count = 'one worker'; Issues = @(7); Answer = 'running'; Words = '1 runs or is Not known' }
        @{ Count = 'two workers'; Issues = @(7, 8); Answer = 'not-known'; Words = '2 run or are Not known' }
    ) {
        $script:h = New-SfTestHub
        foreach ($n in $Issues) { Add-SfTestIssue -Hub $script:h -Number $n }
        Use-SfTestHub $script:h
        foreach ($n in $Issues) {
            $null = Add-SfTestStartRecord -Hub $script:h -Issue $n
            $null = Add-SfTestComment -Hub $script:h -Issue $n -Body (New-SfTestClaimBody) -App $null -At $script:start.AddMinutes(-30)
        }
        $given = $Answer
        $script:h.statusAnswer = { param($in) $given }.GetNewClosure()
        $r = Invoke-SfTestRun
        $r.Running | Should -Be $Issues.Count
        $r.Report[0] | Should -BeExactly "PC run for contoso/target: 0 started, $Words, 0 ended, 0 stopped."
    }

    It 'a run with no PC worker says so' {
        $script:h = New-SfTestHub
        Use-SfTestHub $script:h
        $r = Invoke-SfTestRun
        $r.Report[0] | Should -BeExactly 'PC run for contoso/target: 0 started, 0 run or are Not known, 0 ended, 0 stopped.'
        $r.Report[1] | Should -BeExactly 'No job ticket has a start record for a PC work type.'
    }
}
