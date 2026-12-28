function Read-SfDeciderAnswer {
    <#
    .SYNOPSIS
        The decider workflow, after the model: hands over the text of the
        answer file as one step output.
    .DESCRIPTION
        Design section 5, The two jobs of the decider workflow. The text is
        what a model wrote, so it is data: this step does not read what it
        says. A file that is not there, is empty or is above the limit
        (Get-SfDeciderAnswerLimit) is no answer, and the output answer is then
        empty. The text goes as it is, never in another code: GitHub does not
        send an output that holds a secret, and it can see a secret only in
        plain text.

        Returns Read and Lines. It calls nothing outside this computer.
    .PARAMETER Folder
        The working folder of the model.
    .PARAMETER OutputPath
        The file GITHUB_OUTPUT.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][string]$OutputPath)
    $file = [System.IO.FileInfo]::new([System.IO.Path]::GetFullPath((Join-Path $Folder (Get-SfDeciderFileName).Answer)))
    # The size first, so a very large file is never read.
    $text = if ($file.Exists -and $file.Length -le (Get-SfDeciderAnswerLimit)) { Select-SfDeciderAnswerText -Text ([System.IO.File]::ReadAllText($file.FullName)) } else { $null }
    [System.IO.File]::AppendAllText([System.IO.Path]::GetFullPath($OutputPath), (Format-SfStepOutput -Name 'answer' -Value ([string]$text)))
    $line = if ($text) { 'The run hands over the answer of the model.' } else { 'The model gave no answer that the factory can read. The answer is not sure.' }
    [pscustomobject]@{ Read = [bool]$text; Lines = @($line) }
}
