#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-DECIDER-WORKFLOW-1: the decider workflow answers the coordinator's
# question with the decider GitHub App's token (design section 5, The two jobs
# of the decider workflow; section 6, What the model reads and writes).
#
# - The template factory-decider.yml: the contract of SF-DECIDER-FIRE-1 (file
#   name, inputs, run-name, concurrency, time limits), two jobs, the App's key
#   named in the job that runs no model only, the settings of the model step,
#   actions pinned by their full commit SHA, and no expression in a script.
#   Its scripts RUN in a separate pwsh with a stand-in module, so what reaches
#   the module and the exit code are measured, not read from the text.
# - The first step's rule and its read (Test-SfDeciderJobStart).
# - The three parts around the model: Initialize-SfDeciderAnswer,
#   Read-SfDeciderAnswer and Publish-SfDeciderAnswer, with GitHub mocked at
#   the one call of the boundary (Invoke-SfGitHubRest).
# - What the bootstrap offers (Get-SfDeciderWorkflowPlan, and the plan).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:text = InModuleScope SoftwareFactory { Get-SfDeciderWorkflowText }
    $script:lines = @($script:text -split "`n")
    # The lines with no comment line: a rule about the text never matches its
    # own explanation.
    $script:code = @($script:lines | Where-Object { -not $_.TrimStart().StartsWith('#') }) -join "`n"
    $script:catalogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))
    $script:mainHead = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
    $script:oldHead = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7'

    function Get-SfYamlBlock {
        <#
            The lines under one key: from the line after "<indent><key>:" to
            the line before the next line with the same or a smaller indent,
            with no comment line and no blank line. Throws when the key is
            not there once, so a test never reads an empty block.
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
    function Get-SfJobLines { param([string]$Job) $jobs = Get-SfYamlBlock -Lines $script:lines -Key 'jobs'; Get-SfYamlBlock -Lines $jobs -Key $Job -Indent 2 }
    function Get-SfJobSteps {
        <# The steps of one job, in order: each as Name and Lines. Throws when the job has no steps. #>
        param([string]$Job)
        $steps = Get-SfYamlBlock -Lines (Get-SfJobLines $Job) -Key 'steps' -Indent 4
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
        if (-not $out.Count) { throw "The job $Job has no steps." }
        $out.ToArray()
    }
    function Get-SfStepRun {
        <# The run: | lines of one step, without their indent. #>
        param([Parameter(Mandatory)]$Step)
        $stepLines = @($Step.Lines)
        $out = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $stepLines.Count; $i++) {
            if ($stepLines[$i].Trim() -cne 'run: |') { continue }
            $base = $stepLines[$i].Length - $stepLines[$i].TrimStart().Length
            for ($j = $i + 1; $j -lt $stepLines.Count; $j++) {
                $l = $stepLines[$j]
                if ($l.Trim() -and ($l.Length - $l.TrimStart().Length) -le $base) { break }
                $out.Add($(if ($l.Length -gt $base + 2) { $l.Substring($base + 2) } else { '' }))
            }
        }
        if (-not $out.Count) { throw "The step $($Step.Name) has no run block." }
        , $out.ToArray()
    }
    function Get-SfStepBlock { param([Parameter(Mandatory)]$Step, [string]$Key) @((Get-SfYamlBlock -Lines @($Step.Lines) -Key $Key -Indent 8) | ForEach-Object { $_.Trim() }) }
    function Get-SfStepIf { param([Parameter(Mandatory)]$Step) @(@($Step.Lines) | Where-Object { $_ -cmatch '^        if: ' } | ForEach-Object { $_.Trim() }) }

    function Get-SfStart {
        param([hashtable]$Change = @{})
        $with = @{ RunCommit = $script:mainHead; RunRef = 'refs/heads/main'; DefaultBranch = 'main'; DefaultHead = $script:mainHead; Job = '7'; Question = '100'; AppId = '123456' }
        foreach ($k in $Change.Keys) { $with[$k] = $Change[$k] }
        InModuleScope SoftwareFactory -Parameters @{ w = $with } { param($w) Get-SfDeciderJobStartDecision @w }
    }

    # ---- a target of the decider, as GitHub gives it ----
    $script:itemPath = 'docs/backlog/sf-demo-1-a-demo-item.md'
    $script:deciderSource = @{ login = 'contoso-decider[bot]'; app = 'contoso-decider' }
    $script:coordinatorSource = @{ login = 'contoso-owner'; app = 'claude' }
    function New-SfTestComment {
        param([long]$Id, [string]$Body, $Source = $script:coordinatorSource, [int]$MinutesAgo = 5)
        $made = [DateTimeOffset]::UtcNow.AddMinutes(-$MinutesAgo).UtcDateTime
        @{ id = $Id; body = $Body; user = @{ login = $Source.login }; created_at = $made; updated_at = $made; html_url = "https://example.com/c/$Id"; performed_via_github_app = @{ slug = $Source.app } }
    }
    function New-SfTestQuestion {
        param([long]$Id = 100, [string]$Item = 'SF-DEMO-1', [int]$MinutesAgo = 5)
        $body = InModuleScope SoftwareFactory -Parameters @{ t = $Item } { param($t) New-SfDeciderAskRecord -Issue 7 -Item $t }
        New-SfTestComment -Id $Id -Body $body -MinutesAgo $MinutesAgo
    }
    function New-SfModelText {
        param([long]$Issue = 7, [string]$Item = 'SF-DEMO-1', [string]$Risk = 'risky')
        [ordered]@{
            schemaVersion = 3; issue = $Issue; item = $Item
            intake     = [ordered]@{ answer = 'eligible'; reason = 'The item changes two files of the repository.' }
            scope      = [ordered]@{ answer = 'one-job'; reason = 'The item changes one function and its test.' }
            complexity = [ordered]@{ answer = 'complex'; reason = 'The item does not say which of two designs to use.' }
            risk       = [ordered]@{ answer = $Risk; reason = 'The item changes how the page checks a token.' }
            doneMeans  = [ordered]@{ answer = 'written'; sentences = @('The page refuses a token that is too old.', 'A test proves the refusal.'); reason = 'The item names the behaviour and its test.' }
        } | ConvertTo-Json -Depth 5
    }
    function New-SfDeciderTarget {
        <# What GitHub holds for the target contoso/target: its files, its job ticket 7 and that ticket's comments. posted gets each POST. #>
        param([object[]]$Comments = @(New-SfTestQuestion), [bool]$Accepted = $true, [bool]$On = $true, [double]$ApiSpend = 20)
        $settings = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
        $settings.spendLimits.claudeApiUsdPerMonth = $ApiSpend
        $catalog = $script:catalogText | ConvertFrom-Json -AsHashtable
        $entry = @($catalog.workTypes | Where-Object { $_.key -ceq 'decider-workflow' })[0]
        $entry.on = $On
        $entry.ownerAcceptsUnproven = $Accepted
        @{
            files    = @{
                '.factory/settings.json'   = $settings | ConvertTo-Json -Depth 20
                '.factory/work-types.json' = $catalog | ConvertTo-Json -Depth 20
                $script:itemPath           = "# SF-DEMO-1: a demo item`n`nIt names a TOKEN-WORD.`n"
            }
            issue    = @{ number = 7; title = 'SF-DEMO-1: a demo item'; body = "The item file is $($script:itemPath)."; labels = @(); state = 'open' }
            comments = [System.Collections.Generic.List[object]]::new([object[]]$Comments)
            posted   = [System.Collections.Generic.List[object]]::new()
            calls    = [System.Collections.Generic.List[string]]::new()
            fail     = ''
        }
    }
    function Use-SfDeciderTarget {
        <# Mocks the one GitHub call of the boundary with -Target. A path it does not know throws. #>
        param([Parameter(Mandatory)]$Target)
        $script:gh = $Target
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest -MockWith {
            $script:gh.calls.Add("$Method $Path")
            if ($script:gh.fail -and $Path -clike $script:gh.fail) { throw "GitHub answered HTTP 502 to $Method $Path." }
            if ($Method -ceq 'POST' -and $Path -ceq 'repos/contoso/target/issues/7/comments') { $script:gh.posted.Add([string]$Body.body); return @{ id = [long]900 } }
            if ($Method -cne 'GET') { throw "The target of the test has no $Method $Path." }
            if ($Path -ceq 'repos/contoso/target') { return @{ default_branch = 'main' } }
            if ($Path -ceq 'repos/contoso/target/git/matching-refs/heads/main') { return @(@{ ref = 'refs/heads/main'; object = @{ sha = '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c' } }) }
            if ($Path -ceq 'repos/contoso/target/issues/7') { return $script:gh.issue }
            if ($Path -ceq 'repos/contoso/target/issues/7/comments') { return $script:gh.comments.ToArray() }
            if ($Path.StartsWith('repos/contoso/target/contents/')) {
                $name = [uri]::UnescapeDataString($Path.Substring('repos/contoso/target/contents/'.Length))
                if (-not $script:gh.files.ContainsKey($name)) { throw "GitHub answered HTTP 404 to GET $Path." }
                return @{ type = 'file'; encoding = 'base64'; content = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($script:gh.files[$name])) }
            }
            throw "The target of the test has no $Method $Path."
        }
    }
    function New-SfWorkFolder {
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        $folder
    }
    function Read-SfOutputs {
        <# The step outputs of a GITHUB_OUTPUT file, read by GitHub's own form: name<<delimiter, the value, the delimiter. #>
        param([string]$Path)
        $all = @([System.IO.File]::ReadAllText($Path) -split "`n")
        $out = @{}
        for ($i = 0; $i -lt $all.Count; $i++) {
            if (-not $all[$i]) { continue }
            if ($all[$i] -cnotmatch '^(?<n>[a-z-]+)<<(?<d>\S+)$') { throw "Not a step output: $($all[$i])" }
            $name = $Matches['n']; $end = $Matches['d']; $value = [System.Collections.Generic.List[string]]::new()
            for ($i++; $all[$i] -cne $end; $i++) { if ($i -ge $all.Count) { throw 'The output has no end.' }; $value.Add($all[$i]) }
            $out[$name] = $value -join "`n"
        }
        $out
    }
    function Invoke-SfInitialize {
        param([string]$PlanToken = 'true', [string]$ApiKey = 'false', [long]$Question = 100)
        $folder = New-SfWorkFolder
        $output = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $r = Initialize-SfDeciderAnswer -Repository contoso/target -Job 7 -Question $Question -Folder $folder -HasPlanToken $PlanToken -HasApiKey $ApiKey -OutputPath $output
        [pscustomobject]@{ Result = $r; Folder = $folder; Files = @(Get-ChildItem -LiteralPath $folder -Force | ForEach-Object Name); Outputs = (Read-SfOutputs $output) }
    }
    function Read-SfPostedAnswer {
        <# The answer that the coordinator reads from the one comment that the workflow posted, as the decider GitHub App. #>
        $script:gh.posted.Count | Should -Be 1
        $settings = Read-SfTargetSettings -Json $script:gh.files['.factory/settings.json']
        $all = @($script:gh.comments.ToArray()) + @(New-SfTestComment -Id 900 -Body $script:gh.posted[0] -Source $script:deciderSource -MinutesAgo 1)
        $read = InModuleScope SoftwareFactory -Parameters @{ c = $all; s = $settings } {
            param($c, $s)
            Get-SfJobFactsAnswer -Comments $c -Job 7 -Item 'SF-DEMO-1' -TrustedSources @($s.trustedSources) -Owners @($s.owners) -CoordinatorSources @($s.trustedSources | Where-Object { $_['kind'] -ceq 'coordinator' }) -Now ([DateTimeOffset]::UtcNow)
        }
        $read.Result | Should -Be 'answer'
        $read.Text | ConvertFrom-Json -AsHashtable
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the decider workflow template: the contract of the coordinator (SF-DECIDER-FIRE-1)' {

    It 'its path is the workflow that the coordinator starts' {
        InModuleScope SoftwareFactory { Get-SfDeciderWorkflowPath } | Should -BeExactly ('.github/workflows/' + (InModuleScope SoftwareFactory { Get-SfDeciderWorkflowFile }))
    }

    It 'starts on workflow_dispatch only, with the two inputs of the coordinator, each required text' {
        $on = Get-SfYamlBlock -Lines $script:lines -Key 'on'
        @($on | Where-Object { $_ -cmatch '^  [a-z_]+:' } | ForEach-Object Trim) | Should -Be @('workflow_dispatch:')
        $inputs = Get-SfYamlBlock -Lines $script:lines -Key 'inputs' -Indent 4
        $names = @($inputs | Where-Object { $_ -cmatch '^      [a-z-]+:$' } | ForEach-Object { $_.Trim().TrimEnd(':') })
        @($inputs | Where-Object { $_.Trim() -ceq 'required: true' }).Count | Should -Be 2
        @($inputs | Where-Object { $_.Trim() -ceq 'type: string' }).Count | Should -Be 2
        # The coordinator's own dispatch gives the same names.
        $sent = InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest { $script:sfSentBody = $Body }
            Send-SfDeciderDispatch -Repository contoso/target -Branch main -Job 7 -Question 100
            $script:sfSentBody
        }
        @($names | Sort-Object) | Should -Be @($sent.inputs.Keys | Sort-Object)
        @($sent.inputs.Values | Where-Object { $_ -isnot [string] }).Count | Should -Be 0
    }

    It 'the run-name gives the name that the coordinator looks for (Get-SfDeciderRunName)' {
        $runName = @($script:lines | Where-Object { $_ -cmatch '^run-name: ' })
        $runName.Count | Should -Be 1
        $filled = ($runName[0] -creplace '^run-name: ', '').Trim("'").Replace('${{ inputs.job }}', '7').Replace('${{ inputs.question }}', '4242')
        $filled | Should -BeExactly (InModuleScope SoftwareFactory { Get-SfDeciderRunName -Job 7 -Question 4242 })
    }

    It 'one concurrency group for each job ticket, and no run in progress is cancelled' {
        @((Get-SfYamlBlock -Lines $script:lines -Key 'concurrency') | ForEach-Object Trim) | Should -Be @(
            'group: factory-decider-${{ inputs.job }}'
            'cancel-in-progress: false'
        )
    }

    It 'the time limits of the two jobs together are less than the time that the coordinator waits' {
        $sum = 0
        foreach ($job in 'answer', 'post') {
            $limit = @((Get-SfJobLines $job) | Where-Object { $_ -cmatch '^    timeout-minutes: [1-9][0-9]*$' })
            $limit.Count | Should -Be 1 -Because $job
            $sum += [int]($limit[0] -creplace '[^0-9]', '')
        }
        $sum | Should -BeLessThan (InModuleScope SoftwareFactory { Get-SfDeciderAnswerMinutes })
        # The model stops before its job does, so the job can still hand over.
        $model = @(Get-SfJobSteps 'answer')[3]
        $step = @(@($model.Lines) | Where-Object { $_ -cmatch '^        timeout-minutes: [1-9][0-9]*$' })
        $step.Count | Should -Be 1
        $jobLimit = [int](@((Get-SfJobLines 'answer') | Where-Object { $_ -cmatch '^    timeout-minutes: ' })[0] -creplace '[^0-9]', '')
        [int]($step[0] -creplace '[^0-9]', '') | Should -BeLessThan $jobLimit
    }
}

