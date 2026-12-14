#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-WORKER-ADMIN-TOKEN-1 (design section 5, The worker's token on the PC):
# the readiness check says when the account that gh uses on the PC has admin
# rights on the target. A PC worker uses that account, so with admin rights
# it can change a ruleset or an environment, and read the merge key.
#
# Measured by the sandbox probe on 2026-12-11 (design section 5, Measured):
# GET repos/<o>/<r>/actions/permissions answers 200 to the owner's full
# OAuth token, and 403 "Resource not accessible by personal access token" to
# the fine-grained token with no Administration permission. The field
# permissions.admin of repos/<o>/<r> still says true for the fine-grained
# token, so this check never reads it. Any other answer is Not known, never
# Passed and never Missing (CLAUDE.md hard rule 13).
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    $script:patMessage = 'Resource not accessible by personal access token'

    function ConvertTo-SfTestAdminState {
        param([int]$Status, [string]$Message = '', $Body = $null)
        InModuleScope SoftwareFactory -Parameters @{ s = $Status; m = $Message; b = $Body } {
            param($s, $m, $b)
            ConvertTo-SfWorkerAdminState -Status $s -Message $m -Body $b -Repository 'contoso/app'
        }
    }
    function Get-SfTestAdminLine {
        param($State)
        InModuleScope SoftwareFactory -Parameters @{ st = $State } {
            param($st)
            Get-SfWorkerAdminLine -Repository 'contoso/app' -State $st
        }
    }
}

AfterAll {
    Unblock-SfExternalCalls
}

Describe 'ConvertTo-SfWorkerAdminState: what the answer of the Actions settings read means' {

    It 'says admin for HTTP 200 with the settings' {
        $s = ConvertTo-SfTestAdminState -Status 200 -Body @{ enabled = $true; allowed_actions = 'all' }
        $s['State'] | Should -BeExactly 'admin'
    }

    It 'says no-admin for HTTP 403 with the message of a token that has no Administration permission' {
        $s = ConvertTo-SfTestAdminState -Status 403 -Message $script:patMessage
        $s['State'] | Should -BeExactly 'no-admin'
    }

    It 'says not-known, with a reason, for <Case>' -ForEach @(
        @{ Case = 'HTTP 200 with no settings'; Status = 200; Message = ''; Body = $null; Reason = 'GitHub answered the read of the Actions settings of contoso/app with no settings.' }
        @{ Case = 'HTTP 200 with a list'; Status = 200; Message = ''; Body = @(1, 2); Reason = 'GitHub answered the read of the Actions settings of contoso/app with no settings.' }
        @{ Case = 'HTTP 403 with another message'; Status = 403; Message = 'Resource protected by organization SAML enforcement.'; Body = $null; Reason = 'GitHub answered the read of the Actions settings of contoso/app with HTTP 403 and the message "Resource protected by organization SAML enforcement".' }
        @{ Case = 'HTTP 403 with no message'; Status = 403; Message = ''; Body = $null; Reason = 'GitHub answered the read of the Actions settings of contoso/app with HTTP 403.' }
        @{ Case = 'HTTP 404'; Status = 404; Message = 'Not Found'; Body = $null; Reason = 'GitHub answered the read of the Actions settings of contoso/app with HTTP 404 and the message "Not Found".' }
        @{ Case = 'HTTP 502'; Status = 502; Message = ''; Body = $null; Reason = 'GitHub answered the read of the Actions settings of contoso/app with HTTP 502.' }
        @{ Case = 'no answer'; Status = 0; Message = ''; Body = $null; Reason = 'GitHub did not answer the read of the Actions settings of contoso/app.' }
    ) {
        $s = InModuleScope SoftwareFactory -Parameters @{ st = $Status; m = $Message; b = $Body } {
            param($st, $m, $b)
            ConvertTo-SfWorkerAdminState -Status $st -Message $m -Body $b -Repository 'contoso/app'
        }
        $s['State'] | Should -BeExactly 'not-known'
        $s['Reason'] | Should -BeExactly $Reason
    }

    It 'compares the message with its case: a message in other case is not-known' {
        (ConvertTo-SfTestAdminState -Status 403 -Message $script:patMessage.ToUpperInvariant())['State'] | Should -BeExactly 'not-known'
    }
}

