# SF-CHANGELOG-WATCH-1. The pure parts of the weekly release notes check
# (.github/workflows/changelog-watch.md): the three sources, a reader for
# each, the window, the report, and the lookup of the one open
# issue. Nothing here reads the web: tools/Get-SfReleaseNotes.ps1 passes the
# read, and tests/unit/ChangelogWatch.Tests.ps1 passes made-up pages.
#
# Unknown is its own answer (CLAUDE.md hard rule 13): a source that cannot be
# read, or a page in which the reader finds no entry at all, is "Not read". It
# is never "no change", and the workflow fails the run for it.

$ErrorActionPreference = 'Stop'

function Get-SfReleaseNoteSource {
    <#
    .SYNOPSIS
        The three release note sources that the factory depends on, each
        with the reader of its shape. Read on 2026-12-17:
        - the GitHub changelog index lists about a month of entries. Its RSS
          feed holds only the newest 10, about a day and a half, so a weekly
          run cannot use the feed;
        - the GitHub releases of Claude Code give a UTC time for each
          release. The CHANGELOG.md file gives no dates;
        - the Claude platform release notes, as Markdown, give a dated
          heading for each day.
    #>
    @(
        [pscustomobject]@{ Name = 'GitHub changelog'; Kind = 'changelog-html'; Url = 'https://blog.github.com/changelog/'; PageUrl = 'https://blog.github.com' }
        [pscustomobject]@{ Name = 'Claude Code releases'; Kind = 'release-json'; Url = 'https://api.github.com/repos/anthropics/claude-code/releases?per_page=100'; PageUrl = '' }
        [pscustomobject]@{ Name = 'Claude platform release notes'; Kind = 'notes-md'; Url = 'https://platform.claude.com/docs/en/release-notes/overview.md'; PageUrl = 'https://platform.claude.com/docs/en/release-notes/overview' }
    )
}

function ConvertTo-SfPlainText([string]$Html) {
    $text = [regex]::Replace($Html, '<[^>]+>', ' ')
    $text = [System.Net.WebUtility]::HtmlDecode($text)
    ([regex]::Replace($text, '\s+', ' ')).Trim()
}

function ConvertFrom-SfChangelogHtml {
    <#
    .SYNOPSIS
        The entries of the GitHub changelog index. Each entry is an li
        element with the attribute data-entry; it holds a time element with
        a datetime date, a link to /changelog/<date>-<slug>/, a span with the
        entry type, and links to its labels. The class names are generated,
        so the reader does not use them.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Html,
        [Parameter(Mandatory)][string]$BaseUrl
    )
    $starts = @([regex]::Matches($Html, '<li\b[^>]*\bdata-entry\b[^>]*>') | ForEach-Object Index)
    for ($i = 0; $i -lt $starts.Count; $i++) {
        $end = if ($i + 1 -lt $starts.Count) { $starts[$i + 1] } else { $Html.Length }
        $chunk = $Html.Substring($starts[$i], $end - $starts[$i])
        $date = [regex]::Match($chunk, '<time\b[^>]*\bdatetime="(?<d>\d{4}-\d{2}-\d{2})"')
        $link = [regex]::Match($chunk, '(?s)<a\b[^>]*\bhref="(?<u>/changelog/\d{4}-\d{2}-\d{2}-[^"]+)"[^>]*>(?<t>.*?)</a>')
        # GPT review of SF-CHANGELOG-WATCH-1: an entry that the reader cannot
        # read is a partial read. Skipping it would let the other entries
        # stand for a whole read, and a new entry would be lost.
        if (-not $date.Success -or -not $link.Success) {
            throw "Entry $($i + 1) of the index page is not in the shape that this reader knows (a time element with a datetime date, and a link to /changelog/<date>-<slug>/). Its shape may have changed."
        }
        $kind = [regex]::Match($chunk, '(?s)</time>\s*<span\b[^>]*>(?<k>[^<]+)</span>')
        $labels = @([regex]::Matches($chunk, '<a\b[^>]*\bhref="/changelog/\?label=[^"]*"[^>]*>(?<l>[^<]+)</a>') | ForEach-Object { ConvertTo-SfPlainText $_.Groups['l'].Value })
        [pscustomobject]@{
            Date   = [datetime]::ParseExact($date.Groups['d'].Value, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture)
            Title  = ConvertTo-SfPlainText $link.Groups['t'].Value
            Url    = $BaseUrl.TrimEnd('/') + $link.Groups['u'].Value
            Kind   = if ($kind.Success) { ConvertTo-SfPlainText $kind.Groups['k'].Value } else { '' }
            Labels = $labels
            Text   = ''
        }
    }
}

