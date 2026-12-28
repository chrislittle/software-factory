function Read-SfDeciderAnswer {
    <#
    .SYNOPSIS
        The decider workflow, after the model: hands over how the model step
        ended, and the text of the answer file, as two step outputs.
    .DESCRIPTION
        Design section 5, The two jobs of the decider workflow. The output
        model is ran, failed or not-known (Get-SfDeciderModelEnd). Only with
        ran does this step read the answer file: a file that a failed step
        left is no answer.

        The text is
        what a model wrote, so it is data: this step does not read what it
        says. A file that is not there, is empty or is above the limit
        (Get-SfDeciderAnswerLimit) is no answer, and the output answer is then
        empty. The text goes as it is, never in another code: GitHub does not
        send an output that holds a secret, and it can see a secret only in
        plain text.

        Returns Read and Lines. It calls nothing outside this computer.
    .PARAMETER Outcome
        The outcome of the model step (steps.<id>.outcome), as text.
    .PARAMETER Folder
        The working folder of the model.
    .PARAMETER OutputPath
        The file GITHUB_OUTPUT.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Outcome,
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$OutputPath
    )
    $end = Get-SfDeciderModelEnd -Outcome $Outcome
    $file = [System.IO.FileInfo]::new([System.IO.Path]::GetFullPath((Join-Path $Folder (Get-SfDeciderFileName).Answer)))
    # The size first, so a very large file is never read.
    $text = if ($end -ceq 'ran' -and $file.Exists -and $file.Length -le (Get-SfDeciderAnswerLimit)) { Select-SfDeciderAnswerText -Text ([System.IO.File]::ReadAllText($file.FullName)) } else { $null }
    [System.IO.File]::AppendAllText([System.IO.Path]::GetFullPath($OutputPath), ((Format-SfStepOutput -Name 'model' -Value $end) + (Format-SfStepOutput -Name 'answer' -Value ([string]$text))))
    $line = if ($text) { 'The run hands over the answer of the model.' }
    elseif ($end -ceq 'ran') { 'The model gave no answer that the factory can read. The answer is not sure.' }
    elseif ($end -ceq 'failed') { 'The step that runs the model failed. The answer is not sure.' }
    else { 'Not known: the outcome of the step that runs the model. The answer is not sure.' }
    [pscustomobject]@{ Read = [bool]$text; Lines = @($line) }
}
