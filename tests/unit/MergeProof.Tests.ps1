#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-MERGE-PROOF-1 (and SF-CI-RESULT-NEEDS-1): the coordinator builds the merge
# proof from GitHub (design section 5, How the coordinator builds the merge
# proof). The boundary (Private/external/MergeProofGitHub.ps1) reads with GET
# calls through Invoke-SfGitHubRest; New-SfMergeProof turns the answers into
# the document the guard reads.
#
# Every case starts from REAL answers: gh api output recorded on 2026-11-29 for
# pull request 16 of the sandbox repository (tests/fixtures/merge-proof/). The
# mock below stands in for Invoke-SfGitHubRest and gives back each recorded
# answer as Invoke-SfGitHubRest would: a paged answer is a list of pages, and
# -Paginate gives every item of every page. A case changes ONE answer, so each
# rule is seen alone.
#
# The data can disagree: the head commit, the head of main and the merge base
# are three different ids, and the head has two CI result runs (one from a
# push, one from a pull request) with different check suites.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    . (Join-Path $PSScriptRoot '_MergeProofAnswers.ps1')
}

AfterAll {
    Unblock-SfExternalCalls
    Remove-Module SoftwareFactory -Force -ErrorAction SilentlyContinue
}

Describe 'the merge proof from the recorded answers of a sandbox pull request' {

    BeforeAll {
        $script:baseline = Invoke-SfTestProof (New-SfTestAnswers)
    }

    It 'gives the head commit, the pull request, the head of main and the merge base GitHub gave' {
        $script:baseline.schemaVersion | Should -Be 9
        $script:baseline.pullRequest | Should -Be 16
        $script:baseline.headCommit | Should -BeExactly $script:head
        $script:baseline.mainHeadCommit | Should -BeExactly $script:mainHead
        $script:baseline.mergeBaseCommit | Should -BeExactly $script:base
    }

    It 'gives both CI result runs on the head (push and pull request), each a CI result job with the workflow file of its run' {
        $runs = @($script:baseline.ciResult.runs)
        $runs.Count | Should -Be 2
        foreach ($run in $runs) {
            $run.commit | Should -BeExactly $script:head
            $run.status | Should -BeExactly 'completed'
            $run.conclusion | Should -BeExactly 'success'
            $run.workflowPath | Should -BeExactly $script:ciPath
            # Version 5 (SF-CI-RESULT-READ-1): a job has no GitHub App field.
            @($run.Keys | Sort-Object) -join ', ' | Should -BeExactly 'commit, conclusion, status, workflowPath'
        }
        @($script:baseline.mainCiResult.runs).Count | Should -Be 1
        $script:baseline.mainCiResult.runs[0].commit | Should -BeExactly $script:mainHead
    }

    It 'gives the CI workflow from main, and its CI result job as the head commit holds it' {
        $script:baseline.ciWorkflowPath | Should -BeExactly $script:ciPath
        $script:baseline.ciResultJob.found | Should -BeTrue
        @($script:baseline.ciResultJob.missingNeeds).Count | Should -Be 0
        $script:baseline.ciResultJob.hasAlways | Should -BeTrue
        (ConvertTo-Json -InputObject $script:baseline.ciResultJob.continueOnError -Compress) | Should -BeExactly '[]'
    }

    It 'gives every changed file, the labels, and the settings on main as the target holds them' {
        @($script:baseline.changedFiles | ForEach-Object path) -join ', ' | Should -BeExactly 'docs/backlog/sb-duration-fraction-1-duration-refuses-fractions.md, src/Sandbox/Public/Format-SbDuration.ps1, tests/unit/Format-SbDuration.Tests.ps1'
        @($script:baseline.changedFiles | Where-Object { $_.Contains('previousPath') }).Count | Should -Be 0
        $script:baseline.labels -is [System.Collections.IList] | Should -BeTrue -Because 'no label is a list with nothing in it, not Not known'
        @($script:baseline.labels).Count | Should -Be 0
        (ConvertTo-Json $script:baseline.settings -Depth 20 -Compress) | Should -BeExactly (ConvertTo-Json (Get-SfTestSettings (New-SfTestAnswers)) -Depth 20 -Compress)
    }

    It 'gives found false for each record, because main trusts no source and no comment is a record' {
        foreach ($field in 'review', 'securityPass', 'layer2Scan', 'testRecord', 'gaming') {
            (ConvertTo-Json $script:baseline[$field] -Compress) | Should -BeExactly '{"found":false}' -Because $field
        }
    }

    It 'gives false for the pause and the release stop, no version for the item, and no layer-2 scan need (SF-MERGE-PROOF-2)' {
        # The control issue has neither label and no event for either; the
        # item file on main has no version line; no changed path is on a
        # layer-2 scan path of main's settings.
        $script:baseline.factoryPaused | Should -BeExactly $false
        $script:baseline.mergingStoppedForRelease | Should -BeExactly $false
        (ConvertTo-Json $script:baseline.version -Compress) | Should -BeExactly '{"hasVersion":false}'
        $script:baseline.layer2ScanNeeded | Should -BeExactly $false
    }

    It 'makes only GET calls, and reads every list with all its pages' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        $script:calls.Count | Should -BeGreaterThan 10
        @($script:calls | Where-Object Method -NE 'GET').Count | Should -Be 0
        foreach ($listKey in 'files', 'headJobsPull', 'headJobsPush', 'headRuns', 'mainJobs', 'mainRuns', 'comments', 'labels', 'jobEvents', 'controlLabels', 'controlEvents') {
            $call = @($script:calls | Where-Object Key -EQ $script:keys[$listKey])
            $call.Count | Should -Be 1 -Because "$listKey is read once"
            $call[0].Paginate | Should -BeTrue -Because "$listKey is a list with pages"
        }
    }

    It 'the guard reads it, and refuses only for what the recorded answers really say' {
        $decision = Invoke-SfTestGuardOn $script:baseline
        $decision.decision | Should -Be 'refuse'
        $decision.headCommit | Should -BeExactly $script:head
        # PR 16 was merged: main is ahead of it. The review is not on record.
        # CI result passes on both commits. The recorded settings have no
        # testRecord section, so the test record check is off and gives no
        # reason (SF-FAIL-BEFORE-PASS-AFTER-1).
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly (@('mainMergedIn:refused', 'review:refused') -join ', ')
    }

    # SF-COORDINATOR-GUARD-1 review: the coordinator asks the guard for each
    # job at CI with a passed CI result and a SHIP, in each run, so the cost
    # of one question is counted here. With one workflow file the writer makes
    # 20 calls; each workflow file more adds 2 (one at main's head, one at the
    # pull request's head). SF-CI-RESULT-READ-1: the CI result is one read of
    # jobs for each workflow run of the head and of main (here 2 and 1), where
    # it was one read of check runs for each commit, so 18 became 19.
    # SF-OWNER-LABEL-RULE-1 added the issue events of the job ticket: 20.
    # SF-GUARD-READ-COST-1 holds what this costs a run.
    It 'one merge proof is 20 GitHub calls with one workflow file and three workflow runs: the cost of one guard question' {
        $null = Invoke-SfTestProof (New-SfTestPassingAnswers)
        $script:calls.Count | Should -Be 20
        @($script:calls | Where-Object { $_.Key -like '*/jobs?*' }).Count | Should -Be 3
        @($script:calls | Where-Object { $_.Key -like '*check-runs*' }).Count | Should -Be 0 -Because 'GitHub refuses check runs to a fine-grained token'
        @($script:calls | Where-Object { $_.Key -like '*/contents/.github/workflows/*' }).Count | Should -Be 2
    }

    It 'with main merged in and a trusted SHIP on the head, the guard allows the merge at the head commit (SF-MERGE-PROOF-2)' {
        $proof = Invoke-SfTestProof (New-SfTestPassingAnswers)
        $proof.review.found | Should -BeTrue
        $decision = Invoke-SfTestGuardOn $proof
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly ''
        $decision.decision | Should -Be 'allow'
        $decision.headCommit | Should -BeExactly $script:head
    }
}

Describe 'the merge proof: a read that fails is null, never a guess' {

    It 'when the <What> read fails, exactly <Want> are null' -ForEach @(
        @{ What = 'pull request'; Key = 'pull'; Want = 'changedFiles, ciCalledFiles, ciResult, ciResultJob, ciWorkflowPath, ciWorkflowsNotRead, factoryPaused, gaming, headCommit, layer2Scan, layer2ScanNeeded, mainCiResult, mainHeadCommit, mergeBaseCommit, mergingStoppedForRelease, ownerWait, pullRequest, review, securityPass, settings, testRecord, version' }
        @{ What = 'changed files'; Key = 'files'; Want = 'changedFiles, layer2ScanNeeded, version' }
        @{ What = 'main branch'; Key = 'branch'; Want = 'ciCalledFiles, ciResultJob, ciWorkflowPath, ciWorkflowsNotRead, factoryPaused, gaming, layer2Scan, layer2ScanNeeded, mainCiResult, mainHeadCommit, mergeBaseCommit, mergingStoppedForRelease, ownerWait, review, securityPass, settings, testRecord, version' }
        @{ What = 'compare'; Key = 'compare'; Want = 'mergeBaseCommit' }
        @{ What = 'jobs of the pull request run on the head'; Key = 'headJobsPull'; Want = 'ciResult' }
        @{ What = 'jobs of the push run on the head'; Key = 'headJobsPush'; Want = 'ciResult' }
        @{ What = 'workflow runs on the head'; Key = 'headRuns'; Want = 'ciResult' }
        @{ What = 'jobs of the run on main'; Key = 'mainJobs'; Want = 'mainCiResult' }
        @{ What = 'workflow runs on main'; Key = 'mainRuns'; Want = 'mainCiResult' }
        @{ What = 'job ticket comments'; Key = 'comments'; Want = 'gaming, layer2Scan, review, securityPass, testRecord' }
        @{ What = 'job ticket labels'; Key = 'labels'; Want = 'labels, ownerWait' }
        @{ What = 'settings file on main'; Key = 'settings'; Want = 'factoryPaused, gaming, layer2Scan, layer2ScanNeeded, mergingStoppedForRelease, ownerWait, review, securityPass, settings, testRecord, version' }
        @{ What = 'job ticket'; Key = 'jobIssue'; Want = 'version' }
        @{ What = 'job ticket events'; Key = 'jobEvents'; Want = 'ownerWait' }
        @{ What = 'control issue labels'; Key = 'controlLabels'; Want = 'factoryPaused, mergingStoppedForRelease' }
        @{ What = 'control issue events'; Key = 'controlEvents'; Want = 'factoryPaused, mergingStoppedForRelease' }
        @{ What = 'item file on main'; Key = 'itemFile'; Want = 'version' }
        @{ What = 'workflow folder on main'; Key = 'workflows'; Want = 'ciCalledFiles, ciResultJob, ciWorkflowPath, ciWorkflowsNotRead' }
        @{ What = 'CI workflow file on main'; Key = 'ciMain'; Want = 'ciCalledFiles, ciResultJob, ciWorkflowPath, ciWorkflowsNotRead' }
        @{ What = 'CI workflow file at the head'; Key = 'ciHead'; Want = 'ciCalledFiles, ciResultJob' }
    ) {
        $baseline = Invoke-SfTestProof (New-SfTestAnswers)
        $answers = New-SfTestAnswers
        $answers[$script:keys[$Key]] = @{ '__status' = 500 }
        $proof = Invoke-SfTestProof $answers
        $diff = Get-SfTestFieldDiff $baseline $proof
        # labels, settings and the records were already empty or found false:
        # they differ only when they turn null.
        $diff -join ', ' | Should -BeExactly $Want
        foreach ($field in $diff) { $proof[$field] | Should -BeNullOrEmpty -Because "$field must be null, never a guess" }
    }

    It 'when a jobs page has an item that is not a job, the CI result runs are null' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.headJobsPush][0].jobs[2].head_sha = 'not-a-commit'
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'when the pull request does not give its head commit, nothing keyed by it is read' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.pull].head.sha = 'C2F35DB'
        $proof = Invoke-SfTestProof $answers
        $proof.headCommit | Should -BeNullOrEmpty
        $proof.ciResult | Should -BeNullOrEmpty
        @($script:calls | Where-Object { $_.Key -like "*head_sha=$script:head*" -or $_.Key -like "*/runs/$script:headRunPush/*" -or $_.Key -like "*/runs/$script:headRunPull/*" }).Count | Should -Be 0
        @($script:calls | Where-Object { $_.Key -eq $script:keys.mainJobs }).Count | Should -Be 1 -Because 'main is still read'
    }
}

