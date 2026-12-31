# What the coordinator reads about one job, and the rules it keeps beside the
# step table (design section 5; SF-COORDINATOR-1). Pure: no call leaves the
# process. Read-SfCoordinatorJob (CoordinatorRun.ps1) gathers what GitHub
# gives through the boundary and passes it here.
#
# WHAT THE READER READS (design section 5, How the coordinator reads a job;
# SF-STEP-INPUT-1; hard rule 13). The step table needs the branch, the pull
# request, the CI result runs, the review verdicts and the state of each
# worker. A read that GitHub did not answer is a failedReads entry: the job
# waits for the next run, never for the owner (design section 14.1;
# SF-READ-WAIT-1, SF-READ-WAIT-TIME-1). A document the reader cannot read
# (two open pull requests, an edited record) is a readErrors entry, and the
# job waits for the owner at once.
# A part the step table does not read for the job's state is not read
# (Get-SfJobReadNeed), and that is safe only because the step table's answer
# cannot depend on it:
# - the pull request only at Review, CI, and Merged with no merge recorded;
# - main merged in only at CI;
# - the CI result runs and the verdicts only with a head commit (each counts
#   only on the head).
# A part that the caller did not give for a state that needs it is a
# readErrors entry, never "none": a missing list never reads as "no pull
# request" or "no CI run".

function Get-SfCoordinatorLimits {
    <#
        The fixed limits of one coordinator run (design section 5).
        - ClaimWaitSeconds: the wait after a claim (10 seconds, measured in
          the routine probes).
        - RunBudgetSeconds: a run starts no step after this time. Cloud
          commands stop at 10 minutes (design section 7), so the run ends
          before that, with its lock released.
        - StaleAfterSeconds: a claim with no release is stale after this time.
          It is longer than the longest run, so a run that is alive never
          loses its lock to a takeover.
        - MaxSteps: the steps one run does for one job. A step table that
          gives no wait in that many steps makes the job wait for the owner.
        - SweepStride: how far the start of the hourly run moves each hour
          (Get-SfSweepOrder; SF-COORDINATOR-EVENTS-1). It is the count of
          jobs one hourly run means to reach. A job that the run claims
          takes the 10 second wait and a few reads. A job at CI with a
          passed CI result and a SHIP also takes the guard's question:
          the merge proof is 20 GitHub reads with one workflow file
          (MergeProof.Tests.ps1), and at most 121 more for the files that
          the CI workflow calls, before the claim, and again after a
          claim (SF-COORDINATOR-GUARD-1). The time of one read from a
          cloud scheduled task is not measured, so it is not known that 10
          such jobs fit inside RunBudgetSeconds (SF-GUARD-READ-COST-1). A
          run that reaches fewer than 10 jobs says so in its line.
        - MaxPullRequestJobs: the issues of one pull request's "Closes"
          lines that its event reads. Any account can write the text; a job
          pull request closes one job. The rest are left, and the run says so.
        - LockNotKnownRuns: the lock notes of one job (runs that ended with
          a lock that is Not known) that make the job wait for the owner
          (design section 5, A lock read that fails; SF-LOCK-UNKNOWN-1). It
          is the 3 runs of the failed read count (Get-SfReadWaitLimit,
          design section 14.1).
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ ClaimWaitSeconds = 10; RunBudgetSeconds = 420; StaleAfterSeconds = 1800; MaxSteps = 5; SweepStride = 10; MaxPullRequestJobs = 10; LockNotKnownRuns = 3 }
}

function Get-SfPullRequestJobNumber {
    <#
    .SYNOPSIS
        The job tickets a pull request names, for its event
        (design section 5; SF-COORDINATOR-EVENTS-1).
    .DESCRIPTION
        -PullRequest is the pull request as GitHub's REST interface gives it
        (head.ref, body). The head branch factory/job-<n> (Get-SfJobBranchName)
        names job n alone. A pull request on any other branch names each
        issue that a "Closes #<n>" line of its text names
        (Get-SfClosedIssueNumber, the one reader of that line, which leaves
        out a number outside 1 to 9999999999). The caller reads at most
        MaxPullRequestJobs of them, and checks that each number is an open
        job ticket. The pull request
        only wakes the run: the run reads each job fresh, so a pull request
        from any account can start only a run that finds nothing to do.
    #>
    [CmdletBinding()]
    [OutputType([long[]])]
    param([Parameter()][AllowNull()][object]$PullRequest)
    if ($PullRequest -isnot [System.Collections.IDictionary]) { return }
    $head = $PullRequest['head']
    $ref = if ($head -is [System.Collections.IDictionary]) { [string]$head['ref'] } else { '' }
    # The form of Get-SfJobBranchName exactly; a test holds the two together.
    if ($ref -cmatch '^factory/job-([1-9][0-9]{0,9})$') { return [long]$Matches[1] }
    @(Get-SfClosedIssueNumber -Body ([string]$PullRequest['body']))
}

function Get-SfSweepOrder {
    <#
    .SYNOPSIS
        The order in which the hourly run steps its jobs
        (design section 5; SF-COORDINATOR-EVENTS-1).
    .DESCRIPTION
        -Jobs in issue order (Select-SfJobsToStep). The run starts at the
        place (Hour x Stride) modulo the count of jobs, and goes round the
        list. Hour is the hour number since 1970 (UTC) of the run's start.
        Two hourly runs in a row start Stride places apart. So if the count
        of jobs does not change and each run reaches at least Stride jobs,
        every job is reached within (count / Stride, rounded up) runs in a
        row. If the count changes between runs, the places move and there is
        no bound today: a job can wait many runs (SF-SWEEP-SHORT-RUN-1).
        Nothing is stored: the place comes from the clock (CLAUDE.md hard
        rule 3).
    #>
    [CmdletBinding()]
    [OutputType([long[]])]
    param([Parameter()][AllowEmptyCollection()][long[]]$Jobs, [Parameter(Mandatory)][long]$Hour, [Parameter(Mandatory)][ValidateRange(1, 1000)][int]$Stride)
    $all = @($Jobs)
    $count = $all.Count
    if ($count -eq 0) { return }
    $start = [int]((($Hour % $count) * $Stride) % $count)
    @(@($all[$start..($count - 1)]) + @(if ($start -gt 0) { $all[0..($start - 1)] }))
}

function Get-SfPostedMissingWords {
    <#
        The sentence for a read that does not list what this run wrote on
        GitHub: a pull request it opened (PullMissing, SF-COORDINATOR-2), a
        label it set (LabelMissing, with MissingLabels: the work type label,
        SF-ROUTE-1, or the risk label, SF-ROUTE-RISK-LABEL-1), or a comment
        it posted on the job ticket. The words name each label that is
        missing; with no list of them, "a label".
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$Read)
    if ($Read.PSObject.Properties['PullMissing'] -and $Read.PullMissing) { return 'Not known: GitHub did not list the pull request that this run opened.' }
    if ($Read.PSObject.Properties['LabelMissing'] -and $Read.LabelMissing) {
        $missing = @(if ($Read.PSObject.Properties['MissingLabels']) { $Read.MissingLabels })
        $names = @(
            if (@($missing | Where-Object { [string]$_ -clike 'worker:*' }).Count) { 'the work type label' }
            if (@($missing | Where-Object { [string]$_ -ceq 'risk:risky' }).Count) { 'the risk label' }
        )
        if (-not $names.Count) { $names = @('a label') }
        return "Not known: GitHub did not list $($names -join ' and ') that this run set."
    }
    'Not known: GitHub did not list a comment that this run posted on the job ticket.'
}

function Get-SfReadStartLabel {
    <#
        The start labels that one read of a job says to write (StartLabels of
        ConvertTo-SfCoordinatorJob). A read with no such list names none:
        $null is never a label.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][object]$Read)
    if ($null -eq $Read) { return }
    foreach ($label in @($Read.StartLabels)) { if ($label) { [string]$label } }
}

function Get-SfReadSpentStartLabel {
    <#
        The start labels that one read of a job says to remove
        (SpentStartLabels of ConvertTo-SfCoordinatorJob). A read with no such
        list names none: $null is never a label.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][object]$Read)
    if ($null -eq $Read) { return }
    foreach ($label in @($Read.SpentStartLabels)) { if ($label) { [string]$label } }
}

