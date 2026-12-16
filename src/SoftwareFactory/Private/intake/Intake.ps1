# Intake: one job ticket for each OPEN item file of the target (design
# section 4, Intake; "How a job moves", step 2; SF-INTAKE-1). Pure: these
# functions decide; Invoke-SfCoordinatorIntake reads and writes through the
# boundary (CLAUDE.md hard rule 2).
#
# The job ticket's text names the item file by its path, in the form that
# Get-SfJobTicketItemPath reads (SF-JOB-TICKET-ITEM-PATH-1): the merge proof
# reads the item's version from that file, and routing reads its Paths and
# Needs lines.
#
# One job ticket for each item (CLAUDE.md hard rule 3). Intake makes no issue
# for an item file that an issue already names, when that issue is a job
# ticket (a factory: label) or the coordinator wrote it. An issue the
# coordinator wrote counts with no label too: GitHub can drop the labels of a
# new issue, and a run can stop between the issue write and the label write.
#
# Who wrote an issue: its user.login and its performed_via_github_app, the
# fields that Test-SfTrustedCommentAuthor reads. Those fields were measured
# on comments only (2026-11-29). On an issue object they are not verified
# (SF-INTAKE-SANDBOX-1). So an issue with no factory: label whose author
# cannot be read is Not known, never "not ours": "not ours" would let intake
# make a second job ticket (review of SF-INTAKE-1, finding 3).
#
# Two item files with one item ID get no job ticket, also when no issue
# names either (design section 4; review of SF-INTAKE-1, finding 2).

function Get-SfIntakeLimits {
    <#
        The fixed limits of intake in one coordinator run.
        - MaxItemReads: the item files one run reads, and so the job tickets
          it can make. The start moves with the hour (Get-SfSweepOrder), so
          every item file is reached within a bounded count of runs. GitHub's
          page for "Create an issue" says that creating content too quickly
          "may result in secondary rate limiting" (read 2026-12-16).
        - FolderLimit: GitHub's page for "Get repository content" says "This
          API has an upper limit of 1,000 files for a directory" (read
          2026-12-16). A list that long can be cut short, so it is Not known.
        - TitleLength: the most characters of a job ticket title. GitHub's
          own limit is not verified.
        - MaxSuspectReads: the more item files one run reads to check that
          no other file has the item ID of a file it would make a job ticket
          for (Get-SfIntakeSuspectPaths). A file past this limit is Not known.
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ MaxItemReads = 10; FolderLimit = 1000; TitleLength = 200; MaxSuspectReads = 10 }
}

function Get-SfIntakeFileId {
    <# The item ID of one item file read (@{ found; text }), or $null when its first lines are not readable. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$File)
    if ($File -isnot [System.Collections.IDictionary] -or $File['found'] -ne $true -or $File['text'] -isnot [string]) { return $null }
    $head = ConvertFrom-SfItemFileHead -Text $File['text']
    if ($head.Result -eq 'not-known') { return $null }
    $head.Id
}

function ConvertFrom-SfItemFileHead {
    <#
        The first lines of an item file (the backlog README that the
        bootstrap writes): line 1 is "# <ITEM-ID>: <sentence>", and the next
        line with text is the state, one of **OPEN.**, **DONE <date>.**,
        **PARKED.** or **DECIDED.**. Returns Result (open, closed or
        not-known), Id, Sentence and Reason (for not-known). Anything else is
        not-known: intake never guesses at a state.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    $notKnown = { param($why) [pscustomobject]@{ Result = 'not-known'; Id = $null; Sentence = $null; Reason = $why } }
    if (-not $Text) { return (& $notKnown 'it is empty') }
    $lines = @(($Text.TrimStart([char]0xFEFF) -replace "`r`n", "`n").Split("`n"))
    $title = [regex]::Match($lines[0], '^# ([A-Z][A-Z0-9-]*-[0-9]+): (\S.*)$')
    if (-not $title.Success) { return (& $notKnown 'its first line is not "# <ITEM-ID>: <sentence>"') }
    $first = ''
    for ($at = 1; $at -lt $lines.Count; $at++) {
        if ($lines[$at].Trim()) { $first = $lines[$at]; break }
    }
    $result = if ($first -cmatch '^\*\*OPEN\.\*\*(\s|$)') { 'open' }
    elseif ($first -cmatch '^\*\*(DONE [0-9]{4}-[0-9]{2}-[0-9]{2}|PARKED|DECIDED)\.\*\*(\s|$)') { 'closed' }
    else { $null }
    if (-not $result) { return (& $notKnown 'the line after its first line is not one of the four states') }
    [pscustomobject]@{ Result = $result; Id = $title.Groups[1].Value; Sentence = $title.Groups[2].Value.Trim(); Reason = $null }
}

