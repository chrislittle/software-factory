# Make an unmocked external call fail as a TEST error, loudly, naming the call
# that escaped.
#
# Tests never call GitHub, Azure or Claude (CLAUDE.md hard rules 2 and 7). In
# an earlier project nothing enforced the same rule at first: one new call
# in a step sent 22 existing tests straight to the real service, and they
# failed with HTTP 404s from it, not from a mock.
#
# The failure that matters is not the noise. A test can PASS because a real
# call succeeded, so the suite reports "verified" having verified nothing - and
# the next escaped call in this repository could be a merge or a label write on
# a real repository.
#
# HOW: each blocked name becomes a GLOBAL FUNCTION that throws. PowerShell looks
# up a function before a cmdlet or an application of the same name, and module
# code sees the global scope, so the module's own calls land here too. A test's
# own Mock of a boundary function still wins inside its block.
#
# WHAT THIS CANNOT BLOCK: a .NET call ([System.Net.Http.HttpClient]) or a call
# through a full path to an executable. tests/unit/Boundary.Tests.ps1 refuses
# those in src/ by reading the code.
#
# Call Block-SfExternalCalls in a test file's BeforeAll, AFTER every
# Import-Module, and Unblock-SfExternalCalls in its AfterAll.
#
# Not named *.Tests.ps1 on purpose: Pester discovers only test files.

function Get-SfBlockedCommand {
    <#
        The names the guard blocks. git is blocked only for its network verbs.
        claude and copilot are the tools of the PC workers: the PC command
        reads the sign-in of claude (SF-PC-TOOL-SIGNIN-1), and its boundary
        function finds the tool through Get-Command, so it meets these too.
    #>
    @(
        'gh', 'gh.exe', 'az', 'az.cmd', 'curl', 'curl.exe', 'wget',
        'Invoke-RestMethod', 'Invoke-WebRequest', 'Invoke-AzRestMethod',
        'git', 'claude', 'claude.exe', 'claude.cmd', 'copilot', 'copilot.exe', 'copilot.cmd'
    )
}

function Get-SfExternalGuardBody {
    <#
        The body that stands in for one blocked command: it throws a test error
        that names the command. "Something called out" is not actionable;
        "gh escaped its mocks" is.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    if ($Name -eq 'git') {
        # Local git is a fact source for tests (git ls-files). Only the verbs
        # that reach a remote are blocked.
        return {
            # The verb is the first word that is neither an option nor the
            # value of an option that takes one: in "git -C dir push" the
            # verb is push, not dir (found by the SF-SCAFFOLD-1 review).
            $verb = $null
            $skipNext = $false
            foreach ($a in $args) {
                if ($skipNext) { $skipNext = $false; continue }
                if ($a -isnot [string]) { continue }
                if ($a -cin '-C', '-c', '--git-dir', '--work-tree', '--namespace', '--super-prefix', '--config-env') { $skipNext = $true; continue }
                if ($a -like '-*') { continue }
                $verb = $a
                break
            }
            if ($verb -in 'push', 'fetch', 'pull', 'clone', 'ls-remote', 'remote-https') {
                throw "EXTERNAL-GUARD: 'git $verb' reached a real remote. Unit tests never call GitHub (CLAUDE.md hard rule 2) - mock the boundary function in src/SoftwareFactory/Private/external/."
            }
            $real = Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1
            & $real.Source @args
        }
    }
    [scriptblock]::Create(@"
throw "EXTERNAL-GUARD: '$Name' reached the real service. Unit tests never call GitHub, Azure or Claude (CLAUDE.md hard rule 2) - mock the boundary function in src/SoftwareFactory/Private/external/. A test that reaches the service can PASS because the call succeeded, which means the suite verified nothing."
"@)
}

function Block-SfExternalCalls {
    <#
    .SYNOPSIS
        Make every blocked command a global function that throws a test error,
        plus every Az cmdlet the session can see.
    #>
    [CmdletBinding()]
    param()
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($n in Get-SfBlockedCommand) { $names.Add($n) }
    # Az cmdlets, when the Az module is installed on this machine: found by
    # their noun, never listed by hand, so a new one is blocked too.
    foreach ($c in @(Get-Command -Noun 'Az*' -ErrorAction SilentlyContinue | Where-Object CommandType -in 'Cmdlet', 'Function')) {
        if ($c.Name -ne 'Get-AzContext') { $names.Add($c.Name) }
    }
    foreach ($n in ($names | Sort-Object -Unique)) {
        Set-Item -Path "function:global:$n" -Value (Get-SfExternalGuardBody -Name $n)
    }
    # Get-AzContext reads the local session only, but a test that passes only
    # because somebody is signed in has verified nothing. Every machine looks
    # like one that is not signed in.
    Set-Item -Path 'function:global:Get-AzContext' -Value { $null }
    $global:SfExternalGuardNames = @($names | Sort-Object -Unique) + 'Get-AzContext'
}

function Unblock-SfExternalCalls {
    <# Remove the functions Block-SfExternalCalls made, and only those. #>
    [CmdletBinding()]
    param()
    # MEASURED: Remove-Item on "function:global:<name>" removes nothing and
    # says nothing. The plain path finds the global function through the scope
    # chain, because this function defines none of these names.
    foreach ($n in @($global:SfExternalGuardNames)) {
        if ($n -and (Test-Path -LiteralPath "function:$n")) { Remove-Item -LiteralPath "function:$n" }
    }
    Remove-Variable -Name SfExternalGuardNames -Scope Global -ErrorAction SilentlyContinue
}
