# The reads of the merge proof (SF-MERGE-PROOF-1; design section 5, How the
# coordinator builds the merge proof). CLAUDE.md hard rule 2: every call here
# goes through Invoke-SfGitHubRest, and every call is a GET. Nothing here
# decides anything: New-SfMergeProof (Private/mergeproof/) turns the answers
# into the document, so the rules are tested with no call at all.
#
# A read that fails gives $null for that answer, and the reads that need it
# are not made (CLAUDE.md hard rule 13). A file that GitHub says is not there
# (HTTP 404) is an answer: found false.
#
# Facts about the REST interface, from the factory's own recorded answers
# (tests/fixtures/merge-proof/sandbox-pr16.json, factory-sandbox, 2026-11-29):
# - GET actions/runs?head_sha= gives { total_count, workflow_runs }; each run
#   has id, run_attempt, check_suite_id and path (.github/workflows/ci.yml).
#   A commit had two runs of the CI workflow (push and pull_request).
# - GET actions/runs/{run_id}/jobs gives { total_count, jobs }; each job has
#   id, run_id, run_attempt, head_sha, name, status and conclusion. The job
#   CI result has the id of the CI result check run of its run (recorded
#   2026-12-11, SF-CI-RESULT-READ-1). The factory no longer reads
#   commits/{sha}/check-runs: GitHub refuses it to a fine-grained personal
#   access token (design section 5, How the factory reads CI result).
# - GET contents/{path}?ref= gives { type, encoding = base64, content } for a
#   file, a list for a folder, and HTTP 404 for a path that is not there.
# REST only: GraphQL is refused from Claude Code routines (design section 5).

function Get-SfMergeProofList {
    <#
        Every item of a paged list, all pages (gh api --paginate). -ItemField
        names the list inside each page for an answer that is an object
        (workflow_runs, jobs); each page must have it as a list, and the
        count of items must be the total_count GitHub gave, or the read
        throws: a partial read is never a complete list. The rule is
        ConvertFrom-SfPagedList, which the app snapshot's read also asks
        (SF-APP-CI-READ-WORDS-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Query,
        [string]$ItemField
    )
    $pages = @(Invoke-SfGitHubRest -Method GET -Path $Path -Query $Query -Paginate)
    if (-not $ItemField) { return , $pages }
    $list = ConvertFrom-SfPagedList -Pages $pages -ItemField $ItemField -ReadName "GET $Path"
    if (-not $list.Ok) { throw $list.Reason }
    , $list.Items
}

function Get-SfMergeProofFile {
    <#
        One file of the repository at one commit: @{ found = $true; text }, or
        @{ found = $false } when GitHub answers HTTP 404. Any other failure
        throws. The text is the file's UTF-8 content.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string]$Ref
    )
    try { $answer = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/contents/$FilePath" -Query @{ ref = $Ref } }
    catch {
        if ($_.Exception.Message -match 'HTTP 404 ') { return @{ found = $false } }
        throw
    }
    if ($answer -isnot [System.Collections.IDictionary] -or $answer['type'] -cne 'file' -or $answer['encoding'] -cne 'base64' -or $answer['content'] -isnot [string]) {
        throw "GitHub did not give $FilePath as a file in base64."
    }
    $bytes = [System.Convert]::FromBase64String(($answer['content'] -replace '\s', ''))
    @{ found = $true; text = [System.Text.UTF8Encoding]::new($false, $true).GetString($bytes) }
}

