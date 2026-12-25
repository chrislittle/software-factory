#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ROUTE-INPUTS-1: the coordinator writes the job fact labels at intake
# (design section 4, The job facts and The intake step). Two pure parts:
# - ConvertFrom-SfJobFactsAnswer reads the decider's answers (schema
#   job-facts-answer v3). Anything but a good document for this job ticket
#   and item is "not sure" for each fact (hard rule 13).
# - Get-SfJobFactsWrite gives the labels to add, whether the job waits for the
#   owner, and the reason. It writes only a fact with no label, applies the
#   risk rules first, and lets the decider only raise the risk. With every
#   fact there and the intake answer eligible it says ready, and only then
#   (SF-INTAKE-READY-1).
#
# The labels it writes are the labels routing reads: each case that writes
# facts is fed to Get-SfJobRouteFacts. The settings go through
# Read-SfTargetSettings, and the answers start from the schema's sample.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:settings = InModuleScope SoftwareFactory -Parameters @{ t = $script:settingsText } { param($t) Read-SfTargetSettings -Json $t }
    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-facts-answer.json'))
    $script:itemPath = 'docs/backlog/sf-demo-1-a-demo-item.md'
    # SF-INTAKE-READY-1: the reason of the move to Ready, and what the owner
    # reads when the intake answer is not eligible.
    $script:complete = 'The decider says that the factory can do the job. The job facts are known. The job is at Ready.'
    $script:guide = 'To build the job, the owner writes the scope and complexity labels that the job still needs. Then the owner changes its state label to Ready, and removes the label that makes the job wait. To stop the job, the owner closes the job ticket.'
    $script:acceptRisk = 'To accept a normal risk, the owner removes the label that makes the job wait.'

    function New-SfAnswer {
        <# The sample answer for job 7 and SF-DEMO-1, with each answer given, as JSON text. #>
        param([string]$Scope = 'one-job', [string]$Complexity = 'simple', [string]$Risk = 'normal', [string]$Intake = 'eligible', [long]$Issue = 7, [string]$Item = 'SF-DEMO-1', [hashtable]$Change = @{})
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        $doc.issue = $Issue
        $doc.item = $Item
        $doc.scope.answer = $Scope
        $doc.complexity.answer = $Complexity
        $doc.risk.answer = $Risk
        $doc.intake.answer = $Intake
        foreach ($k in $Change.Keys) { $doc[$k] = $Change[$k] }
        $doc | ConvertTo-Json -Depth 5
    }
    function New-SfItemText {
        # [object], not [string]: a [string] parameter turns $null into ''.
        # The default paths are outside every risky pattern's literal head.
        param([AllowNull()][object]$Paths = 'docs/demo.md', [AllowNull()][object]$Needs = 'none')
        $lines = @('# SF-DEMO-1: a demo item', '', '**OPEN.** Filed 2026-12-14. Kind: code.', '')
        if ($null -ne $Paths) { $lines += "> **Paths** | $Paths |" }
        if ($null -ne $Needs) { $lines += "> **Needs** | $Needs |" }
        $lines -join "`n"
    }
    function New-SfIssue {
        param([string[]]$Labels = @('factory:to-sort'), [string]$Title = 'SF-DEMO-1: a demo item', [long]$Number = 7)
        @{ number = $Number; title = $Title; body = "The item file is $script:itemPath."; labels = @($Labels | ForEach-Object { @{ name = $_ } }) }
    }
    function Read-SfAnswer {
        param([AllowNull()][object]$Json, [long]$Issue = 7, [AllowNull()][object]$Item = 'SF-DEMO-1')
        InModuleScope SoftwareFactory -Parameters @{ j = $Json; i = $Issue; t = $Item } { param($j, $i, $t) ConvertFrom-SfJobFactsAnswer -Json $j -Issue $i -Item $t }
    }
    function Get-SfWrite {
        param(
            $Issue = (New-SfIssue),
            $ItemFile = @{ path = $script:itemPath; found = $true; text = (New-SfItemText) },
            $Settings = $script:settings,
            [AllowNull()][object]$Answer = (New-SfAnswer),
            [bool]$RiskAccepted = $false,
            # SF-DONE-MEANS-INTAKE-1: the sentences are stored, unless a test says
            # else, so the tests of the facts read the facts only.
            [AllowNull()][object]$Stored = @{ answer = 'written'; sentences = @('The first sentence.', 'The second sentence.') }
        )
        InModuleScope SoftwareFactory -Parameters @{ i = $Issue; f = $ItemFile; s = $Settings; a = $Answer; r = $RiskAccepted; d = $Stored } {
            param($i, $f, $s, $a, $r, $d) Get-SfJobFactsWrite -Issue $i -ItemFile $f -Settings $s -Answer $a -RiskAccepted $r -StoredDoneMeans $d
        }
    }
    function Get-SfRouteFactsOf {
        <# What routing reads from the labels after the write, and the item file. #>
        param([string[]]$Labels, [string]$ItemText = (New-SfItemText))
        $issue = New-SfIssue -Labels (@('factory:ready') + $Labels)
        InModuleScope SoftwareFactory -Parameters @{ i = $issue; f = @{ path = $script:itemPath; found = $true; text = $ItemText }; s = $script:settings } {
            param($i, $f, $s) Get-SfJobRouteFacts -Issue $i -ItemFile $f -Settings $s
        }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'the job-facts-answer schema (hard rule 1)' {

    It 'the sample is a version 3 document with every fact, the intake answer and what "done" means, and the reader reads it' {
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 3
        foreach ($k in 'intake', 'scope', 'complexity', 'risk', 'doneMeans') { $doc[$k].answer | Should -Not -BeNullOrEmpty; $doc[$k].reason | Should -Not -BeNullOrEmpty }
        $r = Read-SfAnswer -Json $script:sampleText -Issue 41 -Item 'SB-DEMO-1'
        $r.Cause | Should -BeNullOrEmpty
        @($r.Intake, $r.Scope, $r.Complexity, $r.Risk) | Should -Be @('eligible', 'one-job', 'simple', 'normal')
        $r.DoneMeans.answer | Should -BeExactly 'written'
        @($r.DoneMeans.sentences) | Should -BeExactly @($doc.doneMeans.sentences)
    }

    It 'the fixed sets of the schema are the sets the reader gives: <Fact>' -ForEach @(
        @{ Fact = 'intake'; Want = @('eligible', 'not-for-the-factory', 'not-sure') }
        @{ Fact = 'scope'; Want = @('feature', 'not-sure', 'one-job') }
        @{ Fact = 'complexity'; Want = @('complex', 'not-sure', 'simple') }
        @{ Fact = 'risk'; Want = @('normal', 'not-sure', 'risky') }
    ) {
        $schema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/job-facts-answer.schema.json')) | ConvertFrom-Json -AsHashtable
        @($schema.properties[$Fact].properties.answer.enum | Sort-Object) | Should -Be $Want
        foreach ($word in $Want) {
            $change = @{ Scope = 'one-job'; Complexity = 'simple'; Risk = 'normal' }
            $change[(Get-Culture).TextInfo.ToTitleCase($Fact)] = $word
            $r = Read-SfAnswer -Json (New-SfAnswer @change)
            $r.Cause | Should -BeNullOrEmpty
            $r.($Fact) | Should -BeExactly $word
        }
    }
}

Describe 'ConvertFrom-SfJobFactsAnswer: the decider''s answers, or not sure' {

    It 'a good document for this job ticket and item gives each answer and no cause' {
        $r = Read-SfAnswer -Json (New-SfAnswer -Scope 'one-job' -Complexity 'complex' -Risk 'risky')
        $r.Scope | Should -BeExactly 'one-job'
        $r.Complexity | Should -BeExactly 'complex'
        $r.Risk | Should -BeExactly 'risky'
        $r.Cause | Should -BeNullOrEmpty
    }

    It 'a fact the decider is not sure of is not-sure, and the others stay' {
        $r = Read-SfAnswer -Json (New-SfAnswer -Complexity 'not-sure')
        $r.Scope | Should -BeExactly 'one-job'
        $r.Complexity | Should -BeExactly 'not-sure'
        $r.Risk | Should -BeExactly 'normal'
        $r.Cause | Should -BeNullOrEmpty
    }

    It '<What>: each fact is not sure, with the cause' -ForEach @(
        @{ What = 'no answer'; Json = $null; Cause = 'The decider gave no answer.' }
        @{ What = 'an empty answer'; Json = '  '; Cause = 'The decider gave no answer.' }
        @{ What = 'text that is not JSON'; Json = 'scope: one job'; Cause = 'The answer of the decider does not have the form of its schema.' }
        @{ What = 'a JSON list'; Json = '[1, 2]'; Cause = 'The answer of the decider does not have the form of its schema.' }
        @{ What = 'not text'; Json = 42; Cause = 'The decider gave no answer.' }
    ) {
        $r = Read-SfAnswer -Json $Json
        @($r.Intake, $r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure', 'not-sure')
        $r.Cause | Should -BeExactly $Cause
    }

    It 'a document the schema refuses (<What>): each fact is not sure' -ForEach @(
        @{ What = 'an answer outside the fixed set'; Change = @{ Scope = 'maybe' } }
        @{ What = 'an answer in other case'; Change = @{ Complexity = 'Simple' } }
        # SF-DECIDER-1, What it must prove: an empty or an extra answer.
        @{ What = 'an empty answer'; Change = @{ Scope = '' } }
        @{ What = 'two answers in one'; Change = @{ Scope = 'one-job, feature' } }
        @{ What = 'an answer with a space after it'; Change = @{ Risk = 'normal ' } }
        @{ What = 'an answer that is a list'; Change = @{ Change = @{ scope = @{ answer = @('one-job', 'feature'); reason = 'r' } } } }
        @{ What = 'an extra field'; Change = @{ Change = @{ priority = 'top' } } }
        # SF-INTAKE-READY-1: the intake answer is a required field.
        @{ What = 'an intake answer outside the fixed set'; Change = @{ Intake = 'yes' } }
        @{ What = 'an intake answer in other case'; Change = @{ Intake = 'Eligible' } }
        @{ What = 'no intake answer'; Change = @{ Change = @{ intake = $null } } }
        @{ What = 'no reason'; Change = @{ Change = @{ risk = @{ answer = 'normal' } } } }
        @{ What = 'an issue number too big for the schema'; Change = @{ Change = @{ issue = 99999999999 } } }
    ) {
        $r = Read-SfAnswer -Json (New-SfAnswer @Change)
        @($r.Intake, $r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure', 'not-sure')
        $r.Cause | Should -BeExactly 'The answer of the decider does not have the form of its schema.'
    }

    # SF-INTAKE-READY-1: version 1 has no intake answer. It is never read as
    # eligible, whatever its facts say.
    It 'a document of schema version <V> is refused by its version' -ForEach @(@{ V = 1 }, @{ V = 2 }, @{ V = 4 }) {
        $doc = New-SfAnswer -Change @{ schemaVersion = $V } | ConvertFrom-Json -AsHashtable
        if ($V -eq 1) { $doc.Remove('intake') }
        $r = Read-SfAnswer -Json ($doc | ConvertTo-Json -Depth 5)
        @($r.Intake, $r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure', 'not-sure')
        $r.Cause | Should -BeExactly "The answer of the decider has the schema version $V. The coordinator reads only version 3."
        $r.DoneMeans | Should -BeNullOrEmpty
    }

    It 'a document for <What>: each fact is not sure' -ForEach @(
        @{ What = 'another job ticket'; Issue = 8; Item = 'SF-DEMO-1' }
        @{ What = 'another item'; Issue = 7; Item = 'SF-DEMO-2' }
        @{ What = 'a job ticket whose title gives no item'; Issue = 7; Item = $null }
    ) {
        $r = Read-SfAnswer -Json (New-SfAnswer) -Issue $Issue -Item $Item
        @($r.Intake, $r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure', 'not-sure')
        $r.Cause | Should -BeExactly 'The answer of the decider is for another job ticket or item.'
    }
}

Describe 'Get-SfJobFactsWrite: the coordinator writes the job facts at intake' {

    It 'no fact label and a sure decider: <Scope>, <Complexity>, normal writes the scope and complexity labels and no risk label' -ForEach @(
        @{ Scope = 'one-job'; Complexity = 'simple'; Words = 'Scope: one job. Complexity: Simple.' }
        @{ Scope = 'one-job'; Complexity = 'complex'; Words = 'Scope: one job. Complexity: Complex.' }
    ) {
        $w = Get-SfWrite -Answer (New-SfAnswer -Scope $Scope -Complexity $Complexity)
        @($w.add) | Should -Be @("scope:$Scope", "complexity:$Complexity")
        $w.needsOwner | Should -BeFalse
        $w.reason | Should -BeExactly "The coordinator wrote the job facts. $Words"
        # The labels it writes are the labels routing reads, with their case.
        $route = Get-SfRouteFactsOf -Labels @($w.add)
        $route.Why | Should -BeNullOrEmpty
        $route.Job.scope | Should -BeExactly $Scope
        $route.Job.complexity | Should -BeExactly $Complexity
        $route.Job.risky | Should -BeFalse
    }

    It 'a feature gets only its scope label: no complexity and no risk label, and no item file is read' {
        $w = Get-SfWrite -Answer (New-SfAnswer -Scope 'feature' -Complexity 'complex' -Risk 'risky') -ItemFile $null
        @($w.add) | Should -Be @('scope:feature')
        $w.needsOwner | Should -BeFalse
        $w.reason | Should -BeExactly 'The coordinator wrote the job facts. Scope: a feature.'
        (Get-SfRouteFactsOf -Labels @($w.add)).Job.scope | Should -BeExactly 'feature'
    }

    It 'the rules first: a risky Paths entry writes risk:risky when the decider says normal' {
        $item = New-SfItemText -Paths 'docs/a.md, .github/workflows/ci.yml'
        $w = Get-SfWrite -ItemFile @{ path = $script:itemPath; found = $true; text = $item } -Answer (New-SfAnswer -Risk 'normal')
        @($w.add) | Should -Be @('scope:one-job', 'complexity:simple', 'risk:risky')
        $w.needsOwner | Should -BeFalse
        $w.reason | Should -BeExactly 'The coordinator wrote the job facts. Scope: one job. Complexity: Simple. Risk: risky.'
        (Get-SfRouteFactsOf -Labels @($w.add) -ItemText $item).Job.risky | Should -BeTrue
    }

    It 'the rules first: a risky Paths entry writes risk:risky when the decider is not sure of the risk, and the job does not wait' {
        $item = New-SfItemText -Paths '.github/workflows/ci.yml'
        $w = Get-SfWrite -ItemFile @{ path = $script:itemPath; found = $true; text = $item } -Answer (New-SfAnswer -Risk 'not-sure')
        @($w.add) | Should -Be @('scope:one-job', 'complexity:simple', 'risk:risky')
        $w.needsOwner | Should -BeFalse
    }

    It 'the decider can raise the risk: risky writes risk:risky on a job the rules call normal' {
        $w = Get-SfWrite -Answer (New-SfAnswer -Risk 'risky')
        @($w.add) | Should -Be @('scope:one-job', 'complexity:simple', 'risk:risky')
        $w.needsOwner | Should -BeFalse
        (Get-SfRouteFactsOf -Labels @($w.add)).Job.risky | Should -BeTrue
    }

    It 'intake and routing read each risk label of the shared fixture as the fixture says, and intake writes no second one (SF-RISK-LABEL-CASE-1)' {
        $cases = @(([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/risk-labels.json')) | ConvertFrom-Json -AsHashtable)['cases'])
        $cases.Count | Should -Be 18
        foreach ($c in $cases) {
            # The rules call the item normal and the decider says risky, so
            # only a label that is there stops the write.
            $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', $c.label)) -Answer (New-SfAnswer -Risk 'risky')
            $want = @('scope:one-job', 'complexity:simple') + @(if (-not $c.risky) { 'risk:risky' })
            @($w.add) | Should -Be $want -Because "label '$($c.label)'"
            $route = Get-SfRouteFactsOf -Labels @('scope:one-job', 'complexity:simple', $c.label)
            $route.Why | Should -BeNullOrEmpty
            $route.Job.risky | Should -Be $c.risky -Because "label '$($c.label)'"
        }
    }

    It 'the decider says risky and the item file has no Paths line: risk:risky, and the job does not wait' {
        $w = Get-SfWrite -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $null) } -Answer (New-SfAnswer -Risk 'risky')
        @($w.add) | Should -Be @('scope:one-job', 'complexity:simple', 'risk:risky')
        $w.needsOwner | Should -BeFalse
    }

    It 'the risk rules cannot be read (<What>) and the decider says normal: the job waits for the owner, and the other facts are written' -ForEach @(
        @{ What = 'no Paths line'; File = @{ path = 'docs/backlog/sf-demo-1-a-demo-item.md'; found = $true; text = "# SF-DEMO-1: x`n`n> **Needs** | none |" }; Settings = 'sample'
            Why = 'Risk: Not known. The item file has no Paths line. Whether the job changes a risky path is not known.' }
        @{ What = 'no item file on the default branch'; File = @{ path = 'docs/backlog/sf-demo-1-a-demo-item.md'; found = $false; text = $null }; Settings = 'sample'
            Why = 'Risk: Not known. The default branch has no item file docs/backlog/sf-demo-1-a-demo-item.md.' }
        @{ What = 'an item file that was not read'; File = $null; Settings = 'sample'
            Why = 'Risk: Not known. The coordinator could not read the item file.' }
        @{ What = 'no settings'; File = 'good'; Settings = $null
            Why = 'Risk: Not known. The coordinator could not read the risky paths of the settings file.' }
    ) {
        $file = if ($File -eq 'good') { @{ path = $script:itemPath; found = $true; text = (New-SfItemText) } } else { $File }
        $set = if ($Settings -eq 'sample') { $script:settings } else { $null }
        $w = Get-SfWrite -ItemFile $file -Settings $set -Answer (New-SfAnswer -Risk 'normal')
        @($w.add) | Should -Be @('scope:one-job', 'complexity:simple')
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly "$Why The coordinator wrote the other job facts."
    }

    It 'no answer from the decider: no scope or complexity label, and the job waits for the owner with each fact named' {
        $w = Get-SfWrite -Answer $null
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly "Scope: Not known. The decider gave no answer. Complexity: Not known. The decider gave no answer. Risk: Not known. The decider gave no answer. Intake: Not known. The decider gave no answer. $script:guide"
    }

    It 'no answer from the decider, and a risky Paths entry: risk:risky is written, and the job waits for the owner' {
        $item = New-SfItemText -Paths '.github/workflows/ci.yml'
        $w = Get-SfWrite -ItemFile @{ path = $script:itemPath; found = $true; text = $item } -Answer $null
        @($w.add) | Should -Be @('risk:risky')
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly "Scope: Not known. The decider gave no answer. Complexity: Not known. The decider gave no answer. The coordinator wrote the other job facts. Intake: Not known. The decider gave no answer. $script:guide"
    }

    It 'the decider is not sure of <Fact> only: the other facts are written, and the job waits for the owner' -ForEach @(
        @{ Fact = 'the scope'; Answer = @{ Scope = 'not-sure' }; Add = @('complexity:simple'); Why = 'Scope: Not known. The decider is not sure.' }
        @{ Fact = 'the complexity'; Answer = @{ Complexity = 'not-sure' }; Add = @('scope:one-job'); Why = 'Complexity: Not known. The decider is not sure.' }
        @{ Fact = 'the risk'; Answer = @{ Risk = 'not-sure' }; Add = @('scope:one-job', 'complexity:simple'); Why = 'Risk: Not known. The decider is not sure.'; Then = $true }
    ) {
        $w = Get-SfWrite -Answer (New-SfAnswer @Answer)
        @($w.add) | Should -Be $Add
        $w.needsOwner | Should -BeTrue
        # For the risk, no label says normal: the reason says how the owner accepts it.
        $more = if ($Then) { " $script:acceptRisk" } else { '' }
        $w.reason | Should -BeExactly "$Why The coordinator wrote the other job facts.$more"
    }

    It 'a document for another job ticket is not sure for each fact' {
        $w = Get-SfWrite -Answer (New-SfAnswer -Issue 8)
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeLike 'Scope: Not known. The answer of the decider is for another job ticket or item.*'
    }

    # Changed on purpose by SF-INTAKE-READY-1: the decider is read for every
    # job at To sort, because only it gives the intake answer. The owner's
    # labels still stay, whatever the decider says.
    It 'a scope and a complexity label on the job ticket stay, whatever the decider says: only its risk and intake answers count' {
        $labels = @('factory:to-sort', 'scope:one-job', 'complexity:simple')
        $w = Get-SfWrite -Issue (New-SfIssue -Labels $labels) -Answer (New-SfAnswer -Scope 'feature' -Complexity 'complex')
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeFalse
        $w.ready | Should -BeTrue
        $w.reason | Should -BeExactly $script:complete
        # The decider can raise the risk of such a job too.
        $w = Get-SfWrite -Issue (New-SfIssue -Labels $labels) -Answer (New-SfAnswer -Scope 'feature' -Risk 'risky')
        @($w.add) | Should -Be @('risk:risky')
        $w.Contains('ready') | Should -BeFalse
        $w.needsOwner | Should -BeFalse
        # No answer: the rules still write risk:risky, and the job waits.
        $item = New-SfItemText -Paths '.github/workflows/ci.yml'
        $w = Get-SfWrite -Issue (New-SfIssue -Labels $labels) -ItemFile @{ path = $script:itemPath; found = $true; text = $item } -Answer $null
        @($w.add) | Should -Be @('risk:risky')
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly "Intake: Not known. The decider gave no answer. $script:guide"
    }

    It 'with the labels on the job ticket and the risk rules unread: the decider says <Risk>, and the job <Then>' -ForEach @(
        @{ Risk = 'normal'; Then = 'waits for the owner' }
        @{ Risk = 'risky'; Then = 'gets risk:risky' }
    ) {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:complex')) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $null) } -Answer (New-SfAnswer -Risk $Risk)
        $w.Contains('ready') | Should -BeFalse
        if ($Risk -eq 'risky') { @($w.add) | Should -Be @('risk:risky'); $w.needsOwner | Should -BeFalse }
        else {
            @($w.add).Count | Should -Be 0
            $w.needsOwner | Should -BeTrue
            $w.reason | Should -BeExactly 'Risk: Not known. The item file has no Paths line. Whether the job changes a risky path is not known.'
        }
    }

    It 'a scope label on the job ticket stays, and only the missing complexity comes from the decider' {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job')) -Answer (New-SfAnswer -Scope 'feature' -Complexity 'complex')
        @($w.add) | Should -Be @('complexity:complex')
        $w.needsOwner | Should -BeFalse
        $w.reason | Should -BeExactly 'The coordinator wrote the job facts. Complexity: Complex.'
    }

    It 'a scope:feature label on the job ticket and an eligible answer: nothing to write, no other fact is needed, and the job is ready' {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:feature')) -Answer (New-SfAnswer -Complexity 'not-sure' -Risk 'not-sure') -ItemFile $null
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeFalse
        $w.ready | Should -BeTrue
        $w.reason | Should -BeExactly $script:complete
    }

    It 'a risk label on the job ticket (<Label>) stays: no risk:risky is added, and no Paths line is needed' -ForEach @(
        @{ Label = 'risk:risky' }
        @{ Label = 'risk:.github' }
    ) {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', $Label)) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $null) } -Answer (New-SfAnswer -Risk 'risky')
        @($w.add) | Should -Be @('scope:one-job', 'complexity:simple')
        $w.needsOwner | Should -BeFalse
    }

    It 'labels that routing cannot read (<What>): Not known, and no label is written' -ForEach @(
        @{ What = 'two scope labels'; Labels = @('scope:one-job', 'scope:feature'); Why = 'Not known: the job ticket has more than one scope label.' }
        @{ What = 'a scope label in capitals'; Labels = @('Scope:One-Job'); Why = 'Not known: the scope label of the job ticket is not one job or a feature.' }
        @{ What = 'a scope value outside the words'; Labels = @('scope:big'); Why = 'Not known: the scope label of the job ticket is not one job or a feature.' }
        @{ What = 'two complexity labels'; Labels = @('scope:one-job', 'complexity:simple', 'complexity:complex'); Why = 'Not known: the job ticket has more than one complexity label.' }
        @{ What = 'two complexity labels with no scope label'; Labels = @('complexity:simple', 'COMPLEXITY:complex'); Why = 'Not known: the job ticket has more than one complexity label.' }
        @{ What = 'a complexity value outside the words'; Labels = @('scope:one-job', 'complexity:routine'); Why = 'Not known: the complexity label of the job ticket is not simple or complex.' }
        # Found by mutation M17: a value in other case maps to a word, so only the case check refuses it.
        @{ What = 'a complexity value in other case'; Labels = @('scope:one-job', 'complexity:Simple'); Why = 'Not known: the complexity label of the job ticket is not simple or complex.' }
    ) {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels (@('factory:to-sort') + $Labels)) -Answer (New-SfAnswer -Risk 'risky')
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly $Why
    }

    It 'never two labels of one kind: every answer with every start writes at most one label of each kind' {
        $starts = @(@(), @('scope:one-job'), @('scope:feature'), @('scope:one-job', 'complexity:simple'), @('risk:risky'), @('complexity:complex'))
        $checked = 0
        $readyCount = 0
        foreach ($start in $starts) {
            foreach ($s in 'one-job', 'feature', 'not-sure') {
                foreach ($c in 'simple', 'complex', 'not-sure') {
                    foreach ($rk in 'normal', 'risky', 'not-sure') {
                        foreach ($in in 'eligible', 'not-for-the-factory', 'not-sure') {
                        foreach ($paths in 'docs/demo.md', '.github/workflows/ci.yml') {
                            $w = Get-SfWrite -Issue (New-SfIssue -Labels (@('factory:to-sort') + $start)) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $paths) } -Answer (New-SfAnswer -Scope $s -Complexity $c -Risk $rk -Intake $in)
                            $all = @($start) + @($w.add)
                            foreach ($kind in 'scope:', 'complexity:', 'risk:') {
                                @($all | Where-Object { $_.StartsWith($kind, [System.StringComparison]::OrdinalIgnoreCase) }).Count | Should -BeLessOrEqual 1 -Because "start '$($start -join ',')', answers $s $c $rk, paths $paths"
                            }
                            # The rules: a risky path always ends risky, for one job.
                            $scopeNow = @($all | Where-Object { $_ -like 'scope:*' })
                            if ($paths -ne 'docs/demo.md' -and $scopeNow -cnotcontains 'scope:feature' -and $scopeNow.Count -eq 1) { @($all | Where-Object { $_ -like 'risk:*' }).Count | Should -Be 1 }
                            # Ready only with an eligible answer, nothing to write and no wait (SF-INTAKE-READY-1),
                            # and routing can then read every fact.
                            if ($w.Contains('ready')) {
                                $in | Should -BeExactly 'eligible'
                                @($w.add).Count | Should -Be 0
                                $w.needsOwner | Should -BeFalse
                                (Get-SfRouteFactsOf -Labels $all -ItemText (New-SfItemText -Paths $paths)).Why | Should -BeNullOrEmpty
                                $readyCount++
                            }
                            if ($in -cne 'eligible') { $w.needsOwner | Should -BeTrue }
                            $checked++
                        }
                        }
                    }
                }
            }
        }
        $checked | Should -Be 972
        $readyCount | Should -BeGreaterThan 0
    }

    It 'the intake answer <Intake> with every fact sure: the facts are written, the job waits for the owner, and the reason says what the owner can do' -ForEach @(
        @{ Intake = 'not-for-the-factory'; Why = 'Intake: the decider says that the job is not for the factory. Its answer on the job ticket says why.' }
        @{ Intake = 'not-sure'; Why = 'Intake: Not known. The decider is not sure. Its answer on the job ticket says why.' }
    ) {
        $w = Get-SfWrite -Answer (New-SfAnswer -Intake $Intake)
        @($w.add) | Should -Be @('scope:one-job', 'complexity:simple')
        $w.needsOwner | Should -BeTrue
        $w.Contains('ready') | Should -BeFalse
        $w.reason | Should -BeExactly "$Why $script:guide"
        # The next run, with the labels there, gives the same true reason.
        $again = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple')) -Answer (New-SfAnswer -Intake $Intake)
        $again.needsOwner | Should -BeTrue
        $again.reason | Should -BeExactly $w.reason
    }

    It 'a wrong document (<What>) never makes the job ready, with every fact on the job ticket' -ForEach @(
        @{ What = 'version 1'; Change = @{ Change = @{ schemaVersion = 1 } } }
        @{ What = 'another job ticket'; Change = @{ Issue = 8 } }
        @{ What = 'another item'; Change = @{ Item = 'SF-DEMO-2' } }
        @{ What = 'an answer outside the set'; Change = @{ Scope = 'maybe' } }
    ) {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple', 'risk:risky')) -Answer (New-SfAnswer @Change)
        $w.Contains('ready') | Should -BeFalse
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeLike "Intake: Not known. The answer of the decider *$script:guide"
    }

    # The decider is not sure of the risk and the rules say normal: before
    # SF-INTAKE-READY-1 the labels alone ended the wait, so a job with this
    # answer would go to Ready in silence (SF-INTAKE-OWNER-REASON-1).
    It 'the decider is not sure of the risk, with the facts on the job ticket: the job waits, until the owner accepted the normal risk' {
        $issue = New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple')
        $w = Get-SfWrite -Issue $issue -Answer (New-SfAnswer -Risk 'not-sure')
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly "Risk: Not known. The decider is not sure. $script:acceptRisk"
        (Get-SfWrite -Issue $issue -Answer (New-SfAnswer -Risk 'not-sure') -RiskAccepted $true).ready | Should -BeTrue
        # The owner accepts the decider's doubt only: never a rule that was
        # not read, no answer at all, and no intake answer.
        (Get-SfWrite -Issue $issue -Answer (New-SfAnswer -Risk 'not-sure') -Settings $null -RiskAccepted $true).needsOwner | Should -BeTrue
        $none = Get-SfWrite -Issue $issue -Answer $null -RiskAccepted $true
        $none.needsOwner | Should -BeTrue
        $none.reason | Should -BeLike 'Risk: Not known. The decider gave no answer.*'
        $both = Get-SfWrite -Issue $issue -Answer (New-SfAnswer -Risk 'not-sure' -Intake 'not-sure')
        $both.reason | Should -BeExactly "Risk: Not known. The decider is not sure. Intake: Not known. The decider is not sure. Its answer on the job ticket says why. $script:guide"
    }

    It 'the owner accepted the risk only when the wait shown named this doubt and an owner ended it: <What> is <Want>' -ForEach @(
        @{ What = 'the reason with an owner''s removal'; Reason = 'Risk: Not known. The decider is not sure. To accept a normal risk, the owner removes the label that makes the job wait.'; State = 'open'; After = $true; Want = $true }
        # The join with SF-DONE-MEANS-INTAKE-1: a reason that tells the owner
        # to set Ready by hand does not say that the removal accepts the risk.
        @{ What = 'a reason that does not say what accepts it'; Reason = 'Risk: Not known. The decider is not sure. Intake: Not known.'; State = 'open'; After = $true; Want = $false }
        @{ What = 'another reason'; Reason = 'Risk: Not known. The decider gave no answer. To accept a normal risk, the owner removes the label that makes the job wait.'; State = 'open'; After = $true; Want = $false }
        @{ What = 'no wait shown'; Reason = $null; State = 'open'; After = $true; Want = $false }
        @{ What = 'a wait that no owner ended'; Reason = 'Risk: Not known. The decider is not sure. To accept a normal risk, the owner removes the label that makes the job wait.'; State = 'none'; After = $true; Want = $false }
        @{ What = 'no removal at all'; Reason = 'Risk: Not known. The decider is not sure. To accept a normal risk, the owner removes the label that makes the job wait.'; State = 'open'; After = $false; Want = $false }
        # The removal must come after the answer that the job has now (review
        # of SF-INTAKE-READY-1).
        @{ What = 'an answer from after the removal'; Reason = 'Risk: Not known. The decider is not sure. To accept a normal risk, the owner removes the label that makes the job wait.'; State = 'open'; After = $true; AnswerAt = 1; Want = $false }
        @{ What = 'an answer from the second of the removal'; Reason = 'Risk: Not known. The decider is not sure. To accept a normal risk, the owner removes the label that makes the job wait.'; State = 'open'; After = $true; AnswerAt = 0; Want = $false }
        @{ What = 'an answer with no time'; Reason = 'Risk: Not known. The decider is not sure. To accept a normal risk, the owner removes the label that makes the job wait.'; State = 'open'; After = $true; AnswerAt = $null; Want = $false }
    ) {
        $series = [pscustomobject]@{ State = $State; After = $(if ($After) { [DateTimeOffset]::UnixEpoch } else { $null }); Cause = $null }
        $seconds = if ($_.ContainsKey('AnswerAt')) { $_.AnswerAt } else { -1 }
        $answerAt = if ($null -eq $seconds) { $null } else { [DateTimeOffset]::UnixEpoch.AddSeconds($seconds) }
        InModuleScope SoftwareFactory -Parameters @{ r = $Reason; s = $series; a = $answerAt } { param($r, $s, $a) Get-SfRiskAccepted -ShownReason $r -Series $s -AnswerAt $a } | Should -Be $Want
    }

    # Review of SF-STATUS-NO-ITEM-1: the reason must name the newest change.
    It 'a changed title: the owner accepted the risk only when the reason names it: <What> is <Want>' -ForEach @(
        @{ What = 'no word of it'; Add = ''; Want = $false }
        @{ What = 'its time'; Add = ' The title of the job ticket changed at 2026-12-25 10:00:01 UTC.'; Want = $true }
        @{ What = 'the time of an older change'; Add = ' The title of the job ticket changed at 2026-12-25 10:00:00 UTC.'; Want = $false }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ add = $Add } {
            param($add)
            $series = [pscustomobject]@{ State = 'open'; After = [DateTimeOffset]::UnixEpoch; Cause = $null }
            Get-SfRiskAccepted -ShownReason ((Get-SfRiskNotSureWords) + $add + ' ' + (Get-SfRiskAcceptWords)) -Series $series -AnswerAt ([DateTimeOffset]::UnixEpoch.AddSeconds(-1)) -TitleChangedAt ([DateTimeOffset]::new(2026, 12, 25, 10, 0, 1, [TimeSpan]::Zero))
        } | Should -Be $Want
    }

    It 'the newest change of the title in the issue events: <What>' -ForEach @(
        @{ What = 'the newest of two, in any order'; Events = @(@{ event = 'renamed'; created_at = '2026-12-25T10:00:09Z' }, @{ event = 'renamed'; created_at = '2026-12-25T10:00:02Z' }, @{ event = 'labeled'; created_at = '2026-12-25T10:00:30Z' }); Known = $true; Second = 9 }
        @{ What = 'no change'; Events = @(@{ event = 'closed'; created_at = $null }); Known = $true; Second = $null }
        @{ What = 'events that were not read'; Events = $null; Known = $false; Second = $null }
        @{ What = 'an event with no name'; Events = @(@{ created_at = '2026-12-25T10:00:09Z' }); Known = $false; Second = $null }
        @{ What = 'a change with no time'; Events = @(@{ event = 'renamed'; created_at = '2026-12-25T10:00:09Z' }, @{ event = 'renamed' }); Known = $false; Second = $null }
    ) {
        $got = InModuleScope SoftwareFactory -Parameters @{ e = $Events } { param($e) Get-SfTitleChangedTime -Events $e }
        $got.Known | Should -Be $Known
        if ($null -eq $Second) { $got.Time | Should -BeNullOrEmpty } else { $got.Time.UtcDateTime.ToString('HH:mm:ss') | Should -BeExactly "10:00:0$Second" }
    }

    # SF-DONE-MEANS-INTAKE-1 (design section 4, What "done" means, The step at intake).
    Context 'what "done" means (SF-DONE-MEANS-INTAKE-1)' {
        BeforeAll {
            $script:two = @('The page shows the count of open job tickets.', 'A test proves the count.')
            $script:none = @{ answer = 'none'; sentences = @() }
            $script:doneStays = 'What "done" means: Not known. The first answer of the decider was not sure, and it stays.'
            $script:doneUnsure = 'What "done" means: Not known. The decider is not sure what "done" means for this job. Its answer on the job ticket says why.'
            $script:allFacts = New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple')
            function New-SfDone { param([string]$Answer = 'written', [object[]]$Sentences = $script:two) @{ answer = $Answer; sentences = @($Sentences); reason = 'The item says it.' } }
        }

        It 'a written answer goes with the facts, and alone when every fact is there; then the job is ready' {
            $a = New-SfAnswer -Change @{ doneMeans = (New-SfDone) }
            foreach ($empty in $script:none, $null) {
                $w = Get-SfWrite -Answer $a -Stored $empty
                @($w.add) | Should -Be @('scope:one-job', 'complexity:simple')
                $w.doneMeans.answer | Should -BeExactly 'written'
                @($w.doneMeans.sentences) | Should -BeExactly $script:two
                $w = Get-SfWrite -Issue $script:allFacts -Answer $a -Stored $empty
                @($w.add).Count | Should -Be 0
                $w.Contains('ready') | Should -BeFalse
                $w.needsOwner | Should -BeFalse
                @($w.doneMeans.sentences) | Should -BeExactly $script:two
                $w.reason | Should -BeExactly 'The coordinator stored what "done" means for the job. The job facts are known.'
            }
            $w = Get-SfWrite -Issue $script:allFacts -Answer $a
            $w.ready | Should -BeTrue
            $w.Contains('doneMeans') | Should -BeFalse
        }

        It 'the answer is not written (<What>): stored as not sure, never ready, and the reason says the cause and what the owner can do' -ForEach @(
            @{ What = 'not sure'; Answer = 'not-sure'; Sentences = @(); Why = $null }
            @{ What = 'one sentence'; Answer = 'written'; Sentences = @('One sentence.'); Why = 'The decider wrote 1 sentence for what "done" means. It must write 2 or 3.' }
            @{ What = 'a name with @'; Answer = 'written'; Sentences = @('One sentence.', 'Tell @contoso.'); Why = 'Sentence 2 of what "done" means holds the character @.' }
        ) {
            $a = New-SfAnswer -Change @{ doneMeans = (New-SfDone $Answer $Sentences) }
            $said = if ($Why) { "What `"done`" means: Not known. $Why" } else { $script:doneUnsure }
            foreach ($issue in (New-SfIssue), $script:allFacts) {
                $w = Get-SfWrite -Issue $issue -Answer $a -Stored $script:none
                $w.needsOwner | Should -BeTrue
                $w.Contains('ready') | Should -BeFalse
                $w.doneMeans.answer | Should -BeExactly $(if ($Answer -eq 'written') { 'written' } else { 'not sure' })
                $w.reason | Should -BeExactly "$said $script:guide"
            }
        }

        It 'a stored not sure answer stays: a new answer with good sentences stores nothing, and the job waits with a true reason' {
            $w = Get-SfWrite -Issue $script:allFacts -Answer (New-SfAnswer -Change @{ doneMeans = (New-SfDone) }) -Stored @{ answer = 'not-sure'; sentences = @() }
            $w.needsOwner | Should -BeTrue
            $w.Contains('ready') | Should -BeFalse
            $w.Contains('doneMeans') | Should -BeFalse
            $w.reason | Should -BeExactly "$script:doneStays $script:guide"
        }

        It 'a stored written answer stays: a new answer (<Answer>) stores nothing, and the job is ready' -ForEach @(@{ Answer = 'written' }, @{ Answer = 'not-sure' }) {
            $w = Get-SfWrite -Issue $script:allFacts -Answer (New-SfAnswer -Change @{ doneMeans = (New-SfDone $Answer) })
            $w.ready | Should -BeTrue
            $w.Contains('doneMeans') | Should -BeFalse
        }

        It 'a stored field the reader does not read counts for no written answer: the job is not ready' {
            $w = Get-SfWrite -Issue $script:allFacts -Answer (New-SfAnswer -Change @{ doneMeans = (New-SfDone) }) -Stored @{ answer = 'maybe'; sentences = @() }
            $w.Contains('ready') | Should -BeFalse
        }

        It 'not sure is stored only for an eligible answer and one job: <What> stores nothing, and the reason names the doubt' -ForEach @(
            @{ What = 'the intake is not sure'; Change = @{ Intake = 'not-sure' } }
            @{ What = 'the intake is not for the factory'; Change = @{ Intake = 'not-for-the-factory' } }
            @{ What = 'the scope is not sure'; Change = @{ Scope = 'not-sure' } }
        ) {
            $w = Get-SfWrite -Answer (New-SfAnswer @Change -Change @{ doneMeans = (New-SfDone 'not-sure' @()) }) -Stored $script:none
            $w.needsOwner | Should -BeTrue
            $w.Contains('doneMeans') | Should -BeFalse
            $w.reason.Contains($script:doneUnsure) | Should -BeTrue
            ([regex]::Matches($w.reason, 'To build the job')).Count | Should -Be 1 -Because 'the reason says one time what the owner can do'
            # A written answer is stored: the owner can set Ready by hand.
            $w = Get-SfWrite -Answer (New-SfAnswer @Change -Change @{ doneMeans = (New-SfDone) }) -Stored $script:none
            $w.needsOwner | Should -BeTrue
            @($w.doneMeans.sentences) | Should -BeExactly $script:two
        }

        It 'a feature: nothing is stored, and the answer <Answer> never stops its move to Ready' -ForEach @(@{ Answer = 'written' }, @{ Answer = 'not-sure' }) {
            $a = New-SfAnswer -Scope 'feature' -Change @{ doneMeans = (New-SfDone $Answer) }
            $w = Get-SfWrite -Answer $a -Stored $script:none
            @($w.add) | Should -Be @('scope:feature')
            $w.needsOwner | Should -BeFalse
            $w.Contains('doneMeans') | Should -BeFalse
            $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:feature')) -Answer $a -Stored $script:none
            $w.ready | Should -BeTrue
        }

        It 'an answer that does not count (<What>) stores nothing' -ForEach @(
            @{ What = 'none'; Json = { $null } }
            @{ What = 'for another job ticket'; Json = { New-SfAnswer -Issue 8 } }
            @{ What = 'for another item'; Json = { New-SfAnswer -Item 'SF-DEMO-2' } }
            @{ What = 'of version 2'; Json = { New-SfAnswer -Change @{ schemaVersion = 2 } } }
        ) {
            $w = Get-SfWrite -Issue $script:allFacts -Answer (& $Json) -Stored $script:none
            $w.needsOwner | Should -BeTrue
            $w.Contains('doneMeans') | Should -BeFalse
            $w.reason | Should -Not -BeLike '*What "done" means*'
        }

        It 'not sure (<Stored>) with a risk doubt: the end of the wait accepts nothing, the reason names both and stays the same' -ForEach @(@{ Stored = 'none' }, @{ Stored = 'not-sure' }) {
            $a = New-SfAnswer -Risk 'not-sure' -Change @{ doneMeans = (New-SfDone 'not-sure' @()) }
            $reasons = foreach ($accepted in $false, $true, $false) {
                $w = Get-SfWrite -Issue $script:allFacts -Answer $a -Stored @{ answer = $Stored; sentences = @() } -RiskAccepted $accepted
                $w.needsOwner | Should -BeTrue
                $w.reason
            }
            @($reasons | Sort-Object -Unique).Count | Should -Be 1
            $reasons[0] | Should -BeLike 'Risk: Not known. The decider is not sure. What "done" means: Not known. *'
            $reasons[0].Contains($script:guide) | Should -BeTrue
            $reasons[0].Contains($script:acceptRisk) | Should -BeFalse -Because 'the removal alone does not help'
        }

        It 'written with a risk doubt: the sentences are stored with the wait, and the end of the wait accepts the risk' {
            $a = New-SfAnswer -Risk 'not-sure' -Change @{ doneMeans = (New-SfDone) }
            $w = Get-SfWrite -Issue $script:allFacts -Answer $a -Stored $script:none
            $w.needsOwner | Should -BeTrue
            @($w.doneMeans.sentences) | Should -BeExactly $script:two
            $w.reason | Should -BeExactly "Risk: Not known. The decider is not sure. $script:acceptRisk"
            (Get-SfWrite -Issue $script:allFacts -Answer $a -RiskAccepted $true).ready | Should -BeTrue
        }

        It 'two trusted answers: the sentences are of the oldest, and an oldest answer that does not count makes the whole answer not sure' {
            $newest = New-SfAnswer -Change @{ doneMeans = (New-SfDone 'written' @('A new sentence.', 'One more new sentence.')) }
            $call = {
                param($first)
                $read = [pscustomobject]@{ Result = 'answer'; Text = $newest; FirstText = $first; Cause = $null }
                InModuleScope SoftwareFactory -Parameters @{ i = $script:allFacts; f = @{ path = $script:itemPath; found = $true; text = (New-SfItemText) }; s = $script:settings; r = $read } {
                    param($i, $f, $s, $r) Get-SfJobFactsWrite -Issue $i -ItemFile $f -Settings $s -DeciderRead $r
                }
            }
            @((& $call (New-SfAnswer -Change @{ doneMeans = (New-SfDone) })).doneMeans.sentences) | Should -BeExactly $script:two
            $w = & $call (New-SfAnswer -Change @{ schemaVersion = 2 })
            $w.needsOwner | Should -BeTrue
            $w.Contains('doneMeans') | Should -BeFalse
            $w.reason | Should -BeLike '*Intake: Not known. The answer of the decider has the schema version 2.*'
        }
    }

    It 'the longest reasons fit in the status comment (1000 characters)' {
        $long = 'The decider source of the settings file posts as an account that another role also uses.'
        $w = InModuleScope SoftwareFactory -Parameters @{ i = (New-SfIssue); c = $long } { param($i, $c) Get-SfJobFactsWrite -Issue $i -ItemFile $null -Settings $null -DeciderRead ([pscustomobject]@{ Result = 'not-known'; Text = $null; Cause = $c }) }
        $w.reason.Length | Should -BeLessThan 1000
        # The longest reason with what "done" means (SF-DONE-MEANS-INTAKE-1).
        $a = New-SfAnswer -Intake 'not-for-the-factory' -Scope 'not-sure' -Complexity 'not-sure' -Risk 'not-sure' -Change @{ doneMeans = @{ answer = 'written'; sentences = @('One.', "Two`tthree."); reason = 'r' } }
        $w = Get-SfWrite -Answer $a -Stored $null
        $w.reason | Should -BeLike '*has a line break or a control character.*'
        $w.reason.Length | Should -BeLessThan 1000
    }
}
