#Requires -Version 7
<#
.SYNOPSIS
    The merge command: runs the guard on a job's pull request, and merges at
    the commit the guard allowed.

.DESCRIPTION
    Design section 5, Who makes the merge call. It reads the job ticket and
    the pull request fresh from GitHub and runs the guard on the head commit.
    Only on the guard's allow does it merge, and the merge carries that commit
    id: if a commit came after the check, GitHub refuses the merge. After the
    merge it moves the job ticket to Merged and writes the status comment.

    On a refusal it prints each reason and merges nothing. It is safe to run
    again: a run that stopped after the merge only finishes the labels and
    the status comment. It waits for no keyboard: your run is the decision.

    It merges only when the settings file on main says owner-command or
    not-decided for mergeCall. It needs gh, signed in to an account that can
    merge in the target.

    When mergeCall is merge-workflow (SF-MERGE-WORKFLOW-1), it does not
    merge. On the guard's allow it asks the merge workflow of the target for
    the merge call, with one dispatch, and prints the link of the run. It
    sends no second dispatch while a run for the same commit waits or runs.
    Then gh needs an account that can start a workflow in the target.

.PARAMETER Repository
    The target, as <owner>/<name>.

.PARAMETER Job
    The job ticket: its issue number.

.PARAMETER PullRequest
    The pull request of the job: its number.

.EXAMPLE
    ./tools/Merge-SfJob.ps1 -Repository contoso/app -Job 7 -PullRequest 12
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    [Parameter(Mandatory)][int]$Job,
    [Parameter(Mandatory)][int]$PullRequest
)

$ErrorActionPreference = 'Stop'
$moduleFile = Join-Path $PSScriptRoot '..' 'src' 'SoftwareFactory' 'SoftwareFactory.psd1'
Import-Module $moduleFile -Force

$run = Invoke-SfJobMerge -Repository $Repository -Job $Job -PullRequest $PullRequest
foreach ($line in $run.Lines) { Write-Output $line }
if ($run.Outcome -notin 'merged', 'finished', 'nothing-to-do', 'dispatched', 'running') { exit 1 }
