# What happened to one job, for the app (SF-APP-ONE-JOB-1; design section 11,
# One job from its start to its merge; schema app-snapshot, event).
#
# The app snapshot already reads every comment of each job ticket. The
# functions here turn the factory's records in those comments into events. They
# are pure: no call leaves the process (CLAUDE.md hard rule 2).
#
# WHO WROTE IT DECIDES. Anybody can comment on a job ticket of a public
# repository. So each record is read with the factory's own reader and its own
# rule for the author, the same rules by which the coordinator moves the job:
# a comment of a stranger is never an event.
#
# THE TEXT IS UNTRUSTED, also the text of a trusted worker: a reviewer quotes
# the branch it read. An event holds only fixed words, commits and times, and
# short single lines for the tests line and the findings. The page escapes
# them and makes no link from them. The one link is the session link, and
# ConvertFrom-SfWorkerClaimSession takes one strict form only. The model of a
# worker has one strict form too (ConvertFrom-SfWorkerClaimModel).

function Get-SfAppRecordPlainText {
    <# One line of a worker's or a reviewer's text: no backtick, no double asterisk, at most -Max characters. $null when nothing is left. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text, [Parameter()][int]$Max = 300)
    # A control character is no word of a sentence, and \s does not match all.
    $clean = Get-SfAppShortText -Text (([string]$Text).Replace('`', '').Replace('**', '') -replace '\p{C}', ' ') -Max $Max
    if ($clean) { return $clean }
    $null
}

function Get-SfAppTestsLine {
    <# The text after "Tests:" on the first line of an end record that starts with it (the builder's prompt asks for that line), or $null. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    foreach ($line in @(([string]$Body) -split '\r?\n')) {
        if ($line.StartsWith('Tests:', [System.StringComparison]::Ordinal)) { return (Get-SfAppRecordPlainText -Text $line.Substring(6)) }
    }
    $null
}

function Get-SfAppRecordFinding {
    <#
    .SYNOPSIS
        The findings of one verdict record: impact and first sentence of each.
    .DESCRIPTION
        The review-rules and security-review skills give the form of a
        finding: one list item that starts with <file>:<line> and names its
        impact (High, Medium or Low). Measured in the first real job: "-
        <file>:<line> - <text> Impact: Medium." and "- <file>:<line>: <text>
        Impact: Low."

        The report of the review-rules skill has a heading for each part. part
        says which one: must-fix, note or already-there. It is $null when the
        report has no such heading (the first real job had none). The parts
        that hold no finding (CHECKED, CLEAN and the others) are left out.

        Returns a list of @{ impact; text; part }, empty when the record names
        no finding, or $null when the count is not known: a FIX FIRST with no
        finding that this reader can read, an impact outside a list item, or
        a finding with no impact (it starts with <file>:<line> or with the
        number of a sentence that is not met, or it is an item of a part that
        holds findings). A count that is not known is never written as a lower
        count (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Body, [Parameter(Mandatory)][string]$Verdict)
    $headings = @{ 'MUST FIX' = 'must-fix'; 'NOTE' = 'note'; 'NOTES' = 'note'; 'ALREADY THERE BEFORE' = 'already-there'
        'CHECKED, CLEAN' = 'no-finding'; 'NEW TRAP KINDS' = 'no-finding'; 'DROPPED' = 'no-finding'; 'PERMISSIONS' = 'no-finding' }
    $part = $null
    # One block for each list item, with the lines that go on after it.
    $blocks = [System.Collections.Generic.List[object]]::new()
    $open = $null
    # A row of the tables of what the reviewer read is no finding, and a file
    # name in it can hold the words of one (SF-REVIEW-READS-ALL-1).
    foreach ($line in @((Remove-SfReviewTable -Report $Body) -split '\r?\n')) {
        if (-not $line.Trim() -or $line.TrimStart().StartsWith('<!--', [System.StringComparison]::Ordinal)) { $open = $null; continue }
        # A heading: one of the names above alone on its line, or any other
        # heading, which ends the part before it.
        $head = ([regex]::Replace($line, '[#*_`]', '').Trim() -replace '\s*\([^)]*\)\s*(?=:?$)', '').TrimEnd(':').Trim()
        if ($headings.ContainsKey($head)) { $part = $headings[$head]; $open = $null; continue }
        if ($line -match '^\s{0,3}#{1,6}\s' -or $head -eq 'Findings') { $part = $null; $open = $null; continue }
        $item = [regex]::Match($line, '^\s{0,3}(?:[-*]|[0-9]{1,3}[.)])\s+(?<text>\S.*)$')
        # A heading with text after it on the same line is a block of its own.
        if ($head -cmatch '^(?:MUST FIX|NOTES?|ALREADY THERE BEFORE)\s*:') { $open = $null }
        if ($item.Success) { $open = [pscustomobject]@{ Item = $true; Part = $part; Text = $item.Groups['text'].Value }; $blocks.Add($open) }
        elseif ($null -ne $open) { $open.Text += ' ' + $line.Trim() }
        else { $open = [pscustomobject]@{ Item = $false; Part = $part; Text = $line.Trim() }; $blocks.Add($open) }
    }
    $where = '^\S+?:[0-9]+(?:(?:-|,\s*)[0-9]+)*(?:\s+-\s+|:\s+|\s+)'
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($block in $blocks) {
        $text = $block.Text.Replace('`', '').Replace('**', '')
        $named = [regex]::Matches($text, '(?i)\bimpact\b[\s:(]*(?<word>High|Medium|Low)\b')
        $rest = [regex]::Replace($text, $where, '')
        # "- <file>:<line> - High - <text>", the short form of the skills.
        $first = [regex]::Match($rest, '(?i)^(?<word>High|Medium|Low)(?:\s+impact)?\s*(?:-|:)\s+')
        if (-not $named.Count -and -not ($first.Success -and $rest -cne $text)) {
            # No impact. It is still a finding when it names a place or a
            # sentence, or when its part holds only findings.
            if ($block.Part -ceq 'no-finding' -or $text -match '^(?:MUST FIX|NOTES?|ALREADY THERE BEFORE)\s*:\s*none\b') { continue }
            if ($text -match '^[\[(]?[^\s:]+:[0-9]+(?![0-9A-Za-z])' -or $text -match '^Sentence\s+[0-9]+:(?!\s*met\b)' -or
                $text -cmatch '^(?:MUST FIX|NOTES?|ALREADY THERE BEFORE)\s*:' -or ($block.Item -and $block.Part -and $text -notmatch '^none\b')) { return $null }
            continue
        }
        if (-not $block.Item -or $block.Part -ceq 'no-finding') { return $null }
        $word = if ($named.Count) { $named[$named.Count - 1].Groups['word'].Value } else { $first.Groups['word'].Value }
        if ($first.Success) { $rest = $rest.Substring($first.Length) }
        $sentence = [regex]::Match($rest, '^.*?[.!?](?=\s|$)')
        $short = Get-SfAppRecordPlainText -Text $(if ($sentence.Success) { $sentence.Value } else { $rest })
        if (-not $short) { return $null }
        $found.Add([ordered]@{ impact = $word.Substring(0, 1).ToUpperInvariant() + $word.Substring(1).ToLowerInvariant(); text = $short; part = $block.Part })
    }
    if (-not $found.Count -and $Verdict -ceq (Get-SfRecordVerdictText).FixFirst) { return $null }
    , $found.ToArray()
}

