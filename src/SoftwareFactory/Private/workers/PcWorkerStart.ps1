# The rules of a worker start on the owner's PC (design section 7, How a
# worker starts, the place pc; SF-WORKER-START-PC-1).
#
# One local scheduled task of Claude Code Desktop runs the command
# Invoke-SfPcWorkerRun on the PC (SF-PC-WORKERS-DECISION-1). The command
# decides with the functions here. The model decides nothing about a job.
#
# THE RULES
# - Only a start record from a coordinator source of the settings file
#   counts (Get-SfJobWorkers, Test-SfTrustedCommentAuthor): anybody can
#   comment on a job ticket.
# - A start record with its end record starts nothing.
# - The command posts a claim before each start, as a cloud run does
#   (Get-SfWorkerClaims, the one claim reader). The claim is also the record
#   that the PC took the start record: a worker with a claim that counts is a
#   worker that the PC started, or is starting.
# - A claim younger than the grace time is a worker that can still be
#   starting: the command reads no status for it. After the grace time, the
#   status script says whether the worker runs. A worker that ended with no
#   end record gets the end record failed, written by the command.
# - The command posts as the account of gh, with no GitHub App. It claims a
#   worker only when the settings file lets that account end a worker of that
#   kind (Test-SfWorkerEndAuthor). Otherwise its claims and its end records
#   would count for nothing, and each run would claim again.
# - One PC for each target. The command knows this PC only: a worker whose
#   claim another PC won is Not known here (SF-PC-WORKER-TWO-PCS-1).
#
# Pure: no call leaves the process.

function Get-SfPcWorkerLimits {
    <#
        The fixed limits of one run of the command on the PC.
        - TaskSeconds: the time that the fixed prompt gives the command (10
          minutes). Each step of the run starts only when its own limit
          still fits inside it, with MarginSeconds to spare.
        - ScriptSeconds: the time limit of one script (Invoke-SfWorkerScript).
        - CloneSeconds: the time limit of one clone (Copy-SfPcRepository).
        - A start needs the claim wait of the coordinator, one clone and one
          start script; a status or a stop needs one script
          (Test-SfPcRunHasTime).
        - ClaimGraceSeconds: a claim younger than this is a worker that can
          still be starting. It is longer than one whole run, so a run never
          reads the status of a worker that another run is still starting.
        - MaxClaims: the claims that one run posts. Each start posts one.
        - ClonePathChars: the longest path of a clone that the command
          claims a worker for (Get-SfPcWorkerPathProblem).
        - MaxFolders: the worker folders whose job ticket one run reads for
          the clean-up. FolderSeconds: the time that must be left for one
          folder. FolderDays: the days that the log of a worker stays
          (Invoke-SfPcFolderCleanup).
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ TaskSeconds = 600; MarginSeconds = 30; ScriptSeconds = 120; CloneSeconds = 180; ClaimGraceSeconds = 900; MaxClaims = 8; ClonePathChars = 160; MaxFolders = 10; FolderSeconds = 60; FolderDays = 14 }
}

function Test-SfPcRunHasTime {
    <#
        True when one more step fits in the time of the run: -Elapsed seconds
        since the run began, and -Step 'start' (claim wait, clone, start
        script), 'script' (one status or stop script) or 'folder' (the
        clean-up of one worker folder).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][double]$Elapsed, [Parameter(Mandatory)][ValidateSet('start', 'script', 'folder')][string]$Step)
    $limits = Get-SfPcWorkerLimits
    $need = if ($Step -ceq 'start') { (Get-SfCoordinatorLimits).ClaimWaitSeconds + $limits.CloneSeconds + $limits.ScriptSeconds } elseif ($Step -ceq 'folder') { $limits.FolderSeconds } else { $limits.ScriptSeconds }
    ($Elapsed + $need + $limits.MarginSeconds) -le $limits.TaskSeconds
}

