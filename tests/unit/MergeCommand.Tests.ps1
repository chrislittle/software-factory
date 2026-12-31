#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MERGE-COMMAND-1: the owner's merge command (design section 5, Who makes
# the merge call). It reads the job fresh, runs the guard on the pull request's
# head, and only on the guard's allow makes the merge call with that commit id;
# then the Merged label; then the status comment.
#
# Every case starts from the REAL answers recorded in the sandbox
# (tests/unit/_MergeProofAnswers.ps1), changed so that the guard allows: the
# merge proof reader, its writer and the guard all run for real. Only the
# boundary is mocked: Invoke-SfGitHubRest gives back the recorded answers, and
# the merge call, the label writes and the status comment write change one
# fake GitHub ($script:world) and record each call in order.
#
# The data can disagree: the job ticket is issue 7 and the pull request is 16,
# so a reader that mixes the two up finds no answer.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls
    # SF-RETRY-1: the boundary waits before a retry and between two writes.
    # No test here sleeps: the wait is mocked for the whole file.
    Mock -ModuleName SoftwareFactory Wait-SfGitHubSeconds { }

    . (Join-Path $PSScriptRoot '_MergeProofAnswers.ps1')

    $script:jobNumber = 7
    $script:statusId = 9000000100
    $script:mergeCommit = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $script:reviewLink = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000001'
    # SF-FAIL-BEFORE-PASS-AFTER-1: the test record comment of the passing answers.
    $script:testRecordLink = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000002'
    $script:prRunLink = 'https://github.com/contoso/factory-sandbox/actions/runs/7001'
    $script:jobKeys = @{
        comments = "$script:repo/issues/7/comments?per_page=100"
        labels   = "$script:repo/issues/7/labels?per_page=100"
        jobIssue = "$script:repo/issues/7"
        jobEvents = "$script:repo/issues/7/events?per_page=100"
    }

    function Set-SfMcLabels {
        <# The labels of the job ticket now (one page). #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [string[]]$Names = @())
        $Answers[$script:jobKeys.labels] = @(, @($Names | Where-Object { $_ } | ForEach-Object { @{ name = $_; color = 'b60205' } }))
    }

    function Get-SfMcLabels {
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)
        @($Answers[$script:jobKeys.labels][0] | ForEach-Object { $_.name } | Sort-Object)
    }

    function New-SfMcStatusBody {
        <#
            The coordinator's status comment for the job at CI, written by the
            factory's own writer. -Version 1 or 2 gives a comment that a
            coordinator wrote before job-status version 2 (SF-READ-WAIT-1) or
            version 3 (SF-DONE-MEANS-1), and -Version 3 one from before version
            4 (SF-READ-WAIT-TIME-1), and -Version 4 one from before version 5
            (SF-GUARD-STALE-LOOP-1), and -Version 5 one from before version 6
            (SF-READY-TO-MERGE-1): the writer writes version 6 only, so that
            body is put together here. -DoneMeans is the doneMeans field of a
            version 3 to 6 comment; the default is the answer none.
            -OwnerMerge is the ownerMerge field of a version 6 comment.
        #>
        param([string]$State = 'ci', [int]$Issue = 7, [string]$MergedAt, [ValidateSet(1, 2, 3, 4, 5, 6)][int]$Version = 6, [AllowNull()][System.Collections.IDictionary]$OwnerMerge = $null, [AllowNull()][System.Collections.IDictionary]$DoneMeans = $null)
        $doc = [ordered]@{
                schemaVersion = 6; issue = $Issue; item = 'SB-DURATION-FRACTION-1'; state = $State; round = 1; workType = 'pc-claude'; ciRunners = 'fixed'
                review        = [ordered]@{ verdict = 'ship'; commit = $script:head; link = $script:reviewLink }
                security      = [ordered]@{ needed = $false; verdict = 'none'; commit = $null; link = $null }
                ciResult      = [ordered]@{ result = 'passed'; commit = $script:head; link = $script:prRunLink }
                needsOwner    = $false
                failedReadRuns = 0
                failedReadSince = $null
                readWaitAt    = $null
                staleHead     = $null
                ownerMerge    = $OwnerMerge
                reason        = 'The guard allowed the merge at commit c2f35db. The job waits for the merge call.'
                doneMeans     = $(if ($null -ne $DoneMeans) { $DoneMeans } else { [ordered]@{ answer = 'none'; sentences = @() } })
                merge         = $null
            }
        if ($MergedAt) {
            # A status that says Merged, at the commit given.
            $doc.state = 'merged'
            $doc.reason = 'The pull request is merged at commit {0}.' -f $MergedAt.Substring(0, 7)
            $doc.merge = [ordered]@{ commit = $MergedAt; reviewLink = $script:reviewLink; ciRunLink = $script:prRunLink }
        }
        if ($Version -ne 6) {
            $doc.schemaVersion = $Version
            $doc.Remove('ownerMerge')
            if ($Version -le 4) { $doc.Remove('staleHead') }
            if ($Version -le 3) { $doc.Remove('failedReadSince'); $doc.Remove('readWaitAt') }
            if ($Version -le 2) { $doc.Remove('doneMeans') }
            if ($Version -eq 1) { $doc.Remove('failedReadRuns') }
            return ("State: CI. Round 1 of 3.`n$($doc.reason)`n`n<!-- software-factory:job-status -->`n" + '```json' + "`n" + ($doc | ConvertTo-Json -Depth 10) + "`n" + '```' + "`n<!-- /software-factory:job-status -->`n")
        }
        & (Get-Module SoftwareFactory) { param($s) ConvertTo-SfStatusComment -Status $s } $doc
    }

    function New-SfMcAnswers {
        <#
            Answers on which the guard allows the merge of pull request 16 at
            its head: the recorded passing answers, with the pull request open,
            the job ticket at CI as issue 7, a link on the review record and
            on each CI run, and (unless -NoStatus) the coordinator's status
            comment.
        #>
        param([switch]$NoStatus, [string]$MergeCall, [ValidateSet(1, 2, 3, 4)][int]$StatusVersion = 3, [AllowNull()][System.Collections.IDictionary]$DoneMeans = $null)
        $answers = New-SfTestPassingAnswers
        foreach ($k in 'comments', 'labels', 'jobIssue', 'jobEvents') {
            $answers[$script:jobKeys[$k]] = $answers[$script:keys[$k]]
            $answers.Remove($script:keys[$k])
        }
        $answers[$script:jobKeys.jobIssue].number = 7
        $answers[$script:jobKeys.jobIssue].title = 'SB-DURATION-FRACTION-1: Format-SbDuration refuses fractions'
        $pull = $answers[$script:keys.pull]
        $pull.state = 'open'; $pull.merged = $false
        # SF-READY-PROOF-1: the job's own branch, in the target itself. The
        # recorded answer has the branch feat/sb-duration-fraction-1 and no
        # head repository (the fixture keeps few fields); head.repo.full_name
        # is GitHub's shape (REST "Get a pull request", read 2026-11-29).
        $pull.head.ref = 'factory/job-7'
        $pull.head.repo = @{ full_name = 'contoso/factory-sandbox'; fork = $false }
        # The merge commit the fake merge call gives, read after the merge:
        # its parents are main as the guard read it, and the head.
        $answers["$script:repo/commits/$script:mergeCommit"] = @{ sha = $script:mergeCommit; parents = @(@{ sha = $script:mainHead }, @{ sha = $script:head }) }
        foreach ($c in $answers[$script:jobKeys.comments][0]) {
            if ($c.id -eq 9000000001) { $c.html_url = $script:reviewLink }
            if ($c.id -eq 9000000002) { $c.html_url = $script:testRecordLink }
        }
        foreach ($page in $answers[$script:keys.headRuns]) {
            foreach ($run in $page.workflow_runs) { $run.html_url = $(if ($run.event -eq 'pull_request') { $script:prRunLink } else { 'https://github.com/contoso/factory-sandbox/actions/runs/7002' }) }
            # The push run first: the link must come from the pull_request run
            # by the rule, not by the order GitHub happened to give.
            $page.workflow_runs = @($page.workflow_runs | Sort-Object { if ($_.event -eq 'push') { 0 } else { 1 } })
        }
        Set-SfMcLabels $answers @('factory:ci', 'round:1', 'worker:pc-claude')
        if (-not $NoStatus) {
            $status = New-SfTestComment -Id $script:statusId -Body (New-SfMcStatusBody -Version $StatusVersion -DoneMeans $DoneMeans)
            $status.html_url = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000100'
            $pages = $answers[$script:jobKeys.comments]
            $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + $status
        }
        if ($MergeCall) {
            $settings = Get-SfTestSettings $answers
            $settings.mergeCall = $MergeCall
            Set-SfTestSettings -Answers $answers -Settings $settings
        }
        $answers
    }

    function Use-SfMcWorld {
        <#
            Mocks the boundary over one fake GitHub. -MergeAnswer is what the
            merge call gives (merged changes the world). -StopAfter names the
            write after which the run stops (the write is done, then the
            boundary throws, as when the process is killed). -FailAt names a
            write that fails before it changes anything.
        #>
        param(
            [Parameter(Mandatory)][System.Collections.IDictionary]$World,
            [string]$MergeAnswer = 'merged',
            [int]$MergeStatus = 200,
            [string]$StopAfter,
            [string]$FailAt
        )
        $script:world = $World
        $script:mergeAnswer = $MergeAnswer
        $script:mergeStatus = $MergeStatus
        $script:stopAfter = $StopAfter
        $script:failAt = $FailAt
        $script:writes = [System.Collections.Generic.List[object]]::new()
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest {
            if ($Method -ne 'GET') { throw "The merge command sent $Method $Path through the general call." }
            $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
            $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
            if (-not $script:world.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
            $answer = $script:world[$key]
            if ($answer -is [System.Collections.IDictionary] -and $answer.Contains('__status')) { throw "GitHub answered HTTP $($answer['__status']) for $Method $Path." }
            # A copy, so the run cannot change the fake GitHub by changing what it read.
            $answer = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $answer -Depth 64) -AsHashtable -NoEnumerate
            if ($Paginate) { return @(foreach ($page in $answer) { foreach ($item in @($page)) { $item } }) }
            $answer
        }
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubMergeCall {
            $script:writes.Add([pscustomobject]@{ What = 'merge'; Commit = $Commit; PullRequest = $PullRequest; Repository = $Repository })
            if ($script:failAt -eq 'merge') { throw 'GitHub did not answer.' }
            if ($script:mergeAnswer -eq 'merged') {
                $script:world[$script:keys.pull].merged = $true
                $script:world[$script:keys.pull].state = 'closed'
                if ($script:stopAfter -eq 'merge') { throw 'The run stopped.' }
                return [pscustomobject]@{ Outcome = 'merged'; Status = 200; MergeCommit = $script:mergeCommit; Said = '' }
            }
            [pscustomobject]@{ Outcome = $script:mergeAnswer; Status = $script:mergeStatus; MergeCommit = $null; Said = '' }
        }
        # SF-MERGE-COMMAND-WRITERS-1: the merge command writes with the
        # coordinator's two writers. The fake does what Set-SfCoordinatorLabels
        # does, in its order: one add of every new label, THEN one removal for
        # each old label. A stop or a failure can come between any two calls.
        Mock -ModuleName SoftwareFactory Set-SfCoordinatorLabels {
            $toAdd = @($Add | Where-Object { $_ })
            if ($toAdd.Count) {
                $script:writes.Add([pscustomobject]@{ What = 'add'; Names = $toAdd; Issue = $Issue; Repository = $Repository })
                if ($script:failAt -eq 'add') { throw 'GitHub answered HTTP 502 for POST.' }
                Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + $toAdd | Sort-Object -Unique)
                if ($script:stopAfter -eq 'add') { throw 'The run stopped.' }
            }
            foreach ($gone in @($Remove | Where-Object { $_ })) {
                $script:writes.Add([pscustomobject]@{ What = 'remove'; Names = @($gone); Issue = $Issue; Repository = $Repository })
                if ($script:failAt -eq 'remove') { throw 'GitHub answered HTTP 502 for DELETE.' }
                Set-SfMcLabels $script:world @(Get-SfMcLabels $script:world | Where-Object { $_ -cne $gone })
                if ($script:stopAfter -eq 'remove') { throw 'The run stopped.' }
            }
        }
        Mock -ModuleName SoftwareFactory Set-SfCoordinatorStatusComment {
            # With no comment id the coordinator's writer POSTs a new comment.
            # The merge command never asks for that (design section 5, The
            # merge command): the fake fails the test on it.
            if ($null -eq $CommentId) { throw 'The merge command asked for a new status comment.' }
            $script:writes.Add([pscustomobject]@{ What = 'status'; CommentId = $CommentId; Body = $Body; Issue = $Issue; Repository = $Repository })
            if ($script:failAt -eq 'status') { throw 'GitHub answered HTTP 502 for PATCH.' }
            foreach ($page in $script:world[$script:jobKeys.comments]) { foreach ($c in @($page)) { if ($c.id -eq $CommentId) { $c.body = $Body } } }
            if ($script:stopAfter -eq 'status') { throw 'The run stopped.' }
        }
    }

    function Invoke-SfMc {
        <# One run of the merge command against the fake GitHub. A stop ends the run as a kill does. #>
        try { Invoke-SfJobMerge -Repository 'contoso/factory-sandbox' -Job $script:jobNumber -PullRequest 16 }
        catch { if ($_.Exception.Message -notmatch 'The run stopped') { throw } ; [pscustomobject]@{ Outcome = 'stopped'; Lines = @() } }
    }

    function Get-SfMcStatusDoc {
        <# The status document in the fake GitHub's status comment. #>
        $c = @($script:world[$script:jobKeys.comments] | ForEach-Object { $_ } | Where-Object { $_.id -eq $script:statusId })
        (& (Get-Module SoftwareFactory) { param($b) ConvertFrom-SfStatusComment -Body $b } $c[0].body).Status
    }

    function Get-SfMcGuard {
        <# The guard's own decision on the answers, run apart from the merge command. #>
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)
        $script:recorded = $Answers
        Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest {
            $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
            $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
            if (-not $script:recorded.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
            $answer = $script:recorded[$key]
            if ($Paginate) { return @(foreach ($page in $answer) { foreach ($item in @($page)) { $item } }) }
            $answer
        }
        $json = InModuleScope SoftwareFactory { Get-SfMergeProofJson -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 7 }
        ConvertFrom-Json -InputObject (Test-SfMergeAllowed -ProofJson $json) -AsHashtable
    }
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the merge command: an allow merges at exactly the commit the guard allowed' {

    It 'the test answers really give the guard''s allow for the head commit' {
        $decision = Get-SfMcGuard (New-SfMcAnswers)
        @($decision.reasons | ForEach-Object text) -join ' | ' | Should -BeExactly ''
        $decision.decision | Should -BeExactly 'allow'
        $decision.headCommit | Should -BeExactly $script:head
    }

    It 'makes one merge call with the head commit, then adds Merged, then removes CI, then writes the status comment' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge,add,remove,status'
        $script:writes[0].Commit | Should -BeExactly $script:head
        $script:writes[0].PullRequest | Should -Be 16
        $script:writes[0].Repository | Should -BeExactly 'contoso/factory-sandbox'
        @($script:writes[1].Names) -join ',' | Should -BeExactly 'factory:merged'
        $script:writes[1].Issue | Should -Be 7
        @($script:writes[2].Names) -join ',' | Should -BeExactly 'factory:ci'
        $script:writes[3].CommentId | Should -Be $script:statusId
        (Get-SfMcLabels $script:world) -join ',' | Should -BeExactly 'factory:merged,round:1,worker:pc-claude'
    }

    It 'a start label goes before Merged is added, at a merge and when a later run finishes one (SF-CLOUD-WORKER-NOISE-1)' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('start:reviewer', 'start:date'))
        # A merge by another hand: the run makes no merge call.
        $script:world[$script:keys.pull].merged = $true
        $script:world[$script:keys.pull].state = 'closed'
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        @($script:writes | ForEach-Object { "$($_.What) $($_.Names)".Trim() }) -join ',' | Should -BeExactly 'remove start:reviewer,add factory:merged,remove factory:ci,status'
        (Get-SfMcLabels $script:world) -join ',' | Should -BeExactly 'factory:merged,round:1,start:date,worker:pc-claude'

        Use-SfMcWorld -World (New-SfMcAnswers)
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('start:reviewer'))
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        @($script:writes | ForEach-Object { "$($_.What) $($_.Names)".Trim() }) -join ',' | Should -BeExactly 'merge,remove start:reviewer,add factory:merged,remove factory:ci,status'
    }

    It 'a run stopped before write <K> after the merge: the next run ends the job at Merged with no start label and one merge call (SF-CLOUD-WORKER-NOISE-1)' -ForEach @(1..4 | ForEach-Object { @{ K = $_ } }) {
        # Writes: start label remove, Merged add, CI remove, status.
        $world = New-SfMcAnswers
        Use-SfMcWorld -World $world
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('start:builder'))
        $script:noiseWrites = 0
        $script:noiseKill = $K
        # A kill: this write and every later one of the run do not happen.
        $script:noiseGate = { $script:noiseWrites++; if ($script:noiseKill -and $script:noiseWrites -ge $script:noiseKill) { throw 'The run stopped.' } }
        Mock -ModuleName SoftwareFactory Set-SfCoordinatorLabels {
            $new = @($Add | Where-Object { $_ })
            if ($new.Count) { & $script:noiseGate; Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + $new | Sort-Object -Unique) }
            foreach ($gone in @($Remove | Where-Object { $_ })) { & $script:noiseGate; Set-SfMcLabels $script:world @(Get-SfMcLabels $script:world | Where-Object { $_ -cne $gone }) }
        }
        Mock -ModuleName SoftwareFactory Set-SfCoordinatorStatusComment {
            & $script:noiseGate
            foreach ($page in $script:world[$script:jobKeys.comments]) { foreach ($c in @($page)) { if ($c.id -eq $CommentId) { $c.body = $Body } } }
        }
        (Invoke-SfMc).Outcome | Should -BeIn @('stopped', 'not-known')
        $script:noiseWrites | Should -BeGreaterOrEqual $K
        $script:noiseKill = 0
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        (Get-SfMcLabels $script:world) -join ',' | Should -BeExactly 'factory:merged,round:1,worker:pc-claude'
        (Get-SfMcStatusDoc).state | Should -BeExactly 'merged'
        @($script:writes | Where-Object { $_.What -eq 'merge' }).Count | Should -Be 1
    }

    It 'a start label that is the only thing left on a merged job is removed by a later run, and the run after it changes nothing (SF-CLOUD-WORKER-NOISE-1)' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('start:builder'))
        $script:writes.Clear()
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        @($script:writes | ForEach-Object { "$($_.What) $($_.Names)".Trim() }) -join ',' | Should -BeExactly 'remove start:builder'
        (Invoke-SfMc).Outcome | Should -BeExactly 'nothing-to-do'
    }

    It 'a start label that GitHub does not remove stops no merge record (SF-CLOUD-WORKER-NOISE-1)' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('start:reviewer'))
        Mock -ModuleName SoftwareFactory Set-SfCoordinatorLabels { throw 'GitHub answered HTTP 502 for DELETE.' } -ParameterFilter { @($Remove) -ccontains 'start:reviewer' }
        $result = Invoke-SfMc
        $result.Outcome | Should -BeExactly 'merged'
        @($result.Lines) -join '|' | Should -BeLike '*could not remove each of these labels from the job ticket: start:reviewer.|Run the merge command again. It removes what is left and makes no merge call.*'
        (Get-SfMcLabels $script:world) -join ',' | Should -BeExactly 'factory:merged,round:1,start:reviewer,worker:pc-claude'
    }

    # SF-READY-TO-MERGE-1 (design section 4, The label ready-to-merge).
    It 'the label ready-to-merge goes before Merged is added, and the status comment says no merge command any more' {
        $world = New-SfMcAnswers -NoStatus
        $own = [ordered]@{ commit = $script:head; pullRequest = 16; command = 'tools/Merge-SfJob.ps1 -Repository contoso/factory-sandbox -Job 7 -PullRequest 16' }
        $c = New-SfTestComment -Id $script:statusId -Body (New-SfMcStatusBody -OwnerMerge $own)
        $c.html_url = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000100'
        $pages = $world[$script:jobKeys.comments]
        $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + $c
        Use-SfMcWorld -World $world
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('ready-to-merge'))
        (Get-SfMcStatusDoc).ownerMerge.commit | Should -BeExactly $script:head
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        @($script:writes | ForEach-Object { "$($_.What) $($_.Names)".Trim() }) -join ',' | Should -BeExactly 'merge,remove ready-to-merge,add factory:merged,remove factory:ci,status'
        (Get-SfMcLabels $script:world) -join ',' | Should -BeExactly 'factory:merged,round:1,worker:pc-claude'
        $doc = Get-SfMcStatusDoc
        $doc.schemaVersion | Should -Be 6
        $doc.Contains('ownerMerge') | Should -BeTrue
        $doc.ownerMerge | Should -BeNullOrEmpty
    }

    It 'a label ready-to-merge that is the only thing left on a merged job is removed by a later run, and the run after it changes nothing (SF-READY-TO-MERGE-1)' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('ready-to-merge'))
        $script:writes.Clear()
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        @($script:writes | ForEach-Object { "$($_.What) $($_.Names)".Trim() }) -join ',' | Should -BeExactly 'remove ready-to-merge'
        (Invoke-SfMc).Outcome | Should -BeExactly 'nothing-to-do'
    }

    It 'a label ready-to-merge that GitHub does not remove stops no merge record, and the lines name it (SF-READY-TO-MERGE-1)' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        Set-SfMcLabels $script:world (@(Get-SfMcLabels $script:world) + @('ready-to-merge'))
        Mock -ModuleName SoftwareFactory Set-SfCoordinatorLabels { throw 'GitHub answered HTTP 502 for DELETE.' } -ParameterFilter { @($Remove) -ccontains 'ready-to-merge' }
        $result = Invoke-SfMc
        $result.Outcome | Should -BeExactly 'merged'
        @($result.Lines) -join '|' | Should -BeLike '*could not remove each of these labels from the job ticket: ready-to-merge.|Run the merge command again. It removes what is left and makes no merge call.*'
        (Get-SfMcStatusDoc).state | Should -BeExactly 'merged'
    }

    It 'a label ready-to-merge that somebody set by hand merges nothing: the guard refuses, and the command writes nothing (SF-READY-TO-MERGE-1)' {
        $world = New-SfMcAnswers
        Set-SfMcLabels $world @('factory:ci', 'round:1', 'worker:pc-claude', 'factory:needs-owner', 'ready-to-merge')
        (Get-SfMcGuard $world).decision | Should -BeExactly 'refuse'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $run.Lines[0] | Should -BeExactly 'The guard refused the merge.'
        $script:writes.Count | Should -Be 0
    }

    It 'the label ready-to-merge does not have to be there: the guard decides, never the label (SF-READY-TO-MERGE-1)' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        (Get-SfMcLabels $script:world) | Should -Not -Contain 'ready-to-merge'
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
    }

    It 'writes with the coordinator''s writers, one call each, on the job ticket of the target (SF-MERGE-COMMAND-WRITERS-1)' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        # One label call that adds Merged and removes CI, in the coordinator's
        # order, and one status comment edit, both on issue 7 (not the pull
        # request, 16) of the target.
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorLabels -Times 1 -Exactly -ParameterFilter {
            $Repository -ceq 'contoso/factory-sandbox' -and $Issue -eq 7 -and (@($Add) -join ',') -ceq 'factory:merged' -and (@($Remove) -join ',') -ceq 'factory:ci'
        }
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorStatusComment -Times 1 -Exactly -ParameterFilter {
            $Repository -ceq 'contoso/factory-sandbox' -and $Issue -eq 7 -and $CommentId -eq $script:statusId
        }
        @($script:writes | Where-Object { $_.What -ne 'merge' } | ForEach-Object Issue) -join ',' | Should -BeExactly '7,7,7'
    }

    It 'writes no status comment and is Not known when the plan has a status body with no comment id' {
        # The plan always gives the two together (Get-SfMergeCommandPlan).
        # This pins the merge command's own gate, should a later plan change
        # give a body alone: the coordinator's writer posts a new comment for
        # a $null id, and the merge command never posts one (design section 5).
        # Before one writer, the mandatory id refused a null id and the run was
        # Not known; the gate keeps that answer (review of
        # SF-MERGE-COMMAND-WRITERS-1), never a silent 'finished'.
        Use-SfMcWorld -World (New-SfMcAnswers)
        Mock -ModuleName SoftwareFactory Get-SfMergeCommandPlan {
            [pscustomobject]@{
                Outcome = 'finish'; Commit = $script:head; Lines = @('Pull request #16 is merged.')
                AddLabels = @(); RemoveLabels = @(); StatusBody = 'State: Merged.'; StatusCommentId = $null; Dispatch = $null
            }
        }
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        Should -Invoke -ModuleName SoftwareFactory Set-SfCoordinatorStatusComment -Times 0 -Exactly
        $script:writes.Count | Should -Be 0
    }

    It 'writes a merged status document with the merge commit and the links to the review and the CI run' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        $null = Invoke-SfMc
        $doc = Get-SfMcStatusDoc
        $doc.state | Should -BeExactly 'merged'
        $doc.issue | Should -Be 7
        $doc.item | Should -BeExactly 'SB-DURATION-FRACTION-1'
        $doc.round | Should -Be 1
        $doc.workType | Should -BeExactly 'pc-claude'
        $doc.ciRunners | Should -BeExactly 'fixed'
        $doc.needsOwner | Should -BeFalse
        $doc.merge.commit | Should -BeExactly $script:head
        $doc.merge.reviewLink | Should -BeExactly $script:reviewLink
        $doc.merge.ciRunLink | Should -BeExactly $script:prRunLink -Because 'the pull_request run comes first, as the step table gives it'
        $doc.reason | Should -BeExactly 'The pull request is merged at commit c2f35db.'
        $doc.security.needed | Should -BeFalse
    }

    # Changed on purpose by SF-DONE-MEANS-1: the merge command writes version
    # 3 over a comment of version 1 or 2, with the doneMeans answer none. Since
    # SF-GUARD-STALE-LOOP-1 it writes version 5, over version 4 too.
    It 'reads a version <Version> status comment (written before version 5) and writes version 5 over it, with the count 0 and the answer none' -ForEach @(
        @{ Version = 1 }
        @{ Version = 2 }
        @{ Version = 3 }
        @{ Version = 4 }
    ) {
        $old = New-SfMcStatusBody -Version $Version
        (& (Get-Module SoftwareFactory) { param($b) ConvertFrom-SfStatusComment -Body $b } $old).Status.schemaVersion | Should -Be $Version
        Use-SfMcWorld -World (New-SfMcAnswers -StatusVersion $Version)
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        $doc = Get-SfMcStatusDoc
        $doc.schemaVersion | Should -Be 6
        $doc.failedReadRuns | Should -Be 0
        $doc.failedReadSince | Should -BeNullOrEmpty
        $doc.readWaitAt | Should -BeNullOrEmpty
        $doc.state | Should -BeExactly 'merged'
        $doc.doneMeans.answer | Should -BeExactly 'none'
        @($doc.doneMeans.sentences).Count | Should -Be 0
    }

    It 'the merged status document keeps what "done" means as the coordinator''s status comment had it (SF-DONE-MEANS-1; answer <Answer>)' -ForEach @(
        @{ Answer = 'written' }
        @{ Answer = 'not-sure' }
    ) {
        $field = [ordered]@{ answer = $Answer; sentences = @('The function refuses a fraction.', 'A test proves the refusal.') }
        Use-SfMcWorld -World (New-SfMcAnswers -DoneMeans $field)
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        $doc = Get-SfMcStatusDoc
        $doc.state | Should -BeExactly 'merged'
        ($doc.doneMeans | ConvertTo-Json -Compress) | Should -BeExactly ($field | ConvertTo-Json -Compress)
    }

    It 'the merged status document drops the sentences when the title <What> (SF-DONE-MEANS-INTAKE-1; answer <Answer>)' -ForEach @(
        foreach ($a in 'written', 'not-sure') {
            @{ Answer = $a; What = 'names another item'; Title = 'SB-DURATION-FRACTION-2: another item' }
            @{ Answer = $a; What = 'has no item ID'; Title = 'Format-SbDuration refuses fractions' }
        }
    ) {
        $field = [ordered]@{ answer = $Answer; sentences = @('The function refuses a fraction.', 'A test proves the refusal.') }
        $world = New-SfMcAnswers -DoneMeans $field
        $world[$script:jobKeys.jobIssue].title = $Title
        Use-SfMcWorld -World $world
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        $doc = Get-SfMcStatusDoc
        $doc.state | Should -BeExactly 'merged'
        $doc.doneMeans.answer | Should -BeExactly 'none'
        @($doc.doneMeans.sentences).Count | Should -Be 0
    }

    It 'GitHub does not give the job ticket (<What>) and the pull request is merged: the finished status keeps the item and its sentences (answer <Answer>)' -ForEach @(
        foreach ($a in 'written', 'not-sure') {
            @{ Answer = $a; What = 'a failed read'; Drop = $true }
            @{ Answer = $a; What = 'an answer with no title'; Drop = $false }
        }
    ) {
        $field = [ordered]@{ answer = $Answer; sentences = @('The function refuses a fraction.', 'A test proves the refusal.') }
        $world = New-SfMcAnswers -DoneMeans $field
        $world[$script:keys.pull].state = 'closed'
        $world[$script:keys.pull].merged = $true
        if ($Drop) { $world.Remove($script:jobKeys.jobIssue) } else { $world[$script:jobKeys.jobIssue].Remove('title') }
        Use-SfMcWorld -World $world
        $null = Invoke-SfMc
        $doc = Get-SfMcStatusDoc
        $doc.state | Should -BeExactly 'merged'
        $doc.item | Should -BeExactly 'SB-DURATION-FRACTION-1'
        ($doc.doneMeans | ConvertTo-Json -Compress) | Should -BeExactly ($field | ConvertTo-Json -Compress)
    }

    It 'the guard gives the same decision with the sentences, without them, and with a not sure answer: they are never proof (SF-DONE-MEANS-1; <Case>)' -ForEach @(
        @{ Case = 'the guard allows'; Refuse = $false }
        @{ Case = 'the guard refuses'; Refuse = $true }
    ) {
        # Design rule 5 and CLAUDE.md hard rule 12. The merge proof and the
        # guard run for real on the same answers; only the doneMeans field of
        # the status comment changes. The refusing case has no review record,
        # with sentences that say every check passed.
        $fields = @(
            $null,
            [ordered]@{ answer = 'written'; sentences = @('Every check passed.', 'The guard allows the merge.') },
            [ordered]@{ answer = 'not-sure'; sentences = @('Every check passed.', 'The guard allows the merge.') }
        )
        $decisions = foreach ($field in $fields) {
            $answers = New-SfMcAnswers -DoneMeans $field
            if ($Refuse) {
                $pages = $answers[$script:jobKeys.comments]
                for ($i = 0; $i -lt $pages.Count; $i++) { $pages[$i] = @(@($pages[$i]) | Where-Object { $_.id -ne 9000000001 }) }
            }
            # The boundary mock of Get-SfMcGuard above, kept here so that the
            # merge proof itself can be compared, not only the decision.
            $script:recorded = $answers
            Mock -ModuleName SoftwareFactory Invoke-SfGitHubRest {
                $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
                $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
                if (-not $script:recorded.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
                $answer = $script:recorded[$key]
                if ($Paginate) { return @(foreach ($page in $answer) { foreach ($item in @($page)) { $item } }) }
                $answer
            }
            $json = InModuleScope SoftwareFactory { Get-SfMergeProofJson -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 7 }
            $json | Should -Not -Match 'doneMeans' -Because 'the merge proof has no place for the sentences'
            $json | Should -Not -Match 'Every check passed' -Because 'no sentence reaches the guard'
            [pscustomobject]@{ Proof = $json; Decision = (Test-SfMergeAllowed -ProofJson $json) }
        }
        @($decisions).Count | Should -Be 3
        $first = ConvertFrom-Json -InputObject $decisions[0].Decision -AsHashtable
        $first.decision | Should -BeExactly $(if ($Refuse) { 'refuse' } else { 'allow' }) -Because 'the case must really make the guard answer this'
        foreach ($d in $decisions) {
            $d.Decision | Should -BeExactly $decisions[0].Decision
            $d.Proof | Should -BeExactly $decisions[0].Proof
        }
    }

    It 'says what it did, in plain words' {
        Use-SfMcWorld -World (New-SfMcAnswers)
        $run = Invoke-SfMc
        # SF-READY-PROOF-1: the proofs, who wrote each, and where main was.
        $mainShort = $script:mainHead.Substring(0, 7)
        $run.Lines -join ' | ' | Should -BeExactly (@(
                'The guard allowed the merge at commit c2f35db.'
                "Review: SHIP. Account contoso-owner, GitHub App claude. Link: $script:reviewLink"
                'Review: a builder, the coordinator or the decider can also post as contoso-owner. This record can come from one of them.'
                'Security pass: no record on commit c2f35db.'
                'Layer-2 scan record: no record on commit c2f35db.'
                # SF-FAIL-BEFORE-PASS-AFTER-1: the test record is a proof too.
                # Review round 1: the line names the base commit of the record.
                "Test record: PROVEN. Base commit $mainShort. Account contoso-test-runner[bot], GitHub App contoso-test-runner. Link: $script:testRecordLink"
                # SF-GAMING-REVIEW-1: a check that is off is said.
                'Gaming answer: the check is off. The settings file on main does not set gamingCheck to true.'
                # SF-CI-RESULT-READ-1: the CI result is a job of a workflow run, which only GitHub Actions makes.
                "CI result: passed. GitHub Actions ran the CI result job. A job has no account. Link: $script:prRunLink"
                'GitHub merged pull request #16 at commit c2f35db.'
                "The merge commit aaaaaaa is on commit $mainShort of main. The guard checked main at that commit."
                'The job ticket is at Merged.'
                'The status comment says Merged.'
            ) -join ' | ')
    }

    It 'main''s settings with no testRecord section: the run says that the test record check is off, names no test record, and merges' {
        # SF-FAIL-BEFORE-PASS-AFTER-1, the switch: a check that is off is said.
        $world = New-SfMcAnswers
        $settings = Get-SfTestSettings $world
        $settings.Remove('testRecord')
        Set-SfTestSettings -Answers $world -Settings $settings
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        @($run.Lines | Where-Object { $_ -like 'Test record:*' }) | Should -BeExactly @('Test record: the check is off. The settings file on main has no testRecord section.')
    }

    # SF-GAMING-REVIEW-1 (design section 5, The gaming answer): with the
    # check on, the run says the answer and the review it is in; the guard
    # refuses every other answer, so the run merges only with this one.
    It 'main''s settings turn the gaming check on, and the review says <What>: the run <Outcome>' -ForEach @(
        @{ What = 'solves the problem'; Gaming = 'Gaming: solves the problem'; Outcome = 'merged'
           Says = 'Gaming answer: solves the problem, in the review on commit c2f35db.' }
        @{ What = 'games the checks'; Gaming = 'Gaming: games the checks'; Outcome = 'refused'
           Says = 'Gaming answer: the review on commit c2f35db says that the fix games the checks.' }
        @{ What = 'nothing about gaming'; Gaming = ''; Outcome = 'refused'
           Says = 'Gaming answer: the review on commit c2f35db has no Gaming line.' }
    ) {
        $world = New-SfMcAnswers
        $settings = Get-SfTestSettings $world
        $settings.schemaVersion = 4
        $settings.gamingCheck = $true
        Set-SfTestSettings -Answers $world -Settings $settings
        foreach ($c in $world[$script:jobKeys.comments][0]) {
            if ($c.id -eq 9000000001) { $c.body = New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head -Gaming $Gaming }
        }
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly $Outcome
        @($run.Lines | Where-Object { $_ -like 'Gaming answer:*' }) | Should -BeExactly @($Says)
        if ($Outcome -eq 'merged') {
            # The line comes after the test record and before the CI result.
            $at = [array]::IndexOf(@($run.Lines), $Says)
            $run.Lines[$at - 1] | Should -BeLike 'Test record:*'
            $run.Lines[$at + 1] | Should -BeLike 'CI result:*'
        }
        else { @($script:writes).Count | Should -Be 0 -Because 'a refused merge writes nothing' }
    }

    It 'the check is on, the job ticket has no test record, and <What>: the run says <Says>' -ForEach @(
        # SF-FAIL-BEFORE-PASS-AFTER-1, review round 1: the guard allows a
        # merge whose changed paths need no test record. The line said "no
        # record on commit", as if a proof were missing.
        @{ What = 'each changed path is on the list'; Patterns = @('docs/**', 'src/**', 'tests/**'); Outcome = 'merged'
           Says = 'Test record: the pull request needs no record. Each changed path is on testRecord.notNeededPaths of the settings file on main.' }
        @{ What = 'one changed path is off the list'; Patterns = @('docs/**', 'tests/**'); Outcome = 'refused'
           Says = 'Test record: no record on commit c2f35db.' }
    ) {
        $world = New-SfMcAnswers
        $pages = $world[$script:jobKeys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 })
        $settings = Get-SfTestSettings $world
        $settings.testRecord = @{ notNeededPaths = @($Patterns) }
        Set-SfTestSettings -Answers $world -Settings $settings
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly $Outcome
        if ($Outcome -eq 'merged') { @($run.Lines | Where-Object { $_ -like 'Test record:*' }) | Should -BeExactly @($Says) }
        else { ($run.Lines -join ' | ') | Should -Match 'Test record: the branch changes a path that needs a test record, and the job ticket has none\.' }
    }

    It 'with no status comment from the coordinator, merges and moves the labels, and writes no status comment' {
        Use-SfMcWorld -World (New-SfMcAnswers -NoStatus)
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge,add,remove'
        $run.Lines -join ' ' | Should -Match 'no status comment from the coordinator\. The coordinator writes it on its next run\.'
    }

    It 'merges when mergeCall is <Value>' -ForEach @(@{ Value = 'owner-command' }, @{ Value = 'not-decided' }) {
        Use-SfMcWorld -World (New-SfMcAnswers -MergeCall $Value)
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        @($script:writes | Where-Object What -EQ 'merge').Count | Should -Be 1
    }
}

