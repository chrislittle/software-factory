#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-GAMING-REVIEW-1 (design section 7, The model family of a work type):
# the model family of a work type comes from the model field of its registry
# entry, and only when that field names models of one maker and nothing that
# is still to be measured. Review round 1 changed the rule: the product field
# said "GitHub Copilot", which is a product, never a family, and the model
# field of copilot-code-review names Claude and GPT models together. The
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
        param([string]$WorkType = 'claude-code-pc-builder', [switch]$NoRegistryKey, [switch]$RegistryNotRead, [long]$Number = 7, [string]$ReviewerFirst)
        InModuleScope SoftwareFactory -Parameters @{ t = $script:registryText; w = $WorkType; nk = [bool]$NoRegistryKey; nr = [bool]$RegistryNotRead; n = $Number; rf = $ReviewerFirst; st = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) } {
            param($t, $w, $nk, $nr, $n, $rf, $st)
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
            ConvertTo-SfCoordinatorJob -Read $rd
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
        @{ Model = 'GPT-6.1 Sol'; Want = 'GPT' }
        @{ Model = 'GPT-6 Astra, GPT-6.1 Sol'; Want = 'GPT' }
        @{ Model = '  Claude Opus 5.5  '; Want = 'Claude' }
    ) {
        Get-SfFamily @{ key = 'x'; product = 'GitHub Copilot CLI'; model = $Model } | Should -BeExactly $Want
    }

    It 'gives Not known for the model "<Model>": <Why>' -ForEach @(
        @{ Model = 'Several models together (Claude Opus 5.5, Claude Sonnet 5.5, GPT-6 Astra, GPT-6.1 Sol)'; Why = 'models of two makers' }
        @{ Model = 'Claude Opus 5.5, GPT-6.1 Sol'; Why = 'models of two makers, as a plain list' }
        @{ Model = 'The model chosen in Copilot CLI (to be measured)'; Why = 'still to be measured' }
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
            'copilot-code-review'    = $null
            'copilot-cli-reviewer'   = $null
        }
        $entries = @(($script:catalogText | ConvertFrom-Json -AsHashtable).workTypes | Where-Object { @($_.roles) -contains 'builder' -or @($_.roles) -contains 'reviewer' })
        ((@($entries | ForEach-Object { $_.key }) | Sort-Object) -join ',') | Should -Be ((@($want.Keys) | Sort-Object) -join ',')
        foreach ($e in $entries) { Get-SfFamily $e | Should -Be $want[$e.key] -Because $e.key }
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
        # Review round 1: the Copilot CLI builder's model is still to be
        # measured, so its family is Not known, never "GitHub Copilot".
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

    It 'a registry the reader refused makes the status say Not known at Review' {
        $read = ConvertTo-SfTestJob -RegistryNotRead
        $step = InModuleScope SoftwareFactory -Parameters @{ j = $read.Job } { param($j) Get-SfNextStep -Job $j }
        @($step.Actions | Where-Object { $_.do -eq 'write-status' })[0].status.reason | Should -BeLike "* $script:notKnown"
    }
}
