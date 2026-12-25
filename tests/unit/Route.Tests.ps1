#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ROUTE-1: the coordinator routes a job at Ready that has no work type
# label (design section 7, How the coordinator routes a job; section 4, the
# item file's Paths and Needs lines). Get-SfJobRouting is pure: it takes the
# job ticket, its item file as read from the default branch, the settings
# file, the registry and the running counts, and gives the one routing
# answer. A fact it cannot read is Not known, never a guess (hard rule 13).
#
# SF-ROUTE-NOT-BUILT-1 (folded in): a job that only not-built work types can
# take says the factory cannot build it, and does not wait for the owner.
#
# The registries go through the factory's reader, and the settings through
# Read-SfTargetSettings: every test document is one the factory accepts.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:registryText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/work-types.json'))
    $script:settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:settings = InModuleScope SoftwareFactory -Parameters @{ t = $script:settingsText } { param($t) Read-SfTargetSettings -Json $t }
    $script:itemPath = 'docs/backlog/sf-demo-1-a-demo-item.md'
    $script:badPath = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.'

    # The keys of the sample registry. A key is data, never a word in a sentence.
    $script:pcClaude = 'claude-code-pc-builder'
    $script:pcCopilot = 'copilot-cli-pc-builder'
    $script:agent = 'copilot-coding-agent'
    $script:cloud = 'claude-cloud-builder'

    function New-SfRegistry {
        <# The sample registry with changes @{ '<key>' = @{ field = value } }, through the reader. #>
        param([hashtable]$Changes = @{})
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        foreach ($k in $Changes.Keys) {
            $entry = @($doc.workTypes | Where-Object { $_.key -eq $k })
            if ($entry.Count -ne 1) { throw "The test data has no single entry '$k'." }
            foreach ($field in $Changes[$k].Keys) { $entry[0][$field] = $Changes[$k][$field] }
            if ($entry[0].proof -eq 'not-built') { $entry[0].Remove('measuredBy') }
        }
        $r = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 10) } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        if ($r.Result -ne 'ok') { throw "The test registry is not accepted: $($r.Reason)" }
        $r.Registry
    }
    $script:registry = New-SfRegistry

    function New-SfItemText {
        <# An item file with a Paths line and a Needs line, unless left out. #>
        # [object], not [string]: a [string] parameter turns $null into ''.
        # The default paths are outside every risky pattern's literal head: an
        # entry under src/ is risky with the sample's src/**/external/**
        # (re-review of SF-ROUTE-1).
        param([AllowNull()][object]$Paths = 'docs/demo.md, tests/unit/Get-Demo.Tests.ps1', [AllowNull()][object]$Needs = 'none', [string]$Extra = '')
        $lines = @('# SF-DEMO-1: a demo item', '', '**OPEN.** Filed 2026-11-29. Kind: code.', '')
        if ($null -ne $Paths) { $lines += "> **Paths** | $Paths |" }
        if ($null -ne $Needs) { $lines += "> **Needs** | $Needs |" }
        if ($Extra) { $lines += $Extra }
        $lines += @('', '## What it must prove', '', '- A test.')
        $lines -join "`n"
    }
    function New-SfIssue {
        param([string[]]$Labels = @('factory:ready', 'scope:one-job', 'complexity:simple'), [AllowNull()][string]$Body = "The item file is $script:itemPath.")
        @{ number = 7; title = 'SF-DEMO-1: a demo item'; body = $Body; labels = @($Labels | ForEach-Object { @{ name = $_ } }) }
    }
    function Get-SfRoute {
        param(
            $Issue = (New-SfIssue),
            $ItemFile = @{ path = $script:itemPath; found = $true; text = (New-SfItemText) },
            $Settings = $script:settings,
            $Registry = $script:registry,
            [hashtable]$Running = @{}
        )
        InModuleScope SoftwareFactory -Parameters @{ i = $Issue; f = $ItemFile; s = $Settings; r = $Registry; n = $Running } {
            param($i, $f, $s, $r, $n) Get-SfJobRouting -Issue $i -ItemFile $f -Settings $s -Registry $r -Running $n
        }
    }
    function Select-SfType {
        param($Registry, [hashtable]$Job, $Settings = $script:settings)
        InModuleScope SoftwareFactory -Parameters @{ r = $Registry; j = $Job; s = $Settings } { param($r, $j, $s) Select-SfWorkType -Registry $r -Job $j -Settings $s }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the item file lines that routing reads (Get-SfItemRouteLine)' {

    It 'reads the one line of a kind, with its value trimmed' {
        $text = New-SfItemText -Paths ' a.ps1, b.ps1 ' -Needs 'pc-tools'
        $p = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) Get-SfItemRouteLine -Text $t -Name 'Paths' }
        $p.found | Should -BeTrue
        $p.value | Should -BeExactly 'a.ps1, b.ps1'
        $n = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) Get-SfItemRouteLine -Text $t -Name 'Needs' }
        $n.value | Should -BeExactly 'pc-tools'
    }

    It 'gives found false with no line, and $null for two lines of one kind' {
        $none = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfItemText -Needs $null) } { param($t) Get-SfItemRouteLine -Text $t -Name 'Needs' }
        $none.found | Should -BeFalse
        $two = InModuleScope SoftwareFactory -Parameters @{ t = (New-SfItemText -Extra '> **Needs** | pc-tools |') } { param($t) Get-SfItemRouteLine -Text $t -Name 'Needs' }
        $two | Should -BeNullOrEmpty
    }

    It 'does not read a line inside a fenced code block: that is an example' {
        $fence = '```'
        $text = New-SfItemText -Needs $null -Extra "$fence`n> **Needs** | pc-tools |`n$fence"
        $r = InModuleScope SoftwareFactory -Parameters @{ t = $text } { param($t) Get-SfItemRouteLine -Text $t -Name 'Needs' }
        $r.found | Should -BeFalse
    }
}

