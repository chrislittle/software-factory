# The rules of the decider workflow around the model (SF-DECIDER-WORKFLOW-1;
# design section 5, The two jobs of the decider workflow). The template is
# Templates/bootstrap/factory-decider.yml. DeciderRun.ps1 holds what the model
# reads and how its answer becomes a comment. Pure: no call leaves the process
# (CLAUDE.md hard rule 2).

function Get-SfDeciderWorkflowPath {
    <# The path of the decider workflow in the target. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    '.github/workflows/' + (Get-SfDeciderWorkflowFile)
}

function Get-SfDeciderJobInputProblem {
    <#
        The sentence that refuses one input of the decider workflow, or $null
        when the two are good. job is the number of an issue and question is
        the id of a comment: each a whole number from 1, as text. \z is the
        true end of the text ($ also matches before a last line break).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Job,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Question
    )
    if ($Job -cnotmatch '\A[1-9][0-9]{0,9}\z') { return 'The decider job refuses the input job.' }
    if ($Question -cnotmatch '\A[1-9][0-9]{0,17}\z') { return 'The decider job refuses the input question.' }
    $null
}

function Get-SfDeciderJobStartDecision {
    <#
    .SYNOPSIS
        The first step of each job of the decider workflow: may the job go on?
    .DESCRIPTION
        The step runs before the model and before the token step. Allowed only
        when all hold: the two inputs are numbers; the environment gives an
        App id (with none, no answer could be posted, so no model starts); and
        the run is on the head of the default branch now
        (Get-SfRunHeadProblem, the rule of the merge job).
        Returns Allowed and Lines (plain sentences for the run's log).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RunCommit,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RunRef,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$DefaultBranch,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$DefaultHead,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Job,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Question,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$AppId
    )
    $refuse = { param([string[]]$why) [pscustomobject]@{ Allowed = $false; Lines = @($why) + 'The decider job starts no model and makes no token.' } }
    $bad = Get-SfDeciderJobInputProblem -Job $Job -Question $Question
    if ($bad) { return (& $refuse $bad) }
    if ([string]::IsNullOrWhiteSpace($AppId)) {
        return (& $refuse @('The environment factory-decider has no variable FACTORY_DECIDER_APP_ID.', 'The factory''s docs/owner-actions.md, action 16, gives the steps.'))
    }
    $off = @(Get-SfRunHeadProblem -RunCommit $RunCommit -RunRef $RunRef -DefaultBranch $DefaultBranch -DefaultHead $DefaultHead -Name 'decider job')
    if ($off.Count) { return (& $refuse $off) }
    [pscustomobject]@{ Allowed = $true; Lines = @("The run is on commit $(Get-SfShortCommit $DefaultHead), the head of $DefaultBranch. The decider job goes on.") }
}

function Get-SfDeciderModelState {
    <#
        Whether the model may run, from the credentials that the environment
        holds and main's settings: run, no-credential or no-api-spend.
        -HasPlanToken and -HasApiKey are the words of the workflow: only
        "true" says yes. The plan token wins, because the workflow then gives
        the action no API key. An API key counts only when the owner's limit
        claudeApiUsdPerMonth is above 0: a limit of 0 allows no spend
        (CLAUDE.md hard rule 7). Nothing counts the spend below the limit
        (SF-DECIDER-SPEND-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$HasPlanToken,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$HasApiKey,
        [Parameter(Mandatory)][object]$Settings
    )
    if ($HasPlanToken -ceq 'true') { return 'run' }
    if ($HasApiKey -cne 'true') { return 'no-credential' }
    if ([double]$Settings.spendLimits['claudeApiUsdPerMonth'] -gt 0) { return 'run' }
    'no-api-spend'
}

function Get-SfDeciderModelEnd {
    <#
        How the step that runs the model ended, as the word for the job post:
        ran, failed or not-known. -Outcome is steps.<id>.outcome of GitHub:
        success, failure, cancelled or skipped, before continue-on-error is
        applied (Contexts, read 2026-12-28). The step runs with
        continue-on-error, so its conclusion says success after a failure.
        Only the exact word success is a success (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Outcome)
    if ($Outcome -ceq 'success') { return 'ran' }
    if ($Outcome -ceq 'failure') { return 'failed' }
    'not-known'
}

function Get-SfDeciderNotSureCause {
    <#
        Why there is no answer of the model to read, as the one plain sentence
        of a not-sure answer, or $null when the model ran. -Model is the word
        that the first job handed over. The word run says only that the model
        was to run (Get-SfDeciderModelState), so it is Not known here. A word
        that the factory does not know is never read as "it ran" (CLAUDE.md
        hard rule 13). The sentence of a failed step names no reason: an old
        token, a reached limit and a failed install all look the same here.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Model)
    switch -CaseSensitive ($Model) {
        'ran' { return $null }
        'failed' { return 'The step of the decider workflow that runs the model failed, so the decider is not sure.' }
        'no-data' { return 'The decider could not read the data of the job, so the model did not run.' }
        'no-credential' { return 'The environment factory-decider holds no Claude credential, so the model did not run.' }
        'no-api-spend' { return 'The settings file allows no Claude API spend, so the model did not run.' }
    }
    'The factory could not read if the model ran, so the decider is not sure.'
}

function Get-SfDeciderAnswerLimit {
    <# The most bytes that an answer of the model may have. A good answer has about 3,000. #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    20000
}

function Select-SfDeciderAnswerText {
    <#
        The text of the model when it can be an answer, or $null: no text, only
        spaces, more bytes than Get-SfDeciderAnswerLimit, or a control
        character other than a tab or a line end. JSON allows no such
        character, and one with the code 0 would end an environment variable.
        Both jobs ask it, because the second job trusts nothing of the first.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    if ($Text -cmatch '[^\P{Cc}\t\r\n]') { return $null }
    if ([System.Text.Encoding]::UTF8.GetByteCount($Text) -gt (Get-SfDeciderAnswerLimit)) { return $null }
    $Text
}

function Format-SfStepOutput {
    <#
        One step output for the file GITHUB_OUTPUT, in GitHub's form for a
        value with line breaks: name<<delimiter, the value, the delimiter
        (Workflow commands, Multiline strings). The delimiter is random, so a
        value that a model wrote cannot end itself and add an output of its
        own. The value has line feeds only.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidatePattern('\A[a-z][a-z-]*\z')][string]$Name, [Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    $end = 'sf-' + [guid]::NewGuid().ToString('N')
    "$Name<<$end`n$($Value -replace "`r`n", "`n")`n$end`n"
}
