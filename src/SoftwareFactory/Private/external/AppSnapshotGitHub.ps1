# The reads of the app snapshot (SF-APP-1; design section 11, How the app
# reads). CLAUDE.md hard rule 2: every call here leaves the process, so it
# lives in the boundary folder.
#
# SF-APP-LOCAL-1 moved these reads here from tools/Export-SfAppSnapshot.ps1,
# with no change to the calls, because Start-SfApp builds the same snapshot
# for each GET /api/snapshot. The tool and the server now share one read. The
# pure part (which issue is a job ticket, the status comment, the document)
# stays in Private/app/AppSnapshot.ps1.
#
# Every call is a GET through Invoke-SfGitHubCall (SF-RETRY-1). Facts about gh, from `gh api --help` (gh
# 2.98.0, read 2026-11-28): --paginate follows every page, and --slurp puts
# the pages in one outer JSON array. A failed call never throws here: its
# stderr text is the reason, and the snapshot shows the read as Not known
# (hard rule 13).

function Get-SfAppNowText {
    <# The time now, UTC, in the form the app-snapshot schema reads. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Invoke-SfAppSnapshotRead {
    <#
        One GET through Invoke-SfGitHubCall, which retries it (SF-RETRY-1).
        Gives back Ok, NotFound, Reason and Data.
        With -Paginate, gh follows every page and --slurp puts the pages in
        one array; Data is then the items of every page. With -PageField,
        each page is an object that holds its items in that field: a page
        with no such list, or a count that is not GitHub's total_count, is a
        failed read (ConvertFrom-SfPagedList). A failed call never
        throws for an answer: the reason names GitHub's HTTP status, or says
        that GitHub did not answer, with what gh said.
        It adds its requests to the count of the snapshot
        ($script:SfAppReadRequests): one for each page. A retry of
        Invoke-SfGitHubCall is not in the count (SF-APP-ONE-JOB-1).
    #>
    [CmdletBinding()]
    param(
        # A repository path only: the repository itself, or a path under it.
        [Parameter(Mandatory)][ValidatePattern('^repos/[^/]+/[^/]+(/|$)')][string]$Path,
        [switch]$Paginate,
        [string]$PageField
    )
    # Through the one call that runs gh (SF-RETRY-1): a GET is retried by the
    # rule of design section 14.1. Inside Start-SfApp, a retry wait that would
    # pass the request's time limit is not made (Set-SfGitHubDeadline).
    $ErrorActionPreference = 'Continue'
    $answer = Invoke-SfGitHubCall -Method GET -Path $Path -Paginate:$Paginate
    $script:SfAppReadRequests++
    if (-not $answer.Ok) {
        $reason = if ($answer.Status) { "GitHub refused the read: HTTP $($answer.Status)." } else { ("GitHub did not answer the read. $($answer.Said)").Trim() }
        return [pscustomobject]@{ Ok = $false; NotFound = ($answer.Status -eq 404); Reason = $reason; Data = $null }
    }
    $outText = $answer.Text
    try { $data = $outText | ConvertFrom-Json -AsHashtable -NoEnumerate -Depth 100 -ErrorAction Stop }
    catch { return [pscustomobject]@{ Ok = $false; NotFound = $false; Reason = 'GitHub gave an answer that is not JSON.'; Data = $null } }
    # With --slurp, the outer list has one item for each page.
    if ($Paginate) { $script:SfAppReadRequests += [Math]::Max(0, @($data).Count - 1) }
    if ($Paginate -and $PageField) {
        # Each page is an object that holds the items in one field (workflow
        # runs: workflow_runs; jobs: jobs). The merge proof's rule
        # (ConvertFrom-SfPagedList): a page with no such list, or fewer items
        # than the total, is a failed read, never a shorter list
        # (SF-APP-CI-READ-WORDS-1). Before, a jobs page with no jobs field
        # showed as "no CI result job yet".
        $list = ConvertFrom-SfPagedList -Pages @($data) -ItemField $PageField -ReadName "GET $Path"
        if (-not $list.Ok) { return [pscustomobject]@{ Ok = $false; NotFound = $false; Reason = $list.Reason; Data = $null } }
        $data = $list.Items
    }
    elseif ($Paginate) {
        # Each page is an array of items.
        $items = [System.Collections.Generic.List[object]]::new()
        foreach ($page in @($data)) {
            foreach ($item in @($page)) { if ($null -ne $item) { $items.Add($item) } }
        }
        $data = $items.ToArray()
    }
    [pscustomobject]@{ Ok = $true; NotFound = $false; Reason = $null; Data = $data }
}

