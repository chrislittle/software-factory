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
        $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
        $plan = New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $false; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude'; acceptUnproven = @('routines-coordinator', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') }
        $files = @{ 'README.md' = "# A`n" }
        foreach ($f in $plan.Files) { $files[$f.path] = $f.text }
        $doc = $files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc['controlIssue'] = 42
        $doc['coordinator'] = @{ lockIssue = 43 }
        # SF-READY-PROOF-1: a ready target has a reviewer GitHub App of its
        # own for the reviewer and the security reviewer. The bootstrap
        # writes the owner's login there (the case further down).
        $doc['trustedSources'] = @(@($doc['trustedSources'] | Where-Object { $_['kind'] -cnotin 'reviewer', 'securityReviewer' }) +
            @{ kind = 'reviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' } +
            @{ kind = 'securityReviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' } +
            # SF-DECIDER-SOURCE-1: and a decider GitHub App of its own.
            @{ kind = 'decider'; login = 'contoso-decider[bot]'; performedViaGitHubApp = 'contoso-decider' })
        $files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        # SF-WORKTYPE-SCRIPTS-1: a ready target has the start, status and
        # stop script of each work type. The bootstrap writes none yet
        # (tests/unit/WorkerScripts.Tests.ps1 holds that case).
        $scripts = @(foreach ($e in @(($files['.factory/work-types.json'] | ConvertFrom-Json -AsHashtable)['workTypes'])) { $e['scripts']['start'], $e['scripts']['status'], $e['scripts']['stop'] })
        # SF-STRANGER-RUNS-1: a private target needs no limit on comments
        # (StrangerRuns.Tests.ps1 holds the public cases).
        @{ repository = 'contoso/app'; defaultBranch = 'main'; private = $true; hasCommits = $true; paths = @($files.Keys) + $scripts; files = $files; labels = @($plan.Labels | ForEach-Object name); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
    }

    function Invoke-SfReady {
        # SF-WORKER-ADMIN-TOKEN-1: -Admin is the answer of the read of the
        # account that gh uses (Get-SfWorkerAdminState).
        param($Target, $Protection = @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'merge-app'; AppId = 23456 } }, [string]$IssueState = 'found', [switch]$ReadFails, $Admin = @{ State = 'no-admin'; Reason = '' })
        InModuleScope SoftwareFactory -Parameters @{ t = $Target; p = $Protection; i = $IssueState; f = [bool]$ReadFails; a = $Admin } {
            param($t, $p, $i, $f, $a)
            $script:rt = $t; $script:rp = $p; $script:ri = $i; $script:rf = $f; $script:ra = $a
            Mock Read-SfBootstrapTarget { if ($script:rf) { throw 'GitHub answered HTTP 502 for GET repos/contoso/app.' }; $script:rt }
            Mock Get-SfBranchProtectionState { $script:rp }
            Mock Get-SfIssueState { $script:ri }
            Mock Get-SfWorkerAdminState { if ($script:ra -is [string]) { throw $script:ra }; $script:ra }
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
    $script:checks = @('Labels', 'Settings file', 'Work-type registry', 'Control issue', 'CI result job', 'Branch protection', 'Coordinator', 'Work-type scripts', 'Reviewer identity', 'Reviewer source', 'Decider identity', 'Merge identity', 'Copilot start', 'Merge environment', 'Comment limit', 'Worker admin rights')

    function Set-SfReadySources {
        <# A copy of the ready target whose settings file has these trusted sources (and owners). #>
        param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Sources, [string[]]$Owners)
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.trustedSources = @($Sources)
        if ($Owners) { $doc.owners = @($Owners) }
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        $t
    }
    # SF-FAIL-BEFORE-PASS-AFTER-1: what the Settings file line says when the file has no testRecord section.
    $script:testRecordOff = 'The test record check is off: the file has no testRecord section. The guard does not check that a new test fails on the merge base.'
    # SF-GAMING-REVIEW-1: what the line says when gamingCheck is not true.
    $script:gamingOff = 'The gaming check is off: the file does not set gamingCheck to true. The guard does not ask for the gaming answer of the review.'
    $script:gamingOn = 'The gaming check is on: the guard refuses a merge whose review does not say "solves the problem" for the head commit.'
    $script:coordinatorSource = @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
    $script:appReviewer = @{ kind = 'reviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
    $script:appSecurity = @{ kind = 'securityReviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
    # SF-DECIDER-SOURCE-1: the end of each Missing line of the decider identity.
    $script:deciderGo = 'Make a decider GitHub App of its own. The factory''s docs/owner-actions.md, action 16, gives the steps.'
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'Test-SfFactoryReady' {

    It 'is a public cmdlet' {
        (Get-Command Test-SfFactoryReady -Module SoftwareFactory).Name | Should -Be 'Test-SfFactoryReady'
    }

    It 'says Passed for each thing on a target that has them' {
        $lines = Invoke-SfReady $script:readyTarget
        @($lines.Check) | Should -Be $script:checks
        # SF-REVIEWER-SOURCE-MATCH-1: no target can have both reviewer lines
        # Passed today. The line Reviewer identity needs a reviewer GitHub App
        # as the source, and no reviewer posts as one yet (SF-REVIEWER-APP-1).
        foreach ($l in @($lines | Where-Object Check -CNE 'Reviewer source')) { $l.Result | Should -Be 'Passed' -Because "$($l.Check): $($l.Detail)" }
        (Get-SfLine $lines 'Reviewer source').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'Reviewer source').Detail | Should -Match 'SF-REVIEWER-APP-1'
        (Get-SfLine $lines 'Coordinator').Detail | Should -Match 'It is not proven'
    }

    It 'says Not known for every thing when the read fails' {
        $lines = Invoke-SfReady $script:readyTarget -ReadFails
        @($lines.Check) | Should -Be $script:checks
        foreach ($l in $lines) { $l.Result | Should -Be 'Not known'; $l.Detail | Should -Match 'HTTP 502' }
    }

    It 'says Missing for what an empty repository lacks, and Not known for what depends on it' {
        $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
        $lines = Invoke-SfReady $t -Protection @{ State = 'not-protected'; Reason = $null }
        (Get-SfLine $lines 'Settings file').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'Work-type registry').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'CI result job').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'Branch protection').Result | Should -Be 'Missing'
        (Get-SfLine $lines 'Branch protection').Detail | Should -Match 'Any account with write access can push to it'
        (Get-SfLine $lines 'Labels').Result | Should -Be 'Not known'
        (Get-SfLine $lines 'Control issue').Result | Should -Be 'Not known'
        (Get-SfLine $lines 'Coordinator').Result | Should -Be 'Not known'
        (Get-SfLine $lines 'Work-type scripts').Result | Should -Be 'Not known'
        (Get-SfLine $lines 'Reviewer source').Result | Should -Be 'Not known'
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

    It 'SR-02: says branch protection is Missing, and names each rule, when the rules do not have all three' {
        $lines = Invoke-SfReady $script:readyTarget -Protection ([ordered]@{ State = 'incomplete'; Reason = $null; Missing = @('a pull request before each merge', 'the status check CI result', 'a block on force pushes') })
        $line = Get-SfLine $lines 'Branch protection'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -BeExactly 'main has a branch rule. The rule does not have these: a pull request before each merge, the status check CI result, a block on force pushes. Add them to a branch rule of main.'
    }

    It 'says branch protection is Passed, with what the rules require, when they have all three' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget) 'Branch protection'
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -BeExactly 'main is protected. Its rules require a pull request and the status check CI result, and they block force pushes.'
    }

    It 'SF-READY-BYPASS-1: says branch protection is Missing, and names the bypass, when an account can bypass the rules' {
        $lines = Invoke-SfReady $script:readyTarget -Protection ([ordered]@{ State = 'incomplete'; Reason = $null; Missing = @(); Bypass = @('The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off.') })
        $line = Get-SfLine $lines 'Branch protection'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'does not apply to admins'
        $line.Detail | Should -Not -Match 'does not have these'
    }

    It 'SF-READY-BYPASS-1: says Passed, and names it, when no rule names the GitHub App of CI result' {
        $lines = Invoke-SfReady $script:readyTarget -Protection ([ordered]@{ State = 'protected'; Reason = $null; Missing = @(); Notes = @('No rule names the GitHub App that must report the status check CI result, so any GitHub App can report it.') })
        $line = Get-SfLine $lines 'Branch protection'
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -Match 'any GitHub App can report it\.$'
    }

    It 'SR-01: says the reviewer identity is Missing for the bootstrap''s own sources, the owner''s login through claude' {
        $bootstrapSettings = InModuleScope SoftwareFactory {
            $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
            $plan = New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $false; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude'; acceptUnproven = @('routines-coordinator', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') }
            (@($plan.Files | Where-Object path -EQ '.factory/settings.json'))[0].text
        }
        $sources = @(($bootstrapSettings | ConvertFrom-Json -AsHashtable).trustedSources)
        @($sources | Where-Object { $_.kind -eq 'reviewer' -and $_.login -eq 'contoso-owner' }).Count | Should -Be 1 -Because 'the case needs the bootstrap to write the owner as reviewer'
        $line = Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources $sources)) 'Reviewer identity'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -BeExactly 'The reviewer or the security reviewer posts as contoso-owner. A builder, the coordinator or the decider can also post as that account. Make one GitHub App for the reviewer and the security reviewer. The factory''s docs/owner-actions.md, action 11, gives the steps.'
    }

    It 'says the reviewer identity is Missing when only the security reviewer uses a coordinator login' {
        $coordinatorApp = @{ kind = 'coordinator'; login = 'contoso-factory[bot]'; performedViaGitHubApp = 'contoso-factory' }
        $shared = @{ kind = 'securityReviewer'; login = 'contoso-factory[bot]'; performedViaGitHubApp = 'contoso-factory' }
        $line = Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources @($coordinatorApp, $script:appReviewer, $shared))) 'Reviewer identity'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match '^The reviewer or the security reviewer posts as contoso-factory\[bot\]\. A builder, the coordinator or the decider'
    }

    It 'compares the logins without case, as GitHub logins and the guard do' {
        $shared = @{ kind = 'reviewer'; login = 'Contoso-Owner'; performedViaGitHubApp = 'claude' }
        (Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources @($script:coordinatorSource, $shared, $script:appSecurity))) 'Reviewer identity').Result | Should -Be 'Missing'
    }

    It 'says the reviewer identity is Missing, and names the kind, when the settings file has no <Kind> source' -ForEach @(
        @{ Kind = 'reviewer'; Keep = 'securityReviewer'; Name = 'the reviewer' }
        @{ Kind = 'securityReviewer'; Keep = 'reviewer'; Name = 'the security reviewer' }
    ) {
        $keep = if ($Keep -eq 'reviewer') { $script:appReviewer } else { $script:appSecurity }
        $line = Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources @($script:coordinatorSource, $keep))) 'Reviewer identity'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match "^The settings file has no trusted source for $Name\. No comment counts as its verdict\."
    }

    It 'says the reviewer identity is Passed for a reviewer GitHub App that no builder or coordinator uses' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget) 'Reviewer identity'
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -BeExactly 'The settings file trusts contoso-review[bot] for the reviewer and the security reviewer. It gives that account to no builder, coordinator or decider.'
    }

    # SF-FAIL-BEFORE-PASS-AFTER-1, review round 1: with the test record check
    # on, the test record source is held to the same identity rule.
    It 'with the test record check <State>, a test record source on the owner''s login makes the reviewer identity <Result>' -ForEach @(
        @{ State = 'on'; Section = $true; Result = 'Missing' }
        @{ State = 'off'; Section = $false; Result = 'Passed' }
    ) {
        $shared = @{ kind = 'testRecord'; login = 'Contoso-Owner'; performedViaGitHubApp = 'claude' }
        $t = Set-SfReadySources -Sources @($script:coordinatorSource, $script:appReviewer, $script:appSecurity, $shared)
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion = 3
        if ($Section) { $doc.testRecord = @{} }
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        $line = Get-SfLine (Invoke-SfReady $t) 'Reviewer identity'
        $line.Result | Should -Be $Result
        if ($Section) {
            $line.Detail | Should -BeExactly 'The test record source posts as Contoso-Owner. A builder, the coordinator or the decider can also post as that account. Give the part that writes the test record a GitHub App of its own.'
        }
        else {
            $line.Detail | Should -BeExactly 'The settings file trusts contoso-review[bot] for the reviewer and the security reviewer. It gives that account to no builder, coordinator or decider.'
        }
    }

    It 'with the test record check on, a test record source on its own GitHub App leaves the reviewer identity Passed, and no test record source makes it Missing' {
        $own = @{ kind = 'testRecord'; login = 'contoso-test-runner[bot]'; performedViaGitHubApp = 'contoso-test-runner' }
        foreach ($case in @(@{ Sources = @($script:coordinatorSource, $script:appReviewer, $script:appSecurity, $own); Want = 'Passed' }, @{ Sources = @($script:coordinatorSource, $script:appReviewer, $script:appSecurity); Want = 'Missing' })) {
            $t = Set-SfReadySources -Sources $case.Sources
            $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
            $doc.schemaVersion = 3
            $doc.testRecord = @{}
            $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
            $line = Get-SfLine (Invoke-SfReady $t) 'Reviewer identity'
            $line.Result | Should -Be $case.Want
            if ($case.Want -eq 'Missing') {
                $line.Detail | Should -BeExactly 'The test record check is on, and the settings file has no trusted source for the test record. No comment counts as a test record.'
            }
        }
    }

    It 'says the reviewer identity is Not known when the settings file was not read' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $t.files['.factory/settings.json'] = '{"schemaVersion": 1}'
        $line = Get-SfLine (Invoke-SfReady $t) 'Reviewer identity'
        $line.Result | Should -Be 'Not known'
        $line.Detail | Should -BeExactly 'The settings file was not read.'
    }

    It 'says the reviewer identity is Missing when the reviewer posts as the login of the decider source (SF-DECIDER-SOURCE-1)' {
        $decider = @{ kind = 'decider'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-decider' }
        $line = Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources @($script:coordinatorSource, $script:appReviewer, $script:appSecurity, $decider))) 'Reviewer identity'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -BeExactly 'The reviewer or the security reviewer posts as contoso-review[bot]. A builder, the coordinator or the decider can also post as that account. Make one GitHub App for the reviewer and the security reviewer. The factory''s docs/owner-actions.md, action 11, gives the steps.'
    }

    # SF-DECIDER-SOURCE-1 (design section 5, The decider's identity; section
    # 6, How the coordinator reads the decider's answer): the readiness line
    # of the decider's identity holds the reader's own rule
    # (Get-SfDeciderRefusedLogin).
    It 'says the decider identity is Passed for a decider GitHub App that no other role uses, and names its login' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget) 'Decider identity'
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -BeExactly 'The decider posts as contoso-decider[bot]. The settings file gives that account to no other role.'
    }

    It 'says the decider identity is Missing when the settings file has no decider source, which the bootstrap writes' {
        $line = Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources @($script:coordinatorSource, $script:appReviewer, $script:appSecurity))) 'Decider identity'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -BeExactly ('The settings file has no trusted source for the decider. No comment counts as an answer of the decider. Each new job waits for the owner, also when all its job facts are on labels. ' + $script:deciderGo)
    }

    It 'says the decider identity is Missing when the decider source posts as <What>, in any case' -ForEach @(
        @{ What = 'an owner: a decider in a cloud scheduled task'; Login = 'Contoso-Owner'; App = 'claude'; Extra = $null }
        @{ What = 'github-actions[bot]'; Login = 'github-actions[bot]'; App = 'github-actions'; Extra = $null }
        @{ What = 'the reviewer'; Login = 'CONTOSO-REVIEW[bot]'; App = 'contoso-decider'; Extra = $null }
        @{ What = 'a coordinator source that is not an owner'; Login = 'contoso-factory[bot]'; App = 'contoso-factory'; Extra = @{ kind = 'coordinator'; login = 'contoso-factory[bot]'; performedViaGitHubApp = 'contoso-factory' } }
        @{ What = 'the layer-2 scan record'; Login = 'contoso-scan[bot]'; App = 'contoso-decider'; Extra = @{ kind = 'layer2ScanRecord'; login = 'contoso-scan[bot]'; performedViaGitHubApp = 'contoso-scan' } }
    ) {
        $sources = @($script:coordinatorSource, $script:appReviewer, $script:appSecurity, @{ kind = 'decider'; login = $Login; performedViaGitHubApp = $App })
        if ($Extra) { $sources += $Extra }
        $line = Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources $sources)) 'Decider identity'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -BeExactly ("The decider source posts as $Login. Another role of the factory can also post as that account. The coordinator counts no answer from it. " + $script:deciderGo)
    }

    It 'says the decider identity is Missing and names only the shared login when one of two decider sources posts as an owner' {
        $sources = @($script:coordinatorSource, $script:appReviewer, $script:appSecurity,
            @{ kind = 'decider'; login = 'contoso-decider[bot]'; performedViaGitHubApp = 'contoso-decider' },
            @{ kind = 'decider'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' })
        $line = Get-SfLine (Invoke-SfReady (Set-SfReadySources -Sources $sources)) 'Decider identity'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -BeExactly ('The decider source posts as contoso-owner. Another role of the factory can also post as that account. The coordinator counts no answer from it. ' + $script:deciderGo)
    }

    It 'says the decider identity is Not known when the settings file was not read' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $t.files['.factory/settings.json'] = '{"schemaVersion": 1}'
        $line = Get-SfLine (Invoke-SfReady $t) 'Decider identity'
        $line.Result | Should -Be 'Not known'
        $line.Detail | Should -BeExactly 'The settings file was not read.'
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

    It 'names the schema version of the settings file it read: <Version>' -ForEach @(@{ Version = 2 }, @{ Version = 3 }, @{ Version = 4 }, @{ Version = 5 }, @{ Version = 6 }, @{ Version = 7 }) {
        # SF-FAIL-BEFORE-PASS-AFTER-1: the reader reads versions 2 and 3.
        # SF-GAMING-REVIEW-1: and 4. SF-JOB-FACTS-1: and 5.
        # SF-TEST-RECORD-WRITER-1: and 6.
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion = $Version
        # A decider source is of version 7 (SF-DECIDER-1): an older file has none.
        $doc.trustedSources = @($doc.trustedSources | Where-Object { $_.kind -ne 'decider' })
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        $line = Get-SfLine (Invoke-SfReady $t) 'Settings file'
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -BeExactly ".factory/settings.json has schema version $Version, and the reader accepts it. $script:testRecordOff $script:gamingOff"
    }

    It 'says that the gaming check is on when the settings file sets gamingCheck to true, and off when it is false or missing (SF-GAMING-REVIEW-1)' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.Contains('gamingCheck') | Should -BeFalse -Because 'the bootstrap writes no gamingCheck'
        # SF-RISKY-GLOB-1: the bootstrap writes version 10.
        $doc.schemaVersion | Should -Be 10
        foreach ($case in @(@{ Value = $true; Words = $script:gamingOn }, @{ Value = $false; Words = $script:gamingOff })) {
            $doc.gamingCheck = $case.Value
            $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
            $line = Get-SfLine (Invoke-SfReady $t) 'Settings file'
            $line.Result | Should -Be 'Passed'
            $line.Detail | Should -BeExactly ".factory/settings.json has schema version 10, and the reader accepts it. $script:testRecordOff $($case.Words)"
        }
    }

    It 'says that the test record check is on when the settings file has a testRecord section, and off when it has none' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion = 3
        $doc.Remove('testRecord')
        $doc.trustedSources = @($doc.trustedSources | Where-Object { $_.kind -ne 'decider' })
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        (Get-SfLine (Invoke-SfReady $t) 'Settings file').Detail | Should -BeExactly ".factory/settings.json has schema version 3, and the reader accepts it. $script:testRecordOff $script:gamingOff"
        $doc.testRecord = @{}
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        $line = Get-SfLine (Invoke-SfReady $t) 'Settings file'
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -BeExactly ".factory/settings.json has schema version 3, and the reader accepts it. The test record check is on: the guard refuses a merge whose new tests are not proven. $script:gamingOff"
    }

    It 'says the settings file is Missing, with the reason, when the reader refuses it' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $t.files['.factory/settings.json'] = '{"schemaVersion": 1}'
        $line = Get-SfLine (Invoke-SfReady $t) 'Settings file'
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'schema version 1'
    }

    It 'does not take a file whose name has other capital letters: <Other> (SF-CI-CALLED-FILES-1)' -ForEach @(
        @{ Name = '.factory/settings.json'; Other = '.factory/Settings.json'; Check = 'Settings file' }
        @{ Name = '.factory/work-types.json'; Other = '.factory/Work-Types.json'; Check = 'Work-type registry' }
    ) {
        $t = $script:readyTarget.Clone()
        $t.files = [hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $script:readyTarget.files.Keys) { $t.files[$(if ($k -ceq $Name) { $Other } else { $k })] = $script:readyTarget.files[$k] }
        $t.paths = @($t.paths | ForEach-Object { if ($_ -ceq $Name) { $Other } else { $_ } })
        $line = Get-SfLine (Invoke-SfReady $t) $Check
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -BeExactly "The target has no $Name. It has $Other, and the factory reads only the exact name. Change the name of that file to $Name."
    }

    It 'says the CI result job is Missing when it does not need every job' {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $wf = $t.files['.github/workflows/ci.yml']
        $t.files['.github/workflows/ci.yml'] = $wf -replace '(?m)^  factory-files:', "  extra:`n    runs-on: ubuntu-latest`n    steps:`n      - run: echo x`n  factory-files:"
        (Get-SfLine (Invoke-SfReady $t) 'CI result job').Result | Should -Be 'Missing'
    }

    It 'says the CI result job is <Want> when a job of the CI <Case> (SF-CI-CONTINUE-ON-ERROR-1)' -ForEach @(
        @{ Case = 'has continue-on-error'; Line = 'continue-on-error: true'; Want = 'Missing'; Detail = 'These jobs in .github/workflows/ci.yml have continue-on-error, on the job or on a step: factory-files.' }
        @{ Case = 'has a shape the factory cannot read'; Line = '"continue\x2don-error": true'; Want = 'Not known'; Detail = 'Not known: the factory cannot read .github/workflows/ci.yml, so it cannot tell if the job CI result is there: line ' }
    ) {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $wf = $t.files['.github/workflows/ci.yml']
        $t.files['.github/workflows/ci.yml'] = $wf -replace '(?m)^  factory-files:', "  factory-files:`n    $Line"
        $ready = Get-SfLine (Invoke-SfReady $t) 'CI result job'
        $ready.Result | Should -BeExactly $Want
        $ready.Detail.Contains($Detail) | Should -BeTrue -Because $ready.Detail
    }

    It 'says the CI result job is <Want> when an action that the CI uses <Case> (SF-CI-CALLED-FILES-1)' -ForEach @(
        @{ Case = 'has continue-on-error'; Uses = '$/tools/a'; Want = 'Missing'; Detail = 'step 1 of tools/a/action.yml. CI result can then pass when a test fails' }
        @{ Case = 'is not there'; Uses = '$/tools/gone'; Want = 'Not known'; Detail = 'The job extra of .github/workflows/ci.yml uses tools/gone, and the repository does not have it' }
        @{ Case = 'can change through a .gitattributes file'; Uses = '$/tools/b'; Want = 'Not known'; Detail = 'The job extra of .github/workflows/ci.yml uses an action, and the factory cannot prove that a line of tools/b/.gitattributes does not change it.' }
        @{ Case = 'is a symbolic link'; Uses = '$/tools/c'; Want = 'Not known'; Detail = 'The job extra of .github/workflows/ci.yml uses an action, and tools/c is a symbolic link or a submodule.' }
    ) {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $wf = $t.files['.github/workflows/ci.yml']
        $wf = $wf -replace '(?m)^  factory-files:', "  extra:`n    runs-on: ubuntu-latest`n    steps:`n      - uses: $($Uses.Replace('$', '$$'))`n  factory-files:"
        $t.files['.github/workflows/ci.yml'] = $wf -replace 'needs: \[', 'needs: [extra, '
        $t.files['.github/workflows/ci.yml'] | Should -Match 'needs: \[extra, '
        $t.files['tools/a/action.yml'] = "runs:`n  using: composite`n  steps:`n    - run: x`n      continue-on-error: true`n"
        $t.files['tools/b/action.yml'] = "runs:`n  using: composite`n  steps:`n    - run: x`n"
        $t.files['tools/b/.gitattributes'] = "action.yml export-subst`n"
        $t.paths = @($t.paths) + 'tools/a/action.yml' + 'tools/b/action.yml' + 'tools/b/.gitattributes' + 'tools/c'
        $t.links = @('tools/c')
        $ready = Get-SfLine (Invoke-SfReady $t) 'CI result job'
        $ready.Detail.Contains($Detail) | Should -BeTrue -Because $ready.Detail
        $ready.Result | Should -BeExactly $Want
    }

    It 'says Not known, never that no workflow has the job, when a file that it cannot read could hold it (<Case>)' -ForEach @(
        @{ Case = 'the other workflow runs on pull requests'; On = 'pull_request' }
        @{ Case = 'the other workflow does not'; On = 'push' }
    ) {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $plain = "on: $On`njobs:`n  a:`n    runs-on: x`n"
        $t.files['.github/workflows/ci.yml'] = $plain
        (Get-SfLine (Invoke-SfReady $t) 'CI result job').Result | Should -BeExactly 'Missing'
        $t.paths = @($t.paths) + '.github/workflows/odd.yml'
        $t.files['.github/workflows/odd.yml'] = "on: push`njobs:`n  z:`n    name: !!str Release`n    runs-on: x`n"
        $line = Get-SfLine (Invoke-SfReady $t) 'CI result job'
        $line.Result | Should -BeExactly 'Not known'
        $line.Detail | Should -Match 'cannot read \.github/workflows/odd\.yml'
        $line.Detail | Should -Not -Match 'No workflow has'
    }

    # SF-CI-RESULT-STEP-1: the guard refuses each merge of such a target, so
    # the owner reads it here, with what to do, before the first merge.
    It 'says the CI result job is Missing, and what to do, when the job or its workflow is not in the accepted form: <Case>' -ForEach @(
        @{ Case = 'an older check script'; Find = 'exit 1'; Put = 'exit 2'; Detail = "The first step of the CI result job is not the check of this factory version. It can be the check of an older version. Copy the job from the section The CI result job of the factory's docs/agent-guide.md." }
        @{ Case = 'env at the top'; Find = "jobs:`n"; Put = "env:`n  A: b`njobs:`n"; Detail = 'Move each variable to the env of the jobs that use it.' }
        @{ Case = 'a working directory in the defaults at the top'; Find = "jobs:`n"; Put = "defaults:`n  run:`n    working-directory: app`njobs:`n"; Detail = 'Move them to the defaults of the jobs that use them.' }
    ) {
        $t = $script:readyTarget.Clone(); $t.files = $script:readyTarget.files.Clone()
        $wf = $t.files['.github/workflows/ci.yml'].Replace("`r`n", "`n")
        $at = $wf.LastIndexOf($Find, [System.StringComparison]::Ordinal)
        $at | Should -BeGreaterThan -1
        (Get-SfLine (Invoke-SfReady $t) 'CI result job').Result | Should -BeExactly 'Passed'
        $t.files['.github/workflows/ci.yml'] = $wf.Remove($at, $Find.Length).Insert($at, $Put)
        $ready = Get-SfLine (Invoke-SfReady $t) 'CI result job'
        $ready.Result | Should -BeExactly 'Missing'
        $ready.Detail.Contains($Detail) | Should -BeTrue -Because $ready.Detail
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

# SF-MERGE-IDENTITY-BYPASS-1 (design section 5, The merge identity): the line
# says whether GitHub lets only the factory's merge GitHub App change the
# default branch. Get-SfBranchProtectionState gives MergeIdentity with State
# merge-app, no-rule, nobody, others or not-known.
Describe 'Test-SfFactoryReady: the merge identity line (SF-MERGE-IDENTITY-BYPASS-1)' {

    It 'says Passed for the one GitHub App, names its id, and says what is not measured' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget) 'Merge identity'
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -BeExactly 'Only the GitHub App with id 23456 can change main, and only by a pull request. Make sure that this App is the factory''s merge GitHub App. No sandbox run has measured yet that GitHub refuses a merge by another account.'
    }

    It 'says Missing with no rule, and says that the guard is a rule of the factory, not a rule of GitHub' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Protection @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'no-rule'; Plan = $false } }) 'Merge identity'
        $line.Result | Should -BeExactly 'Missing'
        # SF-WORKER-ADMIN-TOKEN-1: action 14 waits until no PC worker has
        # admin rights, so the line that sends the owner there says so.
        $line.Detail | Should -BeExactly 'No ruleset rule limits who can change main. Any account with write access, also a worker, can merge past the guard. The guard is a rule of the factory, not a rule of GitHub. The factory''s docs/owner-actions.md, action 14, gives the steps. Start action 14 only when the line Worker admin rights is Passed.'
    }

    It 'says Missing for the plan answer, and names the plan' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Protection @{ State = 'not-protected'; Reason = $null; MergeIdentity = @{ State = 'no-rule'; Plan = $true } }) 'Merge identity'
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -Match '^GitHub answered that the rules of main need GitHub Pro or a public repository\. Any account with write access, also a worker, can merge past the guard\. The guard is a rule of the factory, not a rule of GitHub\.'
    }

    # The review of SF-MERGE-IDENTITY-BYPASS-1: no page says that the rule
    # stops a merge, so this line says it is not measured, as the Passed
    # line does.
    It 'says Missing when nobody can bypass the rule, and says that the refusal of a merge is not measured' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Protection @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'nobody' } }) 'Merge identity'
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -BeExactly 'A ruleset rule limits who can change main, and no account can bypass it. GitHub says that then no account can push to main. No sandbox run has measured yet that this also stops each merge, also of the factory''s merge GitHub App. Let only the merge GitHub App bypass it, for pull requests only. The factory''s docs/owner-actions.md, action 14, gives the steps. Start action 14 only when the line Worker admin rights is Passed.'
    }

    It 'says Missing for other bypass actors, and names each one' {
        $others = @('The ruleset "r" lets the user with id 8 bypass it.', 'The ruleset "r" lets deploy keys bypass it.')
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Protection @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'others'; Others = $others } }) 'Merge identity'
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -BeExactly 'The ruleset "r" lets the user with id 8 bypass it. The ruleset "r" lets deploy keys bypass it. Only the factory''s merge GitHub App may bypass the rule that limits who can change main, and only for pull requests. The factory''s docs/owner-actions.md, action 14, gives the steps. Start action 14 only when the line Worker admin rights is Passed.'
    }

    It 'says Not known with the reason of the read' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Protection @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'not-known'; Reason = 'GitHub did not give the bypass list of the ruleset "r".' } }) 'Merge identity'
        $line.Result | Should -BeExactly 'Not known'
        $line.Detail | Should -BeExactly 'GitHub did not give the bypass list of the ruleset "r".'
    }

    It 'says Not known, never Passed, when the protection read gives no merge identity: <Case>' -ForEach @(
        @{ Case = 'no field'; Protection = @{ State = 'protected'; Reason = $null } }
        @{ Case = 'a state it does not know'; Protection = @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'merged' } } }
        @{ Case = 'merge-app with no id'; Protection = @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'merge-app' } } }
    ) {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Protection $Protection) 'Merge identity'
        $line.Result | Should -BeExactly 'Not known'
        $line.Detail | Should -Not -BeNullOrEmpty
    }

    It 'says Not known when the branch protection read threw' {
        $lines = InModuleScope SoftwareFactory -Parameters @{ t = $script:readyTarget } {
            param($t)
            $script:rt = $t
            Mock Read-SfBootstrapTarget { $script:rt }
            Mock Get-SfBranchProtectionState { throw 'GitHub answered HTTP 502.' }
            Mock Get-SfIssueState { 'found' }
            Mock Get-SfWorkerAdminState { @{ State = 'no-admin'; Reason = '' } }
            @(Test-SfFactoryReady -Repository 'contoso/app')
        }
        (Get-SfLine $lines 'Merge identity').Result | Should -BeExactly 'Not known'
    }
}

