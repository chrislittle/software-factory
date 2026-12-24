#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-PC-TOOL-SIGNIN-1 (design section 7, How the PC command works): before
# the claim, the PC command asks the tool of the work type if it is signed in.
#
# What is proven here, for the parts of the check:
# - the tool of a work type comes from the field needs of its registry entry:
#   claude is checked; copilot-cli and every other value are not;
# - the answer of claude auth status: loggedIn false is signed out, loggedIn
#   true with exit code 0 is signed in, and everything else is Not known;
# - the words of the report line for signed out and for Not known;
# - the boundary function runs a real local process with no window and an
#   empty standard input, gives its exit code and output, and stops it at its
#   time limit;
# - the external-call guard of the tests covers the boundary function: an
#   unmocked read throws the guard's error, and never reaches claude.
#
# The command itself (no claim, no clone, no start script) is proven in
# PcWorkerStart.Tests.ps1, with its model of one target.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    $script:pwsh = [System.Environment]::ProcessPath
    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))

    function Get-SfTestEntry {
        param([string]$Key)
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        @($doc.workTypes | Where-Object { $_.key -ceq $Key })[0]
    }
    function Invoke-SfTestState {
        param($Read)
        InModuleScope SoftwareFactory -Parameters @{ r = $Read } { param($r) ConvertFrom-SfPcToolSignIn -Read $r }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the tool of a PC work type (Get-SfPcWorkerTool)' {

    It 'the entry <Key> (needs <Needs>) gives <Tool>' -ForEach @(
        @{ Key = 'claude-code-pc-builder'; Needs = 'claude'; Tool = 'claude' }
        @{ Key = 'claude-reviewer'; Needs = 'claude'; Tool = 'claude' }
        @{ Key = 'copilot-cli-pc-builder'; Needs = 'copilot-cli'; Tool = $null }
    ) {
        $entry = Get-SfTestEntry -Key $Key
        $entry.needs | Should -BeExactly $Needs
        $got = InModuleScope SoftwareFactory -Parameters @{ e = $entry } { param($e) Get-SfPcWorkerTool -Entry $e }
        if ($null -eq $Tool) { $got | Should -BeNullOrEmpty } else { $got | Should -BeExactly $Tool }
    }

    It 'needs <Needs> names no tool to check' -ForEach @(
        @{ Needs = 'copilot-cli' }, @{ Needs = 'copilot-plan' }, @{ Needs = 'copilot-coding-agent' }, @{ Needs = 'azure' }, @{ Needs = 'none' }, @{ Needs = 'Claude' }
    ) {
        $entry = Get-SfTestEntry -Key 'claude-code-pc-builder'
        $entry.needs = $Needs
        InModuleScope SoftwareFactory -Parameters @{ e = $entry } { param($e) Get-SfPcWorkerTool -Entry $e } | Should -BeNullOrEmpty
    }

    It 'an entry with no needs (a registry of version 1) names no tool' {
        $entry = Get-SfTestEntry -Key 'claude-code-pc-builder'
        $entry.Remove('needs')
        InModuleScope SoftwareFactory -Parameters @{ e = $entry } { param($e) Get-SfPcWorkerTool -Entry $e } | Should -BeNullOrEmpty
    }
}

