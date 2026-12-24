#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-ROUTE-RISK-LABEL-1: the branch risk step (design section 5, The branch
# risk step). Get-SfBranchRisk is pure: it takes GitHub's compare of the
# default branch's head with the job's head commit and main's settings, and
# says whether the branch changes a risky path. Test-SfBranchRiskNeed says
# when the coordinator reads the changed files at all. A list it cannot read
# is Not known, never "not risky" (hard rule 13).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:settingsText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json'))
    $script:settings = InModuleScope SoftwareFactory -Parameters @{ t = $script:settingsText } { param($t) Read-SfTargetSettings -Json $t }

    # Each Not known reason names the owner's step (review of SF-ROUTE-RISK-LABEL-1).
    $script:ownerStep = ' Add the risk label to the job ticket. Then the security reviewer reads the branch.'

    function New-SfCompare {
        <# GitHub's compare answer, in its shape: files with filename, and previous_filename for a rename. #>
        param([object[]]$Files)
        $list = [System.Collections.Generic.List[object]]::new()
        foreach ($f in $Files) {
            if ($f -is [string]) { $list.Add([ordered]@{ filename = $f; status = 'modified' }) }
            else { $list.Add($f) }
        }
        [ordered]@{ status = 'ahead'; merge_base_commit = [ordered]@{ sha = 'c' * 40 }; files = $list.ToArray() }
    }
    function Get-SfRisk {
        param($Compare, $Settings = $script:settings)
        InModuleScope SoftwareFactory -Parameters @{ c = $Compare; s = $Settings } { param($c, $s) Get-SfBranchRisk -Compare $c -Settings $s }
    }
    function Test-SfNeed {
        param([AllowEmptyString()][string]$State, [string[]]$Labels = @(), [AllowNull()][object]$Head = ('a' * 40))
        InModuleScope SoftwareFactory -Parameters @{ st = $State; l = $Labels; h = $Head } { param($st, $l, $h) Test-SfBranchRiskNeed -State $st -Labels $l -Head $h }
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'Get-SfBranchRisk: the changed files of the branch, by the guard''s classifier' {

    It 'a file on a risky path of main''s settings is risky' {
        $r = Get-SfRisk (New-SfCompare @('docs/readme.md', 'src/SoftwareFactory/Private/external/New.ps1'))
        $r.result | Should -BeExactly 'risky'
        # The step table says what it wrote; the rule only names a Not known.
        $r.reason | Should -BeNullOrEmpty
    }

    It 'a file on the floor of risky paths is risky, though the settings do not name it' {
        (Get-SfRisk (New-SfCompare @('docs/readme.md', 'AGENTS.md'))).result | Should -BeExactly 'risky'
    }

    It 'a renamed file counts with its old path too: a move out of a risky folder is risky' {
        $moved = [ordered]@{ filename = 'docs/old-ci.yml'; previous_filename = '.github/workflows/ci.yml'; status = 'renamed' }
        (Get-SfRisk (New-SfCompare @($moved))).result | Should -BeExactly 'risky'
    }

    It 'files on no risky path are normal' {
        $r = Get-SfRisk (New-SfCompare @('docs/readme.md', 'src/app/main.js'))
        $r.result | Should -BeExactly 'normal'
        $r.reason | Should -BeNullOrEmpty
    }

    It 'a list of 299 normal files is read; 300 files can be cut short and are Not known' {
        $files299 = @(1..299 | ForEach-Object { "docs/f$_.md" })
        (Get-SfRisk (New-SfCompare $files299)).result | Should -BeExactly 'normal'
        $r = Get-SfRisk (New-SfCompare (@($files299) + 'docs/f300.md'))
        $r.result | Should -BeExactly 'not-known'
        $r.reason | Should -BeExactly ('Not known: the branch changes 300 files or more. The factory reads at most 300 changed files, so it cannot see the whole list.' + $script:ownerStep)
    }

    It 'a risky file in a list of 300 or more is still Not known: the rule does not depend on the order' {
        $files = @('AGENTS.md') + @(1..299 | ForEach-Object { "docs/f$_.md" })
        (Get-SfRisk (New-SfCompare $files)).result | Should -BeExactly 'not-known'
    }

    It '<What> is Not known, never normal' -ForEach @(
        @{ What = 'no compare'; Compare = $null; Why = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a compare with no files list'; Compare = [ordered]@{ status = 'ahead' }; Why = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a files field that is not a list'; Compare = [ordered]@{ files = 'x' }; Why = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'an empty list'; Compare = [ordered]@{ files = @() }; Why = 'Not known: GitHub listed no changed file for the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a file with no name'; Compare = [ordered]@{ files = @([ordered]@{ status = 'added' }) }; Why = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a file with an empty name'; Compare = [ordered]@{ files = @([ordered]@{ filename = '' }) }; Why = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
        @{ What = 'a rename with an empty old name'; Compare = [ordered]@{ files = @([ordered]@{ filename = 'a.md'; previous_filename = '' }) }; Why = 'Not known: the coordinator could not read the changed files of the branch. Add the risk label to the job ticket. Then the security reviewer reads the branch.' }
    ) {
        $r = Get-SfRisk $Compare
        $r.result | Should -BeExactly 'not-known'
        $r.reason | Should -BeExactly $Why
    }

    It 'settings that were not read are Not known, also for a list with a risky file' {
        foreach ($s in @($null, [pscustomobject]@{ risk = @{} })) {
            $r = Get-SfRisk (New-SfCompare @('AGENTS.md')) -Settings $s
            $r.result | Should -BeExactly 'not-known'
            $r.reason | Should -BeExactly ('Not known: the coordinator could not read the risky paths of the settings file.' + $script:ownerStep)
        }
    }
}

Describe 'Test-SfBranchRiskNeed: when the coordinator reads the changed files' {

    It 'at <State> with a head commit and no risk label: <Want>' -ForEach @(
        @{ State = 'building'; Want = $true }
        @{ State = 'review'; Want = $true }
        @{ State = 'ready'; Want = $false }
        @{ State = 'ci'; Want = $false }
        @{ State = 'merged'; Want = $false }
        @{ State = 'to-sort'; Want = $false }
        @{ State = ''; Want = $false }
    ) {
        Test-SfNeed -State $State | Should -Be $Want
    }

    It 'no head commit: nothing to read' {
        Test-SfNeed -State 'review' -Head $null | Should -BeFalse
        Test-SfNeed -State 'building' -Head '' | Should -BeFalse
    }

    It 'any risk: label, in any case, means no read (SF-RISK-LABEL-CASE-1; the rule was with its case before)' {
        Test-SfNeed -State 'review' -Labels @('factory:review', 'risk:risky') | Should -BeFalse
        Test-SfNeed -State 'building' -Labels @('factory:building', 'risk:github') | Should -BeFalse
        Test-SfNeed -State 'review' -Labels @('factory:review', 'RISK:risky') | Should -BeFalse
    }

    It 'reads each label of the shared fixture as the fixture says (SF-RISK-LABEL-CASE-1)' {
        $cases = @(([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/risk-labels.json')) | ConvertFrom-Json -AsHashtable)['cases'])
        $cases.Count | Should -Be 18
        foreach ($c in $cases) { Test-SfNeed -State 'review' -Labels @('factory:review', $c.label, 'round:1') | Should -Be (-not $c.risky) -Because "label '$($c.label)'" }
    }
}

Describe 'Test-SfRiskLabel: the one rule for a risk label (SF-RISK-LABEL-CASE-1)' {

    It 'reads each label of the shared fixture in the language settings <Culture>' -ForEach @(@{ Culture = 'en-US' }, @{ Culture = 'tr-TR' }) {
        # With tr-TR, the lower case of I is not i: -ilike misses RISK:.
        $cases = @(([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/risk-labels.json')) | ConvertFrom-Json -AsHashtable)['cases'])
        $cases.Count | Should -Be 18
        $before = [cultureinfo]::CurrentCulture
        try {
            [cultureinfo]::CurrentCulture = $Culture
            foreach ($c in $cases) {
                InModuleScope SoftwareFactory -Parameters @{ l = $c.label } { param($l) Test-SfRiskLabel -Labels @($l) } | Should -Be $c.risky -Because "label '$($c.label)'"
            }
        }
        finally { [cultureinfo]::CurrentCulture = $before }
    }

    It 'no labels, or an entry that is not text, is no risk label and does not throw' {
        InModuleScope SoftwareFactory { Test-SfRiskLabel -Labels $null } | Should -BeFalse
        InModuleScope SoftwareFactory { Test-SfRiskLabel -Labels @() } | Should -BeFalse
        InModuleScope SoftwareFactory { Test-SfRiskLabel -Labels @($null, 7, 'round:1') } | Should -BeFalse
        InModuleScope SoftwareFactory { Test-SfRiskLabel -Labels @($null, 'round:1', 'Risk:risky') } | Should -BeTrue
    }
}