Describe 'Get-SfWorkerAdminLine: the readiness line Worker admin rights' {

    It 'says Passed when the token has no admin rights' {
        $line = Get-SfTestAdminLine @{ State = 'no-admin'; Reason = '' }
        $line.Check | Should -BeExactly 'Worker admin rights'
        $line.Result | Should -BeExactly 'Passed'
        # Review round 1: the check reads only the sign-in of the gh that
        # ran it, so the words say that and nothing about other workers.
        $line.Detail | Should -BeExactly 'The account that gh used for this check has no admin rights on contoso/app through its token. GitHub refused its token the read of the Actions settings, which needs the permission Administration. This check does not cover a worker that starts with another token or another account.'
    }

    It 'says Missing when the token has admin rights, and sends the owner to action 15' {
        $line = Get-SfTestAdminLine @{ State = 'admin'; Reason = '' }
        $line.Result | Should -BeExactly 'Missing'
        # Review round 1: a 200 proves the read only (Administration, read),
        # so the words say "can have admin rights", not more.
        $line.Detail | Should -BeExactly 'The account that gh used for this check can read the Actions settings of contoso/app. That read needs the permission Administration, so the account can have admin rights. A PC worker with the same sign-in of gh can then change a ruleset or an environment, and read the merge key. Sign gh in with a fine-grained personal access token that has no Administration permission. The factory''s docs/owner-actions.md, action 15, gives the steps.'
    }

    It 'says Not known with the reason of the read' {
        $line = Get-SfTestAdminLine @{ State = 'not-known'; Reason = 'GitHub answered the read of the Actions settings of contoso/app with HTTP 502.' }
        $line.Result | Should -BeExactly 'Not known'
        $line.Detail | Should -BeExactly 'GitHub answered the read of the Actions settings of contoso/app with HTTP 502. So the factory does not know if a PC worker has admin rights on contoso/app.'
    }

    It 'says Not known, never Passed, for <Case>' -ForEach @(
        @{ Case = 'no state'; State = $null }
        @{ Case = 'a state it does not know'; State = @{ State = 'maybe' } }
        @{ Case = 'a state in other case'; State = @{ State = 'No-Admin' } }
    ) {
        $line = Get-SfTestAdminLine $State
        $line.Result | Should -BeExactly 'Not known'
        $line.Detail | Should -Match 'does not know if a PC worker has admin rights on contoso/app'
    }
}

Describe 'Get-SfWorkerAdminState: the read through gh (the boundary)' {

    It 'reads GET repos/<o>/<r>/actions/permissions, and nothing else, and says <State> for <Case>' -ForEach @(
        @{ Case = 'the full token'; Code = 0; Http = 200; Out = '{"enabled":true,"allowed_actions":"all"}'; Err = ''; State = 'admin' }
        @{ Case = 'the fine-grained token'; Code = 1; Http = 403; Out = '{"message":"Resource not accessible by personal access token","documentation_url":"https://docs.github.com/rest","status":"403"}'; Err = 'gh: Resource not accessible by personal access token (HTTP 403)'; State = 'no-admin' }
        @{ Case = 'a repository the token cannot see'; Code = 1; Http = 404; Out = '{"message":"Not Found","status":"404"}'; Err = 'gh: Not Found (HTTP 404)'; State = 'not-known' }
    ) {
        $r = InModuleScope SoftwareFactory -Parameters @{ code = $Code; http = $Http; out = $Out; err = $Err } {
            param($code, $http, $out, $err)
            $script:ghOut = $out; $script:ghCode = $code; $script:ghErr = $err; $script:ghHttp = $http
            $script:ghArgs = [System.Collections.Generic.List[string]]::new()
            Mock gh {
                $script:ghArgs.Add(($args -join ' '))
                if ($script:ghArgs.Count -gt 5) { throw 'gh was called more than 5 times' }
                $global:LASTEXITCODE = $script:ghCode
                if ($script:ghErr) { Write-Error $script:ghErr -ErrorAction Continue }
                "HTTP/2.0 $($script:ghHttp) Status"
                ''
                $script:ghOut
            }
            $state = Get-SfWorkerAdminState -Repository 'contoso/app'
            [pscustomobject]@{ State = $state; Calls = @($script:ghArgs) }
        }
        $r.State['State'] | Should -BeExactly $State
        $r.Calls.Count | Should -Be 1
        $r.Calls[0] | Should -Match '--method GET'
        $r.Calls[0] | Should -Match ' repos/contoso/app/actions/permissions$'
    }

    It 'says not-known when gh is not there' {
        $r = InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubCall { throw 'gh is not installed' }
            Get-SfWorkerAdminState -Repository 'contoso/app'
        }
        $r['State'] | Should -BeExactly 'not-known'
        $r['Reason'] | Should -BeExactly 'GitHub did not answer the read of the Actions settings of contoso/app.'
    }

    It 'never reads the permissions field of the repository' {
        . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
        $file = Join-Path $script:repoRoot 'src/SoftwareFactory/Private/external/FactoryReadyGitHub.ps1'
        $code = Get-SfCodeOnly -Path $file
        $code | Should -Match 'actions/permissions'
        $code | Should -Not -Match '\.permissions\b|\[''permissions''\]'
    }
}
