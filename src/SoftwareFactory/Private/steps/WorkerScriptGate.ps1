# The scripts check before a worker start (design section 5, The scripts
# check before a worker start; section 7, How a worker starts;
# SF-WORKTYPE-SCRIPTS-GATE-1).
#
# Before this check, the coordinator wrote a start record for a work type
# whose start script the target did not have. No worker answered the record,
# and the job showed "The builder runs" with no end. The readiness check
# (Test-SfFactoryReady) found the gap, but only when the owner ran it.
#
# Pure logic: the coordinator reads each script of the work type that does
# the start from the default branch (Resolve-SfCoordinatorScriptStep), and
# these functions turn what the reads found into one answer for each kind of
# worker, and the answer into the reason the owner reads. The rule of a
# script path and of a missing script is the readiness check's own
# (Get-SfWorkTypeEntryScriptProblem). A path the coordinator did not read is
# Not known, never present and never missing (CLAUDE.md hard rule 13).

function Get-SfWorkerKindWord {
    <# The owner's word for a kind of worker: builder, reviewer, security reviewer. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Kind)
    $word = @{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[$Kind]
    if ($word) { return $word }
    'worker'
}

function Get-SfWorkerScriptReadPath {
    <#
        The script paths that the coordinator reads for one registry entry:
        its start, status and stop script, in that order, each once. A path
        that is not a .ps1 file under .factory/ (Test-SfWorkerScriptPath) is
        left out: nothing reads it, and the answer refuses it by name. No
        entry gives nothing.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][object]$Entry)
    if ($Entry -isnot [System.Collections.IDictionary] -or $Entry['scripts'] -isnot [System.Collections.IDictionary]) { return }
    $seen = [System.Collections.Generic.List[string]]::new()
    foreach ($scriptName in (Get-SfWorkerScriptName)) {
        $scriptPath = [string]$Entry['scripts'][$scriptName]
        if ((Test-SfWorkerScriptPath -Path $scriptPath) -and -not $seen.Contains($scriptPath)) {
            $seen.Add($scriptPath)
            $scriptPath
        }
    }
}

