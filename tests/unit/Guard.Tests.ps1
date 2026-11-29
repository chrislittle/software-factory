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
           Change = { param($pr) $pr.ciResult.runs += @{ commit = $script:older; status = 'completed'; conclusion = 'failure' } } }
        @{ What = 'one CI result run is on the head'
           Change = { param($pr) $pr.ciResult.runs = @($pr.ciResult.runs[0]) } }
        @{ What = 'no changed file is on a risky path, and no security pass exists'
           Change = { param($pr) $pr.changedFiles = @('tests/unit/Guard.Tests.ps1', 'docs/backlog/x.md'); $pr.securityPass = @{ found = $false } } }
        @{ What = 'no changed file is on a risky path, and the security pass is not readable'
           Change = { param($pr) $pr.changedFiles = @('tests/unit/Guard.Tests.ps1'); $pr.securityPass = $null } }
        @{ What = 'the pull request changes no file'
           Change = { param($pr) $pr.changedFiles = @(); $pr.securityPass = $null } }
        @{ What = 'no layer-2 scan is necessary, and the scan record is not readable'
           Change = { param($pr) $pr.layer2ScanNeeded = $false; $pr.layer2Scan = $null } }
        @{ What = 'a layer-2 scan is necessary, and a CLEAN record is on the head'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'layer2-scan'; account = 'contoso-owner' } } } }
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
        @{ What = 'one of two CI result runs on the head failed'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not pass.'
           Change = { param($pr) $pr.ciResult.runs[1].conclusion = 'failure' } }
        @{ What = 'one of two CI result runs on the head did not finish'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not finish.'
           Change = { param($pr) $pr.ciResult.runs[0].status = 'in_progress'; $pr.ciResult.runs[0].conclusion = $null } }
        @{ What = 'a CI result run says success before it is completed'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not finish.'
           Change = { param($pr) $pr.ciResult.runs[1].status = 'queued' } }
        @{ What = 'a CI result conclusion is not exactly success'; Want = 'ciResult:refused'; Text = 'CI result: 1 of 2 runs on commit 3f6c1a9 did not pass.'
           Change = { param($pr) $pr.ciResult.runs[1].conclusion = 'Success' } }
        @{ What = 'no CI result run exists'; Want = 'ciResult:refused'; Text = 'CI result: no run is on commit 3f6c1a9.'
           Change = { param($pr) $pr.ciResult.runs = @() } }
        @{ What = 'CI result passed on an older commit only'; Want = 'ciResult:refused'; Text = 'CI result: no run is on commit 3f6c1a9.'
           Change = { param($pr) foreach ($run in $pr.ciResult.runs) { $run.commit = $script:older } } }
        @{ What = 'the CI result runs are not readable'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'
           Change = { param($pr) $pr.ciResult = $null } }
        @{ What = 'the CI result field is missing'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'
           Change = { param($pr) $pr.Remove('ciResult') } }
        @{ What = 'a CI result run has no readable commit'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'
           Change = { param($pr) $pr.ciResult.runs[0].commit = 'not-a-commit' } }
        @{ What = 'the CI result runs are not a list'; Want = 'ciResult:notKnown'; Text = 'CI result: Not known. The guard could not read the CI result runs.'
           Change = { param($pr) $pr.ciResult.runs = 'success' } }

        # ---- the review ----
        @{ What = 'the review verdict is not SHIP'; Want = 'review:refused'; Text = 'Review: the verdict is not SHIP.'
           Change = { param($pr) $pr.review.verdict = 'FIX' } }
        @{ What = 'the review verdict is ship in lower case'; Want = 'review:refused'; Text = 'Review: the verdict is not SHIP.'
           Change = { param($pr) $pr.review.verdict = 'ship' } }
        @{ What = 'the review said SHIP on an older commit'; Want = 'review:refused'; Text = 'Review: the SHIP verdict is for commit 9a1e5c7, not for the head commit 3f6c1a9.'
           Change = { param($pr) $pr.review.commit = $script:older } }
        @{ What = 'no review verdict exists'; Want = 'review:refused'; Text = 'Review: no review verdict is on record.'
           Change = { param($pr) $pr.review = @{ found = $false } } }
        @{ What = 'the review is not readable'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'
           Change = { param($pr) $pr.review = $null } }
        @{ What = 'the review record has no commit'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'
           Change = { param($pr) $pr.review.Remove('commit') } }

        # ---- who wrote the verdict ----
        @{ What = 'a SHIP comes from an account that is not trusted'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'
           Change = { param($pr) $pr.review.source.account = 'contoso-somebody' } }
        @{ What = 'a SHIP comes from the owner, who is trusted only for the layer-2 scan'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'
           Change = { param($pr) $pr.review.source = @{ kind = 'reviewer'; account = 'contoso-owner' } } }
        @{ What = 'a SHIP comes from the trusted account as a security reviewer'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'
           Change = { param($pr) $pr.review.source.kind = 'security-reviewer' } }
        @{ What = 'the review account differs in case only'; Want = 'review:refused'; Text = 'Review: the verdict is not from a trusted reviewer.'
           Change = { param($pr) $pr.review.source.account = 'Contoso-Factory-Reviewer' } }
        @{ What = 'the review record has no source'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'
           Change = { param($pr) $pr.review.Remove('source') } }
        @{ What = 'the review source has no account'; Want = 'review:notKnown'; Text = 'Review: Not known. The guard could not read the review verdict.'
           Change = { param($pr) $pr.review.source.Remove('account') } }
        @{ What = 'a CLEAN security pass comes from an account that is not trusted'; Want = 'securityPass:refused'; Text = 'Security pass: the result is not from a trusted security reviewer.'
           Change = { param($pr) $pr.securityPass.source.account = 'contoso-somebody' } }
        @{ What = 'a CLEAN layer-2 scan record comes from a reviewer'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the record is not from a trusted layer-2 scan.'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'reviewer'; account = 'contoso-factory-reviewer' } } } }

        # ---- the security pass on a risky path ----
        @{ What = 'a risky path changed and no security pass exists'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'
           Change = { param($pr) $pr.securityPass = @{ found = $false } } }
        @{ What = 'the security pass is CLEAN on an older commit'; Want = 'securityPass:refused'; Text = 'Security pass: the CLEAN result is for commit 9a1e5c7, not for the head commit 3f6c1a9.'
           Change = { param($pr) $pr.securityPass.commit = $script:older } }
        @{ What = 'the security pass found something to fix'; Want = 'securityPass:refused'; Text = 'Security pass: the result is not CLEAN.'
           Change = { param($pr) $pr.securityPass.verdict = '1 to fix' } }
        @{ What = 'the risky path pattern differs from the file in case only'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'
           Change = { param($pr) $pr.riskyPaths = @('.GitHub/*'); $pr.changedFiles = @('.github/workflows/ci.yml'); $pr.securityPass = @{ found = $false } } }
        @{ What = 'the last of several changed files is the risky one'; Want = 'securityPass:refused'; Text = 'Security pass: the branch changes a risky path, and no security pass is on record.'
           Change = { param($pr) $pr.changedFiles = @('docs/a.md', 'tests/unit/b.Tests.ps1', 'src/SoftwareFactory/Private/external/Invoke-SfGh.ps1'); $pr.securityPass = @{ found = $false } } }
        @{ What = 'a risky path changed and the security pass is not readable'; Want = 'securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the security pass.'
           Change = { param($pr) $pr.securityPass = $null } }
        @{ What = 'the risky paths are not readable'; Want = 'securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the risky paths or the changed files.'
           Change = { param($pr) $pr.riskyPaths = $null } }
        @{ What = 'the changed files are not readable'; Want = 'securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the risky paths or the changed files.'
           Change = { param($pr) $pr.changedFiles = $null } }
        @{ What = 'a risky path pattern is not a valid wildcard'; Want = 'securityPass:notKnown'; Text = 'Security pass: Not known. The guard could not read the risky paths or the changed files.'
           Change = { param($pr) $pr.riskyPaths = @('src/[guard'); $pr.securityPass = @{ found = $false } } }

        # ---- the layer-2 scan record ----
        @{ What = 'a layer-2 scan is necessary and no scan record exists'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the job needs a layer-2 scan, and no scan record is on record.'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $false } } }
        @{ What = 'the layer-2 scan record is for an older commit'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the CLEAN result is for commit 9a1e5c7, not for the head commit 3f6c1a9.'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = 'CLEAN'; commit = $script:older; source = @{ kind = 'layer2-scan'; account = 'contoso-owner' } } } }
        @{ What = 'the layer-2 scan found something to fix'; Want = 'layer2Scan:refused'; Text = 'Layer-2 scan: the result is not CLEAN.'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = @{ found = $true; verdict = '2 to fix'; commit = $script:head; source = @{ kind = 'layer2-scan'; account = 'contoso-owner' } } } }
        @{ What = 'a layer-2 scan is necessary and the record is not readable'; Want = 'layer2Scan:notKnown'; Text = 'Layer-2 scan: Not known. The guard could not read the layer-2 scan record.'
           Change = { param($pr) $pr.layer2ScanNeeded = $true; $pr.layer2Scan = $null } }
        @{ What = 'it is not known if a layer-2 scan is necessary'; Want = 'layer2Scan:notKnown'; Text = 'Layer-2 scan: Not known. The guard could not read if the job needs a layer-2 scan.'
           Change = { param($pr) $pr.layer2ScanNeeded = $null } }

        # ---- main merged into the branch ----
        @{ What = 'main is not merged into the branch'; Want = 'mainMergedIn:refused'; Text = 'Main merged in: the branch does not contain commit c7d2e8f, the head commit of main.'
           Change = { param($pr) $pr.mergeBaseCommit = $script:oldBase } }
        @{ What = 'the merge base is not readable'; Want = 'mainMergedIn:notKnown'; Text = 'Main merged in: Not known. The guard could not read the head commit of main or the merge base.'
           Change = { param($pr) $pr.mergeBaseCommit = $null } }

        # ---- waits for the owner ----
        @{ What = 'the job waits for the owner'; Want = 'waitsForOwner:refused'; Text = 'The job waits for the owner.'
           Change = { param($pr) $pr.labels += 'factory:needs-owner' } }
        @{ What = 'the Waits for the owner label differs in case only'; Want = 'waitsForOwner:refused'; Text = 'The job waits for the owner.'
           Change = { param($pr) $pr.labels = @('Factory:Needs-Owner') } }
        @{ What = 'the labels are not readable'; Want = 'waitsForOwner:notKnown'; Text = 'Waits for the owner: Not known. The guard could not read the labels of the job ticket.'
           Change = { param($pr) $pr.labels = $null } }

        # ---- the factory is paused ----
        @{ What = 'the factory is paused'; Want = 'factoryPaused:refused'; Text = 'The factory is paused.'
           Change = { param($pr) $pr.factoryPaused = $true } }
        @{ What = 'the pause is not readable'; Want = 'factoryPaused:notKnown'; Text = 'Factory pause: Not known. The guard could not read if the factory is paused.'
           Change = { param($pr) $pr.factoryPaused = $null } }
        @{ What = 'the pause is the text false, not a boolean'; Want = 'factoryPaused:notKnown'; Text = 'Factory pause: Not known. The guard could not read if the factory is paused.'
           Change = { param($pr) $pr.factoryPaused = 'false' } }

        # ---- main itself is green ----
        @{ What = 'CI result failed on the head of main'; Want = 'mainGreen:refused'; Text = 'CI result on main: 1 of 1 runs on commit c7d2e8f did not pass.'
           Change = { param($pr) $pr.mainCiResult.runs[0].conclusion = 'failure' } }
        @{ What = 'CI result did not finish on the head of main'; Want = 'mainGreen:refused'; Text = 'CI result on main: 1 of 1 runs on commit c7d2e8f did not finish.'
           Change = { param($pr) $pr.mainCiResult.runs[0].status = 'in_progress'; $pr.mainCiResult.runs[0].conclusion = $null } }
        @{ What = 'CI result passed on an older commit of main only'; Want = 'mainGreen:refused'; Text = 'CI result on main: no run is on commit c7d2e8f.'
           Change = { param($pr) $pr.mainCiResult.runs[0].commit = $script:oldBase } }
        @{ What = 'CI result on main is not readable'; Want = 'mainGreen:notKnown'; Text = 'CI result on main: Not known. The guard could not read the CI result runs on main.'
           Change = { param($pr) $pr.mainCiResult = $null } }

        # ---- the version ----
        @{ What = 'the item is for a later version'; Want = 'version:refused'; Text = 'Version: the item is for version 1.2.0, and the factory works on version 1.1.2.'
           Change = { param($pr) $pr.version.itemVersion = '1.2.0' } }
        @{ What = 'the version in work is not readable'; Want = 'version:notKnown'; Text = 'Version: Not known. The guard could not read the item version or the version in work.'
           Change = { param($pr) $pr.version.versionInWork = $null } }
        @{ What = 'the version is not readable'; Want = 'version:notKnown'; Text = 'Version: Not known. The guard could not read the item version or the version in work.'
           Change = { param($pr) $pr.version = $null } }
        @{ What = 'the item version is not a version number'; Want = 'version:notKnown'; Text = 'Version: Not known. The guard could not read the item version or the version in work.'
           Change = { param($pr) $pr.version.itemVersion = '1.1.2 <b>now</b>' } }

        # ---- merging stopped for a release ----
        @{ What = 'merging stopped for a release'; Want = 'releaseStop:refused'; Text = 'Merging stopped for a release. It starts again after the Release press.'
           Change = { param($pr) $pr.mergingStoppedForRelease = $true } }
        @{ What = 'the release stop is not readable'; Want = 'releaseStop:notKnown'; Text = 'Release stop: Not known. The guard could not read if merging stopped for a release.'
           Change = { param($pr) $pr.mergingStoppedForRelease = $null } }
    ) {
        $proof = New-SfTestProof
        & $Change $proof
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly $Want
        $decision.reasons[0].text | Should -BeExactly $Text
    }
}

