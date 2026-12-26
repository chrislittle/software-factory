#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-INSTALL-NOVICE-1: the install a novice can run (design section 13).
# - -Tools claude|copilot|both: only those tools are on, and the choices a
#   sandbox probe measured are accepted and named as not proven.
# - The proof not-built (work-types v2): no owner can accept it.
# - One Your actions line for the branch protection of the default branch.
# - The control issue: found by its title and an owner author, or made by the
#   pull request step, with its number in the settings file it proposes; a
#   version 1 settings file moves to version 2; default trusted sources.
# - The catalogue's needs and agentFile replace fixed lists in the code.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # SF-RETRY-1: the boundary waits before a retry and between two writes.
    # No test here sleeps: the wait is mocked for the whole file.
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:noTools = @{ gh = $true; claudeCode = $false; copilotCli = $false; copilotCodingAgent = 'not-found' }
    $script:allTools = @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'found' }

    function New-SfTestTarget {
        param([hashtable]$Files = @{ 'README.md' = "# App`n" }, [object[]]$Issues = @(), [string[]]$Labels = @(), $Protection = $null, $OpenPullRequest = $null)
        $t = @{
            repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @($Files.Keys); files = $Files
            labels = $Labels; issues = $Issues; openBootstrapPullRequest = $OpenPullRequest; bootstrapBranches = @(); ghLogin = 'contoso-owner'
        }
        if ($Protection) { $t['branchProtection'] = $Protection }
        $t
    }

    # SF-WORKTYPE-STARTER-SET-1: the catalogue sets on only the starter set.
    # A test here that names -Tools claude or both is about the settings, the
    # control issue or Your actions, not the choice of work types. So the
    # owner also names the cloud scheduled task coordinator (no module copy of
    # the GitHub Actions coordinator is needed) and the two Claude cloud
    # reviewers, which no probe measured. -NoOwnerAccepts leaves them out.
    $script:claudeOwnerAccepts = @('routines-coordinator', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer')

    function Get-SfPlan {
        param($Target, $Tools = $script:noTools, [string]$Choice, [string[]]$Accept = @(), [switch]$NoOwnerAccepts)
        if (-not $NoOwnerAccepts -and $Choice -in @('claude', 'both')) { $Accept = @($Accept) + $script:claudeOwnerAccepts }
        InModuleScope SoftwareFactory -Parameters @{ t = $Target; tl = $Tools; c = $Choice; a = $Accept } {
            param($t, $tl, $c, $a) New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ acceptUnproven = @($a); tools = $c }
        }
    }

    function Get-SfPlanFile {
        param($Plan, [string]$Path)
        $found = @($Plan.Files | Where-Object { $_.path -ceq $Path })
        if ($found.Count -ne 1) { return $null }
        $found[0]
    }

    function Get-SfRegistryDoc {
        param($Plan)
        (Get-SfPlanFile $Plan '.factory/work-types.json').text | ConvertFrom-Json -AsHashtable
    }

    function Get-SfEntry {
        param($Doc, [string]$Key)
        @($Doc.workTypes | Where-Object { $_.key -ceq $Key })[0]
    }

    function Read-SfRegistryText {
        param([string]$Json)
        InModuleScope SoftwareFactory -Parameters @{ j = $Json } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
    }

    $script:catalogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))
    $script:copilotNeeds = @('copilot-cli', 'copilot-coding-agent', 'copilot-plan', 'azure')
    $script:v1Settings = @'
{
  "schemaVersion": 1,
  "risk": { "securityPassPaths": [".github/**", ".factory/**"], "layer2ScanPaths": [] },
  "paidTests": [],
  "ciRunners": ["ubuntu-latest"],
  "release": { "workflow": "release.yml" },
  "factoryMergesByItself": false,
  "spendLimits": { "azureUsdPerMonth": 0, "claudeApiUsdPerMonth": 0, "paidReviewsPerMonth": 0, "routineRunsPerHour": 7, "paidTestUsdPerMonth": 0 },
  "trustedSources": []
}
'@
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe '-Tools: the owner names his tools, not work type keys' {

    It 'with -Tools claude and no tool found on this PC, plans with no stop, and only Claude work types are on' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude'
        $plan.Stop | Should -BeFalse
        $doc = Get-SfRegistryDoc $plan
        $on = @($doc.workTypes | Where-Object on)
        $on.Count | Should -BeGreaterThan 3
        foreach ($e in $on) { $e.needs | Should -BeIn @('claude', 'none') -Because $e.key }
        foreach ($k in 'copilot-cli-pc-builder', 'copilot-coding-agent', 'copilot-cli-decider', 'copilot-code-review') { (Get-SfEntry $doc $k).on | Should -BeFalse -Because $k }
    }

    It 'with -Tools claude, accepts the measured to-prove choices of the starter set and names each one as not proven' {
        # Changed on purpose by SF-WORKTYPE-STARTER-SET-1: -Tools accepts only
        # the measured to-prove work types of the starter set. Before, it set
        # the routine coordinator and the routine decider on too.
        $made = InModuleScope SoftwareFactory -Parameters @{ tl = $script:noTools } { param($tl) New-SfBootstrapRegistryText -Tools $tl -CiRunners @('ubuntu-latest') -ToolChoice 'claude' }
        $doc = $made.Text | ConvertFrom-Json -AsHashtable
        foreach ($k in 'github-actions-coordinator', 'claude-cloud-builder') {
            (Get-SfEntry $doc $k).on | Should -BeTrue -Because $k
            (Get-SfEntry $doc $k).ownerAcceptsUnproven | Should -BeTrue -Because $k
        }
        foreach ($k in 'routines-coordinator', 'routine-decider') {
            (Get-SfEntry $doc $k).on | Should -BeFalse -Because $k
            (Get-SfEntry $doc $k).ownerAcceptsUnproven | Should -BeFalse -Because $k
        }
        $notes = $made.Notes -join "`n"
        foreach ($name in 'GitHub Actions workflow coordinator', 'Claude cloud builder') {
            $notes | Should -Match ('You chose -Tools claude, so the bootstrap set the ' + [regex]::Escape($name) + ' on\. It is not proven\.')
        }
        $notes | Should -Not -Match 'routine'
    }

    It 'with -Tools claude, accepts no choice that no sandbox probe measured' {
        $doc = Get-SfRegistryDoc (Get-SfPlan (New-SfTestTarget) -Choice 'claude')
        (Get-SfEntry $doc 'claude-api-decider').ownerAcceptsUnproven | Should -BeFalse
        # The two Claude cloud reviewers are on only because the owner named them.
        $made = InModuleScope SoftwareFactory -Parameters @{ tl = $script:noTools } { param($tl) New-SfBootstrapRegistryText -Tools $tl -CiRunners @('ubuntu-latest') -ToolChoice 'claude' }
        $alone = $made.Text | ConvertFrom-Json -AsHashtable
        foreach ($k in 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') { (Get-SfEntry $alone $k).ownerAcceptsUnproven | Should -BeFalse -Because $k }
    }

    It 'with -Tools both, plans with no stop, and sets on no Copilot choice that is not in the starter set' {
        # Changed on purpose by SF-WORKTYPE-STARTER-SET-1: before, -Tools both
        # set the measured Copilot CLI decider on too.
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'both'
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        $doc = Get-SfRegistryDoc $plan
        (Get-SfEntry $doc 'copilot-cli-decider').on | Should -BeFalse
        (Get-SfEntry $doc 'copilot-cli-decider').ownerAcceptsUnproven | Should -BeFalse
        (Get-SfEntry $doc 'routines-coordinator').ownerAcceptsUnproven | Should -BeTrue
    }

    It 'with -Tools copilot, turns on only the GitHub Actions coordinator of the starter set, and no Claude work type' {
        # Changed on purpose by SF-WORKTYPE-STARTER-SET-1: the starter set has
        # no Copilot work type (SF-WORKTYPE-STARTER-SET-COPILOT-1).
        $made = InModuleScope SoftwareFactory -Parameters @{ tl = $script:allTools } { param($tl) New-SfBootstrapRegistryText -Tools $tl -CiRunners @('ubuntu-latest') -ToolChoice 'copilot' }
        $doc = $made.Text | ConvertFrom-Json -AsHashtable
        $on = @($doc.workTypes | Where-Object on)
        @($on | ForEach-Object { $_.key }) | Should -Be @('github-actions-coordinator')
        foreach ($k in 'claude-code-pc-builder', 'routines-coordinator', 'claude-reviewer', 'claude-cloud-builder', 'claude-cloud-reviewer') { (Get-SfEntry $doc $k).on | Should -BeFalse -Because $k }
    }

    It 'with -Tools copilot, stops on the builder, the reviewer and the release security scan only: the GitHub Actions coordinator fills the coordinator' {
        # Changed on purpose by SF-ACTIONS-BOOTSTRAP-1 and SF-TOOLS-COPILOT-1:
        # the GitHub Actions coordinator is measured and built, so the
        # coordinator no longer stops a Copilot owner. No Copilot reviewer
        # and no release security scan are measured yet (SF-TOOLS-COPILOT-2).
        # SF-WORKTYPE-STARTER-SET-1: the starter set has no Copilot builder,
        # and the decider waits for the owner, so it never stops the plan.
        $plan = Get-SfPlan (New-SfTestTarget) -Tools $script:allTools -Choice 'copilot'
        $plan.Stop | Should -BeTrue
        $why = $plan.StopReasons -join ' '
        $why | Should -Not -Match 'the coordinator'
        $why | Should -Match 'No choice is on for a builder'
        $why | Should -Match 'No choice is on for a reviewer'
        $why | Should -Match 'No choice is on for the release security scan'
        $why | Should -Not -Match 'the decider'
    }

    It 'stops on a -Tools choice it does not know' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'gemini'
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match "does not know the tools 'gemini'"
    }

    It 'Invoke-SfBootstrap gives -Tools to the plan' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $false; copilotCli = $false } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @(); files = @{}; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Get-SfBranchProtectionState { @{ State = 'not-protected'; Reason = $null } }
            Mock New-SfBootstrapPlan { New-SfBootstrapStop -Repository 'contoso/app' -Reason 'r' }
            $null = Invoke-SfBootstrap -Repository 'contoso/app' -Tools claude -PlanOnly
            Should -Invoke New-SfBootstrapPlan -Times 1 -Exactly -ParameterFilter { $Owner['tools'] -eq 'claude' }
        }
    }

    It 'tools/Install-SfFactory.ps1 hands -Tools to the bootstrap' {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools/Install-SfFactory.ps1'))
        $text | Should -Match "\`$bootstrapArgs\['Tools'\] = \`$Tools"
        $text | Should -Match 'Invoke-SfBootstrap @bootstrapArgs'
    }
}