# SF-WORKER-ADMIN-TOKEN-1 (design section 5, The worker's token on the PC):
# the line Worker admin rights says whether the account that gh uses on the
# PC has admin rights on the target, and the Passed words of the merge
# identity say it too while a worker has them (or while nobody knows).
Describe 'Test-SfFactoryReady: the line Worker admin rights (SF-WORKER-ADMIN-TOKEN-1)' {

    It 'gives the line last, after the merge identity, from the read of the account that gh uses' {
        $lines = Invoke-SfReady $script:readyTarget -Admin @{ State = 'admin'; Reason = '' }
        @($lines.Check)[-1] | Should -BeExactly 'Worker admin rights'
        (Get-SfLine $lines 'Worker admin rights').Result | Should -BeExactly 'Missing'
    }

    It 'reads the account of gh for the repository it checks' {
        InModuleScope SoftwareFactory -Parameters @{ t = $script:readyTarget } {
            param($t)
            $script:rt = $t
            Mock Read-SfBootstrapTarget { $script:rt }
            Mock Get-SfBranchProtectionState { @{ State = 'protected'; Reason = $null } }
            Mock Get-SfIssueState { 'found' }
            Mock Get-SfWorkerAdminState { @{ State = 'no-admin'; Reason = '' } }
            $null = @(Test-SfFactoryReady -Repository 'contoso/app')
            Should -Invoke Get-SfWorkerAdminState -Times 1 -Exactly -ParameterFilter { $Repository -ceq 'contoso/app' }
        }
    }

    It 'says Not known, never Passed or Missing, when the read of the account threw' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Admin 'gh is not installed') 'Worker admin rights'
        $line.Result | Should -BeExactly 'Not known'
        $line.Detail | Should -Match 'gh is not installed'
    }

    It 'says Not known when the read of the target failed' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -ReadFails) 'Worker admin rights'
        $line.Result | Should -BeExactly 'Not known'
    }

    It 'the merge identity stays Passed, and says that a PC worker has admin rights and can change the ruleset' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Admin @{ State = 'admin'; Reason = '' }) 'Merge identity'
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -BeExactly 'Only the GitHub App with id 23456 can change main, and only by a pull request. Make sure that this App is the factory''s merge GitHub App. No sandbox run has measured yet that GitHub refuses a merge by another account. The account that gh used for this check can read the Actions settings of the target, so it can have admin rights. A PC worker with the same sign-in of gh can then change this ruleset or read the App''s key. Then the App protects nothing.'
    }

    It 'the merge identity stays Passed, and says that it is not known if a PC worker has admin rights: <Case>' -ForEach @(
        @{ Case = 'a read that failed'; Admin = @{ State = 'not-known'; Reason = 'GitHub did not answer the read of the Actions settings of contoso/app.' } }
        @{ Case = 'a read that threw'; Admin = 'gh is not installed' }
    ) {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Admin $Admin) 'Merge identity'
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -BeExactly 'Only the GitHub App with id 23456 can change main, and only by a pull request. Make sure that this App is the factory''s merge GitHub App. No sandbox run has measured yet that GitHub refuses a merge by another account. The factory does not know if a PC worker has admin rights on the target. Such a worker can change this ruleset or read the App''s key.'
    }

    It 'the merge identity says nothing more when no PC worker has admin rights' {
        $line = Get-SfLine (Invoke-SfReady $script:readyTarget -Admin @{ State = 'no-admin'; Reason = '' }) 'Merge identity'
        $line.Detail | Should -Not -Match 'admin rights'
    }

    It 'the Missing words of the merge identity do not change with the admin rights' {
        $protection = @{ State = 'protected'; Reason = $null; MergeIdentity = @{ State = 'nobody' } }
        $a = (Get-SfLine (Invoke-SfReady $script:readyTarget -Protection $protection -Admin @{ State = 'admin'; Reason = '' }) 'Merge identity').Detail
        $b = (Get-SfLine (Invoke-SfReady $script:readyTarget -Protection $protection -Admin @{ State = 'no-admin'; Reason = '' }) 'Merge identity').Detail
        $a | Should -BeExactly $b
    }
}
