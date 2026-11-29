#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MERGE-PROOF-1 (and SF-CI-RESULT-NEEDS-1): the coordinator builds the merge
# proof from GitHub (design section 5, How the coordinator builds the merge
# proof). The boundary (Private/external/MergeProofGitHub.ps1) reads with GET
# calls through Invoke-SfGitHubRest; New-SfMergeProof turns the answers into
# the document the guard reads.
#
# Every case starts from REAL answers: gh api output recorded on 2026-11-29 for
# pull request 16 of the sandbox repository (tests/fixtures/merge-proof/). The
# mock below stands in for Invoke-SfGitHubRest and gives back each recorded
# answer as Invoke-SfGitHubRest would: a paged answer is a list of pages, and
# -Paginate gives every item of every page. A case changes ONE answer, so each
# rule is seen alone.
#
# The data can disagree: the head commit, the head of main and the merge base
# are three different ids, and the head has two CI result runs (one from a
# push, one from a pull request) with different check suites.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:fixtureText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/merge-proof/sandbox-pr16.json'))
    $script:fixture = ConvertFrom-Json -InputObject $script:fixtureText -AsHashtable
    $script:proofSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/merge-proof.schema.json'))
    $script:decisionSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/guard-decision.schema.json'))

    $script:repo = 'repos/contoso/factory-sandbox'
    $script:head = $script:fixture.headCommit
    $script:mainHead = $script:fixture.mainHeadCommit
    $script:base = 'c2f35dbde76b8d73c810bb0040af2304945d6cb8'   # the merge base GitHub gave (PR 16 was merged, so main is ahead)
    $script:older = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a'
    $script:oldest = '5e8b2d4f6a1c3e7b9d0f2a4c6e8b1d3f5a7c9e0b'
    $script:ciPath = '.github/workflows/ci.yml'
    $script:q = 'check_name=CI result&per_page=100'
    $script:keys = @{
        pull         = "$script:repo/pulls/16"
        files        = "$script:repo/pulls/16/files?per_page=100"
        branch       = "$script:repo/branches/main"
        compare      = "$script:repo/compare/$script:mainHead...$script:head"
        headChecks   = "$script:repo/commits/$script:head/check-runs?$script:q"
        headRuns     = "$script:repo/actions/runs?head_sha=$script:head&per_page=100"
        mainChecks   = "$script:repo/commits/$script:mainHead/check-runs?$script:q"
        mainRuns     = "$script:repo/actions/runs?head_sha=$script:mainHead&per_page=100"
        comments     = "$script:repo/issues/16/comments?per_page=100"
        labels       = "$script:repo/issues/16/labels?per_page=100"
        settings     = "$script:repo/contents/.factory/settings.json?ref=$script:mainHead"
        settingsHead = "$script:repo/contents/.factory/settings.json?ref=$script:head"
        workflows    = "$script:repo/contents/.github/workflows?ref=$script:mainHead"
        ciMain       = "$script:repo/contents/.github/workflows/ci.yml?ref=$script:mainHead"
        ciHead       = "$script:repo/contents/.github/workflows/ci.yml?ref=$script:head"
    }

    function New-SfTestAnswers {
        <# A fresh copy of the recorded answers. #>
        (ConvertFrom-Json -InputObject $script:fixtureText -AsHashtable).answers
    }

    function ConvertTo-SfTestText {
        <# The text of a recorded contents answer. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Content)
        [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($Content.content))
    }

    function New-SfTestContent {
        <# A contents answer in GitHub's shape (type file, base64 with line breaks), for one text. #>
        param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
        $b64 = [System.Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Text))
        $wrapped = ([regex]::Matches($b64, '.{1,60}') | ForEach-Object Value) -join "`n"
        @{ name = (Split-Path -Leaf $Path); path = $Path; type = 'file'; encoding = 'base64'; content = $wrapped + "`n" }
    }

    function Get-SfTestSettings {
        <# The settings on main, as a hashtable, from the recorded answer. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)
        ConvertFrom-Json -InputObject (ConvertTo-SfTestText $Answers[$script:keys.settings]) -AsHashtable
    }

    function Set-SfTestSettings {
        <# Writes a settings document into the answer for main (or another key). #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [Parameter(Mandatory)][System.Collections.IDictionary]$Settings, [string]$Key = $script:keys.settings)
        $Answers[$Key] = New-SfTestContent -Path '.factory/settings.json' -Text (ConvertTo-Json -InputObject $Settings -Depth 20)
    }

    function Set-SfTestTrusted {
        <# Main's settings trust the routine (contoso-owner through claude) as reviewer and security reviewer, and the owner by hand for the layer-2 scan record. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)
        $settings = Get-SfTestSettings $Answers
        $settings.trustedSources = @(
            @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
            @{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
            @{ kind = 'securityReviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
            @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null }
        )
        Set-SfTestSettings -Answers $Answers -Settings $settings
    }

    function New-SfTestComment {
        <#
            A comment in the shape of the recorded routine comment (user.login,
            performed_via_github_app.slug), with another id and body.
        #>
        param(
            [Parameter(Mandatory)][long]$Id,
            [Parameter(Mandatory)][string]$Body,
            [string]$Login = 'contoso-owner',
            [AllowNull()][string]$App = 'claude'
        )
        $real = (ConvertFrom-Json -InputObject $script:fixtureText -AsHashtable).answers[$script:keys.comments][0][0]
        $real.id = $Id
        $real.body = $Body
        $real.user.login = $Login
        if ($App) { $real.performed_via_github_app.slug = $App } else { $real.performed_via_github_app = $null }
        $real
    }

    function New-SfTestRecordBody {
        <# A record comment in the form design section 5 gives, with a footer after it as Claude Code adds one. #>
        param([Parameter(Mandatory)][string]$Verdict, [Parameter(Mandatory)][string]$Kind, [Parameter(Mandatory)][string]$Commit)
        "Verdict: $Verdict`n`nOne line for each finding.`n<!-- software-factory:record kind=$Kind commit=$Commit -->`n`n---`nA footer that Claude Code adds."
    }

    function Add-SfTestComment {
        <# Adds comments to the last page of the job ticket's comments. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [Parameter(Mandatory)][object[]]$Comment)
        $pages = $Answers[$script:keys.comments]
        $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + $Comment
    }

    function Invoke-SfTestProof {
        <#
            Runs the boundary and the builder on recorded answers and gives back
            the proof as a hashtable, after it passed its schema. $script:calls
            keeps every call the boundary made.
        #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [int]$JobIssue = 16)
        $script:recorded = $Answers
        $script:calls = [System.Collections.Generic.List[object]]::new()
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest {
            $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
            $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
            $script:calls.Add([pscustomobject]@{ Method = $Method; Key = $key; Paginate = [bool]$Paginate })
            if (-not $script:recorded.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
            $answer = $script:recorded[$key]
            if ($answer -is [System.Collections.IDictionary] -and $answer.Contains('__status')) { throw "GitHub answered HTTP $($answer['__status']) for $Method $Path." }
            if ($Paginate) { return @(foreach ($page in $answer) { foreach ($item in @($page)) { $item } }) }
            $answer
        }
        $json = InModuleScope SoftwareFactory -Parameters @{ i = $JobIssue } { param($i) Get-SfMergeProofJson -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue $i }
        $json | Should -BeOfType [string]
        $schemaErrors = $null
        $valid = Test-Json -Json $json -Schema $script:proofSchema -ErrorAction SilentlyContinue -ErrorVariable schemaErrors
        $valid | Should -BeTrue -Because "the proof must match its schema: $($schemaErrors | ForEach-Object { $_.Exception.Message })"
        ConvertFrom-Json -InputObject $json -AsHashtable
    }

    function Invoke-SfTestGuardOn {
        <# The guard's decision on a proof, after it passed its schema. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Proof)
        $out = Test-SfMergeAllowed -ProofJson (ConvertTo-Json -InputObject $Proof -Depth 30)
        Test-Json -Json $out -Schema $script:decisionSchema -ErrorAction SilentlyContinue | Should -BeTrue
        ConvertFrom-Json -InputObject $out -AsHashtable
    }

    function Get-SfTestReasonKey {
        param([Parameter(Mandatory)][hashtable]$Decision)
        @($Decision.reasons | ForEach-Object { '{0}:{1}' -f $_.check, $_.outcome } | Sort-Object)
    }

    function Get-SfTestFieldDiff {
        <# The names of the top-level fields whose JSON differs between two proofs. #>
        param([Parameter(Mandatory)][hashtable]$A, [Parameter(Mandatory)][hashtable]$B)
        @($A.Keys | Where-Object { (ConvertTo-Json -InputObject $A[$_] -Depth 30 -Compress) -cne (ConvertTo-Json -InputObject $B[$_] -Depth 30 -Compress) } | Sort-Object)
    }

    function New-SfTestPassingAnswers {
        <#
            The recorded answers, changed so that every check the writer can
            prove passes: main is merged in, and a trusted reviewer said SHIP
            on the head commit.
        #>
        $answers = New-SfTestAnswers
        $answers[$script:keys.compare].merge_base_commit.sha = $script:mainHead
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers @(New-SfTestComment -Id 9000000001 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head))
        $answers
    }
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the merge proof from the recorded answers of a sandbox pull request' {

    BeforeAll {
        $script:baseline = Invoke-SfTestProof (New-SfTestAnswers)
    }

    It 'gives the head commit, the pull request, the head of main and the merge base GitHub gave' {
        $script:baseline.schemaVersion | Should -Be 2
        $script:baseline.pullRequest | Should -Be 16
        $script:baseline.headCommit | Should -BeExactly $script:head
        $script:baseline.mainHeadCommit | Should -BeExactly $script:mainHead
        $script:baseline.mergeBaseCommit | Should -BeExactly $script:base
    }

    It 'gives both CI result runs on the head (push and pull request), each with its GitHub App and its workflow file' {
        $runs = @($script:baseline.ciResult.runs)
        $runs.Count | Should -Be 2
        foreach ($run in $runs) {
            $run.commit | Should -BeExactly $script:head
            $run.status | Should -BeExactly 'completed'
            $run.conclusion | Should -BeExactly 'success'
            $run.app | Should -BeExactly 'github-actions'
            $run.workflowPath | Should -BeExactly $script:ciPath
        }
        @($script:baseline.mainCiResult.runs).Count | Should -Be 1
        $script:baseline.mainCiResult.runs[0].commit | Should -BeExactly $script:mainHead
    }

    It 'gives the CI workflow from main, and its CI result job as the head commit holds it' {
        $script:baseline.ciWorkflowPath | Should -BeExactly $script:ciPath
        $script:baseline.ciResultJob.found | Should -BeTrue
        @($script:baseline.ciResultJob.missingNeeds).Count | Should -Be 0
        $script:baseline.ciResultJob.hasAlways | Should -BeTrue
    }

    It 'gives every changed file, the labels, and the settings on main as the target holds them' {
        @($script:baseline.changedFiles | ForEach-Object path) -join ', ' | Should -BeExactly 'docs/backlog/sb-duration-fraction-1-duration-refuses-fractions.md, src/Sandbox/Public/Format-SbDuration.ps1, tests/unit/Format-SbDuration.Tests.ps1'
        @($script:baseline.changedFiles | Where-Object { $_.Contains('previousPath') }).Count | Should -Be 0
        $script:baseline.labels -is [System.Collections.IList] | Should -BeTrue -Because 'no label is a list with nothing in it, not Not known'
        @($script:baseline.labels).Count | Should -Be 0
        (ConvertTo-Json $script:baseline.settings -Depth 20 -Compress) | Should -BeExactly (ConvertTo-Json (Get-SfTestSettings (New-SfTestAnswers)) -Depth 20 -Compress)
    }

    It 'gives found false for each record, because main trusts no source and no comment is a record' {
        foreach ($field in 'review', 'securityPass', 'layer2Scan') {
            (ConvertTo-Json $script:baseline[$field] -Compress) | Should -BeExactly '{"found":false}' -Because $field
        }
    }

    It 'gives null for the pause, the release stop, the version and the layer-2 intake answer, which have no home yet (SF-MERGE-PROOF-2)' {
        foreach ($field in 'factoryPaused', 'mergingStoppedForRelease', 'version', 'layer2ScanNeeded') {
            $script:baseline.Contains($field) | Should -BeTrue
            $script:baseline[$field] | Should -BeNullOrEmpty -Because $field
        }
    }

    It 'makes only GET calls, and reads every list with all its pages' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        $script:calls.Count | Should -BeGreaterThan 10
        @($script:calls | Where-Object Method -NE 'GET').Count | Should -Be 0
        foreach ($listKey in 'files', 'headChecks', 'headRuns', 'mainChecks', 'mainRuns', 'comments', 'labels') {
            $call = @($script:calls | Where-Object Key -EQ $script:keys[$listKey])
            $call.Count | Should -Be 1 -Because "$listKey is read once"
            $call[0].Paginate | Should -BeTrue -Because "$listKey is a list with pages"
        }
    }

    It 'the guard reads it, and refuses only for what the recorded answers really say' {
        $decision = Invoke-SfTestGuardOn $script:baseline
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        # PR 16 was merged: main is ahead of it. The review is not on record,
        # and four proofs have no home yet. CI result passes on both commits.
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly (@(
                'factoryPaused:notKnown', 'layer2Scan:notKnown', 'mainMergedIn:refused', 'releaseStop:notKnown', 'review:refused', 'version:notKnown') -join ', ')
    }

    It 'with main merged in and a trusted SHIP on the head, the guard refuses only for the four proofs that have no home yet' {
        $proof = Invoke-SfTestProof (New-SfTestPassingAnswers)
        $proof.review.found | Should -BeTrue
        $decision = Invoke-SfTestGuardOn $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'factoryPaused:notKnown, layer2Scan:notKnown, releaseStop:notKnown, version:notKnown'
    }
}

