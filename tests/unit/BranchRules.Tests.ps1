#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-READY-PROOF-1 (review finding SR-02): branch protection is Passed only
# when the rules of the default branch require a pull request, require the
# status check CI result and block force pushes (design section 13). Before,
# a classic answer of HTTP 200, or any one ruleset rule, read as protected.
#
# The answers in tests/fixtures/branch-protection are shaped from GitHub's
# REST pages "Get branch protection" and "Get rules for a branch" (read
# 2026-11-29). No sandbox answer with these rules is recorded yet
# (SF-READY-RULES-PROBE-1).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    function Get-SfRuleFixture {
        <# The answer of one fixture file, as text and as data. #>
        param([Parameter(Mandatory)][string]$Name)
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "tests/fixtures/branch-protection/$Name.json"))
        $doc = ConvertFrom-Json -InputObject $text -AsHashtable -NoEnumerate
        [pscustomobject]@{ Data = $doc['answer']; Json = (ConvertTo-Json -InputObject $doc['answer'] -Depth 20 -Compress) }
    }

    function Invoke-SfRuleJoin {
        <# The joined state for one classic answer and one rules answer, through the pure functions. #>
        param([int]$ClassicStatus = 404, [string]$ClassicMessage = 'Branch not protected', $ClassicBody = $null, [int]$RulesStatus = 200, [string]$RulesMessage = '', $Rules = $null)
        InModuleScope SoftwareFactory -Parameters @{ cs = $ClassicStatus; cm = $ClassicMessage; cb = $ClassicBody; rs = $RulesStatus; rm = $RulesMessage; r = $Rules } {
            param($cs, $cm, $cb, $rs, $rm, $r)
            $classic = ConvertTo-SfBranchProtectionState -Status $cs -Message $cm -Body $cb
            $rules = ConvertTo-SfBranchRulesState -Status $rs -Message $rm -Rules $r
            Join-SfBranchProtectionState -Classic $classic -Rules $rules
        }
    }

    $script:plan = 'Upgrade to GitHub Pro or make this repository public to enable this feature.'
    $script:allThree = @('a pull request before each merge', 'the status check CI result', 'a block on force pushes')
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'the classic rule: what it asks' {

    It 'reads the full rule as all three needs' {
        $n = InModuleScope SoftwareFactory -Parameters @{ b = (Get-SfRuleFixture 'classic-full').Data } { param($b) Get-SfClassicRuleNeed -Body $b }
        $n['pullRequest'] | Should -BeTrue
        $n['ciResult'] | Should -BeTrue
        $n['noForcePush'] | Should -BeTrue
    }

    It 'reads a rule with no pull request, another check and force pushes allowed as none of them' {
        $n = InModuleScope SoftwareFactory -Parameters @{ b = (Get-SfRuleFixture 'classic-force-push-allowed').Data } { param($b) Get-SfClassicRuleNeed -Body $b }
        $n['pullRequest'] | Should -BeExactly $false
        $n['ciResult'] | Should -BeExactly $false
        $n['noForcePush'] | Should -BeExactly $false
    }

    It 'reads CI result from <Where> alone' -ForEach @(
        @{ Where = 'contexts'; Contexts = @('CI result'); Checks = @() }
        @{ Where = 'checks'; Contexts = @(); Checks = @(@{ context = 'CI result'; app_id = 15368 }) }
    ) {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_status_checks']['contexts'] = $Contexts
        $body['required_status_checks']['checks'] = $Checks
        (InModuleScope SoftwareFactory -Parameters @{ b = $body } { param($b) Get-SfClassicRuleNeed -Body $b })['ciResult'] | Should -BeTrue
    }

    It 'compares the check name with its case: "ci result" is not CI result' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_status_checks']['contexts'] = @('ci result')
        $body['required_status_checks']['checks'] = @(@{ context = 'ci result'; app_id = 1 })
        (InModuleScope SoftwareFactory -Parameters @{ b = $body } { param($b) Get-SfClassicRuleNeed -Body $b })['ciResult'] | Should -BeExactly $false
    }

    It 'reads a rule with no allow_force_pushes object as Not known for force pushes' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body.Remove('allow_force_pushes')
        $n = InModuleScope SoftwareFactory -Parameters @{ b = $body } { param($b) Get-SfClassicRuleNeed -Body $b }
        $n['noForcePush'] | Should -BeNullOrEmpty
        $n.Contains('noForcePush') | Should -BeTrue
        $n['pullRequest'] | Should -BeTrue
    }

    It 'reads an answer that is not an object as Not known for all three' {
        $n = InModuleScope SoftwareFactory { Get-SfClassicRuleNeed -Body 'x' }
        foreach ($k in 'pullRequest', 'ciResult', 'noForcePush') { $null -eq $n[$k] | Should -BeTrue -Because $k }
    }
}

