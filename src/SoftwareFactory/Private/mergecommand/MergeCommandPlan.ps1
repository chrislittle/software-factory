# The merge command's plan (SF-MERGE-COMMAND-1; design section 5, Who makes
# the merge call). Pure: no call leaves the process (CLAUDE.md hard rule 2).
# The boundary reads the answers (Read-SfMergeProofAnswer), the guard decides
# (Test-SfMergeAllowed), and this function says what the merge command does
# next, in order: the merge call, then the labels, then the status comment.
#
# HOW A RUN STAYS SAFE TO RUN AGAIN (hard rule 3). The merge call goes BEFORE
# the Merged label, so the label never says Merged for a pull request that is
# not merged (design section 5, How a step stays safe to run again). A run
# that stopped after the merge call finds the pull request merged: it makes no
# merge call, and it only finishes the labels and the status comment. A run
# that stopped after those finds nothing to do.
#
# A MERGE IS DECIDED BY THE GUARD (hard rule 12). The plan merges only on the
# guard's allow for the pull request's head commit, and the merge call carries
# that commit id. Everything the run writes after the merge is known before
# the merge call: a status comment that cannot be written stops the run before
# it merges, so the job never ends half written.
#
# UNKNOWN IS ITS OWN ANSWER (hard rule 13). A read that failed, or an answer
# outside its known set, is Not known: the plan does nothing.

function Get-SfMergeCommandStateWord {
    <# The state as the owner reads it (the words of the status comment). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][string]$State)
    $words = @{
        'to-sort' = 'To sort'; 'ready' = 'Ready'; 'building' = 'Building'; 'review' = 'Review'
        'ci' = 'CI'; 'merged' = 'Merged'; 'stopped' = 'Stopped'
    }
    if ($State -and $words.ContainsKey($State)) { return $words[$State] }
    'Not known'
}

function Get-SfMergeCommandRecordLink {
    <#
        The link (html_url) of the newest record comment of one kind on one
        commit, whose first line is "Verdict: <Verdict>", from a trusted source
        of that kind. The same comments the merge proof's record reader reads
        (Get-SfMergeProofRecord). $null when there is none, or no https link.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Comments,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Commit,
        [Parameter(Mandatory)][string]$Verdict
    )
    if ($Comments -isnot [System.Collections.IList]) { return $null }
    # The record line in the one form its writer gives (SF-RECORD-WRITE-1).
    $recordLine = New-SfRecordLine -Kind $Kind -Commit $Commit
    $mine = @(foreach ($comment in $Comments) {
            if ($comment -isnot [System.Collections.IDictionary] -or $comment['body'] -isnot [string]) { continue }
            $lines = @($comment['body'] -split '\r?\n')
            if ($lines[0].TrimEnd() -cne "Verdict: $Verdict") { continue }
            if (-not @($lines | Where-Object { $_.Trim() -ceq $recordLine }).Count) { continue }
            if (-not (Test-SfTrustedCommentAuthor -Comment $comment -Sources $TrustedSources -Kind $Kind)) { continue }
            if ($comment['id'] -isnot [int] -and $comment['id'] -isnot [long]) { continue }
            $comment
        })
    if (-not $mine.Count) { return $null }
    $newest = $mine | Sort-Object { [long]$_['id'] } | Select-Object -Last 1
    $link = $newest['html_url']
    if ($link -is [string] -and $link -cmatch '^https://\S+$') { return $link }
    $null
}

function Get-SfMergeCommandCiLink {
    <#
        The link (html_url) of the CI workflow's run on one commit: the
        pull_request run first, as the step table gives it. $null when there
        is none, or no https link.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$WorkflowRuns, [Parameter()][AllowNull()][string]$WorkflowPath, [Parameter(Mandatory)][string]$Commit)
    if ($WorkflowRuns -isnot [System.Collections.IList] -or -not $WorkflowPath) { return $null }
    $runs = @($WorkflowRuns | Where-Object {
            $_ -is [System.Collections.IDictionary] -and $_['head_sha'] -ceq $Commit -and $_['path'] -ceq $WorkflowPath -and
            $_['html_url'] -is [string] -and $_['html_url'] -cmatch '^https://\S+$'
        } | Sort-Object { if ($_['event'] -ceq 'pull_request') { 0 } else { 1 } })
    if (-not $runs.Count) { return $null }
    $runs[0]['html_url']
}

