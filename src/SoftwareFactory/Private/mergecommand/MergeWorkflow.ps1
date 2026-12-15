# The merge workflow (SF-MERGE-WORKFLOW-1; design section 5, The merge
# identity). Pure: no call leaves the process (CLAUDE.md hard rule 2). The
# reads and the dispatch are in Private/external/MergeWorkflowGitHub.ps1.
#
# The merge workflow is .github/workflows/factory-merge.yml in the target
# (Templates/bootstrap/factory-merge.yml). Its one job is the only job that
# holds a token of the merge GitHub App. Every part that asks for a merge
# sends a workflow_dispatch to it: the merge command on the PC, and the
# GitHub Actions coordinator. The job runs the merge command as the merge job
# (Invoke-SfJobMerge -MergeJob), so the guard runs again there.
#
# TWO RULES LIVE HERE:
# - The first step of the job (Get-SfMergeJobStartDecision): no token unless
#   the run is on the head of the default branch now. A re-run "will also use
#   the same GITHUB_SHA (commit SHA) and GITHUB_REF (git ref)" as its first
#   run (GitHub, Re-running workflows and jobs, read 2026-12-05).
# - The ask (Get-SfMergeRunAsk): a part sends a dispatch only after it read
#   the runs of the merge workflow, and never while a run for the same job,
#   pull request and commit waits or runs. A dispatch is a POST that the
#   boundary never retries (design section 14.1).

function Get-SfMergeWorkflowFile {
    <#
        The file name of the merge workflow in .github/workflows/ of the
        target. GitHub's workflow endpoints take the file name as the
        workflow id (REST, workflow runs, read 2026-12-05).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'factory-merge.yml'
}

function Get-SfMergeWorkflowPath {
    <# The path of the merge workflow in the target, as a workflow run gives it in path. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    '.github/workflows/' + (Get-SfMergeWorkflowFile)
}

function Get-SfMergeRunName {
    <#
        The name of one run of the merge workflow (its run-name): the job
        ticket, the pull request and the head commit that the guard allowed.
        The template's run-name gives the same text from the inputs of the
        dispatch (tests/unit/MergeWorkflow.Tests.ps1 holds the two together).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][long]$PullRequest,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit
    )
    "Factory merge: job $Job, pull request $PullRequest, commit $Commit"
}

function Get-SfMergeRunAsk {
    <#
    .SYNOPSIS
        Says whether a part may send a dispatch to the merge workflow for one
        job, pull request and commit.
    .DESCRIPTION
        -Runs: the workflow runs of the head commit of the default branch, as
        GitHub lists them (GET actions/runs?head_sha=, every page). The merge
        job runs only on that commit (Get-SfMergeJobStartDecision), so a run
        on an older commit of main can never merge, and the list stays short.
        A run counts when its path is the merge workflow, its event is
        workflow_dispatch, and its name (display_title) is -RunName.

        Do is one of:
        - wait: a run that counts is not completed. No second dispatch.
          Link is its html_url.
        - stop: (coordinator only) a run that counts ended, and none waits.
          The job waits for the owner: a second dispatch for the same commit
          would end the same way, and each coordinator run would send one.
        - dispatch: no run counts, or (merge-command only) each one ended.
          The owner's run of the merge command is the decision (hard rule 6),
          and it read the runs first, so the dispatch is not blind.
        - not-known: the list was not read. No dispatch (hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Runs,
        [Parameter(Mandatory)][string]$RunName,
        [Parameter(Mandatory)][ValidateSet('coordinator', 'merge-command', IgnoreCase = $false)][string]$Asker
    )
    $answer = { param($do, $url) [pscustomobject]@{ Do = $do; Link = $url } }
    if ($Runs -isnot [System.Collections.IList]) { return (& $answer 'not-known' $null) }
    $path = Get-SfMergeWorkflowPath
    $mine = @(foreach ($run in $Runs) {
            if ($run -isnot [System.Collections.IDictionary]) { continue }
            if ($run['path'] -cne $path -or $run['event'] -cne 'workflow_dispatch' -or $run['display_title'] -cne $RunName) { continue }
            $run
        })
    $link = { param($run) if ($run['html_url'] -is [string] -and $run['html_url'] -cmatch '^https://\S+$') { $run['html_url'] } else { $null } }
    $open = @($mine | Where-Object { $_['status'] -cne 'completed' })
    if ($open.Count) { return (& $answer 'wait' (& $link $open[0])) }
    if ($mine.Count -and $Asker -ceq 'coordinator') { return (& $answer 'stop' (& $link $mine[0])) }
    & $answer 'dispatch' $null
}

