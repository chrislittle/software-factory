#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-GUARD-1: the guard (design section 5, Merging; CLAUDE.md hard rules 12
# and 13). It reads a merge proof (schemas/merge-proof.schema.json) and writes
# a guard decision (schemas/guard-decision.schema.json): allow, or refuse with
# every reason, for the exact head commit.
#
# Every case starts from the passing sample schemas/samples/merge-proof.json
# and changes ONE thing, so each refusal is seen alone and the exact set of
# reasons can be asserted. The data can disagree: the head commit, an older
# commit of the same branch, the head of main and an older merge base are four
# different ids, and the sample has two CI result runs on the head (one from a
# push, one from a pull request).
#
# Every decision the tests read is first checked against the guard-decision
# schema, so a test cannot pass on a document no reader accepts.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:samplesDir = Join-Path $script:repoRoot 'schemas/samples'
    $script:decisionSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/guard-decision.schema.json'))
    $script:proofSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/merge-proof.schema.json'))
    $script:passingJson = [System.IO.File]::ReadAllText((Join-Path $script:samplesDir 'merge-proof.json'))

    $script:head = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
    $script:older = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a'
    $script:mainHead = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7'
    $script:oldBase = '5e8b2d4f6a1c3e7b9d0f2a4c6e8b1d3f5a7c9e0b'
    $script:ciPath = '.github/workflows/ci.yml'

    function New-SfTestProof {
        <# A fresh copy of the passing sample, as the hashtable the coordinator will build. #>
        ConvertFrom-Json -InputObject $script:passingJson -AsHashtable
    }

    function Invoke-SfTestGuard {
        <#
            Runs the public guard on a proof (a hashtable, or a raw JSON
            string) and gives back the decision as a hashtable, after the
            decision passed its schema.
        #>
        param([Parameter(Mandatory)][AllowNull()][AllowEmptyString()][object]$Proof)
        $json = if ($Proof -is [string]) { $Proof } else { ConvertTo-Json -InputObject $Proof -Depth 20 }
        $out = Test-SfMergeAllowed -ProofJson $json
        $out | Should -BeOfType [string]
        $schemaErrors = $null
        $valid = Test-Json -Json $out -Schema $script:decisionSchema -ErrorAction SilentlyContinue -ErrorVariable schemaErrors
        $valid | Should -BeTrue -Because "the decision must match its schema: $($schemaErrors | ForEach-Object { $_.Exception.Message })"
        ConvertFrom-Json -InputObject $out -AsHashtable
    }

    function Get-SfTestReasonKey {
        <# The reasons of a decision as sorted "check:outcome" strings. #>
        param([Parameter(Mandatory)][hashtable]$Decision)
        @($Decision.reasons | ForEach-Object { '{0}:{1}' -f $_.check, $_.outcome } | Sort-Object)
    }
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the guard: allow' {

    It 'allows the passing sample, for its exact head commit, with no reason' {
        $decision = Invoke-SfTestGuard (New-SfTestProof)
        $decision.decision | Should -Be 'allow'
        $decision.headCommit | Should -BeExactly $script:head
        $decision.pullRequest | Should -Be 42
        @($decision.reasons).Count | Should -Be 0
    }

    It 'allows when <What>' -ForEach @(
        @{ What = 'a failed CI result run is on an older commit only'
           Change = { param($pr) $pr.ciResult.runs += @{ commit = $script:older; status = 'completed'; conclusion = 'failure'; app = 'github-actions'; workflowPath = $script:ciPath } } }
        @{ What = 'one CI result run is on the head'
           Change = { param($pr) $pr.ciResult.runs = @($pr.ciResult.runs[0]) } }
        @{ What = 'a failed CI result run on the head comes from another GitHub App, and the GitHub Actions runs pass'
           Change = { param($pr) $pr.ciResult.runs += @{ commit = $script:head; status = 'completed'; conclusion = 'failure'; app = 'contoso-checks'; workflowPath = $null } } }
        @{ What = 'a failed CI result run on the head is of another workflow, and the CI workflow runs pass'
           Change = { param($pr) $pr.ciResult.runs += @{ commit = $script:head; status = 'completed'; conclusion = 'failure'; app = 'github-actions'; workflowPath = '.github/workflows/nightly.yml' } } }
        @{ What = 'the CI workflow is another file, and the runs are of that file'
           Change = { param($pr)
                      $pr.ciWorkflowPath = '.github/workflows/build.yaml'
                      foreach ($run in @($pr.ciResult.runs) + @($pr.mainCiResult.runs) + @($pr.ciResult.workflowRuns) + @($pr.mainCiResult.workflowRuns)) { $run.workflowPath = '.github/workflows/build.yaml' } } }
        @{ What = 'a workflow run of another workflow on the head failed, and every run of the CI workflow passed'
           Change = { param($pr) $pr.ciResult.workflowRuns += @{ commit = $script:head; workflowPath = '.github/workflows/nightly.yml'; status = 'completed'; conclusion = 'failure' } } }
        @{ What = 'a failed run of the CI workflow is on an older commit only'
           Change = { param($pr) $pr.ciResult.workflowRuns += @{ commit = $script:older; workflowPath = $script:ciPath; status = 'completed'; conclusion = 'failure' } } }
        @{ What = 'no changed file is on a risky path, and no security pass exists'
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'tests/unit/Guard.Tests.ps1' }, @{ path = 'docs/backlog/x.md' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'no changed file is on a risky path, and the security pass is not readable'
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'tests/unit/Guard.Tests.ps1' }); $pr.securityPass = $null } }
        @{ What = 'a file is renamed, and neither path is risky'
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'docs/b.md'; previousPath = 'docs/a.md' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'a pattern with brackets means the brackets, so a path without them is not risky'
           Change = { param($pr) $pr.settings.risk.securityPassPaths = @('src/app[1]/**'); $pr.changedFiles = @(@{ path = 'src/app1/x.js' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'no layer-2 scan is necessary, and the scan record is not readable'
           Change = { param($pr) $pr.layer2ScanNeeded = $false; $pr.layer2Scan = $null } }
        @{ What = 'the intake answer needs a layer-2 scan, and a CLEAN record from the trusted source is on the head'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null } } } }
        @{ What = 'a layer-2 scan path changed, and a CLEAN record from the trusted source is on the head'
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'infra/main.bicep' }); $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null } } } }
        @{ What = 'the item has no version'
           Change = { param($pr) $pr.version = @{ hasVersion = $false } } }
        @{ What = 'other labels are on the job ticket'
           Change = { param($pr) $pr.labels = @('factory:ci', 'risk:guard', 'round:2') } }
    ) {
        $proof = New-SfTestProof
        & $Change $proof
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeNullOrEmpty
        $decision.decision | Should -Be 'allow'
        $decision.headCommit | Should -BeExactly $script:head
    }
}

