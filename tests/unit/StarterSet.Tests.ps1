#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKTYPE-STARTER-SET-1: a new install gets the starter set of work types,
# the set of the first end-to-end run (SF-FIRST-RUN-LIST-1, The host and the
# work types of the first run; design section 7, The starter set).
#
# What is proven here:
# - the catalogue sets on exactly the starter set: the GitHub Actions
#   coordinator, the decider workflow, the Claude cloud builder, the Claude
#   cloud reviewer, the Claude cloud security reviewer, and the Claude
#   Security release scan, which the role check needs (design section 13,
#   step 3). Every other entry is off;
# - no catalogue entry says proven while the module has no template of one
#   of its scripts;
# - each script that a starter-set entry names exists in the module, except
#   the six scripts of the two Claude cloud reviewers. Those have no template
#   yet (SF-CLOUD-REVIEWERS-1). The test names the six exactly, so it fails
#   when one more is missing, and fails again when the six arrive;
# - a new install's registry has only the starter set on, for each -Tools
#   choice, and the owner adds a work type with -AcceptUnproven;
# - the -Tools choice accepts only the measured entries of the starter set;
# - a missing decider does not stop the install: each job that needs it
#   waits for the owner, as the decider line of Your actions says;
# - the plan of the first run: the pull request holds the scripts of the
#   Claude cloud builder, and Your actions names the reviewers' scripts and
#   says that the factory has no template for them.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:catalogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))
    $script:templateRoot = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap'

    # The starter set, from SF-FIRST-RUN-LIST-1. The release security scan is
    # in it because the role check needs one (design section 13, step 3); it
    # runs in the owner's own session and gets no start record.
    $script:starter = @('claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer', 'claude-security-release-scan', 'decider-workflow', 'github-actions-coordinator')
    # The two reviewers of the starter set: no probe measured them, so the
    # owner accepts each with -AcceptUnproven.
    $script:reviewers = @('claude-cloud-reviewer', 'claude-cloud-security-reviewer')
    # The scripts of the starter set that the module has no template for.
    # SF-CLOUD-REVIEWERS-1 writes them; then this list is empty.
    $script:pendingTemplates = @(foreach ($key in $script:reviewers) { foreach ($name in 'start', 'status', 'stop') { "work-types/$key/$name.ps1" } })

    $script:claudeTools = @{ gh = $true; claudeCode = $true; copilotCli = $false; copilotCodingAgent = 'not-found' }
    $script:allTools = @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'found' }

    function Get-SfCatalogDoc { $script:catalogText | ConvertFrom-Json -AsHashtable }
    function Get-SfEntry { param($Doc, [string]$Key) @($Doc['workTypes'] | Where-Object { $_['key'] -ceq $Key })[0] }
    function Get-SfOnKeys { param($Doc) @($Doc['workTypes'] | Where-Object { $_['on'] -eq $true } | ForEach-Object { [string]$_['key'] } | Sort-Object) }
    function Get-SfStartKinds { InModuleScope SoftwareFactory { @(Get-SfWorkerScriptKind) } }

    function New-SfTestRegistry {
        <# The registry a new install writes: its document and its notes. #>
        param([string]$Choice, [string[]]$Accept = @(), [hashtable]$Tools = $script:claudeTools)
        $made = InModuleScope SoftwareFactory -Parameters @{ c = $Choice; a = $Accept; tl = $Tools } {
            param($c, $a, $tl)
            New-SfBootstrapRegistryText -Tools $tl -Accept $a -CiRunners @('ubuntu-latest') -ToolChoice $c
        }
        [pscustomobject]@{ Doc = ($made.Text | ConvertFrom-Json -AsHashtable); Notes = @($made.Notes); Text = $made.Text }
    }

    function New-SfTestTarget {
        param([hashtable]$Files = @{ 'README.md' = "# App`n" })
        @{
            repository = 'contoso/app'; defaultBranch = 'main'; private = $false; hasCommits = $true; paths = @($Files.Keys); files = $Files; blobs = @{}
            labels = @(); issues = @(@{ number = 2; title = 'Factory control'; author = 'contoso-owner'; labels = @() }); openBootstrapPullRequest = $null
            bootstrapBranches = @(); ghLogin = 'contoso-owner'
        }
    }
    function New-SfFakeSource {
        <# What Read-SfFactoryModuleSource gives back for a factory clone: one module file. #>
        $text = "@{ ModuleVersion = '0.1.0' }`n"
        $blob = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) Get-SfGitBlobId -Text $t }
        @{ State = 'ok'; Reason = ''; Commit = ('a' * 40); MainRef = 'origin/main'; Files = @(@{ path = 'src/SoftwareFactory/SoftwareFactory.psd1'; text = $text; blob = $blob }); Recorded = $null }
    }
    function Get-SfPlan {
        param([string]$Choice = 'claude', [string[]]$Accept = @(), [hashtable]$Tools = $script:claudeTools)
        InModuleScope SoftwareFactory -Parameters @{ t = (New-SfTestTarget); tl = $Tools; c = $Choice; a = $Accept; s = (New-SfFakeSource) } {
            param($t, $tl, $c, $a, $s)
            New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ tools = $c; acceptUnproven = @($a) } -FactorySource $s
        }
    }
    function Get-SfScriptFiles {
        param($Plan)
        @($Plan.Files | Where-Object { ([string]$_.path).StartsWith('.factory/work-types/', [System.StringComparison]::Ordinal) } | ForEach-Object { [string]$_.path } | Sort-Object)
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the catalogue sets on exactly the starter set of the first run' {

    It 'sets on the six work types of the starter set, and no other' {
        Get-SfOnKeys (Get-SfCatalogDoc) | Should -Be @($script:starter | Sort-Object)
    }

    It 'the reader accepts the catalogue' {
        (InModuleScope SoftwareFactory -Parameters @{ j = $script:catalogText } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }).Result | Should -Be 'ok'
    }

    It 'has the decider workflow for the decider, to prove: the template is built, and no sandbox probe measured it (SF-DECIDER-WORKFLOW-1, SF-DECIDER-SANDBOX-1)' {
        $entry = Get-SfEntry (Get-SfCatalogDoc) 'decider-workflow'
        $entry | Should -Not -BeNullOrEmpty
        @($entry['roles']) | Should -Be @('decider')
        $entry['proof'] | Should -Be 'to-prove'
        $entry.Contains('measuredBy') | Should -BeFalse -Because '-Tools accepts a measured entry, and this one uses the owner''s Claude plan'
        $entry['runsOn'] | Should -Be 'github-hosted-runner'
    }

    It 'has the Claude cloud reviewer and the Claude cloud security reviewer in Anthropic''s cloud, to prove, with no probe that measured them' {
        $doc = Get-SfCatalogDoc
        foreach ($pair in @(@('claude-cloud-reviewer', 'reviewer'), @('claude-cloud-security-reviewer', 'security-reviewer'))) {
            $entry = Get-SfEntry $doc $pair[0]
            $entry | Should -Not -BeNullOrEmpty -Because $pair[0]
            @($entry['roles']) | Should -Be @($pair[1])
            $entry['runsOn'] | Should -Be 'anthropic-cloud'
            $entry['proof'] | Should -Be 'to-prove'
            $entry['needs'] | Should -Be 'claude'
            $entry['agentFile']['role'] | Should -Be $pair[1]
            $entry.Contains('measuredBy') | Should -BeFalse -Because "no probe measured $($pair[0])"
        }
    }

    It 'sets off each work type on the PC, the cloud scheduled task coordinator and the deciders that are not the decider workflow' {
        $doc = Get-SfCatalogDoc
        $pc = @($doc['workTypes'] | Where-Object { $_['runsOn'] -eq 'pc' })
        $pc.Count | Should -BeGreaterThan 0
        foreach ($entry in $pc) { $entry['on'] | Should -BeFalse -Because $entry['key'] }
        foreach ($key in 'routines-coordinator', 'routine-decider', 'claude-api-decider', 'copilot-cli-decider') { (Get-SfEntry $doc $key)['on'] | Should -BeFalse -Because $key }
    }
}

