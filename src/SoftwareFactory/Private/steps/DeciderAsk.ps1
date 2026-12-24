# How the coordinator asks the decider at To sort (design section 6, How the
# coordinator asks the decider; SF-DECIDER-FIRE-1).
#
# One ask is two writes: the question record (New-SfDeciderAskRecord), then
# one dispatch of the decider workflow. The run of the workflow has the id of
# the question record in its name, so "is the decider started for this
# question" is a fact on GitHub, not a memory (hard rule 3).
#
# The rules, each with its test in tests/unit/DeciderAsk.Tests.ps1:
#   - One series, one start. A series starts when an owner last removed
#     factory:needs-owner. A question record or a run of the decider
#     workflow for the job in the series means "asked already". A comment
#     can be deleted or edited, and the run on GitHub's list stays, so the
#     run bounds the Claude use (review of SF-DECIDER-FIRE-1).
#   - The 30 minutes go from the earliest question or run of the series, so
#     a later one never makes the wait longer.
#   - A question never ends a wait for the owner: when no owner removed the
#     label, no question counts and the coordinator asks nothing. A read
#     wait that the coordinator ended itself is no such wait (design section
#     14.1; SF-READ-WAIT-TIME-1).
#
# Every function is pure: no call leaves the process (hard rule 2). The reads
# and the dispatch are in Private/external/DeciderGitHub.ps1.

function Get-SfDeciderWorkflowFile {
    <# The file name of the decider workflow in .github/workflows/ of the target (design section 5, The decider's identity). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'factory-decider.yml'
}

function Get-SfDeciderRunName {
    <#
        The name of one run of the decider workflow (its run-name): the job
        ticket and the comment id of the question record. The workflow file
        gives the same text from its inputs job and question
        (SF-DECIDER-WORKFLOW-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$Job, [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$Question)
    "Factory decider: job $Job, question $Question"
}

function Get-SfDeciderStartMinutes {
    <#
        How old a question must be before the coordinator sends its dispatch
        in a later run. A new run can be missing from GitHub's list for a
        short time (not measured), and a dispatch then would be a second one.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    2
}

function Get-SfDeciderWaitWords {
    <# The reason of a job that waits for the decider: one text for the ask and for each later run, so no later run writes the status again. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'The coordinator asked the decider for the job facts. The job waits for the answer.'
}

function Get-SfDeciderTooNewWords {
    <# The run line for a new question with no run on the list: nobody can say yet if the decider started. The status gets it only with the count of failed reads set to 0. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'Not known: GitHub lists no run of the decider workflow for the new question yet. A later run reads the list again.'
}

function Test-SfDeciderWorkflowOn {
    <#
        True when the registry has the decider workflow (decider-workflow) in
        the role decider, and it may get new work (Test-SfWorkTypeUsable). An
        answer from any other place counts for nothing (design section 3a),
        so the coordinator asks no other decider. A registry that was not
        read is false: nothing is asked.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Registry)
    if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) { return $false }
    [bool]@($Registry['workTypes'] | Where-Object { $_['key'] -ceq 'decider-workflow' -and @($_['roles']) -ccontains 'decider' -and (Test-SfWorkTypeUsable -Entry $_) }).Count
}

