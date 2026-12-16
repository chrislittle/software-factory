# The lock between coordinator runs (design section 5, The lock;
# SF-COORDINATOR-1). Pure: no call leaves the process.
#
# One lock issue for each target holds the claim comments. A run that acts on
# job N posts "claim job N token <random>", waits 10 seconds and reads every
# page of the lock issue's comments. Only the coordinator's own comments count
# (its login AND its GitHub App, from the settings file's trusted sources): on
# a public repository anybody can comment. After the last "release job N",
# the claim with the lowest comment id wins. A claim with no release after the
# time limit is stale, and a run takes it over with
# "release job N stale <claim id>", then claims as usual. Before each step,
# the winner asks again: a release after its own claim means it holds nothing
# and stops.
#
# Each decision reads only the FIRST line of a comment: Claude Code adds a
# footer to every comment a routine posts (measured, SF-ROUTINE-PROBES-1).
#
# Not verified (design section 5): that GitHub gives comment ids in creation
# order, and lists every comment 10 seconds after it was posted. One trial
# agreed; SF-FLOWS-1 proves it under load. A run whose own claim is not in
# the list says Not known and acts on nothing.
#
# Whose comment counts is one rule for the factory: Test-SfTrustedCommentAuthor
# with the kind coordinator.

function New-SfLockLine {
    <#
        The first line of a lock comment, in the exact words of design
        section 5. -NotKnown writes a lock note (SF-LOCK-UNKNOWN-1): a run
        that ends with a lock that is Not known, and posts no release.
    #>
    [CmdletBinding(DefaultParameterSetName = 'release')]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'claim')][switch]$Claim,
        [Parameter(Mandatory, ParameterSetName = 'release')][switch]$Release,
        [Parameter(Mandatory, ParameterSetName = 'note')][switch]$NotKnown,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory, ParameterSetName = 'claim')][string]$Token,
        [Parameter(ParameterSetName = 'release')][long]$StaleClaim = 0,
        [Parameter(Mandatory, ParameterSetName = 'note')][long]$ClaimId
    )
    if ($Claim) { return "claim job $Job token $Token" }
    if ($NotKnown) { return "lock not known job $Job claim $ClaimId" }
    if ($StaleClaim -gt 0) { return "release job $Job stale $StaleClaim" }
    "release job $Job"
}

function New-SfLockToken {
    <# A random token for one claim: 32 letters and digits. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    [guid]::NewGuid().ToString('n')
}

function ConvertFrom-SfLockLine {
    <#
        Reads the first line of one comment as a lock line, or gives $null.
        The whole first line must be the line: words before or after it, or a
        lock line on a later line, are not a lock line. Returns Verb (claim,
        release or note), Job, Token (a claim), StaleClaim (a takeover, else
        $null) and ClaimId (a note: the claim of the run that posted it, else
        $null). The lock decision reads no note (SF-LOCK-UNKNOWN-1).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    if (-not $Body) { return $null }
    $first = (($Body -replace "`r`n", "`n").Split("`n")[0]).Trim()
    if ($first -cmatch '^claim job ([1-9][0-9]{0,9}) token ([A-Za-z0-9]{16,64})$') {
        return [pscustomobject]@{ Verb = 'claim'; Job = [long]$Matches[1]; Token = $Matches[2]; StaleClaim = $null; ClaimId = $null }
    }
    if ($first -cmatch '^release job ([1-9][0-9]{0,9})$') {
        return [pscustomobject]@{ Verb = 'release'; Job = [long]$Matches[1]; Token = $null; StaleClaim = $null; ClaimId = $null }
    }
    if ($first -cmatch '^release job ([1-9][0-9]{0,9}) stale ([1-9][0-9]{0,18})$') {
        return [pscustomobject]@{ Verb = 'release'; Job = [long]$Matches[1]; Token = $null; StaleClaim = [long]$Matches[2]; ClaimId = $null }
    }
    if ($first -cmatch '^lock not known job ([1-9][0-9]{0,9}) claim ([1-9][0-9]{0,18})$') {
        return [pscustomobject]@{ Verb = 'note'; Job = [long]$Matches[1]; Token = $null; StaleClaim = $null; ClaimId = [long]$Matches[2] }
    }
    $null
}

