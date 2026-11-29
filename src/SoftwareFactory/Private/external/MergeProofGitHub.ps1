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
# - GET commits/{sha}/check-runs gives { total_count, check_runs }; a commit
#   had two CI result check runs (push and pull_request), each in its own
#   check suite, each with app.slug github-actions.
# - GET actions/runs?head_sha= gives { total_count, workflow_runs }; each run
#   has check_suite_id and path (.github/workflows/ci.yml).
# - GET contents/{path}?ref= gives { type, encoding = base64, content } for a
#   file, a list for a folder, and HTTP 404 for a path that is not there.
# REST only: GraphQL is refused from Claude Code routines (design section 5).

function Get-SfMergeProofList {
    <#
        Every item of a paged list, all pages (gh api --paginate). -ItemField
        names the list inside each page for an answer that is an object
        (check_runs, workflow_runs); each page must have it, and the count of
        items must be the total_count GitHub gave, or the read throws: a
        partial read is never a complete list.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Query,
        [string]$ItemField
    )
    $pages = @(Invoke-SfGitHubRest -Method GET -Path $Path -Query $Query -Paginate)
    if (-not $ItemField) { return , $pages }
    $items = [System.Collections.Generic.List[object]]::new()
    $total = $null
    foreach ($page in $pages) {
        if ($page -isnot [System.Collections.IDictionary] -or -not $page.Contains($ItemField)) { throw "GitHub gave a page with no $ItemField for GET $Path." }
        if ($null -eq $total) { $total = $page['total_count'] }
        foreach ($item in @($page[$ItemField])) { $items.Add($item) }
    }
    if (-not $pages.Count) { throw "GitHub gave no page for GET $Path." }
    if (($total -isnot [int] -and $total -isnot [long]) -or $total -ne $items.Count) {
        throw "GitHub gave $($items.Count) of $total items for GET $Path."
    }
    , $items.ToArray()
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

function Read-SfMergeProofAnswer {
    <#
    .SYNOPSIS
        Reads from GitHub every answer New-SfMergeProof needs, for one pull
        request and its job ticket.
    .DESCRIPTION
        Gives a hashtable: pull, files, mainBranch, compare, headCheckRuns,
        headWorkflowRuns, mainCheckRuns, mainWorkflowRuns, comments, labels,
        settingsFile, mainWorkflowFiles, headWorkflowFiles, jobIssue,
        itemFile, controlIssue, controlLabels and controlEvents. Each is the
        answer, or $null when its read failed or a read it needs failed.

        SF-MERGE-PROOF-2: the job ticket gives the item file it names, which
        is read from main at its head commit (itemFile, with its path). The
        settings on main give the control issue (controlIssue, its number);
        its labels and every page of its issue events are read.

        The settings file and the workflow files of main are read at the head
        commit of the default branch, never at the pull request's branch. The
        same workflow files are read again at the head commit, for the CI
        result job the runs on the head ran.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$PullRequest,
        [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int]$JobIssue
    )
    $answers = [ordered]@{
        pull = $null; files = $null; mainBranch = $null; compare = $null
        headCheckRuns = $null; headWorkflowRuns = $null; mainCheckRuns = $null; mainWorkflowRuns = $null
        comments = $null; labels = $null; settingsFile = $null; mainWorkflowFiles = $null; headWorkflowFiles = $null
        jobIssue = $null; itemFile = $null; controlIssue = $null; controlLabels = $null; controlEvents = $null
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
        $answers.headCheckRuns = & $try { Get-SfMergeProofList -Path "$repoPath/commits/$headSha/check-runs" -Query @{ check_name = 'CI result'; per_page = 100 } -ItemField check_runs }
        $answers.headWorkflowRuns = & $try { Get-SfMergeProofList -Path "$repoPath/actions/runs" -Query @{ head_sha = $headSha; per_page = 100 } -ItemField workflow_runs }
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
        $answers.mainCheckRuns = & $try { Get-SfMergeProofList -Path "$repoPath/commits/$mainSha/check-runs" -Query @{ check_name = 'CI result'; per_page = 100 } -ItemField check_runs }
        $answers.mainWorkflowRuns = & $try { Get-SfMergeProofList -Path "$repoPath/actions/runs" -Query @{ head_sha = $mainSha; per_page = 100 } -ItemField workflow_runs }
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
            $atHead = @{}
            foreach ($file in $answers.mainWorkflowFiles) { $atHead[$file.path] = Get-SfMergeProofFile -Repository $Repository -FilePath $file.path -Ref $headSha }
            $atHead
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
