# The merge proof writer (SF-MERGE-PROOF-1; design section 5, How the
# coordinator builds the merge proof). Pure: it takes the answers the boundary
# read (Read-SfMergeProofAnswer) and gives the document in the shape of
# schemas/merge-proof.schema.json (version 9). No external call (CLAUDE.md
# hard rule 2).
#
# It writes facts, never decisions: which CI result runs count, and whether a
# record is trusted for the merge, is the guard's to decide (hard rule 12).
# The one filter here is the record reader's: it reads only comments whose
# login and GitHub App main's settings trust, as the lock reader does, so a
# comment anybody can write on a public repository cannot make a record Not
# known.
#
# Unknown is its own answer (hard rule 13): an answer that is $null, or that
# is not in the shape GitHub gives, makes each field that needs it null. A
# list that the boundary could not read whole is $null, never a part.

function Test-SfMergeProofCommit {
    <# True when the value is a full commit id in lower case (the schema's form). #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Value)
    ($Value -is [string]) -and ($Value -cmatch '^[0-9a-f]{40}$')
}

function Get-SfMergeProofValue {
    <# One value at a path of keys in nested hashtables, or $null when any step is missing. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Object, [Parameter(Mandatory)][string[]]$Keys)
    $node = $Object
    foreach ($key in $Keys) {
        if ($node -isnot [System.Collections.IDictionary] -or -not $node.Contains($key)) { return $null }
        $node = $node[$key]
    }
    , $node
}

function Test-SfMergeProofWholeNumber {
    <# True when the value is a whole number as GitHub's JSON gives it ([int] or [long]) and at least -Minimum. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Value, [long]$Minimum = 1)
    (($Value -is [int]) -or ($Value -is [long])) -and $Value -ge $Minimum
}