function Get-SfDeciderSeries {
    <#
    .SYNOPSIS
        When the current series of questions to the decider started, or why
        no question counts, for one job ticket.
    .DESCRIPTION
        -LabelEvents: every issue event of the job ticket. -Owners: from
        main's settings. -OwnerWaitAt: when the status comment shows a wait
        for the owner, the time of its last change, else $null. Call it only
        for a job ticket with no factory:needs-owner label, or with -ReadWaitLabel.
        A READ WAIT is no wait that an owner must end (design section 14.1;
        SF-READ-WAIT-TIME-1). The coordinator removes the label only at the
        end of its own read wait. So the newest two events are left out when
        a coordinator source (-Sources) set the label and removed it, and the
        status comment agrees: -NoWaitAt, the last time it showed no wait
        that an owner must end, is not before the removal. The end of a read
        wait writes the status after the removal. A stop that throws writes
        only the label, and a worker can have the coordinator's login and
        GitHub App, so the two events alone prove no read wait. $null: no
        status comment says so, and each event counts.
        -ReadWaitLabel: the label is on the job ticket, and it is the read
        wait's own (Get-SfReadWaitLabelSetter), so its event is left out too.
        Returns State, After and Cause:
        - open: After is the time an owner last removed the label, or $null
          when no owner did. Only what came at or after it is in the series.
        - none: no owner ended the wait for the owner. The job waits for the
          owner, with Cause.
        - not-known: the events or the owners are not readable, or the events
          say that the label is on the job ticket (GitHub lists the removal
          late). It is a failed read, never an answer (hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$LabelEvents,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$OwnerWaitAt,
        [Parameter()][AllowNull()][object[]]$Sources,
        [switch]$ReadWaitLabel,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$NoWaitAt
    )
    $out = { param($state, $after, $cause) [pscustomobject]@{ State = $state; After = $after; Cause = $cause } }
    $name = 'factory:needs-owner'
    # Who removed the label: the rule of the merge workflow's ask. An event
    # that came through a GitHub App is never an owner's.
    $cleared = Get-SfOwnerLabelRemovedTime -Events $LabelEvents -Owners $Owners -Name $name
    if (-not $cleared.Known -or -not @($Owners | Where-Object { $_ }).Count) { return (& $out 'not-known' $null $null) }
    # A plain loop: a return inside @( ) would lose its answer.
    $mine = [System.Collections.Generic.List[object]]::new()
    foreach ($e in $LabelEvents) {
        if ($e['event'] -cnotin 'labeled', 'unlabeled' -or $e['label']['name'] -ine $name) { continue }
        $at = ConvertTo-SfControlEventTime $e['created_at']
        if ($null -eq $at -or ($e['id'] -isnot [int] -and $e['id'] -isnot [long])) { return (& $out 'not-known' $null $null) }
        $mine.Add([pscustomobject]@{ At = $at; Id = [long]$e['id']; Event = $e })
    }
    $ended = $true
    $sorted = @($mine | Sort-Object At, Id)
    $count = $sorted.Count
    if ($ReadWaitLabel -and $count -and $sorted[$count - 1].Event['event'] -ceq 'labeled') { $count-- }
    while ($null -ne $NoWaitAt -and $count -ge 2 -and $sorted[$count - 1].At -le $NoWaitAt.UtcDateTime -and $sorted[$count - 1].Event['event'] -ceq 'unlabeled' -and $sorted[$count - 2].Event['event'] -ceq 'labeled' -and
        (Test-SfCoordinatorLabelEvent -LabelEvent $sorted[$count - 1].Event -Sources $Sources) -and
        (Test-SfCoordinatorLabelEvent -LabelEvent $sorted[$count - 2].Event -Sources $Sources)) { $count -= 2 }
    if ($count) {
        $newest = $sorted[$count - 1].Event
        if ($newest['event'] -ceq 'labeled') { return (& $out 'not-known' $null $null) }
        $ended = $null -ne (Get-SfOwnerLabelRemovedTime -Events @($newest) -Owners $Owners -Name $name).Time
    }
    $after = if ($null -ne $cleared.Time) { ConvertTo-SfLockTime $cleared.Time } else { $null }
    # The status comment shows a wait that came after the owner's last
    # removal: that wait is not ended, also when its label was never written.
    if ($null -ne $OwnerWaitAt -and ($null -eq $after -or $OwnerWaitAt -gt $after)) { $ended = $false }
    if (-not $ended) { return (& $out 'none' $null 'The job waited for the owner, and no owner ended that wait.') }

    & $out 'open' $after $null
}

function Get-SfDeciderAskPlan {
    <#
    .SYNOPSIS
        What the coordinator does about the decider now: ask, start, wait or
        nothing.
    .DESCRIPTION
        -Questions: the question records of Get-SfJobFactsAnswer (Id, At).
        -After: the start of the series (Get-SfDeciderSeries). -Workflow:
        Found ($false when GitHub has no decider workflow: HTTP 404) and Runs
        (its runs by dispatch on the default branch, every page).
        Returns Do, Question (Id and At, or $null) and Cause:
        - none: GitHub has no decider workflow, or the 30 minutes are past.
          The job waits for the owner with Cause.
        - ask: the series has no question and no run for the job. Write the
          question record, then send the dispatch.
        - start: Question is there, and the list has no run for the job: a
          run stopped between the two writes, or GitHub did not confirm the
          dispatch. Send the dispatch.
        - wait: a run for the job is on the list. A completed run counts too:
          its answer can come at the same time, and a second run would spend
          Claude use again. The question can be gone: anybody with write
          access can delete or edit it.
        - too-new: no run is on the list, and the question is less than 2
          minutes old (Get-SfDeciderStartMinutes). Nobody can say yet if the
          decider started.
        - not-known: a run that has no name, or a run for this job with no
          time that can be read. It is a failed read, never "no run".
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Questions,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$After,
        [Parameter(Mandatory)][object]$Workflow,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][DateTimeOffset]$Now
    )
    $out = { param($do, $question, $cause) [pscustomobject]@{ Do = $do; Question = $question; Cause = $cause } }
    if ($Workflow.Found -ne $true) { return (& $out 'none' $null 'GitHub does not have the decider workflow of the target.') }
    # Every run for this job, whatever question it names. The pattern comes
    # from the one writer of the name, with its last digit (question 1)
    # replaced by any id.
    $sample = Get-SfDeciderRunName -Job $Job -Question 1
    $pattern = '\A' + [regex]::Escape($sample.Substring(0, $sample.Length - 1)) + '[1-9][0-9]*\z'
    $runs = [System.Collections.Generic.List[object]]::new()
    foreach ($w in @($Workflow.Runs)) {
        if ($w -isnot [System.Collections.IDictionary] -or $w['display_title'] -isnot [string]) { return (& $out 'not-known' $null $null) }
        if ($w['display_title'] -cnotmatch $pattern) { continue }
        $at = ConvertTo-SfLockTime -Value $w['created_at']
        if ($null -eq $at) { return (& $out 'not-known' $null $null) }
        $runs.Add([pscustomobject]@{ At = $at; Name = $w['display_title'] })
    }

    $limit = Get-SfDeciderAnswerMinutes
    $all = @(@($Questions) | Where-Object { $null -ne $_ } | Sort-Object At, Id)
    $asked = @($all | Where-Object { $null -eq $After -or $_.At -ge $After })
    $started = @($runs | Where-Object { $null -eq $After -or $_.At -ge $After })
    # A question from before the owner's answer that is still inside its
    # limit counts on, so no second question comes beside it. Its own run
    # counts too: from before the answer, or sent after it.
    if (-not $asked.Count) {
        $names = @($started | ForEach-Object { $_.Name })
        $asked = @($all | Where-Object { ($Now - $_.At).TotalMinutes -lt $limit -or $names -ccontains (Get-SfDeciderRunName -Job $Job -Question $_.Id) } | Select-Object -Last 1)
        if ($asked.Count) { $started = @($started) + @($runs | Where-Object { $_.Name -ceq (Get-SfDeciderRunName -Job $Job -Question $asked[0].Id) }) }
    }
    $first = @(@($asked) + @($started) | Sort-Object At)
    if (-not $first.Count) { return (& $out 'ask' $null $null) }
    $question = if ($asked.Count) { $asked[0] } else { $null }
    if (($Now - $first[0].At).TotalMinutes -ge $limit) {
        # The pause, or a stop, can hold the dispatch for the whole time.
        $cause = if ($started.Count) { "The decider did not answer in $limit minutes." } else { "GitHub lists no run of the decider workflow for this job, $limit minutes after the question." }
        return (& $out 'none' $question $cause)
    }
    if ($started.Count) { return (& $out 'wait' $question $null) }
    if (($Now - $question.At).TotalMinutes -lt (Get-SfDeciderStartMinutes)) { return (& $out 'too-new' $question $null) }
    & $out 'start' $question $null
}

