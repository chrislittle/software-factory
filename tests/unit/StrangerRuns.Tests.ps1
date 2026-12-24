#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-STRANGER-RUNS-1 (review finding SR-04): a stranger's comment, new issue
# or fork pull request event steps no job on a public target (design section
# 14.5, Who can start a run; section 13, The comment limit). The other ways
# are open (SF-STRANGER-RUNS-2).
#
# The condition of the coordinator workflow is RUN here with event payloads
# (_GitHubExpression.ps1), from the text the bootstrap writes. The list of
# accounts in it is compared with the settings file, and the readiness line
# Comment limit is driven with each answer GitHub can give.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_GitHubExpression.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    # The accounts the settings file names: two owners, and a reviewer that
    # is a person with no association that GitHub shows.
    $script:logins = @('contoso-owner', 'contoso-deputy', 'contoso-reviewer')
    $script:text = InModuleScope SoftwareFactory -Parameters @{ l = $script:logins } { param($l) Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Logins $l }

    function Get-SfJobCondition {
        <# The if: of the one job, folded as YAML folds ">-": one line, with spaces. #>
        param([string]$Text)
        $lines = @($Text -split "`n")
        $at = @(for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -ceq '    if: >-') { $i } })
        if ($at.Count -ne 1) { throw "The workflow has $($at.Count) folded conditions." }
        $parts = for ($i = $at[0] + 1; $lines[$i].StartsWith('      '); $i++) {
            # YAML keeps the line break of a line with a deeper indent.
            if ($lines[$i] -cnotmatch '^ {6}\S') { throw "A line of the condition has another indent: $($lines[$i])" }
            $lines[$i].Trim()
        }
        $parts -join ' '
    }
    function New-SfEvent {
        param([string]$Name, [hashtable]$Payload = @{}, [string]$Ref = 'refs/heads/main')
        $e = @{ repository = @{ default_branch = 'main' } }
        foreach ($k in $Payload.Keys) { $e[$k] = $Payload[$k] }
        @{ github = @{ event_name = $Name; ref = $Ref; repository = 'contoso/app'; event = $e } }
    }
    function New-SfAuthored {
        <# A comment or an issue as GitHub's webhook gives it. #>
        param([string]$Login, [string]$Association, [string]$Type = 'User')
        @{ user = @{ login = $Login; type = $Type }; author_association = $Association }
    }
    function Test-SfJobRuns {
        param($Context, [string]$Text = $script:text)
        Test-SfExpressionTrue (Invoke-SfGitHubExpression -Text (Get-SfJobCondition $Text) -Context $Context)
    }
    function Get-SfCommentBot {
        <# What the workflow gives the run as the login of a bot. #>
        param($Context)
        $line = @($script:text -split "`n" | Where-Object { $_ -cmatch '^          SF_COMMENT_BOT: ' })
        if ($line.Count -ne 1) { throw 'The workflow does not have one SF_COMMENT_BOT.' }
        $null = $line[0] -cmatch '\$\{\{ (.*) \}\}$'
        Invoke-SfGitHubExpression -Text $Matches[1] -Context $Context
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the test''s own reader of an expression' {
    It 'gives <Want> for <Text>' -ForEach @(
        @{ Text = "'A' == 'a'"; Want = $true }
        @{ Text = "'a' != 'b' && 'x'"; Want = 'x' }
        @{ Text = "false || 'y'"; Want = 'y' }
        @{ Text = "'a' == 'b' || 'a' == 'a' && 'c' == 'd'"; Want = $false }
        @{ Text = "contains(fromJSON('[`"ab`"]'), 'a')"; Want = $false }
        @{ Text = "contains(fromJSON('[`"ab`"]'), 'AB')"; Want = $true }
        @{ Text = "contains('ab', 'a')"; Want = $true }
        @{ Text = "contains(fromJSON('[]'), github.none)"; Want = $false }
        @{ Text = "contains(fromJSON('[`"ab`"]'), github.none)"; Want = $false }
        @{ Text = "github.none.deeper == null"; Want = $true }
        @{ Text = "!('a' == 'a')"; Want = $false }
    ) {
        Invoke-SfGitHubExpression -Text $Text -Context @{ github = @{} } | Should -Be $Want
    }

    It 'throws on what it does not know' {
        { Invoke-SfGitHubExpression -Text 'hashFiles(''x'')' -Context @{} } | Should -Throw
        { Invoke-SfGitHubExpression -Text "'a' > 'b'" -Context @{} } | Should -Throw
        { Invoke-SfGitHubExpression -Text 'other.x' -Context @{ github = @{} } } | Should -Throw
    }
}

Describe 'the condition of the coordinator workflow: a comment' {
    It 'skips the job for a stranger with the association <Association>' -ForEach @(
        @{ Association = 'NONE' }, @{ Association = 'CONTRIBUTOR' }, @{ Association = 'FIRST_TIMER' }
        @{ Association = 'FIRST_TIME_CONTRIBUTOR' }, @{ Association = 'MANNEQUIN' }, @{ Association = 'A_NEW_WORD' }, @{ Association = $null }
    ) {
        # The issue is the owner's: whose issue it is says nothing about the
        # author of the comment.
        $payload = @{ action = 'created'; comment = (New-SfAuthored 'contoso-stranger' $Association); issue = (New-SfAuthored 'contoso-owner' 'OWNER') }
        Test-SfJobRuns (New-SfEvent 'issue_comment' $payload) | Should -BeFalse
    }

    It 'skips the job for a login that is only a part of a trusted login, and for an author that is not there' {
        Test-SfJobRuns (New-SfEvent 'issue_comment' @{ action = 'created'; comment = (New-SfAuthored 'contoso' 'NONE') }) | Should -BeFalse
        Test-SfJobRuns (New-SfEvent 'issue_comment' @{ action = 'created'; comment = @{ user = $null } }) | Should -BeFalse
        Test-SfJobRuns (New-SfEvent 'issue_comment' @{ action = 'created' }) | Should -BeFalse
    }

    It 'runs the job for an account of the repository with the association <Association>' -ForEach @(
        @{ Association = 'OWNER' }, @{ Association = 'MEMBER' }, @{ Association = 'COLLABORATOR' }
    ) {
        $payload = @{ action = 'created'; comment = (New-SfAuthored 'contoso-helper' $Association); issue = (New-SfAuthored 'contoso-stranger' 'NONE') }
        Test-SfJobRuns (New-SfEvent 'issue_comment' $payload) | Should -BeTrue
    }

    It 'runs the job for <Login>, an account of the settings file, also when GitHub hides its membership' -ForEach @(
        @{ Login = 'contoso-owner' }, @{ Login = 'contoso-deputy' }, @{ Login = 'contoso-reviewer' }, @{ Login = 'Contoso-Owner' }
    ) {
        foreach ($association in 'NONE', 'CONTRIBUTOR') {
            Test-SfJobRuns (New-SfEvent 'issue_comment' @{ action = 'created'; comment = (New-SfAuthored $Login $association) }) | Should -BeTrue
        }
    }

    It 'runs the job for a bot, and gives the run the login of the bot' {
        $context = New-SfEvent 'issue_comment' @{ action = 'created'; comment = (New-SfAuthored 'contoso-decider[bot]' 'NONE' 'Bot') }
        Test-SfJobRuns $context | Should -BeTrue
        Get-SfCommentBot $context | Should -BeExactly 'contoso-decider[bot]'
    }

    It 'gives the run a text that is no login when GitHub names no login of the bot, and nothing for a person or another event' {
        Get-SfCommentBot (New-SfEvent 'issue_comment' @{ comment = @{ user = @{ type = 'Bot' } } }) | Should -BeExactly 'not known'
        Get-SfCommentBot (New-SfEvent 'issue_comment' @{ comment = (New-SfAuthored 'contoso-owner' 'OWNER') }) | Should -BeExactly ''
        Get-SfCommentBot (New-SfEvent 'issues' @{ action = 'labeled' }) | Should -BeExactly ''
    }

    It 'still skips the job on another branch, also for the owner' {
        Test-SfJobRuns (New-SfEvent 'issue_comment' @{ comment = (New-SfAuthored 'contoso-owner' 'OWNER') } 'refs/heads/factory/job-7') | Should -BeFalse
    }
}

Describe 'the condition of the coordinator workflow: the other events' {
    It 'skips the job for an issue that a stranger opens' {
        Test-SfJobRuns (New-SfEvent 'issues' @{ action = 'opened'; issue = (New-SfAuthored 'contoso-stranger' 'NONE') }) | Should -BeFalse
    }

    It 'runs the job for an issue that <Login> opens (<Association>, <Type>)' -ForEach @(
        @{ Login = 'contoso-helper'; Association = 'COLLABORATOR'; Type = 'User' }
        @{ Login = 'contoso-owner'; Association = 'NONE'; Type = 'User' }
        @{ Login = 'contoso-intake[bot]'; Association = 'NONE'; Type = 'Bot' }
    ) {
        Test-SfJobRuns (New-SfEvent 'issues' @{ action = 'opened'; issue = (New-SfAuthored $Login $Association $Type) }) | Should -BeTrue
    }

    It 'runs the job when an issue of a stranger is <Action>: the owner can make it a job ticket' -ForEach @(
        @{ Action = 'labeled' }, @{ Action = 'unlabeled' }, @{ Action = 'closed' }
    ) {
        Test-SfJobRuns (New-SfEvent 'issues' @{ action = $Action; issue = (New-SfAuthored 'contoso-stranger' 'NONE') }) | Should -BeTrue
    }

    It 'skips the job for a pull request from <Where>' -ForEach @(
        @{ Where = 'a fork'; Repo = @{ full_name = 'contoso-stranger/app' } }
        @{ Where = 'a fork that is deleted'; Repo = $null }
    ) {
        foreach ($action in 'opened', 'synchronize', 'closed') {
            Test-SfJobRuns (New-SfEvent 'pull_request_target' @{ action = $action; pull_request = @{ head = @{ repo = $Repo } } }) | Should -BeFalse
        }
    }

    It 'runs the job for a pull request from a branch of the target, whoever opened it' {
        # The Copilot cloud agent opens its pull request as a bot.
        $payload = @{ action = 'opened'; pull_request = @{ head = @{ repo = @{ full_name = 'contoso/app' } }; user = @{ login = 'Copilot'; type = 'Bot' }; author_association = 'NONE' } }
        Test-SfJobRuns (New-SfEvent 'pull_request_target' $payload) | Should -BeTrue
    }

    It 'runs the job for a finished CI run, a dispatch and the schedule' {
        Test-SfJobRuns (New-SfEvent 'workflow_run' @{ action = 'completed' }) | Should -BeTrue
        Test-SfJobRuns (New-SfEvent 'workflow_dispatch') | Should -BeTrue
        Test-SfJobRuns (New-SfEvent 'workflow_dispatch' @{} 'refs/heads/other') | Should -BeFalse
        Test-SfJobRuns @{ github = @{ event_name = 'schedule'; ref = 'refs/heads/main'; repository = 'contoso/app'; event = @{} } } | Should -BeTrue
    }
}

Describe 'the list of accounts in the coordinator workflow' {
    BeforeAll {
        $script:settings = [pscustomobject]@{
            owners = @('contoso-owner', 'contoso-deputy')
            trustedSources = @(
                @{ kind = 'coordinator'; login = 'github-actions[bot]'; performedViaGitHubApp = 'github-actions' }
                @{ kind = 'reviewer'; login = 'contoso-reviewer'; performedViaGitHubApp = $null }
                @{ kind = 'securityReviewer'; login = 'Contoso-Owner'; performedViaGitHubApp = 'claude' }
                @{ kind = 'decider'; login = 'contoso-decider[bot]'; performedViaGitHubApp = 'contoso-decider' }
            )
        }
        function Get-SfProblem { param($Text, $Settings = $script:settings, $Private = $false) @(InModuleScope SoftwareFactory -Parameters @{ t = $Text; s = $Settings; p = $Private } { param($t, $s, $p) Get-SfCoordinatorCommentProblem -Text $t -Settings $s -Private $p }) }
    }

    It 'has each owner and each trusted source that is a person, once, and no bot' {
        $got = @(InModuleScope SoftwareFactory -Parameters @{ s = $script:settings } { param($s) Get-SfCoordinatorPersonLogin -Settings $s })
        $got | Should -Be @('contoso-owner', 'contoso-deputy', 'contoso-reviewer')
    }

    It 'is written in both places, and no placeholder stays' {
        ([regex]::Matches($script:text, [regex]::Escape('contains(fromJSON(''["contoso-owner","contoso-deputy","contoso-reviewer"]'')'))).Count | Should -Be 2
        $script:text | Should -Not -Match '<trusted-login>'
        $got = InModuleScope SoftwareFactory -Parameters @{ t = $script:text } { param($t) Get-SfCoordinatorWorkflowLogin -Text $t }
        $got | Should -Be $script:logins
    }

    It 'with no account, trusts only an account of the repository and a bot' {
        $none = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' }
        Test-SfJobRuns (New-SfEvent 'issue_comment' @{ comment = (New-SfAuthored 'contoso-owner' 'NONE') }) $none | Should -BeFalse
        Test-SfJobRuns (New-SfEvent 'issue_comment' @{ comment = (New-SfAuthored 'contoso-owner' 'OWNER') }) $none | Should -BeTrue
    }

    It 'refuses a login that could leave its quotes: <Bad>' -ForEach @(@{ Bad = 'a"' }, @{ Bad = "a'" }, @{ Bad = 'a]' }, @{ Bad = "a`n" }) {
        { InModuleScope SoftwareFactory -Parameters @{ b = $Bad } { param($b) Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Logins $b } } | Should -Throw
    }

    It 'has no problem when it names every account' { @(Get-SfProblem $script:text) | Should -BeNullOrEmpty }

    It 'names each account of the settings file that is missing from it' {
        $old = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Logins 'contoso-owner' }
        $got = @(Get-SfProblem $old)
        $got.Count | Should -Be 1
        $got[0] | Should -BeExactly 'The coordinator workflow .github/workflows/factory-coordinator.yml does not name contoso-deputy and contoso-reviewer. When GitHub does not show the membership of such an account, its comment or its new issue can fail to start a run. Add each account to both lists of accounts in the if: condition.'
        # A private target has the same condition, so the same loss.
        @(Get-SfProblem $old -Private $true).Count | Should -Be 1
    }

    It 'the sentence about a missing account is true: with the association <Association>, its comment and its new issue give <Runs>' -ForEach @(
        @{ Association = 'NONE'; Runs = $false }, @{ Association = 'CONTRIBUTOR'; Runs = $false }
        @{ Association = 'OWNER'; Runs = $true }, @{ Association = 'MEMBER'; Runs = $true }, @{ Association = 'COLLABORATOR'; Runs = $true }
    ) {
        $old = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Logins 'contoso-owner' }
        @(Get-SfProblem $old) | Should -Match 'does not name contoso-deputy'
        $who = New-SfAuthored 'contoso-deputy' $Association
        Test-SfJobRuns (New-SfEvent 'issue_comment' @{ action = 'created'; comment = $who }) $old | Should -Be $Runs
        Test-SfJobRuns (New-SfEvent 'issues' @{ action = 'opened'; issue = $who }) $old | Should -Be $Runs
    }

    It 'sees an account that only one of the two lists names as missing' {
        # The first list is for a comment, the second for an opened issue.
        $drop = ',"contoso-reviewer"'
        foreach ($at in $script:text.IndexOf($drop), $script:text.LastIndexOf($drop)) {
            @(Get-SfProblem $script:text.Remove($at, $drop.Length)) | Should -Match 'does not name contoso-reviewer\. '
        }
    }

    It 'says that a workflow with no rule about comments lets any account start a run, on a target that is not private' {
        foreach ($private in $false, $null) {
            @(Get-SfProblem "name: old`n" -Private $private) | Should -BeExactly 'The coordinator workflow .github/workflows/factory-coordinator.yml has no rule about who can start a run with a comment. A comment from any account can start a run.'
        }
        @(Get-SfProblem "name: old`n" -Private $true) | Should -BeNullOrEmpty
    }
}

