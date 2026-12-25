#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PC-WORKER-FOLDERS-1 (design section 7, How a worker folder goes away): the
# PC command deletes what an ended worker left on the owner's PC.
#
# What is proven here, with real files and real links:
# - each of the three conditions keeps the folder alone, and Not known of each;
# - no link is followed: the root, a folder above it, the job folder, the
#   worker folder, the clone, and links inside the clone;
# - only a folder that the factory made goes, and an unknown one stays;
# - the clone goes at once, and the log 14 days later, by the later time;
# - a delete that fails or stops is Not known, and the next run ends it;
# - a start and the clean-up never meet in one folder;
# - few reads of GitHub, and an end inside the time of the run.
#
# Not proven here: what Windows does with a junction, a read-only file or a
# locked file (SF-PC-WORKER-FOLDERS-WINDOWS-1). The junction test below runs on
# Windows only.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:repo = 'contoso/target'
    $script:now0 = [DateTimeOffset]::Parse('2026-12-24T10:00:00Z')
    $script:sources = @(
        @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        @{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
    )

    $script:registry = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json')) | ConvertFrom-Json -AsHashtable

    function New-SfTestWorker {
        param([int]$Round = 1, [long]$Id = 100, [string]$WorkType = 'claude-code-pc-builder')
        [ordered]@{ workType = $WorkType; kind = 'builder'; round = $Round; startCommit = $null; id = $Id }
    }
    function Get-SfTestPath {
        param([long]$Job = 7, [int]$Round = 1, [string]$Repository = $script:repo)
        InModuleScope SoftwareFactory -Parameters @{ r = $script:root; n = $Repository; j = $Job; w = (New-SfTestWorker -Round $Round) } { param($r, $n, $j, $w) Get-SfPcWorkerFolder -Root $r -Repository $n -Job $j -Worker $w }
    }
    function New-SfTestFolder {
        <# A worker folder as a start makes it, with a clone, a log and the files of the worker. Returns its path. #>
        param([long]$Job = 7, [int]$Round = 1, [long]$Id = 100, [string]$Repository = $script:repo, [switch]$NeverStarted, [switch]$NoMark)
        $folder = Get-SfTestPath -Job $Job -Round $Round -Repository $Repository
        InModuleScope SoftwareFactory -Parameters @{ r = $script:root; f = $folder; n = $Repository; j = $Job; w = (New-SfTestWorker -Round $Round -Id $Id) } {
            param($r, $f, $n, $j, $w)
            $why = New-SfPcWorkerFolder -Root $r -Folder $f -Repository $n -Job $j -Worker $w -Token ('t' * 24 + ('{0:d8}' -f $w['id']))
            if ($why) { throw $why }
        }
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone/.git/objects'))
        [System.IO.File]::WriteAllText((Join-Path $folder 'clone/.git/objects/one'), 'x')
        [System.IO.File]::WriteAllText((Join-Path $folder 'clone/readme.md'), 'x')
        if (-not $NeverStarted) {
            foreach ($name in 'run-worker.ps1', 'worker-command.json', 'worker.log', 'exit.json') { [System.IO.File]::WriteAllText((Join-Path $folder $name), 'x') }
            [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), "{ ""id"": $(1000 + $Job), ""startTicks"": 5, ""tool"": ""claude-code"" }")
        }
        # An earlier run showed the denials of this worker (SF-PC-OWN-END-DENIALS-1).
        if (-not $NeverStarted -and -not $NoMark) { [System.IO.File]::WriteAllText("$folder.$Id.denials-shown", '') }
        Set-SfTestMadeAt -Folder $folder -At $script:now0.AddDays(-30)
        $folder
    }
    function Set-SfTestMadeAt { param([string]$Folder, [DateTimeOffset]$At) foreach ($one in [System.IO.Directory]::GetFiles($Folder)) { if ([System.IO.Path]::GetFileName($one) -match '^(worker-folder\.json|claim-.*)$') { [System.IO.File]::SetLastWriteTimeUtc($one, $At.UtcDateTime) } } }
    function New-SfTestClaimFolder {
        <# A folder with only the file of a claim, as a run that stopped just after its claim leaves it. Returns its path. #>
        param([long]$Id = 100, [string]$Token = ('c' * 32), [double]$DaysAgo = 30)
        $folder = Get-SfTestPath
        $why = InModuleScope SoftwareFactory -Parameters @{ r = $script:root; f = $folder; n = $script:repo; w = (New-SfTestWorker -Id $Id); t = $Token } { param($r, $f, $n, $w, $t) Write-SfPcWorkerClaimFile -Root $r -Folder $f -Repository $n -Job 7 -Worker $w -Token $t }
        if ($why) { throw $why }
        Set-SfTestMadeAt -Folder $folder -At $script:now0.AddDays(-$DaysAgo)
        $folder
    }
    function Add-SfTestComment {
        param([long]$Job, [long]$Id, [string]$Body, [AllowNull()][object]$App, [DateTimeOffset]$At)
        $script:comments[[string]$Job].Add([ordered]@{ id = $Id; body = $Body; user = @{ login = 'contoso-owner' }; performed_via_github_app = $(if ($App) { @{ slug = $App } }); created_at = $At.ToString('yyyy-MM-ddTHH:mm:ssZ'); updated_at = $At.ToString('yyyy-MM-ddTHH:mm:ssZ') })
    }
    function New-SfTestTicket {
        <# A closed job ticket whose worker has its end record. #>
        param([long]$Job = 7, [int]$Round = 1, [long]$Id = 100, [string]$State = 'closed', [string]$Result = 'failed', [double]$ClosedDaysAgo = 1, [double]$EndedDaysAgo = 1, [string]$WorkType = 'claude-code-pc-builder')
        $script:issues[[string]$Job] = @{ number = $Job; state = $State; closed_at = $script:now0.AddDays(-$ClosedDaysAgo).ToString('yyyy-MM-ddTHH:mm:ssZ') }
        $script:comments[[string]$Job] = [System.Collections.Generic.List[object]]::new()
        $start, $end = InModuleScope SoftwareFactory -Parameters @{ j = $Job; r = $Round; x = $(if ($Result) { $Result } else { 'failed' }); w = $WorkType } {
            param($j, $r, $x, $w)
            New-SfWorkerStartRecord -Issue $j -Item 'SB-EXAMPLE-1' -Kind builder -Round $r -StartCommit '' -WorkType $w -StartScript ".factory/work-types/$w/start.ps1" -RulesCommit ''
            New-SfWorkerEndLine -Kind builder -Round $r -StartCommit '' -Result $x
        }
        Add-SfTestComment -Job $Job -Id $Id -Body $start -App 'claude' -At $script:now0.AddDays(-40)
        if ($Result) { Add-SfTestComment -Job $Job -Id ($Id + 1) -Body $end -App $null -At $script:now0.AddDays(-$EndedDaysAgo) }
    }
    function Invoke-SfTestCleanup {
        param([long[]]$OpenJobs = @(), [string]$Root = $script:root, [double]$Elapsed = 0)
        , @(InModuleScope SoftwareFactory -Parameters @{ r = $Root; n = $script:repo; o = $OpenJobs; s = $script:sources; b = $script:clock.AddSeconds(-$Elapsed); g = $script:registry } {
                param($r, $n, $o, $s, $b, $g)
                Invoke-SfPcFolderCleanup -Root $r -Repository $n -OpenJobs $o -Registry $g -TrustedSources $s -Owners @('contoso-owner') -Began $b
            })
    }
    function Get-SfTestTree { param([string]$Path) @(Get-ChildItem -LiteralPath $Path -Recurse -Force | ForEach-Object { $_.FullName } | Sort-Object) -join "`n" }
    function New-SfTestOutside {
        <# A folder outside the worker root, with a file that nothing may delete. #>
        $path = Join-Path $script:base 'outside'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $path 'deep'))
        [System.IO.File]::WriteAllText((Join-Path $path 'deep/keep.txt'), 'keep')
        [System.IO.File]::WriteAllText((Join-Path $path 'keep.txt'), 'keep')
        $path
    }
    function Assert-SfTestOutside { foreach ($name in 'keep.txt', 'deep/keep.txt') { [System.IO.File]::ReadAllText((Join-Path $script:base 'outside' $name)) | Should -BeExactly 'keep' } }
    function New-SfTestOddFile {
        <#
            Makes a file with the name "... " in -Folder. Windows drops the
            dots and the space at the end of a normal path, so a normal call
            finds no file name there (seen in CI on Windows, 2026-12-25). The
            prefix \\?\ gives the name to the file system as it is.
        #>
        param([Parameter(Mandatory)][string]$Folder)
        $path = [System.IO.Path]::GetFullPath($Folder) + [System.IO.Path]::DirectorySeparatorChar + '... '
        [System.IO.File]::WriteAllText($(if ($IsWindows) { '\\?\' + $path } else { $path }), 'x')
        @(Get-SfTestOddFile).Count | Should -Be 1 -Because 'the test needs the odd name on the PC, as a worker could make it'
    }

    function Get-SfTestOddFile {
        <# The path of each file named "... " that is under the base folder of this test now. #>
        @([System.IO.Directory]::GetFiles($script:base, '*', [System.IO.SearchOption]::AllDirectories) | Where-Object { $_.EndsWith('... ', [System.StringComparison]::Ordinal) })
    }

    function Remove-SfTestOddFile {
        <# Deletes these files: the clean-up of Pester uses normal paths, so on Windows it could not. #>
        foreach ($path in @(Get-SfTestOddFile)) { [System.IO.File]::Delete($(if ($IsWindows) { '\\?\' + $path } else { $path })) }
    }

    function Initialize-SfTest {
        <# A new target and a new worker root for one test. -RealProcess: the reads of a process are the real ones. #>
        param([switch]$RealProcess)
        $script:base = Join-Path $TestDrive ([guid]::NewGuid().ToString('n').Substring(0, 8))
        $script:root = Join-Path $script:base 'workers'
        $null = [System.IO.Directory]::CreateDirectory($script:base)
        $script:issues = @{}
        $script:comments = @{}
        $script:clock = $script:now0
        $script:tick = 0
        $script:alive = @{}
        $script:idRuns = @{}
        $script:reads = [System.Collections.Generic.List[string]]::new()
        $script:onIssue = $null
        $script:deletes = [System.Collections.Generic.List[string]]::new()
        $script:locked = '\A\z'
        $script:stopAfter = $null
        $script:stopped = $false
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock { $script:clock = $script:clock.AddSeconds($script:tick); $script:clock }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorIssue {
            $script:reads.Add("issue $Issue")
            if ($script:onIssue) { & $script:onIssue }
            if (-not $script:issues.ContainsKey([string]$Issue)) { throw 'GitHub answered HTTP 404.' }
            $script:issues[[string]$Issue]
        }
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorComments {
            $script:reads.Add("comments $Issue")
            if ($null -eq $script:comments[[string]$Issue]) { throw 'GitHub did not answer.' }
            , @($script:comments[[string]$Issue])
        }
        if (-not $RealProcess) {
            Mock -ModuleName SoftwareFactory Test-SfPcWorkerProcess {
                if ($StartTicks -ne 5) { throw 'The test asked for another start time.' }
                $answer = $script:alive[[string]$Id]
                if ('throw' -ceq $answer) { throw 'The process cannot be read.' }
                [bool]$answer
            }
            Mock -ModuleName SoftwareFactory Test-SfPcProcessId { [bool]$script:idRuns[[string]$Id] }
        }
        # The one delete call: a locked entry refuses, and so does a read-only file, as on Windows.
        Mock -ModuleName SoftwareFactory Remove-SfPcDiskEntry {
            # A run that stopped deletes nothing more.
            if ($script:stopped) { throw [System.IO.IOException]::new('The run stopped.') }
            $script:deletes.Add($Path)
            if ($Path -match $script:locked) { throw [System.IO.IOException]::new('The file is in use.') }
            if (-not $IsFolder -and [System.IO.File]::Exists($Path) -and -not ([System.IO.File]::GetAttributes($Path) -band [System.IO.FileAttributes]::ReparsePoint) -and [System.IO.FileInfo]::new($Path).IsReadOnly) { throw [System.UnauthorizedAccessException]::new('Access is denied.') }
            if ($IsFolder) { [System.IO.Directory]::Delete($Path, $false) } else { [System.IO.File]::Delete($Path) }
            if ($script:stopAfter -and [System.IO.Path]::GetFileName($Path) -ceq $script:stopAfter) { $script:stopped = $true }
        }
    }
}

AfterAll { Unblock-SfExternalCalls }

Describe 'the three conditions of a delete' {
    BeforeEach { Initialize-SfTest }

    It 'closed, with its end record and no process: the clone goes, and the log stays (<Result>)' -ForEach @(@{ Result = 'failed' }, @{ Result = 'finished' }) {
        $folder = New-SfTestFolder
        New-SfTestTicket -Result $Result
        $lines = Invoke-SfTestCleanup
        $lines | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the clone of the worker.')
        @([System.IO.Directory]::GetFileSystemEntries($folder) | ForEach-Object { [System.IO.Path]::GetFileName($_) } | Sort-Object) | Should -Be @(('claim-' + 't' * 24 + '00000100'), 'exit.json', 'run-worker.ps1', 'worker-command.json', 'worker-folder.json', 'worker.json', 'worker.log')
    }

    It 'keeps the folder: <Name>' -ForEach @(
        @{ Name = 'the job ticket is open'; Set = { New-SfTestTicket -State open }; Line = $null }
        @{ Name = 'the state is not one that the command knows'; Set = { New-SfTestTicket -State 'done' }; Line = 'Not known: the command could not read the state of the job ticket' }
        @{ Name = 'GitHub gives another issue'; Set = { New-SfTestTicket; $script:issues['7'].number = 8 }; Line = 'Not known: the command could not read the state of the job ticket' }
        @{ Name = 'the job ticket cannot be read'; Set = { }; Line = 'Not known: the command could not read the job ticket' }
        @{ Name = 'the comments cannot be read'; Set = { New-SfTestTicket; $script:comments.Remove('7') }; Line = 'Not known: the command could not read the job ticket' }
        @{ Name = 'no end record'; Set = { New-SfTestTicket -Result '' }; Line = 'it has no end record of the worker' }
        @{ Name = 'an end record that was edited'; Set = { New-SfTestTicket; $script:comments['7'][1].updated_at = '2026-12-24T09:00:00Z' }; Line = 'Not known: the command could not read the records' }
        @{ Name = 'no start record of this folder'; Set = { New-SfTestTicket -Id 200 }; Line = 'Not known: the command could not read the records' }
        @{ Name = 'a start record of another work type'; Set = { New-SfTestTicket -WorkType 'copilot-cli-pc-builder' }; Line = 'Not known: the start record on the job ticket is not the one' }
        @{ Name = 'a start record of another round'; Set = { New-SfTestTicket -Round 2 }; Line = 'Not known: the start record on the job ticket is not the one' }
        @{ Name = 'the process runs'; Set = { New-SfTestTicket; $script:alive['1007'] = $true }; Line = 'The process of the worker still runs' }
        @{ Name = 'the process cannot be read'; Set = { New-SfTestTicket; $script:alive['1007'] = 'throw' }; Line = 'Not known: the command could not read the worker process. If you know that the worker does not run, delete the folder ' }
        @{ Name = 'the read of the process gives no answer'; Set = { New-SfTestTicket; Mock -ModuleName SoftwareFactory Test-SfPcProcessId { $null } }; Line = 'Not known: the command could not read the worker process. If you know that the worker does not run, delete the folder ' }
        @{ Name = 'worker.json cannot be read'; Set = { New-SfTestTicket; [System.IO.File]::WriteAllText((Join-Path (Get-SfTestPath) 'worker.json'), 'no') }; Line = 'Not known: the command could not read which process the worker had. If you know that the worker does not run, delete the folder ' }
        @{ Name = 'worker.json is gone and the wrapper is there'; Set = { New-SfTestTicket; [System.IO.File]::Delete((Join-Path (Get-SfTestPath) 'worker.json')); [System.IO.File]::Delete((Join-Path (Get-SfTestPath) 'worker-command.json')) }; Line = 'Not known: the command could not read which process the worker had. If you know that the worker does not run, delete the folder ' }
        @{ Name = 'the id of the process runs with another start time, and there is no exit code'; Set = { New-SfTestTicket; $script:idRuns['1007'] = $true }; Line = 'Not known: a process with the id of the worker runs, and the folder has no exit code of the worker. If you know that the worker does not run, delete the folder ' }
    ) {
        $folder = New-SfTestFolder
        & $Set
        $before = Get-SfTestTree -Path $script:root
        $lines = Invoke-SfTestCleanup
        Get-SfTestTree -Path $script:root | Should -BeExactly $before
        $script:deletes.Count | Should -Be 0
        if ($Line) { $lines.Count | Should -Be 1; $lines[0] | Should -Match ([regex]::Escape($Line)); if ($Line -match 'delete the folder $') { $lines[0] | Should -Match 'delete the folder [0-9a-f]{12}/\S+ in the worker root\.' }; $lines[0] | Should -Match 'The worker folder stays\.$' }
        else { $lines.Count | Should -Be 0 }
        $null = $folder
    }

    It 'workers that the reader calls Not known keep the folder, also with an end state' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        Mock -ModuleName SoftwareFactory Get-SfJobWorkers { [pscustomobject]@{ Known = $false; Workers = @([ordered]@{ kind = 'builder'; round = 1; startCommit = $null; state = 'finished'; workType = 'claude-code-pc-builder'; id = 100 }) } }
        (Invoke-SfTestCleanup)[0] | Should -Match 'Not known: the command could not read the records'
        [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
    }

    It 'the clone goes when <Name>' -ForEach @(
        @{ Name = 'the worker never started'; Set = { New-SfTestFolder -NeverStarted } }
        @{ Name = 'no worker process began: the command file is there, and no wrapper'; Set = { $made = New-SfTestFolder -NeverStarted; [System.IO.File]::WriteAllText((Join-Path $made 'worker-command.json'), 'x'); $made } }
        @{ Name = 'worker.json is gone, and the wrapper wrote its exit code'; Set = { $made = New-SfTestFolder; [System.IO.File]::Delete((Join-Path $made 'worker.json')); [System.IO.File]::WriteAllText((Join-Path $made 'exit.json'), '{ "exitCode": 1 }'); $made } }
        @{ Name = 'another process has the id, and the wrapper wrote its exit code'; Set = { $made = New-SfTestFolder; $script:idRuns['1007'] = $true; [System.IO.File]::WriteAllText((Join-Path $made 'exit.json'), '{ "exitCode": 0 }'); $made } }
    ) {
        $folder = & $Set
        New-SfTestTicket
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
        [System.IO.Directory]::Exists($folder) | Should -BeTrue
    }

    It 'a new start in the folder while the command reads the job ticket keeps the new clone' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        $script:onIssue = { $script:onIssue = $null; $null = New-SfTestFolder -Id 300 }
        $lines = Invoke-SfTestCleanup
        $lines | Should -Be @('Issue 7, builder, round 1: Not known: the worker folder changed while the command read the job ticket. The worker folder stays.')
        [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
    }
}

Describe 'the log of a worker stays 14 days' {
    BeforeEach { Initialize-SfTest }

    It '<Name>' -ForEach @(
        @{ Name = 'less than 14 days after the close: stays'; Closed = 13.99; Ended = 20; Gone = $false }
        @{ Name = 'less than 14 days after the end record: stays'; Closed = 20; Ended = 13.99; Gone = $false }
        @{ Name = '14 days after both: goes'; Closed = 14; Ended = 14; Gone = $true }
    ) {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo $Closed -EndedDaysAgo $Ended
        $lines = Invoke-SfTestCleanup
        [System.IO.File]::Exists((Join-Path $folder 'worker.log')) | Should -Be (-not $Gone)
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
        if ($Gone) {
            $lines | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the worker folder.')
            # The job folder goes with its last worker folder.
            @([System.IO.Directory]::GetDirectories($script:root)).Count | Should -Be 0
        }
    }

    It 'the job folder stays while another worker of the job has a folder' {
        $gone = New-SfTestFolder
        $stays = New-SfTestFolder -Round 2 -Id 500
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists($gone) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $stays 'clone/readme.md')) | Should -BeTrue
    }

    It 'a close time that is <Name> is Not known: the log stays, and the clone goes' -ForEach @(
        @{ Name = 'missing'; Value = $null; Line = 'Not known: the command could not read when the job ticket closed.' }
        @{ Name = 'no time'; Value = 'yesterday-ish'; Line = 'Not known: the command could not read when the job ticket closed.' }
        @{ Name = 'after the clock of the PC'; Value = '2026-12-24T10:00:01Z'; Line = 'Not known: the job ticket closed at a time after the clock of this PC.' }
    ) {
        $folder = New-SfTestFolder
        New-SfTestTicket -EndedDaysAgo 20
        $script:issues['7'].closed_at = $Value
        $lines = Invoke-SfTestCleanup
        $lines[0] | Should -BeExactly "Issue 7, builder, round 1: $Line The log of the worker stays."
        # The words name the time that is wrong: the close, or the end record. The
        # reader of the workers refuses an end record with no time before that.
        if ($null -eq $Value) { return }
        New-SfTestTicket -ClosedDaysAgo 20
        $script:comments['7'][1].created_at = $script:comments['7'][1].updated_at = $Value
        (Invoke-SfTestCleanup)[0] | Should -BeExactly "Issue 7, builder, round 1: $($Line.Replace('the job ticket closed', 'the worker ended')) The log of the worker stays."
        [System.IO.File]::Exists((Join-Path $folder 'worker.log')) | Should -BeTrue
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
    }
}

Describe 'no link is followed' {
    BeforeEach { Initialize-SfTest }

    It 'links in the clone go, and their targets stay: <Days> days' -ForEach @(@{ Days = 1 }, @{ Days = 20 }) {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo $Days -EndedDaysAgo $Days
        $outside = New-SfTestOutside
        $null = New-Item -ItemType SymbolicLink -Path (Join-Path $folder 'clone/.git/up') -Target $outside
        $null = New-Item -ItemType SymbolicLink -Path (Join-Path $folder 'clone/file') -Target (Join-Path $outside 'keep.txt')
        $null = New-Item -ItemType SymbolicLink -Path (Join-Path $folder 'clone/none') -Target (Join-Path $script:base 'none')
        $lines = Invoke-SfTestCleanup
        $lines[0] | Should -Match 'The command deleted '
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
        Assert-SfTestOutside
    }

    It 'a clone that is itself a link goes, and its target stays: <Kind>, <Days> days' -ForEach @(
        @{ Kind = 'folder'; Days = 1 }, @{ Kind = 'folder'; Days = 20 }, @{ Kind = 'file'; Days = 1 }, @{ Kind = 'file'; Days = 20 }
    ) {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo $Days -EndedDaysAgo $Days
        $outside = New-SfTestOutside
        $clone = Join-Path $folder 'clone'
        [System.IO.Directory]::Delete($clone, $true)
        $null = New-Item -ItemType SymbolicLink -Path $clone -Target $(if ($Kind -ceq 'folder') { $outside } else { Join-Path $outside 'keep.txt' })
        $lines = Invoke-SfTestCleanup
        $lines[0] | Should -Match 'The command deleted '
        if ([System.IO.Directory]::Exists($folder)) { @([System.IO.Directory]::GetFileSystemEntries($folder) | Where-Object { $_ -match 'clone' }).Count | Should -Be 0 }
        Assert-SfTestOutside
    }

    It 'nothing goes when a link is <Name>' -ForEach @(
        @{ Name = 'the root'; Part = 'root'; Line = '^The worker folders stay\. Not known: a folder in the path of the worker folder is a link' }
        @{ Name = 'a folder above the root'; Part = 'above'; Line = '^The worker folders stay\. Not known: a folder in the path of the worker folder is a link' }
        @{ Name = 'the job folder'; Part = 'job'; Line = 'cannot read what 1 of the folders' }
        @{ Name = 'the worker folder'; Part = 'worker'; Line = 'cannot read what 1 of the folders' }
        @{ Name = 'worker-folder.json'; Part = 'names'; Line = 'cannot read what 1 of the folders' }
    ) {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $away = Join-Path $script:base 'away'
        $useRoot = $script:root
        switch ($Part) {
            'root' { [System.IO.Directory]::Move($script:root, $away); $link = $script:root }
            'above' { $null = [System.IO.Directory]::CreateDirectory($away); [System.IO.Directory]::Move($script:root, (Join-Path $away 'workers')); $link = Join-Path $script:base 'above'; $useRoot = Join-Path $link 'workers' }
            'job' { $link = [System.IO.Path]::GetDirectoryName($folder); [System.IO.Directory]::Move($link, $away) }
            'worker' { $link = $folder; [System.IO.Directory]::Move($link, $away) }
            'names' { $link = Join-Path $folder 'worker-folder.json'; [System.IO.File]::Move($link, $away) }
        }
        $null = New-Item -ItemType SymbolicLink -Path $link -Target $away
        $before = Get-SfTestTree -Path $script:base
        $lines = Invoke-SfTestCleanup -Root $useRoot
        $lines.Count | Should -Be 1
        $lines[0] | Should -Match $Line
        Get-SfTestTree -Path $script:base | Should -BeExactly $before
        $script:deletes.Count | Should -Be 0
    }

    It 'a worker folder that becomes a link while the command reads the job ticket stays' {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $script:onIssue = { [System.IO.Directory]::Move((Get-SfTestPath), (Join-Path $script:base 'away')); $null = New-Item -ItemType SymbolicLink -Path (Get-SfTestPath) -Target (Join-Path $script:base 'away') }
        $lines = Invoke-SfTestCleanup
        $lines[0] | Should -Match 'is a link\..* If the worker folder [0-9a-f]{12}/\S+ itself is the link, remove that link\.'
        [System.IO.File]::Exists((Join-Path $script:base 'away/clone/readme.md')) | Should -BeTrue
        $null = $folder
    }

    It 'a folder that becomes a link after the list of its parent is not entered' {
        $outside = New-SfTestOutside
        $tree = Join-Path $script:base 'tree'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $tree 'sub'))
        [System.IO.File]::WriteAllText((Join-Path $tree 'a.txt'), 'x')
        # The clock is asked for each entry: the second look comes after the list of the parent.
        $script:looks = 0
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock {
            $sub = Join-Path $script:base 'tree/sub'
            $script:looks++
            if ($script:looks -eq 2 -and -not ([System.IO.File]::GetAttributes($sub) -band [System.IO.FileAttributes]::ReparsePoint)) { [System.IO.Directory]::Delete($sub); $null = New-Item -ItemType SymbolicLink -Path $sub -Target (Join-Path $script:base 'outside') }
            $script:now0
        }
        InModuleScope SoftwareFactory -Parameters @{ t = $tree; u = $script:now0.AddHours(1) } { param($t, $u) Remove-SfPcTree -Path $t -Until $u } | Should -BeNullOrEmpty
        [System.IO.Directory]::Exists($tree) | Should -BeFalse
        $script:looks | Should -BeGreaterThan 2
        Assert-SfTestOutside
        $null = $outside
    }

    It 'a folder that becomes a link after its list stops the delete, and nothing outside goes: <Part>' -ForEach @(
        @{ Part = 'job/worker/clone/x' }, @{ Part = 'job/worker/clone' }, @{ Part = 'job/worker' }, @{ Part = 'job' }
    ) {
        $tree = Join-Path $script:base 'job/worker/clone'
        foreach ($name in 'x/top.txt', 'x/src/deep/keep.txt') {
            $file = Join-Path $tree $name
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($file))
            [System.IO.File]::WriteAllText($file, 'keep')
        }
        # Look 1 lists the clone, look 2 lists x, and look 3 comes before the first entry of x.
        $script:looks = 0
        $script:part = Join-Path $script:base $Part
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock {
            $script:looks++
            if ($script:looks -eq 3) { [System.IO.Directory]::Move($script:part, (Join-Path $script:base 'outside')); $null = New-Item -ItemType SymbolicLink -Path $script:part -Target (Join-Path $script:base 'outside') }
            $script:now0
        }
        $why = InModuleScope SoftwareFactory -Parameters @{ t = $tree; u = $script:now0.AddHours(1) } { param($t, $u) Remove-SfPcTree -Path $t -Until $u }
        $why | Should -BeExactly 'Not known: a file or a folder became a link while the command worked. The command stopped there.'
        $script:looks | Should -Be 3
        $script:deletes.Count | Should -Be 0
        @(Get-ChildItem -LiteralPath (Join-Path $script:base 'outside') -Recurse -File -Force | ForEach-Object { $_.Name } | Sort-Object) | Should -Be @('keep.txt', 'top.txt')
    }

    It 'a read-only file that becomes a link keeps the mark of the file outside' {
        # The swap comes after the read of the kind of the file: the call for the marks follows a link.
        $script:file = Join-Path $script:base 'file'
        $script:target = Join-Path (New-SfTestOutside) 'keep.txt'
        foreach ($one in $script:file, $script:target) { [System.IO.File]::WriteAllText($one, 'keep'); [System.IO.FileInfo]::new($one).IsReadOnly = $true }
        Mock -ModuleName SoftwareFactory Get-Item {
            [System.IO.File]::Move($script:file, "$($script:file)-moved")
            $null = New-Item -ItemType SymbolicLink -Path $script:file -Target $script:target
            [pscustomobject]@{ LinkType = $null }
        }
        { InModuleScope SoftwareFactory -Parameters @{ f = $script:file } { param($f) Remove-SfPcEntry -Path $f -IsFolder $false } } | Should -Throw '*became a link*'
        [System.IO.FileInfo]::new($script:target).IsReadOnly | Should -BeTrue
    }

    It 'the move aside changes nothing outside when <Part> became a link after the checks: <From>' -ForEach @(
        @{ From = 'the clone'; Part = 'the worker folder'; Days = 1; Up = 0 }
        @{ From = 'the clone'; Part = 'the job folder'; Days = 1; Up = 1 }
        @{ From = 'the whole folder'; Part = 'the job folder'; Days = 20; Up = 1 }
        @{ From = 'the whole folder'; Part = 'the worker folder'; Days = 20; Up = 0 }
    ) {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo $Days -EndedDaysAgo $Days
        $script:swapAt = if ($Up) { [System.IO.Path]::GetDirectoryName($folder) } else { $folder }
        $script:out = Join-Path $script:base 'outside'
        # The last read before the move: the wrapped call reads the names, and then the folder changes.
        $script:realFile = InModuleScope SoftwareFactory { ${function:Read-SfPcWorkerFolderFile} }
        $script:fileReads = 0
        Mock -ModuleName SoftwareFactory Read-SfPcWorkerFolderFile {
            $doc = & $script:realFile -Root $Root -Folder $Folder
            $script:fileReads++
            if ($script:fileReads -eq 2) { [System.IO.Directory]::Move($script:swapAt, $script:out); $null = New-Item -ItemType SymbolicLink -Path $script:swapAt -Target $script:out }
            $doc
        }
        $lines = Invoke-SfTestCleanup
        $script:fileReads | Should -Be 2
        $lines[0] | Should -BeExactly 'Issue 7, builder, round 1: Not known: a file or a folder became a link while the command worked. The command stopped there. The next run tries again.'
        @(Get-ChildItem -LiteralPath $script:out -Recurse -Force | Where-Object { $_.Name -match '-old-' }).Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $script:out -Recurse -File -Force | Where-Object { $_.Name -ceq 'readme.md' }).Count | Should -Be 1
        [System.IO.FileInfo]::new($script:swapAt).Attributes -band [System.IO.FileAttributes]::ReparsePoint | Should -Not -Be 0
    }

    It 'a folder that is itself a link is never moved aside' {
        $link = Join-Path $script:base 'link'
        $null = New-Item -ItemType SymbolicLink -Path $link -Target (New-SfTestOutside)
        { InModuleScope SoftwareFactory -Parameters @{ l = $link } { param($l) Move-SfPcFolderAside -Path $l } } | Should -Throw '*became a link*'
        Test-Path -LiteralPath $link | Should -BeTrue
        Assert-SfTestOutside
    }

    It 'a start moves nothing and makes nothing outside when the job folder became a link after check <Check>' -ForEach @(
        @{ Check = 1; Before = 'the claim file' }, @{ Check = 2; Before = 'the move' }
    ) {
        $folder = New-SfTestFolder
        $script:jobFolder = [System.IO.Path]::GetDirectoryName($folder)
        $script:out = Join-Path $script:base 'outside'
        $script:checks = 0
        $script:swapAt = $Check
        Mock -ModuleName SoftwareFactory Get-SfPcFolderProblem {
            $script:checks++
            if ($script:checks -eq $script:swapAt) { [System.IO.Directory]::Move($script:jobFolder, $script:out); $null = New-Item -ItemType SymbolicLink -Path $script:jobFolder -Target $script:out }
            $null
        }
        { New-SfTestFolder -Id 300 } | Should -Throw '*became a link*'
        $script:checks | Should -Be $Check
        @(Get-ChildItem -LiteralPath $script:out -Force -Directory).Name | Should -Be ([System.IO.Path]::GetFileName($folder))
        $moved = Join-Path $script:out ([System.IO.Path]::GetFileName($folder))
        [System.IO.File]::Exists((Join-Path $moved 'clone/readme.md')) | Should -BeTrue
        [System.IO.File]::Exists((Join-Path $moved ('claim-' + 't' * 24 + '00000300'))) | Should -Be ($Check -eq 2)
    }

    It 'a start moves nothing when the folder must stay at the check just before the move' {
        $folder = New-SfTestFolder
        $script:checks = 0
        Mock -ModuleName SoftwareFactory Get-SfPcFolderProblem { $script:checks++; if ($script:checks -eq 2) { 'The process of the worker still runs.' } }
        { New-SfTestFolder -Id 300 } | Should -Throw 'The process of the worker still runs.'
        [System.IO.File]::Exists((Join-Path $folder 'worker.json')) | Should -BeTrue
        @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*')).Count | Should -Be 0
    }

    It 'a start writes no names file outside when the folder became a link after the moves' {
        $folder = New-SfTestClaimFolder
        $script:folder = $folder
        $script:out = Join-Path $script:base 'outside'
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { [System.IO.Directory]::Move($script:folder, $script:out); $null = New-Item -ItemType SymbolicLink -Path $script:folder -Target $script:out }
        { New-SfTestFolder } | Should -Throw '*became a link*'
        [System.IO.File]::Exists((Join-Path $script:out 'worker-folder.json')) | Should -BeFalse
    }

    It 'an entry does not move when <Name>' -ForEach @(
        @{ Name = 'a folder above it is a link'; From = 'link/keep.txt'; To = 'to'; Throws = '*became a link*' }
        @{ Name = 'a folder above the new place is a link'; From = 'from/own.txt'; To = 'link/deep'; Throws = '*became a link*' }
        @{ Name = 'the system can read its name as another path'; From = 'from/.. '; To = 'to'; Throws = '*cannot name an entry*' }
    ) {
        $out = New-SfTestOutside
        $null = New-Item -ItemType SymbolicLink -Path (Join-Path $script:base 'link') -Target $out
        foreach ($one in 'from', 'to', 'link/deep') { $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:base $one)) }
        [System.IO.File]::WriteAllText((Join-Path $script:base 'from/own.txt'), 'x')
        $entry = [System.IO.FileInfo]::new((Join-Path $script:base $From))
        { InModuleScope SoftwareFactory -Parameters @{ e = $entry; t = (Join-Path $script:base $To) } { param($e, $t) Move-SfPcFolderEntry -Entry $e -To $t } } | Should -Throw $Throws
        [System.IO.File]::Exists((Join-Path $script:base 'from/own.txt')) | Should -BeTrue
        [System.IO.File]::Exists((Join-Path $out 'deep/own.txt')) | Should -BeFalse
        Assert-SfTestOutside
    }

    It 'a link in the folder of an earlier start moves itself, and its target stays: <Kind>' -ForEach @(@{ Kind = 'folder' }, @{ Kind = 'file' }, @{ Kind = 'gone' }) {
        $folder = New-SfTestFolder
        $out = New-SfTestOutside
        $target = switch ($Kind) { 'folder' { $out } 'file' { Join-Path $out 'keep.txt' } 'gone' { Join-Path $out 'no' } }
        $null = New-Item -ItemType SymbolicLink -Path (Join-Path $folder 'mine') -Target $target -Force
        $null = New-SfTestFolder -Id 300
        $old = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder), '*-old-*'))[0]
        [System.IO.FileInfo]::new((Join-Path $old 'mine')).LinkTarget | Should -BeExactly $target
        Assert-SfTestOutside
    }

    It 'a start makes no worker folder and no file behind a job folder that is a link' {
        $folder = New-SfTestFolder
        $jobFolder = [System.IO.Path]::GetDirectoryName($folder)
        [System.IO.Directory]::Delete($jobFolder, $true)
        $out = New-SfTestOutside
        $null = New-Item -ItemType SymbolicLink -Path $jobFolder -Target $out
        { New-SfTestFolder } | Should -Throw '*is a link*'
        @(Get-ChildItem -LiteralPath $out -Force -Directory | Where-Object { $_.Name -ceq [System.IO.Path]::GetFileName($folder) }).Count | Should -Be 0
        Assert-SfTestOutside
    }

    It 'the lock file is not made behind a link: <Case>' -ForEach @(@{ Case = 'the root' }, @{ Case = 'the lock file' }) {
        $out = Join-Path $script:base 'outside'
        $null = [System.IO.Directory]::CreateDirectory($out)
        $made = Join-Path $script:base 'lockroot'
        if ($Case -ceq 'the root') { $null = New-Item -ItemType SymbolicLink -Path $made -Target $out }
        else { $null = [System.IO.Directory]::CreateDirectory($made); $null = New-Item -ItemType SymbolicLink -Path (Join-Path $made '.folders.lock') -Target (Join-Path $out 'new') }
        { InModuleScope SoftwareFactory -Parameters @{ r = $made } { param($r) Invoke-SfPcWithFolderLock -Root $r -Action { 'ran' } } } | Should -Throw '*became a link*'
        @(Get-ChildItem -LiteralPath $out -Force).Count | Should -Be 0
    }

    It 'a tree is never called gone from a read that went through a new link' {
        $tree = Join-Path $script:base 'x/tree'
        $null = [System.IO.Directory]::CreateDirectory($tree)
        # The delete call meets a folder above the tree that became a link to an empty folder.
        Mock -ModuleName SoftwareFactory Remove-SfPcDiskEntry {
            [System.IO.Directory]::Move((Join-Path $script:base 'x'), (Join-Path $script:base 'moved'))
            $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:base 'empty'))
            $null = New-Item -ItemType SymbolicLink -Path (Join-Path $script:base 'x') -Target (Join-Path $script:base 'empty')
        }
        InModuleScope SoftwareFactory -Parameters @{ t = $tree; u = $script:now0.AddHours(1) } { param($t, $u) Remove-SfPcTree -Path $t -Until $u } | Should -Match 'became a link'
        [System.IO.Directory]::Exists((Join-Path $script:base 'moved/tree')) | Should -BeTrue
    }

    It 'the delete of a worker folder ends at the first entry that met a new link' {
        $folder = New-SfTestFolder
        Mock -ModuleName SoftwareFactory Remove-SfPcTree { 'Not known: a file or a folder became a link while the command worked. The command stopped there.' }
        InModuleScope SoftwareFactory -Parameters @{ f = $folder; u = $script:now0.AddHours(1) } { param($f, $u) Remove-SfPcWorkerFolder -Path $f -Until $u } | Should -Match 'became a link'
        Should -Invoke -ModuleName SoftwareFactory Remove-SfPcTree -Times 1 -Exactly
        [System.IO.File]::Exists((Join-Path $folder 'worker-folder.json')) | Should -BeTrue
    }

    It 'a worker folder that becomes a link before its last files go says so, and those files stay' {
        $folder = New-SfTestFolder
        $script:folder = $folder
        Mock -ModuleName SoftwareFactory Remove-SfPcTree {
            $out = Join-Path $script:base 'outside'
            if (-not [System.IO.Directory]::Exists($out)) { [System.IO.Directory]::Move($script:folder, $out); $null = New-Item -ItemType SymbolicLink -Path $script:folder -Target $out }
            $null
        }
        InModuleScope SoftwareFactory -Parameters @{ f = $folder; u = $script:now0.AddHours(1) } { param($f, $u) Remove-SfPcWorkerFolder -Path $f -Until $u } | Should -BeExactly 'Not known: a file or a folder became a link while the command worked. The command stopped there.'
        [System.IO.File]::Exists((Join-Path $script:base 'outside/worker.json')) | Should -BeTrue
    }

    It 'a folder that becomes a link just before the list of a folder below it is not listed' {
        $tree = Join-Path $script:base 'tree'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $tree 'x/src/deep'))
        $script:looks = 0
        # Look 3 comes before the list of x/src.
        Mock -ModuleName SoftwareFactory Get-SfCoordinatorClock {
            $script:looks++
            if ($script:looks -eq 3) { [System.IO.Directory]::Move((Join-Path $script:base 'tree/x'), (Join-Path $script:base 'outside')); $null = New-Item -ItemType SymbolicLink -Path (Join-Path $script:base 'tree/x') -Target (Join-Path $script:base 'outside') }
            $script:now0
        }
        InModuleScope SoftwareFactory -Parameters @{ t = $tree; u = $script:now0.AddHours(1) } { param($t, $u) Remove-SfPcTree -Path $t -Until $u } | Should -Match 'became a link'
        $script:looks | Should -Be 3
        [System.IO.Directory]::Exists((Join-Path $script:base 'outside/src/deep')) | Should -BeTrue
    }

    It 'a folder that becomes a link <When> changes nothing outside' -ForEach @(
        @{ When = 'after the refusal of a read-only file'; Hook = 'Get-Item'; ReadOnly = $true }
        @{ When = 'after the read-only mark is gone'; Hook = 'Set-SfPcDiskMarks'; ReadOnly = $false }
    ) {
        $file = Join-Path $script:base 'x/file'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:base 'x'))
        [System.IO.File]::WriteAllText($file, 'keep')
        [System.IO.FileInfo]::new($file).IsReadOnly = $true
        $script:swap = { [System.IO.Directory]::Move((Join-Path $script:base 'x'), (Join-Path $script:base 'outside')); $null = New-Item -ItemType SymbolicLink -Path (Join-Path $script:base 'x') -Target (Join-Path $script:base 'outside') }
        if ($Hook -ceq 'Get-Item') { Mock -ModuleName SoftwareFactory Get-Item { & $script:swap; [pscustomobject]@{ LinkType = $null } } }
        else { Mock -ModuleName SoftwareFactory Set-SfPcDiskMarks { [System.IO.File]::SetAttributes($Path, $Marks); & $script:swap } }
        { InModuleScope SoftwareFactory -Parameters @{ f = $file } { param($f) Remove-SfPcEntry -Path $f -IsFolder $false } } | Should -Throw '*became a link*'
        [System.IO.File]::ReadAllText((Join-Path $script:base 'outside/file')) | Should -BeExactly 'keep'
        [System.IO.FileInfo]::new((Join-Path $script:base 'outside/file')).IsReadOnly | Should -Be $ReadOnly
    }

    It 'a junction in the clone goes, and its target stays' -Skip:(-not $IsWindows) {
        $folder = New-SfTestFolder
        New-SfTestTicket
        $outside = New-SfTestOutside
        $null = New-Item -ItemType Junction -Path (Join-Path $folder 'clone/up') -Target $outside
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
        Assert-SfTestOutside
    }

    It 'an entry name that the system reads as another path is refused: <Name>' -ForEach @(
        @{ Name = '..'; Plain = $false }, @{ Name = '.'; Plain = $false }, @{ Name = '.. '; Plain = $false }, @{ Name = '...'; Plain = $false }
        @{ Name = 'sub/../..'; Plain = $false }, @{ Name = 'sub/file'; Plain = $false }, @{ Name = '.git'; Plain = $true }, @{ Name = 'a b.txt'; Plain = $true }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ d = $script:base; n = $Name } { param($d, $n) Test-SfPcEntryPath -Directory $d -Name $n } | Should -Be $Plain
    }

    It 'the delete of the tree asks for each name: a refused name stays, and is Not known' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        try {
            New-SfTestOddFile -Folder (Join-Path $folder 'clone')
            (Invoke-SfTestCleanup)[0] | Should -Match 'did not delete all of the clone of the worker\. Not known: the command could not delete every file\.'
            @($script:deletes | Where-Object { $_.EndsWith('... ') }).Count | Should -Be 0
            @(Get-SfTestOddFile).Count | Should -Be 1 -Because 'the refused name stays'
        }
        finally { Remove-SfTestOddFile }
    }

    It 'the delete of the worker folder asks for each name too' {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        try {
            New-SfTestOddFile -Folder $folder
            (Invoke-SfTestCleanup)[0] | Should -Match 'did not delete all of the worker folder\. Not known: the command could not delete every file\.'
            @($script:deletes | Where-Object { $_.EndsWith('... ') }).Count | Should -Be 0
            @(Get-SfTestOddFile).Count | Should -Be 1 -Because 'the refused name stays'
        }
        finally { Remove-SfTestOddFile }
    }
}