Describe 'the merge proof: a read that fails is null, never a guess' {

    It 'when the <What> read fails, exactly <Want> are null' -ForEach @(
        @{ What = 'pull request'; Key = 'pull'; Want = 'changedFiles, ciResult, ciResultJob, ciWorkflowPath, headCommit, layer2Scan, mainCiResult, mainHeadCommit, mergeBaseCommit, pullRequest, review, securityPass, settings' }
        @{ What = 'changed files'; Key = 'files'; Want = 'changedFiles' }
        @{ What = 'main branch'; Key = 'branch'; Want = 'ciResultJob, ciWorkflowPath, layer2Scan, mainCiResult, mainHeadCommit, mergeBaseCommit, review, securityPass, settings' }
        @{ What = 'compare'; Key = 'compare'; Want = 'mergeBaseCommit' }
        @{ What = 'check runs on the head'; Key = 'headChecks'; Want = 'ciResult' }
        @{ What = 'workflow runs on the head'; Key = 'headRuns'; Want = 'ciResult' }
        @{ What = 'check runs on main'; Key = 'mainChecks'; Want = 'mainCiResult' }
        @{ What = 'workflow runs on main'; Key = 'mainRuns'; Want = 'mainCiResult' }
        @{ What = 'job ticket comments'; Key = 'comments'; Want = 'layer2Scan, review, securityPass' }
        @{ What = 'job ticket labels'; Key = 'labels'; Want = 'labels' }
        @{ What = 'settings file on main'; Key = 'settings'; Want = 'layer2Scan, review, securityPass, settings' }
        @{ What = 'workflow folder on main'; Key = 'workflows'; Want = 'ciResultJob, ciWorkflowPath' }
        @{ What = 'CI workflow file on main'; Key = 'ciMain'; Want = 'ciResultJob, ciWorkflowPath' }
        @{ What = 'CI workflow file at the head'; Key = 'ciHead'; Want = 'ciResultJob' }
    ) {
        $baseline = Invoke-SfTestProof (New-SfTestAnswers)
        $answers = New-SfTestAnswers
        $answers[$script:keys[$Key]] = @{ '__status' = 500 }
        $proof = Invoke-SfTestProof $answers
        $diff = Get-SfTestFieldDiff $baseline $proof
        # labels, settings and the records were already empty or found false:
        # they differ only when they turn null.
        $diff -join ', ' | Should -BeExactly $Want
        foreach ($field in $diff) { $proof[$field] | Should -BeNullOrEmpty -Because "$field must be null, never a guess" }
    }

    It 'when a check run page has an item that is not a check run, the CI result runs are null' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.headChecks][0].check_runs[0].head_sha = 'not-a-commit'
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'when the pull request does not give its head commit, nothing keyed by it is read' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.pull].head.sha = 'C2F35DB'
        $proof = Invoke-SfTestProof $answers
        $proof.headCommit | Should -BeNullOrEmpty
        $proof.ciResult | Should -BeNullOrEmpty
        @($script:calls | Where-Object { $_.Key -like '*check-runs*' -and $_.Key -notlike "*$script:mainHead*" }).Count | Should -Be 0
    }
}

