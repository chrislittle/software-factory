# One owner action from the app that Start-SfApp serves (SF-APP-LOCAL-1;
# design section 11, The local server; section 4, The control issue).
#
# The action is a name from a fixed list (Get-SfAppActionPlan), and each name
# is one GitHub REST call on the control issue. The issue number comes from
# the settings file on the default branch, never from the request. Every read
# and write goes through a boundary function that the factory already has
# (CLAUDE.md hard rule 2, and reuse, AGENTS.md section 2):
# - Invoke-SfGitHubRest for the repository and the account gh runs as;
# - Get-SfMergeProofFile and ConvertFrom-SfMergeProofSettingsFile for the
#   settings, as the merge proof reads them;
# - Set-SfCoordinatorLabels, the coordinator's one label writer, for the one
#   label write (SF-MERGE-COMMAND-WRITERS-1);
# - Get-SfMergeProofList and Get-SfControlLabelState for the read after the
#   write, by the merge proof's own rule.
#
# UNKNOWN IS ITS OWN ANSWER (hard rule 13): a write GitHub took is not proof.
# The answer is done only when the read after the write gives what the owner
# asked for. A failed write may still have reached GitHub, so it is Not
# known, never refused.

function Invoke-SfAppOwnerAction {
    <#
    .SYNOPSIS
        Runs one owner action on the control issue, and gives the answer
        (schema app-action-answer) as an ordered hashtable.
    .DESCRIPTION
        In this order, and it stops at the first refusal, before any write:
        1. The action must be in the list.
        2. The settings file on the default branch must be readable, accepted
           by the factory's reader, and name a control issue.
        3. The account that gh runs as must be in owners (its case counts, as
           the merge proof compares it).
        4. One write: add or remove the label.
        5. The labels and issue events of the control issue, read again, give
           the pause by the merge proof's rule. Done only when it is what the
           action wants.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Action
    )
    $plan = Get-SfAppActionPlan -Action $Action
    if ($null -eq $plan) {
        return (New-SfAppActionAnswer -Action $null -Result 'refused' -Paused $null -Lines @('Start-SfApp refused the action. It knows only pause and resume. It wrote nothing.'))
    }
    $refused = { param([string[]]$Lines) New-SfAppActionAnswer -Action $plan.Action -Result 'refused' -Paused $null -Lines $Lines }

    $settingsRead = $null
    try {
        $repo = Invoke-SfGitHubRest -Method GET -Path "repos/$Repository"
        $branch = if ($repo -is [System.Collections.IDictionary] -and $repo['default_branch'] -is [string]) { $repo['default_branch'] } else { $null }
        if ($branch) {
            $file = Get-SfMergeProofFile -Repository $Repository -FilePath '.factory/settings.json' -Ref $branch
            $settingsRead = (ConvertFrom-SfMergeProofSettingsFile -File $file).Read
        }
    }
    catch { $settingsRead = $null }
    if ($null -eq $settingsRead) {
        return (& $refused @(
                'Not known: Start-SfApp could not read the settings file on the default branch, or the factory refuses it.',
                'Start-SfApp wrote nothing.'))
    }
    $controlIssue = $settingsRead.controlIssue
    if ($null -eq $controlIssue) {
        return (& $refused @(
                'The settings file names no control issue. Write its number as controlIssue in .factory/settings.json.',
                'Start-SfApp wrote nothing.'))
    }
    $owners = [string[]]@($settingsRead.owners)

    $login = $null
    try {
        $user = Invoke-SfGitHubRest -Method GET -Path 'user'
        if ($user -is [System.Collections.IDictionary] -and $user['login'] -is [string]) { $login = $user['login'] }
    }
    catch { $login = $null }
    if (-not $login) {
        return (& $refused @('Not known: Start-SfApp could not read the GitHub account that gh uses.', 'Start-SfApp wrote nothing.'))
    }
    if ($owners -cnotcontains $login) {
        return (& $refused @(
                "gh uses the GitHub account $login. That account is not in owners in the settings file.",
                'The merge proof does not count a label from that account. Start-SfApp wrote nothing.'))
    }

    try {
        if ($plan.Write -ceq 'add') { Set-SfCoordinatorLabels -Repository $Repository -Issue $controlIssue -Add @($plan.Label) }
        else { Set-SfCoordinatorLabels -Repository $Repository -Issue $controlIssue -Remove @($plan.Label) }
    }
    catch {
        return (New-SfAppActionAnswer -Action $plan.Action -Result 'not-known' -Paused $null -Lines @(
                "Not known: GitHub did not confirm the write to the control issue #$controlIssue. The write can have happened.",
                'Reload the page to read GitHub again.'))
    }

    $paused = $null
    try {
        # Get-SfMergeProofList gives the list as one object (return , $list):
        # a plain assignment keeps it a list; @() would wrap it in another.
        $labels = Get-SfMergeProofList -Path "repos/$Repository/issues/$controlIssue/labels" -Query @{ per_page = 100 }
        $events = Get-SfMergeProofList -Path "repos/$Repository/issues/$controlIssue/events" -Query @{ per_page = 100 }
        $paused = Get-SfControlLabelState -Labels $labels -Events $events -Owners $owners -Name $plan.Label
    }
    catch { $paused = $null }

    if ($paused -is [bool] -and $paused -eq $plan.Want) {
        $lines = if ($paused) {
            @("The pause label is on the control issue #$controlIssue.", 'The guard refuses every merge while the pause is on.')
        }
        else {
            @("The pause label is not on the control issue #$controlIssue.", 'The pause does not stop a merge now.')
        }
        return (New-SfAppActionAnswer -Action $plan.Action -Result 'done' -Paused $paused -Lines $lines)
    }
    $said = if ($null -eq $paused) { 'Not known: after the write, the merge proof reads the pause as Not known.' }
    elseif ($paused) { 'Not known: after the write, the merge proof still reads the pause as on.' }
    else { 'Not known: after the write, the merge proof still reads the pause as off.' }
    $lines = @($said)
    if ($null -eq $paused) { $lines += 'The guard refuses every merge while the pause is Not known.' }
    $lines += 'Reload the page to read GitHub again.'
    New-SfAppActionAnswer -Action $plan.Action -Result 'not-known' -Paused $paused -Lines $lines
}