function ConvertTo-SfUtcDate {
    <#
    .SYNOPSIS
        The UTC day of a time that the GitHub REST API gives. ConvertFrom-Json
        can give it as a DateTime already (of kind Utc or Local), or as text.
    #>
    param([Parameter(Mandatory)]$Value)
    if ($Value -is [datetime]) { return $Value.ToUniversalTime().Date }
    [datetimeoffset]::Parse([string]$Value, [cultureinfo]::InvariantCulture).UtcDateTime.Date
}

function ConvertFrom-SfReleaseJson {
    <#
    .SYNOPSIS
        The releases that the GitHub REST API gives for a repository: the
        UTC date of published_at, the name (or the tag), the link and the
        release text.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)
    if (-not $Json.Trim()) { return }
    foreach ($r in @($Json | ConvertFrom-Json)) {
        [pscustomobject]@{
            Date   = ConvertTo-SfUtcDate $r.published_at
            Title  = if ([string]$r.name) { [string]$r.name } else { [string]$r.tag_name }
            Url    = [string]$r.html_url
            Kind   = ''
            Labels = @()
            Text   = [string]$r.body
        }
    }
}

function Get-SfFirstSentence([string]$Text) {
    $plain = ([regex]::Replace($Text, '\[(?<t>[^\]]+)\]\([^)]*\)', '${t}')).Trim()
    $m = [regex]::Match($plain, '^(?<s>.+?[.!?])(?:\s|$)')
    $sentence = if ($m.Success) { $m.Groups['s'].Value } else { $plain }
    if ($sentence.Length -gt 160) { $sentence = $sentence.Substring(0, 157).TrimEnd() + '...' }
    $sentence
}

function ConvertFrom-SfChangelogEntryHtml {
    <#
    .SYNOPSIS
        The text of one entry page of the GitHub changelog: the div whose
        class starts with markdown-body (read 2026-12-17), as plain text. The
        menus, the share links and the footer are outside that div. A page
        without it, or with no text in it, throws: the text was not read.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Html)
    $start = [regex]::Match($Html, '<div\s+class="markdown-body[^"]*"[^>]*>')
    if (-not $start.Success) { throw 'The entry page has no markdown-body div. Its shape may have changed.' }
    $from = $start.Index + $start.Length
    $depth = 1
    $tag = [regex]::new('<div\b|</div\s*>', 'IgnoreCase').Match($Html, $from)
    while ($tag.Success) {
        if ($tag.Value -like '</*') { $depth--; if ($depth -eq 0) { break } } else { $depth++ }
        $tag = $tag.NextMatch()
    }
    $end = if ($tag.Success) { $tag.Index } else { $Html.Length }
    $text = ConvertTo-SfPlainText $Html.Substring($from, $end - $from)
    if (-not $text) { throw 'The markdown-body div of the entry page has no text.' }
    $text
}

function ConvertFrom-SfReleaseNotesMarkdown {
    <#
    .SYNOPSIS
        The bullets of a Markdown release notes page, each with the date of
        the level 3 heading above it ("### December 17, 2026"). A bullet
        before the first dated heading, or under another heading, has no
        date and is left out.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Markdown,
        [Parameter(Mandatory)][string]$PageUrl
    )
    $date = $null
    $current = $null
    $link = $PageUrl
    $entries = [System.Collections.Generic.List[object]]::new()
    $flush = {
        if ($null -ne $current -and $null -ne $date) {
            $text = ($current -join ' ').Trim()
            # All bullets are on one page. The link of each gets the day and a
            # hash of its whole text, so two bullets of one day with the same
            # first sentence have two keys (GPT review of SF-CHANGELOG-WATCH-1).
            $hash = -join ([System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes(($text -replace '\s+', ' ')))[0..3] | ForEach-Object { $_.ToString('x2') })
            $anchor = '{0}#{1}-{2}' -f $link, $date.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture), $hash
            $entries.Add([pscustomobject]@{ Date = $date; Title = Get-SfFirstSentence $text; Url = $anchor; Kind = ''; Labels = @(); Text = $text })
        }
    }
    foreach ($line in ($Markdown -split '\r?\n')) {
        $heading = [regex]::Match($line, '^###\s+(?<d>[A-Z][a-z]+ \d{1,2}, \d{4})\s*$')
        if ($heading.Success) {
            . $flush; $current = $null
            $date = [datetime]::ParseExact($heading.Groups['d'].Value, 'MMMM d, yyyy', [cultureinfo]::InvariantCulture)
            continue
        }
        if ($line -match '^#') { . $flush; $current = $null; $date = $null; continue }
        $bullet = [regex]::Match($line, '^[*-]\s+(?<t>.*)$')
        if ($bullet.Success) { . $flush; $current = [System.Collections.Generic.List[string]]::new(); $current.Add($bullet.Groups['t'].Value.Trim()); continue }
        if ($null -ne $current -and $line -match '^\s+\S') { $current.Add($line.Trim()); continue }
        if ($line -match '^\s*$') { . $flush; $current = $null }
    }
    . $flush
    $entries
}

