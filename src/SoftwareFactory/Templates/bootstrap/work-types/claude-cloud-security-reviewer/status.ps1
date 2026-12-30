#Requires -Version 7
# The status script of the work type claude-cloud-security-reviewer (the Software
# Factory; design section 7, How a worker starts).
#
# The worker is a session in the cloud of Anthropic. No documented call reads
# the state of a session from a script (the cloud scheduled tasks page,
# https://code.claude.com/docs/en/routines.md, read 2026-12-04). So this
# script answers not-known, which is never a pass and never a fail. The
# coordinator reads the state of the worker from its record on the job ticket,
# or from its end record when it gave no verdict.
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
if ($in -isnot [System.Collections.IDictionary] -or $in['schemaVersion'] -ne 1 -or $in['script'] -cne 'status') { exit 2 }

$out = [ordered]@{
    schemaVersion = 1
    script        = 'status'
    workType      = $in['workType']
    job           = $in['job']
    kind          = $in['kind']
    round         = $in['round']
    startCommit   = $in['startCommit']
    result        = 'not-known'
    reason        = 'A script cannot read the state of a session in the cloud of Anthropic. The record of the security reviewer on the job ticket, or its end record, says when it ended.'
}
[System.IO.File]::WriteAllText($ResultPath, ($out | ConvertTo-Json -Depth 5))
exit 0
