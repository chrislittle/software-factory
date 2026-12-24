# SF-READ-WAIT-TIME-1 (design section 14.1): the pure rules of the read wait.
# The count of runs in a row with its time, and who set the label
# factory:needs-owner of a read wait.
BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    Block-SfExternalCalls
}

Describe 'the count of runs in a row, with a time' {
    BeforeAll {
        function Get-SfCounted {
            param([int]$Count, [AllowNull()][object]$Since, [string]$Now = '2026-12-24T12:00:00Z')
            InModuleScope SoftwareFactory -Parameters @{ c = $Count; s = $Since; n = [DateTimeOffset]::Parse($Now, [cultureinfo]::InvariantCulture) } {
                param($c, $s, $n) Get-SfRunCount -Count $c -Since $s -Now $n -Runs 3 -Minutes 120
            }
        }
    }

    It 'count <Count> since <Since>: count <Want>, since <WantSince>, time known <Known>, over the limit <Over>' -ForEach @(
        @{ Count = 0; Since = $null; Want = 1; WantSince = '2026-12-24T12:00:00Z'; Known = $true; Over = $false }
        # A time left from an older fault does not count when no run does.
        @{ Count = 0; Since = '2026-12-20T12:00:00Z'; Want = 1; WantSince = '2026-12-24T12:00:00Z'; Known = $true; Over = $false }
        @{ Count = 1; Since = '2026-12-24T09:00:00Z'; Want = 2; WantSince = '2026-12-24T09:00:00Z'; Known = $true; Over = $false }
        @{ Count = 2; Since = '2026-12-24T10:00:01Z'; Want = 3; WantSince = '2026-12-24T10:00:01Z'; Known = $true; Over = $false }
        @{ Count = 2; Since = '2026-12-24T10:00:00Z'; Want = 3; WantSince = '2026-12-24T10:00:00Z'; Known = $true; Over = $true }
        @{ Count = 3; Since = '2026-12-24T10:00:00Z'; Want = 3; WantSince = '2026-12-24T10:00:00Z'; Known = $true; Over = $true }
        @{ Count = 3; Since = '2026-12-24T12:00:00Z'; Want = 3; WantSince = '2026-12-24T12:00:00Z'; Known = $true; Over = $false }
        @{ Count = 3; Since = '2026-12-24T12:00:01Z'; Want = 3; WantSince = '2026-12-24T12:00:00Z'; Known = $false; Over = $false }
        @{ Count = 3; Since = $null; Want = 3; WantSince = '2026-12-24T12:00:00Z'; Known = $false; Over = $false }
        @{ Count = 3; Since = 'yesterday'; Want = 3; WantSince = '2026-12-24T12:00:00Z'; Known = $false; Over = $false }
    ) {
        $r = Get-SfCounted -Count $Count -Since $Since
        $r.Count | Should -Be $Want
        $r.Since | Should -BeExactly $WantSince
        $r.TimeKnown | Should -Be $Known
        $r.OverLimit | Should -Be $Over
    }

    It 'a time with an offset is read as its UTC time' {
        (Get-SfCounted -Count 2 -Since '2026-12-24T09:00:00Z' -Now '2026-12-24T13:00:00+02:00').OverLimit | Should -BeTrue
        (Get-SfCounted -Count 2 -Since '2026-12-24T09:00:01Z' -Now '2026-12-24T13:00:00+02:00').OverLimit | Should -BeFalse
    }

    It 'a part of a second does not count: the time is read as its whole second, in UTC' {
        InModuleScope SoftwareFactory {
            ConvertTo-SfStatusTimeText ([DateTimeOffset]::Parse('2026-12-24T13:00:00.999+01:00', [cultureinfo]::InvariantCulture)) | Should -BeExactly '2026-12-24T12:00:00Z'
            $t = ConvertTo-SfUtcSecond '2026-12-24T12:00:00.999Z'
            $t | Should -Be (ConvertTo-SfUtcSecond '2026-12-24T12:00:00Z')
            $t.Kind | Should -Be 'Utc'
        }
        # The status holds whole seconds, so a run in the same second as the
        # first one is not before it.
        (Get-SfCounted -Count 3 -Since '2026-12-24T12:00:00Z' -Now '2026-12-24T12:00:00.500Z').TimeKnown | Should -BeTrue
    }

    It 'the limit is 2 hours and 3 runs' {
        $l = InModuleScope SoftwareFactory { Get-SfReadWaitLimit }
        $l.Minutes | Should -Be 120
        $l.Runs | Should -Be 3
        $l.LabelMinutes | Should -Be 5
    }
}

