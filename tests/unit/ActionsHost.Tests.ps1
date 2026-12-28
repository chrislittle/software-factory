#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ACTIONS-HOST-1: the coordinator workflow template for the GitHub Actions
# host (design section 14.5).
#
# The template is src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml;
# Get-SfCoordinatorWorkflowText fills in the name of the target's CI workflow.
# These tests read the filled-in text block by block (the triggers, the
# permissions, the concurrency group, the pins), and RUN its coordinator
# script in a separate pwsh with a stand-in module, so what reaches
# Invoke-SfCoordinatorRun is measured, not read from the text.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:text = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' }
    $script:lines = @($script:text -split "`n")

    function Get-SfYamlBlock {
        <#
            The lines under one key: from the line after "<indent><key>:" to
            the line before the next line with the same or a smaller indent.
            Comment lines and blank lines are left out. Throws when the key
            is not there once, so a test never reads an empty block.
        #>
        param([string[]]$Lines, [string]$Key, [int]$Indent = 0)
        $pad = ' ' * $Indent
        $starts = @(for ($i = 0; $i -lt $Lines.Count; $i++) { if ($Lines[$i] -ceq "$pad${Key}:" -or $Lines[$i].StartsWith("$pad${Key}: ")) { $i } })
        if ($starts.Count -ne 1) { throw "The key $Key at indent $Indent is there $($starts.Count) times." }
        $out = [System.Collections.Generic.List[string]]::new()
        for ($i = $starts[0] + 1; $i -lt $Lines.Count; $i++) {
            $line = $Lines[$i]
            if (-not $line.Trim() -or $line.TrimStart().StartsWith('#')) { continue }
            $lead = $line.Length - $line.TrimStart().Length
            if ($lead -le $Indent) { break }
            $out.Add($line)
        }
        , $out.ToArray()
    }
    function Get-SfChildKey {
        <# The keys one level under a block (the smallest indent in it). #>
        param([string[]]$Block)
        $min = ($Block | ForEach-Object { $_.Length - $_.TrimStart().Length } | Measure-Object -Minimum).Minimum
        @($Block | Where-Object { ($_.Length - $_.TrimStart().Length) -eq $min } | ForEach-Object { ($_.Trim() -split ':')[0] })
    }
    function Get-SfRunBlock {
        <# Every line of every "run: |" block, without its indent. #>
        param([string[]]$Lines)
        $out = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            if ($Lines[$i].Trim() -cne 'run: |') { continue }
            $base = $Lines[$i].Length - $Lines[$i].TrimStart().Length
            for ($j = $i + 1; $j -lt $Lines.Count; $j++) {
                $l = $Lines[$j]
                if ($l.Trim() -and ($l.Length - $l.TrimStart().Length) -le $base) { break }
                $out.Add($(if ($l.Length -gt $base + 2) { $l.Substring($base + 2) } else { '' }))
            }
        }
        , $out.ToArray()
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the coordinator workflow template: what starts it' {

    It 'starts on exactly the events of design section 14.5, and never on pull_request, push or a schedule' {
        # Changed on purpose by SF-ACTIONS-BOOTSTRAP-1 (review): the hourly
        # backstop is opt-in, so the default text has no schedule.
        $on = Get-SfYamlBlock -Lines $script:lines -Key 'on'
        @(Get-SfChildKey $on) | Should -Be @('issues', 'issue_comment', 'pull_request_target', 'workflow_run', 'workflow_dispatch')
        $script:text | Should -Not -Match 'cron:'
    }

    It 'with -Schedule, adds the schedule before workflow_dispatch, and nothing else' {
        $with = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Schedule }
        $on = Get-SfYamlBlock -Lines @($with -split "`n") -Key 'on'
        @(Get-SfChildKey $on) | Should -Be @('issues', 'issue_comment', 'pull_request_target', 'workflow_run', 'schedule', 'workflow_dispatch')
        # Only the schedule lines differ from the default text.
        $extra = @(Compare-Object @($script:text -split "`n") @($with -split "`n") | Where-Object SideIndicator -eq '=>' | ForEach-Object InputObject)
        @(Compare-Object @($script:text -split "`n") @($with -split "`n") | Where-Object SideIndicator -eq '<=').Count | Should -Be 0
        $extra.Count | Should -Be 3
    }

    It 'takes the activity types <Event>: <Types>' -ForEach @(
        @{ Event = 'issues';              Types = '[opened, labeled, unlabeled, closed]' }
        @{ Event = 'issue_comment';       Types = '[created]' }
        @{ Event = 'pull_request_target'; Types = '[opened, synchronize, closed]' }
        @{ Event = 'workflow_run';        Types = '[completed]' }
    ) {
        $block = Get-SfYamlBlock -Lines (Get-SfYamlBlock -Lines $script:lines -Key 'on') -Key $Event -Indent 2
        @($block | Where-Object { $_.Trim() -like 'types:*' }) | Should -Be @("    types: $Types")
    }

    It 'wakes on a finished run of the target''s CI workflow, by the name it was given' {
        $block = Get-SfYamlBlock -Lines (Get-SfYamlBlock -Lines $script:lines -Key 'on') -Key 'workflow_run' -Indent 2
        @($block | Where-Object { $_.Trim() -like 'workflows:*' }) | Should -Be @("    workflows: ['CI']")
        $other = InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'Build and test' }
        $other | Should -Match ([regex]::Escape("workflows: ['Build and test']"))
        $script:text | Should -Not -Match '<ci-workflow-name>'
    }

    It 'refuses a CI workflow name that could leave its quotes: <Bad>' -ForEach @(@{ Bad = "CI']" }, @{ Bad = 'CI"' }, @{ Bad = '' }, @{ Bad = "CI`nname: x" }, @{ Bad = "CI`n" }) {
        { InModuleScope SoftwareFactory -Parameters @{ b = $Bad } { param($b) Get-SfCoordinatorWorkflowText -CiWorkflow $b } } | Should -Throw
    }

    It 'with -Schedule, has one hourly backstop' {
        $with = @((InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Schedule }) -split "`n")
        $block = Get-SfYamlBlock -Lines (Get-SfYamlBlock -Lines $with -Key 'on') -Key 'schedule' -Indent 2
        $block.Count | Should -Be 1
        $block[0].Trim() | Should -Match "^- cron: '[0-5]?[0-9] \* \* \* \*'$"
    }
}

