# The decider workflow's own logic around the model (design section 6, What
# the model reads and writes; SF-DECIDER-PROMPT-1). The workflow is
# Templates/bootstrap/factory-decider.yml (SF-DECIDER-WORKFLOW-1). Its three
# cmdlets (Initialize-, Read- and Publish-SfDeciderAnswer) read GitHub through
# the boundary, call these functions, and post the comment that
# New-SfDeciderAnswerComment gives. The model runs between them, with the fixed
# prompt Templates/decider.prompt.md.
#
# Why the model writes only the answer data, and the factory writes the
# comment: the reader of the answer (Get-SfJobFactsAnswer) needs one exact
# form, with two markers and one fenced json block. A model that writes the
# markers itself can write a form the reader refuses, and every refusal from
# a trusted source is Not known. A model that reads an item file can also be
# told by that file what to write. So the model reads one data file and
# writes one data file, and no comment, label or command is in its reach.
# Each answer that the factory cannot read becomes not-sure, never a guess
# (CLAUDE.md hard rule 13).
#
# Every function is pure: no call leaves the process (hard rule 2).

function Get-SfDeciderFileName {
    <# The two files of the decider workflow: the data the model reads, and the answer it writes. The prompt names both. #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Input = 'decider-input.json'; Answer = 'decider-answer.json' }
}

function Get-SfDeciderPromptText {
    <#
        The decider's fixed prompt, Templates/decider.prompt.md, with line
        feeds only. It is in the module copy of the default branch, so the
        decider workflow reads it from there, never from a job branch.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $file = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'Templates' 'decider.prompt.md'))
    [System.IO.File]::ReadAllText($file) -replace "`r`n", "`n"
}

function Get-SfDeciderInputSchemaText {
    <# The decider-input schema (Read-SfFactorySchema). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    Read-SfFactorySchema -Path 'schemas/decider-input.schema.json'
}

function Test-SfDeciderReason {
    <#
        True when a reason is one plain sentence (the owner-words skill): a
        text with no space at either end, no control character, format
        character (a direction override) or line break of any kind, at most
        25 words (the limit of a description), a period at the end, no
        question mark, no exclamation mark, and no other period before a
        space, also with a quote mark or a bracket between them. A dot inside
        a word, as in a file name, is not an end of a sentence. Anything else
        is false.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Reason)
    if ($Reason -isnot [string] -or -not $Reason) { return $false }
    if ($Reason -ne $Reason.Trim() -or $Reason -match '[\p{C}\p{Zl}\p{Zp}]') { return $false }
    if (-not $Reason.EndsWith('.', [System.StringComparison]::Ordinal) -or $Reason -match '[!?]') { return $false }
    if ($Reason -match '[.][^\w\s]*\s') { return $false }
    @($Reason -split '\s+').Count -le 25
}

function Get-SfDeciderRun {
    <#
    .SYNOPSIS
        Says whether one run of the decider workflow answers for a job ticket.
    .DESCRIPTION
        -Question: the comment id of the question that started this run. The
        run answers no other question: an old run can still work when the
        owner repaired the item and the coordinator asked again (design
        section 6, A run answers only its own question).
        -Issue: the job ticket, as GitHub gives it (number, title, body).
        -Comments, -TrustedSources, -Owners, -CoordinatorSources, -Now: as
        for Get-SfJobFactsAnswer, which this function asks. So the trust
        rules of the question record and of the answer are one rule.
        Returns Answer, Item, ItemPath and Cause (one plain sentence):
        - ask: the coordinator's question for this job ticket and the item of
          its title waits for an answer (Get-SfJobFactsAnswer says waits), and
          -Question is a question that counts and is less than 30 minutes old.
          It need not be the newest: two coordinator runs can write two, and
          the coordinator starts the oldest one after a stop.
          Item is the item ID. ItemPath is the item file that the job ticket
          names (Get-SfJobTicketItemPath), or $null.
        - skip: no such question waits, the decider answered already, the answers
          are Not known, or the title names no item. The run writes nothing.
        It throws when the job ticket is not a GitHub issue: the read failed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][long]$Question,
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter()][AllowNull()][object[]]$TrustedSources,
        [Parameter()][AllowNull()][string[]]$Owners,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter()][AllowNull()][object]$Now
    )
    $number = if ($Issue -is [System.Collections.IDictionary]) { $Issue['number'] } else { $null }
    if (($number -isnot [int] -and $number -isnot [long]) -or $number -lt 1) { throw 'The job ticket is not a GitHub issue. The decider writes no answer.' }
    $skip = { param($cause) [pscustomobject]@{ Answer = 'skip'; Item = $null; ItemPath = $null; Cause = $cause } }
    $item = Get-SfJobItemId -Title $(if ($Issue['title'] -is [string]) { $Issue['title'] } else { $null })
    if (-not $item) { return (& $skip 'The title of the job ticket names no item.') }
    $read = Get-SfJobFactsAnswer -Comments $Comments -Job $number -Item $item -TrustedSources $TrustedSources -Owners $Owners -CoordinatorSources $CoordinatorSources -Now $Now
    switch -CaseSensitive ($read.Result) {
        'waits' {
            $own = @($read.Questions | Where-Object { $_.Id -eq $Question -and ($Now - $_.At).TotalMinutes -lt (Get-SfDeciderAnswerMinutes) })
            if (-not $own.Count) { return (& $skip 'The question of this run does not wait for an answer.') }
            return [pscustomobject]@{ Answer = 'ask'; Item = $item; ItemPath = (Get-SfJobTicketItemPath -Issue $Issue); Cause = $null }
        }
        'answer' { return (& $skip 'The decider answered already.') }
    }
    & $skip $(if ($read.Cause) { [string]$read.Cause } else { 'No question of the coordinator waits for an answer.' })
}

