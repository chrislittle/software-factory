# The call that starts the Copilot cloud agent (design section 7, How the
# Copilot cloud agent starts; SF-COPILOT-AGENT-START-NO-PC-1; CLAUDE.md hard
# rule 2).
#
# The call assigns the job ticket to copilot-swe-agent[bot] (measured from the
# PC, SF-COPILOT-AGENT-1, and from a cloud scheduled task,
# SF-COPILOT-AGENT-START-PROBE-1). GitHub's page says that the call needs a
# user token (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
# read 2026-12-15). In the factory workflow, gh takes the owner's
# fine-grained personal access token from GH_TOKEN. That the token works
# from a workflow is not verified (SF-COPILOT-AGENT-START-TOKEN-PROBE-1).

function Add-SfCopilotAgentAssignee {
    <#
        Makes the one POST that assigns the job ticket to the Copilot cloud
        agent, and gives the answer of Invoke-SfGitHubCall (Ok, Status, Text).
        It never throws for an answer that GitHub gave. The POST is made
        once and never retried (Test-SfGitHubCallRetrySafe): an error can
        come after GitHub took it. Get-SfCopilotAgentAssignResult reads the
        answer.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^(?!\.{1,2}/)[A-Za-z0-9-]+/(?!\.{1,2}$)[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Issue
    )
    Invoke-SfGitHubCall -Method POST -Path "repos/$Repository/issues/$Issue/assignees" -Body @{ assignees = @(Get-SfCopilotAgentAssignee) }
}