function Get-SfReleaseNotesWindow {
    <#
    .SYNOPSIS
        The last -Days whole days before the UTC day of -Now: Since is the
        first day, and Until is the day of the run, which is not in the
        window. The workflow reads 14 days once a week, so each window
        overlaps the one before it. An entry that appears after a run, with
        a date inside that run's window, is in the next window; the report
        leaves out the entries that an earlier list named (-Listed).
    #>
    param(
        [Parameter(Mandatory)][datetimeoffset]$Now,
        [int]$Days = 7
    )
    $until = $Now.UtcDateTime.Date
    [pscustomobject]@{ Since = $until.AddDays(-$Days); Until = $until }
}

function Get-SfReleaseNotesIssueTitle {
    # The one open issue of the list. The read (Get-SfReleaseNotes.ps1) and
    # the issue step of the workflow both find it by this title.
    'Release notes: what changed for the factory'
}

function Protect-SfMention([string]$Text) {
    # Review of SF-CHANGELOG-WATCH-1: text from a release note goes into a
    # post of github-actions[bot]. An @name there mentions that account or
    # team. In backticks it is plain text. An email (a word before the @) and
    # a path (a / before it) are left as they are.
    [regex]::Replace($Text, '(?<![\w`/])@(?<n>[A-Za-z0-9][A-Za-z0-9-]*(?:/[A-Za-z0-9][A-Za-z0-9._-]*)?)', '`@${n}`')
}

function Get-SfReleaseNoteKey($Entry) {
    # The start of the entry's line in the list: its date, its title and its
    # link. A later run reads the keys back from the posts on the issue.
    # One line, so that the key reads back from the post as it was written.
    $title = Protect-SfMention ((($Entry.Title -replace '\s+', ' ').Trim()).Replace('[', '(').Replace(']', ')'))
    # A bracket or a space in a link would end the link in the read back.
    $url = ([string]$Entry.Url).Replace('(', '%28').Replace(')', '%29').Replace(' ', '%20')
    '{0} [{1}]({2})' -f $Entry.Date.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture), $title, $url
}

function Format-SfReleaseNoteLine($Entry) {
    $line = '- ' + (Get-SfReleaseNoteKey $Entry)
    $tail = @(@($Entry.Kind) + (@($Entry.Labels) -join ', ') | Where-Object { $_ })
    if ($tail.Count) { $line += ' - ' + (Protect-SfMention ($tail -join '; ')) }
    $line
}