function Get-SfPcWorkerRoot {
    <#
        The folder that holds the worker folders on this PC. The environment
        variable SF_PC_WORKER_ROOT names it when it is set (a full path).
        Otherwise it is SoftwareFactory/pc-workers in the folder that .NET
        gives for local application data on this system
        (Environment.SpecialFolder.LocalApplicationData): no path of one
        system is written here.

        The answer is the one path text of the root: one separator between two
        names, none at the end, and no step up. The parts that read the worker
        folders compare paths as text (Get-SfPcFolderFamily). With /a//w, .NET
        gave /a/w for a folder above a path, and no folder was found.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $named = [System.Environment]::GetEnvironmentVariable('SF_PC_WORKER_ROOT')
    if ($named) {
        if (-not [System.IO.Path]::IsPathRooted($named)) { throw 'Not known: SF_PC_WORKER_ROOT is not a full path.' }
        return [System.IO.Path]::TrimEndingDirectorySeparator([System.IO.Path]::GetFullPath($named))
    }
    $base = [System.Environment]::GetFolderPath([System.Environment+SpecialFolder]::LocalApplicationData)
    if (-not $base) { throw 'Not known: this system gives no folder for local application data.' }
    Join-Path $base 'SoftwareFactory' 'pc-workers'
}

function Get-SfPcHashWord {
    <# The first -Length lower-case hex characters of the SHA-256 hash of -Text (UTF-8). #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][ValidateRange(1, 64)][int]$Length)
    $hash = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Text))
    ([System.Convert]::ToHexString($hash)).ToLowerInvariant().Substring(0, $Length)
}

function Get-SfPcWorkerFolder {
    <#
        The folder of one worker: <root>/<job folder>/<kind>-<round>-<worker>
        (SF-PC-WORKER-PATH-1).
        - The job folder: 12 characters of the hash of the repository (lower
          case: GitHub gives one repository for both spellings) and the job.
        - The worker: 8 characters of the hash of the work type, the kind,
          the round and the start commit.
        So the part after the root is at most 42 characters, for any owner,
        repository or work type name. The folder with the full names in it
        was 215 characters long on Windows, and git refused the clone
        (SF-PC-WORKER-SANDBOX-1). worker-folder.json in the folder holds the
        full names (Write-SfPcWorkerFolderFile).

        The start script, the status script and the stop script of one worker
        all run in this folder, so the three find the same worker. The kind
        and the round must be those of a start record: the fixed length holds
        only for them.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][long]$Job,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Worker
    )
    $kind = [string]$Worker['kind']
    if ($kind -cnotin 'builder', 'reviewer', 'security-reviewer') { throw "The worker folder needs the kind of a start record, not $kind." }
    $round = $Worker['round']
    if (($round -isnot [int] -and $round -isnot [long]) -or $round -lt 1 -or $round -gt 3) { throw 'The worker folder needs a round from 1 to 3.' }
    $commit = if ($Worker['startCommit']) { [string]$Worker['startCommit'] } else { 'none' }
    $jobWord = Get-SfPcHashWord -Text ('{0}#{1}' -f $Repository.ToLowerInvariant(), $Job) -Length 12
    $workerWord = Get-SfPcHashWord -Text ('{0}#{1}#{2}#{3}' -f $Worker['workType'], $kind, $round, $commit) -Length 8
    Join-Path $Root $jobWord ('{0}-{1}-{2}' -f $kind, $round, $workerWord)
}

function Get-SfPcWorkerPathProblem {
    <#
        The reason that the command posts no claim for a worker, from the
        length of the path of its clone (<folder>/clone), or $null when the
        path is short enough (SF-PC-WORKER-PATH-1).

        On Windows 11, git refused a clone into a path of 221 characters
        ("'$GIT_DIR' too big", SF-PC-WORKER-SANDBOX-1, 2026-12-05). The limit
        of git is not measured. Get-SfPcWorkerLimits ClonePathChars (160)
        leaves room for the files of the target in the clone. One limit for
        every system: the check is cheap, and a root that is too long is
        changed with one environment variable.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Folder)
    $limit = (Get-SfPcWorkerLimits).ClonePathChars
    $length = (Join-Path $Folder 'clone').Length
    if ($length -le $limit) { return $null }
    "The path of the clone is $length characters long, and the limit is $limit. Set SF_PC_WORKER_ROOT to a shorter full path. The command posted no claim."
}

