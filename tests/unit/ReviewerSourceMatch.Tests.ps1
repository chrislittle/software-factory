#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-REVIEWER-SOURCE-MATCH-1 (design section 5, Where each reviewer posts
# from): the place where a reviewer runs decides how GitHub shows its
# comment, and its verdict counts only when that matches a trusted source of
# its kind. The install's report (Your actions) and the readiness check say
# when the two do not match, from one rule (Get-SfReviewerSourceMatch).
#
# The shape of a comment of each place is written here by hand, from the
# measurements, and never read from the code under test:
# - the PC: the owner's login, performed_via_github_app null (measured
#   2026-11-29, SF-BUILDER-SOURCE-1);
# - Anthropic's cloud: the owner's login, performed_via_github_app claude
#   (measured 2026-11-29 on a cloud scheduled task, SF-ROUTINE-PROBES-1).
# The verdict comments go through the real record reader (Get-SfJobRecord),
# so the report and the reader are held to each other.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:head = 'c3' * 20
    $script:shapes = @{ 'pc' = $null; 'anthropic-cloud' = @{ slug = 'claude' } }
    $script:cloudReviewers = @('claude-cloud-reviewer', 'claude-cloud-security-reviewer')
    $script:pcReviewers = @('claude-reviewer', 'claude-security-reviewer')
    $script:pcWarning = 'Do not add that account with no GitHub App as a trusted source: a builder on the PC posts the same way.'

    function New-SfMatchTarget {
        param([hashtable]$Files = @{ 'README.md' = "# App`n" }, [string]$Login = 'contoso-owner')
        @{
            repository = 'contoso/app'; defaultBranch = 'main'; private = $true; hasCommits = $true; paths = @($Files.Keys); files = $Files; blobs = @{}
            labels = @(); issues = @(@{ number = 2; title = 'Factory control'; author = $Login; labels = @() }); openBootstrapPullRequest = $null
            bootstrapBranches = @(); ghLogin = $Login
        }
    }
    function Get-SfMatchPlan {
        <# The install's plan. -Coordinator chooses the coordinator host. #>
        param([hashtable]$Target = (New-SfMatchTarget), [string]$Choice = 'claude', [string]$Coordinator = 'github-actions-coordinator', [string[]]$Accept = $script:cloudReviewers)
        InModuleScope SoftwareFactory -Parameters @{ t = $Target; c = $Choice; a = @($Accept) + @($Coordinator) } {
            param($t, $c, $a)
            $text = "@{ ModuleVersion = '0.1.0' }`n"
            $source = @{ State = 'ok'; Reason = ''; Commit = ('a' * 40); MainRef = 'origin/main'; Files = @(@{ path = 'src/SoftwareFactory/SoftwareFactory.psd1'; text = $text; blob = (Get-SfGitBlobId -Text $text) }); Recorded = $null }
            $plan = New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'not-found' } -Owner @{ tools = $c; acceptUnproven = @($a) } -FactorySource $source
            if ($plan.Stop) { throw "The plan stopped: $($plan.StopReasons -join ' ')" }
            $plan
        }
    }
    function Get-SfPlanText { param($Plan, [string]$Path) @($Plan.Files | Where-Object path -CEQ $Path)[0].text }
    function New-SfRegistryText {
        <# A registry of the catalogue's entries with only -On set on for the reviewer roles. -RunsOn moves an entry to another place. #>
        param([string[]]$On, [hashtable]$RunsOn = @{})
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json')) | ConvertFrom-Json -AsHashtable
        foreach ($e in $doc['workTypes']) {
            $e.Remove('needs'); $e.Remove('agentFile'); $e.Remove('measuredBy')
            if (@($e['roles'] | Where-Object { $_ -cin 'reviewer', 'security-reviewer' }).Count) { $e['on'] = $On -ccontains $e['key'] }
            if ($e['on'] -and $e['proof'] -ceq 'to-prove') { $e['ownerAcceptsUnproven'] = $true }
            if ($e['proof'] -ceq 'not-built') { $e['on'] = $false }
            if ($RunsOn.ContainsKey($e['key'])) { $e['runsOn'] = $RunsOn[$e['key']] }
        }
        ConvertTo-Json $doc -Depth 20
    }
    function New-SfSource { param([string]$Kind, [string]$Login = 'contoso-owner', [AllowNull()][object]$App = 'claude') @{ kind = $Kind; login = $Login; performedViaGitHubApp = $App } }
    function New-SfBothSources { param([string]$Login = 'contoso-owner', [AllowNull()][object]$App = 'claude') foreach ($k in 'reviewer', 'securityReviewer') { New-SfSource -Kind $k -Login $Login -App $App } }
    function New-SfSettingsText {
        param([AllowEmptyCollection()][object[]]$Sources, [string[]]$Owners = @('contoso-owner'))
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        $doc['trustedSources'] = @($Sources); $doc['owners'] = @($Owners)
        ConvertTo-Json $doc -Depth 20
    }
    function Get-SfMatch {
        <# The rule under test, on documents that went through the factory's readers. $null text: not read. #>
        param([AllowNull()][object]$RegistryText, [AllowNull()][object]$SettingsText)
        InModuleScope SoftwareFactory -Parameters @{ r = $RegistryText; s = $SettingsText } {
            param($r, $s)
            $registry = $null; $settings = $null
            if ($r) { $read = ConvertFrom-SfWorkTypeRegistry -Json $r; if ($read.Result -ne 'ok') { throw $read.Reason }; $registry = $read.Registry }
            if ($s) { $settings = Read-SfTargetSettings -Json $s }
            Get-SfReviewerSourceMatch -Registry $registry -Settings $settings
        }
    }
    function Get-SfSourceLine {
        param([AllowNull()][object]$RegistryText, [AllowNull()][object]$SettingsText)
        $m = Get-SfMatch $RegistryText $SettingsText
        InModuleScope SoftwareFactory -Parameters @{ m = $m } { param($m) Get-SfReviewerSourceLine -Match $m }
    }
    function Test-SfVerdictCounts {
        <# True when the real record reader takes a verdict comment with this login and GitHub App. #>
        param([string]$SettingsText, [string]$Kind, [string]$Login, [AllowNull()][object]$Via)
        InModuleScope SoftwareFactory -Parameters @{ s = $SettingsText; k = $Kind; l = $Login; v = $Via; h = $script:head } {
            param($s, $k, $l, $v, $h)
            $word = if ($k -ceq 'reviewer') { 'SHIP' } else { 'CLEAN' }
            $made = ConvertTo-SfRecordComment -Kind $k -Report "Verdict: $word`nGaming: solves the problem" -RecordLine (New-SfRecordLine -Kind $k -Commit $h)
            if (-not $made.Body) { throw $made.Problem }
            $comment = @{ id = 9; user = @{ login = $l }; performed_via_github_app = $v; body = $made.Body; created_at = '2026-12-28T10:00:00Z'; updated_at = '2026-12-28T10:00:00Z'; html_url = 'https://example.com/9' }
            $record = Get-SfJobRecord -Comments @($comment) -TrustedSources @((Read-SfTargetSettings -Json $s).trustedSources) -Kind $k -HeadCommit $h
            if ($null -eq $record) { throw 'The record is Not known.' }
            [bool]$record.found
        }
    }
    function Get-SfMismatchAction { param($Plan) @($Plan.YourActions | Where-Object { $_ -match 'needs? (its|their) verdict' -or $_ -match 'not known if a verdict' }) }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the install with -Tools claude: the report and the record reader agree' {

    It 'with the <Coordinator>, a verdict from each place that is on by default counts, and Your actions has no mismatch line' -ForEach @(
        @{ Coordinator = 'github-actions-coordinator' }
        @{ Coordinator = 'routines-coordinator' }
    ) {
        $plan = Get-SfMatchPlan -Coordinator $Coordinator
        $settings = Get-SfPlanText $plan '.factory/settings.json'
        $registry = Get-SfPlanText $plan '.factory/work-types.json'
        $on = @(($registry | ConvertFrom-Json -AsHashtable)['workTypes'] | Where-Object { $_['on'] -and @($_['roles'] | Where-Object { $_ -cin 'reviewer', 'security-reviewer' }).Count })
        @($on | ForEach-Object key | Sort-Object) | Should -Be $script:cloudReviewers
        foreach ($entry in $on) {
            $script:shapes.ContainsKey($entry['runsOn']) | Should -BeTrue -Because "the shape of a comment from $($entry['runsOn']) is measured"
            $kind = if ($entry['roles'] -ccontains 'reviewer') { 'reviewer' } else { 'securityReviewer' }
            Test-SfVerdictCounts $settings $kind 'contoso-owner' $script:shapes[$entry['runsOn']] | Should -BeTrue -Because $entry['key']
        }
        Get-SfMismatchAction $plan | Should -BeNullOrEmpty
        @($plan.YourActions | Where-Object { $_ -match 'While you press merge, this works' }).Count | Should -Be 1
        (Get-SfSourceLine $registry $settings).Result | Should -Be 'Passed'
    }

    It 'with the PC reviewers on beside them, a verdict from the PC does not count, and Your actions says so and names only the PC reviewers' {
        $plan = Get-SfMatchPlan -Accept ($script:cloudReviewers + $script:pcReviewers)
        $settings = Get-SfPlanText $plan '.factory/settings.json'
        foreach ($kind in 'reviewer', 'securityReviewer') { Test-SfVerdictCounts $settings $kind 'contoso-owner' $script:shapes['pc'] | Should -BeFalse }
        $said = @(Get-SfMismatchAction $plan)
        $said | Should -BeExactly @((@(
                    'The Claude reviewer and the Claude security reviewer run on the PC. A comment from there carries contoso-owner with no GitHub App.'
                    'For the reviewer and the security reviewer, the settings file trusts only contoso-owner through the GitHub App claude.'
                    'The two do not match, so no verdict from there counts. A job that needs their verdict does not merge.'
                    'The PC command does not start them.'
                    $script:pcWarning
                    'Another work type that is on fills each role and matches its source. The coordinator starts the first one of each role in the registry. Set the Claude reviewer and the Claude security reviewer off in .factory/work-types.json.'
                ) -join ' '))
        # The line about the shared account no longer says that this works.
        @($plan.YourActions | Where-Object { $_ -match 'this works' }).Count | Should -Be 0
        @($plan.YourActions | Where-Object { $_ -match 'which a builder, the coordinator or the decider also uses\. While you press merge, the guard does not refuse that account\.' }).Count | Should -Be 1
        # The pull request that the owner merges says it too.
        $plan.PullRequest.body | Should -Match 'run on the PC\. A comment from there carries contoso-owner with no GitHub App'
    }

    It 'an older target with only the PC reviewers on, whose files the install keeps: Your actions says it, and says to start no job' {
        $files = @{ 'README.md' = "# A`n"; '.factory/work-types.json' = (New-SfRegistryText -On $script:pcReviewers); '.factory/settings.json' = (New-SfSettingsText -Sources (New-SfBothSources)) }
        $plan = Get-SfMatchPlan -Target (New-SfMatchTarget -Files $files)
        Get-SfPlanText $plan '.factory/work-types.json' | Should -BeNullOrEmpty -Because 'the install keeps the registry of the target'
        $said = @(Get-SfMismatchAction $plan)
        $said.Count | Should -Be 1
        $said[0] | Should -Match 'Start no job that needs their verdict until the place and the trusted source match\. The factory has no reviewer yet that posts as a GitHub App of its own \(SF-REVIEWER-APP-1\)\. Where a reviewer runs is the owner''s decision \(SF-REVIEWERS-OFF-PC-1\)\.$'
        $said[0] | Should -Not -Match 'Set the'
    }

    It 'with -Tools copilot, Your actions asks for the sources once, and never says that a Copilot reviewer matches' {
        $plan = Get-SfMatchPlan -Choice 'copilot' -Accept @('copilot-code-review', 'copilot-coding-agent', 'copilot-cli-pc-builder', 'code-scanning-release-scan')
        @($plan.YourActions | Where-Object { $_ -match '^Add trusted sources for the reviewer and the security reviewer' }).Count | Should -Be 1
        Get-SfMismatchAction $plan | Should -BeNullOrEmpty -Because 'the line above says it already'
        $line = Get-SfSourceLine (Get-SfPlanText $plan '.factory/work-types.json') (Get-SfPlanText $plan '.factory/settings.json')
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match '^The settings file has no trusted source for the reviewer, so no verdict of the Copilot code review at Max counts\.'
    }

    It 'a target with a reviewer source and no security reviewer source: Your actions names the security reviewer' {
        $files = @{ 'README.md' = "# A`n"; '.factory/work-types.json' = (New-SfRegistryText -On $script:cloudReviewers); '.factory/settings.json' = (New-SfSettingsText -Sources @(New-SfSource 'reviewer')) }
        $said = @(Get-SfMismatchAction (Get-SfMatchPlan -Target (New-SfMatchTarget -Files $files)))
        $said.Count | Should -Be 1
        $said[0] | Should -Match '^The settings file has no trusted source for the security reviewer, so no verdict of the Claude cloud security reviewer counts\.'
    }
}

