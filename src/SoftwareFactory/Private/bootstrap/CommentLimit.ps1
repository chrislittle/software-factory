# The limit on who can comment in a public target (SF-STRANGER-RUNS-1, review
# finding SR-04; design section 13, The comment limit). On a public target any
# GitHub account can comment on a job ticket, and a comment can start a
# coordinator run. GitHub's interaction limit stops that for a time. The
# factory reads the limit and never sets it. Pure: Get-SfCommentLimitState
# (the boundary) does the read.
#
# Sources, read 2026-12-24: the fields and the values of the limit are in
# GitHub's REST description (npm @octokit/openapi-types 30.0.0, "Get
# interaction restrictions for a repository"): limit is existing_users,
# contributors_only or collaborators_only; expires_at is a time; with no
# restriction the response is empty. GitHub's page says the same, and that
# each limit ends after six months at most
# (https://docs.github.com/en/rest/interactions/repos, read 2026-12-24 by
# another session of this work; not opened from this container). The place of
# the setting is from GitHub's page "Limiting interactions in your repository"
# (a web search extract; design section 13 names the page).

function Get-SfCommentLimitStep {
    <# How the owner sets the limit, in the words of Your actions and of the readiness line. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository)
    @(
        "On GitHub, open the Settings of $Repository, then Moderation options, then Interaction limits."
        'Select the limit to repository collaborators, for 6 months.'
        'GitHub keeps the limit for at most 6 months. Then every account can comment again. Then set it again.'
    ) -join ' '
}

function Get-SfCommentLimitAction {
    <#
        The Your actions line of the bootstrap: for a public target, and,
        with a condition, when GitHub did not say whether the target is
        private. $null for a private target.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Repository, [Parameter()][AllowNull()][object]$Private)
    if ($Private -is [bool] -and $Private) { return $null }
    $lead = if ($Private -is [bool]) { '' } else { "GitHub did not say whether $Repository is private. If it is public, do this step. " }
    $lead + (@(
            "Limit comments in $Repository to collaborators."
            'In a public repository, any GitHub account can comment on a job ticket, and a comment can start a coordinator run.'
            (Get-SfCommentLimitStep -Repository $Repository)
            'The limit also stops new issues and new pull requests of other accounts.'
            'Not known: whether the GitHub Apps of the factory can comment under the limit. Nobody measured it.'
            "The factory does not set the limit. Test-SfFactoryReady -Repository $Repository shows the day when it ends."
        ) -join ' ')
}

function Get-SfCommentLimitLine {
    <#
        The readiness line Comment limit. -Private: the private field of the
        repository, or $null. -Answer: what Get-SfCommentLimitState read
        (Status, Message, Body), or $null when it was not read. -Now: the
        time to compare the end of the limit with.

        Passed for a private target, and for collaborators_only with an end
        after -Now. Missing for no limit, for a weaker limit and for a limit
        that ended. Not known for every other answer (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter()][AllowNull()][object]$Private,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Answer,
        [Parameter(Mandatory)][DateTimeOffset]$Now
    )
    $check = 'Comment limit'
    if ($Private -isnot [bool]) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail "GitHub did not say whether $Repository is private. Only a public repository needs a limit on comments.") }
    if ($Private) { return (New-SfReadyLine -Check $check -Result 'Passed' -Detail "$Repository is private, so it needs no limit on comments.") }
    if ($null -eq $Answer -or $Answer['Status'] -ne 200) {
        $said = if ($Answer -and [int]$Answer['Status'] -gt 0) { "GitHub answered the read of the limit on comments with HTTP $($Answer['Status'])." } else { 'GitHub did not answer the read of the limit on comments.' }
        return (New-SfReadyLine -Check $check -Result 'Not known' -Detail $said)
    }
    $unread = { New-SfReadyLine -Check $check -Result 'Not known' -Detail "The factory cannot read GitHub's answer about the limit on comments in $Repository." }
    $body = $Answer['Body']
    if ($body -isnot [System.Collections.IDictionary]) { return (& $unread) }
    $step = Get-SfCommentLimitStep -Repository $Repository
    if ($body.Count -eq 0) {
        return (New-SfReadyLine -Check $check -Result 'Missing' -Detail "$Repository has no limit on comments. Any GitHub account can comment on a job ticket. $step")
    }
    $limit = $body['limit']
    if ($limit -cnotin 'collaborators_only', 'contributors_only', 'existing_users') { return (& $unread) }
    # ConvertFrom-Json gives a time as a DateTime, and another text as text.
    $ends = [DateTimeOffset]::MinValue
    $given = $body['expires_at']
    if ($given -is [datetime]) { $ends = [DateTimeOffset]::new($given.ToUniversalTime()) }
    elseif (-not ($given -is [string] -and [DateTimeOffset]::TryParse($given, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$ends))) { return (& $unread) }
    $day = $ends.ToUniversalTime().ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    if ($ends -le $Now) {
        return (New-SfReadyLine -Check $check -Result 'Missing' -Detail "The limit on comments in $Repository ended on $day (UTC). Any GitHub account can comment on a job ticket. $step")
    }
    if ($limit -cne 'collaborators_only') {
        return (New-SfReadyLine -Check $check -Result 'Missing' -Detail "The limit on comments in $Repository does not stop every stranger. It must let only collaborators comment. $step")
    }
    New-SfReadyLine -Check $check -Result 'Passed' -Detail "Only a collaborator can comment in $Repository. The limit ends on $day (UTC). Set it again before that day."
}