Describe 'the decider workflow template: two jobs, and the key only where no model runs' {

    It 'has the jobs answer and post, each on a GitHub-hosted runner, with the environment factory-decider, on the default branch only' {
        $jobs = Get-SfYamlBlock -Lines $script:lines -Key 'jobs'
        @($jobs | Where-Object { $_ -cmatch '^  [a-z-]+:$' } | ForEach-Object Trim) | Should -Be @('answer:', 'post:')
        foreach ($job in 'answer', 'post') {
            $all = Get-SfJobLines $job
            @($all | Where-Object { $_ -cmatch '^    environment: ' } | ForEach-Object Trim) | Should -Be @('environment: factory-decider') -Because $job
            @($all | Where-Object { $_ -cmatch '^    runs-on: ' } | ForEach-Object Trim) | Should -Be @('runs-on: ubuntu-latest') -Because $job
        }
        @((Get-SfJobLines 'answer') | Where-Object { $_ -cmatch '^    if: ' } | ForEach-Object Trim) | Should -Be @("if: github.ref == format('refs/heads/{0}', github.event.repository.default_branch)")
        @((Get-SfJobLines 'post') | Where-Object { $_ -cmatch '^    if: ' } | ForEach-Object Trim) | Should -Be @("if: `${{ !cancelled() && github.ref == format('refs/heads/{0}', github.event.repository.default_branch) && needs.answer.outputs.decision == 'ask' }}")
        @((Get-SfJobLines 'post') | Where-Object { $_ -cmatch '^    needs: ' } | ForEach-Object Trim) | Should -Be @('needs: answer')
    }

    It 'GITHUB_TOKEN only reads: nothing at the top, contents and issues in answer, contents in post, and no id-token' {
        @($script:lines | Where-Object { $_ -ceq 'permissions: {}' }).Count | Should -Be 1
        @((Get-SfYamlBlock -Lines (Get-SfJobLines 'answer') -Key 'permissions' -Indent 4) | ForEach-Object Trim) | Should -Be @('contents: read', 'issues: read')
        @((Get-SfYamlBlock -Lines (Get-SfJobLines 'post') -Key 'permissions' -Indent 4) | ForEach-Object Trim) | Should -Be @('contents: read')
        $script:code | Should -Not -Match 'id-token'
    }

    It 'names the App key once, in the token step of post, and the Claude credentials only in answer' {
        $answer = (Get-SfJobLines 'answer') -join "`n"
        $post = (Get-SfJobLines 'post') -join "`n"
        [regex]::Matches($script:code, 'FACTORY_DECIDER_KEY').Count | Should -Be 1
        $answer | Should -Not -Match 'FACTORY_DECIDER_KEY|create-github-app-token'
        $post | Should -Not -Match 'CLAUDE_CODE_OAUTH_TOKEN|ANTHROPIC_API_KEY|claude-code-action'
        # No other secret, in any form (secrets.X, secrets['X'], toJSON).
        @([regex]::Matches($script:code, 'secrets\b[^ )}]*') | ForEach-Object Value | Sort-Object -Unique) | Should -Be @('secrets.ANTHROPIC_API_KEY', 'secrets.CLAUDE_CODE_OAUTH_TOKEN', 'secrets.FACTORY_DECIDER_KEY')
    }

    It 'the steps, in order: <Job>' -ForEach @(
        @{ Job = 'answer'; Names = @('Check out the factory module copy', 'Refuse a run that is not on the head of the default branch', 'Read the job ticket and write the data for the model', 'Run the model', 'Hand over the answer of the model') }
        @{ Job = 'post'; Names = @('Check out the factory module copy', 'Refuse a run that is not on the head of the default branch', 'Make a token of the decider GitHub App for this repository only', 'Post the answer comment') }
    ) {
        @(Get-SfJobSteps $Job | ForEach-Object Name) | Should -Be $Names
    }

    It 'the refusal has no condition of its own, holds no secret, and is the same in the two jobs' {
        $a = @(Get-SfJobSteps 'answer')[1]
        $b = @(Get-SfJobSteps 'post')[1]
        ($a.Lines -join "`n") | Should -BeExactly ($b.Lines -join "`n")
        ($a.Lines -join "`n") | Should -Not -Match 'secrets\.|steps\.|(?m)^\s+(if|continue-on-error):'
        Get-SfStepBlock $a 'env' | Should -Be @(
            'GH_TOKEN: ${{ github.token }}'
            'SF_REPOSITORY: ${{ github.repository }}'
            'SF_RUN_COMMIT: ${{ github.sha }}'
            'SF_RUN_REF: ${{ github.ref }}'
            'SF_JOB: ${{ inputs.job }}'
            'SF_QUESTION: ${{ inputs.question }}'
            'SF_APP_ID: ${{ vars.FACTORY_DECIDER_APP_ID }}'
        )
    }

    It 'checks out only the module copy, at the run''s own commit, and keeps no credential' {
        foreach ($job in 'answer', 'post') {
            Get-SfStepBlock @(Get-SfJobSteps $job)[0] 'with' | Should -Be @('persist-credentials: false', 'sparse-checkout: .factory/module') -Because $job
        }
        $script:code | Should -Not -Match 'head_ref|pull_request|(?m)^\s+ref:'
    }

    It 'the token step asks for the least permissions, and names no other repository or owner' {
        Get-SfStepBlock @(Get-SfJobSteps 'post')[2] 'with' | Should -Be @(
            'app-id: ${{ vars.FACTORY_DECIDER_APP_ID }}'
            'private-key: ${{ secrets.FACTORY_DECIDER_KEY }}'
            'permission-contents: read'
            'permission-issues: write'
        )
    }

    It 'pins every action by its full commit SHA, with the version as a comment' {
        $uses = @($script:lines | Where-Object { $_ -match '^\s*(- )?uses:' } | ForEach-Object { ($_.Trim() -creplace '^- ', '') })
        $uses | Should -Be @(
            'uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1'
            'uses: anthropics/claude-code-action@bbf0250c9672175517039bce8e01e0ec1dfc7b23 # v1.0.298'
            'uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1'
            'uses: actions/create-github-app-token@f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc # v3.4.0'
        )
    }

    It 'puts no expression inside a script: each value reaches a script only through an environment variable' {
        $scripts = 0
        foreach ($step in @(@(Get-SfJobSteps 'answer') + @(Get-SfJobSteps 'post') | Where-Object { ($_.Lines -join "`n") -match '(?m)^\s+run:' })) {
            $scripts++
            @(Get-SfStepRun $step | Where-Object { $_ -match '\$\{\{' }) | Should -BeNullOrEmpty -Because $step.Name
        }
        $scripts | Should -Be 5
    }

    It 'the model''s words reach the post job only as the environment variable SF_ANSWER of the post step' {
        [regex]::Matches($script:code, 'needs\.answer\.outputs\.answer').Count | Should -Be 1
        Get-SfStepBlock @(Get-SfJobSteps 'post')[3] 'env' | Should -Be @(
            'GH_TOKEN: ${{ steps.decider-token.outputs.token }}'
            'SF_REPOSITORY: ${{ github.repository }}'
            'SF_JOB: ${{ inputs.job }}'
            'SF_QUESTION: ${{ inputs.question }}'
            'SF_MODEL: ${{ needs.answer.outputs.model }}'
            'SF_ANSWER: ${{ needs.answer.outputs.answer }}'
        )
        @((Get-SfYamlBlock -Lines (Get-SfJobLines 'answer') -Key 'outputs' -Indent 4) | ForEach-Object Trim) | Should -Be @(
            'decision: ${{ steps.prepare.outputs.decision }}'
            'model: ${{ steps.hand-over.outputs.model || steps.prepare.outputs.model }}'
            'answer: ${{ steps.hand-over.outputs.answer }}'
        )
    }
}

