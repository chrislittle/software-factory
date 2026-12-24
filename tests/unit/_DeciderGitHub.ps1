# The decider parts of the model of GitHub in Coordinator.Tests.ps1
# (SF-DECIDER-FIRE-1). Not named *.Tests.ps1: Pester discovers only test files.

function Set-SfFakeDecider {
    <#
        The target of -Gh has the decider workflow: its file is on the default
        branch (an empty list of runs), and the registry has the catalogue
        entry decider-workflow with -Proof. The owner's flag lets it get work
        while its proof is to-prove. -ActionsHost: the coordinator is the GitHub
        Actions workflow too, so it posts as github-actions[bot] and a run takes
        no comment lock (the host of the first run; design section 14.5).
    #>
    param([Parameter(Mandatory)]$Gh, [Parameter(Mandatory)][string]$RegistryText, [string]$Proof = 'to-prove', [switch]$ActionsHost)
    $Gh.deciderRuns = [System.Collections.Generic.List[object]]::new()
    $catalog = [System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))) | ConvertFrom-Json -AsHashtable
    $entry = @($catalog.workTypes | Where-Object { $_.key -ceq 'decider-workflow' })[0]
    $entry.on = $true
    $entry.proof = $Proof
    $entry.ownerAcceptsUnproven = $Proof -ceq 'to-prove'
    $registry = $RegistryText | ConvertFrom-Json -AsHashtable
    # One decider at a time.
    foreach ($e in $registry.workTypes) { if (@($e.roles) -ccontains 'decider') { $e.on = $false } }
    $registry.workTypes = @($registry.workTypes) + @($entry)
    if ($ActionsHost) {
        $source = @{ kind = 'coordinator'; login = 'github-actions[bot]'; performedViaGitHubApp = 'github-actions' }
        $Gh.poster = @{ login = $source.login; app = $source.performedViaGitHubApp }
        $settings = $Gh.files['.factory/settings.json'] | ConvertFrom-Json -AsHashtable
        $settings.trustedSources = @($settings.trustedSources | Where-Object { $_.kind -cne 'coordinator' }) + @($source)
        $settings.Remove('coordinator')
        $Gh.files['.factory/settings.json'] = $settings | ConvertTo-Json -Depth 10
        $coordinator = @($catalog.workTypes | Where-Object { $_.key -ceq 'github-actions-coordinator' })[0]
        $coordinator.on = $true
        $coordinator.ownerAcceptsUnproven = $true
        $registry.workTypes = @($registry.workTypes | Where-Object { @($_.roles) -cnotcontains 'coordinator' }) + @($coordinator)
    }
    $Gh.files['.factory/work-types.json'] = $registry | ConvertTo-Json -Depth 10
}

function Get-SfFakeQuestions {
    <# The question records on job ticket 7. #>
    param([Parameter(Mandatory)]$Gh)
    @($Gh.issues['7'].comments | Where-Object { ([string]$_.body).Contains('software-factory:decider-ask') })
}
