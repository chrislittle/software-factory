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
        # SF-READY-BYPASS-1: -Rulesets is the answer of the rulesets read
        # (default: an empty list, so nobody can bypass); -NoRulesetsRead
        # passes no answer, as when the read failed.
        param([int]$ClassicStatus = 404, [string]$ClassicMessage = 'Branch not protected', $ClassicBody = $null, [int]$RulesStatus = 200, [string]$RulesMessage = '', $Rules = $null, [object[]]$Rulesets = @(), [switch]$NoRulesetsRead)
        $sets = [System.Collections.Generic.List[object]]::new()
        foreach ($set in $Rulesets) { $sets.Add($set) }
        if ($NoRulesetsRead) { $sets = $null }
        InModuleScope SoftwareFactory -Parameters @{ cs = $ClassicStatus; cm = $ClassicMessage; cb = $ClassicBody; rs = $RulesStatus; rm = $RulesMessage; r = $Rules; s = $sets } {
            param($cs, $cm, $cb, $rs, $rm, $r, $s)
            $classic = ConvertTo-SfBranchProtectionState -Status $cs -Message $cm -Body $cb
            $rules = ConvertTo-SfBranchRulesState -Status $rs -Message $rm -Rules $r -Rulesets $s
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
        @{ Where = 'checks'; Contexts = @(); Checks = @(@{ context = 'CI result'; app_id = 12345 }) }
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
        # SF-READY-BYPASS-1: the fixture lets admins bypass the classic rule;
        # a rule that admins can bypass gives no need, so this case turns it on.
        $body['enforce_admins']['enabled'] = $true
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
                # SF-READY-BYPASS-1: rules that apply also need the rulesets read.
                if ($args -contains 'repos/contoso/app/rulesets') { $global:LASTEXITCODE = 0; return '[]' }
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
                if ($args -contains 'repos/contoso/app/rulesets') { $global:LASTEXITCODE = 0; return '[]' }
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

# SF-READY-BYPASS-1 (review finding SR-02): a rule that an account can
# bypass does not hold for that account. The shapes are from GitHub's REST
# pages "Get branch protection" (enforce_admins, bypass_pull_request_allowances,
# checks[].app_id) and "Get all repository rulesets" (enforcement, target,
# bypass_actors, required_status_checks[].integration_id), read 2026-11-30.
# Every bypass is Missing, except the bypass of the merge GitHub App that the
# merge identity read finds (SF-MERGE-IDENTITY-BYPASS-1, at the end of this
# file).

Describe 'the classic rule: who may bypass it' {

    It 'reads enforce_admins true as nobody' {
        $b = InModuleScope SoftwareFactory -Parameters @{ b = (Get-SfRuleFixture 'classic-full').Data } { param($b) Get-SfClassicBypass -Body $b }
        $b['Known'] | Should -BeExactly $true
        @($b['Entries']).Count | Should -Be 0
    }

    It 'enforce_admins false is Missing, and the line names the admins' {
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody (Get-SfRuleFixture 'classic-admins-not-enforced').Data -Rules @()
        $r.State | Should -BeExactly 'incomplete'
        @($r.Missing).Count | Should -Be 0
        @($r.Bypass) | Should -Be @('The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off.')
    }

    It 'enforce_admins with no boolean enabled is Not known, and the reason says so' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['enforce_admins'] = @{ url = 'https://api.github.com/repos/contoso/app/branches/main/protection/enforce_admins' }
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'applies to admins'
    }

    It 'a pull request bypass list with a <Kind> is Missing for the pull request only' -ForEach @(
        @{ Kind = 'user'; Allow = @{ users = @(@{ login = 'contoso-builder' }); teams = @(); apps = @() }; Who = 'the user contoso-builder' }
        @{ Kind = 'team'; Allow = @{ users = @(); teams = @(@{ slug = 'contoso-team' }); apps = @() }; Who = 'the team contoso-team' }
        @{ Kind = 'GitHub App'; Allow = @{ users = @(); teams = @(); apps = @(@{ slug = 'contoso-app' }) }; Who = 'the GitHub App contoso-app' }
    ) {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_pull_request_reviews']['bypass_pull_request_allowances'] = $Allow
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()
        $r.State | Should -BeExactly 'incomplete'
        @($r.Bypass) | Should -Be @("The classic branch rule lets $Who merge with no pull request.")
        # The bypass is of the pull request alone: a ruleset pull request covers it.
        $r2 = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @(@{ type = 'pull_request'; parameters = @{ required_approving_review_count = 0 } })
        $r2.State | Should -BeExactly 'protected'
    }

    It 'an empty pull request bypass list is nobody' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_pull_request_reviews']['bypass_pull_request_allowances'] = @{ users = @(); teams = @(); apps = @() }
        (Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()).State | Should -BeExactly 'protected'
    }

    It 'a pull request bypass list that is not an object is Not known' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_pull_request_reviews']['bypass_pull_request_allowances'] = 'x'
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'pull request'
    }

    It 'a pull request bypass list whose <Key> is not a list is Not known' -ForEach @(
        @{ Key = 'users' }
        @{ Key = 'teams' }
        @{ Key = 'apps' }
    ) {
        # Review round 1: only the object shape was tested; each list is too.
        $body = (Get-SfRuleFixture 'classic-full').Data
        $allow = @{ users = @(); teams = @(); apps = @() }
        $allow[$Key] = 'x'
        $body['required_pull_request_reviews']['bypass_pull_request_allowances'] = $allow
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'merge with no pull request'
    }

    It 'a classic rule that admins can bypass is covered by a full ruleset that nobody can bypass' {
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody (Get-SfRuleFixture 'classic-admins-not-enforced').Data -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-no-bypass').Data
        $r.State | Should -BeExactly 'protected'
        @($r.Bypass).Count | Should -Be 0
    }

    It 'a need that only a bypassed read gives is Missing through the bypass, not as a missing rule' {
        # The classic rule (admins not enforced) gives the pull request; the
        # ruleset gives CI result and the force push block with no bypass.
        $rules = @(@{ type = 'non_fast_forward' }, @{ type = 'required_status_checks'; parameters = @{ required_status_checks = @(@{ context = 'CI result'; integration_id = 12345 }) } })
        $body = (Get-SfRuleFixture 'classic-admins-not-enforced').Data
        $body['required_status_checks']['contexts'] = @('build')
        $body['required_status_checks']['checks'] = @(@{ context = 'build'; app_id = 12345 })
        $body['allow_force_pushes']['enabled'] = $true
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules $rules -Rulesets (Get-SfRuleFixture 'rulesets-no-bypass').Data
        $r.State | Should -BeExactly 'incomplete'
        @($r.Missing).Count | Should -Be 0
        @($r.Bypass) | Should -Be @('The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off.')
    }
}

