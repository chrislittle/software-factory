# How the coordinator routes a job at Ready that has no work type label
# (design section 7, How the coordinator routes a job; section 4, the item
# file's Paths and Needs lines; SF-ROUTE-1).
#
# Pure: no call leaves the process (CLAUDE.md hard rule 2). The job reader
# (Read-SfCoordinatorJob) reads the job ticket and its item file from the
# default branch through the boundary, and ConvertTo-SfCoordinatorJob calls
# Get-SfJobRouting. The step table reads the answer (Get-SfNextStep, Ready).
#
# UNKNOWN IS ITS OWN ANSWER (hard rule 13). Routing chooses a builder from
# facts. A fact the coordinator cannot read is Not known, and the job waits
# for the owner: a missing line never reads as "no risky path" or "no needs".
# The facts (design section 4, The job facts; SF-JOB-FACTS-1):
# - the scope: the one scope:one-job or scope:feature label. A feature goes
#   to no builder, and no other fact is read;
# - the complexity: the one complexity:simple or complexity:complex label;
# - the risk: a risk: label on the job ticket (risk:risky, which the
#   coordinator writes when the rules or the decider say risky, or a
#   risk:<path> label; a label only makes the routing stricter), or a path of
#   the item's Paths line on a risky path of main's settings or of the floor
#   of risky paths (Test-SfRiskyPath, the guard's classifier;
#   SF-RISKY-FLOOR-1). So the rules come first, and no label lowers them;
# - a tool only the PC has, and a local suite run: the item's Needs line.
# A scope or complexity label is found with its name in any case, so a label
# in capitals is never missed: two of one kind are Not known, and a value
# must be one of the fixed words with its case.

function Get-SfItemRouteLine {
    <#
        One routing line of an item file (design section 4):
        > **Paths** | <path>, <path> |
        > **Needs** | none |
        Gives @{ found = $false } when no line is there, or @{ found = $true;
        value } with the value trimmed. A line inside a fenced code block is
        an example, never read (the rule of Get-SfItemVersionLine). Two lines
        of one kind: $null.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][ValidateSet('Paths', 'Needs')][string]$Name)
    $inFence = $false
    $values = [System.Collections.Generic.List[string]]::new()
    $pattern = '^> \*\*' + $Name + '\*\* \|(?<value>[^|]*)\|\s*$'
    foreach ($line in ($Text -split '\r?\n')) {
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        $m = [regex]::Match($line, $pattern)
        if ($m.Success) { $values.Add($m.Groups['value'].Value.Trim()) }
    }
    if ($values.Count -eq 0) { return [ordered]@{ found = $false } }
    if ($values.Count -gt 1) { return $null }
    [ordered]@{ found = $true; value = $values[0] }
}

