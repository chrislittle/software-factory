# The pause, the release stop, the item's version and the layer-2 scan need
# in the merge proof (SF-MERGE-PROOF-2; design section 4, The control issue;
# section 5, How the coordinator builds the merge proof; section 8). Pure:
# the boundary (Read-SfMergeProofAnswer) reads, these functions decide what
# the answers say. No external call (CLAUDE.md hard rule 2).
#
# Unknown is its own answer (hard rule 13): a read that failed, an answer
# that is not in GitHub's shape, or a signal that an owner did not set, is
# $null. It is never false.

function ConvertFrom-SfMergeProofSettingsFile {
    <#
        The settings file on main as the merge proof uses it: Document (the
        parsed JSON object, or $null) and Read (what Read-SfTargetSettings
        gave back, or $null when it refused the file). One parse for the
        writer and for the boundary, which needs the control issue number.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$File)
    $out = [pscustomobject]@{ Document = $null; Read = $null }
    if ($File -isnot [System.Collections.IDictionary] -or $File['found'] -ne $true -or $File['text'] -isnot [string]) { return $out }
    $text = $File['text']
    # One field name two times: ConvertFrom-Json keeps the last value with no
    # error, so nobody could read the settings whole.
    if (Test-SfJsonDuplicateName -Json $text) { return $out }
    try {
        $doc = ConvertFrom-Json -InputObject $text -AsHashtable -NoEnumerate -Depth 64 -ErrorAction Stop
        if ($doc -is [System.Collections.IDictionary]) { $out.Document = $doc }
    }
    catch { return $out }
    if ($null -eq $out.Document) { return $out }
    # Settings the factory's one reader refuses give nothing: no trusted
    # source, no owner, no control issue, no version in work.
    try { $out.Read = Read-SfTargetSettings -Json $text }
    catch { $out.Read = $null }
    $out
}

function Get-SfJobTicketItemPath {
    <#
        The item file a job ticket names (design section 4): the one path of
        the form docs/backlog/<name>.md in the issue text. The same path two
        times is one path. No path, two paths, a path in a folder under
        docs/backlog, or no text: $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Issue)
    if ($Issue -isnot [System.Collections.IDictionary] -or $Issue['body'] -isnot [string]) { return $null }
    $paths = @(Get-SfItemPathsInText -Text $Issue['body'])
    if ($paths.Count -ne 1) { return $null }
    $paths[0]
}

function Get-SfItemPathsInText {
    <#
        Every item file path of the form docs/backlog/<name>.md in one text,
        each one time. The one rule for the reader of a job ticket
        (Get-SfJobTicketItemPath) and for intake, which looks for an issue
        that names an item file before it makes a job ticket (SF-INTAKE-1).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    if (-not $Text) { return }
    # A path stands alone: no path character before docs/ or after .md, so
    # other/docs/backlog/a.md, docs/backlog/old/a.md and docs/backlog/a.md.bak
    # name no item file. A full stop that ends the sentence after .md is
    # not part of the path.
    $found = [regex]::Matches($Text, '(?<![A-Za-z0-9._/-])docs/backlog/[A-Za-z0-9._-]+\.md(?![A-Za-z0-9_/-])(?!\.[A-Za-z0-9_])')
    @($found | ForEach-Object Value | Sort-Object -Unique -CaseSensitive)
}

