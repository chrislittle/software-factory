#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ROUTE-INPUTS-1: the coordinator writes the job fact labels at intake
# (design section 4, The job facts and The intake step). Two pure parts:
# - ConvertFrom-SfJobFactsAnswer reads the decider's answers (schema
#   job-facts-answer v1). Anything but a good document for this job ticket
#   and item is "not sure" for each fact (hard rule 13).
# - Get-SfJobFactsWrite gives the labels to add, whether the job waits for the
#   owner, and the reason. It writes only a fact with no label, applies the
#   risk rules first, and lets the decider only raise the risk.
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
    $script:complete = 'The job facts are on the job ticket. The job waits for the intake answer of the decider.'

    function New-SfAnswer {
        <# The sample answer for job 7 and SF-DEMO-1, with each answer given, as JSON text. #>
        param([string]$Scope = 'one-job', [string]$Complexity = 'simple', [string]$Risk = 'normal', [long]$Issue = 7, [string]$Item = 'SF-DEMO-1', [hashtable]$Change = @{})
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        $doc.issue = $Issue
        $doc.item = $Item
        $doc.scope.answer = $Scope
        $doc.complexity.answer = $Complexity
        $doc.risk.answer = $Risk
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
            [AllowNull()][object]$Answer = (New-SfAnswer)
        )
        InModuleScope SoftwareFactory -Parameters @{ i = $Issue; f = $ItemFile; s = $Settings; a = $Answer } {
            param($i, $f, $s, $a) Get-SfJobFactsWrite -Issue $i -ItemFile $f -Settings $s -Answer $a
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

    It 'the sample is a version 1 document with every fact, and the reader reads it' {
        $doc = $script:sampleText | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 1
        foreach ($k in 'scope', 'complexity', 'risk') { $doc[$k].answer | Should -Not -BeNullOrEmpty; $doc[$k].reason | Should -Not -BeNullOrEmpty }
        $r = Read-SfAnswer -Json $script:sampleText -Issue 41 -Item 'SB-DEMO-1'
        $r.Cause | Should -BeNullOrEmpty
        @($r.Scope, $r.Complexity, $r.Risk) | Should -Be @('one-job', 'simple', 'normal')
    }

    It 'the fixed sets of the schema are the sets the reader gives: <Fact>' -ForEach @(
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
        @($r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure')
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
        @{ What = 'no reason'; Change = @{ Change = @{ risk = @{ answer = 'normal' } } } }
        @{ What = 'an issue number too big for the schema'; Change = @{ Change = @{ issue = 99999999999 } } }
    ) {
        $r = Read-SfAnswer -Json (New-SfAnswer @Change)
        @($r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure')
        $r.Cause | Should -BeExactly 'The answer of the decider does not have the form of its schema.'
    }

    It 'a document of another schema version is refused by its version' {
        $r = Read-SfAnswer -Json (New-SfAnswer -Change @{ schemaVersion = 2 })
        @($r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure')
        $r.Cause | Should -BeExactly 'The answer of the decider has the schema version 2. The coordinator reads only version 1.'
    }

    It 'a document for <What>: each fact is not sure' -ForEach @(
        @{ What = 'another job ticket'; Issue = 8; Item = 'SF-DEMO-1' }
        @{ What = 'another item'; Issue = 7; Item = 'SF-DEMO-2' }
        @{ What = 'a job ticket whose title gives no item'; Issue = 7; Item = $null }
    ) {
        $r = Read-SfAnswer -Json (New-SfAnswer) -Issue $Issue -Item $Item
        @($r.Scope, $r.Complexity, $r.Risk) | Should -Be @('not-sure', 'not-sure', 'not-sure')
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
        $w.reason | Should -BeExactly 'Scope: Not known. The decider gave no answer. Complexity: Not known. The decider gave no answer. Risk: Not known. The decider gave no answer.'
    }

    It 'no answer from the decider, and a risky Paths entry: risk:risky is written, and the job waits for the owner' {
        $item = New-SfItemText -Paths '.github/workflows/ci.yml'
        $w = Get-SfWrite -ItemFile @{ path = $script:itemPath; found = $true; text = $item } -Answer $null
        @($w.add) | Should -Be @('risk:risky')
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly 'Scope: Not known. The decider gave no answer. Complexity: Not known. The decider gave no answer. The coordinator wrote the other job facts.'
    }

    It 'the decider is not sure of <Fact> only: the other facts are written, and the job waits for the owner' -ForEach @(
        @{ Fact = 'the scope'; Answer = @{ Scope = 'not-sure' }; Add = @('complexity:simple'); Why = 'Scope: Not known. The decider is not sure.' }
        @{ Fact = 'the complexity'; Answer = @{ Complexity = 'not-sure' }; Add = @('scope:one-job'); Why = 'Complexity: Not known. The decider is not sure.' }
        @{ Fact = 'the risk'; Answer = @{ Risk = 'not-sure' }; Add = @('scope:one-job', 'complexity:simple'); Why = 'Risk: Not known. The decider is not sure.' }
    ) {
        $w = Get-SfWrite -Answer (New-SfAnswer @Answer)
        @($w.add) | Should -Be $Add
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly "$Why The coordinator wrote the other job facts."
    }

    It 'a document for another job ticket is not sure for each fact' {
        $w = Get-SfWrite -Answer (New-SfAnswer -Issue 8)
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeLike 'Scope: Not known. The answer of the decider is for another job ticket or item.*'
    }

    It 'a scope and a complexity label on the job ticket stay: the decider is not read, and only the risk rules apply' {
        # The decider's answer disagrees with the labels, and it has no
        # document at all in the second case: neither matters.
        foreach ($answer in @((New-SfAnswer -Scope 'feature' -Complexity 'complex' -Risk 'risky'), $null)) {
            $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple')) -Answer $answer
            @($w.add).Count | Should -Be 0
            $w.needsOwner | Should -BeFalse
            $w.reason | Should -BeExactly $script:complete
        }
        $item = New-SfItemText -Paths '.github/workflows/ci.yml'
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:simple')) -ItemFile @{ path = $script:itemPath; found = $true; text = $item } -Answer $null
        @($w.add) | Should -Be @('risk:risky')
        $w.needsOwner | Should -BeFalse
    }

    It 'with the labels on the job ticket and the risk rules unread, the job waits for the owner: the decider is not read' {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job', 'complexity:complex')) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $null) } -Answer (New-SfAnswer -Risk 'risky')
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeTrue
        $w.reason | Should -BeExactly 'Risk: Not known. The item file has no Paths line. Whether the job changes a risky path is not known.'
    }

    It 'a scope label on the job ticket stays, and only the missing complexity comes from the decider' {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:one-job')) -Answer (New-SfAnswer -Scope 'feature' -Complexity 'complex')
        @($w.add) | Should -Be @('complexity:complex')
        $w.needsOwner | Should -BeFalse
        $w.reason | Should -BeExactly 'The coordinator wrote the job facts. Complexity: Complex.'
    }

    It 'a scope:feature label on the job ticket: nothing to write, and the decider is not read' {
        $w = Get-SfWrite -Issue (New-SfIssue -Labels @('factory:to-sort', 'scope:feature')) -Answer $null -ItemFile $null
        @($w.add).Count | Should -Be 0
        $w.needsOwner | Should -BeFalse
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
        foreach ($start in $starts) {
            foreach ($s in 'one-job', 'feature', 'not-sure') {
                foreach ($c in 'simple', 'complex', 'not-sure') {
                    foreach ($rk in 'normal', 'risky', 'not-sure') {
                        foreach ($paths in 'docs/demo.md', '.github/workflows/ci.yml') {
                            $w = Get-SfWrite -Issue (New-SfIssue -Labels (@('factory:to-sort') + $start)) -ItemFile @{ path = $script:itemPath; found = $true; text = (New-SfItemText -Paths $paths) } -Answer (New-SfAnswer -Scope $s -Complexity $c -Risk $rk)
                            $all = @($start) + @($w.add)
                            foreach ($kind in 'scope:', 'complexity:', 'risk:') {
                                @($all | Where-Object { $_.StartsWith($kind, [System.StringComparison]::OrdinalIgnoreCase) }).Count | Should -BeLessOrEqual 1 -Because "start '$($start -join ',')', answers $s $c $rk, paths $paths"
                            }
                            # The rules: a risky path always ends risky, for one job.
                            $scopeNow = @($all | Where-Object { $_ -like 'scope:*' })
                            if ($paths -ne 'docs/demo.md' -and $scopeNow -cnotcontains 'scope:feature' -and $scopeNow.Count -eq 1) { @($all | Where-Object { $_ -like 'risk:*' }).Count | Should -Be 1 }
                            $checked++
                        }
                    }
                }
            }
        }
        $checked | Should -Be 324
    }
}