function Test-SfRouteEntryRisky {
    <#
    .SYNOPSIS
        Whether one Paths entry of an item file is risky for routing (design
        section 7, How the coordinator routes a job; re-review of SF-ROUTE-1).
    .DESCRIPTION
        An entry can name a file or a folder, and the factory cannot tell
        which. So the answer fails closed. Take each risky pattern of the
        settings (both lists, as Test-SfRiskyPath reads them) and its literal
        head: its segments before the first segment that holds *, ? or [.
        The entry is risky when any of these is true, with case ignored:
        (a) the entry is on the pattern (Test-SfRiskyPath, the guard's one
            classifier);
        (b) <entry>/x is on the pattern;
        (c) the entry's segments are a prefix of the literal head: a folder
            above the risky path;
        (d) the literal head's segments are a prefix of the entry, and the
            pattern goes on with a pattern character: a path under the entry
            can match.
        A pattern with no literal head ("**/secrets/**", "*.pem") makes every
        entry risky by (d). That is strict, and the design says so.

        The floor of risky paths (Get-SfRiskyPathFloor; SF-RISKY-FLOOR-1)
        counts too: (a) and (b) through Test-SfRiskyPath, and (c) and (d) for
        each floor pattern with a literal head. The floor patterns with no
        literal head (**/CLAUDE.md, **/GEMINI.md and the other **/ names)
        count by (a) and (b) only:
        by (d) they would make every job risky. The guard still reads the
        real changed files at the merge (design section 7).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][PSTypeName('SoftwareFactory.TargetSettings')]$Settings, [Parameter(Mandatory)][string]$Entry)
    if (Test-SfRiskyPath -Settings $Settings -Path @($Entry, "$Entry/x")) { return $true }
    $entrySegments = @($Entry.Split('/'))
    $floorWithHead = @(Get-SfRiskyPathFloor | Where-Object { -not $_.StartsWith('**') })
    foreach ($pattern in @(@($Settings.risk.layer2ScanPaths) + @($Settings.risk.securityPassPaths) + $floorWithHead)) {
        # The pattern as Test-SfRiskyPath reads it: \ is /, and a leading ./
        # or / comes off.
        $normal = ([string]$pattern).Replace([char]92, [char]47)
        while ($normal.StartsWith('./')) { $normal = $normal.Substring(2) }
        $normal = $normal.TrimStart([char]47)
        $segments = @($normal.Split('/'))
        $headCount = 0
        while ($headCount -lt $segments.Count -and $segments[$headCount].IndexOfAny([char[]]'*?[') -lt 0) { $headCount++ }
        $goesOn = ($headCount -lt $segments.Count)
        # (c) the entry is a folder above the risky path.
        if ($entrySegments.Count -le $headCount) {
            $prefix = $true
            for ($i = 0; $i -lt $entrySegments.Count; $i++) { if ($entrySegments[$i] -ine $segments[$i]) { $prefix = $false; break } }
            if ($prefix) { return $true }
        }
        # (d) the entry is under the literal head, and the pattern goes on.
        if ($goesOn -and $headCount -le $entrySegments.Count) {
            $under = $true
            for ($i = 0; $i -lt $headCount; $i++) { if ($entrySegments[$i] -ine $segments[$i]) { $under = $false; break } }
            if ($under) { return $true }
        }
    }
    $false
}

function Get-SfJobItemText {
    <#
        The text of the item file that the job ticket names, as the default
        branch holds it. -ItemFile is @{ path; found; text } from the job
        reader. Returns Text and Why ($null, or a "Not known:" sentence; then
        Text is $null). One rule for routing and for the intake step
        (SF-ROUTE-INPUTS-1).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Issue, [Parameter()][AllowNull()][object]$ItemFile)
    $notKnown = { param($why) [pscustomobject]@{ Text = $null; Why = $why } }
    $path = Get-SfJobTicketItemPath -Issue $Issue
    if (-not $path) { return (& $notKnown 'Not known: the job ticket text does not name one item file.') }
    if ($ItemFile -isnot [System.Collections.IDictionary] -or $ItemFile['path'] -cne $path) { return (& $notKnown 'Not known: the coordinator could not read the item file.') }
    if ($ItemFile['found'] -eq $false) { return (& $notKnown "Not known: the default branch has no item file $path.") }
    if ($ItemFile['found'] -ne $true -or $ItemFile['text'] -isnot [string]) { return (& $notKnown 'Not known: the coordinator could not read the item file.') }
    [pscustomobject]@{ Text = $ItemFile['text']; Why = $null }
}