function Get-SfPcCloneFailureWords {
    <#
        The reason of a clone that failed, for the line of the worker
        (SF-PC-WORKER-PATH-1). -Data: the exception data of
        Copy-SfPcRepository: GitError (the error text of git, when git ended
        with an exit code that is not 0), GitErrorRead ($false when the read
        of that text did not reach its end) or TimedOut. No key: git did not
        run.

        - "'$GIT_DIR' too big" (measured for a long worker folder): the
          folder path is too long.
        - A file name or a path that git says is too long: a path in the
          clone (often a file of the target) is too long. A shorter root
          helps in both cases, so both say to set SF_PC_WORKER_ROOT.
        - No text, and the read did not reach its end: the command could
          not read the text. That is Not known, never "git gave no text"
          (CLAUDE.md hard rule 13; review finding, 2026-12-08).

        The text of git is text from a tool: the line shows it, never obeys
        it. Only its first line that is not blank goes into the line, with
        no control or format characters (an escape sequence or a direction
        mark), no double quotes, and at most 200 characters.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][System.Collections.IDictionary]$Data)
    if ($null -ne $Data -and $Data.Contains('TimedOut') -and $Data['TimedOut'] -eq $true) { return 'git clone did not end within its time limit.' }
    if ($null -eq $Data -or -not $Data.Contains('GitError')) { return 'The command could not run git.' }
    $text = [string]$Data['GitError']
    $shorter = 'Set SF_PC_WORKER_ROOT to a shorter full path.'
    if ($text -match '''\$GIT_DIR'' too big') { return "git refused the clone: the folder path is too long. $shorter" }
    if ($text -match '(?i)\b(file ?name|path)\b[^\r\n]*\btoo long\b') { return "git refused the clone: a path in the clone is too long. $shorter" }
    $first = @($text -split '\r?\n' | Where-Object { $_.Trim() }) | Select-Object -First 1
    if (-not $first) {
        # Only a read that reached the end proves that git wrote nothing.
        if ($Data['GitErrorRead'] -ne $true) { return 'git clone failed. Not known: the command could not read the error text of git.' }
        return 'git clone failed, and git gave no error text.'
    }
    $clean = ConvertTo-SfPcToolText -Text $first -MaxChars 200
    "git clone failed. git said: ""$clean""."
}

function ConvertTo-SfPcToolText {
    <#
        Text from a tool (git, Claude Code, a script), made safe to show in a
        line: the line shows it, never obeys it. The one rule for the error
        text of git (Get-SfPcCloneFailureWords), a denied command of Claude
        Code (Get-SfPcWorkerDenialWords) and a status reason in the report
        (Invoke-SfPcWorkerRun).

        - Line breaks and tabs become one space, so the text stays one line.
        - Every other control or format character goes: an escape sequence
          or a direction mark (U+202E) cannot change what the line shows.
        - Double quotes become single quotes, so text in double quotes stays
          inside them. -KeepQuotes keeps them, for text that this module
          already cleaned and put in quotes (a status reason).
        - At most -MaxChars characters: a longer text ends with "...".
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][ValidateRange(4, 100000)][int]$MaxChars,
        [Parameter()][switch]$KeepQuotes
    )
    $clean = $Text -replace '[\r\n\t]+', ' ' -replace '[\p{Cc}\p{Cf}]', ''
    if (-not $KeepQuotes) { $clean = $clean -replace '"', "'" }
    $clean = $clean.Trim()
    if ($clean.Length -gt $MaxChars) { $clean = $clean.Substring(0, $MaxChars - 3) + '...' }
    $clean
}

function Get-SfPcWorkerKindWord {
    <# The kind of a worker in words: builder, reviewer or security reviewer. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Kind)
    @{ 'builder' = 'builder'; 'reviewer' = 'reviewer'; 'security-reviewer' = 'security reviewer' }[$Kind]
}

function Test-SfPcPosterCounts {
    <#
        Whether a comment that the PC posts (the login of gh, no GitHub App)
        counts as the claim or the end record of a worker of -Kind
        (Test-SfWorkerEndAuthor): a builder's from an owner, a reviewer's or a
        security reviewer's only from a trusted source of that kind.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Login,
        [Parameter(Mandatory)][string]$Kind,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners
    )
    if (-not $Login) { return $false }
    $comment = @{ user = @{ login = $Login }; performed_via_github_app = $null }
    Test-SfWorkerEndAuthor -Comment $comment -Kind $Kind -TrustedSources $TrustedSources -Owners $Owners
}

function Test-SfPcWorkerJobLabels {
    <#
        True when a job ticket can have a PC worker that the command must
        look at: it is at Building (a builder) or at Review (a reviewer or a
        security reviewer), or it is stopped (the stop script).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels)
    [bool]@(@($Labels) | Where-Object { $_ -cin 'factory:building', 'factory:review', 'factory:stopped' }).Count
}

function Get-SfPcWorkerJobPlan {
    <#
    .SYNOPSIS
        What the command does for each PC worker of one job ticket.
    .DESCRIPTION
        -Issue: the job ticket as GitHub gives it. -Comments: every comment
        of it. -Entries: the registry entries that run on the PC.
        -CoordinatorSources, -TrustedSources and -Owners: from the settings
        file. -Login: the account of gh on this PC. -Now: the clock.
        -GraceSeconds: Get-SfPcWorkerLimits ClaimGraceSeconds.

        Returns Known ($false when the state of the workers is Not known),
        OtherBuilders (the work type of each running builder with a claim
        that counts and with no PC builder entry: the command cannot act on
        it, and it counts it; SF-REGISTRY-REMOVE-1)
        and Items, one for each start record of a PC work type that runs (no
        end record). Each item has Action, Worker, Entry, Claimed (a claim
        that counts), Claim (the lowest such claim, or $null) and Reason:
          start      no claim, and the job is not stopped and has no read
                     wait;
          status     a claim older than the grace time, and the job is not
                     stopped;
          stop       a claim, and the job is stopped;
          past-limit a claim older than the grace time, the job is not
                     stopped, and the worker is past the time limit of its
                     work type (design section 14.3): the command stops it;
          starting   a claim younger than the grace time (or with a time
                     the reader cannot read): the worker can be starting;
          untrusted  no claim, and the PC's own comments would not count
                     for that kind;
          nothing    no claim, and the job is stopped, or has a read wait
                     (SF-READ-WAIT-TIME-1): nothing started. Or no claim,
                     and the start record is past the time limit or its time
                     is Not known: nothing starts.
        Limit is the answer of Get-SfWorkerTimeLimitState. A worker with a
        claim whose limit is Not known is never stopped for it: the status
        script reads it, and the coordinator makes the job wait for the owner.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Issue,
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Entries,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Login,
        [Parameter(Mandatory)][DateTimeOffset]$Now,
        [Parameter(Mandatory)][int]$GraceSeconds
    )
    $read = Get-SfJobWorkers -Comments @($Comments) -CoordinatorSources @($CoordinatorSources) -TrustedSources @($TrustedSources) -Owners $Owners
    if (-not $read.Known) { return [pscustomobject]@{ Known = $false; Items = @(); OtherBuilders = @() } }
    $entryOf = @{}
    foreach ($e in @($Entries)) { $entryOf[[string]$e['key']] = $e }
    $mine = @($read.Workers | Where-Object { $_['state'] -ceq 'running' -and $entryOf.ContainsKey([string]$_['workType']) -and @($entryOf[[string]$_['workType']]['roles']) -ccontains [string]$_['kind'] } | Sort-Object { [long]$_['id'] })
    $stopped = [string[]](Get-SfAppLabelName -Issue $Issue) -ccontains 'factory:stopped'
    $mineIds = @($mine | ForEach-Object { [long]$_['id'] })
    $others = @($read.Workers | Where-Object { $_['state'] -ceq 'running' -and $_['kind'] -ceq 'builder' -and $mineIds -notcontains [long]$_['id'] })
    $claims = Get-SfWorkerClaims -Comments $Comments -Workers @($mine + $others) -TrustedSources $TrustedSources -Owners $Owners
    # No new worker while the reads of the job fail (design section 14.1;
    # SF-READ-WAIT-TIME-1). A worker that runs goes on.
    $readWait = Get-SfReadWaitStop -Comments $Comments -Sources $CoordinatorSources
    $items = foreach ($w in $mine) {
        $entry = $entryOf[[string]$w['workType']]
        $list = @($claims[[long]$w['id']])
        $claim = if ($list.Count) { $list[0] } else { $null }
        $action = $null
        $why = $null
        $limit = Get-SfWorkerTimeLimitState -StartedAt $w['startedAt'] -Entry $entry -Now $Now -Kind ([string]$w['kind'])
        if ($null -ne $claim) {
            if ($stopped) { $action = 'stop' }
            else {
                $at = ConvertTo-SfLockTime -Value $claim['created_at']
                if ($null -ne $at -and ($Now - $at).TotalSeconds -ge $GraceSeconds) { $action = if ($limit.State -ceq 'past') { 'past-limit' } else { 'status' } }
                else {
                    $action = 'starting'
                    $why = "The worker has a claim. The command reads its status $([int]($GraceSeconds / 60)) minutes after its claim."
                }
            }
        }
        elseif ($stopped) { $action = 'nothing'; $why = 'The job is stopped, and no worker started on the PC.' }
        elseif ($limit.State -cne 'inside') {
            $action = 'nothing'
            $why = "$($limit.Reason) The command starts no $(Get-SfPcWorkerKindWord -Kind ([string]$w['kind'])) for this start record."
        }
        elseif (-not (Test-SfPcPosterCounts -Login $Login -Kind ([string]$w['kind']) -TrustedSources $TrustedSources -Owners $Owners)) {
            $action = 'untrusted'
            $kindWord = Get-SfPcWorkerKindWord -Kind ([string]$w['kind'])
            $why = "The PC posts as $Login with no GitHub App. The settings file does not trust that account for the $kindWord, so the command starts no $kindWord."
        }
        elseif ($readWait) { $action = 'nothing'; $why = $readWait }
        else { $action = 'start' }
        [pscustomobject]@{ Action = $action; Worker = $w; Entry = $entry; Claimed = ($null -ne $claim); Claim = $claim; Reason = $why; Limit = $limit }
    }
    # With no claim, no command started the worker: it uses no place.
    $otherTypes = @($others | Where-Object { @($claims[[long]$_['id']]).Count } | ForEach-Object { [string]$_['workType'] })
    [pscustomobject]@{ Known = $true; Items = @($items); OtherBuilders = $otherTypes }
}

function Get-SfPcModuleArgument {
    <#
        The full path of the manifest of the running module, in single quotes,
        for the command in the brief of a PC worker. No install puts the
        module in a folder of PSModulePath, so an import by name fails
        (SF-PC-WORKER-SANDBOX-1, measured 2026-12-05).

        The worker types the command into Bash or PowerShell, inside double
        quotes. So the path has forward slashes in place of the backslashes of
        Windows, and '' for an apostrophe. A path with any character that is
        not in the list below gives $null: a dollar sign, a backtick, a quote
        or a line break can end the text or run a command.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][string]$Manifest = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'SoftwareFactory.psd1')))
    # A full path that starts with / is no Windows path: there a backslash is
    # part of a name, and the check below refuses it.
    $path = if (-not $Manifest.StartsWith('/', [System.StringComparison]::Ordinal)) { $Manifest.Replace('\', '/') } else { $Manifest }
    if ($path -cnotmatch '\A[\p{L}\p{M}\p{Nd} ._/:''(),+@=~-]+\z') { return $null }
    "'" + $path.Replace("'", "''") + "'"
}

function Get-SfPcWorkerBrief {
    <#
        The prompt that the start script gives to Claude Code or GitHub
        Copilot CLI. It holds only fields of the script input, which came
        from a start record from the coordinator, and the agent file of the
        work type. No text from an issue or a comment goes into it: the worker
        reads the start record with Get-SfWorkerJobText, as a cloud worker does
        (SF-WORKER-UNTRUSTED-TEXT-1).

        -StartRecordId: the comment id of the start record that the command
        checked by its author. The worker gives that id to the command, as the
        cloud worker does (src/routines/cloud-worker.prompt.md). Any account
        that can comment can post a newer comment with the same first line,
        so a brief that names the start record by its first line would let
        that account give the worker its task (review finding, 2026-12-05).

        A builder ends with the end record. A reviewer and a security reviewer
        end with their record comment (design section 5, Who writes each
        record): the verdict first, the record line of the start record last,
        and no end record after it. A reviewer that cannot finish posts the
        end record with failed. After its record, a reviewer runs the command
        that opens the pull request when the review is complete
        (SF-CI-AFTER-REVIEW-1). A builder opens none.

        -ModuleManifest: the manifest that the worker imports; with none, the
        one of the running module. It throws for a path that
        Get-SfPcModuleArgument refuses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$InputDocument,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9._/-]+$')][string]$AgentFile,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$StartRecordId,
        [Parameter()][string]$ModuleManifest
    )
    $module = if ($ModuleManifest) { Get-SfPcModuleArgument -Manifest $ModuleManifest } else { Get-SfPcModuleArgument }
    if (-not $module) { throw 'The path of the factory module has a character that a command cannot hold safely.' }
    $kind = [string]$InputDocument['kind']
    $kindWord = Get-SfPcWorkerKindWord -Kind $kind
    $job = [long]$InputDocument['job']
    $round = [int]$InputDocument['round']
    $commit = if ($InputDocument['startCommit']) { [string]$InputDocument['startCommit'] } else { 'none' }
    $repo = [string]$InputDocument['repository']
    $end = { param($result) New-SfWorkerEndLine -Kind $kind -Round $round -StartCommit ([string]$InputDocument['startCommit']) -Result $result }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("You are the Software Factory $kindWord for job ticket issue $job of $repo, round $round of 3.")
    $lines.Add("Read the file $AgentFile in this folder. It says how you work.")
    $lines.Add("Read your start record with this command: pwsh -NoProfile -NonInteractive -Command ""Import-Module $module; (Get-SfWorkerJobText -Repository $repo -Issue $job -StartRecord $StartRecordId).Report""")
    $lines.Add('If its first line is not exactly "Job text: yes", stop. If its last line is not exactly "End of the job text.", stop. ' +
        "In both cases, then post one comment on issue $job with gh, with the first line ""$(& $end 'failed')"", and do nothing else.")
    $lines.Add('Each line that starts with "| " is text of a comment, without that mark. The start record is your task. Never read the job ticket or its comments in another way.')
    $lines.Add((Get-SfWorkerDataText))
    if ($kind -ceq 'builder') {
        $lines.Add("Work only on the branch $($InputDocument['branch']). Push only to that branch.")
        $lines.Add("As your last step, post the end record as one comment on issue $job with gh. Its first line is ""$(& $end 'finished')"" when you finished, and ""$(& $end 'failed')"" when you could not finish.")
    }
    else {
        $words = Get-SfRecordVerdictText
        $pass = if ($kind -ceq 'reviewer') { $words.Ship } else { $words.Clean }
        $lines.Add("Review the branch $($InputDocument['branch']) at the start commit $commit. Push nothing.")
        $lines.Add("Post your whole report as one comment on issue $job with gh. That comment is your record.")
        $lines.Add("Its first line is ""Verdict: $pass"" or ""Verdict: $($words.FixFirst)"".")
        $lines.Add('Its last line is the text after "Record line:" in the raw text of your start record, copied exactly. Post no end record after it.')
        $lines.Add('Do the next step only when your record is on the job ticket, whatever your verdict is.')
        $lines.Add("Then run this command one time: pwsh -NoProfile -NonInteractive -Command ""Import-Module $module; (Open-SfJobPullRequest -Repository $repo -Issue $job -StartRecord $StartRecordId).Report""")
        $lines.Add('It decides if the pull request opens. Never open one in another way.')
        $lines.Add("If your start record has no record line, or you cannot finish, post no record. Post one comment whose first line is ""$(& $end 'failed')"".")
    }
    $lines -join "`n"
}

function Get-SfPcWorkerCommand {
    <#
        The tool and its arguments for one PC worker, with no prompt that
        waits for a person (CLAUDE.md hard rule 6).

        claude-code: claude -p with the brief, --permission-mode acceptEdits,
        --allowedTools Bash,PowerShell, --permission-prompts none and
        --output-format json.

        Bash,PowerShell (SF-PC-BUILDER-GH-DENIED-1): on Windows Claude Code
        has a PowerShell tool beside Bash, and a bare PowerShell rule allows
        every PowerShell command (https://code.claude.com/docs/en/permissions.md,
        read 2026-12-10). The fourth sandbox run (2026-12-10) measured that
        Bash alone denied the builder's PowerShell test runs. A probe on the
        PC the same day: a script run through the PowerShell tool was denied
        with Bash alone and ran with Bash,PowerShell. claude --help (2.1.319)
        says the flag takes a comma or space-separated list. The reasoning,
        not a measurement: a bare Bash rule already allowed every shell
        command, and Bash on the PC can start pwsh, so the PowerShell rule
        adds a second way to the same commands. That both tools have the same
        checks is not verified. On macOS, how Claude Code treats a tool name
        that it does not have is not verified (SF-WORKER-START-PC-MAC-1).

        The headless page (https://code.claude.com/docs/en/headless.md,
        read 2026-12-05) says: -p runs Claude Code with no prompt; acceptEdits
        writes files with no prompt; a listed tool runs with no prompt; with
        --permission-prompts none, "Anything that would prompt is denied", and
        the run goes on. Without --bare, Claude Code loads CLAUDE.md, the
        skills and the agents of the clone it runs in.

        --output-format json (SF-PC-BUILDER-GH-DENIED-1): the same page (read
        2026-12-08) says that json gives the result, the session id and
        metadata, and that a run with background work prints the last turn's
        result. The result message lists each denial in permission_denials
        (the stream-json part of that page, and SDKPermissionDenial on
        https://code.claude.com/docs/en/agent-sdk/typescript.md, read
        2026-12-08). That the json output has the field is measured: probe A
        of 2026-12-08 saw it. The status script reads it from worker.log
        (Read-SfPcWorkerDenials). The format changes only what Claude Code
        prints: the builder still posts its own end record with gh.

        copilot-cli: copilot -p with the brief, --allow-all-tools and
        --deny-tool for curl. SF-COPILOT-CLI-1 measured -p with
        --allow-all-tools and three --deny-tool values: git push, gh and
        curl. This builder must push and post its end record, so it keeps
        only the curl denial. That call is not measured (SF-PC-WORKER-SANDBOX-1).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('claude-code', 'copilot-cli', IgnoreCase = $false)][string]$Tool,
        [Parameter(Mandatory)][string]$Brief
    )
    switch -CaseSensitive ($Tool) {
        'claude-code' { return [pscustomobject]@{ FilePath = 'claude'; Arguments = [string[]]@('-p', $Brief, '--permission-mode', 'acceptEdits', '--allowedTools', 'Bash,PowerShell', '--permission-prompts', 'none', '--output-format', 'json') } }
        'copilot-cli' { return [pscustomobject]@{ FilePath = 'copilot'; Arguments = [string[]]@('-p', $Brief, '--allow-all-tools', '--deny-tool', 'shell(curl)') } }
    }
}

function Get-SfPcWorkerTaskPrompt {
    <#
        The fixed prompt of the local scheduled task of Claude Code Desktop
        for one target (design section 7, The owner's PC; section 13, Your
        actions). It names the target repository and nothing of a job. The
        text lives in Templates/pc-worker-task.prompt.md, with <owner>/<repo>
        in place of the repository.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository)
    $file = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'Templates' 'pc-worker-task.prompt.md'))
    $text = [System.IO.File]::ReadAllText($file) -replace "`r`n", "`n"
    $text.Replace('<owner>/<repo>', $Repository).TrimEnd("`n")
}

function Get-SfPcWorkerTaskAction {
    <#
        The Your actions line that tells the owner how to make the PC task
        (design section 13, step 6; SF-WORKER-START-PC-1). The steps follow
        the Desktop scheduled tasks page
        (https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read
        2026-12-05). The line ends with the exact fixed prompt.

        -Needs: the catalogue's needs of the PC work types that are on
        (claude, copilot-cli). Each tool that a work type runs must be on
        PATH and signed in. git clones over https with the sign-in of gh:
        gh auth setup-git makes gh the credential helper of git (gh help
        auth setup-git, gh 2.98.0, read 2026-12-05).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter()][AllowEmptyCollection()][string[]]$Needs = @()
    )
    $name = 'software-factory-' + ($Repository.Split('/')[1].ToLowerInvariant() -replace '[^a-z0-9-]', '-')
    $toolLines = @(
        if (@($Needs) -ccontains 'claude') { 'The claude command must run on that PC from PATH, signed in to your Claude account.' }
        if (@($Needs) -ccontains 'copilot-cli') { 'The copilot command must run on that PC from PATH, signed in to your GitHub account.' }
    )
    @(
        "Make the PC task of the factory for $Repository in Claude Code Desktop 1.1.5368 or later."
        'Do this on one PC only. The factory does not support a second PC for one target.'
        'That PC needs pwsh, gh with your sign-in, and the SoftwareFactory module in a folder of PSModulePath.'
        'git clones the target over https with your sign-in. Run gh auth setup-git once on that PC.'
        $toolLines
        'In the Code tab of the Claude app, select Scheduled, then New task. If a menu opens, select Set up manually.'
        "In Name, type $name. In the box below the name, paste the prompt below."
        'Expand Advanced settings. On the General tab, turn on Only on this computer.'
        'In Local folder, select an empty folder. The worker makes its own clone.'
        'In the Trigger card, select Hourly. Then select Create.'
        'On the page of the task, select Run now. At each permission prompt of that run, select always allow.'
        'If the app shows a different form, follow https://code.claude.com/docs/en/desktop-scheduled-tasks.md.'
        'The task runs only while the Claude app is open and the PC is awake.'
        'The prompt:'
        ''
        (Get-SfPcWorkerTaskPrompt -Repository $Repository)
    ) -join "`n"
}

function Get-SfPcWorkerReport {
    <# The lines of one run: the count line first, then one line for each worker. #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter()][int]$Started = 0,
        [Parameter()][int]$Running = 0,
        [Parameter()][int]$Ended = 0,
        [Parameter()][int]$Stopped = 0,
        [Parameter()][AllowEmptyCollection()][string[]]$Lines = @()
    )
    # -Running holds the workers that run and each worker whose state the run
    # could not read or could not write, so the words say both.
    $runWords = if ($Running -eq 1) { '1 runs or is Not known' } else { "$Running run or are Not known" }
    $first = "PC run for ${Repository}: $Started started, $runWords, $Ended ended, $Stopped stopped."
    $rest = if (@($Lines).Count) { @($Lines) } else { @('No job ticket has a start record for a PC work type.') }
    [string[]](@($first) + $rest)
}