function Find-SfMergeCommandStatusComment {
    <#
        The job's status comment: the one comment that holds the status marker
        and comes from a coordinator source of main's settings (the rule the
        app uses, Test-SfAppCoordinatorAuthor). Result: none, one (with
        Comment, Id and the read document) or not-known (with Reason).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Comments, [Parameter()][AllowNull()][object[]]$Sources, [Parameter(Mandatory)][int]$Issue)
    if ($Comments -isnot [System.Collections.IList]) {
        return [pscustomobject]@{ Result = 'not-known'; Reason = 'Not known: the merge command could not read the comments of the job ticket.'; Comment = $null; Id = $null; Read = $null }
    }
    $marker = (Get-SfJobStatusMarker).Start
    $mine = @($Comments | Where-Object {
            $_ -is [System.Collections.IDictionary] -and ([string]$_['body']).Contains($marker) -and (Test-SfAppCoordinatorAuthor -Comment $_ -Sources $Sources)
        })
    if (-not $mine.Count) { return [pscustomobject]@{ Result = 'none'; Reason = $null; Comment = $null; Id = $null; Read = $null } }
    if ($mine.Count -gt 1) {
        return [pscustomobject]@{ Result = 'not-known'; Reason = "Not known: the job ticket has $($mine.Count) status comments from the coordinator."; Comment = $null; Id = $null; Read = $null }
    }
    $read = ConvertFrom-SfStatusComment -Body ([string]$mine[0]['body'])
    if ($read.Result -ne 'ok') { return [pscustomobject]@{ Result = 'not-known'; Reason = $read.Reason; Comment = $null; Id = $null; Read = $null } }
    if ($read.Status['issue'] -ne $Issue) {
        return [pscustomobject]@{ Result = 'not-known'; Reason = "Not known: the status comment names issue #$($read.Status['issue'])."; Comment = $null; Id = $null; Read = $null }
    }
    $id = $mine[0]['id']
    if ($id -isnot [int] -and $id -isnot [long]) {
        return [pscustomobject]@{ Result = 'not-known'; Reason = 'Not known: GitHub gave no id for the status comment.'; Comment = $null; Id = $null; Read = $null }
    }
    [pscustomobject]@{ Result = 'one'; Reason = $null; Comment = $mine[0]; Id = [long]$id; Read = $read.Status }
}

