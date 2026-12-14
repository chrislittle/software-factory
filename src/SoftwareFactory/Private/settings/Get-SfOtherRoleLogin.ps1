# One identity for each role (design section 5, SF-VERDICT-SOURCE-1): a
# verdict proves nothing when its account is one that a builder, the
# coordinator or the decider can also post as. This file names those
# accounts, from the settings file alone, so the guard can refuse such a
# verdict when the factory merges by itself. SF-DECIDER-SOURCE-1 added the
# decider: a decider answer must never stand beside a verdict from the same
# account (design section 5, The decider's identity).

function Get-SfOtherRoleLogin {
    <#
        The GitHub logins that a builder, the coordinator or the decider can
        post as, from a settings object that Read-SfTargetSettings read:

        - each login in owners: a PC builder runs gh as an owner, and a
          builder in a cloud scheduled task posts as an owner through the
          GitHub App claude (measured, design section 5);
        - github-actions[bot]: a builder can push a workflow file that runs on
          push and posts with GITHUB_TOKEN as that account (design section
          14.5);
        - the login of each coordinator source;
        - the login of each decider source (SF-DECIDER-SOURCE-1). The
          decider's own reader takes the decider sources out first
          (Get-SfDeciderRefusedLogin), so a decider is never refused for
          its own login.

        Each login comes once. A login is a fact of the comment that GitHub
        sets; the GitHub App is not part of the compare, because one login
        through another GitHub App is still the same account.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowNull()][object]$Settings)
    $found = [System.Collections.Generic.List[string]]::new()
    $add = {
        param($login)
        if ($login -is [string] -and $login -and -not ($found -contains $login)) { $found.Add($login) }
    }
    if ($null -ne $Settings) {
        foreach ($owner in @($Settings.owners)) { & $add $owner }
    }
    & $add (Get-SfActionsHostLogin)
    if ($null -ne $Settings) {
        foreach ($source in @($Settings.trustedSources)) {
            if ($source -is [System.Collections.IDictionary] -and $source['kind'] -cin 'coordinator', 'decider') { & $add $source['login'] }
        }
    }
    $found.ToArray()
}