Describe 'the ruleset rules: what they ask' {

    It 'reads <Name> as pull request <Pr>, CI result <Ci>, no force push <Nf>' -ForEach @(
        @{ Name = 'rules-deletion-only'; Pr = $false; Ci = $false; Nf = $false }
        @{ Name = 'rules-pull-request-no-check'; Pr = $true; Ci = $false; Nf = $false }
        @{ Name = 'rules-full'; Pr = $true; Ci = $true; Nf = $true }
    ) {
        $n = InModuleScope SoftwareFactory -Parameters @{ r = (Get-SfRuleFixture $Name).Data } { param($r) Get-SfRulesetNeed -Rules $r }
        $n['pullRequest'] | Should -BeExactly $Pr
        $n['ciResult'] | Should -BeExactly $Ci
        $n['noForcePush'] | Should -BeExactly $Nf
    }

    It 'reads a rule that is not an object as Not known for all three' {
        $n = InModuleScope SoftwareFactory { Get-SfRulesetNeed -Rules @(@{ type = 'pull_request' }, 'x') }
        foreach ($k in 'pullRequest', 'ciResult', 'noForcePush') { $null -eq $n[$k] | Should -BeTrue -Because $k }
    }

    It 'reads a required_status_checks rule with no list of checks as Not known for CI result' {
        $n = InModuleScope SoftwareFactory { Get-SfRulesetNeed -Rules @(@{ type = 'required_status_checks'; parameters = @{ strict_required_status_checks_policy = $true } }) }
        $null -eq $n['ciResult'] | Should -BeTrue
    }
}

Describe 'the joined answer: Passed only with all three' {

    It 'SR-02 scenario B: a ruleset that only blocks deletion is not protected, and names all three' {
        $r = Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-deletion-only').Data
        $r.State | Should -BeExactly 'incomplete'
        @($r.Missing) | Should -Be $script:allThree
    }

    It 'a pull request with another status check is not protected, and names the check and the force pushes' {
        $r = Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-pull-request-no-check').Data
        $r.State | Should -BeExactly 'incomplete'
        @($r.Missing) | Should -Be @('the status check CI result', 'a block on force pushes')
    }

    It 'the full ruleset is protected' {
        $r = Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-full').Data
        $r.State | Should -BeExactly 'protected'
        @($r.Missing).Count | Should -Be 0
    }

    It 'the full classic rule is protected, also when the rulesets read fails' {
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody (Get-SfRuleFixture 'classic-full').Data -RulesStatus 502
        $r.State | Should -BeExactly 'protected'
    }

    It 'a classic HTTP 200 alone is no longer protected: a weak classic rule is incomplete' {
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody (Get-SfRuleFixture 'classic-force-push-allowed').Data -Rules @()
        $r.State | Should -BeExactly 'incomplete'
        @($r.Missing) | Should -Be $script:allThree
    }

    It 'takes each need from either read: a classic CI result check and force push block, and a ruleset pull request' {
        $body = (Get-SfRuleFixture 'classic-force-push-allowed').Data
        $body['required_status_checks']['contexts'] = @('CI result')
        $body['allow_force_pushes']['enabled'] = $false
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @(@{ type = 'pull_request'; parameters = @{ required_approving_review_count = 0 } })
        $r.State | Should -BeExactly 'protected'
    }

    It 'is not protected only when both reads find no rule' {
        (Invoke-SfRuleJoin -Rules @()).State | Should -BeExactly 'not-protected'
        (Invoke-SfRuleJoin -ClassicStatus 403 -ClassicMessage $script:plan -RulesStatus 403 -RulesMessage $script:plan).State | Should -BeExactly 'not-protected'
    }

    It 'a need neither read can say is Not known, with the reason' {
        $r = Invoke-SfRuleJoin -RulesStatus 502
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Not -BeNullOrEmpty
    }

    It 'a classic rule with no force push field and no ruleset is Not known, and names the need' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body.Remove('allow_force_pushes')
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'a block on force pushes'
    }

    It 'a need that is missing stays Missing when another need is Not known' {
        $body = (Get-SfRuleFixture 'classic-force-push-allowed').Data
        $body.Remove('allow_force_pushes')
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()
        $r.State | Should -BeExactly 'incomplete'
        @($r.Missing) | Should -Be @('a pull request before each merge', 'the status check CI result')
        $r.Reason | Should -Match 'a block on force pushes'
    }
}

