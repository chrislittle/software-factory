# What "done" means for a job (design section 3b, and section 4, What "done"
# means; SF-DONE-MEANS-1).
#
# The decider writes two or three plain sentences that say what "done" means
# for a job. The status comment holds them in its field doneMeans (schema
# job-status version 3), because the status comment counts only from a
# coordinator source of the settings file. The start record of each worker
# gives them to the worker.
#
# The rules, each with its test in tests/unit/DoneMeans.Tests.ps1:
#   - The answer is written only for the word "written" with two or three
#     sentences that pass the rules. Every other answer is not sure, and the
#     job waits for the owner (CLAUDE.md hard rule 13).
#   - The first answer stays. A second answer changes nothing (hard rule 3).
#   - A stored answer counts only for the item that it was stored for. When
#     the item ID in the title changes, the old answer is none.
#   - A field that is missing, or that breaks a rule, is Not known. It is
#     never read as written.
#   - The sentences are text for the verifiers. The guard never reads them
#     (hard rule 12): nothing here goes into the merge proof.
#
# Every function is pure: no call leaves the process.

function Get-SfDoneMeansNone {
    <# The field of a job for which no decider answered. #>
    [CmdletBinding()]
    param()
    [ordered]@{ answer = 'none'; sentences = @() }
}

function Test-SfDoneMeansSentence {
    <#
        Checks one sentence against the rules of design section 4. Returns
        $null for a good sentence, or the end of a plain sentence that says
        which rule failed ("has more than 25 words."). The schema checks the
        type, the length and the line break; the other rules are checked only
        here. Text that GitHub can make a mention or a reference is refused,
        so no sentence can send a notice (SF-DONE-MEANS-INTAKE-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Sentence)
    if ($Sentence -isnot [string]) { return 'is not text.' }
    $text = $Sentence.Trim()
    if (-not $text) { return 'is empty.' }
    # A line break, a tab or any other control character, and the two Unicode
    # line breaks (U+2028 and U+2029, as escapes of the .NET regular
    # expression, so that the source holds only visible text): a sentence is one line in the status comment and in the
    # start record, so it can never start a line of its own there.
    if ([regex]::IsMatch($text, '[\p{Cc}\u2028\u2029]')) { return 'has a line break or a control character.' }
    # A comment marker in the plain lines would give the status comment a
    # second block, and the reader would give Not known for the whole comment.
    if ($text.Contains('<!--') -or $text.Contains('-->')) { return 'holds a comment marker.' }
    # A name, a reference or a link: GitHub can send a notice to an account.
    # A character code can stand for @ or #, so it is read first.
    if ($text -match '&(#[0-9]+|#x[0-9a-f]+|[a-z][a-z0-9]*);') { return 'holds an HTML character code.' }
    if ($text.Contains('@')) { return 'holds the character @.' }
    if ($text -match '#[0-9]|(?<![a-z0-9])GH-[0-9]|/(issues|pull|discussions)/[0-9]+(?![a-z0-9_-]|\.[a-z0-9])') { return 'holds an issue reference.' }
    if ($text -match '://|(?<![a-z0-9])www\.[a-z0-9]|\]\(') { return 'holds a link.' }
    if ($text -match '(?<![a-z0-9])[0-9a-f]{40}(?![a-z0-9])') { return 'holds a full commit ID.' }
    if ($text.Length -gt 300) { return 'has more than 300 characters.' }
    if (@($text -split '\s+' | Where-Object { $_ }).Count -gt 25) { return 'has more than 25 words.' }
    $null
}

