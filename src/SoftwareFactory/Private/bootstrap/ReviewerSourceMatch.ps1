# Does the place where a reviewer runs match its trusted source
# (SF-REVIEWER-SOURCE-MATCH-1; design section 5, Where each reviewer posts
# from)? A verdict counts only when the login and the GitHub App of its
# comment match a trusted source of its kind. The place decides both, so a
# reviewer in the wrong place gives verdicts that count for nothing.
#
# One rule for the install's report (Your actions) and the readiness line
# Reviewer source. It asks the matcher that the record reader uses
# (Test-SfTrustedCommentAuthor) with a comment of the shape of the place, so
# there is no second rule about what counts. Pure: no call leaves the
# process. It changes nothing and refuses nothing.

function Get-SfReviewerPlacePost {
    <#
        How GitHub shows a comment that a reviewer posts from -Place (runsOn
        of the registry): Measured, App (the GitHub App, or $null for none)
        and Words (the place, for a sentence). The login is the owner's in
        both measured places:
          pc               gh as the owner, no GitHub App (measured
                           2026-11-29, SF-BUILDER-SOURCE-1);
          anthropic-cloud  the GitHub App claude (measured 2026-11-29 on a
                           comment of a cloud scheduled task, design section
                           5, Where it runs). No comment of a reviewer there
                           was measured (SF-CLOUD-REVIEWERS-1).
        Every other place, and a place the rule does not know, is not
        measured: never a match (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Place)
    $measured = $false
    $app = $null
    $words = 'has no proven place'
    switch -CaseSensitive ($Place) {
        'pc' { $measured = $true; $words = 'on the PC' }
        'anthropic-cloud' { $measured = $true; $app = 'claude'; $words = "in Anthropic's cloud" }
        'github-hosted-runner' { $words = 'on a GitHub-hosted runner' }
        'azure-functions' { $words = 'in the Azure Functions app' }
        'owner-session' { $words = "in the owner's own session" }
    }
    [pscustomobject]@{ Measured = $measured; App = $app; Words = $words }
}

function Get-SfReviewerSourceMatch {
    <#
    .SYNOPSIS
        For each reviewer and security reviewer that is on: does a verdict
        from its place match a trusted source of its kind?
    .DESCRIPTION
        -Registry: from ConvertFrom-SfWorkTypeRegistry. -Settings: from
        Read-SfTargetSettings. $null for one that was not read, and then Read
        is $false and Reason says which.

        Items has one object for each entry that is on and each of the two
        roles it fills: Name, Usable (Test-SfWorkTypeUsable: it can get
        work), Kind (the kind of the trusted source), Place, Logins, App,
        Trusted (the sources of the kind, in words), Cause and Result:
          match      every account in owners matches from this place;
          no-match   Cause no-source: the settings file has no source of the
                     kind. Cause other-source: no source matches;
          not-known  Cause place: how a comment from there looks is not
                     measured. Cause login: only some accounts match, or an
                     account that is not in owners (Logins names them), and
                     the settings file does not say which one posts.
        A [bot] login never posts from the two measured places, so a source
        on a GitHub App of its own does not match (SF-REVIEWER-APP-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Registry,
        [Parameter()][AllowNull()][object]$Settings
    )
    $reason = if ($null -eq $Registry -or -not (Test-SfWorkTypeRegistryMark -Registry $Registry)) { 'The registry was not read.' }
    elseif ($null -eq $Settings) { 'The settings file was not read.' }
    if ($reason) { return [pscustomobject]@{ Read = $false; Reason = $reason; Items = @() } }

    $owners = @($Settings.owners | ForEach-Object { [string]$_ })
    $items = foreach ($entry in @($Registry['workTypes'])) {
        if ($entry['on'] -ne $true) { continue }
        foreach ($role in 'reviewer', 'security-reviewer') {
            if (@($entry['roles']) -cnotcontains $role) { continue }
            $kind = if ($role -ceq 'reviewer') { 'reviewer' } else { 'securityReviewer' }
            $post = Get-SfReviewerPlacePost -Place ([string]$entry['runsOn'])
            $sources = @(@($Settings.trustedSources) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq $kind })
            $logins = $owners
            if (-not $sources.Count) { $result = 'no-match'; $cause = 'no-source' }
            elseif (-not $post.Measured) { $result = 'not-known'; $cause = 'place' }
            else {
                $accounts = @(@($owners) + @($sources | ForEach-Object { [string]$_['login'] } | Where-Object { -not $_.EndsWith('[bot]', [System.StringComparison]::Ordinal) }) | Select-Object -Unique)
                $via = if ($post.App) { @{ slug = $post.App } } else { $null }
                $counts = @($accounts | Where-Object { Test-SfTrustedCommentAuthor -Comment @{ user = @{ login = $_ }; performed_via_github_app = $via } -Sources $sources -Kind $kind })
                if (-not $counts.Count) { $result = 'no-match'; $cause = 'other-source' }
                elseif (@($owners | Where-Object { $counts -cnotcontains $_ }).Count) { $result = 'not-known'; $cause = 'login'; $logins = $counts }
                else { $result = 'match'; $cause = '' }
            }
            [pscustomobject]@{
                Name = [string]$entry['name']; Usable = (Test-SfWorkTypeUsable -Entry $entry); Kind = $kind; Place = [string]$entry['runsOn']; Result = $result; Cause = $cause; Logins = @($logins); App = $post.App
                Trusted = @($sources | ForEach-Object { Get-SfSourceWords -Login ([string]$_['login']) -App $_['performedViaGitHubApp'] } | Select-Object -Unique)
            }
        }
    }
    [pscustomobject]@{ Read = $true; Reason = ''; Items = @($items) }
}