function New-SfDeciderInput {
    <#
    .SYNOPSIS
        The data that the decider's model reads for one job ticket (schema
        decider-input), as JSON text.
    .DESCRIPTION
        -Issue: the job ticket, as GitHub gives it. -Item: the item ID that
        Get-SfDeciderRun gave. -ItemFile: the item file read from the
        default branch (path, found, text), or $null when the read failed. -Settings: main's settings file, as Read-SfTargetSettings
        gives it (the defaults filled in), or $null when it was not read.
        Returns Json and Cause. When there is no item file to read or no
        definition of complexity, Json is $null and Cause is one plain
        sentence. A failed read is never "no item file" (hard rule 13): the
        rule is Get-SfJobItemText, as for routing and the intake step. The workflow then runs no model and writes a not-sure
        answer with that cause (New-SfDeciderAnswerComment -NotSureCause).
        It throws for a job ticket number or an item that is not an item ID,
        or when the schema refuses the document.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Item,
        [Parameter()][AllowNull()][object]$ItemFile,
        [Parameter()][AllowNull()][object]$Settings
    )
    $number = if ($Issue -is [System.Collections.IDictionary]) { $Issue['number'] } else { $null }
    if (($number -isnot [int] -and $number -isnot [long]) -or $number -lt 1 -or $Item -cnotmatch '^[A-Z][A-Z0-9-]*-[0-9]+$') {
        throw 'The job ticket has no number, or the item is not an item ID. The decider gives no data to the model.'
    }
    $none = { param($cause) [pscustomobject]@{ Json = $null; Cause = $cause } }
    if ((Get-SfJobItemText -Issue $Issue -ItemFile $ItemFile).Why) {
        $named = Get-SfJobTicketItemPath -Issue $Issue
        if (-not $named) { return (& $none 'The job ticket text does not name one item file.') }
        if ($ItemFile -is [System.Collections.IDictionary] -and $ItemFile['path'] -ceq $named -and $ItemFile['found'] -eq $false) {
            return (& $none 'The default branch does not have the item file of the job ticket.')
        }
        return (& $none 'The decider could not read the item file.')
    }
    $definition = {
        param($kind)
        if ($null -eq $Settings -or $null -eq $Settings.PSObject.Properties['complexity']) { return $null }
        $entry = $Settings.complexity[$kind]
        if ($entry -is [System.Collections.IDictionary] -and $entry['definition'] -is [string] -and $entry['definition'].Trim()) { $entry['definition'] } else { $null }
    }
    $simple = & $definition 'simple'
    $complex = & $definition 'complex'
    if (-not $simple -or -not $complex) { return (& $none 'The decider could not read the definitions of complexity in the settings file.') }
    $doc = [ordered]@{
        schemaVersion = 1
        issue         = [long]$number
        item          = $Item
        jobTicket     = [ordered]@{ title = $(if ($Issue['title'] -is [string]) { $Issue['title'] } else { '' }); body = $Issue['body'] }
        itemFile      = [ordered]@{ path = $ItemFile['path']; text = $ItemFile['text'] }
        complexity    = [ordered]@{ simple = $simple; complex = $complex }
    }
    # Each angle bracket is written as its JSON escape, as in the answer
    # comment, so no text of the data looks like a marker to a reader.
    $json = $doc | ConvertTo-Json -Depth 5 -EscapeHandling EscapeHtml
    if (@(Get-SfSchemaProblem -Json $json -SchemaText (Get-SfDeciderInputSchemaText)).Count) { throw 'The decider-input schema refuses the data. The decider gives no data to the model.' }
    [pscustomobject]@{ Json = $json; Cause = $null }
}

