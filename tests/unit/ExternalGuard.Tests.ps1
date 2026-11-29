#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# The external-call guard is itself a check, so it gets one: each blocked
# command must throw the guard's test error, local git must still work, and
# Unblock must leave nothing behind for the next test file.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    Block-SfExternalCalls
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the external-call guard' {

    It 'blocks <_>, naming it' -ForEach @('gh', 'az', 'curl', 'Invoke-RestMethod', 'Invoke-WebRequest', 'Invoke-AzRestMethod') {
        $name = $_
        { & $name 'anything' } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: '$name' reached the real service*"
    }

    It 'blocks the git verbs that reach a remote: <_>' -ForEach @('push', 'fetch', 'pull', 'clone', 'ls-remote') {
        $verb = $_
        { git $verb 'origin' } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git $verb' reached a real remote*"
    }

    It 'blocks a network verb after an option that takes a value: <Args>' -ForEach @(
        @{ Args = '-C dir push' ;            Verb = 'push' }
        @{ Args = '-c k=v -C dir ls-remote' ; Verb = 'ls-remote' }
        @{ Args = '--git-dir d fetch' ;      Verb = 'fetch' }
    ) {
        # The review of SF-SCAFFOLD-1 measured these reaching GitHub when the
        # verb was read as the first word that does not start with a dash.
        #
        # Each call points at a new local repository whose origin is a folder
        # that does not exist. When the guard is broken (a mutation check), the
        # call runs real git and fails on that folder: it never reaches GitHub.
        # MEASURED: the first version of this test used the working copy, and
        # its mutation check pushed the branch to GitHub.
        $repo = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        git init -q $repo
        git -C $repo remote add origin (Join-Path $TestDrive 'no-such-remote')
        $callArgs = switch ($Verb) {
            'push'      { @('-C', $repo, 'push', 'origin') }
            'ls-remote' { @('-c', 'x.y=z', '-C', $repo, 'ls-remote', 'origin') }
            'fetch'     { @('--git-dir', (Join-Path $repo '.git'), 'fetch', 'origin') }
        }
        { git @callArgs 2>$null } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git $Verb' reached a real remote*"
    }

    It 'still runs local git, which the gates read' {
        $out = git rev-parse --is-inside-work-tree
        $out | Should -Be 'true'
        git -C $PSScriptRoot rev-parse --is-inside-work-tree | Should -Be 'true'
    }

    It 'makes Get-AzContext answer nothing, so no test depends on a sign-in' {
        Get-AzContext | Should -BeNullOrEmpty
    }

    It 'a module function that calls gh meets the guard too' {
        # Module code sees the global scope, which is the reason the guard
        # uses global functions.
        $mod = New-Module -Name SfGuardProbe -ScriptBlock { function Invoke-SfGuardProbe { gh api user } } | Import-Module -PassThru
        try {
            { Invoke-SfGuardProbe } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'gh'*"
        }
        finally { Remove-Module $mod }
    }
}

Describe 'Unblock-SfExternalCalls' {

    It 'removes every function the guard made, and only those' {
        Set-Item -Path 'function:global:Sf-NotTheGuards' -Value { 'kept' }
        try {
            Unblock-SfExternalCalls
            Test-Path 'function:global:gh' | Should -BeFalse
            Test-Path 'function:global:git' | Should -BeFalse
            Test-Path 'function:global:Get-AzContext' | Should -BeFalse
            Test-Path 'function:global:Sf-NotTheGuards' | Should -BeTrue
        }
        finally {
            Remove-Item 'function:global:Sf-NotTheGuards'
            Block-SfExternalCalls
        }
    }
}