function Get-SfCiResultJobList {
    <#
        The one reader of CI result (SF-CI-RESULT-READ-1; design section 5,
        How the factory reads CI result), which the merge proof
        (ConvertTo-SfMergeProofCiRun) and the coordinator's job reader
        (ConvertTo-SfJobCiRun) both read through.

        -WorkflowRuns is GitHub's list of the workflow runs of one commit.
        -RunJobs holds, for the id of each run (as text), GitHub's list of the
        jobs of the newest attempt of that run (Get-SfMergeProofRunJobs).

        Gives workflowRuns (every workflow run: commit, workflowPath, status,
        conclusion) and runs (every job named CI result of those runs:
        commit, status, conclusion, the workflow file (path) of its run, the
        event of its run, the job's html_url as link, or $null, and
        completedAt, GitHub's completed_at as it is, which only the app
        reads: SF-APP-ONE-JOB-1).

        Gives $null when either is not readable: a run or a job not in
        GitHub's shape, a run with no jobs list, or a job that does not agree
        with its run (another run id, another commit or another attempt: a
        re-run that started between the two reads). A list that does not
        belong to its run is not readable, so every job is checked, not only
        the CI result job.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$WorkflowRuns, [Parameter()][AllowNull()][object]$RunJobs)
    if ($WorkflowRuns -isnot [System.Collections.IList] -or $RunJobs -isnot [System.Collections.IDictionary]) { return $null }

    $workflowRunList = [System.Collections.Generic.List[object]]::new()
    $runs = [System.Collections.Generic.List[object]]::new()
    foreach ($run in $WorkflowRuns) {
        if ($run -isnot [System.Collections.IDictionary]) { return $null }
        # Every workflow run of the commit, with its file and its result: the
        # guard needs each run of the CI workflow to pass, not only its CI
        # result job (SF-MERGE-PROOF-1 review).
        $runCommit = $run['head_sha']; $runStatus = $run['status']; $runConclusion = $run['conclusion']
        if (-not (Test-SfMergeProofCommit $runCommit)) { return $null }
        if ($runStatus -isnot [string] -or -not $runStatus) { return $null }
        if ($null -ne $runConclusion -and $runConclusion -isnot [string]) { return $null }
        $path = if ($run['path'] -is [string] -and $run['path']) { $run['path'] } else { $null }
        $workflowRunList.Add([ordered]@{ commit = $runCommit; workflowPath = $path; status = $runStatus; conclusion = $runConclusion })
        $runEvent = if ($run['event'] -is [string] -and $run['event']) { $run['event'] } else { $null }

        # The jobs of this run: its id names the list, and its attempt binds
        # each job to the run's newest attempt.
        $runId = $run['id']
        $attempt = $run['run_attempt']
        if (-not (Test-SfMergeProofWholeNumber $runId) -or -not (Test-SfMergeProofWholeNumber $attempt)) { return $null }
        $key = [string]$runId
        if (-not $RunJobs.Contains($key) -or $RunJobs[$key] -isnot [System.Collections.IList]) { return $null }
        foreach ($job in $RunJobs[$key]) {
            if ($job -isnot [System.Collections.IDictionary]) { return $null }
            $jobRun = $job['run_id']; $jobAttempt = $job['run_attempt']
            if (-not (Test-SfMergeProofWholeNumber $jobRun) -or $jobRun -ne $runId) { return $null }
            if (-not (Test-SfSameText $job['head_sha'] $runCommit)) { return $null }
            if (-not (Test-SfMergeProofWholeNumber $jobAttempt) -or $jobAttempt -ne $attempt) { return $null }
            # A job with another name is left out, never read as CI result.
            if (-not (Test-SfSameText $job['name'] 'CI result')) { continue }
            $status = $job['status']
            $conclusion = $job['conclusion']
            if ($status -isnot [string] -or -not $status) { return $null }
            if ($null -ne $conclusion -and $conclusion -isnot [string]) { return $null }
            $link = if ($job['html_url'] -is [string] -and $job['html_url']) { $job['html_url'] } else { $null }
            $runs.Add([ordered]@{ commit = $runCommit; status = $status; conclusion = $conclusion; workflowPath = $path; event = $runEvent; link = $link; completedAt = $job['completed_at'] })
        }
    }
    [ordered]@{ runs = $runs.ToArray(); workflowRuns = $workflowRunList.ToArray() }
}

function ConvertTo-SfMergeProofCiRun {
    <#
        The CI result runs of one commit as the proof's ciRuns, from
        Get-SfCiResultJobList: every workflow run of the commit
        (workflowRuns), and every job named CI result of those runs (runs),
        each with its commit, status, conclusion and the workflow file of
        its run. $null when the reader gives $null. Only GitHub Actions
        makes a workflow job, so a run has no GitHub App field (merge proof
        version 5, SF-CI-RESULT-READ-1).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$WorkflowRuns, [Parameter()][AllowNull()][object]$RunJobs)
    $read = Get-SfCiResultJobList -WorkflowRuns $WorkflowRuns -RunJobs $RunJobs
    if ($null -eq $read) { return $null }
    $runs = @(foreach ($run in $read.runs) { [ordered]@{ commit = $run.commit; status = $run.status; conclusion = $run.conclusion; workflowPath = $run.workflowPath } })
    [ordered]@{ runs = $runs; workflowRuns = $read.workflowRuns }
}

