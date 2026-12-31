#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ACTIONS-BOOTSTRAP-1 and SF-TOOLS-COPILOT-1: the bootstrap writes the
# GitHub Actions coordinator (design sections 13 and 14.5).
#
# When the GitHub Actions coordinator is on in the registry, the bootstrap pull
# request holds .github/workflows/factory-coordinator.yml and the pinned module
# copy in .factory/module/ (src/SoftwareFactory/, schemas/ and
# factory-commit.txt). At most one coordinator is on in a registry the
# bootstrap writes. A second run on the same factory commit plans nothing; a
# newer commit updates a copy nobody changed; a changed copy is never written
# over. The factory source is a document here (a fake of what the boundary
# reads from the factory clone), so each case is driven, not read from code.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:allTools = @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'found' }
    # A Copilot owner accepts a reviewer and a release security scan: neither
    # has a sandbox measurement yet (SF-TOOLS-COPILOT-2).
    # SF-WORKTYPE-STARTER-SET-1: the starter set has no Copilot choice, so the
    # Copilot owner accepts the Copilot cloud agent by name too.
    $script:copilotReviewAccepts = @('copilot-coding-agent', 'copilot-code-review', 'code-scanning-release-scan')
    # A Claude owner accepts the two Claude cloud reviewers of the starter
    # set: no probe measured them.
    $script:claudeReviewAccepts = @('claude-cloud-reviewer', 'claude-cloud-security-reviewer')
    $script:commitA = 'a' * 40
    $script:commitB = 'b' * 40
    $script:workflowPath = '.github/workflows/factory-coordinator.yml'
    $script:commitPath = '.factory/module/factory-commit.txt'

    function Get-SfBlob { param([string]$Text) InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) Get-SfGitBlobId -Text $t } }

    # The module files of two factory commits. Commit B changes one file,
    # adds one and removes one, so an update has each kind of change.
    $script:filesA = [ordered]@{
        'src/SoftwareFactory/SoftwareFactory.psd1'        = "@{ ModuleVersion = '0.1.0' }`n"
        'src/SoftwareFactory/Private/steps/Step.ps1'      = "function Get-SfStep { 'a' }`n"
        'src/SoftwareFactory/Private/steps/Old.ps1'       = "function Get-SfOld { 'old' }`n"
        'schemas/target-settings.schema.json'             = "{ `"a`": 1 }`n"
    }
    $script:filesB = [ordered]@{
        'src/SoftwareFactory/SoftwareFactory.psd1'        = "@{ ModuleVersion = '0.1.0' }`n"
        'src/SoftwareFactory/Private/steps/Step.ps1'      = "function Get-SfStep { 'b' }`n"
        'src/SoftwareFactory/Private/steps/New.ps1'       = "function Get-SfNew { 'new' }`n"
        'schemas/target-settings.schema.json'             = "{ `"a`": 1 }`n"
    }

    function New-SfSourceFile {
        param([System.Collections.IDictionary]$Files)
        @(foreach ($k in $Files.Keys) { @{ path = $k; text = $Files[$k]; blob = (Get-SfBlob $Files[$k]) } })
    }

    function New-SfFakeSource {
        <# What Read-SfFactoryModuleSource gives back for a factory clone at -Commit. #>
        param([string]$Commit = $script:commitA, [System.Collections.IDictionary]$Files = $script:filesA, [string]$RecordedCommit, [System.Collections.IDictionary]$RecordedFiles,
            # How the recorded commit stands to -Commit: older (an ancestor),
            # newer, sibling, or none (not known). The same commit has none.
            [string]$Relation = 'older')
        $recorded = $null
        if ($RecordedCommit) {
            $blobs = $null
            if ($RecordedFiles) { $blobs = @{}; foreach ($k in $RecordedFiles.Keys) { $blobs[$k] = Get-SfBlob $RecordedFiles[$k] } }
            $rel = if ($RecordedCommit -ceq $Commit -or $Relation -eq 'none') { $null } else { $Relation }
            $recorded = @{ commit = $RecordedCommit; blobs = $blobs; relation = $rel }
        }
        @{ State = 'ok'; Reason = ''; Commit = $Commit; MainRef = 'origin/main'; Files = @(New-SfSourceFile $Files); Recorded = $recorded }
    }

    function New-SfTestTarget {
        param([hashtable]$Files = @{ 'README.md' = "# App`n" }, [string[]]$Labels = @(), $OpenPullRequest = $null)
        # As the boundary reader makes them: tables that see case.
        $blobs = [hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $Files.Keys) { if ($k.StartsWith('.factory/module/')) { $blobs[$k] = Get-SfBlob $Files[$k] } }
        @{
            repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @($Files.Keys); files = $Files; blobs = $blobs
            labels = $Labels; issues = @(@{ number = 2; title = 'Factory control'; author = 'contoso-owner'; labels = @() }); openBootstrapPullRequest = $OpenPullRequest
            bootstrapBranches = @(); ghLogin = 'contoso-owner'
        }
    }

    function Get-SfPlan {
        param($Target, $Tools = $script:allTools, [string]$Choice, [string[]]$Accept = @(), $Source = (New-SfFakeSource))
        InModuleScope SoftwareFactory -Parameters @{ t = $Target; tl = $Tools; c = $Choice; a = $Accept; s = $Source } {
            param($t, $tl, $c, $a, $s) New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ acceptUnproven = @($a); tools = $c } -FactorySource $s
        }
    }

    function Get-SfPlanFile {
        param($Plan, [string]$Path)
        $found = @($Plan.Files | Where-Object { $_.path -ceq $Path })
        if ($found.Count -ne 1) { return $null }
        $found[0]
    }

    function Get-SfRegistryDoc { param($Plan) (Get-SfPlanFile $Plan '.factory/work-types.json').text | ConvertFrom-Json -AsHashtable }
    function Get-SfEntry { param($Doc, [string]$Key) @($Doc.workTypes | Where-Object { $_.key -ceq $Key })[0] }
    function Get-SfModuleFiles { param($Plan) @($Plan.Files | Where-Object { $_.path.StartsWith('.factory/module/') }) }

    function Invoke-SfApplyPlan {
        <# The target after the bootstrap pull request is merged: adds, changes and deletes. #>
        param($Target, $Plan)
        $files = [hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $Target.files.Keys) { $files[$k] = $Target.files[$k] }
        foreach ($f in $Plan.Files) {
            if ($f.change -eq 'delete') { $files.Remove($f.path) } else { $files[$f.path] = $f.text }
        }
        $t = New-SfTestTarget -Files $files -Labels (@($Target.labels) + @($Plan.Labels | ForEach-Object { $_.name }))
        $t
    }

    function Get-SfCopilotPlan {
        param($Target = (New-SfTestTarget), $Source = (New-SfFakeSource))
        Get-SfPlan $Target -Choice 'copilot' -Accept $script:copilotReviewAccepts -Source $Source
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the catalogue entry of the GitHub Actions coordinator' {

    It 'names the probes that measured it, so a -Tools choice can accept it' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json')) | ConvertFrom-Json -AsHashtable
        $e = Get-SfEntry $doc 'github-actions-coordinator'
        @($e.measuredBy) | Should -Be @('SF-ACTIONS-HOST-1')
        $e.needs | Should -BeExactly 'none'
        # Changed on purpose by SF-WORKTYPE-STARTER-SET-1: it is the
        # coordinator of the starter set.
        $e.on | Should -BeTrue
    }
}

Describe 'one coordinator in the registry the bootstrap writes' {

    It 'with -Tools copilot, sets the GitHub Actions coordinator on, accepted, and every Claude coordinator off' {
        $plan = Get-SfCopilotPlan
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        $doc = Get-SfRegistryDoc $plan
        (Get-SfEntry $doc 'github-actions-coordinator').on | Should -BeTrue
        (Get-SfEntry $doc 'github-actions-coordinator').ownerAcceptsUnproven | Should -BeTrue
        (Get-SfEntry $doc 'routines-coordinator').on | Should -BeFalse
        ($plan.Notes -join "`n") | Should -Match 'You chose -Tools copilot, so the bootstrap set the GitHub Actions workflow coordinator on\. It is not proven\.'
    }

    It 'with -Tools copilot and no builder, reviewer or release scan accepted, stops on those three roles and never on the coordinator' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'copilot'
        $plan.Stop | Should -BeTrue
        $why = $plan.StopReasons -join ' '
        # SF-WORKTYPE-STARTER-SET-1: the starter set has no Copilot builder.
        $why | Should -Match 'No choice is on for a builder'
        $why | Should -Match 'No choice is on for a reviewer'
        $why | Should -Match 'No choice is on for the release security scan'
        $why | Should -Not -Match 'the coordinator'
    }

    It 'with -Tools <Choice>, sets the GitHub Actions coordinator on, accepted, and the routine coordinator off' -ForEach @(@{ Choice = 'claude' }, @{ Choice = 'both' }) {
        # Changed on purpose by SF-WORKTYPE-STARTER-SET-1: before, -Tools
        # claude accepted the routine coordinator too, and it won by the
        # catalogue's order. The starter set has the GitHub Actions
        # coordinator only.
        $plan = Get-SfPlan (New-SfTestTarget) -Choice $Choice -Accept $script:claudeReviewAccepts
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        $doc = Get-SfRegistryDoc $plan
        (Get-SfEntry $doc 'github-actions-coordinator').on | Should -BeTrue
        (Get-SfEntry $doc 'github-actions-coordinator').ownerAcceptsUnproven | Should -BeTrue
        (Get-SfEntry $doc 'routines-coordinator').on | Should -BeFalse
        (Get-SfEntry $doc 'routines-coordinator').ownerAcceptsUnproven | Should -BeFalse
        $notes = $plan.Notes -join "`n"
        $notes | Should -Match "You chose -Tools $Choice, so the bootstrap set the GitHub Actions workflow coordinator on\. It is not proven\."
        $notes | Should -Not -Match 'Only one coordinator can be on'
        Get-SfPlanFile $plan $script:workflowPath | Should -Not -BeNullOrEmpty
    }

    It 'with -Tools claude and -AcceptUnproven routines-coordinator, the owner''s named coordinator wins, and the bootstrap says why' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude' -Accept (@('routines-coordinator') + $script:claudeReviewAccepts)
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        $doc = Get-SfRegistryDoc $plan
        (Get-SfEntry $doc 'routines-coordinator').on | Should -BeTrue
        (Get-SfEntry $doc 'github-actions-coordinator').on | Should -BeFalse
        (Get-SfEntry $doc 'github-actions-coordinator').ownerAcceptsUnproven | Should -BeFalse
        ($plan.Notes -join "`n") | Should -Match 'The bootstrap set the GitHub Actions workflow coordinator off\. Only one coordinator can be on, and the Claude Code cloud scheduled tasks coordinator is on\.'
        Get-SfPlanFile $plan $script:workflowPath | Should -BeNullOrEmpty
        @(Get-SfModuleFiles $plan).Count | Should -Be 0
    }

    It 'stops when the owner names two coordinators' {
        $plan = Get-SfPlan (New-SfTestTarget) -Accept @('routines-coordinator', 'github-actions-coordinator', 'routine-decider')
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match 'You accepted 2 coordinators: the Claude Code cloud scheduled tasks coordinator and the GitHub Actions workflow coordinator\. Only one coordinator can be on\.'
        $plan.Files | Should -BeNullOrEmpty
    }
}