function Test-SfItemFileName {
    <#
        True when an item file's name is the item ID in lower case, then a
        dash and a slug, or nothing, then .md (the backlog README). A file
        whose name names another ID gets no job ticket.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Id)
    $lower = $Id.ToLowerInvariant()
    ($Name -ceq "$lower.md") -or ($Name.StartsWith("$lower-", [System.StringComparison]::Ordinal) -and $Name.EndsWith('.md', [System.StringComparison]::Ordinal))
}

function New-SfJobTicketText {
    <#
        The title, text and labels of a new job ticket (design section 4,
        A job ticket). The title is "<ITEM-ID>: <sentence>", the form that
        Get-SfJobItemId reads. The text names the item file by its path and
        says that file is the spec. The one label is factory:to-sort: no
        priority label, because no priority is a default (section 4b). The
        text is read back with Get-SfJobTicketItemPath, and a path that does
        not read back throws: the guard would read no version from it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Z][A-Z0-9-]*-[0-9]+$')][string]$Id,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Sentence,
        [Parameter(Mandatory)][string]$Path
    )
    $limit = (Get-SfIntakeLimits).TitleLength
    # One line of plain text: a control character in the item's first line
    # becomes a space.
    $words = ($Sentence -replace '\p{Cc}', ' ').Trim()
    $title = "${Id}: $words"
    if ($title.Length -gt $limit) { $title = $title.Substring(0, $limit).TrimEnd() }
    $body = (@(
            "The item file ``$Path`` is the spec of this job.",
            '',
            'The coordinator made this job ticket from the item file at intake.',
            'The guard reads the version of the item from that file, so keep its path in this text.'
        ) -join "`n")
    if ((Get-SfJobTicketItemPath -Issue @{ body = $body }) -cne $Path) {
        throw "The job ticket text does not name the item file $Path in a form that the factory reads."
    }
    [ordered]@{ title = $title; body = $body; labels = @('factory:to-sort') }
}

function Get-SfIntakeIssueKind {
    <#
        What one issue is for intake:
          ticket     it is not a pull request, and it has a factory: label
                     (Test-SfAppJobIssue) or a coordinator source of the
                     settings file wrote it;
          other      a pull request, or an issue that another account wrote
                     and that has no factory: label;
          not-known  no factory: label, and no user.login or no
                     performed_via_github_app key: who wrote it is not known
                     (the fields are not verified on an issue object;
                     SF-INTAKE-SANDBOX-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Issue, [Parameter()][AllowNull()][object[]]$Sources)
    if ($Issue -isnot [System.Collections.IDictionary]) { return 'other' }
    if ($Issue.Contains('pull_request') -and $null -ne $Issue['pull_request']) { return 'other' }
    if (Test-SfAppJobIssue -Issue $Issue) { return 'ticket' }
    $user = $Issue['user']
    if ($user -isnot [System.Collections.IDictionary] -or $user['login'] -isnot [string] -or -not $user['login'] -or -not $Issue.Contains('performed_via_github_app')) { return 'not-known' }
    if (Test-SfTrustedCommentAuthor -Comment $Issue -Sources $Sources -Kind coordinator) { return 'ticket' }
    'other'
}