Describe 'only a folder that the factory made' {
    BeforeEach { Initialize-SfTest }

    It 'stays, and is Not known: <Name>' -ForEach @(
        @{ Name = 'a folder of the old name'; Make = { $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:root 'contoso/target/job-7')) } }
        @{ Name = 'a folder with a name of its own'; Make = { [System.IO.Directory]::Move([System.IO.Path]::GetDirectoryName((Get-SfTestPath)), (Join-Path $script:base 'gone')); $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:root 'notes')); [System.IO.File]::WriteAllText((Join-Path $script:root 'notes/mine.txt'), 'x') } }
        @{ Name = 'another name in the job folder'; Make = { $folder = Get-SfTestPath; [System.IO.Directory]::Move($folder, (Join-Path ([System.IO.Path]::GetDirectoryName($folder)) 'notes')) } }
        @{ Name = 'the names of another job'; Make = { $folder = Get-SfTestPath; $other = Get-SfTestPath -Job 8; $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($other)); [System.IO.Directory]::Move($folder, $other); [System.IO.Directory]::Delete([System.IO.Path]::GetDirectoryName($folder)) } }
        @{ Name = 'no worker-folder.json and no claim file'; Make = { foreach ($file in @([System.IO.Directory]::GetFiles((Get-SfTestPath), 'claim-*')) + (Join-Path (Get-SfTestPath) 'worker-folder.json')) { [System.IO.File]::Delete($file) } } }
        @{ Name = 'a worker-folder.json that is not JSON'; Make = { [System.IO.File]::WriteAllText((Join-Path (Get-SfTestPath) 'worker-folder.json'), '{') } }
        @{ Name = 'a worker-folder.json in a list'; Make = { $file = Join-Path (Get-SfTestPath) 'worker-folder.json'; [System.IO.File]::WriteAllText($file, "[$([System.IO.File]::ReadAllText($file))]") } }
        @{ Name = 'a start record that is no number'; Make = { $file = Join-Path (Get-SfTestPath) 'worker-folder.json'; [System.IO.File]::WriteAllText($file, [System.IO.File]::ReadAllText($file).Replace('100', '"100"')) } }
    ) {
        $null = New-SfTestFolder -NoMark
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        New-SfTestTicket -Job 8 -ClosedDaysAgo 20 -EndedDaysAgo 20
        if ($Name -match 'old name') { [System.IO.Directory]::Delete([System.IO.Path]::GetDirectoryName((Get-SfTestPath)), $true) }
        & $Make
        $before = Get-SfTestTree -Path $script:root
        Invoke-SfTestCleanup | Should -Be @('Not known: the command cannot read what 1 of the folders in the worker root are. They stay.')
        Get-SfTestTree -Path $script:root | Should -BeExactly $before
        $script:reads.Count | Should -Be 0
    }

    It 'a folder of another repository stays, with no read and no line' {
        $folder = New-SfTestFolder -Repository 'contoso/other'
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        (Invoke-SfTestCleanup).Count | Should -Be 0
        $script:reads.Count | Should -Be 0
        [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
    }

    It 'a root that is not there gives no line' {
        (Invoke-SfTestCleanup).Count | Should -Be 0
    }
}

