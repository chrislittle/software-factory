#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PC-WORKER-CLEAN-ENV-1 (design section 7, How the PC command works): a PC
# worker, and the sign-in read of its tool, run without the environment
# variables of the Claude Code session that runs the PC command.
#
# The process tests start real local processes: pwsh with a short command
# that writes the NAMES of its environment variables to a file, never a
# value, and never Claude Code, gh or git. Every wait has a fixed limit.
#
# The tests plant session variables with example values in this process, and
# put back every variable they touched. The session that runs the tests can
# have real ones (a Claude Code session does): those are saved and put back
# too, and no test reads or writes their values.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:pwsh = [System.Environment]::ProcessPath

    # The planted session variables: one of each kind of the rule.
    $script:plantedGone = [string[]]@(
        'CLAUDECODE', 'CLAUDE_CODE_MESSAGING_SOCKET', 'CLAUDE_CODE_MESSAGING_TOKEN', 'CLAUDE_CODE_SESSION_ID',
        'CLAUDE_CODE_SIMPLE', 'CLAUDE_AGENT_SDK_VERSION', 'CLAUDE_PID', 'CLAUDE_EFFORT', 'CLAUDE_JOB_DIR'
    )
    # Planted variables that the rule keeps: a sign-in name of the
    # CLAUDE_CODE_ family, the endpoint of the tool, a CLAUDE_ name outside
    # the rule, a name that only starts with CLAUDE_PID, and a plain one.
    $script:plantedKept = [string[]]@(
        'CLAUDE_CODE_OAUTH_TOKEN', 'CLAUDE_CODE_USE_BEDROCK', 'CLAUDE_CODE_GIT_BASH_PATH', 'ANTHROPIC_BASE_URL', 'CLAUDE_PREVIEW_EXAMPLE', 'CLAUDE_PIDFILE', 'SF_TEST_KEEP_EXAMPLE'
    )

    function Save-SfTestVariable {
        <# The values of the planted names and of every session variable of this process now, to put back after the test. #>
        $names = @($script:plantedGone + $script:plantedKept) + @(InModuleScope SoftwareFactory { Select-SfPcSessionVariableName -Name @([System.Environment]::GetEnvironmentVariables().Keys) })
        $saved = [ordered]@{}
        foreach ($name in ($names | Sort-Object -Unique)) { $saved[$name] = [System.Environment]::GetEnvironmentVariable($name) }
        $saved
    }
    function Restore-SfTestVariable {
        param($Saved)
        # A name with no value is removed with [NullString]::Value: $null
        # would reach .NET as an empty string, and Windows keeps that.
        foreach ($name in @($Saved.Keys)) {
            if ($null -eq $Saved[$name]) { [System.Environment]::SetEnvironmentVariable($name, [NullString]::Value) }
            else { [System.Environment]::SetEnvironmentVariable($name, $Saved[$name]) }
        }
    }
    function Set-SfTestPlanted {
        foreach ($name in $script:plantedGone + $script:plantedKept) { [System.Environment]::SetEnvironmentVariable($name, "example-$name") }
    }
    function Get-SfTestEnvCommand {
        <# A pwsh command that writes the names of its environment variables, as JSON, to -Path. #>
        param([string]$Path)
        "[System.IO.File]::WriteAllText('$Path', (ConvertTo-Json -Compress -InputObject @([System.Environment]::GetEnvironmentVariables().Keys | ForEach-Object { [string]`$_ })))"
    }
    function Wait-SfTestFile {
        param([string]$Path, [int]$Seconds = 60)
        $until = [DateTime]::UtcNow.AddSeconds($Seconds)
        while (-not [System.IO.File]::Exists($Path) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
        [System.IO.File]::Exists($Path)
    }
    function Read-SfTestNames {
        param([string]$Path)
        [string[]]@([System.IO.File]::ReadAllText($Path) | ConvertFrom-Json)
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the rule: which names are variables of the Claude Code session' {
    It 'removes <Name>' -ForEach @(
        @{ Name = 'CLAUDECODE' }
        @{ Name = 'CLAUDECODE_EXAMPLE' }
        @{ Name = 'CLAUDE_CODE_MESSAGING_SOCKET' }
        @{ Name = 'CLAUDE_CODE_MESSAGING_TOKEN' }
        @{ Name = 'CLAUDE_CODE_SESSION_ID' }
        @{ Name = 'CLAUDE_CODE_HOST_SESSION_ID' }
        @{ Name = 'CLAUDE_CODE_CHILD_SESSION' }
        @{ Name = 'CLAUDE_CODE_SIMPLE' }
        @{ Name = 'CLAUDE_CODE_SDK_HAS_HOST_AUTH_REFRESH' }
        @{ Name = 'CLAUDE_AGENT_SDK_VERSION' }
        @{ Name = 'CLAUDE_PID' }
        @{ Name = 'CLAUDE_EFFORT' }
        @{ Name = 'CLAUDE_JOB_DIR' }
        @{ Name = 'claude_effort' }
        @{ Name = 'claude_job_dir' }
        @{ Name = 'claudecode' }
        @{ Name = 'Claude_Code_Session_Id' }
        @{ Name = 'claude_pid' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ n = $Name } { param($n) Test-SfPcSessionVariableName -Name $n } | Should -BeTrue
    }

    It 'keeps <Name>' -ForEach @(
        @{ Name = 'PATH' }
        @{ Name = 'USERPROFILE' }
        @{ Name = 'HOME' }
        @{ Name = 'ANTHROPIC_API_KEY' }
        @{ Name = 'ANTHROPIC_AUTH_TOKEN' }
        @{ Name = 'ANTHROPIC_BASE_URL' }
        @{ Name = 'CLAUDE_PIDFILE' }
        @{ Name = 'CLAUDE_EFFORT_EXAMPLE' }
        @{ Name = 'CLAUDE_JOB_DIRS' }
        @{ Name = 'CLAUDE_CODE_GIT_BASH_PATH' }
        @{ Name = 'claude_code_git_bash_path' }
        @{ Name = 'CLAUDE_PREVIEW_EXAMPLE' }
        @{ Name = 'CLAUDE_CODEX' }
        @{ Name = 'XCLAUDECODE' }
        @{ Name = 'CLAUDE_AGENT_SDK' }
        @{ Name = '' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ n = $Name } { param($n) Test-SfPcSessionVariableName -Name $n } | Should -BeFalse
    }

    It 'keeps each kept name of the CLAUDE_CODE_ family (20 sign-in names and the Git Bash path), in any case' {
        $names = InModuleScope SoftwareFactory { $script:SfPcKeptVariableNames }
        $names.Count | Should -Be 21
        foreach ($name in $names) {
            $name.StartsWith('CLAUDE_CODE_') | Should -BeTrue
            InModuleScope SoftwareFactory -Parameters @{ n = $name } { param($n) Test-SfPcSessionVariableName -Name $n } | Should -BeFalse -Because "the owner sets $name for his own claude"
            InModuleScope SoftwareFactory -Parameters @{ n = $name.ToLowerInvariant() } { param($n) Test-SfPcSessionVariableName -Name $n } | Should -BeFalse -Because "$name in lower case is the same variable on Windows"
        }
        $names | Should -Contain 'CLAUDE_CODE_OAUTH_TOKEN'
        $names | Should -Contain 'CLAUDE_CODE_USE_BEDROCK'
        $names | Should -Contain 'CLAUDE_CODE_CLIENT_CERT'
        $names | Should -Contain 'CLAUDE_CODE_GIT_BASH_PATH'
    }

    It 'selects the session names of a list, in their order, and an empty list for none' {
        # Each name is its own string: a list given as one object would reach
        # SetEnvironmentVariable as one name of all the names (seen while
        # this item was built).
        $got = @(InModuleScope SoftwareFactory { Select-SfPcSessionVariableName -Name @('PATH', 'CLAUDE_PID', 'CLAUDE_CODE_OAUTH_TOKEN', 'CLAUDECODE', 'ANTHROPIC_BASE_URL', 'CLAUDE_AGENT_SDK_VERSION') })
        $got.Count | Should -Be 3
        foreach ($one in $got) { $one | Should -BeOfType [string] }
        $got | Should -Be @('CLAUDE_PID', 'CLAUDECODE', 'CLAUDE_AGENT_SDK_VERSION')
        @(InModuleScope SoftwareFactory { Select-SfPcSessionVariableName -Name @('PATH', 'HOME') }).Count | Should -Be 0
        @(InModuleScope SoftwareFactory { Select-SfPcSessionVariableName -Name @() }).Count | Should -Be 0
    }
}

Describe 'the worker starts without the session variables (Start-SfPcWorkerProcess, real local processes)' {
    BeforeEach {
        $script:saved = Save-SfTestVariable
        Set-SfTestPlanted
    }
    AfterEach {
        Restore-SfTestVariable -Saved $script:saved
    }

    It 'the tool that the wrapper runs has none of the session names, and keeps PATH and the other names' {
        $folder = Join-Path $TestDrive ('w-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone'))
        $out = Join-Path $folder 'env-names.json'
        $null = InModuleScope SoftwareFactory -Parameters @{ f = $folder; x = $script:pwsh; c = (Get-SfTestEnvCommand -Path $out) } {
            param($f, $x, $c) Start-SfPcWorkerProcess -Folder $f -FilePath $x -Arguments @('-NoProfile', '-NonInteractive', '-Command', $c) -WorkingDirectory (Join-Path $f 'clone')
        }
        Wait-SfTestFile -Path (Join-Path $folder 'exit.json') -Seconds 60 | Should -BeTrue
        ([System.IO.File]::ReadAllText((Join-Path $folder 'exit.json')) | ConvertFrom-Json -AsHashtable).exitCode | Should -Be 0
        $names = Read-SfTestNames -Path $out
        $names.Count | Should -BeGreaterThan 3
        $gone = @($names | Where-Object { InModuleScope SoftwareFactory -Parameters @{ n = $_ } { param($n) Test-SfPcSessionVariableName -Name $n } })
        $gone | Should -BeNullOrEmpty -Because 'the worker gets no variable of the session'
        foreach ($name in $script:plantedGone) { $names | Should -Not -Contain $name }
        foreach ($name in $script:plantedKept) { $names | Should -Contain $name }
        @($names | Where-Object { $_ -ieq 'PATH' }).Count | Should -Be 1
    }

    It 'the PC command keeps its own variables and values after the start' {
        $before = @{}
        foreach ($name in $script:plantedGone + $script:plantedKept) { $before[$name] = [System.Environment]::GetEnvironmentVariable($name) }
        $folder = Join-Path $TestDrive ('w-' + [guid]::NewGuid().ToString('n'))
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'clone'))
        $null = InModuleScope SoftwareFactory -Parameters @{ f = $folder; x = $script:pwsh } {
            param($f, $x) Start-SfPcWorkerProcess -Folder $f -FilePath $x -Arguments @('-NoProfile', '-NonInteractive', '-Command', 'exit 0') -WorkingDirectory (Join-Path $f 'clone')
        }
        foreach ($name in $before.Keys) { [System.Environment]::GetEnvironmentVariable($name) | Should -BeExactly $before[$name] -Because "the start puts $name back" }
        Wait-SfTestFile -Path (Join-Path $folder 'exit.json') -Seconds 60 | Should -BeTrue
    }
}