function Get-SfMergeProofWorkflowFile {
    <#
        The .yml and .yaml files of .github/workflows at one commit, each as
        @{ path; text }. A folder that is not there is a list with nothing in
        it. A folder in the workflow folder is left out: that GitHub runs only
        the files at its top level is not verified here. If it did run one,
        the CI workflow would still be the one file on main that has the CI
        result job, so a file left out cannot add a run that counts.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Ref)
    # @(): Invoke-SfGitHubRest gives a list through the pipeline, so a
    # folder with one file comes back as that one entry.
    try { $listing = @(Invoke-SfGitHubRest -Method GET -Path "repos/$Repository/contents/.github/workflows" -Query @{ ref = $Ref }) }
    catch {
        if ($_.Exception.Message -match 'HTTP 404 ') { return , @() }
        throw
    }
    $files = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in $listing) {
        if ($entry -isnot [System.Collections.IDictionary] -or $entry['path'] -isnot [string]) { throw 'GitHub gave an entry of .github/workflows with no path.' }
        if ($entry['type'] -cne 'file' -or $entry['path'] -notmatch '\.ya?ml$') { continue }
        $file = Get-SfMergeProofFile -Repository $Repository -FilePath $entry['path'] -Ref $Ref
        if (-not $file.found) { throw "GitHub listed $($entry['path']) and then did not give it." }
        $files.Add(@{ path = $entry['path']; text = $file.text })
    }
    , $files.ToArray()
}

function Read-SfMergeProofCalledFile {
    <#
        Every file of the repository that the CI workflow calls, at the head
        commit (SF-CI-CALLED-FILES-1; design section 5, Merging): the answer
        of Read-SfCalledFile, which holds the rules and the limits. A
        workflow file that -HeadWorkflowFiles holds takes no read. Another
        one takes one read. An action takes two: its folder, then its file.
        A CI workflow with no such call takes none.

        The coordinator holds its lock during these reads. So no read starts
        after 30 seconds (Get-SfCalledFileLimit), and no retry waits past
        that time: the answer is then Not known.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Ref,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)]$Tree,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$HeadWorkflowFiles
    )
    $end = (Get-SfGitHubClock).AddSeconds((Get-SfCalledFileLimit).Seconds)
    $before = Get-SfGitHubDeadline
    if ($null -eq $before -or $before -gt $end) { Set-SfGitHubDeadline -Until $end }
    try {
        Read-SfCalledFile -Path $Path -Tree $Tree -Repository $Repository -Source ([pscustomobject]@{ From = 'head'; Repository = $Repository; Ref = $Ref; WorkflowFiles = $HeadWorkflowFiles; Until = $end })
    }
    finally { Set-SfGitHubDeadline -Until $before }
}

function Read-SfMergeProofCalledText {
    <# One called file at the head commit (Get-SfCalledFileText). $Source is the one of Read-SfMergeProofCalledFile. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Source, [Parameter(Mandatory)][ValidateSet('workflow', 'action')][string]$Kind, [Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    if ((Get-SfGitHubClock) -ge $Source.Until) { return [pscustomobject]@{ State = 'tooSlow' } }
    try {
        $where = $Path
        $have = @($Source.WorkflowFiles | Where-Object { $Kind -ceq 'workflow' -and (Test-SfSameText $_['path'] $Path) })
        if ($have.Count -eq 1) { $file = $have[0]['file'] }
        else {
            if ($Kind -ceq 'action') {
                $listing = @(Invoke-SfGitHubRest -Method GET -Path "repos/$($Source.Repository)/contents/$Path" -Query @{ ref = $Source.Ref })
                # GitHub gives at most 1000 entries of a folder: a longer
                # list is not whole (IntakeGitHub.ps1, with the source).
                if ($listing.Count -ge 1000) { throw 'The folder has too many files.' }
                foreach ($entry in $listing) { if ($entry -isnot [System.Collections.IDictionary] -or $entry['path'] -isnot [string]) { throw 'GitHub gave an entry with no path.' } }
                $found = Find-SfCalledFilePath -Kind action -Path $Path -Paths ([string[]]@($listing | ForEach-Object { $_['path'] }))
                if ($found.State -cne 'found') { return $found }
                $where = $found.File
            }
            $file = Get-SfMergeProofFile -Repository $Source.Repository -FilePath $where -Ref $Source.Ref
        }
        if (-not $file.found) { return [pscustomobject]@{ State = 'notThere' } }
        [pscustomobject]@{ State = 'read'; File = $where; Text = $file.text }
    }
    catch {
        [pscustomobject]@{ State = $(if ($_.Exception.Message -match 'HTTP 404 ') { 'notThere' } else { 'notRead' }) }
    }
}

