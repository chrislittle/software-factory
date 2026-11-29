#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-INSTALL-NOVICE-1: Test-SfFactoryReady reads one target and says, for each
# thing the factory needs, Passed, Missing or Not known (design section 13).
# It only reads: the boundary functions are mocked, and every write function
# is mocked to fail the test if it runs. A failed read is Not known, never
# Missing (CLAUDE.md hard rule 13).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    # A target the bootstrap filled, its pull request merged, the labels
    # made, the control issue 42 and the lock issue 43 named.
    $script:readyTarget = InModuleScope SoftwareFactory {
        $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); ghLogin = 'contoso-owner' }
        $plan = New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $false; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude' }
        $files = @{ 'README.md' = "# A`n" }
        foreach ($f in $plan.Files) { $files[$f.path] = $f.text }
        $doc = $files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc['controlIssue'] = 42
        $doc['coordinator'] = @{ lockIssue = 43 }
        $files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @($files.Keys); files = $files; labels = @($plan.Labels | ForEach-Object name); issues = @(); ghLogin = 'contoso-owner' }
    }

    function Invoke-SfReady {
        param($Target, $Protection = @{ State = 'protected'; Reason = $null }, [string]$IssueState = 'found', [switch]$ReadFails)
        InModuleScope SoftwareFactory -Parameters @{ t = $Target; p = $Protection; i = $IssueState; f = [bool]$ReadFails } {
            param($t, $p, $i, $f)
            $script:rt = $t; $script:rp = $p; $script:ri = $i; $script:rf = $f
            Mock Read-SfBootstrapTarget { if ($script:rf) { throw 'GitHub answered HTTP 502 for GET repos/contoso/app.' }; $script:rt }
            Mock Get-SfBranchProtectionState { $script:rp }
            Mock Get-SfIssueState { $script:ri }
            Mock New-SfGitHubLabel { throw 'Test-SfFactoryReady wrote a label.' }
            Mock New-SfBootstrapPullRequest { throw 'Test-SfFactoryReady wrote a pull request.' }
            Mock Invoke-SfGitHubRest { throw "Test-SfFactoryReady called GitHub directly: $Method $Path" }
            $lines = @(Test-SfFactoryReady -Repository 'contoso/app')
            Should -Invoke New-SfGitHubLabel -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPullRequest -Times 0 -Exactly
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly
            $lines
        }
    }

    function Get-SfLine { param($Lines, [string]$Check) @($Lines | Where-Object Check -eq $Check)[0] }
    $script:checks = @('Labels', 'Settings file', 'Work-type registry', 'Control issue', 'CI result job', 'Branch protection', 'Coordinator')
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Test-SfFactoryReady' {

    It 'is a public cmdlet' {
        (Get-Command Test-SfFactoryReady -Module SoftwareFactory).Name | Should -Be 'Test-SfFactoryReady'
    }

    It 'says Passed for each of the seven things on a target that has them' {
        $lines = Invoke-SfReady $script:readyTarget
        @($lines.Check) | Should -Be $script:checks
        foreach ($l in $lines) { $l.Result | Should -Be 'Passed' -Because "$($l.Check): $($l.Detail)" }
        (Get-SfLine $lines 'Coordinator').Detail | Should -Match 'It is not proven'
    }

    It 'says Not known for every thing when the read fails' {
        $lines = Invoke-SfReady $script:readyTarget -ReadFails
        @($lines.Check) | Should -Be $script:checks
        foreach ($l in $lines) { $l.Result | Should -Be 'Not known'; $l.Detail | Should -Match 'HTTP 502' }
    }

    It 'says Missing for what an empty repository lacks, and Not known for what depends on it' {
        $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); ghLogin = 'contoso-owner' }
        $lines = Invoke-SfReady $t -Protection @{ State = 'not-protected'; Reason = $null }
        (Get-SfLine $lines 'Settings file').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'Work-type registry').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'CI result job').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'Branch protection').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'Branch protection').Detail | Should -Match 'Any account with write access can push to it'
        (Get-SfLine $lines 'Labels').Result | Should -Be 'Not known'
        (Get-SfLine $lines 'Control issue').Result | Should -Be 'Not known'
        (Get-SfLine $lines 'Coordinator').Result | Should -Be 'Not known'
    }

    It 'says the branch protection is Not known when the read did not answer' {
        $lines = Invoke-SfReady $script:readyTarget -Protection @{ State = 'not-known'; Reason = 'GitHub answered HTTP 502.' }
        (Get-SfLine $lines 'Branch protection').Result | Should -Be 'Not known'
        (Get-SfLine $lines 'Branch protection').Detail | Should -Match 'HTTP 502'
    }

    It 'says the control issue is <Result> when GitHub says <State>' -ForEach @(
        @{ State = 'missing'; Result = 'Missing' }
        @{ State = 'not-known'; Result = 'Not known' }
    ) {
        (Get-SfLine (Invoke-SfReady $script:readyTarget -IssueState $State) 'Control issue').Result | Should -Be $Result
    }

    It 'says the control issue is Missing when the settings name none' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.controlIssue = $null
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        (Get-SfLine (Invoke-SfReady $t) 'Control issue').Result | Should -Be 'Missing'
    }

    It 'says a label is Missing and names it' {
        $t = $script:readyTarget.Clone(); $t.labels = @($script:readyTarget.labels | Where-Object { $_ -ne 'factory:paused' })
        $line = Get-SfLine (Invoke-SfReady $t) 'Labels'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'factory:paused'
    }

    It 'says the coordinator is Missing when its lock issue is not in the settings' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.Remove('coordinator')
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        $line = Get-SfLine (Invoke-SfReady $t) 'Coordinator'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'lock issue'
    }

    It 'says the coordinator is Missing when only a not-built one is set on, and names it' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $reg = $t.files['.factory/work-types.json'] | ConvertFrom-Json -AsHashtable
        foreach ($e in $reg.workTypes) {
            if ($e.key -eq 'routines-coordinator') { $e.on = $false }
            if ($e.key -eq 'azure-functions-coordinator') { $e.on = $true; $e.ownerAcceptsUnproven = $true }
        }
        $t.files['.factory/work-types.json'] = $reg | ConvertTo-Json -Depth 10
        $line = Get-SfLine (Invoke-SfReady $t) 'Coordinator'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'Not built: Azure Functions app coordinator'
    }

    It 'says the settings file is Missing, with the reason, when the reader refuses it' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $t.files['.factory/settings.json'] = '{"schemaVersion": 1}'
        $line = Get-SfLine (Invoke-SfReady $t) 'Settings file'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'schema version 1'
    }

    It 'says the CI result job is Missing when it does not need every job' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $wf = $t.files['.github/workflows/ci.yml']
        $t.files['.github/workflows/ci.yml'] = $wf -replace '(?m)^  factory-files:', "  extra:`n    runs-on: ubuntu-latest`n    steps:`n      - run: echo x`n  factory-files:"
        (Get-SfLine (Invoke-SfReady $t) 'CI result job').Result | Should -Be 'Missing'
    }
}