Describe 'who set factory:needs-owner of a read wait' {
    BeforeAll {
        function New-SfLabelEvent {
            param([string]$Kind = 'labeled', [string]$Name = 'factory:needs-owner', [string]$At = '2026-12-24T12:00:01Z', [string]$Login = 'contoso-owner', [AllowNull()][string]$App = 'claude')
            [ordered]@{ event = $Kind; label = @{ name = $Name }; created_at = $At; actor = @{ login = $Login }; performed_via_github_app = $(if ($App) { @{ slug = $App } } else { $null }) }
        }
        function Get-SfSetter {
            param([AllowNull()][object]$Events, [AllowNull()][object]$WrittenAt = '2026-12-24T12:00:00Z', [object[]]$Sources = @(@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }))
            InModuleScope SoftwareFactory -Parameters @{ e = $Events; s = $Sources; w = $WrittenAt } { param($e, $s, $w) Get-SfReadWaitLabelSetter -Events $e -Sources $s -WrittenAt $w }
        }
        $script:hostSource = @(@{ kind = 'coordinator'; login = 'github-actions[bot]'; performedViaGitHubApp = 'github-actions' })
    }

    It 'own: <What>' -ForEach @(
        @{ What = 'one label event of the coordinator right after the status comment'; Events = { , @((New-SfLabelEvent)) } }
        @{ What = 'in the same second'; Events = { , @((New-SfLabelEvent -At '2026-12-24T12:00:00Z')) } }
        @{ What = '5 minutes after'; Events = { , @((New-SfLabelEvent -At '2026-12-24T12:05:00Z')) } }
        @{ What = 'older events of the label, by the owner, do not count'; Events = { , @((New-SfLabelEvent -At '2026-12-24T11:00:00Z' -App ''), (New-SfLabelEvent -Kind unlabeled -At '2026-12-24T11:30:00Z' -App ''), (New-SfLabelEvent)) } }
        @{ What = 'events of other labels and other kinds do not count'; Events = { , @((New-SfLabelEvent), (New-SfLabelEvent -Name 'risk:risky' -App ''), @{ event = 'assigned' }) } }
    ) {
        Get-SfSetter (& $Events) | Should -BeExactly 'own'
    }

    It 'other: <What>' -ForEach @(
        @{ What = 'the owner set the label'; Events = { , @((New-SfLabelEvent -App '')) } }
        @{ What = 'the owner set the label again after the coordinator'; Events = { , @((New-SfLabelEvent), (New-SfLabelEvent -Kind unlabeled -At '2026-12-24T12:01:00Z' -App ''), (New-SfLabelEvent -At '2026-12-24T12:02:00Z' -App '')) } }
        @{ What = 'the coordinator set it again for another reason'; Events = { , @((New-SfLabelEvent), (New-SfLabelEvent -Kind unlabeled -At '2026-12-24T12:01:00Z'), (New-SfLabelEvent -At '2026-12-24T12:02:00Z')) } }
        @{ What = 'the owner set it before the status comment was written'; Events = { , @((New-SfLabelEvent -At '2026-12-24T11:59:59Z' -App '')) } }
        @{ What = 'the coordinator set it before the status comment was written'; Events = { , @((New-SfLabelEvent -At '2026-12-24T11:59:59Z')) } }
        @{ What = 'the coordinator set it more than 5 minutes after'; Events = { , @((New-SfLabelEvent -At '2026-12-24T12:05:01Z')) } }
        @{ What = 'no event at all'; Events = { , @() } }
        @{ What = 'the one event removed the label'; Events = { , @((New-SfLabelEvent -Kind unlabeled)) } }
        @{ What = 'another login with the same GitHub App'; Events = { , @((New-SfLabelEvent -Login 'contoso-dev')) } }
        @{ What = 'the same login with another GitHub App'; Events = { , @((New-SfLabelEvent -App 'other-app')) } }
        @{ What = 'the label in capitals, set by the owner'; Events = { , @((New-SfLabelEvent), (New-SfLabelEvent -Name 'Factory:Needs-Owner' -App '')) } }
    ) {
        Get-SfSetter (& $Events) | Should -BeExactly 'other'
    }

    It 'a coordinator source with no GitHub App never proves its own label: the owner can have the same login' {
        $noApp = @(@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = $null })
        Get-SfSetter @((New-SfLabelEvent -App '')) -Sources $noApp | Should -BeExactly 'other'
    }

    It 'a trusted source of another kind is not the coordinator' {
        Get-SfSetter @((New-SfLabelEvent)) -Sources @(@{ kind = 'reviewer'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }) | Should -BeExactly 'other'
    }

    It 'github-actions[bot] <What> is <Want>' -ForEach @(
        @{ What = 'with its GitHub App'; App = 'github-actions'; Source = $true; Want = 'own' }
        @{ What = 'with no GitHub App on the event'; App = ''; Source = $true; Want = 'own' }
        @{ What = 'when it is no coordinator source'; App = ''; Source = $false; Want = 'other' }
    ) {
        $events = @((New-SfLabelEvent -Login 'github-actions[bot]' -App $App))
        $(if ($Source) { Get-SfSetter $events -Sources $script:hostSource } else { Get-SfSetter $events }) | Should -BeExactly $Want
    }

    It 'not known: <What>' -ForEach @(
        @{ What = 'no list'; Events = { $null } }
        @{ What = 'an event that is no document'; Events = { , @('x', (New-SfLabelEvent)) } }
        @{ What = 'a label event with no label name'; Events = { $e = New-SfLabelEvent; $e.label = $null; , @($e) } }
        @{ What = 'a label event with no time'; Events = { $e = New-SfLabelEvent; $e.created_at = $null; , @($e) } }
        @{ What = 'a label event that does not say which GitHub App'; Events = { $e = New-SfLabelEvent; $e.Remove('performed_via_github_app'); , @($e) } }
    ) {
        Get-SfSetter (& $Events) | Should -BeExactly 'not-known'
    }

    It 'not known: the time of the status comment cannot be read' {
        Get-SfSetter @((New-SfLabelEvent)) -WrittenAt $null | Should -BeExactly 'not-known'
        Get-SfSetter @((New-SfLabelEvent)) -WrittenAt 'soon' | Should -BeExactly 'not-known'
    }
}
