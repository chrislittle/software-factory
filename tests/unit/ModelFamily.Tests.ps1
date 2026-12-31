#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-GAMING-REVIEW-1 (design section 7, The model family of a work type):
# the model family of a work type comes from the model field of its registry
# entry, and only when that field names models of one maker and nothing that
# is still to be measured. Review round 1 changed the rule: the product field
# said "GitHub Copilot", which is a product, never a family, and the model
# field of copilot-code-review named Claude and GPT models together (since
# SF-MODELS-5-6-1 it says that GitHub chooses the models). The
# coordinator gives the step table the families of the job's builder and of
# the reviewer it starts; the status comment says the fact at Review and at
# CI. Nothing here moves a job.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:catalogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))
    $script:sameFamily = 'The builder and the reviewer are of one model family: Claude.'
    $script:notKnown = 'Not known: whether the builder and the reviewer are of one model family.'

    function Get-SfFamily {
        param($Entry)
        InModuleScope SoftwareFactory -Parameters @{ e = $Entry } { param($e) Get-SfWorkTypeModelFamily -Entry $e }
    }
    function Get-SfFamilySentence {
        param($Families)
        InModuleScope SoftwareFactory -Parameters @{ f = $Families } { param($f) Get-SfModelFamilySentence -Families $f }
    }
    function Get-SfRegistryEntry {
        param([string]$Key)
        @(($script:registryText | ConvertFrom-Json -AsHashtable).workTypes | Where-Object { $_.key -ceq $Key })[0]
    }
    function ConvertTo-SfTestJob {
        <# The coordinator's job reader on a job at Review, with the registry given or not. #>
        param([string]$WorkType = 'claude-code-pc-builder', [switch]$NoRegistryKey, [switch]$RegistryNotRead, [long]$Number = 7, [string]$ReviewerFirst, [hashtable]$ModelOf = @{})
        InModuleScope SoftwareFactory -Parameters @{ t = $script:registryText; w = $WorkType; nk = [bool]$NoRegistryKey; nr = [bool]$RegistryNotRead; n = $Number; rf = $ReviewerFirst; mo = $ModelOf; st = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) } {
            param($t, $w, $nk, $nr, $n, $rf, $mo, $st)
            if ($mo.Count -gt 0) {
                # SF-MODEL-FAMILY-GEMINI-1: the model field of the named entries.
                $doc = $t | ConvertFrom-Json -AsHashtable
                foreach ($e in $doc.workTypes) { if ($mo.ContainsKey($e.key)) { $e.model = $mo[$e.key] } }
                $t = $doc | ConvertTo-Json -Depth 20
            }
            if ($rf) {
                # Only the named reviewer is usable: the others are off.
                $doc = $t | ConvertFrom-Json -AsHashtable
                foreach ($e in $doc.workTypes) {
                    if (@($e.roles) -notcontains 'reviewer') { continue }
                    if ($e.key -ceq $rf) { $e.on = $true; $e.proof = 'proven' } else { $e.on = $false }
                }
                $t = $doc | ConvertTo-Json -Depth 20
            }
            $src = @([ordered]@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' })
            $rd = @{ number = $n; sources = $src; trustedSources = $src; owners = @('contoso-owner'); mergeCall = 'allowed'
                issue = @{ title = 'SF-DEMO-1: x'; labels = @(@{ name = 'factory:review' }, @{ name = "worker:$w" }, @{ name = 'round:1' }) }
                comments = @(); branchHead = ('b' * 40); branchError = $false; running = $null; runningError = $false; paused = $false; pauseError = $false
                pulls = @(); pullsError = $false; ciResultRuns = @{ workflowRuns = @(); runJobs = @{} }; ciError = $false
                # SF-ROUTE-RISK-LABEL-1: main's settings and a branch on no
                # risky path, so the step at Review starts the reviewer.
                settings = (Read-SfTargetSettings -Json $st); riskCompare = @{ files = @(@{ filename = 'docs/readme.md' }) }; riskError = $false
            }
            if (-not $nk) { $rd['registry'] = $(if ($nr) { $null } else { (ConvertFrom-SfWorkTypeRegistry -Json $t).Registry }) }
            $built = ConvertTo-SfCoordinatorJob -Read $rd
            # SF-WORKTYPE-SCRIPTS-GATE-1: the coordinator's scripts check
            # found the reviewer's scripts, so the step at Review starts it.
            $built.Job['workerScripts'] = [ordered]@{ reviewer = [ordered]@{ result = 'present'; reason = $null }; 'security-reviewer' = [ordered]@{ result = 'present'; reason = $null } }
            $built
        }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the model family of a work type, from its model field' {

    It 'gives <Want> for the model "<Model>"' -ForEach @(
        @{ Model = 'Claude Opus 5.5'; Want = 'Claude' }
        @{ Model = 'Claude Opus 5.5, Claude Sonnet 5.5'; Want = 'Claude' }
        @{ Model = 'Claude Opus 5.5 and Claude Sonnet 5.5'; Want = 'Claude' }
        @{ Model = 'Claude Opus 5.6'; Want = 'Claude' }
        @{ Model = 'Claude Sonnet 5.6'; Want = 'Claude' }
        @{ Model = 'Claude Opus 5.6, Claude Sonnet 5.6'; Want = 'Claude' }
        @{ Model = 'Claude Opus 5.6 and Claude Opus 5.5'; Want = 'Claude' }
        @{ Model = 'GPT-6.1 Sol'; Want = 'GPT' }
        @{ Model = 'GPT-6 Astra, GPT-6.1 Sol'; Want = 'GPT' }
        @{ Model = '  Claude Opus 5.5  '; Want = 'Claude' }
    ) {
        Get-SfFamily @{ key = 'x'; product = 'GitHub Copilot CLI'; model = $Model } | Should -BeExactly $Want
    }

    It 'gives Not known for the model "<Model>": <Why>' -ForEach @(
        @{ Model = 'Several models together (Claude Opus 5.5, Claude Sonnet 5.5, GPT-6 Astra, GPT-6.1 Sol)'; Why = 'models of two makers' }
        @{ Model = 'Claude Opus 5.5, GPT-6.1 Sol'; Why = 'models of two makers, as a plain list' }
        @{ Model = 'Claude Opus 5.6, GPT-6.1 Sol'; Why = 'a 5.6 model and a model of another maker' }
        @{ Model = 'GitHub chooses the models'; Why = 'the words of Copilot code review, which name no model' }
        @{ Model = 'The model chosen in Copilot CLI (to be measured)'; Why = 'still to be measured' }
        @{ Model = 'The model set in GitHub Copilot CLI, or fixed by an organization setting'; Why = 'words that name no model' }
        @{ Model = 'Claude Opus 5.5 (to be measured)'; Why = 'a Claude model that is still to be measured' }
        @{ Model = 'Claude Opus 5.5 or another model'; Why = 'words that are not a model name' }
        @{ Model = 'No model: the step table and the guard are plain code'; Why = 'no model' }
        @{ Model = 'claude opus 5.5'; Why = 'a name not as its maker writes it' }
        @{ Model = 'Claude'; Why = 'a maker with no model' }
        @{ Model = ''; Why = 'no words' }
        @{ Model = 'Claude Opus 5.5,'; Why = 'an empty part' }
    ) {
        Get-SfFamily @{ key = 'x'; product = "Claude Code, with the target's builder agent"; model = $Model } | Should -BeNullOrEmpty
    }

    # SF-MODEL-FAMILY-GEMINI-1: the third family. The display names are the
    # forms Google writes on its Models page (aistudio.google.com/docs/models)
    # and GitHub on "Supported AI models in GitHub Copilot", both read
    # 2026-12-16. The ids are the forms the tools take: GitHub's agent tasks
    # REST page (claude-opus-4.6, gpt-5.4, gpt-5.3-codex, read 2026-12-16),
    # Google's Models page (gemini-4-carbon, gemini-3.1-pro-preview), and the
    # run of issue 128 (gemini-4-carbon, gpt-6.1-sol).
    It 'gives <Want> for the model "<Model>"' -ForEach @(
        @{ Model = 'Gemini 4 Carbon'; Want = 'Gemini' }
        @{ Model = 'Gemini 3.1 Pro'; Want = 'Gemini' }
        @{ Model = 'Gemini 2.5 Flash-Lite'; Want = 'Gemini' }
        @{ Model = 'Gemini 3.8 Live Extended Thinking'; Want = 'Gemini' }
        @{ Model = 'Gemini 4 Carbon, Gemini 4 Neon and Gemini 4 Hydrogen'; Want = 'Gemini' }
        @{ Model = 'gemini-4-carbon'; Want = 'Gemini' }
        @{ Model = 'gemini-3.1-pro-preview'; Want = 'Gemini' }
        @{ Model = 'gemini-2.5-flash-lite'; Want = 'Gemini' }
        @{ Model = 'gemini-4-carbon, Gemini 4 Neon'; Want = 'Gemini' }
        @{ Model = 'claude-opus-4.6'; Want = 'Claude' }
        @{ Model = 'claude-sonnet-4.5'; Want = 'Claude' }
        @{ Model = 'claude-opus-4.6 and Claude Opus 5.5'; Want = 'Claude' }
        @{ Model = 'gpt-5.4'; Want = 'GPT' }
        @{ Model = 'gpt-5.3-codex'; Want = 'GPT' }
        @{ Model = 'gpt-6.1-sol'; Want = 'GPT' }
        @{ Model = 'gpt-6.1-sol, GPT-6.1 Sol'; Want = 'GPT' }
    ) {
        Get-SfFamily @{ key = 'x'; product = 'Copilot cloud agent'; model = $Model } | Should -BeExactly $Want
    }

    # SF-MODEL-NEWEST-1 (design section 7, The newest Claude model): the two
    # forms of the owner's choice for a Claude cloud work type.
    It 'gives Claude for the choice "<Model>"' -ForEach @(
        @{ Model = 'Newest Claude Opus' }
        @{ Model = 'Newest Claude Sonnet' }
        @{ Model = 'Newest Claude Haiku' }
        @{ Model = 'Newest Claude Fable' }
        @{ Model = 'claude-opus-5-6' }
        @{ Model = 'claude-opus-5' }
        @{ Model = 'claude-haiku-4-5-20251001' }
        @{ Model = 'Newest Claude Opus, claude-sonnet-5-6' }
    ) {
        Get-SfFamily @{ key = 'x'; product = 'A Claude Code cloud scheduled task'; model = $Model } | Should -BeExactly 'Claude'
    }

    It 'gives Not known for the near-miss of the choice "<Model>": <Why>' -ForEach @(
        @{ Model = 'newest Claude Opus'; Why = 'the first word in the wrong case' }
        @{ Model = 'Newest Claude opus'; Why = 'the family in the wrong case' }
        @{ Model = 'Newest Claude'; Why = 'no family' }
        @{ Model = 'Newest Opus'; Why = 'no maker' }
        @{ Model = 'Newest Claude Opus 5.6'; Why = 'a family and a version' }
        @{ Model = 'Newest Claude Opus or Sonnet'; Why = 'words after the family' }
        @{ Model = 'Newest Claude Gpt'; Why = 'a second maker as the family' }
        @{ Model = 'Newest Claude Or'; Why = 'a joining word as the family' }
        @{ Model = 'Newest GPT Sol'; Why = 'another maker' }
        @{ Model = 'Newest Claude Opus (to be measured)'; Why = 'still to be measured' }
        @{ Model = 'opus'; Why = 'the word of the task, with no maker' }
    ) {
        Get-SfFamily @{ key = 'x'; product = 'A Claude Code cloud scheduled task'; model = $Model } | Should -BeNullOrEmpty
    }

    It 'gives Not known for the near-miss "<Model>": <Why>' -ForEach @(
        @{ Model = 'Gemini'; Why = 'a maker with no model' }
        @{ Model = 'Gemini 4'; Why = 'a version with no model name' }
        @{ Model = 'gemini 4 carbon'; Why = 'a display name in the wrong case' }
        @{ Model = 'GEMINI 4 Carbon'; Why = 'a maker in the wrong case' }
        @{ Model = 'Gemini 4 carbon'; Why = 'a model name in the wrong case' }
        @{ Model = 'Gemini-4 Carbon'; Why = 'a dash where the maker writes a space' }
        @{ Model = 'Gemini Carbon'; Why = 'a display name with no version' }
        @{ Model = 'Gemini 4 Carbon (to be measured)'; Why = 'still to be measured' }
        @{ Model = 'Gemini 4 Carbon or another model'; Why = 'words that are not a model name' }
        @{ Model = 'Gemini 4 Carbon, Claude Opus 5.5'; Why = 'Gemini and Claude' }
        @{ Model = 'Gemini 4 Carbon and GPT-6.1 Sol'; Why = 'Gemini and GPT' }
        @{ Model = 'gemini-4-carbon, gpt-6.1-sol'; Why = 'a Gemini id and a GPT id' }
        @{ Model = 'gemini-4-carbon and claude-opus-4.6'; Why = 'a Gemini id and a Claude id' }
        @{ Model = 'claude-opus-4.6, GPT-6.1 Sol'; Why = 'a Claude id and a GPT name' }
        @{ Model = 'gemini'; Why = 'an id prefix with no version' }
        @{ Model = 'claude'; Why = 'an id prefix with no version' }
        @{ Model = 'gpt'; Why = 'an id prefix with no version' }
        @{ Model = 'gpt5'; Why = 'an id with no dash' }
        @{ Model = 'gpt5.4'; Why = 'an id with no dash before the version' }
        @{ Model = 'gemini-carbon'; Why = 'an id with no version' }
        @{ Model = 'claude-opus'; Why = 'an id with no version' }
        @{ Model = 'gemini-'; Why = 'an id that ends in a dash' }
        @{ Model = 'gemini--4-carbon'; Why = 'an id with an empty part' }
        @{ Model = 'gemini-4.'; Why = 'a version that ends in a dot' }
        @{ Model = 'Gemini-4-carbon'; Why = 'an id in the wrong case' }
        @{ Model = 'gemini-4-Carbon'; Why = 'an id with a capital letter' }
        @{ Model = 'GPT-5.4-mini'; Why = 'an id prefix in upper case' }
        @{ Model = 'google-gemini-4-carbon'; Why = 'another word before the maker' }
        @{ Model = 'openai/gpt-5.4'; Why = 'a path before the maker' }
        @{ Model = 'gemini-4-carbon (to be measured)'; Why = 'an id that is still to be measured' }
        # Review of SF-MODEL-FAMILY-GEMINI-1: each pins one side rule that
        # keeps one name or id from naming two makers.
        @{ Model = 'gemini-2.5-pro-gpt-5'; Why = 'a digit after the version (two ids joined)' }
        # SF-MODEL-NEWEST-1: only Claude writes a version with dashes. Anthropic's
        # page of the model ids gives the form (read 2026-12-31).
        @{ Model = 'gpt-5-4'; Why = 'a GPT version with a dash' }
        @{ Model = 'gemini-3-1-pro'; Why = 'a Gemini version with a dash' }
        @{ Model = 'claude-opus-5-6-1'; Why = 'a third version part that is no date' }
        @{ Model = 'claude-gpt-5-6'; Why = 'a second maker in a Claude id' }
        @{ Model = 'claude-or-5-6'; Why = 'a joining word in a Claude id' }
        @{ Model = 'Claude-opus-5-6'; Why = 'a Claude id in the wrong case' }
        @{ Model = 'claude-opus-5-6[1m]'; Why = 'a Claude id with a suffix' }
        @{ Model = 'claude-opus-5-6-gpt-6'; Why = 'two ids joined' }
        @{ Model = 'gemini-2.5-pro-or-claude'; Why = 'a joining word and a maker after the version' }
        @{ Model = 'gemini-2.5-pro-claude'; Why = 'a maker after the version' }
        @{ Model = 'gpt-claude-5'; Why = 'a maker before the version' }
        @{ Model = 'gemini-and-4'; Why = 'a joining word before the version' }
        @{ Model = 'Gemini 4 Carbon Or Claude'; Why = 'a joining word and a maker in a Gemini name' }
        @{ Model = 'Gemini 4 Claude'; Why = 'a maker as a Gemini model name' }
    ) {
        Get-SfFamily @{ key = 'x'; product = 'Copilot cloud agent'; model = $Model } | Should -BeNullOrEmpty
    }

    It 'never takes the family from the product: "<Product>" with no model is Not known' -ForEach @(
        @{ Product = "Claude Code, with the target's builder agent" }
        @{ Product = 'GitHub Copilot CLI' }
    ) {
        Get-SfFamily @{ key = 'x'; product = $Product } | Should -BeNullOrEmpty
    }

    It 'gives Not known for <What>' -ForEach @(
        @{ What = 'no entry'; Entry = $null }
        @{ What = 'an entry with no model'; Entry = @{ key = 'x' } }
        @{ What = 'a model that is not a text'; Entry = @{ key = 'x'; model = 1 } }
        @{ What = 'an entry that is not a document'; Entry = 'Claude Opus 5.5' }
    ) {
        Get-SfFamily $Entry | Should -BeNullOrEmpty
    }

    It 'gives each builder and reviewer of the catalogue its family by its model' {
        # The catalogue is what the bootstrap writes. Each entry a job can
        # have as its builder or reviewer is held to its family here.
        # GitHub Copilot is a product: its entries are Not known, or GPT
        # where the model field names GPT models only.
        $want = [ordered]@{
            'claude-code-pc-builder' = 'Claude'
            'copilot-cli-pc-builder' = $null
            'copilot-coding-agent'   = 'GPT'
            'claude-cloud-builder'   = 'Claude'
            'claude-reviewer'        = 'Claude'
            'claude-cloud-reviewer'  = 'Claude'
            'copilot-code-review'    = $null
            'copilot-cli-reviewer'   = $null
        }
        $entries = @(($script:catalogText | ConvertFrom-Json -AsHashtable).workTypes | Where-Object { @($_.roles) -contains 'builder' -or @($_.roles) -contains 'reviewer' })
        ((@($entries | ForEach-Object { $_.key }) | Sort-Object) -join ',') | Should -Be ((@($want.Keys) | Sort-Object) -join ',')
        foreach ($e in $entries) { Get-SfFamily $e | Should -Be $want[$e.key] -Because $e.key }
    }
}

