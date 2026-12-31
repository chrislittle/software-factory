#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-STEP-TABLE-1: the one status comment on a job ticket (design section 4,
# CLAUDE.md hard rules 1 and 13). The document has the schema job-status; it
# sits in the comment body as one fenced json block between two markers. The
# writer refuses a document its schema refuses. The reader gives back the
# document, "none" for no comment, or "not-known" with a reason - never a
# guess at a field.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:sampleText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.json'))
    $script:mergedText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/job-status.merged.json'))

    function Get-SfSample {
        param([string]$Text = $script:sampleText)
        $Text | ConvertFrom-Json -AsHashtable
    }
    function Write-SfStatus { param($Status) InModuleScope SoftwareFactory -Parameters @{ s = $Status } { param($s) ConvertTo-SfStatusComment -Status $s } }
    function Read-SfStatus { param($Body) InModuleScope SoftwareFactory -Parameters @{ b = $Body } { param($b) ConvertFrom-SfStatusComment -Body $b } }

    $script:start = '<!-- software-factory:job-status -->'
    $script:end = '<!-- /software-factory:job-status -->'
    function New-SfBody {
        param([string]$Json)
        "Some words.`n$script:start`n" + '```json' + "`n$Json`n" + '```' + "`n$script:end`n"
    }
}

AfterAll {
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
    Unblock-SfExternalCalls
}

Describe 'job status comment: the writer' {

    It 'writes one fenced json block between the two markers' {
        $body = Write-SfStatus (Get-SfSample)
        ([regex]::Matches($body, [regex]::Escape($script:start))).Count | Should -Be 1
        ([regex]::Matches($body, [regex]::Escape($script:end))).Count | Should -Be 1
        $body | Should -Match '(?s)<!-- software-factory:job-status -->\n```json\n\{.*\}\n```\n<!-- /software-factory:job-status -->'
    }

    It 'writes the same text for the same document (a status that did not change is not written again)' {
        (Write-SfStatus (Get-SfSample)) | Should -BeExactly (Write-SfStatus (Get-SfSample))
    }

    It 'writes plain lines for the owner above the block: state, round, reason' {
        $body = Write-SfStatus (Get-SfSample)
        $human = $body.Substring(0, $body.IndexOf($script:start))
        $human | Should -Match 'State: Review\. Round 2 of 3\.'
        $human | Should -Match 'The security reviewer runs on the head commit\.'
        $human | Should -Not -Match 'Waits for the owner'
    }

    It 'says "Waits for the owner." when the owner is needed' {
        $doc = Get-SfSample
        $doc.needsOwner = $true
        $body = Write-SfStatus $doc
        $body.Substring(0, $body.IndexOf($script:start)) | Should -Match 'Waits for the owner\.'
    }

    It 'refuses a document the schema refuses (<What>)' -ForEach @(
        @{ What = 'unknown state';        Change = { param($d) $d.state = 'flying' } }
        @{ What = 'round 4';              Change = { param($d) $d.round = 4 } }
        @{ What = 'merged with no merge'; Change = { param($d) $d.state = 'merged' } }
        @{ What = 'a missing field';      Change = { param($d) $d.Remove('ciResult') } }
        @{ What = 'schema version 1';     Change = { param($d) $d.schemaVersion = 1 } }
        # Changed on purpose by SF-READY-TO-MERGE-1: the writer writes
        # version 6 now, so versions 5 and 7 are refused too.
        @{ What = 'schema version 2';     Change = { param($d) $d.schemaVersion = 2 } }
        @{ What = 'schema version 3';     Change = { param($d) $d.schemaVersion = 3 } }
        @{ What = 'schema version 4';     Change = { param($d) $d.schemaVersion = 4 } }
        @{ What = 'schema version 5';     Change = { param($d) $d.schemaVersion = 5 } }
        @{ What = 'schema version 7';     Change = { param($d) $d.schemaVersion = 7 } }
        @{ What = 'no stale head field';  Change = { param($d) $d.Remove('staleHead') } }
        @{ What = 'a stale head with no time';       Change = { param($d) $d.staleHead = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 1; since = $null } } }
        @{ What = 'a stale head of 0 runs';          Change = { param($d) $d.staleHead = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 0; since = '2026-12-24T10:00:00Z' } } }
        @{ What = 'a stale head of 4 runs';          Change = { param($d) $d.staleHead = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 4; since = '2026-12-24T10:00:00Z' } } }
        @{ What = 'a stale head with a short commit'; Change = { param($d) $d.staleHead = [ordered]@{ jobCommit = '1' * 7; guardCommit = '2' * 40; runs = 1; since = '2026-12-24T10:00:00Z' } } }
        @{ What = 'a stale head with no guard commit'; Change = { param($d) $d.staleHead = [ordered]@{ jobCommit = '1' * 40; runs = 1; since = '2026-12-24T10:00:00Z' } } }
        @{ What = 'a stale head without the time field'; Change = { param($d) $d.staleHead = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 1 } } }
        @{ What = 'no time field';        Change = { param($d) $d.Remove('failedReadSince') } }
        @{ What = 'no read wait mark field'; Change = { param($d) $d.Remove('readWaitAt') } }
        @{ What = 'a time with an offset'; Change = { param($d) $d.failedReadRuns = 1; $d.failedReadSince = '2026-12-24T10:00:00+01:00' } }
        @{ What = 'a read wait mark with the count 2'; Change = { param($d) $d.failedReadRuns = 2; $d.failedReadSince = '2026-12-24T10:00:00Z'; $d.readWaitAt = '2026-12-24T12:00:00Z' } }
        @{ What = 'a read wait mark with no first time'; Change = { param($d) $d.failedReadRuns = 3; $d.readWaitAt = '2026-12-24T12:00:00Z' } }
        @{ What = 'no failed read count'; Change = { param($d) $d.Remove('failedReadRuns') } }
        @{ What = 'a count of 4';         Change = { param($d) $d.failedReadRuns = 4 } }
        @{ What = 'a count below 0';      Change = { param($d) $d.failedReadRuns = -1 } }
    ) {
        $doc = Get-SfSample
        & $Change $doc
        { Write-SfStatus $doc } | Should -Throw '*job-status schema*'
    }

    It 'refuses a reason that holds a marker, so the body never holds two blocks' {
        $doc = Get-SfSample
        $doc.reason = "A reason $script:end with a marker."
        { Write-SfStatus $doc } | Should -Throw '*marker*'
    }

    # The name holds no angle brackets: Pester reads <x> in a name as a template.
    It 'writes no raw angle bracket inside the block, so a value cannot close a marker' {
        $doc = Get-SfSample
        $doc.reason = 'A > B and C < D.'
        $body = Write-SfStatus $doc
        $block = $body.Substring($body.IndexOf('```json'))
        $block = $block.Substring(0, $block.IndexOf($script:end))
        $block | Should -Not -Match '[<>]'
        (Read-SfStatus $body).Status.reason | Should -BeExactly 'A > B and C < D.'
    }
}