Describe 'the files of the GitHub Actions coordinator in the bootstrap pull request' {

    It 'takes the name of a CI workflow whose jobs it cannot read for continue-on-error (SF-CI-CONTINUE-ON-ERROR-1)' {
        $ci = "name: Target checks`non: [pull_request]`njobs:`n  a:`n    `"continue\x2don-error`": true`n    runs-on: x`n  r:`n    name: CI result`n    needs: a`n    if: always()`n"
        $settings = [pscustomobject]@{ owners = @('contoso-owner'); trustedSources = @() }
        $plan = InModuleScope SoftwareFactory -Parameters @{ ci = $ci; settings = $settings } {
            param($ci, $settings)
            $target = @{ paths = @('.github/workflows/ci.yml'); files = @{ '.github/workflows/ci.yml' = $ci }; defaultBranch = 'main' }
            $ciPlan = Get-SfCiPlan -Target $target
            [pscustomobject]@{ CiState = $ciPlan.State; Workflow = (Get-SfCoordinatorWorkflowPlan -Target $target -Ci $ciPlan -Settings $settings -CopyState 'add') }
        }
        $plan.CiState | Should -BeExactly 'present-not-known'
        $plan.Workflow.State | Should -BeExactly 'add'
        $plan.Workflow.File.text | Should -Match 'Target checks'
    }

    It 'writes the coordinator workflow from the template, with the name of the target''s CI workflow' {
        $plan = Get-SfCopilotPlan
        $f = Get-SfPlanFile $plan $script:workflowPath
        $f.change | Should -Be 'add'
        # The new CI workflow the bootstrap writes is named CI.
        # SF-STRANGER-RUNS-1: with the owner of the settings file in its list.
        $want = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Logins 'contoso-owner' }
        $f.text | Should -BeExactly $want
    }

    It 'takes the CI workflow name from the target''s own CI workflow' {
        $ci = "name: Build and test`n`non:`n  pull_request:`n`njobs:`n  build:`n    runs-on: ubuntu-latest`n    steps:`n      - run: ./build.ps1`n"
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.github/workflows/build.yml' = $ci })
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        (Get-SfPlanFile $plan $script:workflowPath).text | Should -Match ([regex]::Escape("workflows: ['Build and test']"))
    }

    It 'stops as Not known when the CI workflow has no name line' {
        $ci = "on:`n  pull_request:`n`njobs:`n  build:`n    runs-on: ubuntu-latest`n    steps:`n      - run: ./build.ps1`n"
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.github/workflows/build.yml' = $ci })
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match 'Not known: \.github/workflows/build\.yml has no name: line\.'
    }

    It 'stops as Not known when more than one workflow runs on pull requests' {
        $one = "name: A`non:`n  pull_request:`njobs:`n  a:`n    runs-on: ubuntu-latest`n    steps:`n      - run: echo a`n"
        $two = "name: B`non:`n  pull_request:`njobs:`n  b:`n    runs-on: ubuntu-latest`n    steps:`n      - run: echo b`n"
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.github/workflows/a.yml' = $one; '.github/workflows/b.yml' = $two })
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match 'The GitHub Actions coordinator needs the name of the one CI workflow'
    }

    It 'stops when the CI workflow name could leave its quotes in the coordinator workflow' {
        $ci = "name: Build's test`non:`n  pull_request:`njobs:`n  b:`n    runs-on: ubuntu-latest`n    steps:`n      - run: echo b`n"
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.github/workflows/b.yml' = $ci })
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match 'letters, digits, spaces'
    }

    It 'writes every module file under .factory/module/ with the factory''s text, and the factory commit' {
        $plan = Get-SfCopilotPlan
        $module = @(Get-SfModuleFiles $plan)
        $module.Count | Should -Be ($script:filesA.Count + 1)
        foreach ($k in $script:filesA.Keys) {
            $f = Get-SfPlanFile $plan ".factory/module/$k"
            $f.text | Should -BeExactly $script:filesA[$k]
            $f.change | Should -Be 'add'
        }
        (Get-SfPlanFile $plan $script:commitPath).text | Should -BeExactly ($script:commitA + "`n")
    }

    It 'with the GitHub Actions coordinator off, plans neither the workflow nor the copy' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude'
        Get-SfPlanFile $plan $script:workflowPath | Should -BeNullOrEmpty
        @(Get-SfModuleFiles $plan).Count | Should -Be 0
        Get-SfPlanFile $plan '.github/workflows/factory-merge.yml' | Should -BeNullOrEmpty
    }

    # SF-MERGE-WORKFLOW-1 (design section 5, The merge identity): the merge
    # workflow runs the merge command from the same module copy, so the
    # bootstrap writes it with the GitHub Actions coordinator.
    It 'writes the merge workflow from its template, with the coordinator workflow' {
        $plan = Get-SfCopilotPlan
        $f = Get-SfPlanFile $plan '.github/workflows/factory-merge.yml'
        $f.change | Should -Be 'add'
        $f.text | Should -BeExactly (InModuleScope SoftwareFactory { Get-SfMergeWorkflowText })
        $f.text | Should -Not -Match "`r"
    }

    It 'Your actions says when the merge workflow merges: after action 14, and with mergeCall merge-workflow' {
        $line = @((Get-SfCopilotPlan).YourActions | Where-Object { $_ -match 'factory-merge\.yml' })
        $line.Count | Should -Be 1
        $line[0] | Should -BeExactly (@(
                'The bootstrap adds the merge workflow .github/workflows/factory-merge.yml. It holds the token of the merge GitHub App.'
                'It merges nothing until you do action 14 of the factory''s docs/owner-actions.md.'
                'Then set factoryMergesByItself to true in .factory/settings.json.'
                'Then set mergeCall to merge-workflow, with schemaVersion 10.'
            ) -join ' ')
        foreach ($s in @($line[0] -split '(?<=\.) ')) { @($s -split ' ').Count | Should -BeLessOrEqual 20 -Because $s }
        @((Get-SfPlan (New-SfTestTarget) -Choice 'claude').YourActions | Where-Object { $_ -match 'factory-merge\.yml' }).Count | Should -Be 0
    }

    It 'never writes over a merge workflow the target has, and says when it differs; the same text plans nothing' {
        $mine = (InModuleScope SoftwareFactory { Get-SfMergeWorkflowText }).Replace('timeout-minutes: 15', 'timeout-minutes: 30')
        $files = @{ 'README.md' = "# A`n"; '.github/workflows/factory-merge.yml' = $mine }
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files)
        Get-SfPlanFile $plan '.github/workflows/factory-merge.yml' | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Match '\.github/workflows/factory-merge\.yml is not the factory''s merge workflow\. The bootstrap does not change it\.'
        $same = @{ 'README.md' = "# A`n"; '.github/workflows/factory-merge.yml' = (InModuleScope SoftwareFactory { Get-SfMergeWorkflowText }) }
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $same)
        Get-SfPlanFile $plan '.github/workflows/factory-merge.yml' | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Not -Match 'is not the factory''s merge workflow'
    }

    # SF-DECIDER-WORKFLOW-1 (design section 5, The two jobs of the decider
    # workflow): on a public target only, with the same module copy.
    It 'on a public target, a new install with -Tools claude gets the decider workflow, and no install accepts it by itself' {
        $target = New-SfTestTarget
        $target['private'] = $false
        $plan = Get-SfPlan $target -Choice 'claude' -Accept $script:claudeReviewAccepts
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        $f = Get-SfPlanFile $plan '.github/workflows/factory-decider.yml'
        $f.change | Should -Be 'add'
        $f.text | Should -BeExactly (InModuleScope SoftwareFactory { Get-SfDeciderWorkflowText })
        $line = @($plan.YourActions | Where-Object { $_ -match 'factory-decider\.yml' })
        $line.Count | Should -Be 1
        $line[0] | Should -Match 'Then set ownerAcceptsUnproven to true for decider-workflow in \.factory/work-types\.json\.$'
        $registry = (Get-SfPlanFile $plan '.factory/work-types.json').text | ConvertFrom-Json -AsHashtable
        @($registry.workTypes | Where-Object { $_.key -ceq 'decider-workflow' })[0].ownerAcceptsUnproven | Should -BeFalse
    }

    It 'on a private target, or with no decider workflow in the registry, the pull request holds no decider workflow' {
        $target = New-SfTestTarget
        $target['private'] = $true
        $plan = Get-SfPlan $target -Choice 'claude' -Accept $script:claudeReviewAccepts
        Get-SfPlanFile $plan '.github/workflows/factory-decider.yml' | Should -BeNullOrEmpty
        @($plan.YourActions | Where-Object { $_ -match '^The target is private\. The bootstrap does not write the decider workflow\.' }).Count | Should -Be 1
        # A Copilot owner has no Claude, so the decider workflow is off.
        $target['private'] = $false
        $plan = Get-SfCopilotPlan -Target $target
        Get-SfPlanFile $plan '.github/workflows/factory-decider.yml' | Should -BeNullOrEmpty
        ($plan.YourActions -join ' ') | Should -Not -Match 'factory-decider'
    }

    It 'with the GitHub Actions coordinator off, there is no module copy, so the pull request holds no decider workflow and says why' {
        $target = New-SfTestTarget
        $target['private'] = $false
        $plan = Get-SfPlan $target -Choice 'claude' -Accept (@('routines-coordinator') + $script:claudeReviewAccepts)
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        Get-SfPlanFile $plan '.github/workflows/factory-decider.yml' | Should -BeNullOrEmpty
        @($plan.YourActions | Where-Object { $_ -match '^The bootstrap does not write the decider workflow: the target does not get the module copy' }).Count | Should -Be 1
    }

    It 'with the GitHub Actions coordinator off, never needs the factory source' {
        # SF-WORKTYPE-STARTER-SET-1: the owner names the routine coordinator, so
        # the GitHub Actions coordinator of the starter set is off.
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude' -Accept (@('routines-coordinator') + $script:claudeReviewAccepts) -Source @{ State = 'not-known'; Reason = 'git is not on PATH.' }
        $plan.Stop | Should -BeFalse
    }

    It 'stops as Not known when the copy is needed and the factory source could not be read' {
        $plan = Get-SfCopilotPlan -Source @{ State = 'not-known'; Reason = 'git is not on PATH.' }
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match 'Not known: the bootstrap could not read the factory module\. git is not on PATH\.'
        $plan.Files | Should -BeNullOrEmpty
    }

    It 'stops as Not known when no factory source was given' {
        $plan = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfTestTarget); tl = $script:allTools; a = $script:copilotReviewAccepts } {
            param($t, $tl, $a) New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ acceptUnproven = @($a); tools = 'copilot' }
        }
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match 'could not read the factory module'
    }

    It 'the default risky paths of the planned settings cover the workflow and every file of the copy' {
        $plan = Get-SfCopilotPlan
        $s = Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text
        Test-SfRiskyPath -Settings $s -Path $script:workflowPath | Should -BeTrue
        foreach ($f in Get-SfModuleFiles $plan) { Test-SfRiskyPath -Settings $s -Path $f.path | Should -BeTrue -Because $f.path }
    }

    It 'lists the copy as one line in the pull request body' {
        $plan = Get-SfCopilotPlan
        $body = $plan.PullRequest.body
        $body | Should -Match ([regex]::Escape("- .factory/module/ (the module copy of factory commit $($script:commitA.Substring(0, 7)): 4 new, 0 changed, 0 removed)"))
        $body | Should -Not -Match 'Private/steps/Step\.ps1'
        $body | Should -Match ([regex]::Escape("- $($script:workflowPath) (new)"))
    }

    It 'the report the owner reads lists the copy as one line, and says removed for a removed file' {
        $plan = Get-SfCopilotPlan
        $report = (InModuleScope SoftwareFactory -Parameters @{ p = $plan } { param($p) ConvertTo-SfBootstrapReport -Plan $p -Applied $false }) -join "`n"
        $report | Should -Match ([regex]::Escape('- .factory/module/ (the module copy of factory commit aaaaaaa: 4 new, 0 changed, 0 removed)'))
        $report | Should -Not -Match 'Private/steps/Step\.ps1'
        $lines = InModuleScope SoftwareFactory { Get-SfBootstrapFileLine -Files @([pscustomobject]@{ path = 'docs/x.md'; text = $null; change = 'delete' }) }
        @($lines) | Should -Be @('docs/x.md (removed)')
    }
}