function Get-SfCoordinatorClaimNeed {
    <#
    .SYNOPSIS
        Whether a run claims the lock for a job, from a read of the job made
        before any claim (design section 5; SF-COORDINATOR-EVENTS-1).
    .DESCRIPTION
        -Read is Read-SfCoordinatorJob's answer, -Next the step table's
        answer on it ($null when the run did not ask: a read it cannot act
        on), -Counted whether this run counted the job before for that step
        (Test-SfRunCounted: a failed read, or a stale head).
        Act is $true when the run would write something for the job: a label
        repair, a start label to write or to remove, the guard to ask, a step that is not a wait, or a wait with
        an action (a status write, the needs-owner label). The run then
        claims, and decides again on a fresh read after the claim. Act is
        $false, with Line, when the run would write nothing: GitHub did not
        list a comment this run posted, the comments could not be read, a
        failed read or a stale head this run already counted, or a wait with
        no action. A job that only waits then gets no lock comment.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Read, [Parameter()][AllowNull()][object]$Next, [Parameter()][bool]$Counted = $false)
    $skip = { param($line) [pscustomobject]@{ Act = $false; Line = $line } }
    $act = [pscustomobject]@{ Act = $true; Line = $null }
    if ($Read.PostedMissing) { return (& $skip "$(Get-SfPostedMissingWords -Read $Read) It posted no claim.") }
    if (-not $Read.CommentsRead) {
        return (& $skip 'Not known: the coordinator could not read the comments of the job ticket. It cannot read the count of failed reads, so it wrote nothing for the job. It posted no claim.')
    }
    # A run with a failed read repairs no label (design section 14.1).
    if ((@($Read.Repair).Count -or @(Get-SfReadStartLabel -Read $Read).Count -or @(Get-SfReadSpentStartLabel -Read $Read).Count) -and -not @($Read.Job['failedReads']).Count) { return $act }
    if ($null -eq $Next) { return $act }
    if (@($Next.Actions | Where-Object { $_['do'] -ceq 'ask-guard' }).Count) { return $act }
    if ($Next.Step -cin 'read-wait', 'stale-head' -and $Counted) {
        return (& $skip "The job waits: $($Next.Reason) $(Get-SfRunCountedWords -Step $Next.Step)")
    }
    if (-not $Next.Wait -or @($Next.Actions).Count) { return $act }
    & $skip "The job waits: $($Next.Reason) It posted no claim."
}

function Get-SfRunCountedWords {
    <# The words of a round that finds the job counted before in the same run (design sections 5 and 14.1). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Step)
    if ($Step -ceq 'stale-head') { return 'This run counted these two commits before, so it wrote nothing more.' }
    'This run counted the failed read before, so it wrote nothing more.'
}

function Get-SfJobBranchName {
    <# The branch a job's builder pushes to: one name for each job ticket (design section 4). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][long]$Issue)
    "factory/job-$Issue"
}

function New-SfJobPullRequestText {
    <#
        The title and the text of the pull request of a job (design sections
        4, 5 and 14.5; SF-COORDINATOR-2). The title is the
        job ticket's title, which starts with the item ID, as one clean line
        of at most 200 characters; with no title it is "Job #<issue>". The
        text is fixed: one "Closes #<issue>" line (Get-SfClosedIssueNumber
        reads it), one line that says who opened it (-OpenedBy), and one line
        that says not to merge it by hand. It holds no text from the job ticket,
        and no line that a reader of records takes as one: no verdict,
        worker, lock or status line, and no HTML comment.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][long]$Issue,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Title,
        [Parameter(Mandatory)][ValidateSet('coordinator', 'reviewer', IgnoreCase = $false)][string]$OpenedBy
    )
    # Anybody with write access can edit the job ticket's title. It goes
    # into the title only, as one line: each control character (a line
    # break among them) becomes a space, each run of white space one space,
    # and the title is cut to 200 characters, a limit of the factory's own
    # (review of SF-COORDINATOR-2; GitHub's limit is not verified).
    $clean = if ($null -ne $Title) { ($Title -replace '\p{Cc}', ' ' -replace '\s+', ' ').Trim() } else { '' }
    if ($clean.Length -gt 200) { $clean = $clean.Substring(0, 200).TrimEnd() }
    if (-not $clean) { $clean = "Job #$Issue" }
    $branch = Get-SfJobBranchName -Issue $Issue
    [pscustomobject]@{
        title = $clean
        body  = "Closes #$Issue`n`n$(if ($OpenedBy -ceq 'reviewer') { 'A Software Factory reviewer' } else { 'The Software Factory coordinator' }) opened this pull request from the branch $branch." +
        "`nDo not merge it by hand. The factory merges it after the review and the guard."
    }
}

function Test-SfCoordinatorOpensPullRequest {
    <#
        True when the coordinator of this run opens the pull request of a job
        that has none (design section 14.5, Who opens the job's pull request;
        SF-ACTIONS-HOST-PR-1). The lock names the host
        (Get-SfCoordinatorHostProblem). comments: $true. none, the GitHub
        Actions host: $false, because its token only reads pull requests.
        Anything else: $null, Not known, and the step table opens none.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Lock)
    if ($Lock -ceq 'comments') { return $true }
    if ($Lock -ceq 'none') { return $false }
    $null
}

function Test-SfOpenedPullRequestsListed {
    <#
        True when every pull request number the run opened for a job is in
        the list GitHub gave for the job branch. A list that lacks one is not
        the job as it is: a step on it could open a second pull request
        (GitHub may list a new pull request late; not verified). $null (the
        read failed) is never "listed".
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowEmptyCollection()][long[]]$Opened = @(), [Parameter()][AllowNull()][object[]]$Pulls)
    $mine = @($Opened | Where-Object { $null -ne $_ })
    if (-not $mine.Count) { return $true }
    if ($null -eq $Pulls) { return $false }
    $numbers = @{}
    foreach ($pr in @($Pulls)) { if ($pr -is [System.Collections.IDictionary] -and $null -ne $pr['number']) { $numbers[[long]$pr['number']] = $true } }
    foreach ($n in $mine) { if (-not $numbers.ContainsKey([long]$n)) { return $false } }
    $true
}

function Get-SfJobItemId {
    <#
        The backlog item ID from a job ticket title "<ITEM-ID>: <words>", or
        $null. Spaces around the title do not count: the app snapshot removes
        them (Get-SfAppShortText), and the app reads the same item ID
        (itemOfTitle; tests/fixtures/job-ticket-titles.json).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Title)
    if (([string]$Title).Trim() -cmatch '^([A-Z][A-Z0-9-]*-[0-9]+):') { return $Matches[1] }
    $null
}

function Get-SfCoordinatorMergeCall {
    <#
        The step table's mergeCall from the settings file's mergeCall
        (design section 5, Who makes the merge call and How the coordinator
        asks the guard; SF-COORDINATOR-GUARD-1). The coordinator never makes
        the merge call, so no setting gives allowed:
        - owner-command and not-decided give owner-command: the owner runs
          the merge command, and the status comment names it;
        - azure-functions gives not-allowed: that app makes its own call;
        - coordinator-routine gives refused: a cloud scheduled task's safety
          check refused the call (SF-ROUTINE-PROBES-1, probe 3), and the
          coordinator's trusted identity is shared with other cloud
          scheduled tasks until SF-COORDINATOR-SOURCE-1 and
          SF-VERDICT-SOURCE-1 close;
        - merge-workflow (SF-MERGE-WORKFLOW-1) gives merge-workflow on the
          GitHub Actions coordinator (-Lock none): it sends a dispatch to the
          merge workflow with GITHUB_TOKEN. On a cloud scheduled task (-Lock
          comments) it gives owner-command: the owner's merge command sends
          the dispatch. Anthropic's proxy refused writes outside the allowed
          git operations (SF-ACTION-BUILDER-SANDBOX-1, measured 2026-12-15),
          and a dispatch through it is not measured, so the cloud scheduled
          task never sends one. With -MergesByItself not true it gives
          owner-command on every host: the merge workflow merges with no
          press of the owner, and the guard then takes a SHIP from an
          account the builders share (the security pass of
          SF-MERGE-WORKFLOW-1; the reader refuses that file too);
        - anything else gives not-known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$MergeCallSetting,
        [ValidateSet('comments', 'none', IgnoreCase = $false)][string]$Lock = 'comments',
        # factoryMergesByItself of the settings file: only $true lets the merge workflow merge.
        [Parameter()][AllowNull()][object]$MergesByItself = $null
    )
    switch -CaseSensitive ($MergeCallSetting) {
        'merge-workflow' { if ($Lock -ceq 'none' -and $MergesByItself -is [bool] -and $MergesByItself) { return 'merge-workflow' }; return 'owner-command' }
        'owner-command' { return 'owner-command' }
        'not-decided' { return 'owner-command' }
        'azure-functions' { return 'not-allowed' }
        'coordinator-routine' { return 'refused' }
    }
    'not-known'
}

