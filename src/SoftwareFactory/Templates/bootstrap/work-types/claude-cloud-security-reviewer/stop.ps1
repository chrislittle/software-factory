#Requires -Version 7
# The stop script of the work type claude-cloud-security-reviewer (the Software
# Factory; design section 7, How a worker starts).
#
# The worker is a session in the cloud of Anthropic. The cloud scheduled
# tasks page names no call that stops a session from a script
# (https://code.claude.com/docs/en/routines.md, read 2026-12-04). The owner
# can archive the session on claude.ai: the page says that the run then
# reads as cancelled. So this script stops nothing, and answers failed with
# what the owner can do.
#
# Exit code 0: the result is written. Exit code 2: the script refuses its
# input.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InputPath,
    [Parameter(Mandatory)][string]$ResultPath
)
$ErrorActionPreference = 'Stop'

try { $in = [System.IO.File]::ReadAllText($InputPath) | ConvertFrom-Json -AsHashtable }
catch { exit 2 }
if ($in -isnot [System.Collections.IDictionary] -or $in['schemaVersion'] -ne 1 -or $in['script'] -cne 'stop') { exit 2 }

$out = [ordered]@{
    schemaVersion = 1
    script        = 'stop'
    workType      = $in['workType']
    job           = $in['job']
    kind          = $in['kind']
    round         = $in['round']
    startCommit   = $in['startCommit']
    result        = 'failed'
    reason        = 'A script cannot stop a session in the cloud of Anthropic. To stop the worker, archive its session on claude.ai.'
}
[System.IO.File]::WriteAllText($ResultPath, ($out | ConvertTo-Json -Depth 5))
exit 0
