# SF-CHANGELOG-WATCH-1. The pure parts of the weekly release notes check
# (.github/workflows/changelog-watch.md): the three sources, a reader for
# each, the seven-day window, the report, and the lookup of the one open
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
        if (-not $date.Success -or -not $link.Success) { continue }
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
    $entries = [System.Collections.Generic.List[object]]::new()
    $flush = {
        if ($null -ne $current -and $null -ne $date) {
            $text = ($current -join ' ').Trim()
            $entries.Add([pscustomobject]@{ Date = $date; Title = Get-SfFirstSentence $text; Url = $PageUrl; Kind = ''; Labels = @(); Text = $text })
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
        window. Two runs a week apart cover each day once, and a run again
        on the same day gives the same window.
    #>
    param(
        [Parameter(Mandatory)][datetimeoffset]$Now,
        [int]$Days = 7
    )
    $until = $Now.UtcDateTime.Date
    [pscustomobject]@{ Since = $until.AddDays(-$Days); Until = $until }
}

function Format-SfReleaseNoteLine($Entry) {
    $title = $Entry.Title.Replace('[', '(').Replace(']', ')')
    $line = '- {0} [{1}]({2})' -f $Entry.Date.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture), $title, $Entry.Url
    $tail = @(@($Entry.Kind) + (@($Entry.Labels) -join ', ') | Where-Object { $_ })
    if ($tail.Count) { $line += ' - ' + ($tail -join '; ') }
    $line
}

function Get-SfReleaseNotesReport {
    <#
    .SYNOPSIS
        Reads each source with -Read, keeps the entries of the window, and
        writes two copies of the list: Issue (titles and links, for the
        issue) and Full (with the text of each entry, for the agent).
    .PARAMETER Read
        param($Source): gives the text of the source's Url, or throws.
    #>
    param(
        [Parameter(Mandatory)][scriptblock]$Read,
        [Parameter(Mandatory)][datetimeoffset]$Now,
        [int]$Days = 7,
        [object[]]$Sources = @(Get-SfReleaseNoteSource)
    )
    $window = Get-SfReleaseNotesWindow -Now $Now -Days $Days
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
            $kept = @($all | Where-Object { $_.Date -ge $window.Since -and $_.Date -lt $window.Until } | Sort-Object -Property Date -Descending -Stable)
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

    $build = {
        param([bool]$WithText)
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("$($entries.Count) new release notes from $first to $last. $($notRead.Count) sources could not be read.")
        $lines.Add('')
        $lines.Add('Each entry links to its release note. The comment below this list says what each entry means for the factory.')
        $lines.Add('')
        foreach ($name in $bySource.Keys) {
            $lines.Add("## $name")
            $lines.Add('')
            $kept = $bySource[$name]
            if ($null -eq $kept) { $lines.Add('Not read. See **Not read** below.') }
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
        if ($notRead.Count) {
            $lines.Add('**Not read** - the check could not read these sources. Nobody knows whether they changed:')
            foreach ($n in $notRead) { $lines.Add("- **$($n.Source)** ($($n.Url)) - $($n.Reason)") }
            $lines.Add('')
        }
        if ($run) { $lines.Add("_Checked by [this run]($run)._") }
        $lines -join "`n"
    }

    $full = & $build $true
    $issue = & $build $false
    # GitHub refuses an issue comment over 65,536 characters, and a refused
    # comment is a lost list. The full copy keeps every entry.
    if ($issue.Length -gt 60000) {
        $cut = $issue.LastIndexOf("`n", 59000)
        $where = if ($run) { "the summary of [this run]($run)" } else { 'the summary of the run' }
        $issue = $issue.Substring(0, $cut) + "`n`n**The list was cut here.** The whole list is in $where."
    }

    [pscustomobject]@{
        Since   = $window.Since
        Until   = $window.Until
        Entries = $entries.ToArray()
        Found   = $entries.Count
        NotRead = $notRead.ToArray()
        Unread  = $notRead.Count
        Issue   = $issue
        Full    = $full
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
    #>
    param(
        [Parameter(Mandatory)][scriptblock]$Rest,
        [Parameter(Mandatory)][string]$Api,
        [Parameter(Mandatory)][string]$Title,
        [int]$MaxPages = 50
    )
    $found = [System.Collections.Generic.List[object]]::new()
    for ($page = 1; $page -le $MaxPages; $page++) {
        $listed = @(& $Rest "$Api/issues?state=open&per_page=100&page=$page" | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
        foreach ($item in $listed) {
            if ($item.pull_request) { continue }
            if ([string]$item.title -eq $Title) { $found.Add($item) }
        }
        if ($listed.Count -lt 100) {
            return $found | Sort-Object -Property { [long]$_.number } | Select-Object -First 1
        }
    }
    throw "The open issues and pull requests fill all $MaxPages pages of 100 that were read, so the issue '$Title' was not looked for after them. No issue was opened or commented on."
}
