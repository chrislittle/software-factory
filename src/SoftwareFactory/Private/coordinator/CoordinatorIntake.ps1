# Intake in a coordinator run (design section 4, Intake; section 5;
# SF-INTAKE-1). The run with no issue does intake before it steps the jobs:
# the hourly run, a dispatch with the issue none, a run for the control issue
# with the pause off (SF-PAUSE-WAKE-1), and on the GitHub Actions
# host a run for a finished CI run (workflow_run), whose event gives the
# workflow no issue number. That last fact is not verified
# (SF-INTAKE-SANDBOX-1). No push starts the coordinator workflow
# (SF-INTAKE-TRIGGER-1).
#
# The order, each part safe to run again (CLAUDE.md hard rule 3):
#   1. read fresh from GitHub, with no lock: the default branch, the folder
#      docs/backlog on it, every issue of the target (open and closed), and
#      the item files that no job ticket names (Get-SfIntakeLimits);
#   2. when nothing is to be made or repaired, stop: no claim;
#   3. with the comment lock (a cloud scheduled task), claim the intake lock
#      on the lock issue, as a job round does, under the number of the lock
#      issue: no job ticket has that number (it is never a job). Then read
#      every issue again and decide again on that read, so a job ticket
#      that another run made while this run waited is seen. With no lock
#      (the GitHub Actions host) the workflow's concurrency group lets one
#      run go at a time (design section 14.5);
#   4. before each write, read the lock again; write the job ticket with its
#      label in one call, and add the label with the one label writer when
#      GitHub dropped it;
#   5. release the lock.
# A failed read makes nothing (hard rule 13). The issue write is never
# retried (Test-SfGitHubCallRetrySafe): after an error, the next run reads
# the issues and finds the job ticket that GitHub made.

function Get-SfIntakeLockWords {
    <# The words for a lock answer that is not held. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$Lock)
    if ($Lock.Result -eq 'not-known') { return "$($Lock.Reason) It made no job ticket." }
    'Another coordinator run holds the intake lock. It made no job ticket.'
}

function Enter-SfIntakeLock {
    <#
        Claims the intake lock: the comment lock of design section 5 under
        the number of the lock issue. A stale claim is taken over once.
        Returns Held, ClaimId and Words (when it is not held).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context)
    $key = [long]$Context.LockIssue
    $claim = {
        $posted = Add-SfCoordinatorComment -Repository $Context.Repository -Issue $key -Body (New-SfLockLine -Claim -Job $key -Token (New-SfLockToken))
        [long]$posted['id']
    }
    try { $claimId = & $claim }
    catch { return [pscustomobject]@{ Held = $false; ClaimId = [long]0; Words = 'Not known: the coordinator could not post its claim on the lock issue. It made no job ticket.' } }
    Wait-SfCoordinatorSeconds -Seconds $Context.Limits.ClaimWaitSeconds
    $lock = Read-SfCoordinatorLock -Context $Context -Job $key -ClaimId $claimId
    if ($lock.Result -eq 'stale') {
        try {
            $null = Add-SfCoordinatorComment -Repository $Context.Repository -Issue $key -Body (New-SfLockLine -Release -Job $key -StaleClaim $lock.Winner)
            $claimId = & $claim
        }
        catch { return [pscustomobject]@{ Held = $false; ClaimId = [long]0; Words = 'Not known: the coordinator could not take over a stale claim. It made no job ticket.' } }
        Wait-SfCoordinatorSeconds -Seconds $Context.Limits.ClaimWaitSeconds
        $lock = Read-SfCoordinatorLock -Context $Context -Job $key -ClaimId $claimId
    }
    if ($lock.Result -ne 'held') { return [pscustomobject]@{ Held = $false; ClaimId = $claimId; Words = (Get-SfIntakeLockWords -Lock $lock) } }
    [pscustomobject]@{ Held = $true; ClaimId = $claimId; Words = $null }
}

