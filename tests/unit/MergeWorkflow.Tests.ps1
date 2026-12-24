#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MERGE-WORKFLOW-1: the merge workflow is the one job that holds a token of
# the merge GitHub App (design section 5, The merge identity).
#
# - The template src/SoftwareFactory/Templates/bootstrap/factory-merge.yml:
#   workflow_dispatch only, one job with the environment factory-merge, one
#   merge at a time, GITHUB_TOKEN with contents read only, the first step that
#   refuses a run off the head of the default branch BEFORE the token step,
#   the token step pinned by its full commit SHA, inputs through environment
#   variables only, no checkout of a job branch, no model. Its two scripts
#   RUN in a separate pwsh with a stand-in module, so what reaches the module
#   and the exit code are measured, not read from the text.
# - The first step's rule (Get-SfMergeJobStartDecision) and its read
#   (Test-SfMergeJobStart, the boundary mocked).
# - The rule that finds the merge run of one job and commit, and says whether
#   a dispatch may go (Get-SfMergeRunAsk): never a second dispatch while a run
#   waits or runs.
# - Settings version 9: the mergeCall value merge-workflow (hard rule 1).
# - The coordinator's mergeCall for each host (Get-SfCoordinatorMergeCall):
#   only the GitHub Actions coordinator sends the dispatch.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:text = InModuleScope SoftwareFactory { Get-SfMergeWorkflowText }
    $script:lines = @($script:text -split "`n")
    $script:mainHead = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
    $script:oldHead = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7'
    $script:prHead = 'e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c3f6c1a9'
    $script:minimalText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.minimal.json'))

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
    function Get-SfStep {
        <#
            The steps of the one job, in order: each as Name and Lines (the
            step's own lines, with no comment line). Throws when the job has
            no steps, so a test never reads an empty list.
        #>
        $steps = Get-SfYamlBlock -Lines $script:lines -Key 'steps' -Indent 4
        $out = [System.Collections.Generic.List[object]]::new()
        $current = $null
        foreach ($line in $steps) {
            if ($line -cmatch '^      - ') {
                $current = [pscustomobject]@{ Name = $null; Lines = [System.Collections.Generic.List[string]]::new() }
                $out.Add($current)
            }
            if ($null -eq $current) { throw 'The steps block does not start with a step.' }
            $current.Lines.Add($line)
            if ($line -cmatch '^      (- |  )name: (?<n>.+)$' -and -not $current.Name) { $current.Name = $Matches['n'] }
        }
        if (-not $out.Count) { throw 'The job has no steps.' }
        $out.ToArray()
    }
    function Get-SfStepRun {
        <# The run: | lines of one step, without their indent. #>
        param([Parameter(Mandatory)]$Step)
        $lines = @($Step.Lines)
        $out = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i].Trim() -cne 'run: |') { continue }
            $base = $lines[$i].Length - $lines[$i].TrimStart().Length
            for ($j = $i + 1; $j -lt $lines.Count; $j++) {
                $l = $lines[$j]
                if ($l.Trim() -and ($l.Length - $l.TrimStart().Length) -le $base) { break }
                $out.Add($(if ($l.Length -gt $base + 2) { $l.Substring($base + 2) } else { '' }))
            }
        }
        if (-not $out.Count) { throw "The step $($Step.Name) has no run block." }
        , $out.ToArray()
    }
    function Get-SfStepEnv {
        <# The env: lines of one step, trimmed. #>
        param([Parameter(Mandatory)]$Step)
        @((Get-SfYamlBlock -Lines @($Step.Lines) -Key 'env' -Indent 8) | ForEach-Object { $_.Trim() })
    }
    function Get-SfStartDecision {
        param([hashtable]$Change = @{})
        $p = @{
            RunCommit = $script:mainHead; RunRef = 'refs/heads/main'; DefaultBranch = 'main'; DefaultHead = $script:mainHead
            Job = '7'; PullRequest = '16'; Commit = $script:prHead
        }
        foreach ($k in $Change.Keys) { $p[$k] = $Change[$k] }
        InModuleScope SoftwareFactory -Parameters @{ p = $p } { param($p) Get-SfMergeJobStartDecision @p }
    }
    function New-SfMergeRun {
        <# One workflow run as GitHub lists it: the merge workflow, for job 7, pull request 16 and the head commit, unless changed. #>
        param([string]$Status = 'queued', [string]$Conclusion, [long]$Job = 7, [long]$PullRequest = 16, [string]$Commit = $script:prHead, [string]$Path = '.github/workflows/factory-merge.yml', [string]$RunEvent = 'workflow_dispatch', [long]$Id = 501)
        $name = InModuleScope SoftwareFactory -Parameters @{ j = $Job; p = $PullRequest; c = $Commit } { param($j, $p, $c) Get-SfMergeRunName -Job $j -PullRequest $p -Commit $c }
        @{ id = $Id; path = $Path; event = $RunEvent; display_title = $name; status = $Status; conclusion = $(if ($Status -eq 'completed') { $(if ($Conclusion) { $Conclusion } else { 'success' }) } else { $null }); html_url = "https://github.com/contoso/target/actions/runs/$Id"; head_sha = $script:mainHead }
    }
    function Get-SfAsk {
        param([AllowNull()]$Runs, [string]$Asker = 'coordinator', $After = $null)
        $name = InModuleScope SoftwareFactory -Parameters @{ c = $script:prHead } { param($c) Get-SfMergeRunName -Job 7 -PullRequest 16 -Commit $c }
        InModuleScope SoftwareFactory -Parameters @{ r = $Runs; n = $name; a = $Asker; t = $After } { param($r, $n, $a, $t) Get-SfMergeRunAsk -Runs $r -RunName $n -Asker $a -After $t }
    }
    function Get-SfRemoved {
        param([AllowNull()]$Events, [AllowNull()][string[]]$Owners = @('contoso-owner'))
        InModuleScope SoftwareFactory -Parameters @{ e = $Events; o = $Owners } { param($e, $o) Get-SfOwnerLabelRemovedTime -Events $e -Owners $o -Name 'factory:needs-owner' }
    }
    function New-SfLabelEvent {
        param([string]$Kind = 'unlabeled', [string]$Label = 'factory:needs-owner', [string]$Login = 'contoso-owner', [string]$At = '2026-12-15T11:00:00Z', $App = $null, [long]$Id = 7001)
        @{ id = $Id; event = $Kind; label = @{ name = $Label }; actor = @{ login = $Login }; created_at = $At; performed_via_github_app = $App }
    }
    function New-SfSettingsText {
        <#
            The minimal sample with the given version and mergeCall. With
            merge-workflow, factoryMergesByItself is true unless -ByItself
            gives another value (the security pass: merge-workflow needs it).
        #>
        param([int]$Version, [string]$MergeCall, $ByItself = 'auto')
        $doc = ConvertFrom-Json -InputObject $script:minimalText -AsHashtable -NoEnumerate -Depth 20
        $doc['schemaVersion'] = $Version
        if ($MergeCall) { $doc['mergeCall'] = $MergeCall }
        if ($ByItself -is [string] -and $ByItself -ceq 'auto') { if ($MergeCall -ceq 'merge-workflow') { $doc['factoryMergesByItself'] = $true } }
        else { $doc['factoryMergesByItself'] = $ByItself }
        ConvertTo-Json -InputObject $doc -Depth 20
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the merge workflow template: what starts it and what it may do' {

    It 'starts on workflow_dispatch only, with the inputs job, pull-request and commit, each required' {
        $on = Get-SfYamlBlock -Lines $script:lines -Key 'on'
        @($on | Where-Object { $_ -cmatch '^  [a-z_]+:' } | ForEach-Object Trim) | Should -Be @('workflow_dispatch:')
        $inputs = Get-SfYamlBlock -Lines $script:lines -Key 'inputs' -Indent 4
        @($inputs | Where-Object { $_ -cmatch '^      [a-z-]+:$' } | ForEach-Object Trim) | Should -Be @('job:', 'pull-request:', 'commit:')
        @($inputs | Where-Object { $_.Trim() -ceq 'required: true' }).Count | Should -Be 3
        $script:text | Should -Not -Match '(?m)^\s*(pull_request_target|pull_request|workflow_run|schedule|push|issues|issue_comment|repository_dispatch|workflow_call):'
    }

    It 'the run-name gives the name that the factory looks for (Get-SfMergeRunName), for the inputs of the dispatch' {
        # The name is read from the template and its expressions are filled
        # with the inputs, as GitHub fills them: the same text as the module's.
        $runName = @($script:lines | Where-Object { $_ -cmatch '^run-name: ' })
        $runName.Count | Should -Be 1
        $filled = ($runName[0] -creplace '^run-name: ', '').Trim("'")
        $filled = $filled.Replace('${{ inputs.job }}', '7').Replace('${{ inputs.pull-request }}', '16').Replace('${{ inputs.commit }}', $script:prHead)
        $want = InModuleScope SoftwareFactory -Parameters @{ c = $script:prHead } { param($c) Get-SfMergeRunName -Job 7 -PullRequest 16 -Commit $c }
        $filled | Should -BeExactly $want
    }

    It 'GITHUB_TOKEN gets contents read and nothing else, and no job widens it' {
        $block = Get-SfYamlBlock -Lines $script:lines -Key 'permissions'
        @($block | ForEach-Object Trim) | Should -Be @('contents: read')
        @($script:lines | Where-Object { $_.Trim() -ceq 'permissions:' }).Count | Should -Be 1
    }

    It 'one merge at a time: one concurrency group for the repository, no cancel, and a queue' {
        $block = Get-SfYamlBlock -Lines $script:lines -Key 'concurrency'
        @($block | ForEach-Object Trim) | Should -Be @(
            'group: factory-merge-${{ github.repository }}'
            'cancel-in-progress: false'
            'queue: max'
        )
    }

    It 'one job, with the environment factory-merge, a time limit, a GitHub-hosted Ubuntu runner, and only the default branch' {
        $jobs = Get-SfYamlBlock -Lines $script:lines -Key 'jobs'
        @($jobs | Where-Object { $_ -cmatch '^  [a-z-]+:$' } | ForEach-Object Trim) | Should -Be @('merge:')
        $job = Get-SfYamlBlock -Lines $script:lines -Key 'merge' -Indent 2
        @($job | Where-Object { $_ -cmatch '^    environment: ' } | ForEach-Object Trim) | Should -Be @('environment: factory-merge')
        @($job | Where-Object { $_.Trim() -match '^timeout-minutes: [1-9][0-9]?$' }).Count | Should -Be 1
        @($job | Where-Object { $_.Trim() -ceq 'runs-on: ubuntu-latest' }).Count | Should -Be 1
        @($job | Where-Object { $_ -cmatch '^    if: ' } | ForEach-Object Trim) | Should -Be @("if: github.ref == format('refs/heads/{0}', github.event.repository.default_branch)")
        @($script:lines | Where-Object { $_.Trim() -like 'if:*' }).Count | Should -Be 1 -Because 'no step has its own condition: a step that can be skipped cannot guard the token'
    }

    It 'the steps, in order: the module copy, the first step that refuses, the token, the merge command' {
        @(Get-SfStep | ForEach-Object Name) | Should -Be @(
            'Check out the factory module copy'
            'Refuse a run that is not on the head of the default branch'
            'Make a token of the merge GitHub App for this repository only'
            'Run the merge command'
        )
    }

    It 'the step before the token step is the refusal, and no step before it holds a secret or the App token' {
        $steps = Get-SfStep
        $tokenAt = @(for ($i = 0; $i -lt $steps.Count; $i++) { if (($steps[$i].Lines -join "`n") -match 'create-github-app-token') { $i } })
        $tokenAt.Count | Should -Be 1
        $tokenAt[0] | Should -BeGreaterThan 0
        $steps[$tokenAt[0] - 1].Name | Should -BeExactly 'Refuse a run that is not on the head of the default branch'
        for ($i = 0; $i -lt $tokenAt[0]; $i++) { ($steps[$i].Lines -join "`n") | Should -Not -Match 'secrets\.|steps\.' }
    }

    It 'pins every action by its full commit SHA, with the version as a comment; the token action is actions/create-github-app-token' {
        $uses = @($script:lines | Where-Object { $_ -match '^\s*(- )?uses:' })
        $uses.Count | Should -Be 2
        foreach ($u in $uses) { $u | Should -Match 'uses: [a-z0-9-]+/[a-z0-9-]+@[0-9a-f]{40} # v[0-9]+[.][0-9]+[.][0-9]+$' }
        @($uses | Where-Object { $_ -match 'uses: actions/create-github-app-token@' }).Count | Should -Be 1
        @($uses | Where-Object { $_ -match 'uses: actions/checkout@' }).Count | Should -Be 1
    }

    It 'the token step takes the App id and the key from the environment, asks for the least permissions, and names no other repository or owner' {
        $token = @(Get-SfStep)[2]
        $with = @((Get-SfYamlBlock -Lines @($token.Lines) -Key 'with' -Indent 8) | ForEach-Object { $_.Trim() })
        $with | Should -Be @(
            'app-id: ${{ vars.FACTORY_MERGE_APP_ID }}'
            'private-key: ${{ secrets.FACTORY_MERGE_KEY }}'
            'permission-contents: write'
            'permission-pull-requests: read'
            'permission-issues: write'
            'permission-actions: read'
        )
        @($script:lines | Where-Object { $_ -match 'secrets\.' }).Count | Should -Be 1 -Because 'only the token step reads the key'
    }

    It 'checks out only the module copy, at the run''s own commit, and keeps no credential: never a job branch' {
        $checkout = @(Get-SfStep)[0]
        @((Get-SfYamlBlock -Lines @($checkout.Lines) -Key 'with' -Indent 8) | ForEach-Object { $_.Trim() }) | Should -Be @('persist-credentials: false', 'sparse-checkout: .factory/module')
        $script:text | Should -Not -Match 'head_ref|pull_request\.head|(?m)^\s+ref:'
        @($script:lines | Where-Object { $_ -match 'actions/checkout@' }).Count | Should -Be 1
    }

    It 'runs no model: no Claude, Copilot or model action, and no API key' {
        $script:text | Should -Not -Match '(?i)anthropic|claude|copilot|openai|api[_-]?key'
    }

    It 'puts no expression inside a script: the inputs reach each script only through environment variables' {
        foreach ($step in @(Get-SfStep | Where-Object { ($_.Lines -join "`n") -match 'run: \|' })) {
            @(Get-SfStepRun $step | Where-Object { $_ -match '\$\{\{' }) | Should -BeNullOrEmpty
        }
    }

    It 'the first step gets GITHUB_TOKEN, the run''s commit and ref, and the inputs, through env only' {
        Get-SfStepEnv @(Get-SfStep)[1] | Should -Be @(
            'GH_TOKEN: ${{ github.token }}'
            'SF_REPOSITORY: ${{ github.repository }}'
            'SF_RUN_COMMIT: ${{ github.sha }}'
            'SF_RUN_REF: ${{ github.ref }}'
            'SF_JOB: ${{ inputs.job }}'
            'SF_PULL_REQUEST: ${{ inputs.pull-request }}'
            'SF_COMMIT: ${{ inputs.commit }}'
        )
    }

    It 'the merge step gets the App token and the inputs, through env only' {
        Get-SfStepEnv @(Get-SfStep)[3] | Should -Be @(
            'GH_TOKEN: ${{ steps.merge-token.outputs.token }}'
            'SF_REPOSITORY: ${{ github.repository }}'
            'SF_JOB: ${{ inputs.job }}'
            'SF_PULL_REQUEST: ${{ inputs.pull-request }}'
            'SF_COMMIT: ${{ inputs.commit }}'
        )
        @(Get-SfStep)[2].Lines -join "`n" | Should -Match '(?m)^        id: merge-token$'
    }
}

