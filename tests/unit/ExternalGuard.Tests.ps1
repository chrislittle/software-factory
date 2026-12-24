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

    It 'blocks git.exe as it blocks git' {
        # A folder that does not exist: a broken guard never reaches GitHub.
        { & 'git.exe' ls-remote (Join-Path $TestDrive 'no-such-remote') 2>$null } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git ls-remote' reached a real remote*"
        & 'git.exe' rev-parse --is-inside-work-tree | Should -Be 'true'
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

    It 'blocks a git command whose second word reaches a remote: git <Line>' -ForEach @(
        @{ Line = 'remote update';                 Call = 'remote update' }
        @{ Line = 'remote prune origin';           Call = 'remote prune' }
        @{ Line = 'remote show origin';            Call = 'remote show' }
        @{ Line = 'submodule update --remote';     Call = 'submodule update' }
        @{ Line = 'archive --remote=<gone> HEAD';  Call = 'archive --remote' }
        @{ Line = 'fetch-pack <gone> main';        Call = 'fetch-pack' }
        @{ Line = 'send-pack <gone> main';         Call = 'send-pack' }
    ) {
        # SF-GATES-2. A new repository whose origin does not exist, as above.
        $gone = Join-Path $TestDrive 'no-such-remote'
        $repo = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        git init -q $repo
        git -C $repo remote add origin $gone
        $callArgs = @('-C', $repo) + @($Line -split ' ' | ForEach-Object { $_ -replace '<gone>', $gone })
        { git @callArgs 2>$null } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git $Call' reached a real remote*"
    }

    It 'blocks a git command whose words come in one list' {
        # PowerShell gives each item of the list to git as its own word.
        $words = @('ls-remote', (Join-Path $TestDrive 'no-such-remote'))
        { git $words 2>$null } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git ls-remote' reached a real remote*"
    }

    It 'blocks a remote verb that comes after <What>' -ForEach @(
        # SF-GATES-2, the review: PowerShell drops a $null word, so real git
        # reads the verb after it. The first shared rule read $null as a verb
        # that it does not know, and it let these calls through.
        @{ What = 'a $null word';                    Words = { param($repo) , @($null, 'ls-remote', 'origin') } }
        @{ What = 'an option value and a $null word'; Words = { param($repo) , @('-C', $repo, $null, 'ls-remote', 'origin') } }
        @{ What = 'a list with a $null word in it';  Words = { param($repo) , @('-C', $repo, @($null, 'ls-remote'), 'origin') } }
        @{ What = 'an empty list';                   Words = { param($repo) , @(@(), 'ls-remote', 'origin') } }
        # git refuses an empty word, but a PowerShell that passes arguments in
        # the old way (PSNativeCommandArgumentPassing Legacy) drops it.
        @{ What = 'an empty word';                   Words = { param($repo) , @('', 'ls-remote', 'origin') } }
        # And -C with an empty value is a real option of git.
        @{ What = 'an option with an empty value';   Words = { param($repo) , @('-C', '', 'ls-remote', 'origin') } }
        @{ What = 'a $null word and an option with an empty value'; Words = { param($repo) , @($null, '-C', '', 'ls-remote', 'origin') } }
        @{ What = '--attr-source and its value';     Words = { param($repo) , @('--attr-source', 'HEAD', 'ls-remote', 'origin') } }
        @{ What = '--shallow-file and its value';    Words = { param($repo) , @('--shallow-file', 'x', 'ls-remote', 'origin') } }
    ) {
        $gone = Join-Path $TestDrive 'no-such-remote'
        $repo = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        git init -q $repo
        git -C $repo remote add origin $gone
        $callArgs = & $Words $repo
        Push-Location $repo
        try { { git @callArgs 2>$null } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git ls-remote' reached a real remote*" }
        finally { Pop-Location }
    }

    It 'blocks git $null ls-remote, written out' {
        $gone = Join-Path $TestDrive 'no-such-remote'
        { git $null ls-remote $gone 2>$null } | Should -Throw -ExpectedMessage "*EXTERNAL-GUARD: 'git ls-remote' reached a real remote*"
        git $null -C $PSScriptRoot $null rev-parse --is-inside-work-tree | Should -Be 'true'
    }

    It 'runs the local git commands that share a word with a blocked one' {
        $repo = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        git init -q $repo
        git -C $repo remote add origin ../no-such-remote
        git -C $repo remote | Should -Be 'origin'
        (git -C $repo remote -v)[0] | Should -BeLike 'origin*no-such-remote*'
        git -C $repo submodule status
        $LASTEXITCODE | Should -Be 0
        git -C $PSScriptRoot archive --format=tar -o (Join-Path $TestDrive 'x.tar') HEAD ./Boundary.Tests.ps1
        $LASTEXITCODE | Should -Be 0
        Join-Path $TestDrive 'x.tar' | Should -Exist
    }

    It 'git -C:<folder> with a remote command reaches no remote, so the guard needs no rule for it' {
        # MEASURED 2026-12-24, git 2.43.0 on Linux: git refuses the option
        # before it reads a command. This test measures the git and the
        # PowerShell of the machine that runs it. The origin is a real folder
        # here, so a git that accepted the option would exit with 0.
        $origin = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $repo = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        git init -q $origin
        git init -q $repo
        git -C $repo remote add origin $origin
        $real = (Get-Command git -CommandType Application | Select-Object -First 1).Source
        & $real -C $repo ls-remote origin
        $LASTEXITCODE | Should -Be 0
        $out = @(& $real -C:$repo ls-remote origin 2>&1)
        $LASTEXITCODE | Should -Not -Be 0
        "$($out[0])" | Should -BeLike 'unknown option: -C:*'
        # Through the guard, PowerShell drops "-C:" when the function passes
        # its arguments on, so git reads the folder as its command.
        $out = @(git -C:$repo ls-remote origin 2>&1)
        $LASTEXITCODE | Should -Not -Be 0
        "$($out[0])" | Should -BeLike '*is not a git command*'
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
