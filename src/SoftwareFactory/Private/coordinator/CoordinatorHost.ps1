# Which lock a coordinator run may use (design section 14.5; SF-ACTIONS-HOST-1).
#
# A Claude Code routine runs overlap, so a routine run takes the comment lock
# (-Lock comments). The GitHub Actions workflow lets one run go at a time
# through its concurrency group, so its run takes no lock (-Lock none). A run
# with the wrong lock for the host can act on a job while another run acts on
# it too. So the run checks the registry before it writes anything: the
# registry says which coordinator is on. Pure: no external call.

function Get-SfCoordinatorHostProblem {
    <#
    .SYNOPSIS
        Says why a coordinator run with this lock must do nothing, from the
        work-type registry; nothing means the run may go on.
    .DESCRIPTION
        -Lock none: the GitHub Actions coordinator (github-actions-coordinator)
        must be the one coordinator that is on and usable
        (Test-SfWorkTypeUsable).

        -Lock comments: the run does nothing when the GitHub Actions
        coordinator is on and usable, because that host takes no comment
        lock.

        With either lock, a registry that could not be read or was refused
        is Not known: the run cannot tell which host is on, so it does
        nothing (hard rule 13). It never reads a missing registry as "the
        GitHub Actions host is off" (SF-ACTIONS-HOST-1 review finding 1).

        Returns one sentence, or $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Registry,
        [Parameter(Mandatory)][ValidateSet('comments', 'none', IgnoreCase = $false)][string]$Lock
    )
    $actionsKey = 'github-actions-coordinator'
    if ($null -eq $Registry) {
        return 'Not known: the coordinator could not read the work-type registry, so it does not know which coordinator host is on.'
    }
    $usable = @(@($Registry['workTypes']) | Where-Object {
            $_ -is [System.Collections.IDictionary] -and @($_['roles']) -ccontains 'coordinator' -and (Test-SfWorkTypeUsable -Entry $_)
        })
    $actionsOn = [bool]@($usable | Where-Object { $_['key'] -ceq $actionsKey }).Count
    if ($Lock -ceq 'none') {
        if (-not $actionsOn) { return 'Not known: the GitHub Actions workflow is not the coordinator that is on in the work-type registry. A run with no lock does nothing.' }
        if ($usable.Count -gt 1) {
            return "Not known: the work-type registry has more than one coordinator that is on: $(Join-SfWorkTypeName -Entries $usable -Word 'and'). A run with no lock does nothing."
        }
        return $null
    }
    if ($actionsOn) { return 'Not known: the GitHub Actions workflow is a coordinator that is on in the work-type registry. It takes no comment lock, so a run with the comment lock does nothing.' }
    $null
}
