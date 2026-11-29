function Get-SfCoordinatorSettingsProblem {
    <#
    .SYNOPSIS
        Says which coordinator setting a target's settings file is missing,
        for the coordinator that the work-type registry chooses.
    .DESCRIPTION
        Which tool fills each role is in the work-type registry (design
        section 7), so Read-SfTargetSettings cannot know which coordinator a
        target uses. The caller gives that choice here. Pure: no external call.

        Design section 5:
        - the coordinator routine (claude-routines) takes a lock on one lock
          issue for each target, so it needs coordinator.lockIssue;
        - the Azure Functions app (azure-functions) is deployed into an Azure
          region, so it needs coordinator.azureRegion. A target whose
          mergeCall is azure-functions uses that app for the merge call, so it
          needs the region too.

        Returns one plain sentence for each missing setting; nothing means the
        settings file has what this coordinator needs. A missing setting is
        not known, never a default: the caller lets the jobs of that target
        wait for the owner (CLAUDE.md hard rule 13).
    .EXAMPLE
        Get-SfCoordinatorSettingsProblem -Settings $settings -Coordinator claude-routines
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][PSTypeName('SoftwareFactory.TargetSettings')]$Settings,
        [Parameter(Mandatory)][ValidateSet('claude-routines', 'azure-functions')][string]$Coordinator
    )

    $lockIssue = $Settings.coordinator.lockIssue
    $region = $Settings.coordinator.azureRegion
    if ($Coordinator -ceq 'claude-routines' -and $null -eq $lockIssue) {
        'The coordinator is a Claude Code routine. The settings file does not give its lock issue (coordinator.lockIssue).'
    }
    if ($Coordinator -ceq 'azure-functions' -and $null -eq $region) {
        'The coordinator is the Azure Functions app. The settings file does not give its Azure region (coordinator.azureRegion).'
    }
    elseif ($Settings.mergeCall -ceq 'azure-functions' -and $null -eq $region) {
        'The Azure Functions app makes the merge call. The settings file does not give its Azure region (coordinator.azureRegion).'
    }
}