Describe 'the proof not-built: no owner can accept it' {

    It 'the catalogue marks the Azure Functions app coordinator not-built, and off' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 5
        $azure = Get-SfEntry $doc 'azure-functions-coordinator'
        $azure.proof | Should -Be 'not-built'
        $azure.on | Should -BeFalse
        (Read-SfRegistryText $script:catalogText).Result | Should -Be 'ok'
    }

    It 'accepting it stops the plan and names the role, even when its tool is there' {
        $plan = Get-SfPlan (New-SfTestTarget) -Tools $script:allTools -Accept @('azure-functions-coordinator', 'routines-coordinator', 'routine-decider')
        $plan.Stop | Should -BeTrue
        $why = $plan.StopReasons -join ' '
        $why | Should -Match 'You accepted the Azure Functions app coordinator for the coordinator\. It is not built, so no owner can accept it\.'
        $plan.Files | Should -BeNullOrEmpty
        $plan.Labels | Should -BeNullOrEmpty
    }

    It 'keeps a not-built entry off and unaccepted even when its tool is there and the owner names it' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $b = Get-SfEntry $doc 'claude-cloud-builder'; $b.proof = 'not-built'; $b.Remove('measuredBy')
        $catalog = $doc | ConvertTo-Json -Depth 10
        $made = InModuleScope SoftwareFactory -Parameters @{ c = $catalog } {
            param($c)
            $script:planted = $c
            Mock Get-SfBootstrapTemplateText -ParameterFilter { $Name -eq 'work-types.catalog.json' } { $script:planted }
            New-SfBootstrapRegistryText -Tools @{ gh = $true; claudeCode = $true } -Accept @('claude-cloud-builder') -CiRunners @('ubuntu-latest') -ToolChoice 'claude'
        }
        $entry = Get-SfEntry ($made.Text | ConvertFrom-Json -AsHashtable) 'claude-cloud-builder'
        $entry.on | Should -BeFalse
        $entry.ownerAcceptsUnproven | Should -BeFalse
    }

    It 'gives the Azure Functions app the need azure, which the bootstrap never finds' {
        InModuleScope SoftwareFactory {
            Get-SfBootstrapToolNeed -Key 'azure-functions-coordinator' | Should -Be 'azure'
            Test-SfBootstrapToolPresent -Need 'azure' -Tools @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'found' } | Should -BeFalse
            Test-SfBootstrapToolPresent -Need 'azure' -Tools @{} -ToolChoice 'copilot' | Should -BeFalse
        }
    }

    It 'a not-built entry is never usable, even on and accepted' {
        InModuleScope SoftwareFactory {
            Test-SfWorkTypeUsable -Entry @{ on = $true; proof = 'not-built'; ownerAcceptsUnproven = $true } | Should -BeFalse
            Test-SfWorkTypeUsable -Entry @{ on = $true; proof = 'to-prove'; ownerAcceptsUnproven = $true } | Should -BeTrue
            Test-SfWorkTypeUsable -Entry @{ on = $true; proof = 'proven'; ownerAcceptsUnproven = $false } | Should -BeTrue
        }
    }

    It 'the role check does not count a not-built coordinator set on by hand, and says it is not built' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        foreach ($e in $doc.workTypes) { if ($e.key -eq 'routines-coordinator') { $e.on = $false } }
        $azure = Get-SfEntry $doc 'azure-functions-coordinator'; $azure.on = $true; $azure.ownerAcceptsUnproven = $true
        foreach ($k in 'routine-decider') { (Get-SfEntry $doc $k).ownerAcceptsUnproven = $true }
        $read = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $read.Result | Should -Be 'ok'
        $roles = InModuleScope SoftwareFactory -Parameters @{ r = $read.Registry } { param($r) Test-SfRegistryRoles -Registry $r }
        $roles.MissingRoles | Should -Contain 'coordinator'
        ($roles.Reasons -join ' ') | Should -Match 'The Azure Functions app coordinator is not built\. No owner can accept it\.'
    }

    It 'routing never gives a job to a not-built builder, and says it is not built' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        foreach ($e in @($doc.workTypes | Where-Object { @($_.roles) -contains 'builder' })) { $e.on = $false }
        $b = Get-SfEntry $doc 'claude-cloud-builder'; $b.proof = 'not-built'; $b.on = $true; $b.ownerAcceptsUnproven = $true
        $b.Remove('measuredBy')
        $read = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $read.Result | Should -Be 'ok'
        $settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
        $answer = InModuleScope SoftwareFactory -Parameters @{ r = $read.Registry; t = $settingsText } {
            param($r, $t) Select-SfWorkType -Registry $r -Job @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $false } -Settings (Read-SfTargetSettings -Json $t)
        }
        $answer.WorkType | Should -BeNullOrEmpty
        $answer.Reason | Should -Match 'Claude cloud builder \(not built\)|Claude cloud builder can take it, and it is not built'
        $answer.Reason | Should -Match 'the factory builds'
    }
}

Describe 'the work-type registry reads versions 1, 2, 3 and 5' {

    BeforeAll {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion = 1
        foreach ($e in $doc.workTypes) {
            foreach ($f in 'needs', 'agentFile', 'measuredBy', 'timeLimitMinutes') { $e.Remove($f) }
            if ($e.proof -eq 'not-built') { $e.proof = 'to-prove' }
        }
        $script:v1Doc = $doc
    }

    It 'reads a version 1 registry, which has none of the version 2 fields' {
        (Read-SfRegistryText ($script:v1Doc | ConvertTo-Json -Depth 10)).Result | Should -Be 'ok'
    }

    It 'refuses a version 1 registry with the version 2 field <_>' -ForEach @('needs', 'agentFile', 'measuredBy') {
        $field = $_
        $doc = ($script:v1Doc | ConvertTo-Json -Depth 10) | ConvertFrom-Json -AsHashtable
        $value = switch ($field) { 'needs' { 'claude' } 'agentFile' { @{ path = '.claude/agents/factory-builder.md'; role = 'builder' } } 'measuredBy' { @('SF-DECIDER-1') } }
        $doc.workTypes[0][$field] = $value
        $r = Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)
        $r.Result | Should -Be 'not-known'
        $r.Reason | Should -Match "schema version 1, and claude-code-pc-builder has the field '$field'"
    }

    It 'refuses a version 1 registry with the proof not-built' {
        $doc = ($script:v1Doc | ConvertTo-Json -Depth 10) | ConvertFrom-Json -AsHashtable
        (Get-SfEntry $doc 'azure-functions-coordinator').proof = 'not-built'
        (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Reason | Should -Match 'has the proof not-built of version 2'
    }

    # SF-WORKER-TIME-LIMIT-1 made version 5 from version 3: version 4 is on no
    # main, and it is refused by name.
    It 'refuses version 4 by name' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion = 4
        (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Reason | Should -Match 'schema version 4\. This factory reads versions 1, 2, 3 and 5\.'
    }

    It 'refuses a version 2 agentFile path outside the agent folders' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $doc.workTypes[0].agentFile.path = '.github/workflows/ci.yml'
        (Read-SfRegistryText ($doc | ConvertTo-Json -Depth 10)).Result | Should -Be 'not-known'
    }

    It 'gives every catalogue entry a need' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $doc.workTypes.Count | Should -BeGreaterThan 10
        foreach ($e in $doc.workTypes) { $e.needs | Should -Not -BeNullOrEmpty -Because $e.key }
    }
}

