#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-COORDINATOR-1: the methods Invoke-SfGitHubRest takes (CLAUDE.md hard rule
# 2). GET and POST as before (SF-BOOTSTRAP-1). The coordinator also needs two
# changes that GET and POST cannot make: the edit of its one status comment
# (PATCH on an issue comment) and the removal of a label from a job ticket
# (DELETE on an issue label). Each is open for that exact path shape only;
# every other method and path pair is refused before gh runs.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # SF-RETRY-1: the boundary waits before a retry and between two writes.
    # No test here sleeps: the wait is mocked for the whole file.
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Invoke-SfGitHubRest: PATCH and DELETE only for the coordinator''s two path shapes' {

    It 'takes GET, POST, PATCH and DELETE as methods, and nothing else (PUT would be a merge)' {
        $cmd = InModuleScope SoftwareFactory { Get-Command Invoke-SfGitHubRest }
        $cmd.Parameters['Method'].Attributes.ValidValues | Sort-Object | Should -Be @('DELETE', 'GET', 'PATCH', 'POST')
    }

    It 'sends <Method> <Path>' -ForEach @(
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/comments/7248866297' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/factory%3Aready' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target.app/issues/12/labels/round%3A1' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path } {
            param($m, $pa)
            Mock gh { $global:LASTEXITCODE = 0; $script:ghArgs = $args; '{}' }
            { Invoke-SfGitHubRest -Method $m -Path $pa -Body @{ body = 'x' } } | Should -Not -Throw
            Should -Invoke gh -Times 1 -Exactly
            ($script:ghArgs -join ' ') | Should -Match "--method $m"
            $script:ghArgs[-1] | Should -BeExactly $pa
        }
    }

    It 'refuses <Method> <Path> before gh runs' -ForEach @(
        # PATCH: only an issue comment, by its number.
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/7' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/7/comments' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/pulls/7' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/git/refs/heads/main' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/comments/7/reactions' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/comments/abc' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/issues/comments/0' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/target/pulls/comments/5' }
        @{ Method = 'PATCH'; Path = 'repos/../target/issues/comments/5' }
        @{ Method = 'PATCH'; Path = 'repos/contoso/../issues/comments/5' }
        @{ Method = 'PATCH'; Path = 'user' }
        # DELETE: only one label of one issue, by its name.
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/labels/factory%3Aready' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/comments/5' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/git/refs/heads/main' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/a/b' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/..' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/7/labels/%2E%2E' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/issues/x/labels/bug' }
        @{ Method = 'DELETE'; Path = 'repos/contoso/target/pulls/7/requested_reviewers' }
        @{ Method = 'DELETE'; Path = 'user' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ m = $Method; pa = $Path } {
            param($m, $pa)
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method $m -Path $pa } | Should -Throw
            Should -Invoke gh -Times 0 -Exactly
        }
    }

    It 'still takes GET and POST on every repository path, as before' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method GET -Path 'repos/contoso/target/issues/7/comments' } | Should -Not -Throw
            { Invoke-SfGitHubRest -Method POST -Path 'repos/contoso/target/issues/7/labels' -Body @{ labels = @('x') } } | Should -Not -Throw
            Should -Invoke gh -Times 2 -Exactly
        }
    }

    It 'refuses PUT, whatever the path: a merge call cannot go through here' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method PUT -Path 'repos/contoso/target/pulls/7/merge' } | Should -Throw
            Should -Invoke gh -Times 0 -Exactly
        }
    }
}
