# Whose comment counts (design section 5): a comment counts only when its
# login and its GitHub App match one trusted source of the settings file, of
# the kind the reader needs. One rule for every reader of the factory's own
# comments: the app's status comment reader (Test-SfAppCoordinatorAuthor) and
# the merge proof's record reader (SF-MERGE-PROOF-1).

function Test-SfTrustedCommentAuthor {
    <#
        True when a comment (a GitHub REST issue comment, as a hashtable)
        carries the login and the GitHub App of one trusted source of the
        given kind. The comment's GitHub App is its performed_via_github_app
        slug, or null when GitHub gives none. Measured 2026-11-29 on a
        routine's comment in factory-sandbox (issue 17): the slug is "claude",
        and user.login is the owner's account. All three fields compare with
        their case.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Comment,
        [Parameter()][AllowNull()][object[]]$Sources,
        [Parameter(Mandatory)][string]$Kind
    )
    $user = $Comment['user']
    $login = if ($user -is [System.Collections.IDictionary] -and $user['login'] -is [string]) { $user['login'] } else { $null }
    if (-not $login) { return $false }
    $via = $Comment['performed_via_github_app']
    $app = if ($via -is [System.Collections.IDictionary] -and $via['slug'] -is [string]) { $via['slug'] } else { $null }
    if ($app -eq '') { $app = $null }
    [bool]@(@($Sources) | Where-Object {
            $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq $Kind -and
            $_['login'] -ceq $login -and $_['performedViaGitHubApp'] -ceq $app
        }).Count
}