Describe 'branch protection: one true line in Your actions' {

    It 'reads <Status> "<Message>" as <State>' -ForEach @(
        @{ Status = 200; Message = ''; State = 'protected' }
        @{ Status = 403; Message = 'Upgrade to GitHub Pro or make this repository public to enable this feature.'; State = 'not-protected' }
        @{ Status = 404; Message = 'Branch not protected'; State = 'not-protected' }
        @{ Status = 403; Message = 'Resource not accessible by integration'; State = 'not-known' }
        @{ Status = 404; Message = 'Not Found'; State = 'not-known' }
        @{ Status = 502; Message = ''; State = 'not-known' }
        @{ Status = 0; Message = ''; State = 'not-known' }
    ) {
        $r = InModuleScope SoftwareFactory -Parameters @{ s = $Status; m = $Message } { param($s, $m) ConvertTo-SfBranchProtectionState -Status $s -Message $m }
        $r.State | Should -Be $State
    }

    It 'the boundary reads <Case>' -ForEach @(
        # SF-READY-PROOF-1: a classic HTTP 200 alone is no longer protected.
        # A rule that asks all three needs is (tests/unit/BranchRules.Tests.ps1).
        # SF-READY-BYPASS-1: enforce_admins is a required field of the answer;
        # a rule that admins can bypass, or with no enforce_admins, is not protected.
        @{ Case = 'a rule with all three needs as protected'; Exit = 0; Out = '{"required_pull_request_reviews":{"required_approving_review_count":0},"required_status_checks":{"strict":true,"contexts":["CI result"],"checks":[]},"enforce_admins":{"url":"x","enabled":true},"allow_force_pushes":{"enabled":false}}'; Err = ''; State = 'protected' }
        @{ Case = 'a bare rule with no fields as not known, when the rulesets read gives no list'; Exit = 0; Out = '{"url":"x"}'; Err = ''; State = 'not-known' }
        @{ Case = 'the plan answer (measured in factory-sandbox) as not protected'; Exit = 1; Out = '{"message":"Upgrade to GitHub Pro or make this repository public to enable this feature.","status":"403"}'; Err = 'gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)'; State = 'not-protected' }
        @{ Case = 'another 403 as not known'; Exit = 1; Out = '{"message":"Must have admin rights to Repository.","status":"403"}'; Err = 'gh: Must have admin rights to Repository. (HTTP 403)'; State = 'not-known' }
        @{ Case = 'no answer as not known'; Exit = 1; Out = ''; Err = 'error connecting to api.github.com'; State = 'not-known' }
    ) {
        $case = $_
        InModuleScope SoftwareFactory -Parameters @{ c = $case } {
            param($c)
            $script:case = $c
            $script:ghArgs = [System.Collections.Generic.List[string]]::new()
            Mock gh {
                foreach ($a in $args) { $script:ghArgs.Add([string]$a) }
                $global:LASTEXITCODE = $script:case.Exit
                if ($script:case.Err) { Write-Error $script:case.Err -ErrorAction Continue }
                $script:case.Out
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.State | Should -Be $c.State
            $script:ghArgs | Should -Contain 'repos/contoso/app/branches/main/protection'
            ($script:ghArgs -join ' ') | Should -Match '--method GET'
        }
    }

    It 'the boundary reads a gh that throws as not known' {
        InModuleScope SoftwareFactory {
            Mock gh { throw 'gh is not there' }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -Be 'not-known'
        }
    }

    It 'writes "<Says>" for <State>' -ForEach @(
        @{ State = 'protected'; Says = 'main is protected\. Its rules require a pull request and the status check CI result, and they block force pushes\.' }
        @{ State = 'not-protected'; Says = 'main is not protected\. Any account with write access can push to it\. Branch protection needs GitHub Pro or Team, or a public repository\.' }
        @{ State = 'not-known'; Says = 'Branch protection of main: Not known\. GitHub answered HTTP 502\.' }
    ) {
        $plan = Get-SfPlan (New-SfTestTarget -Protection @{ State = $State; Reason = 'GitHub answered HTTP 502.' }) -Choice 'claude'
        $lines = @($plan.YourActions | Where-Object { $_ -match 'protect' })
        $lines.Count | Should -Be 1
        $lines[0] | Should -Match $Says
    }

    It 'says Not known when nothing was read' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude'
        ($plan.YourActions -join "`n") | Should -Match 'Branch protection of main: Not known\. The bootstrap did not read it\.'
    }

    It 'Invoke-SfBootstrap reads the protection of the default branch and gives it to the plan' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $false; copilotCli = $false } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'trunk'; hasCommits = $true; paths = @(); files = @{}; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Get-SfBranchProtectionState { @{ State = 'not-protected'; Reason = $null } }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -Tools claude -AcceptUnproven 'routines-coordinator', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer' -PlanOnly
            Should -Invoke Get-SfBranchProtectionState -Times 1 -Exactly -ParameterFilter { $Branch -eq 'trunk' -and $Repository -eq 'contoso/app' }
            ($r.Report -join "`n") | Should -Match 'trunk is not protected'
        }
    }
}

