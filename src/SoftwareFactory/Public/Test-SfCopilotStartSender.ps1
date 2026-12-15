function Test-SfCopilotStartSender {
    <#
    .SYNOPSIS
        The first step of the factory workflow factory-copilot-start.yml:
        it checks the account that added the start label, before any step
        loads the token.
    .DESCRIPTION
        Design section 7, How the Copilot cloud agent starts (review round 1
        of SF-COPILOT-AGENT-START-NO-PC-1). An account with the triage role
        can add a label. Without this check, its label would start a run
        that loads the owner's token. This step has no token: it reads the
        settings file from the checkout of the default branch, and makes no
        call to GitHub.

        The rule is Get-SfCopilotStartSenderDecision: an owner or the login
        of a coordinator source is allowed; any other account is refused,
        and the run stays green; no settings file or no sender is Not known,
        and the run is red.
    .OUTPUTS
        An object with Allowed, ExitCode and Report (the lines for the log).
    .EXAMPLE
        Test-SfCopilotStartSender -SettingsPath ./.factory/settings.json -Sender contoso-owner
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SettingsPath,
        [Parameter()][AllowEmptyString()][string]$Sender
    )
    $settings = $null
    try {
        # A .NET file call needs an absolute path: PowerShell's own location,
        # not the process folder (the powershell-traps skill).
        $full = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($SettingsPath)
        $settings = Read-SfTargetSettings -Json ([System.IO.File]::ReadAllText($full))
    }
    catch { $settings = $null }
    Get-SfCopilotStartSenderDecision -Settings $settings -Sender $Sender
}