function Get-SfMergeProofCiWorkflow {
    <#
        The CI workflow on main, from one read of each file (its tree,
        Get-SfCiResultJobState): Path and NotRead.
        - Path: the one workflow file that has a job named CI result. $null
          when the files are not readable, when a file has a shape the reader
          does not know (it could hold the job), or when no file or more than
          one file has the job.
        - NotRead: the path of each file that the factory cannot read, so
          that it could hold the job unseen. The guard's reason names them
          (SF-CI-RESULT-STEP-1). $null when GitHub did not give the files.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$WorkflowFiles, [Parameter()][AllowNull()][object]$Known)
    $answer = { param($path, $notRead) [pscustomobject]@{ Path = $path; NotRead = $notRead } }
    if ($WorkflowFiles -isnot [System.Collections.IList]) { return (& $answer $null $null) }
    $withJob = [System.Collections.Generic.List[string]]::new()
    $notRead = [System.Collections.Generic.List[string]]::new()
    foreach ($file in $WorkflowFiles) {
        if ($file -isnot [System.Collections.IDictionary] -or $file['path'] -isnot [string] -or $file['text'] -isnot [string]) { return (& $answer $null $null) }
        $found = Find-SfCiResultJob -Tree (Read-SfWorkflowText -Text $file['text'] -Known $Known).Tree
        if (-not $found.Known) { $notRead.Add($file['path']) }
        elseif ($found.Jobs.Count) { $withJob.Add($file['path']) }
    }
    $path = if ($withJob.Count -eq 1 -and -not $notRead.Count) { $withJob[0] } else { $null }
    & $answer $path $notRead.ToArray()
}

