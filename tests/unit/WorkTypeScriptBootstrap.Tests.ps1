#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the bootstrap writes the start, status and
# stop scripts of each work type that is on and gets a start record (design
# section 7, How a worker starts; section 13, step 5).
#
# What is proven here:
# - the catalogue names the template of each script: the template of the
#   script path .factory/work-types/<key>/<name>.ps1 is
#   Templates/bootstrap/work-types/<key>/<name>.ps1, so a new catalogue
#   entry with its templates needs no code;
# - the pull request holds the three scripts of each work type that is on,
#   gets a start record and has its templates, with the template text, and
#   nothing for a work type that is off, gets no start record or has no
#   template;
# - a script the target has is never changed, and Your actions names one
#   with another text;
# - a script is written only at the path the catalogue names;
# - after the pull request, Get-SfWorkTypeScriptProblem finds no problem for
#   the plan's own registry when each such work type has its templates, and
#   the Your actions line of the scripts is gone; else the line names only
#   the scripts that no bootstrap pull request holds;
# - a second run changes nothing, and a run that stopped after its branch or
#   after its pull request ends in one correct state when it runs again;
# - the scripts of the Copilot cloud agent keep the gate of the Copilot
#   start (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:claudeTools = @{ gh = $true; claudeCode = $true; copilotCli = $false; copilotCodingAgent = 'not-found' }
    $script:allTools = @{ gh = $true; claudeCode = $true; copilotCli = $true; copilotCodingAgent = 'found' }
    $script:catalogText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'))
    $script:templateRoot = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap'

    function New-SfTestTarget {
        param([hashtable]$Files = @{ 'README.md' = "# App`n" })
        @{
            repository = 'contoso/app'; defaultBranch = 'main'; private = $false; hasCommits = $true; paths = @($Files.Keys); files = $Files; blobs = @{}
            labels = @(); issues = @(@{ number = 2; title = 'Factory control'; author = 'contoso-owner'; labels = @() }); openBootstrapPullRequest = $null
            bootstrapBranches = @(); ghLogin = 'contoso-owner'
        }
    }
    function Get-SfPlan {
        <#
            -Choice claude: the Claude work types. -Planted: template names
            (work-types/<key>/<name>.ps1) that the test adds to the factory,
            each with the text "# planted <name>". -Catalog: a catalogue text
            in place of the factory's own.
        #>
        param($Target = (New-SfTestTarget), [string]$Choice = 'claude', [hashtable]$Tools = $script:claudeTools, [string[]]$Planted = @(), [string]$Catalog = '', [string[]]$Accept = @())
        InModuleScope SoftwareFactory -Parameters @{ t = $Target; tl = $Tools; c = $Choice; pl = $Planted; cat = $Catalog; more = $Accept } {
            param($t, $tl, $c, $pl, $cat, $more)
            if ($pl.Count) {
                $script:plantedNames = $pl
                Mock Test-SfBootstrapTemplate -ParameterFilter { $script:plantedNames -ccontains $Name } { $true }
                Mock Get-SfBootstrapTemplateText -ParameterFilter { $script:plantedNames -ccontains $Name } { "# planted $Name`n" }
            }
            if ($cat) {
                $script:plantedCatalog = $cat
                Mock Get-SfBootstrapTemplateText -ParameterFilter { $Name -ceq 'work-types.catalog.json' } { $script:plantedCatalog }
            }
            # SF-WORKTYPE-STARTER-SET-1: the catalogue sets on only the starter
            # set. The owner here also accepts the cloud scheduled task
            # coordinator (so no module copy of the GitHub Actions coordinator
            # is needed), the Claude Code builder on the PC (a second builder
            # with templates), and the two Claude cloud reviewers. -Accept adds
            # more, such as the Claude reviewers on the PC, which have no
            # templates.
            New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ tools = $c; acceptUnproven = @('routines-coordinator', 'claude-code-pc-builder', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') + @($more) }
        }
    }
    function Get-SfPlanFile {
        param($Plan, [string]$Path)
        $found = @($Plan.Files | Where-Object { $_.path -ceq $Path })
        if ($found.Count -ne 1) { return $null }
        $found[0]
    }
    function Get-SfScriptFiles {
        param($Plan)
        @($Plan.Files | Where-Object { ([string]$_.path).StartsWith('.factory/work-types/', [System.StringComparison]::Ordinal) } | ForEach-Object { [string]$_.path } | Sort-Object)
    }
    function Get-SfTemplate {
        param([string]$Name)
        ([System.IO.File]::ReadAllText((Join-Path $script:templateRoot $Name))) -replace "`r`n", "`n"
    }
    function Get-SfThree {
        param([string]$Key)
        @('start', 'status', 'stop' | ForEach-Object { ".factory/work-types/$Key/$_.ps1" })
    }
    function Invoke-SfApplyPlan {
        <# The target after the bootstrap pull request is merged. #>
        param($Target, $Plan)
        $files = @{}
        foreach ($k in $Target.files.Keys) { $files[$k] = $Target.files[$k] }
        foreach ($f in $Plan.Files) { if ($f.change -eq 'delete') { $files.Remove($f.path) } else { $files[$f.path] = $f.text } }
        New-SfTestTarget -Files $files
    }
    function Get-SfTestProblem {
        <# Get-SfWorkTypeScriptProblem for the registry and the files of a target. #>
        param($Target)
        InModuleScope SoftwareFactory -Parameters @{ t = $Target } {
            param($t)
            $registry = (ConvertFrom-SfWorkTypeRegistry -Json ([string]$t.files['.factory/work-types.json'])).Registry
            @(Get-SfWorkTypeScriptProblem -Registry $registry -Paths ([string[]]@($t.paths)))
        }
    }
    function Get-SfScriptLine {
        <# The Your actions line of the scripts, or nothing. #>
        param($Plan)
        @($Plan.YourActions | Where-Object { $_ -like '*script (.factory/work-types/*' })
    }
    function New-SfOwnPullRequest {
        <# An open bootstrap pull request exactly as the bootstrap made it from this plan. #>
        param($Plan)
        @{
            number = 7; branch = 'factory/bootstrap'; url = 'https://example.com/pull/7'; author = 'contoso-owner'; base = 'main'; headCommit = ('a1' * 20); commitCount = 1; parentInDefault = $true
            files = @($Plan.Files | ForEach-Object { @{ path = $_.path; status = $(if ($_.change -eq 'add') { 'added' } else { 'modified' }); text = $_.text } })
        }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the catalogue names the template of each script' {

    It 'maps each script path of each catalogue entry to work-types/<key>/<name>.ps1' {
        $catalog = $script:catalogText | ConvertFrom-Json -AsHashtable
        $count = 0
        foreach ($entry in $catalog['workTypes']) {
            foreach ($name in 'start', 'status', 'stop') {
                $path = [string]$entry['scripts'][$name]
                $template = InModuleScope SoftwareFactory -Parameters @{ x = $path } { param($x) Get-SfWorkTypeScriptTemplateName -Path $x }
                $template | Should -BeExactly "work-types/$($entry['key'])/$name.ps1" -Because $path
                $count++
            }
        }
        $count | Should -Be (3 * @($catalog['workTypes']).Count)
        $count | Should -BeGreaterThan 0
    }

    It 'gives no template for a path outside .factory/work-types/: <Path>' -ForEach @(
        @{ Path = '.factory/start.ps1' }
        @{ Path = '.factory/module/src/start.ps1' }
        @{ Path = '.factory/work-types/../module/start.ps1' }
        @{ Path = '.factory/work-types/a/b/start.ps1' }
        @{ Path = 'tools/work-types/a/start.ps1' }
        @{ Path = '.factory/work-types/a/start.txt' }
        @{ Path = '.factory/work-types/A/start.ps1' }
        @{ Path = '' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ x = $Path } { param($x) Get-SfWorkTypeScriptTemplateName -Path $x } | Should -BeNullOrEmpty
    }

    It 'every template folder belongs to a catalogue entry, and every template file to one of its scripts' {
        $catalog = $script:catalogText | ConvertFrom-Json -AsHashtable
        $named = @($catalog['workTypes'] | ForEach-Object { $e = $_; 'start', 'status', 'stop' | ForEach-Object { "work-types/$($e['key'])/$_.ps1" } })
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:templateRoot 'work-types') -Recurse -File)
        $files.Count | Should -BeGreaterThan 0
        foreach ($f in $files) {
            $rel = [System.IO.Path]::GetRelativePath($script:templateRoot, $f.FullName) -replace '\\', '/'
            $named | Should -Contain $rel
        }
    }

    It 'Test-SfBootstrapTemplate says yes for a template the factory has, and no for one it has not' {
        InModuleScope SoftwareFactory { Test-SfBootstrapTemplate -Name 'work-types/claude-cloud-builder/start.ps1' } | Should -BeTrue
        InModuleScope SoftwareFactory { Test-SfBootstrapTemplate -Name 'work-types/claude-cloud-reviewer/start.ps1' } | Should -BeTrue
        InModuleScope SoftwareFactory { Test-SfBootstrapTemplate -Name 'work-types/claude-reviewer/start.ps1' } | Should -BeFalse
    }
}

