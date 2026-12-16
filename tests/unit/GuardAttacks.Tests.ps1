#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-GUARD-ATTACK-TESTS-1: the fixed list of bad merges that the guard must
# refuse (design section 5, Merging; CLAUDE.md hard rules 12 and 13).
#
# No person approves a change to the trust paths (SF-TRUST-PATH-APPROVAL-1).
# This list is one of the four checks that take the place of that approval.
# tests/unit/Guard.Tests.ps1 tests each refusal beside the code. This file
# runs one list, held in tests/fixtures/guard-attacks/attacks.json, on every
# pull request (tools/Invoke-SfTests.ps1 runs every file in tests/unit).
#
# Each case runs the REAL guard two ways: Get-SfGuardDecision in the module,
# and Test-SfMergeAllowed, its public entry point. Both must refuse, every
# reason must be of the case's check, and one reason must have the case's
# outcome. A reason of another check fails the case: then the case would pass
# on another refusal while its own refusal is gone.
#
# The test fails when one value of check in schemas/guard-decision.schema.json
# has no case. A new check in the schema needs its attack case first.

BeforeDiscovery {
    $script:discoveryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    $listText = [System.IO.File]::ReadAllText((Join-Path $script:discoveryRoot 'tests/fixtures/guard-attacks/attacks.json'))
    $script:attackCases = @((ConvertFrom-Json -InputObject $listText -AsHashtable).cases | ForEach-Object {
            @{ Id = $_.id; Check = $_.check; Outcome = $_.outcome; Attack = $_.attack }
        })
}

BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    . (Join-Path $PSScriptRoot '_GuardAttacks.ps1')

    $script:list = Get-SfAttackList -RepoRoot $script:repoRoot
    $script:schemaChecks = Get-SfAttackSchemaCheck -RepoRoot $script:repoRoot
    $script:decisionSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/guard-decision.schema.json'))
    $script:proofSchema = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/merge-proof.schema.json'))
    $script:baseHead = $script:list.baseProof.headCommit
    $script:ran = 0
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the attack list: its shape' {

    It 'reads the check values from the guard decision schema' {
        # A read that finds nothing would make every coverage test pass.
        $script:schemaChecks.Count | Should -BeGreaterOrEqual 15
        $script:schemaChecks | Should -Contain 'ciResult'
        $script:schemaChecks | Should -Contain 'releaseStop'
    }

    It 'has one case at least for every check value of the guard decision schema' {
        $missing = Get-SfAttackMissingCheck -SchemaCheck $script:schemaChecks -Case @($script:list.cases)
        $missing -join ', ' | Should -BeNullOrEmpty -Because 'each check of the guard needs an attack case'
    }

    It 'finds a check value with no case, when one is planted' {
        # The coverage rule must be able to fail: a new schema value with no case.
        $planted = @($script:schemaChecks) + 'plantedCheck'
        Get-SfAttackMissingCheck -SchemaCheck $planted -Case @($script:list.cases) | Should -Be @('plantedCheck')
        $oneGone = @($script:list.cases | Where-Object { $_.check -cne 'factoryPaused' })
        Get-SfAttackMissingCheck -SchemaCheck $script:schemaChecks -Case $oneGone | Should -Be @('factoryPaused')
    }

    It 'names only check values of the schema, and only refused or notKnown' {
        foreach ($case in $script:list.cases) {
            $script:schemaChecks | Should -Contain $case.check -Because "case $($case.id) names a check"
            $case.outcome | Should -BeIn @('refused', 'notKnown') -Because "case $($case.id) names an outcome"
            foreach ($alsoCheck in @($case.alsoChecks | Where-Object { $null -ne $_ })) {
                $script:schemaChecks | Should -Contain $alsoCheck -Because "case $($case.id) names a check in alsoChecks"
                $alsoCheck | Should -Not -BeExactly $case.check -Because "case $($case.id) names its own check in alsoChecks"
            }
        }
    }

    It 'gives each case a unique id, an attack sentence and one edit at least' {
        $ids = @($script:list.cases | ForEach-Object { $_.id })
        $ids.Count | Should -BeGreaterOrEqual $script:schemaChecks.Count
        @($ids | Select-Object -Unique).Count | Should -Be $ids.Count
        foreach ($case in $script:list.cases) {
            $case.attack | Should -Not -BeNullOrEmpty -Because "case $($case.id) says what it attacks"
            @($case.edits).Count | Should -BeGreaterOrEqual 1 -Because "case $($case.id) changes the passing proof"
        }
    }

    It 'changes the passing proof in every case' {
        $baseJson = New-SfAttackProofJson -List $script:list -Case $null
        foreach ($case in $script:list.cases) {
            New-SfAttackProofJson -List $script:list -Case $case | Should -Not -Be $baseJson -Because "case $($case.id) must change the proof"
        }
    }

    It 'throws on an edit that reaches no field' {
        $bad = @{ id = 'x'; edits = @(@{ op = 'set'; path = @('review', 'nothing', 'verdict'); value = 'FIX' }) }
        { New-SfAttackProofJson -List $script:list -Case $bad } | Should -Throw '*names no field*'
        $badOp = @{ id = 'x'; edits = @(@{ op = 'merge'; path = @('review'); value = 1 }) }
        { New-SfAttackProofJson -List $script:list -Case $badOp } | Should -Throw '*not set, remove or append*'
    }
}

