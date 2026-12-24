# How the coordinator asks the decider at To sort (design section 6, How the
# coordinator asks the decider; SF-DECIDER-FIRE-1).
#
# One ask is two writes: the question record (New-SfDeciderAskRecord), then
# one dispatch of the decider workflow. The run of the workflow has the id of
# the question record in its name, so "is the decider started for this
# question" is a fact on GitHub, not a memory (hard rule 3).
#
# The rules, each with its test in tests/unit/DeciderAsk.Tests.ps1:
#   - Questions come in a series. A series starts with the first question
#     after an owner last removed factory:needs-owner. The 30 minutes go from
#     that first question, so a later question never makes the wait longer.
#   - A new series starts only when no question exists, or when an owner
#     ended a wait for the owner and every older question is past its limit.
#   - A question never ends a wait for the owner: when no owner removed the
#     label, no question counts and the coordinator asks nothing.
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

function Get-SfDeciderQuestionState {
    <#
    .SYNOPSIS
        Which question to the decider counts now for one job ticket.
    .DESCRIPTION
        -Questions: the question records of Get-SfJobFactsAnswer (Id, At).
        -LabelEvents: every issue event of the job ticket. -Owners: from
        main's settings. -OwnerWaitAt: when the status comment shows a wait
        for the owner, the time of its last change, else $null. Call it only
        for a job ticket with no factory:needs-owner label.
        Returns State, Question (Id and At, or $null) and Cause:
        - waits: Question counts, and is less than 30 minutes old.
        - ask: no question counts. The coordinator may ask.
        - none: the 30 minutes are past, or no owner ended the wait for the
          owner. The job waits for the owner, with Cause.
        - not-known: the events or the owners are not readable, or the events
          say that the label is on the job ticket (GitHub lists the removal
          late). It is a failed read, never an answer (hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Questions,
        [Parameter()][AllowNull()][object]$LabelEvents,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$OwnerWaitAt,
        [Parameter(Mandatory)][DateTimeOffset]$Now
    )
    $out = { param($state, $question, $cause) [pscustomobject]@{ State = $state; Question = $question; Cause = $cause } }
    $name = 'factory:needs-owner'
    # Who removed the label: the rule of the merge workflow's ask. A builder
    # cannot make such an event: it is never an owner's when it came through
    # a GitHub App, and nobody can change an issue event.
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
    if ($mine.Count) {
        $newest = @($mine | Sort-Object At, Id)[-1].Event
        if ($newest['event'] -ceq 'labeled') { return (& $out 'not-known' $null $null) }
        $ended = $null -ne (Get-SfOwnerLabelRemovedTime -Events @($newest) -Owners $Owners -Name $name).Time
    }
    $after = if ($null -ne $cleared.Time) { ConvertTo-SfLockTime $cleared.Time } else { $null }
    # The status comment shows a wait that came after the owner's last
    # removal: that wait is not ended, also when its label was never written.
    if ($null -ne $OwnerWaitAt -and ($null -eq $after -or $OwnerWaitAt -gt $after)) { $ended = $false }
    if (-not $ended) { return (& $out 'none' $null 'The job waited for the owner, and no owner ended that wait.') }

    $limit = Get-SfDeciderAnswerMinutes
    $all = @(@($Questions) | Where-Object { $null -ne $_ } | Sort-Object At, Id)
    $series = @($all | Where-Object { $null -eq $after -or $_.At -ge $after })
    if ($series.Count) {
        if (($Now - $series[0].At).TotalMinutes -lt $limit) { return (& $out 'waits' $series[0] $null) }
        return (& $out 'none' $null "The decider did not answer in $limit minutes.")
    }
    # Every question is from before the owner's answer. One that is still
    # inside its limit counts on, so no second question comes beside it.
    if ($all.Count -and ($Now - $all[-1].At).TotalMinutes -lt $limit) { return (& $out 'waits' $all[-1] $null) }
    & $out 'ask' $null $null
}

function Get-SfDeciderAskPlan {
    <#
    .SYNOPSIS
        What the coordinator does about the decider now: ask, start, wait or
        nothing.
    .DESCRIPTION
        -State: ask or waits, from Get-SfDeciderQuestionState, with
        -Question for waits. -Workflow: Found ($false when GitHub has no
        decider workflow: HTTP 404) and Runs (its runs by dispatch on the
        default branch, every page).
        Returns Do and Cause:
        - none: GitHub has no decider workflow. No question is written, and
          the job waits for the owner with Cause.
        - ask: write the question record, then send the dispatch.
        - start: the question is there and no run has its name: a run stopped
          between the two writes, or GitHub did not confirm the dispatch.
          Send the dispatch. Only when the question is at least 2 minutes old
          (Get-SfDeciderStartMinutes).
        - wait: a run for the question is on the list, also a completed one
          (its answer can come at the same time, and a second run for the
          same question would spend Claude use again), or the question is
          too new to say.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('ask', 'waits', IgnoreCase = $false)][string]$State,
        [Parameter()][AllowNull()][object]$Question,
        [Parameter(Mandatory)][object]$Workflow,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][DateTimeOffset]$Now
    )
    $out = { param($do, $cause) [pscustomobject]@{ Do = $do; Cause = $cause } }
    if ($Workflow.Found -ne $true) { return (& $out 'none' 'GitHub does not have the decider workflow of the target.') }
    if ($State -ceq 'ask') { return (& $out 'ask' $null) }
    $runName = Get-SfDeciderRunName -Job $Job -Question $Question.Id
    if (@($Workflow.Runs | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['display_title'] -ceq $runName }).Count) { return (& $out 'wait' $null) }
    if (($Now - $Question.At).TotalMinutes -lt (Get-SfDeciderStartMinutes)) { return (& $out 'wait' $null) }
    & $out 'start' $null
}

function Get-SfDeciderAskStep {
    <#
        The step at To sort for the facts field ask (Get-SfJobFactsWrite): do
        = ask, start or wait; question = the comment id for start; branch =
        the default branch for ask and start.
        - ask and start: the action ask-decider, then the status. The pause
          stops it, as it stops a worker start (Build-SfNextStepResult).
        - wait: the status, only when its text differs. A run that stopped
          after the dispatch left the old status.
        $null for any other shape: the caller says Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter()][AllowNull()][object]$Ask, [Parameter(Mandatory)][string]$Reason)
    if ($Ask -isnot [System.Collections.IDictionary]) { return $null }
    if ($Ask['do'] -ceq 'wait') { return (Build-SfNextStepResult -Context $Context -Step 'wait' -Reason $Reason) }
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
    <# The sentences for a dispatch that GitHub refused (a 4xx answer). The owner reads them. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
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