Describe 'the bootstrap writes the scripts of each work type that is on and gets a start record' {

    It 'with -Tools claude, the pull request holds exactly the scripts of the two Claude builders and the two Claude cloud reviewers, with the template text' {
        $plan = Get-SfPlan
        $plan.Stop | Should -BeFalse
        $want = @((Get-SfThree 'claude-code-pc-builder') + (Get-SfThree 'claude-cloud-builder') + (Get-SfThree 'claude-cloud-reviewer') + (Get-SfThree 'claude-cloud-security-reviewer') | Sort-Object)
        Get-SfScriptFiles $plan | Should -Be $want
        foreach ($path in $want) {
            $file = Get-SfPlanFile $plan $path
            $file.change | Should -Be 'add'
            $file.text | Should -BeExactly (Get-SfTemplate ($path -replace '^\.factory/', '')) -Because $path
        }
    }

    It 'writes no script of a work type that is off, even when the factory has its templates' {
        # -Tools claude sets the GitHub Copilot CLI builder off.
        $plan = Get-SfPlan
        foreach ($path in (Get-SfThree 'copilot-cli-pc-builder')) { Get-SfPlanFile $plan $path | Should -BeNullOrEmpty -Because $path }
    }

    It 'writes no script of a work type that gets no start record, even when it has a template' {
        $planted = @('start', 'status', 'stop' | ForEach-Object { "work-types/routines-coordinator/$_.ps1"; "work-types/routine-decider/$_.ps1"; "work-types/claude-security-layer-2-scan/$_.ps1" })
        $plan = Get-SfPlan -Planted $planted
        foreach ($key in 'routines-coordinator', 'routine-decider', 'claude-security-layer-2-scan') {
            foreach ($path in (Get-SfThree $key)) { Get-SfPlanFile $plan $path | Should -BeNullOrEmpty -Because $path }
        }
    }

    It 'writes the scripts of a reviewer and a security reviewer once the factory has their templates' {
        $planted = @('start', 'status', 'stop' | ForEach-Object { "work-types/claude-reviewer/$_.ps1"; "work-types/claude-security-reviewer/$_.ps1" })
        $plan = Get-SfPlan -Planted $planted -Accept 'claude-reviewer', 'claude-security-reviewer'
        foreach ($key in 'claude-reviewer', 'claude-security-reviewer') {
            foreach ($name in 'start', 'status', 'stop') {
                (Get-SfPlanFile $plan ".factory/work-types/$key/$name.ps1").text | Should -BeExactly "# planted work-types/$key/$name.ps1`n"
            }
        }
    }

    It 'writes no script whose template the factory does not have' {
        # The Claude reviewers on the PC (SF-REVIEWER-RULES-CHECKOUT-1).
        $plan = Get-SfPlan -Accept 'claude-reviewer', 'claude-security-reviewer'
        $plan.Stop | Should -BeFalse
        foreach ($key in 'claude-reviewer', 'claude-security-reviewer') {
            foreach ($path in (Get-SfThree $key)) { Get-SfPlanFile $plan $path | Should -BeNullOrEmpty -Because $path }
        }
    }

    It 'a new catalogue entry with its templates needs no code' {
        $catalog = $script:catalogText | ConvertFrom-Json -AsHashtable
        $copy = (@($catalog['workTypes'] | Where-Object { $_['key'] -ceq 'claude-cloud-builder' })[0] | ConvertTo-Json -Depth 10) | ConvertFrom-Json -AsHashtable
        $copy['key'] = 'contoso-cloud-builder'
        $copy['name'] = 'Contoso cloud builder'
        $copy['order'] = 25
        foreach ($name in 'start', 'status', 'stop') { $copy['scripts'][$name] = ".factory/work-types/contoso-cloud-builder/$name.ps1" }
        $catalog['workTypes'] = @($catalog['workTypes']) + @($copy)
        $planted = @('start', 'status', 'stop' | ForEach-Object { "work-types/contoso-cloud-builder/$_.ps1" })
        $plan = Get-SfPlan -Catalog ($catalog | ConvertTo-Json -Depth 10) -Planted $planted
        $plan.Stop | Should -BeFalse
        foreach ($name in 'start', 'status', 'stop') {
            (Get-SfPlanFile $plan ".factory/work-types/contoso-cloud-builder/$name.ps1").text | Should -BeExactly "# planted work-types/contoso-cloud-builder/$name.ps1`n"
        }
    }

    It 'the default risky paths of the planned settings cover each script' {
        $plan = Get-SfPlan
        $settings = Read-SfTargetSettings -Json (Get-SfPlanFile $plan '.factory/settings.json').text
        foreach ($path in (Get-SfScriptFiles $plan)) { Test-SfRiskyPath -Settings $settings -Path $path | Should -BeTrue -Because $path }
    }
}