function New-SfMergeCommandStatus {
    <#
        The status document of a merged job (schema job-status v6) and its
        comment body, or Problem (a "Not known:" sentence) when it cannot be
        built. The reason is the step table's own sentence for a merge, so
        the coordinator finds nothing to write again. The count of failed
        reads is 0: the merge command read every proof it needed (design
        section 14.1), as the step table writes 0 after a run with no failed
        read. What "done" means stays as the coordinator's status document
        has it (SF-DONE-MEANS-1), as in every status write of the step table:
        only when it is for the item in the title of the job ticket now
        (SF-DONE-MEANS-INTAKE-1). When GitHub did not give the title, it stays
        with the old item: a title that was not read is not another item.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][int]$Issue,
        [Parameter(Mandatory)][string]$Head,
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels,
        # The coordinator's status document now: it gives the item, the round
        # with no round label, the work type with no work type label, and the
        # CI runners.
        [Parameter(Mandatory)][System.Collections.IDictionary]$Existing,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Proof,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Answers,
        [Parameter(Mandatory)][object]$Settings
    )
    $fail = { param($why) [pscustomobject]@{ Status = $null; Body = $null; Problem = "Not known: the merge command could not build the status comment: $why" } }
    $all = @($Labels)

    $roundLabels = @($all | Where-Object { $_ -clike 'round:*' })
    if ($roundLabels.Count -gt 1) { return (& $fail 'the job ticket has more than one round label.') }
    if ($roundLabels.Count -eq 1) {
        if ($roundLabels[0] -cnotmatch '^round:([1-3])$') { return (& $fail 'the round label is not round 1, 2 or 3.') }
        $round = [int]$Matches[1]
    }
    else { $round = [int]$Existing['round'] }

    $workerLabels = @($all | Where-Object { $_ -clike 'worker:*' })
    if ($workerLabels.Count -gt 1) { return (& $fail 'the job ticket has more than one work type label.') }
    $workType = if ($workerLabels.Count -eq 1) { $workerLabels[0].Substring('worker:'.Length) } else { $Existing['workType'] }

    $trusted = @($Settings.trustedSources)
    $reviewLink = Get-SfMergeCommandRecordLink -Comments $Answers['comments'] -TrustedSources $trusted -Kind reviewer -Commit $Head -Verdict (Get-SfRecordPassVerdict -Kind reviewer)
    if (-not $reviewLink) { return (& $fail 'no link to the review on the head commit.') }
    $ciLink = Get-SfMergeCommandCiLink -WorkflowRuns $Answers['headWorkflowRuns'] -WorkflowPath $Proof['ciWorkflowPath'] -Commit $Head
    if (-not $ciLink) { return (& $fail 'no link to the CI run on the head commit.') }

    # The security pass: needed when a changed path is risky by main's
    # settings, the rule the guard uses (Test-SfRiskyPath).
    $paths = Get-SfChangedPath -ChangedFiles $Proof['changedFiles']
    if ($null -eq $paths) { return (& $fail 'the list of changed files.') }
    $securityNeeded = Test-SfRiskyPath -Settings $Settings -Path $paths
    $security = [ordered]@{ needed = $securityNeeded; verdict = 'none'; commit = $null; link = $null }
    $pass = $Proof['securityPass']
    if ($pass -is [System.Collections.IDictionary] -and $pass['found'] -eq $true -and $pass['commit'] -ceq $Head) {
        $word = if ($pass['verdict'] -ceq (Get-SfRecordPassVerdict -Kind securityReviewer)) { 'pass' } else { 'fix' }
        $link = Get-SfMergeCommandRecordLink -Comments $Answers['comments'] -TrustedSources $trusted -Kind securityReviewer -Commit $Head -Verdict ([string]$pass['verdict'])
        if (-not $link) { return (& $fail 'no link to the security pass on the head commit.') }
        $security = [ordered]@{ needed = $securityNeeded; verdict = $word; commit = $Head; link = $link }
    }

    $ticket = $Answers['jobIssue']
    $title = if ($ticket -is [System.Collections.IDictionary] -and $ticket['title'] -is [string]) { $ticket['title'] } else { $null }
    $doc = [ordered]@{
        schemaVersion = 6
        issue         = $Issue
        item          = $Existing['item']
        state         = 'merged'
        round         = $round
        workType      = $workType
        ciRunners     = $Existing['ciRunners']
        review        = [ordered]@{ verdict = 'ship'; commit = $Head; link = $reviewLink }
        security      = $security
        ciResult      = [ordered]@{ result = 'passed'; commit = $Head; link = $ciLink }
        needsOwner    = [bool]($all -ccontains 'factory:needs-owner')
        failedReadRuns = 0
        failedReadSince = $null
        readWaitAt    = $null
        staleHead     = $null
        # Merged: no merge command is left to run (SF-READY-TO-MERGE-1).
        ownerMerge    = $null
        reason        = ('The pull request is merged at commit {0}.' -f (Get-SfShortCommit $Head))
        doneMeans     = Get-SfStatusDoneMeansField -Status $Existing -Item (Get-SfJobItemId -Title $title) -TitleNotRead:($null -eq $title)
        merge         = [ordered]@{ commit = $Head; reviewLink = $reviewLink; ciRunLink = $ciLink }
    }
    try { $body = ConvertTo-SfStatusComment -Status $doc }
    catch { return (& $fail 'the job-status schema refuses it.') }
    [pscustomobject]@{ Status = $doc; Body = $body; Problem = $null }
}