Describe 'the guard: unknown is its own answer' {

    It 'says Not known, and never failed, for every proof it cannot read' {
        $proof = New-SfTestProof
        foreach ($key in @('ciResult', 'review', 'securityPass', 'layer2ScanNeeded', 'mergeBaseCommit', 'mainCiResult', 'labels', 'factoryPaused', 'version', 'mergingStoppedForRelease')) {
            $proof[$key] = $null
        }
        $decision = Invoke-SfTestGuard $proof
        $decision.decision | Should -Be 'refuse'
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly (@(
                'ciResult:notKnown', 'factoryPaused:notKnown', 'layer2Scan:notKnown', 'mainGreen:notKnown', 'mainMergedIn:notKnown',
                'releaseStop:notKnown', 'review:notKnown', 'securityPass:notKnown', 'version:notKnown', 'waitsForOwner:notKnown') -join ', ')
        foreach ($reason in $decision.reasons) {
            $reason.text | Should -BeLike '*Not known.*'
            $reason.text | Should -Not -BeLike '*fail*'
        }
    }

    It 'without the trusted sources, every record it must check is Not known' {
        $proof = New-SfTestProof
        $proof.trustedSources = $null
        $decision = Invoke-SfTestGuard $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'review:notKnown, securityPass:notKnown'
        ($decision.reasons | Where-Object check -EQ 'review').text | Should -BeExactly 'Review: Not known. The guard could not read the trusted sources.'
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
        @{ What = 'with merge proof version 2'; Text = 'Merge proof: Not known. The guard knows only merge proof version 1.'
           Change = { param($pr) $pr.schemaVersion = 2 } }
        @{ What = 'with no merge proof version'; Text = 'Merge proof: Not known. The guard knows only merge proof version 1.'
           Change = { param($pr) $pr.Remove('schemaVersion') } }
        @{ What = 'with the merge proof version as text'; Text = 'Merge proof: Not known. The guard knows only merge proof version 1.'
           Change = { param($pr) $pr.schemaVersion = '1' } }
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

    It 'refuses a field it does not know, and still checks the rest' {
        $proof = New-SfTestProof
        $proof['override'] = $true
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
                'ciResult:refused', 'mainGreen:notKnown', 'mainMergedIn:refused', 'review:refused',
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

    It 'copies the pull request number only when it is a whole number above 0' {
        $proof = New-SfTestProof
        $proof.pullRequest = 'forty-two'
        (Invoke-SfTestGuard $proof).pullRequest | Should -BeNullOrEmpty
        $proof.pullRequest = 0
        (Invoke-SfTestGuard $proof).pullRequest | Should -BeNullOrEmpty
    }
}

Describe 'the guard: it never throws' {

    It 'refuses, and does not throw, on <What>' -ForEach @(
        @{ What = 'a run that is a number'; Change = { param($pr) $pr.ciResult.runs = @(7) } }
        @{ What = 'labels that are a number'; Change = { param($pr) $pr.labels = 5 } }
        @{ What = 'labels that are one text, not a list'; Change = { param($pr) $pr.labels = 'factory:ci' } }
        @{ What = 'a review that is a list'; Change = { param($pr) $pr.review = @('SHIP') } }
        @{ What = 'changed files with a number in them'; Change = { param($pr) $pr.changedFiles = @('a.ps1', 3) } }
        @{ What = 'a version that is text'; Change = { param($pr) $pr.version = '1.1.2' } }
        @{ What = 'a found field that is text'; Change = { param($pr) $pr.securityPass = @{ found = 'yes'; verdict = 'CLEAN'; commit = $script:head; source = @{ kind = 'security-reviewer'; account = 'contoso-factory-reviewer' } } } }
        @{ What = 'labels with a number in them'; Change = { param($pr) $pr.labels = @('factory:ci', 7) } }
        @{ What = 'a CI result run with no status'; Change = { param($pr) $pr.ciResult.runs[0].Remove('status') } }
        @{ What = 'a CI result conclusion that is a number'; Change = { param($pr) $pr.ciResult.runs[0].conclusion = 5 } }
        @{ What = 'a hasVersion that is a number'; Change = { param($pr) $pr.version = @{ hasVersion = 0 } } }
        @{ What = 'trusted sources with a text in them'; Change = { param($pr) $pr.trustedSources += 'contoso-somebody' } }
        @{ What = 'a trusted source with no account'; Change = { param($pr) $pr.trustedSources = @(@{ kind = 'reviewer' }) } }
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
    }
}
