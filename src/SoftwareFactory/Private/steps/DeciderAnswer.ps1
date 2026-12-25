# How the coordinator reads the decider's answer about the job facts (design
# section 6, How the coordinator reads the decider's answer and The question
# record; section 4, The intake step; SF-DECIDER-1).
#
# Two comments on the job ticket:
#   - the decider's answer: one fenced json block (schema job-facts-answer)
#     between two markers, as the status comment holds its block;
#   - the coordinator's question record: one marker line that names the job
#     and the item. The step at To sort posts it (DeciderAsk.ps1;
#     SF-DECIDER-FIRE-1).
#
# The answer counts only from a trusted source of the kind decider whose
# login no other role can post as: a builder posts as the owner, so an
# answer from the owner's account cannot be told apart from a builder's (a
# security pass found it). It is one rule with every record reader
# (Test-SfTrustedCommentAuthor) and with the guard's list of other roles
# (Get-SfOtherRoleLogin; SF-VERDICT-SOURCE-1).
#
# Every function is pure: no call leaves the process (hard rule 2).

function Get-SfJobFactsAnswerMarker {
    <# The two markers around the decider's answer block. #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{
        Start = '<!-- software-factory:job-facts-answer -->'
        End   = '<!-- /software-factory:job-facts-answer -->'
    }
}

function Get-SfDeciderAnswerMinutes {
    <# How long the coordinator waits for the decider's answer after its question (design section 6). #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    30
}

function New-SfJobFactsAnswerComment {
    <#
        The body of the decider's answer comment for one job-facts-answer
        document: one plain line, then the block between the two markers.
        It throws when the schema refuses the document. Inside the block each
        angle bracket is written as its JSON escape, so no reason can close a
        marker. So is each @ and each #, so the comment names no account and
        no issue (SF-DONE-MEANS-INTAKE-1). The decider workflow writes this body through
        New-SfDeciderAnswerComment (SF-DECIDER-PROMPT-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Answer)
    $marker = Get-SfJobFactsAnswerMarker
    # In JSON, @ and # are only inside a string, so the escape is always good.
    $json = ($Answer | ConvertTo-Json -Depth 5 -EscapeHandling EscapeHtml).Replace('@', '\u0040').Replace('#', '\u0023')
    $tjErrors = $null
    $ok = Test-Json -Json $json -Schema (Get-SfJobFactsAnswerSchemaText) -ErrorAction SilentlyContinue -ErrorVariable tjErrors
    if (-not $ok -or @($tjErrors).Count) { throw 'The job-facts-answer schema refuses this answer. The decider writes no answer comment.' }
    $lines = @(
        "The decider answers the job facts of $($Answer['item'])."
        ''
        $marker.Start
        '```json'
        ($json -replace "`r`n", "`n")
        '```'
        $marker.End
    )
    ($lines -join "`n") + "`n"
}

function New-SfDeciderAskRecord {
    <#
        The body of the coordinator's question record to the decider for one
        job ticket (design section 6, The question record). Its marker line
        names the job and the item. An item that is not an item ID is
        refused: it would put text that a person wrote on the marker line.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][long]$Issue, [Parameter(Mandatory)][AllowEmptyString()][string]$Item)
    if ($Issue -lt 1 -or $Item -cnotmatch '^[A-Z][A-Z0-9-]*-[0-9]+$') { throw 'The item is not an item ID, or the job ticket has no number. The coordinator writes no question record.' }
    (@(
            "The coordinator asks the decider for the job facts of $Item."
            "<!-- software-factory:decider-ask job=$Issue item=$Item -->"
        ) -join "`n") + "`n"
}

function Get-SfDeciderRefusedLogin {
    <#
        The logins that a decider source may not use: each login that
        another role can post as. They are the logins of Get-SfOtherRoleLogin
        (each owner, github-actions[bot], each coordinator source) and the
        login of each trusted source of another kind (a reviewer, a security
        reviewer, the layer-2 scan record, the test record). Each comes once.
        Get-SfOtherRoleLogin also lists the decider logins, for the guard
        (SF-DECIDER-SOURCE-1): it gets the sources of the other kinds only,
        so no decider is refused for its own login.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object[]]$TrustedSources, [Parameter()][AllowNull()][string[]]$Owners)
    $found = [System.Collections.Generic.List[string]]::new()
    $others = @(@($TrustedSources) | Where-Object { -not ($_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'decider') })
    $roles = Get-SfOtherRoleLogin -Settings ([pscustomobject]@{ owners = @($Owners); trustedSources = $others })
    foreach ($login in @($roles)) { if ($login -and -not $found.Contains($login)) { $found.Add($login) } }
    foreach ($source in @($TrustedSources)) {
        if ($source -is [System.Collections.IDictionary] -and $source['kind'] -cne 'decider' -and $source['login'] -is [string] -and $source['login'] -and -not $found.Contains($source['login'])) {
            $found.Add($source['login'])
        }
    }
    $found.ToArray()
}

