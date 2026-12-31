#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-CLOUD-REVIEWERS-1 (design section 5, Who writes each record): the command
# Publish-SfReviewRecord, which a Claude cloud reviewer or security reviewer
# runs as its last step.
#
# What is proven here:
# - it writes nothing unless its start record is a running, unedited start
#   record of the trusted coordinator for a reviewer or a security reviewer;
# - the record is the one that the guard's reader takes: its kind, its verdict
#   and the start commit;
# - a report that is not a record is never posted;
# - it posts at most one comment: one POST, never retried;
# - a run that stops before or after the POST, and a second run, end with one
#   record (CLAUDE.md hard rule 3);
# - what it cannot read is never "on the job ticket" (hard rule 13);
# - a report that leaves out a changed file is never posted
#   (SF-REVIEW-READS-ALL-1).
#
# Every call goes to a small model of GitHub behind Invoke-SfGitHubRest, so
# the real boundary functions run.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:head1 = 'a' * 40
    $script:other = 'b' * 40
    $script:logins = @{ 'reviewer' = 'contoso-reviewer'; 'security-reviewer' = 'contoso-security' }
    $script:recordKinds = @{ 'reviewer' = 'reviewer'; 'security-reviewer' = 'securityReviewer' }
    $script:stopWords = 'The command posted nothing. Do not post the report in another way. Post the end record with failed.'
    $script:unknownWords = 'Do not run this command again. Do not post the report or an end record.'
    $script:refusedWords = 'The command posted nothing. Correct the form of the report file. Do not change the verdict or what the review found. The next run of the command is the last one. Add -SecondTry to it.'
    $script:unclear = 'GitHub gave no clear answer to the call that posts the record, and the command did not find the record on the job ticket.'
    $settings = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'schemas/samples/target-settings.json')) | ConvertFrom-Json -AsHashtable
    $settings['trustedSources'] = @(
        [ordered]@{ kind = 'coordinator'; login = 'github-actions[bot]'; performedViaGitHubApp = $null }
        [ordered]@{ kind = 'reviewer'; login = 'contoso-reviewer'; performedViaGitHubApp = 'claude' }
        [ordered]@{ kind = 'securityReviewer'; login = 'contoso-security'; performedViaGitHubApp = 'claude' }
        [ordered]@{ kind = 'layer2ScanRecord'; login = 'contoso-owner'; performedViaGitHubApp = $null }
        [ordered]@{ kind = 'testRecord'; login = 'contoso-tests[bot]'; performedViaGitHubApp = $null }
    )
    $script:settingsText = $settings | ConvertTo-Json -Depth 20

    # The tables of what the reviewer read (SF-REVIEW-READS-ALL-1), for the
    # two changed files of the model. tests/unit/ReviewTable.Tests.ps1 holds
    # each rule of the tables.
    $fence = '`' * 3
    $script:filesTable = "${fence}files-read`nfull src/a.ps1`ndeleted docs/old.md`n$fence"
    $script:tables = @{ 'reviewer' = "$($script:filesTable)`n${fence}claims`nnone`n$fence"; 'security-reviewer' = $script:filesTable }
    $script:refusedTables = 'The command posted nothing. First read each file that you did not read in full. Then correct the report file, and keep each finding. Write full only for a file that you read from its start to its end. You can change a verdict that passes to FIX FIRST, and never the other way. The next run of the command is the last one. Add -SecondTry to it.'

    function New-SfTestComment {
        param([long]$Id, [string]$Body, [string]$Login = 'github-actions[bot]', [AllowNull()][object]$App = $null, [switch]$Edited)
        [ordered]@{
            id = $Id; body = $Body; user = [ordered]@{ login = $Login }
            performed_via_github_app = $(if ($null -eq $App) { $null } else { [ordered]@{ slug = $App } })
            created_at = '2026-12-30T10:00:00Z'; updated_at = $(if ($Edited) { '2026-12-30T10:05:00Z' } else { '2026-12-30T10:00:00Z' })
            html_url = "https://github.com/contoso/target/issues/7#issuecomment-$Id"
        }
    }
    function New-SfTestStart {
        param([string]$Kind = 'reviewer', [int]$Round = 1, [string]$StartCommit = $script:head1)
        InModuleScope SoftwareFactory -Parameters @{ k = $Kind; r = $Round; c = $StartCommit; u = $(if ($Kind -ceq 'builder') { '' } else { 'c' * 40 }) } {
            param($k, $r, $c, $u)
            New-SfWorkerStartRecord -Issue 7 -Item 'SB-EXAMPLE-1' -Kind $k -Round $r -StartCommit $c -WorkType "claude-cloud-$k" -StartScript ".factory/work-types/claude-cloud-$k/start.ps1" -RulesCommit $u
        }
    }
    function New-SfTestReport {
        param([string]$Kind = 'reviewer', [string]$Verdict = '')
        if (-not $Verdict) { $Verdict = @{ 'reviewer' = 'SHIP'; 'security-reviewer' = 'CLEAN' }[$Kind] }
        "Verdict: $Verdict`nWhat `"done`" means: checked, 2 sentences`nGaming: solves the problem`nTests: not run by this review.`n$($script:tables[$Kind])"
    }
    function New-SfTestRecordBody {
        param([string]$Kind = 'reviewer', [string]$Commit = $script:head1, [string]$Verdict = '')
        (New-SfTestReport -Kind $Kind -Verdict $Verdict) + "`n<!-- software-factory:record kind=$($script:recordKinds[$Kind]) commit=$Commit -->`n"
    }
    function Use-SfTestGitHub {
        <# Job ticket 7 with a running worker of the kind, and no record. #>
        param([string]$Kind = 'reviewer', [string]$StartCommit = $script:head1)
        $script:gh = @{
            comments = [System.Collections.Generic.List[object]]@((New-SfTestComment 5001 (New-SfTestStart -Kind $Kind -StartCommit $StartCommit)))
            login = $script:logins[$Kind]; app = 'claude'
            compare = [ordered]@{ files = @([ordered]@{ filename = 'src/a.ps1'; status = 'modified'; changes = 4 }, [ordered]@{ filename = 'docs/old.md'; status = 'removed'; changes = 9 }) }
            calls = [System.Collections.Generic.List[string]]::new(); posts = [System.Collections.Generic.List[object]]::new()
            # fail: called with the method and the path of each call; a text
            # that it gives is the error of that call. after: the same, but GitHub takes the
            # POST first, and only the answer is lost.
            fail = $null; after = $null
        }
        [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport -Kind $Kind))
    }
    function Invoke-SfTestRest {
        param($Gh, [string]$Method, [string]$Path, $Body)
        $Gh.calls.Add("$Method $Path")
        if ($Gh.fail) { $why = & $Gh.fail $Method $Path; if ($why) { throw $why } }
        $answer = switch -CaseSensitive ("$Method $Path") {
            'GET repos/contoso/target/issues/7/comments' { @($Gh.comments) }
            'POST repos/contoso/target/issues/7/comments' {
                $Gh.posts.Add($Body)
                $new = New-SfTestComment -Id (6000 + $Gh.posts.Count) -Body $Body.body -Login $Gh.login -App $Gh.app
                $Gh.comments.Add($new)
                if ($Gh.after) { $why = & $Gh.after; if ($why) { throw $why } }
                $new
            }
            "GET repos/contoso/target/compare/$('c' * 40)...$($script:head1)" { $Gh.compare }
            default { throw "The model has no answer for $Method $Path." }
        }
        foreach ($a in @($answer)) { if ($null -ne $a) { $a | ConvertTo-Json -Depth 10 -Compress | ConvertFrom-Json -AsHashtable } }
    }
    function Publish-SfTestReview { param([string]$ReportPath = $script:reportPath, [switch]$SecondTry) Publish-SfReviewRecord -Repository 'contoso/target' -Issue 7 -StartRecord 5001 -ReportPath $ReportPath -SecondTry:$SecondTry }
    function Get-SfTestWrites { @($script:gh.calls | Where-Object { $_ -cnotlike 'GET *' }) }
    function Get-SfTestRecord {
        <# The record that the guard's own reader finds. #>
        param([string]$Kind = 'reviewer', [string]$HeadCommit = $script:head1)
        $list = @($script:gh.comments | ForEach-Object { $_ | ConvertTo-Json -Depth 10 | ConvertFrom-Json -AsHashtable })
        InModuleScope SoftwareFactory -Parameters @{ l = $list; s = @(($script:settingsText | ConvertFrom-Json -AsHashtable)['trustedSources']); k = $script:recordKinds[$Kind]; h = $HeadCommit } {
            param($l, $s, $k, $h) Get-SfJobRecord -Comments $l -TrustedSources $s -Kind $k -HeadCommit $h
        }
    }
    function Assert-SfTestReport {
        param($Answer, [string[]]$Lines, [int]$Posts = 0)
        @($Answer.Report) | Should -Be $Lines
        $Answer.Recorded | Should -Be ($Lines[0] -ceq 'Review record: on the job ticket')
        @(Get-SfTestWrites).Count | Should -Be $Posts
    }
}