function Get-SfMergeCommandPlan {
    <#
    .SYNOPSIS
        What the merge command does for one job ticket and its pull request.
    .DESCRIPTION
        -Answers is what Read-SfMergeProofAnswer read, -Proof the merge proof
        New-SfMergeProof built from them, and -Decision the guard's answer
        for that proof (schema guard-decision v3), each as a hashtable.

        Returns Outcome, Commit, Lines (plain sentences for the owner),
        AddLabels, RemoveLabels, StatusBody, StatusCommentId and FirstLabels
        (the start labels and ready-to-merge on the job ticket, to remove
        before a label is added):
        - merge: make the merge call with Commit, then add and remove the
          labels, then write the status comment;
        - finish: the pull request is merged; only the labels and the status
          comment are left;
        - nothing-to-do: the job is merged and recorded;
        - refused: nothing is written (the head branch is not
          factory/job-<Job> in -Repository itself, the guard refused, the
          job is not at CI, the pull request is closed, or another part makes
          the merge call);
        - not-known: a read failed, an answer is outside its known set, or
          the job has a read wait (SF-READ-WAIT-TIME-1); nothing is written;
        - dispatch (SF-MERGE-WORKFLOW-1): the guard allowed, and mergeCall
          is merge-workflow, in the owner's run (-Mode owner). The merge
          command sends a dispatch to the merge workflow, and writes
          nothing. Dispatch then holds Branch (the default branch) and
          MainHead (its head commit, where the merge workflow runs).
        -Mode merge-job is the merge command in the merge job of the merge
        workflow. It merges only when mergeCall is merge-workflow, and only
        when the head of an open pull request is -AskedCommit, the commit of
        the dispatch.
        StatusBody is $null when no status comment is written. A job ticket
        with no status comment from the coordinator gets none from the merge
        command: the coordinator writes its own on its next run (the step
        table's record-merge step), and the app reads only the coordinator's.
    #>
    [CmdletBinding()]
    param(
        # The target repository, <owner>/<name>, as the owner gave it.
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Answers,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Proof,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Decision,
        [Parameter(Mandatory)][int]$Job,
        [Parameter(Mandatory)][int]$PullRequest,
        [ValidateSet('owner', 'merge-job', IgnoreCase = $false)][string]$Mode = 'owner',
        [AllowNull()][AllowEmptyString()][string]$AskedCommit
    )
    $result = {
        param($outcome, [string[]]$lines, $commit = $null, $add = @(), $remove = @(), $body = $null, $commentId = $null, $dispatch = $null)
        [pscustomobject]@{
            Outcome = $outcome; Commit = $commit; Lines = @($lines)
            AddLabels = @($add); RemoveLabels = @($remove); StatusBody = $body; StatusCommentId = $commentId
            Dispatch = $dispatch
            # No worker of a merged job needs a start label
            # (SF-CLOUD-WORKER-NOISE-1), and a merged job is not ready to
            # merge (SF-READY-TO-MERGE-1). No decision reads either label.
            FirstLabels = @(if ($outcome -cin 'merge', 'finish') { $labelNames | Where-Object { (Test-SfStartLabelName -Name $_) -or $_ -eq (Get-SfReadyLabelName) } })
        }
    }
    $notKnown = { param($why) & $result 'not-known' @($why, 'Nothing changed.') }
    $refused = { param([string[]]$why) & $result 'refused' (@($why) + 'Nothing changed.') }

    # ---- the pull request ----
    $pull = $Answers['pull']
    if ($pull -isnot [System.Collections.IDictionary]) { return (& $notKnown "Not known: the merge command could not read pull request #$PullRequest.") }
    $head = Get-SfMergeProofValue -Object $pull -Keys 'head', 'sha'
    if (-not (Test-SfMergeProofCommit $head)) { return (& $notKnown "Not known: GitHub gave no head commit for pull request #$PullRequest.") }
    $short = Get-SfShortCommit $head

    # ---- the job's own branch, in the target itself (SF-READY-PROOF-1) ----
    # Review finding SR-12: the proof binds the records to the head commit,
    # not the job ticket to the pull request. The builder pushes to
    # factory/job-<n> (design section 5), so a pull request of another
    # branch, or from a fork, is not this job's: its labels and status
    # comment must not be written. It comes before every other gate, for an
    # open and a merged pull request alike. GitHub's repository names ignore
    # case, so the names compare without case; the branch compares with case.
    $headRef = Get-SfMergeProofValue -Object $pull -Keys 'head', 'ref'
    if ($headRef -isnot [string] -or -not $headRef) { return (& $notKnown "Not known: GitHub gave no head branch for pull request #$PullRequest.") }
    $baseRepo = Get-SfMergeProofValue -Object $pull -Keys 'base', 'repo', 'full_name'
    if ($baseRepo -isnot [string] -or -not $baseRepo) { return (& $notKnown "Not known: GitHub gave no base repository for pull request #$PullRequest.") }
    if ($baseRepo -ne $Repository) {
        return (& $refused @("GitHub gave pull request #$PullRequest in $baseRepo, not in $Repository.", "The merge command merges only a pull request in $Repository."))
    }
    $wantRef = "factory/job-$Job"
    if ($headRef -cne $wantRef) {
        return (& $refused @("The head branch of pull request #$PullRequest is $headRef.", "The merge command merges only the branch $wantRef of job #$Job."))
    }
    $headRepo = Get-SfMergeProofValue -Object $pull -Keys 'head', 'repo', 'full_name'
    if ($headRepo -isnot [string] -or -not $headRepo) { return (& $notKnown "Not known: GitHub gave no head repository for pull request #$PullRequest.") }
    if ($headRepo -ne $Repository) {
        return (& $refused @("The head branch of pull request #$PullRequest is in $headRepo, not in $Repository.", 'The merge command merges no branch from a fork.'))
    }

    # ---- main's settings: who makes the merge call ----
    $settings = (ConvertFrom-SfMergeProofSettingsFile -File $Answers['settingsFile']).Read
    if ($null -eq $settings) { return (& $notKnown 'Not known: the merge command could not read the settings file on main.') }
    # The owner's run of the merge command is the decision (hard rule 6), so
    # it merges when the owner chose it (owner-command) or chose nothing yet
    # (not-decided: the coordinator then leaves the job at CI). When another
    # part makes the merge call, a second part would merge beside it.
    $mergeCall = [string]$settings.mergeCall
    # SF-MERGE-WORKFLOW-1: the merge job makes the merge call only when the
    # settings on main say the merge workflow makes it. With merge-workflow
    # the owner's run makes no merge call: it asks the merge workflow.
    if ($Mode -ceq 'merge-job' -and $mergeCall -cne 'merge-workflow') {
        return (& $refused @("The settings file on main says that mergeCall is $mergeCall.", 'The merge job merges only when mergeCall is merge-workflow.'))
    }
    # The security pass of SF-MERGE-WORKFLOW-1: the merge job merges with no
    # press of the owner. With factoryMergesByItself false the guard takes a
    # SHIP from an account the builders share. The reader refuses that file
    # too; this check holds when a reader change lets it through.
    if ($Mode -ceq 'merge-job' -and $settings.factoryMergesByItself -ne $true) {
        return (& $refused @('The settings file on main does not say that the factory merges by itself (factoryMergesByItself).', 'The merge job merges only when factoryMergesByItself is true.'))
    }
    $otherPart = @{ 'coordinator-routine' = 'the coordinator routine'; 'azure-functions' = 'the Azure Functions app' }
    if ($otherPart.ContainsKey($mergeCall)) {
        return (& $refused @("The settings file on main says that $($otherPart[$mergeCall]) makes the merge call.", 'The merge command merges only when mergeCall is owner-command or not-decided.'))
    }
    if ($mergeCall -cnotin 'owner-command', 'not-decided', 'merge-workflow') { return (& $notKnown 'Not known: the settings file on main does not say who makes the merge call.') }

    # ---- the job ticket: labels and status comment ----
    if ($Answers['labels'] -isnot [System.Collections.IList]) { return (& $notKnown 'Not known: the merge command could not read the labels of the job ticket.') }
    $labels = [System.Collections.Generic.List[string]]::new()
    foreach ($label in $Answers['labels']) {
        if ($label -isnot [System.Collections.IDictionary] -or $label['name'] -isnot [string]) { return (& $notKnown 'Not known: the merge command could not read the labels of the job ticket.') }
        $labels.Add($label['name'])
    }
    $labelNames = $labels.ToArray()
    $found = Find-SfMergeCommandStatusComment -Comments $Answers['comments'] -Sources @($settings.trustedSources) -Issue $Job
    if ($found.Result -eq 'not-known') { return (& $notKnown $found.Reason) }

    $isMerged = ($pull['merged'] -is [bool]) -and $pull['merged']
    $state = [string]$pull['state']

    if ($isMerged) {
        # A run that stopped after the merge call, or a merge by another hand:
        # no merge call. The labels and the status comment are finished only
        # when the head commit has its proof (the step table's rule for a
        # merged pull request).
        $stateLabels = @($labelNames | Where-Object { $_ -clike 'factory:*' -and $_ -cne 'factory:needs-owner' } | Sort-Object -Unique)
        $known = (($stateLabels -join ',') -cin 'factory:ci', 'factory:ci,factory:merged', 'factory:merged')
        if (-not $known) { return (& $notKnown "Not known: pull request #$PullRequest is merged, and the job ticket is not at CI or Merged.") }
        $trusted = @($settings.trustedSources)
        $ciPath = $Proof['ciWorkflowPath']
        $ciProblem = if ($ciPath -is [string] -and $ciPath) {
            Get-SfCiRunFinding -CiResult $Proof['ciResult'] -Commit $head -WorkflowPath $ciPath -Check ciResult -Label 'CI result' -NotKnownText 'not known'
        }
        else { 'no CI workflow' }
        # The guard's rule for the review (SF-VERDICT-SOURCE-1 review): when
        # the factory merges by itself, a SHIP from an account a builder, the
        # coordinator or the decider uses is no proof here either.
        $otherRoles = @(if ($settings.factoryMergesByItself -eq $true) { Get-SfOtherRoleLogin -Settings $settings })
        $reviewProblem = Get-SfRecordFinding -Record $Proof['review'] -TrustedSources $trusted -HeadCommit $head -Check review -Label 'Review' -SourceKind reviewer -PassVerdict (Get-SfRecordPassVerdict -Kind reviewer) -PassName 'SHIP verdict' `
            -NotKnownText 'not known' -NoneText 'none' -NotPassText 'not SHIP' -NotTrustedText 'not trusted' `
            -OtherRoleLogins $otherRoles -SharedText 'shared'
        if ($ciProblem -or $reviewProblem) {
            return (& $notKnown "Not known: pull request #$PullRequest is merged, and its head commit lacks the proof of the review or of the CI result.")
        }
        $add = @(if ($labelNames -cnotcontains 'factory:merged') { 'factory:merged' })
        $remove = @(if ($labelNames -ccontains 'factory:ci') { 'factory:ci' })
        $body = $null
        $commentId = $null
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("Pull request #$PullRequest is merged at commit $short. The merge command makes no merge call.")
        if ($found.Result -eq 'one') {
            $built = New-SfMergeCommandStatus -Issue $Job -Head $head -Labels $labelNames -Existing $found.Read -Proof $Proof -Answers $Answers -Settings $settings
            if ($built.Problem) { return (& $notKnown $built.Problem) }
            $shown = $found.Read
            $alreadyMerged = ($shown['state'] -ceq 'merged') -and ($shown['merge'] -is [System.Collections.IDictionary]) -and ($shown['merge']['commit'] -ceq $head)
            if (-not $alreadyMerged) { $body = $built.Body; $commentId = $found.Id }
        }
        else {
            $lines.Add('The job ticket has no status comment from the coordinator. The coordinator writes it on its next run.')
        }
        # A start label or ready-to-merge that an earlier run could not
        # remove is work too: a merged job ticket has none
        # (SF-CLOUD-WORKER-NOISE-1; SF-READY-TO-MERGE-1).
        $firstLeft = @($labelNames | Where-Object { (Test-SfStartLabelName -Name $_) -or $_ -eq (Get-SfReadyLabelName) }).Count
        if (-not $add.Count -and -not $remove.Count -and $null -eq $body -and -not $firstLeft) {
            $lines.Add('The job is at Merged. Nothing changed.')
            return (& $result 'nothing-to-do' $lines.ToArray() $head)
        }
        return (& $result 'finish' $lines.ToArray() $head $add $remove $body $commentId)
    }

    if ($state -ceq 'closed') { return (& $refused "Pull request #$PullRequest is closed and not merged.") }
    if ($state -cne 'open') { return (& $notKnown "Not known: pull request #$PullRequest is not open, merged or closed.") }

    $labelState = Get-SfJobLabelState -Labels $labelNames
    if ($labelState.Problem) { return (& $notKnown $labelState.Problem) }
    if ($labelState.State -cne 'ci') {
        return (& $refused @("The job is at $(Get-SfMergeCommandStateWord $labelState.State).", 'The merge command merges a job at CI only.'))
    }

    # The merge job merges only the commit of its dispatch: the guard of the
    # part that asked allowed that commit. A push after the ask is refused.
    if ($Mode -ceq 'merge-job' -and $AskedCommit -cne $head) {
        $askedShort = if (Test-SfMergeProofCommit $AskedCommit) { Get-SfShortCommit $AskedCommit } else { "'$AskedCommit'" }
        return (& $refused "The head of pull request #$PullRequest is commit $short. The request to the merge workflow names commit $askedShort.")
    }

    # ---- the guard: allow for this exact head, or no merge ----
    if ($Decision['decision'] -ceq 'refuse') {
        $reasonLines = @($Decision['reasons'] | ForEach-Object { [string]$_['text'] })
        return (& $refused (@('The guard refused the merge.') + $reasonLines))
    }
    if ($Decision['decision'] -cne 'allow') { return (& $notKnown 'Not known: the guard decision is not allow or refuse.') }
    if ($Decision['headCommit'] -cne $head -or $Decision['pullRequest'] -ne $PullRequest) {
        return (& $notKnown 'Not known: the guard decision is not for the head commit of this pull request.')
    }

    # The read wait of the job (design section 14.1; SF-READ-WAIT-TIME-1): the
    # guard does not know the mark, so the plan stops here, before the
    # dispatch and before the merge call.
    $readWait = Get-SfReadWaitStop -Comments $Answers['comments'] -Sources @($settings.trustedSources)
    if ($readWait) { return (& $notKnown $readWait) }

    # SF-MERGE-WORKFLOW-1: the owner's run asks the merge workflow, which
    # runs on the head of the default branch. It writes nothing itself.
    if ($mergeCall -ceq 'merge-workflow' -and $Mode -ceq 'owner') {
        $defaultBranch = Get-SfMergeProofValue -Object $pull -Keys 'base', 'repo', 'default_branch'
        $mainHead = $Proof['mainHeadCommit']
        if ($defaultBranch -isnot [string] -or -not $defaultBranch -or -not (Test-SfMergeProofCommit $mainHead)) {
            return (& $notKnown 'Not known: the merge command could not read the head of the default branch.')
        }
        $askLines = [System.Collections.Generic.List[string]]::new()
        $askLines.Add("The guard allowed the merge at commit $short.")
        foreach ($line in (Get-SfMergeCommandProofLines -Answers $Answers -Proof $Proof -Settings $settings -Head $head)) { $askLines.Add($line) }
        $askLines.Add('The settings file on main says that the merge workflow makes the merge call.')
        return (& $result 'dispatch' $askLines.ToArray() $head @() @() $null $null ([pscustomobject]@{ Branch = $defaultBranch; MainHead = $mainHead }))
    }

    # Everything written after the merge is known before it.
    $body = $null
    $commentId = $null
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("The guard allowed the merge at commit $short.")
    # SF-READY-PROOF-1 (review finding SR-01): who wrote each proof. Words
    # only: the guard decided above, and these lines change nothing.
    foreach ($line in (Get-SfMergeCommandProofLines -Answers $Answers -Proof $Proof -Settings $settings -Head $head)) { $lines.Add($line) }
    if ($found.Result -eq 'one') {
        $built = New-SfMergeCommandStatus -Issue $Job -Head $head -Labels $labelNames -Existing $found.Read -Proof $Proof -Answers $Answers -Settings $settings
        if ($built.Problem) { return (& $notKnown $built.Problem) }
        $body = $built.Body
        $commentId = $found.Id
    }
    else {
        $lines.Add('The job ticket has no status comment from the coordinator. The coordinator writes it on its next run.')
    }
    & $result 'merge' $lines.ToArray() $head @('factory:merged') @('factory:ci') $body $commentId
}

function Get-SfMergeCommandProofLines {
    <#
        The lines that say who wrote each proof for the head commit
        (SF-READY-PROOF-1, review finding SR-01; design section 5, The merge
        command): the review, the security pass and the layer-2 scan record,
        each with its verdict, the account and the GitHub App of its comment
        and its link, read by the one record reader (Get-SfJobRecord); then
        the CI result, with the link of its run. A CI result job has no
        account, and only GitHub Actions makes it (SF-CI-RESULT-READ-1).

        The test record is the fourth record (SF-FAIL-BEFORE-PASS-AFTER-1).
        When the test record check is off (Test-SfTestRecordOn), its line
        says that, and names no record. When the changed paths need no test
        record (Test-SfTestRecordNeeded), its line says that. A record's
        line names its base commit.

        The gaming answer comes next (SF-GAMING-REVIEW-1): the check is
        off (Test-SfGamingCheckOn), or the answer of the merge proof and the
        commit of the review it is in.

        When a record's account is one that a builder, the coordinator or the
        decider can also post as (Get-SfOtherRoleLogin, the compare without case, as the
        guard's), one more line says so, whatever factoryMergesByItself says:
        while the owner presses merge, the owner is the check, and he needs
        to know this. The lines decide nothing.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Answers,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Proof,
        [Parameter(Mandatory)][object]$Settings,
        [Parameter(Mandatory)][string]$Head
    )
    $short = Get-SfShortCommit $Head
    $trusted = @($Settings.trustedSources)
    $otherRoles = @(Get-SfOtherRoleLogin -Settings $Settings)
    $names = [ordered]@{ reviewer = 'Review'; securityReviewer = 'Security pass'; layer2ScanRecord = 'Layer-2 scan record'; testRecord = 'Test record' }
    foreach ($kind in @($names.Keys)) {
        $name = $names[$kind]
        # The test record check is off when main's settings file has no
        # testRecord section (Test-SfTestRecordOn): the line says so, and
        # names no record.
        if ($kind -ceq 'testRecord' -and -not (Test-SfTestRecordOn -Settings $Settings)) {
            "${name}: the check is off. The settings file on main has no testRecord section."
            continue
        }
        # With the check on, a job whose changed paths are all on the list
        # needs no test record, and the guard asks for none: the line says
        # that, from the guard's own classifier (review round 1). Changed
        # files that are not readable give no such line.
        if ($kind -ceq 'testRecord') {
            $changed = Get-SfChangedPath -ChangedFiles $Proof['changedFiles']
            if ($null -ne $changed -and -not (Test-SfTestRecordNeeded -Settings $Settings -Path $changed)) {
                "${name}: the pull request needs no record. Each changed path is on testRecord.notNeededPaths of the settings file on main."
                continue
            }
        }
        $record = Get-SfJobRecord -Comments $Answers['comments'] -TrustedSources $trusted -Kind $kind -HeadCommit $Head
        if ($null -eq $record) { "${name}: Not known. The merge command could not read the record."; continue }
        if (-not $record['found'] -or $record['commit'] -cne $Head) { "${name}: no record on commit $short."; continue }
        $login = [string]$record['login']
        $app = if ($record['app']) { "GitHub App $($record['app'])" } else { 'no GitHub App' }
        $link = if ($record['link']) { "Link: $($record['link'])" } else { 'No link.' }
        # A test record is for two commits: the line names its base commit.
        $baseWords = if ($kind -ceq 'testRecord' -and $record['base']) { " Base commit $(Get-SfShortCommit $record['base'])." } else { '' }
        "${name}: $($record['verdict']).$baseWords Account $login, $app. $link"
        if ($otherRoles -contains $login) { "${name}: a builder, the coordinator or the decider can also post as $login. This record can come from one of them." }
    }

    # The gaming answer (SF-GAMING-REVIEW-1; design section 5, The gaming
    # answer, The switch): a check that is off is said. With the check on,
    # the guard allowed only solves the problem on the head, so the other
    # lines are for a proof the guard did not read the same way. The
    # reviewer's own words never go into a line: only the fixed answer.
    $words = Get-SfGamingAnswerText
    if (-not (Test-SfGamingCheckOn -Settings $Settings)) {
        'Gaming answer: the check is off. The settings file on main does not set gamingCheck to true.'
    }
    else {
        $gaming = $Proof['gaming']
        if ($gaming -isnot [System.Collections.IDictionary]) { 'Gaming answer: Not known. The merge command could not read the gaming answer.' }
        elseif ($gaming['found'] -ne $true -or $gaming['commit'] -cne $Head) { "Gaming answer: no answer on commit $short." }
        elseif ($gaming['answer'] -ceq $words.Solves) { "Gaming answer: $($words.Solves), in the review on commit $short." }
        else { "Gaming answer: the review on commit $short does not say ""$($words.Solves)""." }
    }

    # The CI result runs are the CI result jobs of the workflow runs
    # (SF-CI-RESULT-READ-1), and only GitHub Actions makes a workflow job.
    # These lines come only after the guard allowed, so the jobs passed.
    $ciPath = $Proof['ciWorkflowPath']
    $ciLink = Get-SfMergeCommandCiLink -WorkflowRuns $Answers['headWorkflowRuns'] -WorkflowPath $ciPath -Commit $Head
    $linkWords = if ($ciLink) { "Link: $ciLink" } else { 'No link.' }
    "CI result: passed. GitHub Actions ran the CI result job. A job has no account. $linkWords"
}

function Get-SfMergeParentLines {
    <#
        What the merge command says after a merge call that merged
        (SF-READY-PROOF-1, review finding SR-12): whether the merge commit is
        on the main the guard checked. -Parents: the parents of the merge
        commit (Get-SfCommitParent), or $null when the read failed.
        GitHub's "Get a commit" page does not give the order of the parents
        (read 2026-11-29), so the parent on main is the one parent that is
        not the head commit. Not one such parent, or a failed read, is Not
        known. Words only: the merge is done.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][object[]]$Parents,
        [Parameter(Mandatory)][string]$MergeCommit,
        [Parameter(Mandatory)][string]$HeadCommit,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$MainHead
    )
    $merge = Get-SfShortCommit $MergeCommit
    $tail = 'cannot say whether main changed after the guard checked.'
    if ($null -eq $Parents) { return @("Not known: the merge command could not read the parents of merge commit $merge. It $tail") }
    if (-not (Test-SfMergeProofCommit $MainHead)) { return @("Not known: the merge proof has no head commit of main. The merge command $tail") }
    $onMain = @($Parents | Where-Object { $_ -cne $HeadCommit })
    if ($onMain.Count -ne 1) {
        return @("Not known: merge commit $merge does not have one parent on main. The merge command $tail")
    }
    $parent = Get-SfShortCommit $onMain[0]
    if ($onMain[0] -ceq $MainHead) { return @("The merge commit $merge is on commit $parent of main. The guard checked main at that commit.") }
    @(
        "The merge commit $merge is on commit $parent of main. The guard checked main at commit $(Get-SfShortCommit $MainHead)."
        "main changed after the guard checked. Look at CI result on main for commit $merge."
    )
}