Describe 'the guard: each refusal alone' {

    It 'refuses when <What>' -ForEach @(
        # ---- CI result on the head commit ----
        @{ What = 'one of two CI result runs on the head failed'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not pass.'; Owner = $true
           Change = { param($pr) $pr.ciResult.runs[1].conclusion = 'failure' } }
        @{ What = 'one of two CI result runs on the head did not finish'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not finish.'; Owner = $false
           Change = { param($pr) $pr.ciResult.runs[0].status = 'in_progress'; $pr.ciResult.runs[0].conclusion = $null } }
        @{ What = 'a CI result run says success before it is completed'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not finish.'; Owner = $false
           Change = { param($pr) $pr.ciResult.runs[1].status = 'queued' } }
        @{ What = 'a CI result conclusion is not exactly success'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not pass.'; Owner = $true
           Change = { param($pr) $pr.ciResult.runs[1].conclusion = 'Success' } }
        @{ What = 'no CI result run exists'; Want = 'ciResult:refused'; Text = 'CI result: no run of the CI workflow by GitHub Actions is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) $pr.ciResult.runs = @() } }
        @{ What = 'CI result passed on an older commit only'; Want = 'ciResult:refused'; Text = 'CI result: no run of the CI workflow by GitHub Actions is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.runs) { $run.commit = $script:older } } }
        @{ What = 'the CI result runs are not readable'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult = $null } }
        @{ What = 'the CI result field is missing'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.Remove('ciResult') } }
        @{ What = 'a CI result run has no readable commit'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.runs[0].commit = 'not-a-commit' } }
        @{ What = 'the CI result runs are not a list'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.runs = 'success' } }

        # ---- which CI result runs count (SF-MERGE-PROOF-1) ----
        # Only runs that GitHub Actions made in the CI workflow on main count.
        # A run that another GitHub App made, or a run of a workflow the branch
        # added, says success for nothing.
        @{ What = 'every passing CI result run on the head comes from another GitHub App'; Want = 'ciResult:refused'; Text = 'CI result: no run of the CI workflow by GitHub Actions is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.runs) { $run.app = 'contoso-checks' } } }
        @{ What = 'every passing CI result run on the head says no GitHub App'; Want = 'ciResult:refused'; Text = 'CI result: no run of the CI workflow by GitHub Actions is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.runs) { $run.app = $null } } }
        @{ What = 'the GitHub App name differs in case only'; Want = 'ciResult:refused'; Text = 'CI result: no run of the CI workflow by GitHub Actions is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.runs) { $run.app = 'GitHub-Actions' } } }
        @{ What = 'every passing CI result run on the head is of a workflow the branch added'; Want = 'ciResult:refused'; Text = 'CI result: no run of the CI workflow by GitHub Actions is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.runs) { $run.workflowPath = '.github/workflows/always-pass.yml' } } }
        @{ What = 'every passing CI result run on the head has no workflow file'; Want = 'ciResult:refused'; Text = 'CI result: no run of the CI workflow by GitHub Actions is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.runs) { $run.workflowPath = $null } } }
        @{ What = 'the CI workflow is not readable'; Want = 'ciResult:notKnown, mainGreen:notKnown'; Text = 'CI result: Not known. The guard could not read which workflow on main has the CI result job.'; Owner = $true
           Change = { param($pr) $pr.ciWorkflowPath = $null } }
        @{ What = 'the CI workflow path is empty'; Want = 'ciResult:notKnown, mainGreen:notKnown'; Text = 'CI result: Not known. The guard could not read which workflow on main has the CI result job.'; Owner = $true
           Change = { param($pr) $pr.ciWorkflowPath = '' } }
        @{ What = 'a CI result run does not say its GitHub App'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.runs[0].Remove('app') } }
        # ---- every workflow run of the CI workflow passed (SF-MERGE-PROOF-1 review) ----
        # A step can make a check run named CI result through the Checks API,
        # so a passing check run is not proof while its workflow run failed.
        @{ What = 'one of two runs of the CI workflow on the head failed, while every CI result check run passed'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 workflow runs of the CI workflow on commit 3f6c1a9 did not pass.'; Owner = $true
           Change = { param($pr) $pr.ciResult.workflowRuns[1].conclusion = 'failure' } }
        @{ What = 'a run of the CI workflow on the head did not finish'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 workflow runs of the CI workflow on commit 3f6c1a9 did not finish.'; Owner = $false
           Change = { param($pr) $pr.ciResult.workflowRuns[0].status = 'in_progress'; $pr.ciResult.workflowRuns[0].conclusion = $null } }
        @{ What = 'no run of the CI workflow is on the head'; Want = 'ciResult:refused'; Text = 'CI result: no workflow run of the CI workflow is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) $pr.ciResult.workflowRuns = @() } }
        @{ What = 'the only workflow runs on the head are of another workflow'; Want = 'ciResult:refused'; Text = 'CI result: no workflow run of the CI workflow is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.workflowRuns) { $run.workflowPath = '.github/workflows/always-pass.yml' } } }
        @{ What = 'the runs of the CI workflow are on an older commit only'; Want = 'ciResult:refused'; Text = 'CI result: no workflow run of the CI workflow is on commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) foreach ($run in $pr.ciResult.workflowRuns) { $run.commit = $script:older } } }
        @{ What = 'the workflow runs are missing'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.Remove('workflowRuns') } }
        @{ What = 'a workflow run has no status'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.workflowRuns[0].Remove('status') } }
        @{ What = 'a workflow run does not say its workflow file'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.workflowRuns[0].Remove('workflowPath') } }
        @{ What = 'a workflow run has no readable commit'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.workflowRuns[0].commit = 'abc' } }
        @{ What = 'a CI result run does not say its workflow file'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'; Owner = $true
           Change = { param($pr) $pr.ciResult.runs[0].Remove('workflowPath') } }

        # ---- the CI result job needs every other job (SF-CI-RESULT-NEEDS-1) ----
        @{ What = 'the CI result job on the head does not need two jobs'; Want = 'ciResult:refused'; Text = 'CI result: the CI result job on the head commit does not need these jobs: lint, docs.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob.missingNeeds = @('lint', 'docs') } }
        @{ What = 'the CI result job on the head has no if: always()'; Want = 'ciResult:refused'; Text = 'CI result: the CI result job on the head commit has no if: always(), so it does not run when a job it needs fails.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob.hasAlways = $false } }
        @{ What = 'the CI workflow on the head has no CI result job'; Want = 'ciResult:refused'; Text = 'CI result: the CI workflow on the head commit has no CI result job.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob = @{ found = $false } } }
        @{ What = 'the CI result job on the head is not readable'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result job of the CI workflow on the head commit.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob = $null } }
        @{ What = 'the CI result job field is missing'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result job of the CI workflow on the head commit.'; Owner = $true
           Change = { param($pr) $pr.Remove('ciResultJob') } }
        @{ What = 'the CI result job does not say if it needs every job'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result job of the CI workflow on the head commit.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob.Remove('missingNeeds') } }
        @{ What = 'the CI result job does not say if it has if: always()'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result job of the CI workflow on the head commit.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob.hasAlways = 'yes' } }
        @{ What = 'a job the CI result job does not need has a name that is not a job id'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result job of the CI workflow on the head commit.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob.missingNeeds = @('lint <b>now</b>') } }
        @{ What = 'the found field of the CI result job is text'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result job of the CI workflow on the head commit.'; Owner = $true
           Change = { param($pr) $pr.ciResultJob.found = 'true' } }

        # ---- the review ----
        @{ What = 'the review verdict is not SHIP'; Want = 'review:refused'; Text = 'Review: the verdict is not SHIP.'; Owner = $true
           Change = { param($pr) $pr.review.verdict = 'FIX' } }
        @{ What = 'the review verdict is ship in lower case'; Want = 'review:refused'; Text = 'Review: the verdict is not SHIP.'; Owner = $true
           Change = { param($pr) $pr.review.verdict = 'ship' } }
        @{ What = 'the review said SHIP on an older commit'; Want = 'review:refused'; Text = 'Review: the SHIP verdict is for commit 9a1e5c7, not for the head commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) $pr.review.commit = $script:older } }
        @{ What = 'no review verdict exists'; Want = 'review:refused'; Text = 'Review: no review verdict is on record.'; Owner = $true
           Change = { param($pr) $pr.review = @{ found = $false } } }
        @{ What = 'the review is not readable'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'; Owner = $true
           Change = { param($pr) $pr.review = $null } }
        @{ What = 'the review record has no commit'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'; Owner = $true
           Change = { param($pr) $pr.review.Remove('commit') } }

        # ---- who wrote the record: kind, login and GitHub App, from the settings ----
        @{ What = 'a SHIP comes from a login that is not trusted'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'; Owner = $true
           Change = { param($pr) $pr.review.source.login = 'contoso-somebody' } }
        @{ What = 'a SHIP comes from the trusted login with no GitHub App: the owner typed it by hand'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'; Owner = $true
           Change = { param($pr) $pr.review.source.performedViaGitHubApp = $null } }
        @{ What = 'a SHIP comes from the trusted login through another GitHub App'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'; Owner = $true
           Change = { param($pr) $pr.review.source.performedViaGitHubApp = 'other-app' } }
        @{ What = 'a SHIP comes from a trusted security reviewer, not a reviewer'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'; Owner = $true
           Change = { param($pr) $pr.review.source.kind = 'securityReviewer' } }
        @{ What = 'the review login differs in case only'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'; Owner = $true
           Change = { param($pr) $pr.review.source.login = 'Contoso-Owner' } }
        @{ What = 'the settings trust no reviewer'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'; Owner = $true
           Change = { param($pr) $pr.settings.trustedSources = @($pr.settings.trustedSources | Where-Object { $_.kind -ne 'reviewer' }) } }
        @{ What = 'the review record has no source'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'; Owner = $true
           Change = { param($pr) $pr.review.Remove('source') } }
        @{ What = 'the review source has no login'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'; Owner = $true
           Change = { param($pr) $pr.review.source.Remove('login') } }
        @{ What = 'the review source does not say its GitHub App'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'; Owner = $true
           Change = { param($pr) $pr.review.source.Remove('performedViaGitHubApp') } }
        @{ What = 'a CLEAN security pass comes from a login that is not trusted'; Want = 'securityPass:refused'; Text = 'Security pass: the result is not from a trusted security reviewer.'; Owner = $true
           Change = { param($pr) $pr.securityPass.source.login = 'contoso-somebody' } }
        @{ What = 'a CLEAN layer-2 scan record comes from a reviewer'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the record is not from a trusted layer-2 scan record source.'; Owner = $true
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' } } } }
        @{ What = 'a CLEAN layer-2 scan record comes through a GitHub App the settings do not name for it'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the record is not from a trusted layer-2 scan record source.'; Owner = $true
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' } } } }

        # ---- the security pass on a risky path (Test-SfRiskyPath decides) ----
        @{ What = 'a risky path changed and no security pass exists'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.securityPass = @{ found = $false } } }
        @{ What = 'the security pass is CLEAN on an older commit'; Want = 'securityPass:refused'; Text = 'Security pass: the CLEAN result is for commit 9a1e5c7, not for the head commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) $pr.securityPass.commit = $script:older } }
        @{ What = 'the security pass found something to fix'; Want = 'securityPass:refused'; Text = 'Security pass: the result is not CLEAN.'; Owner = $true
           Change = { param($pr) $pr.securityPass.verdict = '1 to fix' } }
        @{ What = 'the risky path pattern differs from the file in case only'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.settings.risk.securityPassPaths = @('.GitHub/**'); $pr.changedFiles = @(@{ path = '.github/workflows/ci.yml' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'src/**/external/** and a file straight under src/external'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'src/external/a.ps1' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'a changed path starts with ./'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = './src/external/a.ps1' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'a changed path has backslashes'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'src\external\a.ps1' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'a pattern with brackets and the same path'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.settings.risk.securityPassPaths = @('src/app[1]/**'); $pr.changedFiles = @(@{ path = 'src/app[1]/x.js' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'the last of several changed files is the risky one'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'docs/a.md' }, @{ path = 'tests/unit/b.Tests.ps1' }, @{ path = 'src/SoftwareFactory/Private/external/Invoke-SfGh.ps1' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'a file is renamed out of a risky path'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'docs/old-gh.ps1'; previousPath = 'src/SoftwareFactory/Private/external/Invoke-SfGh.ps1' }); $pr.securityPass = @{ found = $false } } }
        @{ What = 'a layer-2 scan path changed, which needs the security pass too'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'infra/main.bicep' }); $pr.securityPass = @{ found = $false }; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null } } } }
        @{ What = 'a risky path changed and the security pass is not readable'; Want = 'securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the security pass.'; Owner = $true
           Change = { param($pr) $pr.securityPass = $null } }
        @{ What = 'the changed files are not readable'; Want = 'layer2Scan:notKnown, securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the changed files, or the list is empty.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = $null } }
        @{ What = 'the pull request changes no file: the read can have failed'; Want = 'layer2Scan:notKnown, securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the changed files, or the list is empty.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @() } }
        @{ What = 'a changed file is a plain text, not a path and an old path'; Want = 'layer2Scan:notKnown, securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the changed files, or the list is empty.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @('src/a.ps1') } }

        # ---- the layer-2 scan record ----
        @{ What = 'a layer-2 scan is necessary and no scan record exists'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the job needs a layer-2 scan, and no scan record is on record.'; Owner = $true
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $false } } }
        @{ What = 'a layer-2 scan path changed and no scan record exists'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the job needs a layer-2 scan, and no scan record is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'infra/main.bicep' }) } }
        @{ What = 'a file is renamed out of a layer-2 scan path and no scan record exists'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the job needs a layer-2 scan, and no scan record is on record.'; Owner = $true
           Change = { param($pr) $pr.changedFiles = @(@{ path = 'docs/main.bicep'; previousPath = 'infra/main.bicep' }) } }
        @{ What = 'the layer-2 scan record is for an older commit'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the CLEAN result is for commit 9a1e5c7, not for the head commit 3f6c1a9.'; Owner = $true
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:older; source = @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null } } } }
        @{ What = 'the layer-2 scan found something to fix'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the result is not CLEAN.'; Owner = $true
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = '2 to fix'; commit = $script:head; source = @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null } } } }
        @{ What = 'a layer-2 scan is necessary and the record is not readable'; Want = 'layer2Scan:notKnown'; Text = 'Layer-2 scan: Not known. The guard could not read the layer-2 scan record.'; Owner = $true
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = $null } }
        @{ What = 'it is not known if a layer-2 scan is necessary'; Want = 'layer2Scan:notKnown'; Text = 'Layer-2 scan: Not known. The guard could not read if the job needs a layer-2 scan.'; Owner = $true
           Change = { param($pr) $pr.layer2ScanNeeded = $null } }

        # ---- the settings document ----
        @{ What = 'the settings are not readable'; Want = 'settings:notKnown'; Text = 'Settings: Not known. The guard could not read the settings file.'; Owner = $true
           Change = { param($pr) $pr.settings = $null } }
        @{ What = 'the settings field is missing'; Want = 'settings:notKnown'; Text = 'Settings: Not known. The guard could not read the settings file.'; Owner = $true
           Change = { param($pr) $pr.Remove('settings') } }
        @{ What = 'the settings reader refuses settings version 3'; Want = 'settings:notKnown'; Text = 'Settings: Not known. The guard could not read the settings file.'; Owner = $true
           Change = { param($pr) $pr.settings.schemaVersion = 3 } }
        # SF-MERGE-PROOF-2: settings version 1 is the old form, and has no owners.
        @{ What = 'the settings reader refuses settings version 1, the old form'; Want = 'settings:notKnown'; Text = 'Settings: Not known. The guard could not read the settings file.'; Owner = $true
           Change = { param($pr) $pr.settings.schemaVersion = 1; foreach ($n in 'owners', 'controlIssue', 'versionInWork') { $pr.settings.Remove($n) } } }
        @{ What = 'the settings reader refuses settings with no trusted sources field'; Want = 'settings:notKnown'; Text = 'Settings: Not known. The guard could not read the settings file.'; Owner = $true
           Change = { param($pr) $pr.settings.Remove('trustedSources') } }
        @{ What = 'the settings are a text'; Want = 'settings:notKnown'; Text = 'Settings: Not known. The guard could not read the settings file.'; Owner = $true
           Change = { param($pr) $pr.settings = 'risk: none' } }

        # ---- the pull request number ----
        @{ What = 'the pull request number is null'; Want = 'pullRequest:notKnown'; Text = 'Pull request: Not known. The guard could not read the pull request number.'; Owner = $true
           Change = { param($pr) $pr.pullRequest = $null } }
        @{ What = 'the pull request number is missing'; Want = 'pullRequest:notKnown'; Text = 'Pull request: Not known. The guard could not read the pull request number.'; Owner = $true
           Change = { param($pr) $pr.Remove('pullRequest') } }
        @{ What = 'the pull request number is a text'; Want = 'pullRequest:notKnown'; Text = 'Pull request: Not known. The guard could not read the pull request number.'; Owner = $true
           Change = { param($pr) $pr.pullRequest = '42' } }
        @{ What = 'the pull request number is 0'; Want = 'pullRequest:notKnown'; Text = 'Pull request: Not known. The guard could not read the pull request number.'; Owner = $true
           Change = { param($pr) $pr.pullRequest = 0 } }
        @{ What = 'the pull request number is not whole'; Want = 'pullRequest:notKnown'; Text = 'Pull request: Not known. The guard could not read the pull request number.'; Owner = $true
           Change = { param($pr) $pr.pullRequest = 42.5 } }
        # ---- main merged into the branch ----
        @{ What = 'main is not merged into the branch'; Want = 'mainMergedIn:refused'; Text = 'Main merged in: the branch does not contain commit c7d2e8f, the head commit of main.'; Owner = $false
           Change = { param($pr) $pr.mergeBaseCommit = $script:oldBase } }
        @{ What = 'the merge base is not readable'; Want = 'mainMergedIn:notKnown'; Text = 'Main merged in: Not known. The guard could not read the head commit of main or the merge base.'; Owner = $true
           Change = { param($pr) $pr.mergeBaseCommit = $null } }

        # ---- waits for the owner ----
        @{ What = 'the job waits for the owner'; Want = 'waitsForOwner:refused'; Text = 'The job waits for the owner.'; Owner = $false
           Change = { param($pr) $pr.labels += 'factory:needs-owner' } }
        @{ What = 'the Waits for the owner label differs in case only'; Want = 'waitsForOwner:refused'; Text = 'The job waits for the owner.'; Owner = $false
           Change = { param($pr) $pr.labels = @('Factory:Needs-Owner') } }
        @{ What = 'the labels are not readable'; Want = 'waitsForOwner:notKnown'; Text = 'Waits for the owner: Not known. The guard could not read the labels of the job ticket.'; Owner = $true
           Change = { param($pr) $pr.labels = $null } }

        # ---- the factory is paused ----
        @{ What = 'the factory is paused'; Want = 'factoryPaused:refused'; Text = 'The factory is paused.'; Owner = $false
           Change = { param($pr) $pr.factoryPaused = $true } }
        @{ What = 'the pause is not readable'; Want = 'factoryPaused:notKnown'; Text = 'Factory pause: Not known. The guard could not read if the factory is paused.'; Owner = $true
           Change = { param($pr) $pr.factoryPaused = $null } }
        @{ What = 'the pause is the text false, not a boolean'; Want = 'factoryPaused:notKnown'; Text = 'Factory pause: Not known. The guard could not read if the factory is paused.'; Owner = $true
           Change = { param($pr) $pr.factoryPaused = 'false' } }

        # ---- main itself is green ----
        @{ What = 'CI result failed on the head of main'; Want = 'mainGreen:refused'; Text = 'CI result on main: 1 of 1 runs on commit c7d2e8f did not pass.'; Owner = $true
           Change = { param($pr) $pr.mainCiResult.runs[0].conclusion = 'failure' } }
        @{ What = 'CI result did not finish on the head of main'; Want = 'mainGreen:refused'; Text = 'CI result on main: 1 of 1 runs on commit c7d2e8f did not finish.'; Owner = $false
           Change = { param($pr) $pr.mainCiResult.runs[0].status = 'in_progress'; $pr.mainCiResult.runs[0].conclusion = $null } }
        @{ What = 'CI result passed on an older commit of main only'; Want = 'mainGreen:refused'; Text = 'CI result on main: no run of the CI workflow by GitHub Actions is on commit c7d2e8f.'; Owner = $true
           Change = { param($pr) $pr.mainCiResult.runs[0].commit = $script:oldBase } }
        @{ What = 'CI result on main is not readable'; Want = 'mainGreen:notKnown'; Text = 'CI result on main: Not known. The guard could not read the CI result runs on main.'; Owner = $true
           Change = { param($pr) $pr.mainCiResult = $null } }
        @{ What = 'the only passing CI result run on main comes from another GitHub App'; Want = 'mainGreen:refused'; Text = 'CI result on main: no run of the CI workflow by GitHub Actions is on commit c7d2e8f.'; Owner = $true
           Change = { param($pr) $pr.mainCiResult.runs[0].app = 'contoso-checks' } }
        @{ What = 'the run of the CI workflow on main failed, while its CI result check run passed'; Want = 'mainGreen:refused'; Text = 'CI result on main: 1 of 1 workflow runs of the CI workflow on commit c7d2e8f did not pass.'; Owner = $true
           Change = { param($pr) $pr.mainCiResult.workflowRuns[0].conclusion = 'cancelled' } }
        @{ What = 'the only passing CI result run on main is of another workflow'; Want = 'mainGreen:refused'; Text = 'CI result on main: no run of the CI workflow by GitHub Actions is on commit c7d2e8f.'; Owner = $true
           Change = { param($pr) $pr.mainCiResult.runs[0].workflowPath = '.github/workflows/always-pass.yml' } }

        # ---- the version ----
        @{ What = 'the item is for a later version'; Want = 'version:refused'; Text = 'Version: the item is for version 1.2.0, and the factory works on version 1.1.2.'; Owner = $false
           Change = { param($pr) $pr.version.itemVersion = '1.2.0' } }
        # SF-SECURITY-PASS-STALL-1 review: an item for an earlier version
        # never clears (nothing moves the version in work back), so it needs
        # the owner. A version compares by its numbers: 1.10.0 is later than 1.9.0.
        @{ What = 'the item is for an earlier version'; Want = 'version:refused'; Text = 'Version: the item is for version 1.1.0, and the factory works on version 1.1.2.'; Owner = $true
           Change = { param($pr) $pr.version.itemVersion = '1.1.0' } }
        @{ What = 'the item is for a later version by its numbers, not by its text'; Want = 'version:refused'; Text = 'Version: the item is for version 1.10.0, and the factory works on version 1.9.0.'; Owner = $false
           Change = { param($pr) $pr.version.itemVersion = '1.10.0'; $pr.version.versionInWork = '1.9.0'; $pr.settings.versionInWork = '1.9.0' } }
        @{ What = 'the item is for an earlier version by its numbers, not by its text'; Want = 'version:refused'; Text = 'Version: the item is for version 1.9.0, and the factory works on version 1.10.0.'; Owner = $true
           Change = { param($pr) $pr.version.itemVersion = '1.9.0'; $pr.version.versionInWork = '1.10.0'; $pr.settings.versionInWork = '1.10.0' } }
        @{ What = 'the version in work is not readable'; Want = 'version:notKnown'; Text = 'Version: Not known. The guard could not read the item version or the version in work.'; Owner = $true
           Change = { param($pr) $pr.version.versionInWork = $null } }
        @{ What = 'the version is not readable'; Want = 'version:notKnown'; Text = 'Version: Not known. The guard could not read the item version or the version in work.'; Owner = $true
           Change = { param($pr) $pr.version = $null } }
        @{ What = 'the item version is not a version number'; Want = 'version:notKnown'; Text = 'Version: Not known. The guard could not read the item version or the version in work.'; Owner = $true
           Change = { param($pr) $pr.version.itemVersion = '1.1.2 <b>now</b>' } }

        # ---- merging stopped for a release ----
        @{ What = 'merging stopped for a release'; Want = 'releaseStop:refused'; Text = 'Merging stopped for a release. It starts again after the Release press.'; Owner = $false
           Change = { param($pr) $pr.mergingStoppedForRelease = $true } }
        @{ What = 'the release stop is not readable'; Want = 'releaseStop:notKnown'; Text = 'Release stop: Not known. The guard could not read if merging stopped for a release.'; Owner = $true
           Change = { param($pr) $pr.mergingStoppedForRelease = $null } }
    ) {
        $proof = New-SfTestProof
        & $Change $proof
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly $Want
        $decision.reasons[0].text | Should -BeExactly $Text
        # SF-SECURITY-PASS-STALL-1 (design section 5, Which refusals clear by
        # themselves): every refusal the guard makes has its class. Owner is
        # $true when the step table must make the job wait for the owner,
        # with no security reviewer that runs on the head commit. A case with
        # no Owner key fails here, so a new refusal must be classified.
        $Owner | Should -BeOfType [bool] -Because 'each refusal case says if it needs the owner'
        $needs = InModuleScope SoftwareFactory -Parameters @{ rs = @($decision.reasons) } {
            param($rs)
            @($rs | ForEach-Object { Test-SfGuardRefusalNeedsOwner -Reason $_ })
        }
        @($needs).Count | Should -Be @($decision.reasons).Count
        ($needs -contains $true) | Should -Be $Owner
    }
}