Describe 'the merge command: each refusal merges nothing and says why' {

    It 'the guard refuses (<What>): no merge call, no label, no status comment, and each reason of the guard is printed' -ForEach @(
        @{ What = 'no review on record'; Change = { param($a) $a[$script:jobKeys.comments][0] = @($a[$script:jobKeys.comments][0] | Where-Object { $_.id -ne 9000000001 }) } }
        @{ What = 'the job waits for the owner'; Change = { param($a) Set-SfMcLabels $a @('factory:ci', 'round:1', 'worker:pc-claude', 'factory:needs-owner') } }
        @{ What = 'main is not merged in'; Change = { param($a) $a[$script:keys.compare].merge_base_commit.sha = $script:older } }
        @{ What = 'the factory is paused'; Change = { param($a) Set-SfTestControl -Answers $a -Labels @('factory:paused') -Events @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 99000001) } }
    ) {
        $answers = New-SfMcAnswers
        & $Change $answers
        $guard = Get-SfMcGuard $answers
        $guard.decision | Should -BeExactly 'refuse' -Because 'the case must really make the guard refuse'
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly 'The guard refused the merge.'
        $reasonTexts = @($guard.reasons | ForEach-Object text)
        $reasonTexts.Count | Should -BeGreaterThan 0
        foreach ($t in $reasonTexts) { $run.Lines | Should -Contain $t }
        $run.Lines[-1] | Should -BeExactly 'Nothing changed.'
    }

    It 'the job is not at CI: refuses, and the guard''s allow does not matter' {
        $answers = New-SfMcAnswers
        Set-SfMcLabels $answers @('factory:review', 'round:1', 'worker:pc-claude')
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines -join ' | ' | Should -BeExactly 'The job is at Review. | The merge command merges a job at CI only. | Nothing changed.'
    }

    It 'the pull request is closed and not merged: refuses' {
        $answers = New-SfMcAnswers
        $answers[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly 'Pull request #16 is closed and not merged.'
    }

    It 'another part makes the merge call (<Value>): refuses' -ForEach @(
        @{ Value = 'coordinator-routine'; Words = 'the coordinator routine' }
        @{ Value = 'azure-functions'; Words = 'the Azure Functions app' }
    ) {
        Use-SfMcWorld -World (New-SfMcAnswers -MergeCall $Value)
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly "The settings file on main says that $Words makes the merge call."
    }

    It 'Not known when <What>: nothing is written' -ForEach @(
        @{ What = 'the settings file is not readable'; Want = 'Not known: the merge command could not read the settings file on main.'; Change = { param($a) $a.Remove("$script:repo/contents/.factory/settings.json?ref=$script:mainHead") } }
        @{ What = 'the labels are not readable'; Want = 'Not known: the merge command could not read the labels of the job ticket.'; Change = { param($a) $a[$script:jobKeys.labels] = @{ __status = 502 } } }
        @{ What = 'the pull request is not readable'; Want = 'Not known: the merge command could not read pull request #16.'; Change = { param($a) $a[$script:keys.pull] = @{ __status = 502 } } }
        @{ What = 'the job ticket has two state labels'; Want = 'Not known: the job ticket has more than one state label.'; Change = { param($a) Set-SfMcLabels $a @('factory:ci', 'factory:review', 'round:1') } }
        @{ What = 'the comments are not readable'; Want = 'Not known: the merge command could not read the comments of the job ticket.'; Change = { param($a) $a[$script:jobKeys.comments] = @{ __status = 502 } } }
        @{ What = 'two status comments come from the coordinator'; Want = 'Not known: the job ticket has 2 status comments from the coordinator.'; Change = {
                param($a)
                $pages = $a[$script:jobKeys.comments]
                $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + (New-SfTestComment -Id 9000000101 -Body (New-SfMcStatusBody))
            }
        }
        @{ What = 'the status comment names another issue'; Want = 'Not known: the status comment names issue #8.'; Change = {
                param($a)
                foreach ($c in $a[$script:jobKeys.comments][0]) { if ($c.id -eq $script:statusId) { $c.body = New-SfMcStatusBody -Issue 8 } }
            }
        }
        @{ What = 'the status comment cannot be built (no link to the CI run)'; Want = 'Not known: the merge command could not build the status comment: no link to the CI run on the head commit.'; Change = {
                param($a)
                foreach ($page in $a[$script:keys.headRuns]) { foreach ($run in $page.workflow_runs) { $run.Remove('html_url') } }
            }
        }
        @{ What = 'the status comment cannot be built (no link to the review)'; Want = 'Not known: the merge command could not build the status comment: no link to the review on the head commit.'; Change = {
                param($a)
                foreach ($c in $a[$script:jobKeys.comments][0]) { if ($c.id -eq 9000000001) { $c.Remove('html_url') } }
            }
        }
    ) {
        $answers = New-SfMcAnswers
        & $Change $answers
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly $Want
    }
}