Describe 'the documents name the models of SF-MODELS-5-6-1 and SF-MODEL-NEWEST-1' {

    BeforeAll {
        $script:designText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md'))
        function Get-SfDocumentEntry {
            param([string]$File)
            $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $File)) | ConvertFrom-Json -AsHashtable
            if ($doc.ContainsKey('repositories')) { @($doc.repositories | ForEach-Object { $_.registry.document.workTypes }) }
            else { @($doc.workTypes) }
        }
    }

    # SF-MODEL-NEWEST-1: a work type that a Claude cloud scheduled task runs
    # asks for the newest Claude Opus. Every other Claude work type names a
    # version: the decider workflow (SF-DECIDER-ACTION-VERSION-1), and the PC,
    # the Claude API and Claude Security (SF-MODEL-CHOICE-1).
    It '<File> asks for the newest Claude Opus for each work type of a Claude cloud scheduled task, names a version for the others, and says that GitHub chooses the models of Copilot code review' -ForEach @(
        @{ File = 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'; Cloud = 'Newest Claude Opus' }
        @{ File = 'schemas/samples/work-types.json'; Cloud = 'Newest Claude Opus' }
        @{ File = 'schemas/samples/work-types.copilot-only.json'; Cloud = 'Newest Claude Opus' }
        @{ File = 'src/app/demo/demo-snapshot.json'; Cloud = 'Claude Opus 5.6' }
    ) {
        $taskKeys = 'claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer', 'routines-coordinator', 'routine-decider'
        $entries = @(Get-SfDocumentEntry $File)
        $claude = @($entries | Where-Object { $_.model -cmatch 'Claude|claude' })
        $tasks = @($claude | Where-Object { $_.key -cin $taskKeys })
        $others = @($claude | Where-Object { $_.key -cnotin $taskKeys })
        $tasks.Count | Should -BeGreaterThan 0
        $others.Count | Should -BeGreaterThan 0
        foreach ($e in $tasks) {
            $e.runsOn | Should -BeExactly 'anthropic-cloud' -Because $e.key
            $e.model | Should -BeExactly $Cloud -Because $e.key
            Get-SfFamily $e | Should -BeExactly 'Claude' -Because $e.key
        }
        foreach ($e in $others) { $e.model | Should -BeExactly 'Claude Opus 5.6' -Because $e.key }
        $copilot = @($entries | Where-Object { $_.key -ceq 'copilot-code-review' })
        $copilot.Count | Should -BeGreaterThan 0
        foreach ($e in $copilot) {
            $e.model | Should -BeExactly 'GitHub chooses the models'
            Get-SfFamily $e | Should -BeNullOrEmpty
        }
    }

    It 'the catalogue has no other Claude work type that a cloud scheduled task runs' {
        $doc = $script:catalogText | ConvertFrom-Json -AsHashtable
        $keys = @($doc.workTypes | Where-Object { $_.runsOn -ceq 'anthropic-cloud' -and $_.model -cmatch '^Newest ' } | ForEach-Object { $_.key } | Sort-Object)
        $keys -join ',' | Should -BeExactly 'claude-cloud-builder,claude-cloud-reviewer,claude-cloud-security-reviewer,routine-decider,routines-coordinator'
        # The one Claude entry in Anthropic's cloud that is no scheduled task.
        @($doc.workTypes | Where-Object { $_.runsOn -ceq 'anthropic-cloud' -and $_.key -cnotin $keys } | ForEach-Object { $_.key }) | Should -Be @('claude-api-decider')
    }

    It 'the table of design section 7 names the same models as the catalogue' {
        $rowOf = {
            param([string]$start)
            $found = @($script:designText -split "`n" | Where-Object { $_.StartsWith("| $start", [System.StringComparison]::Ordinal) -and ($_ -split '\|').Count -eq 7 })
            $found.Count | Should -Be 1 -Because $start
            ($found[0] -split '\|')[3].Trim()
        }
        & $rowOf 'Claude Code GitHub Action builder' | Should -BeExactly 'Claude Opus 5.6 (to be set in the workflow)'
        & $rowOf 'Claude Code builder on the PC' | Should -BeExactly 'Claude Opus 5.6'
        & $rowOf 'Claude cloud builder' | Should -BeExactly 'Newest Claude Opus'
        & $rowOf 'Independent reviewer (to be proven)' | Should -BeExactly 'Newest Claude Opus'
        & $rowOf 'Security reviewer (to be proven)' | Should -BeExactly 'Newest Claude Opus'
        & $rowOf 'Copilot code review at Max' | Should -BeExactly 'GitHub chooses the models, about $10 for each review'
    }

    It 'the setup text of the cloud tasks gives the word of each family, and no fixed version as the default' {
        $setup = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/routines/README.md'))
        $section = [regex]::Match($setup, '(?ms)^## The model of each task\r?\n(?<text>.*?)(?=^## )').Groups['text'].Value
        $section | Should -Not -BeNullOrEmpty
        foreach ($family in 'Opus', 'Sonnet', 'Haiku', 'Fable') {
            $section | Should -Match "\| Newest Claude $family \| ``$($family.ToLowerInvariant())`` \|" -Because $family
        }
        $section | Should -Match '\| `claude-opus-5-6` \| `claude-opus-5-6` \|'
        # Each task of the file sends the reader to this section.
        [regex]::Matches($setup, '\(The model of each task, above\)').Count | Should -Be 3
    }

    It 'design section 5 gives the decider the model of the workflow template' {
        $yml = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/factory-decider.yml'))
        $ids = @([regex]::Matches($yml, '--model (\S+)') | ForEach-Object { $_.Groups[1].Value })
        $ids | Should -Be @('claude-opus-5-6')
        $said = @([regex]::Matches($script:designText, '`--model (claude-[a-z0-9-]+)`') | ForEach-Object { $_.Groups[1].Value })
        $said | Should -Be $ids
    }
}