function Get-SfSourceWords {
    <# An account and its GitHub App as words: "contoso-owner through the GitHub App claude". #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Login, [Parameter()][AllowNull()][object]$App)
    if ($App) { "$Login through the GitHub App $App" } else { "$Login with no GitHub App" }
}

function Get-SfReviewerSourceSentence {
    <#
        The words for the owner: one text for each group of reviewers with
        the same answer that is not a match. The texts say what it means and
        what to do. They never advise a trusted source: the owner's login is
        also a builder's, from each of the two measured places. They do not
        choose where a reviewer runs: that is the owner's decision.

        -SkipNoSource leaves out the cause no-source, for a caller that says
        it in a line of its own.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$Match, [switch]$SkipNoSource)
    # Two files that were not read give one text, never silence.
    if (-not $Match.Read) { return "It is not known if a verdict of each reviewer counts. $($Match.Reason)" }
    $bad = @($Match.Items | Where-Object { $_.Result -cne 'match' -and -not ($SkipNoSource -and $_.Cause -ceq 'no-source') })
    $matched = @($Match.Items | Where-Object { $_.Result -ceq 'match' -and $_.Usable } | ForEach-Object Kind)
    foreach ($group in @($bad | Group-Object { @($_.Result, $_.Cause, $_.Place, ($_.Logins -join ','), ($_.Trusted -join ',')) -join '|' } -CaseSensitive)) {
        $first = $group.Group[0]
        $post = Get-SfReviewerPlacePost -Place $first.Place
        $names = @($group.Group | ForEach-Object Name | Select-Object -Unique)
        $many = $names.Count -gt 1
        $who = Join-SfWorkTypeName -Entries @($names | ForEach-Object { @{ name = $_ } }) -Word 'and' -Article
        $whoStart = $who.Substring(0, 1).ToUpperInvariant() + $who.Substring(1)
        $kinds = @($group.Group | ForEach-Object Kind | Select-Object -Unique)
        $roles = @($kinds | ForEach-Object { if ($_ -ceq 'reviewer') { 'the reviewer' } else { 'the security reviewer' } }) -join ' and '
        $its = if ($many) { 'their' } else { 'its' }
        $runs = if ($first.Place -ceq 'to-prove') { "$whoStart $(if ($many) { 'have' } else { 'has' }) no proven place." } else { "$whoStart $(if ($many) { 'run' } else { 'runs' }) $($post.Words)." }

        $say = [System.Collections.Generic.List[string]]::new()
        switch ($first.Cause) {
            'login' {
                $say.Add($runs)
                $say.Add("A verdict from there counts only when it carries $(Get-SfSourceWords -Login ($first.Logins -join ' or ') -App $first.App).")
                $say.Add('The factory does not know which account posts there, so it is not known if a verdict from there counts.')
                $say.Add("Make sure that $($first.Logins -join ' or ') is the account that posts there.")
            }
            'place' {
                $say.Add($runs)
                $say.Add('No run has measured which account and which GitHub App a comment from there carries. So it is not known if a verdict from there counts.')
                $say.Add("Start no job that needs $its verdict until a run measures it.")
            }
            default {
                if ($first.Cause -ceq 'no-source') {
                    $say.Add("The settings file has no trusted source for $roles, so no verdict of $who counts.")
                    $say.Add("A job that needs $its verdict does not merge.")
                }
                else {
                    $say.Add($runs)
                    $say.Add("A comment from there carries $(Get-SfSourceWords -Login ($first.Logins -join ' or ') -App $first.App).")
                    $say.Add("For $roles, the settings file trusts only $($first.Trusted -join ' and ').")
                    $say.Add("The two do not match, so no verdict from there counts. A job that needs $its verdict does not merge.")
                    if ($first.Place -ceq 'pc') {
                        $say.Add("The PC command does not start $(if ($many) { 'them' } else { 'it' }).")
                        $say.Add('Do not add that account with no GitHub App as a trusted source: a builder on the PC posts the same way.')
                    }
                    else { $say.Add("A builder $($post.Words) posts the same way as this reviewer, so a source for that account does not prove who wrote a verdict.") }
                }
                # The coordinator does not compare the source before it starts
                # a reviewer (Get-SfStartWorkType; SF-REVIEWER-START-MATCH-1).
                if (-not @($kinds | Where-Object { $matched -cnotcontains $_ }).Count) {
                    $say.Add("Another work type that is on fills each role and matches its source. The coordinator starts the first one of each role in the registry. Set $who off in .factory/work-types.json.")
                }
                else {
                    $say.Add("Start no job that needs $its verdict until the place and the trusted source match.")
                    $say.Add('The factory has no reviewer yet that posts as a GitHub App of its own (SF-REVIEWER-APP-1).')
                    if ($first.Place -ceq 'pc') { $say.Add("Where a reviewer runs is the owner's decision (SF-REVIEWERS-OFF-PC-1).") }
                }
            }
        }
        $say -join ' '
    }
}

