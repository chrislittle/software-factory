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
        # SF-MERGE-PROOF-2: the job ticket, the control issue (number 8, as
        # main's settings name it below) and the item file the job ticket names.
        jobIssue      = "$script:repo/issues/16"
        controlLabels = "$script:repo/issues/8/labels?per_page=100"
        controlEvents = "$script:repo/issues/8/events?per_page=100"
        itemFile      = "$script:repo/contents/docs/backlog/sb-duration-fraction-1-duration-refuses-fractions.md?ref=$script:mainHead"
    }
    $script:itemPath = 'docs/backlog/sb-duration-fraction-1-duration-refuses-fractions.md'

    # SF-MERGE-PROOF-2: REAL answers recorded on 2026-11-29 in the sandbox
    # (tests/fixtures/merge-proof/sandbox-control.json): the issue events and
    # labels of an issue whose two labels were each set two times, a job
    # ticket whose text names its item file, and that item file on main.
    $script:controlText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/merge-proof/sandbox-control.json'))

    function New-SfTestAnswers {
        <#
            A fresh copy of the recorded answers. The settings on main were
            recorded at version 1; they are written here as version 2, with
            the three fields SF-MERGE-PROOF-2 added: the recorded owner, the
            control issue 8 and the version in work 1.1.2. Nothing else in
            them changes.
        #>
        $answers = (ConvertFrom-Json -InputObject $script:fixtureText -AsHashtable).answers
        $control = ConvertFrom-Json -InputObject $script:controlText -AsHashtable
        $answers[$script:keys.jobIssue] = $control.jobIssue
        $answers[$script:keys.controlLabels] = $control.controlIssue.labels
        $answers[$script:keys.controlEvents] = $control.controlIssue.events
        $answers[$script:keys.itemFile] = $control.itemFile
        $settings = ConvertFrom-Json -InputObject ([System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($answers[$script:keys.settings].content))) -AsHashtable
        if ($settings.schemaVersion -ne 1) { throw 'The recorded settings are no longer version 1: change this helper.' }
        $settings.schemaVersion = 2
        $settings.owners = @('contoso-owner')
        $settings.controlIssue = 8
        $settings.versionInWork = '1.1.2'
        $answers[$script:keys.settings] = New-SfTestContent -Path '.factory/settings.json' -Text (ConvertTo-Json -InputObject $settings -Depth 20)
        $answers
    }

    function New-SfTestEvent {
        <#
            One issue event in the shape of the recorded ones (id, event,
            actor.login, created_at, label.name), with another kind, label,
            account, id and time. The shape of an unlabeled event is taken
            from the labeled one: GitHub's own unlabeled event is not
            recorded yet (SF-MERGE-PROOF-SANDBOX-1).
        #>
        param(
            [Parameter(Mandatory)][ValidateSet('labeled', 'unlabeled')][string]$Kind,
            [Parameter(Mandatory)][string]$Label,
            [Parameter(Mandatory)][long]$Id,
            [string]$Login = 'contoso-owner',
            [string]$At = '2026-11-29T02:00:00Z',
            [string]$App
        )
        $real = (ConvertFrom-Json -InputObject $script:controlText -AsHashtable).controlIssue.events[0][0]
        $real.event = $Kind; $real.label.name = $Label; $real.id = $Id; $real.actor.login = $Login
        $real.created_at = [datetime]::Parse($At, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
        # A write through a GitHub App: the app's shape on an issue event is
        # not recorded; the slug form is the one comments carry (measured).
        if ($App) { $real.performed_via_github_app = @{ slug = $App; name = $App } }
        $real
    }

    function Set-SfTestControl {
        <# The control issue's labels now, and its events after the recorded ones (one page each). #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [string[]]$Labels = @(), [object[]]$Events = @())
        # $(if ...) gives $null for an empty list: a label with no name is
        # never planted by accident.
        $Answers[$script:keys.controlLabels] = @(, @($Labels | Where-Object { $null -ne $_ } | ForEach-Object { @{ name = $_; color = 'b60205' } }))
        $recorded = @($Answers[$script:keys.controlEvents][0])
        $Answers[$script:keys.controlEvents] = @(, @($recorded + $Events))
    }

    function Set-SfTestItemText {
        <# The item file on main, with another text. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
        $Answers[$script:keys.itemFile] = New-SfTestContent -Path $script:itemPath -Text $Text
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

    It 'gives false for the pause and the release stop, no version for the item, and no layer-2 scan need (SF-MERGE-PROOF-2)' {
        # The control issue has neither label and no event for either; the
        # item file on main has no version line; no changed path is on a
        # layer-2 scan path of main's settings.
        $script:baseline.factoryPaused | Should -BeExactly $false
        $script:baseline.mergingStoppedForRelease | Should -BeExactly $false
        (ConvertTo-Json $script:baseline.version -Compress) | Should -BeExactly '{"hasVersion":false}'
        $script:baseline.layer2ScanNeeded | Should -BeExactly $false
    }

    It 'makes only GET calls, and reads every list with all its pages' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        $script:calls.Count | Should -BeGreaterThan 10
        @($script:calls | Where-Object Method -NE 'GET').Count | Should -Be 0
        foreach ($listKey in 'files', 'headChecks', 'headRuns', 'mainChecks', 'mainRuns', 'comments', 'labels', 'controlLabels', 'controlEvents') {
            $call = @($script:calls | Where-Object Key -EQ $script:keys[$listKey])
            $call.Count | Should -Be 1 -Because "$listKey is read once"
            $call[0].Paginate | Should -BeTrue -Because "$listKey is a list with pages"
        }
    }

    It 'the guard reads it, and refuses only for what the recorded answers really say' {
        $decision = Invoke-SfTestGuardOn $script:baseline
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        # PR 16 was merged: main is ahead of it. The review is not on record.
        # CI result passes on both commits.
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly (@('mainMergedIn:refused', 'review:refused') -join ', ')
    }

    It 'with main merged in and a trusted SHIP on the head, the guard allows the merge at the head commit (SF-MERGE-PROOF-2)' {
        $proof = Invoke-SfTestProof (New-SfTestPassingAnswers)
        $proof.review.found | Should -BeTrue
        $decision = Invoke-SfTestGuardOn $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly ''
        $decision.decision | Should -Be 'allow'
        $decision.headCommit | Should -BeExactly $script:head
    }
}