function ConvertTo-SfDoneMeans {
    <#
    .SYNOPSIS
        Reads the decider's answer for the step What "done" means.
    .DESCRIPTION
        Returns DoneMeans (the field for the status comment), NeedsOwner and
        Reason (a plain sentence for the owner).
        - The answer "written" with two or three good sentences: written.
        - Every other answer is not sure, and the job waits for the owner: the
          words "not sure", no answer, an answer outside the fixed set, a
          count of sentences that is not 2 or 3, or a sentence that breaks a
          rule. It is never read as written.
        A not sure field keeps what the decider proposed only when it is at
        most three sentences and each one is good. The text of the answer
        never goes into the reason: a decider reads an item file that anybody
        with write access can change.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Answer,
        [Parameter()][AllowNull()][object]$Sentences
    )
    $given = @($Sentences | Where-Object { $null -ne $_ })
    $problems = @(for ($i = 0; $i -lt $given.Count; $i++) {
            $why = Test-SfDoneMeansSentence -Sentence $given[$i]
            if ($why) { 'Sentence {0} of what "done" means {1}' -f ($i + 1), $why }
        })
    $good = if (-not $problems.Count -and $given.Count -le 3) { @($given | ForEach-Object { $_.Trim() }) } else { @() }
    $notSure = {
        param($why)
        [pscustomobject]@{ DoneMeans = [ordered]@{ answer = 'not-sure'; sentences = @($good) }; NeedsOwner = $true; Reason = $why }
    }

    $word = if ($Answer -is [string]) { $Answer.Trim() } else { $null }
    if ($null -eq $Answer -or ($Answer -is [string] -and -not $word)) { return (& $notSure 'The decider gave no answer for what "done" means.') }
    if ($word -ceq 'not sure') { return (& $notSure 'The decider is not sure what "done" means for this job.') }
    if ($word -cne 'written') { return (& $notSure 'The decider gave an answer for what "done" means that is not "written" or "not sure".') }

    if ($given.Count -lt 2 -or $given.Count -gt 3) {
        $counted = if ($given.Count -eq 1) { '1 sentence' } else { "$($given.Count) sentences" }
        return (& $notSure "The decider wrote $counted for what `"done`" means. It must write 2 or 3.")
    }
    if ($problems.Count) { return (& $notSure $problems[0]) }
    [pscustomobject]@{
        DoneMeans  = [ordered]@{ answer = 'written'; sentences = @($good) }
        NeedsOwner = $false
        Reason     = 'The decider wrote what "done" means for this job.'
    }
}

function Test-SfStatusForItem {
    <# True when a status document is for the item -Item: exactly the same item ID. No item is never the same. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Status,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Item
    )
    [bool]$Item -and $Status['item'] -ceq $Item
}

function Get-SfStatusDoneMeansField {
    <#
        The doneMeans field of a status document for the job's item, for a
        reader and for the next status write: every writer of the status
        comment copies it, so the first answer stays. A document of version 1
        or 2 has none, and gets the answer none.
        -Item: the item ID of the job now (the title of the job ticket), or
        $null when the title has none. The answer was stored for the item of
        the document. For another item, or for no item, it is none
        (SF-DONE-MEANS-INTAKE-1): the old sentences never get the name of a
        new item. Every reader and every writer goes through here.
        -TitleNotRead: GitHub did not give the title in this run, so the item
        of the job is Not known. It is never "another item": the answer comes
        back as it was. Only for a write that keeps the old item field.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Status,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Item,
        [switch]$TitleNotRead
    )
    if ($null -ne $Status -and ($TitleNotRead -or (Test-SfStatusForItem -Status $Status -Item $Item)) -and $Status['doneMeans'] -is [System.Collections.IDictionary]) { return $Status['doneMeans'] }
    Get-SfDoneMeansNone
}

function Copy-SfStatusAsVersion6 {
    <#
        A copy of a status document that the reader accepted, as a version 6
        document: the fields in the order of the step table's own write, the
        count 0 where version 1 had none, the doneMeans answer none where
        version 1 or 2 had none, null for the time of the first failed read
        and the read wait mark where version 1, 2 or 3 had none
        (SF-READ-WAIT-TIME-1), and null for the stale head where a version
        before 5 had none (SF-GUARD-STALE-LOOP-1). ownerMerge is always null:
        a copy is the write of another step than the one that told the owner
        to merge (SF-READY-TO-MERGE-1). The answer of another item
        than -Item is dropped (Get-SfStatusDoneMeansField); the field item
        stays as it was. With -TitleNotRead the answer stays too.
        The document given is not changed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Status,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Item,
        [switch]$TitleNotRead
    )
    $order = @('schemaVersion', 'issue', 'item', 'state', 'round', 'workType', 'ciRunners', 'review', 'security', 'ciResult',
        'needsOwner', 'failedReadRuns', 'failedReadSince', 'readWaitAt', 'staleHead', 'ownerMerge', 'reason', 'doneMeans', 'merge')
    $copy = [ordered]@{}
    foreach ($key in $order) {
        if ($key -ceq 'schemaVersion') { $copy[$key] = 6 }
        elseif ($key -ceq 'failedReadRuns') { $copy[$key] = Get-SfStatusFailedReadRuns -Status $Status }
        elseif ($key -cin 'failedReadSince', 'readWaitAt') { $copy[$key] = Get-SfStatusTimeText -Status $Status -Field $key }
        elseif ($key -ceq 'staleHead') { $copy[$key] = Get-SfStatusStaleHead -Status $Status }
        elseif ($key -ceq 'ownerMerge') { $copy[$key] = $null }
        elseif ($key -ceq 'doneMeans') { $copy[$key] = Get-SfStatusDoneMeansField -Status $Status -Item $Item -TitleNotRead:$TitleNotRead }
        elseif ($Status.Contains($key)) { $copy[$key] = $Status[$key] }
    }
    # A field this list does not know stays, so the schema still refuses it.
    foreach ($key in $Status.Keys) { if (-not $copy.Contains($key)) { $copy[$key] = $Status[$key] } }
    $copy
}

function Get-SfStatusDoneMeans {
    <#
    .SYNOPSIS
        What "done" means for a job, from its status document.
    .DESCRIPTION
        Returns Result ('written' or 'not-known'), Sentences (only for
        written), Proposed (what a not sure decider proposed) and Why (one
        plain sentence, only for not-known).
        - written with two or three good sentences: written.
        - not sure: Not known. The proposed sentences are never Sentences.
        - none, or a document of version 1 or 2: Not known.
        - an answer that was stored for another item than -Item: Not known.
        - $null, or a field in a form this reader does not read: Not known.
        It checks every rule again, so a document that did not come through
        the schema is never read as written (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Status,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Item
    )
    $notKnown = {
        param($why, $proposed = @())
        [pscustomobject]@{ Result = 'not-known'; Sentences = @(); Proposed = @($proposed); Why = $why }
    }
    $badForm = 'The status comment holds sentences that break a rule.'
    if ($null -eq $Status) { return (& $notKnown 'The coordinator could not read the status comment.') }
    if (-not $Status.Contains('doneMeans')) { return (& $notKnown 'No decider wrote the sentences.') }
    $field = $Status['doneMeans']
    if ($field -isnot [System.Collections.IDictionary]) { return (& $notKnown $badForm) }
    $answer = $field['answer']
    if ($answer -isnot [string] -or $answer -cnotin 'written', 'not-sure', 'none') { return (& $notKnown $badForm) }
    if ($answer -ceq 'none') { return (& $notKnown 'No decider wrote the sentences.') }
    if (-not (Test-SfStatusForItem -Status $Status -Item $Item)) { return (& $notKnown 'The sentences in the status comment are for another item.') }

    $list = $field['sentences']
    $isList = ($list -is [System.Collections.IList])
    $sentences = if ($isList) { @($list) } else { @() }
    $allGood = $isList -and -not @($sentences | Where-Object { Test-SfDoneMeansSentence -Sentence $_ }).Count
    if ($answer -ceq 'not-sure') {
        return (& $notKnown 'The decider is not sure.' $(if ($allGood -and $sentences.Count -le 3) { $sentences } else { @() }))
    }
    if (-not $allGood -or $sentences.Count -lt 2 -or $sentences.Count -gt 3) { return (& $notKnown $badForm) }
    [pscustomobject]@{ Result = 'written'; Sentences = @($sentences | ForEach-Object { $_.Trim() }); Proposed = @(); Why = $null }
}

function Get-SfDoneMeansFromStatusComment {
    <#
        What "done" means for a job, from the body of its status comment (the
        one comment from a coordinator source; the caller finds it). $null is
        a job ticket with no status comment. A body the reader refuses is Not
        known. -Item is the item ID of the job now. The answer has the shape
        of Get-SfStatusDoneMeans.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][object]$Body,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Item
    )
    $read = ConvertFrom-SfStatusComment -Body $Body
    if ($read.Result -eq 'none') {
        return [pscustomobject]@{ Result = 'not-known'; Sentences = @(); Proposed = @(); Why = 'The job ticket has no status comment.' }
    }
    # A body that the reader refuses has no document: $null is Not known.
    Get-SfStatusDoneMeans -Status $read.Status -Item $Item
}

function Set-SfStatusDoneMeans {
    <#
    .SYNOPSIS
        Stores the decider's answer for What "done" means in a status document.
    .DESCRIPTION
        The pure part of the step at intake (Get-SfFactsStep calls it;
        SF-DONE-MEANS-INTAKE-1).
        Returns Status (the document to write), Changed, NeedsOwner and Reason.
        - The document has no answer yet (none, or version 1 or 2): the answer
          is stored, in a version 6 copy. A not sure answer also stores the
          wait for the owner and its reason.
        - The document has an answer: nothing changes. The first answer stays,
          so every round of a job is checked against the same sentences, and
          a run that starts again after a stop writes nothing new (CLAUDE.md
          hard rule 3). NeedsOwner is still true for a stored not sure
          answer: a run that stopped between the status write and the
          needs-owner label adds the label on the next run.
        - The answer of the document is for another item than -Item: it is no
          answer. The new one is stored, and the document gets the new item.
        The document given is not changed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Status,
        [Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$Item,
        [Parameter()][AllowNull()][object]$Answer,
        [Parameter()][AllowNull()][object]$Sentences
    )
    $current = Get-SfStatusDoneMeansField -Status $Status -Item $Item
    if ($current['answer'] -cne 'none') {
        return [pscustomobject]@{ Status = $Status; Changed = $false; NeedsOwner = ($current['answer'] -ceq 'not-sure'); Reason = $null }
    }
    $read = ConvertTo-SfDoneMeans -Answer $Answer -Sentences $Sentences
    $doc = Copy-SfStatusAsVersion6 -Status $Status -Item $Item
    $doc['item'] = $Item
    $doc['doneMeans'] = $read.DoneMeans
    if ($read.NeedsOwner) {
        $doc['needsOwner'] = $true
        $doc['reason'] = $read.Reason
    }
    [pscustomobject]@{ Status = $doc; Changed = $true; NeedsOwner = $read.NeedsOwner; Reason = $read.Reason }
}

function Get-SfDoneMeansRecordLine {
    <#
        The lines of a worker's start record that say what "done" means
        (design section 4). For a written answer: the line 'What "done"
        means:' and each sentence after its number, so no sentence starts a
        line. For anything else: one line that says Not known and why. The
        proposed sentences of a not sure answer are never given to a worker.
        -DoneMeans is the answer of Get-SfStatusDoneMeans, or $null when the
        coordinator could not read the status comment. A result that says
        written is checked again here.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][object]$DoneMeans)
    $head = 'What "done" means:'
    if ($null -eq $DoneMeans) { return , @("$head Not known. The coordinator could not read the status comment.") }
    if ($DoneMeans.Result -cne 'written') {
        $why = if ($DoneMeans.Why) { [string]$DoneMeans.Why } else { 'The coordinator could not read the status comment.' }
        return , @("$head Not known. $why")
    }
    $sentences = @($DoneMeans.Sentences)
    if ($sentences.Count -lt 2 -or $sentences.Count -gt 3 -or @($sentences | Where-Object { Test-SfDoneMeansSentence -Sentence $_ }).Count) {
        return , @("$head Not known. The status comment holds sentences that break a rule.")
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add($head)
    for ($i = 0; $i -lt $sentences.Count; $i++) { $lines.Add(('{0}. {1}' -f ($i + 1), $sentences[$i].Trim())) }
    , $lines.ToArray()
}

function Get-SfDoneMeansStatusLine {
    <#
        The plain lines of the status comment that say what "done" means,
        above the block (design section 4). A written answer shows its
        sentences. A not sure answer says Not known and shows what the
        decider proposed. With no answer there is no line. It throws when a
        sentence breaks a rule that the schema cannot check: the status
        comment is then not written.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Status)
    # The document's own field, with no item to compare: these lines show what
    # the writer puts in the block below them.
    $field = if ($Status['doneMeans'] -is [System.Collections.IDictionary]) { $Status['doneMeans'] } else { Get-SfDoneMeansNone }
    $answer = [string]$field['answer']
    $sentences = @($field['sentences'])
    for ($i = 0; $i -lt $sentences.Count; $i++) {
        $why = Test-SfDoneMeansSentence -Sentence $sentences[$i]
        if ($why) { throw ('A sentence of what "done" means breaks a rule: sentence {0} {1} The factory writes no status comment.' -f ($i + 1), $why) }
    }
    if ($answer -ceq 'none') { return , @() }
    $lines = [System.Collections.Generic.List[string]]::new()
    if ($answer -ceq 'written') { $lines.Add('What "done" means:') }
    elseif ($sentences.Count) { $lines.Add('What "done" means: Not known. The decider proposed these sentences:') }
    else { $lines.Add('What "done" means: Not known. The decider proposed no sentence.') }
    for ($i = 0; $i -lt $sentences.Count; $i++) { $lines.Add(('{0}. {1}' -f ($i + 1), $sentences[$i].Trim())) }
    , $lines.ToArray()
}