function Get-SfMergeRunEndedWords {
    <#
        The sentence for a merge run that ended for the head commit while the
        job is still at CI (the coordinator's ask stops). The owner reads it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'The merge workflow ran for the head commit, and the pull request is not merged. Read the log of the run on GitHub. Then run the merge command, or push a new commit to the pull request.'
}

function Get-SfMergeJobInputProblem {
    <#
        The sentence that refuses one input of the merge workflow, or $null
        when the three are good. job and pull-request are whole numbers from
        1, with at most 10 digits, so no cast can overflow; commit is a full
        commit id in lower case.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Job,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$PullRequest,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Commit
    )
    $number = '^[1-9][0-9]{0,9}$'
    if ($Job -cnotmatch $number) { return 'The merge job refuses the input job.' }
    if ($PullRequest -cnotmatch $number) { return 'The merge job refuses the input pull-request.' }
    if ($Commit -cnotmatch '^[0-9a-f]{40}$') { return 'The merge job refuses the input commit.' }
    $null
}

function Get-SfMergeJobStartDecision {
    <#
    .SYNOPSIS
        The first step of the merge job: may the job go on to the token step?
    .DESCRIPTION
        Design section 5, The merge identity. The step runs before the token
        step, so a refusal here means no token of the merge GitHub App.

        -RunCommit and -RunRef are GITHUB_SHA and GITHUB_REF of the run.
        -DefaultBranch and -DefaultHead are the default branch and its head
        commit, read from GitHub at the start of the job; empty when the read
        failed. -Job, -PullRequest and -Commit are the inputs of the dispatch,
        as text.

        Allowed only when all hold:
        - job and pull-request are whole numbers from 1, with at most 10
          digits; commit is a full commit id in lower case;
        - the default branch and its head are known;
        - RunRef is refs/heads/<default branch>: a dispatch on a job branch or
          on a tag named main is refused (GITHUB_REF is the "Branch or tag
          that received dispatch", Events that trigger workflows, read
          2026-12-05);
        - RunCommit is the head of the default branch now: a re-run of an old
          run, or a run that waited while main moved, is refused.

        The factory pin of design section 15 names a factory commit, not a
        commit of the target, and the settings file has no pin yet
        (SF-FACTORY-PIN-1). So the head of the default branch is the one
        commit that is allowed.

        Returns Allowed and Lines (plain sentences for the run's log).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RunCommit,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RunRef,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$DefaultBranch,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$DefaultHead,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Job,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$PullRequest,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Commit
    )
    $noToken = 'The merge job makes no token.'
    $refuse = { param([string[]]$why) [pscustomobject]@{ Allowed = $false; Lines = @($why) + $noToken } }
    # The inputs first: text that a later step casts or puts in a path.
    $bad = Get-SfMergeJobInputProblem -Job $Job -PullRequest $PullRequest -Commit $Commit
    if ($bad) { return (& $refuse $bad) }
    if (-not $DefaultBranch -or $DefaultHead -cnotmatch '^[0-9a-f]{40}$') {
        return (& $refuse 'Not known: the merge job could not read the head of the default branch.')
    }
    if ($RunRef -cne "refs/heads/$DefaultBranch") {
        return (& $refuse "The run is on the ref '$RunRef', not on the branch $DefaultBranch.")
    }
    if ($RunCommit -cne $DefaultHead) {
        return (& $refuse @(
                "The run is on commit $RunCommit. The head of $DefaultBranch is commit $DefaultHead."
                "A re-run keeps the commit of its first run. The merge job runs only on the head of $DefaultBranch."
            ))
    }
    [pscustomobject]@{ Allowed = $true; Lines = @("The run is on commit $(Get-SfShortCommit $DefaultHead), the head of $DefaultBranch. The merge job goes on.") }
}