Describe 'the decider workflow template: the model step' {

    BeforeAll {
        $script:model = @(Get-SfJobSteps 'answer')[3]
        $script:with = Get-SfYamlBlock -Lines @($script:model.Lines) -Key 'with' -Indent 8
        $script:claudeArgs = @((Get-SfYamlBlock -Lines $script:with -Key 'claude_args' -Indent 10) | ForEach-Object Trim)
    }

    It 'runs only when the run answers and the model may run, and its failure does not fail the job' {
        Get-SfStepIf $script:model | Should -Be @("if: steps.prepare.outputs.decision == 'ask' && steps.prepare.outputs.model == 'run'")
        @(@($script:model.Lines) | Where-Object { $_ -ceq '        continue-on-error: true' }).Count | Should -Be 1
        [regex]::Matches($script:code, 'continue-on-error').Count | Should -Be 1
    }

    It 'gives the action these inputs and no other: the prompt of the module copy, a token that only reads, one Claude credential, and one bot' {
        @($script:with | Where-Object { $_ -cmatch '^          [a-z_]+:' } | ForEach-Object Trim) | Should -Be @(
            'prompt: ${{ steps.prepare.outputs.prompt }}'
            'github_token: ${{ github.token }}'
            'claude_code_oauth_token: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}'
            "anthropic_api_key: `${{ secrets.CLAUDE_CODE_OAUTH_TOKEN == '' && secrets.ANTHROPIC_API_KEY || '' }}"
            "allowed_bots: 'github-actions[bot]'"
            'claude_args: |'
        )
        $script:code | Should -Not -Match 'show_full_output|display_report|settings:|plugins:|additional_permissions'
    }

    It 'gives the model two tools and two files, no question to a person, no MCP server, and no settings or skill of the target' {
        $files = InModuleScope SoftwareFactory { Get-SfDeciderFileName }
        $script:claudeArgs | Should -Be @(
            '--model claude-opus-5-5'
            '--max-turns 10'
            '--restricted'
            '--permission-mode dontAsk'
            '--tools "Read,Write"'
            "--allowedTools `"Read(/$($files.Input))`" `"Edit(/$($files.Answer))`""
            '--disallowedTools "mcp__*"'
            '--strict-mcp-config'
            '--setting-sources user'
            '--disable-slash-commands'
        )
    }

    It 'runs the model that the catalogue names' {
        $entry = @(($script:catalogText | ConvertFrom-Json -AsHashtable).workTypes | Where-Object { $_.key -ceq 'decider-workflow' })[0]
        $id = $entry.model.ToLowerInvariant().Replace(' ', '-').Replace('.', '-')
        $script:claudeArgs | Should -Contain "--model $id"
    }

    It 'the step before it says which credentials there are as true or false, never the value' {
        $before = @(Get-SfJobSteps 'answer')[2]
        Get-SfStepBlock $before 'env' | Should -Be @(
            'GH_TOKEN: ${{ github.token }}'
            'SF_REPOSITORY: ${{ github.repository }}'
            'SF_JOB: ${{ inputs.job }}'
            'SF_QUESTION: ${{ inputs.question }}'
            "SF_HAS_PLAN_TOKEN: `${{ secrets.CLAUDE_CODE_OAUTH_TOKEN != '' }}"
            "SF_HAS_API_KEY: `${{ secrets.ANTHROPIC_API_KEY != '' }}"
        )
        Get-SfStepIf $before | Should -BeNullOrEmpty
    }

    It 'the step after it runs also after a model step that failed, and only when a model was to run' {
        Get-SfStepIf @(Get-SfJobSteps 'answer')[4] | Should -Be @("if: `${{ !cancelled() && steps.prepare.outputs.decision == 'ask' && steps.prepare.outputs.model == 'run' }}")
    }

    # GitHub, Contexts (read 2026-12-28): outcome is the result before
    # continue-on-error is applied. The conclusion of a failed step is success.
    It 'the step after it gets the outcome of the model step, never its conclusion' {
        $id = @(@($script:model.Lines) | Where-Object { $_ -cmatch '^        id: ' } | ForEach-Object { $_.Trim() -creplace '^id: ', '' })
        $id | Should -Be @('model')
        Get-SfStepBlock @(Get-SfJobSteps 'answer')[4] 'env' | Should -Be @("SF_OUTCOME: `${{ steps.$($id[0]).outcome }}")
        $script:code | Should -Not -Match '\.conclusion'
    }
}