Describe 'the coordinator workflow template: the lock, the token and the pins' {

    It 'one concurrency group for each repository, with no cancel and a queue: this is the lock' {
        $block = Get-SfYamlBlock -Lines $script:lines -Key 'concurrency'
        @($block | ForEach-Object Trim) | Should -Be @(
            'group: factory-coordinator-${{ github.repository }}'
            'cancel-in-progress: false'
            'queue: max'
        )
    }

    # SF-MERGE-WORKFLOW-1 changed actions read to actions write on purpose:
    # the coordinator sends the dispatch to the merge workflow (design
    # section 14.5). Nothing else changed.
    It 'GITHUB_TOKEN gets exactly issues write, pull-requests read, contents read and actions write' {
        $block = Get-SfYamlBlock -Lines $script:lines -Key 'permissions'
        @($block | ForEach-Object Trim | Sort-Object) | Should -Be @('actions: write', 'contents: read', 'issues: write', 'pull-requests: read')
        @($script:lines | Where-Object { $_.Trim() -ceq 'permissions:' }).Count | Should -Be 1 -Because 'no job widens the token'
    }

    # SF-ACTIONS-HOST-PR-1: this host opens no pull request, so the token only
    # reads them. A job-level block, also on one line, would replace the block
    # of the workflow.
    It 'the template and the written text (<Name>) ask for the four permissions once, at the workflow level only' -ForEach @(
        @{ Name = 'the template' }, @{ Name = 'no schedule' }, @{ Name = 'with a schedule' }
    ) {
        $written = switch ($Name) {
            'the template' { InModuleScope SoftwareFactory { Get-SfBootstrapTemplateText -Name 'factory-coordinator.yml' } }
            'no schedule' { InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Logins @('contoso-owner') } }
            default { InModuleScope SoftwareFactory { Get-SfCoordinatorWorkflowText -CiWorkflow 'CI' -Schedule } }
        }
        $all = @($written -split "`r?`n")
        @($all | Where-Object { $_ -notmatch '^\s*#' -and $_ -match 'permissions' }) | Should -Be @('permissions:') -Because 'one block, with no indent, and none in a job'
        $block = Get-SfYamlBlock -Lines $all -Key 'permissions'
        @($block | ForEach-Object Trim | Sort-Object) | Should -Be @('actions: write', 'contents: read', 'issues: write', 'pull-requests: read')
        @($all | Where-Object { $_ -notmatch '^\s*#' -and $_ -match 'write-all|pull-requests:\s*write' }).Count | Should -Be 0
    }

    It 'pins every action by its full commit SHA, with the version as a comment' {
        $uses = @($script:lines | Where-Object { $_ -match '^\s*(- )?uses:' })
        $uses.Count | Should -BeGreaterThan 0
        foreach ($u in $uses) { $u | Should -Match 'uses: [a-z0-9-]+/[a-z0-9-]+@[0-9a-f]{40} # v[0-9]+[.][0-9]+[.][0-9]+$' }
    }

    It 'checks out only the module copy, keeps no credential, and never checks out a pull request''s code' {
        $with = Get-SfYamlBlock -Lines $script:lines -Key 'with' -Indent 8
        @($with | ForEach-Object Trim) | Should -Be @('persist-credentials: false', 'sparse-checkout: .factory/module')
        # Changed on purpose by SF-STRANGER-RUNS-1: the condition of the job
        # compares the repository of the head branch with this one. Nothing
        # else names the head of a pull request.
        $steps = $script:text.Substring($script:text.IndexOf("`n    steps:`n"))
        $steps | Should -Not -Match 'head_ref|pull_request\.head|ref:'
        @($script:lines | Where-Object { $_ -match 'head_ref|pull_request\.head' }).Count | Should -Be 1
    }

    It 'the job runs only on the default branch: a dispatch on a job branch skips it (review finding 2)' {
        # workflow_dispatch takes the caller's branch, and the checkout with
        # no ref follows it. The schedule has no event payload, so it is let
        # through by name: GitHub runs a schedule only on the default branch.
        $jobs = Get-SfYamlBlock -Lines $script:lines -Key 'jobs'
        $job = Get-SfYamlBlock -Lines $script:lines -Key (@(Get-SfChildKey $jobs)[0]) -Indent 2
        # Changed on purpose by SF-STRANGER-RUNS-1: the condition also says
        # who can start a run. StrangerRuns.Tests.ps1 runs it for each event.
        @($job | Where-Object { $_ -match '^    if:' }) | Should -Be @('    if: >-')
        $condition = @($job | Where-Object { $_ -match '^      (github\.|\(|contains)' } | Select-Object -First 2 | ForEach-Object Trim)
        $condition | Should -Be @("github.event_name == 'schedule' ||", "(github.ref == format('refs/heads/{0}', github.event.repository.default_branch) &&")
        @($script:lines | Where-Object { $_.Trim() -like 'if:*' }).Count | Should -Be 1 -Because 'no step has its own condition'
    }

    It 'every job has a time limit and runs on a GitHub-hosted Ubuntu runner' {
        $jobs = Get-SfYamlBlock -Lines $script:lines -Key 'jobs'
        $names = @(Get-SfChildKey $jobs)
        $names.Count | Should -Be 1
        $job = Get-SfYamlBlock -Lines $script:lines -Key $names[0] -Indent 2
        @($job | Where-Object { $_.Trim() -match '^timeout-minutes: [1-9][0-9]?$' }).Count | Should -Be 1
        @($job | Where-Object { $_.Trim() -ceq 'runs-on: ubuntu-latest' }).Count | Should -Be 1
    }

    It 'puts no expression inside the script: event text reaches it only through environment variables' {
        $run = Get-SfRunBlock -Lines $script:lines
        $run.Count | Should -BeGreaterThan 2
        @($run | Where-Object { $_ -match '\$\{\{' }) | Should -BeNullOrEmpty
        $envBlock = Get-SfYamlBlock -Lines $script:lines -Key 'env' -Indent 8
        @($envBlock | ForEach-Object Trim) | Should -Be @(
            'GH_TOKEN: ${{ github.token }}'
            'SF_REPOSITORY: ${{ github.repository }}'
            "SF_EVENT_ISSUE: `${{ github.event.issue.number || github.event.pull_request.number || inputs.issue || 'none' }}"
            # SF-STRANGER-RUNS-1: the login of a bot that comments.
            "SF_COMMENT_BOT: `${{ github.event.comment.user.type == 'Bot' && (github.event.comment.user.login || 'not known') || '' }}"
        )
    }
}