Describe 'the guard: the floor of risky paths (SF-RISKY-FLOOR-1)' {
    # Design section 5, Merging. Review finding SR-03: a builder's branch can
    # change the files its reviewer obeys. The floor makes each of them need
    # the security pass, whatever the settings say, and also when the
    # settings list no risky path at all.

    It 'refuses a change to <Path> with no security pass, when the settings list <Lists>' -ForEach @(
        @{ Path = 'CLAUDE.md'; Lists = 'no path'; Empty = $true }
        @{ Path = '.claude/agents/reviewer.md'; Lists = 'no path'; Empty = $true }
        @{ Path = 'src/CLAUDE.md'; Lists = 'no path'; Empty = $true }
        @{ Path = 'AGENTS.md'; Lists = 'no path'; Empty = $true }
        @{ Path = 'CONTRIBUTING.md'; Lists = 'no path'; Empty = $true }
        @{ Path = '.github/copilot-instructions.md'; Lists = 'no path'; Empty = $true }
        @{ Path = '.factory/settings.json'; Lists = 'no path'; Empty = $true }
        @{ Path = 'CLAUDE.md'; Lists = 'other paths'; Empty = $false }
        @{ Path = '.claude/agents/reviewer.md'; Lists = 'other paths'; Empty = $false }
        @{ Path = 'src/CLAUDE.md'; Lists = 'other paths'; Empty = $false }
        @{ Path = 'AGENTS.md'; Lists = 'other paths'; Empty = $false }
    ) {
        $proof = New-SfTestProof
        if ($Empty) { $proof.settings.risk.securityPassPaths = @(); $proof.settings.risk.layer2ScanPaths = @() }
        else { $proof.settings.risk.securityPassPaths = @('src/**/guard/**'); $proof.settings.risk.layer2ScanPaths = @('infra/**') }
        $proof.changedFiles = @(@{ path = 'docs/a.md' }, @{ path = $Path })
        $proof.securityPass = @{ found = $false }
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'securityPass:refused'
        $decision.reasons[0].text | Should -BeExactly 'Security pass: the branch changes a risky path, and no security pass is on record.'
    }

    It 'refuses a change to <Path> with no security pass, when the settings list no path (SF-RISKY-FLOOR-2)' -ForEach @(
        # The rule and settings files of other agent tools. Each floor entry
        # that SF-RISKY-FLOOR-2 added has one case here that only it matches:
        # a root entry (GEMINI.md) matches GEMINI.md/x, and **/GEMINI.md
        # matches src/a/GEMINI.md. The plain root names are here as well.
        @{ Path = 'src/.claude/rules/x.md' }, @{ Path = 'pkg/a/.claude/settings.json' }
        @{ Path = 'CLAUDE.local.md' }, @{ Path = 'CLAUDE.local.md/x' }, @{ Path = 'src/CLAUDE.local.md' }
        @{ Path = 'GEMINI.md' }, @{ Path = 'GEMINI.md/x' }, @{ Path = 'src/a/GEMINI.md' }
        @{ Path = 'AGENTS.override.md' }, @{ Path = 'AGENTS.override.md/x' }, @{ Path = 'src/AGENTS.override.md' }
        @{ Path = 'AGENTS.local.md' }, @{ Path = 'AGENTS.local.md/x' }, @{ Path = 'src/AGENTS.local.md' }
        @{ Path = 'AGENT.md' }, @{ Path = 'AGENT.md/x' }, @{ Path = 'src/AGENT.md' }
        @{ Path = 'REVIEW.md' }, @{ Path = 'REVIEW.md/x' }, @{ Path = 'src/REVIEW.md' }
        @{ Path = '.mcp.json' }, @{ Path = '.cursor/rules/review.mdc' }, @{ Path = '.cursor/mcp.json' }
        @{ Path = '.agents/skills/review/SKILL.md' }, @{ Path = '.codex/config.toml' }, @{ Path = '.windsurfrules' }
        @{ Path = '.windsurf/rules/style.md' }, @{ Path = '.devin/rules/style.md' }
    ) {
        $proof = New-SfTestProof
        $proof.settings.risk.securityPassPaths = @(); $proof.settings.risk.layer2ScanPaths = @()
        $proof.changedFiles = @(@{ path = 'docs/a.md' }, @{ path = $Path })
        $proof.securityPass = @{ found = $false }
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'securityPass:refused'
        $decision.reasons[0].text | Should -BeExactly 'Security pass: the branch changes a risky path, and no security pass is on record.'
    }

    It 'refuses a file renamed out of a floor path, with no security pass' {
        $proof = New-SfTestProof
        $proof.settings.risk.securityPassPaths = @(); $proof.settings.risk.layer2ScanPaths = @()
        $proof.changedFiles = @(@{ path = 'docs/old-rules.md'; previousPath = 'AGENTS.md' })
        $proof.securityPass = @{ found = $false }
        (Get-SfTestReasonKey (Invoke-SfTestGuard $proof)) -join ', ' | Should -BeExactly 'securityPass:refused'
    }

    It 'allows a change to a floor path with a CLEAN security pass on the head, when the settings list no path' {
        $proof = New-SfTestProof
        $proof.settings.risk.securityPassPaths = @(); $proof.settings.risk.layer2ScanPaths = @()
        $proof.changedFiles = @(@{ path = '.claude/agents/reviewer.md' }, @{ path = 'CLAUDE.md' })
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeNullOrEmpty
        $decision.decision | Should -Be 'allow'
    }

    It 'allows a change off the floor with no security pass, when the settings list no path' {
        $proof = New-SfTestProof
        $proof.settings.risk.securityPassPaths = @(); $proof.settings.risk.layer2ScanPaths = @()
        $proof.changedFiles = @(@{ path = 'src/SoftwareFactory/Private/guard/Get-SfGuardDecision.ps1' }, @{ path = 'docs/CLAUDE.md.bak' })
        $proof.securityPass = @{ found = $false }
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeNullOrEmpty
        $decision.decision | Should -Be 'allow'
    }

    It 'a floor path does not need the layer-2 scan: no scan record, and the guard allows' {
        $proof = New-SfTestProof
        $proof.changedFiles = @(@{ path = 'CLAUDE.md' })
        $proof.layer2ScanNeeded = $false
        $proof.layer2Scan = @{ found = $false }
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeNullOrEmpty
        $decision.decision | Should -Be 'allow'
    }
}