function Get-SfIntakeWork {
    <#
        The writes intake would make on one read of the issues: each
        candidate to repair, and each item file read whose decision is make.
        -Read holds the item files read (by path). -Extra holds the item
        files read only to check the item IDs (Get-SfIntakeSuspectPaths).
        Returns Writes and NotKnown (the reasons for the owner).

        Two item files with one item ID get no job ticket (design section
        4): a make is dropped, with a Not known reason, when another
        candidate whose name starts with the ID has that ID, could not be
        read, or was not read in this run (review of SF-INTAKE-1, finding 2).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object[]]$Candidates,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Read,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Extra,
        [Parameter()][AllowNull()][object[]]$Issues,
        [Parameter()][AllowNull()][object[]]$Sources
    )
    if ($null -eq $Extra) { $Extra = @{} }
    $writes = [System.Collections.Generic.List[object]]::new()
    $notKnown = [System.Collections.Generic.List[string]]::new()
    $makes = [System.Collections.Generic.List[object]]::new()
    foreach ($c in @($Candidates)) {
        if ($c.Action -eq 'not-known') { $notKnown.Add($c.Reason); continue }
        if ($c.Action -eq 'repair') { $writes.Add([pscustomobject]@{ Do = 'repair'; Path = $c.Path; Issue = $c.Issue; Ticket = $null }); continue }
        if ($c.Action -ne 'read' -or -not $Read.Contains($c.Path)) { continue }
        $d = Get-SfIntakeItemDecision -Path $c.Path -Name $c.Name -File $Read[$c.Path] -Issues $Issues -Sources $Sources
        if ($d.Action -eq 'not-known') { $notKnown.Add($d.Reason) }
        elseif ($d.Action -eq 'make') { $makes.Add([pscustomobject]@{ Path = $c.Path; Id = $d.Id; Ticket = $d.Ticket }) }
    }
    # One reason for each item ID that two files have.
    $sameIdWords = [ordered]@{}
    foreach ($m in $makes) {
        $sameId = [System.Collections.Generic.List[string]]::new()
        $doubt = $null
        foreach ($other in @($Candidates)) {
            if ($other.Path -ceq $m.Path -or $other.Name -isnot [string] -or -not (Test-SfItemFileName -Name $other.Name -Id $m.Id)) { continue }
            $seen = if ($Read.Contains($other.Path)) { $Read } elseif ($Extra.Contains($other.Path)) { $Extra } else { $null }
            if ($null -eq $seen) {
                if (-not $doubt) { $doubt = "Not known: the item file $($other.Path) can have the item ID $($m.Id) of $($m.Path), and this run did not read it." }
                continue
            }
            $otherId = Get-SfIntakeFileId -File $seen[$other.Path]
            if ($null -eq $otherId) {
                if (-not $doubt) { $doubt = "Not known: the item file $($other.Path) can have the item ID $($m.Id) of $($m.Path), and the coordinator could not read its item ID." }
                continue
            }
            if ($otherId -ceq $m.Id) { $sameId.Add($other.Path) }
        }
        if ($sameId.Count) {
            if (-not $sameIdWords.Contains($m.Id)) {
                $all = @(@($m.Path) + @($sameId) | Sort-Object -Unique -CaseSensitive)
                $list = if ($all.Count -eq 2) { $all -join ' and ' } else { (@($all[0..($all.Count - 2)]) -join ', ') + ' and ' + $all[-1] }
                $sameIdWords[$m.Id] = "Not known: the item files $list have one item ID $($m.Id)."
            }
            continue
        }
        if ($doubt) { $notKnown.Add($doubt); continue }
        $writes.Add([pscustomobject]@{ Do = 'make'; Path = $m.Path; Issue = $null; Ticket = $m.Ticket })
    }
    foreach ($w in $sameIdWords.Values) { $notKnown.Add($w) }
    [pscustomobject]@{ Writes = $writes.ToArray(); NotKnown = $notKnown.ToArray() }
}