function Get-SfIntakePathTicket {
    <#
        What the issues say about one item path. Returns Result, Issue (for
        one) and Reason (for not-known):
          one        exactly one job ticket names only this item file
                     (Get-SfJobTicketItemPath), and nothing else is in doubt;
          several    two or more job tickets name only this item file;
          not-known  no job ticket names only this item file, and a job
                     ticket names it beside other item files, or an issue
                     whose author is not known names it;
          none       no job ticket and no issue in doubt names it.
        A job ticket that names the path beside other paths is not its job
        ticket: the guard reads no item from it (review of SF-INTAKE-1,
        finding 4).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter()][AllowNull()][object[]]$Issues, [Parameter()][AllowNull()][object[]]$Sources)
    $own = [System.Collections.Generic.List[object]]::new()
    $doubt = [System.Collections.Generic.List[string]]::new()
    foreach ($issue in @($Issues)) {
        $kind = Get-SfIntakeIssueKind -Issue $issue -Sources $Sources
        if ($kind -eq 'other') { continue }
        $paths = @(Get-SfItemPathsInText -Text ([string]$issue['body']))
        if ($paths -cnotcontains $Path) { continue }
        if ($kind -eq 'not-known') { $doubt.Add("Not known: issue #$($issue['number']) names the item file $Path, and the coordinator could not read who wrote it."); continue }
        if ($paths.Count -ne 1) { $doubt.Add("Not known: job ticket #$($issue['number']) names the item file $Path beside other item files."); continue }
        $own.Add($issue)
    }
    if ($own.Count -eq 1 -and $doubt.Count -eq 0) { return [pscustomobject]@{ Result = 'one'; Issue = $own[0]; Reason = $null } }
    if ($own.Count -ge 1) { return [pscustomobject]@{ Result = 'several'; Issue = $null; Reason = $null } }
    if ($doubt.Count) { return [pscustomobject]@{ Result = 'not-known'; Issue = $null; Reason = $doubt[0] } }
    [pscustomobject]@{ Result = 'none'; Issue = $null; Reason = $null }
}

function Get-SfIntakeCandidates {
    <#
        What intake does for each entry of the folder docs/backlog, before
        it reads any item file. -Entries: the folder as GitHub gives it.
        -Issues: every issue of the target, open and closed, every page.
        Returns one object for each .md file except README.md, with Path,
        Name, Action and Issue:
          read        no job ticket names the file: read it;
          repair      one open issue that the coordinator wrote names only
                      this file and has no factory: label: add
                      factory:to-sort (a run stopped before the label write,
                      or GitHub dropped the label);
          has-ticket  a job ticket names only this file;
          not-known   the name has a character that the path reader does
                      not read, or the issues that name the file leave it
                      in doubt (Get-SfIntakePathTicket) (Reason).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object[]]$Entries, [Parameter()][AllowNull()][object[]]$Issues, [Parameter()][AllowNull()][object[]]$Sources)
    foreach ($e in @($Entries)) {
        if ($e -isnot [System.Collections.IDictionary] -or $e['type'] -cne 'file' -or $e['name'] -isnot [string]) { continue }
        $name = $e['name']
        if (-not $name.EndsWith('.md', [System.StringComparison]::Ordinal) -or $name -ceq 'README.md') { continue }
        $path = "docs/backlog/$name"
        if ($name -cnotmatch '^[A-Za-z0-9._-]+\.md$') {
            [pscustomobject]@{ Path = $path; Name = $name; Action = 'not-known'; Issue = $null; Reason = "Not known: the item file $path has a character in its name that the factory does not read in a path." }
            continue
        }
        $named = Get-SfIntakePathTicket -Path $path -Issues $Issues -Sources $Sources
        if ($named.Result -eq 'none') {
            [pscustomobject]@{ Path = $path; Name = $name; Action = 'read'; Issue = $null; Reason = $null }
            continue
        }
        if ($named.Result -eq 'not-known') {
            [pscustomobject]@{ Path = $path; Name = $name; Action = 'not-known'; Issue = $null; Reason = $named.Reason }
            continue
        }
        $one = $named.Issue
        $repair = $named.Result -eq 'one' -and $one['state'] -ceq 'open' -and -not (Test-SfAppJobIssue -Issue $one) -and
            (Test-SfTrustedCommentAuthor -Comment $one -Sources $Sources -Kind coordinator) -and
            $null -ne (Get-SfJobItemId -Title ([string]$one['title']))
        [pscustomobject]@{ Path = $path; Name = $name; Action = $(if ($repair) { 'repair' } else { 'has-ticket' }); Issue = $(if ($repair) { [long]$one['number'] } else { $null }); Reason = $null }
    }
}