Describe 'a delete that fails or stops' {
    BeforeEach { Initialize-SfTest }

    It 'a worker folder that cannot be listed gives the advice with its name' {
        $folder = New-SfTestFolder -NeverStarted
        Mock -ModuleName SoftwareFactory Get-SfPcFolderEntries { throw 'Access is denied.' }
        $line = InModuleScope SoftwareFactory -Parameters @{ f = $folder } { param($f) Get-SfPcFolderProcessProblem -Folder $f }
        $line | Should -Match '^Not known: the command could not read the worker folder\. If you know that the worker does not run, delete the folder [0-9a-f]{12}/builder-1-[0-9a-f]{8} in the worker root\.$'
    }

    It 'the name of each last file is asked for too: a refused name stays, with the files after it' {
        $folder = New-SfTestFolder
        Mock -ModuleName SoftwareFactory Test-SfPcEntryPath { $Name -cne 'exit.json' }
        $why = InModuleScope SoftwareFactory -Parameters @{ f = $folder; u = $script:now0.AddHours(1) } { param($f, $u) Remove-SfPcWorkerFolder -Path $f -Until $u }
        $why | Should -BeExactly 'Not known: the command could not delete every file.'
        @([System.IO.Directory]::GetFiles($folder) | ForEach-Object { [System.IO.Path]::GetFileName($_) } | Sort-Object) | Should -Be @(('claim-' + 't' * 24 + '00000100'), 'exit.json', 'worker-folder.json')
    }

    It 'a locked file is Not known, the rest goes, and the next run ends it: <What>' -ForEach @(@{ What = 'the clone of the worker'; Days = 1 }, @{ What = 'the worker folder'; Days = 20 }) {
        $folder = New-SfTestFolder
        $other = New-SfTestFolder -Job 8
        New-SfTestTicket -ClosedDaysAgo $Days -EndedDaysAgo $Days
        New-SfTestTicket -Job 8 -ClosedDaysAgo $Days -EndedDaysAgo $Days
        $jobFolder = [System.IO.Path]::GetDirectoryName($folder)
        $script:locked = [regex]::Escape([System.IO.Path]::GetFileName($jobFolder)) + '.*readme\.md$'
        $lines = Invoke-SfTestCleanup
        @($lines | Where-Object { $_ -ceq "Issue 7, builder, round 1: The command did not delete all of $What. Not known: the command could not delete every file. The next run tries again." }).Count | Should -Be 1
        @($lines | Where-Object { $_ -ceq "Issue 8, builder, round 1: The job ticket is closed. The command deleted $What." }).Count | Should -Be 1
        [System.IO.Directory]::Exists((Join-Path $other 'clone')) | Should -BeFalse
        $left = @(Get-ChildItem -LiteralPath $jobFolder -Recurse -Force -File | ForEach-Object { $_.Name })
        $left | Should -Contain 'readme.md'
        $left | Should -Not -Contain 'one'
        $left | Should -Contain 'worker-folder.json'
        $left | Should -Contain 'worker.json'
        # The next run, with the file free.
        $script:locked = '\A\z'
        (Invoke-SfTestCleanup) | Should -Be @("Issue 7, builder, round 1: The job ticket is closed. The command deleted $What.")
        [System.IO.Directory]::Exists($jobFolder) | Should -Be ($Days -eq 1)
        if ($Days -eq 1) { @(Get-ChildItem -LiteralPath $jobFolder -Recurse -Force | Where-Object { $_.Name -match 'clone' }).Count | Should -Be 0 }
    }

    It 'the files that name the folder go last' {
        $null = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $null = Invoke-SfTestCleanup
        @($script:deletes | ForEach-Object { [System.IO.Path]::GetFileName($_) })[-7..-4] | Should -Be @('worker.json', 'exit.json', ('claim-' + 't' * 24 + '00000100'), 'worker-folder.json')
    }

    It 'a delete that stops just after <After> goes ends in the next run: <Case>' -ForEach @(
        # Every file of a worker folder, so each one that a check reads is here.
        # The process id is in use in each case: only the exit code then proves the end.
        foreach ($case in @(
                @{ Case = 'worker.json and an exit code, and another process has the id'; Gone = @(); IdRuns = $true; Exit = $true }
                @{ Case = 'worker.json and no exit code'; Gone = @('exit.json'); IdRuns = $false; Exit = $false }
                @{ Case = 'no worker.json, and an exit code'; Gone = @('worker.json'); IdRuns = $true; Exit = $true }
                @{ Case = 'a worker that never started'; Gone = @('worker.json', 'exit.json', 'run-worker.ps1'); IdRuns = $false; Exit = $false }
            )) {
            foreach ($name in 'readme.md', 'run-worker.ps1', 'worker-command.json', 'worker.log', 'start-record.json', 'worker.json', 'exit.json', ('claim-' + 't' * 24 + '00000100'), 'worker-folder.json') {
                if ($case.Gone -notcontains $name) { $case + @{ After = $name } }
            }
        }
    ) {
        $folder = New-SfTestFolder
        if ($Exit) { [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), '{ "exitCode": 1 }') }
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 100 }')
        foreach ($name in $Gone) { [System.IO.File]::Delete((Join-Path $folder $name)) }
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $script:idRuns['1007'] = $IdRuns
        $script:stopAfter = $After
        $null = Invoke-SfTestCleanup
        $script:stopped | Should -BeTrue
        @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder))).Count | Should -Be 1
        # The denials were shown: the next report has no line for what is left, and none that says Not known.
        @(InModuleScope SoftwareFactory -Parameters @{ r = $script:root; n = $script:repo; g = $script:registry } { param($r, $n, $g) Get-SfPcDenialFolders -Root $r -Repository $n -Registry $g -Until ([DateTimeOffset]::MaxValue) -State @{} }).Count | Should -Be 0
        $script:stopAfter = $null
        $script:stopped = $false
        $lines = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse -Because ($lines -join ' ')
    }

    It 'a locked <Locked> keeps each file that proves the end of the worker, and the next run ends the delete: <Case>' -ForEach @(
        @{ Locked = 'run-worker.ps1'; Case = 'with worker.json'; Gone = ''; Left = @('exit.json', 'run-worker.ps1', 'worker-folder.json', 'worker.json') }
        @{ Locked = 'run-worker.ps1'; Case = 'with no worker.json'; Gone = 'worker.json'; Left = @('exit.json', 'run-worker.ps1', 'worker-folder.json') }
        @{ Locked = 'worker.json'; Case = 'with worker.json'; Gone = ''; Left = @('exit.json', 'worker-folder.json', 'worker.json') }
        @{ Locked = 'exit.json'; Case = 'with worker.json'; Gone = ''; Left = @('exit.json', 'worker-folder.json') }
    ) {
        $folder = New-SfTestFolder
        [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), '{ "exitCode": 1 }')
        if ($Gone) { [System.IO.File]::Delete((Join-Path $folder $Gone)) }
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $script:idRuns['1007'] = $true
        $script:locked = [regex]::Escape($Locked) + '$'
        (Invoke-SfTestCleanup) | Should -Be @('Issue 7, builder, round 1: The command did not delete all of the worker folder. Not known: the command could not delete every file. The next run tries again.')
        $jobFolder = [System.IO.Path]::GetDirectoryName($folder)
        @(Get-ChildItem -LiteralPath $jobFolder -Recurse -Force -File | ForEach-Object { $_.Name } | Where-Object { $_ -notlike 'claim-*' -and $_ -notlike '*.denials-shown' } | Sort-Object) | Should -Be $Left
        $script:locked = '\A\z'
        (Invoke-SfTestCleanup) | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the worker folder.')
        [System.IO.Directory]::Exists($jobFolder) | Should -BeFalse
    }

    It 'a folder with the name <Name> in the worker folder goes too' -ForEach @(@{ Name = 'exit.json' }, @{ Name = 'claim-x' }) {
        $folder = New-SfTestFolder
        [System.IO.File]::Delete((Join-Path $folder $Name))
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder $Name 'deep'))
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'a read-only file goes: git writes its objects read-only' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        [System.IO.FileInfo]::new((Join-Path $folder 'clone/.git/objects/one')).IsReadOnly = $true
        Invoke-SfTestCleanup | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the clone of the worker.')
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
    }

    It 'a read-only file that has another name outside stays, and that name keeps its mark' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        $target = Join-Path (New-SfTestOutside) 'keep.txt'
        $null = New-Item -ItemType HardLink -Path (Join-Path $folder 'clone/shared') -Target $target
        [System.IO.FileInfo]::new($target).IsReadOnly = $true
        (Invoke-SfTestCleanup)[0] | Should -Match 'did not delete all of the clone of the worker\. Not known: the command could not delete every file\.'
        [System.IO.FileInfo]::new($target).IsReadOnly | Should -BeTrue
        Assert-SfTestOutside
    }

    It 'a refused link does not change the marks of its target' {
        $outside = New-SfTestOutside
        $target = Join-Path $outside 'keep.txt'
        [System.IO.FileInfo]::new($target).IsReadOnly = $true
        $link = Join-Path $script:base 'link'
        $null = New-Item -ItemType SymbolicLink -Path $link -Target $target
        $script:locked = 'link$'
        { InModuleScope SoftwareFactory -Parameters @{ l = $link } { param($l) Remove-SfPcEntry -Path $l -IsFolder $false } } | Should -Throw
        [System.IO.FileInfo]::new($target).IsReadOnly | Should -BeTrue
        $script:deletes.Count | Should -Be 1
    }

    It 'a refused link of a kind that PowerShell does not name changes nothing either' {
        $target = Join-Path (New-SfTestOutside) 'keep.txt'
        [System.IO.FileInfo]::new($target).IsReadOnly = $true
        $link = Join-Path $script:base 'link'
        $null = New-Item -ItemType SymbolicLink -Path $link -Target $target
        $script:locked = 'link$'
        Mock -ModuleName SoftwareFactory Get-Item { [pscustomobject]@{ LinkType = $null } }
        { InModuleScope SoftwareFactory -Parameters @{ l = $link } { param($l) Remove-SfPcEntry -Path $l -IsFolder $false } } | Should -Throw '*The file is in use*'
        [System.IO.FileInfo]::new($target).IsReadOnly | Should -BeTrue
        $script:deletes.Count | Should -Be 1
    }

    It 'a refused file that is not read-only is not tried again' {
        $file = Join-Path $script:base 'busy'
        [System.IO.File]::WriteAllText($file, 'x')
        $script:locked = 'busy$'
        { InModuleScope SoftwareFactory -Parameters @{ f = $file } { param($f) Remove-SfPcEntry -Path $f -IsFolder $false } } | Should -Throw
        $script:deletes.Count | Should -Be 1
    }

    It 'a worker folder that is a link is not listed for a delete' {
        $link = Join-Path $script:base 'link'
        $null = New-Item -ItemType SymbolicLink -Path $link -Target (New-SfTestOutside)
        InModuleScope SoftwareFactory -Parameters @{ l = $link; u = $script:now0.AddHours(1) } { param($l, $u) Remove-SfPcWorkerFolder -Path $l -Until $u } | Should -Match 'the path of the worker folder is a link'
        Assert-SfTestOutside
    }

    It 'stops at the time limit of the run, and the next run ends the delete' {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        # 500 seconds passed. Each look at the clock takes 20 more: the limit is 570.
        $script:tick = 20
        $lines = Invoke-SfTestCleanup -Elapsed 440
        $lines[0] | Should -Match 'did not delete all of the worker folder\. Not known: the run reached its time limit'
        $script:tick = 0
        (Invoke-SfTestCleanup)[0] | Should -Match 'The command deleted the worker folder\.'
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'hidden files go too' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        [System.IO.File]::WriteAllText((Join-Path $folder 'clone/.hidden'), 'x')
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
    }

    It 'a lock of another run is Not known, and nothing goes' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        Mock -ModuleName SoftwareFactory Start-Sleep { }
        $held = [System.IO.FileStream]::new((Join-Path $script:root '.folders.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
        try { $lines = Invoke-SfTestCleanup } finally { $held.Dispose() }
        $lines[0] | Should -Match 'Not known: the command could not delete the worker folder'
        [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
    }
}

Describe 'the reads and the time of a run' {
    BeforeEach { Initialize-SfTest }

    It 'a job that is in the list of open issues costs no read' {
        $null = New-SfTestFolder
        New-SfTestTicket -State open
        (Invoke-SfTestCleanup -OpenJobs 7).Count | Should -Be 0
        $script:reads.Count | Should -Be 0
    }

    It 'a job that is open by a fresh read costs one read, not its comments' {
        $null = New-SfTestFolder
        New-SfTestTicket -State open
        $null = Invoke-SfTestCleanup
        $script:reads | Should -Be @('issue 7')
    }

    It 'a folder with no clone that is <Days> days old costs <Reads> reads' -ForEach @(@{ Days = 13.9; Reads = 0 }, @{ Days = 14; Reads = 2 }, @{ Days = -1; Reads = 2 }) {
        $folder = New-SfTestFolder
        New-SfTestTicket
        [System.IO.Directory]::Delete((Join-Path $folder 'clone'), $true)
        Set-SfTestMadeAt -Folder $folder -At $script:now0.AddDays(-$Days)
        (Invoke-SfTestCleanup).Count | Should -Be 0
        $script:reads.Count | Should -Be $Reads
    }

    It 'a folder of today that has its clone is read: the clone waits for no time' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        Set-SfTestMadeAt -Folder $folder -At $script:now0.AddDays(-1)
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
    }

    It 'reads at most 10 job tickets in a run' {
        foreach ($j in 11..22) { $null = New-SfTestFolder -Job $j; New-SfTestTicket -Job $j -State open }
        $lines = Invoke-SfTestCleanup
        $script:reads.Count | Should -Be 10
        $lines[-1] | Should -BeExactly 'The worker folders that wait for the next run: 2.'
    }

    It 'folders that stay block no other, with exactly one hour between the runs: <Count> folders' -ForEach @(@{ Count = 12 }, @{ Count = 20 }, @{ Count = 24 }, @{ Count = 36 }) {
        # Every folder stays: its job ticket is open again. The order is random.
        # The chance that 60 runs leave out one of 36 folders is under 1 in 1 million.
        foreach ($j in 1..$Count) { $null = New-SfTestFolder -Job (100 + $j); New-SfTestTicket -Job (100 + $j) -State open }
        for ($hour = 0; $hour -lt 60 -and @($script:reads | Sort-Object -Unique).Count -lt $Count; $hour++) { $script:clock = $script:now0.AddSeconds(3600 * $hour); $null = Invoke-SfTestCleanup }
        @($script:reads | Sort-Object -Unique).Count | Should -Be $Count
    }

    It 'begins no folder with less than its time left: <Elapsed> seconds' -ForEach @(@{ Elapsed = 510; Reads = 2 }, @{ Elapsed = 511; Reads = 0 }) {
        $null = New-SfTestFolder
        New-SfTestTicket
        $lines = Invoke-SfTestCleanup -Elapsed $Elapsed
        $script:reads.Count | Should -Be $Reads
        if (-not $Reads) { $lines | Should -Be @('The worker folders that wait for the next run: 1.') }
    }
}