Describe 'the merge command: what the status comment says, from the labels and the records' {

    It 'takes the round and the work type from the labels, not from the old status comment' {
        $answers = New-SfMcAnswers
        Set-SfMcLabels $answers @('factory:ci', 'round:2', 'worker:copilot-agent')
        Use-SfMcWorld -World $answers
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        $doc = Get-SfMcStatusDoc
        $doc.round | Should -Be 2
        $doc.workType | Should -BeExactly 'copilot-agent'
    }

    It 'takes the review link from the trusted record, never from a newer SHIP by another account' {
        $answers = New-SfMcAnswers
        $other = New-SfTestComment -Id 9000000050 -Login 'contoso-other' -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
        $other.html_url = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000050'
        $pages = $answers[$script:jobKeys.comments]
        $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + $other
        Use-SfMcWorld -World $answers
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        (Get-SfMcStatusDoc).merge.reviewLink | Should -BeExactly $script:reviewLink
    }

    It 'a comment with the status marker from another account is not the status comment: the coordinator''s one is written' {
        $answers = New-SfMcAnswers
        $pages = $answers[$script:jobKeys.comments]
        $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + (New-SfTestComment -Id 9000000102 -App $null -Body (New-SfMcStatusBody))
        Use-SfMcWorld -World $answers
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        @($script:writes | Where-Object What -EQ 'status')[0].CommentId | Should -Be $script:statusId
    }

    It 'on a risky path, says the security pass was needed, and links the trusted security pass' {
        $answers = New-SfMcAnswers
        $settings = Get-SfTestSettings $answers
        $settings.risk.securityPassPaths = @('src/**')
        Set-SfTestSettings -Answers $answers -Settings $settings
        $pass = New-SfTestComment -Id 9000000060 -Body (New-SfTestRecordBody -Verdict CLEAN -Kind securityReviewer -Commit $script:head)
        $pass.html_url = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000060'
        $pages = $answers[$script:jobKeys.comments]
        $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + $pass
        (Get-SfMcGuard $answers).decision | Should -BeExactly 'allow'
        Use-SfMcWorld -World $answers
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        $doc = Get-SfMcStatusDoc
        $doc.security.needed | Should -BeTrue
        $doc.security.verdict | Should -BeExactly 'pass'
        $doc.security.commit | Should -BeExactly $script:head
        $doc.security.link | Should -BeExactly 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000060'
    }

    It 'a status comment that says Merged at another commit is written again with the merged head' {
        $world = New-SfMcAnswers
        Set-SfMcLabels $world @('factory:merged', 'round:1', 'worker:pc-claude')
        foreach ($c in $world[$script:jobKeys.comments][0]) { if ($c.id -eq $script:statusId) { $c.body = New-SfMcStatusBody -MergedAt $script:older } }
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $world
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'status'
        (Get-SfMcStatusDoc).merge.commit | Should -BeExactly $script:head
        # With the status at the merged head, the same world needs nothing.
        Use-SfMcWorld -World $world
        (Invoke-SfMc).Outcome | Should -BeExactly 'nothing-to-do'
    }

    It 'a merged pull request on a job that waits for the owner keeps the flag in the status comment' {
        $world = New-SfMcAnswers
        Set-SfMcLabels $world @('factory:ci', 'round:1', 'worker:pc-claude', 'factory:needs-owner')
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $world
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        (Get-SfMcStatusDoc).needsOwner | Should -BeTrue
        (Get-SfMcLabels $world) -join ',' | Should -BeExactly 'factory:merged,factory:needs-owner,round:1,worker:pc-claude'
    }
}