Describe 'the removal puts every variable back (Invoke-SfPcWithoutSessionVariable)' {
    BeforeEach {
        $script:saved = Save-SfTestVariable
        Set-SfTestPlanted
    }
    AfterEach {
        Restore-SfTestVariable -Saved $script:saved
    }

    It 'the action runs with no session variable, and gives its answer' {
        $got = InModuleScope SoftwareFactory {
            Invoke-SfPcWithoutSessionVariable -Action {
                [pscustomobject]@{
                    Session = @(Select-SfPcSessionVariableName -Name @([System.Environment]::GetEnvironmentVariables().Keys))
                    Token   = [System.Environment]::GetEnvironmentVariable('CLAUDE_CODE_MESSAGING_TOKEN')
                    Kept    = [System.Environment]::GetEnvironmentVariable('CLAUDE_CODE_OAUTH_TOKEN')
                }
            }
        }
        $got.Session.Count | Should -Be 0
        $got.Token | Should -BeNullOrEmpty
        $got.Kept | Should -BeExactly 'example-CLAUDE_CODE_OAUTH_TOKEN'
        foreach ($name in $script:plantedGone) { [System.Environment]::GetEnvironmentVariable($name) | Should -BeExactly "example-$name" }
    }

    It 'puts every variable back when the action throws' {
        { InModuleScope SoftwareFactory { Invoke-SfPcWithoutSessionVariable -Action { throw 'the start failed' } } } | Should -Throw -ExpectedMessage '*the start failed*'
        foreach ($name in $script:plantedGone + $script:plantedKept) { [System.Environment]::GetEnvironmentVariable($name) | Should -BeExactly "example-$name" -Because "the removal puts $name back" }
    }
}