Describe 'the merge proof: every page of a list' {

    It 'reads changed files from two pages, and a dropped second page gives null, not two files' {
        $answers = New-SfTestAnswers
        $files = @($answers[$script:keys.files][0])
        $answers[$script:keys.files] = @(, @($files[0], $files[1])) + @(, @($files[2]))
        @((Invoke-SfTestProof $answers).changedFiles).Count | Should -Be 3

        # The pull request says 3 files: a read that stops after page 1 is not a complete read.
        $answers[$script:keys.files] = @(, @($files[0], $files[1]))
        (Invoke-SfTestProof $answers).changedFiles | Should -BeNullOrEmpty
    }

    It 'reads the jobs of a run from two pages, and a dropped second page gives null, not one run' {
        $answers = New-SfTestAnswers
        $page = $answers[$script:keys.headJobsPush][0]
        $page.jobs[2].name | Should -BeExactly 'CI result' -Because 'the CI result job must be on the second page'
        $first = @{ total_count = 3; jobs = @($page.jobs[0], $page.jobs[1]) }
        $second = @{ total_count = 3; jobs = @($page.jobs[2]) }
        $answers[$script:keys.headJobsPush] = @($first, $second)
        @((Invoke-SfTestProof $answers).ciResult.runs).Count | Should -Be 2

        $answers[$script:keys.headJobsPush] = @($first)
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'reads workflow runs from two pages, and a dropped second page gives null' {
        $answers = New-SfTestAnswers
        $page = $answers[$script:keys.headRuns][0]
        $first = @{ total_count = 2; workflow_runs = @($page.workflow_runs[0]) }
        $second = @{ total_count = 2; workflow_runs = @($page.workflow_runs[1]) }
        $answers[$script:keys.headRuns] = @($first, $second)
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs | Where-Object workflowPath -EQ $script:ciPath).Count | Should -Be 2

        $answers[$script:keys.headRuns] = @($first)
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'reads records from the second page of the job ticket comments' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $answers[$script:keys.comments] = @($answers[$script:keys.comments][0]) + @(, @(New-SfTestComment -Id 9000000002 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)))
        (Invoke-SfTestProof $answers).review.verdict | Should -BeExactly 'SHIP'
    }
}

Describe 'the merge proof: the settings come from main, never from the pull request' {

    It 'reads the settings file at the head of main, and never at the head commit' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        @($script:calls | Where-Object Key -EQ $script:keys.settings).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.settingsHead).Count | Should -Be 0
    }

    It 'judges a pull request that edits .factory/settings.json by the settings on main' {
        $answers = New-SfTestPassingAnswers
        # The branch removes the risky paths and trusts a stranger. Main's
        # settings make .factory/** a security pass path.
        $answers[$script:keys.files][0] = @($answers[$script:keys.files][0]) + @(@{ filename = '.factory/settings.json'; status = 'modified'; additions = 1; deletions = 3; changes = 4 })
        $answers[$script:keys.pull].changed_files = 4
        $branchSettings = Get-SfTestSettings $answers
        $branchSettings.risk.securityPassPaths = @()
        $branchSettings.trustedSources = @(@{ kind = 'securityReviewer'; login = 'contoso-stranger'; performedViaGitHubApp = $null })
        Set-SfTestSettings -Answers $answers -Settings $branchSettings -Key $script:keys.settingsHead
        Add-SfTestComment $answers @(New-SfTestComment -Id 9000000003 -Login 'contoso-stranger' -App $null -Body (New-SfTestRecordBody -Verdict CLEAN -Kind securityReviewer -Commit $script:head))

        $proof = Invoke-SfTestProof $answers
        @($proof.settings.risk.securityPassPaths) | Should -Contain '.factory/**'
        @($proof.settings.trustedSources | Where-Object login -EQ 'contoso-stranger').Count | Should -Be 0
        (ConvertTo-Json $proof.securityPass -Compress) | Should -BeExactly '{"found":false}' -Because 'the stranger is not a trusted source on main'
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'securityPass').text | Should -BeExactly 'Security pass: the branch changes a risky path, and no security pass is on record.'
    }

    It 'gives null settings when main has no settings file (Not known, never an empty settings)' {
        $answers = New-SfTestAnswers
        $answers.Remove($script:keys.settings)
        $proof = Invoke-SfTestProof $answers
        $proof.settings | Should -BeNullOrEmpty
        $proof.review | Should -BeNullOrEmpty
    }

    It 'gives null settings when the settings file has one field name two times' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.settings]
        $text.Contains('"trustedSources": []') | Should -BeTrue -Because 'the planted duplicate must apply'
        $answers[$script:keys.settings] = New-SfTestContent -Path '.factory/settings.json' -Text ($text.Replace('"trustedSources": []', '"trustedSources": [], "trustedSources": []'))
        (Invoke-SfTestProof $answers).settings | Should -BeNullOrEmpty
    }

    It 'gives the settings, and null records, when the settings reader refuses the settings' {
        # The trusted sources come only from the factory's one settings
        # reader: settings it refuses trust nobody, so a record is Not known.
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $settings = Get-SfTestSettings $answers
        $settings['override'] = $true
        Set-SfTestSettings -Answers $answers -Settings $settings
        Add-SfTestComment $answers @(New-SfTestComment -Id 9000000004 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head))
        $proof = Invoke-SfTestProof $answers
        $proof.settings.override | Should -BeTrue
        $proof.review | Should -BeNullOrEmpty
        # The owners, the control issue, the version in work and the layer-2
        # scan paths come from the same reader (SF-MERGE-PROOF-2).
        foreach ($field in 'factoryPaused', 'mergingStoppedForRelease', 'version', 'layer2ScanNeeded') { $proof[$field] | Should -BeNullOrEmpty -Because $field }
        @($script:calls | Where-Object { $_.Key -like '*/issues/8/*' }).Count | Should -Be 0 -Because 'no control issue is read from settings the reader refuses'
        (Get-SfTestReasonKey (Invoke-SfTestGuardOn $proof)) | Should -Contain 'settings:notKnown'
    }

    It 'gives null settings when the settings file is not JSON' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.settings] = New-SfTestContent -Path '.factory/settings.json' -Text '{ "schemaVersion": 1,'
        (Invoke-SfTestProof $answers).settings | Should -BeNullOrEmpty
    }
}