Describe 'the merge proof: every page of a list' {

    It 'reads changed files from two pages, and a dropped second page gives null, not two files' {
        $answers = New-SfTestAnswers
        $files = @($answers[$script:keys.files][0])
        $answers[$script:keys.files] = @(, @($files[0], $files[1])) + @(, @($files[2]))
        @((Invoke-SfTestProof $answers).changedFiles).Count | Should -Be 3

        # The pull request says 3 files: a read that stops after page 1 is not a complete read.
        $answers[$script:keys.files] = @(, @($files[0], $files[1]))
        (Invoke-SfTestProof $answers).changedFiles | Should -BeNullOrEmpty
    }

    It 'reads check runs from two pages, and a dropped second page gives null, not one run' {
        $answers = New-SfTestAnswers
        $page = $answers[$script:keys.headChecks][0]
        $first = @{ total_count = 2; check_runs = @($page.check_runs[0]) }
        $second = @{ total_count = 2; check_runs = @($page.check_runs[1]) }
        $answers[$script:keys.headChecks] = @($first, $second)
        @((Invoke-SfTestProof $answers).ciResult.runs).Count | Should -Be 2

        $answers[$script:keys.headChecks] = @($first)
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'reads workflow runs from two pages, and a dropped second page gives null' {
        $answers = New-SfTestAnswers
        $page = $answers[$script:keys.headRuns][0]
        $first = @{ total_count = 2; workflow_runs = @($page.workflow_runs[0]) }
        $second = @{ total_count = 2; workflow_runs = @($page.workflow_runs[1]) }
        $answers[$script:keys.headRuns] = @($first, $second)
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs | Where-Object workflowPath -EQ $script:ciPath).Count | Should -Be 2

        $answers[$script:keys.headRuns] = @($first)
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'reads records from the second page of the job ticket comments' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $answers[$script:keys.comments] = @($answers[$script:keys.comments][0]) + @(, @(New-SfTestComment -Id 9000000002 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)))
        (Invoke-SfTestProof $answers).review.verdict | Should -BeExactly 'SHIP'
    }
}