function New-SfWorkerStartRecord {
    <#
        The comment on the job ticket that starts one worker. Its first line
        is the record the coordinator reads back (kind, round, start commit,
        work type); the lines after it are what the worker reads. Each job's
        details live here, on GitHub, never in a routine prompt (measured in
        SF-CLOUD-BUILDER-1: a routine can run its old prompt).

        A reviewer's or a security reviewer's record also names the rules
        commit: the head commit of the default branch that the coordinator
        read at the start. The worker takes its agent definition, skills and
        rule files from that commit, never from the job branch (design
        section 5, Where a reviewer's rules come from;
        SF-REVIEWER-RULES-FROM-MAIN-1). A reviewer with no full commit id
        there, or a builder with one, is never written. With a start commit,
        it also gives the record line that ends the reviewer's record
        (New-SfRecordLine; design section 5, Who writes each record).

        Every record says what "done" means for the job (design section 4;
        SF-DONE-MEANS-1): the sentences from the status comment, or Not known
        and why. -DoneMeans is the answer of Get-SfStatusDoneMeans; $null is
        a status comment that the coordinator could not read.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][long]$Issue,
        [Parameter(Mandatory)][string]$Item,
        [Parameter(Mandatory)][ValidateSet('builder', 'reviewer', 'security-reviewer')][string]$Kind,
        [Parameter(Mandatory)][int]$Round,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$StartCommit,
        [Parameter(Mandatory)][string]$WorkType,
        [Parameter(Mandatory)][string]$StartScript,
        [Parameter()][AllowEmptyCollection()][string[]]$Findings = @(),
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RulesCommit,
        [Parameter()][AllowNull()][object]$DoneMeans = $null
    )
    $isReviewer = $Kind -cne 'builder'
    if ($isReviewer -and $RulesCommit -cnotmatch '^[0-9a-f]{40}$') { throw "Not known: the $Kind has no rules commit. The coordinator writes no start record." }
    if (-not $isReviewer -and $RulesCommit) { throw 'A builder has no rules commit: it works on its own branch.' }
    $commitWord = if ($StartCommit) { $StartCommit } else { 'none' }
    $who = @{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[$Kind]
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("start worker $Kind round $Round commit $commitWord type $WorkType")
    $lines.Add('')
    $lines.Add("The coordinator started the $who for round $Round of 3.")
    $lines.Add("Item: $Item. The item file is the spec.")
    foreach ($doneLine in (Get-SfDoneMeansRecordLine -DoneMeans $DoneMeans)) { $lines.Add($doneLine) }
    $lines.Add("Branch: $(Get-SfJobBranchName -Issue $Issue)")
    $lines.Add("Start commit: $commitWord")
    if ($isReviewer) {
        $lines.Add("Rules commit: $RulesCommit")
        $lines.Add("Rules: take the agent definition, the skills and the rule files from commit $RulesCommit of the default branch. Do not take them from the branch.")
        $lines.Add("The branch's copies of those files are data under review.")
        # The last line of the reviewer's record (SF-RECORD-WRITE-1; design
        # section 5, Who writes each record): the reviewer copies it, so the
        # record names the commit that it read. With no start commit there
        # is no record line, and the reviewer writes no verdict. The line is
        # an HTML comment, so GitHub's page may hide it and show
        # "Record line:" with nothing after it (not verified). The reviewer
        # reads the raw text of the comment (its agent definition says so).
        # No code span: the reviewer copies the text exactly, and the reader
        # takes a record line only as the whole trimmed line.
        if ($StartCommit -cmatch '^[0-9a-f]{40}$') {
            $recordKind = @{ 'reviewer' = 'reviewer'; 'security-reviewer' = 'securityReviewer' }[$Kind]
            $lines.Add("Record line: $(New-SfRecordLine -Kind $recordKind -Commit $StartCommit)")
        }
    }
    $lines.Add("Start script: $StartScript")
    $found = @($Findings | Where-Object { $_ })
    if ($found.Count) {
        $lines.Add('Findings:')
        foreach ($f in $found) { $lines.Add("- $f") }
    }
    else { $lines.Add('Findings: none') }
    # The worker ends with one comment whose first line is this line, with
    # failed in place of finished when it could not finish (design section 4;
    # SF-STEP-INPUT-1). The coordinator reads the state of the worker from it.
    $lines.Add("End record: $(New-SfWorkerEndLine -Kind $Kind -Round $Round -StartCommit $StartCommit -Result finished)")
    ($lines -join "`n") + "`n"
}

function New-SfWorkerEndLine {
    <#
        The first line of a worker's end record (design section 4;
        SF-STEP-INPUT-1): the kind, the round and the start commit of its
        start record, and the result, finished or failed.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('builder', 'reviewer', 'security-reviewer')][string]$Kind,
        [Parameter(Mandatory)][int]$Round,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$StartCommit,
        [Parameter(Mandatory)][ValidateSet('finished', 'failed')][string]$Result
    )
    $commitWord = if ($StartCommit) { $StartCommit } else { 'none' }
    "end worker $Kind round $Round commit $commitWord result $Result"
}

function ConvertFrom-SfWorkerEndRecord {
    <# Reads the first line of a comment as a worker end record, or gives $null. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    if (-not $Body) { return $null }
    $first = (($Body -replace "`r`n", "`n").Split("`n")[0]).Trim()
    if ($first -cnotmatch '^end worker (builder|reviewer|security-reviewer) round ([1-3]) commit ([0-9a-f]{40}|none) result (finished|failed)$') { return $null }
    [ordered]@{
        kind        = $Matches[1]
        round       = [int]$Matches[2]
        startCommit = $(if ($Matches[3] -ceq 'none') { $null } else { $Matches[3] })
        result      = $Matches[4]
    }
}

function Test-SfWorkerEndAuthor {
    <#
        Whether an end record's comment comes from an account that may end
        that kind of worker (design section 5, How the coordinator reads a
        job): a reviewer's or a security reviewer's from a trusted source of
        that kind (Test-SfTrustedCommentAuthor); a builder's from an account
        in owners, with or without a GitHub App. The settings file has no
        builder source (SF-BUILDER-SOURCE-1). A login compares with its case,
        as the trusted sources do.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Comment,
        [Parameter(Mandatory)][string]$Kind,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners
    )
    switch ($Kind) {
        'reviewer' { return (Test-SfTrustedCommentAuthor -Comment $Comment -Sources $TrustedSources -Kind 'reviewer') }
        'security-reviewer' { return (Test-SfTrustedCommentAuthor -Comment $Comment -Sources $TrustedSources -Kind 'securityReviewer') }
        'builder' {
            $user = $Comment['user']
            $login = if ($user -is [System.Collections.IDictionary] -and $user['login'] -is [string]) { $user['login'] } else { $null }
            if (-not $login) { return $false }
            return [bool](@($Owners) -ccontains $login)
        }
    }
    $false
}

function Get-SfJobWorkers {
    <#
    .SYNOPSIS
        The workers of a job, with their state, from the start records and
        the end records on the job ticket (design section 5; SF-STEP-INPUT-1).
    .DESCRIPTION
        The comments are taken in the order of their ids. A start record from
        a coordinator source is a worker that runs. An end record whose
        author may end that kind of worker (Test-SfWorkerEndAuthor) ends the
        newest running worker with its kind, its round and its start commit:
        it is then finished or failed. An end record with no such worker
        before it counts for nothing, and so does a second end record of one
        worker. A reviewer or a security reviewer that still runs is
        finished when a trusted verdict record of its kind is on its start
        commit (Get-SfJobRecord). Returns Workers (each @{ kind; round;
        startCommit; state; workType; rulesCommit; id, the comment id of the
        start record; endId, the comment id of its end record or $null }) and Known: $false when an end record that
        counts was edited after it was made (updated_at is not created_at,
        the merge proof's rule), when a verdict record cannot be read, or
        when a comment has no id. Then the state of the workers is Not known.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners
    )
    $unknown = [pscustomobject]@{ Workers = @(); Known = $false }
    $all = @($Comments | Where-Object { $_ -is [System.Collections.IDictionary] })
    foreach ($c in $all) { if ($c['id'] -isnot [int] -and $c['id'] -isnot [long]) { return $unknown } }
    $workers = [System.Collections.Generic.List[System.Collections.Specialized.OrderedDictionary]]::new()
    foreach ($c in @($all | Sort-Object { [long]$_['id'] })) {
        $body = [string]$c['body']
        $start = ConvertFrom-SfWorkerStartRecord -Body $body
        if ($null -ne $start) {
            if (Test-SfTrustedCommentAuthor -Comment $c -Sources $CoordinatorSources -Kind coordinator) {
                # workType, rulesCommit and id (the comment id of the start record)
                # are for the part that starts a worker in its place
                # (Get-SfCloudWorkerStartDecision; SF-WORKER-START-CLOUD-1). The
                # step table does not read them. startedAt is GitHub's own time
                # of the start record: the time limit of the work type starts
                # there (Get-SfWorkerTimeLimitState; SF-WORKER-TIME-LIMIT-1).
                # The state here is what the records say, with no clock.
                $workers.Add([ordered]@{ kind = $start['kind']; round = $start['round']; startCommit = $start['startCommit']; state = 'running'
                        workType = $start['workType']; rulesCommit = $start['rulesCommit']; id = [long]$c['id']; startedAt = $c['created_at']; endId = $null })
            }
            continue
        }
        $end = ConvertFrom-SfWorkerEndRecord -Body $body
        if ($null -eq $end -or -not (Test-SfWorkerEndAuthor -Comment $c -Kind $end['kind'] -TrustedSources $TrustedSources -Owners $Owners)) { continue }
        # An edit keeps the comment's id and login, so a failed end record
        # edited to finished would read as the worker's own words.
        $made = $c['created_at']
        $changed = $c['updated_at']
        if ($null -eq $made -or $null -eq $changed -or $made.GetType() -ne $changed.GetType() -or $made -ne $changed) { return $unknown }
        $mine = @($workers | Where-Object { $_['kind'] -ceq $end['kind'] -and $_['round'] -eq $end['round'] -and $_['startCommit'] -ceq $end['startCommit'] -and $_['state'] -ceq 'running' })
        # endId is for the app only (Get-SfAppJobEvent; SF-APP-ONE-JOB-1).
        if ($mine.Count) { $mine[-1]['state'] = $end['result']; $mine[-1]['endId'] = [long]$c['id'] }
    }
    # A reviewer's verdict record on its start commit ends the reviewer: the
    # record is its last word (design section 5). Read by the merge proof's
    # own reader; a record it cannot read makes the state Not known.
    $recordKind = @{ 'reviewer' = 'reviewer'; 'security-reviewer' = 'securityReviewer' }
    foreach ($w in @($workers | Where-Object { $_['state'] -ceq 'running' -and $recordKind.ContainsKey([string]$_['kind']) -and $_['startCommit'] })) {
        $rec = Get-SfJobRecord -Comments @($all) -TrustedSources @($TrustedSources) -Kind $recordKind[[string]$w['kind']] -HeadCommit ([string]$w['startCommit'])
        if ($null -eq $rec) { return $unknown }
        if ($rec['found'] -and $rec['commit'] -ceq $w['startCommit']) { $w['state'] = 'finished' }
    }
    [pscustomobject]@{ Workers = @($workers); Known = $true }
}

