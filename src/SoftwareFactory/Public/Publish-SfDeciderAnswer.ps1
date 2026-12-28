function Publish-SfDeciderAnswer {
    <#
    .SYNOPSIS
        The post job of the decider workflow: posts the one answer comment of
        the decider on the job ticket.
    .DESCRIPTION
        Design section 6, What the model reads and writes, steps 4 and 5. It
        runs with the token of the decider GitHub App, in a job that runs no
        model.

        It reads the settings file, the registry, the job ticket and its
        comments fresh, and asks Get-SfDeciderRun again. It posts only while
        the question of this run still waits. So a run that starts
        again after its post finds the answer and writes nothing (CLAUDE.md
        hard rule 3). The POST is sent once and never retried (design section
        14.1). A failed read throws, and nothing is posted.

        The job ticket and the item come from this read, never from the model.
        New-SfDeciderAnswerComment writes the comment: an answer that it
        cannot read is not sure, never a guess.

        Returns Posted and Lines.
    .PARAMETER Question
        The comment id of the question that started this run.
    .PARAMETER Model
        The output model of the first job: ran, or why there is no answer of
        the model. Any other word is Not known (Get-SfDeciderNotSureCause).
    .PARAMETER AnswerText
        The output answer of the first job: the words of the model, or empty.
    .EXAMPLE
        Publish-SfDeciderAnswer -Repository contoso/target -Job 7 -Question 100 -Model ran -AnswerText $env:SF_ANSWER
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Job,
        [Parameter(Mandatory)][ValidateRange(1, 999999999999999999)][long]$Question,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Model,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$AnswerText
    )
    $cause = Get-SfDeciderNotSureCause -Model $Model
    $read = Read-SfDeciderJob -Repository $Repository -Job $Job -Question $Question
    $detail = if ($Model -ceq 'no-data' -and $read.Run.Answer -ceq 'ask') { (Read-SfDeciderInput -Repository $Repository -Read $read).Cause } else { $null }
    if ($read.Run.Answer -cne 'ask') { return [pscustomobject]@{ Posted = $false; Lines = @($read.Run.Cause, 'The run writes no answer.') } }
    # The data can be there again now. The cause of the first job still holds.
    if ($detail) { $cause = $detail }
    $body = New-SfDeciderAnswerComment -AnswerText (Select-SfDeciderAnswerText -Text $AnswerText) -Issue $Job -Item $read.Run.Item -NotSureCause $cause
    $null = Add-SfCoordinatorComment -Repository $Repository -Issue $Job -Body $body
    [pscustomobject]@{ Posted = $true; Lines = @("The decider answered on job ticket #$Job.") }
}
