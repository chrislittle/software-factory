#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-COPILOT-AGENT-START-NO-PC-1, security pass of review round 1 (design
# section 7, How the Copilot cloud agent starts, The environment): the owner's
# token lives only in the GitHub Actions environment factory-copilot-start,
# whose branch rule allows only the default branch. A repository secret of
# that name is a defect: any account with write access can read it.
#
# What is proven here:
# - the decision on what GitHub answered for the environment, its branch
#   rule, its secret and a repository secret of the same name: ready,
#   missing or not-known, never a pass from a read that failed;
# - the readiness line Copilot start, with the private-repository words;
# - the boundary read: its paths, and the branch rule read only when the
#   environment uses selected branches;
# - Test-SfFactoryReady reads the environment only when the Copilot cloud
#   agent is on;
# - the gate for the bootstrap: the workflow may be written only when the
#   decision is ready, and no bootstrap code writes it without the gate.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    function New-SfTestAnswer {
        <# An answer as Invoke-SfGhReadAnswer gives it. #>
        param([int]$Status, [AllowNull()][object]$Body = $null)
        [ordered]@{ Status = $Status; Message = ''; Body = $Body }
    }
    function New-SfTestState {
        <#
            What the boundary read gives. The default is a ready target: the
            environment allows only main, holds the secret, and the
            repository has no secret of that name.
        #>
        param(
            [AllowNull()][object]$Environment = (New-SfTestAnswer 200 @{ name = 'factory-copilot-start'; deployment_branch_policy = @{ protected_branches = $false; custom_branch_policies = $true } }),
            [AllowNull()][object]$Policies = (New-SfTestAnswer 200 @{ total_count = 1; branch_policies = @(@{ name = 'main'; type = 'branch' }) }),
            [AllowNull()][object]$EnvironmentSecret = (New-SfTestAnswer 200 @{ name = 'FACTORY_COPILOT_START_TOKEN' }),
            [AllowNull()][object]$RepositorySecret = (New-SfTestAnswer 404)
        )
        [ordered]@{ Environment = $Environment; Policies = $Policies; EnvironmentSecret = $EnvironmentSecret; RepositorySecret = $RepositorySecret }
    }
    function Get-SfTestDecision {
        param($State, [AllowNull()][object]$Private = $false, [string]$Branch = 'main')
        InModuleScope SoftwareFactory -Parameters @{ s = $State; v = $Private; b = $Branch } {
            param($s, $v, $b)
            Get-SfCopilotStartEnvironmentDecision -State $s -DefaultBranch $b -Private $v
        }
    }
    function Get-SfTestLine {
        param($Registry, $State, [AllowNull()][object]$Private = $false)
        InModuleScope SoftwareFactory -Parameters @{ r = $Registry; s = $State; v = $Private } {
            param($r, $s, $v)
            Get-SfCopilotStartLine -Registry $r -State $s -DefaultBranch 'main' -Private $v
        }
    }
    function Get-SfTestRegistry {
        <# The sample registry, with the Copilot cloud agent on or off. #>
        param([bool]$CopilotOn)
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
        $doc = $text | ConvertFrom-Json -AsHashtable
        foreach ($e in $doc['workTypes']) { if ($e['key'] -ceq 'copilot-coding-agent') { $e['on'] = $CopilotOn } }
        $json = $doc | ConvertTo-Json -Depth 20
        InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the decision on the environment factory-copilot-start (Get-SfCopilotStartEnvironmentDecision)' {
    It 'is ready when the environment allows only the default branch, holds the secret, and the repository has no secret of that name' {
        $d = Get-SfTestDecision (New-SfTestState)
        $d.Result | Should -BeExactly 'ready'
        @($d.Reasons).Count | Should -Be 0
    }

    It 'the environment name is factory-copilot-start, in one place' {
        (InModuleScope SoftwareFactory { Get-SfCopilotStartEnvironmentName }) | Should -BeExactly 'factory-copilot-start'
    }

    It 'is missing: <Name>' -ForEach @(
        @{ Name = 'no environment'; State = @{ Environment = @{ Status = 404; Message = ''; Body = $null } }; Words = 'The target has no GitHub Actions environment factory-copilot-start.' }
        @{ Name = 'an environment that every branch can use'; State = @{ Environment = @{ Status = 200; Message = ''; Body = @{ name = 'factory-copilot-start'; deployment_branch_policy = $null } } }; Words = 'The environment factory-copilot-start lets every branch use it. Set its deployment branches to Selected branches and tags, with only the branch main.' }
        @{ Name = 'protected branches only'; State = @{ Environment = @{ Status = 200; Message = ''; Body = @{ name = 'factory-copilot-start'; deployment_branch_policy = @{ protected_branches = $true; custom_branch_policies = $false } } } }; Words = 'The environment factory-copilot-start lets every protected branch use it. Set its deployment branches to Selected branches and tags, with only the branch main.' }
        @{ Name = 'protected branches and selected branches both true'; State = @{ Environment = @{ Status = 200; Message = ''; Body = @{ name = 'factory-copilot-start'; deployment_branch_policy = @{ protected_branches = $true; custom_branch_policies = $true } } } }; Words = 'The environment factory-copilot-start lets every protected branch use it. Set its deployment branches to Selected branches and tags, with only the branch main.' }
        @{ Name = 'a rule for another branch'; State = @{ Policies = @{ Status = 200; Message = ''; Body = @{ total_count = 1; branch_policies = @(@{ name = 'job/*'; type = 'branch' }) } } }; Words = 'The environment factory-copilot-start allows these branches and tags: branch job/*. It must allow only the branch main.' }
        @{ Name = 'main and a second rule'; State = @{ Policies = @{ Status = 200; Message = ''; Body = @{ total_count = 2; branch_policies = @(@{ name = 'main'; type = 'branch' }, @{ name = 'release'; type = 'branch' }) } } }; Words = 'The environment factory-copilot-start allows these branches and tags: branch main, branch release. It must allow only the branch main.' }
        @{ Name = 'a tag named main'; State = @{ Policies = @{ Status = 200; Message = ''; Body = @{ total_count = 1; branch_policies = @(@{ name = 'main'; type = 'tag' }) } } }; Words = 'The environment factory-copilot-start allows these branches and tags: tag main. It must allow only the branch main.' }
        @{ Name = 'a rule in another case'; State = @{ Policies = @{ Status = 200; Message = ''; Body = @{ total_count = 1; branch_policies = @(@{ name = 'Main'; type = 'branch' }) } } }; Words = 'The environment factory-copilot-start allows these branches and tags: branch Main. It must allow only the branch main.' }
        @{ Name = 'no secret in the environment'; State = @{ EnvironmentSecret = @{ Status = 404; Message = ''; Body = $null } }; Words = 'The environment factory-copilot-start has no secret FACTORY_COPILOT_START_TOKEN.' }
        @{ Name = 'a repository secret of the same name'; State = @{ RepositorySecret = @{ Status = 200; Message = ''; Body = @{ name = 'FACTORY_COPILOT_START_TOKEN' } } }; Words = 'The target has a repository secret FACTORY_COPILOT_START_TOKEN. Any account with write access can read it. Delete it, and keep the token only in the environment.' }
    ) {
        # PowerShell names ignore case: the case's $State is not a local name.
        $doc = New-SfTestState
        foreach ($k in $State.Keys) { $doc[$k] = $State[$k] }
        $d = Get-SfTestDecision $doc
        $d.Result | Should -BeExactly 'missing'
        @($d.Reasons) | Should -Contain $Words
    }

    It 'is not-known, never ready, when a read failed: <Name>' -ForEach @(
        @{ Name = 'the environment'; Key = 'Environment' }
        @{ Name = 'the branch rule'; Key = 'Policies' }
        @{ Name = 'the secret of the environment'; Key = 'EnvironmentSecret' }
        @{ Name = 'the repository secret'; Key = 'RepositorySecret' }
    ) {
        $state = New-SfTestState
        $state[$Key] = @{ Status = 0; Message = ''; Body = $null }
        $d = Get-SfTestDecision $state
        $d.Result | Should -BeExactly 'not-known'
        @($d.Reasons).Count | Should -BeGreaterThan 0
        $state[$Key] = @{ Status = 403; Message = 'Resource not accessible'; Body = $null }
        (Get-SfTestDecision $state).Result | Should -BeExactly 'not-known'
    }

    It 'is not-known when the branch rule has more rules than one page' {
        $state = New-SfTestState -Policies (New-SfTestAnswer 200 @{ total_count = 101; branch_policies = @(@{ name = 'main'; type = 'branch' }) })
        (Get-SfTestDecision $state).Result | Should -BeExactly 'not-known'
    }

    It 'is not-known when the boundary gave no state' {
        (Get-SfTestDecision $null).Result | Should -BeExactly 'not-known'
    }

    It 'a missing piece wins over a read that failed: the owner can act on it' {
        $state = New-SfTestState -EnvironmentSecret (New-SfTestAnswer 0) -RepositorySecret (New-SfTestAnswer 200 @{ name = 'FACTORY_COPILOT_START_TOKEN' })
        (Get-SfTestDecision $state).Result | Should -BeExactly 'missing'
    }

    It 'a private target with no environment: the words say why the Copilot cloud agent cannot start with no PC there' {
        $state = New-SfTestState -Environment (New-SfTestAnswer 404)
        $words = 'The target is private. On GitHub Free, a private repository has no environment secrets. There the Copilot cloud agent cannot start with no PC. A public target, or GitHub Pro, Team or Enterprise, has them.'
        @((Get-SfTestDecision $state -Private $true).Reasons) | Should -Contain $words
        @((Get-SfTestDecision $state -Private $false).Reasons) | Should -Not -Contain $words
        @((Get-SfTestDecision $state -Private $null).Reasons) | Should -Not -Contain $words
    }
}

