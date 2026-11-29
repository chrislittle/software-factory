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
    routines-coordinator, routine-decider. A role with no proven choice stops
    the run until you accept one.

.PARAMETER Tools
    The tools you have: claude, copilot or both. Only their work types are
    on. The bootstrap accepts each choice a sandbox probe measured, and the
    report names each one as not proven. You need no work type key.

.PARAMETER PlanOnly
    Print the plan and make nothing.

.EXAMPLE
    ./tools/Install-SfFactory.ps1 -Repository contoso/app -Tools claude -PlanOnly

.EXAMPLE
    ./tools/Install-SfFactory.ps1 -Repository contoso/app -AcceptUnproven routines-coordinator, routine-decider -PlanOnly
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