function Get-SfDeciderAskStep {
    <#
        The step at To sort for the facts field ask (Get-SfJobFactsWrite): do
        = ask, start, wait or too-new; question = the comment id for start; branch =
        the default branch for ask and start.
        - ask and start: the action ask-decider, then the status. The pause
          stops it, as it stops a worker start (Build-SfNextStepResult).
        - wait: the status, only when its text differs. A run that stopped
          after the dispatch left the old status.
        - too-new: a wait with its own words. Nothing confirmed a start, so
          the status must not say that the coordinator asked. It writes the
          status only to start the count of failed reads again (design
          section 14.1). It is not the caller's wait: that one keeps an old
          wait for the owner and gives it a new time, and Get-SfDeciderSeries
          reads that time as a wait after the owner's answer.
        $null for any other shape: the caller says Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter()][AllowNull()][object]$Ask, [Parameter(Mandatory)][string]$Reason)
    if ($Ask -isnot [System.Collections.IDictionary]) { return $null }
    if ($Ask['do'] -ceq 'wait') { return (Build-SfNextStepResult -Context $Context -Step 'wait' -Reason $Reason) }
    if ($Ask['do'] -ceq 'too-new') {
        if ($Context['oldFailedReadRuns'] -gt 0) { return (Build-SfNextStepResult -Context $Context -Step 'wait' -Reason (Get-SfDeciderTooNewWords)) }
        return [pscustomobject]@{ Step = 'wait'; Wait = $true; NeedsOwner = $false; Reason = (Get-SfDeciderTooNewWords); Actions = @(); Status = $null }
    }
    $question = $Ask['question']
    $goodQuestion = switch -CaseSensitive ($Ask['do']) {
        'ask' { $null -eq $question }
        'start' { ($question -is [int] -or $question -is [long]) -and $question -ge 1 }
        default { $false }
    }
    if (-not $goodQuestion -or $Ask['branch'] -isnot [string] -or -not $Ask['branch']) { return $null }
    Build-SfNextStepResult -Context $Context -Step 'ask-decider' -Reason $Reason `
        -Actions @([ordered]@{ do = 'ask-decider'; question = $question; branch = $Ask['branch'] })
}

function Get-SfDeciderRefusedWords {
    <# The sentences for a write of the ask that GitHub refused (a 4xx answer): the question or the dispatch. The owner reads them. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateSet('question', 'dispatch', IgnoreCase = $false)][string]$Write)
    if ($Write -ceq 'question') { return 'GitHub refused the question to the decider on the job ticket.' }
    'GitHub refused to start the decider workflow. Check the decider workflow on the default branch.'
}

function Get-SfDeciderAskRunWords {
    <# The run line after the action ask-decider. -Ask: asked (GitHub took the dispatch), or not-known (GitHub did not confirm the question or the dispatch). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Ask)
    if ($Ask -ceq 'asked') { return "$(Get-SfDeciderWaitWords) A later run reads it." }
    'Not known: GitHub did not confirm the question to the decider or the start of the decider workflow. A later run reads both before it asks again.'
}