function New-SfAppJobEvent {
    <# One event with every field of the schema: a field that the kind does not have is null. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Kind, [Parameter()][AllowNull()][object]$At, [Parameter()][hashtable]$With = @{})
    $made = [ordered]@{ kind = $Kind; at = (Format-SfAppTime $At) }
    foreach ($field in 'worker', 'round', 'workType', 'state', 'result', 'verdict', 'startedAt', 'commit', 'tests', 'session', 'model', 'findings', 'facts') {
        $made[$field] = $null
    }
    foreach ($field in $With.Keys) { $made[$field] = $With[$field] }
    $made
}

function Get-SfAppJobEvent {
    <#
    .SYNOPSIS
        The events of one job ticket, from its comments, oldest first.
    .DESCRIPTION
        -Comments: every comment of the job ticket, as GitHub gives them.
        -Settings: the settings document that its reader took, or $null.
        -Registry: the registry from its reader, or $null. -Now: the clock of
        this read, for the time limit of a worker.

        Returns one object with Events: the list, or $null when nobody can say
        what happened. That is so when the settings file is not known (the
        factory cannot tell who wrote a comment) or when GitHub gave a
        comment or a record in a form that has no id or no time.

        A record from a trusted account that changed after it was made, or
        that its reader cannot read, is the event unreadable: it says that
        something is there, and never what it says (hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Comments,
        [Parameter(Mandatory)][long]$Issue,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Title,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Settings,
        [Parameter()][AllowNull()][object]$Registry,
        [Parameter()][AllowNull()][object]$Now
    )
    $notKnown = [pscustomobject]@{ Events = $null }
    if ($null -eq $Settings) { return $notKnown }
    $trusted = @($Settings['trustedSources'])
    $owners = [string[]]@($Settings['owners'])
    $sources = @($trusted | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'coordinator' })
    $all = @($Comments)
    foreach ($c in $all) {
        if ($c -isnot [System.Collections.IDictionary] -or ($c['id'] -isnot [int] -and $c['id'] -isnot [long])) { return $notKnown }
    }
    $all = @($all | Sort-Object { [long]$_['id'] })
    $found = [System.Collections.Generic.List[object]]::new()
    $add = { param($comment, $kind, $with) $found.Add([pscustomobject]@{ Id = [long]$comment['id']; Event = (New-SfAppJobEvent -Kind $kind -At $comment['created_at'] -With $with) }) }

    # ---- the verdict records and the end records, by their author ----
    # Each record alone, so one that is not readable hides no other record.
    $anyCommit = '0' * 40
    $verdicts = [System.Collections.Generic.List[object]]::new()
    $workerComments = [System.Collections.Generic.List[object]]::new()
    foreach ($c in $all) {
        $isVerdict = $false
        foreach ($pair in @(@('reviewer', 'reviewer'), @('securityReviewer', 'security-reviewer'))) {
            $rec = Get-SfJobRecord -Comments @($c) -TrustedSources $trusted -Kind $pair[0] -HeadCommit $anyCommit
            if ($null -ne $rec -and -not $rec['found']) { continue }
            $isVerdict = $true
            if ($null -eq $rec) { & $add $c 'unreadable' @{ worker = $pair[1] } }
            else { $verdicts.Add([pscustomobject]@{ Comment = $c; Worker = $pair[1]; Verdict = [string]$rec['verdict']; Commit = [string]$rec['commit'] }) }
            break
        }
        if ($isVerdict) { continue }
        $end = ConvertFrom-SfWorkerEndRecord -Body ([string]$c['body'])
        if ($null -ne $end -and (Test-SfWorkerEndAuthor -Comment $c -Kind $end['kind'] -TrustedSources $trusted -Owners $owners) -and -not (Test-SfAppCommentUnchanged -Comment $c)) {
            & $add $c 'unreadable' @{ worker = $end['kind']; round = $end['round'] }
            continue
        }
        $workerComments.Add($c)
    }

    # ---- the workers: which start record each end record and claim is for ----
    # The coordinator's own reader, without the records that are unreadable:
    # with one of them, it says Not known for every worker.
    $workers = @((Get-SfJobWorkers -Comments $workerComments.ToArray() -CoordinatorSources $sources -TrustedSources $trusted -Owners $owners).Workers)
    # Whether a worker runs is its answer for ALL the comments, and the clock.
    $state = @{}
    # Its list is empty when it does not know the workers of this job.
    $read = Get-SfJobWorkers -Comments $all -CoordinatorSources $sources -TrustedSources $trusted -Owners $owners
    foreach ($w in @(Add-SfWorkerTimeLimit -Workers $read.Workers -Registry $Registry -Now $Now)) {
        $state[[long]$w['id']] = if ($w['pastLimit']) { 'past-limit' } else { [string]$w['state'] }
    }
    $claimsOf = Get-SfWorkerClaims -Comments $workerComments.ToArray() -Workers $workers -TrustedSources $trusted -Owners $owners
    $byId = @{}
    foreach ($c in $all) { $byId[[long]$c['id']] = $c }
    $sessionOf = @{}
    $modelOf = @{}
    foreach ($w in $workers) {
        $first = @($claimsOf[[long]$w['id']])
        $sessionOf[[long]$w['id']] = if ($first.Count) { ConvertFrom-SfWorkerClaimSession -Comment $first[0] } else { $null }
        $modelOf[[long]$w['id']] = if ($first.Count) { ConvertFrom-SfWorkerClaimModel -Comment $first[0] } else { $null }
    }
    $working = @($sessionOf.Values | Where-Object { $_ })
    foreach ($w in $workers) {
        $id = [long]$w['id']
        $base = @{ worker = $w['kind']; round = $w['round']; workType = $w['workType'] }
        & $add $byId[$id] 'started' ($base + @{ commit = $w['startCommit']; session = $sessionOf[$id]; model = $modelOf[$id]; state = $(if ($state.ContainsKey($id)) { $state[$id] } else { 'not-known' }) })
        $startedAt = Format-SfAppTime $byId[$id]['created_at']
        $claims = @($claimsOf[$id])
        for ($n = 0; $n -lt $claims.Count; $n++) {
            # Only the lowest claim starts the worker
            # (Get-SfCloudWorkerStartDecision). A run whose claim lost looks
            # for another start record: when its session has other work, it is
            # not an extra session.
            if ($n -eq 0) { & $add $claims[$n] 'claimed' ($base + @{ startedAt = $startedAt; session = $sessionOf[$id]; model = $modelOf[$id] }); continue }
            $other = ConvertFrom-SfWorkerClaimSession -Comment $claims[$n]
            if ($other -and $working -ccontains $other) { continue }
            & $add $claims[$n] 'extra-session' ($base + @{ startedAt = $startedAt; session = $other; model = (ConvertFrom-SfWorkerClaimModel -Comment $claims[$n]) })
        }
        if ($w['endId']) {
            $endComment = $byId[[long]$w['endId']]
            & $add $endComment 'ended' ($base + @{ result = $w['state']; startedAt = $startedAt; session = $sessionOf[$id]; model = $modelOf[$id]; tests = (Get-SfAppTestsLine -Body ([string]$endComment['body'])) })
        }
    }

    # ---- the verdicts, each with the worker that gave it ----
    foreach ($v in $verdicts) {
        $id = [long]$v.Comment['id']
        $mine = @($workers | Where-Object { $_['kind'] -ceq $v.Worker -and $_['startCommit'] -ceq $v.Commit -and [long]$_['id'] -lt $id })
        $with = @{ worker = $v.Worker; verdict = (Get-SfAppRecordPlainText -Text $v.Verdict -Max 40); commit = $v.Commit; findings = (Get-SfAppRecordFinding -Body ([string]$v.Comment['body']) -Verdict $v.Verdict) }
        if ($mine.Count) {
            $with['round'] = $mine[-1]['round']; $with['workType'] = $mine[-1]['workType']; $with['session'] = $sessionOf[[long]$mine[-1]['id']]
            $with['model'] = $modelOf[[long]$mine[-1]['id']]
            $with['startedAt'] = Format-SfAppTime $byId[[long]$mine[-1]['id']]['created_at']
        }
        & $add $v.Comment 'verdict' $with
    }

    # ---- the decider ----
    $item = Get-SfJobItemId -Title $Title
    $answer = Get-SfJobFactsAnswer -Comments $all -Job $Issue -Item $item -TrustedSources $trusted -Owners $owners -CoordinatorSources $sources -Now $Now
    $marker = (Get-SfJobFactsAnswerMarker).Start
    $asked = @($all | Where-Object { $_['body'] -is [string] -and $_['body'].Contains($marker) -and (Test-SfTrustedCommentAuthor -Comment $_ -Sources $trusted -Kind 'decider') })
    if ($asked.Count -and $answer.Result -cin 'answer', 'not-known') {
        $facts = if ($answer.Result -ceq 'answer') { ConvertFrom-SfJobFactsAnswer -Json $answer.Text -Issue $Issue -Item $item } else { $null }
        if ($null -ne $facts -and -not $facts.Cause) {
            & $add $asked[-1] 'sorted' @{ worker = 'decider'; facts = [ordered]@{ intake = $facts.Intake; scope = $facts.Scope; complexity = $facts.Complexity; risk = $facts.Risk } }
        }
        else { & $add $asked[-1] 'unreadable' @{ worker = 'decider' } }
    }

    $events = @($found | Sort-Object Id | ForEach-Object { $_.Event })
    if (@($events | Where-Object { -not $_['at'] }).Count) { return $notKnown }
    [pscustomobject]@{ Events = $events }
}