Describe 'the program name of a PC work type (Get-SfPcWorkerProgramName)' {

    It 'needs <Needs> gives <Program>' -ForEach @(
        @{ Needs = 'claude'; Program = 'claude' }
        @{ Needs = 'copilot-cli'; Program = 'copilot' }
    ) {
        $entry = Get-SfTestEntry -Key 'claude-code-pc-builder'
        $entry.needs = $Needs
        InModuleScope SoftwareFactory -Parameters @{ e = $entry } { param($e) Get-SfPcWorkerProgramName -Entry $e } | Should -BeExactly $Program
    }

    It 'needs <Needs> names no program on the PC' -ForEach @(
        @{ Needs = 'copilot-plan' }, @{ Needs = 'copilot-coding-agent' }, @{ Needs = 'azure' }, @{ Needs = 'none' }, @{ Needs = 'Claude' }, @{ Needs = 'Copilot-CLI' }
    ) {
        $entry = Get-SfTestEntry -Key 'claude-code-pc-builder'
        $entry.needs = $Needs
        InModuleScope SoftwareFactory -Parameters @{ e = $entry } { param($e) Get-SfPcWorkerProgramName -Entry $e } | Should -BeNullOrEmpty
    }

    It 'an entry with no needs names no program' {
        $entry = Get-SfTestEntry -Key 'claude-code-pc-builder'
        $entry.Remove('needs')
        InModuleScope SoftwareFactory -Parameters @{ e = $entry } { param($e) Get-SfPcWorkerProgramName -Entry $e } | Should -BeNullOrEmpty
    }
}

Describe 'the report line of the program (Get-SfPcToolProgramLine)' {

    It 'a batch file: <Name>, <Kind>' -ForEach @(
        @{ Name = 'claude'; Kind = 'builder' }
        @{ Name = 'copilot'; Kind = 'reviewer' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ n = $Name; k = $Kind } { param($n, $k) Get-SfPcToolProgramLine -Name $n -State batch -Kind $k } |
            Should -BeExactly "The $Name command on this PC is a batch file (.cmd or .bat). A batch file cuts the brief at its first line break, so the command starts no $Kind."
    }

    It 'Not known' {
        InModuleScope SoftwareFactory { Get-SfPcToolProgramLine -Name copilot -State not-known -Kind builder } |
            Should -BeExactly 'Not known: the command found no program file and no PowerShell script for the copilot command on this PC. It starts no builder.'
    }

    It 'a program or a script gives no line: <State>' -ForEach @(@{ State = 'program' }, @{ State = 'script' }) {
        InModuleScope SoftwareFactory -Parameters @{ s = $State } { param($s) Get-SfPcToolProgramLine -Name claude -State $s -Kind builder } | Should -BeNullOrEmpty
    }
}

Describe 'the answer of claude auth status (ConvertFrom-SfPcToolSignIn)' {

    It 'loggedIn true with exit code 0 is signed in (the shape measured with Claude Code 2.1.319)' {
        # The fields of the measured answer, with example values: the command
        # reads only loggedIn.
        $out = [ordered]@{ loggedIn = $true; authMethod = 'claude.ai'; apiProvider = 'firstParty'; email = 'owner@example.com'; orgName = 'contoso' } | ConvertTo-Json
        Invoke-SfTestState -Read ([pscustomobject]@{ ExitCode = 0; Output = $out }) | Should -BeExactly 'signed-in'
    }

    It 'loggedIn false is signed out, with exit code <Code>' -ForEach @(@{ Code = 0 }, @{ Code = 1 }) {
        Invoke-SfTestState -Read ([pscustomobject]@{ ExitCode = $Code; Output = '{ "loggedIn": false, "authMethod": "none" }' }) | Should -BeExactly 'signed-out'
    }

    It 'is Not known: <Name>' -ForEach @(
        @{ Name = 'the read failed'; Read = $null }
        @{ Name = 'loggedIn true with exit code 1'; Read = [pscustomobject]@{ ExitCode = 1; Output = '{ "loggedIn": true }' } }
        @{ Name = 'no output'; Read = [pscustomobject]@{ ExitCode = 0; Output = '' } }
        @{ Name = 'output that is not JSON'; Read = [pscustomobject]@{ ExitCode = 0; Output = 'You are signed in.' } }
        @{ Name = 'output of spaces only'; Read = [pscustomobject]@{ ExitCode = 0; Output = '   ' } }
        @{ Name = 'no output field'; Read = [pscustomobject]@{ ExitCode = 0 } }
        @{ Name = 'a JSON list'; Read = [pscustomobject]@{ ExitCode = 0; Output = '[ true ]' } }
        @{ Name = 'a JSON list of one answer'; Read = [pscustomobject]@{ ExitCode = 0; Output = '[ { "loggedIn": true } ]' } }
        @{ Name = 'no loggedIn field'; Read = [pscustomobject]@{ ExitCode = 0; Output = '{ "authMethod": "claude.ai" }' } }
        @{ Name = 'loggedIn as the text true'; Read = [pscustomobject]@{ ExitCode = 0; Output = '{ "loggedIn": "true" }' } }
        @{ Name = 'loggedIn as the number 1'; Read = [pscustomobject]@{ ExitCode = 0; Output = '{ "loggedIn": 1 }' } }
        @{ Name = 'loggedIn null'; Read = [pscustomobject]@{ ExitCode = 0; Output = '{ "loggedIn": null }' } }
    ) {
        Invoke-SfTestState -Read $Read | Should -BeExactly 'not-known'
    }
}

