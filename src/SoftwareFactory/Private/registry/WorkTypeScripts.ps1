# The check of the scripts that the work-type registry names (design section
# 7, How a worker starts; SF-WORKTYPE-SCRIPTS-1).
#
# Each registry entry names a start, a status and a stop script, as paths in
# the target. The schema checks only that each path is text. This check asks
# more of each entry that is on and that the coordinator starts with a start
# record (a builder, a reviewer, a security reviewer):
#
# - each of its three paths is a .ps1 file under .factory/. That folder is on
#   the floor of risky paths (design section 5), so every change to a script
#   gets the security pass, whatever the settings file says;
# - each of its three paths is a file on the target's default branch.
#
# Pure: the caller gives the file list. A file list that was not read is Not
# known, never "no script" (CLAUDE.md hard rule 13).

function Test-SfWorkerScriptPath {
    <#
        True when -Path is a script path the factory accepts: a .ps1 file
        under .factory/, written with /, where each segment holds only ASCII
        letters, digits, '.', '_' and '-', and no segment is '.' or '..' or
        ends in '.'. The compare keeps case: a git path does.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Path)
    if ($Path -cnotmatch '\A\.factory/(?:[A-Za-z0-9._-]+/)*[A-Za-z0-9._-]+\.ps1\z') { return $false }
    foreach ($segment in $Path.Split('/')) {
        if ($segment.EndsWith('.', [System.StringComparison]::Ordinal)) { return $false }
    }
    $true
}

function Get-SfWorkTypeScriptProblem {
    <#
    .SYNOPSIS
        Names each script of a work type that is on and that the target does
        not have, or that is not under .factory/.
    .DESCRIPTION
        -Registry: the registry from ConvertFrom-SfWorkTypeRegistry. One that
        did not come through the reader throws "Not known: ...".
        -Paths: every file path of the target's default branch.

        Reads only an entry that is on and fills a role with a start record
        (Get-SfWorkerScriptKind). A coordinator, a decider and a scan get no
        start record, so nothing runs their scripts
        (SF-WORKTYPE-SCRIPTS-ROLES-1).

        One object for each problem, in the registry's order and then start,
        status, stop: WorkType (the key), Name, Script, Path, and Problem:
        'not-in-factory-folder' or 'missing'. Nothing means no problem.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Registry,
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Paths
    )
    if (-not (Test-SfWorkTypeRegistryMark -Registry $Registry)) {
        throw 'Not known: the work-type registry did not come through its reader. The script check did not run.'
    }
    $kinds = @(Get-SfWorkerScriptKind)
    foreach ($entry in @($Registry['workTypes'])) {
        if ($entry['on'] -ne $true) { continue }
        if (-not @(@($entry['roles']) | Where-Object { $kinds -ccontains [string]$_ }).Count) { continue }
        Get-SfWorkTypeEntryScriptProblem -Entry $entry -Paths $Paths
    }
}

function Get-SfWorkTypeEntryScriptProblem {
    <#
        The rule of Get-SfWorkTypeScriptProblem for one registry entry, on or
        off: the readiness check and the coordinator's check before a worker
        start (SF-WORKTYPE-SCRIPTS-GATE-1) use this one rule. -Paths: the
        script paths that the target has. One object for each problem, in
        the order start, status, stop.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Entry,
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Paths
    )
    foreach ($scriptName in (Get-SfWorkerScriptName)) {
        $scriptPath = if ($Entry['scripts'] -is [System.Collections.IDictionary]) { [string]$Entry['scripts'][$scriptName] } else { '' }
        $problem = if (-not (Test-SfWorkerScriptPath -Path $scriptPath)) { 'not-in-factory-folder' }
        elseif ($Paths -cnotcontains $scriptPath) { 'missing' }
        else { $null }
        if ($problem) {
            [pscustomobject]@{ WorkType = [string]$Entry['key']; Name = [string]$Entry['name']; Script = $scriptName; Path = $scriptPath; Problem = $problem }
        }
    }
}