Describe 'the readiness line Copilot start (Get-SfCopilotStartLine)' {
    It 'Not known when the registry was not read' {
        $line = Get-SfTestLine $null (New-SfTestState)
        $line.Check | Should -BeExactly 'Copilot start'
        $line.Result | Should -BeExactly 'Not known'
    }

    It 'Passed with no read when the Copilot cloud agent is off' {
        $line = Get-SfTestLine (Get-SfTestRegistry -CopilotOn $false) $null
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -BeExactly 'The Copilot cloud agent is off. The target needs no environment factory-copilot-start.'
    }

    It 'Passed when the environment is ready, and the line says what no sandbox run has measured' {
        $line = Get-SfTestLine (Get-SfTestRegistry -CopilotOn $true) (New-SfTestState)
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -BeExactly 'The environment factory-copilot-start allows only the branch main, and holds the secret FACTORY_COPILOT_START_TOKEN. The repository has no secret of that name. No sandbox run has measured yet that the branch rule keeps the secret from a run of another branch.'
    }

    It 'Missing, and the factory does not write the workflow, when a piece is missing' {
        $line = Get-SfTestLine (Get-SfTestRegistry -CopilotOn $true) (New-SfTestState -Environment (New-SfTestAnswer 404)) -Private $true
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -Match '^The target has no GitHub Actions environment factory-copilot-start\. The target is private\.'
        $line.Detail | Should -Match 'Until then, the factory does not write the workflow factory-copilot-start\.yml, and the Copilot cloud agent does not start with no PC\. The factory''s docs/owner-actions\.md, action 17, gives the steps\.$'
    }

    It 'Not known when a read failed, or the boundary gave no state' {
        (Get-SfTestLine (Get-SfTestRegistry -CopilotOn $true) (New-SfTestState -RepositorySecret (New-SfTestAnswer 0))).Result | Should -BeExactly 'Not known'
        (Get-SfTestLine (Get-SfTestRegistry -CopilotOn $true) $null).Result | Should -BeExactly 'Not known'
    }
}