function Get-SfMergeProofCiResultJob {
    <#
        The CI result job of the CI workflow as the head commit holds it, by
        the bootstrap's own rule (Get-SfCiResultJobState):
        - $null when the file was not read;
        - found $null when the file is there and its text is not clear: a
          shape the reader does not know, a key two times, or two jobs named
          CI result (SF-CI-RESULT-STEP-1);
        - found $false when the file or the job is not there;
        - otherwise found $true, with missingNeeds (each other job it does not
          need; SF-CI-RESULT-NEEDS-1), hasAlways, continueOnError (each job of
          the workflow that has it, or $null when that is not known;
          SF-CI-CONTINUE-ON-ERROR-1) and differences (what differs from the
          factory's own job; SF-CI-RESULT-STEP-1).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$File, [Parameter(Mandatory)][string]$Path, [Parameter()][AllowNull()][object]$Known)
    if ($File -isnot [System.Collections.IDictionary] -or $File['found'] -isnot [bool]) { return $null }
    if (-not $File['found']) { return [ordered]@{ found = $false } }
    if ($File['text'] -isnot [string]) { return $null }
    $text = Read-SfWorkflowText -Text $File['text'] -Known $Known
    $state = Get-SfCiResultJobState -Path $Path -Read $text.Read -Tree $text.Tree
    if (-not $state.Known -or $state.Count -gt 1) { return [ordered]@{ found = $null } }
    if ($state.Count -eq 0) { return [ordered]@{ found = $false } }
    [ordered]@{ found = $true; missingNeeds = @($state.Missing); hasAlways = [bool]$state.HasAlways; continueOnError = $state.ContinueOnError; differences = @($state.Differences) }
}

function ConvertTo-SfMergeProofChangedFile {
    <#
        Every changed file as { path, previousPath } (previousPath only for a
        renamed file, from GitHub's previous_filename). $null when the list is
        not readable, a file has no name, or the count is not the count the
        pull request gives: a list cut short (GitHub's documentation says the
        list stops at 3000 files; not verified in the sandbox) or a read that
        stopped early must never look complete. The check does not depend on
        that limit, and a list cut
        short must never look complete.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Files, [Parameter()][AllowNull()][object]$ExpectedCount)
    if ($Files -isnot [System.Collections.IList]) { return $null }
    if (($ExpectedCount -isnot [int] -and $ExpectedCount -isnot [long]) -or $ExpectedCount -ne $Files.Count) { return $null }
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($file in $Files) {
        if ($file -isnot [System.Collections.IDictionary] -or $file['filename'] -isnot [string] -or -not $file['filename']) { return $null }
        $entry = [ordered]@{ path = $file['filename'] }
        if ($file.Contains('previous_filename') -and $null -ne $file['previous_filename']) {
            if ($file['previous_filename'] -isnot [string] -or -not $file['previous_filename']) { return $null }
            $entry['previousPath'] = $file['previous_filename']
        }
        $out.Add($entry)
    }
    , $out.ToArray()
}

function Get-SfMergeProofRecord {
    <#
        One record of the merge proof (review, securityPass, layer2Scan or
        testRecord), in the schema's shape: found, verdict, commit and
        source, and for a test record baseCommit too
        (SF-FAIL-BEFORE-PASS-AFTER-1). The record comes from Get-SfJobRecord,
        the one reader of record comments, which the coordinator's job reader
        also uses (SF-STEP-INPUT-1). $null when that reader gives $null.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Comments,
        [Parameter()][AllowNull()][object]$TrustedSources,
        [Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer', 'layer2ScanRecord', 'testRecord')][string]$Kind,
        [Parameter(Mandatory)][string]$HeadCommit
    )
    $chosen = Get-SfJobRecord -Comments $Comments -TrustedSources $TrustedSources -Kind $Kind -HeadCommit $HeadCommit
    if ($null -eq $chosen) { return $null }
    if (-not $chosen['found']) { return [ordered]@{ found = $false } }
    $record = [ordered]@{
        found   = $true
        verdict = $chosen['verdict']
        commit  = $chosen['commit']
    }
    if ($Kind -ceq 'testRecord') { $record['baseCommit'] = $chosen['base'] }
    $record['source'] = [ordered]@{ kind = $Kind; login = $chosen['login']; performedViaGitHubApp = $(if ($chosen['app']) { $chosen['app'] } else { $null }) }
    $record
}

function Get-SfMergeProofGaming {
    <#
        The gaming answer of the merge proof (SF-GAMING-REVIEW-1; design
        section 5, The gaming answer), in the schema's shape: found false,
        or found, answer, commit and source. It is one line of the review
        record, so it comes from Get-SfJobRecord of the kind reviewer: the
        same trusted comment, the same commit, the same rules.
        - $null when the review record is $null, or when the gaming answer
          of the chosen review is not readable (two Gaming lines, or reviews
          on the head that do not give one answer);
        - found false when there is no review record;
        - answer $null when the review has no Gaming line.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Comments,
        [Parameter()][AllowNull()][object]$TrustedSources,
        [Parameter(Mandatory)][string]$HeadCommit
    )
    $chosen = Get-SfJobRecord -Comments $Comments -TrustedSources $TrustedSources -Kind reviewer -HeadCommit $HeadCommit
    if ($null -eq $chosen) { return $null }
    if (-not $chosen['found']) { return [ordered]@{ found = $false } }
    if ($chosen['gamingKnown'] -ne $true) { return $null }
    [ordered]@{
        found  = $true
        answer = $chosen['gaming']
        commit = $chosen['commit']
        source = [ordered]@{ kind = 'reviewer'; login = $chosen['login']; performedViaGitHubApp = $(if ($chosen['app']) { $chosen['app'] } else { $null }) }
    }
}

