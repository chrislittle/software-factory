function Invoke-SfPcWorkerRun {
    <#
    .SYNOPSIS
        One run of the part that starts the PC workers of one target: it
        starts, reads and stops the workers of the PC work types.
    .DESCRIPTION
        Design section 7, How a worker starts, the place pc
        (SF-WORKER-START-PC-1). One local scheduled task of Claude Code
        Desktop runs this command with a fixed prompt
        (Templates/pc-worker-task.prompt.md). The command is tested code. The
        model decides nothing about a job. The command makes one pass and
        ends: it is never a process that is always on.

        It is not a coordinator: it moves no job, writes no label and merges
        nothing. It writes only claims and end records with failed.

        The order, each part safe to run again (CLAUDE.md hard rule 3):
          1. read the settings file and the registry from the default branch,
             the account of gh, and the pause (design section 14.2);
          2. read every open job ticket at Building or Review, or stopped,
             and its comments, fresh. Plan each PC worker
             (Get-SfPcWorkerJobPlan): the start record counts only from a
             coordinator source, and one with its end record is not read;
          3. for a worker that the PC started (a claim older than the grace
             time): run the status script, or the stop script for a stopped
             job and for a worker past the time limit of its work type
             (design section 14.3; SF-WORKER-TIME-LIMIT-1). A worker that
             ended with no end record gets the end record failed. The command
             reads the job ticket again before it writes.
             A worker whose folder the command cannot find on this PC is Not
             known: no script runs for it, and it gets no end record, also
             past its time limit
             (Test-SfPcWorkerFolderOwner, SF-PC-WORKER-FOLDER-MOVE-1);
          4. for a new start record: check the pause, the time limit of the
             run and the shared PC limit; find what runs for the tool of the
             work type, and ask it if it is signed in, once in a run for each
             tool (a batch file, signed out or Not known: no claim,
             SF-PC-TOOL-SIGNIN-1); read the start script from the
             default branch; write the token of the claim into the worker
             folder; post the claim, wait, and read again (only the
             lowest claim starts); clone the default branch into the worker
             folder; run the start script there and read its answer:
             started          the worker runs;
             refused, failed  the command writes the end record with failed;
             already-running  nothing more;
             Not known        the command writes nothing;
          5. delete the clone, and later the folder, of each worker that
             ended, when its job ticket is closed (Invoke-SfPcFolderCleanup,
             SF-PC-WORKER-FOLDERS-1).
        The status script of a Claude Code builder names the tool calls that
        Claude Code denied (SF-PC-BUILDER-GH-DENIED-1). Its reason goes into
        the report line of the worker, cleaned, and never into an end record.
        A builder that posted its own end record has no status script any
        more. Between 3 and 4, the command reads the logs of the ended workers
        on this PC, and names their denials in one report, one time
        (Add-SfPcDenialLines, SF-PC-OWN-END-DENIALS-1).
        The worker folder (SF-PC-WORKER-PATH-1): a path of the clone that is
        too long posts no claim (Get-SfPcWorkerPathProblem), and a clone that
        fails gives git's reason in the line of the worker.
    .OUTPUTS
        An object with Report (the lines for the session of the task), and
        Started, Running, Ended and Stopped (the counts of the run). Running
        also counts a worker whose state is Not known (SF-PC-RUN-COUNT-1).
    .EXAMPLE
        (Invoke-SfPcWorkerRun -Repository contoso/target).Report
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository
    )
    $limits = Get-SfPcWorkerLimits
    $began = Get-SfCoordinatorClock
    $lines = [System.Collections.Generic.List[string]]::new()
    $count = @{ Started = 0; Running = 0; Ended = 0; Stopped = 0 }
    $finish = {
        [pscustomobject]@{
            Report  = (Get-SfPcWorkerReport -Repository $Repository -Started $count.Started -Running $count.Running -Ended $count.Ended -Stopped $count.Stopped -Lines @($lines))
            Started = $count.Started; Running = $count.Running; Ended = $count.Ended; Stopped = $count.Stopped
        }
    }
    $notKnown = {
        param([string]$why)
        $words = "Not known: $why The command started no worker and wrote nothing."
        [pscustomobject]@{ Report = [string[]]@($words); Started = 0; Running = 0; Ended = 0; Stopped = 0 }
    }

    # ---- 1. the settings file, the registry, the account of gh, the pause ----
    try { $settings = Read-SfTargetSettings -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json') }
    catch { return (& $notKnown 'the command could not read the settings file (.factory/settings.json).') }
    $sources = @(@($settings.trustedSources) | Where-Object { $_['kind'] -ceq 'coordinator' })
    if (-not $sources.Count) { return (& $notKnown 'the settings file names no coordinator source (trustedSources).') }
    $trusted = @($settings.trustedSources)
    $owners = [string[]]@($settings.owners)
    $registry = $null
    try {
        $reg = ConvertFrom-SfWorkTypeRegistry -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/work-types.json')
        if ($reg.Result -eq 'ok') { $registry = $reg.Registry }
    }
    catch { $registry = $null }
    if ($null -eq $registry) { return (& $notKnown 'the command could not read the work-type registry (.factory/work-types.json).') }
    $pcEntries = @($registry['workTypes'] | Where-Object { $_['runsOn'] -ceq 'pc' })
    try { $login = Read-SfPcWorkerLogin }
    catch { return (& $notKnown 'the command could not read the account of gh.') }
    $pause = Read-SfCoordinatorPause -Context @{ Repository = $Repository; ControlIssue = $settings.controlIssue; Owners = $owners }
    $pauseWords = $null
    if (-not ($pause.Paused -is [bool])) { $pauseWords = 'Not known: the command could not read the pause on the control issue. It starts no worker.' }
    elseif ($pause.Paused) { $pauseWords = 'The factory is paused. The command starts no worker.' }

    # ---- 2. the job tickets, read fresh ----
    # A boundary list comes back as one object: a plain assignment keeps it a list.
    try { $open = Read-SfCoordinatorOpenIssues -Repository $Repository }
    catch { return (& $notKnown 'the command could not read the open issues.') }
    $skip = @(if ($null -ne $settings.coordinator.lockIssue) { [long]$settings.coordinator.lockIssue }) + @(if ($null -ne $settings.controlIssue) { [long]$settings.controlIssue })
    $jobs = @(@($open) | Where-Object {
            (Test-SfAppJobIssue -Issue $_) -and $_['state'] -ceq 'open' -and $skip -notcontains [long]$_['number'] -and
            (Test-SfPcWorkerJobLabels -Labels ([string[]](Get-SfAppLabelName -Issue $_)))
        } | Sort-Object { [long]$_['number'] })
    $plans = [System.Collections.Generic.List[object]]::new()
    $runningOf = @{}
    $allRead = $true
    foreach ($issue in $jobs) {
        $job = [long]$issue['number']
        $comments = $null
        try { $comments = Read-SfCoordinatorComments -Repository $Repository -Issue $job } catch { $comments = $null }
        if ($null -eq $comments) {
            $allRead = $false
            $lines.Add("Issue ${job}: Not known: the command could not read its comments.")
            continue
        }
        $plan = Get-SfPcWorkerJobPlan -Issue $issue -Comments @($comments) -Entries $pcEntries -CoordinatorSources $sources -TrustedSources $trusted `
            -Owners $owners -Login $login -Now (Get-SfCoordinatorClock) -GraceSeconds $limits.ClaimGraceSeconds
        if (-not $plan.Known) {
            $allRead = $false
            $lines.Add("Issue ${job}: Not known: the command could not read the state of its workers.")
            continue
        }
        foreach ($item in $plan.Items) { $plans.Add([pscustomobject]@{ Job = $job; Item = $item }) }
        # A builder on a type that is no PC builder in the registry can still
        # use a place of the shared limit (SF-REGISTRY-REMOVE-1).
        foreach ($type in $plan.OtherBuilders) { $runningOf[$type] = 1 + $(if ($runningOf.ContainsKey($type)) { $runningOf[$type] } else { 0 }) }
    }

    # The PC builders that run now, by work type: each worker with a claim.
    foreach ($p2 in $plans) {
        if ($p2.Item.Claimed -and [string]$p2.Item.Worker['kind'] -ceq 'builder') {
            $key = [string]$p2.Item.Entry['key']
            $runningOf[$key] = 1 + $(if ($runningOf.ContainsKey($key)) { $runningOf[$key] } else { 0 })
        }
    }
    $lineOf = { param($job, $worker) "Issue $job, $(Get-SfPcWorkerKindWord -Kind ([string]$worker['kind'])), round $($worker['round'])" }
    $root = $null
    try { $root = Get-SfPcWorkerRoot } catch { return (& $notKnown $_.Exception.Message.Replace('Not known: ', '')) }
    $moduleManifest = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' 'SoftwareFactory.psd1'))
    $scriptEnv = @{ SF_MODULE_PATH = $moduleManifest }

    # Why the command runs the stop script of a worker, for its line.
    $stopWhy = { param($item) if ($item.Action -ceq 'past-limit') { "the worker is past its time limit of $($item.Limit.Minutes) minutes." } else { 'the job is stopped.' } }

    # Runs one script of a worker in its folder, and reads its answer.
    $runScript = {
        param($job, $item, [string]$name)
        $worker = $item.Worker
        $folder = Get-SfPcWorkerFolder -Root $root -Repository $Repository -Job $job -Worker $worker
        # A folder that is missing, or not this worker's, says nothing of the
        # worker. The words name the causes that are known. The command makes no
        # folder here: an empty one reads as "no worker started"
        # (SF-PC-WORKER-FOLDER-MOVE-1).
        if (-not (Test-SfPcWorkerFolderOwner -Folder $folder -StartRecordId ([long]$worker['id']) -Claim $item.Claim)) {
            $words = 'Not known: no folder on this PC shows that it is the folder of this worker. Possible causes: something moved or deleted the folder, or the command cannot read it. Or another PC started the worker, or an older factory version stopped just after its claim. The worker can still run and push.'
            $did = 'The command wrote no end record.'
            if ($name -ceq 'stop') { $words = "$(& $stopWhy $item) $words"; $did = 'The command stopped nothing and wrote no end record.' }
            return [pscustomobject]@{ Answer = $null; Reason = "$words $did $(Get-SfPcWorkerEndByHandWords -Job $job -Worker $worker)" }
        }
        $path = [string]$item.Entry['scripts'][$name]
        if (-not (Test-SfWorkerScriptPath -Path $path)) { return [pscustomobject]@{ Answer = $null; Reason = "Not known: the $name script of the work type $($item.Entry['name']) ($path) is not a .ps1 file under .factory/." } }
        try { $text = Read-SfCoordinatorTargetFile -Repository $Repository -Path $path }
        catch { return [pscustomobject]@{ Answer = $null; Reason = "Not known: the command could not read the $name script ($path) from the default branch." } }
        try { $inputJson = New-SfWorkerScriptInput -ScriptName $name -Repository $Repository -Job $job -StartRecord $worker }
        catch { return [pscustomobject]@{ Answer = $null; Reason = $_.Exception.Message } }
        try { $ran = Invoke-SfWorkerScript -ScriptText $text -InputJson $inputJson -TimeoutSeconds $limits.ScriptSeconds -WorkingDirectory $folder -Environment $scriptEnv }
        catch { return [pscustomobject]@{ Answer = $null; Reason = "Not known: the command could not run the $name script." } }
        $read = ConvertFrom-SfWorkerScriptResult -Json $ran.Json -ExitCode $ran.ExitCode -InputJson $inputJson
        if ($read.Result -cne 'ok') { return [pscustomobject]@{ Answer = $null; Reason = $read.Reason } }
        [pscustomobject]@{ Answer = [string]$read.Document['result']; Reason = [string]$read.Document['reason'] }
    }
    # Writes the end record with failed, after a fresh read shows that the
    # worker still has none. Returns 'written', 'ended' (an end record came)
    # or 'not-known'.
    $endFailed = {
        param($job, $item, [string]$why)
        $worker = $item.Worker
        try { $now = Read-SfCoordinatorComments -Repository $Repository -Issue $job } catch { return 'not-known' }
        $again = Get-SfJobWorkers -Comments @($now) -CoordinatorSources $sources -TrustedSources $trusted -Owners $owners
        if (-not $again.Known) { return 'not-known' }
        $same = @($again.Workers | Where-Object { [long]$_['id'] -eq [long]$worker['id'] })
        if ($same.Count -ne 1) { return 'not-known' }
        if ($same[0]['state'] -cne 'running') { return 'ended' }
        $body = (New-SfWorkerEndLine -Kind ([string]$worker['kind']) -Round ([int]$worker['round']) -StartCommit ([string]$worker['startCommit']) -Result failed) + "`n`n$why`n"
        try { $null = Add-SfCoordinatorComment -Repository $Repository -Issue $job -Body $body } catch { return 'not-known' }
        'written'
    }

    # ---- 3. the workers that the PC started ----
    foreach ($p2 in @($plans | Where-Object { $_.Item.Action -cin 'status', 'stop', 'past-limit', 'starting' })) {
        $job = $p2.Job
        $item = $p2.Item
        $head = & $lineOf $job $item.Worker
        $kindWord = Get-SfPcWorkerKindWord -Kind ([string]$item.Worker['kind'])
        $isBuilder = [string]$item.Worker['kind'] -ceq 'builder'
        $key = [string]$item.Entry['key']
        if ($item.Action -ceq 'starting') { $count.Running++; $lines.Add("${head}: $($item.Reason)"); continue }
        if (-not (Test-SfPcRunHasTime -Elapsed ((Get-SfCoordinatorClock) - $began).TotalSeconds -Step script)) {
            $count.Running++
            $lines.Add("${head}: The run reached its time limit. The next run reads the worker.")
            continue
        }
        # A worker past its time limit gets the stop script too. It counts as
        # running until that script answered that it is gone, so the PC limit
        # never starts a builder in the place of one that still runs.
        $ran = & $runScript $job $item $(if ($item.Action -ceq 'status') { 'status' } else { 'stop' })
        if ($null -eq $ran.Answer) { $count.Running++; $lines.Add("${head}: $($ran.Reason)"); continue }
        # Every reason that a status or stop script wrote is text from a
        # script: each line below cleans it (ConvertTo-SfPcToolText), so it
        # stays one line of data (review finding of 2026-12-08). The reason
        # above, with no answer, is the factory's own words.
        if ($item.Action -ceq 'status') {
            if ($ran.Answer -ceq 'running') { $count.Running++; $lines.Add("${head}: the worker runs."); continue }
            if ($ran.Answer -cnotin 'finished', 'failed', 'not-running') { $count.Running++; $lines.Add("${head}: Not known: the status script answered $($ran.Answer). $(ConvertTo-SfPcToolText -Text $ran.Reason -MaxChars 1000 -KeepQuotes)"); continue }
            $done = & $endFailed $job $item "The $kindWord on the PC ended with no end record. Its status script answered $($ran.Answer)."
        }
        elseif ($item.Action -ceq 'past-limit') {
            if ($ran.Answer -cnotin 'stopped', 'not-running') { $count.Running++; $lines.Add("${head}: the worker is past its time limit of $($item.Limit.Minutes) minutes. The stop script answered $($ran.Answer). $(ConvertTo-SfPcToolText -Text $ran.Reason -MaxChars 1000 -KeepQuotes)"); continue }
            $done = & $endFailed $job $item "$($item.Limit.Reason) The stop script of the $kindWord answered $($ran.Answer)."
        }
        else {
            if ($ran.Answer -cnotin 'stopped', 'not-running') { $count.Running++; $lines.Add("${head}: the job is stopped. The stop script answered $($ran.Answer). $(ConvertTo-SfPcToolText -Text $ran.Reason -MaxChars 1000 -KeepQuotes)"); continue }
            $done = & $endFailed $job $item "The job is stopped. The stop script of the $kindWord answered $($ran.Answer)."
        }
        # The reason of the status script goes into the report line only, never
        # into the end record: it can name a command that Claude Code denied
        # (SF-PC-BUILDER-GH-DENIED-1). It is text from a script on the default
        # branch: the line shows it, cleaned, and never obeys it. The schema
        # holds a reason to 1000 characters.
        $said = ''
        if ($item.Action -ceq 'status' -and $ran.Reason) { $said = " The status script said: $(ConvertTo-SfPcToolText -Text $ran.Reason -MaxChars 1000 -KeepQuotes)" }
        switch ($done) {
            'written' {
                if ($item.Action -cin 'stop', 'past-limit') { $count.Stopped++; $lines.Add("${head}: $(& $stopWhy $item) $(if ($ran.Answer -ceq 'stopped') { 'The command stopped the worker and wrote' } else { 'The command found no worker process that runs. It wrote' }) the end record with failed.") }
                else { $count.Ended++; $lines.Add("${head}: the worker ended with no end record. The command wrote the end record with failed.$said") }
                if ($isBuilder -and $runningOf.ContainsKey($key)) { $runningOf[$key]-- }
            }
            'ended' {
                $count.Ended++
                $lines.Add("${head}: the worker wrote its end record.$said")
                if ($isBuilder -and $runningOf.ContainsKey($key)) { $runningOf[$key]-- }
            }
            default { $count.Running++; $lines.Add("${head}: Not known: the command could not write the end record.") }
        }
    }

    # ---- the denied commands of the workers that ended (SF-PC-OWN-END-DENIALS-1) ----
    $statusRead = @($plans | Where-Object { $_.Item.Action -ceq 'status' } | ForEach-Object {
            [pscustomobject]@{ Head = (& $lineOf $_.Job $_.Item.Worker); Folder = (Get-SfPcWorkerFolder -Root $root -Repository $Repository -Job $_.Job -Worker $_.Item.Worker); StartRecordId = [long]$_.Item.Worker['id'] }
        })
    $denialMarks = @(Add-SfPcDenialLines -Root $root -Repository $Repository -Registry $registry -Lines $lines -Workers $statusRead -Began $began)

    # ---- 4. the new start records ----
    $claims = 0
    $toolSignIn = @{}
    $toolProgram = @{}
    foreach ($p2 in @($plans | Where-Object { $_.Item.Action -cin 'start', 'untrusted', 'nothing' })) {
        $job = $p2.Job
        $item = $p2.Item
        $worker = $item.Worker
        $entry = $item.Entry
        $head = & $lineOf $job $worker
        if ($item.Action -cne 'start') { $lines.Add("${head}: $($item.Reason)"); continue }
        if ($pauseWords) { $lines.Add("${head}: $pauseWords"); continue }
        if (-not (Test-SfPcRunHasTime -Elapsed ((Get-SfCoordinatorClock) - $began).TotalSeconds -Step start)) {
            $lines.Add("${head}: The run reached its time limit. The worker waits for the next run.")
            continue
        }
        if ($claims -ge $limits.MaxClaims) {
            $lines.Add("${head}: The run posted $($limits.MaxClaims) claims, its limit. The worker waits for the next run.")
            continue
        }
        if ([string]$worker['kind'] -ceq 'builder') {
            if (-not $allRead) {
                $lines.Add("${head}: Not known: the command could not read every job ticket, so it cannot count the PC builders. It starts no builder.")
                continue
            }
            $room = Get-SfWorkTypeRoom -Registry $registry -Entry $entry -Running $runningOf
            if ($room.Result -ceq 'full') {
                $lines.Add("${head}: The limit is $($entry['limit']['max']) PC builders, and $($room.InUseText) run. The worker waits for the next run.")
                continue
            }
            if ($room.Result -cne 'room') {
                $lines.Add("${head}: Not known: builders run on a work type that is not a builder in the registry. The free places of the shared limit are not known. Put the work type back and set it to off, or let those builders finish. The command starts no builder.")
                continue
            }
        }
        # What runs for the work type's tool, before any write: found once in
        # a run for each tool. A batch file cuts the brief, and a function,
        # an alias or nothing found cannot start a worker (SF-PC-TOOL-SIGNIN-1,
        # review round 3). The start script refuses them too, but only after
        # the claim and the clone.
        $readNow = $false
        $programName = Get-SfPcWorkerProgramName -Entry $entry
        if ($programName) {
            if (-not $toolProgram.ContainsKey($programName)) {
                $programKind = 'not-known'
                try { $programKind = [string](Resolve-SfPcToolProgram -Name $programName).Kind } catch { $programKind = 'not-known' }
                if ($programKind -cnotin 'program', 'script', 'batch') { $programKind = 'not-known' }
                $toolProgram[$programName] = $programKind
                $readNow = $true
            }
            if ($toolProgram[$programName] -cnotin 'program', 'script') { $lines.Add("${head}: $(Get-SfPcToolProgramLine -Name $programName -State $toolProgram[$programName] -Kind (Get-SfPcWorkerKindWord -Kind ([string]$worker['kind'])))"); continue }
        }
        # The sign-in of the work type's tool, before any write: asked once in
        # a run for each tool (SF-PC-TOOL-SIGNIN-1).
        $tool = Get-SfPcWorkerTool -Entry $entry
        if ($tool) {
            if (-not $toolSignIn.ContainsKey($tool)) {
                $signInRead = $null
                try { $signInRead = Read-SfPcToolSignIn -Tool $tool } catch { $signInRead = $null }
                $toolSignIn[$tool] = ConvertFrom-SfPcToolSignIn -Read $signInRead
                $readNow = $true
            }
            if ($toolSignIn[$tool] -cne 'signed-in') { $lines.Add("${head}: $(Get-SfPcToolSignInLine -Tool $tool -State $toolSignIn[$tool] -Kind (Get-SfPcWorkerKindWord -Kind ([string]$worker['kind'])))"); continue }
        }
        # The read can take up to 35 seconds: check the time of the run again.
        if ($readNow -and -not (Test-SfPcRunHasTime -Elapsed ((Get-SfCoordinatorClock) - $began).TotalSeconds -Step start)) {
            $lines.Add("${head}: The run reached its time limit. The worker waits for the next run.")
            continue
        }
        # Everything the start needs, before any write.
        try { $inputJson = New-SfWorkerScriptInput -ScriptName start -Repository $Repository -Job $job -StartRecord $worker }
        catch { $lines.Add("${head}: $($_.Exception.Message)"); continue }
        $scriptPath = [string]$entry['scripts']['start']
        if (-not (Test-SfWorkerScriptPath -Path $scriptPath)) { $lines.Add("${head}: the start script of the work type $($entry['name']) ($scriptPath) is not a .ps1 file under .factory/."); continue }
        try { $scriptText = Read-SfCoordinatorTargetFile -Repository $Repository -Path $scriptPath }
        catch { $lines.Add("${head}: Not known: the command could not read the start script ($scriptPath) from the default branch."); continue }
        try { $branch = Read-SfCoordinatorDefaultBranch -Repository $Repository }
        catch { $lines.Add("${head}: Not known: the command could not read the default branch."); continue }
        # A worker folder that git cannot clone into posts no claim (SF-PC-WORKER-PATH-1).
        try { $folder = Get-SfPcWorkerFolder -Root $root -Repository $Repository -Job $job -Worker $worker }
        catch { $lines.Add("${head}: Not known: $($_.Exception.Message)"); continue }
        $pathProblem = Get-SfPcWorkerPathProblem -Folder $folder
        if ($pathProblem) { $lines.Add("${head}: $pathProblem"); continue }

        # The token of the claim goes into the worker folder first: a run that
        # stops after its claim leaves the proof that this PC posted it
        # (SF-PC-WORKER-FOLDER-MOVE-1).
        $token = New-SfLockToken
        # A folder behind a link posts no claim: the move and the clone would
        # act where the link points. Nor does a folder whose earlier worker
        # can still run (SF-PC-WORKER-FOLDERS-1).
        try { $stay = Write-SfPcWorkerClaimFile -Root $root -Folder $folder -Repository $Repository -Job $job -Worker $worker -Token $token }
        catch { $lines.Add("${head}: Not known: the command could not write to the worker folder. It posted no claim."); continue }
        if ($stay) { $lines.Add("${head}: $stay The command posted no claim."); continue }

        # The claim: two runs at once start one worker.
        $claims++
        try {
            $posted = Add-SfCoordinatorComment -Repository $Repository -Issue $job -Body (New-SfWorkerClaimLine -Worker $worker -Token $token)
            $claimId = [long]$posted['id']
        }
        catch { $lines.Add("${head}: Not known: the command could not post its claim."); continue }
        Wait-SfCoordinatorSeconds -Seconds (Get-SfCoordinatorLimits).ClaimWaitSeconds
        $after = $null
        try { $after = Read-SfCoordinatorComments -Repository $Repository -Issue $job } catch { $after = $null }
        $issueNow = $null
        try { $issueNow = Read-SfCoordinatorIssue -Repository $Repository -Issue $job } catch { $issueNow = $null }
        if ($null -eq $after -or $issueNow -isnot [System.Collections.IDictionary]) { $lines.Add("${head}: Not known: the command could not read the job ticket after its claim."); continue }
        $again = Get-SfPcWorkerJobPlan -Issue $issueNow -Comments @($after) -Entries $pcEntries -CoordinatorSources $sources -TrustedSources $trusted `
            -Owners $owners -Login $login -Now (Get-SfCoordinatorClock) -GraceSeconds $limits.ClaimGraceSeconds
        $same = @($again.Items | Where-Object { [long]$_.Worker['id'] -eq [long]$worker['id'] })
        if (-not $again.Known -or $same.Count -ne 1) { $lines.Add("${head}: Not known: the start record changed while the command waited."); continue }
        if ($null -eq $same[0].Claim) { $lines.Add("${head}: Not known: GitHub did not list the claim of this run."); continue }
        if ([long]$same[0].Claim['id'] -ne $claimId) { $lines.Add("${head}: Another run claimed this worker first."); continue }
        if ($same[0].Action -ceq 'stop') { $lines.Add("${head}: The job is stopped. The command starts no worker."); continue }
        if ($same[0].Limit.State -cne 'inside') { $lines.Add("${head}: $($same[0].Limit.Reason) The command starts no $(Get-SfPcWorkerKindWord -Kind ([string]$worker['kind'])) for this start record."); continue }

        # The worker folder (computed before the claim), with the full names
        # of the worker and a new clone of the default branch. What an earlier
        # start left moves aside, and the file of the claim stays.
        try {
            $stay = New-SfPcWorkerFolder -Root $root -Folder $folder -Repository $Repository -Job $job -Worker $worker -Token $token
            if ($stay) { $lines.Add("${head}: $stay The command moved nothing and wrote no end record."); continue }
        }
        catch {
            $lines.Add("${head}: Not known: the command could not make the worker folder. It wrote no end record. A later run reads the worker.")
            continue
        }
        try { Copy-SfPcRepository -Repository $Repository -Branch $branch -Destination (Join-Path $folder 'clone') -TimeoutSeconds $limits.CloneSeconds }
        catch {
            # The text of git is shown, never obeyed (Get-SfPcCloneFailureWords).
            $lines.Add("${head}: Not known: the command could not clone the default branch. $(Get-SfPcCloneFailureWords -Data $_.Exception.Data) It wrote no end record. The next run reads that the worker does not run.")
            continue
        }
        # The id of the start record that this run checked by its author: the
        # worker reads only that comment (Write-SfPcStartRecordFile says why
        # it is a file).
        try { Write-SfPcStartRecordFile -Folder $folder -Job $job -StartRecordId ([long]$worker['id']) }
        catch {
            $lines.Add("${head}: Not known: the command could not write the start record file. It wrote no end record. The next run reads that the worker does not run.")
            continue
        }
        # The clone can take minutes: read the labels again just before the
        # start, so that a job stopped meanwhile starts no worker.
        $labelsNow = $null
        try { $labelsNow = Read-SfCoordinatorIssue -Repository $Repository -Issue $job } catch { $labelsNow = $null }
        if ($labelsNow -isnot [System.Collections.IDictionary]) { $lines.Add("${head}: Not known: the command could not read the job ticket before the start. It wrote no end record. The next run reads that the worker does not run."); continue }
        if ([string[]](Get-SfAppLabelName -Issue $labelsNow) -ccontains 'factory:stopped') { $lines.Add("${head}: The job is stopped. The command starts no worker."); continue }
        if ([string]$worker['kind'] -ceq 'builder') { $runningOf[[string]$entry['key']] = 1 + $(if ($runningOf.ContainsKey([string]$entry['key'])) { $runningOf[[string]$entry['key']] } else { 0 }) }

        # The start script.
        $kindWord = Get-SfPcWorkerKindWord -Kind ([string]$worker['kind'])
        try { $ran = Invoke-SfWorkerScript -ScriptText $scriptText -InputJson $inputJson -TimeoutSeconds $limits.ScriptSeconds -WorkingDirectory $folder -Environment $scriptEnv }
        catch { $lines.Add("${head}: Not known: the command could not run the start script. It wrote no end record."); continue }
        $read = ConvertFrom-SfWorkerScriptResult -Json $ran.Json -ExitCode $ran.ExitCode -InputJson $inputJson
        if ($read.Result -cne 'ok') { $lines.Add("${head}: $($read.Reason) The command wrote no end record."); continue }
        $answerWord = [string]$read.Document['result']
        switch -CaseSensitive ($answerWord) {
            'started' { $count.Started++; $lines.Add("${head}: the command started the worker.") }
            'already-running' { $count.Running++; $lines.Add("${head}: a worker of this kind, round and start commit runs already.") }
            { $_ -cin 'refused', 'failed' } {
                if ([string]$worker['kind'] -ceq 'builder') { $runningOf[[string]$entry['key']]-- }
                # The reason is text from a script: it is shown, never obeyed.
                $endBody = (New-SfWorkerEndLine -Kind ([string]$worker['kind']) -Round ([int]$worker['round']) -StartCommit ([string]$worker['startCommit']) -Result failed) +
                    "`n`nThe start script of the $kindWord answered $answerWord. Its reason: $([string]$read.Document['reason'])`n"
                try {
                    $null = Add-SfCoordinatorComment -Repository $Repository -Issue $job -Body $endBody
                    $count.Ended++
                    $lines.Add("${head}: the start script answered $answerWord. The command wrote the end record with failed.")
                }
                catch { $lines.Add("${head}: the start script answered $answerWord. Not known: the command could not write the end record.") }
            }
            default { $lines.Add("${head}: Not known: the start script could not tell if the worker started. The command wrote no end record.") }
        }
    }

    # ---- 5. the folders of the workers that ended ----
    # Before the marks of this run: only a mark of an earlier run lets a log go.
    $openJobs = [long[]]@(@($open) | Where-Object { $_ -is [System.Collections.IDictionary] } | ForEach-Object { $_['number'] })
    foreach ($line in @(Invoke-SfPcFolderCleanup -Root $root -Repository $Repository -OpenJobs $openJobs -Registry $registry -TrustedSources $trusted -Owners $owners -Began $began)) { $lines.Add($line) }

    # The last act: a run that stops before it leaves no mark, so the next run
    # shows the denied commands again.
    $lines = @(Complete-SfPcDenialLines -Root $root -Lines $lines -Pending $denialMarks)
    & $finish
}