Describe 'the merge proof: a read that fails is null, never a guess' {

    It 'when the <What> read fails, exactly <Want> are null' -ForEach @(
        @{ What = 'pull request'; Key = 'pull'; Want = 'changedFiles, ciResult, ciResultJob, ciWorkflowPath, factoryPaused, headCommit, layer2Scan, layer2ScanNeeded, mainCiResult, mainHeadCommit, mergeBaseCommit, mergingStoppedForRelease, pullRequest, review, securityPass, settings, version' }
        @{ What = 'changed files'; Key = 'files'; Want = 'changedFiles, layer2ScanNeeded, version' }
        @{ What = 'main branch'; Key = 'branch'; Want = 'ciResultJob, ciWorkflowPath, factoryPaused, layer2Scan, layer2ScanNeeded, mainCiResult, mainHeadCommit, mergeBaseCommit, mergingStoppedForRelease, review, securityPass, settings, version' }
        @{ What = 'compare'; Key = 'compare'; Want = 'mergeBaseCommit' }
        @{ What = 'check runs on the head'; Key = 'headChecks'; Want = 'ciResult' }
        @{ What = 'workflow runs on the head'; Key = 'headRuns'; Want = 'ciResult' }
        @{ What = 'check runs on main'; Key = 'mainChecks'; Want = 'mainCiResult' }
        @{ What = 'workflow runs on main'; Key = 'mainRuns'; Want = 'mainCiResult' }
        @{ What = 'job ticket comments'; Key = 'comments'; Want = 'layer2Scan, review, securityPass' }
        @{ What = 'job ticket labels'; Key = 'labels'; Want = 'labels' }
        @{ What = 'settings file on main'; Key = 'settings'; Want = 'factoryPaused, layer2Scan, layer2ScanNeeded, mergingStoppedForRelease, review, securityPass, settings, version' }
        @{ What = 'job ticket'; Key = 'jobIssue'; Want = 'version' }
        @{ What = 'control issue labels'; Key = 'controlLabels'; Want = 'factoryPaused, mergingStoppedForRelease' }
        @{ What = 'control issue events'; Key = 'controlEvents'; Want = 'factoryPaused, mergingStoppedForRelease' }
        @{ What = 'item file on main'; Key = 'itemFile'; Want = 'version' }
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
        # The owners, the control issue, the version in work and the layer-2
        # scan paths come from the same reader (SF-MERGE-PROOF-2).
        foreach ($field in 'factoryPaused', 'mergingStoppedForRelease', 'version', 'layer2ScanNeeded') { $proof[$field] | Should -BeNullOrEmpty -Because $field }
        @($script:calls | Where-Object { $_.Key -like '*/issues/8/*' }).Count | Should -Be 0 -Because 'no control issue is read from settings the reader refuses'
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
        foreach ($field in 'mainHeadCommit', 'mergeBaseCommit', 'mainCiResult', 'settings', 'ciWorkflowPath', 'ciResultJob', 'factoryPaused', 'mergingStoppedForRelease', 'version', 'layer2ScanNeeded') {
            $proof[$field] | Should -BeNullOrEmpty -Because $field
        }
        $proof.headCommit | Should -BeExactly $script:head
    }
}