Describe 'the plan of the coordinator workflow, with the accounts of the settings file' {
    BeforeAll {
        $script:planSettings = [pscustomobject]@{ owners = @('contoso-owner'); trustedSources = @() }
        function Get-SfPlanFor {
            param([string]$Have, [string]$CopyState = 'add')
            $target = @{ paths = @('.github/workflows/factory-coordinator.yml'); private = $false; files = @{ '.github/workflows/factory-coordinator.yml' = $Have } }
            if (-not $Have) { $target.paths = @(); $target.files = @{} }
            $ci = [pscustomobject]@{ State = 'new-workflow'; Sentence = ''; Workflow = $null; File = [pscustomobject]@{ path = '.github/workflows/ci.yml'; text = "name: CI`n" } }
            InModuleScope SoftwareFactory -Parameters @{ t = $target; c = $ci; s = $script:planSettings; m = $CopyState } { param($t, $c, $s, $m) Get-SfCoordinatorWorkflowPlan -Target $t -Ci $c -Settings $s -CopyState $m }
        }
        function Get-SfTextFor { param([string[]]$Logins) InModuleScope SoftwareFactory -Parameters @{ l = $Logins } { param($l) Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Logins $l } }
    }

    It 'writes the accounts into a new workflow' {
        $p = Get-SfPlanFor
        $p.State | Should -BeExactly 'add'
        $p.File.text | Should -BeExactly (Get-SfTextFor 'contoso-owner')
    }
    It 'writes a new workflow beside a module copy that is <CopyState>' -ForEach @(@{ CopyState = 'add' }, @{ CopyState = 'current' }, @{ CopyState = 'update' }) {
        (Get-SfPlanFor -CopyState $CopyState).State | Should -BeExactly 'add'
    }
    It 'holds a new workflow back beside a module copy that is <CopyState>: the copy may not take -CommentBot' -ForEach @(@{ CopyState = 'changed' }, @{ CopyState = 'not-older' }, @{ CopyState = 'not-known' }) {
        $p = Get-SfPlanFor -CopyState $CopyState
        $p.State | Should -BeExactly 'held'
        $p.File | Should -BeNullOrEmpty
        $p.Sentence | Should -Match '^The bootstrap does not write \.github/workflows/factory-coordinator\.yml\. '
        # A workflow the target has is not touched, so nothing is held back.
        (Get-SfPlanFor (Get-SfTextFor 'contoso-owner') $CopyState).State | Should -BeExactly 'same'
    }
    It 'is the same for the text it writes, and for a list with one more account' {
        (Get-SfPlanFor (Get-SfTextFor 'contoso-owner')).State | Should -BeExactly 'same'
        (Get-SfPlanFor (Get-SfTextFor 'contoso-owner', 'contoso-helper')).State | Should -BeExactly 'same'
    }
    It 'says which account is missing, and does not call the workflow a changed one' {
        $p = Get-SfPlanFor (Get-SfTextFor 'contoso-deputy')
        $p.State | Should -BeExactly 'differs'
        $p.File | Should -BeNullOrEmpty
        $p.Sentence | Should -Match '^The coordinator workflow .* does not name contoso-owner\. '
        $p.Sentence | Should -Not -Match 'is not the factory''s'
    }
    It 'says both for a workflow with another text' {
        $p = Get-SfPlanFor "name: old`n"
        $p.State | Should -BeExactly 'differs'
        $p.Sentence | Should -Match 'is not the factory''s coordinator workflow'
        $p.Sentence | Should -Match 'A comment from any account can start a run\.$'
    }
}