Describe 'routing a ready job: each kind of builder (Get-SfJobRouting)' {

    It 'a simple job with no risky path and no needs goes to the first cloud builder in the routing order' {
        $r = Get-SfRoute -Issue (New-SfIssue -Labels @('factory:ready', 'scope:one-job', 'complexity:simple'))
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:agent
        $r.needsOwner | Should -BeFalse
        $r.reason | Should -BeLike '*takes the job.*'
    }

    It 'with the first cloud builder off, a simple job goes to the next one' {
        $reg = New-SfRegistry @{ $script:agent = @{ on = $false }; $script:cloud = @{ ownerAcceptsUnproven = $true } }
        (Get-SfRoute -Registry $reg).workType | Should -Be $script:cloud
    }

    It 'a complex job goes to the PC builder while the Claude cloud builder is not usable' {
        $r = Get-SfRoute -Issue (New-SfIssue -Labels @('factory:ready', 'scope:one-job', 'complexity:complex'))
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:pcClaude
    }

    # SF-ROUTE-BUILDER-HOST-1: the sample settings let a complex job run on
    # the PC and in Anthropic's cloud.
    It 'a complex job goes to the Claude cloud builder when the owner accepts it' {
        $reg = New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true } }
        $r = Get-SfRoute -Registry $reg -Issue (New-SfIssue -Labels @('factory:ready', 'scope:one-job', 'complexity:complex'))
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:cloud
    }

    It 'a job on a risky path goes to the Claude cloud builder when the owner accepts it, never to the Copilot coding agent' {
        $reg = New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true } }
        $text = New-SfItemText -Paths 'docs/a.md, src/SoftwareFactory/Private/external/X.ps1'
        $r = Get-SfRoute -Registry $reg -ItemFile @{ path = $script:itemPath; found = $true; text = $text }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:cloud
    }

    It 'a job whose Needs line says <Need> goes to the PC builder' -ForEach @(@{ Need = 'pc-tools' }, @{ Need = 'local-suite' }, @{ Need = 'pc-tools, local-suite' }) {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Needs $Need) }
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a path on a risky path of the settings file sends the job to the PC builder' {
        $text = New-SfItemText -Paths 'docs/a.md, src/SoftwareFactory/Private/external/X.ps1'
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = $text }
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a path on a layer-2 scan path is risky too (the guard''s one classifier)' {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths 'infra/main.bicep') }
        $r.workType | Should -Be $script:pcClaude
    }

    # Review of SF-ROUTE-1 (MUST FIX): each form below chose the cloud
    # builder for a risky job before the fix.
    It 'a risky path in one pair of backticks is read as that path, and sends the job to the PC builder' {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths 'docs/a.md, `.github/workflows/ci.yml`') }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a plain path in one pair of backticks is still a plain path: the cloud builder takes the job' {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths '`docs/demo.md`') }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:agent
    }

    It 'a folder <Folder> that holds a risky path sends the job to the PC builder' -ForEach @(@{ Folder = 'infra' }, @{ Folder = '.github' }, @{ Folder = 'infra/' }, @{ Folder = '`.github/`' }) {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "docs/a.md, $Folder") }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a file on a risky pattern that matches that file only (not a path under it) sends the job to the PC builder' {
        # Mutation R09 (review round 1): with only "<path>/x" checked, a file
        # on a pattern with * matched nothing. The pattern here matches the
        # file and no path under it.
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        $doc.risk.securityPassPaths = @('src/*.secret.ps1')
        $doc.risk.layer2ScanPaths = @()
        $own = InModuleScope SoftwareFactory -Parameters @{ t = ($doc | ConvertTo-Json -Depth 10) } { param($t) Read-SfTargetSettings -Json $t }
        $file = InModuleScope SoftwareFactory -Parameters @{ s = $own } { param($s) @((Test-SfRiskyPath -Settings $s -Path 'src/a.secret.ps1'), (Test-SfRiskyPath -Settings $s -Path 'src/a.secret.ps1/x')) }
        $file | Should -Be @($true, $false) -Because 'the test data must hold a pattern that matches the file and not a path under it'
        $r = Get-SfRoute -Settings $own -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths 'docs/a.md, src/a.secret.ps1') }
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a folder <Folder> with no risky path under it does not make the job risky' -ForEach @(@{ Folder = 'docs' }, @{ Folder = 'docs/backlog' }, @{ Folder = 'docs/backlog/' }) {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "tests/unit/Get-Demo.Tests.ps1, $Folder") }
        $r.workType | Should -Be $script:agent
    }

    # Re-review of SF-ROUTE-1 (MUST FIX): "<entry>/x" catches only a risky
    # pattern that starts directly under the folder. The sample's
    # src/**/external/** lies deeper under src, src/SoftwareFactory and
    # src/SoftwareFactory/Private, and each chose the cloud builder.
    It 'the folder <Folder> above a risky pattern sends the job to the PC builder' -ForEach @(
        @{ Folder = 'src' }, @{ Folder = 'src/SoftwareFactory' }, @{ Folder = 'src/SoftwareFactory/Private' }, @{ Folder = 'SRC/softwarefactory' }
    ) {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "docs/a.md, $Folder") }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:pcClaude
    }

    It 'the folder <Folder> under the literal head of a pattern that goes on with a pattern character sends the job to the PC builder' -ForEach @(
        @{ Folder = 'infra'; Pattern = 'infra/*.bicep' }
        @{ Folder = 'infra/modules'; Pattern = 'infra/*/main.bicep' }
        @{ Folder = 'config/app'; Pattern = 'config/**/secret.json' }
    ) {
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        $doc.risk.securityPassPaths = @($Pattern)
        $doc.risk.layer2ScanPaths = @()
        $own = InModuleScope SoftwareFactory -Parameters @{ t = ($doc | ConvertTo-Json -Depth 10) } { param($t) Read-SfTargetSettings -Json $t }
        $plainMiss = InModuleScope SoftwareFactory -Parameters @{ s = $own; f = $Folder } { param($s, $f) (Test-SfRiskyPath -Settings $s -Path $f) -or (Test-SfRiskyPath -Settings $s -Path "$f/x") }
        $plainMiss | Should -BeFalse -Because 'the test data must hold a folder that the path and <path>/x checks miss'
        $r = Get-SfRoute -Settings $own -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "docs/a.md, $Folder") }
        $r.workType | Should -Be $script:pcClaude
    }

    # Mutations S01, S03 and S09 (re-review): each rule needs a case only it
    # decides. Rule (a) has no such case: (b), (c) or (d) also decides every
    # entry that (a) decides, so removing (a) alone is an equivalent mutation
    # (second re-review). Its case stays as a route check.
    It 'rule <Rule> makes <Entry> risky with <Pattern>' -ForEach @(
        @{ Rule = '(a) (also (b)), the entry on a pattern with no pattern character'; Entry = 'infra/main.bicep'; Pattern = 'infra' }
        @{ Rule = '(c), a folder above the literal head'; Entry = 'config'; Pattern = 'config/app/*.json' }
        @{ Rule = '(c) with case ignored'; Entry = 'Config'; Pattern = 'config/app/*.json' }
        @{ Rule = '(d) with case ignored'; Entry = 'CONFIG/APP/sub'; Pattern = 'config/app/*.json' }
    ) {
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        $doc.risk.securityPassPaths = @($Pattern)
        $doc.risk.layer2ScanPaths = @()
        $own = InModuleScope SoftwareFactory -Parameters @{ t = ($doc | ConvertTo-Json -Depth 10) } { param($t) Read-SfTargetSettings -Json $t }
        $r = Get-SfRoute -Settings $own -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "docs/a.md, $Entry") }
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a folder beside the literal head of a pattern is not risky: <Folder> with <Pattern>' -ForEach @(
        @{ Folder = 'infrastructure'; Pattern = 'infra/*.bicep' }
        @{ Folder = 'config/other/x.json'; Pattern = 'config/app/*.json' }
    ) {
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        $doc.risk.securityPassPaths = @($Pattern)
        $doc.risk.layer2ScanPaths = @()
        $own = InModuleScope SoftwareFactory -Parameters @{ t = ($doc | ConvertTo-Json -Depth 10) } { param($t) Read-SfTargetSettings -Json $t }
        $r = Get-SfRoute -Settings $own -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "docs/a.md, $Folder") }
        $r.workType | Should -Be $script:agent
    }

    It 'a pattern with no literal head (<Pattern>) makes every entry risky: strict, as the design says' -ForEach @(@{ Pattern = '**/secrets/**' }, @{ Pattern = '*.pem' }) {
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        $doc.risk.securityPassPaths = @($Pattern)
        $doc.risk.layer2ScanPaths = @()
        $own = InModuleScope SoftwareFactory -Parameters @{ t = ($doc | ConvertTo-Json -Depth 10) } { param($t) Read-SfTargetSettings -Json $t }
        $r = Get-SfRoute -Settings $own -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths 'docs') }
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a risk label on the job ticket sends the job to the PC builder, with no Paths line needed' {
        $r = Get-SfRoute -Issue (New-SfIssue -Labels @('factory:ready', 'scope:one-job', 'complexity:simple', 'risk:src')) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $null) }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a risk label sends the job to the PC builder even when the Paths line names no risky path' {
        $r = Get-SfRoute -Issue (New-SfIssue -Labels @('factory:ready', 'scope:one-job', 'complexity:simple', 'risk:src'))
        $r.workType | Should -Be $script:pcClaude
    }

    It 'the PC builders at their shared limit: the job waits and does not go to another type' {
        $r = Get-SfRoute -Issue (New-SfIssue -Labels @('factory:ready', 'scope:one-job', 'complexity:complex')) -Running @{ $script:pcClaude = [long]3; $script:pcCopilot = [long]1 }
        $r.result | Should -Be 'waits'
        $r.workType | Should -BeNullOrEmpty
        $r.needsOwner | Should -BeFalse
        $r.reason | Should -BeLike 'The job waits for the Claude Code builder on the PC. The limit is 4, and 4 run.*'
    }
}