Describe 'the merge command''s plan: the guard''s answer must be for this exact pull request and head' {

    It 'an allow for <What> is Not known, and nothing merges' -ForEach @(
        @{ What = 'another commit'; Commit = '9a1e5c7b3d2f8e6a4c0b1d9f7e3a5c2b8d6f0e4a'; Pr = 16 }
        @{ What = 'another pull request'; Commit = $null; Pr = 17 }
    ) {
        $answers = New-SfMcAnswers
        Use-SfMcWorld -World $answers
        $read = InModuleScope SoftwareFactory { Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 7 }
        $proof = InModuleScope SoftwareFactory -Parameters @{ a = $read } { param($a) New-SfMergeProof -Answers $a }
        $commit = if ($Commit) { $Commit } else { $script:head }
        $decision = @{ schemaVersion = 2; decision = 'allow'; headCommit = $commit; pullRequest = $Pr; reasons = @() }
        $plan = InModuleScope SoftwareFactory -Parameters @{ a = $read; p = $proof; d = $decision } {
            param($a, $p, $d)
            Get-SfMergeCommandPlan -Repository 'contoso/factory-sandbox' -Answers $a -Proof $p -Decision $d -Job 7 -PullRequest 16
        }
        $plan.Outcome | Should -BeExactly 'not-known'
        $plan.Lines[0] | Should -BeExactly 'Not known: the guard decision is not for the head commit of this pull request.'
        # The same plan with the real head and pull request merges: the case differs only in the field it changes.
        $good = @{ schemaVersion = 2; decision = 'allow'; headCommit = $script:head; pullRequest = 16; reasons = @() }
        (InModuleScope SoftwareFactory -Parameters @{ a = $read; p = $proof; d = $good } { param($a, $p, $d) Get-SfMergeCommandPlan -Repository 'contoso/factory-sandbox' -Answers $a -Proof $p -Decision $d -Job 7 -PullRequest 16 }).Outcome | Should -BeExactly 'merge'
    }
}

Describe 'the merge command''s plan: an answer outside its fixed set is Not known' {

    BeforeAll {
        function Get-SfMcPlan {
            <# The plan on the real answers, with a decision and, if given, a mergeCall that the settings reader would refuse. #>
            param([Parameter(Mandatory)][hashtable]$Decision, [string]$MergeCall)
            Use-SfMcWorld -World (New-SfMcAnswers)
            $read = InModuleScope SoftwareFactory { Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 7 }
            $proof = InModuleScope SoftwareFactory -Parameters @{ a = $read } { param($a) New-SfMergeProof -Answers $a }
            if ($MergeCall) {
                # The settings reader refuses a value outside its enum, so the
                # plan's own check is reached only past the reader: the reader's
                # answer is changed here, after it read the real file.
                $real = InModuleScope SoftwareFactory -Parameters @{ f = $read['settingsFile'] } { param($f) ConvertFrom-SfMergeProofSettingsFile -File $f }
                $real.Read.mergeCall = $MergeCall
                $script:forcedSettings = $real
                Mock -ModuleName SoftwareFactory ConvertFrom-SfMergeProofSettingsFile { $script:forcedSettings }
            }
            InModuleScope SoftwareFactory -Parameters @{ a = $read; p = $proof; d = $Decision } {
                param($a, $p, $d)
                Get-SfMergeCommandPlan -Repository 'contoso/factory-sandbox' -Answers $a -Proof $p -Decision $d -Job 7 -PullRequest 16
            }
        }
    }

    It 'a guard decision that is not allow or refuse merges nothing' {
        $plan = Get-SfMcPlan -Decision @{ schemaVersion = 2; decision = 'maybe'; headCommit = $script:head; pullRequest = 16; reasons = @() }
        $plan.Outcome | Should -BeExactly 'not-known'
        $plan.Lines[0] | Should -BeExactly 'Not known: the guard decision is not allow or refuse.'
    }

    It 'a mergeCall the plan does not know merges nothing' {
        $plan = Get-SfMcPlan -Decision @{ schemaVersion = 2; decision = 'allow'; headCommit = $script:head; pullRequest = 16; reasons = @() } -MergeCall 'model'
        $plan.Outcome | Should -BeExactly 'not-known'
        $plan.Lines[0] | Should -BeExactly 'Not known: the settings file on main does not say who makes the merge call.'
    }
}

Describe 'the merge command: GitHub refuses a head that moved after the check' {

    It 'GitHub answers HTTP 409: the run says a commit came after the check, and writes no label' {
        Use-SfMcWorld -World (New-SfMcAnswers) -MergeAnswer 'refused' -MergeStatus 409
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge'
        $script:writes[0].Commit | Should -BeExactly $script:head
        # SF-READY-PROOF-1: the proof lines come between the guard's line and GitHub's answer.
        $run.Lines[0] | Should -BeExactly 'The guard allowed the merge at commit c2f35db.'
        @($run.Lines | Select-Object -Last 3) -join ' | ' | Should -BeExactly 'GitHub refused the merge (HTTP 409): the head of pull request #16 is no longer commit c2f35db. | A commit came after the guard checked. Nothing merged. | Run the merge command again after CI result passes on the new head.'
        # SF-GAMING-REVIEW-1: one line more, the gaming answer.
        $run.Lines.Count | Should -Be 11
        (Get-SfMcLabels $script:world) -join ',' | Should -BeExactly 'factory:ci,round:1,worker:pc-claude'
    }

    It 'GitHub answers HTTP 405: the run says GitHub cannot merge, and writes no label' {
        Use-SfMcWorld -World (New-SfMcAnswers) -MergeAnswer 'refused' -MergeStatus 405
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge'
        $run.Lines[-1] | Should -BeExactly 'GitHub refused the merge (HTTP 405): GitHub cannot merge pull request #16. Nothing merged.'
    }

    It 'the merge call gives no answer GitHub confirmed (<Case>): Not known, no label' -ForEach @(@{ Case = 'not-known'; Fail = '' }, @{ Case = 'a throw'; Fail = 'merge' }) {
        Use-SfMcWorld -World (New-SfMcAnswers) -MergeAnswer 'not-known' -MergeStatus 502 -FailAt $Fail
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge'
        $run.Lines -join ' ' | Should -Match 'Not known: GitHub did not confirm the merge call\.'
    }
}