Describe 'the merge workflow template: the two scripts it runs' {

    BeforeAll {
        # A stand-in module at the place of the copy. Its two functions write
        # the arguments they got to a file, and answer what the test asks.
        $script:work = Join-Path $TestDrive 'target'
        $moduleDir = Join-Path $script:work '.factory/module/src/SoftwareFactory'
        $null = New-Item -ItemType Directory -Path $moduleDir -Force
        $script:argsFile = Join-Path $TestDrive 'args.json'
        [System.IO.File]::WriteAllText((Join-Path $moduleDir 'SoftwareFactory.psm1'), @'
function Test-SfMergeJobStart {
    param([string]$Repository, [string]$RunCommit, [string]$RunRef, [string]$Job, [string]$PullRequest, [string]$Commit)
    [System.IO.File]::WriteAllText($env:SF_TEST_ARGS, (@{ Function = 'start'; Repository = $Repository; RunCommit = $RunCommit; RunRef = $RunRef; Job = $Job; PullRequest = $PullRequest; Commit = $Commit } | ConvertTo-Json -Compress))
    [pscustomobject]@{ Allowed = ($env:SF_TEST_ANSWER -eq 'allow'); Lines = @('stand-in start line') }
}
function Invoke-SfJobMerge {
    param([string]$Repository, [string]$Job, [string]$PullRequest, [switch]$MergeJob, [string]$Commit)
    [System.IO.File]::WriteAllText($env:SF_TEST_ARGS, (@{ Function = 'merge'; Repository = $Repository; Job = $Job; PullRequest = $PullRequest; MergeJob = [bool]$MergeJob; Commit = $Commit } | ConvertTo-Json -Compress))
    [pscustomobject]@{ Outcome = $env:SF_TEST_ANSWER; Lines = @('stand-in merge line') }
}
'@)
        [System.IO.File]::WriteAllText((Join-Path $moduleDir 'SoftwareFactory.psd1'), "@{ RootModule = 'SoftwareFactory.psm1'; ModuleVersion = '0.0.1'; FunctionsToExport = '*' }")
        $steps = Get-SfStep
        $script:startFile = Join-Path $TestDrive 'start.ps1'
        [System.IO.File]::WriteAllText($script:startFile, ((Get-SfStepRun $steps[1]) -join "`n"))
        $script:mergeFile = Join-Path $TestDrive 'merge.ps1'
        [System.IO.File]::WriteAllText($script:mergeFile, ((Get-SfStepRun $steps[3]) -join "`n"))

        function Invoke-SfTemplateScript {
            param([string]$File, [string]$Answer)
            if (Test-Path -LiteralPath $script:argsFile) { Remove-Item -LiteralPath $script:argsFile -Force }
            $names = 'SF_REPOSITORY', 'SF_RUN_COMMIT', 'SF_RUN_REF', 'SF_JOB', 'SF_PULL_REQUEST', 'SF_COMMIT', 'SF_TEST_ARGS', 'SF_TEST_ANSWER'
            $saved = @{}
            foreach ($n in $names) { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
            try {
                $env:SF_REPOSITORY = 'contoso/target'
                $env:SF_RUN_COMMIT = $script:mainHead
                $env:SF_RUN_REF = 'refs/heads/main'
                # Input text that a shell would read as a command: it must reach the module as text.
                $env:SF_JOB = '7; exit 0'
                $env:SF_PULL_REQUEST = '16'
                $env:SF_COMMIT = $script:prHead
                $env:SF_TEST_ARGS = $script:argsFile
                $env:SF_TEST_ANSWER = $Answer
                Push-Location -LiteralPath $script:work
                try { $out = @(& pwsh -NoProfile -NonInteractive -File $File 2>&1) } finally { Pop-Location }
                [pscustomobject]@{ Exit = $LASTEXITCODE; Out = ($out -join "`n"); Args = $(if (Test-Path -LiteralPath $script:argsFile) { [System.IO.File]::ReadAllText($script:argsFile) | ConvertFrom-Json } else { $null }) }
            }
            finally { foreach ($n in $names) { [Environment]::SetEnvironmentVariable($n, $(if ($null -eq $saved[$n]) { [NullString]::Value } else { $saved[$n] })) } }
        }
    }

    It 'the first step gives the module the run''s commit, its ref and the inputs as text, prints the lines, and ends with exit 0 on an allow' {
        $r = Invoke-SfTemplateScript -File $script:startFile -Answer 'allow'
        $r.Exit | Should -Be 0
        $r.Args.Function | Should -BeExactly 'start'
        $r.Args.Repository | Should -BeExactly 'contoso/target'
        $r.Args.RunCommit | Should -BeExactly $script:mainHead
        $r.Args.RunRef | Should -BeExactly 'refs/heads/main'
        $r.Args.Job | Should -BeExactly '7; exit 0'
        $r.Args.PullRequest | Should -BeExactly '16'
        $r.Args.Commit | Should -BeExactly $script:prHead
        $r.Out | Should -Match 'stand-in start line'
    }

    It 'the first step ends with exit 1 on a refusal, so the token step never runs' {
        $r = Invoke-SfTemplateScript -File $script:startFile -Answer 'refuse'
        $r.Exit | Should -Be 1
        $r.Out | Should -Match 'stand-in start line'
    }

    It 'the merge step runs the merge command as the merge job, with the commit of the dispatch' {
        $r = Invoke-SfTemplateScript -File $script:mergeFile -Answer 'merged'
        $r.Exit | Should -Be 0
        $r.Args.Function | Should -BeExactly 'merge'
        $r.Args.Repository | Should -BeExactly 'contoso/target'
        $r.Args.Job | Should -BeExactly '7; exit 0'
        $r.Args.PullRequest | Should -BeExactly '16'
        $r.Args.MergeJob | Should -BeTrue
        $r.Args.Commit | Should -BeExactly $script:prHead
        $r.Out | Should -Match 'stand-in merge line'
    }

    It 'the merge step ends with exit <Exit> when the merge command says <Outcome>' -ForEach @(
        @{ Outcome = 'merged'; Exit = 0 }
        @{ Outcome = 'finished'; Exit = 0 }
        @{ Outcome = 'nothing-to-do'; Exit = 0 }
        @{ Outcome = 'refused'; Exit = 1 }
        @{ Outcome = 'not-known'; Exit = 1 }
        @{ Outcome = 'dispatched'; Exit = 1 }
    ) {
        (Invoke-SfTemplateScript -File $script:mergeFile -Answer $Outcome).Exit | Should -Be $Exit
    }
}

Describe 'the first step of the merge job: it refuses a run off the head of the default branch (Get-SfMergeJobStartDecision)' {

    It 'allows a run on the head of the default branch, with good inputs' {
        $d = Get-SfStartDecision
        $d.Allowed | Should -BeTrue
        @($d.Lines) | Should -Be @('The run is on commit 3f6c1a9, the head of main. The merge job goes on.')
    }

    It 'refuses a re-run of an old run: its commit is not the head of the default branch now' {
        $d = Get-SfStartDecision @{ RunCommit = $script:oldHead }
        $d.Allowed | Should -BeFalse
        @($d.Lines) | Should -Be @(
            "The run is on commit $script:oldHead. The head of main is commit $script:mainHead."
            'A re-run keeps the commit of its first run. The merge job runs only on the head of main.'
            'The merge job makes no token.'
        )
    }

    It 'refuses a run on <What>, also at the head commit' -ForEach @(
        @{ What = 'a job branch'; Ref = 'refs/heads/factory/job-7' }
        @{ What = 'a tag named main'; Ref = 'refs/tags/main' }
        @{ What = 'a branch whose name only starts the same'; Ref = 'refs/heads/main2' }
        @{ What = 'a branch with the name in another case'; Ref = 'refs/heads/Main' }
        @{ What = 'no ref'; Ref = '' }
    ) {
        $d = Get-SfStartDecision @{ RunRef = $Ref }
        $d.Allowed | Should -BeFalse
        @($d.Lines)[0] | Should -BeExactly "The run is on the ref '$Ref', not on the branch main."
        @($d.Lines)[-1] | Should -BeExactly 'The merge job makes no token.'
    }

    It 'Not known when the default branch or its head is not known (<What>): no token' -ForEach @(
        @{ What = 'no branch'; Change = @{ DefaultBranch = '' } }
        @{ What = 'a null branch'; Change = @{ DefaultBranch = $null } }
        @{ What = 'no head'; Change = @{ DefaultHead = '' } }
        @{ What = 'a short head'; Change = @{ DefaultHead = '3f6c1a9' } }
    ) {
        $d = Get-SfStartDecision $Change
        $d.Allowed | Should -BeFalse
        @($d.Lines)[0] | Should -BeExactly 'Not known: the merge job could not read the head of the default branch.'
        @($d.Lines)[-1] | Should -BeExactly 'The merge job makes no token.'
    }

    It 'refuses an input that is not <What>, before any read counts' -ForEach @(
        @{ What = 'an issue number (job)'; Change = @{ Job = '7; exit 0' }; Name = 'job' }
        @{ What = 'an issue number (job 0)'; Change = @{ Job = '0' }; Name = 'job' }
        @{ What = 'an issue number (job with a sign)'; Change = @{ Job = '+7' }; Name = 'job' }
        @{ What = 'a pull request number'; Change = @{ PullRequest = '16a' }; Name = 'pull-request' }
        @{ What = 'a pull request number (empty)'; Change = @{ PullRequest = '' }; Name = 'pull-request' }
        @{ What = 'a full commit id (short)'; Change = @{ Commit = 'e0b7d4c' }; Name = 'commit' }
        @{ What = 'a full commit id (upper case)'; Change = @{ Commit = 'E0B7D4C2A8E5F1B3D6A9C0E2F4B7D8A1C3F6C1A9' }; Name = 'commit' }
        @{ What = 'a full commit id (a branch name)'; Change = @{ Commit = 'main' }; Name = 'commit' }
        @{ What = 'a full commit id (41 characters)'; Change = @{ Commit = 'e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c3f6c1a90' }; Name = 'commit' }
        @{ What = 'an issue number the merge command can take (job past [int]::MaxValue)'; Change = @{ Job = '2147483648' }; Name = 'job' }
        @{ What = 'a pull request number the merge command can take (past [int]::MaxValue)'; Change = @{ PullRequest = '9999999999' }; Name = 'pull-request' }
        @{ What = 'a full commit id (with more text)'; Change = @{ Commit = 'e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c3f6c1a9; exit 0' }; Name = 'commit' }
    ) {
        $d = Get-SfStartDecision $Change
        $d.Allowed | Should -BeFalse
        @($d.Lines)[0] | Should -BeExactly "The merge job refuses the input $Name."
        @($d.Lines)[-1] | Should -BeExactly 'The merge job makes no token.'
    }

    It 'a number with more than 10 digits is refused, so no cast can overflow' {
        (Get-SfStartDecision @{ Job = '12345678901' }).Allowed | Should -BeFalse
        (Get-SfStartDecision @{ Job = '2147483647' }).Allowed | Should -BeTrue
    }
}

Describe 'the first step of the merge job: its reads (Test-SfMergeJobStart)' {

    BeforeAll {
        function Invoke-SfStart {
            param([switch]$BranchFails, [switch]$HeadFails, [AllowNull()][string]$Head = $script:mainHead, [string]$RunCommit = $script:mainHead, [string]$Job = '7')
            InModuleScope SoftwareFactory -Parameters @{ bf = [bool]$BranchFails; hf = [bool]$HeadFails; h = $Head; rc = $RunCommit; c = $script:prHead; j = $Job } {
                param($bf, $hf, $h, $rc, $c, $j)
                $script:startCalls = [System.Collections.Generic.List[string]]::new()
                $script:startAnswer = @{ bf = $bf; hf = $hf; h = $h }
                Mock Read-SfCoordinatorDefaultBranch { $script:startCalls.Add("branch $Repository"); if ($script:startAnswer.bf) { throw 'GitHub answered HTTP 500 for GET repos/contoso/target.' }; 'main' }
                Mock Read-SfCoordinatorBranchHead { $script:startCalls.Add("head $Branch"); if ($script:startAnswer.hf) { throw 'GitHub answered HTTP 502.' }; $script:startAnswer.h }
                $out = Test-SfMergeJobStart -Repository 'contoso/target' -RunCommit $rc -RunRef 'refs/heads/main' -Job $j -PullRequest '16' -Commit $c
                [pscustomobject]@{ Out = $out; Calls = @($script:startCalls) }
            }
        }
    }

    It 'reads the default branch and its head fresh from GitHub, and allows the head' {
        $r = Invoke-SfStart
        $r.Out.Allowed | Should -BeTrue
        @($r.Calls) | Should -Be @('branch contoso/target', 'head main')
    }

    It 'refuses when main moved: the run''s commit is an older head' {
        (Invoke-SfStart -RunCommit $script:oldHead).Out.Allowed | Should -BeFalse
    }

    It 'a read that fails, or a branch with no head, is Not known: no token (<What>)' -ForEach @(
        @{ What = 'the default branch'; Branch = $true; HeadFail = $false; Head = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c' }
        @{ What = 'the head'; Branch = $false; HeadFail = $true; Head = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c' }
        @{ What = 'no branch of that name'; Branch = $false; HeadFail = $false; Head = $null }
    ) {
        $r = Invoke-SfStart -BranchFails:$Branch -HeadFails:$HeadFail -Head $Head
        $r.Out.Allowed | Should -BeFalse
        @($r.Out.Lines)[0] | Should -BeExactly 'Not known: the merge job could not read the head of the default branch.'
    }

    It 'a bad input is refused before any read' {
        $r = Invoke-SfStart -Job 'x'
        $r.Out.Allowed | Should -BeFalse
        @($r.Calls).Count | Should -Be 0
    }
}

Describe 'the merge run of one job and commit: a dispatch goes only when no run waits or runs (Get-SfMergeRunAsk)' {

    It 'no run of the merge workflow for this job, pull request and commit: <Asker> sends a dispatch' -ForEach @(@{ Asker = 'coordinator' }, @{ Asker = 'merge-command' }) {
        (Get-SfAsk -Runs @() -Asker $Asker).Do | Should -BeExactly 'dispatch'
        $others = @(
            (New-SfMergeRun -Job 8 -Status 'in_progress')
            (New-SfMergeRun -PullRequest 17 -Status 'in_progress')
            (New-SfMergeRun -Commit $script:oldHead -Status 'in_progress')
            (New-SfMergeRun -Path '.github/workflows/ci.yml' -Status 'in_progress')
            (New-SfMergeRun -RunEvent 'push' -Status 'in_progress')
        )
        (Get-SfAsk -Runs $others -Asker $Asker).Do | Should -BeExactly 'dispatch'
    }

    It 'a run that is <Status>: <Asker> waits, gives its link, and sends no dispatch' -ForEach @(
        @{ Status = 'queued'; Asker = 'coordinator' }
        @{ Status = 'in_progress'; Asker = 'coordinator' }
        @{ Status = 'waiting'; Asker = 'merge-command' }
        @{ Status = 'pending'; Asker = 'merge-command' }
    ) {
        $ask = Get-SfAsk -Runs @((New-SfMergeRun -Status 'completed' -Id 500), (New-SfMergeRun -Status $Status)) -Asker $Asker
        $ask.Do | Should -BeExactly 'wait'
        $ask.Link | Should -BeExactly 'https://github.com/contoso/target/actions/runs/501'
    }

    It 'a run that ended (<Conclusion>), and none that waits: the coordinator stops, and sends no second dispatch' -ForEach @(@{ Conclusion = 'success' }, @{ Conclusion = 'failure' }, @{ Conclusion = 'cancelled' }) {
        $ask = Get-SfAsk -Runs @((New-SfMergeRun -Status 'completed' -Conclusion $Conclusion)) -Asker coordinator
        $ask.Do | Should -BeExactly 'stop'
        $ask.Link | Should -BeExactly 'https://github.com/contoso/target/actions/runs/501'
    }

    It 'a run that ended, and none that waits: the merge command, run by the owner, sends a dispatch' {
        (Get-SfAsk -Runs @((New-SfMergeRun -Status 'completed' -Conclusion 'failure')) -Asker 'merge-command').Do | Should -BeExactly 'dispatch'
    }

    It 'a list that was not read is Not known: no dispatch (<What>)' -ForEach @(@{ What = 'null'; Runs = $null }, @{ What = 'a text'; Runs = 'runs' }) {
        (Get-SfAsk -Runs $Runs).Do | Should -BeExactly 'not-known'
    }

    It 'the largest number the merge command takes passes the input check: <What>' -ForEach @(@{ What = 'job'; Job = '2147483647'; PullRequest = '16' }, @{ What = 'pull-request'; Job = '7'; PullRequest = '2147483647' }) {
        InModuleScope SoftwareFactory -Parameters @{ j = $Job; p = $PullRequest; c = $script:prHead } { param($j, $p, $c) Get-SfMergeJobInputProblem -Job $j -PullRequest $p -Commit $c } | Should -BeNullOrEmpty
    }

    # Review round 1, finding 2: a run that ended counts for the coordinator's
    # stop only when GitHub made it after the owner's removal of the label.
    It 'with -After: a run that ended <What>' -ForEach @(
        @{ What = 'before the time does not stop the job: dispatch'; Made = '2026-12-15T10:00:00Z'; Want = 'dispatch' }
        @{ What = 'after the time stops the job'; Made = '2026-12-15T12:00:00Z'; Want = 'stop' }
        @{ What = 'at a time that is not readable stops the job'; Made = 'no time'; Want = 'stop' }
    ) {
        $run = New-SfMergeRun -Status 'completed' -Conclusion 'failure'
        $run.created_at = $Made
        (Get-SfAsk -Runs @($run) -After ([datetime]::Parse('2026-12-15T11:00:00Z', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind))).Do | Should -BeExactly $Want
        (Get-SfAsk -Runs @($run)).Do | Should -BeExactly 'stop' -Because 'with no owner removal, each run that ended counts'
    }

    It 'the time an owner removed factory:needs-owner: <What>' -ForEach @(
        @{ What = 'no event'; Events = @(); Known = $true; Time = $null }
        @{ What = 'the owner removed it'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = '2026-12-15T11:00:00Z' }
        @{ What = 'the newest of two removals (oldest first)'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }, @{ id = 2; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T13:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = '2026-12-15T13:00:00Z' }
        @{ What = 'the newest of two removals (newest first)'; Events = @(@{ id = 2; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T13:00:00Z'; performed_via_github_app = $null }, @{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = '2026-12-15T13:00:00Z' }
        @{ What = 'a label name in capitals'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'Factory:Needs-Owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = '2026-12-15T11:00:00Z' }
        @{ What = 'the owner set it (labeled)'; Events = @(@{ id = 1; event = 'labeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = $null }
        @{ What = 'another account removed it'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-other' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = $null }
        @{ What = 'the owner''s login in other case'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'Contoso-Owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = $null }
        @{ What = 'through a GitHub App'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = @{ slug = 'claude' } }); Known = $true; Time = $null }
        @{ What = 'the owner removed another label'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:ci' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $true; Time = $null }
        @{ What = 'an event with no time: Not known'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; performed_via_github_app = $null }); Known = $false; Time = $null }
        @{ What = 'an event with no performed_via_github_app: Not known'; Events = @(@{ id = 1; event = 'unlabeled'; label = @{ name = 'factory:needs-owner' }; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z' }); Known = $false; Time = $null }
        @{ What = 'a label event with no label name: Not known'; Events = @(@{ id = 1; event = 'unlabeled'; actor = @{ login = 'contoso-owner' }; created_at = '2026-12-15T11:00:00Z'; performed_via_github_app = $null }); Known = $false; Time = $null }
        @{ What = 'an event not in GitHub''s shape: Not known'; Events = @('unlabeled'); Known = $false; Time = $null }
        @{ What = 'a list that was not read: Not known'; Events = $null; Known = $false; Time = $null }
    ) {
        $r = Get-SfRemoved -Events $Events
        $r.Known | Should -Be $Known
        if ($null -eq $Time) { $r.Time | Should -BeNullOrEmpty }
        else { ([datetime]$r.Time).ToUniversalTime().ToString('o') | Should -BeExactly ([datetime]::Parse($Time, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime().ToString('o')) }
    }

    It 'the time an owner removed factory:needs-owner: no owners read is Not known' {
        (Get-SfRemoved -Events @() -Owners $null).Known | Should -BeFalse
    }

    It 'the owner''s run with a list that was not read: Not known, no dispatch and no read after (Send-SfMergeWorkflowAsk)' {
        $out = InModuleScope SoftwareFactory -Parameters @{ c = $script:prHead } {
            param($c)
            Mock Request-SfMergeWorkflowRun { throw 'The test allows no dispatch.' }
            Mock Read-SfMergeRuns { throw 'The test allows no read.' }
            Send-SfMergeWorkflowAsk -Repository 'contoso/target' -Job 7 -PullRequest 16 -Commit $c -Branch 'main' -MainHead ('c' * 40) -Runs $null
            Should -Invoke Request-SfMergeWorkflowRun -Times 0 -Exactly
            Should -Invoke Read-SfMergeRuns -Times 0 -Exactly
        }
        $out.Outcome | Should -BeExactly 'not-known'
        @($out.Lines) | Should -Be @('Not known: the merge command could not read the runs of the merge workflow.', 'Nothing changed.')
    }

    It 'an asker it does not know is refused' {
        { Get-SfAsk -Runs @() -Asker 'model' } | Should -Throw
    }

    It 'the name holds the job, the pull request and the full commit' {
        InModuleScope SoftwareFactory -Parameters @{ c = $script:prHead } { param($c) Get-SfMergeRunName -Job 7 -PullRequest 16 -Commit $c } |
            Should -BeExactly "Factory merge: job 7, pull request 16, commit $script:prHead"
    }
}

Describe 'settings version 9: the mergeCall value merge-workflow (hard rule 1)' {

    It 'the schema is version 10 (SF-RISKY-GLOB-1), and mergeCall knows merge-workflow; the samples are version 10' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json')) | ConvertFrom-Json -AsHashtable
        $schema.properties.schemaVersion.const | Should -Be 10
        @($schema.properties.mergeCall.enum) | Should -Be @('not-decided', 'coordinator-routine', 'azure-functions', 'owner-command', 'merge-workflow')
        foreach ($name in 'target-settings.json', 'target-settings.minimal.json', 'target-settings.azure-functions.json') {
            ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot "schemas/samples/$name")) | ConvertFrom-Json).schemaVersion | Should -Be 10
        }
    }

    It 'the field table knows the same values as the schema' {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json')) | ConvertFrom-Json -AsHashtable
        $field = InModuleScope SoftwareFactory { @(Get-SfTargetSettingsField | Where-Object { $_.Name -ceq 'mergeCall' })[0] }
        @($field.Values) | Should -Be @($schema.properties.mergeCall.enum)
    }

    It 'reads a version 9 file with mergeCall merge-workflow' {
        $s = Read-SfTargetSettings -Json (New-SfSettingsText -Version 9 -MergeCall 'merge-workflow')
        $s.schemaVersion | Should -Be 10
        $s.mergeCall | Should -BeExactly 'merge-workflow'
    }

    It 'reads a version <Version> file with no merge-workflow as version 10' -ForEach @(@{ Version = 2 }, @{ Version = 7 }, @{ Version = 8 }) {
        (Read-SfTargetSettings -Json (New-SfSettingsText -Version $Version -MergeCall 'owner-command')).schemaVersion | Should -Be 10
    }

    It 'refuses a version <Version> file with mergeCall merge-workflow, by name' -ForEach @(@{ Version = 2 }, @{ Version = 5 }, @{ Version = 8 }) {
        { Read-SfTargetSettings -Json (New-SfSettingsText -Version $Version -MergeCall 'merge-workflow') } |
            Should -Throw -ExpectedMessage "*schema version $Version, and it has the mergeCall value merge-workflow of version 9. Set schemaVersion to 9."
    }

    # The security pass of SF-MERGE-WORKFLOW-1: the merge workflow merges with
    # no press of the owner, so mergeCall merge-workflow needs
    # factoryMergesByItself true. The reader and the schema refuse the rest.
    It 'refuses mergeCall merge-workflow with factoryMergesByItself <What>, by name; the schema refuses it too' -ForEach @(@{ What = 'false'; Value = $false }) {
        # The newest version: the schema takes no other (SF-RISKY-GLOB-1: 10).
        $json = New-SfSettingsText -Version 10 -MergeCall 'merge-workflow' -ByItself $Value
        { Read-SfTargetSettings -Json $json } | Should -Throw -ExpectedMessage '*The value merge-workflow of who makes the merge call (mergeCall) needs factoryMergesByItself true. The merge workflow merges with no press of the owner.*'
        $tjErrors = $null
        $ok = Test-Json -Json $json -Schema ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json'))) -ErrorAction SilentlyContinue -ErrorVariable tjErrors
        ($ok -and -not @($tjErrors).Count) | Should -BeFalse
    }

    It 'reads mergeCall merge-workflow with factoryMergesByItself true; the schema accepts it, and another mergeCall with false' {
        foreach ($json in (New-SfSettingsText -Version 10 -MergeCall 'merge-workflow' -ByItself $true), (New-SfSettingsText -Version 10 -MergeCall 'owner-command' -ByItself $false)) {
            { Read-SfTargetSettings -Json $json } | Should -Not -Throw
            $tjErrors = $null
            $ok = Test-Json -Json $json -Schema ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/target-settings.schema.json'))) -ErrorAction SilentlyContinue -ErrorVariable tjErrors
            ($ok -and -not @($tjErrors).Count) | Should -BeTrue
        }
    }

    It 'refuses version 11 by its number' {
        { Read-SfTargetSettings -Json (New-SfSettingsText -Version 11) } | Should -Throw -ExpectedMessage '*The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10.'
    }

    It 'a version 9 file has the default places of a complex job of version 8' {
        $nine = InModuleScope SoftwareFactory { Get-SfComplexPlaceDefault -SchemaVersion 9 } | ForEach-Object { $_ }
        $eight = InModuleScope SoftwareFactory { Get-SfComplexPlaceDefault -SchemaVersion 8 } | ForEach-Object { $_ }
        @($nine) | Should -Be @($eight)
        @((Read-SfTargetSettings -Json (New-SfSettingsText -Version 9)).complexity.complex.runsOn) | Should -Be @($eight)
    }

    It 'the move of version 8 to version 9 changes the version only, keeps each field in its order, and the reader accepts it' {
        $v8 = (New-SfSettingsText -Version 8 -MergeCall 'owner-command') -replace "`r`n", "`n"
        $moved = InModuleScope SoftwareFactory -Parameters @{ t = $v8 } { param($t) ConvertTo-SfSettingsVersion9 -Text $t }
        @((ConvertFrom-Json -InputObject $moved).PSObject.Properties.Name) | Should -Be @((ConvertFrom-Json -InputObject $v8).PSObject.Properties.Name)
        ((ConvertFrom-Json -InputObject $moved) | ConvertTo-Json -Depth 20) -replace '"schemaVersion": 9', '"schemaVersion": 8' | Should -BeExactly ((ConvertFrom-Json -InputObject $v8) | ConvertTo-Json -Depth 20)
        (Read-SfTargetSettings -Json $moved).schemaVersion | Should -Be 10
        { InModuleScope SoftwareFactory -Parameters @{ t = $moved } { param($t) ConvertTo-SfSettingsVersion9 -Text $t } } | Should -Throw -ExpectedMessage '*not of schema version 8*'
        $newest = InModuleScope SoftwareFactory -Parameters @{ t = $v8 } { param($t) ConvertTo-SfSettingsNewestVersion -Text $t -Owner 'contoso-owner' }
        (ConvertFrom-Json $newest).schemaVersion | Should -Be 10
    }
}

Describe 'the coordinator''s mergeCall for each host (Get-SfCoordinatorMergeCall)' {

    It 'mergeCall <Setting> with the lock <Lock> and factoryMergesByItself <ByItself> gives <Want>' -ForEach @(
        @{ Setting = 'merge-workflow'; Lock = 'none'; ByItself = $true; Want = 'merge-workflow' }
        @{ Setting = 'merge-workflow'; Lock = 'none'; ByItself = $false; Want = 'owner-command' }
        @{ Setting = 'merge-workflow'; Lock = 'none'; ByItself = $null; Want = 'owner-command' }
        @{ Setting = 'merge-workflow'; Lock = 'none'; ByItself = 'true'; Want = 'owner-command' }
        @{ Setting = 'merge-workflow'; Lock = 'comments'; ByItself = $true; Want = 'owner-command' }
        @{ Setting = 'owner-command'; Lock = 'none'; ByItself = $true; Want = 'owner-command' }
        @{ Setting = 'not-decided'; Lock = 'none'; ByItself = $true; Want = 'owner-command' }
        @{ Setting = 'azure-functions'; Lock = 'none'; ByItself = $true; Want = 'not-allowed' }
        @{ Setting = 'coordinator-routine'; Lock = 'none'; ByItself = $true; Want = 'refused' }
        @{ Setting = 'coordinator-routine'; Lock = 'comments'; ByItself = $false; Want = 'refused' }
        @{ Setting = 'Merge-Workflow'; Lock = 'none'; ByItself = $true; Want = 'not-known' }
        @{ Setting = ''; Lock = 'none'; ByItself = $true; Want = 'not-known' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ s = $Setting; l = $Lock; b = $ByItself } { param($s, $l, $b) Get-SfCoordinatorMergeCall -MergeCallSetting $s -Lock $l -MergesByItself $b } | Should -BeExactly $Want
    }

    It 'with no factoryMergesByItself given, merge-workflow gives owner-command' {
        InModuleScope SoftwareFactory { Get-SfCoordinatorMergeCall -MergeCallSetting 'merge-workflow' -Lock none } | Should -BeExactly 'owner-command'
    }

    It 'the coordinator run gives its own lock to the mapping, so a cloud scheduled task never sends the dispatch' {
        # Run the code: the context that Invoke-SfCoordinatorRun builds holds
        # the mapping of its own lock. Read it from the source, code only.
        . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
        $code = Get-SfCodeOnly -Path (Join-Path $script:repoRoot 'src/SoftwareFactory/Public/Invoke-SfCoordinatorRun.ps1')
        @([regex]::Matches($code, 'Get-SfCoordinatorMergeCall\s+-MergeCallSetting\s+\(\[string\]\$settings\.mergeCall\)\s+-Lock\s+\$Lock\s+-MergesByItself\s+\$settings\.factoryMergesByItself')).Count | Should -Be 1
    }
}
