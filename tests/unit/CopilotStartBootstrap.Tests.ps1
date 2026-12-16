#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-COPILOT-AGENT-START-BOOTSTRAP-1: the bootstrap writes the Copilot start
# workflow, the scripts of the Copilot cloud agent and the module copy, and
# Your actions asks the owner for the token (design section 7, How the Copilot
# cloud agent starts; section 13, step 5).
#
# What is proven here:
# - with the Copilot cloud agent on and the environment factory-copilot-start
#   ready, the pull request holds .github/workflows/factory-copilot-start.yml,
#   the three scripts of the work type and the module copy, also with the
#   GitHub Actions coordinator off;
# - with the environment missing or not known, or no read at all, the pull
#   request holds none of them, and Your actions gives the words of the
#   readiness line Copilot start and the steps for the token;
# - a file the target has is never changed, and a second run plans nothing;
# - a module copy the plan cannot make writes no Copilot start file, and does
#   not stop the bootstrap;
# - Invoke-SfBootstrap reads the environment only when the plan needs it, and
#   a read that throws is Not known;
# - the boundary reads the text of the scripts of the work types.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:allTools = @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'found' }
    $script:copilotAccepts = @('copilot-code-review', 'code-scanning-release-scan')
    $script:workflowPath = '.github/workflows/factory-copilot-start.yml'
    $script:scriptPaths = @(
        '.factory/work-types/copilot-coding-agent/start.ps1'
        '.factory/work-types/copilot-coding-agent/status.ps1'
        '.factory/work-types/copilot-coding-agent/stop.ps1'
    )

    function New-SfTestAnswer {
        <# An answer as Invoke-SfGhReadAnswer gives it. #>
        param([int]$Status, [AllowNull()][object]$Body = $null)
        [ordered]@{ Status = $Status; Message = ''; Body = $Body }
    }
    function New-SfTestState {
        <# What Get-SfCopilotStartEnvironmentState gives. The default is ready. #>
        param(
            [AllowNull()][object]$Environment = (New-SfTestAnswer 200 @{ name = 'factory-copilot-start'; deployment_branch_policy = @{ protected_branches = $false; custom_branch_policies = $true } }),
            [AllowNull()][object]$Policies = (New-SfTestAnswer 200 @{ total_count = 1; branch_policies = @(@{ name = 'main'; type = 'branch' }) }),
            [AllowNull()][object]$EnvironmentSecret = (New-SfTestAnswer 200 @{ name = 'FACTORY_COPILOT_START_TOKEN' }),
            [AllowNull()][object]$RepositorySecret = (New-SfTestAnswer 404)
        )
        [ordered]@{ Environment = $Environment; Policies = $Policies; EnvironmentSecret = $EnvironmentSecret; RepositorySecret = $RepositorySecret }
    }

    function Get-SfBlob { param([string]$Text) InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) Get-SfGitBlobId -Text $t } }
    function New-SfFakeSource {
        <# What Read-SfFactoryModuleSource gives for a factory clone. #>
        $text = "@{ ModuleVersion = '0.1.0' }`n"
        @{ State = 'ok'; Reason = ''; Commit = ('a' * 40); MainRef = 'origin/main'; Files = @(@{ path = 'src/SoftwareFactory/SoftwareFactory.psd1'; text = $text; blob = (Get-SfBlob $text) }); Recorded = $null }
    }
    function New-SfTestTarget {
        param([hashtable]$Files = @{ 'README.md' = "# App`n" }, [AllowNull()][object]$Private = $false)
        $blobs = @{}
        foreach ($k in $Files.Keys) { if ($k.StartsWith('.factory/module/')) { $blobs[$k] = Get-SfBlob $Files[$k] } }
        @{
            repository = 'contoso/app'; defaultBranch = 'main'; private = $Private; hasCommits = $true; paths = @($Files.Keys); files = $Files; blobs = $blobs
            labels = @(); issues = @(@{ number = 2; title = 'Factory control'; author = 'contoso-owner'; labels = @() }); openBootstrapPullRequest = $null
            bootstrapBranchExists = $false; ghLogin = 'contoso-owner'
        }
    }
    function Get-SfPlan {
        <#
            -Choice both: the cloud scheduled task coordinator, so the GitHub
            Actions coordinator is off. -Choice copilot: it is on. -Choice
            claude: the Copilot cloud agent is off.
        #>
        param($Target = (New-SfTestTarget), [string]$Choice = 'both', [AllowNull()][object]$State = (New-SfTestState), [AllowNull()][object]$Source = (New-SfFakeSource))
        $accept = if ($Choice -eq 'copilot') { $script:copilotAccepts } else { @() }
        InModuleScope SoftwareFactory -Parameters @{ t = $Target; tl = $script:allTools; c = $Choice; a = $accept; s = $Source; st = $State } {
            param($t, $tl, $c, $a, $s, $st) New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ acceptUnproven = @($a); tools = $c } -FactorySource $s -CopilotStart $st
        }
    }
    function Get-SfPlanFile {
        param($Plan, [string]$Path)
        $found = @($Plan.Files | Where-Object { $_.path -ceq $Path })
        if ($found.Count -ne 1) { return $null }
        $found[0]
    }
    function Get-SfTemplate {
        param([string]$Name)
        ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot "src/SoftwareFactory/Templates/bootstrap/$Name"))) -replace "`r`n", "`n"
    }
    function Get-SfTestLine {
        <# The readiness line Copilot start for the plan's own registry. #>
        param($Plan, [AllowNull()][object]$State, [AllowNull()][object]$Private = $false)
        $json = (Get-SfPlanFile $Plan '.factory/work-types.json').text
        InModuleScope SoftwareFactory -Parameters @{ j = $json; s = $State; v = $Private } {
            param($j, $s, $v)
            Get-SfCopilotStartLine -Registry (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry -State $s -DefaultBranch 'main' -Private $v
        }
    }
    function Invoke-SfApplyPlan {
        <# The target after the bootstrap pull request is merged. #>
        param($Target, $Plan)
        $files = @{}
        foreach ($k in $Target.files.Keys) { $files[$k] = $Target.files[$k] }
        foreach ($f in $Plan.Files) { if ($f.change -eq 'delete') { $files.Remove($f.path) } else { $files[$f.path] = $f.text } }
        New-SfTestTarget -Files $files -Private $Target.private
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the bootstrap writes the Copilot start when the environment is ready' {

    It 'with -Tools <Choice>, the pull request holds the workflow, the three scripts and the module copy' -ForEach @(
        @{ Choice = 'both' }
        @{ Choice = 'copilot' }
    ) {
        $plan = Get-SfPlan -Choice $Choice
        $plan.Stop | Should -BeFalse
        $workflow = Get-SfPlanFile $plan $script:workflowPath
        $workflow | Should -Not -BeNullOrEmpty
        $workflow.change | Should -Be 'add'
        $workflow.text | Should -BeExactly (InModuleScope SoftwareFactory { Get-SfCopilotStartWorkflowText })
        foreach ($p in $script:scriptPaths) {
            $name = ($p -split '/')[-1]
            (Get-SfPlanFile $plan $p).text | Should -BeExactly (Get-SfTemplate "work-types/copilot-coding-agent/$name") -Because $p
        }
        (Get-SfPlanFile $plan '.factory/module/factory-commit.txt').text | Should -BeExactly (('a' * 40) + "`n")
        (Get-SfPlanFile $plan '.factory/module/src/SoftwareFactory/SoftwareFactory.psd1') | Should -Not -BeNullOrEmpty
    }

    It 'with the GitHub Actions coordinator off, the module copy is there only for the Copilot start' {
        $plan = Get-SfPlan -Choice 'both'
        (Get-SfPlanFile $plan '.github/workflows/factory-coordinator.yml') | Should -BeNullOrEmpty
        @($plan.Files | Where-Object { $_.path.StartsWith('.factory/module/') }).Count | Should -Be 2
        $plan.NeedsFactorySource | Should -BeTrue
    }

    It 'says in the notes that the environment is ready, and Your actions has no token step' {
        $plan = Get-SfPlan
        ($plan.Notes -join "`n") | Should -Match 'The environment factory-copilot-start is ready\. The pull request adds \.github/workflows/factory-copilot-start\.yml'
        ($plan.YourActions -join "`n") | Should -Not -Match 'Copilot start:'
        ($plan.YourActions -join "`n") | Should -Not -Match 'fine-grained personal access token'
    }

    It 'the script check finds no problem of the Copilot cloud agent after this pull request' {
        $plan = Get-SfPlan
        ($plan.YourActions -join "`n") | Should -Not -Match 'copilot-coding-agent/'
        ($plan.YourActions -join "`n") | Should -Match 'The bootstrap writes only the scripts of the Copilot cloud agent\.'
    }

    It 'the default risky paths of the planned settings cover the workflow and the scripts' {
        $plan = Get-SfPlan
        $s = Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text
        foreach ($p in @($script:workflowPath) + $script:scriptPaths) { Test-SfRiskyPath -Settings $s -Path $p | Should -BeTrue -Because $p }
    }

    It 'a second run on the merged pull request plans no file and no pull request' {
        $target = New-SfTestTarget
        $first = Get-SfPlan -Target $target
        $after = Invoke-SfApplyPlan -Target $target -Plan $first
        $second = Get-SfPlan -Target $after
        @($second.Files).Count | Should -Be 0
        $second.PullRequest | Should -BeNullOrEmpty
    }
}

Describe 'the bootstrap refuses the Copilot start when the environment is not ready' {

    It 'writes no workflow and no script, and says why with the readiness words: <Name>' -ForEach @(
        @{ Name = 'no environment'; Env = 404; Policies = $null; Secret = 200; Repo = 404; Private = $false; Result = 'Missing'; Want = 'The target has no GitHub Actions environment factory-copilot-start\.' }
        @{ Name = 'a branch rule that allows more than the default branch'; Env = 200; Policies = 'two'; Secret = 200; Repo = 404; Private = $false; Result = 'Missing'; Want = 'It must allow only the branch main\.' }
        @{ Name = 'a repository secret of the same name'; Env = 200; Policies = 'one'; Secret = 200; Repo = 200; Private = $false; Result = 'Missing'; Want = 'The target has a repository secret FACTORY_COPILOT_START_TOKEN\.' }
        @{ Name = 'a private target on GitHub Free'; Env = 404; Policies = $null; Secret = 404; Repo = 404; Private = $true; Result = 'Missing'; Want = 'On GitHub Free, a private repository has no environment secrets\.' }
        @{ Name = 'a read that failed'; Env = 500; Policies = $null; Secret = 404; Repo = 404; Private = $false; Result = 'Not known'; Want = 'GitHub did not answer the read of the environment factory-copilot-start\.' }
    ) {
        $envAnswer = if ($Env -eq 200) { New-SfTestAnswer 200 @{ name = 'factory-copilot-start'; deployment_branch_policy = @{ protected_branches = $false; custom_branch_policies = $true } } } else { New-SfTestAnswer $Env }
        $pol = switch ($Policies) {
            'one' { New-SfTestAnswer 200 @{ total_count = 1; branch_policies = @(@{ name = 'main'; type = 'branch' }) } }
            'two' { New-SfTestAnswer 200 @{ total_count = 2; branch_policies = @(@{ name = 'main'; type = 'branch' }, @{ name = 'feature/*'; type = 'branch' }) } }
            default { $null }
        }
        $state = New-SfTestState -Environment $envAnswer -Policies $pol -EnvironmentSecret (New-SfTestAnswer $Secret) -RepositorySecret (New-SfTestAnswer $Repo)
        $target = New-SfTestTarget -Private $Private
        $plan = Get-SfPlan -Target $target -State $state
        $plan.Stop | Should -BeFalse
        (Get-SfPlanFile $plan $script:workflowPath) | Should -BeNullOrEmpty
        foreach ($p in $script:scriptPaths) { (Get-SfPlanFile $plan $p) | Should -BeNullOrEmpty -Because $p }
        @($plan.Files | Where-Object { $_.path.StartsWith('.factory/module/') }).Count | Should -Be 0
        $line = Get-SfTestLine -Plan $plan -State $state -Private $Private
        $line.Result | Should -Be $Result
        $mine = @($plan.YourActions | Where-Object { $_.StartsWith("Copilot start: $Result. ", [System.StringComparison]::Ordinal) })
        $mine.Count | Should -Be 1
        $mine[0] | Should -Match $Want
        $mine[0].EndsWith(($line.Detail -creplace '^Not known: ', ''), [System.StringComparison]::Ordinal) | Should -BeTrue
    }

    It 'with no read of the environment, writes nothing of the Copilot start and says Not known' {
        $plan = Get-SfPlan -State $null
        (Get-SfPlanFile $plan $script:workflowPath) | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Match 'Copilot start: Not known\. GitHub did not answer the read of the environment\.'
        ($plan.YourActions -join "`n") | Should -Match 'Until the Copilot start is known, the bootstrap does not write \.github/workflows/factory-copilot-start\.yml\.'
        $plan.NeedsCopilotStart | Should -BeTrue
        $plan.NeedsFactorySource | Should -BeTrue
    }

    It 'Your actions gives the steps for the token and the environment, never a repository secret' {
        $plan = Get-SfPlan -State $null
        $step = @($plan.YourActions | Where-Object { $_ -match 'fine-grained personal access token' })
        $step.Count | Should -Be 1
        $text = $step[0]
        $text | Should -Match 'Give it access to this one repository only\.'
        $text | Should -Match 'Repository permissions: Actions, Contents, Issues and Pull requests: Read and write\. Metadata: Read-only\.'
        $text | Should -Match 'Give the token an expiry date\.'
        $text | Should -Match 'make the environment factory-copilot-start\. Let only the branch main use it\.'
        $text | Should -Match 'Put the token in the environment secret FACTORY_COPILOT_START_TOKEN\. Do not make a repository secret\.'
        $text | Should -Match "docs/owner-actions\.md, action 17"
        $text | Should -Match 'Worker admin rights is Passed'
        $text | Should -Match 'The factory never reads it\.'
    }

    It 'every sentence of the token step has at most 20 words' {
        $plan = Get-SfPlan -State $null
        $text = @($plan.YourActions | Where-Object { $_ -match 'fine-grained personal access token' })[0]
        foreach ($sentence in @($text -split '(?<=\.)\s+' | Where-Object { $_ })) {
            @($sentence -split '\s+' | Where-Object { $_ }).Count | Should -BeLessOrEqual 20 -Because $sentence
        }
    }

    It 'the pull request body carries the readiness words and the token step' {
        $plan = Get-SfPlan -State $null
        $plan.PullRequest.body | Should -Match '- Copilot start: Not known\.'
        $plan.PullRequest.body | Should -Match 'Give the token an expiry date\.'
    }
}

Describe 'the Copilot cloud agent off, the target''s own files, and a copy the plan cannot make' {

    It 'with the Copilot cloud agent off, plans no Copilot start file, needs no read, and says nothing of it' {
        $plan = Get-SfPlan -Choice 'claude' -State $null -Source $null
        (Get-SfPlanFile $plan $script:workflowPath) | Should -BeNullOrEmpty
        $plan.NeedsCopilotStart | Should -BeFalse
        $plan.NeedsFactorySource | Should -BeFalse
        ($plan.YourActions -join "`n") | Should -Not -Match 'Copilot start|FACTORY_COPILOT_START_TOKEN'
    }

    It 'never writes over a Copilot start workflow the target has, and says when it differs' {
        $target = New-SfTestTarget -Files @{ 'README.md' = "# App`n"; '.github/workflows/factory-copilot-start.yml' = "name: Mine`n" }
        $plan = Get-SfPlan -Target $target
        (Get-SfPlanFile $plan $script:workflowPath) | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Match '\.github/workflows/factory-copilot-start\.yml is not the factory''s Copilot start workflow\. The bootstrap does not change it\.'
    }

    It 'never writes over a script the target has, and says when it differs' {
        $target = New-SfTestTarget -Files @{ 'README.md' = "# App`n"; '.factory/work-types/copilot-coding-agent/start.ps1' = "# mine`n" }
        $plan = Get-SfPlan -Target $target
        (Get-SfPlanFile $plan '.factory/work-types/copilot-coding-agent/start.ps1') | Should -BeNullOrEmpty
        (Get-SfPlanFile $plan '.factory/work-types/copilot-coding-agent/stop.ps1') | Should -Not -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Match 'start\.ps1 is not the factory''s start script of GitHub Copilot coding agent\. The bootstrap does not change it\.'
    }

    It 'a script with the template text plans nothing and says nothing' {
        $target = New-SfTestTarget -Files @{ 'README.md' = "# App`n"; '.factory/work-types/copilot-coding-agent/start.ps1' = (Get-SfTemplate 'work-types/copilot-coding-agent/start.ps1') }
        $plan = Get-SfPlan -Target $target
        (Get-SfPlanFile $plan '.factory/work-types/copilot-coding-agent/start.ps1') | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Not -Match 'is not the factory''s start script'
    }

    It 'with the GitHub Actions coordinator off and no factory source, writes no Copilot start file and does not stop' {
        $plan = Get-SfPlan -Choice 'both' -Source $null
        $plan.Stop | Should -BeFalse
        (Get-SfPlanFile $plan $script:workflowPath) | Should -BeNullOrEmpty
        foreach ($p in $script:scriptPaths) { (Get-SfPlanFile $plan $p) | Should -BeNullOrEmpty -Because $p }
        ($plan.YourActions -join "`n") | Should -Match 'Copilot start: Not known\. The bootstrap does not write \.github/workflows/factory-copilot-start\.yml and the scripts of the Copilot cloud agent\.'
    }
}

Describe 'Invoke-SfBootstrap reads the environment only when the plan needs it' {

    It 'reads the environment once, and gives the answers to the second plan' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $true } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @(); files = @{}; blobs = @{}; labels = @(); issues = @(); ghLogin = 'contoso-owner' } }
            Mock Get-SfBranchProtectionState { @{ State = 'not-known'; Reason = 'x' } }
            Mock Get-SfCopilotCodingAgentState { 'found' }
            Mock Read-SfFactoryModuleSource { @{ State = 'ok'; Commit = ('c' * 40); Files = @(); Recorded = $null } }
            Mock Get-SfCopilotStartEnvironmentState { [ordered]@{ Marker = 'from-the-boundary' } }
            Mock New-SfBootstrapPlan { [pscustomobject]@{ Stop = $true; StopReasons = @('x'); Labels = @(); Files = @(); PullRequest = $null; ControlIssue = $null; YourActions = @(); Notes = @(); CiResult = $null; Import = @(); RoleCheck = $null; Repository = 'contoso/app'; NeedsFactorySource = $true; NeedsCopilotStart = $true } }
            $null = Invoke-SfBootstrap -Repository 'contoso/app' -Tools both -PlanOnly
            Should -Invoke Get-SfCopilotStartEnvironmentState -Times 1 -Exactly -ParameterFilter { $Repository -eq 'contoso/app' }
            Should -Invoke New-SfBootstrapPlan -Times 1 -Exactly -ParameterFilter { $null -ne $CopilotStart -and $CopilotStart['Marker'] -eq 'from-the-boundary' }
            Should -Invoke New-SfBootstrapPlan -Times 2 -Exactly
        }
    }

    It 'a read that throws gives the plan no answers: Not known' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $true } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @(); files = @{}; blobs = @{}; labels = @(); issues = @(); ghLogin = 'contoso-owner' } }
            Mock Get-SfBranchProtectionState { @{ State = 'not-known'; Reason = 'x' } }
            Mock Get-SfCopilotCodingAgentState { 'found' }
            Mock Read-SfFactoryModuleSource { throw 'not needed' }
            Mock Get-SfCopilotStartEnvironmentState { throw 'HTTP 502' }
            Mock New-SfBootstrapPlan { [pscustomobject]@{ Stop = $true; StopReasons = @('x'); Labels = @(); Files = @(); PullRequest = $null; ControlIssue = $null; YourActions = @(); Notes = @(); CiResult = $null; Import = @(); RoleCheck = $null; Repository = 'contoso/app'; NeedsFactorySource = $false; NeedsCopilotStart = $true } }
            $null = Invoke-SfBootstrap -Repository 'contoso/app' -Tools both -PlanOnly
            Should -Invoke Read-SfFactoryModuleSource -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPlan -Times 2 -Exactly
            Should -Invoke New-SfBootstrapPlan -Times 1 -Exactly -ParameterFilter { $PSBoundParameters.ContainsKey('CopilotStart') -and $null -eq $CopilotStart }
        }
    }

    It 'reads no environment when the Copilot cloud agent is off' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $false } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @(); files = @{}; blobs = @{}; labels = @(); issues = @(); ghLogin = 'contoso-owner' } }
            Mock Get-SfBranchProtectionState { @{ State = 'not-known'; Reason = 'x' } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Get-SfCopilotStartEnvironmentState { throw 'not needed' }
            Mock New-SfBootstrapPlan { [pscustomobject]@{ Stop = $true; StopReasons = @('x'); Labels = @(); Files = @(); PullRequest = $null; ControlIssue = $null; YourActions = @(); Notes = @(); CiResult = $null; Import = @(); RoleCheck = $null; Repository = 'contoso/app'; NeedsFactorySource = $false; NeedsCopilotStart = $false } }
            $null = Invoke-SfBootstrap -Repository 'contoso/app' -Tools claude -PlanOnly
            Should -Invoke Get-SfCopilotStartEnvironmentState -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPlan -Times 1 -Exactly
        }
    }

    It 'the plan of a real run says it needs the read exactly when the Copilot cloud agent is on' {
        (Get-SfPlan -Choice 'both').NeedsCopilotStart | Should -BeTrue
        (Get-SfPlan -Choice 'copilot').NeedsCopilotStart | Should -BeTrue
        (Get-SfPlan -Choice 'claude').NeedsCopilotStart | Should -BeFalse
    }
}