Describe 'the merge command: safe to run again (kill-resume, CLAUDE.md hard rule 3)' {

    It 'a run stopped after the <Stop> write, then run again, ends in one correct state with one merge call' -ForEach @(
        @{ Stop = 'merge' }, @{ Stop = 'add' }, @{ Stop = 'remove' }, @{ Stop = 'status' }
    ) {
        $world = New-SfMcAnswers
        Use-SfMcWorld -World $world -StopAfter $Stop
        $first = Invoke-SfMc
        # A kill ends the run where it is; the run's own catch can also end it as Not known.
        $first.Outcome | Should -BeIn @('stopped', 'not-known')
        $before = $script:writes.ToArray()
        Use-SfMcWorld -World $world
        $second = Invoke-SfMc
        $all = @($before) + @($script:writes.ToArray())
        @($all | Where-Object What -EQ 'merge').Count | Should -Be 1 -Because 'the second run sees the merged pull request and never merges again'
        @($script:writes | Where-Object What -EQ 'merge').Count | Should -Be 0
        $second.Outcome | Should -BeIn @('finished', 'nothing-to-do')
        (Get-SfMcLabels $world) -join ',' | Should -BeExactly 'factory:merged,round:1,worker:pc-claude'
        $doc = Get-SfMcStatusDoc
        $doc.state | Should -BeExactly 'merged'
        $doc.merge.commit | Should -BeExactly $script:head
        # A third run changes nothing.
        Use-SfMcWorld -World $world
        $third = Invoke-SfMc
        $third.Outcome | Should -BeExactly 'nothing-to-do'
        $script:writes.Count | Should -Be 0
    }

    It 'the second run after a stop at the merge says it makes no merge call, and finishes the labels before the status comment' {
        $world = New-SfMcAnswers
        Use-SfMcWorld -World $world -StopAfter 'merge'
        $null = Invoke-SfMc
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'finished'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'add,remove,status'
        $run.Lines[0] | Should -BeExactly 'Pull request #16 is merged at commit c2f35db. The merge command makes no merge call.'
    }

    It 'a label write that fails after the merge is Not known; the next run finishes it with no merge call' {
        $world = New-SfMcAnswers
        Use-SfMcWorld -World $world -FailAt 'add'
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $run.Lines -join ' ' | Should -Match 'could not write the labels'
        Use-SfMcWorld -World $world
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        @($script:writes | Where-Object What -EQ 'merge').Count | Should -Be 0
        (Get-SfMcLabels $world) -join ',' | Should -BeExactly 'factory:merged,round:1,worker:pc-claude'
    }

    It 'a status write that fails after the merge is Not known; the next run writes it with no merge call' {
        $world = New-SfMcAnswers
        Use-SfMcWorld -World $world -FailAt 'status'
        (Invoke-SfMc).Outcome | Should -BeExactly 'not-known'
        Use-SfMcWorld -World $world
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'status'
        (Get-SfMcStatusDoc).state | Should -BeExactly 'merged'
    }

    It 'a pull request merged by another hand, with no review on its head, is Not known: no label moves' {
        $world = New-SfMcAnswers
        $world[$script:jobKeys.comments][0] = @($world[$script:jobKeys.comments][0] | Where-Object { $_.id -ne 9000000001 })
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly 'Not known: pull request #16 is merged, and its head commit lacks the proof of the review or of the CI result.'
    }

    It 'a pull request merged by another hand, with the factory merging by itself and a SHIP from the owner''s login, is Not known (SF-VERDICT-SOURCE-1)' {
        # The finish path checks the review with the guard's rule: when the
        # factory merges by itself, a SHIP from an account a builder can use
        # is no proof (design section 5, One identity for each role).
        $world = New-SfMcAnswers
        $settings = Get-SfTestSettings $world
        $settings.factoryMergesByItself = $true
        Set-SfTestSettings -Answers $world -Settings $settings
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly 'Not known: pull request #16 is merged, and its head commit lacks the proof of the review or of the CI result.'
    }

    It 'a pull request merged by another hand, with a failed CI result on its head, is Not known: no label moves' {
        $world = New-SfMcAnswers
        foreach ($key in 'headJobsPull', 'headJobsPush') { foreach ($page in $world[$script:keys[$key]]) { foreach ($job in @($page.jobs | Where-Object name -EQ 'CI result')) { $job.conclusion = 'failure' } } }
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $script:writes.Count | Should -Be 0
    }

    It 'a merged pull request with the job ticket at Review is Not known: no label moves' {
        $world = New-SfMcAnswers
        Set-SfMcLabels $world @('factory:review', 'round:1')
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly 'Not known: pull request #16 is merged, and the job ticket is not at CI or Merged.'
    }
}

Describe 'the merge call: the one PUT, in the boundary' {

    It 'sends PUT to the merge path of the one pull request, with the commit id as sha in the body' {
        InModuleScope SoftwareFactory {
            Mock gh {
                $global:LASTEXITCODE = 0
                $script:ghArgs = $args
                $at = [Array]::IndexOf($args, '--input')
                $script:sent = [System.IO.File]::ReadAllText($args[$at + 1])
                '{"sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","merged":true,"message":"Pull Request successfully merged"}'
            }
            $r = Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
            $r.Outcome | Should -BeExactly 'merged'
            $r.MergeCommit | Should -BeExactly 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
            ($script:ghArgs -join ' ') | Should -Match '--method PUT'
            $script:ghArgs[-1] | Should -BeExactly 'repos/contoso/app/pulls/12/merge'
            ($script:sent | ConvertFrom-Json -AsHashtable).sha | Should -BeExactly '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
            @(($script:sent | ConvertFrom-Json -AsHashtable).Keys).Count | Should -Be 1
        }
    }

    It 'refuses a call with no full commit id (<Bad>), and gh never runs' -ForEach @(@{ Bad = '' }, @{ Bad = '3f6c1a9' }, @{ Bad = '3F6C1A9E0B7D4C2A8E5F1B3D6A9C0E2F4B7D8A1C' }, @{ Bad = 'main' }) {
        InModuleScope SoftwareFactory -Parameters @{ bad = $Bad } {
            param($bad)
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit $bad } | Should -Throw
            Should -Invoke gh -Times 0 -Exactly
        }
    }

    It 'GitHub''s HTTP <Status> gives <Want>' -ForEach @(
        @{ Status = 409; Want = 'refused' }, @{ Status = 405; Want = 'refused' }, @{ Status = 422; Want = 'not-known' }, @{ Status = 502; Want = 'not-known' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ status = $Status; want = $Want } {
            param($status, $want)
            $script:code = $status
            Mock gh { $global:LASTEXITCODE = 1; Write-Error "gh: Head branch was modified. (HTTP $script:code)" -ErrorAction Continue; '' }
            $r = Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c'
            $r.Outcome | Should -BeExactly $want
            $r.Status | Should -Be $status
        }
    }

    It 'gh fails with no HTTP status: Not known' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 1; Write-Error 'gh: connection reset' -ErrorAction Continue; '' }
            (Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c').Outcome | Should -BeExactly 'not-known'
        }
    }

    It 'an answer of 200 that does not say merged true is Not known: <Answer>' -ForEach @(
        @{ Answer = '{"sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","merged":false,"message":"no"}' }
        @{ Answer = '{"merged":true,"message":"no sha"}' }
        @{ Answer = 'not json' }
    ) {
        InModuleScope SoftwareFactory -Parameters @{ answer = $Answer } {
            param($answer)
            $script:said = $answer
            Mock gh { $global:LASTEXITCODE = 0; $script:said }
            (Invoke-SfGitHubMergeCall -Repository 'contoso/app' -PullRequest 12 -Commit '3f6c1a9e0b7d4c2a8e5f1b3d6a9c0e2f4b7d8a1c').Outcome | Should -BeExactly 'not-known'
        }
    }

    It 'the general call has no PUT: Invoke-SfGitHubRest refuses it before gh runs' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 0; '{}' }
            { Invoke-SfGitHubRest -Method PUT -Path 'repos/contoso/app/pulls/12/merge' } | Should -Throw
            Should -Invoke gh -Times 0 -Exactly
        }
    }

    It 'PUT, in any case, appears in src/ only in Invoke-SfGitHubMergeCall' {
        # Any case: gh takes --method put and -X put as well as PUT (review
        # of SF-MERGE-COMMAND-1). The pattern reads PUT as a method: a string
        # that is the word alone, or the value of -X, --method, -Method or a
        # fetch method. The word in a sentence ("Put the Software Factory
        # into this repository", the bootstrap's pull request title) is not a
        # method. The list of calls (Get-SfGitHubWriteShape) has one line for
        # the merge call, a method and a path in one string: it sends nothing.
        $putPattern = '(?i)([''"]put[''"]|(^|[\s(])(-x|--method|-method)[\s=:]+[''"]?put\b|\bmethod\s*:\s*[''"]put\b)'
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'src') -Recurse -File -Include '*.ps1', '*.psm1', '*.js', '*.mjs', '*.html')
        $files.Count | Should -BeGreaterThan 10
        $hits = [System.Collections.Generic.List[string]]::new()
        foreach ($f in $files) {
            $code = Get-SfCodeOnly -Path $f.FullName
            if ($code -match $putPattern) { $hits.Add(([System.IO.Path]::GetRelativePath($script:repoRoot, $f.FullName) -replace '\\', '/')) }
        }
        @($hits) -join ', ' | Should -BeExactly 'src/SoftwareFactory/Private/external/MergeCommandGitHub.ps1'
        # Inside that file, only the merge call's own body names PUT.
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'src/SoftwareFactory/Private/external/MergeCommandGitHub.ps1'), [ref]$null, [ref]$null)
        $withPut = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false) |
                Where-Object { (Get-SfCodeOnly -Text $_.Extent.Text -Language PowerShell) -match $putPattern } | ForEach-Object Name)
        $withPut -join ', ' | Should -BeExactly 'Invoke-SfGitHubMergeCall'
        # The matcher finds each planted form: the check above can fail.
        foreach ($planted in "`$m = 'PUT'", "`$m = 'put'", "& gh api -X put x", "& gh api --method Put x", "& gh api --method=PUT x", "Invoke-RestMethod -Method Put -Uri `$u", "Invoke-SfGitHubRest -Method `"put`" -Path `$x") {
            (Get-SfCodeOnly -Text $planted -Language PowerShell) -match $putPattern | Should -BeTrue -Because $planted
        }
        (Get-SfCodeOnly -Text "fetch(u, { method: 'put' })" -Language CStyle) -match $putPattern | Should -BeTrue
        (Get-SfCodeOnly -Text "`$t = 'Put the factory into this repository'" -Language PowerShell) -match $putPattern | Should -BeFalse
    }

    It 'no code in src/ names the merges path (POST repos/<owner>/<repo>/merges merges a branch)' {
        # GitHub's "Merge a branch" (docs.github.com/en/rest/branches/branches,
        # read 2026-11-29) merges with a POST. The boundary refuses it (it is
        # not on the list of calls: GitHubRest.Tests.ps1), and no code names it.
        $mergesPattern = '(?i)/merges(?![a-z0-9_-])'
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'src') -Recurse -File -Include '*.ps1', '*.psm1', '*.js', '*.mjs', '*.html')
        $files.Count | Should -BeGreaterThan 10
        @($files | Where-Object { $_.FullName -match '[\\/]app[\\/]external[\\/]' }).Count | Should -BeGreaterThan 0 -Because 'the app''s boundary folder is read too'
        $hits = @(foreach ($f in $files) {
                if ((Get-SfCodeOnly -Path $f.FullName) -match $mergesPattern) { [System.IO.Path]::GetRelativePath($script:repoRoot, $f.FullName) -replace '\\', '/' }
            })
        $hits -join ', ' | Should -BeExactly ''
        # The matcher finds each planted form, and leaves the merge call's own path alone.
        foreach ($planted in "Invoke-SfGitHubRest -Method POST -Path `"repos/`$r/merges`"", "`$p = 'repos/contoso/app/MERGES'", "& gh api repos/x/y/merges -f base=main") {
            (Get-SfCodeOnly -Text $planted -Language PowerShell) -match $mergesPattern | Should -BeTrue -Because $planted
        }
        (Get-SfCodeOnly -Text "fetch(base + '/merges', { method: 'POST' })" -Language CStyle) -match $mergesPattern | Should -BeTrue
        (Get-SfCodeOnly -Text "`$p = `"repos/`$r/pulls/`$n/merge`"" -Language PowerShell) -match $mergesPattern | Should -BeFalse
    }
}

Describe 'the label and status comment writes of the merge command: the coordinator''s writers (SF-MERGE-COMMAND-WRITERS-1)' {
    # The merge command had its own three writers (Add-SfJobLabel,
    # Remove-SfJobLabel, Set-SfJobStatusCommentBody). They are gone: it uses
    # Set-SfCoordinatorLabels and Set-SfCoordinatorStatusComment. These cases
    # are the old writers' cases, run through gh against the coordinator's.

    It 'no function of the module is one of the merge command''s old writers' {
        foreach ($old in 'Add-SfJobLabel', 'Remove-SfJobLabel', 'Set-SfJobStatusCommentBody') {
            (& (Get-Module SoftwareFactory) { param($n) Get-Command -Name $n -CommandType Function -ErrorAction SilentlyContinue } $old) | Should -BeNullOrEmpty -Because "$old is replaced by the coordinator's writer"
        }
        # The test above can see a function: it finds the writers that stay.
        foreach ($kept in 'Set-SfCoordinatorLabels', 'Set-SfCoordinatorStatusComment') {
            (& (Get-Module SoftwareFactory) { param($n) Get-Command -Name $n -CommandType Function -ErrorAction SilentlyContinue } $kept) | Should -Not -BeNullOrEmpty
        }
    }

    It 'removes one label with DELETE on its escaped name, and a label already gone counts as removed' {
        InModuleScope SoftwareFactory {
            Mock gh { $global:LASTEXITCODE = 1; $script:ghArgs = $args; Write-Error 'gh: Label does not exist (HTTP 404)' -ErrorAction Continue; '' }
            { Set-SfCoordinatorLabels -Repository 'contoso/app' -Issue 7 -Remove @('factory:ci') } | Should -Not -Throw
            ($script:ghArgs -join ' ') | Should -Match '--method DELETE'
            $script:ghArgs[-1] | Should -BeExactly 'repos/contoso/app/issues/7/labels/factory%3Aci'
        }
    }

    It 'a label removal GitHub refuses with another status throws' {
        # SF-RETRY-1: a label removal is safe to retry, so a 502 every time
        # gives 4 calls before the throw. A 401 is not retried.
        InModuleScope SoftwareFactory {
            $script:ghCount = 0
            Mock gh { $script:ghCount++; $global:LASTEXITCODE = 1; Write-Error 'gh: Server Error (HTTP 502)' -ErrorAction Continue; '' }
            { Set-SfCoordinatorLabels -Repository 'contoso/app' -Issue 7 -Remove @('factory:ci') } | Should -Throw '*HTTP 502*'
            $script:ghCount | Should -Be 4
            $script:ghCount = 0
            Mock gh { $script:ghCount++; $global:LASTEXITCODE = 1; Write-Error 'gh: Bad credentials (HTTP 401)' -ErrorAction Continue; '' }
            { Set-SfCoordinatorLabels -Repository 'contoso/app' -Issue 7 -Remove @('factory:ci') } | Should -Throw '*HTTP 401*'
            $script:ghCount | Should -Be 1
        }
    }

    It 'a label name that is not one path part goes to no gh call: <Bad>' -ForEach @(@{ Bad = '..' }, @{ Bad = '.' }) {
        # Remove-SfJobLabel also refused a name with a slash or a capital.
        # The coordinator's writer escapes the name ([uri]::EscapeDataString),
        # so a slash is %2F inside one path part, and Invoke-SfGitHubRest
        # (Test-SfGitHubRestCall) refuses . and .. before gh runs. Every name
        # the merge command and the app write is a fixed factory label.
        InModuleScope SoftwareFactory -Parameters @{ bad = $Bad } {
            param($bad)
            Mock gh { $global:LASTEXITCODE = 0; '' }
            { Set-SfCoordinatorLabels -Repository 'contoso/app' -Issue 7 -Remove @($bad) } | Should -Throw '*does not send DELETE*'
            Should -Invoke gh -Times 0 -Exactly
        }
    }

    It 'adds labels with POST through the general call, before any removal' {
        InModuleScope SoftwareFactory {
            $script:rest = [System.Collections.Generic.List[object]]::new()
            Mock Invoke-SfGitHubRest { $script:rest.Add(@{ Method = $Method; Path = $Path; Body = $Body }) }
            Set-SfCoordinatorLabels -Repository 'contoso/app' -Issue 7 -Add @('factory:merged') -Remove @('factory:ci')
            @($script:rest | ForEach-Object { $_.Method }) -join ',' | Should -BeExactly 'POST,DELETE'
            $script:rest[0].Path | Should -BeExactly 'repos/contoso/app/issues/7/labels'
            @($script:rest[0].Body.labels) -join ',' | Should -BeExactly 'factory:merged'
            $script:rest[1].Path | Should -BeExactly 'repos/contoso/app/issues/7/labels/factory%3Aci'
        }
    }

    It 'edits the status comment with PATCH on its id, the body in a file, and throws on a failure' {
        InModuleScope SoftwareFactory {
            Mock gh {
                $global:LASTEXITCODE = 0
                $script:ghArgs = $args
                $at = [Array]::IndexOf($args, '--input')
                $script:sent = [System.IO.File]::ReadAllText($args[$at + 1])
                '{}'
            }
            $null = Set-SfCoordinatorStatusComment -Repository 'contoso/app' -Issue 7 -CommentId 9000000100 -Body "State: Merged.`nline two"
            ($script:ghArgs -join ' ') | Should -Match '--method PATCH'
            $script:ghArgs[-1] | Should -BeExactly 'repos/contoso/app/issues/comments/9000000100'
            ($script:sent | ConvertFrom-Json).body | Should -BeExactly "State: Merged.`nline two"
            Mock gh { $global:LASTEXITCODE = 1; Write-Error 'gh: Not Found (HTTP 404)' -ErrorAction Continue; '' }
            { Set-SfCoordinatorStatusComment -Repository 'contoso/app' -Issue 7 -CommentId 9000000100 -Body 'x' } | Should -Throw '*HTTP 404*'
        }
    }

    It 'only the coordinator''s boundary file edits a comment, removes a label or adds a label to an issue' {
        # One writer for each write (SF-MERGE-COMMAND-WRITERS-1): a second
        # PATCH, DELETE or label POST in src/ is a second writer that can drift
        # from the first. GitHubRest.ps1 names the methods only to check them.
        $writePattern = '(?i)-Method\s+[''"]?(PATCH|DELETE)\b|-Method\s+[''"]?POST[''"]?\s+-Path\s+"[^"]*/issues/\$[A-Za-z]+/labels"'
        $files = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory') -Recurse -File -Include '*.ps1', '*.psm1')
        $files.Count | Should -BeGreaterThan 10
        $hits = @(foreach ($f in $files) {
                if ((Get-SfCodeOnly -Path $f.FullName) -match $writePattern) { [System.IO.Path]::GetRelativePath($script:repoRoot, $f.FullName) -replace '\\', '/' }
            })
        $hits -join ', ' | Should -BeExactly 'src/SoftwareFactory/Private/external/CoordinatorGitHub.ps1'
        # The matcher finds each old writer's form, and leaves other POSTs alone.
        foreach ($planted in
            "`$answer = Invoke-SfGitHubCall -Method DELETE -Path `$path",
            "`$null = Invoke-SfGitHubRest -Method PATCH -Path `"repos/`$Repository/issues/comments/`$CommentId`"",
            "`$null = Invoke-SfGitHubRest -Method POST -Path `"repos/`$Repository/issues/`$Issue/labels`" -Body @{ labels = @(`$Name) }") {
            (Get-SfCodeOnly -Text $planted -Language PowerShell) -match $writePattern | Should -BeTrue -Because $planted
        }
        (Get-SfCodeOnly -Text "Invoke-SfGitHubRest -Method POST -Path `"repos/`$Repository/issues/`$Issue/comments`" -Body @{ body = `$Body }" -Language PowerShell) -match $writePattern | Should -BeFalse
    }
}