Describe 'the guard: unknown is its own answer' {

    It 'says Not known, and never failed, for every proof it cannot read' {
        $proof = New-SfTestProof
        foreach ($key in @('ciResult', 'ciResultJob', 'review', 'securityPass', 'layer2ScanNeeded', 'mergeBaseCommit', 'mainCiResult', 'labels', 'factoryPaused', 'version', 'mergingStoppedForRelease')) {
            $proof[$key] = $null
        }
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly (@(
                'ciResult:notKnown', 'ciResult:notKnown', 'factoryPaused:notKnown', 'layer2Scan:notKnown', 'mainGreen:notKnown', 'mainMergedIn:notKnown',
                'releaseStop:notKnown', 'review:notKnown', 'securityPass:notKnown', 'version:notKnown', 'waitsForOwner:notKnown') -join ', ')
        foreach ($reason in $decision.reasons) {
            $reason.text | Should -BeLike '*Not known.*'
            $reason.text | Should -Not -BeLike '*fail*'
        }
    }

    It 'without the settings, it gives one Not known for the checks that need them, and still checks the rest' {
        $proof = New-SfTestProof
        $proof.settings = $null
        $proof.review.verdict = 'FIX'          # needs the settings: not reported on its own
        $proof.factoryPaused = $true           # needs no settings: still reported
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'factoryPaused:refused, settings:notKnown'
    }

    It 'without the CI workflow, the runs on the head and on main are both Not known, and the CI result job is still checked' {
        $proof = New-SfTestProof
        $proof.ciWorkflowPath = $null
        $proof.ciResultJob.hasAlways = $false
        $decision = Invoke-SfTestGuard $proof
        @($decision.reasons | ForEach-Object { '{0}:{1}:{2}' -f $_.check, $_.outcome, $_.text }) -join ' | ' | Should -BeExactly (@(
                'ciResult:notKnown:CI result: Not known. The guard could not read which workflow on main has the CI result job.'
                'ciResult:refused:CI result: the CI result job on the head commit has no if: always(), so it does not run when a job it needs fails.'
                'mainGreen:notKnown:CI result on main: Not known. The guard could not read which workflow on main has the CI result job.') -join ' | ')
    }

    It 'without the head of main, both main checks are Not known' {
        $proof = New-SfTestProof
        $proof.mainHeadCommit = $null
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'mainGreen:notKnown, mainMergedIn:notKnown'
        ($decision.reasons | Where-Object check -EQ 'mainGreen').text | Should -BeExactly 'CI result on main: Not known. The guard could not read the head commit of main.'
    }

    It 'refuses <What>, checks nothing else, and names no commit' -ForEach @(
        @{ What = 'with no head commit'; Text = 'Head commit: Not known. The guard could not read the head commit, so it checked nothing else.'
           Change = { param($pr) $pr.headCommit = $null } }
        @{ What = 'with a head commit in upper case'; Text = 'Head commit: Not known. The guard could not read the head commit, so it checked nothing else.'
           Change = { param($pr) $pr.headCommit = $script:head.ToUpperInvariant() } }
        @{ What = 'with a short head commit'; Text = 'Head commit: Not known. The guard could not read the head commit, so it checked nothing else.'
           Change = { param($pr) $pr.headCommit = '3f6c1a9' } }
        @{ What = 'with merge proof version 1, which has no GitHub App on its CI result runs'; Text = 'Merge proof: Not known. The guard knows only merge proof version 2.'
           Change = { param($pr) $pr.schemaVersion = 1 } }
        @{ What = 'with no merge proof version'; Text = 'Merge proof: Not known. The guard knows only merge proof version 2.'
           Change = { param($pr) $pr.Remove('schemaVersion') } }
        @{ What = 'with the merge proof version as text'; Text = 'Merge proof: Not known. The guard knows only merge proof version 2.'
           Change = { param($pr) $pr.schemaVersion = '2' } }
    ) {
        $proof = New-SfTestProof
        $proof.factoryPaused = $true   # a refusal that must NOT be reported: nothing else is checked
        & $Change $proof
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeNullOrEmpty
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'proof:notKnown'
        $decision.reasons[0].text | Should -BeExactly $Text
    }

    It 'refuses a proof that is not a JSON object: <What>' -ForEach @(
        @{ What = 'not JSON'; Json = '{"schemaVersion": 1, "headCommit": ' }
        @{ What = 'an empty text'; Json = '' }
        @{ What = 'JSON null'; Json = 'null' }
        @{ What = 'a JSON list'; Json = '[{"schemaVersion": 1}]' }
        @{ What = 'a JSON number'; Json = '1' }
    ) {
        $decision = Invoke-SfTestGuard $Json
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeNullOrEmpty
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'proof:notKnown'
        $decision.reasons[0].text | Should -BeExactly 'Merge proof: Not known. The guard could not read the merge proof.'
    }

    It 'refuses a field it does not know (<What>), and still checks the rest' -ForEach @(
        @{ What = 'override'; Key = 'override' }
        @{ What = 'trusted sources from the proof writer'; Key = 'trustedSources' }
        @{ What = 'a known name in another case'; Key = 'HeadCommit' }
    ) {
        $proof = New-SfTestProof
        $proof[$Key] = $true
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'proof:notKnown'
        $decision.reasons[0].text | Should -BeExactly 'Merge proof: Not known. The proof has a field that the guard does not know.'
    }

    It 'gives every Not known reason the outcome notKnown, and every other reason refused' {
        # The sample refuse proof has both kinds.
        $decision = Invoke-SfTestGuard ([System.IO.File]::ReadAllText((Join-Path $script:samplesDir 'merge-proof.refuse.json')))
        foreach ($reason in $decision.reasons) {
            if ($reason.text -like '*Not known.*') { $reason.outcome | Should -Be 'notKnown' -Because $reason.text }
            else { $reason.outcome | Should -Be 'refused' -Because $reason.text }
        }
        @($decision.reasons | Where-Object outcome -EQ 'notKnown').Count | Should -BeGreaterThan 0
        @($decision.reasons | Where-Object outcome -EQ 'refused').Count | Should -BeGreaterThan 0
    }
}