function Get-SfIntakeSuspectPaths {
    <#
        The item files that can have the item ID of an OPEN item file read
        in this run, and that this run did not read: every other candidate
        whose name starts with that ID (Test-SfItemFileName), whatever its
        action. A name can fit two IDs (app-1-2-x.md fits APP-1 and
        APP-1-2), so only the file's own first line says its ID. At most
        -Limit paths, in candidate order (MaxSuspectReads); Get-SfIntakeWork
        says Not known for a file past the limit.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter()][AllowNull()][object[]]$Candidates,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Read,
        [Parameter()][int]$Limit = (Get-SfIntakeLimits).MaxSuspectReads
    )
    $ids = @(foreach ($path in @($Read.Keys)) {
            $file = $Read[$path]
            if ($file -isnot [System.Collections.IDictionary] -or $file['text'] -isnot [string]) { continue }
            $head = ConvertFrom-SfItemFileHead -Text $file['text']
            if ($head.Result -eq 'open') { [pscustomobject]@{ Path = $path; Id = $head.Id } }
        })
    $out = [System.Collections.Generic.List[string]]::new()
    foreach ($c in @($Candidates)) {
        if ($out.Count -ge $Limit) { break }
        if ($Read.Contains($c.Path) -or $out.Contains($c.Path)) { continue }
        if (@($ids | Where-Object { $_.Path -cne $c.Path -and (Test-SfItemFileName -Name $c.Name -Id $_.Id) }).Count) { $out.Add($c.Path) }
    }
    # Written out one by one: the caller collects them with @().
    $out.ToArray()
}

function Get-SfIntakeItemDecision {
    <#
        What intake does for one item file it read. -File: @{ found; text }
        as Get-SfMergeProofFile gives it. Returns Action, Reason, Id (the
        item ID, when the head is read) and Ticket for make:
          make        the item is OPEN, and no job ticket names its path or
                      its ID;
          skip        the item is DONE, PARKED or DECIDED, or a job ticket
                      names only its path;
          not-known   the file is gone, its head is not known, its name does
                      not start with its ID, a job ticket names its path
                      beside other paths, an issue whose author is not known
                      names its path or has its ID, or a job ticket has its
                      ID with another path (a renamed file, or two files with
                      one ID).
        Two item files of this run with one ID: Get-SfIntakeWork.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter()][AllowNull()][object]$File,
        [Parameter()][AllowNull()][object[]]$Issues,
        [Parameter()][AllowNull()][object[]]$Sources
    )
    $id = $null
    $answer = { param($action, $why, $ticket) [pscustomobject]@{ Action = $action; Reason = $why; Id = $id; Ticket = $ticket } }
    if ($File -isnot [System.Collections.IDictionary] -or $File['found'] -ne $true -or $File['text'] -isnot [string]) {
        return (& $answer 'not-known' "Not known: the coordinator could not read the item file $Path." $null)
    }
    $head = ConvertFrom-SfItemFileHead -Text $File['text']
    if ($head.Result -eq 'not-known') { return (& $answer 'not-known' "Not known: the item file $Path has no state that the factory reads: $($head.Reason)." $null) }
    $id = $head.Id
    if ($head.Result -eq 'closed') { return (& $answer 'skip' $null $null) }
    if (-not (Test-SfItemFileName -Name $Name -Id $id)) {
        return (& $answer 'not-known' "Not known: the item file $Path has the item ID $id, and its name does not start with that ID." $null)
    }
    $named = Get-SfIntakePathTicket -Path $Path -Issues $Issues -Sources $Sources
    if ($named.Result -eq 'not-known') { return (& $answer 'not-known' $named.Reason $null) }
    if ($named.Result -ne 'none') { return (& $answer 'skip' $null $null) }
    foreach ($issue in @($Issues)) {
        $kind = Get-SfIntakeIssueKind -Issue $issue -Sources $Sources
        if ($kind -eq 'other' -or (Get-SfJobItemId -Title ([string]$issue['title'])) -cne $id) { continue }
        if ($kind -eq 'not-known') {
            return (& $answer 'not-known' "Not known: issue #$($issue['number']) has the item ID $id, and the coordinator could not read who wrote it." $null)
        }
        return (& $answer 'not-known' "Not known: job ticket #$($issue['number']) has the item ID $id, and it does not name the item file $Path." $null)
    }
    & $answer 'make' $null (New-SfJobTicketText -Id $id -Sentence $head.Sentence -Path $Path)
}