function ConvertTo-SfAppListRead {
    <# One list read in the shape of the reads hashtable. #>
    [CmdletBinding()]
    param($Answer, [string]$ReadAt)
    @{ result = if ($Answer.Ok) { 'ok' } else { 'failed' }; readAt = $ReadAt; reason = $Answer.Reason; items = $Answer.Data }
}

function Read-SfAppFactoryFile {
    <#
        One file from the default branch, named by ref: the settings file and
        the registry count from main, the default branch (design section 9),
        never from another branch. Ok with its text, none when GitHub says
        404, or failed. With no default branch name, the read fails.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$FilePath,
        [AllowNull()][string]$Branch,
        [AllowNull()][string]$BranchReason,
        # Who reads, for the reasons the app shows (SF-APP-LOCAL-1 review).
        [string]$Reader = 'The snapshot tool'
    )
    $readAt = Get-SfAppNowText
    if (-not $Branch) {
        return @{ result = 'failed'; readAt = $readAt; reason = "$Reader did not read $FilePath, because the default branch is not known. $BranchReason".Trim(); text = $null }
    }
    $ref = [uri]::EscapeDataString($Branch)
    $answer = Invoke-SfAppSnapshotRead -Path "repos/${Repository}/contents/${FilePath}?ref=${ref}"
    if (-not $answer.Ok) {
        if ($answer.NotFound) { return @{ result = 'none'; readAt = $readAt; reason = $null; text = $null } }
        return @{ result = 'failed'; readAt = $readAt; reason = $answer.Reason; text = $null }
    }
    $content = $answer.Data
    if ($content -isnot [System.Collections.IDictionary] -or $content['encoding'] -ne 'base64' -or $content['content'] -isnot [string]) {
        return @{ result = 'failed'; readAt = $readAt; reason = "GitHub did not give the text of $FilePath."; text = $null }
    }
    try { $text = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($content['content'] -replace '\s', ''))) }
    catch { return @{ result = 'failed'; readAt = $readAt; reason = "GitHub gave $FilePath in a form that $Reader cannot read."; text = $null } }
    @{ result = 'ok'; readAt = $readAt; reason = $null; text = $text }
}

function Read-SfAppCiResultRuns {
    <#
        The CI result read of one commit for the app snapshot
        (SF-CI-RESULT-READ-1): @{ result; reason; workflowRuns; runJobs }.
        workflowRuns is every workflow run of the commit (GET actions/runs
        with head_sha); runJobs holds the jobs of the newest attempt of each
        run (GET actions/runs/{id}/jobs with filter=latest), by the run id
        as text. One failed read makes the whole read failed: a part is
        never the whole. ConvertTo-SfAppSnapshotEntry reads it with the
        factory's one reader of CI result (Get-SfCiResultJobList).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit)
    $runsAnswer = Invoke-SfAppSnapshotRead -Path "repos/${Repository}/actions/runs?head_sha=${Commit}&per_page=100" -Paginate -PageField 'workflow_runs'
    if (-not $runsAnswer.Ok) { return @{ result = 'failed'; reason = $runsAnswer.Reason; workflowRuns = $null; runJobs = $null } }
    $runJobs = @{}
    foreach ($run in @($runsAnswer.Data)) {
        $runId = if ($run -is [System.Collections.IDictionary]) { $run['id'] } else { $null }
        # A number only: the id goes into the path of the call.
        if (($runId -isnot [int] -and $runId -isnot [long]) -or $runId -lt 1) {
            return @{ result = 'failed'; reason = 'GitHub gave a workflow run with no id.'; workflowRuns = $null; runJobs = $null }
        }
        if ($runJobs.ContainsKey([string]$runId)) { continue }
        $jobsAnswer = Invoke-SfAppSnapshotRead -Path "repos/${Repository}/actions/runs/${runId}/jobs?filter=latest&per_page=100" -Paginate -PageField 'jobs'
        if (-not $jobsAnswer.Ok) { return @{ result = 'failed'; reason = $jobsAnswer.Reason; workflowRuns = $null; runJobs = $null } }
        $runJobs[[string]$runId] = @($jobsAnswer.Data)
    }
    @{ result = 'ok'; reason = $null; workflowRuns = @($runsAnswer.Data); runJobs = $runJobs }
}