Describe 'the rulesets: who may bypass them' {

    It 'an active branch ruleset with bypass actors is Missing, and the line names each actor' {
        $r = Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-bypass-actors').Data
        $r.State | Should -BeExactly 'incomplete'
        @($r.Missing).Count | Should -Be 0
        @($r.Bypass) | Should -Be @(
            'The ruleset "main rules" lets the GitHub App with id 12345 bypass it.'
            'The ruleset "main rules" lets organization admins bypass it.'
        )
    }

    It 'a ruleset with an empty bypass list is protected' {
        (Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-no-bypass').Data).State | Should -BeExactly 'protected'
    }

    It 'names the <Type> actor as <Who>' -ForEach @(
        @{ Type = 'Integration'; Id = 12345; Who = 'the GitHub App with id 12345' }
        @{ Type = 'OrganizationAdmin'; Id = $null; Who = 'organization admins' }
        @{ Type = 'RepositoryRole'; Id = 5; Who = 'the repository role with id 5' }
        @{ Type = 'Team'; Id = 7; Who = 'the team with id 7' }
        @{ Type = 'DeployKey'; Id = $null; Who = 'deploy keys' }
        @{ Type = 'User'; Id = 8; Who = 'the user with id 8' }
        @{ Type = 'EnterpriseOwner'; Id = $null; Who = 'an actor of type EnterpriseOwner' }
    ) {
        $sets = @(@{ id = 1; name = 'r'; target = 'branch'; source = 'contoso/app'; enforcement = 'active'; bypass_actors = @(@{ actor_id = $Id; actor_type = $Type; bypass_mode = 'always' }) })
        $b = InModuleScope SoftwareFactory -Parameters @{ s = $sets } { param($s) ConvertTo-SfRulesetBypass -Rulesets $s }
        $b['Known'] | Should -BeExactly $true
        @($b['Entries'] | ForEach-Object { $_['Sentence'] }) | Should -Be @("The ruleset ""r"" lets $Who bypass it.")
    }

    It 'a ruleset that is disabled, in evaluate mode or for tags does not count' {
        $sets = @((Get-SfRuleFixture 'rulesets-bypass-actors').Data | Where-Object { $_['id'] -ne 103 })
        $sets.Count | Should -Be 3
        $b = InModuleScope SoftwareFactory -Parameters @{ s = $sets } { param($s) ConvertTo-SfRulesetBypass -Rulesets $s }
        $b['Known'] | Should -BeExactly $true
        @($b['Entries']).Count | Should -Be 0
    }

    It 'an active branch ruleset with no bypass_actors field is Not known, and names the ruleset' {
        $r = Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-no-bypass-field').Data
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'did not give the bypass list of the ruleset "main rules"'
    }

    It 'a ruleset that is <Case> is Not known' -ForEach @(
        @{ Case = 'not an object'; Set = 'x' }
        @{ Case = 'with no enforcement'; Set = @{ id = 1; name = 'r'; target = 'branch'; bypass_actors = @() } }
        @{ Case = 'with a bypass actor with no type'; Set = @{ id = 1; name = 'r'; target = 'branch'; enforcement = 'active'; bypass_actors = @(@{ actor_id = 1 }) } }
    ) {
        $b = InModuleScope SoftwareFactory -Parameters @{ s = @($Set) } { param($s) ConvertTo-SfRulesetBypass -Rulesets $s }
        $b['Known'] | Should -BeExactly $false
        $b['Reason'] | Should -Not -BeNullOrEmpty
    }

    It 'ruleset rules with no rulesets read are Not known, never Passed' {
        $r = Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-full').Data -NoRulesetsRead
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'rulesets of the repository'
    }

    It 'a read that does not say who may bypass it is Not known, never nobody' {
        $r = InModuleScope SoftwareFactory {
            $all = [ordered]@{ pullRequest = $true; ciResult = $true; noForcePush = $true }
            Join-SfBranchProtectionState -Classic ([ordered]@{ State = 'protected'; Reason = $null; Needs = $all }) -Rules ([ordered]@{ State = 'none'; Reason = $null; Needs = [ordered]@{ pullRequest = $false; ciResult = $false; noForcePush = $false } })
        }
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'who can bypass the rules'
    }

    It 'a bypassed ruleset is covered by a full classic rule that admins cannot bypass' {
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody (Get-SfRuleFixture 'classic-full').Data -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-bypass-actors').Data
        $r.State | Should -BeExactly 'protected'
    }

    It 'both reads bypassed name both bypasses' {
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody (Get-SfRuleFixture 'classic-admins-not-enforced').Data -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-bypass-actors').Data
        $r.State | Should -BeExactly 'incomplete'
        @($r.Bypass) | Should -Be @(
            'The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off.'
            'The ruleset "main rules" lets the GitHub App with id 12345 bypass it.'
            'The ruleset "main rules" lets organization admins bypass it.'
        )
    }
}

Describe 'the status check CI result: which GitHub App reports it' {

    BeforeAll {
        $script:noAppNote = 'No rule names the GitHub App that must report the status check CI result, so any GitHub App can report it.'
    }

    It 'a classic check with an app id gives no note' {
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody (Get-SfRuleFixture 'classic-full').Data -Rules @()
        $r.State | Should -BeExactly 'protected'
        @($r.Notes).Count | Should -Be 0
    }

    It 'a classic check with app id <Shown> is named' -ForEach @(
        @{ Shown = 'null'; AppId = $null }
        @{ Shown = '-1'; AppId = -1 }
    ) {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_status_checks']['checks'] = @(@{ context = 'CI result'; app_id = $AppId })
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()
        $r.State | Should -BeExactly 'protected'
        @($r.Notes) | Should -Be @($script:noAppNote)
    }

    It 'a classic CI result in contexts alone is named' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_status_checks']['checks'] = @()
        @((Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules @()).Notes) | Should -Be @($script:noAppNote)
    }

    It 'a ruleset check with no integration_id is named, and one with it is not' {
        $rules = (Get-SfRuleFixture 'rules-full').Data
        @((Invoke-SfRuleJoin -Rules $rules -Rulesets (Get-SfRuleFixture 'rulesets-no-bypass').Data).Notes).Count | Should -Be 0
        foreach ($rule in $rules) { if ($rule['type'] -eq 'required_status_checks') { $rule['parameters']['required_status_checks'][0].Remove('integration_id') } }
        $r = Invoke-SfRuleJoin -Rules $rules -Rulesets (Get-SfRuleFixture 'rulesets-no-bypass').Data
        $r.State | Should -BeExactly 'protected'
        @($r.Notes) | Should -Be @($script:noAppNote)
    }

    It 'one rule that names the app is enough, when another names none' {
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_status_checks']['checks'] = @(@{ context = 'CI result'; app_id = $null })
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-no-bypass').Data
        $r.State | Should -BeExactly 'protected'
        @($r.Notes).Count | Should -Be 0
    }

    It 'an app that only a bypassed rule names does not count' {
        # The ruleset names the app, but its bypass list is not empty; the
        # classic rule enforces CI result with no app.
        $body = (Get-SfRuleFixture 'classic-full').Data
        $body['required_status_checks']['checks'] = @(@{ context = 'CI result'; app_id = $null })
        $r = Invoke-SfRuleJoin -ClassicStatus 200 -ClassicMessage '' -ClassicBody $body -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-bypass-actors').Data
        $r.State | Should -BeExactly 'protected'
        @($r.Notes) | Should -Be @($script:noAppNote)
    }
}