function Get-SfWorkTypeScriptSentence {
    <#
        The problems of Get-SfWorkTypeScriptProblem as plain sentences, one
        group for each work type, in the order the problems came:
        "<Name> is on. The target has no start script (<path>) and no stop
        script (<path>)." and "<Name> is on. Its stop script (<path>) is not
        a .ps1 file under .factory/."
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Problems)
    $list = { param([string[]]$parts)
        if ($parts.Count -le 1) { return ($parts -join '') }
        (($parts[0..($parts.Count - 2)]) -join ', ') + ' and ' + $parts[-1]
    }
    $order = [System.Collections.Generic.List[string]]::new()
    $byType = @{}
    foreach ($one in @($Problems)) {
        if (-not $byType.ContainsKey($one.WorkType)) { $byType[$one.WorkType] = [System.Collections.Generic.List[object]]::new(); $order.Add($one.WorkType) }
        $byType[$one.WorkType].Add($one)
    }
    foreach ($key in $order) {
        $mine = $byType[$key]
        $words = [System.Collections.Generic.List[string]]::new()
        $words.Add("$($mine[0].Name) is on.")
        $missing = @($mine | Where-Object Problem -ceq 'missing' | ForEach-Object { "no $($_.Script) script ($($_.Path))" })
        if ($missing.Count) { $words.Add("The target has $(& $list $missing).") }
        foreach ($bad in @($mine | Where-Object Problem -ceq 'not-in-factory-folder')) {
            $words.Add("Its $($bad.Script) script ($($bad.Path)) is not a .ps1 file under .factory/.")
        }
        $words -join ' '
    }
}

function Get-SfWorkTypeScriptCaseSentence {
    <#
        For Your actions and the readiness line: one sentence for each
        missing script of Get-SfWorkTypeScriptProblem that the target has with
        other capital letters in its name (Find-SfTargetPath). Each starts
        with a space, and with no such script the text is empty.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Problems, [Parameter(Mandatory)][AllowNull()][AllowEmptyCollection()][object[]]$Paths)
    -join @(foreach ($one in @($Problems | Where-Object Problem -CEQ 'missing')) { $other = (Find-SfTargetPath -Paths $Paths -Path $one.Path).OtherCase; if ($other) { " $other" } })
}

function Get-SfWorkTypeScriptEnding {
    <#
        The last sentence after the problems, or '' when there is none to
        say. A work type with no start script starts no worker. A work type
        with its start script, and no status or stop script, can still start
        one, so the sentence is said only for a start script (review of
        SF-WORKTYPE-SCRIPTS-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Problems)
    if (@($Problems | Where-Object { $_.Script -ceq 'start' }).Count) { return ' A work type with no start script starts no worker.' }
    ''
}

function Get-SfWorkTypeScriptLine {
    <#
        The readiness line "Work-type scripts" (Test-SfFactoryReady; design
        section 13). -Registry: the registry the reader accepted, or $null
        when it was not read. -Paths: every file path of the default branch,
        or $null when the file list was not read. Not known for either $null;
        Missing, with each work type and path, for a problem; Passed
        otherwise.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][System.Collections.IDictionary]$Registry, [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Paths)
    $check = 'Work-type scripts'
    if ($null -eq $Registry) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail 'The check did not read the registry.') }
    if ($null -eq $Paths) { return (New-SfReadyLine -Check $check -Result 'Not known' -Detail 'The check did not read the file list of the target.') }
    $problems = @(Get-SfWorkTypeScriptProblem -Registry $Registry -Paths ([string[]]@($Paths | ForEach-Object { [string]$_ })))
    if ($problems.Count) {
        $sentences = @(Get-SfWorkTypeScriptSentence -Problems $problems)
        return (New-SfReadyLine -Check $check -Result 'Missing' -Detail (($sentences -join ' ') + (Get-SfWorkTypeScriptCaseSentence -Problems $problems -Paths $Paths) + (Get-SfWorkTypeScriptEnding -Problems $problems)))
    }
    $kinds = @(Get-SfWorkerScriptKind)
    $asked = @($Registry['workTypes'] | Where-Object { $_['on'] -eq $true -and @(@($_['roles']) | Where-Object { $kinds -ccontains [string]$_ }).Count })
    if (-not $asked.Count) { return (New-SfReadyLine -Check $check -Result 'Passed' -Detail 'No builder, reviewer or security reviewer is on, so the target needs no script.') }
    New-SfReadyLine -Check $check -Result 'Passed' -Detail 'Each work type that is on has its start, status and stop script.'
}