function Send-SfMergeWorkflowAsk {
    <#
    .SYNOPSIS
        The owner's merge command asks the merge workflow for the merge call:
        at most one dispatch, never blind, then a read of what happened.
    .DESCRIPTION
        -Runs are the runs of -MainHead (the head of the default branch) that
        the merge command read with the merge proof. The ask
        (Get-SfMergeRunAsk -Asker merge-command) decides:
        - a run for this job, pull request and commit waits or runs: no
          dispatch (outcome running);
        - the list was not read: no dispatch (outcome not-known);
        - else one dispatch (Request-SfMergeWorkflowRun), never sent again.
        After the dispatch it reads the runs of -MainHead and the pull
        request again, and gives their state in the lines. A dispatch that
        threw counts as taken when the run is in the list after it. Else an
        HTTP 4xx answer is refused, and any other failure is Not known: the
        next run of the merge command reads the runs first, so it never sends
        a second dispatch for a run that GitHub took (CLAUDE.md hard rule 3).

        Returns Outcome (dispatched, running, refused or not-known) and Lines.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][long]$PullRequest,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit,
        [Parameter(Mandatory)][string]$Branch,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$MainHead,
        [Parameter()][AllowNull()][object]$Runs
    )
    $short = Get-SfShortCommit $Commit
    $lines = [System.Collections.Generic.List[string]]::new()
    $answer = { param($outcome) [pscustomobject]@{ Outcome = $outcome; Lines = $lines.ToArray() } }
    $runName = Get-SfMergeRunName -Job $Job -PullRequest $PullRequest -Commit $Commit
    $ask = Get-SfMergeRunAsk -Runs $Runs -RunName $runName -Asker merge-command
    if ($ask.Do -ceq 'wait') {
        $lines.Add("A run of the merge workflow for this commit waits or runs: $(if ($ask.Link) { $ask.Link } else { 'GitHub gave no link.' })")
        $lines.Add('The merge command sends no second dispatch.')
        return (& $answer 'running')
    }
    if ($ask.Do -cne 'dispatch') {
        $lines.Add('Not known: the merge command could not read the runs of the merge workflow.')
        $lines.Add('Nothing changed.')
        return (& $answer 'not-known')
    }
    $sendError = $null
    try { Request-SfMergeWorkflowRun -Repository $Repository -Branch $Branch -Job $Job -PullRequest $PullRequest -Commit $Commit }
    catch { $sendError = $_.Exception.Message }
    # The read after the dispatch: the run, and the pull request.
    $after = $null
    try {
        $listed = Read-SfMergeRuns -Repository $Repository -Commit $MainHead
        $after = Get-SfMergeRunAsk -Runs $listed -RunName $runName -Asker coordinator
    }
    catch { $after = $null }
    $seen = ($null -ne $after -and $after.Do -cin 'wait', 'stop')
    if ($null -ne $sendError -and -not $seen) {
        if ($sendError -cmatch '^GitHub answered HTTP 4[0-9][0-9] ') {
            $lines.Add('GitHub refused the dispatch to the merge workflow. Nothing merged.')
            $lines.Add($sendError)
            $lines.Add("Make sure that $(Get-SfMergeWorkflowPath) is on the branch $Branch.")
            return (& $answer 'refused')
        }
        $lines.Add('Not known: GitHub did not confirm the dispatch to the merge workflow.')
        $lines.Add('Run the merge command again. It reads the runs before it sends a dispatch.')
        return (& $answer 'not-known')
    }
    $lines.Add("The merge command asked the merge workflow for the merge call at commit $short.")
    if ($seen -and $after.Link) { $lines.Add("The merge workflow run: $($after.Link)") }
    elseif ($null -eq $after) { $lines.Add('Not known: the merge command could not read the runs of the merge workflow after the dispatch.') }
    else { $lines.Add('GitHub does not list the run yet. Read the runs of the merge workflow on GitHub.') }
    $pull = $null
    try { $pull = Read-SfCoordinatorPullRequest -Repository $Repository -PullRequest $PullRequest } catch { $pull = $null }
    if ($pull -isnot [System.Collections.IDictionary]) { $lines.Add("Not known: the merge command could not read pull request #$PullRequest again.") }
    elseif ($pull['merged'] -eq $true) { $lines.Add("Pull request #$PullRequest is merged.") }
    elseif ($pull['state'] -ceq 'open') { $lines.Add("Pull request #$PullRequest is open. The merge job merges it when the guard allows it again.") }
    else { $lines.Add("Pull request #$PullRequest is closed and not merged.") }
    & $answer 'dispatched'
}
