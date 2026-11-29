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
        @{ Args = '-C . push' ;          A = @('-C', '.', 'push', 'origin') ;          Verb = 'push' }
        @{ Args = '-c k=v ls-remote' ;   A = @('-c', 'x.y=z', 'ls-remote', 'origin') ; Verb = 'ls-remote' }
        @{ Args = '--git-dir d fetch' ;  A = @('--git-dir', '.git', 'fetch') ;        Verb = 'fetch' }
    ) {
        # The review of SF-SCAFFOLD-1 measured these reaching GitHub when the
        # verb was read as the first word that does not start with a dash.
        { git @A } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git $Verb' reached a real remote*"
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