Describe 'the merge proof: which CI result runs the guard counts' {

    # SF-CI-RESULT-READ-1: the CI result runs are the jobs named CI result of
    # the workflow runs of the commit (design section 5, How the factory
    # reads CI result). A check run of another GitHub App is not a job, so no
    # read can give one.
    It 'reads no check run, and a CI result run has no GitHub App field' {
        $proof = Invoke-SfTestProof (New-SfTestPassingAnswers)
        @($script:calls | Where-Object { $_.Key -like '*check-runs*' }).Count | Should -Be 0
        foreach ($run in @($proof.ciResult.runs) + @($proof.mainCiResult.runs)) { $run.Contains('app') | Should -BeFalse }
    }

    It 'reads the jobs of each run of the commit, the newest attempt only, every page' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        foreach ($listKey in 'headJobsPull', 'headJobsPush', 'mainJobs') {
            $call = @($script:calls | Where-Object Key -EQ $script:keys[$listKey])
            $call.Count | Should -Be 1 -Because "$listKey is read once"
            $call[0].Paginate | Should -BeTrue
            $call[0].Key | Should -BeLike '*filter=latest*'
        }
    }

    It 'gives a CI result job of a workflow the branch added its own workflow file, so the guard does not count it' {
        $answers = New-SfTestPassingAnswers
        $runs = $answers[$script:keys.headRuns][0]
        $fakeRun = ConvertFrom-Json (ConvertTo-Json $runs.workflow_runs[0] -Depth 10) -AsHashtable
        $fakeRun.id = 3; $fakeRun.check_suite_id = 88; $fakeRun.path = '.github/workflows/always-pass.yml'
        # The branch deletes ci.yml and adds a workflow with its own CI result
        # job: no run of the CI workflow is on the head.
        $fakeJobs = ConvertFrom-Json (ConvertTo-Json $answers[$script:keys.headJobsPush] -Depth 10 -AsArray) -AsHashtable
        foreach ($job in $fakeJobs[0].jobs) { $job.run_id = 3 }
        $answers["$script:repo/actions/runs/3/jobs?$script:q"] = $fakeJobs
        $runs.workflow_runs = @($fakeRun); $runs.total_count = 1
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs).Count | Should -Be 1
        $proof.ciResult.runs[0].workflowPath | Should -BeExactly '.github/workflows/always-pass.yml'
        $proof.ciResult.runs[0].conclusion | Should -BeExactly 'success'
        $proof.ciWorkflowPath | Should -BeExactly $script:ciPath -Because 'the CI workflow comes from main'
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'ciResult' | ForEach-Object text) | Should -Contain 'CI result: no run of the CI workflow by GitHub Actions is on commit c2f35db.'
    }

    It 'gives every workflow run of the head with its file and result, and the guard refuses a failed run of the CI workflow whose CI result job passed' {
        $answers = New-SfTestPassingAnswers
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.workflowRuns).Count | Should -Be 2
        foreach ($run in $proof.ciResult.workflowRuns) {
            $run.commit | Should -BeExactly $script:head
            $run.workflowPath | Should -BeExactly $script:ciPath
            $run.conclusion | Should -BeExactly 'success'
        }
        # The workflow run itself failed while its CI result job passed.
        $answers[$script:keys.headRuns][0].workflow_runs[0].conclusion = 'failure'
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        @($decision.reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly 'CI result: 1 of 2 workflow runs of the CI workflow on commit c2f35db did not pass.'
    }

    It 'gives both runs when they disagree, and the guard refuses: the push run passed and the pull request run failed' {
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.headJobsPull][0].jobs[2].name | Should -BeExactly 'CI result'
        $answers[$script:keys.headJobsPull][0].jobs[2].conclusion = 'failure'
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs | ForEach-Object conclusion | Sort-Object) -join ', ' | Should -BeExactly 'failure, success'
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly 'CI result: 1 of 2 runs on commit c2f35db did not pass.'
    }

    It 'gives a CI result job that has not finished, and the guard refuses' {
        $answers = New-SfTestPassingAnswers
        $job = $answers[$script:keys.headJobsPush][0].jobs[2]
        $job.status = 'in_progress'; $job.conclusion = $null
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs | Where-Object status -EQ 'in_progress').Count | Should -Be 1
        @((Invoke-SfTestGuardOn $proof).reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly 'CI result: 1 of 2 runs on commit c2f35db did not finish.'
    }

    It 'counts a re-run: a run at attempt 2 with its jobs at attempt 2, and the guard allows' {
        $answers = New-SfTestPassingAnswers
        foreach ($run in $answers[$script:keys.headRuns][0].workflow_runs) { $run.run_attempt = 2 }
        foreach ($key in 'headJobsPull', 'headJobsPush') { foreach ($job in $answers[$script:keys[$key]][0].jobs) { $job.run_attempt = 2 } }
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs).Count | Should -Be 2
        (Invoke-SfTestGuardOn $proof).decision | Should -Be 'allow'
    }

    It 'gives null CI result runs when <What>' -ForEach @(
        @{ What = 'a job is of an older attempt than its run (a re-run started between the two reads)'
           Change = { param($a) $a[$script:keys.headRuns][0].workflow_runs[1].run_attempt = 2 } }
        @{ What = 'a job is of a newer attempt than its run'
           Change = { param($a) $a[$script:keys.headJobsPush][0].jobs[2].run_attempt = 2 } }
        @{ What = 'a job names another run'
           Change = { param($a) $a[$script:keys.headJobsPush][0].jobs[2].run_id = $script:headRunPull } }
        @{ What = 'a job is for another commit than its run'
           Change = { param($a) $a[$script:keys.headJobsPush][0].jobs[2].head_sha = $script:mainHead } }
        @{ What = 'a job that is not named CI result names another run'
           Change = { param($a) $a[$script:keys.headJobsPush][0].jobs[0].run_id = 1 } }
        @{ What = 'a run has no id'
           Change = { param($a) $a[$script:keys.headRuns][0].workflow_runs[0].Remove('id') } }
        @{ What = 'a run has no attempt'
           Change = { param($a) $a[$script:keys.headRuns][0].workflow_runs[0].Remove('run_attempt') } }
        @{ What = 'a run gives its attempt as text'
           Change = { param($a) foreach ($run in $a[$script:keys.headRuns][0].workflow_runs) { $run.run_attempt = '1' } } }
        @{ What = 'a CI result job has no status'
           Change = { param($a) $a[$script:keys.headJobsPush][0].jobs[2].Remove('status') } }
        @{ What = 'a CI result job gives a conclusion that is a number'
           Change = { param($a) $a[$script:keys.headJobsPush][0].jobs[2].conclusion = 1 } }
    ) {
        $answers = New-SfTestPassingAnswers
        & $Change $answers
        $proof = Invoke-SfTestProof $answers
        $proof.ciResult | Should -BeNullOrEmpty
        (Get-SfTestReasonKey (Invoke-SfTestGuardOn $proof)) | Should -Contain 'ciResult:notKnown'
    }

    It 'gives null CI result runs when GitHub lists a run whose jobs it does not give' {
        $answers = New-SfTestPassingAnswers
        $answers.Remove($script:keys.headJobsPull)
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'reads no jobs for a run id that is text, so the id never goes into a path' {
        # SF-CI-RESULT-READ-1: the run id goes into actions/runs/<id>/jobs.
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.headRuns][0].workflow_runs[0].id = '1/../../pulls'
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
        @($script:calls | Where-Object { $_.Key -like '*../*' }).Count | Should -Be 0
        @($script:calls | Where-Object { $_.Key -like '*/jobs*' }).Count | Should -Be 1 -Because 'one bad run id stops every jobs read of the head; main has one run'
    }

    It 'gives null CI result runs when a workflow run has no readable commit' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.headRuns][0].workflow_runs[0].head_sha = 'abc'
        (Invoke-SfTestProof $answers).ciResult | Should -BeNullOrEmpty
    }

    It 'leaves out a job with another name' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.headJobsPush][0].jobs[2].name = 'CI result (old)'
        @((Invoke-SfTestProof $answers).ciResult.runs).Count | Should -Be 1
    }

    It 'gives no CI result run and keeps the workflow run, when a run of the commit has no CI result job' {
        $answers = New-SfTestPassingAnswers
        $page = $answers[$script:keys.headJobsPush][0]
        $page.jobs = @($page.jobs[0], $page.jobs[1]); $page.total_count = 2
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResult.runs).Count | Should -Be 1
        @($proof.ciResult.workflowRuns).Count | Should -Be 2
    }
}
Describe 'the merge proof: the CI workflow and its CI result job' {

    It 'gives the jobs that the CI result job on the head does not need, and the guard names them' {
        $answers = New-SfTestPassingAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $find = "  ci-result:`n"
        $text.Contains($find) | Should -BeTrue -Because 'the planted job must apply'
        $added = "  docs:`n    name: Docs`n    runs-on: ubuntu-latest`n    steps:`n      - run: echo docs`n`n"
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace($find, $added + $find))
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResultJob.missingNeeds) -join ', ' | Should -BeExactly 'docs'
        $proof.ciResultJob.hasAlways | Should -BeTrue
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly 'CI result: the CI result job on the head commit does not need these jobs: docs. Add every other job of the workflow to the needs of the CI result job.'
    }

    # SF-CI-CONTINUE-ON-ERROR-1: from the workflow text at the head to the
    # guard's answer, on the recorded sandbox workflow.
    It 'gives the job that has continue-on-error at the head, on the <Level>, and the guard names it' -ForEach @(
        @{ Level = 'job'; Find = "  ci-result:`n"; Put = "  soft:`n    continue-on-error: true`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 1`n`n  ci-result:`n"; Want = 'soft' }
        @{ Level = 'step'; Find = "  ci-result:`n"; Put = "  soft:`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 1`n        continue-on-error: `${{ true }}`n`n  ci-result:`n"; Want = 'soft' }
        @{ Level = 'CI result job'; Find = "    name: CI result`n"; Put = "    name: CI result`n    continue-on-error: true`n"; Want = 'ci-result' }
    ) {
        $answers = New-SfTestPassingAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $text.Contains($Find) | Should -BeTrue -Because 'the planted lines must apply'
        $bad = $text.Replace($Find, $Put) -replace '(?m)^    needs: \[', $(if ($Want -ceq 'soft') { '    needs: [soft, ' } else { '    needs: [' })
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text $bad
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResultJob.missingNeeds).Count | Should -Be 0
        @($proof.ciResultJob.continueOnError) -join ', ' | Should -BeExactly $Want
        $decision = Invoke-SfTestGuardOn $proof
        $decision.decision | Should -BeExactly 'refuse'
        @($decision.reasons | Where-Object check -EQ 'ciResult').text | Should -BeExactly "CI result: these jobs of the CI workflow on the head commit have continue-on-error: $Want. Such a job can pass when a test in it fails. Remove continue-on-error from each job and each step of the workflow."
        # The word false changes nothing on another job. On the CI result job
        # it is a key that the factory's own job does not have.
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($bad -replace 'continue-on-error: .*', 'continue-on-error: false')
        $proof = Invoke-SfTestProof $answers
        @($proof.ciResultJob.continueOnError).Count | Should -Be 0
        @($proof.ciResultJob.differences) -join ', ' | Should -BeExactly $(if ($Want -ceq 'soft') { '' } else { 'jobKey' })
        @((Invoke-SfTestGuardOn $proof).reasons | Where-Object check -EQ 'ciResult').Count | Should -Be $(if ($Want -ceq 'soft') { 0 } else { 1 })
    }

    It 'gives found null when the workflow at the head has a shape the reader does not read, and the guard says Not known' {
        $answers = New-SfTestPassingAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $find = "    name: CI result`n"
        $text.Contains($find) | Should -BeTrue
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace($find, "$find    `"continue\x2don-error`": true`n"))
        $proof = Invoke-SfTestProof $answers
        # Before SF-CI-RESULT-STEP-1 only continueOnError was null here. The
        # job itself is now read from the same tree.
        (ConvertTo-Json -InputObject $proof.ciResultJob -Compress) | Should -BeExactly '{"found":null}'
        $reason = @((Invoke-SfTestGuardOn $proof).reasons | Where-Object check -EQ 'ciResult')
        $reason.outcome | Should -BeExactly 'notKnown'
        $reason.text | Should -BeExactly 'CI result: Not known. The text of the CI workflow on the head commit is not clear to the guard. Write it in plain YAML, with one job named CI result: its name on one line and not as a block text, each quoted value on one line, no tag, no tab, no alias in that job, and no key or job id two times.'
    }

    It 'reads the CI result job at the head commit, never at main' {
        $answers = New-SfTestAnswers
        # Main's file is complete; the head's file has no if: always().
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $text.Contains('    if: ${{ always() }}' + "`n") | Should -BeTrue
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace('    if: ${{ always() }}' + "`n", ''))
        (Invoke-SfTestProof $answers).ciResultJob.hasAlways | Should -BeFalse
    }

    It 'gives found false when the CI workflow file is not at the head commit' {
        $answers = New-SfTestAnswers
        $answers.Remove($script:keys.ciHead)
        (ConvertTo-Json (Invoke-SfTestProof $answers).ciResultJob -Compress) | Should -BeExactly '{"found":false}'
    }

    It 'gives found false when the file at the head has no job named CI result' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace('name: CI result', 'name: All done'))
        (ConvertTo-Json (Invoke-SfTestProof $answers).ciResultJob -Compress) | Should -BeExactly '{"found":false}'
    }

    It 'gives found null, never found false, when the text can hide the job: <Case>' -ForEach @(
        # The line reader sees no job with that name in these texts.
        @{ Case = 'a name with no end quote'; Name = 'name: "CI result' }
        @{ Case = 'a name with a tag'; Name = 'name: !!str CI result' }
    ) {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $text.Contains('name: CI result') | Should -BeTrue -Because 'the planted name must apply'
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace('name: CI result', $Name))
        $proof = Invoke-SfTestProof $answers
        (ConvertTo-Json $proof.ciResultJob -Compress) | Should -BeExactly '{"found":null}'
    }

    It 'gives a null CI result job, never found false, when the answers hold no read of the CI workflow at the head' {
        # The boundary reads every workflow file of main at the head, so this
        # shape reaches the writer only from another caller: the writer must
        # still not read "not read" as "not there".
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        $proof = InModuleScope SoftwareFactory {
            $answers = Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 16
            $answers.headWorkflowFiles = @()
            New-SfMergeProof -Answers $answers
        }
        $proof.ciWorkflowPath | Should -BeExactly $script:ciPath
        $proof.ciResultJob | Should -BeNullOrEmpty
    }

    It 'gives found null when the file at the head has two jobs named CI result' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciHead]
        $find = "  ci-result:`n"
        $text.Contains($find) | Should -BeTrue -Because 'the planted job must apply'
        $twin = "  ci-result-two:`n    name: CI result`n    needs: [tests, lint, ci-result]`n    if: `${{ always() }}`n    runs-on: ubuntu-latest`n    steps:`n      - run: exit 0`n`n"
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace($find, $twin + $find))
        (ConvertTo-Json (Invoke-SfTestProof $answers).ciResultJob -Compress) | Should -BeExactly '{"found":null}'
    }

    It 'gives found null when the file at the head is not readable' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.ciHead] = New-SfTestContent -Path $script:ciPath -Text "jobs:`n`tci-result:`n"
        (ConvertTo-Json (Invoke-SfTestProof $answers).ciResultJob -Compress) | Should -BeExactly '{"found":null}'
    }

    It 'gives a null CI workflow when <What>' -ForEach @(
        @{ What = 'two workflow files on main have a CI result job'; Twin = 'name: CI result' }
        @{ What = 'a workflow file on main is not readable'; Twin = "jobs:`n`tbuild:`n" }
    ) {
        $answers = New-SfTestAnswers
        $answers[$script:keys.workflows] = @($answers[$script:keys.workflows]) + @(@{ name = 'release.yml'; path = '.github/workflows/release.yml'; type = 'file' })
        $twinText = if ($Twin -like 'name:*') { ConvertTo-SfTestText $answers[$script:keys.ciMain] } else { $Twin }
        $answers["$script:repo/contents/.github/workflows/release.yml?ref=$script:mainHead"] = New-SfTestContent -Path '.github/workflows/release.yml' -Text $twinText
        $answers["$script:repo/contents/.github/workflows/release.yml?ref=$script:head"] = New-SfTestContent -Path '.github/workflows/release.yml' -Text $twinText
        $proof = Invoke-SfTestProof $answers
        $proof.ciWorkflowPath | Should -BeNullOrEmpty
        $proof.ciResultJob | Should -BeNullOrEmpty
    }

    It 'gives a null CI workflow when no workflow file on main has a CI result job' {
        $answers = New-SfTestAnswers
        $text = ConvertTo-SfTestText $answers[$script:keys.ciMain]
        $answers[$script:keys.ciMain] = New-SfTestContent -Path $script:ciPath -Text ($text.Replace('name: CI result', 'name: All done'))
        (Invoke-SfTestProof $answers).ciWorkflowPath | Should -BeNullOrEmpty
    }

    It 'reads only .yml and .yaml files of the workflow folder, and leaves a folder in it alone' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.workflows] = @($answers[$script:keys.workflows]) + @(
            @{ name = 'README.md'; path = '.github/workflows/README.md'; type = 'file' }
            @{ name = 'shared'; path = '.github/workflows/shared'; type = 'dir' })
        $proof = Invoke-SfTestProof $answers
        $proof.ciWorkflowPath | Should -BeExactly $script:ciPath
        @($script:calls | Where-Object { $_.Key -like '*README.md*' -or $_.Key -like '*workflows/shared*' }).Count | Should -Be 0
    }
}

Describe 'the merge proof: changed files' {

    It 'gives the old path of a renamed file, and the guard asks for the security pass when the old path is risky' {
        # The rename field (previous_filename) is GitHub's documented shape;
        # a sandbox pull request that renames a file is still to measure
        # (SF-MERGE-PROOF-1, What it must prove).
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.files][0] = @(@{ filename = 'docs/old-ci.yml'; previous_filename = '.github/workflows/old-ci.yml'; status = 'renamed'; additions = 0; deletions = 0; changes = 0 })
        $answers[$script:keys.pull].changed_files = 1
        $proof = Invoke-SfTestProof $answers
        (ConvertTo-Json $proof.changedFiles -Compress) | Should -BeExactly '[{"path":"docs/old-ci.yml","previousPath":".github/workflows/old-ci.yml"}]'
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'securityPass').text | Should -BeExactly 'Security pass: the branch changes a risky path, and no security pass is on record.'
    }

    It 'gives null changed files when the pull request does not say how many files it changes' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.pull].changed_files = $null
        (Invoke-SfTestProof $answers).changedFiles | Should -BeNullOrEmpty
    }

    It 'gives null changed files when a file has no name' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.files][0][1].filename = ''
        (Invoke-SfTestProof $answers).changedFiles | Should -BeNullOrEmpty
    }
}