Describe 'the merge proof: the settings come from main, never from the pull request' {

    It 'reads the settings file at the head of main, and never at the head commit' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        @($script:calls | Where-Object Key -EQ $script:keys.settings).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.settingsHead).Count | Should -Be 0
    }

    It 'judges a pull request that edits .factory/settings.json by the settings on main' {
        $answers = New-SfTestPassingAnswers
        # The branch removes the risky paths and trusts a stranger. Main's
        # settings make .factory/** a security pass path.
        $answers[$script:keys.files][0] = @($answers[$script:keys.files][0]) + @(@{ filename = '.factory/settings.json'; status = 'modified'; additions = 1; deletions = 3; changes = 4 })
        $answers[$script:keys.pull].changed_files = 4
        $branchSettings = Get-SfTestSettings $answers
        $branchSettings.risk.securityPassPaths = @()
        $branchSettings.trustedSources = @(@{ kind = 'securityReviewer'; login = 'contoso-stranger'; performedViaGitHubApp = $null })
        Set-SfTestSettings -Answers $answers -Settings $branchSettings -Key $script:keys.settingsHead
        Add-SfTestComment $answers @(New-SfTestComment -Id 9000000003 -Login 'contoso-stranger' -App $null -Body (New-SfTestRecordBody -Verdict CLEAN -Kind securityReviewer -Commit $script:head))

        $proof = Invoke-SfTestProof $answers
        @($proof.settings.risk.securityPassPaths) | Should -Contain '.factory/**'
        @($proof.settings.trustedSources | Where-Object login -EQ 'contoso-stranger').Count | Should -Be 0
        (ConvertTo-Json $proof.securityPass -Compress) | Should -BeExactly '{"found":false}' -Because 'the stranger is not a trusted source on main'
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'securityPass').text | Should -BeExactly 'Security pass: the branch changes a risky path, and no security pass is on record.'
    }

    It 'gives null settings when main has no settings file (Not known, never an empty settings)' {
        $answers = New-SfTestAnswers
        $answers.Remove($script:keys.settings)
        $proof = Invoke-SfTestProof $answers
        $proof.settings | Should -BeNullOrEmpty
        $proof.review | Should -BeNullOrEmpty
    }

    It 'gives null settings when the settings file has one field name two times' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.settings]
        $text.Contains('"trustedSources": []') | Should -BeTrue -Because 'the planted duplicate must apply'
        $answers[$script:keys.settings] = New-SfTestContent -Path '.factory/settings.json' -Text ($text.Replace('"trustedSources": []', '"trustedSources": [], "trustedSources": []'))
        (Invoke-SfTestProof $answers).settings | Should -BeNullOrEmpty
    }

    It 'gives the settings, and null records, when the settings reader refuses the settings' {
        # The trusted sources come only from the factory's one settings
        # reader: settings it refuses trust nobody, so a record is Not known.
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $settings = Get-SfTestSettings $answers
        $settings['override'] = $true
        Set-SfTestSettings -Answers $answers -Settings $settings
        Add-SfTestComment $answers @(New-SfTestComment -Id 9000000004 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head))
        $proof = Invoke-SfTestProof $answers
        $proof.settings.override | Should -BeTrue
        $proof.review | Should -BeNullOrEmpty
        (Get-SfTestReasonKey (Invoke-SfTestGuardOn $proof)) | Should -Contain 'settings:notKnown'
    }

    It 'gives null settings when the settings file is not JSON' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.settings] = New-SfTestContent -Path '.factory/settings.json' -Text '{ "schemaVersion": 1,'
        (Invoke-SfTestProof $answers).settings | Should -BeNullOrEmpty
    }
}