Describe 'the boundary reads every page of the rulesets' {

    It 'reads the rulesets with per_page 100, page 1, includes_parents and targets branch, and finds the bypass' {
        InModuleScope SoftwareFactory -Parameters @{ rules = (Get-SfRuleFixture 'rules-full').Json; sets = (Get-SfRuleFixture 'rulesets-bypass-actors').Json } {
            param($rules, $sets)
            $script:rulesJson = $rules; $script:setsJson = $sets
            $script:calls = [System.Collections.Generic.List[string]]::new()
            Mock gh {
                $script:calls.Add(($args -join ' '))
                if ($script:calls.Count -gt 20) { throw 'Too many gh calls.' }
                $global:LASTEXITCODE = 0
                if ($args -contains 'repos/contoso/app/rules/branches/main') { return $script:rulesJson }
                if ($args -contains 'repos/contoso/app/rulesets') { return $script:setsJson }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.State | Should -BeExactly 'incomplete'
            @($r.Bypass).Count | Should -Be 2
            $setCalls = @($script:calls | Where-Object { $_ -match 'repos/contoso/app/rulesets' })
            $setCalls.Count | Should -Be 1
            $setCalls[0] | Should -Match 'per_page=100'
            $setCalls[0] | Should -Match '(?<![a-z_])page=1'
            $setCalls[0] | Should -Match 'includes_parents=true'
            $setCalls[0] | Should -Match 'targets=branch'
        }
    }

    It 'reads a second page of rulesets when the first is full, and finds the bypass there' {
        InModuleScope SoftwareFactory -Parameters @{ rules = (Get-SfRuleFixture 'rules-full').Json } {
            param($rules)
            $script:rulesJson = $rules
            $script:calls = [System.Collections.Generic.List[string]]::new()
            $full = ConvertTo-Json -InputObject @(1..100 | ForEach-Object { @{ id = $_; name = "r$_"; target = 'branch'; source = 'contoso/app'; enforcement = 'active'; bypass_actors = @() } }) -Depth 5 -Compress
            $second = '[{"id":200,"name":"late","target":"branch","source":"contoso/app","enforcement":"active","bypass_actors":[{"actor_id":null,"actor_type":"DeployKey","bypass_mode":"always"}]}]'
            $script:pages = @{ '1' = $full; '2' = $second }
            Mock gh {
                $script:calls.Add(($args -join ' '))
                if ($script:calls.Count -gt 20) { throw 'Too many gh calls.' }
                $global:LASTEXITCODE = 0
                if ($args -contains 'repos/contoso/app/rules/branches/main') { return $script:rulesJson }
                if ($args -contains 'repos/contoso/app/rulesets') {
                    $page = ([regex]::Match(($args -join ' '), '(?<![a-z_])page=(\d+)')).Groups[1].Value
                    return $script:pages[$page]
                }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.State | Should -BeExactly 'incomplete'
            @($r.Bypass) | Should -Be @('The ruleset "late" lets deploy keys bypass it.')
            @($script:calls | Where-Object { $_ -match 'repos/contoso/app/rulesets' }).Count | Should -Be 2
        }
    }

    It 'reads ten full pages of rulesets as Not known, never as a complete list' {
        InModuleScope SoftwareFactory -Parameters @{ rules = (Get-SfRuleFixture 'rules-full').Json } {
            param($rules)
            $script:rulesJson = $rules
            $script:calls = 0
            $script:full = ConvertTo-Json -InputObject @(1..100 | ForEach-Object { @{ id = $_; name = "r$_"; target = 'branch'; source = 'contoso/app'; enforcement = 'active'; bypass_actors = @() } }) -Depth 5 -Compress
            Mock gh {
                $script:calls++
                if ($script:calls -gt 30) { throw 'Too many gh calls.' }
                $global:LASTEXITCODE = 0
                if ($args -contains 'repos/contoso/app/rules/branches/main') { return $script:rulesJson }
                if ($args -contains 'repos/contoso/app/rulesets') { return $script:full }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.State | Should -BeExactly 'not-known'
            $r.Reason | Should -Match '10 pages of 100 rulesets'
        }
    }

    It 'reads a failed rulesets read as Not known' {
        InModuleScope SoftwareFactory -Parameters @{ rules = (Get-SfRuleFixture 'rules-full').Json } {
            param($rules)
            $script:rulesJson = $rules
            Mock gh {
                if ($args -contains 'repos/contoso/app/rules/branches/main') { $global:LASTEXITCODE = 0; return $script:rulesJson }
                $global:LASTEXITCODE = 1
                if ($args -contains 'repos/contoso/app/rulesets') { Write-Error 'gh: Server Error (HTTP 502)' -ErrorAction Continue; return '' }
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.State | Should -BeExactly 'not-known'
            $r.Reason | Should -Match 'rulesets of the repository'
        }
    }

    It 'does not read the rulesets when no ruleset rule applies to the branch' {
        InModuleScope SoftwareFactory -Parameters @{ classic = (Get-SfRuleFixture 'classic-full').Json } {
            param($classic)
            $script:classicJson = $classic
            $script:calls = [System.Collections.Generic.List[string]]::new()
            Mock gh {
                $script:calls.Add(($args -join ' '))
                $global:LASTEXITCODE = 0
                if ($args -contains 'repos/contoso/app/rules/branches/main') { return '[]' }
                if ($args -contains 'repos/contoso/app/rulesets') { throw 'The rulesets were read.' }
                $script:classicJson
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').State | Should -BeExactly 'protected'
            @($script:calls | Where-Object { $_ -match 'repos/contoso/app/rulesets' }).Count | Should -Be 0
        }
    }
}

Describe 'the words the owner reads about who may bypass' {

    # SF-MERGE-IDENTITY-BYPASS-1 changed the last two sentences on purpose:
    # the design now has a merge identity, the one account that may bypass
    # the rules of main, for pull requests only (design section 5, The merge
    # identity). The old words said that no account may bypass.
    It 'the bootstrap names each bypass and says what to do' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'incomplete'; Reason = $null; Missing = @(); Bypass = @('The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off.') }) }
        $s | Should -BeExactly 'main has a branch rule. The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off. Only the factory''s merge GitHub App may bypass the rules of main, and only for pull requests. Remove each other bypass from the rules of main. The factory''s docs/owner-actions.md, action 14, gives the steps for the merge GitHub App. Start action 14 only when the line Worker admin rights of Test-SfFactoryReady is Passed.'
    }

    It 'the bootstrap names a missing need and a bypass together' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'incomplete'; Reason = $null; Missing = @('a block on force pushes'); Bypass = @('The ruleset "r" lets deploy keys bypass it.') }) }
        $s | Should -BeExactly 'main has a branch rule. The rule does not have these: a block on force pushes. Add them to a branch rule of main. The ruleset "r" lets deploy keys bypass it. Only the factory''s merge GitHub App may bypass the rules of main, and only for pull requests. Remove each other bypass from the rules of main. The factory''s docs/owner-actions.md, action 14, gives the steps for the merge GitHub App. Start action 14 only when the line Worker admin rights of Test-SfFactoryReady is Passed.'
    }

    It 'the bootstrap adds the note about the GitHub App of CI result to a protected line' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'protected'; Reason = $null; Missing = @(); Notes = @('No rule names the GitHub App that must report the status check CI result, so any GitHub App can report it.') }) }
        $s | Should -BeExactly 'main is protected. Its rules require a pull request and the status check CI result, and they block force pushes. No rule names the GitHub App that must report the status check CI result, so any GitHub App can report it.'
    }
}