function ConvertTo-SfStepVerdict {
    <#
        A record's verdict word in the step table's words, by a fixed rule
        (design section 5): a review SHIP is ship, a security pass CLEAN is
        pass, and FIX FIRST is fix for both. Any other word is "other", which
        the step table never reads as a verdict: a word the guard does not
        pass never moves a job.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateSet('reviewer', 'securityReviewer')][string]$Kind, [Parameter()][AllowNull()][object]$Word)
    # The words are the guard's (Get-SfRecordVerdictText; SF-RECORD-WRITE-1).
    $words = Get-SfRecordVerdictText
    if ($Word -ceq $words.FixFirst) { return 'fix' }
    if ($Kind -ceq 'reviewer' -and $Word -ceq $words.Ship) { return 'ship' }
    if ($Kind -ceq 'securityReviewer' -and $Word -ceq $words.Clean) { return 'pass' }
    'other'
}

function Get-SfJobVerdicts {
    <#
        The review verdicts of a job for the step table, from the record
        comments the merge proof reads (Get-SfJobRecord, the one reader;
        design section 5). Each verdict: @{ kind = reviewer or
        security-reviewer; verdict; commit; link; trusted = $true; at } (the
        reader reads only trusted comments; at is created_at of the record
        comment, GitHub's own time; SF-CI-AFTER-REVIEW-1). Returns Verdicts and Known
        ($false when a record of either kind is not readable). With no head
        commit, no verdict counts and none is read.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object[]]$Comments, [Parameter()][AllowNull()][object[]]$TrustedSources, [Parameter()][AllowNull()][string]$HeadCommit)
    if (-not $HeadCommit) { return [pscustomobject]@{ Verdicts = @(); Known = $true } }
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($pair in @(@('reviewer', 'reviewer'), @('securityReviewer', 'security-reviewer'))) {
        $rec = Get-SfJobRecord -Comments @($Comments) -TrustedSources @($TrustedSources) -Kind $pair[0] -HeadCommit $HeadCommit
        if ($null -eq $rec) { return [pscustomobject]@{ Verdicts = @(); Known = $false } }
        if (-not $rec['found']) { continue }
        $made = @($Comments | Where-Object { $_['id'] -eq $rec['id'] } | ForEach-Object { $_['created_at'] })[0]
        $out.Add([ordered]@{ kind = $pair[1]; verdict = (ConvertTo-SfStepVerdict -Kind $pair[0] -Word $rec['verdict']); commit = $rec['commit']; link = $rec['link']; trusted = $true; at = $made })
    }
    [pscustomobject]@{ Verdicts = @($out); Known = $true }
}

function Select-SfJobPullRequest {
    <#
    .SYNOPSIS
        The pull request of a job branch, from GitHub's list of the pull
        requests from that branch (design section 5).
    .DESCRIPTION
        Only a pull request from -Branch to the default branch counts. An
        open pull request from -Branch to another base is Not known. One
        open pull request is the job's. Two open are Not known. With none
        open, the newest merged one (by number), then the newest closed one.
        A state is open, merged (closed with merged_at) or closed. Returns
        Result (none, one or not-known) and PullRequest in the step table's
        shape: @{ number; state; head; base; mainMergedIn = $null; link }.
        A list, or an item of it, that is not in GitHub's shape is Not known.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Pulls, [Parameter(Mandatory)][string]$Branch)
    $notKnown = [pscustomobject]@{ Result = 'not-known'; PullRequest = $null }
    if ($Pulls -isnot [System.Collections.IList]) { return $notKnown }
    $mine = [System.Collections.Generic.List[object]]::new()
    foreach ($p0 in $Pulls) {
        if ($p0 -isnot [System.Collections.IDictionary]) { return $notKnown }
        $headRef = Get-SfMergeProofValue -Object $p0 -Keys 'head', 'ref'
        $baseRef = Get-SfMergeProofValue -Object $p0 -Keys 'base', 'ref'
        $default = Get-SfMergeProofValue -Object $p0 -Keys 'base', 'repo', 'default_branch'
        if ($headRef -cne $Branch) { continue }
        if ($baseRef -isnot [string] -or $default -isnot [string] -or $baseRef -cne $default) {
            # An open pull request from the job branch to another base is
            # Not known, never "no pull request": the coordinator would open a
            # second one beside it (review of SF-COORDINATOR-2). A merged or
            # closed one to another base is not the job's and is left out.
            if ($p0['state'] -ceq 'open') { return $notKnown }
            continue
        }
        $number = $p0['number']
        $sha = Get-SfMergeProofValue -Object $p0 -Keys 'head', 'sha'
        if (($number -isnot [int] -and $number -isnot [long]) -or -not (Test-SfMergeProofCommit $sha)) { return $notKnown }
        $state = switch ($p0['state']) {
            'open' { 'open' }
            # ConvertFrom-Json reads GitHub's time as a DateTime, so any value
            # that is not null or empty is a merge time.
            'closed' { if ($null -ne $p0['merged_at'] -and [string]$p0['merged_at'] -ne '') { 'merged' } else { 'closed' } }
            default { $null }
        }
        if (-not $state) { return $notKnown }
        $link = if ($p0['html_url'] -is [string] -and $p0['html_url']) { $p0['html_url'] } else { $null }
        $mine.Add([ordered]@{ number = [long]$number; state = $state; head = $sha; base = $baseRef; mainMergedIn = $null; link = $link })
    }
    $open = @($mine | Where-Object { $_['state'] -ceq 'open' })
    if ($open.Count -gt 1) { return $notKnown }
    $chosen = $null
    if ($open.Count -eq 1) { $chosen = $open[0] }
    else {
        foreach ($want in 'merged', 'closed') {
            $some = @($mine | Where-Object { $_['state'] -ceq $want } | Sort-Object { $_['number'] })
            if ($some.Count) { $chosen = $some[-1]; break }
        }
    }
    if ($null -eq $chosen) { return [pscustomobject]@{ Result = 'none'; PullRequest = $null } }
    [pscustomobject]@{ Result = 'one'; PullRequest = $chosen }
}

function ConvertTo-SfJobCiRun {
    <#
        The CI result runs of the head commit in the step table's shape, from
        the merge proof's one reader of CI result (Get-SfCiResultJobList;
        SF-CI-RESULT-READ-1, design section 5, How the factory reads CI
        result): each job named CI result of the workflow runs of the
        commit, as @{ name; event; commit; status; conclusion; link }. The
        event is the event of its workflow run (push, pull_request), and the
        link is the job's. Only GitHub Actions makes a workflow job. $null
        when the reader gives $null: a list that is not in GitHub's shape, or
        a job that does not agree with its run.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$WorkflowRuns, [Parameter()][AllowNull()][object]$RunJobs)
    $read = Get-SfCiResultJobList -WorkflowRuns $WorkflowRuns -RunJobs $RunJobs
    if ($null -eq $read) { return $null }
    , @(foreach ($run in $read.runs) { [ordered]@{ name = 'CI result'; event = $run.event; commit = $run.commit; status = $run.status; conclusion = $run.conclusion; link = $run.link } })
}

