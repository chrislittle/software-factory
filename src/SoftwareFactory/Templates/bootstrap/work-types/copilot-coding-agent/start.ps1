#Requires -Version 7
# The start script of the work type copilot-coding-agent, the Copilot cloud
# agent (the Software Factory; design section 7, How the Copilot cloud agent
# starts; SF-COPILOT-AGENT-START-NO-PC-1).
#
# Where it runs: in the factory workflow factory-copilot-start.yml of the
# target, on a GitHub-hosted runner. The command Invoke-SfCopilotAgentStart
# reads this file from the default branch, and runs it after it chose the
# start record and won the claim. It makes the one call that assigns the job
# ticket to the Copilot cloud agent, with the owner's fine-grained personal
# access token in GH_TOKEN.
#
# The work is in the factory module (Invoke-SfCopilotAgentScript), so every
# call that leaves the process goes through the module's boundary folder. The
# command gives the module of its own run in SF_MODULE_PATH; with none, the
# script imports the installed module SoftwareFactory.
#
# The contract: schemas/worker-script-input.schema.json for the input, and
# schemas/worker-script-result.schema.json for the result. Exit code 0: the
# result is written. Exit code 2: the script refuses its input.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InputPath,
    [Parameter(Mandatory)][string]$ResultPath
)
$ErrorActionPreference = 'Stop'
$module = if ($env:SF_MODULE_PATH) { $env:SF_MODULE_PATH } else { 'SoftwareFactory' }
try { Import-Module $module -ErrorAction Stop } catch { exit 1 }
exit (Invoke-SfCopilotAgentScript -Script start -WorkType 'copilot-coding-agent' -InputPath $InputPath -ResultPath $ResultPath)