Describe 'the merge proof: which CI result runs the guard counts' {

    It 'keeps a CI result run from another GitHub App, with its GitHub App, and the guard does not count it' {
        $answers = New-SfTestPassingAnswers
        $page = $answers[$script:keys.headChecks][0]
        $other = ConvertFrom-Json (ConvertTo-Json $page.check_runs[0] -Depth 10) -AsHashtable
        $other.id = 1; $other.conclusion = 'success'; $other.app.slug = 'contoso-checks'; $other.check_suite.id = 77
        $page.check_runs = @($page.check_runs) + @($other)
        $page.total_count = 3
        # Both GitHub Actions runs fail: the other GitHub App's success must not help.
        foreach ($run in @($page.check_runs | Where-Object { $_.app.slug -eq 'github-actions' })) { $run.conclusion = 'failure' }
        $proof = Invoke-SfTestProof $answers
        $mine = @($proof.ciResult.runs | Where-Object app -EQ 'contoso-checks')
        $mine.Count | Should -Be 1
        $mine[0].workflowPath | Should -BeNullOrEmpty
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly 'CI result: 2 of 2 runs on commit c2f35db did not pass.'
    }

    It 'gives a run of a workflow the branch added its own workflow file, so the guard does not count it' {
        $answers = New-SfTestPassingAnswers
        $checks = $answers[$script:keys.headChecks][0]
        $runs = $answers[$script:keys.headRuns][0]
        $fakeCheck = ConvertFrom-Json (ConvertTo-Json $checks.check_runs[0] -Depth 10) -AsHashtable
        $fakeCheck.id = 2; $fakeCheck.check_suite.id = 88
        $fakeRun = ConvertFrom-Json (ConvertTo-Json $runs.workflow_runs[0] -Depth 10) -AsHashtable
        $fakeRun.id = 3; $fakeRun.check_suite_id = 88; $fakeRun.path = '.github/workflows/always-pass.yml'
        # The branch deletes ci.yml: no run of the CI workflow is on the head.
        $checks.check_runs = @($fakeCheck); $checks.total_count = 1
        $runs.workflow_runs = @($fakeRun); $runs.total_count = 1
        $proof = Invoke-SfTestProof $answers
        $proof.ciResult.runs[0].workflowPath | Should -BeExactly '.github/workflows/always-pass.yml'
        $proof.ciWorkflowPath | Should -BeExactly $script:ciPath -Because 'the CI workflow comes from main'
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'ciResult' | ForEach-Object text) | Should -Contain 'CI result: no run of the CI workflow by GitHub Actions is on commit c2f35db.'
    }

    It 'gives a null workflow file when two workflow runs claim one check suite' {
        $answers = New-SfTestAnswers
        $runs = $answers[$script:keys.headRuns][0]
        $twin = ConvertFrom-Json (ConvertTo-Json $runs.workflow_runs[0] -Depth 10) -AsHashtable
        $twin.id = 4; $twin.path = '.github/workflows/other.yml'
        $runs.workflow_runs = @($runs.workflow_runs) + @($twin); $runs.total_count = 3
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs | Where-Object { $null -eq $_.workflowPath }).Count | Should -Be 1
    }

    It 'gives every workflow run of the head with its file and result, and the guard refuses a failed run of the CI workflow whose CI result check run passed' {
        $answers = New-SfTestPassingAnswers
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.workflowRuns).Count | Should -Be 2
        foreach ($run in $proof.ciResult.workflowRuns) {
            $run.commit | Should -BeExactly $script:head
            $run.workflowPath | Should -BeExactly $script:ciPath
            $run.conclusion | Should -BeExactly 'success'
        }
        # A step made a passing CI result check run through the Checks API;
        # the workflow run itself failed.
        $answers[$script:keys.headRuns][0].workflow_runs[0].conclusion = 'failure'
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        @($decision.reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly 'CI result: 1 of 2 workflow runs of the CI workflow on commit c2f35db did not pass.'
    }

    It 'gives null CI result runs when a workflow run has no readable commit' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.headRuns][0].workflow_runs[0].head_sha = 'abc'
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'leaves out a check run with another name' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.headChecks][0].check_runs[0].name = 'CI result (old)'
        @((Invoke-SfTestProof $answers).ciResult.runs).Count | Should -Be 1
    }
}

