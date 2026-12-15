#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PC-WORKER-EXIT-RACE-1: the check that a worker process on the PC still
# runs (Select-SfPcWorkerProcess, under Test-SfPcWorkerProcess). A process
# that ends while the check reads it is not running: the answer is $null,
# never an error. Before the fix, a process that ended between the read of
# HasExited and the read of StartTime made the check throw. CI on Linux hit
# it on main on 2026-12-15, and the status script then said Not known for a
# worker that had ended.
#
# The tests give the function a stand-in for a .NET Process: no process
# starts, and nothing leaves this process.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    # A stand-in process. -Exited gives HasExited for each read, in order;
    # the last value repeats. -Start is the start time, or 'throw' when the
    # read throws as .NET does for a process that ended.
    function New-SfFakeProcess {
        param([bool[]]$Exited, $Start, [switch]$RefreshThrows)
        $fake = [pscustomobject]@{ Id = 4242; Reads = 0; Disposed = $false; Refreshed = $false; RefreshThrows = [bool]$RefreshThrows }
        $fake | Add-Member -MemberType NoteProperty -Name ExitedList -Value $Exited
        $fake | Add-Member -MemberType NoteProperty -Name StartValue -Value $Start
        $fake | Add-Member -MemberType ScriptProperty -Name HasExited -Value {
            $i = [Math]::Min($this.Reads, $this.ExitedList.Count - 1)
            $this.Reads++
            $this.ExitedList[$i]
        }
        $fake | Add-Member -MemberType ScriptProperty -Name StartTime -Value {
            if ($this.StartValue -eq 'throw') { throw [System.InvalidOperationException]::new('No process is associated with this object.') }
            $this.StartValue
        }
        $fake | Add-Member -MemberType ScriptMethod -Name Refresh -Value {
            $this.Refreshed = $true
            if ($this.RefreshThrows) { throw [System.ComponentModel.Win32Exception]::new(5, 'Access is denied.') }
        }
        $fake | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.Disposed = $true }
        $fake
    }
    $script:started = [DateTime]::new(2026, 12, 15, 14, 0, 0, [DateTimeKind]::Utc)
    $script:ticks = $script:started.Ticks
    function Invoke-SfSelect {
        param($Process, [long]$Ticks = $script:ticks)
        InModuleScope SoftwareFactory -Parameters @{ p = $Process; t = $Ticks } { param($p, $t) Select-SfPcWorkerProcess -Process $p -StartTicks $t }
    }
}

Describe 'Select-SfPcWorkerProcess: a process that ends while it is read' {
    It 'a process that has ended at the first read is not running' {
        $p = New-SfFakeProcess -Exited @($true) -Start $script:started
        Invoke-SfSelect -Process $p | Should -BeNullOrEmpty
        $p.Disposed | Should -BeTrue
    }

    It 'a process that ends before its start time is read is not running, never an error (the race CI hit)' {
        $p = New-SfFakeProcess -Exited @($false, $true) -Start 'throw'
        { Invoke-SfSelect -Process $p } | Should -Not -Throw
        $p = New-SfFakeProcess -Exited @($false, $true) -Start 'throw'
        Invoke-SfSelect -Process $p | Should -BeNullOrEmpty
        $p.Refreshed | Should -BeTrue
        $p.Disposed | Should -BeTrue
    }

    It 'a process that ends and gives no start time is not running, never an error' {
        $p = New-SfFakeProcess -Exited @($false, $true) -Start $null
        { Invoke-SfSelect -Process $p } | Should -Not -Throw
        $p = New-SfFakeProcess -Exited @($false, $true) -Start $null
        Invoke-SfSelect -Process $p | Should -BeNullOrEmpty
    }

    It 'a process that still runs and whose start time cannot be read throws, so the caller says Not known' {
        $p = New-SfFakeProcess -Exited @($false) -Start 'throw'
        { Invoke-SfSelect -Process $p } | Should -Throw
        $p.Disposed | Should -BeTrue
    }

    It 'a process whose state cannot be read again after Refresh throws, so the caller says Not known, never not running' {
        # Review round 1: the catch around Refresh and the second HasExited
        # is the rule that keeps "cannot read" unknown. Without this test,
        # that catch could say "ended" and no test would fail.
        $p = New-SfFakeProcess -Exited @($false) -Start $null -RefreshThrows
        { Invoke-SfSelect -Process $p } | Should -Throw '*start time*'
        $p.Refreshed | Should -BeTrue
        $p.Disposed | Should -BeTrue
    }

    It 'a process that still runs and gives no start time throws, so the caller says Not known' {
        $p = New-SfFakeProcess -Exited @($false) -Start $null
        { Invoke-SfSelect -Process $p } | Should -Throw '*start time*'
    }
}

Describe 'Select-SfPcWorkerProcess: the start time names the worker' {
    It 'a running process that started at the recorded time is the worker' {
        $p = New-SfFakeProcess -Exited @($false) -Start $script:started
        $got = Invoke-SfSelect -Process $p
        $got | Should -Not -BeNullOrEmpty
        $got.Id | Should -Be 4242
        $p.Disposed | Should -BeFalse
    }

    It 'a running process that started at another time is not the worker: its id was used again' {
        $p = New-SfFakeProcess -Exited @($false) -Start $script:started.AddSeconds(1)
        Invoke-SfSelect -Process $p | Should -BeNullOrEmpty
        $p.Disposed | Should -BeTrue
    }
}