Describe 'the guard: every reason, not only the first' {

    It 'gives every refusal of the sample refuse proof' {
        $decision = Invoke-SfTestGuard ([System.IO.File]::ReadAllText((Join-Path $script:samplesDir 'merge-proof.refuse.json')))
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        $decision.pullRequest | Should -Be 43
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly (@(
                'ciResult:refused', 'ciResult:refused', 'layer2Scan:notKnown', 'mainGreen:notKnown', 'mainMergedIn:refused', 'review:refused',
                'securityPass:notKnown', 'waitsForOwner:refused') -join ', ')
    }

    It 'no field opens the guard: a refused proof with extra fields that say yes still refuses' {
        $proof = New-SfTestProof
        $proof.review.verdict = 'FIX'
        $proof['override'] = $true
        $proof['confidence'] = 1
        $proof['decision'] = 'allow'
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        (Get-SfTestReasonKey $decision) | Should -Contain 'review:refused'
    }

    It 'copies the pull request number only when it can read it' {
        $proof = New-SfTestProof
        $proof.pullRequest = 0
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        $decision.pullRequest | Should -BeNullOrEmpty
    }

    It 'refuses a proof with one field name two times in one object (<What>), and checks nothing else' -ForEach @(
        @{ What = 'the head commit at the top'; Find = '"headCommit": "3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c",'; Add = ' "headCommit": "9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a",' }
        @{ What = 'the commit inside the review'; Find = '"verdict": "SHIP", "commit": "3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c",'; Add = ' "commit": "9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a",' }
        @{ What = 'the conclusion inside a CI result run, in a list'; Find = '"status": "completed", "conclusion": "success"'; Add = ', "conclusion": "failure"' }
    ) {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:samplesDir 'merge-proof.json'))
        $text.Contains($Find) | Should -BeTrue -Because 'the planted duplicate must apply'
        $decision = Invoke-SfTestGuard ($text.Replace($Find, $Find + $Add))
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeNullOrEmpty
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'proof:notKnown'
        $decision.reasons[0].text | Should -BeExactly 'Merge proof: Not known. One field name is two times in one object of the proof.'
    }
}