Describe 'the merge proof: the pause and the release stop on the control issue (SF-MERGE-PROOF-2)' {

    # Each case runs for both labels. Events come after the recorded ones;
    # times are in order unless the case says so. O = an owner, S = another
    # account.
    It '<Field>: <Case>' -ForEach @(
        foreach ($pair in @(@{ Label = 'factory:paused'; Field = 'factoryPaused' }, @{ Label = 'factory:release-stop'; Field = 'mergingStoppedForRelease' })) {
            $l = $pair.Label
            @(
                @{ Case = 'on, set by O'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner')); Want = $true }
                @{ Case = 'on, set by S'; On = $true; Ev = @(@('labeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'on, set by O, then set again by S'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner'), @('labeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'on, set by S, then set again by O'; On = $true; Ev = @(@('labeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Want = $true }
                @{ Case = 'on, with no labeled event'; On = $true; Ev = @(); Want = $null }
                @{ Case = 'on, while the events say O removed it'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $null }
                @{ Case = 'on, set by O with the name in another case'; On = $true; Ev = @(@('labeled', $l.ToUpperInvariant(), 'contoso-owner')); OnName = $l.ToUpperInvariant(); Want = $true }
                @{ Case = 'on, set by an account with no login (a deleted account)'; On = $true; Ev = @(@('labeled', $l, '')); Want = $null }
                @{ Case = 'off, never set'; On = $false; Ev = @(); Want = $false }
                @{ Case = 'off, set and removed by O'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'off, set by O and removed by S'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set and removed by S'; On = $false; Ev = @(@('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $false }
                @{ Case = 'off, set by O, set again by S, removed by S'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set by O, removed by S, set by S, removed by S (the removal stays Not known)'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set by O, removed by S, set by S, with no unlabeled event'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set and removed by S two times, no owner ever'; On = $false; Ev = @(@('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $false }
                @{ Case = 'off, set by O, removed by S, set by O, removed by O (the owner clears it)'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'off, set by O, with no unlabeled event'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner')); Want = $null }
                @{ Case = 'off, set by S, with no unlabeled event'; On = $false; Ev = @(@('labeled', $l, 'contoso-stranger')); Want = $false }
                @{ Case = 'off, removed by S, then set and removed by O'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'off, set by O and removed by S, listed in the other order'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Times = @('2026-11-29T03:00:00Z', '2026-11-29T02:00:00Z'); Want = $null }
                @{ Case = 'off, set by O and removed by S in one second, in the order of their ids'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Times = @('2026-11-29T02:00:00Z', '2026-11-29T02:00:00Z'); Ids = @(2, 1); Want = $null }
                @{ Case = 'on, set by S then by O, the later one with the lower id: time comes first'; On = $true; Ev = @(@('labeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Times = @('2026-11-29T02:00:00Z', '2026-11-29T03:00:00Z'); Ids = @(2, 1); Want = $true }
                @{ Case = 'on, removed by S and set again by O in one second, in the order of their ids'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger')); Times = @('2026-11-29T02:00:00Z', '2026-11-29T02:00:00Z'); Ids = @(2, 1); Want = $true }
            ) | ForEach-Object { $_.Label = $l; $_.Field = $pair.Field; $_ }
        }
    ) {
        $answers = New-SfTestAnswers
        # One event in a case is unrolled by @(): wrap it again.
        if ($Ev.Count -and $Ev[0] -is [string]) { $Ev = @(, $Ev) }
        $events = for ($i = 0; $i -lt $Ev.Count; $i++) {
            $at = if ($Times) { $Times[$i] } else { '2026-11-29T02:0{0}:00Z' -f $i }
            $id = if ($Ids) { 50000000000 + $Ids[$i] } else { 50000000000 + $i }
            $one = New-SfTestEvent -Kind $Ev[$i][0] -Label $Ev[$i][1] -Id $id -Login $(if ($Ev[$i][2]) { $Ev[$i][2] } else { 'x' }) -At $at
            if (-not $Ev[$i][2]) { $one.actor = $null }
            $one
        }
        $name = if ($OnName) { $OnName } else { $Label }
        Set-SfTestControl -Answers $answers -Labels $(if ($On) { @($name) } else { @() }) -Events @($events)
        $proof = Invoke-SfTestProof $answers
        if ($null -eq $Want) { $proof[$Field] | Should -BeNullOrEmpty } else { $proof[$Field] | Should -BeExactly $Want }
        # The other label has no event and is not on: it stays false.
        $other = if ($Field -eq 'factoryPaused') { 'mergingStoppedForRelease' } else { 'factoryPaused' }
        $proof[$other] | Should -BeExactly $false
    }

    It 'the guard refuses with "<Text>" when <Field> is <Value>' -ForEach @(
        @{ Field = 'factoryPaused'; Label = 'factory:paused'; Value = 'set by an owner'; Login = 'contoso-owner'; Want = 'factoryPaused:refused'; Text = 'The factory is paused.' }
        @{ Field = 'mergingStoppedForRelease'; Label = 'factory:release-stop'; Value = 'set by an owner'; Login = 'contoso-owner'; Want = 'releaseStop:refused'; Text = 'Merging stopped for a release. It starts again after the Release press.' }
        @{ Field = 'factoryPaused'; Label = 'factory:paused'; Value = 'set by another account'; Login = 'contoso-stranger'; Want = 'factoryPaused:notKnown'; Text = 'Factory pause: Not known. The guard could not read if the factory is paused.' }
        @{ Field = 'mergingStoppedForRelease'; Label = 'factory:release-stop'; Value = 'set by another account'; Login = 'contoso-stranger'; Want = 'releaseStop:notKnown'; Text = 'Release stop: Not known. The guard could not read if merging stopped for a release.' }
    ) {
        $answers = New-SfTestPassingAnswers
        Set-SfTestControl -Answers $answers -Labels @($Label) -Events @(New-SfTestEvent -Kind labeled -Label $Label -Id 50000000001 -Login $Login)
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly $Want
        @($decision.reasons).text | Should -BeExactly $Text
    }

    It 'counts only the owners that main''s settings name' {
        $answers = New-SfTestAnswers
        $settings = Get-SfTestSettings $answers
        $settings.owners = @('contoso-deputy')
        Set-SfTestSettings -Answers $answers -Settings $settings
        Set-SfTestControl -Answers $answers -Labels @('factory:paused') -Events @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001 -Login 'contoso-owner')
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty
        $settings.owners = @('contoso-deputy', 'contoso-owner')
        Set-SfTestSettings -Answers $answers -Settings $settings
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeExactly $true
    }

    It 'counts an owner''s write only when no GitHub App made it (SF-OWNER-LABEL-APP-1): <Case>' -ForEach @(
        @{ Case = 'on, set by the owner through the claude app'; On = $true; Ev = @(@('labeled', 'contoso-owner', 'claude')); Want = $null }
        @{ Case = 'off, set by the owner, removed by the owner through the claude app'; On = $false; Ev = @(@('labeled', 'contoso-owner', ''), @('unlabeled', 'contoso-owner', 'claude')); Want = $null }
        @{ Case = 'off, set by the owner through the app, removed by the owner through the app'; On = $false; Ev = @(@('labeled', 'contoso-owner', 'claude'), @('unlabeled', 'contoso-owner', 'claude')); Want = $false }
        @{ Case = 'off, removed through the app, then set and removed by the owner directly'; On = $false; Ev = @(@('labeled', 'contoso-owner', ''), @('unlabeled', 'contoso-owner', 'claude'), @('labeled', 'contoso-owner', ''), @('unlabeled', 'contoso-owner', '')); Want = $false }
    ) {
        $answers = New-SfTestAnswers
        if ($Ev.Count -and $Ev[0] -is [string]) { $Ev = @(, $Ev) }
        $events = for ($i = 0; $i -lt $Ev.Count; $i++) {
            New-SfTestEvent -Kind $Ev[$i][0] -Label 'factory:paused' -Id (50000000000 + $i) -Login $Ev[$i][1] -At ('2026-11-29T02:0{0}:00Z' -f $i) -App $Ev[$i][2]
        }
        Set-SfTestControl -Answers $answers -Labels $(if ($On) { @('factory:paused') } else { @() }) -Events @($events)
        $proof = Invoke-SfTestProof $answers
        if ($null -eq $Want) { $proof.factoryPaused | Should -BeNullOrEmpty } else { $proof.factoryPaused | Should -BeExactly $Want }
    }

    It 'gives null when an event of the label has no performed_via_github_app field, which every recorded event has' {
        $control = ConvertFrom-Json -InputObject $script:controlText -AsHashtable
        foreach ($e in $control.controlIssue.events[0]) { $e.Contains('performed_via_github_app') | Should -BeTrue }
        $answers = New-SfTestAnswers
        $odd = New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001
        $odd.Remove('performed_via_github_app')
        Set-SfTestControl -Answers $answers -Labels @('factory:paused') -Events @(, $odd)
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        $proof.mergingStoppedForRelease | Should -BeExactly $false
    }

    It 'compares the owner login with its case' {
        $answers = New-SfTestAnswers
        Set-SfTestControl -Answers $answers -Labels @('factory:paused') -Events @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001 -Login 'Contoso-Owner')
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty
    }

    It 'reads the control issue that main''s settings name, and no control issue when they name none' {
        $answers = New-SfTestAnswers
        $null = Invoke-SfTestProof $answers
        @($script:calls | Where-Object Key -EQ $script:keys.controlEvents).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.controlLabels).Count | Should -Be 1

        $settings = Get-SfTestSettings $answers
        $settings.controlIssue = $null
        Set-SfTestSettings -Answers $answers -Settings $settings
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        $proof.mergingStoppedForRelease | Should -BeNullOrEmpty
        @($script:calls | Where-Object { $_.Key -like "$script:repo/issues/8/*" }).Count | Should -Be 0

        $settings.controlIssue = 9
        Set-SfTestSettings -Answers $answers -Settings $settings
        $answers["$script:repo/issues/9/labels?per_page=100"] = @(, @(@{ name = 'factory:paused'; color = 'b60205' }))
        $answers["$script:repo/issues/9/events?per_page=100"] = @(, @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001))
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeExactly $true
        @($script:calls | Where-Object { $_.Key -like "$script:repo/issues/8/*" }).Count | Should -Be 0
    }

    It 'gives null for both when the control issue answer is for another issue than main''s settings name' {
        $answers = InModuleScope SoftwareFactory -Parameters @{ rec = (New-SfTestAnswers) } {
            param($rec)
            $script:rec = $rec
            Mock Invoke-SfGitHubRest {
                $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
                $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
                if (-not $script:rec.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
                if ($Paginate) { return @(foreach ($page in $script:rec[$key]) { foreach ($item in @($page)) { $item } }) }
                $script:rec[$key]
            }
            Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 16
        }
        $answers.controlIssue | Should -Be 8
        $good = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        $good.factoryPaused | Should -BeExactly $false
        $answers.controlIssue = 9
        $bad = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        $bad.factoryPaused | Should -BeNullOrEmpty
        $bad.mergingStoppedForRelease | Should -BeNullOrEmpty
    }

    It 'reads the events from every page: an owner''s label on page 1 removed by another account on page 2 is Not known' {
        $answers = New-SfTestAnswers
        Set-SfTestControl -Answers $answers -Labels @() -Events @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001)
        $answers[$script:keys.controlEvents] = @($answers[$script:keys.controlEvents]) + @(, @(New-SfTestEvent -Kind unlabeled -Label 'factory:paused' -Id 50000000002 -Login 'contoso-stranger' -At '2026-11-29T03:00:00Z'))
        @($answers[$script:keys.controlEvents]).Count | Should -Be 2 -Because 'the planted second page must apply'
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty
    }

    It 'gives null when an event is not in GitHub''s shape: <Case>' -ForEach @(
        # An event that could be of either label makes both Not known; an
        # event of factory:paused makes only the pause Not known.
        @{ Case = 'an event that is not an object'; Change = { param($e) 'labeled' }; Both = $true }
        @{ Case = 'a labeled event with no label name'; Change = { param($e) $e.label = $null; $e }; Both = $true }
        @{ Case = 'an event with no kind'; Change = { param($e) $e.Remove('event'); $e }; Both = $true }
        @{ Case = 'a labeled event of the pause with no time'; Change = { param($e) $e.Remove('created_at'); $e }; Both = $false }
        @{ Case = 'a labeled event of the pause with a time that is not a time'; Change = { param($e) $e.created_at = 'soon'; $e }; Both = $false }
        @{ Case = 'a labeled event of the pause with no id'; Change = { param($e) $e.id = 'x'; $e }; Both = $false }
    ) {
        $answers = New-SfTestAnswers
        $bad = & $Change (New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001)
        Set-SfTestControl -Answers $answers -Labels @() -Events @(, $bad)
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        if ($Both) { $proof.mergingStoppedForRelease | Should -BeNullOrEmpty } else { $proof.mergingStoppedForRelease | Should -BeExactly $false }
    }

    It 'reads a time given as text in GitHub''s form, as a time' {
        $answers = New-SfTestAnswers
        $first = New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000002 -At '2026-11-29T02:00:00Z'
        $later = New-SfTestEvent -Kind unlabeled -Label 'factory:paused' -Id 50000000001 -Login 'contoso-stranger' -At '2026-11-29T03:00:00Z'
        $first.created_at = '2026-11-29T02:00:00Z'
        $later.created_at = '2026-11-29T03:00:00Z'
        Set-SfTestControl -Answers $answers -Labels @() -Events @($first, $later)
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty -Because 'the later removal by another account must be read as later, whatever the ids say'
    }

    It 'gives null for both when a label of the control issue has no name' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.controlLabels] = @(, @(@{ color = 'b60205' }))
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        $proof.mergingStoppedForRelease | Should -BeNullOrEmpty
    }

    It 'reads the recorded events of the sandbox: two labels set two times, neither of them a factory label' {
        # The recorded issue has probe:lock-a and probe:lock-b on it. Named
        # as the control labels, both are on and set by the recorded owner.
        $answers = New-SfTestAnswers
        $control = ConvertFrom-Json -InputObject $script:controlText -AsHashtable
        @($control.controlIssue.events[0] | Where-Object { $_.event -eq 'labeled' }).Count | Should -Be 4
        foreach ($page in $answers[$script:keys.controlEvents]) { foreach ($e in $page) { if ($e.label) { $e.label.name = $e.label.name -replace '^probe:lock-a$', 'factory:paused' -replace '^probe:lock-b$', 'factory:release-stop' } } }
        $answers[$script:keys.controlLabels] = @(, @(@{ name = 'factory:paused' }, @{ name = 'factory:release-stop' }))
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeExactly $true
        $proof.mergingStoppedForRelease | Should -BeExactly $true
    }
}

Describe 'the merge proof: the version of the item (SF-MERGE-PROOF-2)' {

    It 'reads the job ticket, then the item file it names at the head of main, never at the head commit' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        @($script:calls | Where-Object Key -EQ $script:keys.jobIssue).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.itemFile).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ ('{0}/contents/{1}?ref={2}' -f $script:repo, $script:itemPath, $script:head)).Count | Should -Be 0
    }

    It 'gives <Want> for an item file with <Case>' -ForEach @(
        @{ Case = 'the version in work'; Text = "# X-1: x`n`n> **Version** | 1.1.2 |`n"; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'a later version'; Text = "# X-1: x`n`n> **Version** | 1.2.0 |`n"; Want = '{"hasVersion":true,"itemVersion":"1.2.0","versionInWork":"1.1.2"}' }
        @{ Case = 'a version line with CRLF and spaces'; Text = "# X-1: x`r`n`r`n> **Version** |  1.1.2  |  `r`n"; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'no version line'; Text = "# X-1: x`n`n**OPEN.**`n"; Want = '{"hasVersion":false}' }
        @{ Case = 'a version line only inside a fenced block'; Text = "# X-1: x`n`n``````markdown`n> **Version** | 9.9.9 |`n```````n"; Want = '{"hasVersion":false}' }
        @{ Case = 'a fenced example and a real version line'; Text = "# X-1: x`n`n``````markdown`n> **Version** | 9.9.9 |`n```````n`n> **Version** | 1.1.2 |`n"; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'two version lines'; Text = "> **Version** | 1.1.2 |`n> **Version** | 1.2.0 |`n"; Want = 'null' }
        @{ Case = 'the same version line two times'; Text = "> **Version** | 1.1.2 |`n> **Version** | 1.1.2 |`n"; Want = 'null' }
        @{ Case = 'a version that is not x.y.z'; Text = "> **Version** | 1.2 |`n"; Want = 'null' }
        @{ Case = 'the word none as the version'; Text = "> **Version** | none |`n"; Want = 'null' }
        @{ Case = 'an empty version'; Text = "> **Version** |  |`n"; Want = 'null' }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestItemText -Answers $answers -Text $Text
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly $Want
    }

    It 'the guard <Outcome> an item of version <Item> while the factory works on <InWork>' -ForEach @(
        @{ Item = '1.1.2'; InWork = '1.1.2'; Outcome = 'allows'; Want = '' }
        @{ Item = '1.2.0'; InWork = '1.1.2'; Outcome = 'refuses'; Want = 'version:refused' }
        # SF-GUARD-VERSION-NONE-1 gives this case its own refusal sentence.
        @{ Item = '1.2.0'; InWork = $null; Outcome = 'refuses as Not known'; Want = 'version:notKnown' }
    ) {
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.versionInWork = $InWork
        Set-SfTestSettings -Answers $answers -Settings $settings
        Set-SfTestItemText -Answers $answers -Text "# X-1: x`n`n> **Version** | $Item |`n"
        $proof = Invoke-SfTestProof $answers
        $proof.version.versionInWork | Should -Be $InWork
        (Get-SfTestReasonKey (Invoke-SfTestGuardOn $proof)) -join ', ' | Should -BeExactly $Want
    }

    It 'gives no version, and the guard allows, for an item with no version while no version is in work' {
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.versionInWork = $null
        Set-SfTestSettings -Answers $answers -Settings $settings
        $proof = Invoke-SfTestProof $answers
        (ConvertTo-Json $proof.version -Compress) | Should -BeExactly '{"hasVersion":false}'
        (Invoke-SfTestGuardOn $proof).decision | Should -Be 'allow'
    }

    It 'gives a null version, and reads no item file, when the job ticket text <Case>' -ForEach @(
        @{ Case = 'names no item file'; Body = 'Job ticket for **X-1**.' }
        @{ Case = 'names two item files'; Body = 'The item file is `docs/backlog/x-1-a.md`. See also `docs/backlog/x-2-b.md`.' }
        @{ Case = 'is empty'; Body = $null }
        @{ Case = 'names a file in a folder under docs/backlog'; Body = 'The item file is `docs/backlog/old/x-1-a.md`.' }
        @{ Case = 'names a docs/backlog folder inside another folder'; Body = 'The item file is `other/docs/backlog/x-1-a.md`.' }
        @{ Case = 'names a file whose name goes on after .md'; Body = 'The item file is `docs/backlog/x-1-a.md.bak`.' }
    ) {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = $Body
        $proof = Invoke-SfTestProof $answers
        $proof.version | Should -BeNullOrEmpty
        @($script:calls | Where-Object { $_.Key -like "*/contents/docs/backlog/*" }).Count | Should -Be 0
    }

    It 'reads one item file when the job ticket names the same file two times' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = "Item: ``$script:itemPath``. The item file is the spec: $script:itemPath."
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly '{"hasVersion":false}'
    }

    It 'reads the item file a sentence names with a full stop after it' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = "The item file is the spec: $script:itemPath."
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly '{"hasVersion":false}'
    }

    It 'gives a null version when the item file answer is for another path than the job ticket names' {
        $answers = InModuleScope SoftwareFactory -Parameters @{ rec = (New-SfTestAnswers); k = $script:keys } {
            param($rec, $k)
            $script:rec = $rec
            Mock Invoke-SfGitHubRest {
                $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
                $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
                if (-not $script:rec.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
                if ($Paginate) { return @(foreach ($page in $script:rec[$key]) { foreach ($item in @($page)) { $item } }) }
                $script:rec[$key]
            }
            Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 16
        }
        $answers.itemFile.path | Should -BeExactly $script:itemPath
        $good = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        (ConvertTo-Json $good.version -Compress) | Should -BeExactly '{"hasVersion":false}'
        $answers.itemFile.path = 'docs/backlog/x-9-other.md'
        $bad = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        $bad.version | Should -BeNullOrEmpty
    }

    It 'gives <Want> when the pull request <Case> the item file the job ticket names (SF-JOB-TICKET-ITEM-PATH-1)' -ForEach @(
        @{ Case = 'changes'; Status = 'modified'; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'adds'; Status = 'added'; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'renames'; Status = 'renamed'; Want = 'null' }
        @{ Case = 'removes'; Status = 'removed'; Want = 'null' }
        @{ Case = 'does not change'; Status = $null; Want = 'null' }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestItemText -Answers $answers -Text "# X-1: x`n`n> **Version** | 1.1.2 |`n"
        $entry = @($answers[$script:keys.files][0] | Where-Object { $_.filename -eq $script:itemPath })
        $entry.Count | Should -Be 1 -Because 'the recorded pull request changes its item file'
        if ($Status) { $entry[0].status = $Status } else { $entry[0].filename = 'docs/backlog/x-9-other.md' }
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly $Want
    }

    It 'gives a null version when the job ticket text was edited to name an item file the pull request does not change' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = 'The item file is the spec: `docs/backlog/x-9-other.md`.'
        $answers["$script:repo/contents/docs/backlog/x-9-other.md?ref=$script:mainHead"] = New-SfTestContent -Path 'docs/backlog/x-9-other.md' -Text "# X-9: x`n"
        (Invoke-SfTestProof $answers).version | Should -BeNullOrEmpty
    }

    It 'gives a null version when the list of changed files is not whole' {
        $answers = New-SfTestAnswers
        Set-SfTestItemText -Answers $answers -Text "# X-1: x`n`n> **Version** | 1.1.2 |`n"
        $answers[$script:keys.pull].changed_files = 4
        $proof = Invoke-SfTestProof $answers
        $proof.changedFiles | Should -BeNullOrEmpty
        $proof.version | Should -BeNullOrEmpty
    }

    It 'gives a null version when main does not hold the item file' {
        $answers = New-SfTestAnswers
        $answers.Remove($script:keys.itemFile)
        (Invoke-SfTestProof $answers).version | Should -BeNullOrEmpty
    }

    It 'reads the item file of the job ticket it is given' {
        $answers = New-SfTestAnswers
        $answers["$script:repo/issues/15"] = $answers[$script:keys.jobIssue]
        $answers.Remove($script:keys.jobIssue)
        $null = Invoke-SfTestProof $answers -JobIssue 15
        @($script:calls | Where-Object Key -EQ "$script:repo/issues/15").Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.itemFile).Count | Should -Be 1
    }
}

