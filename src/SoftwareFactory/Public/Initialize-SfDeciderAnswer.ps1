function Initialize-SfDeciderAnswer {
    <#
    .SYNOPSIS
        The decider workflow, before the model: reads the job ticket and
        writes the data file that the model reads.
    .DESCRIPTION
        Design section 6, What the model reads and writes, steps 1 and 2. It
        reads GitHub with GITHUB_TOKEN, which only reads, and writes nothing
        there.

        It writes these step outputs to -OutputPath (GITHUB_OUTPUT):
        - decision: ask, or skip when the question of this run does not wait or
          the registry does not let the decider workflow get work;
        - model (with ask): run (the model is to run), or why no model runs
          (no-data, no-credential or no-api-spend; Get-SfDeciderModelState);
        - prompt (with run): the decider's fixed prompt, from this module copy.
        With run, the folder gets decider-input.json. A failed read throws, and
        then there is no output: the run posts nothing.

        Returns Decision, Model and Lines.
    .PARAMETER Question
        The comment id of the question that started this run.
    .PARAMETER Folder
        The working folder of the model. It must hold no other file.
    .PARAMETER HasPlanToken
        "true" when the environment holds CLAUDE_CODE_OAUTH_TOKEN. Never the
        value.
    .PARAMETER HasApiKey
        "true" when the environment holds ANTHROPIC_API_KEY. Never the value.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Job,
        [Parameter(Mandatory)][ValidateRange(1, 999999999999999999)][long]$Question,
        [Parameter(Mandatory)][string]$Folder,
        [Parameter()][AllowEmptyString()][string]$HasPlanToken,
        [Parameter()][AllowEmptyString()][string]$HasApiKey,
        [Parameter(Mandatory)][string]$OutputPath
    )
    $outputs = [ordered]@{}
    $answer = {
        param($decision, $model, [string[]]$lines)
        $outputs['decision'] = $decision
        if ($model) { $outputs['model'] = $model }
        $text = @($outputs.Keys | ForEach-Object { Format-SfStepOutput -Name $_ -Value $outputs[$_] }) -join ''
        [System.IO.File]::AppendAllText([System.IO.Path]::GetFullPath($OutputPath), $text)
        [pscustomobject]@{ Decision = $decision; Model = $model; Lines = $lines }
    }
    $read = Read-SfDeciderJob -Repository $Repository -Job $Job -Question $Question
    if ($read.Run.Answer -cne 'ask') { return (& $answer 'skip' $null @($read.Run.Cause, 'The run writes no answer.')) }
    $data = Read-SfDeciderInput -Repository $Repository -Read $read
    if (-not $data.Json) { return (& $answer 'ask' 'no-data' @($data.Cause, 'The run starts no model. The answer is not sure.')) }
    $model = Get-SfDeciderModelState -HasPlanToken $HasPlanToken -HasApiKey $HasApiKey -Settings $read.Settings
    if ($model -cne 'run') { return (& $answer 'ask' $model @((Get-SfDeciderNotSureCause -Model $model), 'The run starts no model. The answer is not sure.')) }
    [System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath((Join-Path $Folder (Get-SfDeciderFileName).Input)), $data.Json)
    $outputs['prompt'] = Get-SfDeciderPromptText
    & $answer 'ask' 'run' @("The question about job ticket #$Job waits. The run starts the model.")
}