Describe 'the decider workflow template: the scripts it runs' {

    BeforeAll {
        # A stand-in module: each function writes the arguments it got to a file.
        $script:standIn = @'
function Write-Args { param($Name, $Given) $Given = @{} + $Given; $Given['Function'] = $Name; [System.IO.File]::WriteAllText($env:SF_TEST_ARGS, ($Given | ConvertTo-Json -Compress)) }
function Test-SfDeciderJobStart { param([string]$Repository, [string]$RunCommit, [string]$RunRef, [string]$Job, [string]$Question, [string]$AppId) Write-Args 'start' $PSBoundParameters; [pscustomobject]@{ Allowed = ($env:SF_TEST_ANSWER -eq 'allow'); Lines = @('stand-in line') } }
function Initialize-SfDeciderAnswer { param([string]$Repository, [string]$Job, [string]$Question, [string]$Folder, [string]$HasPlanToken, [string]$HasApiKey, [string]$OutputPath) $g = @{} + $PSBoundParameters; $g['Seen'] = @(Get-ChildItem -LiteralPath $Folder -Force | ForEach-Object Name); Write-Args 'prepare' $g; if ($env:SF_TEST_ANSWER -eq 'throw') { throw 'stand-in error' }; [pscustomobject]@{ Lines = @('stand-in line') } }
function Read-SfDeciderAnswer { param([string]$Outcome, [string]$Folder, [string]$OutputPath) Write-Args 'hand-over' $PSBoundParameters; [pscustomobject]@{ Lines = @('stand-in line') } }
function Publish-SfDeciderAnswer { param([string]$Repository, [string]$Job, [string]$Question, [string]$Model, [string]$AnswerText) Write-Args 'publish' $PSBoundParameters; if ($env:SF_TEST_ANSWER -eq 'throw') { throw 'stand-in error' }; [pscustomobject]@{ Posted = $true; Lines = @('stand-in line') } }
'@
        function New-SfRunnerFolder {
            <# A working folder as the checkout leaves it, and a temp folder of the runner. With -Moved, the module copy is where the prepare step puts it. #>
            param([switch]$Moved)
            $root = New-SfWorkFolder
            $work = Join-Path $root 'work'; $temp = Join-Path $root 'temp'
            $null = New-Item -ItemType Directory -Path $work, $temp
            $copy = if ($Moved) { Join-Path $temp 'factory-module' } else { Join-Path $work '.factory/module' }
            $module = Join-Path $copy 'src/SoftwareFactory'
            $null = New-Item -ItemType Directory -Path $module -Force
            [System.IO.File]::WriteAllText((Join-Path $module 'SoftwareFactory.psm1'), $script:standIn)
            [System.IO.File]::WriteAllText((Join-Path $module 'SoftwareFactory.psd1'), "@{ RootModule = 'SoftwareFactory.psm1'; ModuleVersion = '0.0.1'; FunctionsToExport = '*' }")
            if (-not $Moved) {
                # What a target can hold that must not reach the model.
                foreach ($name in 'CLAUDE.md', '.mcp.json', '.claude/settings.json', '.git/config') {
                    $file = Join-Path $work $name
                    $null = New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force
                    [System.IO.File]::WriteAllText($file, 'target text')
                }
            }
            [pscustomobject]@{ Work = $work; Temp = $temp }
        }
        function Invoke-SfTemplateScript {
            param([string]$Job, [int]$Step, [string]$Answer = 'allow', [switch]$Moved, [string]$ModelAnswer = '{ "x": "$(exit 9)" }')
            $place = New-SfRunnerFolder -Moved:$Moved
            $file = Join-Path $place.Temp 'step.ps1'
            [System.IO.File]::WriteAllText($file, ((Get-SfStepRun @(Get-SfJobSteps $Job)[$Step]) -join "`n"))
            $argsFile = Join-Path $place.Temp 'args.json'
            $set = @{
                SF_REPOSITORY = 'contoso/target'; SF_RUN_COMMIT = $script:mainHead; SF_RUN_REF = 'refs/heads/main'
                # Text that a shell would read as a command: it must reach the module as text.
                SF_JOB = '7; exit 0'; SF_QUESTION = '100; exit 0'; SF_APP_ID = '123456'
                SF_HAS_PLAN_TOKEN = 'true'; SF_HAS_API_KEY = 'false'; SF_MODEL = 'ran'; SF_ANSWER = $ModelAnswer; SF_OUTCOME = 'failure; exit 0'
                RUNNER_TEMP = $place.Temp; GITHUB_OUTPUT = (Join-Path $place.Temp 'output'); SF_TEST_ARGS = $argsFile; SF_TEST_ANSWER = $Answer
            }
            $saved = @{}
            foreach ($n in $set.Keys) { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
            try {
                foreach ($n in $set.Keys) { [Environment]::SetEnvironmentVariable($n, $set[$n]) }
                Push-Location -LiteralPath $place.Work
                try { $out = @(& pwsh -NoProfile -NonInteractive -File $file 2>&1) } finally { Pop-Location }
                [pscustomobject]@{ Exit = $LASTEXITCODE; Out = ($out -join "`n"); Args = $(if (Test-Path -LiteralPath $argsFile) { [System.IO.File]::ReadAllText($argsFile) | ConvertFrom-Json } else { $null }); Place = $place }
            }
            finally { foreach ($n in $set.Keys) { [Environment]::SetEnvironmentVariable($n, $(if ($null -eq $saved[$n]) { [NullString]::Value } else { $saved[$n] })) } }
        }
    }

    It 'the refusal of the job <Job> gives the module each value as text, and ends with exit <Exit> on <Answer>' -ForEach @(
        @{ Job = 'answer'; Answer = 'allow'; Exit = 0 }, @{ Job = 'answer'; Answer = 'refuse'; Exit = 1 }
        @{ Job = 'post'; Answer = 'allow'; Exit = 0 }, @{ Job = 'post'; Answer = 'refuse'; Exit = 1 }
    ) {
        $r = Invoke-SfTemplateScript -Job $Job -Step 1 -Answer $Answer
        $r.Exit | Should -Be $Exit -Because $r.Out
        $r.Out | Should -Match 'stand-in line'
        $r.Args.Function | Should -BeExactly 'start'
        $r.Args.Repository | Should -BeExactly 'contoso/target'
        $r.Args.RunCommit | Should -BeExactly $script:mainHead
        $r.Args.RunRef | Should -BeExactly 'refs/heads/main'
        $r.Args.Job | Should -BeExactly '7; exit 0'
        $r.Args.Question | Should -BeExactly '100; exit 0'
        $r.Args.AppId | Should -BeExactly '123456'
    }

    It 'the data step empties the working folder before the module writes the data, and the module copy is outside it' {
        $r = Invoke-SfTemplateScript -Job answer -Step 2
        $r.Exit | Should -Be 0 -Because $r.Out
        $r.Args.Function | Should -BeExactly 'prepare'
        @($r.Args.Seen).Count | Should -Be 0 -Because 'no file of the target is in the folder of the model'
        [System.IO.Path]::GetFullPath($r.Args.Folder) | Should -BeExactly $r.Place.Work
        $r.Args.Question | Should -BeExactly '100; exit 0'
        $r.Args.HasPlanToken | Should -BeExactly 'true'
        $r.Args.HasApiKey | Should -BeExactly 'false'
        $r.Args.OutputPath | Should -BeExactly (Join-Path $r.Place.Temp 'output')
        Join-Path $r.Place.Temp 'factory-module/src/SoftwareFactory/SoftwareFactory.psd1' | Should -Exist
    }

    It 'the data step fails when the module could not read the target' {
        (Invoke-SfTemplateScript -Job answer -Step 2 -Answer 'throw').Exit | Should -Not -Be 0
    }

    It 'the hand-over step reads the answer from the working folder, with the module copy from outside it' {
        $r = Invoke-SfTemplateScript -Job answer -Step 4 -Moved
        $r.Exit | Should -Be 0 -Because $r.Out
        $r.Args.Function | Should -BeExactly 'hand-over'
        $r.Args.Outcome | Should -BeExactly 'failure; exit 0'
        [System.IO.Path]::GetFullPath($r.Args.Folder) | Should -BeExactly $r.Place.Work
        $r.Args.OutputPath | Should -BeExactly (Join-Path $r.Place.Temp 'output')
    }

    It 'the post step gives the module the model''s words as text, and fails when nothing could be posted' {
        $r = Invoke-SfTemplateScript -Job post -Step 3
        $r.Exit | Should -Be 0 -Because $r.Out
        $r.Args.Function | Should -BeExactly 'publish'
        $r.Args.Repository | Should -BeExactly 'contoso/target'
        $r.Args.Job | Should -BeExactly '7; exit 0'
        $r.Args.Question | Should -BeExactly '100; exit 0'
        $r.Args.Model | Should -BeExactly 'ran'
        $r.Args.AnswerText | Should -BeExactly '{ "x": "$(exit 9)" }'
        (Invoke-SfTemplateScript -Job post -Step 3 -Answer 'throw').Exit | Should -Not -Be 0
    }
}

Describe 'the first step of each decider job (Get-SfDeciderJobStartDecision, Test-SfDeciderJobStart)' {

    It 'allows a run on the head of the default branch' {
        $d = Get-SfStart
        $d.Allowed | Should -BeTrue
        @($d.Lines) | Should -Be @('The run is on commit 3f6c1a9, the head of main. The decider job goes on.')
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'a re-run of an old run'; Change = @{ RunCommit = 'c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7' }; First = 'The run is on commit c7d2e8f1a4b6c9d0e3f5a7b2c4d6e8f0a1b3c5d7. The head of main is commit 3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c.' }
        @{ What = 'a run on a job branch'; Change = @{ RunRef = 'refs/heads/factory/job-7' }; First = "The run is on the ref 'refs/heads/factory/job-7', not on the branch main." }
        @{ What = 'a run on a tag named main'; Change = @{ RunRef = 'refs/tags/main' }; First = "The run is on the ref 'refs/tags/main', not on the branch main." }
        @{ What = 'a default branch that is not known'; Change = @{ DefaultBranch = $null }; First = 'Not known: the decider job could not read the head of the default branch.' }
        @{ What = 'a head that is not known'; Change = @{ DefaultHead = '' }; First = 'Not known: the decider job could not read the head of the default branch.' }
        @{ What = 'a job that is not a number'; Change = @{ Job = '7; exit 0' }; First = 'The decider job refuses the input job.' }
        @{ What = 'the job 0'; Change = @{ Job = '0' }; First = 'The decider job refuses the input job.' }
        @{ What = 'a job with a line break'; Change = @{ Job = "7`n" }; First = 'The decider job refuses the input job.' }
        @{ What = 'a question that is not a number'; Change = @{ Question = 'x' }; First = 'The decider job refuses the input question.' }
        @{ What = 'no question'; Change = @{ Question = '' }; First = 'The decider job refuses the input question.' }
        @{ What = 'an environment with no App id'; Change = @{ AppId = ' ' }; First = 'The environment factory-decider has no variable FACTORY_DECIDER_APP_ID.' }
    ) {
        $d = Get-SfStart $Change
        $d.Allowed | Should -BeFalse
        @($d.Lines)[0] | Should -BeExactly $First
        @($d.Lines)[-1] | Should -BeExactly 'The decider job starts no model and makes no token.'
    }

    It 'takes the id of a question that is larger than a 32-bit number' {
        (Get-SfStart @{ Question = '99999999999' }).Allowed | Should -BeTrue
    }

    It 'reads the default branch and its head fresh, and allows the run on it' {
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $with = @{ Repository = 'contoso/target'; RunRef = 'refs/heads/main'; Job = '7'; Question = '100'; AppId = '123456' }
        (Test-SfDeciderJobStart @with -RunCommit $script:mainHead).Allowed | Should -BeTrue
        (Test-SfDeciderJobStart @with -RunCommit $script:oldHead).Allowed | Should -BeFalse
    }

    It 'a failed read is Not known and refuses; a bad input is refused with no read' {
        $gh = New-SfDeciderTarget; $gh.fail = '*/matching-refs/*'
        Use-SfDeciderTarget $gh
        $d = Test-SfDeciderJobStart -Repository contoso/target -RunCommit $script:mainHead -RunRef refs/heads/main -Job 7 -Question 100 -AppId 123456
        $d.Allowed | Should -BeFalse
        @($d.Lines)[0] | Should -BeExactly 'Not known: the decider job could not read the head of the default branch.'
        $gh.calls.Clear()
        (Test-SfDeciderJobStart -Repository contoso/target -RunCommit $script:mainHead -RunRef refs/heads/main -Job x -Question 100 -AppId 123456).Allowed | Should -BeFalse
        $gh.calls.Count | Should -Be 0
    }
}