Describe 'the guard: it never throws' {

    It 'refuses, and does not throw, on <What>' -ForEach @(
        @{ What = 'a run that is a number'; Change = { param($pr) $pr.ciResult.runs = @(7) } }
        @{ What = 'labels that are a number'; Change = { param($pr) $pr.labels = 5 } }
        @{ What = 'labels that are one text, not a list'; Change = { param($pr) $pr.labels = 'factory:ci' } }
        @{ What = 'a review that is a list'; Change = { param($pr) $pr.review = @('SHIP') } }
        @{ What = 'changed files with a number in them'; Change = { param($pr) $pr.changedFiles = @(@{ path = 'a.ps1' }, 3) } }
        @{ What = 'an old path that is a number'; Change = { param($pr) $pr.changedFiles = @(@{ path = 'a.ps1'; previousPath = 3 }) } }
        @{ What = 'a changed file with an empty path'; Change = { param($pr) $pr.changedFiles = @(@{ path = '' }) } }
        @{ What = 'a source GitHub App that is a number'; Change = { param($pr) $pr.review.source.performedViaGitHubApp = 7 } }
        @{ What = 'a version that is text'; Change = { param($pr) $pr.version = '1.1.2' } }
        @{ What = 'a found field that is text'; Change = { param($pr) $pr.securityPass = @{ found = 'yes'; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'securityReviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' } } } }
        @{ What = 'labels with a number in them'; Change = { param($pr) $pr.labels = @('factory:ci', 7) } }
        @{ What = 'a CI result run with no status'; Change = { param($pr) $pr.ciResult.runs[0].Remove('status') } }
        @{ What = 'a CI result conclusion that is a number'; Change = { param($pr) $pr.ciResult.runs[0].conclusion = 5 } }
        @{ What = 'a hasVersion that is a number'; Change = { param($pr) $pr.version = @{ hasVersion = 0 } } }
        @{ What = 'settings that are a list'; Change = { param($pr) $pr.settings = @(1, 2) } }
        @{ What = 'a CI result GitHub App that is a number'; Change = { param($pr) $pr.ciResult.runs[0].app = 7 } }
        @{ What = 'a CI result workflow file that is a list'; Change = { param($pr) $pr.ciResult.runs[0].workflowPath = @('ci.yml') } }
        @{ What = 'a CI workflow path that is a number'; Change = { param($pr) $pr.ciWorkflowPath = 3 } }
        @{ What = 'jobs not needed that are one text, not a list'; Change = { param($pr) $pr.ciResultJob.missingNeeds = 'lint' } }
        @{ What = 'jobs not needed with a number in them'; Change = { param($pr) $pr.ciResultJob.missingNeeds = @('lint', 4) } }
        @{ What = 'a CI result job that is a list'; Change = { param($pr) $pr.ciResultJob = @($true) } }
    ) {
        $proof = New-SfTestProof
        & $Change $proof
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        @($decision.reasons | Where-Object outcome -EQ 'notKnown').Count | Should -BeGreaterThan 0
        # The type checks answer these cases themselves; the catch-all is
        # only for an error nothing foresaw.
        @($decision.reasons | Where-Object text -Like '*stopped on an error*').Count | Should -Be 0
    }

    It 'refuses as Not known when a check throws an error nothing foresaw, and keeps the head commit' {
        Mock -ModuleName SoftwareFactory Get-SfVersionFinding { throw 'an error nobody foresaw' }
        $decision = Invoke-SfTestGuard (New-SfTestProof)
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'proof:notKnown'
        $decision.reasons[0].text | Should -BeExactly 'Merge proof: Not known. The guard stopped on an error.'
    }

    It 'never allows a decision with no reason and no head commit' {
        $doc = InModuleScope SoftwareFactory {
            New-SfGuardDecisionDocument -HeadCommit $null -PullRequest $null -Reasons ([System.Collections.Generic.List[object]]::new())
        }
        $doc.decision | Should -Be 'refuse'
        @($doc.reasons).Count | Should -Be 1
        $doc.reasons[0].outcome | Should -Be 'notKnown'
    }
}