function Read-SfAppSnapshotReads {
    <#
    .SYNOPSIS
        Reads one target from GitHub for the app snapshot, and gives the reads
        hashtable that ConvertTo-SfAppSnapshotEntry takes.
    .DESCRIPTION
        It reads:
        - the repository, for the name of its default branch;
        - .factory/settings.json and .factory/work-types.json from that branch;
        - every issue (all pages), and the comments of each job ticket (never
          the control issue or the lock issue that the settings file names);
        - every pull request (all pages), and the CI result runs on the head
          commit of each one that says "Closes #<issue>" for a job ticket, and
          of the pull request of each job (Select-SfAppJobPullRequest):
          the workflow runs of that commit, and the jobs of each run, all
          pages (SF-CI-RESULT-READ-1; design section 5, How the factory
          reads CI result). A page with no list of runs or jobs is a failed
          read (SF-APP-CI-READ-WORDS-1). GitHub refuses the check runs of a commit to a
          fine-grained personal access token, so they are not read.
        A read that fails is a failed read with GitHub's answer as the
        reason; the other reads go on.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$')][string]$Repository,
        # Who reads: the snapshot tool, or Start-SfApp. The reasons name it.
        [string]$Reader = 'The snapshot tool'
    )

    $reads = @{ repository = $Repository; readAt = (Get-SfAppNowText) }
    # The page chooses the time to its next read from this count.
    $script:SfAppReadRequests = 0

    # The settings file first: it names the coordinator account, which tells
    # the status comment from other comments, and the control issue and the
    # lock issue, which are no job tickets (SF-CONTROL-ISSUE-JOBS-1). Both are read from the default
    # branch, whose name the repository itself gives (default_branch).
    $repoAnswer = Invoke-SfAppSnapshotRead -Path "repos/${Repository}"
    $branch = if ($repoAnswer.Ok -and $repoAnswer.Data -is [System.Collections.IDictionary] -and $repoAnswer.Data['default_branch'] -is [string]) { $repoAnswer.Data['default_branch'] } else { $null }
    $branchReason = if ($repoAnswer.Ok) { 'GitHub did not name the default branch.' } else { $repoAnswer.Reason }
    $reads.settings = Read-SfAppFactoryFile -Repository $Repository -FilePath '.factory/settings.json' -Branch $branch -BranchReason $branchReason -Reader $Reader
    $reads.registry = Read-SfAppFactoryFile -Repository $Repository -FilePath '.factory/work-types.json' -Branch $branch -BranchReason $branchReason -Reader $Reader

    $skip = (ConvertTo-SfAppDocumentRead -Read $reads.settings -Kind settings).SkipIssues

    $readAt = Get-SfAppNowText
    $reads.issues = ConvertTo-SfAppListRead -Answer (Invoke-SfAppSnapshotRead -Path "repos/${Repository}/issues?state=all&per_page=100" -Paginate) -ReadAt $readAt
    $reads.comments = @{}
    if ($reads.issues.result -eq 'ok') {
        foreach ($issue in @(Select-SfAppJobIssue -Issues $reads.issues.items -SkipIssues $skip)) {
            $number = [int]$issue['number']
            $reads.comments[$number] = ConvertTo-SfAppListRead -Answer (Invoke-SfAppSnapshotRead -Path "repos/${Repository}/issues/${number}/comments?per_page=100" -Paginate) -ReadAt (Get-SfAppNowText)
        }
    }

    $readAt = Get-SfAppNowText
    $reads.pulls = ConvertTo-SfAppListRead -Answer (Invoke-SfAppSnapshotRead -Path "repos/${Repository}/pulls?state=all&per_page=100" -Paginate) -ReadAt $readAt
    $reads.ciResultRuns = @{ readAt = (Get-SfAppNowText); bySha = @{} }
    if ($reads.pulls.result -eq 'ok') {
        $jobNumbers = @($reads.comments.Keys)
        # The pull request of a job counts also when its text closes no issue.
        $byBranch = Get-SfAppPullsByBranch -Pulls @($reads.pulls.items)
        $own = @(foreach ($n in $jobNumbers) { (Select-SfAppJobPullRequest -ByBranch $byBranch -Issue $n)['number'] })
        foreach ($pull in @($reads.pulls.items)) {
            $closes = @(Get-SfAppClosedIssue -Body ([string]$pull['body']) | Where-Object { $skip -notcontains $_ })
            if ($reads.issues.result -eq 'ok') { $closes = @($closes | Where-Object { $jobNumbers -contains $_ }) }
            if (-not $closes.Count -and $own -notcontains $pull['number']) { continue }
            $sha = [string]$pull['head']['sha']
            if ($sha -notmatch '^[0-9a-f]{40}$' -or $reads.ciResultRuns.bySha.ContainsKey($sha)) { continue }
            $reads.ciResultRuns.bySha[$sha] = Read-SfAppCiResultRuns -Repository $Repository -Commit $sha
        }
    }
    $reads.gitHubRequests = [int]$script:SfAppReadRequests
    $reads
}