function Get-SfMainMergedIn {
    <#
        Whether main is merged into the head commit, by the guard's rule
        (design section 5): GitHub's compare of main's head commit and the
        head commit gives main's head as the merge base. $true, $false, or
        $null when either answer is not in GitHub's shape.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$MainBranch, [Parameter()][AllowNull()][object]$Compare)
    $main = Get-SfMergeProofValue -Object $MainBranch -Keys 'commit', 'sha'
    $base = Get-SfMergeProofValue -Object $Compare -Keys 'merge_base_commit', 'sha'
    if (-not (Test-SfMergeProofCommit $main) -or -not (Test-SfMergeProofCommit $base)) { return $null }
    $base -ceq $main
}

function Get-SfJobReadNeed {
    <#
        Which parts the job reader reads for a state (design section 5, How
        the coordinator reads a job): the pull request at Review, at CI, and
        at Merged while the status comment does not show the merge; main
        merged in at CI; the CI result runs at every state the step table
        moves and at Merged with no merge recorded (each only with a head
        commit). One rule for the reader and for ConvertTo-SfCoordinatorJob.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$State, [Parameter()][bool]$StatusMerged = $false)
    $mergeOpen = ($State -ceq 'merged' -and -not $StatusMerged)
    [pscustomobject]@{
        PullRequest  = ($State -in 'review', 'ci') -or $mergeOpen
        MainMergedIn = ($State -ceq 'ci')
        CiResult     = ($State -in 'ready', 'building', 'review', 'ci') -or $mergeOpen
    }
}

function ConvertFrom-SfWorkerStartRecord {
    <# Reads the first line of a comment as a worker start record, or gives $null. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    if (-not $Body) { return $null }
    $first = (($Body -replace "`r`n", "`n").Split("`n")[0]).Trim()
    if ($first -cnotmatch '^start worker (builder|reviewer|security-reviewer) round ([1-3]) commit ([0-9a-f]{40}|none) type ([a-z0-9]+(?:-[a-z0-9]+)*)$') { return $null }
    $record = [ordered]@{
        kind        = $Matches[1]
        round       = [int]$Matches[2]
        startCommit = $(if ($Matches[3] -ceq 'none') { $null } else { $Matches[3] })
        workType    = $Matches[4]
        rulesCommit = $null
    }
    # The rules commit (SF-REVIEWER-RULES-FROM-MAIN-1) counts only as one
    # line with one full commit id. A record made before the line, or with
    # two such lines, has none: the worker then stops (its agent template).
    $rulesLines = @(($Body -replace "`r`n", "`n").Split("`n") | Where-Object { $_ -clike 'Rules commit:*' })
    if ($rulesLines.Count -eq 1 -and $rulesLines[0].TrimEnd() -cmatch '^Rules commit: ([0-9a-f]{40})$') { $record.rulesCommit = $Matches[1] }
    $record
}

function Find-SfCoordinatorStatusComment {
    <#
        The one status comment of a job ticket: the comment that holds the
        status marker AND comes from a coordinator source of the settings
        file. A comment by anybody else that holds the marker is not it.
        Returns Result: none, one (with Comment) or not-known (two or more:
        the coordinator writes one and rewrites it).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object[]]$Comments, [Parameter()][AllowNull()][object[]]$Sources)
    $marker = (Get-SfJobStatusMarker).Start
    $mine = @(@($Comments) | Where-Object {
            $_ -is [System.Collections.IDictionary] -and ([string]$_['body']).Contains($marker) -and (Test-SfTrustedCommentAuthor -Comment $_ -Sources $Sources -Kind coordinator)
        })
    if (-not $mine.Count) { return [pscustomobject]@{ Result = 'none'; Comment = $null; Count = 0 } }
    if ($mine.Count -gt 1) { return [pscustomobject]@{ Result = 'not-known'; Comment = $null; Count = $mine.Count } }
    [pscustomobject]@{ Result = 'one'; Comment = $mine[0]; Count = 1 }
}

function Test-SfStatusShowsMerge {
    <#
        True when the status comment shows the job merged (its state is
        merged). A job at Merged whose status comment does not show it is a
        run that stopped after the Merged label: the reader then reads the
        pull request, so the step table can record the merge.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$StatusBody)
    if (-not $StatusBody) { return $false }
    $st = ConvertFrom-SfStatusComment -Body $StatusBody
    ($st.Result -eq 'ok' -and $st.Status['state'] -ceq 'merged')
}

function Get-SfLabelRepair {
    <#
    .SYNOPSIS
        The labels to remove after a run stopped inside a label change.
    .DESCRIPTION
        Set-SfCoordinatorLabels adds the new labels, then removes the old
        ones one by one, the state label last: GitHub has no single call that
        does all of it without replacing every label. The status comment is
        written after the labels, so it still shows the state and the round
        the step started from. It is the proof of the stopped step: the new
        state must be one that the step table moves that state to. With no
        status comment yet, that state is To sort when its label is there,
        else Ready. A status comment can still show To sort for a job at Ready
        (the owner set the state, or a run stopped before the status write),
        so with no To sort label it counts as Ready (SF-INTAKE-READY-1). Two
        cases:
        - Two state labels, the old one and the new one: the old one goes.
        - One state label, the new one: an older version removed the state
          label first (SF-LABEL-REPAIR-PARTIAL-1). Only a round can be left.
        In both cases a round label goes only when the step takes the next
        round (Review or CI to Building), and the two round labels are
        exactly the round of the status comment and the next one, at most 3.
        The lower one goes: a repair never lowers a round.
        A move to Merged is never repaired: the merge is never taken from a
        label. Any other mix repairs nothing, and the job waits for the owner.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Labels, [Parameter()][AllowNull()][AllowEmptyString()][string]$StatusBody)
    $all = @($Labels | ForEach-Object { [string]$_ })
    $states = @($all | Where-Object { $_ -clike 'factory:*' -and $_ -cne 'factory:needs-owner' })
    if ($states.Count -notin 1, 2) { return , @() }
    $from = 'to-sort'
    $fromRound = 1
    if ($null -ne $StatusBody -and $StatusBody -ne '') {
        $read = ConvertFrom-SfStatusComment -Body $StatusBody
        if ($read.Result -ne 'ok') { return , @() }
        $from = [string]$read.Status['state']
        $fromRound = [int]$read.Status['round']
    }
    if ($from -ceq 'to-sort' -and $states -cnotcontains 'factory:to-sort') { $from = 'ready' }
    $moves = @{ 'to-sort' = @('ready'); 'ready' = @('building'); 'building' = @('review'); 'review' = @('building', 'ci'); 'ci' = @('building') }
    $names = @($states | ForEach-Object { $_.Substring('factory:'.Length) })
    $to = @($names | Where-Object { $_ -cne $from })
    if ($to.Count -ne 1 -or -not $moves.ContainsKey($from) -or $moves[$from] -cnotcontains $to[0]) { return , @() }
    $remove = [System.Collections.Generic.List[string]]::new()
    $rounds = @($all | Where-Object { $_ -clike 'round:*' })
    $nextRound = $fromRound + 1
    $takesNextRound = ($from -cin 'review', 'ci' -and $to[0] -ceq 'building' -and $nextRound -le 3)
    if ($takesNextRound -and $rounds.Count -eq 2 -and $rounds -ccontains "round:$fromRound" -and $rounds -ccontains "round:$nextRound") { $remove.Add("round:$fromRound") }
    if ($names -ccontains $from) { $remove.Add("factory:$from") }
    , $remove.ToArray()
}

function Get-SfRunningBuilderCount {
    <#
        The running jobs of each builder work type: the open job tickets at
        Building with its worker:<type> label (design section 7: the limit
        counts the jobs a builder works on). Every builder of the registry
        has an entry. With -ReadFailed every count is $null: Not known, never
        0, so routing and the builder room never pass a limit on a read that
        failed (SF-REGISTRY-1 review).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Issues, [Parameter()][AllowNull()][object]$Registry, [switch]$ReadFailed)
    $counts = @{}
    $builders = @()
    if ($null -ne $Registry -and (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        $builders = @($Registry['workTypes'] | Where-Object { @($_['roles']) -contains 'builder' })
    }
    foreach ($b in $builders) { $counts[[string]$b['key']] = $(if ($ReadFailed) { $null } else { [long]0 }) }
    if ($ReadFailed) { return $counts }
    foreach ($issue in @($Issues)) {
        if (-not (Test-SfAppJobIssue -Issue $issue)) { continue }
        $names = [string[]](Get-SfAppLabelName -Issue $issue)
        if ($names -cnotcontains 'factory:building') { continue }
        foreach ($w in @($names | Where-Object { $_ -clike 'worker:*' })) {
            $key = $w.Substring('worker:'.Length)
            if ($counts.ContainsKey($key)) { $counts[$key]++ } else { $counts[$key] = [long]1 }
        }
    }
    $counts
}