Describe 'Get-SfIssueState: the control issue read' {

    It 'reads <Case>' -ForEach @(
        @{ Case = 'an issue as found'; Answer = @{ number = 42 }; Throw = $null; Want = 'found' }
        @{ Case = 'a pull request as missing'; Answer = @{ number = 42; pull_request = @{} }; Throw = $null; Want = 'missing' }
        @{ Case = 'HTTP 404 as missing'; Answer = $null; Throw = 'GitHub answered HTTP 404 for GET repos/contoso/app/issues/42.'; Want = 'missing' }
        @{ Case = 'HTTP 502 as not known'; Answer = $null; Throw = 'GitHub answered HTTP 502 for GET repos/contoso/app/issues/42.'; Want = 'not-known' }
    ) {
        $case = $_
        InModuleScope SoftwareFactory -Parameters @{ c = $case } {
            param($c)
            $script:c = $c
            Mock Invoke-SfGitHubRest { if ($script:c.Throw) { throw $script:c.Throw }; $script:c.Answer }
            Get-SfIssueState -Repository 'contoso/app' -Number 42 | Should -Be $c.Want
            Should -Invoke Invoke-SfGitHubRest -Times 1 -Exactly -ParameterFilter { $Method -eq 'GET' -and $Path -eq 'repos/contoso/app/issues/42' }
        }
    }
}