Describe 'the rule agrees with the record reader for each place and each source' {

    It 'place <Place>, source <Login> through <App>: <Want>' -ForEach @(
        @{ Place = 'anthropic-cloud'; Login = 'contoso-owner'; App = 'claude'; Want = 'match' }
        @{ Place = 'anthropic-cloud'; Login = 'contoso-owner'; App = $null; Want = 'no-match' }
        @{ Place = 'anthropic-cloud'; Login = 'contoso-owner'; App = 'Claude-x'.ToLowerInvariant(); Want = 'no-match' }
        # SF-REVIEWER-APP-1: a source with a GitHub App of its own. No part of
        # the factory posts as it yet, so the reviewer's comment does not match.
        @{ Place = 'anthropic-cloud'; Login = 'contoso-review[bot]'; App = 'contoso-review'; Want = 'no-match' }
        @{ Place = 'anthropic-cloud'; Login = 'claude[bot]'; App = 'claude'; Want = 'no-match' }
        @{ Place = 'pc'; Login = 'contoso-owner'; App = 'claude'; Want = 'no-match' }
        @{ Place = 'pc'; Login = 'contoso-review[bot]'; App = 'contoso-review'; Want = 'no-match' }
        # A source that the factory never advises: when it is there, the
        # verdict counts, and the line Reviewer identity says who shares it.
        @{ Place = 'pc'; Login = 'contoso-owner'; App = $null; Want = 'match' }
    ) {
        $settings = New-SfSettingsText -Sources (New-SfBothSources -Login $Login -App $App)
        $registry = New-SfRegistryText -On $script:cloudReviewers -RunsOn @{ 'claude-cloud-reviewer' = $Place; 'claude-cloud-security-reviewer' = $Place }
        $match = Get-SfMatch $registry $settings
        $match.Read | Should -BeTrue
        @($match.Items).Count | Should -Be 2
        foreach ($item in $match.Items) {
            $item.Result | Should -BeExactly $Want -Because $item.Kind
            Test-SfVerdictCounts $settings $item.Kind 'contoso-owner' $script:shapes[$Place] | Should -Be ($Want -ceq 'match') -Because "the reader for $($item.Kind)"
        }
    }

    It 'the PC command starts a PC reviewer exactly when the rule says match (<Name>)' -ForEach @(
        @{ Name = 'the source of the bootstrap'; App = 'claude' }
        @{ Name = 'a source with no GitHub App'; App = $null }
    ) {
        $settings = New-SfSettingsText -Sources (New-SfBothSources -App $App)
        $item = @((Get-SfMatch (New-SfRegistryText -On $script:pcReviewers) $settings).Items | Where-Object Kind -CEQ 'reviewer')[0]
        $starts = InModuleScope SoftwareFactory -Parameters @{ s = $settings } { param($s) $x = Read-SfTargetSettings -Json $s; Test-SfPcPosterCounts -Login 'contoso-owner' -Kind 'reviewer' -TrustedSources @($x.trustedSources) -Owners @($x.owners) }
        ($item.Result -ceq 'match') | Should -Be $starts
    }

    It 'a reviewer in the place <Place> is Not known with a source of its kind, never a match' -ForEach @(
        @{ Place = 'github-hosted-runner'; Words = 'runs on a GitHub-hosted runner' }
        @{ Place = 'azure-functions'; Words = 'runs in the Azure Functions app' }
        @{ Place = 'owner-session'; Words = "runs in the owner's own session" }
        @{ Place = 'to-prove'; Words = 'has no proven place' }
    ) {
        $registry = New-SfRegistryText -On $script:cloudReviewers -RunsOn @{ 'claude-cloud-reviewer' = $Place }
        foreach ($app in 'claude', $null) {
            $settings = New-SfSettingsText -Sources (New-SfBothSources -App $app)
            @((Get-SfMatch $registry $settings).Items | Where-Object Kind -CEQ 'reviewer')[0].Result | Should -BeExactly 'not-known'
        }
        $line = Get-SfSourceLine $registry (New-SfSettingsText -Sources (New-SfBothSources))
        $line.Result | Should -Be 'Not known'
        $line.Detail | Should -BeExactly "The Claude cloud reviewer $Words. No run has measured which account and which GitHub App a comment from there carries. So it is not known if a verdict from there counts. Start no job that needs its verdict until a run measures it."
    }

    It 'a place that is missing or that the rule does not know is Not known' {
        foreach ($place in $null, '', 'moon', 'PC') {
            $known = InModuleScope SoftwareFactory -Parameters @{ p = $place } { param($p) (Get-SfReviewerPlacePost -Place $p).Measured }
            $known | Should -BeFalse -Because "place '$place'"
        }
    }

    It 'reads each kind by its own source: a reviewer source alone does not cover the security reviewer' {
        $settings = New-SfSettingsText -Sources @((New-SfSource 'reviewer'), (New-SfSource 'securityReviewer' -App $null))
        $items = (Get-SfMatch (New-SfRegistryText -On $script:cloudReviewers) $settings).Items
        @($items | Where-Object Kind -CEQ 'reviewer')[0].Result | Should -BeExactly 'match'
        @($items | Where-Object Kind -CEQ 'securityReviewer')[0].Result | Should -BeExactly 'no-match'
    }

    It 'leaves out a reviewer that is off, and each work type that is no reviewer' {
        $items = @((Get-SfMatch (New-SfRegistryText -On @('claude-cloud-reviewer')) (New-SfSettingsText -Sources (New-SfBothSources))).Items)
        @($items | ForEach-Object Name) | Should -Be @('Claude cloud reviewer')
    }
}

