# The workflow that starts the Copilot cloud agent (design section 7, How the
# Copilot cloud agent starts; SF-COPILOT-AGENT-START-NO-PC-1). The text is the
# template Templates/bootstrap/factory-copilot-start.yml, with the start label
# of the module filled in, so the label is written in one place. The target
# keeps it as .github/workflows/factory-copilot-start.yml. The bootstrap does
# not write it yet (SF-COPILOT-AGENT-START-BOOTSTRAP-1). Pure: no external
# call.

function Get-SfCopilotStartWorkflowText {
    <#
        The workflow text, with LF line ends, and the label of
        Get-SfCopilotAgentStartLabel in the condition of its job.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $text = (Get-SfBootstrapTemplateText -Name 'factory-copilot-start.yml') -replace "`r`n", "`n"
    $placeholder = "'<start-label>'"
    if (([regex]::Matches($text, [regex]::Escape($placeholder))).Count -ne 1) { throw 'The Copilot start workflow template has no one place for the start label.' }
    $text.Replace($placeholder, "'$(Get-SfCopilotAgentStartLabel)'")
}