Describe 'the guard: the contract' {

    It 'every merge proof sample matches its schema, and the guard answers it with the guard decision sample of the same name' {
        $proofSamples = @(Get-ChildItem -LiteralPath $script:samplesDir -File | Where-Object { $_.Name -eq 'merge-proof.json' -or $_.Name -like 'merge-proof.*.json' })
        $proofSamples.Count | Should -BeGreaterOrEqual 2
        foreach ($sample in $proofSamples) {
            $json = [System.IO.File]::ReadAllText($sample.FullName)
            Test-Json -Json $json -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeTrue -Because $sample.Name
            $wantFile = Join-Path $script:samplesDir ($sample.Name -replace '^merge-proof', 'guard-decision')
            Test-Path -LiteralPath $wantFile | Should -BeTrue -Because "$($sample.Name) needs its guard decision sample"
            $want = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($wantFile)) -AsHashtable
            $got = Invoke-SfTestGuard $json
            (ConvertTo-Json $got -Depth 20 -Compress) | Should -BeExactly (ConvertTo-Json $want -Depth 20 -Compress) -Because $sample.Name
        }
    }

    It 'the guard decision schema refuses <What>' -ForEach @(
        @{ What = 'an allow with a reason'; Json = '{"schemaVersion":1,"decision":"allow","headCommit":"3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c","pullRequest":1,"reasons":[{"check":"review","outcome":"refused","text":"x"}]}' }
        @{ What = 'an allow with no commit'; Json = '{"schemaVersion":1,"decision":"allow","headCommit":null,"pullRequest":1,"reasons":[]}' }
        @{ What = 'a refuse with no reason'; Json = '{"schemaVersion":1,"decision":"refuse","headCommit":null,"pullRequest":null,"reasons":[]}' }
        @{ What = 'an outcome of failed'; Json = '{"schemaVersion":1,"decision":"refuse","headCommit":null,"pullRequest":null,"reasons":[{"check":"review","outcome":"failed","text":"x"}]}' }
    ) {
        Test-Json -Json $Json -Schema $script:decisionSchema -ErrorAction SilentlyContinue | Should -BeFalse
    }

    It 'the merge proof schema refuses a short commit and a missing field' {
        $proof = New-SfTestProof
        $proof.headCommit = '3f6c1a9'
        Test-Json -Json (ConvertTo-Json $proof -Depth 20) -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeFalse
        $proof = New-SfTestProof
        $proof.Remove('mainCiResult')
        Test-Json -Json (ConvertTo-Json $proof -Depth 20) -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeFalse
        # Version 2 (SF-MERGE-PROOF-1): each CI result run says its GitHub App and workflow file.
        foreach ($field in 'app', 'workflowPath') {
            $proof = New-SfTestProof
            $proof.ciResult.runs[0].Remove($field)
            Test-Json -Json (ConvertTo-Json $proof -Depth 20) -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeFalse -Because "a run with no $field"
        }
        $proof = New-SfTestProof
        $proof.ciResultJob.missingNeeds = @('lint <b>now</b>')
        Test-Json -Json (ConvertTo-Json $proof -Depth 20) -Schema $script:proofSchema -ErrorAction SilentlyContinue | Should -BeFalse
    }
}