Describe 'the attack list: the passing proof' {

    It 'is a merge proof that matches its schema' {
        $json = New-SfAttackProofJson -List $script:list -Case $null
        $schemaErrors = $null
        $valid = Test-Json -Json $json -Schema $script:proofSchema -ErrorAction SilentlyContinue -ErrorVariable schemaErrors
        $valid | Should -BeTrue -Because "baseProof must be a real merge proof: $($schemaErrors | ForEach-Object { $_.Exception.Message })"
    }

    It 'is allowed by the real guard, so each refusal comes from its case alone' {
        $result = Invoke-SfAttackGuard -ProofJson (New-SfAttackProofJson -List $script:list -Case $null)
        $result.direct.decision | Should -Be 'allow'
        $result.public.decision | Should -Be 'allow'
        $result.direct.headCommit | Should -BeExactly $script:baseHead
        @($result.direct.reasons).Count | Should -Be 0
    }

    It 'runs the guard function of the module file, not a copy' {
        $file = & (Get-Module SoftwareFactory) { (Get-Command Get-SfGuardDecision -CommandType Function).ScriptBlock.File }
        $want = Join-Path $script:repoRoot 'src/SoftwareFactory/Private/guard/Get-SfGuardDecision.ps1'
        [System.IO.Path]::GetFullPath($file) | Should -BeExactly ([System.IO.Path]::GetFullPath($want))
        Get-Command Get-SfGuardDecision -ErrorAction SilentlyContinue | Should -BeNullOrEmpty -Because 'no copy of the guard is in the test scope'
    }
}

Describe 'the attack list: the guard refuses each attack' {

    It '<Id>: refuses with <Check> (<Outcome>) when <Attack>' -ForEach $script:attackCases {
        $case = @($script:list.cases | Where-Object { $_.id -ceq $Id })
        $case.Count | Should -Be 1
        $result = Invoke-SfAttackGuard -ProofJson (New-SfAttackProofJson -List $script:list -Case $case[0])
        foreach ($json in @($result.directJson, $result.publicJson)) {
            $schemaErrors = $null
            $valid = Test-Json -Json $json -Schema $script:decisionSchema -ErrorAction SilentlyContinue -ErrorVariable schemaErrors
            $valid | Should -BeTrue -Because "the decision must match its schema: $($schemaErrors | ForEach-Object { $_.Exception.Message })"
        }
        $problems = Get-SfAttackProblem -Case $case[0] -Result $result -BaseHead $script:baseHead
        $problems -join ' ' | Should -BeNullOrEmpty
        $script:ran++
    }

    It 'ran every case of the list' {
        # A -ForEach that binds to nothing passes with no test run.
        $script:attackCases.Count | Should -Be @($script:list.cases).Count
        $script:ran | Should -Be @($script:list.cases).Count
    }
}