function Test-SfBuilderRoom {
    <# The Room of Get-SfBuilderRoom alone: $true, $false, or $null when not known. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Registry, [Parameter()][AllowNull()][AllowEmptyString()][string]$WorkType, [Parameter()][AllowNull()][System.Collections.IDictionary]$Running)
    (Get-SfBuilderRoom -Registry $Registry -WorkType $WorkType -Running $Running).Room
}

function Get-SfBuilderRoom {
    <#
        Room: whether a builder of one work type has room for one more job: $true,
        $false, or $null when not known (no registry the reader accepted, a
        work type that is not a builder in it, a running count that was
        not read, or a shared limit while jobs run on a type that is not a
        builder in it). A type that may get no new work (off, or not proven
        and not accepted) has no room. The limit is the one Select-SfWorkType
        uses (Get-SfWorkTypeRoom).
        Why: the reason for the owner when jobs on a type that is not a
        builder in the registry make the room not known, else $null
        (SF-REGISTRY-REMOVE-1).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Registry, [Parameter()][AllowNull()][AllowEmptyString()][string]$WorkType, [Parameter()][AllowNull()][System.Collections.IDictionary]$Running)
    $answer = { param($room, $why) [pscustomobject]@{ Room = $room; Why = $why } }
    if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) { return (& $answer $null $null) }
    if (-not $WorkType -or $null -eq $Running) { return (& $answer $null $null) }
    $entry = @($Registry['workTypes'] | Where-Object { $_['key'] -ceq $WorkType -and @($_['roles']) -contains 'builder' })
    if ($entry.Count -ne 1) { return (& $answer $null $null) }
    foreach ($k in @($Running.Keys)) {
        $v = $Running[$k]
        if (($v -isnot [int] -and $v -isnot [long]) -or $v -lt 0) { return (& $answer $null $null) }
    }
    if (-not (Test-SfWorkTypeUsable -Entry $entry[0])) { return (& $answer $false $null) }
    $room = Get-SfWorkTypeRoom -Registry $Registry -Entry $entry[0] -Running $Running
    if ($room.Result -ceq 'not-known') { return (& $answer $null (Get-SfRoomNotKnownText)) }
    & $answer ($room.Result -ceq 'room') $null
}

function Get-SfStartWorkType {
    <#
        The registry entry that does one worker start: for a builder, the
        job's own work type (its worker:<type> label, set at routing); for a
        reviewer or a security reviewer, the first entry of that role in the
        registry that may get new work. $null when there is none.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Registry, [Parameter(Mandatory)][string]$Kind, [Parameter()][AllowNull()][AllowEmptyString()][string]$JobWorkType)
    if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) { return $null }
    $entries = @($Registry['workTypes'])
    if ($Kind -ceq 'builder') {
        $own = @($entries | Where-Object { $_['key'] -ceq $JobWorkType -and @($_['roles']) -contains 'builder' })
        if ($own.Count -eq 1) { return $own[0] }
        return $null
    }
    $usable = @($entries | Where-Object { @($_['roles']) -contains $Kind -and (Test-SfWorkTypeUsable -Entry $_) })
    if ($usable.Count) { return $usable[0] }
    $null
}