function Get-SfItemPathsRisk {
    <#
    .SYNOPSIS
        The risk rules for one item file: whether a Paths entry is on a risky
        path of main's settings or of the floor (design section 4, The job
        facts; section 7, When a Paths entry is risky).
    .DESCRIPTION
        Returns Risky ($true or $false) and Why ($null, or a "Not known:"
        sentence; then Risky is $null). A Paths line that is missing, twice
        there, empty, or with an entry in a form the classifier does not
        read, and settings that were not read, are Not known: never "not
        risky" (hard rule 13). One rule for routing and for the intake step
        (SF-ROUTE-INPUTS-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter()][AllowNull()][object]$Settings)
    $notKnown = { param($why) [pscustomobject]@{ Risky = $null; Why = $why } }
    $pathsLine = Get-SfItemRouteLine -Text $Text -Name 'Paths'
    if ($null -eq $pathsLine) { return (& $notKnown 'Not known: the item file has more than one Paths line.') }
    if (-not $pathsLine['found']) { return (& $notKnown 'Not known: the item file has no Paths line. Whether the job changes a risky path is not known.') }
    $paths = @($pathsLine['value'].Split(',') | ForEach-Object { $_.Trim() })
    if (@($paths | Where-Object { -not $_ }).Count) { return (& $notKnown 'Not known: the Paths line of the item file names no path.') }
    # FAIL CLOSED (review of SF-ROUTE-1). The classifier compares a path,
    # as written, with the settings' patterns. A form it does not read
    # (a path in backticks, a folder, a .. segment, a pattern) matched
    # nothing and read as "not risky", so a risky job went to a cloud
    # builder. So: one pair of surrounding backticks and one trailing /
    # come off; what is left must be a plain path of safe characters with
    # no empty, . or .. segment, or the fact is Not known.
    $plain = [System.Collections.Generic.List[string]]::new()
    $badEntry = $false
    foreach ($entry in $paths) {
        $one = $entry
        if ($one.Length -gt 2 -and $one.StartsWith('`') -and $one.EndsWith('`')) { $one = $one.Substring(1, $one.Length - 2) }
        if ($one.Length -gt 1 -and $one.EndsWith('/')) { $one = $one.Substring(0, $one.Length - 1) }
        if ($one -cnotmatch '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$') { $badEntry = $true }
        # A segment that ends in "." (".", "..", "a.") is refused: Windows
        # drops a trailing dot, so it can name another path (re-review).
        elseif (@($one.Split('/') | Where-Object { $_.EndsWith('.') }).Count) { $badEntry = $true }
        else { $plain.Add($one) }
    }
    if ($badEntry) { return (& $notKnown 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.') }
    if ($null -eq $Settings -or -not ($Settings.PSObject.TypeNames -contains 'SoftwareFactory.TargetSettings')) {
        return (& $notKnown 'Not known: the coordinator could not read the risky paths of the settings file.')
    }
    [pscustomobject]@{ Risky = [bool]@($plain | Where-Object { Test-SfRouteEntryRisky -Settings $Settings -Entry $_ }).Count; Why = $null }
}

function Get-SfItemNeeds {
    <#
        The Needs line of an item file (design section 4). Returns Needs (the
        words pc-tools and local-suite that the line has; none gives an empty
        list) and Why ($null, or a "Not known:" sentence; then Needs is
        $null). One rule for routing and for the check of the work type label
        (SF-ROUTE-PIN-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $notKnown = { param($why) [pscustomobject]@{ Needs = $null; Why = $why } }
    $needsLine = Get-SfItemRouteLine -Text $Text -Name 'Needs'
    if ($null -eq $needsLine) { return (& $notKnown 'Not known: the item file has more than one Needs line.') }
    if (-not $needsLine['found']) { return (& $notKnown 'Not known: the item file has no Needs line. Whether the job needs a tool that only the PC has, or a local suite run, is not known.') }
    $words = @($needsLine['value'].Split(',') | ForEach-Object { $_.Trim() })
    if ($words.Count -eq 1 -and $words[0] -ceq 'none') { return [pscustomobject]@{ Needs = [string[]]@(); Why = $null } }
    if (@($words | Where-Object { @('pc-tools', 'local-suite') -cnotcontains $_ }).Count) { return (& $notKnown 'Not known: the Needs line of the item file is not none, pc-tools or local-suite.') }
    [pscustomobject]@{ Needs = [string[]]$words; Why = $null }
}

function Get-SfJobRouteFacts {
    <#
    .SYNOPSIS
        The facts Select-SfWorkType needs for one job, from its job ticket,
        its item file and main's settings (design section 7).
    .DESCRIPTION
        -Issue: the job ticket as GitHub gives it (labels, body).
        -ItemFile: @{ path; found; text }, the item file the job ticket names,
        read from the default branch; found is $false when the branch does
        not hold it.
        -Settings: what Read-SfTargetSettings gave back, or $null.
        Returns Job (scope; for one job also complexity, risky, needsPcTool
        and needsLocalSuite) and Why ($null, or a "Not known:" sentence when
        a fact cannot be read; then Job is $null).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object]$ItemFile,
        [Parameter()][AllowNull()][object]$Settings
    )
    $notKnown = { param($why) [pscustomobject]@{ Job = $null; Why = $why } }
    $labels = if ($Issue -is [System.Collections.IDictionary]) { [string[]](Get-SfAppLabelName -Issue $Issue) } else { @() }

    # ---- the scope and the complexity: one label of each, with its case ----
    $scopes = @($labels | Where-Object { $_ -ilike 'scope:*' })
    if ($scopes.Count -eq 0) { return (& $notKnown 'Not known: the job ticket has no scope label.') }
    if ($scopes.Count -gt 1) { return (& $notKnown 'Not known: the job ticket has more than one scope label.') }
    $scope = @{ 'scope:one-job' = 'one-job'; 'scope:feature' = 'feature' }[$scopes[0]]
    # A hashtable key ignores case: the label must also match with its case.
    if (-not $scope -or $scopes[0] -cne "scope:$scope") { return (& $notKnown 'Not known: the scope label of the job ticket is not one job or a feature.') }
    # A feature goes to no builder (design section 4a): no other fact is read.
    if ($scope -ceq 'feature') { return [pscustomobject]@{ Job = @{ scope = 'feature' }; Why = $null } }
    $levels = @($labels | Where-Object { $_ -ilike 'complexity:*' })
    if ($levels.Count -eq 0) { return (& $notKnown 'Not known: the job ticket has no complexity label.') }
    if ($levels.Count -gt 1) { return (& $notKnown 'Not known: the job ticket has more than one complexity label.') }
    $complexity = @{ 'complexity:simple' = 'simple'; 'complexity:complex' = 'complex' }[$levels[0]]
    if (-not $complexity -or $levels[0] -cne "complexity:$complexity") { return (& $notKnown 'Not known: the complexity label of the job ticket is not simple or complex.') }

    # ---- the item file the job ticket names, as main holds it ----
    $item = Get-SfJobItemText -Issue $Issue -ItemFile $ItemFile
    if ($null -ne $item.Why) { return (& $notKnown $item.Why) }
    $text = $item.Text

    # ---- the risk: a risk label, else the rules: the Paths line and main's settings ----
    $riskLabel = [bool]@($labels | Where-Object { $_ -clike 'risk:*' }).Count
    $risky = $true
    if (-not $riskLabel) {
        $rules = Get-SfItemPathsRisk -Text $text -Settings $Settings
        if ($null -ne $rules.Why) { return (& $notKnown $rules.Why) }
        $risky = $rules.Risky
    }

    # ---- the needs: none, or pc-tools and local-suite, with their case ----
    $needsRead = Get-SfItemNeeds -Text $text
    if ($null -ne $needsRead.Why) { return (& $notKnown $needsRead.Why) }
    $words = @($needsRead.Needs)

    [pscustomobject]@{
        Job = @{ scope = $scope; complexity = $complexity; risky = [bool]$risky; needsPcTool = ($words -ccontains 'pc-tools'); needsLocalSuite = ($words -ccontains 'local-suite') }
        Why = $null
    }
}