Describe 'the boundary reads every page of the ruleset rules' {

    It 'reads the full ruleset fixture through gh as protected, with per_page 100' {
        InModuleScope SoftwareFactory -Parameters @{ rules = (Get-SfRuleFixture 'rules-full').Json } {
            param($rules)
            $script:rulesJson = $rules
            $script:calls = [System.Collections.Generic.List[string]]::new()
            Mock gh {
                $script:calls.Add(($args -join ' '))
                if ($args -contains 'repos/contoso/app/rules/branches/main') { $global:LASTEXITCODE = 0; return $script:rulesJson }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -BeExactly 'protected'
            $rulesCalls = @($script:calls | Where-Object { $_ -match 'rules/branches/main' })
            $rulesCalls.Count | Should -Be 1
            $rulesCalls[0] | Should -Match 'per_page=100'
            $rulesCalls[0] | Should -Match 'page=1'
        }
    }

    It 'reads the full classic rule through gh as protected, with no ruleset rule' {
        InModuleScope SoftwareFactory -Parameters @{ classic = (Get-SfRuleFixture 'classic-full').Json } {
            param($classic)
            $script:classicJson = $classic
            Mock gh {
                $global:LASTEXITCODE = 0
                if ($args -contains 'repos/contoso/app/rules/branches/main') { return '[]' }
                $script:classicJson
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -BeExactly 'protected'
        }
    }

    It 'reads a second page when the first is full, and finds the rule there' {
        InModuleScope SoftwareFactory {
            $script:calls = [System.Collections.Generic.List[string]]::new()
            $full = ConvertTo-Json -InputObject @(1..100 | ForEach-Object { @{ type = 'deletion' } }) -Compress
            $second = '[{"type":"pull_request"},{"type":"non_fast_forward"},{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"CI result"}]}}]'
            $script:pages = @{ '1' = $full; '2' = $second }
            Mock gh {
                $script:calls.Add(($args -join ' '))
                if ($script:calls.Count -gt 20) { throw 'Too many gh calls.' }
                if ($args -contains 'repos/contoso/app/rules/branches/main') {
                    $page = ([regex]::Match(($args -join ' '), '(?<![a-z_])page=(\d+)')).Groups[1].Value
                    $global:LASTEXITCODE = 0
                    return $script:pages[$page]
                }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -BeExactly 'protected'
            @($script:calls | Where-Object { $_ -match 'rules/branches/main' }).Count | Should -Be 2
        }
    }

    It 'reads ten full pages as Not known, never as a complete list' {
        InModuleScope SoftwareFactory {
            $script:calls = 0
            $script:full = ConvertTo-Json -InputObject @(1..100 | ForEach-Object { @{ type = 'deletion' } }) -Compress
            Mock gh {
                $script:calls++
                if ($script:calls -gt 30) { throw 'Too many gh calls.' }
                if ($args -contains 'repos/contoso/app/rules/branches/main') { $global:LASTEXITCODE = 0; return $script:full }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.State | Should -BeExactly 'not-known'
            $r.Reason | Should -Match '10 pages'
        }
    }
}

Describe 'the words the owner reads about branch protection' {

    It 'the bootstrap names each rule that is missing' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'incomplete'; Reason = $null; Missing = @('the status check CI result', 'a block on force pushes') }) }
        $s | Should -BeExactly 'main has a branch rule. The rule does not have these: the status check CI result, a block on force pushes. Add them to a branch rule of main.'
    }

    It 'the bootstrap says what protected means' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'protected'; Reason = $null; Missing = @() }) }
        $s | Should -BeExactly 'main is protected. Its rules require a pull request and the status check CI result, and they block force pushes.'
    }

    It 'the bootstrap adds what is Not known to an incomplete rule' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'incomplete'; Reason = 'GitHub did not say whether the rules have these: a block on force pushes.'; Missing = @('the status check CI result') }) }
        $s | Should -Match 'Not known: GitHub did not say whether the rules have these: a block on force pushes\.$'
    }
}