Describe 'no catalogue entry says proven while the module has no template of one of its scripts' {

    It 'every entry that gets a start record and lacks a template is to prove or not built' {
        $kinds = Get-SfStartKinds
        $checked = 0
        foreach ($entry in (Get-SfCatalogDoc)['workTypes']) {
            if (-not @(@($entry['roles']) | Where-Object { $kinds -ccontains $_ }).Count) { continue }
            $checked++
            $missing = @('start', 'status', 'stop' | Where-Object { -not (Test-Path -LiteralPath (Join-Path $script:templateRoot "work-types/$($entry['key'])/$_.ps1")) })
            if ($missing.Count) { $entry['proof'] | Should -Not -Be 'proven' -Because "the module has no template of the $($missing -join ', ') script of $($entry['key'])" }
        }
        $checked | Should -BeGreaterThan 5
    }

    It 'the Claude reviewer and the Claude security reviewer on the PC are to prove: no run is recorded and no template exists' {
        $doc = Get-SfCatalogDoc
        (Get-SfEntry $doc 'claude-reviewer')['proof'] | Should -Be 'to-prove'
        (Get-SfEntry $doc 'claude-security-reviewer')['proof'] | Should -Be 'to-prove'
    }
}

Describe 'each script that a starter-set entry names exists in the module' {

    It 'the builder and the reviewers of the starter set get a start record; the coordinator, the decider and the release scan get none' {
        $kinds = Get-SfStartKinds
        $doc = Get-SfCatalogDoc
        $withStart = @($script:starter | Where-Object { @(@((Get-SfEntry $doc $_)['roles']) | Where-Object { $kinds -ccontains $_ }).Count } | Sort-Object)
        $withStart | Should -Be @('claude-cloud-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer')
    }

    It 'each script of the starter set exists, except the six of the Claude cloud reviewers, which wait for SF-CLOUD-REVIEWERS-1' {
        $kinds = Get-SfStartKinds
        $doc = Get-SfCatalogDoc
        $named = [System.Collections.Generic.List[string]]::new()
        $missing = [System.Collections.Generic.List[string]]::new()
        foreach ($key in $script:starter) {
            $entry = Get-SfEntry $doc $key
            if (-not @(@($entry['roles']) | Where-Object { $kinds -ccontains $_ }).Count) { continue }
            foreach ($name in 'start', 'status', 'stop') {
                $template = InModuleScope SoftwareFactory -Parameters @{ p = [string]$entry['scripts'][$name] } { param($p) Get-SfWorkTypeScriptTemplateName -Path $p }
                $template | Should -Not -BeNullOrEmpty -Because "$key names its $name script at the catalogue's path"
                $named.Add($template)
                if (-not (Test-Path -LiteralPath (Join-Path $script:templateRoot $template))) { $missing.Add($template) }
            }
        }
        $named.Count | Should -Be 9
        @($missing | Sort-Object) | Should -Be @($script:pendingTemplates | Sort-Object) -Because 'only the six scripts of the Claude cloud reviewers wait for SF-CLOUD-REVIEWERS-1'
    }
}

