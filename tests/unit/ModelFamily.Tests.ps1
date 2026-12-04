#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-GAMING-REVIEW-1 (design section 7, The model family of a work type):
# the model family of a work type comes from the product field of its
# registry entry. The coordinator gives the step table the families of the
# job's builder and of the reviewer it starts; the status comment says the
# fact at Review and at CI. Nothing here moves a job.
BeforeAll {
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:catalogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))
    $script:sameFamily = 'The builder and the reviewer are of one model family: Claude.'
    $script:notKnown = 'Model family: Not known. The registry does not show the model family of the builder or the reviewer.'

    function Get-SfFamily {
        param($Entry)
        InModuleScope SoftwareFactory -Parameters @{ e = $Entry } { param($e) Get-SfWorkTypeModelFamily -Entry $e }
    }
    function ConvertTo-SfTestJob {
        <# The coordinator's job reader on a job at Review, with the registry given or not. #>
        param([string]$WorkType = 'claude-code-pc-builder', [switch]$NoRegistryKey, [switch]$RegistryNotRead, [long]$Number = 7)
        InModuleScope SoftwareFactory -Parameters @{ t = $script:registryText; w = $WorkType; nk = [bool]$NoRegistryKey; nr = [bool]$RegistryNotRead; n = $Number } {
            param($t, $w, $nk, $nr, $n)
            $src = @([ordered]@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' })
            $rd = @{ number = $n; sources = $src; trustedSources = $src; owners = @('contoso-owner'); mergeCall = 'allowed'
                issue = @{ title = 'SF-DEMO-1: x'; labels = @(@{ name = 'factory:review' }, @{ name = "worker:$w" }, @{ name = 'round:1' }) }
                comments = @(); branchHead = ('b' * 40); branchError = $false; running = $null; runningError = $false; paused = $false; pauseError = $false
                pulls = @(); pullsError = $false; checkRuns = @(); ciError = $false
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

Describe 'the model family of a work type, from its product field' {

    It 'gives <Want> for the product "<Product>"' -ForEach @(
        @{ Product = "Claude Code, with the target's builder agent"; Want = 'Claude' }
        @{ Product = 'A Claude Code routine or Claude Managed Agents'; Want = 'Claude' }
        @{ Product = 'GitHub Copilot CLI'; Want = 'GitHub Copilot' }
        @{ Product = 'GitHub Copilot code review, effort Max'; Want = 'GitHub Copilot' }
        @{ Product = 'Claude models through GitHub Copilot'; Want = $null }
        @{ Product = 'A GitHub Actions workflow in the target'; Want = $null }
        @{ Product = 'claude code'; Want = $null }
        @{ Product = 'github copilot cli'; Want = $null }
        @{ Product = ''; Want = $null }
    ) {
        Get-SfFamily @{ key = 'x'; product = $Product } | Should -Be $Want
    }

    It 'gives Not known for <What>' -ForEach @(
        @{ What = 'no entry'; Entry = $null }
        @{ What = 'an entry with no product'; Entry = @{ key = 'x' } }
        @{ What = 'a product that is not a text'; Entry = @{ key = 'x'; product = 1 } }
        @{ What = 'an entry that is not a document'; Entry = 'Claude Code' }
    ) {
        Get-SfFamily $Entry | Should -BeNullOrEmpty
    }

    It 'gives each builder and reviewer of the catalogue its family by its product' {
        # The catalogue is what the bootstrap writes. Each entry a job can
        # have as its builder or reviewer is held to its family here.
        $want = [ordered]@{
            'claude-code-pc-builder'   = 'Claude'
            'copilot-cli-pc-builder'   = 'GitHub Copilot'
            'copilot-coding-agent'     = 'GitHub Copilot'
            'claude-cloud-builder'     = 'Claude'
            'claude-reviewer'          = 'Claude'
            'copilot-code-review'      = 'GitHub Copilot'
            'copilot-cli-reviewer'     = 'GitHub Copilot'
        }
        $entries = @(($script:catalogText | ConvertFrom-Json -AsHashtable).workTypes | Where-Object { @($_.roles) -contains 'builder' -or @($_.roles) -contains 'reviewer' })
        ((@($entries | ForEach-Object { $_.key }) | Sort-Object) -join ',') | Should -Be ((@($want.Keys) | Sort-Object) -join ',')
        foreach ($e in $entries) { Get-SfFamily $e | Should -Be $want[$e.key] -Because $e.key }
    }
}

Describe 'the coordinator gives the step table the model families of the job' {

    It 'a job whose builder is <WorkType> gets the families <Builder> and Claude' -ForEach @(
        @{ WorkType = 'claude-code-pc-builder'; Builder = 'Claude' }
        @{ WorkType = 'claude-cloud-builder'; Builder = 'Claude' }
        @{ WorkType = 'copilot-cli-pc-builder'; Builder = 'GitHub Copilot' }
        @{ WorkType = 'copilot-coding-agent'; Builder = 'GitHub Copilot' }
    ) {
        $read = ConvertTo-SfTestJob -WorkType $WorkType
        ($read.Job.modelFamilies | ConvertTo-Json -Compress) | Should -BeExactly ('{"builder":"' + $Builder + '","reviewer":"Claude"}')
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

    It 'two jobs with builders of two families and the one reviewer: each status comment says its own fact at Review' {
        $claude = ConvertTo-SfTestJob -WorkType 'claude-code-pc-builder' -Number 7
        $copilot = ConvertTo-SfTestJob -WorkType 'copilot-cli-pc-builder' -Number 8
        $steps = InModuleScope SoftwareFactory -Parameters @{ a = $claude.Job; b = $copilot.Job } {
            param($a, $b)
            @((Get-SfNextStep -Job $a), (Get-SfNextStep -Job $b))
        }
        $reasons = @($steps | ForEach-Object { @($_.Actions | Where-Object { $_.do -eq 'write-status' })[0].status.reason })
        $reasons[0] | Should -BeLike "* $script:sameFamily"
        $reasons[1] | Should -Not -Match 'model family'
        # The step itself is the same for both: the fact moves nothing.
        $steps[0].Step | Should -BeExactly $steps[1].Step
        $steps[0].Reason | Should -BeExactly $steps[1].Reason
    }

    It 'a registry the reader refused makes the status say Not known at Review' {
        $read = ConvertTo-SfTestJob -RegistryNotRead
        $step = InModuleScope SoftwareFactory -Parameters @{ j = $read.Job } { param($j) Get-SfNextStep -Job $j }
        @($step.Actions | Where-Object { $_.do -eq 'write-status' })[0].status.reason | Should -BeLike "* $script:notKnown"
    }
}