Describe 'the sign-in read runs without the session variables (Invoke-SfPcToolCommand, real local processes)' {
    BeforeEach {
        $script:saved = Save-SfTestVariable
        Set-SfTestPlanted
    }
    AfterEach {
        Restore-SfTestVariable -Saved $script:saved
    }

    It 'the read process has none of the session names, keeps PATH and the other names, and this process keeps its own' {
        $out = Join-Path $TestDrive ('read-env-' + [guid]::NewGuid().ToString('n') + '.json')
        $got = InModuleScope SoftwareFactory -Parameters @{ x = $script:pwsh; c = (Get-SfTestEnvCommand -Path $out) } {
            param($x, $c) Invoke-SfPcToolCommand -FilePath $x -Arguments @('-NoProfile', '-NonInteractive', '-Command', $c) -TimeoutSeconds 60
        }
        $got.ExitCode | Should -Be 0
        $names = Read-SfTestNames -Path $out
        $names.Count | Should -BeGreaterThan 3
        $gone = @($names | Where-Object { InModuleScope SoftwareFactory -Parameters @{ n = $_ } { param($n) Test-SfPcSessionVariableName -Name $n } })
        $gone | Should -BeNullOrEmpty -Because 'the read sees the environment that the worker gets'
        foreach ($name in $script:plantedGone) { $names | Should -Not -Contain $name }
        foreach ($name in $script:plantedKept) { $names | Should -Contain $name }
        @($names | Where-Object { $_ -ieq 'PATH' }).Count | Should -Be 1
        foreach ($name in $script:plantedGone) { [System.Environment]::GetEnvironmentVariable($name) | Should -BeExactly "example-$name" }
    }
}