# SF-MERGE-IDENTITY-BYPASS-1 (review finding SR-02, part 2; design section 5,
# The merge identity): GitHub refuses a merge that the guard did not make only
# when a ruleset rule of type update ("Only allow users with bypass permission
# to update matching refs") applies to main, and the one account that can
# bypass it is the factory's merge GitHub App, for pull requests only
# (bypass_mode pull_request: "an actor can only bypass rules on pull
# requests"). Both from GitHub's REST page "Get all repository rulesets" and
# "Get rules for a branch", read 2026-12-05. That GitHub then refuses a merge
# by another account is not measured (the sandbox probe of the item).

Describe 'the merge identity: who can change main (SF-MERGE-IDENTITY-BYPASS-1)' {

    BeforeAll {
        function Invoke-SfMergeIdentity {
            <# The merge identity state for one rules answer and one rulesets answer, through the pure function. #>
            param([int]$Status = 200, [string]$Message = '', $Rules = $null, [object[]]$Rulesets = @(), [switch]$NoRulesetsRead, [string]$RulesetsReason = '')
            $sets = [System.Collections.Generic.List[object]]::new()
            foreach ($set in $Rulesets) { $sets.Add($set) }
            if ($NoRulesetsRead) { $sets = $null }
            InModuleScope SoftwareFactory -Parameters @{ st = $Status; m = $Message; r = $Rules; s = $sets; why = $RulesetsReason } {
                param($st, $m, $r, $s, $why)
                ConvertTo-SfMergeIdentityState -Status $st -Message $m -Rules $r -Rulesets $s -RulesetsReason $why
            }
        }
        function New-SfMergeRuleset {
            <# One active branch ruleset with these bypass actors. #>
            param([string]$Name = 'merge identity', [object[]]$Actors = @(), [string]$Enforcement = 'active', [string]$Target = 'branch')
            @{ id = 107; name = $Name; target = $Target; enforcement = $Enforcement; bypass_actors = @($Actors) }
        }
        $script:updateRules = (Get-SfRuleFixture 'rules-full-restrict-updates').Data
        $script:mergeApp = @{ actor_id = 23456; actor_type = 'Integration'; bypass_mode = 'pull_request' }
    }

    It 'the two rulesets of the design give the one GitHub App, with its id' {
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets (Get-SfRuleFixture 'rulesets-merge-identity').Data
        $r.State | Should -BeExactly 'merge-app'
        $r.AppId | Should -Be 23456
        @($r.Others).Count | Should -Be 0
    }

    It 'rules with no rule of type update give no-rule: any account with write access can change main' {
        $r = Invoke-SfMergeIdentity -Rules (Get-SfRuleFixture 'rules-full').Data -Rulesets (Get-SfRuleFixture 'rulesets-merge-identity').Data
        $r.State | Should -BeExactly 'no-rule'
        $r.Plan | Should -BeFalse
    }

    It 'no rule at all gives no-rule' {
        (Invoke-SfMergeIdentity -Rules @() -NoRulesetsRead).State | Should -BeExactly 'no-rule'
    }

    It 'the plan answer gives no-rule, and says it is the plan' {
        $r = Invoke-SfMergeIdentity -Status 403 -Message $script:plan -NoRulesetsRead
        $r.State | Should -BeExactly 'no-rule'
        $r.Plan | Should -BeTrue
    }

    It 'a rules read that failed is Not known, never no-rule' {
        $r = Invoke-SfMergeIdentity -Status 502 -NoRulesetsRead
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Not -BeNullOrEmpty
    }

    It 'a rule that is not an object with a type is Not known, also beside a rule of type update' {
        $rules = @($script:updateRules) + @('x')
        (Invoke-SfMergeIdentity -Rules $rules -Rulesets (Get-SfRuleFixture 'rulesets-merge-identity').Data).State | Should -BeExactly 'not-known'
    }

    It 'a rule of type update with no rulesets read is Not known, never the GitHub App' {
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -NoRulesetsRead -RulesetsReason 'GitHub gave 10 pages of 100 rulesets.'
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -BeExactly 'GitHub gave 10 pages of 100 rulesets.'
    }

    It 'a rule of type update that nobody can bypass gives nobody' {
        (Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset))).State | Should -BeExactly 'nobody'
    }

    It 'the GitHub App with bypass mode <Mode> is Missing: it can change main with no pull request' -ForEach @(
        @{ Mode = 'always' }
        @{ Mode = 'exempt' }
        @{ Mode = $null }
    ) {
        $actor = @{ actor_id = 23456; actor_type = 'Integration' }
        if ($null -ne $Mode) { $actor['bypass_mode'] = $Mode }
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($actor)))
        $r.State | Should -BeExactly 'others'
        @($r.Others) | Should -Be @('The ruleset "merge identity" lets the GitHub App with id 23456 bypass it also with no pull request.')
    }

    It 'a <Type> as the one bypass actor is Missing, and is named' -ForEach @(
        @{ Type = 'User'; Id = 8; Who = 'the user with id 8' }
        @{ Type = 'Team'; Id = 7; Who = 'the team with id 7' }
        @{ Type = 'RepositoryRole'; Id = 5; Who = 'the repository role with id 5' }
        @{ Type = 'OrganizationAdmin'; Id = $null; Who = 'organization admins' }
        @{ Type = 'DeployKey'; Id = $null; Who = 'deploy keys' }
    ) {
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @(@{ actor_id = $Id; actor_type = $Type; bypass_mode = 'pull_request' })))
        $r.State | Should -BeExactly 'others'
        @($r.Others) | Should -Be @("The ruleset ""merge identity"" lets $Who bypass it.")
    }

    It 'a GitHub App with no id above 0 is Missing' {
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @(@{ actor_id = 0; actor_type = 'Integration'; bypass_mode = 'pull_request' })))
        $r.State | Should -BeExactly 'others'
    }

    It 'two GitHub Apps are Missing, and both are named' {
        $second = @{ actor_id = 34567; actor_type = 'Integration'; bypass_mode = 'pull_request' }
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($script:mergeApp, $second)))
        $r.State | Should -BeExactly 'others'
        @($r.Others) | Should -Be @(
            'The ruleset "merge identity" lets the GitHub App with id 23456 bypass it.'
            'The ruleset "merge identity" lets the GitHub App with id 34567 bypass it.'
        )
    }

    It 'the merge App and a bypass actor in another active ruleset are Missing: the read does not tie a rule to its ruleset' {
        $other = New-SfMergeRuleset -Name 'release rules' -Actors @(@{ actor_id = 8; actor_type = 'User'; bypass_mode = 'always' })
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($script:mergeApp)), $other)
        $r.State | Should -BeExactly 'others'
        @($r.Others) | Should -Contain 'The ruleset "release rules" lets the user with id 8 bypass it.'
    }

    It 'the merge App in two rulesets, each for pull requests only, is still the one GitHub App' {
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($script:mergeApp)), (New-SfMergeRuleset -Name 'main rules' -Actors @($script:mergeApp)))
        $r.State | Should -BeExactly 'merge-app'
        $r.AppId | Should -Be 23456
    }

    It 'the merge App for pull requests only in one ruleset, and always in another, is Missing, and names only the other ruleset' {
        $always = @{ actor_id = 23456; actor_type = 'Integration'; bypass_mode = 'always' }
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($script:mergeApp)), (New-SfMergeRuleset -Name 'main rules' -Actors @($always)))
        $r.State | Should -BeExactly 'others'
        @($r.Others) | Should -Be @('The ruleset "main rules" lets the GitHub App with id 23456 bypass it also with no pull request.')
    }

    It 'a ruleset that is disabled, in evaluate mode or for tags does not count' {
        $sets = @(
            (New-SfMergeRuleset -Actors @($script:mergeApp))
            (New-SfMergeRuleset -Name 'old' -Enforcement 'disabled' -Actors @(@{ actor_id = 8; actor_type = 'User'; bypass_mode = 'always' }))
            (New-SfMergeRuleset -Name 'trial' -Enforcement 'evaluate' -Actors @(@{ actor_id = 9; actor_type = 'User'; bypass_mode = 'always' }))
            (New-SfMergeRuleset -Name 'tags' -Target 'tag' -Actors @(@{ actor_id = $null; actor_type = 'DeployKey'; bypass_mode = 'always' }))
        )
        (Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets $sets).State | Should -BeExactly 'merge-app'
    }

    It 'an active ruleset with no bypass list is Not known, never the GitHub App' {
        $set = New-SfMergeRuleset -Actors @($script:mergeApp)
        $noList = @{ id = 103; name = 'main rules'; target = 'branch'; enforcement = 'active' }
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @($set, $noList)
        $r.State | Should -BeExactly 'not-known'
        $r.Reason | Should -Match 'main rules'
    }

    It 'a bypass actor that cannot be read is Not known' {
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($script:mergeApp, @{ actor_id = 3 })))
        $r.State | Should -BeExactly 'not-known'
    }

    It 'a ruleset that cannot be read, or has no enforcement, is Not known' {
        (Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($script:mergeApp)), 'x')).State | Should -BeExactly 'not-known'
        $noEnforcement = @{ id = 103; name = 'main rules'; target = 'branch'; bypass_actors = @() }
        (Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset -Actors @($script:mergeApp)), $noEnforcement)).State | Should -BeExactly 'not-known'
    }

    It 'a rule of type update with update_allows_fetch_and_merge true is never the one App: <Case>' -ForEach @(
        @{ Case = 'beside the merge App'; Actors = @(@{ actor_id = 23456; actor_type = 'Integration'; bypass_mode = 'pull_request' }) }
        @{ Case = 'with nobody'; Actors = @() }
    ) {
        # Review of SF-MERGE-IDENTITY-BYPASS-1: "Branch can pull changes from
        # its upstream repository" is not verified, so it is never Passed.
        $rules = (Get-SfRuleFixture 'rules-full-restrict-updates').Data
        $rules[4]['parameters']['update_allows_fetch_and_merge'] = $true
        $r = Invoke-SfMergeIdentity -Rules $rules -Rulesets @((New-SfMergeRuleset -Actors $Actors))
        $r.State | Should -BeExactly 'others'
        @($r.Others) | Should -Be @('A rule that restricts updates lets the branch pull changes from its upstream repository, so it does not limit every update.')
    }

    It 'a rule of type update with no boolean update_allows_fetch_and_merge is Not known: <Case>' -ForEach @(
        @{ Case = 'no parameters'; Remove = 'parameters' }
        @{ Case = 'no field'; Remove = 'field' }
    ) {
        $rules = (Get-SfRuleFixture 'rules-full-restrict-updates').Data
        if ($Remove -eq 'parameters') { $rules[4].Remove('parameters') } else { $rules[4]['parameters'].Remove('update_allows_fetch_and_merge') }
        foreach ($actors in @(@($script:mergeApp)), @()) {
            $r = Invoke-SfMergeIdentity -Rules $rules -Rulesets @((New-SfMergeRuleset -Actors $actors))
            $r.State | Should -BeExactly 'not-known'
            $r.Reason | Should -Match 'upstream repository'
        }
    }

    It 'no bypass actor at all and a ruleset that cannot be read is Not known, never nobody: <Case>' -ForEach @(
        @{ Case = 'a ruleset that is not an object'; Set = 'x' }
        @{ Case = 'an active ruleset with no bypass list'; Set = @{ id = 103; name = 'main rules'; target = 'branch'; enforcement = 'active' } }
    ) {
        $r = Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @((New-SfMergeRuleset), $Set)
        $r.State | Should -BeExactly 'not-known'
    }

    It 'a bypass that names another actor is Missing, also when another ruleset cannot be read' {
        $user = New-SfMergeRuleset -Name 'release rules' -Actors @(@{ actor_id = 8; actor_type = 'User'; bypass_mode = 'always' })
        (Invoke-SfMergeIdentity -Rules $script:updateRules -Rulesets @($user, 'x')).State | Should -BeExactly 'others'
    }
}