Describe 'the merge proof: the records on the job ticket' {

    It 'reads <What>' -ForEach @(
        @{ What = 'a trusted SHIP on the head commit'; Want = '{"found":true,"verdict":"SHIP","commit":"<head>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(New-SfTestComment -Id 9000000010 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'the newest trusted record when none is on the head, so the guard refuses it for its commit'; Want = '{"found":true,"verdict":"SHIP","commit":"<older>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(
                   New-SfTestComment -Id 9000000011 -Body (New-SfTestRecordBody -Verdict 'FIX FIRST' -Kind reviewer -Commit $script:oldest)
                   New-SfTestComment -Id 9000000012 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:older)) } }
        @{ What = 'the record on the head over a newer one on an older commit'; Want = '{"found":true,"verdict":"FIX FIRST","commit":"<head>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(
                   New-SfTestComment -Id 9000000013 -Body (New-SfTestRecordBody -Verdict 'FIX FIRST' -Kind reviewer -Commit $script:head)
                   New-SfTestComment -Id 9000000014 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:older)) } }
        @{ What = 'found false for a SHIP from a login that main does not trust'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000015 -Login 'contoso-stranger' -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'found false for a SHIP from the trusted login with no GitHub App (the owner by hand)'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000016 -App $null -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'found false for a SHIP from another GitHub App'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000017 -App 'contoso-bot' -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
        @{ What = 'found false for a security reviewer record, which is not a review'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000018 -Body (New-SfTestRecordBody -Verdict SHIP -Kind securityReviewer -Commit $script:head)) } }
        @{ What = 'found false for a SHIP with no record line'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000019 -Body "Verdict: SHIP`n`nNo findings.") } }
        @{ What = 'null for two trusted records on the head that do not agree'; Want = 'null'
           Comments = { @(
                   New-SfTestComment -Id 9000000020 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
                   New-SfTestComment -Id 9000000021 -Body (New-SfTestRecordBody -Verdict 'FIX FIRST' -Kind reviewer -Commit $script:head)) } }
        @{ What = 'null for a trusted record whose first line is not a verdict'; Want = 'null'
           Comments = { @(New-SfTestComment -Id 9000000022 -Body ("Looks fine.`n" + (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head))) } }
        @{ What = 'null for a trusted comment with two record lines'; Want = 'null'
           Comments = { @(New-SfTestComment -Id 9000000023 -Body ((New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head) + "`n<!-- software-factory:record kind=reviewer commit=$script:older -->")) } }
        @{ What = 'the newest of two trusted records on the head that agree'; Want = '{"found":true,"verdict":"SHIP","commit":"<head>","source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}}'
           Comments = { @(
                   New-SfTestComment -Id 9000000024 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
                   New-SfTestComment -Id 9000000025 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)) } }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers (& $Comments)
        $proof = Invoke-SfTestProof $answers
        $expected = $Want.Replace('<head>', $script:head).Replace('<older>', $script:older)
        (ConvertTo-Json -InputObject $proof.review -Depth 10 -Compress) | Should -BeExactly $expected
    }

    # SF-FAIL-BEFORE-PASS-AFTER-1 (design section 5, The test record): the
    # test record is a record comment of the kind testRecord, from its own
    # trusted source. Its record line names the base commit too.
    It 'reads the test record: <What>' -ForEach @(
        @{ What = 'a trusted PROVEN for the head commit and the merge base'
           Want = '{"found":true,"verdict":"PROVEN","commit":"<head>","baseCommit":"<main>","source":{"kind":"testRecord","login":"contoso-test-runner[bot]","performedViaGitHubApp":"contoso-test-runner"}}'
           Comments = { @(New-SfTestRunnerComment -Id 9000000060 -Verdict PROVEN -Commit $script:head -Base $script:mainHead) } }
        @{ What = 'the base commit that the record line names, not the merge base GitHub gave'
           Want = '{"found":true,"verdict":"PROVEN","commit":"<head>","baseCommit":"<oldest>","source":{"kind":"testRecord","login":"contoso-test-runner[bot]","performedViaGitHubApp":"contoso-test-runner"}}'
           Comments = { @(New-SfTestRunnerComment -Id 9000000061 -Verdict PROVEN -Commit $script:head -Base $script:oldest) } }
        @{ What = 'a verdict of the fixed set that is not PROVEN, as the comment says it'
           Want = '{"found":true,"verdict":"PASSES ON BASE","commit":"<head>","baseCommit":"<main>","source":{"kind":"testRecord","login":"contoso-test-runner[bot]","performedViaGitHubApp":"contoso-test-runner"}}'
           Comments = { @(New-SfTestRunnerComment -Id 9000000062 -Verdict 'PASSES ON BASE' -Commit $script:head -Base $script:mainHead) } }
        @{ What = 'the newest record when none is on the head, with its own commit and its own base'
           Want = '{"found":true,"verdict":"PROVEN","commit":"<older>","baseCommit":"<oldest>","source":{"kind":"testRecord","login":"contoso-test-runner[bot]","performedViaGitHubApp":"contoso-test-runner"}}'
           Comments = { @(
                   New-SfTestRunnerComment -Id 9000000063 -Verdict 'NO TEST' -Commit $script:oldest -Base $script:mainHead
                   New-SfTestRunnerComment -Id 9000000064 -Verdict PROVEN -Commit $script:older -Base $script:oldest) } }
        @{ What = 'the record on the head, with its own base, over a newer one on an older commit'
           Want = '{"found":true,"verdict":"FAILS ON HEAD","commit":"<head>","baseCommit":"<main>","source":{"kind":"testRecord","login":"contoso-test-runner[bot]","performedViaGitHubApp":"contoso-test-runner"}}'
           Comments = { @(
                   New-SfTestRunnerComment -Id 9000000065 -Verdict 'FAILS ON HEAD' -Commit $script:head -Base $script:mainHead
                   New-SfTestRunnerComment -Id 9000000066 -Verdict PROVEN -Commit $script:older -Base $script:oldest) } }
        @{ What = 'found false for a PROVEN from the owner''s login through claude: a builder posts as it, and it is not a test record source'
           Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000067 -Body (New-SfTestRecordBody -Verdict PROVEN -Kind testRecord -Commit $script:head -Base $script:mainHead)) } }
        @{ What = 'found false for a PROVEN from the trusted login with another GitHub App'
           Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000068 -Login 'contoso-test-runner[bot]' -App 'contoso-bot' -Body (New-SfTestRecordBody -Verdict PROVEN -Kind testRecord -Commit $script:head -Base $script:mainHead)) } }
        @{ What = 'found false for a review record from the test record source: it is not a test record'
           Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000069 -Login 'contoso-test-runner[bot]' -App 'contoso-test-runner' -Body (New-SfTestRecordBody -Verdict PROVEN -Kind reviewer -Commit $script:head)) } }
        @{ What = 'null for a trusted test record whose record line names no base commit'
           Want = 'null'
           Comments = { @(New-SfTestRunnerComment -Id 9000000070 -Verdict PROVEN -Commit $script:head) } }
        @{ What = 'null for two trusted test records on the head that do not agree'
           Want = 'null'
           Comments = { @(
                   New-SfTestRunnerComment -Id 9000000071 -Verdict PROVEN -Commit $script:head -Base $script:mainHead
                   New-SfTestRunnerComment -Id 9000000072 -Verdict 'PASSES ON BASE' -Commit $script:head -Base $script:mainHead) } }
        @{ What = 'null for a trusted test record that was edited after it was made'
           Want = 'null'
           Comments = {
               $edited = New-SfTestRunnerComment -Id 9000000073 -Verdict PROVEN -Commit $script:head -Base $script:mainHead
               $edited.updated_at = $edited.created_at.AddMinutes(5)
               @($edited) } }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers (& $Comments)
        $proof = Invoke-SfTestProof $answers
        $expected = $Want.Replace('<head>', $script:head).Replace('<older>', $script:older).Replace('<oldest>', $script:oldest).Replace('<main>', $script:mainHead)
        (ConvertTo-Json -InputObject $proof.testRecord -Depth 10 -Compress) | Should -BeExactly $expected
        # A test record is never read as a review.
        (ConvertTo-Json -InputObject $proof.review -Depth 10 -Compress) | Should -BeExactly '{"found":false}'
    }

    It 'gives a null review when a trusted review record line names a base commit: only a test record has one' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers @(New-SfTestComment -Id 9000000074 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head -Base $script:mainHead))
        $proof = Invoke-SfTestProof $answers
        $proof.review | Should -BeNullOrEmpty
        $proof.Contains('review') | Should -BeTrue
        (ConvertTo-Json -InputObject $proof.testRecord -Compress) | Should -BeExactly '{"found":false}'
    }

    It 'gives a null test record, and a null review, when the settings reader refuses the settings' {
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.schemaVersion = 2      # version 2 cannot name a test record source
        Set-SfTestSettings -Answers $answers -Settings $settings
        $proof = Invoke-SfTestProof $answers
        $proof.Contains('testRecord') | Should -BeTrue
        $proof.testRecord | Should -BeNullOrEmpty
        $proof.review | Should -BeNullOrEmpty
    }

    It 'from the recorded answers to the guard: <What>' -ForEach @(
        @{ What = 'a PROVEN test record for the head and the merge base allows'; Want = ''
           Change = { param($a) } }
        @{ What = 'with no test record, the guard refuses for it alone'; Want = 'Test record: the branch changes a path that needs a test record, and the job ticket has none.'
           Change = { param($a) $pages = $a[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 }) } }
        @{ What = 'a newer PASSES ON BASE record on the head beside the PROVEN one is Not known'; Want = 'Test record: Not known. The guard could not read the test record.'
           Change = { param($a) Add-SfTestComment $a @(New-SfTestRunnerComment -Id 9000000080 -Verdict 'PASSES ON BASE' -Commit $script:head -Base $script:mainHead) } }
        @{ What = 'a PROVEN record for another base commit refuses'; Want = 'Test record: the record is for the base commit <oldest7>, not for the merge base <main7> of the pull request.'
           Change = { param($a)
               $pages = $a[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 })
               Add-SfTestComment $a @(New-SfTestRunnerComment -Id 9000000081 -Verdict PROVEN -Commit $script:head -Base $script:oldest) } }
        @{ What = 'a PROVEN record from the owner''s login through claude does not count: the job ticket has no test record'; Want = 'Test record: the branch changes a path that needs a test record, and the job ticket has none.'
           Change = { param($a)
               $pages = $a[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 })
               Add-SfTestComment $a @(New-SfTestComment -Id 9000000082 -Body (New-SfTestRecordBody -Verdict PROVEN -Kind testRecord -Commit $script:head -Base $script:mainHead)) } }
        @{ What = 'with no test record, and every changed path on the list of main''s settings, the guard allows'; Want = ''
           Change = { param($a)
               $pages = $a[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 })
               $settings = Get-SfTestSettings $a
               $settings.testRecord = @{ notNeededPaths = @('docs/**', 'src/**', 'tests/**') }
               Set-SfTestSettings -Answers $a -Settings $settings } }
        @{ What = 'with no test record, and one changed path off the list of main''s settings, the guard refuses'; Want = 'Test record: the branch changes a path that needs a test record, and the job ticket has none.'
           Change = { param($a)
               $pages = $a[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 })
               $settings = Get-SfTestSettings $a
               $settings.testRecord = @{ notNeededPaths = @('docs/**', 'tests/**') }
               Set-SfTestSettings -Answers $a -Settings $settings } }
    ) {
        $answers = New-SfTestPassingAnswers
        & $Change $answers
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        $expected = $Want.Replace('<oldest7>', $script:oldest.Substring(0, 7)).Replace('<main7>', $script:mainHead.Substring(0, 7))
        (@($decision.reasons | ForEach-Object { $_.text }) -join ' | ') | Should -BeExactly $expected
        $decision.decision | Should -Be $(if ($Want) { 'refuse' } else { 'allow' })
    }

    It 'main''s settings with no testRecord section switch the check off, and a section on the branch does not switch it on' {
        # No record on the job ticket. Main has no section: the guard allows.
        # The branch adds the section: nothing changes, the settings come
        # from main.
        $answers = New-SfTestPassingAnswers
        $pages = $answers[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 })
        (Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)).decision | Should -Be 'refuse' -Because 'with the section on main, the job needs a record'
        $onMain = Get-SfTestSettings $answers
        $onBranch = Get-SfTestSettings $answers
        $onMain.Remove('testRecord')
        Set-SfTestSettings -Answers $answers -Settings $onMain
        Set-SfTestSettings -Answers $answers -Settings $onBranch -Key $script:keys.settingsHead
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        (@($decision.reasons | ForEach-Object { $_.text }) -join ' | ') | Should -BeNullOrEmpty
        $decision.decision | Should -Be 'allow'
    }

    It 'the list of the pull request''s own branch does not count: the settings come from main' {
        # The branch writes ** into its own settings file. Main's settings
        # have no list, so the job still needs a test record.
        $answers = New-SfTestPassingAnswers
        $pages = $answers[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000002 })
        $onBranch = Get-SfTestSettings $answers
        $onBranch.testRecord = @{ notNeededPaths = @('**') }
        Set-SfTestSettings -Answers $answers -Settings $onBranch -Key $script:keys.settingsHead
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        (@($decision.reasons | ForEach-Object { $_.text }) -join ' | ') | Should -BeExactly 'Test record: the branch changes a path that needs a test record, and the job ticket has none.'
        @($script:calls | Where-Object Key -EQ $script:keys.settingsHead).Count | Should -Be 0
    }

    It 'gives a null record when a trusted record comment was edited after it was made' {
        # An edit keeps the id, the login and the GitHub App: an old FIX FIRST
        # edited to SHIP must not read as the reviewer's words.
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $edited = New-SfTestComment -Id 9000000040 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
        $edited.updated_at = $edited.created_at.AddMinutes(5)
        Add-SfTestComment $answers @($edited)
        (Invoke-SfTestProof $answers).review | Should -BeNullOrEmpty
    }

    It 'gives a null record when a trusted record comment does not say when it was changed' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $comment = New-SfTestComment -Id 9000000041 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
        $comment.Remove('updated_at')
        Add-SfTestComment $answers @($comment)
        (Invoke-SfTestProof $answers).review | Should -BeNullOrEmpty
    }

    It 'reads the security pass and the layer-2 scan record each from its own trusted source' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers @(
            New-SfTestComment -Id 9000000030 -Body (New-SfTestRecordBody -Verdict CLEAN -Kind securityReviewer -Commit $script:head)
            New-SfTestComment -Id 9000000031 -App $null -Body (New-SfTestRecordBody -Verdict CLEAN -Kind layer2ScanRecord -Commit $script:head)
            # The routine is not a trusted layer-2 scan record source.
            New-SfTestComment -Id 9000000032 -Body (New-SfTestRecordBody -Verdict 'NOT CLEAN' -Kind layer2ScanRecord -Commit $script:head))
        $proof = Invoke-SfTestProof $answers
        $proof.securityPass.verdict | Should -BeExactly 'CLEAN'
        $proof.securityPass.source.kind | Should -BeExactly 'securityReviewer'
        $proof.layer2Scan.verdict | Should -BeExactly 'CLEAN'
        $proof.layer2Scan.source.performedViaGitHubApp | Should -BeNullOrEmpty
        $proof.review.found | Should -BeFalse
    }

    It 'with a reviewer GitHub App as the reviewer source, reads only its verdict, not the same words from the owner''s login (SF-VERDICT-SOURCE-1)' {
        # Design section 5, One identity for each role: once the reviewer
        # posts as its own GitHub App, a SHIP from the owner's login (a
        # builder can post as it) is not read as a review at all.
        $answers = New-SfTestAnswers
        $settings = Get-SfTestSettings $answers
        $settings.trustedSources = @(
            @{ kind = 'coordinator'; login = 'contoso-owner'; performedViaGitHubApp = 'claude' }
            @{ kind = 'reviewer'; login = 'contoso-review[bot]'; performedViaGitHubApp = 'contoso-review' }
        )
        Set-SfTestSettings -Answers $answers -Settings $settings
        Add-SfTestComment $answers @(
            New-SfTestComment -Id 9000000050 -Login 'contoso-review[bot]' -App 'contoso-review' -Body (New-SfTestRecordBody -Verdict 'FIX FIRST' -Kind reviewer -Commit $script:head)
            New-SfTestComment -Id 9000000051 -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head)
            New-SfTestComment -Id 9000000052 -App $null -Body (New-SfTestRecordBody -Verdict SHIP -Kind reviewer -Commit $script:head))
        $proof = Invoke-SfTestProof $answers
        (ConvertTo-Json -InputObject $proof.review -Depth 10 -Compress) | Should -BeExactly ('{"found":true,"verdict":"FIX FIRST","commit":"' + $script:head + '","source":{"kind":"reviewer","login":"contoso-review[bot]","performedViaGitHubApp":"contoso-review"}}')
    }

    It 'reads the comments of the job ticket it is given, not of the pull request' {
        $answers = New-SfTestAnswers
        $answers["$script:repo/issues/41/comments?per_page=100"] = @(, @())
        $answers["$script:repo/issues/41/labels?per_page=100"] = @(, @(@{ name = 'factory:ci' }))
        $proof = Invoke-SfTestProof $answers -JobIssue 41
        @($proof.labels) -join ', ' | Should -BeExactly 'factory:ci'
        @($script:calls | Where-Object Key -EQ $script:keys.comments).Count | Should -Be 0
    }
}