Describe 'the trusted source and the owner''s lines for the GitHub Actions coordinator' {

    It 'with -Tools copilot, writes github-actions[bot] through the GitHub App github-actions as the one coordinator source' {
        $plan = Get-SfCopilotPlan
        $s = Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text
        @($s.trustedSources).Count | Should -Be 1
        $s.trustedSources[0].kind | Should -BeExactly 'coordinator'
        $s.trustedSources[0].login | Should -BeExactly 'github-actions[bot]'
        $s.trustedSources[0].performedViaGitHubApp | Should -BeExactly 'github-actions'
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json'))
        Test-Json -Json (Get-SfPlanFile $plan '.factory/settings.json').text -Schema $schema -ErrorAction SilentlyContinue | Should -BeTrue
    }

    It 'with -Tools claude and the GitHub Actions coordinator accepted, the coordinator source is github-actions[bot], and the Claude reviewer sources stay' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude' -Accept (@('github-actions-coordinator') + $script:claudeReviewAccepts)
        $s = Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text
        $coord = @($s.trustedSources | Where-Object kind -eq 'coordinator')
        $coord.Count | Should -Be 1
        $coord[0].login | Should -BeExactly 'github-actions[bot]'
        @($s.trustedSources | Where-Object kind -eq 'reviewer')[0].performedViaGitHubApp | Should -BeExactly 'claude'
        @($s.trustedSources).Count | Should -Be 4
        # SF-VERDICT-SOURCE-1: the owner's login is shared with builders, so
        # Your actions asks for the reviewer GitHub App before merges by itself.
        @($plan.YourActions | Where-Object { $_ -match 'which a builder, the coordinator or the decider also uses' }).Count | Should -Be 1
    }

    It 'with the GitHub Actions coordinator off, writes no github-actions[bot] source' {
        $plan = Get-SfPlan (New-SfTestTarget) -Choice 'claude'
        (Get-SfPlanFile $plan '.factory/settings.json').text | Should -Not -Match 'github-actions'
    }

    It 'Your actions says what it wrote, and asks for a reviewer source when none is there' {
        $actions = (Get-SfCopilotPlan).YourActions -join "`n"
        $actions | Should -Match 'Check the trusted sources in \.factory/settings\.json\. The bootstrap wrote github-actions\[bot\] through the GitHub App github-actions for the coordinator\.'
        # SF-VERDICT-SOURCE-1 review, must fix 2: the line names both reviewer kinds and one GitHub App for both.
        $line = @((Get-SfCopilotPlan).YourActions | Where-Object { $_ -match '^Add trusted sources for the reviewer' })
        $line | Should -BeExactly @((@(
                    'Add trusted sources for the reviewer and the security reviewer to .factory/settings.json. Until then, no comment counts as a review or a security pass.'
                    'Use one GitHub App for both, with its login and its GitHub App name.'
                    'If the factory merges by itself, do not use your own login: builders post as it.'
                ) -join ' '))
        $actions | Should -Not -Match 'which a builder, the coordinator or the decider also uses'
    }

    It 'Your actions keeps the risk of the shared identity visible, in plain sentences of 20 words or fewer' {
        # Changed on purpose by the review of SF-ACTIONS-BOOTSTRAP-1: the
        # old line told the owner to keep off the host that -Tools copilot
        # turns on.
        $line = @((Get-SfCopilotPlan).YourActions | Where-Object { $_ -match 'github-actions\[bot\]' -and $_ -match 'workflow file' })
        $line.Count | Should -Be 1
        $line[0] | Should -BeExactly ('The coordinator trusts comments from github-actions[bot]. Any workflow in contoso/app can write as that account, also a workflow that a builder adds. ' +
            'Before a builder starts in contoso/app, stop builders from pushing workflow files. If you cannot, start no builder in this repository until the factory closes this risk (SF-ACTIONS-HOST-IDENTITY-1).')
        foreach ($s in @($line[0] -split '(?<=\.) ')) { @($s -split ' ').Count | Should -BeLessOrEqual 20 -Because $s }
        $line[0] | Should -Not -Match 'keep the GitHub Actions coordinator off'
    }

    It 'Your actions says that the CI and the coordinator use GitHub Actions minutes, and how to add the hourly backstop' {
        $actions = (Get-SfCopilotPlan).YourActions -join "`n"
        $actions | Should -Not -Match 'nothing that costs money'
        $actions | Should -Match 'The spend limits do not cover GitHub Actions minutes\. The CI workflow uses them on each pull request and each push to main\.'
        $actions | Should -Match 'The GitHub Actions coordinator runs on GitHub events, and each run uses GitHub Actions minutes\.'
        $actions | Should -Match 'In a private repository, these minutes count against the minutes that your GitHub plan includes\.'
        $actions | Should -Match ([regex]::Escape("The coordinator workflow has no hourly backstop. To add one, put these lines under on: in .github/workflows/factory-coordinator.yml:"))
        $actions | Should -Match ([regex]::Escape("  schedule:`n    - cron: '17 * * * *'"))
        $actions | Should -Match 'The backstop starts about 720 short runs each month\.'
        # With the GitHub Actions coordinator off: the CI line, and no coordinator line.
        $claude = (Get-SfPlan (New-SfTestTarget) -Choice 'claude' -Accept (@('routines-coordinator') + $script:claudeReviewAccepts)).YourActions -join "`n"
        $claude | Should -Match 'The spend limits do not cover GitHub Actions minutes'
        $claude | Should -Not -Match 'hourly backstop'
    }

    It 'the planned coordinator workflow has no schedule' {
        (Get-SfPlanFile (Get-SfCopilotPlan) $script:workflowPath).text | Should -Not -Match 'cron:'
    }

    It 'with the GitHub Actions coordinator off, Your actions has no line about it' {
        $actions = (Get-SfPlan (New-SfTestTarget) -Choice 'claude').YourActions -join "`n"
        $actions | Should -Not -Match 'github-actions\[bot\]'
    }

    It 'an owner''s version 2 settings file with no github-actions[bot] source gets a Your actions line, and is not changed' {
        $settings = @{ schemaVersion = 2; risk = @{ securityPassPaths = @('.github/**', '.factory/**'); layer2ScanPaths = @() }; paidTests = @(); ciRunners = @('ubuntu-latest')
            release = @{ workflow = 'release.yml' }; factoryMergesByItself = $false
            spendLimits = @{ azureUsdPerMonth = 0; claudeApiUsdPerMonth = 0; paidReviewsPerMonth = 0; routineRunsPerHour = 0; paidTestUsdPerMonth = 0 }
            trustedSources = @(@{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }); owners = @('contoso-owner'); controlIssue = 2; versionInWork = $null } | ConvertTo-Json -Depth 5
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# A`n"; '.factory/settings.json' = $settings })
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        Get-SfPlanFile $plan '.factory/settings.json' | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Match 'Add github-actions\[bot\] through the GitHub App github-actions as the coordinator''s trusted source in \.factory/settings\.json\.'
    }
}