function Get-SfMergeProofRunJobs {
    <#
        The jobs of each workflow run in -WorkflowRuns (SF-CI-RESULT-READ-1;
        design section 5, How the factory reads CI result), as a hashtable:
        the run id as text, and every job of the newest attempt of that run,
        all pages, the count checked against total_count
        (Get-SfMergeProofList). GET actions/runs/{run_id}/jobs with
        filter=latest (docs.github.com/en/rest/actions/workflow-jobs, read
        2026-12-11: latest "returns jobs from the most recent execution of
        the workflow run"). Throws when a run has no id in GitHub's shape, or
        when one read fails: a part of the runs is never the whole.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter()][AllowNull()][object]$WorkflowRuns)
    if ($WorkflowRuns -isnot [System.Collections.IList]) { throw 'GitHub gave no list of workflow runs.' }
    $byRun = @{}
    foreach ($run in $WorkflowRuns) {
        $runId = if ($run -is [System.Collections.IDictionary]) { $run['id'] } else { $null }
        # A number only: the id goes into the path of the call.
        if (($runId -isnot [int] -and $runId -isnot [long]) -or $runId -lt 1) { throw 'GitHub gave a workflow run with no id.' }
        $key = [string]$runId
        if ($byRun.ContainsKey($key)) { continue }
        $byRun[$key] = Get-SfMergeProofList -Path "repos/$Repository/actions/runs/$runId/jobs" -Query @{ filter = 'latest'; per_page = 100 } -ItemField jobs
    }
    , $byRun
}