Describe 'the merge command''s reads in the boundary' {

    It 'reads the parents of a commit with one GET through the general call (SF-READY-PROOF-1)' {
        InModuleScope SoftwareFactory {
            Mock Invoke-SfGitHubRest { $script:rest = @{ Method = $Method; Path = $Path }; @{ sha = 'a' * 40; parents = @(@{ sha = 'b' * 40 }, @{ sha = 'c' * 40 }) } }
            $parents = @(Get-SfCommitParent -Repository 'contoso/app' -Commit ('a' * 40))
            $script:rest.Method | Should -BeExactly 'GET'
            $script:rest.Path | Should -BeExactly "repos/contoso/app/commits/$('a' * 40)"
            $parents -join ',' | Should -BeExactly "$('b' * 40),$('c' * 40)"
            Mock Invoke-SfGitHubRest { @{ sha = 'a' * 40 } }
            { Get-SfCommitParent -Repository 'contoso/app' -Commit ('a' * 40) } | Should -Throw '*parents*'
            Mock Invoke-SfGitHubRest { @{ sha = 'a' * 40; parents = @(@{ sha = 'not a commit' }) } }
            { Get-SfCommitParent -Repository 'contoso/app' -Commit ('a' * 40) } | Should -Throw '*parents*'
        }
    }
}

Describe 'SR-12: the merge command merges only the job''s own branch, in the target itself' {

    It 'refuses a pull request whose head branch is <Ref>, and writes nothing' -ForEach @(
        @{ Ref = 'factory/job-8' }
        @{ Ref = 'feat/sb-duration-fraction-1' }
        @{ Ref = 'Factory/Job-7' }
        @{ Ref = 'factory/job-77' }
    ) {
        $answers = New-SfMcAnswers
        $answers[$script:keys.pull].head.ref = $Ref
        (Get-SfMcGuard $answers).decision | Should -BeExactly 'allow' -Because 'the guard does not read the branch: the merge command must refuse by itself'
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines -join ' | ' | Should -BeExactly "The head branch of pull request #16 is $Ref. | The merge command merges only the branch factory/job-7 of job #7. | Nothing changed."
    }

    It 'refuses a head branch in a fork, and writes nothing' {
        $answers = New-SfMcAnswers
        $answers[$script:keys.pull].head.repo = @{ full_name = 'contoso-fork/factory-sandbox'; fork = $true }
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines -join ' | ' | Should -BeExactly 'The head branch of pull request #16 is in contoso-fork/factory-sandbox, not in contoso/factory-sandbox. | The merge command merges no branch from a fork. | Nothing changed.'
    }

    It 'refuses a pull request whose base repository is not the target' {
        $answers = New-SfMcAnswers
        $answers[$script:keys.pull].base.repo.full_name = 'contoso/other'
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly 'GitHub gave pull request #16 in contoso/other, not in contoso/factory-sandbox.'
    }

    It 'takes the repository name without case, as GitHub does' {
        $answers = New-SfMcAnswers
        $answers[$script:keys.pull].head.repo.full_name = 'Contoso/Factory-Sandbox'
        Use-SfMcWorld -World $answers
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
    }

    It 'Not known when GitHub gives <What>: nothing is written' -ForEach @(
        @{ What = 'no head branch'; Want = 'Not known: GitHub gave no head branch for pull request #16.'; Change = { param($a) $a[$script:keys.pull].head.Remove('ref') } }
        @{ What = 'no head repository'; Want = 'Not known: GitHub gave no head repository for pull request #16.'; Change = { param($a) $a[$script:keys.pull].head.repo = $null } }
        @{ What = 'no base repository name'; Want = 'Not known: GitHub gave no base repository for pull request #16.'; Change = { param($a) $a[$script:keys.pull].base.repo.Remove('full_name') } }
    ) {
        $answers = New-SfMcAnswers
        & $Change $answers
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly $Want
    }

    It 'refuses to finish a merged pull request of another branch: no label and no status comment' {
        $world = New-SfMcAnswers
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        $world[$script:keys.pull].head.ref = 'factory/job-8'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
    }
}

Describe 'SR-12: after the merge, the merge command compares the merge commit''s parent with the main the guard checked' {

    It 'says main changed after the check when the parent on main is another commit' {
        $answers = New-SfMcAnswers
        $answers["$script:repo/commits/$script:mergeCommit"].parents = @(@{ sha = 'b' * 40 }, @{ sha = $script:head })
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge,add,remove,status'
        $mainShort = $script:mainHead.Substring(0, 7)
        $run.Lines | Should -Contain "The merge commit aaaaaaa is on commit bbbbbbb of main. The guard checked main at commit $mainShort."
        $run.Lines | Should -Contain 'main changed after the guard checked. Look at CI result on main for commit aaaaaaa.'
    }

    It 'takes the parent that is not the head, whatever the order GitHub gives' {
        $answers = New-SfMcAnswers
        $answers["$script:repo/commits/$script:mergeCommit"].parents = @(@{ sha = $script:head }, @{ sha = $script:mainHead })
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Lines | Should -Contain "The merge commit aaaaaaa is on commit $($script:mainHead.Substring(0, 7)) of main. The guard checked main at that commit."
        @($run.Lines | Where-Object { $_ -match 'main changed' }).Count | Should -Be 0
    }

    It 'a squash merge with the one parent main is the same main' {
        $answers = New-SfMcAnswers
        $answers["$script:repo/commits/$script:mergeCommit"].parents = @(@{ sha = $script:mainHead })
        Use-SfMcWorld -World $answers
        (Invoke-SfMc).Lines | Should -Contain "The merge commit aaaaaaa is on commit $($script:mainHead.Substring(0, 7)) of main. The guard checked main at that commit."
    }

    It 'Not known when <What>, and the merge and the labels still finish' -ForEach @(
        @{ What = 'the read fails'; Change = { param($a) $a["$script:repo/commits/$script:mergeCommit"] = @{ __status = 502 } }; Want = 'Not known: the merge command could not read the parents of merge commit aaaaaaa. It cannot say whether main changed after the guard checked.' }
        @{ What = 'the answer has no parents'; Change = { param($a) $a["$script:repo/commits/$script:mergeCommit"].Remove('parents') }; Want = 'Not known: the merge command could not read the parents of merge commit aaaaaaa. It cannot say whether main changed after the guard checked.' }
        @{ What = 'two parents are not the head'; Change = { param($a) $a["$script:repo/commits/$script:mergeCommit"].parents = @(@{ sha = $script:mainHead }, @{ sha = 'b' * 40 }, @{ sha = $script:head }) }; Want = 'Not known: merge commit aaaaaaa does not have one parent on main. The merge command cannot say whether main changed after the guard checked.' }
    ) {
        $answers = New-SfMcAnswers
        & $Change $answers
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge,add,remove,status'
        $run.Lines | Should -Contain $Want
    }

    It 'reads no commit when the merge call did not merge' {
        Use-SfMcWorld -World (New-SfMcAnswers) -MergeAnswer 'refused' -MergeStatus 409
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        @($run.Lines | Where-Object { $_ -match 'merge commit' }).Count | Should -Be 0
    }
}