function Get-SfItemVersionLine {
    <#
        The version line of an item file (design section 8):
        > **Version** | x.y.z |
        Gives @{ hasVersion = $false } when no line is there, or
        @{ hasVersion = $true; itemVersion }. A line inside a fenced code
        block is an example, never read. Two lines, or a value that is not
        x.y.z in digits: $null.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $inFence = $false
    $values = [System.Collections.Generic.List[string]]::new()
    foreach ($line in ($Text -split '\r?\n')) {
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        $m = [regex]::Match($line, '^> \*\*Version\*\* \|(?<value>[^|]*)\|\s*$')
        if ($m.Success) { $values.Add($m.Groups['value'].Value.Trim()) }
    }
    if ($values.Count -eq 0) { return [ordered]@{ hasVersion = $false } }
    if ($values.Count -gt 1) { return $null }
    if ($values[0] -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { return $null }
    [ordered]@{ hasVersion = $true; itemVersion = $values[0] }
}

function Get-SfMergeProofVersion {
    <#
        The proof's version: the item's version line from the item file the
        job ticket names, read from main, and the version in work from main's
        settings (design section 8). @{ hasVersion = $false } for an item with
        no version line; else hasVersion, itemVersion and versionInWork (null
        when no version is in work). $null when the settings are not read,
        the job ticket names no one item file, the item file read is for
        another path, or main does not hold the file.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Settings,
        [Parameter()][AllowNull()][object]$JobIssue,
        [Parameter()][AllowNull()][object]$ItemFile,
        [Parameter()][AllowNull()][object]$PullFiles
    )
    if ($null -eq $Settings) { return $null }
    $path = Get-SfJobTicketItemPath -Issue $JobIssue
    if (-not $path) { return $null }
    if ($ItemFile -isnot [System.Collections.IDictionary] -or $ItemFile['path'] -cne $path) { return $null }
    if ($ItemFile['found'] -ne $true -or $ItemFile['text'] -isnot [string]) { return $null }
    # The item file is bound to the pull request (SF-JOB-TICKET-ITEM-PATH-1):
    # the pull request closes the item, so it adds or changes that file. An
    # issue text edited to name another item file gives no version.
    if (-not (Test-SfPullChangesItem -PullFiles $PullFiles -Path $path)) { return $null }
    $line = Get-SfItemVersionLine -Text $ItemFile['text']
    if ($null -eq $line -or -not $line['hasVersion']) { return $line }
    [ordered]@{ hasVersion = $true; itemVersion = $line['itemVersion']; versionInWork = $Settings.versionInWork }
}

function Test-SfPullChangesItem {
    <#
        True when the pull request's changed files (GitHub's list, read whole)
        hold the item file as added or modified. A rename, a removal, a list
        that is not readable, or no such file: false.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$PullFiles, [Parameter(Mandatory)][string]$Path)
    if ($PullFiles -isnot [System.Collections.IList]) { return $false }
    [bool]@($PullFiles | Where-Object {
            $_ -is [System.Collections.IDictionary] -and $_['filename'] -ceq $Path -and $_['status'] -cin 'added', 'modified'
        }).Count
}

function ConvertTo-SfControlEventTime {
    <# The time of an issue event as a UTC DateTime, or $null when it has none. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Value)
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    if ($Value -is [string]) {
        $parsed = [datetime]::MinValue
        if ([datetime]::TryParse($Value, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$parsed)) { return $parsed.ToUniversalTime() }
    }
    $null
}