Describe 'the control issue and the settings the bootstrap proposes' {

    It 'plans to make the control issue for a new settings file, and names no control issue action' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude'
        $plan.ControlIssue.Make | Should -BeTrue
        $plan.ControlIssue.Title | Should -BeExactly 'Factory control'
        ($plan.YourActions -join "`n") | Should -Not -Match 'Make one issue'
        ($plan.PullRequest.body) | Should -Match "made the issue 'Factory control'"
    }

    It 'takes an open control issue that the gh account made, and writes its number' {
        $issues = @(@{ number = 12; title = 'Factory control'; author = 'contoso-owner'; labels = @() })
        $plan = Get-SfPlan (New-SfTestTarget -Issues $issues) -Choice 'claude'
        $plan.ControlIssue.Make | Should -BeFalse
        $plan.ControlIssue.Number | Should -Be 12
        (Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text).controlIssue | Should -Be 12
        $plan.Import | Should -BeNullOrEmpty
    }

    It 'never takes <Case>' -ForEach @(
        @{ Case = 'an issue another account made'; Issue = @{ number = 12; title = 'Factory control'; author = 'someone-else'; labels = @() } }
        @{ Case = 'an issue with another title'; Issue = @{ number = 12; title = 'factory control'; author = 'contoso-owner'; labels = @() } }
        @{ Case = 'an issue with no author'; Issue = @{ number = 12; title = 'Factory control'; labels = @() } }
    ) {
        $plan = Get-SfPlan (New-SfTestTarget -Issues @($Issue)) -Choice 'claude'
        $plan.ControlIssue.Make | Should -BeTrue
        (Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text).controlIssue | Should -BeNullOrEmpty
    }

    It 'takes the lowest number when an owner made two' {
        $issues = @(@{ number = 30; title = 'Factory control'; author = 'contoso-owner' }, @{ number = 21; title = 'Factory control'; author = 'contoso-owner' })
        (Get-SfPlan (New-SfTestTarget -Issues $issues) -Choice 'claude').ControlIssue.Number | Should -Be 21
    }

    It 'writes the default trusted sources of -Tools claude, and the schema accepts them' {
        # SF-VERDICT-SOURCE-1 review: the reviewer and security reviewer
        # defaults stay, because the bootstrap writes factoryMergesByItself
        # false and the owner's merge press is the check. The guard refuses
        # them only when the factory merges by itself (design section 5).
        $text = (Get-SfPlanFile (Get-SfPlan (New-SfTestTarget) -Choice 'claude') '.factory/settings.json').text
        $s = Read-SfTargetSettings -Json $text
        $s.factoryMergesByItself | Should -BeFalse
        @($s.trustedSources).Count | Should -Be 4
        foreach ($kind in 'coordinator', 'reviewer', 'securityReviewer') {
            $src = @($s.trustedSources | Where-Object { $_.kind -eq $kind })
            $src.Count | Should -Be 1 -Because $kind
            $src[0].login | Should -BeExactly 'contoso-owner'
            $src[0].performedViaGitHubApp | Should -BeExactly 'claude'
        }
        $l2 = @($s.trustedSources | Where-Object { $_.kind -eq 'layer2ScanRecord' })
        $l2[0].login | Should -BeExactly 'contoso-owner'
        $l2[0].performedViaGitHubApp | Should -BeNullOrEmpty
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json'))
        Test-Json -Json $text -Schema $schema -ErrorAction SilentlyContinue | Should -BeTrue
    }

    It 'with -Tools <Choice>, Your actions says what it wrote, and asks for one reviewer GitHub App for both reviewers before the factory merges by itself' -ForEach @(
        @{ Choice = 'claude' }
        @{ Choice = 'both' }
    ) {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice $Choice
        $actions = @($plan.YourActions)
        $wrote = @($actions | Where-Object { $_ -match '^Check the trusted sources' })
        $wrote | Should -BeExactly @('Check the trusted sources in .factory/settings.json. The bootstrap wrote contoso-owner through the Claude GitHub App for the coordinator, the reviewer and the security reviewer. It wrote contoso-owner with no GitHub App for the layer-2 scan record.')
        $shared = @($actions | Where-Object { $_ -match 'which a builder, the coordinator or the decider also uses' })
        $shared | Should -BeExactly @((@(
                    'The reviewer and the security reviewer post as contoso-owner, which a builder, the coordinator or the decider also uses. While you press merge, this works.'
                    'Before you let the factory merge by itself, make one GitHub App for the reviewer and the security reviewer.'
                    'Put its login and its GitHub App name in both sources. The factory''s docs/owner-actions.md, action 11, gives the steps.'
                ) -join ' '))
        @($actions | Where-Object { $_ -match 'Add trusted sources for the reviewer' }).Count | Should -Be 0
    }

    It 'an owner''s version 2 settings file that merges by itself with the reviewer on the owner''s login: Your actions says the guard refuses those verdicts' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        $doc.factoryMergesByItself = $true
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = (ConvertTo-Json $doc -Depth 20) }) -Choice 'claude'
        $shared = @($plan.YourActions | Where-Object { $_ -match 'which a builder, the coordinator or the decider also uses' })
        $shared.Count | Should -Be 1
        $shared[0] | Should -Match '^The reviewer and the security reviewer post as contoso-owner, which a builder, the coordinator or the decider also uses\. The factory merges by itself, so the guard refuses their verdicts\. Before you let'
    }

    It 'an owner''s version 2 settings file with the reviewer and the security reviewer on their own GitHub App: no line about a shared account' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        $doc.factoryMergesByItself = $true
        foreach ($src in @($doc.trustedSources | Where-Object { $_.kind -in 'reviewer', 'securityReviewer' })) { $src.login = 'contoso-review[bot]'; $src.performedViaGitHubApp = 'contoso-review' }
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = (ConvertTo-Json $doc -Depth 20) }) -Choice 'claude'
        $plan.Stop | Should -BeFalse
        @($plan.YourActions | Where-Object { $_ -match 'which a builder, the coordinator or the decider also uses' }).Count | Should -Be 0
        @($plan.YourActions | Where-Object { $_ -match 'Add trusted sources for the reviewer' }).Count | Should -Be 0
    }

    # SF-DECIDER-SOURCE-1 (design section 5, The decider's identity): Your
    # actions says when the settings file has no decider source, and when
    # its decider source posts as an account that another role uses. The
    # rule is the reader's own (Get-SfDeciderRefusedLogin).
    It 'with -Tools <Choice>, the bootstrap writes no decider source, and Your actions says so once' -ForEach @(
        @{ Choice = 'claude' }
        @{ Choice = 'both' }
    ) {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice $Choice
        $doc = (Get-SfPlanFile $plan '.factory/settings.json').text | ConvertFrom-Json -AsHashtable
        @($doc.trustedSources | Where-Object { $_.kind -eq 'decider' }).Count | Should -Be 0
        $said = @($plan.YourActions | Where-Object { $_ -match 'trusted source for the decider|^The decider source' })
        $said | Should -BeExactly @((@(
                    '.factory/settings.json has no trusted source for the decider. No comment counts as an answer of the decider.'
                    'Each new job waits for you, also when all its job facts are on labels.'
                    'Make a decider GitHub App of its own. The factory''s docs/owner-actions.md, action 16, gives the steps.'
                ) -join ' '))
    }

    It 'an owner''s settings file with a decider GitHub App of its own: no line about the decider' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        @($doc.trustedSources | Where-Object { $_.kind -eq 'decider' -and $_.login -eq 'contoso-decider[bot]' }).Count | Should -Be 1
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = (ConvertTo-Json $doc -Depth 20) }) -Choice 'claude'
        $plan.Stop | Should -BeFalse
        @($plan.YourActions | Where-Object { $_ -match 'trusted source for the decider|^The decider source' }).Count | Should -Be 0
    }

    It 'an owner''s settings file whose decider source posts as <What>: Your actions names the login, once' -ForEach @(
        @{ What = 'the owner, through the GitHub App claude: a decider in a cloud scheduled task'; Login = 'Contoso-Owner'; App = 'claude' }
        @{ What = 'the login of the reviewer GitHub App'; Login = 'CONTOSO-REVIEW[bot]'; App = 'contoso-decider' }
        @{ What = 'github-actions[bot]'; Login = 'github-actions[bot]'; App = 'github-actions' }
    ) {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        foreach ($src in @($doc.trustedSources | Where-Object { $_.kind -in 'reviewer', 'securityReviewer' })) { $src.login = 'contoso-review[bot]'; $src.performedViaGitHubApp = 'contoso-review' }
        foreach ($src in @($doc.trustedSources | Where-Object { $_.kind -eq 'decider' })) { $src.login = $Login; $src.performedViaGitHubApp = $App }
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = (ConvertTo-Json $doc -Depth 20) }) -Choice 'claude'
        $said = @($plan.YourActions | Where-Object { $_ -match '^The decider source' })
        $said | Should -BeExactly @((@(
                    "The decider source posts as $Login, which another role of the factory also uses. The coordinator counts no answer from it."
                    'Make a decider GitHub App of its own. The factory''s docs/owner-actions.md, action 16, gives the steps.'
                ) -join ' '))
        @($plan.YourActions | Where-Object { $_ -match 'has no trusted source for the decider' }).Count | Should -Be 0
    }

    It 'a fresh -Tools claude settings file and a routine SHIP: the guard allows while the owner presses merge, asks for the test record only with a testRecord section, and refuses when the factory merges by itself' {
        # SF-VERDICT-SOURCE-1 review, must fix 1: the merge command on a new
        # target must work while the owner presses merge.
        # SF-FAIL-BEFORE-PASS-AFTER-1: the bootstrap writes no testRecord
        # section, because no part writes the record yet
        # (SF-TEST-RECORD-WRITER-1). So the test record check is off on a
        # new target, and the guard allows. With the section, it refuses.
        $settingsDoc = (Get-SfPlanFile (Get-SfPlan (New-SfTestTarget) -Choice 'claude') '.factory/settings.json').text | ConvertFrom-Json -AsHashtable
        $proof = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/merge-proof.json')) | ConvertFrom-Json -AsHashtable
        # The control issue and the version are filled by the bootstrap's pull request step and the item; they are not what this test reads.
        $settingsDoc.controlIssue = 1
        $settingsDoc.versionInWork = $proof.settings.versionInWork
        $proof.settings = $settingsDoc
        $proof.review.source = @{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        $proof.securityPass.source = @{ kind = 'securityReviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        $settingsDoc.Contains('testRecord') | Should -BeFalse
        $allow = Test-SfMergeAllowed -ProofJson (ConvertTo-Json $proof -Depth 30) | ConvertFrom-Json -AsHashtable
        @($allow.reasons | ForEach-Object { $_.text }) -join ' | ' | Should -BeNullOrEmpty
        $allow.decision | Should -Be 'allow'
        $proof.settings.testRecord = @{}
        $withSection = Test-SfMergeAllowed -ProofJson (ConvertTo-Json $proof -Depth 30) | ConvertFrom-Json -AsHashtable
        $withSection.decision | Should -Be 'refuse'
        @($withSection.reasons | ForEach-Object { $_.text }) -join ' | ' | Should -BeExactly 'Test record: the record is not from a trusted test record source.'
        $proof.settings.Remove('testRecord')
        $proof.settings.factoryMergesByItself = $true
        $refuse = Test-SfMergeAllowed -ProofJson (ConvertTo-Json $proof -Depth 30) | ConvertFrom-Json -AsHashtable
        $refuse.decision | Should -Be 'refuse'
        @($refuse.reasons | ForEach-Object { $_.text }) | Should -Contain 'Review: the verdict comes from an account that a builder, the coordinator or the decider can also use.'
    }

    It 'writes no trusted source with <Case>, and keeps the action' -ForEach @(
        @{ Case = '-Tools copilot (no Copilot source is measured)'; Choice = 'copilot' }
        @{ Case = 'no -Tools'; Choice = '' }
    ) {
        $doc = InModuleScope SoftwareFactory -Parameters @{ c = $Choice } { param($c) @(Get-SfDefaultTrustedSource -ToolChoice $c -Login 'contoso-owner') }
        @($doc).Count | Should -Be 0
        $plan = Get-SfPlan (New-SfTestTarget) -Tools @{ gh = $true; claudeCode = $true; copilotCli = $false; copilotCodingAgent = 'not-found' } -Accept @('routines-coordinator', 'routine-decider', 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer')
        ($plan.YourActions -join "`n") | Should -Match 'Add the trusted sources'
    }

    # SF-FAIL-BEFORE-PASS-AFTER-1, review round 1: the bootstrap runs the
    # moves in order, version 1 to 2 to 3 (design section 15).
    # SF-GAMING-REVIEW-1: and on to version 4.
    # SF-JOB-FACTS-1: and on to version 5.
    # SF-TEST-RECORD-WRITER-1: and on to version 6. SF-DECIDER-1: version 7.
    # SF-ROUTE-BUILDER-HOST-1: version 8. SF-MERGE-WORKFLOW-1: version 9.
    # SF-RISKY-GLOB-1: version 10.
    It 'moves a version 1 settings file to version 10, through versions 2, 3, 4, 5, 6, 7, 8 and 9, and keeps every field the owner wrote' {
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = $script:v1Settings }) -Choice 'claude'
        $plan.Stop | Should -BeFalse
        $f = Get-SfPlanFile $plan '.factory/settings.json'
        $f.change | Should -Be 'change'
        $s = Read-SfTargetSettings -Json $f.text
        # The reader's result always says the newest version, so the version the bootstrap
        # wrote is read from the text. The move to 3 adds no testRecord
        # section and no testRecord source: the check stays off. The move to
        # 4 adds no gamingCheck: the gaming check stays off. The move to 5
        # adds no complexity: the defaults apply. The move to 6 changes the
        # version only. The move to 8 writes the old default of a complex
        # job, the PC only, so the file means what it meant
        # (SF-ROUTE-BUILDER-HOST-1, review round 1).
        $moved = $f.text | ConvertFrom-Json -AsHashtable
        $moved['schemaVersion'] | Should -Be 10
        $moved.Contains('testRecord') | Should -BeFalse
        $moved.Contains('gamingCheck') | Should -BeFalse
        @($moved['complexity'].Keys) | Should -Be @('complex')
        @($moved['complexity']['complex'].Keys) | Should -Be @('runsOn')
        @($s.complexity.complex.runsOn) | Should -Be @('pc')
        $s.gamingCheck | Should -BeFalse
        @($moved.trustedSources | Where-Object { $_.kind -ceq 'testRecord' }).Count | Should -Be 0
        @($s.owners) | Should -BeExactly @('contoso-owner')
        $s.versionInWork | Should -BeNullOrEmpty
        $s.spendLimits.routineRunsPerHour | Should -Be 7
        @($s.trustedSources).Count | Should -Be 4
        $plan.ControlIssue.Make | Should -BeTrue
        ($plan.Notes -join "`n") | Should -Match 'has schema version 1\. The pull request moves it to version 10\.'
    }

    It 'while a bootstrap branch is in the way, says the next pull request moves the file and makes the issue, and claims no write' {
        $t = New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = $script:v1Settings }
        $t.bootstrapBranches = @(@{ name = 'factory/bootstrap'; commit = 'c' * 40; history = 'not-in-default'; reason = '' })
        $plan = Get-SfPlan $t -Choice 'claude'
        $plan.Files | Should -BeNullOrEmpty
        $plan.ControlIssue.Make | Should -BeFalse
        $plan.ControlIssue.Later | Should -BeTrue
        $all = $plan.YourActions -join "`n"
        $all | Should -Not -Match 'Make one issue'
        $all | Should -Not -Match 'The bootstrap wrote'
        ($plan.Notes -join "`n") | Should -Match 'The next bootstrap pull request moves it to version 10'
        $lines = InModuleScope SoftwareFactory -Parameters @{ p = $plan } { param($p) ConvertTo-SfBootstrapReport -Plan $p -Applied $false }
        ($lines -join "`n") | Should -Match "Control issue: none yet\. The bootstrap makes the issue 'Factory control' with its next pull request\."
    }

    It 'stops when a version 1 settings file stays refused after the move, and says so' {
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ '.factory/settings.json' = '{"schemaVersion": 1}' }) -Choice 'claude'
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match 'has schema version 1\. The bootstrap moves it to version 10, but the reader refuses the result'
    }

    It 'never changes a version 2 settings file that names no control issue; it names the issue it found' {
        $own = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json'))
        $issues = @(@{ number = 12; title = 'Factory control'; author = 'contoso-owner' })
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ '.factory/settings.json' = $own } -Issues $issues) -Choice 'claude'
        Get-SfPlanFile $plan '.factory/settings.json' | Should -BeNullOrEmpty
        $plan.ControlIssue.Make | Should -BeFalse
        ($plan.YourActions -join "`n") | Should -Match "Write 12 as controlIssue in \.factory/settings\.json\. Issue #12, 'Factory control', is the control issue\."
    }

    It 'leaves the control issue and the lock issue out of the backlog import' {
        $own = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
        $s = Read-SfTargetSettings -Json $own
        $issues = @(
            @{ number = [long]$s.controlIssue; title = 'Control'; author = 'contoso-owner'; labels = @() }
            @{ number = 999; title = 'A real backlog issue'; author = 'contoso-owner'; labels = @() })
        if ($s.coordinator.lockIssue) { $issues += @{ number = [long]$s.coordinator.lockIssue; title = 'Locks'; author = 'contoso-owner'; labels = @() } }
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ '.factory/settings.json' = $own } -Issues $issues) -Choice 'claude'
        @($plan.Import | ForEach-Object source) | Should -Be @('#999')
    }

    It 'writes the number into the settings text exactly as a second run plans it' {
        $first = Get-SfPlan (New-SfTestTarget) -Choice 'claude'
        $planned = (Get-SfPlanFile $first '.factory/settings.json').text
        $set = InModuleScope SoftwareFactory -Parameters @{ t = $planned } { param($t) Set-SfSettingsControlIssue -Text $t -Number 42 }
        $again = Get-SfPlan (New-SfTestTarget -Issues @(@{ number = 42; title = 'Factory control'; author = 'contoso-owner' })) -Choice 'claude'
        $set | Should -BeExactly (Get-SfPlanFile $again '.factory/settings.json').text
    }

    It 'vouches for its own open pull request after it made the control issue (a run killed after the pull request)' {
        $first = Get-SfPlan (New-SfTestTarget) -Choice 'claude'
        $files = @(foreach ($f in $first.Files) {
                $text = if ($f.path -eq '.factory/settings.json') { InModuleScope SoftwareFactory -Parameters @{ t = $f.text } { param($t) Set-SfSettingsControlIssue -Text $t -Number 42 } } else { $f.text }
                @{ path = $f.path; status = 'added'; text = $text }
            })
        $open = @{ number = 7; branch = 'factory/bootstrap'; url = 'https://example.com/pull/7'; author = 'contoso-owner'; base = 'main'; headCommit = ('a1' * 20); commitCount = 1; parentInDefault = $true; files = $files }
        $issues = @(@{ number = 42; title = 'Factory control'; author = 'contoso-owner' })
        $plan = Get-SfPlan (New-SfTestTarget -Issues $issues -OpenPullRequest $open) -Choice 'claude'
        $plan.Stop | Should -BeFalse
        $plan.ControlIssue.Make | Should -BeFalse
        $plan.Files | Should -BeNullOrEmpty
    }

    It 'makes no second control issue when a run stopped after it made one (kill-resume)' {
        # Run 1 made issue 42, then the branch write failed. Run 2 reads the
        # target with that issue: it plans no new issue and uses 42.
        $issues = @(@{ number = 42; title = 'Factory control'; author = 'contoso-owner' })
        $plan = Get-SfPlan (New-SfTestTarget -Issues $issues) -Choice 'claude'
        $plan.ControlIssue.Make | Should -BeFalse
        (Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text).controlIssue | Should -Be 42
    }

    It 'the pull request step makes the issue first, then writes its number into the settings file it commits' {
        InModuleScope SoftwareFactory {
            $script:calls = [System.Collections.Generic.List[string]]::new()
            $script:treeBody = $null
            Mock Invoke-SfGitHubRest {
                $script:calls.Add("$Method $Path")
                if ($Method -eq 'POST' -and $Path -eq 'repos/contoso/app/issues') { return @{ number = 42 } }
                if ($Path -like '*/git/commits/bbbb*') { return @{ tree = @{ sha = '7' * 40 } } }
                if ($Path -like '*/git/trees') { $script:treeBody = $Body; return @{ sha = 'tree1' } }
                if ($Path -like '*/git/commits') { return @{ sha = 'c' * 40 } }
                if ($Path -like '*/git/refs') { return @{} }
                if ($Path -like '*/pulls') { return @{ number = 5; html_url = 'https://example.com/pull/5' } }
                throw "No answer for $Method $Path"
            }
            $settings = (New-SfBootstrapSettingsText -CiRunners @('ubuntu-latest') -ReleaseWorkflow 'release.yml' -Owner 'contoso-owner')
            $files = @([pscustomobject]@{ path = '.factory/settings.json'; text = $settings; change = 'add' })
            $progress = @{}
            $pr = New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch 'factory/bootstrap' -Files $files -Title 'T' -Body 'B' -Progress $progress -ControlIssue @{ title = 'Factory control'; body = 'b' }
            $script:calls[0] | Should -Be 'POST repos/contoso/app/issues'
            $progress['ControlIssueNumber'] | Should -Be 42
            $pr.controlIssue | Should -Be 42
            $sent = @($script:treeBody['tree'] | Where-Object { $_.path -eq '.factory/settings.json' })[0].content
            (Read-SfTargetSettings -Json $sent).controlIssue | Should -Be 42
        }
    }

    It 'the pull request step makes no issue when none is asked' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                if ($Path -like '*/git/commits/bbbb*') { return @{ tree = @{ sha = '7' * 40 } } }
                if ($Path -like '*/git/trees') { return @{ sha = 'tree1' } }
                if ($Path -like '*/git/commits') { return @{ sha = 'c' * 40 } }
                if ($Path -like '*/pulls') { return @{ number = 5; html_url = 'https://example.com/pull/5' } }
                @{}
            }
            $null = New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch 'factory/bootstrap' -Files @([pscustomobject]@{ path = 'a'; text = 'b'; change = 'add' }) -Title 'T' -Body 'B'
            Should -Invoke Invoke-SfGitHubRest -Times 0 -Exactly -ParameterFilter { $Path -like '*/issues' }
        }
    }

    It 'Invoke-SfBootstrap asks the pull request step for the control issue, and the report names the issue it made' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $false; copilotCli = $false } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; headCommit = 'b' * 40; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); ghLogin = 'contoso-owner'; bootstrapBranches = @() } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Get-SfBranchProtectionState { @{ State = 'not-protected'; Reason = $null } }
            Mock New-SfGitHubLabel { }
            Mock New-SfBootstrapPullRequest { $Progress['ControlIssueNumber'] = 42; [pscustomobject]@{ number = 5; url = 'https://example.com/pull/5'; controlIssue = 42 } }
            $r = Invoke-SfBootstrap -Repository 'contoso/app' -Tools claude -AcceptUnproven 'routines-coordinator', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer'
            $r.Applied | Should -BeTrue
            Should -Invoke New-SfBootstrapPullRequest -Times 1 -Exactly -ParameterFilter { $ControlIssue -and $ControlIssue['title'] -eq 'Factory control' }
            $r.Made.ControlIssueNumber | Should -Be 42
            ($r.Report -join "`n") | Should -Match "Control issue: the bootstrap made issue #42, 'Factory control'"
        }
    }

    It 'when the issue write fails, the report says the issue may be there and a second run finds it' {
        InModuleScope SoftwareFactory {
            $plan = New-SfBootstrapStop -Repository 'contoso/app' -Reason 'x'
            $plan.Stop = $false
            $lines = ConvertTo-SfBootstrapReport -Plan $plan -Applied $false -Made @{ Error = 'timeout'; Step = 'make the control issue'; Kind = 'write'; Labels = @() }
            ($lines -join "`n") | Should -Match 'The control issue may now be in contoso/app.*It finds the issue by its title'
        }
    }
}