# SF-VERDICT-SOURCE-1 (design section 5, One identity for each role): when
# the factory merges by itself, a verdict counts only from an identity that no
# other role can use. A builder posts as an owner's login (on a PC with gh,
# in a cloud scheduled task through the GitHub App claude) and can push a
# workflow that posts as github-actions[bot]; the coordinator posts as its own
# sources. While the owner presses merge, the guard accepts these as before.
Describe 'the guard: a verdict from another role''s identity (SF-VERDICT-SOURCE-1)' {

    BeforeAll {
        function New-SfSeparateProof {
            <#
                The passing sample, with the factory merging by itself and a
                reviewer, a security reviewer and a layer-2 scan record each
                on its own GitHub App, which no builder and no coordinator
                uses. The guard allows it; each case changes one thing.
            #>
            $pr = New-SfTestProof
            $pr.settings.factoryMergesByItself = $true
            $pr.settings.trustedSources = @(
                @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
                @{ kind = 'reviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
                @{ kind = 'securityReviewer'; login = 'contoso-security[bot]'; performedViaGitHubApp = 'contoso-security' }
                @{ kind = 'layer2ScanRecord'; login = 'contoso-scan[bot]'; performedViaGitHubApp = 'contoso-scan' }
            )
            $pr.review.source = @{ kind = 'reviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
            $pr.securityPass.source = @{ kind = 'securityReviewer'; login = 'contoso-security[bot]'; performedViaGitHubApp = 'contoso-security' }
            $pr
        }

        function Set-SfTestTrusted {
            <# Adds a trusted source to the proof's settings, and makes the record of that kind come from it. #>
            param($Proof, [string]$Kind, [string]$Login, [AllowNull()][object]$App, [string]$Record)
            $Proof.settings.trustedSources = @($Proof.settings.trustedSources) + @(@{ kind = $Kind; login = $Login; performedViaGitHubApp = $App })
            $Proof[$Record].source = @{ kind = $Kind; login = $Login; performedViaGitHubApp = $App }
        }
    }

    It 'allows a verdict of each kind from its own GitHub App when the factory merges by itself' {
        $decision = Invoke-SfTestGuard (New-SfSeparateProof)
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeNullOrEmpty
        $decision.decision | Should -Be 'allow'
    }

    It 'allows a layer-2 scan record from its own GitHub App when the job needs one' {
        $proof = New-SfSeparateProof
        $proof.layer2ScanNeeded = $true
        $proof.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'layer2ScanRecord'; login = 'contoso-scan[bot]'; performedViaGitHubApp = 'contoso-scan' } }
        (Get-SfTestReasonKey (Invoke-SfTestGuard $proof)) -join ', ' | Should -BeNullOrEmpty
    }

    It 'allows the reviewer and the security reviewer on one GitHub App: neither pushes nor merges' {
        $proof = New-SfSeparateProof
        $proof.settings.trustedSources = @(@($proof.settings.trustedSources | Where-Object { $_.kind -ne 'securityReviewer' }) + @(@{ kind = 'securityReviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }))
        $proof.securityPass.source = @{ kind = 'securityReviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
        (Get-SfTestReasonKey (Invoke-SfTestGuard $proof)) -join ', ' | Should -BeNullOrEmpty
    }

    It 'allows the passing sample, whose verdicts come from the owner''s login, while the owner presses merge' {
        # The rule changes nothing while factoryMergesByItself is false: the
        # owner's press is the check (design section 5).
        $proof = New-SfTestProof
        $proof.settings.factoryMergesByItself | Should -BeFalse
        (Get-SfTestReasonKey (Invoke-SfTestGuard $proof)) -join ', ' | Should -BeNullOrEmpty
    }

    It 'refuses the passing sample when the factory merges by itself: the reviewer and the security reviewer post as the owner' {
        $proof = New-SfTestProof
        $proof.settings.factoryMergesByItself = $true
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'review:refused, securityPass:refused'
        @($decision.reasons | ForEach-Object { $_.text } | Sort-Object) | Should -BeExactly @(
            'Review: the verdict comes from an account that a builder or the coordinator can also use.'
            'Security pass: the result comes from an account that a builder or the coordinator can also use.')
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'a SHIP from an owner''s login through the GitHub App claude (a builder in a cloud scheduled task)'
           Want = 'review:refused'; Text = 'Review: the verdict comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) Set-SfTestTrusted $pr reviewer 'contoso-owner' 'claude' review } }
        @{ What = 'a SHIP from an owner''s login with no GitHub App (a PC builder with gh)'
           Want = 'review:refused'; Text = 'Review: the verdict comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) Set-SfTestTrusted $pr reviewer 'contoso-owner' $null review } }
        @{ What = 'a SHIP from the second owner of the settings'
           Want = 'review:refused'; Text = 'Review: the verdict comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) $pr.settings.owners = @('contoso-owner', 'contoso-second'); Set-SfTestTrusted $pr reviewer 'contoso-second' 'contoso-review' review } }
        @{ What = 'a SHIP from an owner''s login written in another case'
           Want = 'review:refused'; Text = 'Review: the verdict comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) Set-SfTestTrusted $pr reviewer 'Contoso-Owner' 'contoso-review' review } }
        @{ What = 'a SHIP from github-actions[bot]: a builder can push a workflow that posts as it'
           Want = 'review:refused'; Text = 'Review: the verdict comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) Set-SfTestTrusted $pr reviewer 'github-actions[bot]' 'github-actions' review } }
        @{ What = 'a SHIP from the login of a coordinator source that is not an owner'
           Want = 'review:refused'; Text = 'Review: the verdict comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) $pr.settings.trustedSources = @($pr.settings.trustedSources) + @(@{ kind = 'coordinator'; login = 'contoso-coordinator[bot]'; performedViaGitHubApp = 'contoso-coordinator' }); Set-SfTestTrusted $pr reviewer 'contoso-coordinator[bot]' 'contoso-coordinator' review } }
        @{ What = 'a SHIP from the coordinator''s login through another GitHub App'
           Want = 'review:refused'; Text = 'Review: the verdict comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) $pr.settings.trustedSources = @($pr.settings.trustedSources) + @(@{ kind = 'coordinator'; login = 'contoso-coordinator[bot]'; performedViaGitHubApp = 'contoso-coordinator' }); Set-SfTestTrusted $pr reviewer 'contoso-coordinator[bot]' 'contoso-review' review } }
        @{ What = 'a CLEAN security pass from an owner''s login'
           Want = 'securityPass:refused'; Text = 'Security pass: the result comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) Set-SfTestTrusted $pr securityReviewer 'contoso-owner' 'claude' securityPass } }
        @{ What = 'a CLEAN security pass from github-actions[bot]'
           Want = 'securityPass:refused'; Text = 'Security pass: the result comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) Set-SfTestTrusted $pr securityReviewer 'github-actions[bot]' 'github-actions' securityPass } }
        @{ What = 'a CLEAN layer-2 scan record from an owner''s login with no GitHub App (the source the bootstrap writes)'
           Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the record comes from an account that a builder or the coordinator can also use.'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{} }; Set-SfTestTrusted $pr layer2ScanRecord 'contoso-owner' $null layer2Scan } }
    ) {
        $proof = New-SfSeparateProof
        & $Change $proof
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly $Want
        @($decision.reasons | ForEach-Object { $_.text }) | Should -BeExactly @($Text)
    }

    It 'gives the same proof an allow while the owner presses merge: the rule follows factoryMergesByItself alone' {
        $proof = New-SfSeparateProof
        Set-SfTestTrusted $proof reviewer 'contoso-owner' 'claude' review
        Set-SfTestTrusted $proof securityReviewer 'github-actions[bot]' 'github-actions' securityPass
        $proof.settings.factoryMergesByItself = $false
        (Get-SfTestReasonKey (Invoke-SfTestGuard $proof)) -join ', ' | Should -BeNullOrEmpty
    }

    It 'checks the trust first: a record from a login the settings do not trust says so, not that it is shared' {
        $proof = New-SfSeparateProof
        $proof.review.source = @{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        $decision = Invoke-SfTestGuard $proof
        @($decision.reasons | ForEach-Object { $_.text }) | Should -BeExactly @('Review: the verdict is not from a trusted reviewer.')
    }

    It 'the logins of the other roles are each owner, github-actions[bot] and each coordinator login, once each' {
        $logins = InModuleScope SoftwareFactory -Parameters @{ root = $script:repoRoot } {
            param($root)
            $s = Read-SfTargetSettings -Json ([System.IO.File]::ReadAllText((Join-Path $root 'schemas/samples/target-settings.json')))
            @(Get-SfOtherRoleLogin -Settings $s)
        }
        @($logins | Sort-Object) | Should -BeExactly @('contoso-owner', 'github-actions[bot]')
    }
}
