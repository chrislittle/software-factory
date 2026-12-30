#Requires -Version 7
# The start script of the work type claude-cloud-security-reviewer (the Software
# Factory; design section 7, How a worker starts).
#
# Where it runs: in the session of the work type's cloud scheduled task, in
# the cloud of Anthropic. The command Invoke-SfCloudWorkerStart reads this
# file from the default branch, and runs it after it chose the start record
# and won the claim. The session that runs it is the worker. So this script
# starts no process and makes no call: it checks that the input is for this
# work type and names the commit to review, and answers.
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
$ownWorkType = 'claude-cloud-security-reviewer'

try { $in = [System.IO.File]::ReadAllText($InputPath) | ConvertFrom-Json -AsHashtable }
catch { exit 2 }
if ($in -isnot [System.Collections.IDictionary] -or $in['schemaVersion'] -ne 1 -or $in['script'] -cne 'start') { exit 2 }

$result = 'started'
$reason = $null
if ($in['workType'] -cne $ownWorkType) { $result = 'refused'; $reason = "This script starts only the work type $ownWorkType." }
elseif ($in['kind'] -cne 'security-reviewer') { $result = 'refused'; $reason = 'This script starts only a security reviewer.' }
elseif ($in['startCommit'] -isnot [string] -or $in['startCommit'] -cnotmatch '^[0-9a-f]{40}$') { $result = 'refused'; $reason = 'The start record names no start commit, so there is nothing to review.' }

$out = [ordered]@{
    schemaVersion = 1
    script        = 'start'
    workType      = $in['workType']
    job           = $in['job']
    kind          = $in['kind']
    round         = $in['round']
    startCommit   = $in['startCommit']
    result        = $result
}
if ($reason) { $out['reason'] = $reason }
[System.IO.File]::WriteAllText($ResultPath, ($out | ConvertTo-Json -Depth 5))
exit 0