function ConvertTo-SfLockTime {
    <#
        The time of a comment as a DateTimeOffset, or $null. ConvertFrom-Json
        already turns GitHub's ISO 8601 text into a DateTime; text is read as
        UTC.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Value)
    if ($Value -is [DateTimeOffset]) { return $Value }
    if ($Value -is [DateTime]) {
        $utc = if ($Value.Kind -eq [DateTimeKind]::Local) { $Value.ToUniversalTime() } else { [DateTime]::SpecifyKind($Value, [DateTimeKind]::Utc) }
        return [DateTimeOffset]::new($utc)
    }
    if ($Value -is [string]) {
        $parsed = [DateTimeOffset]::MinValue
        $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
        if ([DateTimeOffset]::TryParse($Value, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) { return $parsed }
    }
    $null
}

function Get-SfLockDecision {
    <#
    .SYNOPSIS
        Says whether the claim of this run holds the lock for one job.
    .DESCRIPTION
        -Comments: every comment of the lock issue, every page. -Sources: the
        trusted sources of the settings file (only kind coordinator counts).
        Returns Result and Winner (the claim id that holds the lock):
          held       the claim of this run is the lowest claim after the last
                     release of the job;
          not-held   a release came after the claim of this run, or another
                     claim is lower and not stale;
          stale      another claim is lower, and it is older than the time
                     limit with no release: the run may take it over;
          not-known  GitHub did not list the claim of this run, or a trusted
                     lock comment has no id. Nothing is done (hard rule 13).
        LastClaim is the newest trusted claim id for the job (0 when none):
        the run keeps it to find a claim that comes after its last read.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][long]$ClaimId,
        [Parameter()][AllowNull()][object[]]$Sources,
        [Parameter(Mandatory)][DateTimeOffset]$Now,
        [Parameter(Mandatory)][int]$StaleAfterSeconds
    )
    $lastClaim = [long]0
    $answer = { param($result, $winner, $why) [pscustomobject]@{ Result = $result; Winner = $winner; Reason = $why; LastClaim = $lastClaim } }

    $lines = [System.Collections.Generic.List[object]]::new()
    foreach ($c in @($Comments)) {
        if ($c -isnot [System.Collections.IDictionary]) { continue }
        if (-not (Test-SfTrustedCommentAuthor -Comment $c -Sources $Sources -Kind coordinator)) { continue }
        $line = ConvertFrom-SfLockLine -Body ([string]$c['body'])
        if ($null -eq $line -or $line.Job -ne $Job) { continue }
        if ($c['id'] -isnot [long] -and $c['id'] -isnot [int]) {
            return (& $answer 'not-known' $null 'Not known: a lock comment of the coordinator has no comment id.')
        }
        $lines.Add([pscustomobject]@{ Id = [long]$c['id']; Line = $line; Created = $c['created_at'] })
    }

    $allClaims = @($lines | Where-Object { $_.Line.Verb -ceq 'claim' })
    if ($allClaims.Count) { $lastClaim = [long](($allClaims | Measure-Object -Property Id -Maximum).Maximum) }
    $releases = @($lines | Where-Object { $_.Line.Verb -ceq 'release' })
    $lastRelease = if ($releases.Count) { ($releases | Measure-Object -Property Id -Maximum).Maximum } else { 0 }
    if ($ClaimId -le $lastRelease) {
        return (& $answer 'not-held' $null 'A release came after the claim of this run.')
    }
    $claims = @($lines | Where-Object { $_.Line.Verb -ceq 'claim' -and $_.Id -gt $lastRelease } | Sort-Object Id)
    if (-not @($claims | Where-Object { $_.Id -eq $ClaimId }).Count) {
        return (& $answer 'not-known' $null 'Not known: GitHub did not list the claim of this run on the lock issue.')
    }
    $winner = $claims[0]
    if ($winner.Id -eq $ClaimId) { return (& $answer 'held' $winner.Id $null) }

    $created = ConvertTo-SfLockTime $winner.Created
    if ($null -ne $created -and ($Now - $created).TotalSeconds -ge $StaleAfterSeconds) {
        return (& $answer 'stale' $winner.Id 'Another claim holds the lock, and it is older than the time limit.')
    }
    & $answer 'not-held' $winner.Id 'Another coordinator run holds the lock for this job.'
}