function New-SfDeciderAnswerComment {
    <#
    .SYNOPSIS
        The body of the decider's answer comment, built by the factory from
        the answer data that the model wrote.
    .DESCRIPTION
        -AnswerText: the text of the answer file that the model wrote, or
        $null when it wrote none. -Issue and -Item: the job ticket and the
        item that Get-SfDeciderRun gave; the answer is always for them.
        -NotSureCause: the Cause of New-SfDeciderInput. $null means no cause:
        the model answer is read. With a cause, every fact is not-sure with
        it, and the model answer is not read. The intake answer counts as a
        fact in these rules (SF-INTAKE-READY-1).
        The rules, so the comment is always one answer the reader reads:
        - A text that ConvertFrom-SfJobFactsAnswer refuses (no text, not
          one JSON object, an answer outside the fixed set, a field the
          schema does not know, another job ticket or item, another schema
          version) makes every fact not-sure, with one fixed reason.
        - A fact whose reason is not one plain sentence (Test-SfDeciderReason)
          is not-sure, with one fixed reason. The other facts stay.
        - What "done" means (doneMeans) is one more such answer. Sentences
          that break a rule (ConvertTo-SfDoneMeans) make only it not-sure,
          with the rule as its reason. The comment never holds a sentence
          that breaks a rule (SF-DONE-MEANS-INTAKE-1).
        The body comes from New-SfJobFactsAnswerComment, so a model never
        writes the markers. It throws for a job ticket number or an item
        that is not an item ID, and for a cause that is not one plain
        sentence: the workflow then writes no comment.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][object]$AnswerText,
        [Parameter(Mandatory)][long]$Issue,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Item,
        # An object, not a string: PowerShell turns $null into '' for a string.
        [Parameter()][AllowNull()][object]$NotSureCause
    )
    if ($Issue -lt 1 -or $Item -cnotmatch '^[A-Z][A-Z0-9-]*-[0-9]+$') { throw 'The job ticket has no number, or the item is not an item ID. The decider writes no answer comment.' }
    $unread = 'The factory could not read the answer of the model, so the decider is not sure.'
    $badReason = 'The reason of the model was not one plain sentence, so the decider is not sure.'
    $facts = 'intake', 'scope', 'complexity', 'risk'
    $doc = [ordered]@{ schemaVersion = 3; issue = $Issue; item = $Item }
    $allNotSure = {
        param($why)
        foreach ($fact in $facts) { $doc[$fact] = [ordered]@{ answer = 'not-sure'; reason = $why } }
        $doc['doneMeans'] = [ordered]@{ answer = 'not-sure'; sentences = @(); reason = $why }
    }
    if ($null -ne $NotSureCause) {
        if (-not (Test-SfDeciderReason -Reason $NotSureCause)) { throw 'The cause is not one plain sentence. The decider writes no answer comment.' }
        & $allNotSure $NotSureCause
    }
    else {
        $read = ConvertFrom-SfJobFactsAnswer -Json $AnswerText -Issue $Issue -Item $Item
        if ($read.Cause) { & $allNotSure $unread }
        else {
            $model = ([string]$AnswerText) | ConvertFrom-Json -AsHashtable -NoEnumerate
            foreach ($fact in $facts) {
                $reason = $model[$fact]['reason']
                $doc[$fact] = if (Test-SfDeciderReason -Reason $reason) { [ordered]@{ answer = [string]$model[$fact]['answer']; reason = $reason } }
                else { [ordered]@{ answer = 'not-sure'; reason = $badReason } }
            }
            $written = ([string]$model['doneMeans']['answer'] -ceq 'written')
            $done = ConvertTo-SfDoneMeans -Answer $(if ($written) { 'written' } else { 'not sure' }) -Sentences $model['doneMeans']['sentences']
            $field = [ordered]@{ answer = $done.DoneMeans['answer']; sentences = @($done.DoneMeans['sentences']); reason = $model['doneMeans']['reason'] }
            if ($written -and $done.NeedsOwner) { $field['reason'] = $done.Reason }
            elseif (-not (Test-SfDeciderReason -Reason $field['reason'])) { $field['answer'] = 'not-sure'; $field['reason'] = $badReason }
            $doc['doneMeans'] = $field
        }
    }
    New-SfJobFactsAnswerComment -Answer $doc
}