Describe 'the catalogue says what each work type needs: a new entry needs no code' {

    It 'a new catalogue entry is on, gets its worker label and its agent file, with no change to the code' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $new = ($doc.workTypes | Where-Object key -eq 'claude-cloud-builder' | ConvertTo-Json -Depth 10) | ConvertFrom-Json -AsHashtable
        $new.key = 'contoso-builder'; $new.name = 'Contoso builder'; $new.order = 99; $new.proof = 'proven'; $new.on = $true
        $new.Remove('measuredBy')
        $new.agentFile = @{ path = '.claude/agents/factory-contoso-builder.md'; role = 'builder' }
        $doc.workTypes = @($doc.workTypes) + $new
        $catalog = $doc | ConvertTo-Json -Depth 10
        $plan = InModuleScope SoftwareFactory -Parameters @{ c = $catalog } {
            param($c)
            $script:planted = $c
            Mock Get-SfBootstrapTemplateText -ParameterFilter { $Name -eq 'work-types.catalog.json' } { $script:planted }
            Get-SfBootstrapToolNeed -Key 'contoso-builder' | Should -Be 'claude'
            $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
            New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $true; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ acceptUnproven = @('routines-coordinator', 'routine-decider', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') }
        }
        $plan.Stop | Should -BeFalse
        (Get-SfEntry (Get-SfRegistryDoc $plan) 'contoso-builder').on | Should -BeTrue
        @($plan.Labels | ForEach-Object name) | Should -Contain 'worker:contoso-builder'
        @($plan.Files | ForEach-Object path) | Should -Contain '.claude/agents/factory-contoso-builder.md'
    }

    It 'has no fixed list of work type keys in the bootstrap plan code' {
        . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
        $code = Get-SfCodeOnly -Path (Join-Path $script:repoRoot 'src/SoftwareFactory/Private/bootstrap/BootstrapPlan.ps1')
        foreach ($k in 'claude-code-pc-builder', 'copilot-cli-reviewer', 'claude-security-release-scan', 'code-scanning-release-scan') {
            $code | Should -Not -Match ([regex]::Escape("'$k'")) -Because $k
        }
    }
}