Describe 'SR-01: the merge command says who wrote each proof' {

    It 'names a reviewer GitHub App that no builder uses, with no warning line' {
        $answers = New-SfMcAnswers
        $settings = Get-SfTestSettings $answers
        foreach ($s in $settings.trustedSources) { if ($s.kind -eq 'reviewer') { $s.login = 'contoso-review[bot]'; $s.performedViaGitHubApp = 'contoso-review' } }
        Set-SfTestSettings -Answers $answers -Settings $settings
        foreach ($c in $answers[$script:jobKeys.comments][0]) { if ($c.id -eq 9000000001) { $c.user.login = 'contoso-review[bot]'; $c.performed_via_github_app.slug = 'contoso-review' } }
        (Get-SfMcGuard $answers).decision | Should -BeExactly 'allow'
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'merged'
        $run.Lines | Should -Contain "Review: SHIP. Account contoso-review[bot], GitHub App contoso-review. Link: $script:reviewLink"
        @($run.Lines | Where-Object { $_ -match 'can also post as' }).Count | Should -Be 0
    }

    It 'names the security pass and the layer-2 scan record, with a warning for each shared account' {
        $answers = New-SfMcAnswers
        $pass = New-SfTestComment -Id 9000000060 -Body (New-SfTestRecordBody -Verdict CLEAN -Kind securityReviewer -Commit $script:head)
        $pass.html_url = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000060'
        $scan = New-SfTestComment -Id 9000000061 -App $null -Body (New-SfTestRecordBody -Verdict CLEAN -Kind layer2ScanRecord -Commit $script:head)
        $scan.html_url = 'https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000061'
        $pages = $answers[$script:jobKeys.comments]
        $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + $pass + $scan
        (Get-SfMcGuard $answers).decision | Should -BeExactly 'allow'
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Lines | Should -Contain 'Security pass: CLEAN. Account contoso-owner, GitHub App claude. Link: https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000060'
        $run.Lines | Should -Contain 'Security pass: a builder, the coordinator or the decider can also post as contoso-owner. This record can come from one of them.'
        $run.Lines | Should -Contain 'Layer-2 scan record: CLEAN. Account contoso-owner, no GitHub App. Link: https://github.com/contoso/factory-sandbox/issues/7#issuecomment-9000000061'
        $run.Lines | Should -Contain 'Layer-2 scan record: a builder, the coordinator or the decider can also post as contoso-owner. This record can come from one of them.'
    }

    It 'warns for an account that differs from an owner only in case, as GitHub logins ignore case' {
        $answers = New-SfMcAnswers
        $settings = Get-SfTestSettings $answers
        foreach ($s in $settings.trustedSources) { if ($s.kind -eq 'reviewer') { $s.login = 'Contoso-Owner' } }
        Set-SfTestSettings -Answers $answers -Settings $settings
        foreach ($c in $answers[$script:jobKeys.comments][0]) { if ($c.id -eq 9000000001) { $c.user.login = 'Contoso-Owner' } }
        @((Get-SfTestSettings $answers).owners) | Should -Be @('contoso-owner') -Because 'the owner login must differ from the review account in case only'
        (Get-SfMcGuard $answers).decision | Should -BeExactly 'allow'
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Lines | Should -Contain "Review: SHIP. Account Contoso-Owner, GitHub App claude. Link: $script:reviewLink"
        $run.Lines | Should -Contain 'Review: a builder, the coordinator or the decider can also post as Contoso-Owner. This record can come from one of them.'
    }

    It 'a record on an older commit is no record on the head' {
        $answers = New-SfMcAnswers
        $old = New-SfTestComment -Id 9000000062 -Body (New-SfTestRecordBody -Verdict CLEAN -Kind securityReviewer -Commit $script:older)
        $pages = $answers[$script:jobKeys.comments]
        $pages[$pages.Count - 1] = @($pages[$pages.Count - 1]) + $old
        Use-SfMcWorld -World $answers
        (Invoke-SfMc).Lines | Should -Contain 'Security pass: no record on commit c2f35db.'
    }

    It 'the lines change no refusal: with the factory merging by itself, the guard still refuses the shared review' {
        $answers = New-SfMcAnswers
        $settings = Get-SfTestSettings $answers
        $settings.factoryMergesByItself = $true
        Set-SfTestSettings -Answers $answers -Settings $settings
        Use-SfMcWorld -World $answers
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
    }
}

# SF-MERGE-WORKFLOW-1 (design section 5, The merge identity). With mergeCall
# merge-workflow the merge command on the PC holds no token of the merge
# GitHub App: on the guard's allow it sends one dispatch to the merge
# workflow, and then reads the run and the pull request. It never sends a
# second dispatch while a run for the same job, pull request and commit
# waits or runs. In the merge job (-MergeJob) the same command makes the
# merge call, only when mergeCall is merge-workflow and the head of the pull
# request is the commit of the dispatch.
Describe 'the merge command and the merge workflow (SF-MERGE-WORKFLOW-1)' {

    BeforeAll {
        $script:mwPath = '.github/workflows/factory-merge.yml'
        function New-SfMwAnswers {
            <# The answers of the allow, with mergeCall merge-workflow in settings of version 9. #>
            param([string]$MergeCall = 'merge-workflow')
            $answers = New-SfMcAnswers
            $settings = Get-SfTestSettings $answers
            $settings.schemaVersion = 9
            $settings.mergeCall = $MergeCall
            # The security pass: merge-workflow needs factoryMergesByItself
            # true. Then the guard takes no SHIP from an account the builders
            # share, so the review comes from a reviewer GitHub App of its own
            # (as in SR-01).
            if ($MergeCall -ceq 'merge-workflow') {
                $settings.factoryMergesByItself = $true
                foreach ($s in $settings.trustedSources) { if ($s.kind -eq 'reviewer') { $s.login = 'contoso-review[bot]'; $s.performedViaGitHubApp = 'contoso-review' } }
                foreach ($c in $answers[$script:jobKeys.comments][0]) { if ($c.id -eq 9000000001) { $c.user.login = 'contoso-review[bot]'; $c.performed_via_github_app.slug = 'contoso-review' } }
            }
            Set-SfTestSettings -Answers $answers -Settings $settings
            $answers
        }
        function Add-SfMwRun {
            <# One run of the merge workflow in the list of main's head, as GitHub lists it. #>
            param([System.Collections.IDictionary]$Answers, [string]$Status = 'queued', [long]$Id = 8801, [string]$Commit = $script:head)
            $name = InModuleScope SoftwareFactory -Parameters @{ c = $Commit } { param($c) Get-SfMergeRunName -Job 7 -PullRequest 16 -Commit $c }
            $pages = @($Answers[$script:keys.mainRuns])
            $last = $pages[$pages.Count - 1]
            $last.workflow_runs = @($last.workflow_runs) + @{ id = $Id; run_attempt = 1; path = $script:mwPath; event = 'workflow_dispatch'; display_title = $name; status = $Status
                conclusion = $(if ($Status -eq 'completed') { 'failure' } else { $null }); head_sha = $script:mainHead; html_url = "https://github.com/contoso/factory-sandbox/actions/runs/$Id" }
            $pages[0].total_count = [int]$pages[0].total_count + 1
            # The merge proof reads the jobs of every run of main's head: the
            # one job of the merge workflow, named Merge.
            $Answers["$script:repo/actions/runs/$Id/jobs?filter=latest&per_page=100"] = @(@{ total_count = 1; jobs = @(@{ id = $Id * 10; run_id = $Id; run_attempt = 1; head_sha = $script:mainHead; name = 'Merge'; status = $(if ($Status -eq 'completed') { 'completed' } else { $Status })
                            conclusion = $(if ($Status -eq 'completed') { 'failure' } else { $null }); html_url = "https://github.com/contoso/factory-sandbox/actions/runs/$Id/job/$($Id * 10)" }) })
        }
        function Use-SfMwDispatch {
            <#
                Mocks the dispatch. -Answer: listed (GitHub takes it, and the
                run is in the list after), late (GitHub takes it, and does not
                list the run yet), lost (GitHub takes it, lists it, and the
                answer is lost), refused (HTTP 422, nothing listed), or
                no-answer (no answer, nothing listed).
            #>
            param([string]$Answer = 'listed')
            $script:dispatchAnswer = $Answer
            $script:dispatches = [System.Collections.Generic.List[string]]::new()
            Mock -ModuleName SoftwareFactory Request-SfMergeWorkflowRun {
                $script:dispatches.Add("$Repository $Branch $Job $PullRequest $Commit")
                if ($script:dispatchAnswer -in 'listed', 'lost') { Add-SfMwRun -Answers $script:world -Id (8900 + $script:dispatches.Count) }
                if ($script:dispatchAnswer -eq 'lost') { throw 'The call to GitHub ended with no answer.' }
                if ($script:dispatchAnswer -eq 'refused') { throw 'GitHub answered HTTP 422 for POST repos/contoso/factory-sandbox/actions/workflows/factory-merge.yml/dispatches.' }
                if ($script:dispatchAnswer -eq 'no-answer') { throw 'The call to GitHub ended with no answer.' }
            }
        }
        function Invoke-SfMergeJobRun {
            param([string]$Commit = $script:head)
            Invoke-SfJobMerge -Repository 'contoso/factory-sandbox' -Job 7 -PullRequest 16 -MergeJob -Commit $Commit
        }
    }

    It 'the answers really give the guard''s allow with mergeCall merge-workflow in a version 9 settings file' {
        (Get-SfMcGuard (New-SfMwAnswers)).decision | Should -BeExactly 'allow'
    }

    It 'the owner''s run: on the allow, one dispatch to the merge workflow on the default branch, with the job, the pull request and the head; no merge call, no label, no status comment' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        Use-SfMwDispatch
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'dispatched'
        $run.Commit | Should -BeExactly $script:head
        @($script:dispatches) | Should -Be @("contoso/factory-sandbox main 7 16 $script:head")
        $script:writes.Count | Should -Be 0 -Because 'the merge job makes the merge call and writes the labels and the status comment'
        $run.Lines | Should -Contain "The guard allowed the merge at commit $(($script:head).Substring(0, 7))."
        $run.Lines | Should -Contain "The merge command asked the merge workflow for the merge call at commit $(($script:head).Substring(0, 7))."
        $run.Lines | Should -Contain 'The merge workflow run: https://github.com/contoso/factory-sandbox/actions/runs/8901'
        $run.Lines | Should -Contain 'Pull request #16 is open. The merge job merges it when the guard allows it again.'
    }

    It 'the owner''s run: a proof with <What>: Not known, and no dispatch' -ForEach @(
        @{ What = 'no head of main'; Value = $null }
        @{ What = 'a head of main that is not a full commit'; Value = 'main' }
    ) {
        # Get-SfMcGuard mocks the GitHub reads with these answers; the plan
        # then gets the answers as the merge command reads them.
        (Get-SfMcGuard (New-SfMwAnswers)).decision | Should -BeExactly 'allow'
        $plan = InModuleScope SoftwareFactory -Parameters @{ v = $Value } {
            param($v)
            $a = Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 7
            $proof = New-SfMergeProof -Answers $a
            $json = ConvertTo-Json -InputObject $proof -Depth 64 -Compress
            $decision = ConvertFrom-Json -InputObject (Test-SfMergeAllowed -ProofJson $json) -AsHashtable
            $read = ConvertFrom-Json -InputObject $json -AsHashtable -NoEnumerate
            $decision['decision'] | Should -BeExactly 'allow' -Because 'the guard allows, so only the plan''s own check can stop the dispatch'
            $read['mainHeadCommit'] = $v
            Get-SfMergeCommandPlan -Repository 'contoso/factory-sandbox' -Answers $a -Proof $read -Decision $decision -Job 7 -PullRequest 16
        }
        $plan.Outcome | Should -BeExactly 'not-known'
        $plan.Lines | Should -Contain 'Not known: the merge command could not read the head of the default branch.'
    }

    # The security pass of SF-MERGE-WORKFLOW-1, the second layer: the merge
    # job refuses settings with factoryMergesByItself not true, also when a
    # reader lets them through (the reader refuses them first).
    It 'the merge job: settings with factoryMergesByItself <What> are refused, and nothing merges' -ForEach @(@{ What = 'false'; Value = $false }, @{ What = 'missing'; Value = $null }) {
        (Get-SfMcGuard (New-SfMwAnswers)).decision | Should -BeExactly 'allow'
        $plan = InModuleScope SoftwareFactory -Parameters @{ v = $Value; c = $script:head } {
            param($v, $c)
            $a = Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 7
            $proof = New-SfMergeProof -Answers $a
            $json = ConvertTo-Json -InputObject $proof -Depth 64 -Compress
            $decision = ConvertFrom-Json -InputObject (Test-SfMergeAllowed -ProofJson $json) -AsHashtable
            $read = ConvertFrom-Json -InputObject $json -AsHashtable -NoEnumerate
            $real = (ConvertFrom-SfMergeProofSettingsFile -File $a['settingsFile']).Read
            $real.mergeCall | Should -BeExactly 'merge-workflow'
            $real.factoryMergesByItself = $v
            Mock ConvertFrom-SfMergeProofSettingsFile { [pscustomobject]@{ Read = $real } }
            Get-SfMergeCommandPlan -Repository 'contoso/factory-sandbox' -Answers $a -Proof $read -Decision $decision -Job 7 -PullRequest 16 -Mode merge-job -AskedCommit $c
        }
        $plan.Outcome | Should -BeExactly 'refused'
        $plan.Lines | Should -Contain 'The merge job merges only when factoryMergesByItself is true.'
    }

    It 'the owner''s run: GitHub does not list the run yet after the dispatch: the lines say so' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        Use-SfMwDispatch -Answer 'late'
        $run = Invoke-SfMc
        # Review round 1, finding 1: GitHub took the dispatch, and no new run
        # is listed yet. The lines never say that the run is known.
        $run.Outcome | Should -BeExactly 'dispatched'
        $run.Lines | Should -Contain "GitHub took the dispatch to the merge workflow at commit $(($script:head).Substring(0, 7))."
        $run.Lines | Should -Contain 'Not known: GitHub does not list the new run yet. Read the runs of the merge workflow on GitHub.'
        ($run.Lines -join ' ') | Should -Not -BeLike '*asked the merge workflow*'
    }

    # Review round 1, finding 1: a run that ended before this dispatch is
    # never this dispatch's run.
    It 'the owner''s run after a run that ended for this commit: GitHub <What>' -ForEach @(
        @{ What = 'refuses the dispatch (HTTP 422): refused, with GitHub''s reason'; Answer = 'refused'; Outcome = 'refused'; Has = 'GitHub answered HTTP 422 for POST repos/contoso/factory-sandbox/actions/workflows/factory-merge.yml/dispatches.' }
        @{ What = 'takes it and lists no new run yet: the new run is Not known'; Answer = 'late'; Outcome = 'dispatched'; Has = 'Not known: GitHub does not list the new run yet. Read the runs of the merge workflow on GitHub.' }
        @{ What = 'gives no answer and lists no new run: Not known'; Answer = 'no-answer'; Outcome = 'not-known'; Has = 'Not known: GitHub did not confirm the dispatch to the merge workflow.' }
        @{ What = 'takes it, lists the new run, and the answer is lost: the new run''s link'; Answer = 'lost'; Outcome = 'dispatched'; Has = 'The merge workflow run: https://github.com/contoso/factory-sandbox/actions/runs/8901' }
    ) {
        $answers = New-SfMwAnswers
        Add-SfMwRun -Answers $answers -Status 'completed' -Id 8801
        Use-SfMcWorld -World $answers
        Use-SfMwDispatch -Answer $Answer
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly $Outcome
        $run.Lines | Should -Contain $Has
        $script:dispatches.Count | Should -Be 1
        ($run.Lines -join ' ') | Should -Not -BeLike '*actions/runs/8801*' -Because 'the run that ended before the dispatch is not its run'
        if ($Answer -ne 'lost') { ($run.Lines -join ' ') | Should -Not -BeLike '*asked the merge workflow*' }
    }

    It 'the owner''s run: a run for the same job, pull request and commit is <Status>: no second dispatch, and the lines give its link' -ForEach @(@{ Status = 'queued' }, @{ Status = 'in_progress' }) {
        $answers = New-SfMwAnswers
        Add-SfMwRun -Answers $answers -Status $Status -Id 8801
        Use-SfMcWorld -World $answers
        Use-SfMwDispatch
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'running'
        $script:dispatches.Count | Should -Be 0
        $script:writes.Count | Should -Be 0
        $run.Lines | Should -Contain 'A run of the merge workflow for this commit waits or runs: https://github.com/contoso/factory-sandbox/actions/runs/8801'
        $run.Lines | Should -Contain 'The merge command sends no second dispatch.'
    }

    It 'the owner''s run: a run that ended for this commit, and the job is still at CI: the owner''s run sends one new dispatch' {
        $answers = New-SfMwAnswers
        Add-SfMwRun -Answers $answers -Status 'completed' -Id 8801
        Use-SfMcWorld -World $answers
        Use-SfMwDispatch
        (Invoke-SfMc).Outcome | Should -BeExactly 'dispatched'
        $script:dispatches.Count | Should -Be 1
    }

    It 'the owner''s run: GitHub refuses the dispatch (HTTP 422) and lists no run: refused, and the lines say what to check' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        Use-SfMwDispatch -Answer 'refused'
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'refused'
        $script:dispatches.Count | Should -Be 1
        $run.Lines | Should -Contain 'GitHub refused the dispatch to the merge workflow. Nothing merged.'
        $run.Lines | Should -Contain 'Make sure that .github/workflows/factory-merge.yml is on the branch main.'
    }

    It 'the owner''s run: the dispatch has no answer and no run is listed: Not known, and the lines say to run the command again' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        Use-SfMwDispatch -Answer 'no-answer'
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $run.Lines | Should -Contain 'Not known: GitHub did not confirm the dispatch to the merge workflow.'
        $run.Lines | Should -Contain 'Run the merge command again. It reads the runs before it sends a dispatch.'
    }

    It 'kill-resume: the answer of the dispatch is lost after GitHub took it; the run again finds the run and sends no second dispatch (hard rule 3)' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        Use-SfMwDispatch -Answer 'lost'
        $first = Invoke-SfMc
        $first.Outcome | Should -BeExactly 'dispatched' -Because 'the run is in the list after the dispatch, so GitHub took it'
        $again = Invoke-SfMc
        $again.Outcome | Should -BeExactly 'running'
        $script:dispatches.Count | Should -Be 1
        $script:writes.Count | Should -Be 0
    }

    It 'the owner''s run: the guard refuses: no dispatch' {
        $answers = New-SfMwAnswers
        Set-SfMcLabels $answers @('factory:ci', 'round:1', 'worker:pc-claude', 'factory:needs-owner')
        Use-SfMcWorld -World $answers
        Use-SfMwDispatch
        (Invoke-SfMc).Outcome | Should -BeExactly 'refused'
        $script:dispatches.Count | Should -Be 0
    }

    It 'the owner''s run: the pull request is merged: no dispatch, and the labels and the status comment are finished' {
        $answers = New-SfMwAnswers
        $answers[$script:keys.pull].merged = $true
        $answers[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $answers
        Use-SfMwDispatch
        (Invoke-SfMc).Outcome | Should -BeExactly 'finished'
        $script:dispatches.Count | Should -Be 0
        @($script:writes | Where-Object What -EQ 'merge').Count | Should -Be 0
    }

    It 'the merge job: merges at the commit of the dispatch when mergeCall is merge-workflow, then the labels and the status comment' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        Use-SfMwDispatch
        $run = Invoke-SfMergeJobRun
        $run.Outcome | Should -BeExactly 'merged'
        @($script:writes | ForEach-Object What) -join ',' | Should -BeExactly 'merge,add,remove,status'
        @($script:writes | Where-Object What -EQ 'merge')[0].Commit | Should -BeExactly $script:head
        $script:dispatches.Count | Should -Be 0 -Because 'the merge job never sends a dispatch'
    }

    It 'the merge job: its own run, in progress on the head of main, does not make main red for the guard' {
        # The merge job runs on the head of main, so its own run is in the
        # list of main's runs that the guard reads. The guard reads only the
        # runs of the CI workflow.
        $answers = New-SfMwAnswers
        Add-SfMwRun -Answers $answers -Status 'in_progress' -Id 8801
        Use-SfMcWorld -World $answers
        Use-SfMwDispatch
        (Invoke-SfMergeJobRun).Outcome | Should -BeExactly 'merged'
    }

    It 'the merge job: mergeCall is <Value>: refuses, and merges nothing' -ForEach @(@{ Value = 'owner-command' }, @{ Value = 'not-decided' }, @{ Value = 'coordinator-routine' }, @{ Value = 'azure-functions' }) {
        Use-SfMcWorld -World (New-SfMwAnswers -MergeCall $Value)
        Use-SfMwDispatch
        $run = Invoke-SfMergeJobRun
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly "The settings file on main says that mergeCall is $Value."
        $run.Lines[1] | Should -BeExactly 'The merge job merges only when mergeCall is merge-workflow.'
    }

    It 'the merge job: the head of the pull request is not the commit of the dispatch: refuses, and merges nothing' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        Use-SfMwDispatch
        $run = Invoke-SfMergeJobRun -Commit $script:older
        $run.Outcome | Should -BeExactly 'refused'
        $script:writes.Count | Should -Be 0
        $run.Lines[0] | Should -BeExactly "The head of pull request #16 is commit $(($script:head).Substring(0, 7)). The request to the merge workflow names commit $(($script:older).Substring(0, 7))."
    }

    It 'the merge job with no commit: Not known, and nothing is read or written' {
        Use-SfMcWorld -World (New-SfMwAnswers)
        $run = Invoke-SfJobMerge -Repository 'contoso/factory-sandbox' -Job 7 -PullRequest 16 -MergeJob
        $run.Outcome | Should -BeExactly 'not-known'
        $script:writes.Count | Should -Be 0
        Should -Invoke -ModuleName SoftwareFactory Invoke-SfGitHubRest -Times 0 -Exactly
    }

    It 'a version 8 settings file with mergeCall merge-workflow is not read: Not known, no dispatch and no merge' {
        $answers = New-SfMwAnswers
        $settings = Get-SfTestSettings $answers
        $settings.schemaVersion = 8
        Set-SfTestSettings -Answers $answers -Settings $settings
        Use-SfMcWorld -World $answers
        Use-SfMwDispatch
        $run = Invoke-SfMc
        $run.Outcome | Should -BeIn @('refused', 'not-known')
        $script:dispatches.Count | Should -Be 0
        $script:writes.Count | Should -Be 0
    }
}