Describe 'a second run, and a newer factory commit' {

    It 'a second run on the same factory commit plans no file and no pull request' {
        $target = New-SfTestTarget
        $first = Get-SfCopilotPlan -Target $target
        $after = Invoke-SfApplyPlan $target $first
        $source = New-SfFakeSource -RecordedCommit $script:commitA -RecordedFiles $script:filesA
        $second = Get-SfCopilotPlan -Target $after -Source $source
        $second.Stop | Should -BeFalse -Because ($second.StopReasons -join ' ')
        @($second.Files).Count | Should -Be 0
        $second.PullRequest | Should -BeNullOrEmpty
        $second.Labels | Should -BeNullOrEmpty
    }

    It 'a newer factory commit updates a copy nobody changed: changed, new and removed files, and the commit file' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $source = New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitA -RecordedFiles $script:filesA
        $plan = Get-SfCopilotPlan -Target $after -Source $source
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        $byPath = @{}; foreach ($f in $plan.Files) { $byPath[$f.path] = $f }
        @($plan.Files.path | Sort-Object) | Should -Be @(
            '.factory/module/factory-commit.txt'
            '.factory/module/src/SoftwareFactory/Private/steps/New.ps1'
            '.factory/module/src/SoftwareFactory/Private/steps/Old.ps1'
            '.factory/module/src/SoftwareFactory/Private/steps/Step.ps1'
        )
        $byPath['.factory/module/src/SoftwareFactory/Private/steps/New.ps1'].change | Should -Be 'add'
        $byPath['.factory/module/src/SoftwareFactory/Private/steps/Step.ps1'].change | Should -Be 'change'
        $byPath['.factory/module/src/SoftwareFactory/Private/steps/Step.ps1'].text | Should -BeExactly $script:filesB['src/SoftwareFactory/Private/steps/Step.ps1']
        $byPath['.factory/module/src/SoftwareFactory/Private/steps/Old.ps1'].change | Should -Be 'delete'
        $byPath[$script:commitPath].change | Should -Be 'change'
        $byPath[$script:commitPath].text | Should -BeExactly ($script:commitB + "`n")
        $plan.PullRequest | Should -Not -BeNullOrEmpty
        $plan.PullRequest.body | Should -Match ([regex]::Escape("- .factory/module/ (the module copy of factory commit bbbbbbb: 1 new, 1 changed, 1 removed)"))
        ($plan.Notes -join "`n") | Should -Match "The module copy in \.factory/module/ comes from factory commit $($script:commitA.Substring(0, 7))\. The pull request updates it to factory commit $($script:commitB.Substring(0, 7))\."
        # After that pull request, a third run plans nothing.
        $third = Get-SfCopilotPlan -Target (Invoke-SfApplyPlan $after $plan) -Source (New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitB -RecordedFiles $script:filesB)
        @($third.Files).Count | Should -Be 0
    }

    It 'updates the copy only when its commit is older than the clone''s: <Relation> writes nothing' -ForEach @(
        @{ Relation = 'newer'; Want = 'The module copy names factory commit aaaaaaa, which is newer than commit bbbbbbb of this factory clone\. The bootstrap does not change the copy\. Update the factory clone, then run the bootstrap again\.' }
        @{ Relation = 'sibling'; Want = 'The module copy names factory commit aaaaaaa, which is not in the history of commit bbbbbbb of this factory clone\. The bootstrap does not change the copy\.' }
        @{ Relation = 'none'; Want = 'Module copy: Not known\. The bootstrap could not tell whether factory commit aaaaaaa is older than commit bbbbbbb of this factory clone\. It does not change the copy\.' }
    ) {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $source = New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitA -RecordedFiles $script:filesA -Relation $Relation
        $plan = Get-SfCopilotPlan -Target $after -Source $source
        $plan.Stop | Should -BeFalse
        @(Get-SfModuleFiles $plan).Count | Should -Be 0
        ($plan.YourActions -join "`n") | Should -Match $Want
    }

    It 'says in the notes which factory commit the copy is, and that it is on the factory''s main branch' {
        ((Get-SfCopilotPlan).Notes -join "`n") | Should -Match 'The pull request adds the module copy of factory commit aaaaaaa in \.factory/module/\. That commit is on origin/main\.'
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $upd = Get-SfCopilotPlan -Target $after -Source (New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitA -RecordedFiles $script:filesA)
        ($upd.Notes -join "`n") | Should -Match 'The pull request updates it to factory commit bbbbbbb\. That commit is on origin/main\.'
    }

    It 'never writes over a copy the owner changed, with a newer commit (<Case>)' -ForEach @(
        @{ Case = 'a file changed'; Edit = { param($f) $f['.factory/module/src/SoftwareFactory/Private/steps/Step.ps1'] = "function Get-SfStep { 'owner' }`n" } }
        @{ Case = 'a file added'; Edit = { param($f) $f['.factory/module/src/SoftwareFactory/Private/steps/Mine.ps1'] = "# mine`n" } }
        @{ Case = 'a file removed'; Edit = { param($f) $f.Remove('.factory/module/schemas/target-settings.schema.json') } }
        # The same text, so only the name shows that it is one more file.
        @{ Case = 'a file added whose name differs only in case'; Edit = { param($f) $f['.factory/module/src/SoftwareFactory/Private/steps/STEP.ps1'] = $f['.factory/module/src/SoftwareFactory/Private/steps/Step.ps1'] } }
    ) {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $files = $after.files.Clone(); & $Edit $files
        $changed = New-SfTestTarget -Files $files -Labels $after.labels
        $source = New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitA -RecordedFiles $script:filesA
        $plan = Get-SfCopilotPlan -Target $changed -Source $source
        $plan.Stop | Should -BeFalse
        @(Get-SfModuleFiles $plan).Count | Should -Be 0
        ($plan.YourActions -join "`n") | Should -Match "The module copy in \.factory/module/ is not the copy of factory commit $($script:commitA.Substring(0, 7)): 1 file differs\. The bootstrap does not write over it\."
    }

    It 'writes no coordinator workflow beside a copy it does not update (<Case>), and Your actions says why' -ForEach @(
        @{ Case = 'changed'; Edit = $true; Recorded = $true; Relation = 'older'; Other = 'The module copy in .* 1 file differs\.' }
        @{ Case = 'newer'; Edit = $false; Recorded = $true; Relation = 'newer'; Other = 'which is newer than commit' }
        @{ Case = 'sibling'; Edit = $false; Recorded = $true; Relation = 'sibling'; Other = 'which is not in the history of commit' }
        @{ Case = 'not in the clone'; Edit = $false; Recorded = $false; Relation = 'older'; Other = '^Module copy: Not known\. .* this factory clone does not have it' }
        @{ Case = 'relation not known'; Edit = $false; Recorded = $true; Relation = 'none'; Other = '^Module copy: Not known\. .* could not tell whether' }
        @{ Case = 'factory source not read'; Edit = $false; Recorded = $false; Relation = 'older'; Unread = $true; Other = '^Module copy: Not known\. .* could not read the factory module' }
    ) {
        # SF-STRANGER-RUNS-1 review: the new workflow gives -CommentBot, and
        # an older module copy has no such parameter, so each run would fail.
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $files = $after.files.Clone(); $files.Remove($script:workflowPath)
        if ($Edit) { $files['.factory/module/src/SoftwareFactory/Private/steps/Step.ps1'] = "x`n" }
        $source = @{ Commit = $script:commitB; Files = $script:filesB; RecordedCommit = $script:commitA; Relation = $Relation }
        if ($Recorded) { $source.RecordedFiles = $script:filesA }
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files -Labels $after.labels) -Source $(if ($Unread) { @{ State = 'not-known'; Reason = 'git is not on PATH.' } } else { New-SfFakeSource @source })
        $plan.Stop | Should -BeFalse
        Get-SfPlanFile $plan $script:workflowPath | Should -BeNullOrEmpty
        # The line about the copy says what is wrong. The line about the
        # workflow points to it and claims nothing about the copy's age: a
        # newer copy is held back too. It does not advise to remove the copy,
        # which the Copilot start can be using.
        $held = @($plan.YourActions | Where-Object { $_ -match '^The bootstrap does not write \.github/workflows/factory-coordinator\.yml\.' })
        $held | Should -BeExactly 'The bootstrap does not write .github/workflows/factory-coordinator.yml. It cannot tell whether the module copy in .factory/module/ can run this workflow. Another line of Your actions says what the bootstrap found about the copy. Correct that first. Then run the bootstrap again.'
        @($plan.YourActions | Where-Object { $_ -match $Other }).Count | Should -Be 1
        # No advice about lines in a file that is not there.
        @($plan.YourActions | Where-Object { $_ -match 'hourly backstop' }).Count | Should -Be 0
    }

    It 'writes the missing coordinator workflow in the same pull request as the update of an older copy' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $files = $after.files.Clone(); $files.Remove($script:workflowPath)
        $source = New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitA -RecordedFiles $script:filesA
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files -Labels $after.labels) -Source $source
        Get-SfPlanFile $plan $script:workflowPath | Should -Not -BeNullOrEmpty
        (Get-SfPlanFile $plan $script:commitPath).text | Should -BeExactly "$($script:commitB)`n"
        @($plan.YourActions | Where-Object { $_ -match 'hourly backstop' }).Count | Should -Be 1
    }

    It 'with the same factory commit, one more file whose name differs only in case is a change (SF-CI-CALLED-FILES-1)' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $files = $after.files.Clone(); $files['.factory/module/src/SoftwareFactory/Private/steps/STEP.ps1'] = $files['.factory/module/src/SoftwareFactory/Private/steps/Step.ps1']
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files -Labels $after.labels) -Source (New-SfFakeSource -RecordedCommit $script:commitA -RecordedFiles $script:filesA)
        ($plan.YourActions -join "`n") | Should -Match 'is not the copy of factory commit aaaaaaa: 1 file differs'
    }

    It 'an update removes an old file, and keeps the two names apart when they differ only in case (SF-CI-CALLED-FILES-1)' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        # The new commit has Step.ps1 with another case of its name.
        $new = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
        foreach ($k in $script:filesA.Keys) { $new[$(if ($k -clike '*/Step.ps1') { $k.Replace('Step.ps1', 'step.ps1') } else { $k })] = $script:filesA[$k] }
        $plan = Get-SfCopilotPlan -Target $after -Source (New-SfFakeSource -Commit $script:commitB -Files $new -RecordedCommit $script:commitA -RecordedFiles $script:filesA)
        $steps = @(Get-SfModuleFiles $plan | Where-Object { $_.path -like '*/Step.ps1' } | ForEach-Object { "$($_.change) $($_.path.Split('/')[-1])" })
        ($steps | Sort-Object) -join ', ' | Should -BeExactly 'add step.ps1, delete Step.ps1'
    }

    It 'the coordinator workflow with other capital letters is not that workflow, and the plan writes nothing beside it (SF-CI-CALLED-FILES-1)' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $other = '.github/workflows/Factory-Coordinator.yml'
        $files = $after.files.Clone(); $files[$other] = $files[$script:workflowPath]; $files.Remove($script:workflowPath)
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files -Labels $after.labels) -Source (New-SfFakeSource -RecordedCommit $script:commitA -RecordedFiles $script:filesA)
        Get-SfPlanFile $plan $script:workflowPath | Should -BeNullOrEmpty
        @($plan.YourActions) | Should -Contain "The target has no $script:workflowPath. It has $other, and the factory reads only the exact name. Change the name of that file to $script:workflowPath."
    }

    It 'with the same factory commit, says a changed copy differs and plans nothing' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $files = $after.files.Clone(); $files['.factory/module/src/SoftwareFactory/Private/steps/Step.ps1'] = "x`n"
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files -Labels $after.labels) -Source (New-SfFakeSource -RecordedCommit $script:commitA -RecordedFiles $script:filesA)
        @($plan.Files).Count | Should -Be 0
        ($plan.YourActions -join "`n") | Should -Match 'is not the copy of factory commit aaaaaaa: 1 file differs'
    }

    It 'says Not known, and writes nothing, when the factory clone does not have the commit the copy names' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $source = New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitA
        $plan = Get-SfCopilotPlan -Target $after -Source $source
        @(Get-SfModuleFiles $plan).Count | Should -Be 0
        ($plan.YourActions -join "`n") | Should -Match 'Module copy: Not known\. The copy names factory commit aaaaaaa, and this factory clone does not have it\. The bootstrap does not write over the copy\.'
    }

    It 'says Not known when the copy has files and no readable factory commit (<Case>)' -ForEach @(
        @{ Case = 'no commit file'; Text = $null }
        @{ Case = 'a commit file that is not a commit id'; Text = "main`n" }
    ) {
        $files = @{ 'README.md' = "# A`n"; '.factory/module/src/SoftwareFactory/x.ps1' = "x`n" }
        if ($Text) { $files[$script:commitPath] = $Text }
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files)
        $plan.Stop | Should -BeFalse
        @(Get-SfModuleFiles $plan).Count | Should -Be 0
        ($plan.YourActions -join "`n") | Should -Match 'Module copy: Not known\. \.factory/module/ has files, and factory-commit\.txt does not name one factory commit\.'
    }

    It 'with a copy there and a factory source it cannot read, says Not known and does not stop' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $plan = Get-SfCopilotPlan -Target $after -Source @{ State = 'not-known'; Reason = 'git is not on PATH.' }
        $plan.Stop | Should -BeFalse
        @($plan.Files).Count | Should -Be 0
        ($plan.YourActions -join "`n") | Should -Match 'Module copy: Not known\. The bootstrap could not read the factory module\. git is not on PATH\. It does not change \.factory/module/\.'
    }

    It 'a target registry with two coordinators on gets a Your actions line' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $files = $after.files.Clone()
        $reg = $files['.factory/work-types.json'] | ConvertFrom-Json -AsHashtable
        foreach ($e in $reg.workTypes) { if ($e.key -eq 'routines-coordinator') { $e.on = $true; $e.ownerAcceptsUnproven = $true } }
        $files['.factory/work-types.json'] = $reg | ConvertTo-Json -Depth 10
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files -Labels $after.labels) -Source (New-SfFakeSource -RecordedCommit $script:commitA -RecordedFiles $script:filesA)
        ($plan.YourActions -join "`n") | Should -Match 'More than one coordinator is on in \.factory/work-types\.json: .*A coordinator run does nothing while two are on\. Set one off\.'
        # One coordinator on: no such line.
        ((Get-SfCopilotPlan).YourActions -join "`n") | Should -Not -Match 'More than one coordinator'
    }

    It 'says that -Tools changes nothing in a registry the target has, and only when a choice was given' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfPlan $target -Choice 'claude' -Accept $script:claudeReviewAccepts)
        $plan = Get-SfPlan $after -Choice 'copilot'
        ($plan.Notes -join "`n") | Should -Match 'contoso/app has its own \.factory/work-types\.json\. The bootstrap does not change it, so -Tools and -AcceptUnproven change nothing in it\.'
        Get-SfPlanFile $plan '.factory/work-types.json' | Should -BeNullOrEmpty
        $none = InModuleScope SoftwareFactory -Parameters @{ t = $after; tl = $script:allTools } { param($t, $tl) New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{} }
        ($none.Notes -join "`n") | Should -Not -Match 'has its own'
    }

    It 'never writes over a coordinator workflow the target has, and says when it differs' {
        $mine = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'Other' }
        $files = @{ 'README.md' = "# A`n"; $script:workflowPath = $mine }
        $plan = Get-SfCopilotPlan -Target (New-SfTestTarget -Files $files)
        Get-SfPlanFile $plan $script:workflowPath | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Match '\.github/workflows/factory-coordinator\.yml is not the factory''s coordinator workflow\. The bootstrap does not change it\.'
    }

    It 'an open bootstrap pull request with the planned update, deletes too, is the bootstrap''s own' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfCopilotPlan -Target $target)
        $source = New-SfFakeSource -Commit $script:commitB -Files $script:filesB -RecordedCommit $script:commitA -RecordedFiles $script:filesA
        $plan = Get-SfCopilotPlan -Target $after -Source $source
        $status = @{ add = 'added'; change = 'modified'; delete = 'removed' }
        $open = @{ number = 9; branch = 'factory/bootstrap'; author = 'contoso-owner'; base = 'main'; headCommit = ('a1' * 20); commitCount = 1; parentInDefault = $true
            files = @($plan.Files | ForEach-Object { @{ path = $_.path; status = $status[$_.change]; text = $(if ($_.change -eq 'delete') { $null } else { $_.text }) } }) }
        $own = InModuleScope SoftwareFactory -Parameters @{ o = $open; f = $plan.Files } { param($o, $f) Test-SfBootstrapPullRequestOwn -Open $o -Login 'contoso-owner' -DefaultBranch 'main' -Files $f }
        $own.Own | Should -BeTrue -Because ($own.Reasons -join ' ')
        # A planned delete that the pull request keeps is not the bootstrap's.
        $kept = $open.Clone(); $kept.files = @($open.files | ForEach-Object { if ($_.status -eq 'removed') { @{ path = $_.path; status = 'modified'; text = 'x' } } else { $_ } })
        $own2 = InModuleScope SoftwareFactory -Parameters @{ o = $kept; f = $plan.Files } { param($o, $f) Test-SfBootstrapPullRequestOwn -Open $o -Login 'contoso-owner' -DefaultBranch 'main' -Files $f }
        $own2.Own | Should -BeFalse
        ($own2.Reasons -join ' ') | Should -Match 'Old\.ps1'
    }
}