function Invoke-SfCoordinatorIntake {
    <#
    .SYNOPSIS
        Intake for one coordinator run: one job ticket for each OPEN item file
        with none. Returns one line for the run's summary. Never throws.
    .DESCRIPTION
        -Context: Repository, Lock (comments or none), LockIssue, Sources
        (the coordinator's trusted sources), Limits and Started, as
        Invoke-SfCoordinatorRun builds it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context)
    $repo = $Context.Repository
    $limits = Get-SfIntakeLimits
    $sources = @($Context.Sources)
    $noLock = ($Context.Contains('Lock') -and $Context.Lock -ceq 'none')
    $nothing = ' It made no job ticket.'
    # Kept outside the try: an error after a write still names the write,
    # and releases the lock (review of SF-INTAKE-1, note 1).
    $made = [System.Collections.Generic.List[string]]::new()
    $acted = 0
    # A write whose result is Not known (no answer, a 5xx, no number): the
    # summary never says that no job ticket was made (re-check of SF-INTAKE-1).
    $unsure = 0
    $claimId = [long]0
    try {
        # ---- 1. the reads, with no lock ----
        try {
            $branch = Read-SfCoordinatorDefaultBranch -Repository $repo
            $folder = Read-SfIntakeBacklogFolder -Repository $repo -Ref $branch
        }
        catch { return "Intake: Not known: the coordinator could not read the folder docs/backlog.$nothing" }
        if (-not $folder['found']) { return "Intake: The target has no folder docs/backlog on its default branch.$nothing" }
        if (@($folder['entries']).Count -ge $limits.FolderLimit) {
            return "Intake: Not known: the folder docs/backlog has $($limits.FolderLimit) entries or more, and GitHub lists at most $($limits.FolderLimit).$nothing"
        }
        try { $issues = Read-SfIntakeIssues -Repository $repo }
        catch { return "Intake: Not known: the coordinator could not read the issues of the target.$nothing" }
        $candidates = @(Get-SfIntakeCandidates -Entries @($folder['entries']) -Issues $issues -Sources $sources)

        # The item files to read: at most MaxItemReads, from a start that
        # moves with the hour, so each file is reached (Get-SfSweepOrder).
        $toRead = @($candidates | Where-Object { $_.Action -eq 'read' })
        $left = 0
        if ($toRead.Count -gt $limits.MaxItemReads) {
            $hour = [long][Math]::Floor(([DateTimeOffset]$Context.Started).ToUnixTimeSeconds() / 3600)
            $order = @(Get-SfSweepOrder -Jobs ([long[]](0..($toRead.Count - 1))) -Hour $hour -Stride $limits.MaxItemReads)
            $left = $toRead.Count - $limits.MaxItemReads
            $toRead = @($order | Select-Object -First $limits.MaxItemReads | ForEach-Object { $toRead[$_] })
        }
        $read = @{}
        foreach ($c in $toRead) {
            try { $read[$c.Path] = Get-SfMergeProofFile -Repository $repo -FilePath $c.Path -Ref $branch }
            catch { $read[$c.Path] = $null }
        }
        # The other files that can have the ID of an OPEN file read: two
        # files with one ID get no job ticket (Get-SfIntakeWork).
        $extra = @{}
        foreach ($suspect in @(Get-SfIntakeSuspectPaths -Candidates $candidates -Read $read)) {
            try { $extra[$suspect] = Get-SfMergeProofFile -Repository $repo -FilePath $suspect -Ref $branch }
            catch { $extra[$suspect] = $null }
        }
        $work = Get-SfIntakeWork -Candidates $candidates -Read $read -Extra $extra -Issues $issues -Sources $sources
        # The files not read are not all waiting: a DONE file with no job
        # ticket is read again by a later run, and gets none.
        $leftWords = if ($left -gt 0) { "This run did not read $left item files that no job ticket names. A later run reads them." }
        $tail = @($work.NotKnown) + @($leftWords)

        # ---- 2. nothing to write: no claim ----
        if (-not @($work.Writes).Count) {
            $head = 'Intake: No item file needs a job ticket.'
            return (@($head) + $tail) -join ' '
        }

        # ---- 3. the lock, and a fresh read under it ----
        if (-not $noLock) {
            $lock = Enter-SfIntakeLock -Context $Context
            if (-not $lock.Held) { return (@("Intake: $($lock.Words)") + $tail) -join ' ' }
            $claimId = $lock.ClaimId
            try { $issues = Read-SfIntakeIssues -Repository $repo }
            catch {
                $outWords = "Intake: Not known: the coordinator could not read the issues of the target.$nothing"
                return (@($outWords, (Exit-SfIntakeLock -Context $Context -ClaimId $claimId)) | Where-Object { $_ }) -join ' '
            }
            $candidates = @(Get-SfIntakeCandidates -Entries @($folder['entries']) -Issues $issues -Sources $sources)
            $work = Get-SfIntakeWork -Candidates $candidates -Read $read -Extra $extra -Issues $issues -Sources $sources
            $tail = @($work.NotKnown) + @($leftWords)
        }

        # ---- 4. the writes ----
        $stop = $null
        foreach ($w in @($work.Writes)) {
            if (((Get-SfCoordinatorClock) - [DateTimeOffset]$Context.Started).TotalSeconds -ge $Context.Limits.RunBudgetSeconds) {
                $stop = 'The run reached its time limit. The next run goes on.'
                break
            }
            if (-not $noLock) {
                $again = Read-SfCoordinatorLock -Context $Context -Job ([long]$Context.LockIssue) -ClaimId $claimId
                if ($again.Result -ne 'held') { $stop = Get-SfIntakeLockWords -Lock $again; break }
            }
            if ($w.Do -eq 'repair') {
                try {
                    Set-SfCoordinatorLabels -Repository $repo -Issue $w.Issue -Add @('factory:to-sort')
                    $acted++
                    $made.Add("It added the label factory:to-sort to job ticket #$($w.Issue) for $($w.Path).")
                }
                catch { $made.Add("It could not add the label factory:to-sort to job ticket #$($w.Issue) for $($w.Path). The next run tries again.") }
                continue
            }
            try { $issue = New-SfIntakeJobTicket -Repository $repo -Title $w.Ticket['title'] -Body $w.Ticket['body'] -Labels @($w.Ticket['labels']) }
            catch {
                # Only a 4xx answer is a refusal (Invoke-SfGitHubRest says
                # "GitHub answered HTTP <code>"), as for the pull request in
                # Invoke-SfCoordinatorJob. After no answer, a 5xx or an answer
                # with no number, GitHub can have made the issue: Not known
                # (review of SF-INTAKE-1, finding 4; hard rule 13).
                $postError = $_.Exception.Message
                if ($postError -cmatch '^GitHub answered HTTP 4[0-9][0-9] ') { $made.Add("GitHub refused the call that makes the job ticket for $($w.Path): $postError The next run tries again.") }
                else { $unsure++; $made.Add("Not known: GitHub can have made the job ticket for $($w.Path): $postError The next run reads the issues before it acts again.") }
                continue
            }
            $number = [long]$issue['number']
            $acted++
            $made.Add("It made job ticket #$number for $($w.Path).")
            # GitHub drops the labels of a new issue for a user with no push
            # access: the one label writer adds them.
            $missing = @(@($w.Ticket['labels']) | Where-Object { (Get-SfAppLabelName -Issue $issue) -cnotcontains $_ })
            if ($missing.Count) {
                try { Set-SfCoordinatorLabels -Repository $repo -Issue $number -Add $missing }
                catch { $made.Add("It could not add the label factory:to-sort to job ticket #$number. The next run tries again.") }
            }
        }

        # ---- 5. the release ----
        $release = if ($noLock) { $null } else { Exit-SfIntakeLock -Context $Context -ClaimId $claimId }
        $first = if ($acted -or $unsure) { 'Intake:' } else { 'Intake: It made no job ticket.' }
        return (@($first) + @($made) + @($stop) + $tail + @($release) | Where-Object { $_ }) -join ' '
    }
    catch {
        $release = $null
        if ($claimId -ne 0) {
            try { $release = Exit-SfIntakeLock -Context $Context -ClaimId $claimId }
            catch { $release = 'It could not post the release of the intake lock: its claim is stale after the time limit.' }
        }
        $first = if ($acted -or $unsure) { 'Intake: Not known: intake stopped with an error.' } else { "Intake: Not known: intake stopped with an error.$nothing" }
        return (@($first) + @($made) + @($release) | Where-Object { $_ }) -join ' '
    }
}

function Exit-SfIntakeLock {
    <#
        Posts the release of the intake lock when the run still holds it.
        Returns $null, or the words when it posted no release: the claim is
        then stale after the time limit, and a later run takes it over.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$ClaimId)
    $key = [long]$Context.LockIssue
    $final = Read-SfCoordinatorLock -Context $Context -Job $key -ClaimId $ClaimId
    if ($final.Result -ne 'held') { return 'It posted no release of the intake lock: its claim is stale after the time limit.' }
    try { $null = Add-SfCoordinatorComment -Repository $Context.Repository -Issue $key -Body (New-SfLockLine -Release -Job $key) }
    catch { return 'It could not post the release of the intake lock: its claim is stale after the time limit.' }
    $null
}