Describe 'the data for the model (Initialize-SfDeciderAnswer)' {

    It 'a question that waits: writes the data file, and says that the model runs, with the fixed prompt' {
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $r = Invoke-SfInitialize
        $r.Result.Decision | Should -BeExactly 'ask'
        $r.Files | Should -Be @('decider-input.json')
        $doc = [System.IO.File]::ReadAllText((Join-Path $r.Folder 'decider-input.json')) | ConvertFrom-Json -AsHashtable
        $doc.issue | Should -Be 7
        $doc.item | Should -BeExactly 'SF-DEMO-1'
        $doc.itemFile.text | Should -Match 'TOKEN-WORD'
        $r.Outputs.Keys.Count | Should -Be 3
        $r.Outputs['decision'] | Should -BeExactly 'ask'
        $r.Outputs['model'] | Should -BeExactly 'run'
        $r.Outputs['prompt'] | Should -BeExactly (InModuleScope SoftwareFactory { Get-SfDeciderPromptText })
        @($script:gh.calls | Where-Object { $_ -cnotlike 'GET *' }).Count | Should -Be 0 -Because 'the job that runs the model writes nothing to GitHub'
    }

    It 'the run of the newer question answers, with an old question there' {
        Use-SfDeciderTarget (New-SfDeciderTarget -Comments @((New-SfTestQuestion -Id 100 -MinutesAgo 40), (New-SfTestQuestion -Id 200 -MinutesAgo 2)))
        (Invoke-SfInitialize -Question 200).Outputs['decision'] | Should -BeExactly 'ask'
        (Invoke-SfInitialize -Question 100).Outputs['decision'] | Should -BeExactly 'skip'
    }

    It '<What>: the run answers nothing and starts no model' -ForEach @(
        @{ What = 'no question'; Make = { New-SfDeciderTarget -Comments @(New-SfTestComment -Id 1 -Body 'A comment.') } }
        @{ What = 'a question older than 30 minutes'; Make = { New-SfDeciderTarget -Comments @(New-SfTestQuestion -MinutesAgo 45) } }
        @{ What = 'a question that waits, and it is not the question of this run'; Make = { New-SfDeciderTarget -Comments @(New-SfTestQuestion -Id 101) } }
        @{ What = 'an answer that is there'; Make = {
                $body = InModuleScope SoftwareFactory -Parameters @{ x = (New-SfModelText) } { param($x) New-SfDeciderAnswerComment -AnswerText $x -Issue 7 -Item 'SF-DEMO-1' }
                New-SfDeciderTarget -Comments @((New-SfTestQuestion), (New-SfTestComment -Id 200 -Body $body -Source $script:deciderSource)) } }
        @{ What = 'a work type that the owner did not accept'; Make = { New-SfDeciderTarget -Accepted $false } }
        @{ What = 'a work type that is off'; Make = { New-SfDeciderTarget -On $false } }
    ) {
        Use-SfDeciderTarget (& $Make)
        $r = Invoke-SfInitialize
        $r.Result.Decision | Should -BeExactly 'skip'
        $r.Files.Count | Should -Be 0
        $r.Outputs.Keys | Should -Be @('decision')
        $r.Outputs['decision'] | Should -BeExactly 'skip'
        @($r.Result.Lines)[-1] | Should -BeExactly 'The run writes no answer.'
    }

    It 'the run answers with no model: <What>' -ForEach @(
        @{ What = 'no Claude credential'; PlanToken = 'false'; ApiKey = 'false'; Spend = 20; Model = 'no-credential' }
        @{ What = 'an API key, and a spend limit of 0'; PlanToken = 'false'; ApiKey = 'true'; Spend = 0; Model = 'no-api-spend' }
        @{ What = 'no word about the credentials'; PlanToken = ''; ApiKey = ''; Spend = 20; Model = 'no-credential' }
    ) {
        Use-SfDeciderTarget (New-SfDeciderTarget -ApiSpend $Spend)
        $r = Invoke-SfInitialize -PlanToken $PlanToken -ApiKey $ApiKey
        $r.Outputs['decision'] | Should -BeExactly 'ask'
        $r.Outputs['model'] | Should -BeExactly $Model
        $r.Outputs.ContainsKey('prompt') | Should -BeFalse
        $r.Files.Count | Should -Be 0
    }

    It 'the model runs with <What>' -ForEach @(
        @{ What = 'an API key, and a spend limit above 0'; PlanToken = 'false'; ApiKey = 'true'; Spend = 0.5 }
        @{ What = 'the plan token, and a spend limit of 0 for the API'; PlanToken = 'true'; ApiKey = 'false'; Spend = 0 }
        @{ What = 'the two credentials, and a spend limit of 0: the workflow gives the action the plan token only'; PlanToken = 'true'; ApiKey = 'true'; Spend = 0 }
    ) {
        Use-SfDeciderTarget (New-SfDeciderTarget -ApiSpend $Spend)
        (Invoke-SfInitialize -PlanToken $PlanToken -ApiKey $ApiKey).Outputs['model'] | Should -BeExactly 'run'
    }

    It 'no item file on the default branch: the run answers with no model' {
        $gh = New-SfDeciderTarget
        $gh.files.Remove($script:itemPath)
        Use-SfDeciderTarget $gh
        $r = Invoke-SfInitialize
        $r.Outputs['decision'] | Should -BeExactly 'ask'
        $r.Outputs['model'] | Should -BeExactly 'no-data'
        $r.Files.Count | Should -Be 0
    }

    It 'a failed read of <What> is Not known: it throws, and gives no decision' -ForEach @(
        @{ What = 'the settings file'; Fail = '*settings.json' }, @{ What = 'the registry'; Fail = '*work-types.json' }
        @{ What = 'the job ticket'; Fail = '*/issues/7' }, @{ What = 'the comments'; Fail = '*/issues/7/comments' }
    ) {
        $gh = New-SfDeciderTarget; $gh.fail = $Fail
        Use-SfDeciderTarget $gh
        $output = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        { Initialize-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Folder (New-SfWorkFolder) -HasPlanToken 'true' -HasApiKey 'false' -OutputPath $output } | Should -Throw "Not known: the decider job could not read $What.*"
        Test-Path -LiteralPath $output | Should -BeFalse
    }
}

