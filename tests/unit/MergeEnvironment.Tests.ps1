#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MERGE-WORKFLOW-1, the security pass (design section 5, The merge
# identity; section 13, The readiness check): the key of the merge GitHub
# App lives only in the GitHub Actions environment factory-merge. Its branch
# rule is the one thing that keeps the key from a run of a job branch that
# changes the merge workflow. The readiness line Merge environment reads it.
#
# What is proven here:
# - the one rule for an environment that holds a key: the Copilot start and
#   the merge environment both use it, each with its own names and words;
# - the readiness line Merge environment: Passed with no read when the
#   target has no merge workflow; Passed, Missing or Not known from the
#   answers otherwise, never Passed from a read that failed;
# - the boundary read: the same paths as the Copilot start read, with the
#   names of the merge environment;
# - Test-SfFactoryReady reads the environment only when the target has the
#   merge workflow, and the line comes after Copilot start.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    function New-SfTestAnswer {
        <# An answer as Invoke-SfGhReadAnswer gives it. #>
        param([int]$Status, [AllowNull()][object]$Body = $null)
        [ordered]@{ Status = $Status; Message = ''; Body = $Body }
    }
    function New-SfTestState {
        <# A ready merge environment: only main, the secret, no repository secret. #>
        param(
            [AllowNull()][object]$Environment = (New-SfTestAnswer 200 @{ name = 'factory-merge'; deployment_branch_policy = @{ protected_branches = $false; custom_branch_policies = $true } }),
            [AllowNull()][object]$Policies = (New-SfTestAnswer 200 @{ total_count = 1; branch_policies = @(@{ name = 'main'; type = 'branch' }) }),
            [AllowNull()][object]$EnvironmentSecret = (New-SfTestAnswer 200 @{ name = 'FACTORY_MERGE_KEY' }),
            [AllowNull()][object]$RepositorySecret = (New-SfTestAnswer 404)
        )
        [ordered]@{ Environment = $Environment; Policies = $Policies; EnvironmentSecret = $EnvironmentSecret; RepositorySecret = $RepositorySecret }
    }
    function Get-SfTestLine {
        param([bool]$HasWorkflow = $true, $State, [AllowNull()][object]$Private = $false)
        InModuleScope SoftwareFactory -Parameters @{ h = $HasWorkflow; s = $State; v = $Private } {
            param($h, $s, $v)
            Get-SfMergeEnvironmentLine -HasWorkflow $h -State $s -DefaultBranch 'main' -Private $v
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the readiness line Merge environment (Get-SfMergeEnvironmentLine)' {

    It 'the environment and the secret have one name each, as the merge workflow uses them' {
        (InModuleScope SoftwareFactory { Get-SfMergeEnvironmentName }) | Should -BeExactly 'factory-merge'
        (InModuleScope SoftwareFactory { Get-SfMergeKeySecretName }) | Should -BeExactly 'FACTORY_MERGE_KEY'
        $text = InModuleScope SoftwareFactory { Get-SfBootstrapTemplateText -Name 'factory-merge.yml' }
        $text | Should -Match '(?m)^\s+environment: factory-merge\s*$'
        $text | Should -Match 'secrets\.FACTORY_MERGE_KEY'
    }

    It 'Passed with no read when the target has no merge workflow' {
        $line = Get-SfTestLine -HasWorkflow $false -State $null
        $line.Check | Should -BeExactly 'Merge environment'
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -BeExactly 'The target has no merge workflow .github/workflows/factory-merge.yml. It needs no environment factory-merge.'
    }

    It 'Passed when the environment allows only the default branch, and the line says what no sandbox run has measured' {
        $line = Get-SfTestLine -State (New-SfTestState)
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -BeExactly 'The environment factory-merge allows only the branch main, and holds the secret FACTORY_MERGE_KEY. The repository has no secret of that name. No sandbox run has measured yet that the branch rule keeps the secret from a run of another branch.'
    }

    It 'Missing: <Name>' -ForEach @(
        @{ Name = 'no environment'; Key = 'Environment'; Value = @{ Status = 404; Message = ''; Body = $null }; Words = 'The target has no GitHub Actions environment factory-merge.' }
        @{ Name = 'every branch'; Key = 'Environment'; Value = @{ Status = 200; Message = ''; Body = @{ name = 'factory-merge'; deployment_branch_policy = $null } }; Words = 'The environment factory-merge lets every branch use it. Set its deployment branches to Selected branches and tags, with only the branch main.' }
        @{ Name = 'protected branches'; Key = 'Environment'; Value = @{ Status = 200; Message = ''; Body = @{ name = 'factory-merge'; deployment_branch_policy = @{ protected_branches = $true; custom_branch_policies = $false } } }; Words = 'The environment factory-merge lets every protected branch use it. Set its deployment branches to Selected branches and tags, with only the branch main.' }
        @{ Name = 'a job branch too'; Key = 'Policies'; Value = @{ Status = 200; Message = ''; Body = @{ total_count = 2; branch_policies = @(@{ name = 'main'; type = 'branch' }, @{ name = 'factory/job-*'; type = 'branch' }) } }; Words = 'The environment factory-merge allows these branches and tags: branch main, branch factory/job-*. It must allow only the branch main.' }
        @{ Name = 'a tag named main'; Key = 'Policies'; Value = @{ Status = 200; Message = ''; Body = @{ total_count = 1; branch_policies = @(@{ name = 'main'; type = 'tag' }) } }; Words = 'The environment factory-merge allows these branches and tags: tag main. It must allow only the branch main.' }
        @{ Name = 'no key in the environment'; Key = 'EnvironmentSecret'; Value = @{ Status = 404; Message = ''; Body = $null }; Words = 'The environment factory-merge has no secret FACTORY_MERGE_KEY.' }
        @{ Name = 'a repository secret of the same name'; Key = 'RepositorySecret'; Value = @{ Status = 200; Message = ''; Body = @{ name = 'FACTORY_MERGE_KEY' } }; Words = 'The target has a repository secret FACTORY_MERGE_KEY. Any account with write access can read it. Delete it, and keep the key only in the environment.' }
    ) {
        $doc = New-SfTestState
        $doc[$Key] = $Value
        $line = Get-SfTestLine -State $doc
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -BeLike "*$Words*"
        $line.Detail | Should -Match 'The factory''s docs/owner-actions\.md, action 14, gives the steps\.$'
    }

    It 'a private target with no environment: the words say that the merge workflow cannot get the key there' {
        $words = 'The target is private. On GitHub Free, a private repository has no environment secrets. There the merge workflow cannot get the key of the merge GitHub App. A public target, or GitHub Pro, Team or Enterprise, has them.'
        (Get-SfTestLine -State (New-SfTestState -Environment (New-SfTestAnswer 404)) -Private $true).Detail | Should -BeLike "*$words*"
        (Get-SfTestLine -State (New-SfTestState -Environment (New-SfTestAnswer 404)) -Private $false).Detail | Should -Not -BeLike "*$words*"
    }

    It 'Not known, never Passed, when a read failed: <Key>' -ForEach @(
        @{ Key = 'Environment' }, @{ Key = 'Policies' }, @{ Key = 'EnvironmentSecret' }, @{ Key = 'RepositorySecret' }
    ) {
        $doc = New-SfTestState
        $doc[$Key] = @{ Status = 0; Message = ''; Body = $null }
        (Get-SfTestLine -State $doc).Result | Should -BeExactly 'Not known'
    }

    It 'Not known when the boundary gave no state for a target with the merge workflow' {
        (Get-SfTestLine -State $null).Result | Should -BeExactly 'Not known'
    }
}

Describe 'the boundary read of the merge environment (Get-SfMergeEnvironmentState)' {
    BeforeEach {
        $script:calls = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubCall {
            $q = if ($Query -and $Query.Count) { '?' + (@($Query.Keys | Sort-Object | ForEach-Object { "$_=$($Query[$_])" }) -join '&') } else { '' }
            $script:calls.Add("$Method $Path$q")
            if ($Path -match '/environments/factory-merge$') { return [pscustomobject]@{ Ok = $true; Status = 200; Text = '{"name":"factory-merge","deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}' } }
            if ($Path -match 'deployment-branch-policies$') { return [pscustomobject]@{ Ok = $true; Status = 200; Text = '{"total_count":1,"branch_policies":[{"name":"main","type":"branch"}]}' } }
            if ($Path -match '/environments/factory-merge/secrets/') { return [pscustomobject]@{ Ok = $true; Status = 200; Text = '{"name":"FACTORY_MERGE_KEY"}' } }
            [pscustomobject]@{ Ok = $false; Status = 404; Text = '{"message":"Not Found"}' }
        }
    }

    It 'reads the environment, its branch rule, its secret and a repository secret, with GET only' {
        $state = InModuleScope SoftwareFactory { Get-SfMergeEnvironmentState -Repository 'contoso/app' }
        @($script:calls) | Should -Be @(
            'GET repos/contoso/app/environments/factory-merge'
            'GET repos/contoso/app/environments/factory-merge/deployment-branch-policies?per_page=100'
            'GET repos/contoso/app/environments/factory-merge/secrets/FACTORY_MERGE_KEY'
            'GET repos/contoso/app/actions/secrets/FACTORY_MERGE_KEY'
        )
        (InModuleScope SoftwareFactory -Parameters @{ s = $state } { param($s) (Get-SfMergeEnvironmentLine -HasWorkflow $true -State $s -DefaultBranch 'main' -Private $false).Result }) | Should -BeExactly 'Passed'
    }
}

Describe 'Test-SfFactoryReady reads the merge environment only when the target has the merge workflow' {
    BeforeAll {
        function Invoke-SfTestReady {
            param([bool]$HasWorkflow, [switch]$ReadThrows)
            $paths = @('.factory/work-types.json') + @(if ($HasWorkflow) { '.github/workflows/factory-merge.yml' })
            $reg = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
            $target = @{ repository = 'contoso/app'; defaultBranch = 'main'; private = $false; hasCommits = $true; paths = $paths; files = @{ '.factory/work-types.json' = $reg }; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
            InModuleScope SoftwareFactory -Parameters @{ t = $target; f = [bool]$ReadThrows } {
                param($t, $f)
                $script:rt = $t; $script:rf = $f
                Mock Read-SfBootstrapTarget { $script:rt }
                Mock Get-SfBranchProtectionState { @{ State = 'protected'; Reason = $null } }
                Mock Get-SfIssueState { 'found' }
                Mock Get-SfWorkerAdminState { @{ State = 'no-admin'; Reason = '' } }
                Mock Get-SfCopilotStartEnvironmentState { $null }
                Mock Get-SfMergeEnvironmentState { if ($script:rf) { throw 'gh: the term is not recognized' }; [ordered]@{ Environment = [ordered]@{ Status = 404; Message = ''; Body = $null }; Policies = $null; EnvironmentSecret = [ordered]@{ Status = 404; Message = ''; Body = $null }; RepositorySecret = [ordered]@{ Status = 404; Message = ''; Body = $null } } }
                [pscustomobject]@{ Lines = @(Test-SfFactoryReady -Repository 'contoso/app') }
            }
        }
    }

    It 'with the merge workflow: one read for the target, and the line says Missing' {
        $r = Invoke-SfTestReady -HasWorkflow $true
        (@($r.Lines | Where-Object Check -eq 'Merge environment')[0]).Result | Should -BeExactly 'Missing'
        InModuleScope SoftwareFactory { Should -Invoke Get-SfMergeEnvironmentState -Times 1 -Exactly -ParameterFilter { $Repository -ceq 'contoso/app' } }
    }

    It 'with no merge workflow: no read, and the line says Passed' {
        $r = Invoke-SfTestReady -HasWorkflow $false
        (@($r.Lines | Where-Object Check -eq 'Merge environment')[0]).Result | Should -BeExactly 'Passed'
        InModuleScope SoftwareFactory { Should -Invoke Get-SfMergeEnvironmentState -Times 0 -Exactly }
    }

    It 'a read that throws is Not known' {
        $r = Invoke-SfTestReady -HasWorkflow $true -ReadThrows
        (@($r.Lines | Where-Object Check -eq 'Merge environment')[0]).Result | Should -BeExactly 'Not known'
    }

    It 'the line comes after Copilot start and before Worker admin rights' {
        $checks = @((Invoke-SfTestReady -HasWorkflow $true).Lines.Check)
        $checks.IndexOf('Merge environment') | Should -Be ($checks.IndexOf('Copilot start') + 1)
        $checks[-1] | Should -BeExactly 'Worker admin rights'
    }
}