Describe 'the readiness line Comment limit' {
    BeforeAll {
        $script:now = [DateTimeOffset]::new(2026, 12, 24, 12, 0, 0, [TimeSpan]::Zero)
        function Get-SfLimitLine {
            param($Private = $false, $Answer = $null)
            InModuleScope SoftwareFactory -Parameters @{ p = $Private; a = $Answer; n = $script:now } { param($p, $a, $n) Get-SfCommentLimitLine -Repository 'contoso/app' -Private $p -Answer $a -Now $n }
        }
        function New-SfLimit { param([string]$Limit = 'collaborators_only', $Ends = '2027-06-20T12:00:00Z') @{ Status = 200; Message = ''; Body = @{ limit = $Limit; origin = 'repository'; expires_at = $Ends } } }
    }

    It 'is Passed for a private target, with no answer' {
        $line = Get-SfLimitLine -Private $true
        $line.Check | Should -BeExactly 'Comment limit'
        $line.Result | Should -BeExactly 'Passed'
        $line.Detail | Should -Match 'private'
    }

    It 'is Passed for collaborators only, and says the day when the limit ends and that the owner sets it again' {
        foreach ($ends in '2027-06-20T12:00:00Z', [datetime]::new(2027, 6, 20, 12, 0, 0, [DateTimeKind]::Utc)) {
            $line = Get-SfLimitLine -Answer (New-SfLimit -Ends $ends)
            $line.Result | Should -BeExactly 'Passed'
            $line.Detail | Should -BeExactly 'Only a collaborator can comment in contoso/app. The limit ends on 2027-06-20 (UTC). Set it again before that day.'
        }
    }

    It 'is Missing with <Name>, and says how to set the limit' -ForEach @(
        @{ Name = 'no limit'; Body = @{}; Say = 'has no limit on comments' }
        @{ Name = 'a limit for new accounts only'; Body = @{ limit = 'existing_users'; expires_at = '2027-06-20T12:00:00Z' }; Say = 'does not stop every stranger' }
        @{ Name = 'a limit for contributors'; Body = @{ limit = 'contributors_only'; expires_at = '2027-06-20T12:00:00Z' }; Say = 'does not stop every stranger' }
        @{ Name = 'a limit that ended'; Body = @{ limit = 'collaborators_only'; expires_at = '2026-12-24T11:59:59Z' }; Say = 'ended on 2026-12-24 \(UTC\)' }
        @{ Name = 'a limit that ends now'; Body = @{ limit = 'collaborators_only'; expires_at = '2026-12-24T12:00:00Z' }; Say = 'ended on 2026-12-24 \(UTC\)' }
    ) {
        $line = Get-SfLimitLine -Answer @{ Status = 200; Message = ''; Body = $Body }
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -Match $Say
        $line.Detail | Should -Match 'Interaction limits'
        $line.Detail | Should -Match 'at most 6 months'
    }

    It 'is Not known with <Name>' -ForEach @(
        @{ Name = 'no answer'; Answer = $null }
        @{ Name = 'HTTP 403'; Answer = @{ Status = 403; Message = 'Resource not accessible'; Body = $null } }
        @{ Name = 'HTTP 404'; Answer = @{ Status = 404; Message = 'Not Found'; Body = $null } }
        @{ Name = 'no status'; Answer = @{ Status = 0; Message = ''; Body = $null } }
        @{ Name = 'a failed call that still has a body'; Answer = @{ Status = 502; Message = ''; Body = @{} } }
        @{ Name = 'an answer that is no JSON'; Answer = @{ Status = 200; Message = ''; Body = $null } }
        @{ Name = 'an answer that is a list'; Answer = @{ Status = 200; Message = ''; Body = @(1) } }
        @{ Name = 'other fields only'; Answer = @{ Status = 200; Message = ''; Body = @{ message = 'x' } } }
        @{ Name = 'a limit it does not know'; Answer = @{ Status = 200; Message = ''; Body = @{ limit = 'new_word'; expires_at = '2027-06-20T12:00:00Z' } } }
        @{ Name = 'no end'; Answer = @{ Status = 200; Message = ''; Body = @{ limit = 'collaborators_only' } } }
        @{ Name = 'an end it cannot read'; Answer = @{ Status = 200; Message = ''; Body = @{ limit = 'collaborators_only'; expires_at = 'soon' } } }
    ) {
        (Get-SfLimitLine -Answer $Answer).Result | Should -BeExactly 'Not known'
    }

    It 'is Not known when GitHub does not say whether the target is private, also with a good answer' {
        (Get-SfLimitLine -Private $null -Answer (New-SfLimit)).Result | Should -BeExactly 'Not known'
    }
}