Describe 'job status comment: the reader' {

    It 'reads back what the writer wrote, field for field (<Name>)' -ForEach @(
        @{ Name = 'review sample' ; Which = 'sample' }
        @{ Name = 'merged sample' ; Which = 'merged' }
    ) {
        $text = if ($Which -eq 'merged') { $script:mergedText } else { $script:sampleText }
        $doc = Get-SfSample $text
        $r = Read-SfStatus (Write-SfStatus $doc)
        $r.Result | Should -Be 'ok'
        ($r.Status | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($doc | ConvertTo-Json -Depth 10 -Compress)
    }

    It 'reads a body with Windows line ends' {
        $body = (Write-SfStatus (Get-SfSample)) -replace "`n", "`r`n"
        (Read-SfStatus $body).Result | Should -Be 'ok'
    }

    It 'gives "none" for no comment' {
        $r = Read-SfStatus $null
        $r.Result | Should -Be 'none'
        $r.Status | Should -BeNullOrEmpty
    }

    It 'gives not-known, never a document, for <What>' -ForEach @(
        @{ What = 'no markers';             Body = 'State: Review.';                                          Want = '*no status block*' }
        @{ What = 'two start markers';      Body = 'TWO';                                                     Want = '*no status block*' }
        @{ What = 'end before start';       Body = 'REVERSED';                                                Want = '*no status block*' }
        @{ What = 'no json fence';          Body = 'NOFENCE';                                                 Want = '*no status block*' }
        @{ What = 'broken JSON';            Body = 'JSON:{"schemaVersion": 1,';                               Want = '*not valid JSON*' }
        @{ What = 'a JSON array';           Body = 'JSON:[1,2]';                                              Want = '*not one JSON object*' }
        @{ What = 'no schemaVersion';       Body = 'JSON:{"state":"ready"}';                                  Want = '*schema version*' }
        @{ What = 'schemaVersion 7';        Body = 'V7';                                                      Want = '*schema version 7*' }
        @{ What = 'version 5 with a merge command'; Body = 'V5OWNER';                                         Want = '*version 5*ownerMerge*version 6*' }
        @{ What = 'version 1 with a merge command'; Body = 'V1OWNER';                                         Want = '*version 1*ownerMerge*version 6*' }
        @{ What = 'version 4 with a stale head'; Body = 'V4STALE';                                            Want = '*version 4*staleHead*version 5*' }
        @{ What = 'version 2 with a stale head'; Body = 'V2STALE';                                            Want = '*version 2*staleHead*version 5*' }
        @{ What = 'version 3 with a time';  Body = 'V3TIME';                                                  Want = '*version 3*failedReadSince*version 4*' }
        @{ What = 'version 3 with a mark';  Body = 'V3MARK';                                                  Want = '*version 3*readWaitAt*version 4*' }
        @{ What = 'version 1 with a count'; Body = 'V1COUNT';                                                 Want = '*version 1*failedReadRuns*' }
        @{ What = 'version 6 with no count'; Body = 'V3NOCOUNT';                                              Want = '*does not match the job-status schema*' }
        @{ What = 'schemaVersion "1"';      Body = 'VSTRING';                                                 Want = '*schema version*' }
        @{ What = 'a field the schema refuses'; Body = 'BADSTATE';                                            Want = '*does not match the job-status schema*' }
        @{ What = 'an empty body';          Body = '';                                                        Want = '*no status block*' }
    ) {
        $good = $script:sampleText | ConvertFrom-Json -AsHashtable
        $body = switch -Wildcard ($Body) {
            'TWO' { (New-SfBody $script:sampleText) + "`n$script:start`n" }
            'REVERSED' { "$script:end`n" + '```json' + "`n$script:sampleText`n" + '```' + "`n$script:start" }
            'NOFENCE' { "$script:start`n$script:sampleText`n$script:end" }
            'JSON:*' { New-SfBody $Body.Substring(5) }
            'V4STALE' { $good.schemaVersion = 4; $good.Remove('ownerMerge'); New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V2STALE' { $good.schemaVersion = 2; foreach ($k in 'doneMeans', 'failedReadSince', 'readWaitAt', 'ownerMerge') { $good.Remove($k) }; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V5OWNER' { $good.schemaVersion = 5; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V1OWNER' { $good.schemaVersion = 1; foreach ($k in 'staleHead', 'doneMeans', 'failedReadSince', 'readWaitAt', 'failedReadRuns') { $good.Remove($k) }; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V7' { $good.schemaVersion = 7; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V3TIME' { $good.schemaVersion = 3; $good.Remove('staleHead'); $good.Remove('ownerMerge'); $good.Remove('readWaitAt'); New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V3MARK' { $good.schemaVersion = 3; $good.Remove('staleHead'); $good.Remove('ownerMerge'); $good.Remove('failedReadSince'); New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V1COUNT' { $good.schemaVersion = 1; $good.Remove('staleHead'); $good.Remove('ownerMerge'); $good.Remove('doneMeans'); $good.Remove('failedReadSince'); $good.Remove('readWaitAt'); New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'V3NOCOUNT' { $good.Remove('failedReadRuns'); New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'VSTRING' { $good.schemaVersion = '1'; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            'BADSTATE' { $good.state = 'flying'; New-SfBody ($good | ConvertTo-Json -Depth 10) }
            default { $Body }
        }
        $r = Read-SfStatus $body
        $r.Result | Should -Be 'not-known'
        $r.Status | Should -BeNullOrEmpty
        $r.Reason | Should -BeLike $Want
        $r.Reason | Should -BeLike 'Not known:*'
    }

    It 'the not-known reason for an unknown version names the versions this factory reads (version <V>)' -ForEach @(@{ V = 0 }, @{ V = 7 }, @{ V = 8 }) {
        $good = $script:sampleText | ConvertFrom-Json -AsHashtable
        $good.schemaVersion = $V
        (Read-SfStatus (New-SfBody ($good | ConvertTo-Json -Depth 10))).Reason | Should -BeLike "*schema version $V*reads versions 1, 2, 3, 4, 5 and 6*"
    }
}

Describe 'job status comment: version 1 comments (SF-READ-WAIT-1)' {

    BeforeAll {
        # A status comment that the coordinator wrote before version 2: the
        # old sample, kept as a fixture (the samples are version 6 now).
        $script:v1Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-status/version-1.json'))
    }

    It 'the fixture is version 1 and has no count' {
        $doc = $script:v1Text | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 1
        $doc.Contains('failedReadRuns') | Should -BeFalse
    }

    It 'reads a version 1 comment as it is: version 1, every field, no count' {
        $r = Read-SfStatus (New-SfBody $script:v1Text)
        $r.Result | Should -Be 'ok'
        $r.Status.schemaVersion | Should -Be 1
        $r.Status.Contains('failedReadRuns') | Should -BeFalse
        ($r.Status | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($script:v1Text | ConvertFrom-Json -AsHashtable | ConvertTo-Json -Depth 10 -Compress)
    }

    It 'checks a version 1 comment against the schema: a field the schema refuses is Not known' {
        $doc = $script:v1Text | ConvertFrom-Json -AsHashtable
        $doc.state = 'flying'
        (Read-SfStatus (New-SfBody ($doc | ConvertTo-Json -Depth 10))).Result | Should -Be 'not-known'
    }

    It 'the count of a version 1 comment is 0, and of a later comment its field' {
        $v1 = (Read-SfStatus (New-SfBody $script:v1Text)).Status
        InModuleScope SoftwareFactory -Parameters @{ s = $v1 } { param($s) Get-SfStatusFailedReadRuns -Status $s } | Should -Be 0
        $v2 = Get-SfSample
        $v2.failedReadRuns = 2
        $read = (Read-SfStatus (Write-SfStatus $v2)).Status
        InModuleScope SoftwareFactory -Parameters @{ s = $read } { param($s) Get-SfStatusFailedReadRuns -Status $s } | Should -Be 2
    }

    It 'the writer writes the newest version only: a version 1 document is refused' {
        { Write-SfStatus ($script:v1Text | ConvertFrom-Json -AsHashtable) } | Should -Throw '*job-status schema*'
    }
}

Describe 'job status comment: version 3 comments and the two times (SF-READ-WAIT-TIME-1)' {

    It 'reads a version 3 comment as it is: version 3, every field, no times' {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-status/version-3.json'))
        $doc = $text | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 3
        $doc.Contains('failedReadSince') | Should -BeFalse
        $r = Read-SfStatus (New-SfBody $text)
        $r.Result | Should -Be 'ok' -Because $r.Reason
        ($r.Status | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($doc | ConvertTo-Json -Depth 10 -Compress)
        InModuleScope SoftwareFactory -Parameters @{ s = $r.Status } { param($s) Get-SfStatusTimeText -Status $s -Field failedReadSince; Test-SfReadWaitShown -Status $s } | Should -Be @($null, $false)
    }

    It 'a version 3 comment is checked against the schema: a missing doneMeans is Not known' {
        $doc = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-status/version-3.json')) | ConvertFrom-Json -AsHashtable
        $doc.Remove('doneMeans')
        (Read-SfStatus (New-SfBody ($doc | ConvertTo-Json -Depth 10))).Result | Should -Be 'not-known'
    }

    It 'the two times come back as the text that was written, and a copy keeps them' {
        $doc = Get-SfSample
        $doc.failedReadRuns = 3
        $doc.failedReadSince = '2026-12-24T09:30:00Z'; $doc.readWaitAt = '2026-12-24T12:00:05Z'
        $status = (Read-SfStatus (Write-SfStatus $doc)).Status
        $copy = InModuleScope SoftwareFactory -Parameters @{ s = $status } { param($s) Copy-SfStatusAsVersion6 -Status $s -Item $s.item }
        $copy.failedReadSince | Should -BeExactly '2026-12-24T09:30:00Z'
        $copy.readWaitAt | Should -BeExactly '2026-12-24T12:00:05Z'
        InModuleScope SoftwareFactory -Parameters @{ s = $status } { param($s) Test-SfReadWaitShown -Status $s } | Should -BeTrue
    }
}

Describe 'job status comment: the contract' {

    It 'the writer and the reader use the schema file in schemas/' {
        # The reader refuses what the schema refuses: a field the schema does
        # not have (additionalProperties false) is refused by the reader too.
        $good = $script:sampleText | ConvertFrom-Json -AsHashtable
        $good['extra'] = 1
        (Read-SfStatus (New-SfBody ($good | ConvertTo-Json -Depth 10))).Result | Should -Be 'not-known'
        { Write-SfStatus $good } | Should -Throw '*job-status schema*'
    }

    It 'the schema refuses a merge record on a job that is not merged' {
        $good = $script:mergedText | ConvertFrom-Json -AsHashtable
        $good.state = 'ci'
        { Write-SfStatus $good } | Should -Throw '*job-status schema*'
    }
}

Describe 'job status comment: version 4 comments and the stale head (SF-GUARD-STALE-LOOP-1)' {
    BeforeAll {
        $script:v4Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-status/version-4.json'))
        function Get-SfStoredStale { param($Status) InModuleScope SoftwareFactory -Parameters @{ s = $Status } { param($s) Get-SfStatusStaleHead -Status $s } }
        function New-SfStaleSample {
            param([string]$Since = '2026-12-24T09:30:00Z')
            $doc = Get-SfSample
            $doc.staleHead = [ordered]@{ jobCommit = '1' * 40; guardCommit = '2' * 40; runs = 2; since = $Since }
            $doc
        }
    }

    It 'reads a version 4 comment as it is: version 4, every field, no stale head' {
        $doc = $script:v4Text | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 4
        $doc.Contains('staleHead') | Should -BeFalse
        $r = Read-SfStatus (New-SfBody $script:v4Text)
        $r.Result | Should -Be 'ok' -Because $r.Reason
        ($r.Status | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($doc | ConvertTo-Json -Depth 10 -Compress)
        Get-SfStoredStale $r.Status | Should -BeNullOrEmpty
    }

    It 'a version 4 comment is checked against the schema: a missing failedReadSince is Not known' {
        $doc = $script:v4Text | ConvertFrom-Json -AsHashtable
        $doc.Remove('failedReadSince')
        (Read-SfStatus (New-SfBody ($doc | ConvertTo-Json -Depth 10))).Result | Should -Be 'not-known'
    }

    It 'the stale head comes back as it was written, and a copy keeps it' {
        $status = (Read-SfStatus (Write-SfStatus (New-SfStaleSample))).Status
        $want = '{"jobCommit":"' + ('1' * 40) + '","guardCommit":"' + ('2' * 40) + '","runs":2,"since":"2026-12-24T09:30:00Z"}'
        Get-SfStoredStale $status | ConvertTo-Json -Compress | Should -BeExactly $want
        $copy = InModuleScope SoftwareFactory -Parameters @{ s = $status } { param($s) Copy-SfStatusAsVersion6 -Status $s -Item $s.item }
        $copy.staleHead | ConvertTo-Json -Compress | Should -BeExactly $want
        { Write-SfStatus $copy } | Should -Not -Throw
    }

    It 'a stale head whose time is not a time is no stale head: nothing measured it' {
        $status = (Read-SfStatus (Write-SfStatus (New-SfStaleSample '2026-13-45T09:30:00Z'))).Status
        Get-SfStoredStale $status | Should -BeNullOrEmpty
    }

    It 'a copy of a version <V> document is version 6 with no stale head' -ForEach @(@{ V = 1 }, @{ V = 4 }) {
        $status = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "tests/fixtures/job-status/version-$V.json")) | ConvertFrom-Json -AsHashtable
        $copy = InModuleScope SoftwareFactory -Parameters @{ s = $status } { param($s) Copy-SfStatusAsVersion6 -Status $s -Item $s.item }
        $copy.schemaVersion | Should -Be 6
        $copy.Contains('staleHead') | Should -BeTrue
        $copy.staleHead | Should -BeNullOrEmpty
        { Write-SfStatus $copy } | Should -Not -Throw
    }
}

Describe 'job status comment: version 5 comments and the merge command of the owner (SF-READY-TO-MERGE-1)' {

    BeforeAll {
        $script:v5Text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'tests/fixtures/job-status/version-5.json'))
        function New-SfOwnerMerge {
            <# The field as the step table writes it, with one change for a test. #>
            param([hashtable]$Change = @{})
            $m = [ordered]@{ commit = '3' * 40; pullRequest = 11; command = 'tools/Merge-SfJob.ps1 -Repository contoso/target -Job 42 -PullRequest 11' }
            foreach ($k in $Change.Keys) { if ($null -eq $Change[$k]) { $m.Remove($k) } else { $m[$k] = $Change[$k] } }
            $m
        }
        function New-SfReadyDoc {
            param([hashtable]$Change = @{})
            $doc = Get-SfSample
            $doc.state = 'ci'
            $doc.ownerMerge = New-SfOwnerMerge $Change
            $doc
        }
    }

    It 'reads a version 5 comment as it is: version 5, every field, no ownerMerge' {
        $doc = $script:v5Text | ConvertFrom-Json -AsHashtable
        $doc.schemaVersion | Should -Be 5
        $doc.Contains('ownerMerge') | Should -BeFalse
        $r = Read-SfStatus (New-SfBody $script:v5Text)
        $r.Result | Should -Be 'ok' -Because $r.Reason
        ($r.Status | ConvertTo-Json -Depth 10 -Compress) | Should -BeExactly ($doc | ConvertTo-Json -Depth 10 -Compress)
    }

    It 'a version 5 comment is checked against the schema: a missing staleHead is Not known' {
        $doc = $script:v5Text | ConvertFrom-Json -AsHashtable
        $doc.Remove('staleHead')
        (Read-SfStatus (New-SfBody ($doc | ConvertTo-Json -Depth 10))).Result | Should -Be 'not-known'
    }

    It 'ownerMerge comes back as it was written' {
        $doc = New-SfReadyDoc
        $r = Read-SfStatus (Write-SfStatus $doc)
        $r.Result | Should -Be 'ok' -Because $r.Reason
        $r.Status.ownerMerge | ConvertTo-Json -Compress | Should -BeExactly ('{"commit":"' + ('3' * 40) + '","pullRequest":11,"command":"tools/Merge-SfJob.ps1 -Repository contoso/target -Job 42 -PullRequest 11"}')
    }

    It 'the writer refuses ownerMerge with <What>' -ForEach @(
        @{ What = 'a short commit';            Change = @{ commit = '3' * 7 } }
        @{ What = 'no commit';                 Change = @{ commit = $null } }
        @{ What = 'no pull request';           Change = @{ pullRequest = $null } }
        @{ What = 'a pull request as text';    Change = @{ pullRequest = '11' } }
        @{ What = 'pull request 0';            Change = @{ pullRequest = 0 } }
        @{ What = 'no command';                Change = @{ command = $null } }
        @{ What = 'another field';             Change = @{ note = 'x' } }
        @{ What = 'a second command after it'; Change = @{ command = 'tools/Merge-SfJob.ps1 -Repository contoso/target -Job 42 -PullRequest 11; whoami' } }
        @{ What = 'a command before it';       Change = @{ command = 'whoami; tools/Merge-SfJob.ps1 -Repository contoso/target -Job 42 -PullRequest 11' } }
        @{ What = 'another tool';              Change = @{ command = 'tools/Other.ps1 -Repository contoso/target -Job 42 -PullRequest 11' } }
        @{ What = 'one more parameter';        Change = @{ command = 'tools/Merge-SfJob.ps1 -Repository contoso/target -Job 42 -PullRequest 11 -MergeJob' } }
        @{ What = 'a repository with $()';     Change = @{ command = 'tools/Merge-SfJob.ps1 -Repository contoso/$(x) -Job 42 -PullRequest 11' } }
    ) {
        { Write-SfStatus (New-SfReadyDoc $Change) } | Should -Throw '*job-status schema*'
    }

    It 'the writer refuses ownerMerge when <What>: the merge command would not merge that job' -ForEach @(
        @{ What = 'the job is at Review';          Change = { param($d) $d.state = 'review' } }
        @{ What = 'the job waits for the owner';   Change = { param($d) $d.needsOwner = $true } }
        @{ What = 'the field is missing';          Change = { param($d) $d.Remove('ownerMerge') } }
    ) {
        $doc = New-SfReadyDoc
        & $Change $doc
        { Write-SfStatus $doc } | Should -Throw '*job-status schema*'
    }

    It 'a copy of a version <V> document is version 6 with ownerMerge null: a copy is the write of another step' -ForEach @(@{ V = 1 }, @{ V = 5 }, @{ V = 6 }) {
        $status = if ($V -eq 6) { New-SfReadyDoc } else { [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "tests/fixtures/job-status/version-$V.json")) | ConvertFrom-Json -AsHashtable }
        $copy = InModuleScope SoftwareFactory -Parameters @{ s = $status } { param($s) Copy-SfStatusAsVersion6 -Status $s -Item $s.item }
        $copy.schemaVersion | Should -Be 6
        $copy.Contains('ownerMerge') | Should -BeTrue
        $copy.ownerMerge | Should -BeNullOrEmpty
        { Write-SfStatus $copy } | Should -Not -Throw
    }
}