Describe 'the merge proof: the layer-2 scan need is a rule on the changed paths (SF-MERGE-PROOF-2)' {

    It 'gives <Want> when main''s layer-2 scan paths are <Paths>' -ForEach @(
        @{ Paths = @('src/**'); Want = $true }
        @{ Paths = @('infra/**'); Want = $false }
        @{ Paths = @(); Want = $false }
        @{ Paths = @('docs/backlog/*.md'); Want = $true }
    ) {
        $answers = New-SfTestAnswers
        $settings = Get-SfTestSettings $answers
        $settings.risk.layer2ScanPaths = @($Paths)
        Set-SfTestSettings -Answers $answers -Settings $settings
        (Invoke-SfTestProof $answers).layer2ScanNeeded | Should -BeExactly $Want
    }

    It 'gives true for the old path of a renamed file, and the guard asks for the scan record' {
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.risk.layer2ScanPaths = @('legacy/**')
        Set-SfTestSettings -Answers $answers -Settings $settings
        $answers[$script:keys.files][0][1].previous_filename = 'legacy/Format-SbDuration.ps1'
        $proof = Invoke-SfTestProof $answers
        $proof.layer2ScanNeeded | Should -BeExactly $true
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'layer2Scan').text | Should -BeExactly 'Layer-2 scan: the job needs a layer-2 scan, and no scan record is on record.'
    }

    It 'gives null when the pull request changes no file' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.files] = @(, @())
        $answers[$script:keys.pull].changed_files = 0
        $proof = Invoke-SfTestProof $answers
        @($proof.changedFiles).Count | Should -Be 0
        $proof.layer2ScanNeeded | Should -BeNullOrEmpty
    }
}