function Get-SfWorkerScriptAnswer {
    <#
    .SYNOPSIS
        The answer of the scripts check for one kind of worker.
    .DESCRIPTION
        -Entry: the registry entry that does the start (Get-SfStartWorkType),
        or $null when there is none. -Kind: builder, reviewer or
        security-reviewer. -Found: for each path of
        Get-SfWorkerScriptReadPath, $true when the default branch has the
        file and $false when GitHub answered HTTP 404.

        Returns result and reason:
          present    each of the three scripts is on the default branch;
          missing    a script is not there, or its path is not a .ps1 file
                     under .factory/: the reason names the work type, each
                     script and its path, and what the owner does;
          not-known  no entry, or a path that -Found does not answer with
                     $true or $false.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Entry,
        [Parameter(Mandatory)][string]$Kind,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Found
    )
    $word = Get-SfWorkerKindWord -Kind $Kind
    $noStart = "The coordinator starts no $word."
    if ($Entry -isnot [System.Collections.IDictionary]) {
        return [ordered]@{ result = 'not-known'; reason = "Not known: the registry has no work type for the $word, so the coordinator could not read its scripts. $noStart" }
    }
    # The registry gives the name and the paths with no length limit, and the
    # status reason holds 1000 characters (review of
    # SF-WORKTYPE-SCRIPTS-GATE-1): each is cut to a fixed length, with '...'.
    $name = Get-SfAppShortText -Text ([string]$Entry['name']) -Max (Get-SfWorkerScriptCut -Of 'name')
    $present = [System.Collections.Generic.List[string]]::new()
    foreach ($scriptPath in @(Get-SfWorkerScriptReadPath -Entry $Entry)) {
        $answer = if ($null -ne $Found -and $Found.Contains($scriptPath)) { $Found[$scriptPath] } else { $null }
        if ($answer -isnot [bool]) {
            return [ordered]@{ result = 'not-known'; reason = "Not known: the coordinator could not read the scripts of the work type $name. $noStart" }
        }
        if ($answer) { $present.Add($scriptPath) }
    }
    $problems = @(Get-SfWorkTypeEntryScriptProblem -Entry $Entry -Paths ([string[]]@($present)))
    if (-not $problems.Count) { return [ordered]@{ result = 'present'; reason = $null } }

    $pathMax = Get-SfWorkerScriptCut -Of 'path'
    $shortPath = { param($one) Get-SfAppShortText -Text ([string]$one.Path) -Max $pathMax }
    $missingAll = @($problems | Where-Object { $_.Problem -ceq 'missing' })
    $outsideAll = @($problems | Where-Object { $_.Problem -ceq 'not-in-factory-folder' })
    $ending = @(
        if ($missingAll.Count) { 'Add each script that is not there to the default branch.' }
        if ($outsideAll.Count) { 'Write each script path in the registry as a .ps1 file under .factory/.' }
    )

    # The whole reason: each script with a problem, by name and path.
    $words = [System.Collections.Generic.List[string]]::new()
    $words.Add($noStart)
    $missing = @($missingAll | ForEach-Object { "no $($_.Script) script ($(& $shortPath $_))" })
    if ($missing.Count) {
        $list = if ($missing.Count -eq 1) { $missing[0] } else { (($missing[0..($missing.Count - 2)]) -join ', ') + ' and ' + $missing[-1] }
        $words.Add("The work type $name has $list on the default branch.")
    }
    foreach ($bad in $outsideAll) { $words.Add("The $($bad.Script) script of the work type $name ($(& $shortPath $bad)) is not a .ps1 file under .factory/.") }
    foreach ($line in $ending) { $words.Add($line) }
    $whole = $words -join ' '
    if ($whole.Length -le (Get-SfWorkerScriptCut -Of 'reason')) { return [ordered]@{ result = 'missing'; reason = $whole } }

    # Too long for one kind's share of the status reason: the first script
    # with a problem, by name and path, then the count of the rest.
    $first = $problems[0]
    $short = [System.Collections.Generic.List[string]]::new()
    $short.Add($noStart)
    if ($first.Problem -ceq 'missing') { $short.Add("The work type $name has no $($first.Script) script ($(& $shortPath $first)) on the default branch.") }
    else { $short.Add("The $($first.Script) script of the work type $name ($(& $shortPath $first)) is not a .ps1 file under .factory/.") }
    $moreMissing = @($missingAll | Where-Object { $_ -ne $first }).Count
    $moreOutside = @($outsideAll | Where-Object { $_ -ne $first }).Count
    if ($moreMissing) { $short.Add("The default branch does not have $moreMissing more $(if ($moreMissing -eq 1) { 'script' } else { 'scripts' }) of the work type.") }
    if ($moreOutside) { $short.Add("The work type has $moreOutside more $(if ($moreOutside -eq 1) { 'script path that is' } else { 'script paths that are' }) not a .ps1 file under .factory/.") }
    foreach ($line in $ending) { $short.Add($line) }
    [ordered]@{ result = 'missing'; reason = ($short -join ' ') }
}

function Get-SfWorkerScriptCut {
    <#
        The length limits of the scripts check's reason (review of
        SF-WORKTYPE-SCRIPTS-GATE-1). The status reason holds 1000 characters
        (schemas/job-status.schema.json), and one step starts at most two
        kinds: the builder alone, or the reviewer and the security reviewer.
        So each kind's reason holds at most 495 characters: two reasons and
        the space between them fit. A registry name is cut to 40 characters
        and a script path to 80, each with '...' at the cut.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)][ValidateSet('name', 'path', 'reason')][string]$Of)
    @{ name = 40; path = 80; reason = 495 }[$Of]
}

function Get-SfWorkerScriptStopWords {
    <#
        The reason a worker start stops, from the answers of the scripts
        check (-Answers: kind -> the answer of Get-SfWorkerScriptAnswer) for
        the kinds the step starts (-Kinds). $null when each kind is present:
        the start goes on. Else each reason of a kind that is missing or Not
        known, in the order of -Kinds. An answer the step table cannot read
        (no answer, a result it does not know, no reason) is Not known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Answers, [Parameter(Mandatory)][string[]]$Kinds)
    $reasons = [System.Collections.Generic.List[string]]::new()
    foreach ($kind in $Kinds) {
        $word = Get-SfWorkerKindWord -Kind $kind
        $unread = "Not known: the coordinator could not read the scripts of the $word. The coordinator starts no $word."
        $answer = if ($Answers -is [System.Collections.IDictionary] -and $Answers.Contains($kind)) { $Answers[$kind] } else { $null }
        if ($answer -isnot [System.Collections.IDictionary]) { $reasons.Add($unread); continue }
        $result = $answer['result']
        $reason = $answer['reason']
        if ($result -is [string] -and $result -ceq 'present') { continue }
        if ($result -is [string] -and $result -cin 'missing', 'not-known' -and $reason -is [string] -and $reason) { $reasons.Add($reason); continue }
        $reasons.Add($unread)
    }
    if (-not $reasons.Count) { return $null }
    $reasons -join ' '
}