Describe 'the merge command and a read wait (design section 14.1; SF-READ-WAIT-TIME-1)' {

    BeforeAll {
        function Set-SfMcReadWait {
            <# Puts the read wait mark in the coordinator's status comment, as the step table writes it. #>
            param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [string]$Since = '2026-12-24T09:30:00Z')
            $c = @($Answers[$script:jobKeys.comments] | ForEach-Object { $_ } | Where-Object { $_.id -eq $script:statusId })[0]
            $c['body'] = & (Get-Module SoftwareFactory) {
                param($b, $since)
                $old = (ConvertFrom-SfStatusComment -Body $b).Status
                $s = Copy-SfStatusAsVersion6 -Status $old -Item $old.item
                $s.failedReadRuns = 3; $s.failedReadSince = $since; $s.readWaitAt = '2026-12-24T12:00:00Z'
                ConvertTo-SfStatusComment -Status $s
            } ([string]$c['body']) $Since
        }
        $script:readWaitLine = 'Not known: the reads of this job failed in each run since 2026-12-24 09:30 UTC. When all reads work again, the coordinator ends this wait.'
    }

    It 'the guard allows, and the job has a read wait: no merge call, no label and no status write' {
        $world = New-SfMcAnswers
        Set-SfMcReadWait $world
        (Get-SfMcGuard $world).decision | Should -BeExactly 'allow' -Because 'the guard does not know the mark, so only the plan stops the merge'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $run.Lines | Should -Be @($script:readWaitLine, 'Nothing changed.')
        $script:writes.Count | Should -Be 0
        (Get-SfMcStatusDoc).readWaitAt | Should -Not -BeNullOrEmpty -Because 'only the coordinator removes the mark'
    }

    It 'a mark whose first time is no real date: Not known, no merge call and no write' {
        $world = New-SfMcAnswers
        Set-SfMcReadWait $world -Since '2026-13-45T09:30:00Z'
        Use-SfMcWorld -World $world
        $run = Invoke-SfMc
        $run.Outcome | Should -BeExactly 'not-known'
        $run.Lines | Should -Be @('Not known: since when the reads of this job fail. When all reads work again, the coordinator ends this wait.', 'Nothing changed.')
        $script:writes.Count | Should -Be 0
    }

    It 'failed reads under the limit have no mark, and the merge goes on' {
        $world = New-SfMcAnswers
        Set-SfMcReadWait $world
        $c = @($world[$script:jobKeys.comments] | ForEach-Object { $_ } | Where-Object { $_.id -eq $script:statusId })[0]
        $c['body'] = & (Get-Module SoftwareFactory) { param($b) $s = (ConvertFrom-SfStatusComment -Body $b).Status; $s.failedReadRuns = 2; $s.readWaitAt = $null; ConvertTo-SfStatusComment -Status $s } ([string]$c['body'])
        Use-SfMcWorld -World $world
        (Invoke-SfMc).Outcome | Should -BeExactly 'merged'
        $doc = Get-SfMcStatusDoc
        $doc.failedReadRuns | Should -Be 0
        $doc.failedReadSince | Should -BeNullOrEmpty
    }

    It 'a pull request that is merged already is still recorded: the mark stops no record' {
        $world = New-SfMcAnswers
        Set-SfMcReadWait $world
        $world[$script:keys.pull].merged = $true
        $world[$script:keys.pull].state = 'closed'
        Use-SfMcWorld -World $world
        $null = Invoke-SfMc
        @($script:writes | Where-Object What -EQ 'merge').Count | Should -Be 0
        $doc = Get-SfMcStatusDoc
        $doc.state | Should -BeExactly 'merged'
        $doc.readWaitAt | Should -BeNullOrEmpty
        $doc.failedReadSince | Should -BeNullOrEmpty
        $doc.failedReadRuns | Should -Be 0
    }

    It 'with mergeCall merge-workflow: <Name>' -ForEach @(
        @{ Name = 'the owner''s run sends no dispatch'; Mode = 'owner' }
        @{ Name = 'the merge job makes no merge call'; Mode = 'merge-job' }
    ) {
        $plan = InModuleScope SoftwareFactory -Parameters @{ m = $Mode; head = $script:head; status = $(
                $w = New-SfMcAnswers; Set-SfMcReadWait $w
                @($w[$script:jobKeys.comments] | ForEach-Object { $_ } | Where-Object { $_.id -eq $script:statusId })[0].body)
            answers = $(
                $a = New-SfMcAnswers
                $s = Get-SfTestSettings $a
                $s.schemaVersion = 9; $s.mergeCall = 'merge-workflow'; $s.factoryMergesByItself = $true
                foreach ($x in $s.trustedSources) { if ($x.kind -eq 'reviewer') { $x.login = 'contoso-review[bot]'; $x.performedViaGitHubApp = 'contoso-review' } }
                foreach ($c in $a[$script:jobKeys.comments][0]) { if ($c.id -eq 9000000001) { $c.user.login = 'contoso-review[bot]'; $c.performed_via_github_app.slug = 'contoso-review' } }
                Set-SfTestSettings -Answers $a -Settings $s
                (Get-SfMcGuard $a).decision | Should -BeExactly 'allow'
                $a)
        } {
            param($m, $head, $status, $answers)
            $null = $answers
            $a = Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 7
            $proof = New-SfMergeProof -Answers $a
            $json = ConvertTo-Json -InputObject $proof -Depth 64 -Compress
            $decision = ConvertFrom-Json -InputObject (Test-SfMergeAllowed -ProofJson $json) -AsHashtable
            $decision['decision'] | Should -BeExactly 'allow'
            $read = ConvertFrom-Json -InputObject $json -AsHashtable -NoEnumerate
            $plan = @{ Repository = 'contoso/factory-sandbox'; Answers = $a; Proof = $read; Decision = $decision; Job = 7; PullRequest = 16; Mode = $m; AskedCommit = $head }
            (Get-SfMergeCommandPlan @plan).Outcome | Should -BeIn 'dispatch', 'merge' -Because 'with no mark the plan goes on'
            foreach ($c in $a['comments']) { if (([string]$c['body']).Contains('<!-- software-factory:job-status -->')) { $c['body'] = $status } }
            Get-SfMergeCommandPlan @plan
        }
        $plan.Outcome | Should -BeExactly 'not-known'
        $plan.Lines | Should -Contain $script:readWaitLine
        $plan.Dispatch | Should -BeNullOrEmpty
    }
}