Describe 'several owners and accounts' {

    It 'every owner has a source: match' {
        $settings = New-SfSettingsText -Owners 'contoso-owner', 'contoso-second' -Sources @(@(New-SfBothSources) + @(New-SfBothSources -Login 'contoso-second'))
        @((Get-SfMatch (New-SfRegistryText -On $script:cloudReviewers) $settings).Items | ForEach-Object Result | Sort-Object -Unique) | Should -Be @('match')
    }

    It 'only one of two owners has a source: Not known, and the words name the one account that counts' {
        $settings = New-SfSettingsText -Owners 'contoso-owner', 'contoso-second' -Sources (New-SfBothSources -Login 'contoso-second')
        $line = Get-SfSourceLine (New-SfRegistryText -On $script:cloudReviewers) $settings
        $line.Result | Should -Be 'Not known'
        $line.Detail | Should -BeExactly ('The Claude cloud reviewer and the Claude cloud security reviewer run in Anthropic''s cloud. A verdict from there counts only when it carries contoso-second through the GitHub App claude. ' +
            'The factory does not know which account posts there, so it is not known if a verdict from there counts. Make sure that contoso-second is the account that posts there.')
    }

    It 'a source on an account that is not in owners is Not known on the PC, as the PC can be signed in as it' {
        $settings = New-SfSettingsText -Sources (New-SfBothSources -Login 'contoso-second' -App $null)
        @((Get-SfMatch (New-SfRegistryText -On $script:pcReviewers) $settings).Items | ForEach-Object Result | Sort-Object -Unique) | Should -Be @('not-known')
        Test-SfVerdictCounts $settings 'reviewer' 'contoso-second' $null | Should -BeTrue
        Test-SfVerdictCounts $settings 'reviewer' 'contoso-owner' $null | Should -BeFalse
    }

    It 'no owner matches: the words name each owner' {
        $settings = New-SfSettingsText -Owners 'contoso-owner', 'contoso-second' -Sources (New-SfBothSources)
        (Get-SfSourceLine (New-SfRegistryText -On $script:pcReviewers) $settings).Detail | Should -Match 'A comment from there carries contoso-owner or contoso-second with no GitHub App\.'
    }
}