Describe 'a new install''s registry has only the starter set on' {

    It 'with -Tools claude and the two reviewers accepted, the starter set is on, and the owner did not accept the decider workflow' {
        $made = New-SfTestRegistry -Choice 'claude' -Accept $script:reviewers
        Get-SfOnKeys $made.Doc | Should -Be @($script:starter | Sort-Object)
        # On, and not accepted: the coordinator asks nothing, so no install
        # starts a paid run by itself (SF-DECIDER-WORKFLOW-1).
        (Get-SfEntry $made.Doc 'decider-workflow')['ownerAcceptsUnproven'] | Should -BeFalse
        InModuleScope SoftwareFactory -Parameters @{ j = $made.Text } {
            param($j) Test-SfDeciderWorkflowOn -Registry (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry
        } | Should -BeFalse
        foreach ($key in $script:reviewers) { (Get-SfEntry $made.Doc $key)['ownerAcceptsUnproven'] | Should -BeTrue -Because $key }
    }

    It 'with -Tools both and every tool found, no Copilot work type is on' {
        $made = New-SfTestRegistry -Choice 'both' -Tools $script:allTools
        Get-SfOnKeys $made.Doc | Should -Be @($script:starter | Sort-Object)
    }

    It 'with no -Tools, the starter set is on and the owner accepted nothing' {
        $made = New-SfTestRegistry -Choice ''
        Get-SfOnKeys $made.Doc | Should -Be @($script:starter | Sort-Object)
        @($made.Doc['workTypes'] | Where-Object { $_['ownerAcceptsUnproven'] -eq $true }).Count | Should -Be 0
    }

    It 'with -Tools copilot, only the GitHub Actions coordinator of the starter set is on: the others need Claude' {
        $made = New-SfTestRegistry -Choice 'copilot' -Tools $script:allTools
        Get-SfOnKeys $made.Doc | Should -Be @('github-actions-coordinator')
    }

    It 'the owner adds a work type outside the starter set with -AcceptUnproven' {
        $made = New-SfTestRegistry -Choice 'both' -Tools $script:allTools -Accept @('copilot-coding-agent')
        $entry = Get-SfEntry $made.Doc 'copilot-coding-agent'
        $entry['on'] | Should -BeTrue
        $entry['ownerAcceptsUnproven'] | Should -BeTrue
    }
}

Describe 'the -Tools choice accepts only the measured entries of the starter set' {

    It 'accepts <Want> for -Tools <Choice>' -ForEach @(
        @{ Choice = 'claude'; Want = @('claude-cloud-builder', 'github-actions-coordinator') }
        @{ Choice = 'both'; Want = @('claude-cloud-builder', 'github-actions-coordinator') }
        @{ Choice = 'copilot'; Want = @('github-actions-coordinator') }
    ) {
        $got = InModuleScope SoftwareFactory -Parameters @{ c = $Choice; j = $script:catalogText } {
            param($c, $j)
            @(Get-SfToolChoiceAccept -ToolChoice $c -Catalog ($j | ConvertFrom-Json -AsHashtable))
        }
        @($got | Sort-Object) | Should -Be $Want
    }

    It 'never sets on a work type that a probe measured but the starter set leaves out' {
        $made = New-SfTestRegistry -Choice 'both' -Tools $script:allTools
        foreach ($key in 'routines-coordinator', 'routine-decider', 'copilot-cli-decider', 'copilot-cli-pc-builder', 'copilot-coding-agent') {
            $entry = Get-SfEntry $made.Doc $key
            $entry['on'] | Should -BeFalse -Because $key
            $entry['ownerAcceptsUnproven'] | Should -BeFalse -Because $key
        }
    }
}

Describe 'a missing decider does not stop the install' {

    It 'the role check is complete, and says that each job that needs the decider waits for the owner' {
        $made = New-SfTestRegistry -Choice 'claude' -Accept $script:reviewers
        $check = InModuleScope SoftwareFactory -Parameters @{ j = $made.Text } {
            param($j)
            Test-SfRegistryRoles -Registry (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry
        }
        $check.Complete | Should -BeTrue
        @($check.MissingRoles).Count | Should -Be 0
        @($check.WaitingRoles) | Should -Contain 'decider'
        # Review round 1: design section 3a counts only an answer of the
        # decider workflow, so the reason names that one place and no other
        # decider.
        $decider = @($check.Reasons | Where-Object { $_ -like 'No choice is on for the decider.*' })
        $decider.Count | Should -Be 1
        $decider[0] | Should -BeExactly 'No choice is on for the decider. Each job that needs it waits for the owner. Only an answer of the GitHub Actions decider workflow counts. The GitHub Actions decider workflow is set on in the registry, but it is not proven. It does not count as on until the owner accepts it.'
    }

    It 'says that the decider workflow is not built when the registry says so, as an older install does' {
        $doc = Get-SfCatalogDoc
        (Get-SfEntry $doc 'decider-workflow')['proof'] = 'not-built'
        $check = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 20) } {
            param($j)
            Test-SfRegistryRoles -Registry (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry
        }
        $decider = @($check.Reasons | Where-Object { $_ -like 'No choice is on for the decider.*' })
        $decider.Count | Should -Be 1
        $decider[0] | Should -BeExactly 'No choice is on for the decider. Each job that needs it waits for the owner. Only an answer of the GitHub Actions decider workflow counts. The GitHub Actions decider workflow is not built yet.'
    }

    It 'says that the decider workflow is off when it is built and off' {
        $doc = Get-SfCatalogDoc
        $entry = Get-SfEntry $doc 'decider-workflow'
        $entry['proof'] = 'to-prove'
        $entry['on'] = $false
        $check = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 20) } {
            param($j)
            Test-SfRegistryRoles -Registry (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry
        }
        $decider = @($check.Reasons | Where-Object { $_ -like 'No choice is on for the decider.*' })
        $decider.Count | Should -Be 1
        $decider[0] | Should -BeExactly 'No choice is on for the decider. Each job that needs it waits for the owner. Only an answer of the GitHub Actions decider workflow counts. The GitHub Actions decider workflow is off.'
    }

    It 'names the tools of a role with no single place as before' {
        $doc = Get-SfCatalogDoc
        foreach ($key in 'claude-security-release-scan', 'code-scanning-release-scan') { (Get-SfEntry $doc $key)['on'] = $false }
        $check = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 20) } {
            param($j)
            Test-SfRegistryRoles -Registry (ConvertFrom-SfWorkTypeRegistry -Json $j).Registry
        }
        ($check.Reasons -join "`n") | Should -Match 'No choice is on for the release security scan\. The tools that can fill it: '
    }
}

