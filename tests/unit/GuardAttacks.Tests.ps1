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
# Some attacks are only in the text of the proof, or in the guard itself
# (SF-GUARD-ATTACK-TESTS-RAW-1). A case with raw holds the whole text, which
# goes to the guard unchanged. A case with failsIn makes one function of the
# guard throw: no value of a proof that was tried reaches the catch-all.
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

    It 'gives each case a unique id, an attack sentence and one way to attack' {
        $ids = @($script:list.cases | ForEach-Object { $_.id })
        $ids.Count | Should -BeGreaterOrEqual $script:schemaChecks.Count
        @($ids | Select-Object -Unique).Count | Should -Be $ids.Count
        foreach ($case in $script:list.cases) {
            $case.attack | Should -Not -BeNullOrEmpty -Because "case $($case.id) says what it attacks"
            # One way only: a case with raw and edits would leave the edits
            # out in silence.
            @('edits', 'raw', 'failsIn' | Where-Object { @($case[$_] | Where-Object { $null -ne $_ }).Count }).Count |
                Should -Be 1 -Because "case $($case.id) has edits, raw or failsIn"
            if ($null -ne $case.raw) { $case.Contains('from') | Should -BeFalse -Because "case $($case.id) is its own text" }
            if ($null -eq $case.edits) { $case.text | Should -Not -BeNullOrEmpty -Because "case $($case.id) names the sentence of its refusal" }
        }
    }

    It 'keeps each whole proof in raw text equal to the passing proof, but for its attack' {
        # A raw text does not follow a change to baseProof by itself. An old
        # one would be refused for its version, not for its attack.
        $want = ConvertTo-Json -InputObject $script:list.baseProof -Depth 64 -Compress
        $whole = 0
        foreach ($case in @($script:list.cases | Where-Object { $null -ne $_.raw })) {
            $value = $null
            try { $value = ConvertFrom-Json -InputObject (New-SfAttackProofJson -List $script:list -Case $case) -AsHashtable -NoEnumerate -ErrorAction Stop } catch { continue }
            if ($value -is [System.Collections.IList] -and $value.Count -eq 1) { $value = $value[0] }
            if ($value -isnot [System.Collections.IDictionary]) { continue }
            ConvertTo-Json -InputObject $value -Depth 64 -Compress | Should -BeExactly $want -Because "case $($case.id) holds baseProof"
            $whole++
        }
        $whole | Should -Be 4
    }

    It 'keeps the cases that only a raw text or an error in the guard can show' {
        # The rule "one case for each check" does not hold these: other cases
        # name the check proof too, so a removed one would leave no trace.
        $raw = @($script:list.cases | Where-Object { $null -ne $_.raw } | ForEach-Object { New-SfAttackProofJson -List $script:list -Case $_ })
        $raw.Count | Should -BeGreaterOrEqual 10
        @($raw | Select-Object -Unique).Count | Should -Be $raw.Count -Because 'two cases with one text are one attack'
        @($script:list.cases | Where-Object { $_.failsIn }).Count | Should -BeGreaterOrEqual 1
    }

    It 'sends the raw text of a case to the entry point unchanged' {
        Mock Test-SfMergeAllowed { '{"decision":"refuse"}' }
        $case = @{ id = 'x'; raw = @('{ "a": 1,', '  "a": 2 , /* x */', '', '} ') }
        $null = Invoke-SfAttackGuard -ProofJson (New-SfAttackProofJson -List $script:list -Case $case)
        $want = '{ "a": 1,' + [char]10 + '  "a": 2 , /* x */' + [char]10 + [char]10 + '} '
        Should -Invoke Test-SfMergeAllowed -Times 1 -Exactly -ParameterFilter { $ProofJson -ceq $want }
    }

    It 'changes the passing proof in every case, or the allowed variant it starts from' {
        $baseJson = New-SfAttackProofJson -List $script:list -Case $null
        # A case with failsIn attacks the guard, not the proof.
        foreach ($case in @($script:list.cases | Where-Object { $null -eq $_.failsIn })) {
            $startJson = $baseJson
            if ($null -ne $case.from) {
                $startJson = New-SfAttackProofJson -List $script:list -Case @{ id = 'start'; from = $case.from; edits = @() }
            }
            New-SfAttackProofJson -List $script:list -Case $case | Should -Not -Be $startJson -Because "case $($case.id) must change the proof it starts from"
        }
    }

    It 'starts a case only from an allowed variant of the list' {
        $bad = @{ id = 'x'; from = 'no-such-variant'; edits = @(@{ op = 'set'; path = @('factoryPaused'); value = $true }) }
        { New-SfAttackProofJson -List $script:list -Case $bad } | Should -Throw '*not one allowed variant*'
        $fromCount = 0
        foreach ($case in @($script:list.cases | Where-Object { $null -ne $_.from })) {
            Get-SfAttackVariant -List $script:list -Case $case | Should -Not -BeNullOrEmpty -Because "case $($case.id) names a variant"
            $fromCount++
        }
        # The shared-account cases (SF-VERDICT-SOURCE-1) start from a variant.
        $fromCount | Should -BeGreaterOrEqual 5
    }

    It 'leaves the list as it was after it builds every proof' {
        # An edit that wrote into the list's own value objects changed the
        # allowed variant for every case after it (found in the fix round).
        $before = ConvertTo-Json -InputObject (Get-SfAttackList -RepoRoot $script:repoRoot) -Depth 64 -Compress
        $fresh = Get-SfAttackList -RepoRoot $script:repoRoot
        foreach ($case in $fresh.cases) { $null = New-SfAttackProofJson -List $fresh -Case $case }
        ConvertTo-Json -InputObject $fresh -Depth 64 -Compress | Should -BeExactly $before
    }

    It 'finds each kind of wrong answer in a planted guard result' {
        # Each rule of Get-SfAttackProblem must be able to fail: a planted
        # result that breaks one rule gives the one sentence of that rule.
        $case = @{ id = 'x'; check = 'gaming'; outcome = 'refused'; alsoChecks = @('review') }
        $good = '{"schemaVersion":3,"decision":"refuse","headCommit":"' + $script:baseHead + '","pullRequest":42,"reasons":[{"check":"gaming","outcome":"refused","text":"a"},{"check":"review","outcome":"refused","text":"b"}]}'
        $plant = {
            param([string]$directJson, [string]$publicJson)
            if (-not $publicJson) { $publicJson = $directJson }
            Get-SfAttackProblem -Case $case -BaseHead $script:baseHead -Result ([ordered]@{
                    directJson = $directJson; publicJson = $publicJson
                    direct = (ConvertFrom-Json -InputObject $directJson -AsHashtable); public = (ConvertFrom-Json -InputObject $publicJson -AsHashtable)
                })
        }
        @(& $plant $good).Count | Should -Be 0
        & $plant ($good -replace '"refuse"', '"allow"') | Should -BeLike "*gave 'allow', not refuse*"
        & $plant ($good -replace '"headCommit":"[0-9a-f]+"', '"headCommit":"9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a"') | Should -BeLike '*not for the head commit*'
        & $plant $good ($good -replace '"text":"a"', '"text":"c"') | Should -BeLike '*give different decisions*'
        & $plant ($good -replace '"check":"review"', '"check":"version"') | Should -Contain 'The guard refused for another check too: version:refused.'
        & $plant ($good -replace '"check":"review"', '"check":"gaming"') | Should -BeLike '*No reason has the check review*alsoChecks*'
        & $plant ($good -replace '"check":"gaming","outcome":"refused"', '"check":"gaming","outcome":"notKnown"') | Should -BeLike '*No reason has the check gaming with the outcome refused*'
    }

    It 'finds a wrong answer to a case with text or onlyEntryPoint in a planted guard result' {
        $refuse = '{"decision":"refuse","headCommit":null,"reasons":[{"check":"proof","outcome":"notKnown","text":"a"}]}'
        $allow = '{"decision":"allow","headCommit":"' + $script:baseHead + '","reasons":[]}'
        $plant = {
            param($Case, [string]$directJson, [string]$publicJson)
            Get-SfAttackProblem -Case $Case -BaseHead $script:baseHead -Result ([ordered]@{
                    directJson = $directJson; publicJson = $publicJson
                    direct = (ConvertFrom-Json -InputObject $directJson -AsHashtable); public = (ConvertFrom-Json -InputObject $publicJson -AsHashtable)
                })
        }
        $case = @{ id = 'x'; check = 'proof'; outcome = 'notKnown'; text = 'a' }
        @(& $plant $case $refuse $refuse).Count | Should -Be 0
        $case.text = 'A'
        & $plant $case $refuse $refuse | Should -BeExactly "The reason is 'a', not 'A'."
        $case = @{ id = 'x'; check = 'proof'; outcome = 'notKnown'; text = 'a'; onlyEntryPoint = $true }
        @(& $plant $case $allow $refuse).Count | Should -Be 0
        & $plant $case $refuse $refuse | Should -BeLike '*not the only refusal*'
        & $plant $case $allow $allow | Should -Contain "The guard gave 'allow', not refuse."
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

    It 'allows each allowed variant, so a case that starts from one is refused by its own edits' {
        $variants = @($script:list.allowedVariants)
        $variants.Count | Should -BeGreaterOrEqual 1
        foreach ($variant in $variants) {
            $json = New-SfAttackProofJson -List $script:list -Case @{ id = 'start'; from = $variant.id; edits = @() }
            $json | Should -Not -Be (New-SfAttackProofJson -List $script:list -Case $null) -Because "variant $($variant.id) must change the passing proof"
            $schemaErrors = $null
            $valid = Test-Json -Json $json -Schema $script:proofSchema -ErrorAction SilentlyContinue -ErrorVariable schemaErrors
            $valid | Should -BeTrue -Because "variant $($variant.id) must be a real merge proof: $($schemaErrors | ForEach-Object { $_.Exception.Message })"
            $result = Invoke-SfAttackGuard -ProofJson $json
            $result.direct.decision | Should -Be 'allow' -Because "variant $($variant.id): $(@($result.direct.reasons | ForEach-Object { $_.text }) -join ' ')"
            $result.public.decision | Should -Be 'allow'
        }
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
        $failsIn = $case[0].failsIn
        if ($failsIn) { Mock -ModuleName SoftwareFactory $failsIn { throw 'an error nobody foresaw' } }
        $result = Invoke-SfAttackGuard -ProofJson (New-SfAttackProofJson -List $script:list -Case $case[0])
        # Both ways ran into the planted error, so it is what refused.
        if ($failsIn) { Should -Invoke -ModuleName SoftwareFactory $failsIn -Times 2 -Exactly }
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
        # A -ForEach that binds to nothing passes with no test run. The cases
        # of the discovery phase are not visible here (Pester 5 keeps the two
        # phases apart), so each case that passed counts itself, and the count
        # is held to the list as the run phase reads it. A case that failed
        # does not count, so this test fails with it.
        @($script:list.cases).Count | Should -BeGreaterOrEqual $script:schemaChecks.Count
        $script:ran | Should -Be @($script:list.cases).Count
    }
}