Describe 'Get-SfWorkflowName and Get-SfGitBlobId' {

    It 'reads the top-level name: <Want>' -ForEach @(
        @{ Text = "name: CI`non: push`n"; Want = 'CI' }
        @{ Text = "# c`nname: 'Build and test' # x`non: push`n"; Want = 'Build and test' }
        @{ Text = "on: push`njobs:`n  a:`n    name: Inner`n"; Want = $null }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ t = $Text } { param($t) Get-SfWorkflowName -Text $t } | Should -Be $Want
    }

    It 'gives the git blob id of a text, as git hash-object does' {
        # git hash-object of "hello\n" is ce01362...
        Get-SfBlob "hello`n" | Should -BeExactly 'ce013625030ba8dba906f756967f9e9ca394464a'
        Get-SfBlob "h`u{e9}`n" | Should -Not -Be (Get-SfBlob "he`n")
    }
}

Describe 'the boundary: the pull request deletes, the target read, the factory source' {

    BeforeEach {
        # The main-branch check and the commit relation have their own
        # tests below; here the clone is on main and a recorded commit is
        # older.
        Mock -ModuleName SoftwareFactory Get-SfFactoryMainState { @{ OnMain = $true; Ref = 'origin/main'; Reason = '' } }
        Mock -ModuleName SoftwareFactory Get-SfFactoryCommitRelation { 'older' }
        Mock -ModuleName SoftwareFactory Get-SfFactoryCloneRoot { 'C:\work\software-factory' }
        # ModuleLayout.Tests.ps1 proves these two with real repositories.
        Mock -ModuleName SoftwareFactory Assert-SfFactoryCloneTop { }
        Mock -ModuleName SoftwareFactory Assert-SfFactoryCommit { }
    }

    It 'New-SfBootstrapPullRequest sends a deleted file as a tree entry with a null sha, and no content' {
        InModuleScope SoftwareFactory {
            $script:sent = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-SfGitHubRest {
                $script:sent.Add(@{ Method = $Method; Path = $Path; Body = $Body })
                switch -Regex ($Path) {
                    'git/commits/b{40}$' { return @{ tree = @{ sha = '7' * 40 } } }
                    'git/trees$' { return @{ sha = 'tree2' } }
                    'git/commits$' { return @{ sha = 'c' * 40 } }
                    'git/refs$' { return @{ ref = 'refs/heads/factory/bootstrap' } }
                    'pulls$' { return @{ number = 5; html_url = 'https://example.com/pull/5' } }
                }
            }
            $files = @(
                [pscustomobject]@{ path = '.factory/module/a.ps1'; text = "a`n"; change = 'change' }
                [pscustomobject]@{ path = '.factory/module/old.ps1'; text = $null; change = 'delete' }
            )
            $null = New-SfBootstrapPullRequest -Repository 'contoso/app' -Base 'main' -BaseCommit ('b' * 40) -Branch 'factory/bootstrap' -Files $files -Title 't' -Body 'b'
            $tree = @($script:sent | Where-Object { $_.Path -match 'git/trees$' })[0].Body.tree
            $del = @($tree | Where-Object { $_.path -eq '.factory/module/old.ps1' })[0]
            $del.Contains('sha') | Should -BeTrue
            $null -eq $del['sha'] | Should -BeTrue
            $del.Contains('content') | Should -BeFalse
            $keep = @($tree | Where-Object { $_.path -eq '.factory/module/a.ps1' })[0]
            $keep['content'] | Should -BeExactly "a`n"
            $keep.Contains('sha') | Should -BeFalse
            (ConvertTo-Json -InputObject $del -Compress) | Should -Match '"sha":null'
        }
    }

    It 'Read-SfBootstrapTarget gives the blob ids under .factory/module/ and reads factory-commit.txt' {
        InModuleScope SoftwareFactory {
            $script:tc = 'c' * 40
            Mock Invoke-SfGitHubRest {
                $b64 = { param($s) @{ content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)) } }
                switch -Regex ($Path) {
                    '^repos/contoso/app$' { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                    'git/ref/heads/main$' { return @{ object = @{ sha = 'b' * 40 } } }
                    'git/commits/b{40}$' { return @{ tree = @{ sha = '7' * 40 } } }
                    'git/trees/7{40}$' { return @{ truncated = $false; tree = @(
                                @{ path = 'README.md'; type = 'blob'; sha = 'r1' }
                                @{ path = '.factory/module/factory-commit.txt'; type = 'blob'; sha = 'f1' }
                                @{ path = '.factory/module/src/SoftwareFactory/x.ps1'; type = 'blob'; sha = 'x1' }
                                @{ path = '.factory/module'; type = 'tree'; sha = 't1' }) } }
                    'contents/\.factory/module/factory-commit\.txt$' { return (& $b64 "$script:tc`n") }
                    'labels$' { return @() }
                    'issues$' { return @() }
                    'pulls$' { return @() }
                    '^user$' { return @{ login = 'contoso-owner' } }
                    'git/ref/heads/factory/bootstrap(-[2-9])?$' { throw 'GitHub answered HTTP 404 for GET x.' }
                }
                throw "unexpected $Path"
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $t.blobs['.factory/module/src/SoftwareFactory/x.ps1'] | Should -BeExactly 'x1'
            $t.blobs['.factory/module/factory-commit.txt'] | Should -BeExactly 'f1'
            $t.blobs.ContainsKey('README.md') | Should -BeFalse
            $t.files['.factory/module/factory-commit.txt'] | Should -BeExactly "$script:tc`n"
            $t.files.ContainsKey('.factory/module/src/SoftwareFactory/x.ps1') | Should -BeFalse
        }
    }

    It 'Read-SfFactoryModuleSource reads the module files of the commit, with their text and blob ids' {
        InModuleScope SoftwareFactory {
            $script:thead = 'd' * 40
            $script:tfiles = [ordered]@{ 'schemas/a.json' = "{}`n"; 'src/SoftwareFactory/b.ps1' = "# b`n" }
            $script:tblob = @{}; foreach ($k in $script:tfiles.Keys) { $script:tblob[$k] = Get-SfGitBlobId -Text $script:tfiles[$k] }
            Mock Invoke-SfGitBytes {
                $joined = $Arguments -join ' '
                $utf8 = [Text.UTF8Encoding]::new($false)
                if ($joined -match 'rev-parse --verify HEAD\^\{commit\}$') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes("$script:thead`n") } }
                if ($joined -match "ls-tree -r -z $script:thead -- src/SoftwareFactory schemas$") {
                    $z = (@($script:tfiles.Keys | ForEach-Object { "100644 blob $($script:tblob[$_])`t$_" }) -join [char]0) + [char]0
                    return @{ ExitCode = 0; Bytes = $utf8.GetBytes($z) }
                }
                if ($joined -match 'cat-file blob (?<b>[0-9a-f]{40})$') {
                    $k = @($script:tblob.Keys | Where-Object { $script:tblob[$_] -eq $Matches['b'] })[0]
                    return @{ ExitCode = 0; Bytes = $utf8.GetBytes($script:tfiles[$k]) }
                }
                throw "unexpected git $joined"
            }
            $s = Read-SfFactoryModuleSource
            $s.State | Should -Be 'ok'
            $s.Commit | Should -BeExactly $script:thead
            $s.MainRef | Should -BeExactly 'origin/main'
            @($s.Files).Count | Should -Be 2
            @($s.Files | Where-Object path -eq 'src/SoftwareFactory/b.ps1')[0].text | Should -BeExactly "# b`n"
            $s.Recorded | Should -BeNullOrEmpty
        }
    }

    It 'Read-SfFactoryModuleSource is Not known when <Case>' -ForEach @(
        @{ Case = 'git cannot read HEAD'; Break = 'head' }
        @{ Case = 'a file''s bytes are not its blob'; Break = 'bytes' }
        @{ Case = 'a file is not UTF-8'; Break = 'utf8' }
        @{ Case = 'the tree has a link'; Break = 'link' }
        @{ Case = 'the tree is empty'; Break = 'empty' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ brk = $Break } {
            param($brk); $script:tbrk = $brk
            $script:thead = 'd' * 40
            $script:ttext = "# b`n"
            $script:tgood = Get-SfGitBlobId -Text $script:ttext
            Mock Invoke-SfGitBytes {
                $joined = $Arguments -join ' '
                $utf8 = [Text.UTF8Encoding]::new($false)
                if ($joined -match 'rev-parse') { if ($script:tbrk -eq 'head') { return @{ ExitCode = 128; Bytes = $utf8.GetBytes("$script:thead`n") } }; return @{ ExitCode = 0; Bytes = $utf8.GetBytes("$script:thead`n") } }
                if ($joined -match 'ls-tree') {
                    if ($script:tbrk -eq 'empty') { return @{ ExitCode = 0; Bytes = @() } }
                    $mode = if ($script:tbrk -eq 'link') { '120000' } else { '100644' }
                    return @{ ExitCode = 0; Bytes = $utf8.GetBytes("$mode blob $script:tgood`tsrc/SoftwareFactory/b.ps1" + [char]0) }
                }
                if ($joined -match 'cat-file blob') {
                    if ($script:tbrk -eq 'bytes') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes('# other') } }
                    if ($script:tbrk -eq 'utf8') { return @{ ExitCode = 0; Bytes = [byte[]](0xff, 0xfe, 0x41) } }
                    return @{ ExitCode = 0; Bytes = $utf8.GetBytes($script:ttext) }
                }
                throw "unexpected git $joined"
            }
            if ($script:tbrk -eq 'utf8') {
                # The blob id of the bytes that are not UTF-8 matches, so only the UTF-8 rule refuses it.
                $script:tbad = [byte[]](0xff, 0xfe, 0x41)
                $sha = [System.Security.Cryptography.SHA1]::Create()
                $script:thead2 = [Text.Encoding]::ASCII.GetBytes("blob 3" + [char]0)
                $script:tid = -join ($sha.ComputeHash([byte[]]($script:thead2 + $script:tbad)) | ForEach-Object { $_.ToString('x2') })
                Mock Invoke-SfGitBytes {
                    $joined = $Arguments -join ' '
                    $utf8 = [Text.UTF8Encoding]::new($false)
                    if ($joined -match 'rev-parse') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes("$script:thead`n") } }
                    if ($joined -match 'ls-tree') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes("100644 blob $script:tid`tsrc/SoftwareFactory/b.ps1" + [char]0) } }
                    return @{ ExitCode = 0; Bytes = $script:tbad }
                }
            }
            $s = Read-SfFactoryModuleSource
            $s.State | Should -Be 'not-known'
            $s.Reason | Should -Not -BeNullOrEmpty
        }
    }

    It 'Read-SfFactoryModuleSource reads the blob ids of the recorded commit, or none when the clone does not have it' {
        InModuleScope SoftwareFactory {
            $script:thead = 'd' * 40; $script:told = 'e' * 40; $script:tgone = 'f' * 40
            $script:ttext = "# b`n"; $script:tgood = Get-SfGitBlobId -Text $script:ttext
            Mock Invoke-SfGitBytes {
                $joined = $Arguments -join ' '
                $utf8 = [Text.UTF8Encoding]::new($false)
                if ($joined -match 'rev-parse --verify HEAD') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes("$script:thead`n") } }
                if ($joined -match "cat-file -e $script:told\^\{commit\}") { return @{ ExitCode = 0; Bytes = @() } }
                if ($joined -match "cat-file -e $script:tgone\^\{commit\}") { return @{ ExitCode = 128; Bytes = @() } }
                if ($joined -match 'ls-tree -r -z (?<c>[0-9a-f]{40})') {
                    $p = if ($Matches['c'] -eq $script:told) { 'src/SoftwareFactory/old.ps1' } else { 'src/SoftwareFactory/b.ps1' }
                    return @{ ExitCode = 0; Bytes = $utf8.GetBytes("100644 blob $script:tgood`t$p" + [char]0) }
                }
                if ($joined -match 'cat-file blob') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes($script:ttext) } }
                throw "unexpected git $joined"
            }
            $s = Read-SfFactoryModuleSource -RecordedCommit $script:told
            $s.Recorded.commit | Should -BeExactly $script:told
            $s.Recorded.relation | Should -Be 'older'
            Should -Invoke Get-SfFactoryCommitRelation -Times 1 -Exactly -ParameterFilter { $Recorded -eq $script:told -and $Head -eq $script:thead }
            $s.Recorded.blobs['src/SoftwareFactory/old.ps1'] | Should -BeExactly $script:tgood
            $s2 = Read-SfFactoryModuleSource -RecordedCommit $script:tgone
            $s2.State | Should -Be 'ok'
            $s2.Recorded.commit | Should -BeExactly $script:tgone
            $s2.Recorded.blobs | Should -BeNullOrEmpty
        }
    }

    It 'Read-SfFactoryModuleSource never gives git a recorded commit that is not a commit id' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitBytes {
                $joined = $Arguments -join ' '
                if ($joined -match 'cat-file -e') { throw 'git was asked for a recorded commit' }
                $utf8 = [Text.UTF8Encoding]::new($false)
                if ($joined -match 'rev-parse') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes(('d' * 40) + "`n") } }
                if ($joined -match 'ls-tree') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes("100644 blob $(Get-SfGitBlobId -Text 'x')`tschemas/a.json" + [char]0) } }
                return @{ ExitCode = 0; Bytes = $utf8.GetBytes('x') }
            }
            $s = Read-SfFactoryModuleSource -RecordedCommit '--output=/tmp/x'
            # The read itself works; only the recorded value is left out.
            $s.State | Should -Be 'ok'
            $s.Recorded | Should -BeNullOrEmpty
            Should -Invoke Invoke-SfGitBytes -Times 0 -Exactly -ParameterFilter { ($Arguments -join ' ') -match 'cat-file -e' }
        }
    }

    It 'Invoke-SfBootstrap reads the factory source with the commit the target''s copy names, and gives it to the plan' {
        InModuleScope SoftwareFactory {
            $script:tc = 'c' * 40
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $false; copilotCli = $true } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('.factory/module/factory-commit.txt'); files = @{ '.factory/module/factory-commit.txt' = "$script:tc`n" }; blobs = @{}; labels = @(); issues = @(); ghLogin = 'contoso-owner' } }
            Mock Get-SfBranchProtectionState { @{ State = 'not-known'; Reason = 'x' } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Read-SfFactoryModuleSource { @{ State = 'ok'; Commit = $script:tc; Files = @(); Recorded = $null; Marker = 'from-the-boundary' } }
            # The first plan says the GitHub Actions coordinator is on; the
            # second has the source.
            Mock New-SfBootstrapPlan { [pscustomobject]@{ Stop = $true; StopReasons = @('x'); Labels = @(); Files = @(); PullRequest = $null; ControlIssue = $null; YourActions = @(); Notes = @(); CiResult = $null; Import = @(); RoleCheck = $null; Repository = 'contoso/app'; NeedsFactorySource = $true } }
            $null = Invoke-SfBootstrap -Repository 'contoso/app' -Tools copilot -PlanOnly
            Should -Invoke Read-SfFactoryModuleSource -Times 1 -Exactly -ParameterFilter { $RecordedCommit -eq $script:tc }
            Should -Invoke New-SfBootstrapPlan -Times 1 -Exactly -ParameterFilter { $null -ne $FactorySource -and $FactorySource['Marker'] -eq 'from-the-boundary' }
            Should -Invoke New-SfBootstrapPlan -Times 2 -Exactly
        }
    }

    It 'Invoke-SfBootstrap reads no factory source when the plan does not need one' {
        InModuleScope SoftwareFactory {
            Mock Get-SfLocalTools { @{ gh = $true; claudeCode = $true; copilotCli = $false } }
            Mock Read-SfBootstrapTarget { @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @(); files = @{}; blobs = @{}; labels = @(); issues = @(); ghLogin = 'contoso-owner' } }
            Mock Get-SfBranchProtectionState { @{ State = 'not-known'; Reason = 'x' } }
            Mock Get-SfCopilotCodingAgentState { 'not-found' }
            Mock Read-SfFactoryModuleSource { throw 'not needed' }
            Mock New-SfBootstrapPlan { [pscustomobject]@{ Stop = $true; StopReasons = @('x'); Labels = @(); Files = @(); PullRequest = $null; ControlIssue = $null; YourActions = @(); Notes = @(); CiResult = $null; Import = @(); RoleCheck = $null; Repository = 'contoso/app'; NeedsFactorySource = $false } }
            $null = Invoke-SfBootstrap -Repository 'contoso/app' -Tools claude -PlanOnly
            Should -Invoke Read-SfFactoryModuleSource -Times 0 -Exactly
            Should -Invoke New-SfBootstrapPlan -Times 1 -Exactly
        }
    }

    It 'the plan says it needs the factory source exactly when the GitHub Actions coordinator is on' {
        (Get-SfCopilotPlan -Source $null).NeedsFactorySource | Should -BeTrue
        (Get-SfCopilotPlan).NeedsFactorySource | Should -BeTrue
        (Get-SfPlan (New-SfTestTarget) -Choice 'claude').NeedsFactorySource | Should -BeFalse
    }

    It 'Read-SfBootstrapTarget reads a moved pull request file as the old path removed and the new path added' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest {
                $b64 = { param($s) @{ content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)) } }
                switch -Regex ($Path) {
                    '^repos/contoso/app$' { return @{ full_name = 'contoso/app'; default_branch = 'main' } }
                    'git/ref/heads/main$' { return @{ object = @{ sha = 'b' * 40 } } }
                    'git/commits/b{40}$' { return @{ tree = @{ sha = '7' * 40 } } }
                    'git/trees/7{40}$' { return @{ truncated = $false; tree = @(@{ path = 'README.md'; type = 'blob'; sha = 'r1' }) } }
                    'labels$' { return @() }
                    'issues$' { return @() }
                    '/pulls$' { return @(@{ number = 4; html_url = 'https://example.com/pull/4'; head = @{ sha = 'a' * 40; repo = @{ full_name = 'contoso/app' } }; user = @{ login = 'contoso-owner' } }) }
                    'pulls/4/commits$' { return @(@{ sha = 'a' * 40; parents = @(@{ sha = 'd' * 40 }) }) }
                    'git/commits/a{40}$' { return @{ tree = @{ sha = '5' * 40 } } }
                    'git/commits/d{40}$' { return @{ tree = @{ sha = '6' * 40 } } }
                    'compare/' { return @{ status = 'ahead' } }
                    'git/trees/5{40}$' { return @{ truncated = $false; tree = @(@{ path = '.factory/module/src/New.ps1'; mode = '100644'; type = 'blob'; sha = 'x1' }) } }
                    'git/trees/6{40}$' { return @{ truncated = $false; tree = @(@{ path = '.factory/module/src/Old.ps1'; mode = '100644'; type = 'blob'; sha = 'x1' }) } }
                    'contents/\.factory/module/src/New\.ps1$' { return (& $b64 "x`n") }
                    '^user$' { return @{ login = 'contoso-owner' } }
                    'git/ref/heads/factory/bootstrap-[2-9]$' { throw 'GitHub answered HTTP 404 for GET x.' }
                    'git/ref/heads/factory/bootstrap$' { return @{ ref = 'x' } }
                }
                throw "unexpected $Path"
            }
            $t = Read-SfBootstrapTarget -Repository 'contoso/app'
            $facts = @($t.openBootstrapPullRequest.files)
            $facts.Count | Should -Be 2
            @($facts | Where-Object { $_.path -eq '.factory/module/src/Old.ps1' })[0].status | Should -Be 'removed'
            $new = @($facts | Where-Object { $_.path -eq '.factory/module/src/New.ps1' })[0]
            $new.status | Should -Be 'added'
            $new.text | Should -BeExactly "x`n"
        }
    }
}