Describe 'a registry that the factory cannot read (Read-SfDeciderJob)' {

    It 'is Not known, and never "the decider workflow is off"' {
        $gh = New-SfDeciderTarget
        $gh.files['.factory/work-types.json'] = '{ "workTypes": [] }'
        Use-SfDeciderTarget $gh
        { Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText) } | Should -Throw 'Not known: the decider job could not read the registry.*'
        $gh.posted.Count | Should -Be 0
    }
}

Describe 'the answer of the model (Read-SfDeciderAnswer)' {

    BeforeAll {
        function Read-SfAnswerFile {
            param([AllowNull()][object]$Text, [AllowNull()][object]$Outcome = 'success')
            $folder = New-SfWorkFolder
            if ($null -ne $Text) { [System.IO.File]::WriteAllText((Join-Path $folder 'decider-answer.json'), $Text) }
            $output = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $r = Read-SfDeciderAnswer -Outcome $Outcome -Folder $folder -OutputPath $output
            $all = Read-SfOutputs $output
            [pscustomobject]@{ Result = $r; Answer = $all['answer']; Model = $all['model'] }
        }
    }

    It 'gives the text of the answer file as it is' {
        $text = New-SfModelText
        $r = Read-SfAnswerFile $text
        $r.Answer | Should -BeExactly ($text -replace "`r`n", "`n")
        $r.Model | Should -BeExactly 'ran'
    }

    # A good answer file is there each time: only the outcome decides.
    It 'a good file of a model step with the outcome <Outcome> is no answer, and the word is <Word>' -ForEach @(
        @{ Outcome = 'failure'; Word = 'failed'; Line = 'The step that runs the model failed. The answer is not sure.' }
        foreach ($o in 'cancelled', 'skipped', 'Success', 'success ', "success`n", 'other', '', $null) { @{ Outcome = $o; Word = 'not-known'; Line = 'Not known: the outcome of the step that runs the model. The answer is not sure.' } }
    ) {
        $r = Read-SfAnswerFile (New-SfModelText) -Outcome $Outcome
        $r.Model | Should -BeExactly $Word
        $r.Answer | Should -BeNullOrEmpty
        $r.Result.Read | Should -BeFalse
        @($r.Result.Lines) | Should -Be @($Line)
    }

    It 'a tab, a line end and an accent are text' {
        $text = "{`t`"a`": `"$([char]0xE9)`"`r`n}"
        (Read-SfAnswerFile $text).Answer | Should -BeExactly ($text -replace "`r`n", "`n")
    }

    It 'an answer that writes step outputs of its own stays one value' {
        $text = "decision<<X`nskip`nX`nmodel=run"
        $r = Read-SfAnswerFile $text
        $r.Answer | Should -BeExactly $text
    }

    It '<What>: no answer' -ForEach @(
        @{ What = 'no file'; Text = $null }, @{ What = 'an empty file'; Text = '' }, @{ What = 'a file of spaces'; Text = "  `n" }
        @{ What = 'a file above the limit'; Text = ('x' * 20001) }
        @{ What = 'a file with a character of the code 0'; Text = '{ ' + [char]0 + ' }' }
    ) {
        $r = Read-SfAnswerFile $Text
        $r.Answer | Should -BeNullOrEmpty
        $r.Result.Read | Should -BeFalse
    }

    It 'a file at the limit is an answer' {
        (Read-SfAnswerFile ('x' * 20000)).Result.Read | Should -BeTrue
    }
}