Describe 'the readiness line Reviewer source' {

    It 'is Not known when <What> was not read' -ForEach @(
        @{ What = 'the registry'; Registry = $false; Settings = $true; Words = 'The registry was not read.' }
        @{ What = 'the settings file'; Registry = $true; Settings = $false; Words = 'The settings file was not read.' }
    ) {
        $r = if ($Registry) { New-SfRegistryText -On $script:cloudReviewers } else { $null }
        $s = if ($Settings) { New-SfSettingsText -Sources (New-SfBothSources) } else { $null }
        $line = Get-SfSourceLine $r $s
        $line.Check | Should -BeExactly 'Reviewer source'
        $line.Result | Should -Be 'Not known'
        $line.Detail | Should -BeExactly $Words
    }

    It 'is Not known for a registry that did not come through its reader' {
        $m = InModuleScope SoftwareFactory -Parameters @{ s = (New-SfSettingsText -Sources (New-SfBothSources)) } { param($s) Get-SfReviewerSourceMatch -Registry @{ workTypes = @() } -Settings (Read-SfTargetSettings -Json $s) }
        $m.Read | Should -BeFalse
        # The words of Your actions are not empty for it: silence would read as a match.
        InModuleScope SoftwareFactory -Parameters @{ m = $m } { param($m) @(Get-SfReviewerSourceSentence -Match $m) } | Should -BeExactly @('It is not known if a verdict of each reviewer counts. The registry was not read.')
    }

    It 'is Missing, never Passed, when no reviewer is on (<Name>)' -ForEach @(
        @{ Name = 'none at all'; On = @() }
        @{ Name = 'only a security reviewer'; On = @('claude-cloud-security-reviewer') }
    ) {
        $line = Get-SfSourceLine (New-SfRegistryText -On $On) (New-SfSettingsText -Sources (New-SfBothSources))
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -BeExactly 'No reviewer is on in .factory/work-types.json, so no job gets a verdict.'
    }

    It 'is Passed when each matches, and says what it does not show' {
        (Get-SfSourceLine (New-SfRegistryText -On $script:cloudReviewers) (New-SfSettingsText -Sources (New-SfBothSources))) | ForEach-Object {
            $_.Result | Should -Be 'Passed'
            $_.Detail | Should -BeExactly 'The place and the trusted source match for the Claude cloud reviewer and the Claude cloud security reviewer. No sandbox run has measured a verdict of a reviewer from there yet. The line Reviewer identity says if a builder can post as the same account.'
        }
    }

    It 'is Missing when one of two reviewers matches, and names only the other' {
        $line = Get-SfSourceLine (New-SfRegistryText -On @('claude-reviewer', 'claude-cloud-reviewer')) (New-SfSettingsText -Sources (New-SfBothSources))
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match '^The Claude reviewer runs on the PC\.'
        $line.Detail | Should -Match 'The PC command does not start it\.'
        $line.Detail | Should -Match 'Set the Claude reviewer off in \.factory/work-types\.json\.$'
        $line.Detail | Should -Not -Match 'Claude cloud reviewer'
    }

    It 'does not say to set a reviewer off when the one that matches can get no work' {
        # On, to prove and not accepted: Test-SfWorkTypeUsable says no.
        $doc = (New-SfRegistryText -On @('claude-reviewer', 'claude-cloud-reviewer')) | ConvertFrom-Json -AsHashtable
        @($doc['workTypes'] | Where-Object { $_['key'] -ceq 'claude-cloud-reviewer' })[0]['ownerAcceptsUnproven'] = $false
        $line = Get-SfSourceLine (ConvertTo-Json $doc -Depth 20) (New-SfSettingsText -Sources (New-SfBothSources))
        $line.Detail | Should -Not -Match 'off in \.factory'
        $line.Detail | Should -Match 'Start no job that needs its verdict'
    }

    It 'does not say to set both PC reviewers off when only the role of one is filled by a reviewer that matches' {
        # Off, the job has no security reviewer at all.
        $line = Get-SfSourceLine (New-SfRegistryText -On @('claude-reviewer', 'claude-security-reviewer', 'claude-cloud-reviewer')) (New-SfSettingsText -Sources (New-SfBothSources))
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Not -Match 'off in \.factory'
        $line.Detail | Should -Match 'Start no job that needs their verdict'
    }

    It 'is Missing when one does not match and another is Not known, and says both' {
        $registry = New-SfRegistryText -On $script:pcReviewers -RunsOn @{ 'claude-reviewer' = 'to-prove' }
        $line = Get-SfSourceLine $registry (New-SfSettingsText -Sources (New-SfBothSources))
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'The Claude security reviewer runs on the PC\.'
        $line.Detail | Should -Match 'The Claude reviewer has no proven place\.'
    }

    It 'for a reviewer GitHub App as the source, says that no reviewer posts as it yet, and gives no advice to change the source' {
        $line = Get-SfSourceLine (New-SfRegistryText -On $script:cloudReviewers) (New-SfSettingsText -Sources (New-SfBothSources -Login 'contoso-review[bot]' -App 'contoso-review'))
        $line.Result | Should -Be 'Missing'
        $line.Detail | Should -Match 'the settings file trusts only contoso-review\[bot\] through the GitHub App contoso-review\.'
        $line.Detail | Should -Match 'The factory has no reviewer yet that posts as a GitHub App of its own \(SF-REVIEWER-APP-1\)\.$'
        $line.Detail | Should -Match 'A builder in Anthropic''s cloud posts the same way as this reviewer, so a source for that account does not prove who wrote a verdict\.'
        $line.Detail | Should -Not -Match 'SF-REVIEWERS-OFF-PC-1|PC command'
    }

    It 'never tells the owner to add a source' {
        foreach ($sources in @(New-SfBothSources), @(New-SfBothSources -App $null), @(New-SfSource 'reviewer' -Login 'contoso-second'), @()) {
            foreach ($on in $script:cloudReviewers, $script:pcReviewers) {
                (Get-SfSourceLine (New-SfRegistryText -On $on) (New-SfSettingsText -Sources $sources)).Detail | Should -Not -Match '(?<!not )\badd\b'
            }
        }
    }

    It 'the readiness check gives the line, from the files of the target' {
        foreach ($case in @(@{ On = $script:cloudReviewers; Want = 'Passed' }, @{ On = $script:pcReviewers; Want = 'Missing' })) {
            $t = New-SfMatchTarget -Files @{ 'README.md' = "# A`n"; '.factory/work-types.json' = (New-SfRegistryText -On $case.On); '.factory/settings.json' = (New-SfSettingsText -Sources (New-SfBothSources)) }
            $lines = @(InModuleScope SoftwareFactory -Parameters @{ t = $t } { param($t) Get-SfFactoryReadiness -Target $t } | Where-Object Check -CEQ 'Reviewer source')
            $lines.Count | Should -Be 1
            $lines[0].Result | Should -Be $case.Want
        }
    }
}