Describe 'a start into the folder of an earlier start' {
    BeforeEach { Initialize-SfTest }

    It 'the lock lets no second run in while the first works, and is free after' {
        $null = [System.IO.Directory]::CreateDirectory($script:root)
        InModuleScope SoftwareFactory -Parameters @{ r = $script:root } {
            param($r)
            Mock Start-Sleep { }
            { Invoke-SfPcWithFolderLock -Root $r -Action { Invoke-SfPcWithFolderLock -Root $r -Action { 'two' } } } | Should -Throw 'Not known: another run of the command holds the worker folders.'
            Invoke-SfPcWithFolderLock -Root $r -Action { 'one' } | Should -Be 'one'
        }
    }

    It 'moves the old folder aside, and the clean-up deletes it when its job ticket is closed' {
        $folder = New-SfTestFolder
        $null = New-SfTestFolder -Id 300
        $aside = @([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($folder)) | Where-Object { $_ -match '-old-[0-9a-f]{8}$' })
        $aside.Count | Should -Be 1
        [System.IO.File]::Exists((Join-Path $aside[0] 'worker.log')) | Should -BeTrue
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        Set-SfTestMadeAt -Folder $aside[0] -At $script:now0.AddDays(-30)
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists($aside[0]) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
    }

    It 'throws and changes nothing when <Name>' -ForEach @(
        @{ Name = 'the old process runs'; Set = { $script:alive['1007'] = $true } }
        @{ Name = 'the folder is a link'; Set = { [System.IO.Directory]::Move((Get-SfTestPath), (Join-Path $script:base 'away')); $null = New-Item -ItemType SymbolicLink -Path (Get-SfTestPath) -Target (Join-Path $script:base 'away') } }
    ) {
        $null = New-SfTestFolder
        & $Set
        $before = Get-SfTestTree -Path $script:base
        { New-SfTestFolder -Id 300 } | Should -Throw
        Get-SfTestTree -Path $script:base | Should -BeExactly $before
    }
}

