#Requires -Version 7
<#
.SYNOPSIS
    Puts the Software Factory into one repository on GitHub, new or existing.

.DESCRIPTION
    Design section 13. It reads the target through the GitHub REST interface,
    reads the tools on this PC, plans, and then makes the missing factory
    labels and opens ONE pull request in the target. It prints the plan and
    Your actions.

    It never pushes to the default branch, never deletes or changes a label,
    never writes over a file the target has (it adds a CI result job to the
    target's CI workflow), and starts no worker. It is safe to run again: a
    second run against a target that has everything changes nothing. It
    waits for no keyboard: a choice is a parameter.

    It needs gh, signed in to an account that can write to the target.

.PARAMETER Repository
    The target, as <owner>/<name>.

.PARAMETER AcceptUnproven
    The keys of the to-prove work types you set on knowingly, for example
    claude-cloud-reviewer, claude-cloud-security-reviewer. A required role
    with no usable choice stops the run until you accept one.

.PARAMETER Tools
    The tools you have: claude, copilot or both. Only their work types can be
    on. The bootstrap accepts each work type of the starter set that a sandbox
    probe measured. The report names each one as not proven. No probe
    measured the two reviewers of the starter set. Give their keys to
    -AcceptUnproven: claude-cloud-reviewer, claude-cloud-security-reviewer.
    No probe measured the decider workflow (decider-workflow). Accept it
    after action 16 of docs/owner-actions.md, not before.

.PARAMETER PlanOnly
    Print the plan and make nothing.

.EXAMPLE
    ./tools/Install-SfFactory.ps1 -Repository contoso/app -Tools claude -AcceptUnproven claude-cloud-reviewer, claude-cloud-security-reviewer -PlanOnly

.EXAMPLE
    ./tools/Install-SfFactory.ps1 -Repository contoso/app -Tools claude -AcceptUnproven routines-coordinator, claude-cloud-reviewer, claude-cloud-security-reviewer -PlanOnly
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    [Parameter()][string[]]$AcceptUnproven = @(),
    [Parameter()][ValidateSet('claude', 'copilot', 'both')][string]$Tools,
    [Parameter()][switch]$PlanOnly
)

$ErrorActionPreference = 'Stop'
$moduleFile = Join-Path $PSScriptRoot '..' 'src' 'SoftwareFactory' 'SoftwareFactory.psd1'
Import-Module $moduleFile -Force

$bootstrapArgs = @{ Repository = $Repository; AcceptUnproven = $AcceptUnproven; PlanOnly = $PlanOnly }
if ($Tools) { $bootstrapArgs['Tools'] = $Tools }
$run = Invoke-SfBootstrap @bootstrapArgs
foreach ($line in $run.Report) { Write-Output $line }
if ($run.Plan.Stop -or $run.Error) { exit 1 }