Describe 'the words and the rule of the design' {

    It 'the design has the table of where each reviewer posts from, and each row agrees with the rule' {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md'))
        $at = $text.IndexOf('**Where each reviewer posts from**', [System.StringComparison]::Ordinal)
        $at | Should -BeGreaterThan 0
        $part = $text.Substring($at, $text.IndexOf("`n### ", $at, [System.StringComparison]::Ordinal) - $at)
        $rows = @([regex]::Matches($part, '(?m)^\| `(?<place>[a-z-]+)` \| (?<shape>[^|]+) \| (?<result>[^|]+) \|') )
        @($rows | ForEach-Object { $_.Groups['place'].Value } | Sort-Object) | Should -Be @('anthropic-cloud', 'azure-functions', 'github-hosted-runner', 'owner-session', 'pc', 'to-prove')
        foreach ($row in $rows) {
            $place = $row.Groups['place'].Value
            $settings = New-SfSettingsText -Sources (New-SfBothSources)
            $item = @((Get-SfMatch (New-SfRegistryText -On $script:cloudReviewers -RunsOn @{ 'claude-cloud-reviewer' = $place }) $settings).Items | Where-Object Kind -CEQ 'reviewer')[0]
            $row.Groups['result'].Value.Trim() | Should -BeExactly @{ 'match' = 'Matches'; 'no-match' = 'Does not match'; 'not-known' = 'Not known' }[$item.Result] -Because $place
        }
    }
}