function Get-SfReviewerSourceLine {
    <#
        The readiness line Reviewer source, from Get-SfReviewerSourceMatch.
        Not known when a file was not read. Missing when no reviewer is on,
        or when one that is on does not match. Not known when none is wrong
        and one is Not known. Passed only when each one matches.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Match)
    $check = 'Reviewer source'
    if (-not $Match.Read) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail $Match.Reason) }
    $words = @(Get-SfReviewerSourceSentence -Match $Match)
    $noReviewer = -not @($Match.Items | Where-Object Kind -CEQ 'reviewer').Count
    if ($noReviewer) { $words = @('No reviewer is on in .factory/work-types.json, so no job gets a verdict.') + $words }
    if ($noReviewer -or @($Match.Items | Where-Object Result -CEQ 'no-match').Count) { return (New-SfReadyLine -Check $check -Result 'Missing' -Detail ($words -join ' ')) }
    if ($words.Count) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail ($words -join ' ')) }
    $names = Join-SfWorkTypeName -Entries @($Match.Items | ForEach-Object Name | Select-Object -Unique | ForEach-Object { @{ name = $_ } }) -Word 'and' -Article
    New-SfReadyLine -Check $check -Result 'Passed' -Detail "The place and the trusted source match for $names. No sandbox run has measured a verdict of a reviewer from there yet. The line Reviewer identity says if a builder can post as the same account."
}
