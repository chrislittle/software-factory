# The state, round and owner flag of a job, from its labels (design section 4;
# lifted out of Get-SfNextStep by the SF-APP-1 review).
#
# ONE RULE, TWO PLACES. The step table reads labels here; the app reads them
# with stageOf in src/app/index.html. Both are held to one fixture,
# tests/fixtures/job-labels.json, by tests/unit/StepTable.Tests.ps1 and
# tests/js/app.test.js (AGENTS.md section 1, item 7). Change both, and the
# fixture, together.

function Get-SfJobLabelState {
    <#
        Reads the labels of one job ticket. Returns State (a state name, or
        $null; when Problem is set, the state is Not known whatever State
        holds), Round (1 to 3, or 0 when it is not known),
        RoundMissing ($true when the step adds round:1), NeedsOwner, and
        Problem (a "Not known:" sentence, or $null).
        - Every factory: label except factory:needs-owner is a state label.
          None, two, or one the step table does not know: Not known.
        - The round comes from the one round:<n> label, n from 1 to 3. Two
          round labels, or another n: Not known. No round label: round 1 at
          to-sort, ready, merged and stopped (the step adds round:1 when the
          builder starts); Not known at any other state.
        - Two worker:<type> labels: Not known.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Labels)

    $ownerLabel = 'factory:needs-owner'
    $all = @($Labels | ForEach-Object { [string]$_ })
    $stateNames = @('to-sort', 'ready', 'building', 'review', 'ci', 'merged', 'stopped')
    $stateLabels = @($all | Where-Object { $_ -clike 'factory:*' -and $_ -cne $ownerLabel })
    $roundLabels = @($all | Where-Object { $_ -clike 'round:*' })
    $workerLabels = @($all | Where-Object { $_ -clike 'worker:*' })
    $state = $null
    $problem = $null
    if ($stateLabels.Count -eq 0) { $problem = 'Not known: the job ticket has no state label.' }
    elseif ($stateLabels.Count -gt 1) { $problem = 'Not known: the job ticket has more than one state label.' }
    else {
        $state = $stateLabels[0].Substring('factory:'.Length)
        if ($stateNames -cnotcontains $state) { $problem = 'Not known: the job ticket has a state label that the step table does not know.'; $state = $null }
    }

    $round = 0
    $roundMissing = $false
    if (-not $problem) {
        if ($roundLabels.Count -gt 1) { $problem = 'Not known: the job ticket has more than one round label.' }
        elseif ($roundLabels.Count -eq 1) {
            if ($roundLabels[0] -cmatch '^round:([1-3])$') { $round = [int]$Matches[1] }
            else { $problem = 'Not known: the round label is not round 1, 2 or 3.' }
        }
        elseif ($state -in 'to-sort', 'ready') { $round = 1; $roundMissing = $true }
        elseif ($state -notin 'merged', 'stopped') { $problem = 'Not known: the job ticket has no round label.' }
        else { $round = 1 }
    }
    if (-not $problem -and $workerLabels.Count -gt 1) { $problem = 'Not known: the job ticket has more than one work type label.' }

    [pscustomobject]@{
        State        = $state
        Round        = $round
        RoundMissing = $roundMissing
        NeedsOwner   = ($all -ccontains $ownerLabel)
        Problem      = $problem
    }
}