Describe 'the gate for the bootstrap (Test-SfCopilotStartWorkflowAllowed)' {
    It 'allows the workflow only for a decision that is ready: <Result>' -ForEach @(
        @{ Result = 'ready'; Allowed = $true }
        @{ Result = 'missing'; Allowed = $false }
        @{ Result = 'not-known'; Allowed = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ r = $Result } { param($r) Test-SfCopilotStartWorkflowAllowed -Decision ([pscustomobject]@{ Result = $r; Reasons = @() }) } | Should -Be $Allowed
    }

    It 'no bootstrap code takes the workflow text without the gate' {
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory') -Recurse -Filter '*.ps1' |
                Where-Object { $_.Name -cne 'CopilotStartWorkflow.ps1' })
        $files.Count | Should -BeGreaterThan 10
        foreach ($f in $files) {
            $code = Get-SfCodeOnly -Path $f.FullName
            if ($code -cmatch 'Get-SfCopilotStartWorkflowText') {
                $code | Should -Match 'Test-SfCopilotStartWorkflowAllowed' -Because "$($f.Name) takes the workflow text"
            }
        }
    }
}

Describe 'the boundary read of the environment (Get-SfCopilotStartEnvironmentState)' {
    BeforeEach {
        $script:calls = [System.Collections.Generic.List[string]]::new()
        $script:custom = $true
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubCall {
            $q = if ($Query -and $Query.Count) { '?' + (@($Query.Keys | Sort-Object | ForEach-Object { "$_=$($Query[$_])" }) -join '&') } else { '' }
            $script:calls.Add("$Method $Path$q")
            if ($Path -match '/environments/factory-copilot-start$') {
                $body = @{ name = 'factory-copilot-start'; deployment_branch_policy = @{ protected_branches = (-not $script:custom); custom_branch_policies = $script:custom } } | ConvertTo-Json -Depth 5
                return [pscustomobject]@{ Ok = $true; Status = 200; Text = $body }
            }
            if ($Path -match 'deployment-branch-policies$') { return [pscustomobject]@{ Ok = $true; Status = 200; Text = '{"total_count":1,"branch_policies":[{"name":"main","type":"branch"}]}' } }
            if ($Path -match '/environments/factory-copilot-start/secrets/') { return [pscustomobject]@{ Ok = $true; Status = 200; Text = '{"name":"FACTORY_COPILOT_START_TOKEN"}' } }
            [pscustomobject]@{ Ok = $false; Status = 404; Text = '{"message":"Not Found"}' }
        }
    }

    It 'reads the environment, its branch rule, its secret and a repository secret, with GET only' {
        $state = InModuleScope SoftwareFactory { Get-SfCopilotStartEnvironmentState -Repository 'contoso/app' }
        @($script:calls) | Should -Be @(
            'GET repos/contoso/app/environments/factory-copilot-start'
            'GET repos/contoso/app/environments/factory-copilot-start/deployment-branch-policies?per_page=100'
            'GET repos/contoso/app/environments/factory-copilot-start/secrets/FACTORY_COPILOT_START_TOKEN'
            'GET repos/contoso/app/actions/secrets/FACTORY_COPILOT_START_TOKEN'
        )
        (InModuleScope SoftwareFactory -Parameters @{ s = $state } { param($s) (Get-SfCopilotStartEnvironmentDecision -State $s -DefaultBranch 'main' -Private $false).Result }) | Should -BeExactly 'ready'
    }

    It 'reads no branch rule when the environment does not use selected branches' {
        $script:custom = $false
        $state = InModuleScope SoftwareFactory { Get-SfCopilotStartEnvironmentState -Repository 'contoso/app' }
        @($script:calls | Where-Object { $_ -match 'deployment-branch-policies' }).Count | Should -Be 0
        $state['Policies'] | Should -BeNullOrEmpty
    }
}