Describe 'the merge proof: the CI workflow and its CI result job' {

    It 'gives the jobs that the CI result job on the head does not need, and the guard names them' {
        $answers = New-SfTestPassingAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $find = "  ci-result:`n"
        $text.Contains($find) | Should -BeTrue -Because 'the planted job must apply'
        $added = "  docs:`n    name: Docs`n    runs-on: ubuntu-latest`n    steps:`n      - run: echo docs`n`n"
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace($find, $added + $find))
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResultJob.missingNeeds) -join ', ' | Should -BeExactly 'docs'
        $proof.ciResultJob.hasAlways | Should -BeTrue
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly 'CI result: the CI result job on the head commit does not need these jobs: docs.'
    }

    It 'reads the CI result job at the head commit, never at main' {
        $answers = New-SfTestAnswers
        # Main's file is complete; the head's file has no if: always().
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $text.Contains('    if: ${{ always() }}' + "`n") | Should -BeTrue
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace('    if: ${{ always() }}' + "`n", ''))
        (Invoke-SfTestProof $answers).ciResultJob.hasAlways | Should -BeFalse
    }

    It 'gives found false when the CI workflow file is not at the head commit' {
        $answers = New-SfTestAnswers
        $answers.Remove($script:keys.ciHead)
        (ConvertTo-Json (Invoke-SfTestProof $answers).ciResultJob -Compress) | Should -BeExactly '{"found":false}'
    }

    It 'gives found false when the file at the head has no job named CI result' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace('name: CI result', 'name: All done'))
        (ConvertTo-Json (Invoke-SfTestProof $answers).ciResultJob -Compress) | Should -BeExactly '{"found":false}'
    }

    It 'gives a null CI result job, never found false, when the answers hold no read of the CI workflow at the head' {
        # The boundary reads every workflow file of main at the head, so this
        # shape reaches the writer only from another caller: the writer must
        # still not read "not read" as "not there".
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        $proof = InModuleScope SoftwareFactory {
            $answers = Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 16
            $answers.headWorkflowFiles = @{}
            New-SfMergeProof -Answers $answers
        }
        $proof.ciWorkflowPath | Should -BeExactly $script:ciPath
        $proof.ciResultJob | Should -BeNullOrEmpty
    }

    It 'gives a null CI result job when the file at the head has two jobs named CI result' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $find = "  ci-result:`n"
        $text.Contains($find) | Should -BeTrue -Because 'the planted job must apply'
        $twin = "  ci-result-two:`n    name: CI result`n    needs: [tests, lint, ci-result]`n    if: `${{ always() }}`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 0`n`n"
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace($find, $twin + $find))
        (Invoke-SfTestProof $answers).ciResultJob | Should -BeNullOrEmpty
    }

    It 'gives a null CI result job when the file at the head is not readable' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text "jobs:`n`tci-result:`n"
        (Invoke-SfTestProof $answers).ciResultJob | Should -BeNullOrEmpty
    }

    It 'gives a null CI workflow when <What>' -ForEach @(
        @{ What = 'two workflow files on main have a CI result job'; Twin = 'name: CI result' }
        @{ What = 'a workflow file on main is not readable'; Twin = "jobs:`n`tbuild:`n" }
    ) {
        $answers = New-SfTestAnswers
        $answers[$script:keys.workflows] = @($answers[$script:keys.workflows]) + @(@{ name = 'release.yml'; path = '.github/workflows/release.yml'; type = 'file' })
        $twinText = if ($Twin -like 'name:*') { ConvertTo-SfTestText $answers[$script:keys.ciMain] } else { $Twin }
        $answers["$script:repo/contents/.github/workflows/release.yml?ref=$script:mainHead"] = New-SfTestContent -Path '.github/workflows/release.yml' -Text $twinText
        $answers["$script:repo/contents/.github/workflows/release.yml?ref=$script:head"] = New-SfTestContent -Path '.github/workflows/release.yml' -Text $twinText
        $proof = Invoke-SfTestProof $answers
        $proof.ciWorkflowPath | Should -BeNullOrEmpty
        $proof.ciResultJob | Should -BeNullOrEmpty
    }

    It 'gives a null CI workflow when no workflow file on main has a CI result job' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciMain]
        $answers[$script:keys.ciMain] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace('name: CI result', 'name: All done'))
        (Invoke-SfTestProof $answers).ciWorkflowPath | Should -BeNullOrEmpty
    }

    It 'reads only .yml and .yaml files of the workflow folder, and leaves a folder in it alone' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.workflows] = @($answers[$script:keys.workflows]) + @(
            @{ name = 'README.md'; path = '.github/workflows/README.md'; type = 'file' }
            @{ name = 'shared'; path = '.github/workflows/shared'; type = 'dir' })
        $proof = Invoke-SfTestProof $answers
        $proof.ciWorkflowPath | Should -BeExactly $script:ciPath
        @($script:calls | Where-Object { $_.Key -like '*README.md*' -or $_.Key -like '*workflows/shared*' }).Count | Should -Be 0
    }
}