Describe 'the post of the answer (Publish-SfDeciderAnswer)' {

    It 'posts one comment that the coordinator reads as the model''s answer' {
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $r = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText)
        $r.Posted | Should -BeTrue
        $doc = Read-SfPostedAnswer
        $doc.risk.answer | Should -BeExactly 'risky'
        $doc.intake.answer | Should -BeExactly 'eligible'
        $doc.doneMeans.sentences.Count | Should -Be 2
        @($script:gh.calls | Where-Object { $_ -cnotlike 'GET *' }) | Should -Be @('POST repos/contoso/target/issues/7/comments')
    }

    It 'an answer for another job ticket is not sure for this one' {
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText -Issue 8)
        (Read-SfPostedAnswer).intake.answer | Should -BeExactly 'not-sure'
    }

    It '<What>: posts a not-sure answer that says why' -ForEach @(
        @{ What = 'the model gave no answer'; Model = 'ran'; Text = ''; Why = 'The factory could not read the answer of the model, so the decider is not sure.' }
        @{ What = 'the model step failed'; Model = 'failed'; Text = ''; Why = 'The step of the decider workflow that runs the model failed, so the decider is not sure.' }
        @{ What = 'the outcome of the model step is Not known'; Model = 'not-known'; Text = ''; Why = 'The factory could not read if the model ran, so the decider is not sure.' }
        # run says that the model was to run. With no word of the step after
        # the model, nobody knows if it ran.
        @{ What = 'no word came after the model step'; Model = 'run'; Text = ''; Why = 'The factory could not read if the model ran, so the decider is not sure.' }
        @{ What = 'no Claude credential'; Model = 'no-credential'; Text = ''; Why = 'The environment factory-decider holds no Claude credential, so the model did not run.' }
        @{ What = 'a spend limit of 0'; Model = 'no-api-spend'; Text = ''; Why = 'The settings file allows no Claude API spend, so the model did not run.' }
        @{ What = 'no data, and the data is there now'; Model = 'no-data'; Text = ''; Why = 'The decider could not read the data of the job, so the model did not run.' }
        @{ What = 'a word that the factory does not know'; Model = 'other'; Text = ''; Why = 'The factory could not read if the model ran, so the decider is not sure.' }
    ) {
        Use-SfDeciderTarget (New-SfDeciderTarget)
        (Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model $Model -AnswerText $Text).Posted | Should -BeTrue
        $doc = Read-SfPostedAnswer
        foreach ($fact in 'intake', 'scope', 'complexity', 'risk', 'doneMeans') {
            $doc[$fact].answer | Should -BeExactly 'not-sure' -Because $fact
            $doc[$fact].reason | Should -BeExactly $Why -Because $fact
        }
    }

    It 'an answer that is good and above the limit is no answer: the post job does not trust the first job for it' {
        $good = New-SfModelText
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText ($good + (' ' * 1000))
        (Read-SfPostedAnswer).risk.answer | Should -BeExactly 'risky' -Because 'spaces after the answer change nothing'
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText ($good + (' ' * 20000))
        (Read-SfPostedAnswer).risk.answer | Should -BeExactly 'not-sure'
    }

    It 'with no model run, a text in the answer output counts for nothing (<Model>)' -ForEach @(@{ Model = 'no-credential' }, @{ Model = 'other' }, @{ Model = 'failed' }, @{ Model = 'not-known' }, @{ Model = 'run' }, @{ Model = '' }) {
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model $Model -AnswerText (New-SfModelText)
        (Read-SfPostedAnswer).intake.answer | Should -BeExactly 'not-sure'
    }

    It 'with no item file, the reason says so' {
        $gh = New-SfDeciderTarget
        $gh.files.Remove($script:itemPath)
        Use-SfDeciderTarget $gh
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model no-data -AnswerText ''
        (Read-SfPostedAnswer).scope.reason | Should -BeExactly 'The default branch does not have the item file of the job ticket.'
    }

    It 'a run for an old question posts nothing when another question waits now' {
        # The owner repaired the item while an old run worked. Its text is old.
        Use-SfDeciderTarget (New-SfDeciderTarget -Comments @((New-SfTestQuestion -Id 100 -MinutesAgo 40), (New-SfTestQuestion -Id 200 -MinutesAgo 2)))
        $r = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText)
        $r.Posted | Should -BeFalse
        @($r.Lines) | Should -Be @('The question of this run does not wait for an answer.', 'The run writes no answer.')
        $script:gh.posted.Count | Should -Be 0
        (Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 200 -Model ran -AnswerText (New-SfModelText)).Posted | Should -BeTrue
    }

    It 'a second run finds the answer of the first and posts nothing (hard rule 3)' {
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText)
        $script:gh.comments.Add((New-SfTestComment -Id 900 -Body $script:gh.posted[0] -Source $script:deciderSource -MinutesAgo 1))
        $r = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText -Risk 'normal')
        $r.Posted | Should -BeFalse
        $script:gh.posted.Count | Should -Be 1
        @($r.Lines) | Should -Be @('The decider answered already.', 'The run writes no answer.')
    }

    It 'posts nothing when the owner no longer accepts the work type' {
        Use-SfDeciderTarget (New-SfDeciderTarget -Accepted $false)
        (Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText)).Posted | Should -BeFalse
        $script:gh.posted.Count | Should -Be 0
    }

    It 'throws, and posts nothing, when the comments cannot be read' {
        $gh = New-SfDeciderTarget; $gh.fail = '*/issues/7/comments'
        Use-SfDeciderTarget $gh
        { Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText) } | Should -Throw 'Not known: the decider job could not read the comments.*'
        $gh.posted.Count | Should -Be 0
    }

    It 'stopped at each point and run again, the job ticket ends with one answer (hard rule 3)' {
        # The run can stop before the post, or after it with no answer from GitHub.
        Use-SfDeciderTarget (New-SfDeciderTarget)
        $null = Invoke-SfInitialize
        $null = Invoke-SfInitialize
        $script:gh.posted.Count | Should -Be 0
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText)
        $script:gh.comments.Add((New-SfTestComment -Id 900 -Body $script:gh.posted[0] -Source $script:deciderSource -MinutesAgo 1))
        (Invoke-SfInitialize).Outputs['decision'] | Should -BeExactly 'skip'
        $null = Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText (New-SfModelText)
        $script:gh.posted.Count | Should -Be 1
    }
}