Describe 'the coordinator workflow template: the script it runs' {

    BeforeAll {
        # A stand-in module at the place of the copy: its Invoke-SfCoordinatorRun
        # writes the arguments it got to a file and gives a Summary.
        $script:work = Join-Path $TestDrive 'target'
        $moduleDir = Join-Path $script:work '.factory/module/src/SoftwareFactory'
        $null = New-Item -ItemType Directory -Path $moduleDir -Force
        $script:argsFile = Join-Path $TestDrive 'args.json'
        [System.IO.File]::WriteAllText((Join-Path $moduleDir 'SoftwareFactory.psm1'), @'
function Invoke-SfCoordinatorRun {
    param([string]$Repository, [string]$Issue, [string]$Lock, [string]$CommentBot)
    [System.IO.File]::WriteAllText($env:SF_TEST_ARGS, (@{ Repository = $Repository; Issue = $Issue; Lock = $Lock; CommentBot = $CommentBot } | ConvertTo-Json -Compress))
    [pscustomobject]@{ Summary = 'stand-in summary'; Jobs = @() }
}
'@)
        [System.IO.File]::WriteAllText((Join-Path $moduleDir 'SoftwareFactory.psd1'), "@{ RootModule = 'SoftwareFactory.psm1'; ModuleVersion = '0.0.1'; FunctionsToExport = '*' }")
        $script:runFile = Join-Path $TestDrive 'run.ps1'
        [System.IO.File]::WriteAllText($script:runFile, ((Get-SfRunBlock -Lines $script:lines) -join "`n"))

        function Invoke-SfTemplateScript {
            param([string]$EventIssue, [string]$CommentBot = '')
            if (Test-Path -LiteralPath $script:argsFile) { Remove-Item -LiteralPath $script:argsFile -Force }
            $saved = @{ r = $env:SF_REPOSITORY; i = $env:SF_EVENT_ISSUE; a = $env:SF_TEST_ARGS; b = $env:SF_COMMENT_BOT }
            try {
                $env:SF_REPOSITORY = 'contoso/target'
                $env:SF_EVENT_ISSUE = $EventIssue
                $env:SF_COMMENT_BOT = $CommentBot
                $env:SF_TEST_ARGS = $script:argsFile
                Push-Location -LiteralPath $script:work
                try { $out = @(& pwsh -NoProfile -NonInteractive -File $script:runFile 2>&1) } finally { Pop-Location }
                [pscustomobject]@{ Exit = $LASTEXITCODE; Out = ($out -join "`n"); Args = $(if (Test-Path -LiteralPath $script:argsFile) { [System.IO.File]::ReadAllText($script:argsFile) | ConvertFrom-Json } else { $null }) }
            }
            finally { $env:SF_REPOSITORY = $saved.r; $env:SF_EVENT_ISSUE = $saved.i; $env:SF_TEST_ARGS = $saved.a; $env:SF_COMMENT_BOT = $saved.b }
        }
    }

    It 'gives the coordinator the repository, the event''s number and -Lock none, and prints the summary' {
        $r = Invoke-SfTemplateScript -EventIssue '38'
        $r.Exit | Should -Be 0
        $r.Args.Repository | Should -BeExactly 'contoso/target'
        $r.Args.Issue | Should -BeExactly '38'
        $r.Args.Lock | Should -BeExactly 'none'
        $r.Out | Should -Match 'stand-in summary'
    }

    It 'gives the coordinator the login of a bot that comments, and an empty text for every other event' {
        (Invoke-SfTemplateScript -EventIssue '38' -CommentBot 'contoso-decider[bot]').Args.CommentBot | Should -BeExactly 'contoso-decider[bot]'
        $r = Invoke-SfTemplateScript -EventIssue '38'
        $r.Exit | Should -Be 0
        $r.Args.CommentBot | Should -BeExactly ''
    }

    It 'gives none for an event with no issue' {
        $r = Invoke-SfTemplateScript -EventIssue 'none'
        $r.Exit | Should -Be 0
        $r.Args.Issue | Should -BeExactly 'none'
    }
}