function Read-SfMergeProofAnswer {
    <#
    .SYNOPSIS
        Reads from GitHub every answer New-SfMergeProof needs, for one pull
        request and its job ticket.
    .DESCRIPTION
        Gives a hashtable: pull, files, mainBranch, compare, headWorkflowRuns,
        headRunJobs, mainWorkflowRuns, mainRunJobs, comments, labels,
        settingsFile, mainWorkflowFiles, headWorkflowFiles, headCalledFiles,
        jobIssue, jobEvents, itemFile, controlIssue, controlLabels and
        controlEvents. Each is the answer, or $null when its read failed or a
        read it needs failed. workflowTexts is no answer of GitHub: it keeps
        each workflow text that was read as a tree, so New-SfMergeProof does
        not read a large one again (Read-SfWorkflowText).

        SF-MERGE-PROOF-2: the job ticket gives the item file it names, which
        is read from main at its head commit (itemFile, with its path). The
        settings on main give the control issue (controlIssue, its number);
        its labels and every page of its issue events are read.

        The settings file and the workflow files of main are read at the head
        commit of the default branch, never at the pull request's branch. The
        same workflow files are read again at the head commit, for the CI
        result job the runs on the head ran: headWorkflowFiles is a list of
        @{ path; file }, one for each file of main.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$PullRequest,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$JobIssue
    )
    $answers = [ordered]@{
        pull = $null; files = $null; mainBranch = $null; compare = $null
        headWorkflowRuns = $null; headRunJobs = $null; mainWorkflowRuns = $null; mainRunJobs = $null
        comments = $null; labels = $null; settingsFile = $null; mainWorkflowFiles = $null; headWorkflowFiles = $null
        headCalledFiles = $null; workflowTexts = [System.Collections.Generic.List[object]]::new()
        jobIssue = $null; jobEvents = $null; itemFile = $null; controlIssue = $null; controlLabels = $null; controlEvents = $null
    }
    $repoPath = "repos/$Repository"
    $commitPattern = '^[0-9a-f]{40}$'
    $try = {
        param([scriptblock]$Read)
        try { & $Read } catch { $null }
    }

    $answers.pull = & $try { Invoke-SfGitHubRest -Method GET -Path "$repoPath/pulls/$PullRequest" }
    $answers.files = & $try { Get-SfMergeProofList -Path "$repoPath/pulls/$PullRequest/files" -Query @{ per_page = 100 } }
    $answers.comments = & $try { Get-SfMergeProofList -Path "$repoPath/issues/$JobIssue/comments" -Query @{ per_page = 100 } }
    $answers.labels = & $try { Get-SfMergeProofList -Path "$repoPath/issues/$JobIssue/labels" -Query @{ per_page = 100 } }
    # Who removed the owner wait (SF-OWNER-LABEL-RULE-1).
    $answers.jobEvents = & $try { Read-SfJobIssueEvents -Repository $Repository -Issue $JobIssue }
    $answers.jobIssue = & $try { Invoke-SfGitHubRest -Method GET -Path "$repoPath/issues/$JobIssue" }

    $pull = $answers.pull
    $headSha = $null
    $defaultBranch = $null
    if ($pull -is [System.Collections.IDictionary]) {
        if ($pull['head'] -is [System.Collections.IDictionary] -and $pull['head']['sha'] -is [string] -and $pull['head']['sha'] -cmatch $commitPattern) { $headSha = $pull['head']['sha'] }
        $baseRepo = if ($pull['base'] -is [System.Collections.IDictionary]) { $pull['base']['repo'] } else { $null }
        if ($baseRepo -is [System.Collections.IDictionary] -and $baseRepo['default_branch'] -is [string] -and $baseRepo['default_branch']) { $defaultBranch = $baseRepo['default_branch'] }
    }

    if ($headSha) {
        # CI result: the jobs of the workflow runs of the commit
        # (SF-CI-RESULT-READ-1). No runs read, no jobs read.
        $answers.headWorkflowRuns = & $try { Get-SfMergeProofList -Path "$repoPath/actions/runs" -Query @{ head_sha = $headSha; per_page = 100 } -ItemField workflow_runs }
        if ($null -ne $answers.headWorkflowRuns) {
            $answers.headRunJobs = & $try { Get-SfMergeProofRunJobs -Repository $Repository -WorkflowRuns $answers.headWorkflowRuns }
        }
    }

    $mainSha = $null
    if ($defaultBranch) {
        $answers.mainBranch = & $try { Invoke-SfGitHubRest -Method GET -Path "$repoPath/branches/$defaultBranch" }
        $branch = $answers.mainBranch
        if ($branch -is [System.Collections.IDictionary] -and $branch['commit'] -is [System.Collections.IDictionary] -and $branch['commit']['sha'] -is [string] -and $branch['commit']['sha'] -cmatch $commitPattern) {
            $mainSha = $branch['commit']['sha']
        }
    }

    if ($mainSha) {
        $answers.mainWorkflowRuns = & $try { Get-SfMergeProofList -Path "$repoPath/actions/runs" -Query @{ head_sha = $mainSha; per_page = 100 } -ItemField workflow_runs }
        if ($null -ne $answers.mainWorkflowRuns) {
            $answers.mainRunJobs = & $try { Get-SfMergeProofRunJobs -Repository $Repository -WorkflowRuns $answers.mainWorkflowRuns }
        }
        $answers.settingsFile = & $try { Get-SfMergeProofFile -Repository $Repository -FilePath '.factory/settings.json' -Ref $mainSha }
        $answers.mainWorkflowFiles = & $try { Get-SfMergeProofWorkflowFile -Repository $Repository -Ref $mainSha }
        if ($headSha) {
            $answers.compare = & $try { Invoke-SfGitHubRest -Method GET -Path "$repoPath/compare/$mainSha...$headSha" }
        }
        # The item file the job ticket names, from main, never from the
        # pull request's branch (design section 8).
        $itemPath = Get-SfJobTicketItemPath -Issue $answers.jobIssue
        if ($itemPath) {
            $answers.itemFile = & $try {
                $file = Get-SfMergeProofFile -Repository $Repository -FilePath $itemPath -Ref $mainSha
                $file['path'] = $itemPath
                $file
            }
        }
        # The control issue main's settings name (design section 4). Settings
        # the reader refuses name none, and nothing is read.
        $settingsRead = (ConvertFrom-SfMergeProofSettingsFile -File $answers.settingsFile).Read
        $controlNumber = if ($null -ne $settingsRead) { $settingsRead.controlIssue } else { $null }
        if ($null -ne $controlNumber) {
            $answers.controlIssue = $controlNumber
            $answers.controlLabels = & $try { Get-SfMergeProofList -Path "$repoPath/issues/$controlNumber/labels" -Query @{ per_page = 100 } }
            $answers.controlEvents = & $try { Get-SfMergeProofList -Path "$repoPath/issues/$controlNumber/events" -Query @{ per_page = 100 } }
        }
    }

    if ($headSha -and $null -ne $answers.mainWorkflowFiles) {
        $answers.headWorkflowFiles = & $try {
            # A list, never a table keyed by the path: @{} ignores case, so the
            # text of ci.yml took the place of CI.yml (SF-CI-RESULT-STEP-1).
            $atHead = @(foreach ($file in $answers.mainWorkflowFiles) { @{ path = $file.path; file = (Get-SfMergeProofFile -Repository $Repository -FilePath $file.path -Ref $headSha) } })
            , $atHead
        }
    }
    # The files that the CI workflow calls, at the same commit. With no clear
    # CI workflow there is nothing to follow, and the guard refuses for that.
    if ($null -ne $answers.headWorkflowFiles) {
        $answers.headCalledFiles = & $try {
            $ciPath = (Get-SfMergeProofCiWorkflow -WorkflowFiles $answers.mainWorkflowFiles -Known $answers.workflowTexts).Path
            $atHead = @($answers.headWorkflowFiles | Where-Object { $ciPath -and (Test-SfSameText $_['path'] $ciPath) })
            $ciFile = if ($atHead.Count -eq 1) { $atHead[0]['file'] } else { $null }
            if ($null -ne $ciFile -and $ciFile.found) {
                $tree = (Read-SfWorkflowText -Text $ciFile.text -Known $answers.workflowTexts).Tree
                if ($tree.Known) { Read-SfMergeProofCalledFile -Repository $Repository -Ref $headSha -Path $ciPath -Tree $tree -HeadWorkflowFiles $answers.headWorkflowFiles }
            }
        }
    }
    $answers
}

function Get-SfMergeProofJson {
    <#
    .SYNOPSIS
        The merge proof for one pull request and its job ticket, as JSON text
        (schemas/merge-proof.schema.json), read fresh from GitHub.
    .DESCRIPTION
        The proof crosses from the coordinator to the guard, so it is JSON
        text, never a live object (CLAUDE.md hard rule 1). Give it to
        Test-SfMergeAllowed. A read that failed is null in the document, and
        the guard refuses it as Not known.

        The caller must give the job ticket that this pull request closes:
        the labels and the records are read from -JobIssue, and nothing here
        checks that the two belong together. Labels are not bound to a
        commit. The coordinator (SF-COORDINATOR-1) binds them.
    .EXAMPLE
        $decision = Test-SfMergeAllowed -ProofJson (Get-SfMergeProofJson -Repository contoso/app -PullRequest 12 -JobIssue 7)
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$PullRequest,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$JobIssue
    )
    $answers = Read-SfMergeProofAnswer -Repository $Repository -PullRequest $PullRequest -JobIssue $JobIssue
    ConvertTo-Json -InputObject (New-SfMergeProof -Answers $answers) -Depth 64 -Compress
}