Describe 'a real worker process' {
    BeforeEach { Initialize-SfTest -RealProcess }

    It 'the folder stays while the process runs, also with another start time in worker.json, and the clone goes after it ends' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        $start = [System.Diagnostics.ProcessStartInfo]::new([System.Environment]::ProcessPath)
        foreach ($word in '-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120') { $start.ArgumentList.Add($word) }
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $worker = [System.Diagnostics.Process]::Start($start)
        try {
            $ticks = $worker.StartTime.ToUniversalTime().Ticks
            # The same time, and the time that another process can read for it (Linux).
            foreach ($seen in $ticks, ($ticks + 12345)) {
                [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), "{ ""id"": $($worker.Id), ""startTicks"": $seen }")
                (Invoke-SfTestCleanup)[0] | Should -Match '(The process of the worker still runs|a process with the id of the worker runs).*The worker folder stays\.$'
                [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
            }
        }
        finally { $worker.Kill($true); $ended = $worker.WaitForExit(30000) }
        $ended | Should -BeTrue
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
    }
}

Describe 'the files of the claims (SF-PC-WORKER-FOLDER-MOVE-1)' {
    BeforeEach { Initialize-SfTest }

    It 'a folder that holds only the file of a claim is known, and goes 14 days after its worker ended' {
        $folder = New-SfTestClaimFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $lines = Invoke-SfTestCleanup
        $lines | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the worker folder.')
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'a young folder that holds only the file of a claim costs no read' {
        $null = New-SfTestClaimFolder -DaysAgo 3
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        (Invoke-SfTestCleanup).Count | Should -Be 0
        $script:reads.Count | Should -Be 0
    }

    It 'a folder with the file of a newer claim is the folder of the newer worker: nothing goes before that worker ends' {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $null = New-SfTestClaimFolder -Id 200
        $lines = Invoke-SfTestCleanup
        $lines[0] | Should -Match 'Not known: the command could not read the records of the worker'
        [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
    }

    It 'the file of a claim that comes after the read of the job ticket keeps the folder' {
        $folder = New-SfTestFolder
        New-SfTestTicket
        $script:onIssue = { $null = New-SfTestClaimFolder -Id 200 }
        $lines = Invoke-SfTestCleanup
        $lines[0] | Should -Match 'the worker folder changed while the command read the job ticket'
        [System.IO.File]::Exists((Join-Path $folder 'clone/readme.md')) | Should -BeTrue
    }

    It 'the file of an older claim changes nothing, and a claim file with no names proves nothing' {
        $folder = New-SfTestFolder -Id 100
        $null = New-SfTestClaimFolder -Id 50 -Token ('d' * 32)
        [System.IO.File]::WriteAllText((Join-Path $folder ('claim-' + 'e' * 32)), 'no names')
        New-SfTestTicket -ClosedDaysAgo 1 -EndedDaysAgo 1
        (Invoke-SfTestCleanup)[0] | Should -Match 'The command deleted the clone of the worker'
    }

    It 'a folder whose only claim file gives no names is Not known' {
        $folder = New-SfTestClaimFolder
        [System.IO.File]::WriteAllText((Join-Path $folder ('claim-' + 'c' * 32)), 'no names')
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        (Invoke-SfTestCleanup)[0] | Should -Match 'the command cannot read what 1 of the folders'
        [System.IO.Directory]::Exists($folder) | Should -BeTrue
    }

    It 'a half-deleted folder that holds only claim files is still known: the claim files go after all else' {
        $folder = New-SfTestClaimFolder
        foreach ($name in 'worker.json', 'zz-locked') { [System.IO.File]::WriteAllText((Join-Path $folder $name), 'x') }
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.json'), '{ "id": 5, "startTicks": 5 }')
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $script:locked = 'zz-locked$'
        (Invoke-SfTestCleanup)[0] | Should -Match 'did not delete all of the worker folder'
        $left = @([System.IO.Directory]::GetFiles([System.IO.Path]::GetDirectoryName($folder), '*', [System.IO.SearchOption]::AllDirectories) | ForEach-Object { [System.IO.Path]::GetFileName($_) } | Sort-Object)
        $left | Should -Be @(('claim-' + 'c' * 32), 'worker.json', 'zz-locked')
        $script:locked = '^$'
        (Invoke-SfTestCleanup)[0] | Should -Match 'The command deleted the worker folder'
    }
}

Describe 'an empty folder that a stopped start or a stopped delete left' {
    BeforeEach {
        Initialize-SfTest
        $script:jobFolder = [System.IO.Path]::GetDirectoryName((Get-SfTestPath))
        $script:empty = (Get-SfTestPath) + '-old-0123abcd'
        $null = [System.IO.Directory]::CreateDirectory($script:empty)
    }

    It 'goes with no read of GitHub, and the job folder goes with it' {
        (Invoke-SfTestCleanup) | Should -Be @('Empty worker folders that a stopped run left: the command deleted 1.')
        [System.IO.Directory]::Exists($script:jobFolder) | Should -BeFalse
        [System.IO.Directory]::Exists($script:root) | Should -BeTrue
        $script:reads.Count | Should -Be 0
        $script:deletes | Should -Be @($script:empty, $script:jobFolder)
    }

    It 'goes, and a worker folder beside it stays, with its job folder' {
        $folder = New-SfTestFolder
        New-SfTestTicket -State open
        $before = Get-SfTestTree -Path $folder
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists($script:empty) | Should -BeFalse
        Get-SfTestTree -Path $folder | Should -BeExactly $before
        $script:deletes | Should -Be @($script:empty)
    }

    It 'a start that stops just after it made the folder leaves one that the next run deletes' {
        [System.IO.Directory]::Delete($script:empty)
        $null = New-SfTestFolder
        Mock -ModuleName SoftwareFactory Move-SfPcFolderEntry { throw 'The run stopped.' }
        { New-SfTestFolder -Id 300 } | Should -Throw 'The run stopped.'
        $left = @([System.IO.Directory]::GetDirectories($script:jobFolder, '*-old-*'))
        $left.Count | Should -Be 1
        [System.IO.Directory]::GetFileSystemEntries($left[0]).Count | Should -Be 0
        New-SfTestTicket -State open
        $null = Invoke-SfTestCleanup
        @([System.IO.Directory]::GetDirectories($script:jobFolder)) | Should -Be @((Get-SfTestPath))
    }

    It 'an empty folder with another name stays: <Name>' -ForEach @(
        @{ Name = 'builder-1-0123abcd' }, @{ Name = 'mine' }, @{ Name = 'mine-old-0123abcd' }, @{ Name = 'builder-1-0123abcd-old-0123ABCD' }, @{ Name = 'builder-1-0123abcd-old-0123abcde' }, @{ Name = 'xbuilder-1-0123abcd-old-0123abcd' }
    ) {
        $path = Join-Path $script:jobFolder $Name
        [System.IO.Directory]::Delete($script:empty)
        $null = [System.IO.Directory]::CreateDirectory($path)
        (Invoke-SfTestCleanup).Count | Should -Be 0
        [System.IO.Directory]::Exists($path) | Should -BeTrue
        $script:deletes.Count | Should -Be 0
    }

    It 'stays while a start that runs now moves files into it: the folder is read again under the lock' {
        # The start holds the lock when the list sees the folder empty. The lock is free after its moves.
        $real = InModuleScope SoftwareFactory { ${function:Invoke-SfPcWithFolderLock} }
        $script:realLock = $real
        $script:locks = 0
        Mock -ModuleName SoftwareFactory Invoke-SfPcWithFolderLock {
            $script:locks++
            [System.IO.File]::WriteAllText((Join-Path $script:empty 'worker.log'), 'x')
            & $script:realLock -Root $Root -Action $Action
        }
        (Invoke-SfTestCleanup).Count | Should -Be 0
        $script:locks | Should -Be 1
        [System.IO.File]::Exists((Join-Path $script:empty 'worker.log')) | Should -BeTrue
        $script:deletes.Count | Should -Be 0
    }

    It 'stays, and is Not known, when another run holds the lock' {
        Mock -ModuleName SoftwareFactory Start-Sleep { }
        $lock = [System.IO.FileStream]::new((Join-Path $script:root '.folders.lock'), [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        try { (Invoke-SfTestCleanup) | Should -Be @('Empty worker folders that a stopped run left: Not known. The command could not delete 1. The next run tries again.') }
        finally { $lock.Dispose() }
        [System.IO.Directory]::Exists($script:empty) | Should -BeTrue
    }

    It 'stays, and is Not known, when the system refuses the delete, and the others go' {
        $other = $script:empty -replace 'abcd$', 'ffff'
        $null = [System.IO.Directory]::CreateDirectory($other)
        $script:locked = 'abcd$'
        # The refused one comes first, so a run that ends there leaves the other.
        $script:inOrder = @($script:empty, $other)
        Mock -ModuleName SoftwareFactory Get-Random -ParameterFilter { "$InputObject" -like '*-old-*' } { $script:inOrder; $script:inOrder = @() }
        (Invoke-SfTestCleanup) | Should -Be @('Empty worker folders that a stopped run left: the command deleted 1.', 'Empty worker folders that a stopped run left: Not known. The command could not delete 1. The next run tries again.')
        [System.IO.Directory]::Exists($script:empty) | Should -BeTrue
        [System.IO.Directory]::Exists($other) | Should -BeFalse
    }

    It 'nothing outside goes when <Part> became a link after the list' -ForEach @(@{ Part = 'the job folder' }, @{ Part = 'the empty folder' }) {
        $script:moves = if ($Part -ceq 'the job folder') { $script:jobFolder } else { $script:empty }
        $script:out = Join-Path $script:base 'outside'
        $script:realLock = InModuleScope SoftwareFactory { ${function:Invoke-SfPcWithFolderLock} }
        Mock -ModuleName SoftwareFactory Invoke-SfPcWithFolderLock {
            [System.IO.Directory]::Move($script:moves, $script:out)
            $null = New-Item -ItemType SymbolicLink -Path $script:moves -Target $script:out
            & $script:realLock -Root $Root -Action $Action
        }
        (Invoke-SfTestCleanup)[0] | Should -Match '^Empty worker folders that a stopped run left: Not known\. The command could not delete 1\.'
        [System.IO.Directory]::Exists($script:out) | Should -BeTrue
        if ($Part -ceq 'the job folder') { [System.IO.Directory]::Exists((Join-Path $script:out ([System.IO.Path]::GetFileName($script:empty)))) | Should -BeTrue }
        [System.IO.FileInfo]::new($script:moves).LinkTarget | Should -BeExactly $script:out
        $script:deletes.Count | Should -Be 0
    }

    It 'folders that stay block no other for good' {
        $other = $script:empty -replace 'abcd$', 'ffff'
        $script:paths = @(1..10 | ForEach-Object { (Get-SfTestPath) + ('-old-{0:x8}' -f $_) }) + @($other)
        foreach ($path in $script:paths) { $null = [System.IO.Directory]::CreateDirectory($path) }
        $script:locked = '-old-0000'
        foreach ($run in 1..12) { $null = InModuleScope SoftwareFactory -Parameters @{ r = $script:root; l = $script:paths } { param($r, $l) Remove-SfPcEmptyFolders -Root $r -Paths $l } }
        [System.IO.Directory]::Exists($other) | Should -BeFalse
    }

    It 'at most 10 go in one run, and none in a run with no time left' {
        foreach ($k in 1..11) { $null = [System.IO.Directory]::CreateDirectory((Get-SfTestPath) + ('-old-{0:x8}' -f $k)) }
        (Invoke-SfTestCleanup -Elapsed 511).Count | Should -Be 0
        $script:deletes.Count | Should -Be 0
        (Invoke-SfTestCleanup) | Should -Be @('Empty worker folders that a stopped run left: the command deleted 10.')
        [System.IO.Directory]::GetDirectories($script:jobFolder).Count | Should -Be 2
        (Invoke-SfTestCleanup) | Should -Be @('Empty worker folders that a stopped run left: the command deleted 2.')
    }
}

Describe 'the log of a denied worker goes only after a report (SF-PC-OWN-END-DENIALS-1)' {
    BeforeEach {
        Initialize-SfTest
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $script:waits = 'Issue 7, builder, round 1: The log of the worker stays. No earlier report of this PC says which commands Claude Code denied it. A later run deletes the log after such a report. If this line comes in each run, the command cannot write its marks: make sure that the account can write in the worker root.'
    }

    It 'the mark <Mark> decides: <Goes>' -ForEach @(
        @{ Mark = ''; Goes = $false }, @{ Mark = '.100.denials-shown'; Goes = $true }, @{ Mark = '.100.denials-not-known'; Goes = $true }
        @{ Mark = '.200.denials-shown'; Goes = $false }, @{ Mark = '.0.denials-not-known'; Goes = $false }
    ) {
        $folder = New-SfTestFolder -NoMark
        if ($Mark) { [System.IO.File]::WriteAllText("$folder$Mark", '') }
        $lines = Invoke-SfTestCleanup
        if ($Goes) {
            $lines | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the worker folder.')
            @([System.IO.Directory]::GetFileSystemEntries($script:root) | Where-Object { $_ -notlike '*.folders.lock' }).Count | Should -Be 0
            return
        }
        # The clone goes in each case. The log and each file that names it stay.
        $lines | Should -Be @($script:waits, 'Issue 7, builder, round 1: The job ticket is closed. The command deleted the clone of the worker.')
        foreach ($name in 'worker.log', 'worker-folder.json', 'worker.json') { [System.IO.File]::Exists((Join-Path $folder $name)) | Should -BeTrue }
        [System.IO.Directory]::Exists((Join-Path $folder 'clone')) | Should -BeFalse
        # No silence: each run says it, also with no clone.
        (Invoke-SfTestCleanup) | Should -Be @($script:waits)
        [System.IO.File]::WriteAllText("$folder.100.denials-shown", '')
        (Invoke-SfTestCleanup) | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the worker folder.')
    }

    It 'a folder with no log needs no mark, and neither does a tool that names no denials: <Name>' -ForEach @(@{ Name = 'no log' }, @{ Name = 'another tool' }) {
        $folder = New-SfTestFolder -NoMark
        if ($Name -ceq 'no log') { [System.IO.File]::Delete((Join-Path $folder 'worker.log')) }
        else { @($script:registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-code-pc-builder' })[0]['needs'] = 'copilot-cli' }
        try { (Invoke-SfTestCleanup) | Should -Be @('Issue 7, builder, round 1: The job ticket is closed. The command deleted the worker folder.') }
        finally { $script:registry = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json')) | ConvertFrom-Json -AsHashtable }
    }

    It 'a log that does not say whose it is waits for the mark of its folder' {
        $folder = New-SfTestFolder -NoMark
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        (Invoke-SfTestCleanup)[0] | Should -BeExactly $script:waits
        [System.IO.File]::WriteAllText("$folder.0.denials-not-known", '')
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'the folder that holds only the names of a log in the first folder stays until that log has its mark' {
        # A start that stopped after it moved worker-folder.json.
        $folder = New-SfTestFolder -NoMark
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 100 }')
        $aside = "$folder-old-0000000a"
        $null = [System.IO.Directory]::CreateDirectory($aside)
        [System.IO.File]::Move((Join-Path $folder 'worker-folder.json'), (Join-Path $aside 'worker-folder.json'))
        $null = Invoke-SfTestCleanup
        [System.IO.File]::Exists((Join-Path $aside 'worker-folder.json')) | Should -BeTrue
        [System.IO.File]::Exists((Join-Path $folder 'worker.log')) | Should -BeTrue
        [System.IO.File]::WriteAllText("$folder.100.denials-shown", '')
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'the log of another worker beside it does not keep a folder' {
        $folder = New-SfTestFolder
        $aside = "$folder-old-0000000a"
        [System.IO.Directory]::Move($folder, $aside)
        $new = New-SfTestFolder -Id 300 -NoMark
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists($aside) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $new 'worker.log')) | Should -BeTrue
        # The marks outlive the first folder that goes: another folder of the name is there.
        [System.IO.File]::Exists("$folder.100.denials-shown") | Should -BeTrue
    }

    It 'a delete that stops after start-record.json or worker.log keeps the order, and gives no line of the report: <After>' -ForEach @(@{ After = 'worker.log' }, @{ After = 'start-record.json' }) {
        # The log of worker 100 is in a folder that a newer claim holds, and nothing else names it.
        $folder = New-SfTestFolder
        [System.IO.File]::Delete((Join-Path $folder 'worker-folder.json'))
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 100 }')
        $script:stopAfter = $After
        $null = Invoke-SfTestCleanup
        $script:stopped | Should -BeTrue
        $walk = @(InModuleScope SoftwareFactory -Parameters @{ r = $script:root; n = $script:repo; g = $script:registry } { param($r, $n, $g) Get-SfPcDenialFolders -Root $r -Repository $n -Registry $g -Until ([DateTimeOffset]::MaxValue) -State @{} })
        $walk.Count | Should -Be 0
        $script:stopped = $false
        $script:stopAfter = $null
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::Exists([System.IO.Path]::GetDirectoryName($folder)) | Should -BeFalse
    }

    It 'a locked log keeps start-record.json' {
        $folder = New-SfTestFolder
        [System.IO.File]::WriteAllText((Join-Path $folder 'start-record.json'), '{ "job": 7, "startRecord": 100 }')
        $script:locked = 'worker\.log$'
        $null = Invoke-SfTestCleanup
        @(Get-ChildItem -LiteralPath $script:root -Recurse -File -Filter 'start-record.json').Count | Should -Be 1
    }

    It 'a named pipe is not opened: <File>' -Skip:$IsWindows -ForEach @(@{ File = 'exit.json' }, @{ File = 'worker.json' }, @{ File = 'worker-folder.json' }) {
        $folder = New-SfTestFolder
        [System.IO.File]::Delete((Join-Path $folder $File))
        & mkfifo (Join-Path $folder $File)
        $LASTEXITCODE | Should -Be 0
        # A read of the pipe waits with no end, so the read is in another process with a limit.
        $code = "Import-Module '$script:repoRoot/src/SoftwareFactory/SoftwareFactory.psd1'; & (Get-Module SoftwareFactory) { `$null = Get-SfPcFolderProcessProblem -Folder '$folder'; `$null = Read-SfPcWorkerFolderFile -Root '$script:root' -Folder '$folder' }"
        $run = Start-Process -FilePath ([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) -ArgumentList '-NoProfile', '-EncodedCommand', ([Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($code))) -PassThru
        try { $run.WaitForExit(60000) | Should -BeTrue } finally { if (-not $run.HasExited) { $run.Kill() } }
    }
}

Describe 'the marks of the denial report go with the folders' {
    BeforeEach {
        Initialize-SfTest
        $script:first = Get-SfTestPath
        $script:jobFolder = [System.IO.Path]::GetDirectoryName($script:first)
        $null = [System.IO.Directory]::CreateDirectory($script:jobFolder)
    }

    It 'a mark whose folders are gone goes, with the job folder: <End>' -ForEach @(
        @{ End = '.100.denials-shown' }, @{ End = '.0.denials-not-known' }, @{ End = '-old-0123abcd.0.denials-not-known' }
    ) {
        [System.IO.File]::WriteAllText("$script:first$End", '')
        (Invoke-SfTestCleanup).Count | Should -Be 0
        [System.IO.Directory]::Exists($script:jobFolder) | Should -BeFalse
        [System.IO.Directory]::Exists($script:root) | Should -BeTrue
    }

    It 'a mark stays while a folder of its name is there: <Folder>' -ForEach @(@{ Folder = '' }, @{ Folder = '-old-0123abcd' }) {
        $null = [System.IO.Directory]::CreateDirectory("$script:first$Folder")
        [System.IO.File]::WriteAllText("$script:first$Folder/keep.txt", 'x')
        [System.IO.File]::WriteAllText("$script:first.100.denials-shown", '')
        $null = Invoke-SfTestCleanup
        [System.IO.File]::Exists("$script:first.100.denials-shown") | Should -BeTrue
        $script:deletes.Count | Should -Be 0
    }

    It 'another file stays: <Name>' -ForEach @(@{ Name = 'mine.100.denials-shown' }, @{ Name = 'builder-1-0123abcd.x.denials-shown' }, @{ Name = 'builder-1-0123abcd.1.denials' }, @{ Name = 'builder-1-0123abcd.1.denials-shown.txt' }) {
        [System.IO.File]::WriteAllText((Join-Path $script:jobFolder $Name), '')
        $null = Invoke-SfTestCleanup
        $script:deletes.Count | Should -Be 0
    }

    It 'the mark of a job folder goes when the job folder is gone, and stays before' {
        $mark = "$script:jobFolder.0.denials-not-known"
        [System.IO.File]::WriteAllText($mark, '')
        $null = Invoke-SfTestCleanup
        [System.IO.File]::Exists($mark) | Should -BeTrue
        [System.IO.Directory]::Delete($script:jobFolder)
        $null = Invoke-SfTestCleanup
        [System.IO.File]::Exists($mark) | Should -BeFalse
        [System.IO.Directory]::Exists($script:root) | Should -BeTrue
    }

    It 'the worker root stays, also when the last mark in it goes and no lock file is there' {
        [System.IO.Directory]::Delete($script:jobFolder)
        $mark = "$script:jobFolder.0.denials-not-known"
        [System.IO.File]::WriteAllText($mark, '')
        Mock -ModuleName SoftwareFactory Invoke-SfPcWithFolderLock { & $Action }
        foreach ($file in [System.IO.Directory]::GetFiles($script:root, '*.lock')) { [System.IO.File]::Delete($file) }
        $null = InModuleScope SoftwareFactory -Parameters @{ r = $script:root; j = $script:jobFolder } { param($r, $j) Remove-SfPcLeftMarks -Root $r -Paths $j }
        [System.IO.File]::Exists($mark) | Should -BeFalse
        [System.IO.Directory]::GetFileSystemEntries($script:root).Count | Should -Be 0
    }

    It 'a delete that stops before the marks leaves them, and the next run deletes them' {
        $folder = New-SfTestFolder
        New-SfTestTicket -ClosedDaysAgo 20 -EndedDaysAgo 20
        $script:locked = 'denials-shown$'
        $null = Invoke-SfTestCleanup
        [System.IO.File]::Exists("$folder.100.denials-shown") | Should -BeTrue
        (Invoke-SfTestCleanup) | Should -Be @('Not known: the command could not delete the marks (.denials-shown and .denials-not-known) of 1 worker folders that are gone. The next run tries again.')
        $script:locked = '\A\z'
        (Invoke-SfTestCleanup).Count | Should -Be 0
        [System.IO.Directory]::Exists($script:jobFolder) | Should -BeFalse
    }

    It 'a mark stays when its folder comes back before the lock' {
        [System.IO.File]::WriteAllText("$script:first.100.denials-shown", '')
        $script:realLock = InModuleScope SoftwareFactory { ${function:Invoke-SfPcWithFolderLock} }
        Mock -ModuleName SoftwareFactory Invoke-SfPcWithFolderLock { $null = [System.IO.Directory]::CreateDirectory($script:first); & $script:realLock -Root $Root -Action $Action }
        $null = Invoke-SfTestCleanup
        [System.IO.File]::Exists("$script:first.100.denials-shown") | Should -BeTrue
    }

    It 'the marks of at most 100 folders go in one run, and none in a run with no time left' {
        foreach ($k in 1..101) { [System.IO.File]::WriteAllText((Join-Path $script:jobFolder ('builder-1-{0:x8}.1.denials-shown' -f $k)), '') }
        $null = Invoke-SfTestCleanup -Elapsed 511
        [System.IO.Directory]::GetFiles($script:jobFolder).Count | Should -Be 101
        $null = Invoke-SfTestCleanup
        [System.IO.Directory]::GetFiles($script:jobFolder).Count | Should -Be 1
    }
}

Describe 'one place for the names of worker folders' {
    It '<Name>: <Is>, moved aside: <Aside>' -ForEach @(
        @{ Name = 'builder-1-0123abcd'; Is = $true; Aside = $false; First = 'builder-1-0123abcd' }
        @{ Name = 'security-reviewer-3-0123abcd-old-0123abcd'; Is = $true; Aside = $true; First = 'security-reviewer-3-0123abcd' }
        @{ Name = 'reviewer-4-0123abcd'; Is = $false; Aside = $false; First = 'reviewer-4-0123abcd' }
        @{ Name = 'builder-1-0123abcd-old-0123abcd-old-0123abcd'; Is = $false; Aside = $false; First = 'builder-1-0123abcd-old-0123abcd' }
        @{ Name = 'Builder-1-0123ABCD'; Is = $false; Aside = $false; First = 'Builder-1-0123ABCD' }
        @{ Name = 'xbuilder-1-0123abcd'; Is = $false; Aside = $false; First = 'xbuilder-1-0123abcd' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ n = $Name } { param($n) @((Test-SfPcWorkerFolderName -Name $n), (Test-SfPcWorkerFolderName -Name $n -Aside), (Get-SfPcFirstFolder -Path $n)) } | Should -Be @($Is, $Aside, $First)
    }

    It 'the names that the factory makes fit' {
        InModuleScope SoftwareFactory {
            $made = [System.IO.Path]::GetFileName((Get-SfPcWorkerFolder -Root '/w' -Repository 'contoso/target' -Job 7 -Worker @{ workType = 'x'; kind = 'builder'; round = 1; startCommit = $null }))
            @((Test-SfPcWorkerFolderName -Name $made), (Test-SfPcWorkerFolderName -Name (Get-SfPcAsidePath -Path $made) -Aside))
        } | Should -Be @($true, $true)
    }
}