Describe 'the sentence of the model family' {

    It '<What>' -ForEach @(
        @{ What = 'Claude Code builder and copilot-code-review reviewer: Not known'; Builder = 'claude-code-pc-builder'; Reviewer = 'copilot-code-review'; Want = 'notKnown' }
        @{ What = 'two Copilot CLI entries: Not known'; Builder = 'copilot-cli-pc-builder'; Reviewer = 'copilot-cli-reviewer'; Want = 'notKnown' }
        @{ What = 'Claude Code builder and Claude reviewer: one family, Claude'; Builder = 'claude-code-pc-builder'; Reviewer = 'claude-reviewer'; Want = 'same' }
        @{ What = 'GPT builder and Claude reviewer: two known families, nothing'; Builder = 'copilot-coding-agent'; Reviewer = 'claude-reviewer'; Want = 'none' }
    ) {
        $families = [ordered]@{ builder = (Get-SfFamily (Get-SfRegistryEntry $Builder)); reviewer = (Get-SfFamily (Get-SfRegistryEntry $Reviewer)) }
        $got = Get-SfFamilySentence $families
        switch ($Want) {
            'notKnown' { $got | Should -BeExactly $script:notKnown }
            'same' { $got | Should -BeExactly $script:sameFamily }
            'none' { $got | Should -BeNullOrEmpty }
        }
    }

    It 'two GPT families give the fact with GPT' {
        Get-SfFamilySentence ([ordered]@{ builder = 'GPT'; reviewer = 'GPT' }) | Should -BeExactly 'The builder and the reviewer are of one model family: GPT.'
    }

    It 'two Gemini families give the fact with Gemini (SF-MODEL-FAMILY-GEMINI-1)' {
        Get-SfFamilySentence ([ordered]@{ builder = 'Gemini'; reviewer = 'Gemini' }) | Should -BeExactly 'The builder and the reviewer are of one model family: Gemini.'
    }

    It 'a Gemini family and <Other> give <Says>' -ForEach @(
        @{ Other = 'a Claude family'; Families = [ordered]@{ builder = 'Gemini'; reviewer = 'Claude' }; Says = 'nothing' }
        @{ Other = 'a GPT family'; Families = [ordered]@{ builder = 'GPT'; reviewer = 'Gemini' }; Says = 'nothing' }
        @{ Other = 'a family that is Not known'; Families = [ordered]@{ builder = 'Gemini'; reviewer = $null }; Says = 'Not known' }
        @{ Other = 'Not known as the builder'; Families = [ordered]@{ builder = $null; reviewer = 'Gemini' }; Says = 'Not known' }
        @{ Other = 'the family word in the wrong case'; Families = [ordered]@{ builder = 'gemini'; reviewer = 'gemini' }; Says = 'Not known' }
        @{ Other = 'the words Not known as a family'; Families = [ordered]@{ builder = 'Not known'; reviewer = 'Not known' }; Says = 'Not known' }
    ) {
        $got = Get-SfFamilySentence $Families
        if ($Says -eq 'nothing') { $got | Should -BeNullOrEmpty } else { $got | Should -BeExactly $script:notKnown }
    }

    It 'the sentence knows each family the rule can give, and no other' {
        # One list of families: the sentence takes its known words from
        # Get-SfModelFamilyName, so a family the rule gives is never read as
        # Not known, and a word the rule never gives is never a family.
        $names = InModuleScope SoftwareFactory { Get-SfModelFamilyName }
        $words = @($names.PSObject.Properties.Value)
        ($words -join ',') | Should -BeExactly 'Claude,GPT,Gemini'
        foreach ($w in $words) {
            Get-SfFamilySentence ([ordered]@{ builder = $w; reviewer = $w }) | Should -BeExactly "The builder and the reviewer are of one model family: $w."
        }
    }

    It 'GitHub Copilot is a product, never a family: two of them give Not known' {
        Get-SfFamilySentence ([ordered]@{ builder = 'GitHub Copilot'; reviewer = 'GitHub Copilot' }) | Should -BeExactly $script:notKnown
    }
}

