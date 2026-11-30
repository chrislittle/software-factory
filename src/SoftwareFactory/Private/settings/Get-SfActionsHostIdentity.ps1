# The identity of a comment that a GitHub Actions workflow writes with
# GITHUB_TOKEN (design section 14.5, probe 3 of SF-ACTIONS-HOST-1). The
# bootstrap writes it as the coordinator's trusted source on that host, and
# the guard counts it as an identity a builder can use (design section 5, One
# identity for each role). It lives with the settings rules, not in the
# bootstrap, so the guard does not depend on the bootstrap (SF-VERDICT-SOURCE-1
# review).

function Get-SfActionsHostLogin {
    <# The login of a comment the coordinator workflow writes with GITHUB_TOKEN (design section 14.5, probe 3). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'github-actions[bot]'
}

function Get-SfActionsHostApp {
    <# The performed_via_github_app slug of such a comment (design section 14.5, probe 3). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'github-actions'
}
