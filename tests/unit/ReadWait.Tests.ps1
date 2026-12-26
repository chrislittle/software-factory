# SF-READ-WAIT-TIME-1 (design section 14.1): the pure rules of the read wait.
# The count of runs in a row with its time, and the reader of the read wait
# mark for the parts outside the coordinator.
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
    }
}

Describe 'the read wait mark, for a part that merges or starts a worker (Get-SfReadWaitStop)' {
    BeforeAll {
        $script:sources = @(@{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' })
        function New-SfStatusCommentOf {
            param([AllowNull()][object]$Mark = '2026-12-24T12:00:00Z', [bool]$NeedsOwner = $false, [string]$App = 'claude', [int]$Runs = 3, [string]$Since = '2026-12-24T09:30:00Z')
            $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
            $doc.failedReadRuns = $Runs; $doc.failedReadSince = $(if ($Runs) { $Since } else { $null }); $doc.readWaitAt = $Mark; $doc.needsOwner = $NeedsOwner
            $body = InModuleScope SoftwareFactory -Parameters @{ d = $doc } { param($d) ConvertTo-SfStatusComment -Status $d }
            @{ id = 1; body = $body; user = @{ login = 'contoso-owner' }; performed_via_github_app = @{ slug = $App } }
        }
        function Get-SfStop { param([AllowNull()][object[]]$Comments) InModuleScope SoftwareFactory -Parameters @{ c = $Comments; s = $script:sources } { param($c, $s) Get-SfReadWaitStop -Comments $c -Sources $s } }
    }

    It 'the mark is there (the owner flag is <Flag>): the words say since when' -ForEach @(@{ Flag = $false }, @{ Flag = $true }) {
        Get-SfStop @((New-SfStatusCommentOf -NeedsOwner $Flag)) | Should -BeExactly 'Not known: the reads of this job failed in each run since 2026-12-24 09:30 UTC. When all reads work again, the coordinator ends this wait.'
    }

    # The schema holds the shape of a time, not a real date.
    It 'a mark whose <What> is no real date still stops: Not known, and no throw' -ForEach @(
        @{ What = 'first time'; Change = @{ Since = '2026-13-45T09:30:00Z' }; Want = 'Not known: since when the reads of this job fail. When all reads work again, the coordinator ends this wait.' }
        @{ What = 'own time'; Change = @{ Mark = '2026-13-45T12:00:00Z' }; Want = 'Not known: the reads of this job failed in each run since 2026-12-24 09:30 UTC. When all reads work again, the coordinator ends this wait.' }
    ) {
        Get-SfStop @((New-SfStatusCommentOf @Change)) | Should -BeExactly $Want
    }

    It 'no read wait: <What>' -ForEach @(
        @{ What = 'no comment at all'; Make = { , @() } }
        @{ What = 'a status comment with no mark'; Make = { , @((New-SfStatusCommentOf -Mark $null -Runs 0)) } }
        @{ What = 'failed reads under the limit'; Make = { , @((New-SfStatusCommentOf -Mark $null -Runs 2)) } }
        @{ What = 'a mark in a comment that is not from the coordinator'; Make = { , @((New-SfStatusCommentOf -App 'other-app')) } }
    ) {
        Get-SfStop (& $Make) | Should -BeNullOrEmpty
    }

    It 'a mark that cannot be read is Not known, never "no wait": <What>' -ForEach @(
        @{ What = 'no list of comments'; Make = { $null } }
        @{ What = 'two status comments with no mark'; Make = { , @((New-SfStatusCommentOf -Mark $null -Runs 0), (New-SfStatusCommentOf -Mark $null -Runs 0)) } }
        @{ What = 'a status comment that the reader refuses'; Make = { $c = New-SfStatusCommentOf -Mark $null -Runs 0; $c.body = $c.body.Replace('"schemaVersion": 5', '"schemaVersion": 99'); , @($c) } }
    ) {
        Get-SfStop (& $Make) | Should -BeExactly 'Not known: the status comment of the job ticket, so nobody can say if the reads of this job still fail.'
    }
}

Describe 'the words of a read wait never accept a risk (SF-READ-WAIT-TIME-1, SF-STATUS-NO-ITEM-1)' {
    It 'no reason of a read wait holds a sentence that a removal of the label reads (over the limit: <Over>)' -ForEach @(@{ Over = $true }, @{ Over = $false }) {
        $found = InModuleScope SoftwareFactory -Parameters @{ over = $Over } {
            param($over)
            $names = 'the job ticket', 'the title of the job ticket', 'the item file', 'the answer of the decider', 'the issue events of the job ticket', 'who changed the labels of the job ticket'
            foreach ($known in $true, $false) {
                $counted = [pscustomobject]@{ Count = 3; Since = '2026-12-24T09:30:00Z'; TimeKnown = $known; OverLimit = $over }
                foreach ($end in $null, 'The job is merged.') {
                    foreach ($label in $true, $false) {
                        foreach ($next in $true, $false) { Get-SfReadWaitWords -Names $names -Counted $counted -Limit (Get-SfReadWaitLimit) -Over $end -OwnerLabel:$label -NextNotKnown:$next }
                    }
                }
            }
        }
        @($found).Count | Should -Be 16
        $read = InModuleScope SoftwareFactory { Get-SfRiskNotSureWords; Get-SfRiskAcceptWords; (Get-SfTitleChangedWords -At ([DateTimeOffset]::UnixEpoch)) -replace ' at .*$', '' }
        $read.Count | Should -Be 3
        foreach ($words in $found) { foreach ($one in $read) { $words.Contains($one) | Should -BeFalse } }
    }
}

Describe 'Get-SfReadCountReset: good reads leave no old count (SF-READ-WAIT-TIME-1, design section 14.1)' {
    BeforeAll {
        function Get-SfResetOf {
            param([hashtable]$Change = @{}, [string[]]$Labels = @('factory:needs-owner'), [string[]]$Failed = @(), [switch]$NoComment, [switch]$Broken, [switch]$Ends)
            $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json')) | ConvertFrom-Json -AsHashtable
            $doc.failedReadRuns = 2; $doc.failedReadSince = '2026-12-24T09:30:00Z'; $doc.readWaitAt = $null; $doc.needsOwner = $false
            foreach ($k in $Change.Keys) { $doc[$k] = $Change[$k] }
            $script:was = $doc
            InModuleScope SoftwareFactory -Parameters @{ d = $doc; l = $Labels; f = $Failed; none = [bool]$NoComment; broken = [bool]$Broken; ends = [bool]$Ends } {
                param($d, $l, $f, $none, $broken, $ends)
                $body = ConvertTo-SfStatusComment -Status $d
                if ($broken) { $body = $body.Replace('"schemaVersion": 5', '"schemaVersion": 99') }
                if ($none) { $body = $null }
                Get-SfReadCountReset -Job @{ item = $null; labels = $l; failedReads = $f; statusComment = $body } -Words 'The reason of the step.' -EndsOwnerWait:$ends
            }
        }
    }

    It 'the count goes, and every other field stays; the reason is <Want> (needsOwner <Shown>, the step ends the owner wait: <Ends>, label on: <On>)' -ForEach @(
        @{ Shown = $false; Ends = $false; On = $true; Want = 'The reason of the step.'; After = $false }
        @{ Shown = $true; Ends = $false; On = $true; Want = 'The old wait.'; After = $true }
        @{ Shown = $true; Ends = $true; On = $false; Want = 'The reason of the step.'; After = $false }
        # With the label on, no step ended the wait that the comment shows.
        @{ Shown = $true; Ends = $true; On = $true; Want = 'The old wait.'; After = $true }
    ) {
        $out = Get-SfResetOf @{ needsOwner = $Shown; reason = 'The old wait.' } -Ends:$Ends -Labels $(if ($On) { 'factory:needs-owner' } else { 'factory:ready' })
        $out.failedReadRuns | Should -Be 0
        $out.failedReadSince | Should -BeNullOrEmpty
        $out.readWaitAt | Should -BeNullOrEmpty
        $out.needsOwner | Should -Be $After
        $out.reason | Should -BeExactly $Want
        foreach ($k in $script:was.Keys | Where-Object { $_ -cnotin 'failedReadRuns', 'failedReadSince', 'readWaitAt', 'needsOwner', 'reason' }) {
            ConvertTo-Json $out[$k] -Compress -Depth 5 | Should -BeExactly (ConvertTo-Json $script:was[$k] -Compress -Depth 5) -Because $k
        }
    }

    It 'the mark goes too' {
        (Get-SfResetOf @{ failedReadRuns = 3; readWaitAt = '2026-12-24T12:00:00Z' }).readWaitAt | Should -BeNullOrEmpty
    }

    # SF-GUARD-STALE-LOOP-1 (design section 5, A stale head that stays).
    It 'an old stale head goes too (count of failed reads <Reads>), with the reason of the step' -ForEach @(@{ Reads = 0 }, @{ Reads = 2 }) {
        $stale = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 2; since = '2026-12-24T09:30:00Z' }
        $out = Get-SfResetOf @{ failedReadRuns = $Reads; failedReadSince = $(if ($Reads) { '2026-12-24T09:30:00Z' }); staleHead = $stale }
        $out | Should -Not -BeNullOrEmpty
        $out.staleHead | Should -BeNullOrEmpty
        $out.failedReadRuns | Should -Be 0
        $out.reason | Should -BeExactly 'The reason of the step.'
    }

    It 'a stale head stays beside the wait for the owner that the comment shows' {
        $stale = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 3; since = '2026-12-24T09:30:00Z' }
        Get-SfResetOf @{ failedReadRuns = 0; failedReadSince = $null; staleHead = $stale; needsOwner = $true } | Should -BeNullOrEmpty
        $out = Get-SfResetOf @{ staleHead = $stale; needsOwner = $true }
        $out.failedReadRuns | Should -Be 0
        $out.staleHead.runs | Should -Be 3
        $out.staleHead.guardCommit | Should -BeExactly ('2' * 40)
    }

    It 'a step that ends the wait for the owner takes its stale head away too' {
        $stale = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 3; since = '2026-12-24T09:30:00Z' }
        $out = Get-SfResetOf @{ failedReadRuns = 0; failedReadSince = $null; staleHead = $stale; needsOwner = $true } -Labels @('factory:to-sort') -Ends
        $out | Should -Not -BeNullOrEmpty
        $out.staleHead | Should -BeNullOrEmpty
        $out.needsOwner | Should -BeFalse
        # With the label on, no step ended that wait: the stale head stays.
        Get-SfResetOf @{ failedReadRuns = 0; failedReadSince = $null; staleHead = $stale; needsOwner = $true } -Ends | Should -BeNullOrEmpty
        (Get-SfResetOf @{ staleHead = $stale; needsOwner = $true } -Ends).staleHead.runs | Should -Be 3
    }

    It 'nothing to write: <What>' -ForEach @(
        @{ What = 'no count'; Give = @{ Change = @{ failedReadRuns = 0; failedReadSince = $null } } }
        @{ What = 'a read of this run failed'; Give = @{ Failed = @('the branch') } }
        @{ What = 'no status comment'; Give = @{ NoComment = $true } }
        @{ What = 'a status comment that the reader refuses'; Give = @{ Broken = $true } }
        @{ What = 'the comment shows the wait for the owner, and the label is off'; Give = @{ Change = @{ needsOwner = $true }; Labels = @('factory:ready') } }
    ) {
        Get-SfResetOf @Give | Should -BeNullOrEmpty
    }
}
