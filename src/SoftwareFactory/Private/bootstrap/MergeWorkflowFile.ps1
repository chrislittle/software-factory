# The merge workflow file in the target (SF-MERGE-WORKFLOW-1; design section
# 5, The merge identity, and section 14.5). The text is the template
# Templates/bootstrap/factory-merge.yml, with no change. The bootstrap writes
# it as .github/workflows/factory-merge.yml with the GitHub Actions
# coordinator, because the merge job runs the merge command from the same
# module copy in .factory/module/. Pure: no external call.

function Get-SfMergeWorkflowText {
    <# The merge workflow text, with LF line ends. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    (Get-SfBootstrapTemplateText -Name 'factory-merge.yml') -replace "`r`n", "`n"
}

function Get-SfMergeWorkflowPlan {
    <#
        What the bootstrap does with the merge workflow. State: add (a File
        to put into the pull request), same (the target has the text of the
        template), or differs (the target has another text: the bootstrap
        never changes it, and Sentence is for Your actions).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Target)
    $path = Get-SfMergeWorkflowPath
    $text = Get-SfMergeWorkflowText
    $result = { param($state, $sentence, $file) [pscustomobject]@{ State = $state; Sentence = $sentence; File = $file } }
    $there = Find-SfTargetPath -Paths $Target['paths'] -Path $path
    if ($there.OtherCase) { return (& $result 'differs' $there.OtherCase $null) }
    if ($there.Found) {
        if ([string]$Target['files'][$path] -ceq $text) { return (& $result 'same' $null $null) }
        return (& $result 'differs' "$path is not the factory's merge workflow. The bootstrap does not change it. Compare it with the template of the factory." $null)
    }
    & $result 'add' $null ([pscustomobject]@{ path = $path; text = $text; change = 'add' })
}