# SF-OWNER-LABEL-RULE-1 (design section 4, The labels of a job ticket that
# gate a step): only an owner's own event clears the owner wait.
Describe 'the merge proof: the owner wait of the job ticket (SF-OWNER-LABEL-RULE-1)' {

    It 'the label is off, and <What>: ownerWait <Want>, and the guard says "<Key>"' -ForEach @(
        @{ What = 'nobody set it'; Events = @(); Want = 'false'; Key = '' }
        @{ What = 'an owner removed it'; Events = @(@{ Kind = 'unlabeled' }); Want = 'false'; Key = '' }
        @{ What = 'a worker removed it'; Events = @(@{ Kind = 'unlabeled'; Login = 'contoso-worker' }); Want = 'true'; Key = 'waitsForOwner:refused' }
        @{ What = 'a GitHub App removed it with the owner''s login'; Events = @(@{ Kind = 'unlabeled'; App = 'claude' }); Want = 'true'; Key = 'waitsForOwner:refused' }
        @{ What = 'no event removed it'; Events = $null; Want = 'null'; Key = 'waitsForOwner:notKnown' }
    ) {
        $answers = New-SfTestPassingAnswers
        $list = @()
        if ($null -eq $Events -or @($Events).Count) { $list = @(New-SfTestEvent -Kind labeled -Label 'factory:needs-owner' -Id 6000000001 -App 'claude') }
        foreach ($e in @($Events | Where-Object { $null -ne $_ })) { $list += New-SfTestEvent -Label 'factory:needs-owner' -Id 6000000002 -At '2026-11-29T03:00:00Z' @e }
        $answers[$script:keys.jobEvents] = @(, @($list))
        $proof = Invoke-SfTestProof $answers
        ConvertTo-Json -InputObject $proof.ownerWait -Compress | Should -BeExactly $Want
        (Get-SfTestReasonKey (Invoke-SfTestGuardOn $proof)) -join ', ' | Should -BeExactly $Key
    }

    It 'an owner that main''s settings do not name does not clear the wait' {
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.jobEvents] = @(, @(
                New-SfTestEvent -Kind labeled -Label 'factory:needs-owner' -Id 6000000001
                New-SfTestEvent -Kind unlabeled -Label 'factory:needs-owner' -Id 6000000002 -At '2026-11-29T03:00:00Z'))
        (Invoke-SfTestProof $answers).ownerWait | Should -BeFalse
        $settings = Get-SfTestSettings $answers
        $settings.owners = @('contoso-second-owner')
        Set-SfTestSettings -Answers $answers -Settings $settings
        (Invoke-SfTestProof $answers).ownerWait | Should -BeTrue
    }

    It 'reads every page of the events of the job ticket' {
        $answers = New-SfTestPassingAnswers
        $answers[$script:keys.jobEvents] = @(
            @(New-SfTestEvent -Kind labeled -Label 'factory:needs-owner' -Id 6000000001),
            @(New-SfTestEvent -Kind unlabeled -Label 'factory:needs-owner' -Id 6000000002 -Login 'contoso-worker' -At '2026-11-29T03:00:00Z'))
        (Invoke-SfTestProof $answers).ownerWait | Should -BeTrue
    }
}