function Test-SfAppCommentUnchanged {
    <# Whether nobody changed a comment after it was made: the rule of a record (Get-SfJobRecord). #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Comment)
    $made = $Comment['created_at']
    $changed = $Comment['updated_at']
    $null -ne $made -and $null -ne $changed -and $made.GetType() -eq $changed.GetType() -and $made -eq $changed
}

function ConvertFrom-SfWorkerClaimSession {
    <#
        The session link of one claim comment, or $null. It is the second line
        of the claim (New-SfWorkerClaimText), in one strict form, in a comment
        that nobody changed. The caller has checked the author. The link
        decides nothing: only the control panel reads it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Comment)
    if (-not (Test-SfAppCommentUnchanged -Comment $Comment)) { return $null }
    $lines = @(([string]$Comment['body']) -split '\r?\n')
    if ($lines.Count -lt 2) { return $null }
    if ($lines[1] -cmatch '\ASession: (https://claude\.ai/code/session_[A-Za-z0-9]{8,128})\z') { return $Matches[1] }
    $null
}

function ConvertFrom-SfWorkerClaimModel {
    <#
        The model that the worker of one claim comment used at its start, or
        $null (Not known). It is on the line after the session line, or on the
        second line when the claim has no session line (New-SfWorkerClaimText),
        in one strict form, in a comment that nobody changed. The caller has
        checked the author. The model decides nothing: only the control panel
        reads it (SF-MODEL-NEWEST-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Comment)
    if (-not (Test-SfAppCommentUnchanged -Comment $Comment)) { return $null }
    $lines = @(([string]$Comment['body']) -split '\r?\n')
    $line = [string]$lines[$(if (ConvertFrom-SfWorkerClaimSession -Comment $Comment) { 2 } else { 1 })]
    if (-not $line.StartsWith('Model: ', [System.StringComparison]::Ordinal)) { return $null }
    $id = $line.Substring(7)
    if (Test-SfClaudeModelId $id) { return $id }
    $null
}