Describe 'routing a ready job: the three job facts (SF-JOB-FACTS-1)' {
    # Design section 4, The job facts, and section 7, How the coordinator
    # routes a job: the scope, the risk and the complexity, and the places
    # that the setting complexity allows for each complexity.

    BeforeAll {
        function New-SfSettingsWith {
            <# The sample settings with the complexity field changed, through the reader. #>
            param([hashtable]$Complexity)
            $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
            $doc['complexity'] = $Complexity
            InModuleScope SoftwareFactory -Parameters @{ t = ($doc | ConvertTo-Json -Depth 10) } { param($t) Read-SfTargetSettings -Json $t }
        }
        $script:labelsOf = @{
            'simple'  = @('factory:ready', 'scope:one-job', 'complexity:simple')
            'complex' = @('factory:ready', 'scope:one-job', 'complexity:complex')
        }
    }

    It 'a feature goes to no builder: the job waits for the owner, and routing reads no other fact' {
        # No complexity label, no Paths line and no Needs line: none of them
        # is read for a feature.
        $r = Get-SfRoute -Issue (New-SfIssue -Labels @('factory:ready', 'scope:feature')) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $null -Needs $null) }
        $r.result | Should -Be 'waits'
        $r.workType | Should -BeNullOrEmpty
        $r.needsOwner | Should -BeTrue
        $r.reason | Should -BeExactly 'The job waits for the owner. The job is a feature that needs a design. The factory cannot write the design or split a feature yet.'
    }

    It 'a feature waits for the owner even with every cloud builder usable and a complexity label' {
        $reg = New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true } }
        $r = Get-SfRoute -Registry $reg -Issue (New-SfIssue -Labels @('factory:ready', 'scope:feature', 'complexity:simple'))
        $r.result | Should -Be 'waits'
        $r.needsOwner | Should -BeTrue
    }

    # SF-ROUTE-BUILDER-HOST-1: the default lets a complex job run on the PC
    # and in Anthropic's cloud, never on a GitHub-hosted runner.
    It 'the default places: a <Complexity> job goes to <Want> (Claude cloud builder accepted: <Accept>)' -ForEach @(
        @{ Complexity = 'simple'; Accept = $false; Want = 'copilot-coding-agent' }
        @{ Complexity = 'simple'; Accept = $true; Want = 'copilot-coding-agent' }
        @{ Complexity = 'complex'; Accept = $false; Want = 'claude-code-pc-builder' }
        @{ Complexity = 'complex'; Accept = $true; Want = 'claude-cloud-builder' }
    ) {
        $own = New-SfSettingsWith @{}
        @($own.complexity.complex.runsOn) | Should -Be @('pc', 'anthropic-cloud')
        $reg = if ($Accept) { New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true } } } else { $script:registry }
        (Get-SfRoute -Settings $own -Registry $reg -Issue (New-SfIssue -Labels $script:labelsOf[$Complexity])).workType | Should -Be $Want
    }

    It 'the setting complexity is the routing map: a complex job that may run on a GitHub-hosted runner goes to the Copilot coding agent' {
        $own = New-SfSettingsWith @{ complex = @{ runsOn = @('pc', 'github-hosted-runner') } }
        $r = Get-SfRoute -Settings $own -Issue (New-SfIssue -Labels $script:labelsOf['complex'])
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:agent
    }

    It 'a simple job that may run only on the PC goes to the PC builder, with both cloud builders usable' {
        $reg = New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true } }
        $own = New-SfSettingsWith @{ simple = @{ runsOn = @('pc') } }
        (Get-SfRoute -Settings $own -Registry $reg -Issue (New-SfIssue -Labels $script:labelsOf['simple'])).workType | Should -Be $script:pcClaude
    }

    It 'a simple job that may not run on a GitHub-hosted runner goes to the Claude cloud builder' {
        $reg = New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true } }
        $own = New-SfSettingsWith @{ simple = @{ runsOn = @('anthropic-cloud', 'pc') } }
        (Get-SfRoute -Settings $own -Registry $reg -Issue (New-SfIssue -Labels $script:labelsOf['simple'])).workType | Should -Be $script:cloud
    }

    # The places of the setting do not decide where a risky job goes. The
    # code does (SF-ROUTE-BUILDER-HOST-1, SF-RISKY-PC-ONLY-1): only a builder
    # on the PC or in Anthropic's cloud, whatever canDo says. The Copilot
    # coding agent is first in order and the places allow it here.
    It 'a risky complex job whose places allow every host goes to the PC builder while the Claude cloud builder is not usable, never to the Copilot coding agent' {
        $own = New-SfSettingsWith @{ complex = @{ runsOn = @('github-hosted-runner', 'anthropic-cloud', 'pc') } }
        $r = Get-SfRoute -Settings $own -Issue (New-SfIssue -Labels ($script:labelsOf['complex'] + 'risk:risky'))
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a risky complex job whose places allow every host goes to the Claude cloud builder when the owner accepts it' {
        $reg = New-SfRegistry @{ $script:cloud = @{ ownerAcceptsUnproven = $true } }
        $own = New-SfSettingsWith @{ complex = @{ runsOn = @('github-hosted-runner', 'anthropic-cloud', 'pc') } }
        $r = Get-SfRoute -Settings $own -Registry $reg -Issue (New-SfIssue -Labels ($script:labelsOf['complex'] + 'risk:risky'))
        $r.workType | Should -Be $script:cloud
    }

    It 'a risky job and a Copilot coding agent that lists risky-path: the agent never gets it, and with no builder on the PC or in Anthropic''s cloud the job waits for the owner' {
        # Every other builder is taken out: a builder that is off still counts
        # as one that can take the job, and the reason would name it.
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -notin @($script:cloud, $script:pcClaude, $script:pcCopilot) })
        $entry = @($doc.workTypes | Where-Object { $_.key -eq $script:agent })[0]
        $entry.canDo = @('risky-path'); $entry.proof = 'proven'
        $read = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 10) } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        $read.Result | Should -Be 'ok'
        $reg = $read.Registry
        $own = New-SfSettingsWith @{ simple = @{ runsOn = @('github-hosted-runner', 'anthropic-cloud', 'pc') } }
        $r = Get-SfRoute -Settings $own -Registry $reg -Issue (New-SfIssue -Labels ($script:labelsOf['simple'] + 'risk:risky'))
        $r.result | Should -Be 'waits'
        $r.needsOwner | Should -BeTrue
        $r.workType | Should -BeNullOrEmpty
        $r.reason | Should -BeExactly 'The job waits for the owner. A risky job runs only on the owner''s PC or in Anthropic''s cloud. No work type there can take it.'
        # The same job with no risk: the agent takes it.
        (Get-SfRoute -Settings $own -Registry $reg -Issue (New-SfIssue -Labels $script:labelsOf['simple'])).workType | Should -Be $script:agent
    }

    It 'builders can take the job, but none runs on an allowed place: the job waits for the owner, and the reason names the places' {
        $own = New-SfSettingsWith @{ complex = @{ runsOn = @('github-hosted-runner') } }
        # The job is risky, so the builders on the PC and in Anthropic's cloud
        # stay. The places allow only a GitHub-hosted runner, so the places
        # filter then takes out each of them. The reason names the places.
        $r = Get-SfRoute -Settings $own -Issue (New-SfIssue -Labels ($script:labelsOf['complex'] + 'risk:risky'))
        $r.result | Should -Be 'waits'
        $r.needsOwner | Should -BeTrue
        $r.workType | Should -BeNullOrEmpty
        $r.reason | Should -BeExactly 'The job waits for the owner. The settings file lets a complex job run only on a GitHub-hosted runner. No work type there can take it.'
    }

    It 'the reason names each place of the list: two places, and a job that needs a PC tool' {
        # Only the PC builders can take a job that needs a PC tool, and the
        # places leave the PC out.
        $own = New-SfSettingsWith @{ simple = @{ runsOn = @('github-hosted-runner', 'anthropic-cloud') } }
        $r = Get-SfRoute -Settings $own -Issue (New-SfIssue -Labels $script:labelsOf['simple']) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Needs 'pc-tools') }
        $r.result | Should -Be 'waits'
        $r.needsOwner | Should -BeTrue
        $r.reason | Should -BeExactly 'The job waits for the owner. The settings file lets a simple job run only on a GitHub-hosted runner or in Anthropic''s cloud. No work type there can take it.'
    }

    It 'the reason names each place of the list: the PC, in a registry with no PC builder' {
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        $doc.workTypes = @($doc.workTypes | Where-Object { $_.runsOn -ne 'pc' -or @($_.roles) -notcontains 'builder' })
        $read = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 10) } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        $read.Result | Should -Be 'ok'
        $own = New-SfSettingsWith @{ simple = @{ runsOn = @('pc') } }
        $r = Get-SfRoute -Settings $own -Registry $read.Registry -Issue (New-SfIssue -Labels $script:labelsOf['simple'])
        $r.result | Should -Be 'waits'
        $r.reason | Should -BeExactly 'The job waits for the owner. The settings file lets a simple job run only on the owner''s PC. No work type there can take it.'
    }

    It 'a risk:risky label makes the job risky: the decider raised it, and the PC builder takes the job' {
        $r = Get-SfRoute -Issue (New-SfIssue -Labels ($script:labelsOf['simple'] + 'risk:risky'))
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:pcClaude
    }

    It 'no risk label on a job whose Paths line names a risky path: the rules make it risky, a label never lowers it' {
        $text = New-SfItemText -Paths 'docs/a.md, .github/workflows/ci.yml'
        $r = Get-SfRoute -Issue (New-SfIssue -Labels $script:labelsOf['simple']) -ItemFile @{ path = $script:itemPath; found = $true; text = $text }
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a label risk:normal is no answer that lowers the risk: it counts as a risk label, so the job is risky' {
        # Design section 4: no label says normal. Any risk: label makes a
        # job risky, so a hand-written risk:normal can only raise the risk.
        $r = Get-SfRoute -Issue (New-SfIssue -Labels ($script:labelsOf['simple'] + 'risk:normal'))
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a risk label with no settings file: the places of the complexity are Not known' {
        $r = Get-SfRoute -Settings $null -Issue (New-SfIssue -Labels ($script:labelsOf['simple'] + 'risk:risky'))
        $r.result | Should -Be 'not-known'
        $r.needsOwner | Should -BeTrue
        $r.reason | Should -BeExactly 'Not known: the factory could not read the settings file, so the places of each complexity are not known. The job waits for the owner.'
    }
}