AfterAll { Unblock-SfExternalCalls }

Describe 'Publish-SfReviewRecord (SF-CLOUD-REVIEWERS-1)' {
    BeforeEach {
        Mock -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile { $script:settingsText }
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest { Invoke-SfTestRest -Gh $script:gh -Method $Method -Path $Path -Body $Body }
        $script:reportPath = Join-Path $TestDrive 'report.md'
        Use-SfTestGitHub
    }

    Context 'the job ticket has no record' {
        It 'a <Kind> posts <Verdict>: one comment that the guard''s reader takes for the start commit' -ForEach @(
            @{ Kind = 'reviewer'; Verdict = 'SHIP' }
            @{ Kind = 'reviewer'; Verdict = 'FIX FIRST' }
            @{ Kind = 'security-reviewer'; Verdict = 'CLEAN' }
            @{ Kind = 'security-reviewer'; Verdict = 'FIX FIRST' }
        ) {
            Use-SfTestGitHub -Kind $Kind
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport -Kind $Kind -Verdict $Verdict))
            $r = Publish-SfTestReview
            Assert-SfTestReport $r @('Review record: on the job ticket', 'The command posted comment 6001. It is the record on the start commit.') -Posts 1
            $r.Posted | Should -BeTrue
            $r.Comment | Should -Be 6001
            (@($script:gh.posts[0].Keys)) -join ',' | Should -BeExactly 'body'
            $script:gh.posts[0].body | Should -BeExactly (New-SfTestRecordBody -Kind $Kind -Verdict $Verdict)
            $record = Get-SfTestRecord -Kind $Kind
            $record.found | Should -BeTrue
            $record.verdict | Should -BeExactly $Verdict
            $record.commit | Should -BeExactly $script:head1
        }

        It 'the record ends the worker: the coordinator reads the reviewer as finished with no end record' {
            $null = Publish-SfTestReview
            $list = @($script:gh.comments | ForEach-Object { $_ | ConvertTo-Json -Depth 10 | ConvertFrom-Json -AsHashtable })
            $read = InModuleScope SoftwareFactory -Parameters @{ l = $list; s = @(($script:settingsText | ConvertFrom-Json -AsHashtable)['trustedSources']) } {
                param($l, $s) Get-SfJobWorkers -Comments $l -CoordinatorSources @($s | Where-Object { $_['kind'] -ceq 'coordinator' }) -TrustedSources $s -Owners @('contoso-owner')
            }
            $read.Known | Should -BeTrue
            @($read.Workers | ForEach-Object { $_['state'] }) | Should -Be @('finished')
        }

        It 'a record on an older commit, and a record of the other kind, do not stop it' {
            $script:gh.comments.Insert(0, (New-SfTestComment 4001 (New-SfTestRecordBody -Commit $script:other -Verdict 'FIX FIRST') -Login 'contoso-reviewer' -App 'claude'))
            $script:gh.comments.Add((New-SfTestComment 5002 (New-SfTestRecordBody -Kind 'security-reviewer') -Login 'contoso-security' -App 'claude'))
            (Publish-SfTestReview).Report[0] | Should -BeExactly 'Review record: on the job ticket'
            $script:gh.posts.Count | Should -Be 1
            (Get-SfTestRecord).commit | Should -BeExactly $script:head1
        }

        It 'a stranger''s copy of a record does not stop it, and does not count as posted' {
            $script:gh.comments.Add((New-SfTestComment 5002 (New-SfTestRecordBody) -Login 'stranger'))
            $r = Publish-SfTestReview
            $r.Comment | Should -Be 6001
            $script:gh.posts.Count | Should -Be 1
        }
    }

    Context 'a report that is not a record is never posted' {
        It '<Name>: refused, with no write and no word of the report' -ForEach @(
            @{ Name = 'an empty file'; Text = '' }
            @{ Name = 'a word before the verdict'; Text = "Report-text`nVerdict: SHIP`nGaming: solves the problem" }
            @{ Name = 'the word of the other kind'; Text = "Verdict: CLEAN`nReport-text`nGaming: solves the problem" }
            @{ Name = 'no Gaming line'; Text = "Verdict: SHIP`nReport-text" }
            @{ Name = 'two Gaming lines'; Text = "Verdict: SHIP`nReport-text`nGaming: solves the problem`ngaming: games the checks" }
            @{ Name = 'a record line for another commit in the report'; Text = "Verdict: SHIP`nReport-text`nGaming: solves the problem`n<!-- software-factory:record kind=reviewer commit=$('b' * 40) -->" }
        ) {
            [System.IO.File]::WriteAllText($script:reportPath, $Text)
            $r = Publish-SfTestReview
            @(Get-SfTestWrites).Count | Should -Be 0
            $r.Recorded | Should -BeFalse
            $r.Report[0] | Should -BeExactly 'Review record: report refused'
            $r.Report[1] | Should -Match '^Not known: the report is not a record\. '
            $r.Report[2] | Should -BeExactly $script:refusedTables
            ($r.Report -join "`n") | Should -Not -Match 'Report-text'
        }

        It 'a refused report that is corrected is posted by the next run, one time' {
            [System.IO.File]::WriteAllText($script:reportPath, "Verdict: SHIP`nno gaming line")
            (Publish-SfTestReview).Report[0] | Should -BeExactly 'Review record: report refused'
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport))
            (Publish-SfTestReview).Report[0] | Should -BeExactly 'Review record: on the job ticket'
            $script:gh.posts.Count | Should -Be 1
        }

        It 'only the form is wrong, and the tables are correct: the verdict and the findings stay' {
            [System.IO.File]::WriteAllText($script:reportPath, "Verdict: SHIP`n$($script:tables['reviewer'])")
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: report refused', 'Not known: the report is not a record. The review has no Gaming line.', $script:refusedWords)
        }

        It 'a <Kind> whose report leaves out a changed file: refused with its name, and it never counts as a verdict' -ForEach @(@{ Kind = 'reviewer' }, @{ Kind = 'security-reviewer' }) {
            Use-SfTestGitHub -Kind $Kind
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport -Kind $Kind).Replace("`ndeleted docs/old.md", ''))
            $r = Publish-SfTestReview
            $r.Report[0..3] | Should -Be @('Review record: report refused', 'Not known: the report is not a record. The tables of what the reviewer read are not correct.', $script:refusedTables, '| No row for this file: docs/old.md')
            @(Get-SfTestWrites).Count | Should -Be 0
            (Get-SfTestRecord -Kind $Kind).found | Should -BeFalse
        }

        It 'a report of an older agent definition, with no table: the answer names each file and the form, and the corrected report is posted' {
            [System.IO.File]::WriteAllText($script:reportPath, "Verdict: SHIP`nGaming: solves the problem")
            $r = Publish-SfTestReview
            $r.Report[0] | Should -BeExactly 'Review record: report refused'
            foreach ($line in '| No row for this file: src/a.ps1', '| No row for this file: docs/old.md', '```files-read', '```claims') { $r.Report | Should -Contain $line }
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport))
            (Publish-SfTestReview).Recorded | Should -BeTrue
            $script:gh.posts.Count | Should -Be 1
        }

        It 'a wrong form and a wrong table: both in one answer' {
            [System.IO.File]::WriteAllText($script:reportPath, "Verdict: SHIP`n$($script:tables['reviewer'])".Replace('full src/a.ps1', 'part src/a.ps1'))
            $r = Publish-SfTestReview
            $r.Report[1] | Should -BeExactly 'Not known: the report is not a record. The review has no Gaming line. The tables of what the reviewer read are not correct.'
            $r.Report[3] | Should -BeExactly '| The report passes, and the reviewer read this file in part: src/a.ps1'
        }

        It 'a report file that is not there: not posted' {
            Assert-SfTestReport (Publish-SfTestReview -ReportPath (Join-Path $TestDrive 'none.md')) @('Review record: not posted', 'The command could not read the report file.', $script:stopWords)
        }

        It 'a path from the current folder of PowerShell is read there' {
            Push-Location $TestDrive
            try { (Publish-SfTestReview -ReportPath './report.md').Recorded | Should -BeTrue } finally { Pop-Location }
        }
    }

    Context 'a comment that is too long' {
        BeforeAll {
            $script:finding = '- src/a.ps1:4 - It loses a job. Impact: High.'
            $script:lastWords = 'The command posted nothing. Post the end record with failed, and write each finding below it.'
            function Set-SfTestLongReport {
                <# A report with a finding and more than 60000 bytes of claims (-In claims) or of findings. #>
                param([string]$Verdict = 'SHIP', [string]$In = 'claims', [string]$Files = '')
                $text = (New-SfTestReport -Verdict $Verdict).Replace('Tests: not run by this review.', "Tests: not run by this review.`n`n$($script:finding)")
                $long = @(1..1500 | ForEach-Object { "proved src/a.ps1:$_ <- src/other/long name of a file.ps1:$_" }) -join "`n"
                $text = if ($In -ceq 'claims') { $text.Replace("claims`nnone", "claims`n$long") } else { $text.Replace($script:finding, "$($script:finding)`n$long") }
                if ($Files) { $text = $text.Replace('full src/a.ps1', $Files) }
                [System.IO.File]::WriteAllText($script:reportPath, $text)
            }
        }

        It 'the first run refuses it, with its length, the limit and the way to shorten it' {
            Set-SfTestLongReport
            $r = Publish-SfTestReview
            @(Get-SfTestWrites).Count | Should -Be 0
            $r.Report[0] | Should -BeExactly 'Review record: report refused'
            $r.Report[1] | Should -Match '^Not known: the report is not a record\. The comment has [0-9]{5} bytes, and the limit of the factory is 60000 bytes\. Join the rows of the claims table that one place proves\. Keep each finding\.$'
            $r.Report[2] | Should -BeExactly $script:refusedWords
            [int][regex]::Match($r.Report[1], '[0-9]{5}').Value | Should -BeGreaterThan 60000
        }

        It 'the limit counts bytes, and 60000 are taken: <Extra>' -ForEach @(@{ Extra = 0 }, @{ Extra = 1 }) {
            # A letter of 2 bytes, so a count of letters gives another answer.
            $size = { [System.Text.Encoding]::UTF8.GetByteCount((New-SfTestRecordBody).Replace('Tests:', "$($args[0])Tests:")) }
            $pad = 'x' + [string]::new([char]0xE9, 20000)
            $pad += 'y' * (60000 + $Extra - (& $size $pad))
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport).Replace('Tests:', "${pad}Tests:"))
            (Publish-SfTestReview).Recorded | Should -Be (-not $Extra)
        }

        It 'the second run takes the tables out and posts <Verdict> with its finding' -ForEach @(@{ Verdict = 'SHIP' }, @{ Verdict = 'FIX FIRST' }) {
            Set-SfTestLongReport -Verdict $Verdict
            $r = Publish-SfTestReview -SecondTry
            $r.Recorded | Should -BeTrue
            $body = $script:gh.posts[0].body
            foreach ($part in $script:finding, 'Gaming: solves the problem', 'The command of the factory took the tables out of this comment, because the comment was too long.') { $body.Contains($part) | Should -BeTrue -Because $part }
            $body | Should -Not -Match 'files-read|claims'
            (Get-SfTestRecord).verdict | Should -BeExactly $Verdict
        }

        It 'a report that passes with a wrong table is never posted, also when it is too long' {
            Set-SfTestLongReport -Files 'part src/a.ps1'
            $r = Publish-SfTestReview -SecondTry
            $r.Report[0] | Should -BeExactly 'Review record: report refused'
            @(Get-SfTestWrites).Count | Should -Be 0
        }

        It 'too long also with no table: the second run refuses it, and the findings go below the end record' {
            Set-SfTestLongReport -Verdict 'FIX FIRST' -In findings
            $r = Publish-SfTestReview -SecondTry
            @(Get-SfTestWrites).Count | Should -Be 0
            $r.Report[0] | Should -BeExactly 'Review record: report refused'
            $r.Report[2] | Should -BeExactly $script:lastWords
        }
    }

    Context 'the second run (-SecondTry) loses no finding, and lets nothing pass' {
        It 'FIX FIRST with a wrong table of the files: posted as FIX FIRST, and the comment says that the table is wrong (<Kind>)' -ForEach @(@{ Kind = 'reviewer' }, @{ Kind = 'security-reviewer' }) {
            Use-SfTestGitHub -Kind $Kind
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport -Kind $Kind -Verdict 'FIX FIRST').Replace("`ndeleted docs/old.md", ''))
            (Publish-SfTestReview).Report[0] | Should -BeExactly 'Review record: report refused'
            $r = Publish-SfTestReview -SecondTry
            $r.Recorded | Should -BeTrue
            $script:gh.posts.Count | Should -Be 1
            $script:gh.posts[0].body.Contains("`n`nThe tables of this report are not correct. The command of the factory posted it because its verdict is FIX FIRST.`n<!-- software-factory:record") | Should -BeTrue
            (Get-SfTestRecord -Kind $Kind).verdict | Should -BeExactly 'FIX FIRST'
        }

        It 'a <Kind> that passes with a wrong table of the files: refused again' -ForEach @(@{ Kind = 'reviewer' }, @{ Kind = 'security-reviewer' }) {
            Use-SfTestGitHub -Kind $Kind
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport -Kind $Kind).Replace("`ndeleted docs/old.md", ''))
            $r = Publish-SfTestReview -SecondTry
            $r.Report[0] | Should -BeExactly 'Review record: report refused'
            $r.Report[2] | Should -BeExactly 'The command posted nothing. Post the end record with failed, and write each finding below it.'
            @(Get-SfTestWrites).Count | Should -Be 0
        }

        It 'FIX FIRST with a wrong form: refused again, never posted as a record that the reader cannot read' {
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport -Verdict 'FIX FIRST').Replace('Gaming: solves the problem', 'x'))
            (Publish-SfTestReview -SecondTry).Report[0] | Should -BeExactly 'Review record: report refused'
            @(Get-SfTestWrites).Count | Should -Be 0
        }

        It 'a correct report is posted with no added sentence' {
            $null = Publish-SfTestReview -SecondTry
            $script:gh.posts[0].body | Should -BeExactly (New-SfTestRecordBody)
        }
    }

    Context 'the start record: the rule of Get-SfWorkerJobText' {
        It 'refuses with no write: <Name>' -ForEach @(
            @{ Name = 'no such comment'; Case = 'none'; Why = 'Comment 5001 is not a start record of the coordinator on issue 7.' }
            @{ Name = 'a start record that a stranger wrote'; Case = 'stranger'; Why = 'Comment 5001 is not a start record of the coordinator on issue 7.' }
            @{ Name = 'an edited start record'; Case = 'edited'; Why = 'The start record changed after the coordinator wrote it.' }
            @{ Name = 'a reviewer that has its end record'; Case = 'ended'; Why = 'The start record has its end record.' }
            @{ Name = 'a builder'; Case = 'builder'; Why = 'The start record is not for a reviewer or a security reviewer.' }
            @{ Name = 'no start commit'; Case = 'no-commit'; Why = 'The start record names no start commit.' }
            @{ Name = 'no rules commit'; Case = 'no-rules'; Why = 'The start record names no rules commit.' }
            @{ Name = 'an edited record on the start commit'; Case = 'edited-record'; Why = 'The command could not read the state of the workers of the job ticket.' }
            @{ Name = 'an edited record beside the end record'; Case = 'ended-edited'; Why = 'The command could not read the records of the job ticket.' }
        ) {
            $list = $script:gh.comments
            $list.Clear()
            $end = InModuleScope SoftwareFactory -Parameters @{ c = $script:head1 } { param($c) New-SfWorkerEndLine -Kind 'reviewer' -Round 1 -StartCommit $c -Result 'failed' }
            switch ($Case) {
                'none' { $list.Add((New-SfTestComment 4001 (New-SfTestStart))) }
                'stranger' { $list.Add((New-SfTestComment 5001 (New-SfTestStart) -Login 'stranger')) }
                'edited' { $list.Add((New-SfTestComment 5001 (New-SfTestStart) -Edited)) }
                'builder' { $list.Add((New-SfTestComment 5001 (New-SfTestStart -Kind 'builder'))) }
                'no-commit' { $list.Add((New-SfTestComment 5001 (New-SfTestStart -StartCommit ''))) }
                'no-rules' { $list.Add((New-SfTestComment 5001 ((New-SfTestStart) -replace '(?m)^Rules commit: .*$', 'Rules commit: none'))) }
                default {
                    $list.Add((New-SfTestComment 5001 (New-SfTestStart)))
                    if ($Case -clike 'ended*') { $list.Add((New-SfTestComment 5002 $end -Login 'contoso-reviewer' -App 'claude')) }
                    if ($Case -clike '*edited*') { $list.Add((New-SfTestComment 5003 (New-SfTestRecordBody) -Login 'contoso-reviewer' -App 'claude' -Edited)) }
                }
            }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: not posted', $Why, $script:stopWords)
        }

        It 'an edited start record is refused also when its record is there' {
            $script:gh.comments.Clear()
            $script:gh.comments.Add((New-SfTestComment 5001 (New-SfTestStart) -Edited))
            $script:gh.comments.Add((New-SfTestComment 5003 (New-SfTestRecordBody) -Login 'contoso-reviewer' -App 'claude'))
            (Publish-SfTestReview).Report[0] | Should -BeExactly 'Review record: not posted'
        }
    }

    Context 'a read that fails: no write' {
        It 'the settings file' {
            Mock -ModuleName SoftwareFactory Read-SfCoordinatorTargetFile { throw 'GitHub answered HTTP 502.' }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: not posted', 'The command could not read the settings file (.factory/settings.json).', $script:stopWords)
        }

        It 'the comments of the job ticket' {
            $script:gh.fail = { param($m) if ($m -ceq 'GET') { 'GitHub answered HTTP 502 for GET x.' } }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: not posted', 'The command could not read the comments of the job ticket.', $script:stopWords)
        }
    }

    Context 'the list of the changed files is Not known: no write' {
        It 'GitHub does not answer the compare' {
            $script:gh.fail = { param($m, $where) if ($where -clike '*/compare/*') { 'GitHub answered HTTP 502 for GET x.' } }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: not posted', 'The command could not read the list of the changed files of the branch.', $script:stopWords)
        }

        It 'the compare lists 300 files' {
            $script:gh.compare = @{ files = @(1..300 | ForEach-Object { @{ filename = "f$_"; status = 'added'; changes = 1 } }) }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: not posted', 'The branch changes 300 files or more, so the command cannot read the whole list. Split the item into smaller items.', $script:stopWords)
        }
    }

    Context 'the POST is made once' {
        It 'GitHub refuses it (HTTP 403): not posted, one POST, and the job ticket is read again' {
            $script:gh.fail = { param($m) if ($m -ceq 'POST') { 'GitHub answered HTTP 403 for POST x.' } }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: not posted', 'GitHub refused the comment (HTTP 403).', $script:stopWords) -Posts 1
            $script:gh.calls[-1] | Should -BeExactly 'GET repos/contoso/target/issues/7/comments'
        }

        It 'no clear answer (<Answer>), and the job ticket shows none: Not known, never "not posted"' -ForEach @(
            @{ Answer = 'GitHub answered HTTP 502 for POST x.' }
            @{ Answer = 'GitHub did not answer POST x: timeout' }
        ) {
            $script:words = $Answer
            $script:gh.fail = { param($m) if ($m -ceq 'POST') { $script:words } }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: Not known', $script:unclear, $script:unknownWords) -Posts 1
        }

        It 'a refusal, and the second read fails: Not known' {
            $script:sawPost = $false
            $script:gh.fail = {
                param($m)
                if ($m -ceq 'POST') { $script:sawPost = $true; return 'GitHub answered HTTP 403 for POST x.' }
                if ($script:sawPost) { 'GitHub answered HTTP 502 for GET x.' }
            }
            Assert-SfTestReport (Publish-SfTestReview) @('Review record: Not known', $script:unclear, $script:unknownWords) -Posts 1
        }

        It 'a comment from an account that is not the trusted source (<Case>): Not known, never "on the job ticket"' -ForEach @(@{ Case = 'login' }, @{ Case = 'app' }) {
            if ($Case -ceq 'login') { $script:gh.login = 'contoso-owner' } else { $script:gh.app = $null }
            $r = Publish-SfTestReview
            $r.Recorded | Should -BeFalse
            $r.Posted | Should -BeTrue
            $r.Report[0] | Should -BeExactly 'Review record: Not known'
            $r.Report[1] | Should -Match '^The command posted comment 6001, and the reader of the records does not find it'
            $r.Report[2] | Should -BeExactly $script:unknownWords
            $script:gh.posts.Count | Should -Be 1
        }
    }

    Context 'kill and resume (hard rule 3)' {
        It 'a run that stops before the POST, then a second run: one record' {
            $script:gh.fail = { param($m) if ($m -ceq 'POST') { 'GitHub did not answer: the run stopped.' } }
            $null = Publish-SfTestReview
            $script:gh.comments.Count | Should -Be 1
            $script:gh.fail = $null
            (Publish-SfTestReview).Posted | Should -BeTrue
            $script:gh.posts.Count | Should -Be 1
        }

        It 'GitHub took the POST and the answer was lost: the same run finds the record, with one POST' {
            $script:gh.after = { 'GitHub did not answer POST: timeout' }
            $r = Publish-SfTestReview
            Assert-SfTestReport $r @('Review record: on the job ticket', 'Comment 6001 is the record on the start commit. GitHub gave an error, and the job ticket then showed it.') -Posts 1
            $r.Posted | Should -BeFalse
            $script:gh.posts.Count | Should -Be 1
        }

        It 'the run dies after the POST, with every later call dead: a second run finds the record and makes no POST' {
            $script:dead = $false
            $script:gh.after = { $script:dead = $true; 'GitHub did not answer POST: the run stopped.' }
            $script:gh.fail = { if ($script:dead) { 'GitHub did not answer: the run stopped.' } }
            (Publish-SfTestReview).Report[0] | Should -BeExactly 'Review record: Not known'
            $script:dead = $false
            $r = Publish-SfTestReview
            $r.Report | Should -Be @('Review record: on the job ticket', 'Comment 6001 was the record on the start commit before this command. The command wrote nothing.')
            $r.Posted | Should -BeFalse
            $script:gh.posts.Count | Should -Be 1
        }

        It 'run twice for a <Kind>, the second time with the other verdict: the first record stays the only one' -ForEach @(@{ Kind = 'reviewer' }, @{ Kind = 'security-reviewer' }) {
            Use-SfTestGitHub -Kind $Kind
            $null = Publish-SfTestReview
            [System.IO.File]::WriteAllText($script:reportPath, (New-SfTestReport -Kind $Kind -Verdict 'FIX FIRST'))
            $again = Publish-SfTestReview
            $again.Recorded | Should -BeTrue
            $again.Posted | Should -BeFalse
            $script:gh.posts.Count | Should -Be 1
            (Get-SfTestRecord -Kind $Kind).verdict | Should -Not -Be 'FIX FIRST'
        }
    }

    It 'the command uses the one check of the start record, the one writer of a record comment and the one reader' {
        $code = Get-SfCodeOnly -Language PowerShell -Text ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'src/SoftwareFactory/Public/Publish-SfReviewRecord.ps1')))
        foreach ($name in 'Get-SfWorkerStartRecordRead', 'ConvertTo-SfRecordComment', 'New-SfRecordLine', 'Get-SfJobRecord', 'Test-SfReviewTable') { $code | Should -Match "\b$name\b" }
    }
}