Describe 'the help of the install names what a new install needs' {

    BeforeAll {
        # Each example of the help of Install-SfFactory.ps1 and
        # Invoke-SfBootstrap (review round 1): its -Tools and -AcceptUnproven.
        function Get-SfHelpExamples {
            $help = @(
                @{ Where = 'tools/Install-SfFactory.ps1'; Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools/Install-SfFactory.ps1')) }
                @{ Where = 'Invoke-SfBootstrap'; Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Public/Invoke-SfBootstrap.ps1')) }
            )
            foreach ($h in $help) {
                $blocks = [regex]::Matches($h.Text, '(?m)^\s*\.EXAMPLE\s*\n\s*(?<code>[^\n]+)')
                foreach ($b in $blocks) {
                    $code = $b.Groups['code'].Value.Trim()
                    $tools = if ($code -match '-Tools (?<t>[a-z]+)') { $Matches['t'] } else { '' }
                    $accept = if ($code -match '-AcceptUnproven (?<a>[a-z0-9-]+(?:, [a-z0-9-]+)*)') { @($Matches['a'] -split ', ') } else { @() }
                    [pscustomobject]@{ Where = $h.Where; Code = $code; Tools = $tools; Accept = $accept }
                }
            }
        }
    }

    It 'finds the examples of both helps' {
        $all = @(Get-SfHelpExamples)
        @($all | Where-Object Where -eq 'tools/Install-SfFactory.ps1').Count | Should -BeGreaterOrEqual 2
        @($all | Where-Object Where -eq 'Invoke-SfBootstrap').Count | Should -BeGreaterOrEqual 2
    }

    It 'plans each example with no stop' {
        $all = @(Get-SfHelpExamples)
        $all.Count | Should -BeGreaterOrEqual 4
        foreach ($example in $all) {
            $plan = Get-SfPlan -Choice $example.Tools -Accept $example.Accept
            $plan.Stop | Should -BeFalse -Because "$($example.Where): $($example.Code) - $($plan.StopReasons -join ' ')"
        }
    }

    It 'the -Tools help names each starter work type that -Tools does not accept' {
        $need = @((Get-SfCatalogDoc)['workTypes'] | Where-Object { $_['on'] -eq $true -and $_['proof'] -eq 'to-prove' -and -not $_['measuredBy'] } | ForEach-Object { [string]$_['key'] })
        @($need | Sort-Object) | Should -Be @(@($script:reviewers) + 'decider-workflow' | Sort-Object)
        foreach ($file in 'tools/Install-SfFactory.ps1', 'src/SoftwareFactory/Public/Invoke-SfBootstrap.ps1') {
            $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $file))
            $tools = [regex]::Match($text, '(?s)(\.PARAMETER Tools|-Tools claude, copilot or both).*?(\n\s*\n|\.PARAMETER|\.OUTPUTS)').Value
            $tools | Should -Not -BeNullOrEmpty -Because $file
            $flat = $tools -replace '\s+', ' '
            foreach ($key in $need) { $flat | Should -Match ([regex]::Escape($key)) -Because $file }
            $flat | Should -Not -Match 'no work type key|No internal key'
        }
    }
}