function Get-SfJobRouting {
    <#
    .SYNOPSIS
        The routing answer for a job at Ready with no work type label
        (design section 7, How the coordinator routes a job).
    .DESCRIPTION
        Takes -Issue, -ItemFile and -Settings (Get-SfJobRouteFacts), the
        -Registry (from ConvertFrom-SfWorkTypeRegistry, or $null) and the
        -Running counts (Get-SfRunningBuilderCount). Returns the step table's
        routing document: result (chosen, waits or not-known), workType (the
        key, only when chosen), needsOwner and reason. A fact that cannot be
        read is not-known, and the job waits for the owner.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object]$ItemFile,
        [Parameter()][AllowNull()][object]$Settings,
        [Parameter()][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Running
    )
    $facts = Get-SfJobRouteFacts -Issue $Issue -ItemFile $ItemFile -Settings $Settings
    if ($null -ne $facts.Why) { return [ordered]@{ result = 'not-known'; workType = $null; needsOwner = $true; reason = $facts.Why } }
    if ($Registry -isnot [System.Collections.IDictionary]) { $Registry = @{} }
    # No counts given is Not known, never "none run" (hard rule 13).
    if ($null -eq $Running) { return [ordered]@{ result = 'not-known'; workType = $null; needsOwner = $true; reason = 'Not known: the coordinator could not count the running jobs of each work type.' } }
    $answer = Select-SfWorkType -Registry $Registry -Job $facts.Job -Settings $Settings -Running $Running
    [ordered]@{ result = $answer.Result; workType = $answer.WorkType; needsOwner = [bool]$answer.NeedsOwner; reason = [string]$answer.Reason }
}