function Test-SfLockClaimBetween {
    <#
        True when the lock issue holds a trusted claim for the job whose id is
        after -After and before -Before: a claim from an event that the run
        holding the lock did not read, and that its release made count for
        nothing (Invoke-SfCoordinatorJob claims again).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][long]$After,
        [Parameter(Mandatory)][long]$Before,
        [Parameter()][AllowNull()][object[]]$Sources
    )
    foreach ($c in @($Comments)) {
        if ($c -isnot [System.Collections.IDictionary]) { continue }
        if ($c['id'] -isnot [long] -and $c['id'] -isnot [int]) { continue }
        if (-not (Test-SfTrustedCommentAuthor -Comment $c -Sources $Sources -Kind coordinator)) { continue }
        $line = ConvertFrom-SfLockLine -Body ([string]$c['body'])
        if ($null -eq $line -or $line.Verb -cne 'claim' -or $line.Job -ne $Job) { continue }
        if ([long]$c['id'] -gt $After -and [long]$c['id'] -lt $Before) { return $true }
    }
    $false
}

function Test-SfPostedCommentsListed {
    <#
        True when every comment id the run posted on a job ticket is in the
        list GitHub gave. A list that lacks one is not the job as it is.
        $null (the read failed) is never "listed".
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowEmptyCollection()][long[]]$Posted = @(), [Parameter()][AllowNull()][object[]]$Comments)
    $mine = @($Posted | Where-Object { $null -ne $_ })
    if (-not $mine.Count) { return $true }
    if ($null -eq $Comments) { return $false }
    $ids = @{}
    foreach ($c in @($Comments)) { if ($c -is [System.Collections.IDictionary] -and $null -ne $c['id']) { $ids[[long]$c['id']] = $true } }
    foreach ($postedId in $mine) { if (-not $ids.ContainsKey([long]$postedId)) { return $false } }
    $true
}
function Get-SfLockNotKnownCount {
    <#
        The count of lock notes for one job (design section 5, A lock read
        that fails; SF-LOCK-UNKNOWN-1): the coordinator's notes for the job
        after its last "release job N" with no stale word. A takeover's
        release does not start the count again: it does not show that the
        job moved. Only the coordinator's own comments count, as for the
        lock decision.

        -After is the time an owner last removed factory:needs-owner from
        the job ticket: the owner's answer (Get-SfOwnerLabelRemovedTime, the
        rule of the merge workflow ask). With it, only a note that GitHub
        made after that time counts, so a stop whose release never came (a
        run stopped, or a stop cut after its label) does not stop the job
        again on the same notes (review finding 1). A note in the same
        second as the answer does not count. A note whose time cannot be
        read counts: nothing shows that it came before the answer.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter(Mandatory)][long]$Job,
        [Parameter()][AllowNull()][object[]]$Sources,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$After = $null
    )
    $notes = [System.Collections.Generic.List[object]]::new()
    $lastRelease = [long]0
    foreach ($c in @($Comments)) {
        if ($c -isnot [System.Collections.IDictionary]) { continue }
        if ($c['id'] -isnot [long] -and $c['id'] -isnot [int]) { continue }
        if (-not (Test-SfTrustedCommentAuthor -Comment $c -Sources $Sources -Kind coordinator)) { continue }
        $line = ConvertFrom-SfLockLine -Body ([string]$c['body'])
        if ($null -eq $line -or $line.Job -ne $Job) { continue }
        if ($line.Verb -ceq 'note') { $notes.Add([pscustomobject]@{ Id = [long]$c['id']; Created = (ConvertTo-SfLockTime $c['created_at']) }) }
        elseif ($line.Verb -ceq 'release' -and $null -eq $line.StaleClaim -and [long]$c['id'] -gt $lastRelease) { $lastRelease = [long]$c['id'] }
    }
    [int]@($notes | Where-Object { $_.Id -gt $lastRelease -and ($null -eq $After -or $null -eq $_.Created -or $_.Created -gt $After) }).Count
}

function Test-SfLockReleaseAfterNotKnown {
    <#
        True when a run whose lock read before its release is Not known may
        post its release anyway (design section 5, A lock read that fails;
        SF-LOCK-UNKNOWN-1): its last lock read that worked said that it held
        the lock (-LastHeld), and its claim is younger than half the stale
        limit by the run's own clock (-ClaimedAt: the time before it posted
        the claim). A takeover needs a claim older than the stale limit, so
        no other run can hold the lock then.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][bool]$LastHeld,
        [Parameter(Mandatory)][DateTimeOffset]$ClaimedAt,
        [Parameter(Mandatory)][DateTimeOffset]$Now,
        [Parameter(Mandatory)][int]$StaleAfterSeconds
    )
    if (-not $LastHeld) { return $false }
    ($Now - $ClaimedAt).TotalSeconds -lt ($StaleAfterSeconds / 2)
}