Describe 'the install plan of the first run' {

    It 'with -Tools claude and the reviewers accepted, the plan goes on and holds the scripts of the Claude cloud builder only' {
        $plan = Get-SfPlan -Accept $script:reviewers
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        Get-SfScriptFiles $plan | Should -Be @('start', 'status', 'stop' | ForEach-Object { ".factory/work-types/claude-cloud-builder/$_.ps1" } | Sort-Object)
    }

    It 'Your actions names the scripts of the two reviewers, and says that the factory has no template for them yet' {
        $plan = Get-SfPlan -Accept $script:reviewers
        $line = @($plan.YourActions | Where-Object { $_ -like 'The target and the bootstrap pull request do not hold these scripts.*' })
        $line.Count | Should -Be 1
        $line[0] | Should -Match 'Claude cloud reviewer is on\.'
        $line[0] | Should -Match 'Claude cloud security reviewer is on\.'
        $line[0] | Should -Not -Match 'claude-cloud-builder'
        $line[0] | Should -Match 'The factory has no script templates for the Claude cloud reviewer and the Claude cloud security reviewer yet\. The bootstrap cannot write these scripts\. A work type with no start script starts no worker\.$'
    }

    It 'Your actions says nothing about a missing template when the factory has each one' {
        $plan = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfTestTarget); tl = $script:claudeTools; s = (New-SfFakeSource); a = $script:reviewers; pl = $script:pendingTemplates } {
            param($t, $tl, $s, $a, $pl)
            $script:plantedNames = $pl
            Mock Test-SfBootstrapTemplate -ParameterFilter { $script:plantedNames -ccontains $Name } { $true }
            Mock Get-SfBootstrapTemplateText -ParameterFilter { $script:plantedNames -ccontains $Name } { "# planted $Name`n" }
            New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ tools = 'claude'; acceptUnproven = @($a) } -FactorySource $s
        }
        $plan.Stop | Should -BeFalse
        ($plan.YourActions -join "`n") | Should -Not -Match 'The factory has no script templates'
        ($plan.YourActions -join "`n") | Should -Not -Match 'do not hold these scripts'
    }

    It 'Your actions names a missing script with no word about templates when its path is not the catalogue''s' {
        # The target's own registry, with the start script of the Claude
        # cloud builder at a path the owner changed. The changed path has the
        # shape of a template path, and no template is there; the factory has
        # a template of the catalogue's path (and the test plants the
        # reviewers' templates). So the line names the script and gives no
        # reason about templates: the reason is only for a catalogue path.
        $first = Get-SfPlan -Accept $script:reviewers
        $registry = (@($first.Files | Where-Object { $_.path -ceq '.factory/work-types.json' })[0]).text | ConvertFrom-Json -AsHashtable
        (Get-SfEntry $registry 'claude-cloud-builder')['scripts']['start'] = '.factory/work-types/claude-cloud-builder/begin.ps1'
        InModuleScope SoftwareFactory { Get-SfWorkTypeScriptTemplateName -Path '.factory/work-types/claude-cloud-builder/begin.ps1' } | Should -BeExactly 'work-types/claude-cloud-builder/begin.ps1'
        InModuleScope SoftwareFactory { Test-SfBootstrapTemplate -Name 'work-types/claude-cloud-builder/begin.ps1' } | Should -BeFalse
        $plan = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfTestTarget -Files @{ 'README.md' = "# App`n"; '.factory/work-types.json' = ($registry | ConvertTo-Json -Depth 20) }); tl = $script:claudeTools; s = (New-SfFakeSource); pl = $script:pendingTemplates } {
            param($t, $tl, $s, $pl)
            $script:plantedNames = $pl
            Mock Test-SfBootstrapTemplate -ParameterFilter { $script:plantedNames -ccontains $Name } { $true }
            Mock Get-SfBootstrapTemplateText -ParameterFilter { $script:plantedNames -ccontains $Name } { "# planted $Name`n" }
            New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{} -FactorySource $s
        }
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        $line = @($plan.YourActions | Where-Object { $_ -like 'The target and the bootstrap pull request do not hold these scripts.*' })
        $line.Count | Should -Be 1
        $line[0] | Should -Match ([regex]::Escape('no start script (.factory/work-types/claude-cloud-builder/begin.ps1)'))
        $line[0] | Should -Not -Match 'The factory has no script templates'
    }

    It 'Your actions gives the template reason only for a work type whose templates the factory does not have' {
        # The Copilot cloud agent has templates, but with no read of its
        # environment the bootstrap does not write its scripts. So the line
        # names its scripts, and the template reason names only the two
        # Claude cloud reviewers.
        $plan = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfTestTarget); tl = $script:allTools; s = (New-SfFakeSource); a = ($script:reviewers + 'copilot-coding-agent') } {
            param($t, $tl, $s, $a) New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ tools = 'both'; acceptUnproven = @($a) } -FactorySource $s -CopilotStart $null
        }
        $plan.Stop | Should -BeFalse -Because ($plan.StopReasons -join ' ')
        InModuleScope SoftwareFactory { Test-SfBootstrapTemplate -Name 'work-types/copilot-coding-agent/start.ps1' } | Should -BeTrue
        $line = @($plan.YourActions | Where-Object { $_ -like 'The target and the bootstrap pull request do not hold these scripts.*' })
        $line.Count | Should -Be 1
        $line[0] | Should -Match ([regex]::Escape('(.factory/work-types/copilot-coding-agent/start.ps1)'))
        $line[0] | Should -Match 'The factory has no script templates for the Claude cloud reviewer and the Claude cloud security reviewer yet\. The bootstrap cannot write these scripts\.'
    }

    It 'with -Tools claude alone, the plan stops and names the reviewer and the Claude cloud reviewer' {
        $plan = Get-SfPlan
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join "`n") | Should -Match 'No choice is on for a reviewer\.'
        ($plan.StopReasons -join "`n") | Should -Match 'Claude cloud reviewer'
        ($plan.StopReasons -join "`n") | Should -Not -Match 'the decider'
    }
}