Describe 'the job facts given to Select-SfWorkType (SF-JOB-FACTS-1)' {

    It 'gives not-known for <What>' -ForEach @(
        @{ What = 'no scope'; Job = @{ complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Want = 'Not known: the job has no scope, one job or a feature. The job waits for the owner.' }
        @{ What = 'a scope outside the two'; Job = @{ scope = 'epic'; complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Want = 'Not known: the job has no scope, one job or a feature. The job waits for the owner.' }
        @{ What = 'a scope in other case'; Job = @{ scope = 'One-Job'; complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Want = 'Not known: the job has no scope, one job or a feature. The job waits for the owner.' }
        @{ What = 'no complexity'; Job = @{ scope = 'one-job'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Want = 'Not known: the job has no complexity, simple or complex. The job waits for the owner.' }
        @{ What = 'a complexity outside the two'; Job = @{ scope = 'one-job'; complexity = 'medium'; risky = $false; needsPcTool = $false; needsLocalSuite = $false }; Want = 'Not known: the job has no complexity, simple or complex. The job waits for the owner.' }
        @{ What = 'no risk answer'; Job = @{ scope = 'one-job'; complexity = 'simple'; needsPcTool = $false; needsLocalSuite = $false }; Want = 'Not known: whether the job is risky is not known. The job waits for the owner.' }
        @{ What = 'a risk answer that is text'; Job = @{ scope = 'one-job'; complexity = 'simple'; risky = 'no'; needsPcTool = $false; needsLocalSuite = $false }; Want = 'Not known: whether the job is risky is not known. The job waits for the owner.' }
    ) {
        $r = Select-SfType $script:registry $Job
        $r.Result | Should -Be 'not-known'
        $r.WorkType | Should -BeNullOrEmpty
        $r.NeedsOwner | Should -BeTrue
        $r.Reason | Should -BeExactly $Want
    }

    It 'gives not-known for settings that did not come through Read-SfTargetSettings: <What>' -ForEach @(
        @{ What = 'no settings'; Settings = $null }
        @{ What = 'a hashtable'; Settings = @{ complexity = @{ simple = @{ runsOn = @('pc') } } } }
    ) {
        $r = Select-SfType $script:registry @{ scope = 'one-job'; complexity = 'simple'; risky = $false; needsPcTool = $false; needsLocalSuite = $false } -Settings $Settings
        $r.Result | Should -Be 'not-known'
        $r.Reason | Should -BeExactly 'Not known: the factory could not read the settings file, so the places of each complexity are not known. The job waits for the owner.'
    }

    It 'gives not-known when the settings hold no places for the job''s complexity' {
        $s = InModuleScope SoftwareFactory -Parameters @{ t = $script:settingsText } { param($t) Read-SfTargetSettings -Json $t }
        $s.complexity.complex.runsOn = @()
        $r = Select-SfType $script:registry @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $false; needsLocalSuite = $false } -Settings $s
        $r.Result | Should -Be 'not-known'
        $r.Reason | Should -BeExactly 'Not known: the settings file does not say where a builder of a complex job may run. The job waits for the owner.'
    }

    It 'a feature waits for the owner before the settings are read' {
        $r = Select-SfType $script:registry @{ scope = 'feature' } -Settings $null
        $r.Result | Should -Be 'waits'
        $r.NeedsOwner | Should -BeTrue
    }
}

Describe 'routing a ready job: the floor of risky paths (SF-RISKY-FLOOR-1)' {
    # Design section 7, How the coordinator routes a job: routing uses the
    # guard's floor of risky paths. The settings here list no risky path, so
    # only the floor can make a job risky.

    BeforeAll {
        $doc = $script:settingsText | ConvertFrom-Json -AsHashtable
        $doc.risk.securityPassPaths = @()
        $doc.risk.layer2ScanPaths = @()
        $script:noRisk = InModuleScope SoftwareFactory -Parameters @{ t = ($doc | ConvertTo-Json -Depth 10) } { param($t) Read-SfTargetSettings -Json $t }
    }

    It 'a Paths entry <Entry> sends the job to the PC builder, with no risky path in the settings' -ForEach @(
        @{ Entry = 'CLAUDE.md' }, @{ Entry = '.claude/agents/reviewer.md' }, @{ Entry = 'src/CLAUDE.md' }, @{ Entry = 'AGENTS.md' }
        @{ Entry = 'src/AGENTS.md' }, @{ Entry = 'CONTRIBUTING.md' }, @{ Entry = '.claude' }, @{ Entry = '.claude/' }, @{ Entry = '.github' }
        @{ Entry = '.github/copilot-instructions.md' }, @{ Entry = '.factory/settings.json' }, @{ Entry = '`CLAUDE.md`' }
        # SF-RISKY-FLOOR-2: other agent tools' rule and settings files.
        @{ Entry = 'GEMINI.md' }, @{ Entry = 'CLAUDE.local.md' }, @{ Entry = '.mcp.json' }, @{ Entry = '.cursor' }, @{ Entry = '.cursor/rules' }
        @{ Entry = '.agents' }, @{ Entry = '.codex/config.toml' }, @{ Entry = '.windsurfrules' }, @{ Entry = '.devin' }, @{ Entry = 'src/AGENTS.override.md' }, @{ Entry = 'src/.claude/rules/x.md' }
    ) {
        $r = Get-SfRoute -Settings $script:noRisk -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "docs/a.md, $Entry") }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:pcClaude
    }

    It 'a Paths entry <Entry> off the floor still goes to the first cloud builder, with no risky path in the settings' -ForEach @(
        @{ Entry = 'src/app/index.html' }, @{ Entry = 'docs' }, @{ Entry = 'src' }, @{ Entry = 'docs/CLAUDE.md.bak' }, @{ Entry = 'tests/unit' }
    ) {
        # src and docs are folders. The floor patterns **/CLAUDE.md and
        # **/AGENTS.md have no literal head, so they do not make every folder
        # risky (design section 7). The guard still reads the real changed
        # files at the merge.
        $r = Get-SfRoute -Settings $script:noRisk -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths "tests/unit/Get-Demo.Tests.ps1, $Entry") }
        $r.result | Should -Be 'chosen'
        $r.workType | Should -Be $script:agent
    }

    It 'a floor pattern with a deeper literal head counts by rule 3 too: the folder above it is risky' {
        # Today each floor pattern with a literal head has one segment, which
        # rules 1 and 2 already cover. This stand-in floor has a deeper head,
        # so the test fails when routing leaves the floor out of rules 3 and 4.
        Mock Get-SfRiskyPathFloor -ModuleName SoftwareFactory { [string[]]@('deep/rules/**', '**/RULES.md') }
        $risky = Get-SfRoute -Settings $script:noRisk -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths 'docs/a.md, deep') }
        $risky.workType | Should -Be $script:pcClaude
        $plain = Get-SfRoute -Settings $script:noRisk -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths 'docs/a.md, other') }
        $plain.workType | Should -Be $script:agent
        Should -Invoke Get-SfRiskyPathFloor -ModuleName SoftwareFactory -Scope It
    }
}