Describe 'the read of the comment limit (Get-SfCommentLimitState)' {
    BeforeAll {
        function Get-SfLimitState {
            param($Ok = $true, $Status = 200, [string]$Text = '', [switch]$Throws)
            InModuleScope SoftwareFactory -Parameters @{ o = $Ok; s = $Status; t = $Text; f = [bool]$Throws } {
                param($o, $s, $t, $f)
                $script:la = [pscustomobject]@{ Ok = $o; Status = $s; Text = $t; Said = ''; Headers = @{} }; $script:lf = $f; $script:asked = @()
                Mock Invoke-SfGitHubCall { $script:asked += "$Method $Path"; if ($script:lf) { throw 'gh is not there' }; $script:la }
                $r = Get-SfCommentLimitState -Repository 'contoso/app'
                $script:asked | Should -Be @('GET repos/contoso/app/interaction-limits')
                $r
            }
        }
    }
    It 'reads an empty object and an empty text as no limit' {
        foreach ($text in '{}', '', "`n") {
            $r = Get-SfLimitState -Text $text
            $r.Status | Should -Be 200
            $r.Body -is [System.Collections.IDictionary] | Should -BeTrue
            $r.Body.Count | Should -Be 0
        }
    }
    It 'gives the fields of a limit' { (Get-SfLimitState -Text '{"limit":"collaborators_only","origin":"repository","expires_at":"2027-06-20T12:00:00Z"}').Body.limit | Should -BeExactly 'collaborators_only' }
    It 'gives no body for a text that is no JSON, a refusal or a call that throws' {
        (Get-SfLimitState -Text '<html>').Body | Should -BeNullOrEmpty
        $r = Get-SfLimitState -Ok $false -Status 403 -Text '{"message":"no"}'
        $r.Status | Should -Be 403; $r.Body | Should -BeNullOrEmpty
        (Get-SfLimitState -Ok $false -Status $null).Status | Should -Be 0
        $r = Get-SfLimitState -Throws
        $r.Status | Should -Be 0; $r.Body | Should -BeNullOrEmpty
    }
}