Describe 'the merge identity and the three needs (SF-MERGE-IDENTITY-BYPASS-1)' {

    It 'the bypass of the merge GitHub App does not make the branch protection incomplete' {
        # The App can already change main past every rule (the update rule's
        # bypass), and only the merge workflow holds its token, after the
        # guard. So its bypass of the three needs gives it nothing more.
        $sets = (Get-SfRuleFixture 'rulesets-merge-identity').Data
        $r = InModuleScope SoftwareFactory -Parameters @{ r = $script:updateRules; s = $sets } {
            param($r, $s)
            $classic = ConvertTo-SfBranchProtectionState -Status 404 -Message 'Branch not protected'
            $rules = ConvertTo-SfBranchRulesState -Status 200 -Rules $r -Rulesets $s -MergeAppId 23456
            Join-SfBranchProtectionState -Classic $classic -Rules $rules
        }
        $r.State | Should -BeExactly 'protected'
    }

    It 'with no merge App id, the same bypass stays Missing' {
        $r = Invoke-SfRuleJoin -Rules (Get-SfRuleFixture 'rules-full-restrict-updates').Data -Rulesets (Get-SfRuleFixture 'rulesets-merge-identity').Data
        $r.State | Should -BeExactly 'incomplete'
        @($r.Bypass) | Should -Be @('The ruleset "merge identity" lets the GitHub App with id 23456 bypass it.')
    }

    It 'the merge App id skips only that App, in bypass mode pull_request: <Case>' -ForEach @(
        @{ Case = 'another App'; Actor = @{ actor_id = 34567; actor_type = 'Integration'; bypass_mode = 'pull_request' } }
        @{ Case = 'the App with bypass mode always'; Actor = @{ actor_id = 23456; actor_type = 'Integration'; bypass_mode = 'always' } }
        @{ Case = 'a user with the same id'; Actor = @{ actor_id = 23456; actor_type = 'User'; bypass_mode = 'pull_request' } }
    ) {
        $sets = @(@{ id = 107; name = 'merge identity'; target = 'branch'; enforcement = 'active'; bypass_actors = @($Actor) })
        $b = InModuleScope SoftwareFactory -Parameters @{ s = $sets } { param($s) ConvertTo-SfRulesetBypass -Rulesets $s -MergeAppId 23456 }
        @($b['Entries']).Count | Should -Be 1
    }

    It 'the boundary reads the merge identity and the protection together, and the protection counts the merge App' {
        InModuleScope SoftwareFactory -Parameters @{ rules = (Get-SfRuleFixture 'rules-full-restrict-updates').Json; sets = (Get-SfRuleFixture 'rulesets-merge-identity').Json } {
            param($rules, $sets)
            $script:rulesJson = $rules; $script:setsJson = $sets
            $script:calls = [System.Collections.Generic.List[string]]::new()
            Mock gh {
                $script:calls.Add(($args -join ' '))
                if ($script:calls.Count -gt 20) { throw 'Too many gh calls.' }
                $global:LASTEXITCODE = 0
                if ($args -contains 'repos/contoso/app/rules/branches/main') { return $script:rulesJson }
                if ($args -contains 'repos/contoso/app/rulesets') { return $script:setsJson }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.State | Should -BeExactly 'protected'
            $r.MergeIdentity.State | Should -BeExactly 'merge-app'
            $r.MergeIdentity.AppId | Should -Be 23456
            @($script:calls | Where-Object { $_ -match 'repos/contoso/app/rulesets' }).Count | Should -Be 1
        }
    }

    It 'the boundary counts the App''s bypass when the merge identity is not the one App' {
        # A user beside the merge App: the merge identity is others, so the
        # App's bypass is named too, and the protection is incomplete.
        $sets = (Get-SfRuleFixture 'rulesets-merge-identity').Data
        $sets[1]['bypass_actors'] = @($sets[1]['bypass_actors']) + @(@{ actor_id = 8; actor_type = 'User'; bypass_mode = 'always' })
        InModuleScope SoftwareFactory -Parameters @{ rules = (Get-SfRuleFixture 'rules-full-restrict-updates').Json; sets = (ConvertTo-Json -InputObject $sets -Depth 20 -Compress) } {
            param($rules, $sets)
            $script:rulesJson = $rules; $script:setsJson = $sets
            Mock gh {
                $global:LASTEXITCODE = 0
                if ($args -contains 'repos/contoso/app/rules/branches/main') { return $script:rulesJson }
                if ($args -contains 'repos/contoso/app/rulesets') { return $script:setsJson }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            $r = Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main'
            $r.MergeIdentity.State | Should -BeExactly 'others'
            $r.State | Should -BeExactly 'incomplete'
            @($r.Bypass) | Should -Contain 'The ruleset "merge identity" lets the GitHub App with id 23456 bypass it.'
            @($r.Bypass) | Should -Contain 'The ruleset "merge identity" lets the user with id 8 bypass it.'
        }
    }

    It 'the boundary gives a merge identity for <Case>' -ForEach @(
        @{ Case = 'a plan answer'; Rules = '{"message":"Upgrade to GitHub Pro or make this repository public to enable this feature.","status":"403"}'; RulesExit = 1; RulesError = 'gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)'; State = 'no-rule' }
        @{ Case = 'no rule'; Rules = '[]'; RulesExit = 0; RulesError = ''; State = 'no-rule' }
        @{ Case = 'a failed read'; Rules = ''; RulesExit = 1; RulesError = 'gh: Server Error (HTTP 502)'; State = 'not-known' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ body = $Rules; code = $RulesExit; err = $RulesError; want = $State } {
            param($body, $code, $err, $want)
            $script:rb = $body; $script:rc = $code; $script:re = $err
            Mock gh {
                if ($args -contains 'repos/contoso/app/rules/branches/main') {
                    $global:LASTEXITCODE = $script:rc
                    if ($script:re) { Write-Error $script:re -ErrorAction Continue }
                    return $script:rb
                }
                if ($args -contains 'repos/contoso/app/rulesets') { throw 'The rulesets were read.' }
                $global:LASTEXITCODE = 1
                Write-Error 'gh: Branch not protected (HTTP 404)' -ErrorAction Continue
                '{"message":"Branch not protected","status":"404"}'
            }
            (Get-SfBranchProtectionState -Repository 'contoso/app' -Branch 'main').MergeIdentity.State | Should -BeExactly $want
        }
    }
}