function Get-SfLabelEventList {
    <#
        The one parser of the label events of an issue: the pause and the
        release stop (Get-SfControlLabelState), the owner's answer to a stop
        (Get-SfOwnerLabelRemovedTime), and the owner wait, the round and the
        work type of a job ticket (JobLabelRules.ps1; design section 4;
        SF-OWNER-LABEL-RULE-1).

        -Events: every issue event of the issue, all pages. -Name: one label,
        or -Prefix: each label that starts with it. A label name compares
        with no case. Gives the labeled and unlabeled events of those labels
        in the order of their time, then of their id (measured: the events of
        one second came in the order of their ids), each with Kind, Label,
        Time, Id and By:
        - owner: the login is one of -Owners, with its case, and the event was
          not made through a GitHub App (performed_via_github_app is null). A
          Claude Code cloud scheduled task writes with the owner's login
          through an App (SF-OWNER-LABEL-APP-1; measured on comments, not on
          label events: SF-OWNER-LABEL-SANDBOX-1). Measured 2026-11-29 in
          factory-sandbox (issues 8 and 17): every issue event carries the
          field, null for the owner's own label writes;
        - coordinator: the login and the GitHub App are those of one source
          in -CoordinatorSources (Test-SfTrustedCommentAuthor). A source
          login that ends in [bot] also matches with a null App: such a login
          belongs to a GitHub App, and the App field of a label event that
          GITHUB_TOKEN made is not measured (SF-OWNER-LABEL-SANDBOX-1);
        - unknown: the event has no performed_via_github_app;
        - other: every other author, and an event with no actor (a deleted
          account).

        $null when the events or the owners are not read, or when an event
        that can be of these labels is not in GitHub's shape (no label name,
        no id, no time).
    #>
    [CmdletBinding(DefaultParameterSetName = 'Name')]
    param(
        [Parameter()][AllowNull()][object]$Events,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter(Mandatory, ParameterSetName = 'Name')][string]$Name,
        [Parameter(Mandatory, ParameterSetName = 'Prefix')][string]$Prefix,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources = @()
    )
    if ($Events -isnot [System.Collections.IList] -or $null -eq $Owners) { return $null }
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($issueEvent in $Events) {
        if ($issueEvent -isnot [System.Collections.IDictionary] -or $issueEvent['event'] -isnot [string]) { return $null }
        $kind = $issueEvent['event']
        if ($kind -cne 'labeled' -and $kind -cne 'unlabeled') { continue }
        $label = if ($issueEvent['label'] -is [System.Collections.IDictionary]) { $issueEvent['label']['name'] } else { $null }
        # An event with no label name could be of this label: Not known.
        if ($label -isnot [string]) { return $null }
        if ($Prefix) { if (-not $label.StartsWith($Prefix, [System.StringComparison]::OrdinalIgnoreCase)) { continue } }
        elseif ($label -ine $Name) { continue }
        $id = $issueEvent['id']
        $time = ConvertTo-SfControlEventTime $issueEvent['created_at']
        if (($id -isnot [int] -and $id -isnot [long]) -or $null -eq $time) { return $null }
        $login = if ($issueEvent['actor'] -is [System.Collections.IDictionary] -and $issueEvent['actor']['login'] -is [string]) { $issueEvent['actor']['login'] } else { $null }
        $by = 'other'
        if (-not $issueEvent.Contains('performed_via_github_app')) { $by = 'unknown' }
        elseif ($null -ne $login) {
            $noApp = ($null -eq $issueEvent['performed_via_github_app'])
            $sources = @($CoordinatorSources | Where-Object { $_ -is [System.Collections.IDictionary] })
            if ($noApp -and $Owners -ccontains $login) { $by = 'owner' }
            elseif (Test-SfTrustedCommentAuthor -Comment @{ user = @{ login = $login }; performed_via_github_app = $issueEvent['performed_via_github_app'] } -Sources $sources -Kind 'coordinator') { $by = 'coordinator' }
            elseif ($noApp -and $login.EndsWith('[bot]', [System.StringComparison]::Ordinal) -and @($sources | Where-Object { $_['kind'] -ceq 'coordinator' -and $_['login'] -ceq $login }).Count) { $by = 'coordinator' }
        }
        $found.Add([pscustomobject]@{ Kind = $kind; Label = $label; Time = $time; Id = [long]$id; By = $by })
    }
    , @($found | Sort-Object Time, Id)
}

