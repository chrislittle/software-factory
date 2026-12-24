#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PC-SESSION-VARIABLE-FLAKE-1: the wait of the tests for the exit code of a
# real worker (tests/unit/_WorkerExit.ps1). A failed wait says what it saw.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    . (Join-Path $PSScriptRoot '_WorkerExit.ps1')

    function New-SfTestExitFolder {
        param([AllowNull()][object]$ExitText)
        $folder = Join-Path $TestDrive ('x-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone'))
        if ($null -ne $ExitText) { [System.IO.File]::WriteAllText((Join-Path $folder 'exit.json'), $ExitText) }
        $folder
    }
    # A stand-in worker for the tests that give -IsAlive.
    $script:standIn = [pscustomobject]@{ Id = 4242; StartTicks = [long]1 }
    # The error text of one failed wait, and the seconds it took.
    function Get-SfTestWaitError {
        param([hashtable]$Wait)
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $text = try { $null = Wait-SfTestWorkerExit @Wait; $null } catch { $_.Exception.Message }
        [pscustomobject]@{ Text = $text; Seconds = $watch.Elapsed.TotalSeconds }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the wait for the exit code of a worker (Wait-SfTestWorkerExit)' {
    It 'gives exit code <Code>' -ForEach @(@{ Code = 0 }, @{ Code = 3 }) {
        $folder = New-SfTestExitFolder -ExitText (@{ exitCode = $Code } | ConvertTo-Json)
        Wait-SfTestWorkerExit -Folder $folder -Process $script:standIn -Seconds 0 -IsAlive { $true } | Should -Be $Code
    }

    It 'an exit.json with <What> is not an exit code yet: the wait goes on until the code is there' -ForEach @(
        @{ What = 'no text'; Text = '' }, @{ What = 'half of its text'; Text = '{ "exitC' }, @{ What = 'no field exitCode'; Text = '{}' }
    ) {
        $script:exitFolder = New-SfTestExitFolder -ExitText $Text
        $script:asked = 0
        $code = Wait-SfTestWorkerExit -Folder $script:exitFolder -Process $script:standIn -Seconds 20 -IsAlive {
            $script:asked++
            if ($script:asked -eq 2) { [System.IO.File]::WriteAllText((Join-Path $script:exitFolder 'exit.json'), '{ "exitCode": 7 }') }
            $true
        }
        $code | Should -Be 7
        $script:asked | Should -Be 2
    }

    It 'a worker that writes the code and ends between the two checks gives its code' {
        $script:exitFolder = New-SfTestExitFolder
        Wait-SfTestWorkerExit -Folder $script:exitFolder -Process $script:standIn -Seconds 20 -IsAlive {
            [System.IO.File]::WriteAllText((Join-Path $script:exitFolder 'exit.json'), '{ "exitCode": 5 }')
            $false
        } | Should -Be 5
    }

    It 'a worker that ended with no code fails at once, and the error names the files and the log' {
        $folder = New-SfTestExitFolder
        [System.IO.File]::WriteAllText((Join-Path $folder 'worker.log'), 'a planted log line')
        $got = Get-SfTestWaitError @{ Folder = $folder; Process = $script:standIn; Seconds = 60; IsAlive = { $false } }
        $got.Seconds | Should -BeLessThan 30
        $got.Text | Should -Match '^The worker process ended, and it wrote no exit code\. [0-9.,]+ seconds after'
        $got.Text | Should -Match 'Process id 4242\. Processors: [0-9]+\. Load: '
        $got.Text | Should -Match 'File worker\.log: 18 bytes, written '
        $got.Text | Should -Match 'No exit\.json\.'
        $got.Text | Should -Match 'Text of worker\.log: a planted log line'
    }

    It 'the time limit: the error says that the worker <Words>' -ForEach @(
        @{ Words = 'still runs'; Alive = { $true }; Want = '^There is no exit code at the time limit, and the worker process still runs\. ' }
        @{ Words = 'is Not known, when the check cannot say'; Alive = { $null }; Want = '^There is no exit code at the time limit\. Not known if the worker process runs\. ' }
    ) {
        $got = Get-SfTestWaitError @{ Folder = (New-SfTestExitFolder -ExitText ''); Process = $script:standIn; Seconds = 0.5; IsAlive = $Alive }
        $got.Seconds | Should -BeGreaterOrEqual 0.5
        $got.Text | Should -Match $Want
        $got.Text | Should -Match 'File exit\.json: 0 bytes'
        $got.Text | Should -Match 'No worker\.log\.'
    }

    It 'a real process: this one runs, one with another start time does not, and an id that cannot be read is Not known' {
        $own = [System.Diagnostics.Process]::GetCurrentProcess()
        Test-SfTestWorkerAlive -Process ([pscustomobject]@{ Id = $own.Id; StartTicks = $own.StartTime.ToUniversalTime().Ticks }) | Should -BeExactly $true
        Test-SfTestWorkerAlive -Process ([pscustomobject]@{ Id = $own.Id; StartTicks = [long]1 }) | Should -BeExactly $false
        Test-SfTestWorkerAlive -Process ([pscustomobject]@{ Id = 'no id'; StartTicks = [long]1 }) | Should -Be $null
    }

    It 'a real worker that is stopped before its end: the wait fails long before its limit' {
        $folder = New-SfTestExitFolder
        $proc = InModuleScope SoftwareFactory -Parameters @{ f = $folder; x = [System.Environment]::ProcessPath } {
            param($f, $x) Start-SfPcWorkerProcess -Folder $f -FilePath $x -Arguments @('-NoProfile', '-NonInteractive', '-Command', 'Start-Sleep -Seconds 120') -WorkingDirectory (Join-Path $f 'clone')
        }
        InModuleScope SoftwareFactory -Parameters @{ i = $proc.Id; s = $proc.StartTicks } { param($i, $s) Stop-SfPcWorkerProcess -Id $i -StartTicks $s } | Should -BeExactly 'stopped'
        $got = Get-SfTestWaitError @{ Folder = $folder; Process = $proc; Seconds = 60 }
        $got.Seconds | Should -BeLessThan 50
        $got.Text | Should -Match '^The worker process ended, and it wrote no exit code\.'
        $got.Text | Should -Match 'File run-worker\.ps1: '
    }
}