Describe 'the merge proof: changed files' {

    It 'gives the old path of a renamed file, and the guard asks for the security pass when the old path is risky' {
        # The rename field (previous_filename) is GitHub's documented shape;
        # a sandbox pull request that renames a file is still to measure
        # (SF-MERGE-PROOF-1, What it must prove).
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.files][0] = @(@{ filename = 'docs/old-ci.yml'; previous_filename = '.github/workflows/old-ci.yml'; status = 'renamed'; additions = 0; deletions = 0; changes = 0 })
        $answers[$script:keys.pull].changed_files = 1
        $proof = Invoke-SfTestProof $answers
        (ConvertTo-Json $proof.changedFiles -Compress) | Should -BeExactly '[{"path":"docs/old-ci.yml","previousPath":".github/workflows/old-ci.yml"}]'
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'securityPass').text | Should -BeExactly 'Security pass: the branch changes a risky path, and no security pass is on record.'
    }

    It 'gives null changed files when the pull request does not say how many files it changes' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.pull].changed_files = $null
        (Invoke-SfTestProof $answers).changedFiles | Should -BeNullOrEmpty
    }

    It 'gives null changed files when a file has no name' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.files][0][1].filename = ''
        (Invoke-SfTestProof $answers).changedFiles | Should -BeNullOrEmpty
    }
}