Describe 'the report line of the sign-in (Get-SfPcToolSignInLine)' {

    It 'signed out: <Kind>' -ForEach @(
        @{ Kind = 'builder'; Words = 'The claude command on this PC is not signed in. Sign in, and the next run starts the builder.' }
        @{ Kind = 'reviewer'; Words = 'The claude command on this PC is not signed in. Sign in, and the next run starts the reviewer.' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind } { param($k) Get-SfPcToolSignInLine -Tool claude -State signed-out -Kind $k } | Should -BeExactly $Words
    }

    It 'Not known' {
        InModuleScope SoftwareFactory { Get-SfPcToolSignInLine -Tool claude -State not-known -Kind builder } |
            Should -BeExactly 'Not known: the command could not read the sign-in of the claude command on this PC. It starts no builder.'
    }

    It 'signed in gives no line' {
        InModuleScope SoftwareFactory { Get-SfPcToolSignInLine -Tool claude -State signed-in -Kind builder } | Should -BeNullOrEmpty
    }
}

Describe 'the read of the sign-in on this PC (the boundary, real local processes)' {

    It 'gives the exit code and the output of the process' {
        $got = InModuleScope SoftwareFactory -Parameters @{ p = $script:pwsh } {
            param($p) Invoke-SfPcToolCommand -FilePath $p -Arguments @('-NoProfile', '-NonInteractive', '-Command', 'Write-Output ''{"loggedIn": false}''; exit 3') -TimeoutSeconds 60
        }
        $got.ExitCode | Should -Be 3
        $got.Output.Trim() | Should -BeExactly '{"loggedIn": false}'
    }

    It 'gives the tool an empty standard input: a read of the keyboard ends at once' {
        $got = InModuleScope SoftwareFactory -Parameters @{ p = $script:pwsh } {
            param($p) Invoke-SfPcToolCommand -FilePath $p -Arguments @('-NoProfile', '-NonInteractive', '-Command', '$text = [Console]::In.ReadToEnd(); Write-Output "read [$text]"') -TimeoutSeconds 60
        }
        $got.ExitCode | Should -Be 0
        $got.Output.Trim() | Should -BeExactly 'read []'
    }

    It 'stops a process that does not end in its time limit, and throws' {
        $marker = Join-Path $TestDrive ('alive-' + [guid]::NewGuid().ToString('n') + '.txt')
        $began = [DateTime]::UtcNow
        {
            InModuleScope SoftwareFactory -Parameters @{ p = $script:pwsh; m = $marker } {
                param($p, $m) Invoke-SfPcToolCommand -FilePath $p -Arguments @('-NoProfile', '-NonInteractive', '-Command', "[System.IO.File]::WriteAllText('$m', [string]`$PID); Start-Sleep -Seconds 120") -TimeoutSeconds 3
            }
        } | Should -Throw -ExpectedMessage '*did not end within 3 seconds*'
        ([DateTime]::UtcNow - $began).TotalSeconds | Should -BeLessThan 60
        [System.IO.File]::Exists($marker) | Should -BeTrue
        $id = [int][System.IO.File]::ReadAllText($marker)
        $until = [DateTime]::UtcNow.AddSeconds(15)
        while ((Get-Process -Id $id -ErrorAction SilentlyContinue) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
        Get-Process -Id $id -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'starts the process with no window and no shell (read from the code of the boundary function)' {
        # A window on the owner's screen cannot be seen from a test on every
        # system, so the settings that prevent it are read from the parsed
        # function body.
        $file = Join-Path $script:repoRoot 'src/SoftwareFactory/Private/external/PcToolSignInProcess.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
        $fn = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -ceq 'Invoke-SfPcToolCommand' }, $true))
        $fn.Count | Should -Be 1
        $assigns = @($fn[0].Body.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true) | ForEach-Object { ($_.Extent.Text -replace '\s+', ' ') })
        $assigns | Should -Contain '$start.CreateNoWindow = $true'
        $assigns | Should -Contain '$start.UseShellExecute = $false'
        $assigns | Should -Contain '$start.RedirectStandardInput = $true'
    }

    It 'the read asks for JSON: claude auth status --json, with a time limit' {
        Mock -ModuleName SoftwareFactory Get-Command { [pscustomobject]@{ CommandType = [System.Management.Automation.CommandTypes]::Application; Source = 'example-claude'; Name = 'claude' } } -ParameterFilter { $Name -ceq 'claude' }
        Mock -ModuleName SoftwareFactory Invoke-SfPcToolCommand { [pscustomobject]@{ ExitCode = 0; Output = '{ "loggedIn": true }' } }
        $got = InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude }
        $got.ExitCode | Should -Be 0
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfPcToolCommand -Times 1 -Exactly -ParameterFilter {
            $FilePath -ceq 'example-claude' -and (@($Arguments) -join ' ') -ceq 'auth status --json' -and $TimeoutSeconds -eq 30
        }
    }

    It 'a tool that is not on PATH throws: the command reads it as Not known' {
        Mock -ModuleName SoftwareFactory Get-Command { throw 'The term claude is not recognized.' } -ParameterFilter { $Name -ceq 'claude' }
        Mock -ModuleName SoftwareFactory Invoke-SfPcToolCommand { throw 'must not run' }
        { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } } | Should -Throw
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfPcToolCommand -Times 0 -Exactly
    }

    It 'never runs the tool in this process: a PowerShell <Type> named claude throws, and nothing runs' -ForEach @(
        @{ Type = 'Function' }, @{ Type = 'Alias' }, @{ Type = 'Cmdlet' }
    ) {
        # Review finding of 2026-12-08: a claude that is not a program file ran
        # in this process, with no time limit and no closed standard input.
        $script:mockKind = [System.Management.Automation.CommandTypes]$Type
        Mock -ModuleName SoftwareFactory Get-Command { [pscustomobject]@{ CommandType = $script:mockKind; Source = ''; Name = 'claude' } } -ParameterFilter { $Name -ceq 'claude' -and -not $CommandType }
        Mock -ModuleName SoftwareFactory Invoke-SfPcToolCommand { throw 'must not run' }
        { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } } | Should -Throw -ExpectedMessage "*is a PowerShell $Type, not a program file*"
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfPcToolCommand -Times 0 -Exactly
    }
}