Describe 'Test-SfFactoryReady reads the environment only when the Copilot cloud agent is on' {
    BeforeAll {
        function Invoke-SfTestReady {
            param([bool]$CopilotOn, [switch]$ReadThrows)
            $reg = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json')) | ConvertFrom-Json -AsHashtable
            foreach ($e in $reg['workTypes']) { if ($e['key'] -ceq 'copilot-coding-agent') { $e['on'] = $CopilotOn } }
            $target = @{ repository = 'contoso/app'; defaultBranch = 'main'; private = $true; hasCommits = $true; paths = @('.factory/work-types.json'); files = @{ '.factory/work-types.json' = ($reg | ConvertTo-Json -Depth 20) }; labels = @(); issues = @(); ghLogin = 'contoso-owner' }
            InModuleScope SoftwareFactory -Parameters @{ t = $target; f = [bool]$ReadThrows } {
                param($t, $f)
                $script:rt = $t; $script:rf = $f
                Mock Read-SfBootstrapTarget { $script:rt }
                Mock Get-SfBranchProtectionState { @{ State = 'protected'; Reason = $null } }
                Mock Get-SfIssueState { 'found' }
                Mock Get-SfWorkerAdminState { @{ State = 'no-admin'; Reason = '' } }
                Mock Get-SfCopilotStartEnvironmentState { if ($script:rf) { throw 'gh: the term is not recognized' }; [ordered]@{ Environment = [ordered]@{ Status = 404; Message = ''; Body = $null }; Policies = $null; EnvironmentSecret = [ordered]@{ Status = 404; Message = ''; Body = $null }; RepositorySecret = [ordered]@{ Status = 404; Message = ''; Body = $null } } }
                $lines = @(Test-SfFactoryReady -Repository 'contoso/app')
                Should -Invoke Get-SfCopilotStartEnvironmentState -Times 0 -Exactly -ParameterFilter { $Repository -cne 'contoso/app' }
                [pscustomobject]@{ Lines = $lines }
            }
        }
    }

    It 'Copilot cloud agent on: one read for the target, and the line says Missing with the private words' {
        $r = Invoke-SfTestReady -CopilotOn $true
        $line = @($r.Lines | Where-Object Check -eq 'Copilot start')[0]
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -Match 'The target is private\.'
        InModuleScope SoftwareFactory { Should -Invoke Get-SfCopilotStartEnvironmentState -Times 1 -Exactly -ParameterFilter { $Repository -ceq 'contoso/app' } }
    }

    It 'Copilot cloud agent off: no read, and the line says Passed' {
        $r = Invoke-SfTestReady -CopilotOn $false
        (@($r.Lines | Where-Object Check -eq 'Copilot start')[0]).Result | Should -BeExactly 'Passed'
        InModuleScope SoftwareFactory { Should -Invoke Get-SfCopilotStartEnvironmentState -Times 0 -Exactly }
    }

    It 'a read that throws is Not known' {
        $r = Invoke-SfTestReady -CopilotOn $true -ReadThrows
        (@($r.Lines | Where-Object Check -eq 'Copilot start')[0]).Result | Should -BeExactly 'Not known'
    }

    It 'the line comes after Merge identity and before Worker admin rights' {
        $r = Invoke-SfTestReady -CopilotOn $true
        $checks = @($r.Lines.Check)
        $checks.IndexOf('Copilot start') | Should -Be ($checks.IndexOf('Merge identity') + 1)
        $checks[-1] | Should -BeExactly 'Worker admin rights'
    }
}