Describe 'the bootstrap never changes a script the target has' {

    It 'plans nothing and says nothing for a script with the template text' {
        $path = '.factory/work-types/claude-cloud-builder/start.ps1'
        $plan = Get-SfPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# App`n"; $path = (Get-SfTemplate 'work-types/claude-cloud-builder/start.ps1') })
        Get-SfPlanFile $plan $path | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Not -Match 'is not the factory''s start script'
        Get-SfPlanFile $plan '.factory/work-types/claude-cloud-builder/stop.ps1' | Should -Not -BeNullOrEmpty
    }

    It 'plans nothing for a script with another text, and Your actions names it once' {
        $path = '.factory/work-types/claude-code-pc-builder/stop.ps1'
        $plan = Get-SfPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# App`n"; $path = "# mine`n" })
        Get-SfPlanFile $plan $path | Should -BeNullOrEmpty
        $mine = @($plan.YourActions | Where-Object { $_ -ceq "$path is not the factory's stop script of Claude Code builder on the PC. The bootstrap does not change it. Compare it with the template of the factory." })
        $mine.Count | Should -Be 1
        $plan.PullRequest.body | Should -Match ([regex]::Escape("$path is not the factory's stop script"))
    }

    It 'writes a script only at the path the catalogue names, never at a path the registry changed' {
        $first = Get-SfPlan
        $registry = (Get-SfPlanFile $first '.factory/work-types.json').text | ConvertFrom-Json -AsHashtable
        $entry = @($registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-cloud-builder' })
        $entry.Count | Should -Be 1
        $other = '.factory/work-types/claude-cloud-builder/my-start.ps1'
        $entry[0]['scripts']['start'] = $other
        $plan = Get-SfPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# App`n"; '.factory/work-types.json' = ($registry | ConvertTo-Json -Depth 20) })
        $plan.Stop | Should -BeFalse
        Get-SfPlanFile $plan $other | Should -BeNullOrEmpty
        Get-SfPlanFile $plan '.factory/work-types/claude-cloud-builder/start.ps1' | Should -BeNullOrEmpty
        Get-SfPlanFile $plan '.factory/work-types/claude-cloud-builder/status.ps1' | Should -Not -BeNullOrEmpty
        Get-SfPlanFile $plan '.factory/work-types/claude-cloud-builder/stop.ps1' | Should -Not -BeNullOrEmpty
        # The script check names the start script the target does not have.
        (Get-SfScriptLine $plan) -join "`n" | Should -Match ([regex]::Escape("no start script ($other)"))
    }

    It 'writes no script at a path the registry changed to the path of another template' {
        # The path names a template the factory has (the Copilot cloud
        # agent's, which is off here), so only the catalogue rule keeps the
        # bootstrap from writing it (a mutation of the rule survived without
        # this case: the other changed path has no template at all).
        $first = Get-SfPlan
        $registry = (Get-SfPlanFile $first '.factory/work-types.json').text | ConvertFrom-Json -AsHashtable
        $entry = @($registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-cloud-builder' })[0]
        $other = '.factory/work-types/copilot-coding-agent/start.ps1'
        $entry['scripts']['start'] = $other
        $plan = Get-SfPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# App`n"; '.factory/work-types.json' = ($registry | ConvertTo-Json -Depth 20) })
        $plan.Stop | Should -BeFalse
        Get-SfPlanFile $plan $other | Should -BeNullOrEmpty
        Get-SfPlanFile $plan '.factory/work-types/claude-cloud-builder/stop.ps1' | Should -Not -BeNullOrEmpty
    }

    It 'writes no script for an entry of the target''s registry that the catalogue does not have' {
        $first = Get-SfPlan
        $registry = (Get-SfPlanFile $first '.factory/work-types.json').text | ConvertFrom-Json -AsHashtable
        $entry = @($registry['workTypes'] | Where-Object { $_['key'] -ceq 'claude-cloud-builder' })[0]
        $entry['key'] = 'contoso-builder'
        foreach ($name in 'start', 'status', 'stop') { $entry['scripts'][$name] = ".factory/work-types/contoso-builder/$name.ps1" }
        $plan = Get-SfPlan -Target (New-SfTestTarget -Files @{ 'README.md' = "# App`n"; '.factory/work-types.json' = ($registry | ConvertTo-Json -Depth 20) }) -Planted @('start', 'status', 'stop' | ForEach-Object { "work-types/contoso-builder/$_.ps1" })
        $plan.Stop | Should -BeFalse
        foreach ($path in (Get-SfThree 'contoso-builder')) { Get-SfPlanFile $plan $path | Should -BeNullOrEmpty -Because $path }
    }
}

Describe 'after the pull request, the script check and Your actions' {

    It 'finds no problem for the plan''s own registry when each work type has its templates, and the line is gone' {
        $target = New-SfTestTarget
        $plan = Get-SfPlan -Target $target
        @(Get-SfScriptLine $plan).Count | Should -Be 0
        @(Get-SfTestProblem (Invoke-SfApplyPlan $target $plan)).Count | Should -Be 0
    }

    It 'names only the scripts that no template covers, with the true first sentence' {
        $target = New-SfTestTarget
        $plan = Get-SfPlan -Target $target -Accept 'claude-reviewer', 'claude-security-reviewer'
        $line = @(Get-SfScriptLine $plan)
        $line.Count | Should -Be 1
        $line[0] | Should -Match '^The target and the bootstrap pull request do not hold these scripts\. '
        $line[0] | Should -Match 'Claude reviewer is on\. The target has no start script'
        $line[0] | Should -Match 'Claude security reviewer is on\.'
        $line[0] | Should -Not -Match 'claude-code-pc-builder|claude-cloud-'
        $line[0] | Should -Match 'A work type with no start script starts no worker\.$'
        $after = @(Get-SfTestProblem (Invoke-SfApplyPlan $target $plan))
        @($after | ForEach-Object WorkType | Sort-Object -Unique) | Should -Be @('claude-reviewer', 'claude-security-reviewer')
    }

    It 'with an own bootstrap pull request open, the line does not name the scripts that pull request holds' {
        $first = Get-SfPlan -Accept 'claude-reviewer', 'claude-security-reviewer'
        $target = New-SfTestTarget
        $target.openBootstrapPullRequest = New-SfOwnPullRequest $first
        $plan = Get-SfPlan -Target $target -Accept 'claude-reviewer', 'claude-security-reviewer'
        $plan.Stop | Should -BeFalse
        $plan.Files | Should -BeNullOrEmpty
        $line = @(Get-SfScriptLine $plan) -join "`n"
        $line | Should -Not -Match 'claude-code-pc-builder|claude-cloud-'
        $line | Should -Match 'Claude reviewer is on\.'
    }
}

Describe 'a second run, and a run that stopped on the way' {

    It 'a second run on the merged pull request plans no script and no pull request' {
        $target = New-SfTestTarget
        $after = Invoke-SfApplyPlan $target (Get-SfPlan -Target $target)
        $second = Get-SfPlan -Target $after
        $second.Stop | Should -BeFalse
        @($second.Files).Count | Should -Be 0
        $second.PullRequest | Should -BeNullOrEmpty
        ($second.YourActions -join "`n") | Should -Not -Match 'is not the factory''s'
    }

    It 'a run that stopped after it pushed the branch writes nothing, and the run after the branch is gone writes the same scripts' {
        $target = New-SfTestTarget
        $first = Get-SfPlan -Target $target
        $target.bootstrapBranches = @(@{ name = 'factory/bootstrap'; commit = 'c' * 40; history = 'not-in-default'; reason = '' })
        $stopped = Get-SfPlan -Target $target
        $stopped.Files | Should -BeNullOrEmpty
        $stopped.PullRequest | Should -BeNullOrEmpty
        ($stopped.YourActions -join "`n") | Should -Match 'Delete the branch'
        # No pull request holds the scripts while the branch is in the way,
        # so the line names them.
        (Get-SfScriptLine $stopped) -join "`n" | Should -Match ([regex]::Escape('Claude cloud builder is on. The target has no start script'))
        $target.bootstrapBranches = @()
        $again = Get-SfPlan -Target $target
        Get-SfScriptFiles $again | Should -Be (Get-SfScriptFiles $first)
    }

    It 'a run that stopped after it opened the pull request opens no second one, and vouches for the first' {
        $first = Get-SfPlan
        $target = New-SfTestTarget
        $target.openBootstrapPullRequest = New-SfOwnPullRequest $first
        $plan = Get-SfPlan -Target $target
        $plan.Stop | Should -BeFalse
        $plan.PullRequest | Should -BeNullOrEmpty
        ($plan.YourActions -join "`n") | Should -Match 'Merge the bootstrap pull request #7'
    }

    It 'an open pull request that lacks a planned script is not vouched for' {
        $first = Get-SfPlan
        $pr = New-SfOwnPullRequest $first
        $pr.files = @($pr.files | Where-Object { $_.path -cne '.factory/work-types/claude-cloud-builder/start.ps1' })
        $target = New-SfTestTarget
        $target.openBootstrapPullRequest = $pr
        $plan = Get-SfPlan -Target $target
        $plan.Stop | Should -BeTrue
        ($plan.StopReasons -join ' ') | Should -Match ([regex]::Escape('lacks files the bootstrap plans: .factory/work-types/claude-cloud-builder/start.ps1'))
    }
}

Describe 'the scripts of the Copilot cloud agent keep the gate of the Copilot start' {

    It 'with no read of the environment, no script of the Copilot cloud agent, and the other work types get theirs' {
        $plan = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfTestTarget); tl = $script:allTools } {
            # SF-WORKTYPE-STARTER-SET-1: the owner accepts each work type that
            # the starter set leaves off and this case needs.
            param($t, $tl) New-SfBootstrapPlan -Target $t -Tools $tl -Owner @{ tools = 'both'; acceptUnproven = @('routines-coordinator', 'claude-code-pc-builder', 'copilot-cli-pc-builder', 'copilot-coding-agent', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') } -CopilotStart $null
        }
        $plan.Stop | Should -BeFalse
        foreach ($path in (Get-SfThree 'copilot-coding-agent')) { Get-SfPlanFile $plan $path | Should -BeNullOrEmpty -Because $path }
        $want = @((Get-SfThree 'claude-code-pc-builder') + (Get-SfThree 'copilot-cli-pc-builder') + (Get-SfThree 'claude-cloud-builder') + (Get-SfThree 'claude-cloud-reviewer') + (Get-SfThree 'claude-cloud-security-reviewer') | Sort-Object)
        Get-SfScriptFiles $plan | Should -Be $want
    }
}