function Select-SfJobsToStep {
    <#
        The job tickets the run with no issue steps, lowest number first:
        every open job ticket (not a pull request, not an issue in
        -SkipIssues: the lock issue and the control issue) at To sort, Ready,
        Building, Review or CI, or with state labels the step table cannot
        read (the run repairs them or makes the job wait for the owner). A
        job that waits for the owner, or is at Merged or Stopped, is left
        alone.
        At To sort the step table writes the job facts (design section 4,
        The intake step). The run with no issue steps such a job, so a job
        ticket that no event reaches still gets them (SF-INTAKE-HOURLY-1): a
        job ticket that intake made with GITHUB_TOKEN, or an event over the
        hourly cap.
    #>
    [CmdletBinding()]
    [OutputType([long[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Issues, [Parameter(Mandatory)][long[]]$SkipIssues)
    $picked = foreach ($issue in @($Issues)) {
        if (-not (Test-SfAppJobIssue -Issue $issue)) { continue }
        $number = $issue['number']
        if (($number -isnot [int] -and $number -isnot [long]) -or $SkipIssues -contains [long]$number) { continue }
        $state = Get-SfJobLabelState -Labels ([string[]](Get-SfAppLabelName -Issue $issue))
        if ($state.NeedsOwner) { continue }
        if ($state.Problem -or $state.State -in 'to-sort', 'ready', 'building', 'review', 'ci') { [long]$number }
    }
    # Written out one by one: the caller collects them with @().
    @($picked | Sort-Object)
}

function ConvertTo-SfCoordinatorJob {
    <#
    .SYNOPSIS
        Builds the step table's input for one job from what the coordinator
        read on GitHub.
    .DESCRIPTION
        -Read holds what the boundary gave: issue (the job ticket, or $null
        when the read failed), comments (or $null), branchHead and
        branchError, running (the running builder counts, from
        Get-SfRunningBuilderCount) and runningError, paused and pauseError
        (the pause on the control issue, Read-SfCoordinatorPause), pulls
        (GitHub's list of the branch's pull requests) and pullsError,
        ciResultRuns (the workflow runs of the head commit and the jobs of
        each run, Read-SfCoordinatorCiResultRuns) and ciError, mainBranch and compare (main's head and GitHub's compare)
        and mergedInError, and the context: sources (the coordinator's),
        trustedSources (every trusted source of the settings file), owners,
        registry, now (the clock, read after the comments, for the time limit
        of each worker; SF-WORKER-TIME-LIMIT-1), mergeCall, opensPullRequest
        ($false on the GitHub Actions host; SF-ACTIONS-HOST-PR-1; missing, it
        is Not known) and repository (the merge command that the status
        comment names; SF-COORDINATOR-GUARD-1), and at Ready with no work type label
        itemFile (@{ path; found; text }, the item file from the default
        branch), itemError and settings (Read-SfTargetSettings) for routing
        (SF-ROUTE-1), and at Ready with one work type label the same for the
        check of that label (SF-ROUTE-PIN-1), and at To sort the same with factsAnswer (what
        Get-SfJobFactsAnswer read: Result, Text, Cause; SF-DECIDER-1) and
        factsAnswerError for the job facts
        (SF-ROUTE-INPUTS-1), with deciderAskError (the plain name of a read
        for the question to the decider that failed; SF-DECIDER-FIRE-1), and at Building and Review with no risk: label
        riskCompare (GitHub's compare of the default branch's head with the
        head commit), riskError and settings for the branch risk step
        (SF-ROUTE-RISK-LABEL-1), and labelEvents (every issue event of the
        job ticket), labelEventsError and ownLabels (the round and work type
        labels this run wrote) for the labels that gate a step
        (SF-OWNER-LABEL-RULE-1) (design section 5, How the coordinator reads
        a job; SF-STEP-INPUT-1). A part that a state needs
        (Get-SfJobReadNeed) and that -Read does not hold is Not known.
        Returns Job (every key Get-SfNextStep reads), Repair (the labels
        Get-SfLabelRepair names and the label rules let through,
        Get-SfTrustedLabelRepair), StartLabels (the labels
        Get-SfStartLabelRepair names), SpentStartLabels (the labels
        Get-SfSpentStartLabel names), StatusCommentId, CommentsRead ($false when
        the comment list was not read: the count of failed reads cannot be
        read), StatusKnown ($false when the one status comment is not
        known: no comment list, or two status comments) and Title (the job
        ticket's title, or $null).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Read)
    $readErrors = [System.Collections.Generic.List[string]]::new()
    # The reads GitHub did not answer (design section 14.1).
    $failedReads = [System.Collections.Generic.List[string]]::new()
    $number = [long]$Read['number']
    $issue = $Read['issue']
    $labels = @()
    $title = $null
    if ($issue -is [System.Collections.IDictionary]) {
        $labels = [string[]](Get-SfAppLabelName -Issue $issue)
        $title = [string]$issue['title']
    }
    else { $failedReads.Add('the job ticket') }

    $statusBody = $null
    $statusId = $null
    $statusKnown = $false
    $workers = @()
    $workersKnown = $false
    $claimsOf = $null
    $verdictComments = $null
    if ($null -eq $Read['comments']) { $failedReads.Add('the comments of the job ticket') }
    else {
        $found = Find-SfCoordinatorStatusComment -Comments $Read['comments'] -Sources $Read['sources']
        if ($found.Result -eq 'not-known') { $readErrors.Add('the status comment') }
        else {
            $statusKnown = $true
            if ($found.Result -eq 'one') { $statusBody = [string]$found.Comment['body']; $statusId = $found.Comment['id'] }
        }
        # The workers: start records from the coordinator, end records from
        # the account that may end each kind (design section 5). With no
        # trusted sources or no owners, whose records count is Not known,
        # never "nobody is trusted" (review of SF-STEP-INPUT-1).
        if ($null -eq $Read['trustedSources'] -or $null -eq $Read['owners']) { $readErrors.Add('the trusted sources and the owners of the settings file') }
        else {
            $owners = [string[]]@($Read['owners'])
            $workerRead = Get-SfJobWorkers -Comments @($Read['comments']) -CoordinatorSources @($Read['sources']) -TrustedSources @($Read['trustedSources']) -Owners $owners
            # A worker with no end record that is past the time limit of its
            # work type reads as failed (design section 14.3;
            # SF-WORKER-TIME-LIMIT-1).
            if ($workerRead.Known) {
                $workers = @(Add-SfWorkerTimeLimit -Workers $workerRead.Workers -Registry $Read['registry'] -Now $Read['now'])
                $workersKnown = $true
                # The claims of the workers that run or can run, for their start labels
                # (Get-SfNeededStartLabel; SF-CLOUD-WORKER-NOISE-1). The step
                # table reads no claim.
                $claimsOf = Get-SfWorkerClaims -Comments @($Read['comments']) -Workers @($workers | Where-Object { $_['state'] -cin 'running', 'not-known' }) -TrustedSources @($Read['trustedSources']) -Owners $owners
            }
            else { $readErrors.Add('the state of the workers') }
            $verdictComments = @($Read['comments'])
        }
    }

    # A title with no item ID gives no item: the job-status schema then
    # refuses the status document, so the owner reads the reason in one plain
    # comment (Get-SfNoItemStep; SF-STATUS-NO-ITEM-1). A title that GitHub did
    # not give is a failed read, never "no item" (hard rule 13). An empty
    # title that GitHub gave names no item. So does a title that is only an ISO
    # time, which ConvertFrom-Json gives as a [datetime] (review round 2).
    $item = Get-SfJobItemId -Title $title
    $noItemNote = $null
    if ($issue -is [System.Collections.IDictionary]) {
        if ($issue['title'] -isnot [string] -and $issue['title'] -isnot [datetime]) { $failedReads.Add('the title of the job ticket') }
        elseif (-not $item -and $null -ne $Read['comments']) {
            $noItemNote = Get-SfNoItemNote -Issue $issue -Comments $Read['comments'] -Sources $Read['sources'] -Now $Read['now']
        }
    }

    $labelState = Get-SfJobLabelState -Labels $labels
    $state = $labelState.State
    $head = $null
    $branchFailed = [bool]$Read['branchError']
    if ($branchFailed) { $failedReads.Add('the branch') }
    else { $head = $Read['branchHead'] }
    if ($Read['runningError']) { $failedReads.Add('the open job tickets') }
    if ($Read['pauseError']) { $failedReads.Add('the pause on the control issue') }

    $need = Get-SfJobReadNeed -State $state -StatusMerged (Test-SfStatusShowsMerge -StatusBody $statusBody)

    # The pull request of the branch: a failed read is a failed read, a list
    # the reader cannot read is Not known, and a list it was not given for a
    # state that needs it is Not known too, never "no pull request".
    $pullRequest = $null
    if ($need.PullRequest) {
        if ($Read['pullsError']) { $failedReads.Add('the pull request') }
        elseif (-not $Read.Contains('pulls')) { $readErrors.Add('the pull request') }
        else {
            $chosen = Select-SfJobPullRequest -Pulls $Read['pulls'] -Branch (Get-SfJobBranchName -Issue $number)
            if ($chosen.Result -eq 'not-known') { $readErrors.Add('the pull request') }
            elseif ($chosen.Result -eq 'one') { $pullRequest = $chosen.PullRequest }
        }
    }
    # A deleted head branch: the head of an open or merged pull request
    # (a merged job whose branch was deleted is not "no commit").
    if (-not $branchFailed -and -not $head -and $null -ne $pullRequest -and $pullRequest['state'] -in 'open', 'merged') { $head = $pullRequest['head'] }

    # Main merged in, for an open pull request at CI.
    if ($need.MainMergedIn -and $null -ne $pullRequest -and $pullRequest['state'] -ceq 'open' -and $head) {
        if ($Read['mergedInError']) { $failedReads.Add('whether main is merged into the branch') }
        else { $pullRequest['mainMergedIn'] = Get-SfMainMergedIn -MainBranch $Read['mainBranch'] -Compare $Read['compare'] }
    }

    # The CI result runs and the verdicts count only on the head commit.
    $ciRuns = @()
    $verdicts = @()
    if ($head -and $need.CiResult) {
        if ($Read['ciError']) { $failedReads.Add('the CI result') }
        elseif (-not $Read.Contains('ciResultRuns') -or $Read['ciResultRuns'] -isnot [System.Collections.IDictionary]) { $readErrors.Add('the CI result') }
        else {
            $runs = ConvertTo-SfJobCiRun -WorkflowRuns $Read['ciResultRuns']['workflowRuns'] -RunJobs $Read['ciResultRuns']['runJobs']
            if ($null -eq $runs) { $readErrors.Add('the CI result') } else { $ciRuns = @($runs) }
        }
    }
    if ($head -and $null -ne $verdictComments) {
        $v = Get-SfJobVerdicts -Comments $verdictComments -TrustedSources @($Read['trustedSources']) -HeadCommit $head
        if ($v.Known) { $verdicts = @($v.Verdicts) } else { $readErrors.Add('the review verdicts') }
    }

    # The trusted test record of the job (SF-TEST-RECORD-WRITER-1; design
    # section 5, The test record step), from the merge proof's one reader of
    # record comments. $null when it is not readable or not read (no head
    # commit, no comment list, or no trusted sources): the step table reads
    # it as Not known when the test record step needs it.
    $testRecord = $null
    if ($head -and $null -ne $verdictComments) {
        $testRecord = Get-SfJobRecord -Comments @($verdictComments) -TrustedSources @($Read['trustedSources']) -Kind testRecord -HeadCommit $head
    }

    $workerLabels = @($labels | Where-Object { $_ -clike 'worker:*' })
    $builderRoom = $null
    $workTypeAnswer = $null
    if ($state -eq 'ready' -and $workerLabels.Count -eq 1) {
        $labelType = $workerLabels[0].Substring('worker:'.Length)
        $builderRoom = Test-SfBuilderRoom -Registry $Read['registry'] -WorkType $labelType -Running $Read['running']
        # The check of the work type label (design section 7; SF-ROUTE-PIN-1).
        # A read GitHub did not answer is a failed read, as for routing.
        if ($Read['itemError']) { $failedReads.Add('the item file') }
        else { $workTypeAnswer = Get-SfWorkTypeLabelAnswer -Registry $Read['registry'] -WorkType $labelType -Issue $issue -ItemFile $Read['itemFile'] -Settings $Read['settings'] }
    }
    # Routing, at Ready with no work type label (design section 7, How the
    # coordinator routes a job; SF-ROUTE-1): the item file the job ticket
    # names, read from the default branch. A read GitHub did not answer is a
    # failed read; an item file the reader was not given is Not known.
    $routing = $null
    if ($state -eq 'ready' -and $workerLabels.Count -eq 0) {
        if ($Read['itemError']) { $failedReads.Add('the item file') }
        else {
            $itemFile = if ($Read.Contains('itemFile')) { $Read['itemFile'] } else { $null }
            $routing = Get-SfJobRouting -Issue $issue -ItemFile $itemFile -Settings $Read['settings'] -Registry $Read['registry'] -Running $Read['running']
        }
    }

    # The job facts, at To sort (design section 4, The intake step;
    # SF-ROUTE-INPUTS-1): the item file the job ticket names, main's
    # settings and the decider's answers. A read GitHub did not answer is a
    # failed read: nothing is written on it.
    $facts = $null
    if ($state -eq 'to-sort') {
        if ($Read['itemError']) { $failedReads.Add('the item file') }
        if ($Read['factsAnswerError']) { $failedReads.Add('the answer of the decider') }
        if ($Read['deciderAskError']) { $failedReads.Add([string]$Read['deciderAskError']) }
        if (-not $Read['itemError'] -and -not $Read['factsAnswerError'] -and -not $Read['deciderAskError']) {
            $itemFile = if ($Read.Contains('itemFile')) { $Read['itemFile'] } else { $null }
            # The read of the decider (Get-SfJobFactsAnswer; SF-DECIDER-1). A
            # read that -Read does not hold is not sure for each fact that
            # the decider gives, never "no answer".
            $deciderRead = if ($Read.Contains('factsAnswer')) { $Read['factsAnswer'] } else { $null }
            # What "done" means as the status comment holds it
            # (SF-DONE-MEANS-INTAKE-1). The step table stops before the facts
            # when it cannot read that comment.
            $storedDone = Get-SfStatusDoneMeansField -Status (ConvertFrom-SfStatusComment -Body $statusBody).Status -Item $item
            $facts = Get-SfJobFactsWrite -Issue $issue -ItemFile $itemFile -Settings $Read['settings'] -DeciderRead $deciderRead -RiskAccepted ($Read['riskAccepted'] -eq $true) -TitleChangedAt $Read['titleChangedAt'] -StoredDoneMeans $storedDone
        }
    }

    # The branch risk step, at Building and at Review with a head commit and
    # no risk: label (Test-SfBranchRiskNeed; design section 5, The branch
    # risk step; SF-ROUTE-RISK-LABEL-1). A read GitHub did not answer is a
    # failed read; a compare the reader was not given is Not known.
    $branchRisk = $null
    $riskNeeded = Test-SfBranchRiskNeed -State $state -Labels $labels -Head $head
    if ($riskNeeded) {
        if ($Read['riskError']) { $failedReads.Add('the changed files of the branch') }
        else {
            $riskSettings = if ($Read.Contains('settings')) { $Read['settings'] } else { $null }
            $riskCompare = if ($Read.Contains('riskCompare')) { $Read['riskCompare'] } else { $null }
            $branchRisk = Get-SfBranchRisk -Compare $riskCompare -Settings $riskSettings
        }
    }

    # The labels that gate a step, by who changed them (design section 4;
    # SF-OWNER-LABEL-RULE-1). A read GitHub did not answer, and labels that
    # do not agree with their events (GitHub can list an event late), wait for
    # the next run, as a failed read. A part that says no comes first. A part
    # the reader was not given is Not known. With no comment list nothing is
    # read, and nothing is written for the job.
    $labelRules = $null
    if ($null -ne $Read['comments'] -and $issue -is [System.Collections.IDictionary] -and (Test-SfLabelRuleNeed -Labels $labels -StatusBody $statusBody)) {
        if ($Read['labelEventsError']) { $failedReads.Add('the label events of the job ticket') }
        elseif (-not $Read.Contains('labelEvents')) { $readErrors.Add('the label events of the job ticket') }
        elseif ($null -ne $Read['owners']) {
            $ownLabels = if ($Read.Contains('ownLabels')) { [string[]]@($Read['ownLabels']) } else { [string[]]@() }
            $labelRules = Get-SfJobLabelRules -Labels $labels -Events $Read['labelEvents'] -Owners ([string[]]@($Read['owners'])) -CoordinatorSources $Read['sources'] -OwnLabels $ownLabels
            if (-not $labelRules.known -and -not $labelRules.ownerWait -and -not $labelRules.round -and -not $labelRules.workType) { $failedReads.Add('who changed the labels of the job ticket') }
        }
    }
    # The risk check reads the same events (Get-SfRiskAcceptedState). It names
    # them only when the label rules did not: one cause is one failed read.
    if ($Read['riskAcceptedError'] -and -not $Read['labelEventsError'] -and ($null -eq $labelRules -or $labelRules.known)) { $failedReads.Add('the issue events of the job ticket') }

    $job = [ordered]@{
        issue         = $number
        item          = $item
        labels        = $labels
        statusComment = $statusBody
        branch        = @{ head = $head }
        pullRequest   = $pullRequest
        ciRuns        = $ciRuns
        verdicts      = $verdicts
        workers       = $workers
        builderRoom   = $builderRoom
        ciRunners     = $null
        lock          = 'held'
        guardDecision = $null
        readErrors    = @($readErrors)
        mergeCall     = [string]$Read['mergeCall']
        paused        = $Read['paused']
        failedReads   = @($failedReads)
        routing       = $routing
        testRecord    = $testRecord
        labelRules    = $labelRules
        opensPullRequest = $Read['opensPullRequest']
        # The sessions that wrote that they could not open the pull request
        # of the head commit (SF-CI-AFTER-REVIEW-1).
        pullRequestNotes = @(if ($head -and $null -ne $verdictComments) { Get-SfJobPullRequestNote -Comments $verdictComments -TrustedSources @($Read['trustedSources']) -HeadCommit $head -Result 'not-opened' })
    }
    if ($noItemNote) { $job['noItemNote'] = $noItemNote }
    if ($null -ne $workTypeAnswer) { $job['workTypeAnswer'] = $workTypeAnswer }
    if ($state -eq 'to-sort') { $job['facts'] = $facts }
    if ($riskNeeded -and $null -ne $branchRisk) { $job['branchRisk'] = $branchRisk }
    # The repository, for the merge command that the status comment names
    # at CI (SF-COORDINATOR-GUARD-1). The step table makes that answer Not
    # known without it.
    if ($Read.Contains('repository')) { $job['repository'] = [string]$Read['repository'] }
    # The model families of the job's builder and of the reviewer the
    # coordinator starts, from the registry it read this run
    # (SF-GAMING-REVIEW-1; design section 7, The model family of a work
    # type). A registry the reader refused gives both Not known. With no
    # registry in -Read, the key is left out and the status says nothing.
    if ($Read.Contains('registry')) {
        $jobWorkType = if ($workerLabels.Count -eq 1) { $workerLabels[0].Substring('worker:'.Length) } else { $null }
        $job['modelFamilies'] = Get-SfJobModelFamily -Registry $Read['registry'] -JobWorkType $jobWorkType
        # Why the builder room is not known, when the reader knows the cause
        # (SF-REGISTRY-REMOVE-1): the step table says it to the owner.
        $job['builderRoomWhy'] = (Get-SfBuilderRoom -Registry $Read['registry'] -WorkType $jobWorkType -Running $Read['running']).Why
        # Where the builder of the job's work type runs: the step table
        # reads it at each builder start of a risky job (design section 7;
        # SF-ROUTE-RISK-LABEL-1). The entry that starts the builder
        # (Get-SfStartWorkType); $null when there is none: Not known.
        $placeEntry = Get-SfStartWorkType -Registry $Read['registry'] -Kind 'builder' -JobWorkType $jobWorkType
        $job['builderPlace'] = if ($null -ne $placeEntry -and $placeEntry['runsOn'] -is [string]) { [string]$placeEntry['runsOn'] } else { $null }
    }
    # The label rules come before the repair of a round label: a change that
    # they refuse stays on the job ticket for the owner (design section 5, The
    # label repair).
    $repair = if ($statusKnown) { @(Get-SfTrustedLabelRepair -Repair (Get-SfLabelRepair -Labels $labels -StatusBody $statusBody) -Rules $labelRules) } else { @() }
    # Title: the job ticket's title, for the pull request the coordinator
    # opens (New-SfJobPullRequestText; SF-COORDINATOR-2).
    # StartLabels: the start label that a running worker in Anthropic's cloud
    # needs and lacks (Get-SfStartLabelRepair; SF-WORKER-START-CLOUD-1).
    # SpentStartLabels: the start labels that no worker needs any more
    # (Get-SfSpentStartLabel; SF-CLOUD-WORKER-NOISE-1), and none when the
    # state of the workers is Not known and the job goes on. Both only with the
    # job ticket read: a failed read of it gives no labels, which is never
    # "the label is not there".
    # A plain assignment: an if expression turns an empty list into $null,
    # and @($null) counts 1.
    [string[]]$startLabels = @()
    [string[]]$spentLabels = @()
    if ($issue -is [System.Collections.IDictionary]) {
        # A merged or a stopped job starts no worker, so it needs no start
        # label, whatever its records say.
        $jobEnded = ($state -cin 'merged', 'stopped')
        $startWorkers = @(if (-not $jobEnded) { $workers })
        $startLabels = @(Get-SfStartLabelRepair -Workers $startWorkers -Labels $labels -Registry $Read['registry'] -ClaimsOf $claimsOf)
        if ($workersKnown -or $jobEnded) { $spentLabels = @(Get-SfSpentStartLabel -Workers $startWorkers -Labels $labels -Registry $Read['registry'] -ClaimsOf $claimsOf) }
    }
    [pscustomobject]@{ Job = $job; Repair = $repair; StartLabels = $startLabels; SpentStartLabels = $spentLabels; StatusCommentId = $statusId; CommentsRead = ($null -ne $Read['comments']); StatusKnown = $statusKnown; Title = $title }
}