function Get-SfListedKey {
    <#
    .SYNOPSIS
        The keys of the entries that earlier lists named and that the agent
        evaluated: each line that starts "- <date> [<title>](<link>)" in a
        list that the notes job wrote - a post of github-actions[bot] whose
        first line is "<number> new release notes from <first> to <last>." -
        when a post of github-actions[bot] that starts "## Release notes,
        <first> to <last>" (the agent's comment) comes after it and before
        the next list.
    .DESCRIPTION
        A post of a person, or another post of github-actions[bot], is not a
        list, so it cannot hide an entry from the next list. A list that the
        agent did not evaluate (the agent failed, or threat detection stopped
        its comment) hides nothing: its entries are listed again in the next
        run, while they are in its window (GPT review of SF-CHANGELOG-WATCH-1).
    .PARAMETER Posts
        Objects with Login and Body: the issue and its comments.
    #>
    param([object[]]$Posts = @())
    # The posts in their order on the issue (the body, then the comments,
    # oldest first). The workflow queues its runs, so the agent's comment of
    # a run comes after its list and before the list of the next run. A
    # list counts as evaluated only with the agent's comment that comes
    # after it and before the next list: two runs on one day have the same
    # two days, and one run must not take the comment of the other
    # (review of SF-CHANGELOG-WATCH-1).
    $pending = [System.Collections.Generic.List[string]]::new()
    $range = $null
    foreach ($post in $Posts) {
        if ([string]$post.Login -ne 'github-actions[bot]') { continue }
        $body = [string]$post.Body
        $head = [regex]::Match($body, '\A\d+ new release notes from (?<r>\d{4}-\d{2}-\d{2} to \d{4}-\d{2}-\d{2})\.(?<p> \S+ sources could not be read\. Part (?<k>\d+) of \d+\.)?')
        if ($head.Success) {
            # A later part of the same list adds to it; any other list starts anew.
            $later = $head.Groups['k'].Success -and [int]$head.Groups['k'].Value -gt 1 -and $range -eq $head.Groups['r'].Value
            if (-not $later) { $pending.Clear(); $range = $head.Groups['r'].Value }
            foreach ($m in [regex]::Matches($body, '(?m)^- (?<k>\d{4}-\d{2}-\d{2} \[[^\]\r\n]*\]\([^)\s]+\))')) { $pending.Add($m.Groups['k'].Value) }
            continue
        }
        $comment = [regex]::Match($body, '\A## Release notes, (?<r>\d{4}-\d{2}-\d{2} to \d{4}-\d{2}-\d{2})\b')
        if ($comment.Success -and $null -ne $range -and $comment.Groups['r'].Value -eq $range) {
            foreach ($k in $pending) { $k }
            $pending.Clear(); $range = $null
        }
    }
}

