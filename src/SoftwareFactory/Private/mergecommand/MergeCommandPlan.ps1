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
    $recordLine = "<!-- software-factory:record kind=$Kind commit=$Commit -->"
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
        The status document of a merged job (schema job-status v2) and its
        comment body, or Problem (a "Not known:" sentence) when it cannot be
        built. The reason is the step table's own sentence for a merge, so
        the coordinator finds nothing to write again. The count of failed
        reads is 0: the merge command read every proof it needed (design
        section 14.1), as the step table writes 0 after a run with no failed
        read.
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
    $reviewLink = Get-SfMergeCommandRecordLink -Comments $Answers['comments'] -TrustedSources $trusted -Kind reviewer -Commit $Head -Verdict 'SHIP'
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
        $word = if ($pass['verdict'] -ceq 'CLEAN') { 'pass' } else { 'fix' }
        $link = Get-SfMergeCommandRecordLink -Comments $Answers['comments'] -TrustedSources $trusted -Kind securityReviewer -Commit $Head -Verdict ([string]$pass['verdict'])
        if (-not $link) { return (& $fail 'no link to the security pass on the head commit.') }
        $security = [ordered]@{ needed = $securityNeeded; verdict = $word; commit = $Head; link = $link }
    }

    $doc = [ordered]@{
        schemaVersion = 2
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
        reason        = ('The pull request is merged at commit {0}.' -f (Get-SfShortCommit $Head))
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
        for that proof (schema guard-decision v1), each as a hashtable.

        Returns Outcome, Commit, Lines (plain sentences for the owner),
        AddLabels, RemoveLabels, StatusBody and StatusCommentId:
        - merge: make the merge call with Commit, then add and remove the
          labels, then write the status comment;
        - finish: the pull request is merged; only the labels and the status
          comment are left;
        - nothing-to-do: the job is merged and recorded;
        - refused: nothing is written (the guard refused, the job is not at
          CI, the pull request is closed, or another part makes the merge call);
        - not-known: a read failed or an answer is outside its known set;
          nothing is written.
        StatusBody is $null when no status comment is written. A job ticket
        with no status comment from the coordinator gets none from the merge
        command: the coordinator writes its own on its next run (the step
        table's record-merge step), and the app reads only the coordinator's.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Answers,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Proof,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Decision,
        [Parameter(Mandatory)][int]$Job,
        [Parameter(Mandatory)][int]$PullRequest
    )
    $result = {
        param($outcome, [string[]]$lines, $commit = $null, $add = @(), $remove = @(), $body = $null, $commentId = $null)
        [pscustomobject]@{
            Outcome = $outcome; Commit = $commit; Lines = @($lines)
            AddLabels = @($add); RemoveLabels = @($remove); StatusBody = $body; StatusCommentId = $commentId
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

    # ---- main's settings: who makes the merge call ----
    $settings = (ConvertFrom-SfMergeProofSettingsFile -File $Answers['settingsFile']).Read
    if ($null -eq $settings) { return (& $notKnown 'Not known: the merge command could not read the settings file on main.') }
    # The owner's run of the merge command is the decision (hard rule 6), so
    # it merges when the owner chose it (owner-command) or chose nothing yet
    # (not-decided: the coordinator then leaves the job at CI). When another
    # part makes the merge call, a second part would merge beside it.
    $mergeCall = [string]$settings.mergeCall
    $otherPart = @{ 'coordinator-routine' = 'the coordinator routine'; 'azure-functions' = 'the Azure Functions app' }
    if ($otherPart.ContainsKey($mergeCall)) {
        return (& $refused @("The settings file on main says that $($otherPart[$mergeCall]) makes the merge call.", 'The merge command merges only when mergeCall is owner-command or not-decided.'))
    }
    if ($mergeCall -cnotin 'owner-command', 'not-decided') { return (& $notKnown 'Not known: the settings file on main does not say who makes the merge call.') }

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
        # the factory merges by itself, a SHIP from an account a builder or
        # the coordinator uses is no proof here either.
        $otherRoles = @(if ($settings.factoryMergesByItself -eq $true) { Get-SfOtherRoleLogin -Settings $settings })
        $reviewProblem = Get-SfRecordFinding -Record $Proof['review'] -TrustedSources $trusted -HeadCommit $head -Check review -Label 'Review' -SourceKind reviewer -PassVerdict 'SHIP' -PassName 'SHIP verdict' `
            -NotKnownText 'not known' -NoneText 'none' -NotPassText 'not SHIP' -NotTrustedText 'not trusted' `
            -OtherRoleLogins $otherRoles -SharedText 'shared'
        if ($ciProblem -or $reviewProblem) {
            return (& $notKnown "Not known: pull request #$PullRequest is merged, and the review or the CI result for its head commit is missing.")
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
        if (-not $add.Count -and -not $remove.Count -and $null -eq $body) {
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

    # ---- the guard: allow for this exact head, or no merge ----
    if ($Decision['decision'] -ceq 'refuse') {
        $reasonLines = @($Decision['reasons'] | ForEach-Object { [string]$_['text'] })
        return (& $refused (@('The guard refused the merge.') + $reasonLines))
    }
    if ($Decision['decision'] -cne 'allow') { return (& $notKnown 'Not known: the guard decision is not allow or refuse.') }
    if ($Decision['headCommit'] -cne $head -or $Decision['pullRequest'] -ne $PullRequest) {
        return (& $notKnown 'Not known: the guard decision is not for the head commit of this pull request.')
    }

    # Everything written after the merge is known before it.
    $body = $null
    $commentId = $null
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("The guard allowed the merge at commit $short.")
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