Describe 'the coordinator gives the step table the model families of the job' {

    It 'a job whose builder is <WorkType> gets the families <Builder> and Claude' -ForEach @(
        @{ WorkType = 'claude-code-pc-builder'; Builder = '"Claude"' }
        @{ WorkType = 'claude-cloud-builder'; Builder = '"Claude"' }
        @{ WorkType = 'copilot-cli-pc-builder'; Builder = 'null' }
        @{ WorkType = 'copilot-coding-agent'; Builder = '"GPT"' }
    ) {
        $read = ConvertTo-SfTestJob -WorkType $WorkType
        ($read.Job.modelFamilies | ConvertTo-Json -Compress) | Should -BeExactly ('{"builder":' + $Builder + ',"reviewer":"Claude"}')
    }

    It 'a job reviewed by copilot-code-review gets a reviewer family that is Not known' {
        $read = ConvertTo-SfTestJob -WorkType 'claude-code-pc-builder' -ReviewerFirst 'copilot-code-review'
        ($read.Job.modelFamilies | ConvertTo-Json -Compress) | Should -BeExactly '{"builder":"Claude","reviewer":null}'
    }

    It 'a work type the registry does not have as a builder gives a builder family that is Not known' {
        $read = ConvertTo-SfTestJob -WorkType 'claude-reviewer'
        ($read.Job.modelFamilies | ConvertTo-Json -Compress) | Should -BeExactly '{"builder":null,"reviewer":"Claude"}'
    }

    It 'a registry that the reader refused gives both families Not known' {
        $read = ConvertTo-SfTestJob -RegistryNotRead
        ($read.Job.modelFamilies | ConvertTo-Json -Compress) | Should -BeExactly '{"builder":null,"reviewer":null}'
    }

    It 'with no registry in what the coordinator read, the job has no modelFamilies key' {
        $read = ConvertTo-SfTestJob -NoRegistryKey
        $read.Job.Contains('modelFamilies') | Should -BeFalse
    }

    It 'three jobs with builders of Claude, GPT and Not known and the one reviewer: each status comment says its own fact at Review' {
        # Review round 1: the Copilot CLI builder's model is set in the tool or by
        # an organization, so its family is Not known, never "GitHub Copilot".
        $claude = ConvertTo-SfTestJob -WorkType 'claude-code-pc-builder' -Number 7
        $gpt = ConvertTo-SfTestJob -WorkType 'copilot-coding-agent' -Number 8
        $cli = ConvertTo-SfTestJob -WorkType 'copilot-cli-pc-builder' -Number 9
        $steps = InModuleScope SoftwareFactory -Parameters @{ a = $claude.Job; b = $gpt.Job; c = $cli.Job } {
            param($a, $b, $c)
            @((Get-SfNextStep -Job $a), (Get-SfNextStep -Job $b), (Get-SfNextStep -Job $c))
        }
        $reasons = @($steps | ForEach-Object { @($_.Actions | Where-Object { $_.do -eq 'write-status' })[0].status.reason })
        $reasons[0] | Should -BeLike "* $script:sameFamily"
        $reasons[1] | Should -Not -Match 'model family'
        $reasons[2] | Should -BeLike "* $script:notKnown"
        # The step itself is the same for each: the fact moves nothing.
        $steps[0].Step | Should -BeExactly $steps[1].Step
        $steps[0].Reason | Should -BeExactly $steps[1].Reason
        $steps[0].Reason | Should -BeExactly $steps[2].Reason
    }

    It 'a Gemini builder with the model "<Model>" and <Reviewer> as reviewer: the status says <Says> at Review (SF-MODEL-FAMILY-GEMINI-1)' -ForEach @(
        @{ Model = 'Gemini 4 Carbon'; Reviewer = 'Gemini 4 Neon'; Says = 'one family, Gemini' }
        @{ Model = 'gemini-4-carbon'; Reviewer = 'gemini-4-neon'; Says = 'one family, Gemini' }
        @{ Model = 'gemini-4-carbon'; Reviewer = 'Claude Opus 5.5'; Says = 'nothing' }
        @{ Model = 'Gemini'; Reviewer = 'Gemini 4 Neon'; Says = 'Not known' }
    ) {
        $read = ConvertTo-SfTestJob -WorkType 'copilot-coding-agent' -ModelOf @{ 'copilot-coding-agent' = $Model; 'claude-reviewer' = $Reviewer }
        $want = if ($Says -eq 'Not known') { $null } else { 'Gemini' }
        $read.Job.modelFamilies['builder'] | Should -Be $want
        $reason = @((InModuleScope SoftwareFactory -Parameters @{ j = $read.Job } { param($j) Get-SfNextStep -Job $j }).Actions | Where-Object { $_.do -eq 'write-status' })[0].status.reason
        switch ($Says) {
            'one family, Gemini' { $reason | Should -BeLike '* The builder and the reviewer are of one model family: Gemini.' }
            'nothing' { $reason | Should -Not -Match 'model family' }
            'Not known' { $reason | Should -BeLike "* $script:notKnown" }
        }
    }

    It 'a registry the reader refused makes the status say Not known at Review' {
        $read = ConvertTo-SfTestJob -RegistryNotRead
        $step = InModuleScope SoftwareFactory -Parameters @{ j = $read.Job } { param($j) Get-SfNextStep -Job $j }
        @($step.Actions | Where-Object { $_.do -eq 'write-status' })[0].status.reason | Should -BeLike "* $script:notKnown"
    }
}