function Get-SfListedKeyFromIssue {
    <#
    .SYNOPSIS
        The keys of the entries that earlier lists named, read from the open
        release notes issue and its comments. No issue (the first run) gives
        no key. A read that fails, or comments that fill every page read,
        throws: a list without the earlier keys would name each entry again.
    .PARAMETER Rest
        param($Uri): one GET of the GitHub REST API, or throws.
    #>
    param(
        [Parameter(Mandatory)][scriptblock]$Rest,
        [Parameter(Mandatory)][string]$Api,
        [int]$MaxPages = 50
    )
    $issue = Find-SfOpenIssueByTitle -Rest $Rest -Api $Api -Title (Get-SfReleaseNotesIssueTitle) -Author 'github-actions[bot]'
    if (-not $issue) { return }
    $posts = [System.Collections.Generic.List[object]]::new()
    $posts.Add([pscustomobject]@{ Login = [string]$issue.user.login; Body = [string]$issue.body })
    for ($page = 1; $page -le $MaxPages; $page++) {
        $comments = @(& $Rest "$Api/issues/$($issue.number)/comments?per_page=100&page=$page" | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
        foreach ($c in $comments) { $posts.Add([pscustomobject]@{ Login = [string]$c.user.login; Body = [string]$c.body }) }
        if ($comments.Count -lt 100) { break }
        if ($page -eq $MaxPages) { throw "The comments of issue $($issue.number) fill all $MaxPages pages of 100 that were read. The earlier lists were not all read." }
    }
    Get-SfListedKey -Posts $posts.ToArray()
}

function Get-SfReleaseNotesReport {
    <#
    .SYNOPSIS
        Reads each source with -Read, keeps the entries of the window, and
        writes two copies of the list: Issue (titles and links, for the
        issue) and Full (with the text of each entry, for the agent).
    .PARAMETER Read
        param($Source): gives the text of the source's Url, or throws.
    .PARAMETER Listed
        The keys of the entries that earlier lists named (Get-SfListedKey).
    .PARAMETER ReadEntry
        param($Url): gives the HTML of one GitHub changelog entry page, or
        throws. The index page has titles only, so the agent gets the text of
        each new entry from its own page. Without it, an entry has no text.
    #>
    param(
        [Parameter(Mandatory)][scriptblock]$Read,
        [scriptblock]$ReadEntry,
        [Parameter(Mandatory)][datetimeoffset]$Now,
        [int]$Days = 14,
        [string[]]$Listed = @(),
        [object[]]$Sources = @(Get-SfReleaseNoteSource)
    )
    $window = Get-SfReleaseNotesWindow -Now $Now -Days $Days
    $known = [System.Collections.Generic.HashSet[string]]::new([string[]]@($Listed | Where-Object { $_ }), [StringComparer]::Ordinal)
    $entries = [System.Collections.Generic.List[object]]::new()
    $notRead = [System.Collections.Generic.List[object]]::new()
    $bySource = [ordered]@{}
    foreach ($source in $Sources) {
        $bySource[$source.Name] = $null
        try {
            $text = [string](& $Read $source)
            if (-not $text.Trim()) { throw 'The read gave no text.' }
            $all = @(switch ($source.Kind) {
                    'changelog-html' { ConvertFrom-SfChangelogHtml -Html $text -BaseUrl $source.PageUrl }
                    'release-json' { ConvertFrom-SfReleaseJson -Json $text }
                    'notes-md' { ConvertFrom-SfReleaseNotesMarkdown -Markdown $text -PageUrl $source.PageUrl }
                    default { throw "No reader for the kind '$($source.Kind)'." }
                })
            # A page with no entry at all is not a quiet week: the page moved
            # or its shape changed, and nothing was measured.
            if ($all.Count -eq 0) { throw 'The page has no entry in the shape that this reader knows. Its shape may have changed.' }
            # Review of SF-CHANGELOG-WATCH-1: a page that ends inside the
            # window is a partial read, not a whole one. Only an entry from
            # before the first day shows that the first day is all there.
            if (-not @($all | Where-Object { $_.Date -lt $window.Since }).Count) {
                $oldest = (@($all | Sort-Object -Property Date)[0]).Date.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
                throw "The page does not reach back to $($window.Since.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)): its oldest entry is of $oldest. The days before that were not read."
            }
            $kept = @($all | Where-Object { $_.Date -ge $window.Since -and $_.Date -lt $window.Until -and -not $known.Contains((Get-SfReleaseNoteKey $_)) } | Sort-Object -Property Date -Descending -Stable)
            if ($ReadEntry -and $source.Kind -eq 'changelog-html') {
                $withText = foreach ($e in $kept) {
                    # A page that cannot be read is Not read for that entry,
                    # and the run fails. The entry is not in the source's list,
                    # so no earlier list names it, and the next run reads it again.
                    try { $e.Text = ConvertFrom-SfChangelogEntryHtml -Html ([string](& $ReadEntry $e.Url)); $e }
                    catch { $notRead.Add([pscustomobject]@{ Source = "$($source.Name): $(Protect-SfMention (($e.Title -replace '\s+', ' ').Trim()))"; Url = $e.Url; Reason = $_.Exception.Message }) }
                }
                $kept = @($withText)
            }
            foreach ($e in $kept) { $e | Add-Member -NotePropertyName Source -NotePropertyValue $source.Name -Force; $entries.Add($e) }
            $bySource[$source.Name] = $kept
        }
        catch {
            $notRead.Add([pscustomobject]@{ Source = $source.Name; Url = $source.Url; Reason = $_.Exception.Message })
        }
    }

    $last = $window.Until.AddDays(-1).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    $first = $window.Since.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    $run = if ($env:GITHUB_REPOSITORY -and $env:GITHUB_RUN_ID) { "https://github.com/$env:GITHUB_REPOSITORY/actions/runs/$env:GITHUB_RUN_ID" } else { '' }

    $head = "$($entries.Count) new release notes from $first to $last. $($notRead.Count) sources could not be read."
    $build = {
        param([bool]$WithText)
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add('Each entry links to its release note. An entry that an earlier evaluated list named is not listed again. The comment below this list says what each entry means for the factory.')
        $lines.Add('')
        # First, so the first post of a long list holds it.
        if ($notRead.Count) {
            $lines.Add('**Not read** - the check could not read these sources. Nobody knows whether they changed:')
            foreach ($n in $notRead) {
                # A reason is an error message: at most 500 characters, on one line.
                $reason = ([string]$n.Reason -replace '\s+', ' ').Trim()
                if ($reason.Length -gt 500) { $reason = $reason.Substring(0, 497) + '...' }
                $lines.Add("- **$($n.Source)** ($($n.Url)) - $(Protect-SfMention $reason)")
            }
            $lines.Add('')
            # GPT review of SF-CHANGELOG-WATCH-1: the window moves on. A day
            # that is not read again before it leaves the window is not checked.
            $lines.Add("Run the workflow again by hand today. A run reads only the $Days days before its own day. A run on a later day does not read $first.")
            $lines.Add('')
        }
        foreach ($name in $bySource.Keys) {
            $lines.Add("## $name")
            $lines.Add('')
            $kept = $bySource[$name]
            if ($null -eq $kept) { $lines.Add('Not read. See **Not read** above.') }
            elseif ($kept.Count -eq 0) { $lines.Add('No new entry.') }
            else {
                foreach ($e in $kept) {
                    $lines.Add((Format-SfReleaseNoteLine $e))
                    if ($WithText -and $e.Text) {
                        $lines.Add('')
                        foreach ($t in ($e.Text -split '\r?\n')) { $lines.Add("  $t") }
                        $lines.Add('')
                    }
                }
            }
            $lines.Add('')
        }
        if ($run) { $lines.Add("_Checked by [this run]($run)._") }
        , $lines.ToArray()
    }

    $full = (@($head, '') + (& $build $true)) -join "`n"
    # GitHub refuses an issue comment over 65,536 characters. A list is never
    # cut: a cut list would lose the keys of its last entries, and the next
    # run would list them again (GPT review of SF-CHANGELOG-WATCH-1). A long
    # list is split into parts, each one post, and each starts with the head
    # line, so the next run reads the keys of every part.
    $parts = [System.Collections.Generic.List[string]]::new()
    $part = [System.Collections.Generic.List[string]]::new()
    $size = 0
    foreach ($line in (& $build $false)) {
        if ($size + $line.Length + 1 -gt 55000 -and $part.Count) { $parts.Add(($part -join "`n")); $part.Clear(); $size = 0 }
        $part.Add($line); $size += $line.Length + 1
    }
    if ($part.Count) { $parts.Add(($part -join "`n")) }
    $issueParts = @(for ($k = 0; $k -lt $parts.Count; $k++) {
            $label = if ($parts.Count -gt 1) { " Part $($k + 1) of $($parts.Count)." } else { '' }
            "$head$label`n`n$($parts[$k])"
        })

    [pscustomobject]@{
        Since   = $window.Since
        Until   = $window.Until
        Entries = $entries.ToArray()
        Found   = $entries.Count
        NotRead = $notRead.ToArray()
        Unread  = $notRead.Count
        Issue      = $issueParts -join "`n`n"
        IssueParts = $issueParts
        Full       = $full
    }
}

function Find-SfOpenIssueByTitle {
    <#
    .SYNOPSIS
        The open issue (never a pull request) whose title is -Title, or
        nothing. With more than one, the oldest: it holds the history.
    .DESCRIPTION
        The issues list, not the search endpoint: search is indexed and can
        be behind, which gives a second issue. The list also gives pull
        requests, which are issues to this API; pull_request tells them
        apart. Invoke-RestMethod gives a page as ONE array, so each page is
        unrolled here (an earlier project measured that a page read as one
        item opened a second issue with the same title).
    .PARAMETER Rest
        Reads one page: param($Uri).
    .PARAMETER MaxPages
        Pages of 100 read at most. A list that fills every one of them is a
        stop, never "not found": "not found" opens a second issue.
    .PARAMETER Author
        When given, only an issue that this login opened. The release notes
        issue is opened by github-actions[bot]; an issue with the same title
        from a person is not the list's issue (security pass of
        SF-CHANGELOG-WATCH-1).
    #>
    param(
        [Parameter(Mandatory)][scriptblock]$Rest,
        [Parameter(Mandatory)][string]$Api,
        [Parameter(Mandatory)][string]$Title,
        [string]$Author = '',
        [int]$MaxPages = 50
    )
    $found = [System.Collections.Generic.List[object]]::new()
    for ($page = 1; $page -le $MaxPages; $page++) {
        $listed = @(& $Rest "$Api/issues?state=open&per_page=100&page=$page" | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
        foreach ($item in $listed) {
            if ($item.pull_request) { continue }
            if ($Author -and [string]$item.user.login -ne $Author) { continue }
            if ([string]$item.title -eq $Title) { $found.Add($item) }
        }
        if ($listed.Count -lt 100) {
            return $found | Sort-Object -Property { [long]$_.number } | Select-Object -First 1
        }
    }
    throw "The open issues and pull requests fill all $MaxPages pages of 100 that were read, so the issue '$Title' was not looked for after them. No issue was opened or commented on."
}