Describe 'the program of a tool on this PC (Resolve-SfPcToolProgram, real files on a planted PATH)' {
    BeforeAll {
        function New-SfTestToolFolder {
            <#
                A folder with planted files for claude. Each prints the JSON of
                an answer, so a test can tell which file ran:
                -Script signed-out: claude.ps1 prints loggedIn false.
                -Script sleep: claude.ps1 writes ps1-ran.txt and sleeps 40
                seconds, as the review planted it.
                -Batch: claude.cmd prints loggedIn true and writes cmd-ran.txt
                (Windows).
                -Program: an executable file claude that prints loggedIn true
                (not Windows: a test cannot plant a program file there).
            #>
            param([string]$Script = '', [switch]$Batch, [switch]$Program)
            $dir = Join-Path $TestDrive ('path-' + [guid]::NewGuid().ToString('n'))
            $null = [System.IO.Directory]::CreateDirectory($dir)
            $marker = Join-Path $dir 'ps1-ran.txt'
            switch ($Script) {
                'signed-out' { [System.IO.File]::WriteAllText((Join-Path $dir 'claude.ps1'), "[System.IO.File]::WriteAllText('$marker', 'ran'); Write-Output '{`"loggedIn`": false}'") }
                'sleep' { [System.IO.File]::WriteAllText((Join-Path $dir 'claude.ps1'), "[System.IO.File]::WriteAllText('$marker', [string]`$PID); Start-Sleep -Seconds 40") }
            }
            if ($Batch) {
                $cmdMarker = Join-Path $dir 'cmd-ran.txt'
                [System.IO.File]::WriteAllText((Join-Path $dir 'claude.cmd'), "@echo ran> `"$cmdMarker`"`r`n@echo {`"loggedIn`": true}`r`n")
            }
            if ($Program) {
                $file = Join-Path $dir 'claude'
                [System.IO.File]::WriteAllText($file, "#!/bin/sh`necho '{`"loggedIn`": true}'`n")
                & chmod +x $file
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
        function Get-SfTestState {
            param($Read)
            InModuleScope SoftwareFactory -Parameters @{ r = $Read } { param($r) ConvertFrom-SfPcToolSignIn -Read $r }
        }
    }

    # Not on Windows: the planted program is a shell script with no extension,
    # and Windows does not run such a file as a program.
    It 'a program file gives its full path, as a program' -Skip:$IsWindows {
        $dir = New-SfTestToolFolder -Program
        $got = Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Resolve-SfPcToolProgram -Name claude } }
        $got.Kind | Should -BeExactly 'program'
        $got.Path | Should -BeExactly (Join-Path $dir 'claude')
        $read = Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } }
        Get-SfTestState -Read $read | Should -BeExactly 'signed-in'
    }

    # On Windows only: only Windows runs a .cmd or a .bat file.
    It 'a <Ext> file gives its full path, as a batch file, and the read of one line runs it' -Skip:(-not $IsWindows) -ForEach @(@{ Ext = '.cmd' }, @{ Ext = '.bat' }) {
        $dir = New-SfTestToolFolder -Batch
        if ($Ext -ceq '.bat') { Move-Item -LiteralPath (Join-Path $dir 'claude.cmd') -Destination (Join-Path $dir 'claude.bat') }
        $got = Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Resolve-SfPcToolProgram -Name claude } }
        $got.Kind | Should -BeExactly 'batch'
        $got.Path | Should -BeExactly (Join-Path $dir "claude$Ext")
        $read = Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } }
        Get-SfTestState -Read $read | Should -BeExactly 'signed-in'
    }

    It 'a claude.ps1 found first (an npm install) gives the script itself, and the read runs the script as its own process, never the .cmd' {
        # Re-review finding of 2026-12-08: the .cmd file cuts a brief at its
        # first line break, so the script that PowerShell finds first is the
        # one both the read and the worker run.
        $dir = New-SfTestToolFolder -Script signed-out -Batch:$IsWindows
        $got = Invoke-SfTestOnPath -Dir $dir -Action {
            (Get-Command -Name claude | Select-Object -First 1).CommandType | Should -Be 'ExternalScript' -Because 'PowerShell finds the script first, as the review measured'
            InModuleScope SoftwareFactory { Resolve-SfPcToolProgram -Name claude }
        }
        $got.Kind | Should -BeExactly 'script'
        $got.Path | Should -BeExactly (Join-Path $dir 'claude.ps1')
        $read = Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } }
        Get-SfTestState -Read $read | Should -BeExactly 'signed-out'
        [System.IO.File]::Exists((Join-Path $dir 'ps1-ran.txt')) | Should -BeTrue
        [System.IO.File]::Exists((Join-Path $dir 'cmd-ran.txt')) | Should -BeFalse
    }

    It 'a script found first keeps its own path: a program file of the same name later on PATH is another install, and never runs' {
        $first = New-SfTestToolFolder -Script signed-out
        $later = if ($IsWindows) { New-SfTestToolFolder -Batch } else { New-SfTestToolFolder -Program }
        $both = $first + [System.IO.Path]::PathSeparator + $later
        $got = Invoke-SfTestOnPath -Dir $both -Action { InModuleScope SoftwareFactory { Resolve-SfPcToolProgram -Name claude } }
        $got.Kind | Should -BeExactly 'script'
        $got.Path | Should -BeExactly (Join-Path $first 'claude.ps1')
        $read = Invoke-SfTestOnPath -Dir $both -Action { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } }
        Get-SfTestState -Read $read | Should -BeExactly 'signed-out'
    }

    It 'the read of a script runs pwsh -NoProfile -NonInteractive -File with the script, through the time limit' {
        Mock -ModuleName SoftwareFactory Resolve-SfPcToolProgram { [pscustomobject]@{ Path = '/example/bin/claude.ps1'; Kind = 'script' } }
        Mock -ModuleName SoftwareFactory Invoke-SfPcToolCommand { [pscustomobject]@{ ExitCode = 0; Output = '{ "loggedIn": true }' } }
        $null = InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude }
        $script:wantPwsh = [System.Environment]::ProcessPath
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfPcToolCommand -Times 1 -Exactly -ParameterFilter {
            $FilePath -ceq $script:wantPwsh -and (@($Arguments) -join ' ') -ceq '-NoProfile -NonInteractive -File /example/bin/claude.ps1 auth status --json' -and $TimeoutSeconds -eq 30
        }
    }

    It 'a script that hangs is stopped at the time limit: the read throws, and the script process ends' {
        $dir = New-SfTestToolFolder -Script sleep
        $began = [DateTime]::UtcNow
        { Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } } } | Should -Throw -ExpectedMessage '*did not end within 30 seconds*'
        ([DateTime]::UtcNow - $began).TotalSeconds | Should -BeLessThan 39
        $marker = Join-Path $dir 'ps1-ran.txt'
        [System.IO.File]::Exists($marker) | Should -BeTrue
        $id = [int][System.IO.File]::ReadAllText($marker)
        $until = [DateTime]::UtcNow.AddSeconds(15)
        while ((Get-Process -Id $id -ErrorAction SilentlyContinue) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
        Get-Process -Id $id -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'no claude on PATH throws' {
        $dir = New-SfTestToolFolder
        { Invoke-SfTestOnPath -Dir $dir -Action { InModuleScope SoftwareFactory { Resolve-SfPcToolProgram -Name claude } } } | Should -Throw
    }

    It 'refuses a tool it has no read for' {
        { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool copilot } } | Should -Throw
    }
}

Describe 'the external-call guard covers the read of the sign-in' {

    It 'an unmocked read meets the guard: the guard''s claude function is no program file, so nothing runs' {
        # The read never runs a PowerShell command in this process (review
        # finding of 2026-12-08), so the guard's function is not called: the
        # resolver finds it first and refuses it. With no guard, the read
        # would find the real program, or none: both fail this test.
        Mock -ModuleName SoftwareFactory Invoke-SfPcToolCommand { throw 'must not run' }
        { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } } | Should -Throw -ExpectedMessage '*claude command on this PC is a PowerShell Function, not a program file*'
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfPcToolCommand -Times 0 -Exactly
    }

    It 'the guard blocks <_>' -ForEach @('claude', 'claude.exe', 'claude.cmd', 'copilot', 'copilot.exe', 'copilot.cmd') {
        $name = $_
        { & $name 'auth' 'status' } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: '$name' reached the real service*"
    }
}