Describe 'the factory source: only a commit on main, only an older copy, never a target''s copy' {

    It 'Get-SfFactoryMainState: <Case>' -ForEach @(
        @{ Case = 'HEAD is in origin/main, found by origin/HEAD'; Sym = 0; Anc = 0; Want = $true; Ref = 'origin/main' }
        @{ Case = 'HEAD is not in origin/main'; Sym = 0; Anc = 1; Want = $false; Ref = 'origin/main' }
        @{ Case = 'no origin/HEAD, and origin/main is there'; Sym = 1; Anc = 0; Want = $true; Ref = 'origin/main' }
        @{ Case = 'git cannot tell'; Sym = 0; Anc = 128; Want = $null; Ref = 'origin/main' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ sym = $Sym; anc = $Anc } {
            param($sym, $anc); $script:tsym = $sym; $script:tanc = $anc
            Mock Invoke-SfGitBytes {
                $joined = $Arguments -join ' '
                $utf8 = [Text.UTF8Encoding]::new($false)
                if ($joined -eq 'symbolic-ref --quiet refs/remotes/origin/HEAD') { return @{ ExitCode = $script:tsym; Bytes = $(if ($script:tsym -eq 0) { $utf8.GetBytes("refs/remotes/origin/main`n") } else { @() }) } }
                if ($joined -eq 'rev-parse --verify --quiet refs/remotes/origin/main^{commit}') { return @{ ExitCode = 0; Bytes = $utf8.GetBytes(('9' * 40) + "`n") } }
                if ($joined -eq "merge-base --is-ancestor $('d' * 40) refs/remotes/origin/main") { return @{ ExitCode = $script:tanc; Bytes = @() } }
                throw "unexpected git $joined"
            }
            $script:tstate = Get-SfFactoryMainState -Commit ('d' * 40)
        }
        $state = InModuleScope SoftwareFactory { $script:tstate }
        $state.OnMain | Should -Be $Want
        $state.Ref | Should -BeExactly $Ref
        if ($Want -ne $true) { $state.Reason | Should -Not -BeNullOrEmpty }
    }

    It 'Get-SfFactoryMainState is Not known when the clone knows no main branch of origin' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitBytes { @{ ExitCode = 1; Bytes = @() } }
            $s = Get-SfFactoryMainState -Commit ('d' * 40)
            $null -eq $s.OnMain | Should -BeTrue
            $s.Reason | Should -Match 'origin'
        }
    }

    It 'Get-SfFactoryCommitRelation: <Want> (recorded ancestor <A>, head ancestor <B>)' -ForEach @(
        @{ A = 0; B = 1; Want = 'older' }
        @{ A = 1; B = 0; Want = 'newer' }
        @{ A = 1; B = 1; Want = 'sibling' }
        @{ A = 128; B = 1; Want = $null }
        @{ A = 1; B = 128; Want = $null }
    ) {
        $got = InModuleScope SoftwareFactory -Parameters @{ a = $A; b = $B } {
            param($a, $b); $script:ta = $a; $script:tb = $b
            Mock Invoke-SfGitBytes {
                $joined = $Arguments -join ' '
                if ($joined -eq "merge-base --is-ancestor $('e' * 40) $('d' * 40)") { return @{ ExitCode = $script:ta; Bytes = @() } }
                if ($joined -eq "merge-base --is-ancestor $('d' * 40) $('e' * 40)") { return @{ ExitCode = $script:tb; Bytes = @() } }
                throw "unexpected git $joined"
            }
            Get-SfFactoryCommitRelation -Recorded ('e' * 40) -Head ('d' * 40)
        }
        $got | Should -Be $Want
    }

    It 'Read-SfFactoryModuleSource is Not known when the clone''s commit is <Case>, and reads no file' -ForEach @(
        @{ Case = 'not on main'; OnMain = $false; Want = 'The factory clone is at commit ddddddd, which is not on origin/main\. The bootstrap copies only a commit on the factory''s main branch, so a target never runs code that no review merged\.' }
        @{ Case = 'not known on main'; OnMain = $null; Want = 'git did not say' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ on = $OnMain } {
            param($on); $script:ton = $on
            Mock Get-SfFactoryCloneRoot { 'C:\work\software-factory' }
            Mock Assert-SfFactoryCloneTop { }
            Mock Get-SfFactoryMainState { @{ OnMain = $script:ton; Ref = 'origin/main'; Reason = $(if ($null -eq $script:ton) { 'git did not say whether the commit is on origin/main.' } else { '' }) } }
            Mock Invoke-SfGitBytes {
                $joined = $Arguments -join ' '
                if ($joined -match 'rev-parse --verify HEAD') { return @{ ExitCode = 0; Bytes = [Text.Encoding]::ASCII.GetBytes(('d' * 40) + "`n") } }
                throw "unexpected git $joined"
            }
            $script:ts = Read-SfFactoryModuleSource
            Should -Invoke Invoke-SfGitBytes -Times 0 -Exactly -ParameterFilter { $Arguments[0] -in 'ls-tree', 'cat-file' }
        }
        $s = InModuleScope SoftwareFactory { $script:ts }
        $s.State | Should -Be 'not-known'
        $s.Reason | Should -Match $Want
    }

    It 'Read-SfFactoryModuleSource refuses to read when the module runs from a target''s module copy' {
        InModuleScope SoftwareFactory {
            # Changed by SF-MODULE-PACKAGE-1: Get-SfFactoryCloneRoot itself
            # refuses the module copy, from the folder of the module.
            Mock Get-SfModuleFolder { 'C:\work\app\.factory\module\src\SoftwareFactory' }
            Mock Invoke-SfGitBytes { throw 'git ran' }
            $s = Read-SfFactoryModuleSource
            $s.State | Should -Be 'not-known'
            $s.Reason | Should -Match 'module copy of a target'
            Should -Invoke Invoke-SfGitBytes -Times 0 -Exactly
            # A factory clone whose own folder is named module is not refused.
            Mock Get-SfModuleFolder { 'C:\work\module\src\SoftwareFactory' }
            (Read-SfFactoryModuleSource).Reason | Should -Not -Match 'module copy of a target'
        }
    }
}