function Get-SfJobRecord {
    <#
        One record (a review, a security pass, a layer-2 scan record or a
        test record) from the job ticket's comments, in the form design
        section 5 gives: the first line is "Verdict: <verdict>", and one
        line is
        <!-- software-factory:record kind=<kind> commit=<commit id> -->.
        The record line of a test record names the base commit too
        (SF-FAIL-BEFORE-PASS-AFTER-1):
        <!-- software-factory:record kind=testRecord commit=<commit id> base=<commit id> -->.
        The one reader of record comments: the merge proof
        (Get-SfMergeProofRecord) and the coordinator's job reader
        (Get-SfJobVerdicts, SF-STEP-INPUT-1) both read through it.

        Only comments whose login and GitHub App match a trusted source of
        this kind in main's settings are read (Test-SfTrustedCommentAuthor).
        Of those with a record line of this kind:
        - one that is not readable (no verdict first line, two record lines,
          an edit after it was made: updated_at is not created_at, a test
          record with no base, or a record of another kind with a base)
          makes the record $null;
        - the records on the head commit count: if they do not give one
          verdict, $null; else the newest (by comment id);
        - with none on the head, the newest record goes in, for its own
          commit: the guard refuses it for that commit;
        - with none at all, found false.
        $null when the comments or the settings are not readable.
        A found record gives found, verdict, commit, base (the base commit
        of a test record, or $null), login, app (the GitHub App or $null),
        id and link (the comment's html_url, or $null).

        A review record (kind reviewer) gives its gaming answer too
        (SF-GAMING-REVIEW-1; design section 5, The gaming answer): gaming is
        the text after "Gaming:" on the one line that starts with it (the
        case of the word ignored, the spaces at the ends removed), or $null
        when no line does. gamingKnown is false when the chosen review has
        two such lines, or when the reviews on the head do not give one
        answer. Other kinds give gaming $null and gamingKnown $false: the
        guard reads the reviewer's line only.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Comments,
        [Parameter()][AllowNull()][object]$TrustedSources,
        [Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer', 'layer2ScanRecord', 'testRecord')][string]$Kind,
        [Parameter(Mandatory)][string]$HeadCommit
    )
    if ($Comments -isnot [System.Collections.IList] -or $TrustedSources -isnot [System.Collections.IList]) { return $null }
    $marker = '^<!-- software-factory:record kind=(?<kind>[A-Za-z0-9]+) commit=(?<commit>[0-9a-f]{40})(?: base=(?<base>[0-9a-f]{40}))? -->$'
    $records = [System.Collections.Generic.List[object]]::new()
    foreach ($comment in $Comments) {
        if ($comment -isnot [System.Collections.IDictionary]) { return $null }
        if ($comment['body'] -isnot [string]) { continue }
        $lines = @($comment['body'] -split '\r?\n')
        $markers = @(foreach ($line in $lines) {
                $m = [regex]::Match($line.Trim(), $marker)
                if ($m.Success) { [pscustomobject]@{ Kind = $m.Groups['kind'].Value; Commit = $m.Groups['commit'].Value; Base = $(if ($m.Groups['base'].Success) { $m.Groups['base'].Value } else { $null }) } }
            })
        if (@($markers | Where-Object { $_.Kind -ceq $Kind }).Count -eq 0) { continue }
        if (-not (Test-SfTrustedCommentAuthor -Comment $comment -Sources @($TrustedSources) -Kind $Kind)) { continue }
        # From here the comment is a trusted record of this kind: a shape the
        # reader does not know is Not known, never left out.
        if ($markers.Count -ne 1) { return $null }
        # A test record names its base commit, and no other record has one
        # (SF-FAIL-BEFORE-PASS-AFTER-1): the guard holds the base to the
        # merge base, so a test record that does not say it is Not known.
        if (($null -ne $markers[0].Base) -ne ($Kind -ceq 'testRecord')) { return $null }
        # An edit keeps the comment's id, login and GitHub App, so an old
        # FIX FIRST edited to SHIP would read as the reviewer's own words.
        # A record that was edited, or that does not say when it was made
        # and changed, is Not known (SF-MERGE-PROOF-1 review).
        $made = $comment['created_at']
        $changed = $comment['updated_at']
        if ($null -eq $made -or $null -eq $changed -or $made.GetType() -ne $changed.GetType() -or $made -ne $changed) { return $null }
        $commit = $markers[0].Commit
        if ($lines[0].TrimEnd() -cnotmatch '^Verdict: (?<verdict>\S.*)$') { return $null }
        $verdict = $Matches['verdict']
        $id = $comment['id']
        if ($id -isnot [int] -and $id -isnot [long]) { return $null }
        # The gaming answer: a line of the review record only. -match ignores
        # the case of the word; the answer keeps its case.
        $gaming = $null
        $gamingKnown = $false
        if ($Kind -ceq 'reviewer') {
            $gamingLines = @($lines | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^gaming:' })
            $gamingKnown = $gamingLines.Count -le 1
            if ($gamingLines.Count -eq 1) { $gaming = $gamingLines[0].Substring('Gaming:'.Length).Trim() }
        }
        $records.Add([pscustomobject]@{
                Id = [long]$id; Verdict = $verdict; Commit = $commit; Base = $markers[0].Base
                Gaming = $gaming; GamingKnown = $gamingKnown
                Login = $comment['user']['login']
                App = $(if ($comment['performed_via_github_app'] -is [System.Collections.IDictionary]) { $comment['performed_via_github_app']['slug'] } else { $null })
                Link = $(if ($comment['html_url'] -is [string] -and $comment['html_url']) { $comment['html_url'] } else { $null })
            })
    }
    if ($records.Count -eq 0) { return [ordered]@{ found = $false } }
    $onHead = @($records | Where-Object { $_.Commit -ceq $HeadCommit })
    $gamingKnown = $false
    if ($onHead.Count) {
        if (@($onHead | ForEach-Object Verdict | Sort-Object -Unique -CaseSensitive).Count -ne 1) { return $null }
        $chosen = $onHead | Sort-Object Id | Select-Object -Last 1
        # The reviews on the head give one gaming answer, or none is known.
        # No line counts as an answer of its own: JSON keeps null apart.
        $answers = @($onHead | ForEach-Object { ConvertTo-Json -InputObject $_.Gaming -Compress } | Sort-Object -Unique -CaseSensitive)
        $gamingKnown = (@($onHead | Where-Object { -not $_.GamingKnown }).Count -eq 0) -and $answers.Count -eq 1
    }
    else {
        $chosen = $records | Sort-Object Id | Select-Object -Last 1
        $gamingKnown = $chosen.GamingKnown
    }
    [ordered]@{
        found   = $true
        verdict = $chosen.Verdict
        commit  = $chosen.Commit
        base    = $chosen.Base
        login   = $chosen.Login
        app     = $(if ($chosen.App) { $chosen.App } else { $null })
        id      = $chosen.Id
        link    = $chosen.Link
        gaming      = $(if ($gamingKnown) { $chosen.Gaming } else { $null })
        gamingKnown = [bool]$gamingKnown
    }
}

function New-SfMergeProof {
    <#
    .SYNOPSIS
        The merge proof (schemas/merge-proof.schema.json, version 9) from the
        answers Read-SfMergeProofAnswer read, as an ordered hashtable.
    .DESCRIPTION
        Each field is a fact GitHub gave, or null when the read it needs
        failed. The settings are main's at mainHeadCommit; a pull request
        that changes .factory/settings.json is judged by them. A pull request
        that goes to a branch other than the default branch gets null for
        every proof about main: the factory merges only into main.

        The pause and the release stop are labels on the control issue that
        main's settings name, set by an owner; the version comes from the
        item file the job ticket names, on main; the layer-2 scan need is a
        rule on the changed paths (SF-MERGE-PROOF-2,
        MergeProofOwnerFields.ps1). Settings the reader refuses make all
        four null.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Answers)

    $pull = $Answers['pull']
    $prNumber = Get-SfMergeProofValue -Object $pull -Keys 'number'
    $pullRequest = if (($prNumber -is [int] -or $prNumber -is [long]) -and $prNumber -ge 1) { $prNumber } else { $null }
    $headSha = Get-SfMergeProofValue -Object $pull -Keys 'head', 'sha'
    $head = if (Test-SfMergeProofCommit $headSha) { $headSha } else { $null }
    $baseRef = Get-SfMergeProofValue -Object $pull -Keys 'base', 'ref'
    $defaultBranch = Get-SfMergeProofValue -Object $pull -Keys 'base', 'repo', 'default_branch'
    $toMain = ($baseRef -is [string]) -and ($defaultBranch -is [string]) -and $baseRef -and (Test-SfSameText $baseRef $defaultBranch)

    # ---- main: its head, the merge base, its CI result runs ----
    $mainHead = $null
    if ($toMain) {
        $mainSha = Get-SfMergeProofValue -Object $Answers['mainBranch'] -Keys 'commit', 'sha'
        if (Test-SfMergeProofCommit $mainSha) { $mainHead = $mainSha }
    }
    $mergeBase = $null
    if ($mainHead -and $head) {
        $baseSha = Get-SfMergeProofValue -Object $Answers['compare'] -Keys 'merge_base_commit', 'sha'
        if (Test-SfMergeProofCommit $baseSha) { $mergeBase = $baseSha }
    }

    # ---- the settings on main, at mainHeadCommit ----
    $settings = $null
    $settingsRead = $null
    $trustedSources = $null
    if ($mainHead) {
        $parsed = ConvertFrom-SfMergeProofSettingsFile -File $Answers['settingsFile']
        $settings = $parsed.Document
        # The trusted sources, the owners, the control issue and the version
        # in work come from the factory's one settings reader. Settings it
        # refuses trust nobody: each of these is Not known, and the guard
        # refuses the settings by itself.
        $settingsRead = $parsed.Read
        if ($null -ne $settingsRead) { $trustedSources = @($settingsRead.trustedSources) }
    }

    # ---- the control issue: the pause and the release stop ----
    # The labels are read from the issue main's settings name; the answer
    # must be for that issue (the boundary reads it from the same file).
    $factoryPaused = $null
    $releaseStop = $null
    $controlIssue = if ($null -ne $settingsRead) { $settingsRead.controlIssue } else { $null }
    if ($null -ne $controlIssue -and $Answers['controlIssue'] -eq $controlIssue) {
        $owners = [string[]]@($settingsRead.owners)
        $factoryPaused = Get-SfControlLabelState -Labels $Answers['controlLabels'] -Events $Answers['controlEvents'] -Owners $owners -Name 'factory:paused'
        $releaseStop = Get-SfControlLabelState -Labels $Answers['controlLabels'] -Events $Answers['controlEvents'] -Owners $owners -Name 'factory:release-stop'
    }

    # ---- the CI workflow on main, and its CI result job at the head ----
    $ciWorkflow = Get-SfMergeProofCiWorkflow -WorkflowFiles $(if ($mainHead) { , $Answers['mainWorkflowFiles'] } else { $null }) -Known $Answers['workflowTexts']
    $ciWorkflowPath = $ciWorkflow.Path
    $ciWorkflowsNotRead = $ciWorkflow.NotRead
    $ciResultJob = $null
    if ($ciWorkflowPath -and $head -and $Answers['headWorkflowFiles'] -is [System.Collections.IList]) {
        # The one entry with the exact path. No entry, or two, is Not known.
        $atHead = @($Answers['headWorkflowFiles'] | Where-Object { $_ -is [System.Collections.IDictionary] -and (Test-SfSameText $_['path'] $ciWorkflowPath) })
        if ($atHead.Count -eq 1) { $ciResultJob = Get-SfMergeProofCiResultJob -File $atHead[0]['file'] -Path $ciWorkflowPath -Known $Answers['workflowTexts'] }
    }
    # The files that this workflow calls (SF-CI-CALLED-FILES-1). They are
    # facts only beside a CI result job that was found: without one, the
    # guard refuses for the job.
    $ciCalledFiles = $null
    if ($null -ne $ciResultJob -and $ciResultJob['found'] -eq $true) {
        $followed = $Answers['headCalledFiles']
        if ($null -ne $followed -and (Test-SfSameText $followed['path'] $ciWorkflowPath)) {
            $ciCalledFiles = [ordered]@{ continueOnError = @($followed['continueOnError']); notKnown = @($followed['notKnown']) }
        }
    }

    # ---- the records on the job ticket ----
    $records = @{ reviewer = $null; securityReviewer = $null; layer2ScanRecord = $null; testRecord = $null }
    if ($head -and $null -ne $trustedSources) {
        foreach ($kind in @($records.Keys)) {
            $records[$kind] = Get-SfMergeProofRecord -Comments $Answers['comments'] -TrustedSources $trustedSources -Kind $kind -HeadCommit $head
        }
    }
    # The gaming answer is a line of the review record (SF-GAMING-REVIEW-1).
    # It is written whatever the switch says: the guard reads the switch.
    $gaming = $null
    if ($head -and $null -ne $trustedSources) {
        $gaming = Get-SfMergeProofGaming -Comments $Answers['comments'] -TrustedSources $trustedSources -HeadCommit $head
    }

    # ---- the labels of the job ticket ----
    $labels = $null
    if ($Answers['labels'] -is [System.Collections.IList]) {
        $names = [System.Collections.Generic.List[string]]::new()
        foreach ($label in $Answers['labels']) {
            if ($label -isnot [System.Collections.IDictionary] -or $label['name'] -isnot [string]) { $names = $null; break }
            $names.Add($label['name'])
        }
        if ($null -ne $names) { $labels = $names.ToArray() }
    }

    # The owner wait, by the owner-only rule (SF-OWNER-LABEL-RULE-1): with no
    # settings, no owner is known, and it is null.
    $ownerWait = $null
    if ($null -ne $settingsRead -and $null -ne $labels) {
        $ownerWait = Get-SfOwnerWaitState -Labels $labels -Events $Answers['jobEvents'] -Owners ([string[]]@($settingsRead.owners))
    }

    $changedFiles = ConvertTo-SfMergeProofChangedFile -Files $Answers['files'] -ExpectedCount (Get-SfMergeProofValue -Object $pull -Keys 'changed_files')
    # The list itself, never through $( ): a subexpression unrolls a list of
    # one file to the file, and the version reader then finds no list
    # (found by the SF-MERGE-COMMAND-1 sandbox proof, factory-sandbox pull
    # request 34).
    $pullFiles = $null
    if ($null -ne $changedFiles) { $pullFiles = $Answers['files'] }

    [ordered]@{
        schemaVersion            = 9
        pullRequest              = $pullRequest
        headCommit               = $head
        ciResult                 = $(if ($head) { ConvertTo-SfMergeProofCiRun -WorkflowRuns $Answers['headWorkflowRuns'] -RunJobs $Answers['headRunJobs'] } else { $null })
        review                   = $records['reviewer']
        changedFiles             = $changedFiles
        securityPass             = $records['securityReviewer']
        layer2ScanNeeded         = Get-SfMergeProofLayer2Need -Settings $settingsRead -ChangedFiles $changedFiles
        layer2Scan               = $records['layer2ScanRecord']
        testRecord               = $records['testRecord']
        gaming                   = $gaming
        mainHeadCommit           = $mainHead
        mergeBaseCommit          = $mergeBase
        mainCiResult             = $(if ($mainHead) { ConvertTo-SfMergeProofCiRun -WorkflowRuns $Answers['mainWorkflowRuns'] -RunJobs $Answers['mainRunJobs'] } else { $null })
        ciWorkflowPath           = $ciWorkflowPath
        ciWorkflowsNotRead       = $ciWorkflowsNotRead
        ciResultJob              = $ciResultJob
        ciCalledFiles            = $ciCalledFiles
        labels                   = $labels
        ownerWait                = $ownerWait
        factoryPaused            = $factoryPaused
        version                  = Get-SfMergeProofVersion -Settings $settingsRead -JobIssue $Answers['jobIssue'] -ItemFile $Answers['itemFile'] -PullFiles $pullFiles
        mergingStoppedForRelease = $releaseStop
        settings                 = $settings
    }
}
