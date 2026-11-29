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

        -Schedule adds the hourly backstop. Without it the workflow runs only
        on GitHub events: the backstop is the owner's choice, because each
        run uses GitHub Actions minutes (design section 14.5, decided
        2026-11-29 by the review of SF-ACTIONS-BOOTSTRAP-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9 ._-]*\z')][string]$CiWorkflow,
        [switch]$Schedule
    )
    $text = (Get-SfBootstrapTemplateText -Name 'factory-coordinator.yml') -replace "`r`n", "`n"
    $placeholder = "['<ci-workflow-name>']"
    if (-not $text.Contains($placeholder)) { throw 'The coordinator workflow template has no place for the CI workflow name.' }
    $text = $text.Replace($placeholder, "['$CiWorkflow']")
    if ($Schedule) {
        $anchor = "`n  workflow_dispatch:`n"
        if (([regex]::Matches($text, [regex]::Escape($anchor))).Count -ne 1) { throw 'The coordinator workflow template has no one place for the schedule.' }
        $block = "`n  # The hourly backstop: a run that steps every job the step table can move.`n" + (Get-SfCoordinatorScheduleText)
        $text = $text.Replace($anchor, $block + "  workflow_dispatch:`n")
    }
    $text
}

function Get-SfCoordinatorScheduleText {
    <#
        The schedule lines of the hourly backstop, under on: of the
        coordinator workflow: minute 17 of each hour, about 720 runs in a
        month of 30 days. Your actions shows them to the owner.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    "  schedule:`n    - cron: '17 * * * *'`n"
}