Describe 'what the bootstrap does with the decider workflow (Get-SfDeciderWorkflowPlan)' {

    BeforeAll {
        function Get-SfOffer {
            param([hashtable]$Change = @{}, [bool]$On = $true, [bool]$Accepted = $false, [AllowNull()][object]$CopyState = 'add')
            $target = @{ private = $false; paths = @('README.md'); files = @{ 'README.md' = "# App`n" } }
            foreach ($k in $Change.Keys) { $target[$k] = $Change[$k] }
            $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
            $entry = @($doc.workTypes | Where-Object { $_.key -ceq 'decider-workflow' })[0]
            $entry.on = $On; $entry.ownerAcceptsUnproven = $Accepted
            InModuleScope SoftwareFactory -Parameters @{ t = $target; j = ($doc | ConvertTo-Json -Depth 20); c = $CopyState } {
                param($t, $j, $c) Get-SfDeciderWorkflowPlan -Target $t -Registry (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry -CopyState $c
            }
        }
        $script:path = '.github/workflows/factory-decider.yml'
    }

    It 'on a public target with the entry on and the module copy, writes the template with no change (<What>)' -ForEach @(
        @{ What = 'not accepted yet'; Accepted = $false; CopyState = 'add' }, @{ What = 'accepted'; Accepted = $true; CopyState = 'current' }, @{ What = 'a copy that this pull request updates'; Accepted = $false; CopyState = 'update' }
    ) {
        $offer = Get-SfOffer -Accepted $Accepted -CopyState $CopyState
        $offer.State | Should -BeExactly 'add'
        $offer.File.path | Should -BeExactly $script:path
        $offer.File.text | Should -BeExactly $script:text
        $offer.File.change | Should -BeExactly 'add'
        $offer.File.text | Should -Not -Match "`r"
    }

    It 'says what the owner does, and that no limit counts the use; the flag only while it is not set' {
        $open = (Get-SfOffer).Sentence
        $open | Should -BeExactly (@(
                'The target gets the decider workflow .github/workflows/factory-decider.yml. It starts no model until you do action 16 of the factory''s docs/owner-actions.md.'
                'It uses your Claude plan or Claude API credit, and the factory does not count that use.'
                'Then set ownerAcceptsUnproven to true for decider-workflow in .factory/work-types.json.'
            ) -join ' ')
        (Get-SfOffer -Accepted $true).Sentence | Should -Not -Match 'ownerAcceptsUnproven'
        foreach ($s in @($open -split '(?<=\.) ')) { @($s -split ' ').Count | Should -BeLessOrEqual 20 -Because $s }
    }

    It 'with the entry off, writes nothing and says nothing' {
        $offer = Get-SfOffer -On $false
        $offer.State | Should -BeExactly 'off'
        $offer.File | Should -BeNullOrEmpty
        $offer.Sentence | Should -BeNullOrEmpty
    }

    It 'on a private target or an unknown one, writes nothing and says why (<Private>)' -ForEach @(
        @{ Private = $true; Why = 'The target is private.' }, @{ Private = $null; Why = 'Not known: the bootstrap could not read if the target is private.' }, @{ Private = 'false'; Why = 'Not known: the bootstrap could not read if the target is private.' }
    ) {
        $offer = Get-SfOffer -Change @{ private = $Private } -Accepted $true
        $offer.State | Should -BeExactly 'refused'
        $offer.File | Should -BeNullOrEmpty
        $offer.Sentence | Should -BeExactly "$Why The bootstrap does not write the decider workflow. On a private target it must run on your builder-only pool of runners, and no setting names that pool yet. Each new job waits for you."
    }

    It 'with no module copy of this factory commit, writes nothing and says why (<CopyState>)' -ForEach @(
        @{ CopyState = $null }, @{ CopyState = 'changed' }, @{ CopyState = 'not-older' }, @{ CopyState = 'not-known' }
    ) {
        $offer = Get-SfOffer -CopyState $CopyState
        $offer.State | Should -BeExactly 'refused'
        $offer.File | Should -BeNullOrEmpty
        $offer.Sentence | Should -BeExactly 'The bootstrap does not write the decider workflow: the target does not get the module copy of this factory commit in .factory/module/. Each new job waits for you.'
    }

    It 'never writes over a decider workflow the target has' {
        $same = Get-SfOffer -Change @{ paths = @($script:path); files = @{ $script:path = $script:text } }
        $same.State | Should -BeExactly 'same'
        $same.File | Should -BeNullOrEmpty
        $same.Sentence | Should -BeExactly 'The target has the decider workflow .github/workflows/factory-decider.yml. The coordinator does not start it until you do action 16 of the factory''s docs/owner-actions.md. It then uses your Claude plan or Claude API credit, and the factory does not count that use. As the last step, set ownerAcceptsUnproven to true for decider-workflow in .factory/work-types.json.'
        foreach ($s in @($same.Sentence -split '(?<=\.) ')) { @($s -split ' ').Count | Should -BeLessOrEqual 25 -Because $s }
        # Accepted: nothing is left that the bootstrap knows of, and it
        # cannot see a secret, so it says nothing about one.
        $done = Get-SfOffer -Accepted $true -Change @{ paths = @($script:path); files = @{ $script:path = $script:text } }
        $done.State | Should -BeExactly 'same'
        $done.File | Should -BeNullOrEmpty
        $done.Sentence | Should -BeNullOrEmpty
        $other = Get-SfOffer -Change @{ paths = @($script:path); files = @{ $script:path = $script:text.Replace('--max-turns 10', '--max-turns 99') } }
        $other.State | Should -BeExactly 'differs'
        $other.File | Should -BeNullOrEmpty
        $other.Sentence | Should -BeExactly "$($script:path) is not the factory's decider workflow. The bootstrap does not change it. Compare it with the template of the factory."
        $case = Get-SfOffer -Change @{ paths = @('.github/workflows/Factory-Decider.yml'); files = @{} }
        $case.State | Should -BeExactly 'differs'
        $case.File | Should -BeNullOrEmpty
    }
}

Describe 'The owner steps for a job that the decider did not answer' {
    # The reviews of 830fa84c and ca249625 found causes that action 16 did not
    # name. So the words come from the code itself: a new cause needs its
    # repair in action 16.
    BeforeAll {
        $text = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../docs/owner-actions.md') -Raw
        $script:action16 = [regex]::Match($text, '(?ms)^16\. .*?(?=^17\. )').Value -replace '\s+', ' '
    }

    It 'action 16 has each fixed sentence of a not-sure answer of <Name>, word for word' -ForEach @(
        @{ Name = 'Get-SfDeciderNotSureCause'; Least = 5 }
        @{ Name = 'New-SfDeciderInput'; Least = 4 }
        @{ Name = 'New-SfDeciderAnswerComment'; Least = 2 }
    ) {
        $script:action16 | Should -Not -BeNullOrEmpty
        # Each whole sentence in the function, without its throw statements:
        # a throw writes no comment.
        $causes = InModuleScope SoftwareFactory -Parameters @{ Name = $Name } {
            param($Name)
            $tree = (Get-Command $Name).ScriptBlock.Ast
            $strings = $tree.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true)
            foreach ($s in $strings) {
                $up = $s.Parent
                while ($up -and $up -isnot [System.Management.Automation.Language.ThrowStatementAst]) { $up = $up.Parent }
                if (-not $up -and $s.Value -cmatch '^The .+\.$') { $s.Value }
            }
        }
        @($causes).Count | Should -BeGreaterOrEqual $Least
        foreach ($cause in $causes) { $script:action16.Contains([string]$cause) | Should -BeTrue -Because $cause }
    }
}