Describe 'the boundary reads the text of the scripts of the work types' {

    It 'Read-SfBootstrapTarget reads each .ps1 file under .factory/work-types/ of the default branch' {
        InModuleScope SoftwareFactory {
            $script:readPaths = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-SfGitHubRest {
                $b64 = { param($s) @{ content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)) } }
                switch -Regex ($Path) {
                    '^repos/contoso/app$' { return @{ default_branch = 'main' } }
                    'git/trees/main$' {
                        return @{ truncated = $false; tree = @(
                                @{ path = 'README.md'; type = 'blob'; sha = 'r1' }
                                @{ path = '.factory/work-types/copilot-coding-agent/start.ps1'; type = 'blob'; sha = 's1' }
                                @{ path = '.factory/work-types/copilot-coding-agent/notes.txt'; type = 'blob'; sha = 's2' }
                            ) }
                    }
                    'contents/' { $script:readPaths.Add($Path); return (& $b64 "# start`n") }
                    'labels$' { return @() }
                    'issues$' { return @() }
                    '/pulls$' { return @() }
                    '^user$' { return @{ login = 'contoso-owner' } }
                    'git/ref/heads/factory/bootstrap$' { throw 'HTTP 404' }
                }
                throw "unexpected $Path"
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.files['.factory/work-types/copilot-coding-agent/start.ps1'] | Should -BeExactly "# start`n"
            $t.files.ContainsKey('.factory/work-types/copilot-coding-agent/notes.txt') | Should -BeFalse
            $t.files.ContainsKey('README.md') | Should -BeFalse
        }
    }
}

Describe 'one rule for "the Copilot cloud agent is on"' {

    It 'Test-SfCopilotAgentOn: <Case>' -ForEach @(
        @{ Case = 'no registry'; On = $null; Want = $false }
        @{ Case = 'the agent on'; On = $true; Want = $true }
        @{ Case = 'the agent off'; On = $false; Want = $false }
    ) {
        $registry = $null
        if ($null -ne $On) {
            $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json')) | ConvertFrom-Json -AsHashtable
            foreach ($e in $doc['workTypes']) { if ($e['key'] -ceq 'copilot-coding-agent') { $e['on'] = $On } }
            $json = $doc | ConvertTo-Json -Depth 20
            $registry = InModuleScope SoftwareFactory -Parameters @{ j = $json } { param($j) (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry }
        }
        InModuleScope SoftwareFactory -Parameters @{ r = $registry } { param($r) Test-SfCopilotAgentOn -Registry $r } | Should -Be $Want
    }
}