Describe 'review round 1 (SF-INSTALL-NOVICE-1)' {

    It 'keeps a non-empty trustedSources list of a version 1 file as the owner wrote it' {
        $doc = $script:v1Settings | ConvertFrom-Json -AsHashtable
        $doc.trustedSources = @(@{ kind = 'reviewer'; login = 'contoso-reviewer'; performedViaGitHubApp = $null })
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = ($doc | ConvertTo-Json -Depth 10) }) -Choice 'claude'
        $s = Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text
        @($s.trustedSources).Count | Should -Be 1
        $s.trustedSources[0].login | Should -BeExactly 'contoso-reviewer'
        $s.trustedSources[0].kind | Should -BeExactly 'reviewer'
    }

    It 'keeps the key order of a version 1 file, whatever the order' {
        $text = '{"trustedSources":[],"schemaVersion":1,"spendLimits":{"azureUsdPerMonth":0,"claudeApiUsdPerMonth":0,"paidReviewsPerMonth":0,"routineRunsPerHour":0,"paidTestUsdPerMonth":0},"risk":{"securityPassPaths":[],"layer2ScanPaths":[]},"paidTests":[],"ciRunners":["ubuntu-latest"],"release":{"workflow":"release.yml"},"factoryMergesByItself":false}'
        $out = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion2 -Text $t -Owner 'contoso-owner' }
        $keys = @([regex]::Matches($out, '(?m)^  "([A-Za-z]+)":') | ForEach-Object { $_.Groups[1].Value })
        $keys | Should -Be @('schemaVersion', 'trustedSources', 'spendLimits', 'risk', 'paidTests', 'ciRunners', 'release', 'factoryMergesByItself', 'owners', 'controlIssue', 'versionInWork')
    }

    # SF-FAIL-BEFORE-PASS-AFTER-1, review round 1 (design section 15: one
    # move for each schema version step, run in order).
    It 'the move of version 2 to version 3 changes the version only, keeps each field in its order, and the reader accepts the result' {
        $text = '{"trustedSources":[{"kind":"reviewer","login":"contoso-review[bot]","performedViaGitHubApp":"contoso-review"}],"schemaVersion":2,"owners":["contoso-owner"],"controlIssue":4,"versionInWork":"1.2.0","spendLimits":{"azureUsdPerMonth":0,"claudeApiUsdPerMonth":0,"paidReviewsPerMonth":0,"routineRunsPerHour":7,"paidTestUsdPerMonth":0},"risk":{"securityPassPaths":["src/**"],"layer2ScanPaths":[]},"paidTests":[],"ciRunners":["ubuntu-latest"],"release":{"workflow":"release.yml"},"factoryMergesByItself":false}'
        $out = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion3 -Text $t }
        $again = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion3 -Text $t }
        $out | Should -BeExactly $again
        $keys = @([regex]::Matches($out, '(?m)^  "([A-Za-z]+)":') | ForEach-Object { $_.Groups[1].Value })
        $keys | Should -Be @('trustedSources', 'schemaVersion', 'owners', 'controlIssue', 'versionInWork', 'spendLimits', 'risk', 'paidTests', 'ciRunners', 'release', 'factoryMergesByItself')
        $before = $text | ConvertFrom-Json -AsHashtable
        $after = $out | ConvertFrom-Json -AsHashtable
        $after['schemaVersion'] | Should -Be 3
        $before['schemaVersion'] = 3
        ($after | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($before | ConvertTo-Json -Depth 10 -Compress)
        $s = Read-SfTargetSettings -Json $out
        $s.spendLimits.routineRunsPerHour | Should -Be 7
        $s.PSObject.Properties['testRecord'] | Should -BeNullOrEmpty -Because 'the move writes no testRecord section: the check stays off'
    }

    It 'the move of version 2 to version 3 refuses a text of <What>' -ForEach @(
        @{ What = 'version 1'; Text = '{"schemaVersion":1}' }
        @{ What = 'version 3'; Text = '{"schemaVersion":3}' }
        @{ What = 'no version'; Text = '{"owners":[]}' }
        @{ What = 'a version as text'; Text = '{"schemaVersion":"2"}' }
    ) {
        { InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) ConvertTo-SfSettingsVersion3 -Text $t } } | Should -Throw -ExpectedMessage '*is not of schema version 2*'
    }

    # SF-GAMING-REVIEW-1 (design section 15): version 4 added gamingCheck,
    # optional and off by default, so the move changes the version only.
    It 'the move of version 3 to version 4 changes the version only, keeps each field in its order, and the reader accepts the result' {
        $text = '{"trustedSources":[{"kind":"reviewer","login":"contoso-review[bot]","performedViaGitHubApp":"contoso-review"}],"schemaVersion":3,"owners":["contoso-owner"],"controlIssue":4,"versionInWork":"1.2.0","spendLimits":{"azureUsdPerMonth":0,"claudeApiUsdPerMonth":0,"paidReviewsPerMonth":0,"routineRunsPerHour":7,"paidTestUsdPerMonth":0},"risk":{"securityPassPaths":["src/**"],"layer2ScanPaths":[]},"testRecord":{"notNeededPaths":["docs/**"]},"paidTests":[],"ciRunners":["ubuntu-latest"],"release":{"workflow":"release.yml"},"factoryMergesByItself":false}'
        $out = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion4 -Text $t }
        $again = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion4 -Text $t }
        $out | Should -BeExactly $again
        $keys = @([regex]::Matches($out, '(?m)^  "([A-Za-z]+)":') | ForEach-Object { $_.Groups[1].Value })
        $keys | Should -Be @('trustedSources', 'schemaVersion', 'owners', 'controlIssue', 'versionInWork', 'spendLimits', 'risk', 'testRecord', 'paidTests', 'ciRunners', 'release', 'factoryMergesByItself')
        $before = $text | ConvertFrom-Json -AsHashtable
        $after = $out | ConvertFrom-Json -AsHashtable
        $after['schemaVersion'] | Should -Be 4
        $before['schemaVersion'] = 4
        ($after | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($before | ConvertTo-Json -Depth 10 -Compress)
        $s = Read-SfTargetSettings -Json $out
        @($s.testRecord.notNeededPaths) | Should -Be @('docs/**')
        $s.gamingCheck | Should -BeFalse -Because 'the move writes no gamingCheck: the gaming check stays off'
    }

    It 'the move of version 3 to version 4 refuses a text of <What>' -ForEach @(
        @{ What = 'version 2'; Text = '{"schemaVersion":2}' }
        @{ What = 'version 4'; Text = '{"schemaVersion":4}' }
        @{ What = 'no version'; Text = '{"owners":[]}' }
        @{ What = 'a version as text'; Text = '{"schemaVersion":"3"}' }
    ) {
        { InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) ConvertTo-SfSettingsVersion4 -Text $t } } | Should -Throw -ExpectedMessage '*is not of schema version 3*'
    }

    # SF-JOB-FACTS-1 (design section 15): version 5 added complexity,
    # optional, with a default for each value, so the move changes the
    # version only.
    It 'the move of version 4 to version 5 changes the version only, keeps each field in its order, and the reader accepts the result' {
        $text = '{"trustedSources":[{"kind":"reviewer","login":"contoso-review[bot]","performedViaGitHubApp":"contoso-review"}],"schemaVersion":4,"gamingCheck":true,"owners":["contoso-owner"],"controlIssue":4,"versionInWork":"1.2.0","spendLimits":{"azureUsdPerMonth":0,"claudeApiUsdPerMonth":0,"paidReviewsPerMonth":0,"routineRunsPerHour":7,"paidTestUsdPerMonth":0},"risk":{"securityPassPaths":["src/**"],"layer2ScanPaths":[]},"paidTests":[],"ciRunners":["ubuntu-latest"],"release":{"workflow":"release.yml"},"factoryMergesByItself":false}'
        $out = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion5 -Text $t }
        $again = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) ConvertTo-SfSettingsVersion5 -Text $t }
        $out | Should -BeExactly $again
        $keys = @([regex]::Matches($out, '(?m)^  "([A-Za-z]+)":') | ForEach-Object { $_.Groups[1].Value })
        $keys | Should -Be @('trustedSources', 'schemaVersion', 'gamingCheck', 'owners', 'controlIssue', 'versionInWork', 'spendLimits', 'risk', 'paidTests', 'ciRunners', 'release', 'factoryMergesByItself')
        $before = $text | ConvertFrom-Json -AsHashtable
        $after = $out | ConvertFrom-Json -AsHashtable
        $after['schemaVersion'] | Should -Be 5
        $before['schemaVersion'] = 5
        ($after | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($before | ConvertTo-Json -Depth 10 -Compress)
        $s = Read-SfTargetSettings -Json $out
        $s.gamingCheck | Should -BeTrue
        @($s.complexity.simple.runsOn) | Should -Be @('pc', 'github-hosted-runner', 'anthropic-cloud') -Because 'the move writes no complexity: the defaults apply'
    }

    It 'the move of version 4 to version 5 refuses a text of <What>' -ForEach @(
        @{ What = 'version 3'; Text = '{"schemaVersion":3}' }
        @{ What = 'version 5'; Text = '{"schemaVersion":5}' }
        @{ What = 'no version'; Text = '{"owners":[]}' }
        @{ What = 'a version as text'; Text = '{"schemaVersion":"4"}' }
    ) {
        { InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) ConvertTo-SfSettingsVersion5 -Text $t } } | Should -Throw -ExpectedMessage '*is not of schema version 4*'
    }

    # SF-ROUTE-BUILDER-HOST-1: the moves ended at version 8. SF-MERGE-WORKFLOW-1: they ended at version 9.
    # SF-RISKY-GLOB-1: they end at version 10.
    It 'the moves run in order from the version of the file: <From> to 10' -ForEach @(
        @{ From = 1 }
        @{ From = 2 }
        @{ From = 3 }
        @{ From = 4 }
        @{ From = 5 }
        @{ From = 6 }
        @{ From = 7 }
        @{ From = 8 }
        @{ From = 9 }
        @{ From = 10 }
    ) {
        $one = $script:v1Settings
        $two = InModuleScope SoftwareFactory -Parameters @{ t = $one } { param($t) ConvertTo-SfSettingsVersion2 -Text $t -Owner 'contoso-owner' -ControlIssue 4 }
        $three = InModuleScope SoftwareFactory -Parameters @{ t = $two } { param($t) ConvertTo-SfSettingsVersion3 -Text $t }
        $four = InModuleScope SoftwareFactory -Parameters @{ t = $three } { param($t) ConvertTo-SfSettingsVersion4 -Text $t }
        $five = InModuleScope SoftwareFactory -Parameters @{ t = $four } { param($t) ConvertTo-SfSettingsVersion5 -Text $t }
        $six = InModuleScope SoftwareFactory -Parameters @{ t = $five } { param($t) ConvertTo-SfSettingsVersion6 -Text $t }
        $seven = InModuleScope SoftwareFactory -Parameters @{ t = $six } { param($t) ConvertTo-SfSettingsVersion7 -Text $t }
        $eight = InModuleScope SoftwareFactory -Parameters @{ t = $seven } { param($t) ConvertTo-SfSettingsVersion8 -Text $t }
        $nine = InModuleScope SoftwareFactory -Parameters @{ t = $eight } { param($t) ConvertTo-SfSettingsVersion9 -Text $t }
        $ten = InModuleScope SoftwareFactory -Parameters @{ t = $nine } { param($t) ConvertTo-SfSettingsVersion10 -Text $t }
        $start = @{ 1 = $one; 2 = $two; 3 = $three; 4 = $four; 5 = $five; 6 = $six; 7 = $seven; 8 = $eight; 9 = $nine; 10 = $ten }[$From]
        $out = InModuleScope SoftwareFactory -Parameters @{ t = $start } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' -ControlIssue 4 }
        $out | Should -BeExactly $ten
        ($out | ConvertFrom-Json -AsHashtable)['schemaVersion'] | Should -Be 10
        # The move to 8 keeps the old meaning: a complex job on the PC only.
        @(($out | ConvertFrom-Json -AsHashtable)['complexity']['complex']['runsOn']) | Should -Be @('pc')
        ($out | ConvertFrom-Json -AsHashtable)['controlIssue'] | Should -Be 4
        { Read-SfTargetSettings -Json $out } | Should -Not -Throw
    }

    It 'the moves stop at a version that has no move: <What>' -ForEach @(
        @{ What = 'version 11'; Text = '{"schemaVersion":11}' }
        @{ What = 'version 0'; Text = '{"schemaVersion":0}' }
        @{ What = 'no version'; Text = '{"owners":[]}' }
    ) {
        { InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' } } | Should -Throw -ExpectedMessage '*no move*'
    }

    It 'the newest version the moves reach is the version of the target-settings schema' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json')) | ConvertFrom-Json -AsHashtable
        $newest = InModuleScope SoftwareFactory -Parameters @{ t = $script:v1Settings } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' }
        ($newest | ConvertFrom-Json -AsHashtable)['schemaVersion'] | Should -Be $schema.properties.schemaVersion.const -Because 'a schema version step with no move fails here (design section 15)'
    }

    It 'the test record source on a login that builders use: Your actions says so when the check is on, and <Now>' -ForEach @(
        @{ Merges = $true; Now = 'The factory merges by itself, so the guard refuses its test records.' }
        @{ Merges = $false; Now = 'While you press merge, this works.' }
    ) {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        $doc.factoryMergesByItself = $Merges
        foreach ($src in @($doc.trustedSources | Where-Object { $_.kind -in 'reviewer', 'securityReviewer' })) { $src.login = 'contoso-review[bot]'; $src.performedViaGitHubApp = 'contoso-review' }
        $doc.Contains('testRecord') | Should -BeTrue
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = (ConvertTo-Json $doc -Depth 20) }) -Choice 'claude'
        @($plan.YourActions | Where-Object { $_ -match '^The test record source' }).Count | Should -Be 0 -Because 'the sample source is a GitHub App of its own'
        foreach ($src in @($doc.trustedSources | Where-Object { $_.kind -eq 'testRecord' })) { $src.login = 'Contoso-Owner'; $src.performedViaGitHubApp = 'claude' }
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = (ConvertTo-Json $doc -Depth 20) }) -Choice 'claude'
        $said = @($plan.YourActions | Where-Object { $_ -match '^The test record source' })
        $said | Should -BeExactly @("The test record source posts as Contoso-Owner, which a builder, the coordinator or the decider also uses. $Now Before you let the factory merge by itself, give the part that writes the test record a GitHub App of its own.")
        @($plan.YourActions | Where-Object { $_ -match 'The reviewer and the security reviewer post as' }).Count | Should -Be 0
        # With no testRecord section the check is off, and the source counts for nothing.
        $doc.Remove('testRecord')
        $plan = Get-SfPlan (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = (ConvertTo-Json $doc -Depth 20) }) -Choice 'claude'
        @($plan.YourActions | Where-Object { $_ -match '^The test record source' }).Count | Should -Be 0
    }

    It 'writes the control issue number by changing only its own line' {
        $planned = InModuleScope SoftwareFactory { New-SfBootstrapSettingsText -CiRunners @('ubuntu-latest') -ReleaseWorkflow 'release.yml' -Owner 'contoso-owner' }
        $set = InModuleScope SoftwareFactory -Parameters @{ t = $planned } { param($t) Set-SfSettingsControlIssue -Text $t -Number 42 }
        $set | Should -BeExactly ($planned.Replace('"controlIssue": null', '"controlIssue": 42'))
    }

    It 'refuses to write the number into a text with no null controlIssue line' {
        { InModuleScope SoftwareFactory { Set-SfSettingsControlIssue -Text '{"controlIssue": 7}' -Number 42 } } | Should -Throw '*controlIssue*'
    }

    It 'with -Tools <Choice> and no Copilot coding agent found, never says that the owner accepted it' -ForEach @(
        @{ Choice = 'copilot' }
        @{ Choice = 'both' }
    ) {
        # Changed on purpose by SF-WORKTYPE-STARTER-SET-1: the Copilot cloud
        # agent is not in the starter set, so -Tools does not accept it, and
        # no note says that the choice set it off.
        $tools = @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'not-found' }
        $made = InModuleScope SoftwareFactory -Parameters @{ tl = $tools; c = $Choice } { param($tl, $c) New-SfBootstrapRegistryText -Tools $tl -CiRunners @('ubuntu-latest') -ToolChoice $c }
        $notes = $made.Notes -join "`n"
        $notes | Should -Not -Match 'You accepted the GitHub Copilot coding agent'
        $notes | Should -Not -Match 'GitHub Copilot coding agent'
        (Get-SfEntry ($made.Text | ConvertFrom-Json -AsHashtable) 'copilot-coding-agent').on | Should -BeFalse
    }

    It 'with -Tools copilot and a starter Copilot cloud agent not found, says the choice set it off' {
        # Review round 1 of SF-WORKTYPE-STARTER-SET-1: the shipped starter set
        # has no Copilot work type, so this note needs a catalogue that puts
        # the Copilot cloud agent in the starter set, measured
        # (SF-WORKTYPE-STARTER-SET-COPILOT-1 will make that the catalogue).
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $agent = Get-SfEntry $doc 'copilot-coding-agent'
        $agent.on = $true
        $agent.proof = 'to-prove'
        $agent['measuredBy'] = @('SF-TOOLS-COPILOT-1')
        $catalog = $doc | ConvertTo-Json -Depth 20
        $made = InModuleScope SoftwareFactory -Parameters @{ c = $catalog } {
            param($c)
            $script:planted = $c
            Mock Get-SfBootstrapTemplateText -ParameterFilter { $Name -eq 'work-types.catalog.json' } { $script:planted }
            New-SfBootstrapRegistryText -Tools @{ gh = $true; copilotCli = $true; copilotCodingAgent = 'not-found' } -CiRunners @('ubuntu-latest') -ToolChoice 'copilot'
        }
        $notes = $made.Notes -join "`n"
        $notes | Should -Match 'You chose -Tools copilot\. The bootstrap did not find the GitHub Copilot coding agent, so it set it off\.'
        $notes | Should -Not -Match 'You accepted the GitHub Copilot coding agent'
        $entry = Get-SfEntry ($made.Text | ConvertFrom-Json -AsHashtable) 'copilot-coding-agent'
        $entry.on | Should -BeFalse
        $entry.ownerAcceptsUnproven | Should -BeFalse
    }

    It 'still says the owner accepted a choice he named with -AcceptUnproven whose product is missing' {
        $made = InModuleScope SoftwareFactory { New-SfBootstrapRegistryText -Tools @{ gh = $true; copilotCodingAgent = 'not-found' } -Accept @('copilot-coding-agent') -CiRunners @('ubuntu-latest') -ToolChoice 'copilot' }
        ($made.Notes -join "`n") | Should -Match 'You accepted the GitHub Copilot coding agent, but its product is missing'
    }
}

