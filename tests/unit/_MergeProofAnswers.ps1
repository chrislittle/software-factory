# The recorded sandbox answers of the merge proof, and the helpers that change
# them (SF-MERGE-PROOF-1, SF-MERGE-PROOF-2). Moved here from
# tests/unit/MergeProof.Tests.ps1 by SF-MERGE-COMMAND-1, so that the merge
# command's tests start from the same REAL answers: one set of recorded data,
# not two copies that can drift apart.
#
# Dot-source it in a BeforeAll, after $script:repoRoot is set. It sets the
# $script: values the helpers read. Not named *.Tests.ps1 on purpose: Pester
# discovers only test files.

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
# SF-CI-RESULT-READ-1: CI result is read from the jobs of each workflow run
# of the commit (the newest attempt), recorded 2026-12-11 for the same runs.
$script:q = 'filter=latest&per_page=100'
$script:headRunPull = 46220881008   # the pull_request run on the head
$script:headRunPush = 46220876406   # the push run on the head
$script:mainRun = 46233650999       # the push run on main
$script:keys = @{
    pull         = "$script:repo/pulls/16"
    files        = "$script:repo/pulls/16/files?per_page=100"
    branch       = "$script:repo/branches/main"
    compare      = "$script:repo/compare/$script:mainHead...$script:head"
    headJobsPull = "$script:repo/actions/runs/$script:headRunPull/jobs?$script:q"
    headJobsPush = "$script:repo/actions/runs/$script:headRunPush/jobs?$script:q"
    headRuns     = "$script:repo/actions/runs?head_sha=$script:head&per_page=100"
    mainJobs     = "$script:repo/actions/runs/$script:mainRun/jobs?$script:q"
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
    # SF-OWNER-LABEL-RULE-1: the issue events of the job ticket.
    jobEvents     = "$script:repo/issues/16/events?per_page=100"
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
        recorded at version 1; they are written here as version 3, with
        the three fields SF-MERGE-PROOF-2 added: the recorded owner, the
        control issue 8 and the version in work 1.1.2. Nothing else in
        them changes. Version 3 (SF-FAIL-BEFORE-PASS-AFTER-1) adds no
        required field.
    #>
    $answers = (ConvertFrom-Json -InputObject $script:fixtureText -AsHashtable).answers
    $control = ConvertFrom-Json -InputObject $script:controlText -AsHashtable
    $answers[$script:keys.jobIssue] = $control.jobIssue
    # The events of issue 16 were not recorded; the recorded issue has no
    # label, so the list here has no label event (SF-OWNER-LABEL-RULE-1).
    $answers[$script:keys.jobEvents] = @(, @())
    $answers[$script:keys.controlLabels] = $control.controlIssue.labels
    $answers[$script:keys.controlEvents] = $control.controlIssue.events
    $answers[$script:keys.itemFile] = $control.itemFile
    $settings = ConvertFrom-Json -InputObject ([System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($answers[$script:keys.settings].content))) -AsHashtable
    if ($settings.schemaVersion -ne 1) { throw 'The recorded settings are no longer version 1: change this helper.' }
    $settings.schemaVersion = 3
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
    <#
        Main's settings trust the routine (contoso-owner through claude) as
        reviewer and security reviewer, the owner by hand for the layer-2
        scan record, and a GitHub App of its own for the test record
        (SF-FAIL-BEFORE-PASS-AFTER-1). They have a testRecord section with no
        list, so the test record check is on and every job needs a record.
    #>
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)
    $settings = Get-SfTestSettings $Answers
    $settings.testRecord = @{}
    $settings.trustedSources = @(
        @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        @{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        @{ kind = 'securityReviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
        @{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null }
        @{ kind = 'testRecord'; login = 'contoso-test-runner[bot]'; performedViaGitHubApp = 'contoso-test-runner' }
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
    <#
        A record comment in the form design section 5 gives, with a footer
        after it as Claude Code adds one. -Base: the base commit that the
        record line of a test record names (SF-FAIL-BEFORE-PASS-AFTER-1).
        -Gaming: the whole gaming line, as the reviewer writes it
        (SF-GAMING-REVIEW-1), for example 'Gaming: solves the problem'. It
        goes on a line of its own, as the reviewer templates say.
    #>
    param([Parameter(Mandatory)][string]$Verdict, [Parameter(Mandatory)][string]$Kind, [Parameter(Mandatory)][string]$Commit, [string]$Base, [string]$Gaming)
    $baseWords = if ($Base) { " base=$Base" } else { '' }
    $gamingWords = if ($Gaming) { "$Gaming`n" } else { '' }
    "Verdict: $Verdict`n`n${gamingWords}One line for each finding.`n<!-- software-factory:record kind=$Kind commit=$Commit$baseWords -->`n`n---`nA footer that Claude Code adds."
}

function New-SfTestRunnerComment {
    <# A test record comment from the trusted test record source of Set-SfTestTrusted. #>
    param([Parameter(Mandatory)][long]$Id, [Parameter(Mandatory)][string]$Verdict, [Parameter(Mandatory)][string]$Commit, [string]$Base)
    New-SfTestComment -Id $Id -Login 'contoso-test-runner[bot]' -App 'contoso-test-runner' -Body (New-SfTestRecordBody -Verdict $Verdict -Kind testRecord -Commit $Commit -Base $Base)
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
        prove passes: main is merged in, a trusted reviewer said SHIP on the
        head commit, and the trusted test record source said PROVEN for the
        head commit and the merge base (SF-FAIL-BEFORE-PASS-AFTER-1).
    #>
    $answers = New-SfTestAnswers
    $answers[$script:keys.compare].merge_base_commit.sha = $script:mainHead
    Set-SfTestTrusted $answers
    Add-SfTestComment $answers @(
        New-SfTestComment -Id 9000000001 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
        New-SfTestRunnerComment -Id 9000000002 -Verdict PROVEN -Commit $script:head -Base $script:mainHead)
    $answers
}