Describe 'Test-SfFactoryReady: the comment limit and the accounts of the coordinator workflow' {
    BeforeAll {
        # The bootstrap's own plan with the GitHub Actions coordinator, merged.
        function New-SfActionsTarget {
            param($Private = $false)
            InModuleScope SoftwareFactory -Parameters @{ p = $Private } {
                param($p)
                $t = @{ repository = 'contoso/app'; defaultBranch = 'main'; private = $p; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; blobs = @{}; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
                $source = @{ State = 'ok'; Reason = ''; Commit = 'a' * 40; MainRef = 'origin/main'; Files = @(@{ path = 'src/SoftwareFactory/a.ps1'; text = "a`n"; blob = (Get-SfGitBlobId -Text "a`n") }); Recorded = $null }
                $plan = New-SfBootstrapPlan -Target $t -Tools @{ gh = $true; claudeCode = $true; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude'; acceptUnproven = @('claude-cloud-reviewer', 'claude-cloud-security-reviewer') } -FactorySource $source
                if ($plan.Stop) { throw ($plan.StopReasons -join ' ') }
                foreach ($f in $plan.Files) { $t.files[$f.path] = $f.text }
                $t.paths = @($t.files.Keys)
                @{ Target = $t; Plan = $plan }
            }
        }
        function Get-SfReadyLines {
            param($Target, $Limit = @{ Status = 200; Message = ''; Body = @{} })
            InModuleScope SoftwareFactory -Parameters @{ t = $Target; l = $Limit } {
                param($t, $l)
                $script:rt = $t; $script:rl = $l; $script:limitReads = 0
                Mock Read-SfBootstrapTarget { $script:rt }
                Mock Get-SfBranchProtectionState { @{ State = 'protected'; Reason = $null } }
                Mock Get-SfIssueState { 'found' }
                Mock Get-SfWorkerAdminState { @{ State = 'no-admin'; Reason = '' } }
                Mock Get-SfMergeEnvironmentState { $null }
                Mock Get-SfCommentLimitState { $script:limitReads++; if ($script:rl -is [string]) { throw $script:rl }; $script:rl }
                [pscustomobject]@{ Lines = @(Test-SfFactoryReady -Repository 'contoso/app'); Reads = $script:limitReads }
            }
        }
        $script:public = New-SfActionsTarget
    }

    It 'the bootstrap writes the owner into the workflow, and the line Coordinator is Passed' {
        $script:public.Target.files['.github/workflows/factory-coordinator.yml'] | Should -Match ([regex]::Escape('fromJSON(''["contoso-owner"]'')'))
        $r = Get-SfReadyLines $script:public.Target
        @($r.Lines | Where-Object Check -eq 'Coordinator')[0].Result | Should -BeExactly 'Passed'
    }

    It 'the line Coordinator is Missing when the settings file gets an owner the workflow does not name' {
        $t = $script:public.Target.Clone(); $t.files = $t.files.Clone()
        $doc = $t.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $doc.owners = @('contoso-owner', 'contoso-deputy')
        $t.files['.factory/settings.json'] = $doc | ConvertTo-Json -Depth 10
        $line = @((Get-SfReadyLines $t).Lines | Where-Object Check -eq 'Coordinator')[0]
        $line.Result | Should -BeExactly 'Missing'
        $line.Detail | Should -Match 'does not name contoso-deputy'
    }

    It 'reads the limit of a public target once, and says Missing with no limit' {
        $r = Get-SfReadyLines $script:public.Target
        $r.Reads | Should -Be 1
        @($r.Lines | Where-Object Check -eq 'Comment limit')[0].Result | Should -BeExactly 'Missing'
    }

    It 'says Not known when the read throws' {
        @((Get-SfReadyLines $script:public.Target -Limit 'gh failed').Lines | Where-Object Check -eq 'Comment limit')[0].Result | Should -BeExactly 'Not known'
    }

    It 'does not read the limit of a private target' {
        $r = Get-SfReadyLines (New-SfActionsTarget -Private $true).Target
        $r.Reads | Should -Be 0
        @($r.Lines | Where-Object Check -eq 'Comment limit')[0].Result | Should -BeExactly 'Passed'
    }

    It 'Your actions asks the owner of a public target for the limit, says that it ends, and says to set it again' {
        $step = @($script:public.Plan.YourActions | Where-Object { $_ -match 'Interaction limits' })
        $step.Count | Should -Be 1
        $step[0] | Should -Match '^Limit comments in contoso/app to collaborators\.'
        $step[0] | Should -Match 'at most 6 months'
        $step[0] | Should -Match 'Then set it again'
        $step[0] | Should -Match 'Test-SfFactoryReady'
        # Nobody measured it (SF-STRANGER-RUNS-SANDBOX-1), so the owner reads it.
        $step[0] | Should -Match 'Not known: whether the GitHub Apps of the factory can comment under the limit\. Nobody measured it\.'
    }

    It 'Your actions does not ask the owner of a private target, and asks with a condition when GitHub does not say' {
        @((New-SfActionsTarget -Private $true).Plan.YourActions | Where-Object { $_ -match 'Interaction limits' }).Count | Should -Be 0
        $step = @((New-SfActionsTarget -Private $null).Plan.YourActions | Where-Object { $_ -match 'Interaction limits' })
        $step.Count | Should -Be 1
        $step[0] | Should -Match '^GitHub did not say whether contoso/app is private\. If it is public, do this step\.'
    }
}