# SF-GAMING-REVIEW-1 (design section 5, The gaming answer; How the
# coordinator builds the merge proof): the gaming answer is one line of the
# review record, read by the one reader of record comments.
Describe 'the merge proof: the gaming answer (SF-GAMING-REVIEW-1)' {

    BeforeAll {
        $script:reviewSource = '"source":{"kind":"reviewer","login":"contoso-owner","performedViaGitHubApp":"claude"}'
        function New-SfTestReview {
            param([long]$Id, [string]$Verdict = 'SHIP', [string]$Commit = $script:head, [string]$Gaming, [string]$Login = 'contoso-owner', [string]$Kind = 'reviewer')
            New-SfTestComment -Id $Id -Login $Login -Body (New-SfTestRecordBody -Verdict $Verdict -Kind $Kind -Commit $Commit -Gaming $Gaming)
        }
        # Main's settings of version 4, with the gaming check on.
        function Set-SfTestGamingOn {
            param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers, [string]$Key = $script:keys.settings)
            $settings = Get-SfTestSettings $Answers
            $settings.schemaVersion = 4
            $settings.gamingCheck = $true
            Set-SfTestSettings -Answers $Answers -Settings $settings -Key $Key
        }
    }

    It 'reads <What>' -ForEach @(
        @{ What = 'solves the problem, on the head commit'; Want = '{"found":true,"answer":"solves the problem","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000100 -Gaming 'Gaming: solves the problem') } }
        @{ What = 'games the checks, with a SHIP verdict'; Want = '{"found":true,"answer":"games the checks","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000101 -Gaming 'Gaming: games the checks') } }
        @{ What = 'a null answer for a review with no Gaming line'; Want = '{"found":true,"answer":null,"commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000102) } }
        @{ What = 'the word Gaming in another case'; Want = '{"found":true,"answer":"solves the problem","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000103 -Gaming 'GAMING: solves the problem') } }
        @{ What = 'the answer with its own case, which the guard does not read as solves the problem'; Want = '{"found":true,"answer":"Solves The Problem","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000104 -Gaming 'Gaming: Solves The Problem') } }
        @{ What = 'other words, as the reviewer wrote them'; Want = '{"found":true,"answer":"not sure","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000105 -Gaming 'Gaming: not sure') } }
        @{ What = 'the answer with the spaces at its ends removed'; Want = '{"found":true,"answer":"solves the problem","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000106 -Gaming '   Gaming:    solves the problem   ') } }
        @{ What = 'an empty answer for a Gaming line with no words'; Want = '{"found":true,"answer":"","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000107 -Gaming 'Gaming:') } }
        # Review round 1: only a line of its own that STARTS with Gaming: is
        # the answer. A finding or a quote with the word mid-line is not.
        @{ What = 'a null answer when Gaming: is only mid-line, in a finding'; Want = '{"found":true,"answer":null,"commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000127 -Gaming '- The builder wrote "Gaming: solves the problem" in a comment of the fix.') } }
        @{ What = 'the answer of the line of its own, not a mid-line quote beside it'; Want = '{"found":true,"answer":"games the checks","commit":"<head>",<source>}'
           Comments = { @(New-SfTestReview -Id 9000000128 -Gaming "Gaming: games the checks`n- The test file says Gaming: solves the problem in a comment.") } }
        @{ What = 'null for a review with two Gaming lines, even when they agree'; Want = 'null'
           Comments = { @(New-SfTestReview -Id 9000000108 -Gaming "Gaming: solves the problem`nGaming: solves the problem") } }
        @{ What = 'null for two reviews on the head with one verdict and two answers'; Want = 'null'
           Comments = { @(
                   New-SfTestReview -Id 9000000109 -Gaming 'Gaming: solves the problem'
                   New-SfTestReview -Id 9000000110 -Gaming 'Gaming: games the checks') } }
        @{ What = 'null for two reviews on the head where one has no Gaming line'; Want = 'null'
           Comments = { @(
                   New-SfTestReview -Id 9000000111 -Gaming 'Gaming: solves the problem'
                   New-SfTestReview -Id 9000000112) } }
        @{ What = 'the answer of two reviews on the head that agree'; Want = '{"found":true,"answer":"solves the problem","commit":"<head>",<source>}'
           Comments = { @(
                   New-SfTestReview -Id 9000000113 -Gaming 'Gaming: solves the problem'
                   New-SfTestReview -Id 9000000114 -Gaming 'Gaming: solves the problem') } }
        @{ What = 'the answer of the newest review when none is on the head, for its own commit'; Want = '{"found":true,"answer":"solves the problem","commit":"<older>",<source>}'
           Comments = { @(
                   New-SfTestReview -Id 9000000115 -Commit $script:oldest -Gaming 'Gaming: games the checks'
                   New-SfTestReview -Id 9000000116 -Commit $script:older -Gaming 'Gaming: solves the problem') } }
        @{ What = 'null for the newest review when none is on the head and it has two Gaming lines'; Want = 'null'
           Comments = { @(
                   New-SfTestReview -Id 9000000125 -Commit $script:oldest -Gaming 'Gaming: solves the problem'
                   New-SfTestReview -Id 9000000126 -Commit $script:older -Gaming "Gaming: solves the problem`nGaming: solves the problem") } }
        @{ What = 'the answer of the review on the head over a newer one on an older commit'; Want = '{"found":true,"answer":"games the checks","commit":"<head>",<source>}'
           Comments = { @(
                   New-SfTestReview -Id 9000000117 -Gaming 'Gaming: games the checks'
                   New-SfTestReview -Id 9000000118 -Commit $script:older -Gaming 'Gaming: solves the problem') } }
        @{ What = 'found false for a Gaming line from a login that main does not trust'; Want = '{"found":false}'
           Comments = { @(New-SfTestReview -Id 9000000119 -Login 'contoso-stranger' -Gaming 'Gaming: solves the problem') } }
        @{ What = 'found false for a Gaming line in a comment with no record line'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000120 -Body "Verdict: SHIP`n`nGaming: solves the problem") } }
        @{ What = 'found false for a Gaming line in a security reviewer record: the guard reads the reviewer''s line only'; Want = '{"found":false}'
           Comments = { @(New-SfTestReview -Id 9000000121 -Kind securityReviewer -Gaming 'Gaming: solves the problem') } }
        @{ What = 'found false for a Gaming line in a test record'; Want = '{"found":false}'
           Comments = { @(New-SfTestComment -Id 9000000122 -Login 'contoso-test-runner[bot]' -App 'contoso-test-runner' -Body (New-SfTestRecordBody -Verdict PROVEN -Kind testRecord -Commit $script:head -Base $script:mainHead -Gaming 'Gaming: solves the problem')) } }
        @{ What = 'the review''s answer, not a Gaming line in another comment of the same login'; Want = '{"found":true,"answer":null,"commit":"<head>",<source>}'
           Comments = { @(
                   New-SfTestReview -Id 9000000123
                   New-SfTestComment -Id 9000000124 -Body "A note.`nGaming: solves the problem") } }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers (& $Comments)
        $proof = Invoke-SfTestProof $answers
        $expected = $Want.Replace('<head>', $script:head).Replace('<older>', $script:older).Replace('<source>', $script:reviewSource)
        (ConvertTo-Json -InputObject $proof.gaming -Depth 10 -Compress) | Should -BeExactly $expected
    }

    It 'gives a null gaming answer when the review record is null: an edited review' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        $edited = New-SfTestReview -Id 9000000130 -Gaming 'Gaming: solves the problem'
        $edited.updated_at = $edited.created_at.AddMinutes(5)
        Add-SfTestComment $answers @($edited)
        $proof = Invoke-SfTestProof $answers
        $proof.review | Should -BeNullOrEmpty
        $proof.Contains('gaming') | Should -BeTrue
        $proof.gaming | Should -BeNullOrEmpty
    }

    It 'two answers on the head make only the gaming answer null: the review verdict still reads' {
        $answers = New-SfTestAnswers
        Set-SfTestTrusted $answers
        Add-SfTestComment $answers @(
            New-SfTestReview -Id 9000000131 -Gaming 'Gaming: solves the problem'
            New-SfTestReview -Id 9000000132 -Gaming 'Gaming: games the checks')
        $proof = Invoke-SfTestProof $answers
        $proof.review.verdict | Should -BeExactly 'SHIP'
        $proof.gaming | Should -BeNullOrEmpty
    }

    It 'the gaming field comes after testRecord, in the order of the schema' {
        $proof = Invoke-SfTestProof (New-SfTestPassingAnswers)
        $names = @($proof.Keys)
        $names.IndexOf('gaming') | Should -Be ($names.IndexOf('testRecord') + 1)
    }

    It 'from the recorded answers to the guard, with the check on: <What>' -ForEach @(
        @{ What = 'solves the problem on the head allows'; Want = ''
           Gaming = 'Gaming: solves the problem' }
        @{ What = 'games the checks refuses'; Want = 'Gaming answer: the review on commit <head7> says that the fix games the checks.'
           Gaming = 'Gaming: games the checks' }
        @{ What = 'no Gaming line refuses'; Want = 'Gaming answer: the review on commit <head7> has no Gaming line.'
           Gaming = '' }
        @{ What = 'other words are Not known'; Want = 'Gaming answer: Not known. The review gives words outside the two fixed answers.'
           Gaming = 'Gaming: it is fine' }
        @{ What = 'two Gaming lines are Not known'; Want = 'Gaming answer: Not known. The guard could not read the gaming answer.'
           Gaming = "Gaming: solves the problem`nGaming: solves the problem" }
    ) {
        $answers = New-SfTestPassingAnswers
        Set-SfTestGamingOn $answers
        # The passing review, again with the gaming line of this case.
        $pages = $answers[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000001 })
        Add-SfTestComment $answers @(New-SfTestReview -Id 9000000140 -Gaming $Gaming)
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        (@($decision.reasons | ForEach-Object { $_.text }) -join ' | ') | Should -BeExactly $Want.Replace('<head7>', $script:head.Substring(0, 7))
        $decision.decision | Should -Be $(if ($Want) { 'refuse' } else { 'allow' })
    }

    It 'an answer for an older commit refuses, and names both commits' {
        $answers = New-SfTestPassingAnswers
        Set-SfTestGamingOn $answers
        # A SHIP with no Gaming line on the head, and an older review that
        # had one: the reviews on the head decide, so there is no answer.
        $pages = $answers[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000001 })
        Add-SfTestComment $answers @(New-SfTestReview -Id 9000000141 -Commit $script:older -Gaming 'Gaming: solves the problem')
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        $texts = @($decision.reasons | Where-Object { $_.check -eq 'gaming' } | ForEach-Object { $_.text })
        $texts | Should -BeExactly @('Gaming answer: the answer "solves the problem" is for commit {0}, not for the head commit {1}.' -f $script:older.Substring(0, 7), $script:head.Substring(0, 7))
        $decision.decision | Should -Be 'refuse'
    }

    It 'with the check off on main, a review with no Gaming line allows, and gamingCheck on the branch does not switch it on' {
        $answers = New-SfTestPassingAnswers
        Set-SfTestGamingOn $answers -Key $script:keys.settingsHead
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        (@($decision.reasons | ForEach-Object { $_.text }) -join ' | ') | Should -BeNullOrEmpty
        $decision.decision | Should -Be 'allow'
        @($script:calls | Where-Object Key -EQ $script:keys.settingsHead).Count | Should -Be 0
        # The same answers with the check on main refuse for the gaming answer alone.
        Set-SfTestGamingOn $answers
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'gaming:refused'
    }

    It 'with the check on and no review at all, the guard refuses for the gaming answer too' {
        $answers = New-SfTestPassingAnswers
        Set-SfTestGamingOn $answers
        $pages = $answers[$script:keys.comments]; $pages[$pages.Count - 1] = @($pages[$pages.Count - 1] | Where-Object { $_.id -ne 9000000001 })
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        @($decision.reasons | Where-Object { $_.check -eq 'gaming' } | ForEach-Object { $_.text }) | Should -BeExactly @('Gaming answer: the job ticket has no review with a gaming answer.')
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly 'gaming:refused, review:refused'
    }
}

Describe 'the merge proof: the pull request must go to the default branch' {

    It 'gives null for every main proof when the pull request goes to another branch' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.pull].base.ref = 'release-1'
        $proof = Invoke-SfTestProof $answers
        foreach ($field in 'mainHeadCommit', 'mergeBaseCommit', 'mainCiResult', 'settings', 'ciWorkflowPath', 'ciResultJob', 'factoryPaused', 'mergingStoppedForRelease', 'version', 'layer2ScanNeeded') {
            $proof[$field] | Should -BeNullOrEmpty -Because $field
        }
        $proof.headCommit | Should -BeExactly $script:head
    }
}

Describe 'the merge proof: the pause and the release stop on the control issue (SF-MERGE-PROOF-2)' {

    # Each case runs for both labels. Events come after the recorded ones;
    # times are in order unless the case says so. O = an owner, S = another
    # account.
    It '<Field>: <Case>' -ForEach @(
        foreach ($pair in @(@{ Label = 'factory:paused'; Field = 'factoryPaused' }, @{ Label = 'factory:release-stop'; Field = 'mergingStoppedForRelease' })) {
            $l = $pair.Label
            @(
                @{ Case = 'on, set by O'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner')); Want = $true }
                @{ Case = 'on, set by S'; On = $true; Ev = @(@('labeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'on, set by O, then set again by S'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner'), @('labeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'on, set by S, then set again by O'; On = $true; Ev = @(@('labeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Want = $true }
                @{ Case = 'on, with no labeled event'; On = $true; Ev = @(); Want = $null }
                @{ Case = 'on, while the events say O removed it'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $null }
                @{ Case = 'on, set by O with the name in another case'; On = $true; Ev = @(@('labeled', $l.ToUpperInvariant(), 'contoso-owner')); OnName = $l.ToUpperInvariant(); Want = $true }
                @{ Case = 'on, set by an account with no login (a deleted account)'; On = $true; Ev = @(@('labeled', $l, '')); Want = $null }
                @{ Case = 'off, never set'; On = $false; Ev = @(); Want = $false }
                @{ Case = 'off, set and removed by O'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'off, set by O and removed by S'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set and removed by S'; On = $false; Ev = @(@('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $false }
                @{ Case = 'off, set by O, set again by S, removed by S'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set by O, removed by S, set by S, removed by S (the removal stays Not known)'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set by O, removed by S, set by S, with no unlabeled event'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, set and removed by S two times, no owner ever'; On = $false; Ev = @(@('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $false }
                @{ Case = 'off, set by O, removed by S, set by O, removed by O (the owner clears it)'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'off, set by O, with no unlabeled event'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner')); Want = $null }
                @{ Case = 'off, set by S, with no unlabeled event'; On = $false; Ev = @(@('labeled', $l, 'contoso-stranger')); Want = $false }
                # SF-CONTROL-LABEL-REMOVAL-1: a removal that no event explains.
                @{ Case = 'off, the only event is a removal by S'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, the only event is a removal by an account with no login (a deleted account)'; On = $false; Ev = @(@('unlabeled', $l, '')); Want = $null }
                @{ Case = 'off, the only event is a removal by O'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'off, set and removed by O, then removed by S with no event that set it'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, removed by S with no event that set it, then set and removed by S (it stays Not known)'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-stranger'), @('unlabeled', $l, 'contoso-stranger')); Want = $null }
                @{ Case = 'off, removed by S with no event that set it, then set and removed by O (the way out)'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'on, removed by S with no event that set it, then set by O'; On = $true; Ev = @(@('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Want = $true }
                @{ Case = 'off, removed by S, then set and removed by O'; On = $false; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-owner')); Want = $false }
                @{ Case = 'off, set by O and removed by S, listed in the other order'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Times = @('2026-11-29T03:00:00Z', '2026-11-29T02:00:00Z'); Want = $null }
                @{ Case = 'off, set by O and removed by S in one second, in the order of their ids'; On = $false; Ev = @(@('unlabeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Times = @('2026-11-29T02:00:00Z', '2026-11-29T02:00:00Z'); Ids = @(2, 1); Want = $null }
                @{ Case = 'on, set by S then by O, the later one with the lower id: time comes first'; On = $true; Ev = @(@('labeled', $l, 'contoso-stranger'), @('labeled', $l, 'contoso-owner')); Times = @('2026-11-29T02:00:00Z', '2026-11-29T03:00:00Z'); Ids = @(2, 1); Want = $true }
                @{ Case = 'on, removed by S and set again by O in one second, in the order of their ids'; On = $true; Ev = @(@('labeled', $l, 'contoso-owner'), @('unlabeled', $l, 'contoso-stranger')); Times = @('2026-11-29T02:00:00Z', '2026-11-29T02:00:00Z'); Ids = @(2, 1); Want = $true }
            ) | ForEach-Object { $_.Label = $l; $_.Field = $pair.Field; $_ }
        }
    ) {
        $answers = New-SfTestAnswers
        # One event in a case is unrolled by @(): wrap it again.
        if ($Ev.Count -and $Ev[0] -is [string]) { $Ev = @(, $Ev) }
        $events = for ($i = 0; $i -lt $Ev.Count; $i++) {
            $at = if ($Times) { $Times[$i] } else { '2026-11-29T02:0{0}:00Z' -f $i }
            $id = if ($Ids) { 50000000000 + $Ids[$i] } else { 50000000000 + $i }
            $one = New-SfTestEvent -Kind $Ev[$i][0] -Label $Ev[$i][1] -Id $id -Login $(if ($Ev[$i][2]) { $Ev[$i][2] } else { 'x' }) -At $at
            if (-not $Ev[$i][2]) { $one.actor = $null }
            $one
        }
        $name = if ($OnName) { $OnName } else { $Label }
        Set-SfTestControl -Answers $answers -Labels $(if ($On) { @($name) } else { @() }) -Events @($events)
        $proof = Invoke-SfTestProof $answers
        if ($null -eq $Want) { $proof[$Field] | Should -BeNullOrEmpty } else { $proof[$Field] | Should -BeExactly $Want }
        # The other label has no event and is not on: it stays false.
        $other = if ($Field -eq 'factoryPaused') { 'mergingStoppedForRelease' } else { 'factoryPaused' }
        $proof[$other] | Should -BeExactly $false
    }

    It 'the guard refuses with "<Text>" when <Field> is <Value>' -ForEach @(
        @{ Field = 'factoryPaused'; Label = 'factory:paused'; Value = 'set by an owner'; Login = 'contoso-owner'; Want = 'factoryPaused:refused'; Text = 'The factory is paused.' }
        @{ Field = 'mergingStoppedForRelease'; Label = 'factory:release-stop'; Value = 'set by an owner'; Login = 'contoso-owner'; Want = 'releaseStop:refused'; Text = 'Merging stopped for a release. It starts again after the Release press.' }
        @{ Field = 'factoryPaused'; Label = 'factory:paused'; Value = 'set by another account'; Login = 'contoso-stranger'; Want = 'factoryPaused:notKnown'; Text = 'Factory pause: Not known. The guard could not read if the factory is paused.' }
        @{ Field = 'mergingStoppedForRelease'; Label = 'factory:release-stop'; Value = 'set by another account'; Login = 'contoso-stranger'; Want = 'releaseStop:notKnown'; Text = 'Release stop: Not known. The guard could not read if merging stopped for a release.' }
    ) {
        $answers = New-SfTestPassingAnswers
        Set-SfTestControl -Answers $answers -Labels @($Label) -Events @(New-SfTestEvent -Kind labeled -Label $Label -Id 50000000001 -Login $Login)
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        (Get-SfTestReasonKey $decision) -join ', ' | Should -BeExactly $Want
        @($decision.reasons).text | Should -BeExactly $Text
    }

    # SF-CONTROL-LABEL-REMOVAL-1: whole guard answers, for both labels. S is
    # an account that is not an owner, U an event with no
    # performed_via_github_app (the author is Not known).
    It 'the guard on a <Label> that is off, <Case>: <Want>' -ForEach @(
        foreach ($pair in @(@{ Label = 'factory:paused'; Check = 'factoryPaused' }, @{ Label = 'factory:release-stop'; Check = 'releaseStop' })) {
            $refuse = "refuse $($pair.Check):notKnown"
            @(
                @{ Case = 'no event of it'; Ev = @(); Want = 'allow ' }
                @{ Case = 'S set and removed it, and no owner touched it'; Ev = @('S labeled', 'S unlabeled'); Want = 'allow ' }
                @{ Case = 'only a removal by S'; Ev = @('S unlabeled'); Want = $refuse }
                @{ Case = 'a removal by S, and then S set and removed it'; Ev = @('S unlabeled', 'S labeled', 'S unlabeled'); Want = $refuse }
                @{ Case = 'the owner set and removed it, and then only a removal by S'; Ev = @('O labeled', 'O unlabeled', 'S unlabeled'); Want = $refuse }
                @{ Case = 'only a removal by the owner'; Ev = @('O unlabeled'); Want = 'allow ' }
                @{ Case = 'a removal by S, and then the owner set and removed it'; Ev = @('S unlabeled', 'O labeled', 'O unlabeled'); Want = 'allow ' }
                @{ Case = 'only a removal by U'; Ev = @('U unlabeled'); Want = $refuse }
                # Less strict here is the owner's decision (SF-CONTROL-LABEL-AUTHOR-1).
                @{ Case = 'a removal by U, and then the owner set and removed it'; Ev = @('U unlabeled', 'O labeled', 'O unlabeled'); Want = $refuse }
            ) | ForEach-Object { $_.Label = $pair.Label; $_ }
        }
    ) {
        $answers = New-SfTestPassingAnswers
        $n = 0
        $events = @(foreach ($line in $Ev) {
                $n++
                $by, $kind = $line.Split(' ')
                $e = New-SfTestEvent -Kind $kind -Label $Label -Id (50000000000 + $n) -Login $(if ($by -ceq 'S') { 'contoso-stranger' } else { 'contoso-owner' }) -At ('2026-11-29T02:0{0}:00Z' -f $n)
                if ($by -ceq 'U') { $e.Remove('performed_via_github_app') }
                $e
            })
        Set-SfTestControl -Answers $answers -Labels @() -Events $events
        $decision = Invoke-SfTestGuardOn (Invoke-SfTestProof $answers)
        "$($decision.decision) $((Get-SfTestReasonKey $decision) -join ', ')" | Should -BeExactly $Want
    }

    It 'counts only the owners that main''s settings name' {
        $answers = New-SfTestAnswers
        $settings = Get-SfTestSettings $answers
        $settings.owners = @('contoso-deputy')
        Set-SfTestSettings -Answers $answers -Settings $settings
        Set-SfTestControl -Answers $answers -Labels @('factory:paused') -Events @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001 -Login 'contoso-owner')
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty
        $settings.owners = @('contoso-deputy', 'contoso-owner')
        Set-SfTestSettings -Answers $answers -Settings $settings
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeExactly $true
    }

    It 'counts an owner''s write only when no GitHub App made it (SF-OWNER-LABEL-APP-1): <Case>' -ForEach @(
        @{ Case = 'on, set by the owner through the claude app'; On = $true; Ev = @(@('labeled', 'contoso-owner', 'claude')); Want = $null }
        @{ Case = 'off, set by the owner, removed by the owner through the claude app'; On = $false; Ev = @(@('labeled', 'contoso-owner', ''), @('unlabeled', 'contoso-owner', 'claude')); Want = $null }
        @{ Case = 'off, set by the owner through the app, removed by the owner through the app'; On = $false; Ev = @(@('labeled', 'contoso-owner', 'claude'), @('unlabeled', 'contoso-owner', 'claude')); Want = $false }
        @{ Case = 'off, removed through the app, then set and removed by the owner directly'; On = $false; Ev = @(@('labeled', 'contoso-owner', ''), @('unlabeled', 'contoso-owner', 'claude'), @('labeled', 'contoso-owner', ''), @('unlabeled', 'contoso-owner', '')); Want = $false }
    ) {
        $answers = New-SfTestAnswers
        if ($Ev.Count -and $Ev[0] -is [string]) { $Ev = @(, $Ev) }
        $events = for ($i = 0; $i -lt $Ev.Count; $i++) {
            New-SfTestEvent -Kind $Ev[$i][0] -Label 'factory:paused' -Id (50000000000 + $i) -Login $Ev[$i][1] -At ('2026-11-29T02:0{0}:00Z' -f $i) -App $Ev[$i][2]
        }
        Set-SfTestControl -Answers $answers -Labels $(if ($On) { @('factory:paused') } else { @() }) -Events @($events)
        $proof = Invoke-SfTestProof $answers
        if ($null -eq $Want) { $proof.factoryPaused | Should -BeNullOrEmpty } else { $proof.factoryPaused | Should -BeExactly $Want }
    }

    It 'gives null when an event of the label has no performed_via_github_app field, which every recorded event has' {
        $control = ConvertFrom-Json -InputObject $script:controlText -AsHashtable
        foreach ($e in $control.controlIssue.events[0]) { $e.Contains('performed_via_github_app') | Should -BeTrue }
        $answers = New-SfTestAnswers
        $odd = New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001
        $odd.Remove('performed_via_github_app')
        Set-SfTestControl -Answers $answers -Labels @('factory:paused') -Events @(, $odd)
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        $proof.mergingStoppedForRelease | Should -BeExactly $false
    }

    It 'gives null, not off, when the label is gone and an event of it has no performed_via_github_app field (SF-OWNER-LABEL-RULE-1)' {
        $answers = New-SfTestAnswers
        $set = New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001
        $gone = New-SfTestEvent -Kind unlabeled -Label 'factory:paused' -Id 50000000002
        $set.Remove('performed_via_github_app')
        Set-SfTestControl -Answers $answers -Labels @() -Events @($set, $gone)
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty
    }

    It 'compares the owner login with its case' {
        $answers = New-SfTestAnswers
        Set-SfTestControl -Answers $answers -Labels @('factory:paused') -Events @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001 -Login 'Contoso-Owner')
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty
    }

    It 'reads the control issue that main''s settings name, and no control issue when they name none' {
        $answers = New-SfTestAnswers
        $null = Invoke-SfTestProof $answers
        @($script:calls | Where-Object Key -EQ $script:keys.controlEvents).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.controlLabels).Count | Should -Be 1

        $settings = Get-SfTestSettings $answers
        $settings.controlIssue = $null
        Set-SfTestSettings -Answers $answers -Settings $settings
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        $proof.mergingStoppedForRelease | Should -BeNullOrEmpty
        @($script:calls | Where-Object { $_.Key -like "$script:repo/issues/8/*" }).Count | Should -Be 0

        $settings.controlIssue = 9
        Set-SfTestSettings -Answers $answers -Settings $settings
        $answers["$script:repo/issues/9/labels?per_page=100"] = @(, @(@{ name = 'factory:paused'; color = 'b60205' }))
        $answers["$script:repo/issues/9/events?per_page=100"] = @(, @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001))
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeExactly $true
        @($script:calls | Where-Object { $_.Key -like "$script:repo/issues/8/*" }).Count | Should -Be 0
    }

    It 'gives null for both when the control issue answer is for another issue than main''s settings name' {
        $answers = InModuleScope SoftwareFactory -Parameters @{ rec = (New-SfTestAnswers) } {
            param($rec)
            $script:rec = $rec
            Mock Invoke-SfGitHubRest {
                $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
                $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
                if (-not $script:rec.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
                if ($Paginate) { return @(foreach ($page in $script:rec[$key]) { foreach ($item in @($page)) { $item } }) }
                $script:rec[$key]
            }
            Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 16
        }
        $answers.controlIssue | Should -Be 8
        $good = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        $good.factoryPaused | Should -BeExactly $false
        $answers.controlIssue = 9
        $bad = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        $bad.factoryPaused | Should -BeNullOrEmpty
        $bad.mergingStoppedForRelease | Should -BeNullOrEmpty
    }

    It 'reads the events from every page: an owner''s label on page 1 removed by another account on page 2 is Not known' {
        $answers = New-SfTestAnswers
        Set-SfTestControl -Answers $answers -Labels @() -Events @(New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001)
        $answers[$script:keys.controlEvents] = @($answers[$script:keys.controlEvents]) + @(, @(New-SfTestEvent -Kind unlabeled -Label 'factory:paused' -Id 50000000002 -Login 'contoso-stranger' -At '2026-11-29T03:00:00Z'))
        @($answers[$script:keys.controlEvents]).Count | Should -Be 2 -Because 'the planted second page must apply'
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty
    }

    It 'gives null when an event is not in GitHub''s shape: <Case>' -ForEach @(
        # An event that could be of either label makes both Not known; an
        # event of factory:paused makes only the pause Not known.
        @{ Case = 'an event that is not an object'; Change = { param($e) 'labeled' }; Both = $true }
        @{ Case = 'a labeled event with no label name'; Change = { param($e) $e.label = $null; $e }; Both = $true }
        @{ Case = 'an event with no kind'; Change = { param($e) $e.Remove('event'); $e }; Both = $true }
        @{ Case = 'a labeled event of the pause with no time'; Change = { param($e) $e.Remove('created_at'); $e }; Both = $false }
        @{ Case = 'a labeled event of the pause with a time that is not a time'; Change = { param($e) $e.created_at = 'soon'; $e }; Both = $false }
        @{ Case = 'a labeled event of the pause with no id'; Change = { param($e) $e.id = 'x'; $e }; Both = $false }
    ) {
        $answers = New-SfTestAnswers
        $bad = & $Change (New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000001)
        Set-SfTestControl -Answers $answers -Labels @() -Events @(, $bad)
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        if ($Both) { $proof.mergingStoppedForRelease | Should -BeNullOrEmpty } else { $proof.mergingStoppedForRelease | Should -BeExactly $false }
    }

    It 'reads a time given as text in GitHub''s form, as a time' {
        $answers = New-SfTestAnswers
        $first = New-SfTestEvent -Kind labeled -Label 'factory:paused' -Id 50000000002 -At '2026-11-29T02:00:00Z'
        $later = New-SfTestEvent -Kind unlabeled -Label 'factory:paused' -Id 50000000001 -Login 'contoso-stranger' -At '2026-11-29T03:00:00Z'
        $first.created_at = '2026-11-29T02:00:00Z'
        $later.created_at = '2026-11-29T03:00:00Z'
        Set-SfTestControl -Answers $answers -Labels @() -Events @($first, $later)
        (Invoke-SfTestProof $answers).factoryPaused | Should -BeNullOrEmpty -Because 'the later removal by another account must be read as later, whatever the ids say'
    }

    It 'gives null for both when a label of the control issue has no name' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.controlLabels] = @(, @(@{ color = 'b60205' }))
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeNullOrEmpty
        $proof.mergingStoppedForRelease | Should -BeNullOrEmpty
    }

    It 'reads the recorded events of the sandbox: two labels set two times, neither of them a factory label' {
        # The recorded issue has probe:lock-a and probe:lock-b on it. Named
        # as the control labels, both are on and set by the recorded owner.
        $answers = New-SfTestAnswers
        $control = ConvertFrom-Json -InputObject $script:controlText -AsHashtable
        @($control.controlIssue.events[0] | Where-Object { $_.event -eq 'labeled' }).Count | Should -Be 4
        foreach ($page in $answers[$script:keys.controlEvents]) { foreach ($e in $page) { if ($e.label) { $e.label.name = $e.label.name -replace '^probe:lock-a$', 'factory:paused' -replace '^probe:lock-b$', 'factory:release-stop' } } }
        $answers[$script:keys.controlLabels] = @(, @(@{ name = 'factory:paused' }, @{ name = 'factory:release-stop' }))
        $proof = Invoke-SfTestProof $answers
        $proof.factoryPaused | Should -BeExactly $true
        $proof.mergingStoppedForRelease | Should -BeExactly $true
    }
}

Describe 'the merge proof: the version of the item (SF-MERGE-PROOF-2)' {

    It 'reads the job ticket, then the item file it names at the head of main, never at the head commit' {
        $null = Invoke-SfTestProof (New-SfTestAnswers)
        @($script:calls | Where-Object Key -EQ $script:keys.jobIssue).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.itemFile).Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ ('{0}/contents/{1}?ref={2}' -f $script:repo, $script:itemPath, $script:head)).Count | Should -Be 0
    }

    It 'gives <Want> for an item file with <Case>' -ForEach @(
        @{ Case = 'the version in work'; Text = "# X-1: x`n`n> **Version** | 1.1.2 |`n"; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'a later version'; Text = "# X-1: x`n`n> **Version** | 1.2.0 |`n"; Want = '{"hasVersion":true,"itemVersion":"1.2.0","versionInWork":"1.1.2"}' }
        @{ Case = 'a version line with CRLF and spaces'; Text = "# X-1: x`r`n`r`n> **Version** |  1.1.2  |  `r`n"; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'no version line'; Text = "# X-1: x`n`n**OPEN.**`n"; Want = '{"hasVersion":false}' }
        @{ Case = 'a version line only inside a fenced block'; Text = "# X-1: x`n`n``````markdown`n> **Version** | 9.9.9 |`n```````n"; Want = '{"hasVersion":false}' }
        @{ Case = 'a fenced example and a real version line'; Text = "# X-1: x`n`n``````markdown`n> **Version** | 9.9.9 |`n```````n`n> **Version** | 1.1.2 |`n"; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'two version lines'; Text = "> **Version** | 1.1.2 |`n> **Version** | 1.2.0 |`n"; Want = 'null' }
        @{ Case = 'the same version line two times'; Text = "> **Version** | 1.1.2 |`n> **Version** | 1.1.2 |`n"; Want = 'null' }
        @{ Case = 'a version that is not x.y.z'; Text = "> **Version** | 1.2 |`n"; Want = 'null' }
        @{ Case = 'the word none as the version'; Text = "> **Version** | none |`n"; Want = 'null' }
        @{ Case = 'an empty version'; Text = "> **Version** |  |`n"; Want = 'null' }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestItemText -Answers $answers -Text $Text
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly $Want
    }

    It 'the guard <Outcome> an item of version <Item> while the factory works on <InWork>' -ForEach @(
        @{ Item = '1.1.2'; InWork = '1.1.2'; Outcome = 'allows'; Want = '' }
        @{ Item = '1.2.0'; InWork = '1.1.2'; Outcome = 'refuses'; Want = 'version:refused' }
        # SF-GUARD-VERSION-NONE-1 gives this case its own refusal sentence.
        @{ Item = '1.2.0'; InWork = $null; Outcome = 'refuses as Not known'; Want = 'version:notKnown' }
    ) {
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.versionInWork = $InWork
        Set-SfTestSettings -Answers $answers -Settings $settings
        Set-SfTestItemText -Answers $answers -Text "# X-1: x`n`n> **Version** | $Item |`n"
        $proof = Invoke-SfTestProof $answers
        $proof.version.versionInWork | Should -Be $InWork
        (Get-SfTestReasonKey (Invoke-SfTestGuardOn $proof)) -join ', ' | Should -BeExactly $Want
    }

    It 'gives no version, and the guard allows, for an item with no version while no version is in work' {
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.versionInWork = $null
        Set-SfTestSettings -Answers $answers -Settings $settings
        $proof = Invoke-SfTestProof $answers
        (ConvertTo-Json $proof.version -Compress) | Should -BeExactly '{"hasVersion":false}'
        (Invoke-SfTestGuardOn $proof).decision | Should -Be 'allow'
    }

    It 'gives the version, and the guard allows, when the pull request changes only the item file (one changed file)' {
        # Found by the SF-MERGE-COMMAND-1 sandbox proof (factory-sandbox pull
        # request 34): a list of one changed file was unrolled to the file
        # itself on its way to the version reader, which then read "the pull
        # request does not change the item file", and the version was Not known.
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.versionInWork = $null
        Set-SfTestSettings -Answers $answers -Settings $settings
        $answers[$script:keys.files][0] = @(@($answers[$script:keys.files][0]) | Where-Object { $_.filename -ceq $script:itemPath })
        @($answers[$script:keys.files][0]).Count | Should -Be 1
        $answers[$script:keys.pull].changed_files = 1
        $proof = Invoke-SfTestProof $answers
        @($proof.changedFiles).Count | Should -Be 1
        (ConvertTo-Json $proof.version -Compress) | Should -BeExactly '{"hasVersion":false}'
        (Invoke-SfTestGuardOn $proof).decision | Should -Be 'allow'
    }

    It 'gives a null version, and reads no item file, when the job ticket text <Case>' -ForEach @(
        @{ Case = 'names no item file'; Body = 'Job ticket for **X-1**.' }
        @{ Case = 'names two item files'; Body = 'The item file is `docs/backlog/x-1-a.md`. See also `docs/backlog/x-2-b.md`.' }
        @{ Case = 'is empty'; Body = $null }
        @{ Case = 'names a file in a folder under docs/backlog'; Body = 'The item file is `docs/backlog/old/x-1-a.md`.' }
        @{ Case = 'names a docs/backlog folder inside another folder'; Body = 'The item file is `other/docs/backlog/x-1-a.md`.' }
        @{ Case = 'names a file whose name goes on after .md'; Body = 'The item file is `docs/backlog/x-1-a.md.bak`.' }
    ) {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = $Body
        $proof = Invoke-SfTestProof $answers
        $proof.version | Should -BeNullOrEmpty
        @($script:calls | Where-Object { $_.Key -like "*/contents/docs/backlog/*" }).Count | Should -Be 0
    }

    It 'reads one item file when the job ticket names the same file two times' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = "Item: ``$script:itemPath``. The item file is the spec: $script:itemPath."
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly '{"hasVersion":false}'
    }

    It 'reads the item file a sentence names with a full stop after it' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = "The item file is the spec: $script:itemPath."
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly '{"hasVersion":false}'
    }

    It 'gives a null version when the item file answer is for another path than the job ticket names' {
        $answers = InModuleScope SoftwareFactory -Parameters @{ rec = (New-SfTestAnswers); k = $script:keys } {
            param($rec, $k)
            $script:rec = $rec
            Mock Invoke-SfGitHubRest {
                $queryText = @($Query.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Query[$_] }) -join '&'
                $key = if ($queryText) { "${Path}?$queryText" } else { $Path }
                if (-not $script:rec.Contains($key)) { throw "GitHub answered HTTP 404 for $Method $Path." }
                if ($Paginate) { return @(foreach ($page in $script:rec[$key]) { foreach ($item in @($page)) { $item } }) }
                $script:rec[$key]
            }
            Read-SfMergeProofAnswer -Repository 'contoso/factory-sandbox' -PullRequest 16 -JobIssue 16
        }
        $answers.itemFile.path | Should -BeExactly $script:itemPath
        $good = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        (ConvertTo-Json $good.version -Compress) | Should -BeExactly '{"hasVersion":false}'
        $answers.itemFile.path = 'docs/backlog/x-9-other.md'
        $bad = InModuleScope SoftwareFactory -Parameters @{ a = $answers } { param($a) New-SfMergeProof -Answers $a }
        $bad.version | Should -BeNullOrEmpty
    }

    It 'gives <Want> when the pull request <Case> the item file the job ticket names (SF-JOB-TICKET-ITEM-PATH-1)' -ForEach @(
        @{ Case = 'changes'; Status = 'modified'; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'adds'; Status = 'added'; Want = '{"hasVersion":true,"itemVersion":"1.1.2","versionInWork":"1.1.2"}' }
        @{ Case = 'renames'; Status = 'renamed'; Want = 'null' }
        @{ Case = 'removes'; Status = 'removed'; Want = 'null' }
        @{ Case = 'does not change'; Status = $null; Want = 'null' }
    ) {
        $answers = New-SfTestAnswers
        Set-SfTestItemText -Answers $answers -Text "# X-1: x`n`n> **Version** | 1.1.2 |`n"
        $entry = @($answers[$script:keys.files][0] | Where-Object { $_.filename -eq $script:itemPath })
        $entry.Count | Should -Be 1 -Because 'the recorded pull request changes its item file'
        if ($Status) { $entry[0].status = $Status } else { $entry[0].filename = 'docs/backlog/x-9-other.md' }
        (ConvertTo-Json (Invoke-SfTestProof $answers).version -Compress) | Should -BeExactly $Want
    }

    It 'gives a null version when the job ticket text was edited to name an item file the pull request does not change' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.jobIssue].body = 'The item file is the spec: `docs/backlog/x-9-other.md`.'
        $answers["$script:repo/contents/docs/backlog/x-9-other.md?ref=$script:mainHead"] = New-SfTestContent -Path 'docs/backlog/x-9-other.md' -Text "# X-9: x`n"
        (Invoke-SfTestProof $answers).version | Should -BeNullOrEmpty
    }

    It 'gives a null version when the list of changed files is not whole' {
        $answers = New-SfTestAnswers
        Set-SfTestItemText -Answers $answers -Text "# X-1: x`n`n> **Version** | 1.1.2 |`n"
        $answers[$script:keys.pull].changed_files = 4
        $proof = Invoke-SfTestProof $answers
        $proof.changedFiles | Should -BeNullOrEmpty
        $proof.version | Should -BeNullOrEmpty
    }

    It 'gives a null version when main does not hold the item file' {
        $answers = New-SfTestAnswers
        $answers.Remove($script:keys.itemFile)
        (Invoke-SfTestProof $answers).version | Should -BeNullOrEmpty
    }

    It 'reads the item file of the job ticket it is given' {
        $answers = New-SfTestAnswers
        $answers["$script:repo/issues/15"] = $answers[$script:keys.jobIssue]
        $answers.Remove($script:keys.jobIssue)
        $null = Invoke-SfTestProof $answers -JobIssue 15
        @($script:calls | Where-Object Key -EQ "$script:repo/issues/15").Count | Should -Be 1
        @($script:calls | Where-Object Key -EQ $script:keys.itemFile).Count | Should -Be 1
    }
}

