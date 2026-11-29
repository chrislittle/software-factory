# The coordinator workflow for the GitHub Actions host (design section 14.5;
# SF-ACTIONS-HOST-1). The text is the template
# Templates/bootstrap/factory-coordinator.yml, with the name of the target's
# CI workflow filled in, so a finished CI run wakes the coordinator. The
# bootstrap writes it as .github/workflows/factory-coordinator.yml
# (SF-ACTIONS-BOOTSTRAP-1). Pure: no external call.

function Get-SfCoordinatorWorkflowText {
    <#
        The workflow text, with LF line ends. -CiWorkflow is the name of the
        target's CI workflow (its name: line). The name goes inside single
        quotes in the YAML, so a name with a quote, a bracket or a line
        break is refused: it could end the quotes and add text to the file.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9 ._-]*\z')][string]$CiWorkflow)
    $text = (Get-SfBootstrapTemplateText -Name 'factory-coordinator.yml') -replace "`r`n", "`n"
    $placeholder = "['<ci-workflow-name>']"
    if (-not $text.Contains($placeholder)) { throw 'The coordinator workflow template has no place for the CI workflow name.' }
    $text.Replace($placeholder, "['$CiWorkflow']")
}
