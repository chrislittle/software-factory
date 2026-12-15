#Requires -Version 7
# The status script of the work type copilot-coding-agent, the Copilot cloud
# agent (the Software Factory; design section 7, How the Copilot cloud agent
# starts; SF-COPILOT-AGENT-START-NO-PC-1).
#
# Nothing reads the events of the Copilot cloud agent yet
# (SF-WORKER-START-GITHUB-1), so the command answers not-known. That is never
# a pass and never a fail.
#
# The work is in the factory module (Invoke-SfCopilotAgentScript). The
# command gives the module of its own run in SF_MODULE_PATH; with none, the
# script imports the installed module SoftwareFactory.
#
# Exit code 0: the result is written. Exit code 2: the script refuses its
# input.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InputPath,
    [Parameter(Mandatory)][string]$ResultPath
)
$ErrorActionPreference = 'Stop'
$module = if ($env:SF_MODULE_PATH) { $env:SF_MODULE_PATH } else { 'SoftwareFactory' }
try { Import-Module $module -ErrorAction Stop } catch { exit 1 }
exit (Invoke-SfCopilotAgentScript -Script status -WorkType 'copilot-coding-agent' -InputPath $InputPath -ResultPath $ResultPath)
