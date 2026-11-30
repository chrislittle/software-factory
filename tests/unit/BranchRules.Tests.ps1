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
# The factory has no merge identity yet, so every bypass is Missing.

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

    It 'the bootstrap names each bypass and says what to do' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'incomplete'; Reason = $null; Missing = @(); Bypass = @('The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off.') }) }
        $s | Should -BeExactly 'main has a branch rule. The classic branch rule does not apply to admins, because its setting "Do not allow bypassing the above settings" is off. The factory has no merge identity yet, so no account may bypass the rules. Remove each bypass from the rules of main.'
    }

    It 'the bootstrap names a missing need and a bypass together' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'incomplete'; Reason = $null; Missing = @('a block on force pushes'); Bypass = @('The ruleset "r" lets deploy keys bypass it.') }) }
        $s | Should -BeExactly 'main has a branch rule. The rule does not have these: a block on force pushes. Add them to a branch rule of main. The ruleset "r" lets deploy keys bypass it. The factory has no merge identity yet, so no account may bypass the rules. Remove each bypass from the rules of main.'
    }

    It 'the bootstrap adds the note about the GitHub App of CI result to a protected line' {
        $s = InModuleScope SoftwareFactory { Get-SfBranchProtectionAction -Branch 'main' -Protection ([ordered]@{ State = 'protected'; Reason = $null; Missing = @(); Notes = @('No rule names the GitHub App that must report the status check CI result, so any GitHub App can report it.') }) }
        $s | Should -BeExactly 'main is protected. Its rules require a pull request and the status check CI result, and they block force pushes. No rule names the GitHub App that must report the status check CI result, so any GitHub App can report it.'
    }
}