Describe 'the merge proof: the records on the job ticket' {

    It 'reads <What>' -ForEach @(
        @{ What = 'a trusted SHIP on the head commit'; Want = '{"found":true,"verdict":"SHIP","commit":"<head>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(New-SfTestComment -Id 9000000010 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'the newest trusted record when none is on the head, so the guard refuses it for its commit'; Want = '{"found":true,"verdict":"SHIP","commit":"<older>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(
                   New-SfTestComment -Id 9000000011 -Body (New-SfTestRecordBody -Verdict 'FIX FIRST' -Kind reviewer -Commit $script:oldest)
                   New-SfTestComment -Id 9000000012 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:older)) } }
        @{ What = 'the record on the head over a newer one on an older commit'; Want = '{"found":true,"verdict":"FIX FIRST","commit":"<head>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(
                   New-SfTestComment -Id 9000000013 -Body (New-SfTestRecordBody -Verdict 'FIX FIRST' -Kind reviewer -Commit $script:head)
                   New-SfTestComment -Id 9000000014 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:older)) } }
        @{ What = 'found false for a SHIP from a login that main does not trust'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000015 -Login 'contoso-stranger' -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'found false for a SHIP from the trusted login with no GitHub App (the owner by hand)'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000016 -App $null -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'found false for a SHIP from another GitHub App'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000017 -App 'contoso-bot' -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'found false for a security reviewer record, which is not a review'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000018 -Body (New-SfTestRecordBody -Verdict SHIP -Kind securityReviewer -Commit $script:head)) } }
        @{ What = 'found false for a SHIP with no record line'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000019 -Body "Verdict: SHIP`n`nNo findings.") } }
        @{ What = 'null for two trusted records on the head that do not agree'; Want = 'null'
           Comments = { @(
                   New-SfTestComment -Id 9000000020 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
                   New-SfTestComment -Id 9000000021 -Body (New-SfTestRecordBody -Verdict 'FIX FIRST' -Kind reviewer -Commit $script:head)) } }
        @{ What = 'null for a trusted record whose first line is not a verdict'; Want = 'null'
           Comments = { @(New-SfTestComment -Id 9000000022 -Body ("Looks fine.`n" + (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head))) } }
        @{ What = 'null for a trusted comment with two record lines'; Want = 'null'
           Comments = { @(New-SfTestComment -Id 9000000023 -Body ((New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head) + "`n<!-- software-factory:record kind=reviewer commit=$script:older -->")) } }
        @{ What = 'the newest of two trusted records on the head that agree'; Want = '{"found":true,"verdict":"SHIP","commit":"<head>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(
                   New-SfTestComment -Id 9000000024 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
                   New-SfTestComment -Id 9000000025 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers (& $Comments)
        $proof = Invoke-SfTestProof $answers
        $expected = $Want.Replace('<head>', $script:head).Replace('<older>', $script:older)
        (ConvertTo-Json -InputObject $proof.review -Depth 10 -Compress) | Should -BeExactly $expected
    }

    It 'gives a null record when a trusted record comment was edited after it was made' {
        # An edit keeps the id, the login and the GitHub App: an old FIX FIRST
        # edited to SHIP must not read as the reviewer's words.
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $edited = New-SfTestComment -Id 9000000040 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
        $edited.updated_at = $edited.created_at.AddMinutes(5)
        Add-SfTestComment $answers @($edited)
        (Invoke-SfTestProof $answers).review | Should -BeNullOrEmpty
    }

    It 'gives a null record when a trusted record comment does not say when it was changed' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $comment = New-SfTestComment -Id 9000000041 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
        $comment.Remove('updated_at')
        Add-SfTestComment $answers @($comment)
        (Invoke-SfTestProof $answers).review | Should -BeNullOrEmpty
    }

    It 'reads the security pass and the layer-2 scan record each from its own trusted source' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers @(
            New-SfTestComment -Id 9000000030 -Body (New-SfTestRecordBody -Verdict CLEAN -Kind securityReviewer -Commit $script:head)
            New-SfTestComment -Id 9000000031 -App $null -Body (New-SfTestRecordBody -Verdict CLEAN -Kind layer2ScanRecord -Commit $script:head)
            # The routine is not a trusted layer-2 scan record source.
            New-SfTestComment -Id 9000000032 -Body (New-SfTestRecordBody -Verdict 'NOT CLEAN' -Kind layer2ScanRecord -Commit $script:head))
        $proof = Invoke-SfTestProof $answers
        $proof.securityPass.verdict | Should -BeExactly 'CLEAN'
        $proof.securityPass.source.kind | Should -BeExactly 'securityReviewer'
        $proof.layer2Scan.verdict | Should -BeExactly 'CLEAN'
        $proof.layer2Scan.source.performedViaGitHubApp | Should -BeNullOrEmpty
        $proof.review.found | Should -BeFalse
    }

    It 'reads the comments of the job ticket it is given, not of the pull request' {
        $answers = New-SfTestAnswers
        $answers["$script:repo/issues/41/comments?per_page=100"] = @(, @())
        $answers["$script:repo/issues/41/labels?per_page=100"] = @(, @(@{ name = 'factory:ci' }))
        $proof = Invoke-SfTestProof $answers -JobIssue 41
        @($proof.labels) -join ', ' | Should -BeExactly 'factory:ci'
        @($script:calls | Where-Object Key -EQ $script:keys.comments).Count | Should -Be 0
    }
}

Describe 'the merge proof: the pull request must go to the default branch' {

    It 'gives null for every main proof when the pull request goes to another branch' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.pull].base.ref = 'release-1'
        $proof = Invoke-SfTestProof $answers
        foreach ($field in 'mainHeadCommit', 'mergeBaseCommit', 'mainCiResult', 'settings', 'ciWorkflowPath', 'ciResultJob') {
            $proof[$field] | Should -BeNullOrEmpty -Because $field
        }
        $proof.headCommit | Should -BeExactly $script:head
    }
}