function Get-SfJobFactsAnswer {
    <#
    .SYNOPSIS
        The decider's answer about the job facts of one job ticket, read from
        its comments (design section 6, How the coordinator reads the
        decider's answer).
    .DESCRIPTION
        -Comments: every comment of the job ticket, as GitHub gives them.
        -TrustedSources and -Owners: from main's settings file.
        -Item: the item ID of the job ticket's title; a question record counts
        only when its item is this one. -CoordinatorSources: the coordinator's
        trusted sources (the question record counts only from them). A
        question record that was changed after it was made counts for
        nothing. -Now: the time of the run.
        Returns Result, Text, FirstText (the oldest trusted answer, for the
        sentences of what "done" means; SF-DONE-MEANS-INTAKE-1), At, Questions and Cause (one plain sentence for
        the owner). At is when GitHub got the comment of Text, or $null when
        there is no answer or its time cannot be read. Questions is the list of the question records that count (Id
        and At), only with the results waits and none, else $null. The
        coordinator then applies its own rule for the 30 minutes and for a
        new question (Get-SfDeciderAskPlan; SF-DECIDER-FIRE-1). The
        result waits here takes the newest question: the decider workflow
        answers any question that waits (Get-SfDeciderRun).
        - answer: Text is the newest trusted answer, as JSON text. Every
          trusted answer gives the same job ticket, item and five answers.
        - waits: no answer, and the coordinator's newest question for the
          job is less than 30 minutes old. The decider runs.
        - none: no answer, and no question or an older one.
        - not-known: the trusted sources or the owners were not read; each
          decider source posts as an account that another role also uses;
          an answer was changed after it was made, or has no time; a
          comment of a decider source that the reader cannot read; two
          answers that do not agree; or a question whose time it cannot
          read.
        A comment with the answer marker from any other account counts for
        nothing. It throws when a comment is not a GitHub comment: the read
        failed.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter(Mandatory)][long]$Job,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Item,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter()][AllowNull()][object]$Now
    )
    $out = { param($result, $cause, $text) [pscustomobject]@{ Result = $result; Text = $text; FirstText = $text; Cause = $cause; Questions = $null; At = $null } }
    $all = @($Comments)
    foreach ($c in $all) { if ($c -isnot [System.Collections.IDictionary]) { throw 'A comment of the job ticket is not a GitHub comment.' } }
    if ($null -eq $TrustedSources -or $null -eq $Owners) { return (& $out 'not-known' 'The coordinator could not read the trusted sources and the owners of the settings file.') }

    # The decider sources, and the ones whose login no other role uses. The
    # compare ignores case, as GitHub logins do (SF-VERDICT-SOURCE-1).
    $deciders = @($TrustedSources | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'decider' })
    if (-not $deciders.Count) { return (& $out 'none' 'The settings file names no decider source.') }
    $refused = @(Get-SfDeciderRefusedLogin -TrustedSources $TrustedSources -Owners $Owners)
    $own = @($deciders | Where-Object { $refused -notcontains [string]$_['login'] })
    if (-not $own.Count) { return (& $out 'not-known' 'The decider source of the settings file posts as an account that another role also uses.') }

    # The answers: only from a decider source of its own. From here a
    # comment is a trusted answer, so a shape the reader does not know is
    # Not known, never left out.
    $marker = Get-SfJobFactsAnswerMarker
    $badForm = 'An answer of the decider does not have the form of its comment.'
    $answers = [System.Collections.Generic.List[object]]::new()
    foreach ($c in $all) {
        $body = if ($c['body'] -is [string]) { $c['body'] -replace "`r`n", "`n" } else { '' }
        $starts = [regex]::Matches($body, [regex]::Escape($marker.Start)).Count
        $ends = [regex]::Matches($body, [regex]::Escape($marker.End)).Count
        if ($starts -eq 0 -and $ends -eq 0) { continue }
        if (-not (Test-SfTrustedCommentAuthor -Comment $c -Sources $own -Kind 'decider')) { continue }
        # An edit keeps the comment's author, so an answer changed after it
        # was made is not the decider's own words (the rule of a record).
        $made = $c['created_at']
        $changed = $c['updated_at']
        if ($null -eq $made -or $null -eq $changed -or $made.GetType() -ne $changed.GetType() -or $made -ne $changed) {
            return (& $out 'not-known' 'An answer of the decider was changed after the decider wrote it.')
        }
        $id = $c['id']
        if (($id -isnot [int] -and $id -isnot [long]) -or $starts -ne 1 -or $ends -ne 1) { return (& $out 'not-known' $badForm) }
        $startAt = $body.IndexOf($marker.Start, [System.StringComparison]::Ordinal)
        $endAt = $body.IndexOf($marker.End, [System.StringComparison]::Ordinal)
        if ($endAt -lt $startAt) { return (& $out 'not-known' $badForm) }
        $inner = $body.Substring($startAt + $marker.Start.Length, $endAt - $startAt - $marker.Start.Length).Trim()
        $fence = [regex]::Match($inner, '\A```json\n(?<json>[\s\S]*)\n```\z')
        if (-not $fence.Success) { return (& $out 'not-known' $badForm) }
        $json = $fence.Groups['json'].Value
        try { $doc = $json | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop }
        catch { return (& $out 'not-known' $badForm) }
        if ($doc -isnot [System.Collections.IDictionary]) { return (& $out 'not-known' $badForm) }
        $part = { param($name) if ($doc[$name] -is [System.Collections.IDictionary]) { $doc[$name]['answer'] } else { $null } }
        $key = ConvertTo-Json -Compress -InputObject @($doc['issue'], $doc['item'], (& $part 'intake'), (& $part 'scope'), (& $part 'complexity'), (& $part 'risk'), (& $part 'doneMeans'))
        $answers.Add([pscustomobject]@{ Id = [long]$id; At = (ConvertTo-SfLockTime -Value $made); Json = $json; Key = $key })
    }
    if ($answers.Count) {
        if (@($answers | ForEach-Object { $_.Key } | Sort-Object -CaseSensitive -Unique).Count -gt 1) {
            return (& $out 'not-known' 'The decider gave two answers that do not agree.')
        }
        $sorted = @($answers | Sort-Object Id)
        $newest = $sorted[-1]
        $answered = & $out 'answer' $null $newest.Json
        $answered.FirstText = $sorted[0].Json
        $answered.At = $newest.At
        return $answered
    }

    # No answer: the coordinator's newest question for this job and its item
    # says whether the decider runs. A question for another item (the title
    # changed) or a question changed after it was made is not a question of
    # this job: it counts for nothing (the rule of a record).
    $askLine = '^<!-- software-factory:decider-ask job=(?<job>[1-9][0-9]{0,18}) item=(?<item>[A-Z][A-Z0-9-]*-[0-9]+) -->$'
    $asks = @(foreach ($c in $all) {
            if ($c['body'] -isnot [string]) { continue }
            # The job number compares as text: any account can write a comment,
            # and a number too big for a 64-bit integer must not throw here.
            $mine = @(@($c['body'] -split '\r?\n') | Where-Object { $_ -cmatch $askLine -and $Matches['job'] -ceq [string]$Job -and $Matches['item'] -ceq $Item })
            if (-not $mine.Count) { continue }
            $made = $c['created_at']
            $changed = $c['updated_at']
            if ($null -eq $made -or $null -eq $changed -or $made.GetType() -ne $changed.GetType() -or $made -ne $changed) { continue }
            if (-not (Test-SfTrustedCommentAuthor -Comment $c -Sources @($CoordinatorSources) -Kind 'coordinator')) { continue }
            $c
        })
    $answer = { param($result, $cause, $questions) $o = & $out $result $cause; $o.Questions = [object[]]@($questions); $o }
    if (-not $asks.Count) { return (& $answer 'none' 'The decider gave no answer.' @()) }
    $timeWords = 'The coordinator could not read the time of its question to the decider.'
    if ($Now -isnot [DateTimeOffset]) { return (& $out 'not-known' $timeWords) }
    $askedAt = $null
    $questions = [System.Collections.Generic.List[object]]::new()
    foreach ($a in $asks) {
        $at = ConvertTo-SfLockTime -Value $a['created_at']
        if ($null -eq $at) { return (& $out 'not-known' $timeWords) }
        # The id is in the name of the decider's run, so a question with no
        # id is no question that the coordinator can follow.
        if ($a['id'] -isnot [int] -and $a['id'] -isnot [long]) { return (& $out 'not-known' 'The coordinator could not read the id of its question to the decider.') }
        $questions.Add([pscustomobject]@{ Id = [long]$a['id']; At = $at })
        if ($null -eq $askedAt -or $at -gt $askedAt) { $askedAt = $at }
    }
    $limit = Get-SfDeciderAnswerMinutes
    if (($Now - $askedAt).TotalMinutes -lt $limit) { return (& $answer 'waits' 'The decider runs. The job waits for its answer.' $questions) }
    & $answer 'none' "The decider did not answer in $limit minutes." $questions
}