function Get-SfControlLabelState {
    <#
        Whether one label of the control issue is set by an owner (design
        section 4, The control issue): $true, $false or $null.

        -Labels: the issue's labels now. -Events: every issue event of the
        issue, all pages. -Owners: the owners from main's settings. A label
        name compares with no case: a label an owner wrote in capitals still
        stops merges. A login compares with its case, as the trusted sources
        do. An event made through a GitHub App (performed_via_github_app not
        null) is never an owner's, whatever its login.

        The events of this label (labeled and unlabeled) are put in the order
        of their time, then of their id (measured: the events of one second
        came in the order of their ids). Walking them, the label is "set by
        an owner" from an owner's labeled event until the next unlabeled
        event. A labeled event by another account does not end it.

        - On the issue: $true when the newest labeled event is an owner's and
          the events say the label is on; otherwise $null.
        - Not on the issue: $false, unless the events say an owner set it and
          no owner removed it: another account removed it ($null), or no
          unlabeled event follows the owner's ($null). Also $null: another
          account removed it, and no event shows that it was on
          (SF-CONTROL-LABEL-REMOVAL-1). A removal proves that the label was
          on, so an event is missing, and an owner can have set it. A removal
          by another account stays Not known until an owner's own event.
        - Any list not readable, or an event of this label not in GitHub's
          shape (no id, no time, no performed_via_github_app): $null, also
          when an owner's own event comes after it
          (SF-CONTROL-LABEL-AUTHOR-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Labels,
        [Parameter()][AllowNull()][object]$Events,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter(Mandatory)][string]$Name
    )
    if ($Labels -isnot [System.Collections.IList] -or $Events -isnot [System.Collections.IList] -or $null -eq $Owners) { return $null }
    $on = $false
    foreach ($label in $Labels) {
        if ($label -isnot [System.Collections.IDictionary] -or $label['name'] -isnot [string]) { return $null }
        if ($label['name'] -ieq $Name) { $on = $true }
    }

    $mine = Get-SfLabelEventList -Events $Events -Owners $Owners -Name $Name
    # An event of this label with no performed_via_github_app is not in the
    # measured shape: Not known, whoever made it.
    if ($null -eq $mine -or @($mine | Where-Object { $_.By -ceq 'unknown' }).Count) { return $null }

    $eventsOn = $false
    $ownerSet = $false
    $removedByOther = $false
    $newestLabeledByOwner = $false
    foreach ($one in $mine) {
        $byOwner = ($one.By -ceq 'owner')
        # removedByOther is sticky (SF-MERGE-PROOF-2 review): only an owner's
        # event clears it. Otherwise another account could remove the owner's
        # label, set it again and remove it again, and it would read as off.
        if ($byOwner) { $removedByOther = $false }
        elseif ($one.Kind -ceq 'unlabeled' -and ($ownerSet -or -not $eventsOn)) { $removedByOther = $true }
        if ($one.Kind -ceq 'labeled') {
            $eventsOn = $true
            $newestLabeledByOwner = $byOwner
            if ($byOwner) { $ownerSet = $true }
        }
        else {
            $eventsOn = $false
            $ownerSet = $false
        }
    }

    if ($on) {
        if ($eventsOn -and $newestLabeledByOwner) { return $true }
        return $null
    }
    # Not on the issue now.
    if ($eventsOn) {
        # The events say it is on, and it is not: it went with no unlabeled
        # event. If an owner had set it, nobody can say who took it away.
        if ($ownerSet -or $removedByOther) { return $null }
        return $false
    }
    # Another account removed an owner's label, or a label that no event shows
    # as on: nobody can say that the owner's label is not gone.
    if ($removedByOther) { return $null }
    $false
}

function Get-SfMergeProofLayer2Need {
    <#
        Whether the job needs the owner's layer-2 scan: a rule, not a decider
        answer (SF-MERGE-PROOF-2). True when a changed path, or the old path
        of a renamed file, is on a layer-2 scan path of main's settings
        (Test-SfRiskyPath -Layer2Scan). $null when the settings are not read,
        or the list of changed files is not readable or is empty.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Settings, [Parameter()][AllowNull()][object]$ChangedFiles)
    if ($null -eq $Settings -or $ChangedFiles -isnot [System.Collections.IList] -or $ChangedFiles.Count -eq 0) { return $null }
    $paths = [System.Collections.Generic.List[string]]::new()
    foreach ($file in $ChangedFiles) {
        $paths.Add($file['path'])
        if ($file.Contains('previousPath')) { $paths.Add($file['previousPath']) }
    }
    Test-SfRiskyPath -Settings $Settings -Path $paths.ToArray() -Layer2Scan
}
