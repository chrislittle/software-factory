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
# The facts:
# - the size: the one size:S, size:M or size:L label;
# - a risky path: a risk:<path> label on the job ticket (a label only makes
#   the routing stricter), or a path of the item's Paths line on a risky path
#   of main's settings (Test-SfRiskyPath, the guard's classifier);
# - a tool only the PC has, and a local suite run: the item's Needs line.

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
        Returns Job (size, riskyPath, needsPcTool, needsLocalSuite) and Why
        ($null, or a "Not known:" sentence when a fact cannot be read; then
        Job is $null).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object]$ItemFile,
        [Parameter()][AllowNull()][object]$Settings
    )
    $notKnown = { param($why) [pscustomobject]@{ Job = $null; Why = $why } }
    $labels = if ($Issue -is [System.Collections.IDictionary]) { [string[]](Get-SfAppLabelName -Issue $Issue) } else { @() }

    # ---- the size: the one size label, with its case ----
    $sizes = @($labels | Where-Object { $_ -clike 'size:*' })
    if ($sizes.Count -gt 1) { return (& $notKnown 'Not known: the job ticket has more than one size label.') }
    $size = if ($sizes.Count -eq 1) { @{ 'size:S' = 'S'; 'size:M' = 'M'; 'size:L' = 'L' }[$sizes[0]] } else { $null }
    # A hashtable key ignores case: the label must also match with its case.
    if ($sizes.Count -eq 0) { return (& $notKnown 'Not known: the job ticket has no size label.') }
    if (-not $size -or $sizes[0] -cne "size:$size") { return (& $notKnown 'Not known: the size label of the job ticket is not S, M or L.') }

    # ---- the item file the job ticket names, as main holds it ----
    $path = Get-SfJobTicketItemPath -Issue $Issue
    if (-not $path) { return (& $notKnown 'Not known: the job ticket text does not name one item file.') }
    if ($ItemFile -isnot [System.Collections.IDictionary] -or $ItemFile['path'] -cne $path) { return (& $notKnown 'Not known: the coordinator could not read the item file.') }
    if ($ItemFile['found'] -eq $false) { return (& $notKnown "Not known: the default branch has no item file $path.") }
    if ($ItemFile['found'] -ne $true -or $ItemFile['text'] -isnot [string]) { return (& $notKnown 'Not known: the coordinator could not read the item file.') }
    $text = $ItemFile['text']

    # ---- a risky path: a risk label, else the Paths line and main's settings ----
    $riskLabel = [bool]@($labels | Where-Object { $_ -clike 'risk:*' }).Count
    $risky = $true
    if (-not $riskLabel) {
        $pathsLine = Get-SfItemRouteLine -Text $text -Name 'Paths'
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
            elseif (@($one.Split('/') | Where-Object { $_ -ceq '.' -or $_ -ceq '..' }).Count) { $badEntry = $true }
            else { $plain.Add($one) }
        }
        if ($badEntry) { return (& $notKnown 'Not known: the Paths line of the item file names a path that is not a plain file or folder path.') }
        if ($null -eq $Settings -or -not ($Settings.PSObject.TypeNames -contains 'SoftwareFactory.TargetSettings')) {
            return (& $notKnown 'Not known: the coordinator could not read the risky paths of the settings file.')
        }
        # A path may name a folder: it is risky when a path under it is (the
        # path and <path>/x), so a folder routes strictly.
        $risky = Test-SfRiskyPath -Settings $Settings -Path @(@($plain) | ForEach-Object { $_; "$_/x" })
    }

    # ---- the needs: none, or pc-tools and local-suite, with their case ----
    $needsLine = Get-SfItemRouteLine -Text $text -Name 'Needs'
    if ($null -eq $needsLine) { return (& $notKnown 'Not known: the item file has more than one Needs line.') }
    if (-not $needsLine['found']) { return (& $notKnown 'Not known: the item file has no Needs line. Whether the job needs a tool that only the PC has, or a local suite run, is not known.') }
    $words = @($needsLine['value'].Split(',') | ForEach-Object { $_.Trim() })
    $badNeeds = 'Not known: the Needs line of the item file is not none, pc-tools or local-suite.'
    $isNone = ($words.Count -eq 1 -and $words[0] -ceq 'none')
    if (-not $isNone -and @($words | Where-Object { @('pc-tools', 'local-suite') -cnotcontains $_ }).Count) { return (& $notKnown $badNeeds) }

    [pscustomobject]@{
        Job = @{ size = $size; riskyPath = [bool]$risky; needsPcTool = ($words -ccontains 'pc-tools'); needsLocalSuite = ($words -ccontains 'local-suite') }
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
    $answer = Select-SfWorkType -Registry $Registry -Job $facts.Job -Running $Running
    [ordered]@{ result = $answer.Result; workType = $answer.WorkType; needsOwner = [bool]$answer.NeedsOwner; reason = [string]$answer.Reason }
}