Describe 'branch protection reads the rulesets too (review round 1)' {

    # SF-READY-PROOF-1 rewrote these two cases to the new rule: the rules
    # answer is read whole (the list of rules, not a count), and the join
    # reads what each read's rules ask. A rule of any type is no longer
    # protected by itself (tests/unit/BranchRules.Tests.ps1).
    It 'reads the rules answer <Status> "<Message>" with <Count> rules as <State>' -ForEach @(
        @{ Status = 200; Message = ''; Count = 2; State = 'rules' }
        @{ Status = 200; Message = ''; Count = 0; State = 'none' }
        @{ Status = 403; Message = 'Upgrade to GitHub Pro or make this repository public to enable this feature.'; Count = 0; State = 'none' }
        @{ Status = 403; Message = 'Resource not accessible by integration'; Count = 0; State = 'not-known' }
        @{ Status = 404; Message = 'Not Found'; Count = 0; State = 'not-known' }
        @{ Status = 0; Message = ''; Count = 0; State = 'not-known' }
    ) {
        $list = if ($Status -eq 200) { , @(1..$Count | Where-Object { $Count } | ForEach-Object { @{ type = 'deletion' } }) } else { $null }
        $r = InModuleScope SoftwareFactory -Parameters @{ s = $Status; m = $Message; l = $list } { param($s, $m, $l) ConvertTo-SfBranchRulesState -Status $s -Message $m -Rules $l }
        $r.State | Should -Be $State
    }

    It 'joins the rule <Classic> and the rulesets <Rules> as <Want>' -ForEach @(
        @{ Classic = 'protected'; Rules = 'not-known'; Want = 'protected' }
        @{ Classic = 'not-known'; Rules = 'rules'; Want = 'protected' }
        @{ Classic = 'not-protected'; Rules = 'rules'; Want = 'protected' }
        @{ Classic = 'not-protected'; Rules = 'none'; Want = 'not-protected' }
        @{ Classic = 'not-protected'; Rules = 'not-known'; Want = 'not-known' }
        @{ Classic = 'not-known'; Rules = 'none'; Want = 'not-known' }
    ) {
        # A read that finds a rule finds one that asks all three needs here.
        $needs = @{
            'protected' = [ordered]@{ pullRequest = $true; ciResult = $true; noForcePush = $true }; 'rules' = [ordered]@{ pullRequest = $true; ciResult = $true; noForcePush = $true }
            'not-protected' = [ordered]@{ pullRequest = $false; ciResult = $false; noForcePush = $false }; 'none' = [ordered]@{ pullRequest = $false; ciResult = $false; noForcePush = $false }
            'not-known' = [ordered]@{ pullRequest = $null; ciResult = $null; noForcePush = $null }
        }
        # SF-READY-BYPASS-1: each read says who may bypass it; nobody here.
        $r = InModuleScope SoftwareFactory -Parameters @{ c = $Classic; r = $Rules; n = $needs } {
            param($c, $r, $n)
            $nobody = [ordered]@{ Known = $true; Reason = $null; Entries = @() }
            Join-SfBranchProtectionState -Classic ([ordered]@{ State = $c; Reason = 'GitHub answered HTTP 502.'; Needs = $n[$c]; Bypass = $nobody }) -Rules ([ordered]@{ State = $r; Reason = $null; Needs = $n[$r]; Bypass = $nobody })
        }
        $r.State | Should -Be $Want
    }

    It 'the boundary reads both plan answers (measured in factory-sandbox) as not protected' {
        InModuleScope SoftwareFactory {
            $script:paths = [System.Collections.Generic.List[string]]::new()
            Mock gh {
                foreach ($a in $args) { if ($a -like 'repos/*') { $script:paths.Add($a) } }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)' -ErrorAction Continue
                '{"message":"Upgrade to GitHub Pro or make this repository public to enable this feature.","status":"403"}'
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -Be 'not-protected'
            @($script:paths) | Should -Be @('repos/contoso/app/branches/main/protection', 'repos/contoso/app/rules/branches/main')
        }
    }

    It 'the boundary reads a classic 404 and ruleset rules with all three needs as protected' {
        InModuleScope SoftwareFactory {
            Mock gh {
                if ($args -contains 'repos/contoso/app/rules/branches/main') { $global:LASTEXITCODE = 0; return '[{"type":"pull_request"},{"type":"non_fast_forward"},{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"CI result"}]}}]' }
                # SF-READY-BYPASS-1: the rulesets read, with nobody who may bypass.
                if ($args -contains 'repos/contoso/app/rulesets') { $global:LASTEXITCODE = 0; return '[{"id":1,"name":"r","target":"branch","source":"contoso/app","enforcement":"active","bypass_actors":[]}]' }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -Be 'protected'
        }
    }

    It 'the boundary reads a classic 404 and a failed rulesets read as not known' {
        InModuleScope SoftwareFactory {
            Mock gh {
                $global:LASTEXITCODE = 1
                if ($args -contains 'repos/contoso/app/rules/branches/main') { Write-Error 'gh: Server Error (HTTP 502)' -ErrorAction Continue; return '' }
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -Be 'not-known'
        }
    }
}