Describe 'the merge proof: the layer-2 scan need is a rule on the changed paths (SF-MERGE-PROOF-2)' {

    It 'gives <Want> when main''s layer-2 scan paths are <Paths>' -ForEach @(
        @{ Paths = @('src/**'); Want = $true }
        @{ Paths = @('infra/**'); Want = $false }
        @{ Paths = @(); Want = $false }
        @{ Paths = @('docs/backlog/*.md'); Want = $true }
    ) {
        $answers = New-SfTestAnswers
        $settings = Get-SfTestSettings $answers
        $settings.risk.layer2ScanPaths = @($Paths)
        Set-SfTestSettings -Answers $answers -Settings $settings
        (Invoke-SfTestProof $answers).layer2ScanNeeded | Should -BeExactly $Want
    }

    It 'gives true for the old path of a renamed file, and the guard asks for the scan record' {
        $answers = New-SfTestPassingAnswers
        $settings = Get-SfTestSettings $answers
        $settings.risk.layer2ScanPaths = @('legacy/**')
        Set-SfTestSettings -Answers $answers -Settings $settings
        $answers[$script:keys.files][0][1].previous_filename = 'legacy/Format-SbDuration.ps1'
        $proof = Invoke-SfTestProof $answers
        $proof.layer2ScanNeeded | Should -BeExactly $true
        $decision = Invoke-SfTestGuardOn $proof
        @($decision.reasons | Where-Object check -EQ 'layer2Scan').text | Should -BeExactly 'Layer-2 scan: the job needs a layer-2 scan, and no scan record is on record.'
    }

    It 'gives null when the pull request changes no file' {
        $answers = New-SfTestAnswers
        $answers[$script:keys.files] = @(, @())
        $answers[$script:keys.pull].changed_files = 0
        $proof = Invoke-SfTestProof $answers
        @($proof.changedFiles).Count | Should -Be 0
        $proof.layer2ScanNeeded | Should -BeNullOrEmpty
    }
}