Describe 'the readiness check of the GitHub Actions coordinator' {

    BeforeAll {
        function Get-SfReadyCoordinator {
            param($Target)
            $lines = InModuleScope SoftwareFactory -Parameters @{ t = $Target } { param($t) Get-SfFactoryReadiness -Target $t -Protection @{ State = 'protected' } -ControlIssueState 'found' }
            @($lines | Where-Object Check -eq 'Coordinator')[0]
        }
        $script:installed = Invoke-SfApplyPlan (New-SfTestTarget) (Get-SfCopilotPlan)
    }

    It 'passes with the workflow and the module copy there' {
        $line = Get-SfReadyCoordinator $script:installed
        $line.Result | Should -Be 'Passed'
        $line.Detail | Should -Match 'GitHub Actions workflow coordinator'
    }

    It 'is Missing without <What>' -ForEach @(@{ What = '.github/workflows/factory-coordinator.yml' }, @{ What = '.factory/module/factory-commit.txt' }) {
        $files = $script:installed.files.Clone(); $files.Remove($What)
        $line = Get-SfReadyCoordinator (New-SfTestTarget -Files $files -Labels $script:installed.labels)
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match ([regex]::Escape($What))
    }

    It 'is Missing when two coordinators are on: a run with either lock does nothing' {
        $files = $script:installed.files.Clone()
        $reg = $files['.factory/work-types.json'] | ConvertFrom-Json -AsHashtable
        foreach ($e in $reg.workTypes) { if ($e.key -eq 'routines-coordinator') { $e.on = $true; $e.ownerAcceptsUnproven = $true } }
        $files['.factory/work-types.json'] = $reg | ConvertTo-Json -Depth 10
        $line = Get-SfReadyCoordinator (New-SfTestTarget -Files $files -Labels $script:installed.labels)
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'More than one coordinator is on'
    }
}
