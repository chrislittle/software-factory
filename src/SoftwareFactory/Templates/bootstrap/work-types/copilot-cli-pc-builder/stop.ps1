#Requires -Version 7
# The stop script of the work type copilot-cli-pc-builder (the Software
# Factory; design section 7, How a worker starts, the place pc;
# SF-WORKER-START-PC-1).
#
# Where it runs: on the owner's PC. The command Invoke-SfPcWorkerRun reads
# this file from the default branch, and runs it in the worker folder when
# the job ticket has factory:stopped, or when the worker is past the time
# limit of its work type (design section 14.3). It ends the worker of the
# worker folder, and every process that the worker started.
#
# The work is in the factory module (Invoke-SfPcWorkerScript), so every call
# that leaves the process goes through the module's boundary folder. The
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
exit (Invoke-SfPcWorkerScript -Script stop -WorkType 'copilot-cli-pc-builder' -Tool copilot-cli -AgentFile '.github/agents/factory-builder.agent.md' -InputPath $InputPath -ResultPath $ResultPath)
