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

    It 'refuses a tool it has no read for' {
        { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool copilot } } | Should -Throw
    }
}

Describe 'the external-call guard covers the read of the sign-in' {

    It 'an unmocked read meets the guard, and names claude' {
        { InModuleScope SoftwareFactory { Read-SfPcToolSignIn -Tool claude } } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'claude' reached the real service*"
    }

    It 'the guard blocks <_>' -ForEach @('claude', 'claude.exe', 'copilot', 'copilot.exe') {
        $name = $_
        { & $name 'auth' 'status' } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: '$name' reached the real service*"
    }
}