Describe 'routing a ready job: a fact that cannot be read is Not known' {

    It '<What>: Not known, the job waits for the owner, and no type is chosen' -ForEach @(
        # SF-JOB-FACTS-1: the scope and the complexity labels replace the
        # size label. A missing, doubled or unknown label is Not known.
        @{ What = 'no scope label'; Labels = @('factory:ready', 'complexity:simple'); Want = 'Not known: the job ticket has no scope label.' }
        @{ What = 'two scope labels'; Labels = @('factory:ready', 'scope:one-job', 'scope:feature', 'complexity:simple'); Want = 'Not known: the job ticket has more than one scope label.' }
        @{ What = 'two scope labels that differ only in case'; Labels = @('factory:ready', 'scope:one-job', 'Scope:one-job', 'complexity:simple'); Want = 'Not known: the job ticket has more than one scope label.' }
        @{ What = 'a scope label the factory does not know'; Labels = @('factory:ready', 'scope:epic', 'complexity:simple'); Want = 'Not known: the scope label of the job ticket is not one job or a feature.' }
        @{ What = 'a scope label in other case'; Labels = @('factory:ready', 'SCOPE:One-Job', 'complexity:simple'); Want = 'Not known: the scope label of the job ticket is not one job or a feature.' }
        @{ What = 'no complexity label'; Labels = @('factory:ready', 'scope:one-job'); Want = 'Not known: the job ticket has no complexity label.' }
        @{ What = 'two complexity labels'; Labels = @('factory:ready', 'scope:one-job', 'complexity:simple', 'complexity:complex'); Want = 'Not known: the job ticket has more than one complexity label.' }
        @{ What = 'a complexity label the factory does not know'; Labels = @('factory:ready', 'scope:one-job', 'complexity:medium'); Want = 'Not known: the complexity label of the job ticket is not simple or complex.' }
        @{ What = 'a complexity label in other case'; Labels = @('factory:ready', 'scope:one-job', 'Complexity:Simple'); Want = 'Not known: the complexity label of the job ticket is not simple or complex.' }
        # The old size label is no job fact: a job with only a size label has
        # no scope label.
        @{ What = 'only an old size label'; Labels = @('factory:ready', 'size:S'); Want = 'Not known: the job ticket has no scope label.' }
    ) {
        $r = Get-SfRoute -Issue (New-SfIssue -Labels $Labels)
        $r.result | Should -Be 'not-known'
        $r.workType | Should -BeNullOrEmpty
        $r.needsOwner | Should -BeTrue
        $r.reason | Should -BeExactly $Want
    }

    It 'a job ticket text that names <What>: Not known' -ForEach @(
        @{ What = 'no item file'; Body = 'No path here.' }
        @{ What = 'two item files'; Body = 'docs/backlog/a-1.md and docs/backlog/b-2.md' }
        @{ What = 'nothing at all'; Body = $null }
    ) {
        $r = Get-SfRoute -Issue (New-SfIssue -Body $Body)
        $r.result | Should -Be 'not-known'
        $r.reason | Should -BeExactly 'Not known: the job ticket text does not name one item file.'
    }

    It 'an item file that the default branch does not hold: Not known, with its path' {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $false }
        $r.result | Should -Be 'not-known'
        $r.reason | Should -BeExactly "Not known: the default branch has no item file $script:itemPath."
    }

    It 'an item file read for another path, or no item file read: Not known' -ForEach @(
        @{ File = @{ path = 'docs/backlog/other-1.md'; found = $true; text = 'x' } }
        @{ File = $null }
        @{ File = @{ path = 'docs/backlog/sf-demo-1-a-demo-item.md'; found = $true; text = $null } }
    ) {
        $r = Get-SfRoute -ItemFile $File
        $r.result | Should -Be 'not-known'
        $r.reason | Should -BeExactly 'Not known: the coordinator could not read the item file.'
    }

    It '<What>: Not known' -ForEach @(
        @{ What = 'no Paths line'; Make = { New-SfItemText -Paths $null }; Want = 'Not known: the item file has no Paths line. Whether the job changes a risky path is not known.' }
        @{ What = 'two Paths lines'; Make = { New-SfItemText -Extra '> **Paths** | b.ps1 |' }; Want = 'Not known: the item file has more than one Paths line.' }
        @{ What = 'an empty Paths line'; Make = { New-SfItemText -Paths ' ' }; Want = 'Not known: the Paths line of the item file names no path.' }
        @{ What = 'an empty path in the Paths line'; Make = { New-SfItemText -Paths 'a.ps1, , b.ps1' }; Want = 'Not known: the Paths line of the item file names no path.' }
        # Review of SF-ROUTE-1: a path the classifier cannot read as written
        # must not read as "not risky". Every form outside a plain path is
        # Not known (fail closed).
        @{ What = 'a pattern with *'; Make = { New-SfItemText -Paths 'src/**' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a pattern with ?'; Make = { New-SfItemText -Paths 'src/a?.ps1' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a pattern with ['; Make = { New-SfItemText -Paths 'src/[ab].ps1' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a .. segment'; Make = { New-SfItemText -Paths 'src/../infra/main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a . segment'; Make = { New-SfItemText -Paths './infra/main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a leading /'; Make = { New-SfItemText -Paths '/infra/main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'an empty segment'; Make = { New-SfItemText -Paths 'infra//main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a backslash'; Make = { New-SfItemText -Paths 'infra\main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a space'; Make = { New-SfItemText -Paths 'infra/main file.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'quotes'; Make = { New-SfItemText -Paths '"infra/main.bicep"' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'one backtick'; Make = { New-SfItemText -Paths '`infra/main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'two pairs of backticks'; Make = { New-SfItemText -Paths '``infra/main.bicep``' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a backtick inside'; Make = { New-SfItemText -Paths '`infra`/main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        # Re-review notes: a segment that ends in "." (Windows drops it), a
        # look-alike letter outside ASCII, and a full-width slash.
        @{ What = 'a segment that ends in .'; Make = { New-SfItemText -Paths 'infra./main.bicep' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a last segment that ends in .'; Make = { New-SfItemText -Paths 'docs/a.' }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a look-alike letter outside ASCII'; Make = { New-SfItemText -Paths ('src/' + [char]0x0435 + 'xternal/a.ps1') }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a full-width slash'; Make = { New-SfItemText -Paths ('infra' + [char]0xFF0F + 'main.bicep') }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'a full-width letter'; Make = { New-SfItemText -Paths ('docs/' + [char]0xFF41 + '.md') }; Want = 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.' }
        @{ What = 'no Needs line'; Make = { New-SfItemText -Needs $null }; Want = 'Not known: the item file has no Needs line. Whether the job needs a tool that only the PC has, or a local suite run, is not known.' }
        @{ What = 'two Needs lines'; Make = { New-SfItemText -Extra '> **Needs** | none |' }; Want = 'Not known: the item file has more than one Needs line.' }
        @{ What = 'a need outside the fixed words'; Make = { New-SfItemText -Needs 'gpu' }; Want = 'Not known: the Needs line of the item file is not none, pc-tools or local-suite.' }
        @{ What = 'none beside a need'; Make = { New-SfItemText -Needs 'none, pc-tools' }; Want = 'Not known: the Needs line of the item file is not none, pc-tools or local-suite.' }
        @{ What = 'an empty Needs line'; Make = { New-SfItemText -Needs ' ' }; Want = 'Not known: the Needs line of the item file is not none, pc-tools or local-suite.' }
        @{ What = 'a need in other case'; Make = { New-SfItemText -Needs 'PC-Tools' }; Want = 'Not known: the Needs line of the item file is not none, pc-tools or local-suite.' }
    ) {
        $r = Get-SfRoute -ItemFile @{ path = $script:itemPath; found = $true; text = (& $Make) }
        $r.result | Should -Be 'not-known'
        $r.needsOwner | Should -BeTrue
        $r.workType | Should -BeNullOrEmpty
        $r.reason | Should -BeExactly $Want
    }

    It 'no settings file: whether a path is risky is Not known' {
        $r = Get-SfRoute -Settings $null
        $r.result | Should -Be 'not-known'
        $r.reason | Should -BeExactly 'Not known: the coordinator could not read the risky paths of the settings file.'
    }

    It 'settings that did not come through Read-SfTargetSettings: Not known' {
        $r = Get-SfRoute -Settings (@{ risk = @{ securityPassPaths = @(); layer2ScanPaths = @() } })
        $r.result | Should -Be 'not-known'
        $r.reason | Should -BeExactly 'Not known: the coordinator could not read the risky paths of the settings file.'
    }

    It 'no registry: Not known, from Select-SfWorkType' {
        $r = Get-SfRoute -Registry $null
        $r.result | Should -Be 'not-known'
        $r.needsOwner | Should -BeTrue
        $r.reason | Should -BeLike 'Not known: the work-type registry*'
    }

    It 'no running counts given: Not known, never "none run"' {
        $r = Get-SfRoute -Running $null
        $r.result | Should -Be 'not-known'
        $r.reason | Should -BeExactly 'Not known: the coordinator could not count the jobs that run on each work type.'
    }

    It 'a running count that was not read: Not known, never 0' {
        $r = Get-SfRoute -Running @{ $script:pcClaude = $null }
        $r.result | Should -Be 'not-known'
        $r.reason | Should -BeLike '*could not read how many jobs run*'
    }
}

Describe 'a job that only a not-built work type can take (SF-ROUTE-NOT-BUILT-1)' {
    # SF-ROUTE-BUILDER-HOST-1: a complex job may go to the Claude cloud builder
    # now, so each job here also needs a tool that only the PC has: only the
    # PC builders can take it, as before.

    It 'one not-built type: the factory cannot build it, and the job does not wait for the owner' {
        # Only the Claude Code builder on the PC can take a complex job here.
        $reg = New-SfRegistry @{ $script:pcClaude = @{ proof = 'not-built' }; $script:pcCopilot = @{ on = $false; proof = 'not-built' } }
        $r = Select-SfType $reg @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $true; needsLocalSuite = $false }
        $r.Result | Should -Be 'waits'
        $r.WorkType | Should -BeNullOrEmpty
        $r.NeedsOwner | Should -BeFalse
        $r.Reason | Should -BeExactly 'The factory cannot build this job yet. The work types that can take it are the Claude Code builder on the PC (not built), the GitHub Copilot CLI builder on the PC (not built).'
        $r.Reason | Should -Not -BeLike '*owner*'
    }

    It 'the only capable type is not built: one sentence for it' {
        $doc = $script:registryText | ConvertFrom-Json -AsHashtable
        # Remove the second PC builder, so one type alone can take a complex job.
        $doc.workTypes = @($doc.workTypes | Where-Object { $_.key -ne $script:pcCopilot })
        $pc = @($doc.workTypes | Where-Object { $_.key -eq $script:pcClaude })[0]
        $pc.proof = 'not-built'
        $read = InModuleScope SoftwareFactory -Parameters @{ j = ($doc | ConvertTo-Json -Depth 10) } { param($j) ConvertFrom-SfWorkTypeRegistry -Json $j }
        $read.Result | Should -Be 'ok'
        $r = Select-SfType $read.Registry @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $true; needsLocalSuite = $false }
        $r.NeedsOwner | Should -BeFalse
        $r.Reason | Should -BeExactly 'The factory cannot build this job yet. Only the Claude Code builder on the PC can take it, and it is not built.'
    }

    It 'one not-built type and one to-prove type: the job waits for the owner, who can accept the second' {
        $reg = New-SfRegistry @{ $script:pcClaude = @{ proof = 'not-built' } }
        $r = Select-SfType $reg @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $true; needsLocalSuite = $false }
        $r.NeedsOwner | Should -BeTrue
        $r.Reason | Should -BeExactly 'The job waits for the owner. The work types that can take it are the Claude Code builder on the PC (not built), the GitHub Copilot CLI builder on the PC (on but not proven). To start the job, the factory builds the Claude Code builder on the PC; or the owner accepts the GitHub Copilot CLI builder on the PC, or its probe passes.'
    }

    It 'one not-built type and one type that is only off: the job waits, not for the owner' {
        $reg = New-SfRegistry @{ $script:pcClaude = @{ proof = 'not-built' }; $script:pcCopilot = @{ on = $false; proof = 'proven' } }
        $r = Select-SfType $reg @{ scope = 'one-job'; complexity = 'complex'; risky = $false; needsPcTool = $true; needsLocalSuite = $false }
        $r.NeedsOwner | Should -BeFalse
        $r.Reason | Should -BeExactly 'The job waits. The work types that can take it are the Claude Code builder on the PC (not built), the GitHub Copilot CLI builder on the PC (off). To start the job, the factory builds the Claude Code builder on the PC; or set the GitHub Copilot CLI builder on the PC on.'
    }

    It 'routing passes the not-built answer on: a wait, not an owner wait' {
        $reg = New-SfRegistry @{ $script:pcClaude = @{ proof = 'not-built' }; $script:pcCopilot = @{ on = $false; proof = 'not-built' } }
        $r = Get-SfRoute -Issue (New-SfIssue -Labels @('factory:ready', 'scope:one-job', 'complexity:complex')) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Needs 'pc-tools') } -Registry $reg
        $r.result | Should -Be 'waits'
        $r.needsOwner | Should -BeFalse
        $r.reason | Should -BeLike 'The factory cannot build this job yet.*'
    }
}
