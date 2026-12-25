# The intake step: the coordinator writes the job fact labels (design section
# 4, The job facts and The intake step; SF-ROUTE-INPUTS-1).
#
# The coordinator is the one writer of the labels scope:one-job or
# scope:feature, complexity:simple or complexity:complex, and risk:risky. The
# decider writes only its answers, one document in the schema
# job-facts-answer. Get-SfJobFactsAnswer (DeciderAnswer.ps1, SF-DECIDER-1)
# reads it from a trusted decider comment. The rules, each with its test in
# tests/unit/JobFacts.Tests.ps1 or tests/unit/DeciderAnswer.Tests.ps1:
#   - While the decider runs (a question less than 30 minutes old and no
#     answer), the job waits at To sort with no label and not for the owner.
#   - Only a fact with no label is written. A label on the job ticket stays,
#     whoever wrote it, so the owner's own label is the answer. Two labels of
#     one kind, or a value outside the fixed words, is Not known.
#   - The risk rules come first (the Paths line and the risky paths, the rule
#     that routing uses). The decider can only raise the risk.
#   - Anything but a good answer for this job ticket and item is "not sure"
#     for each fact: no label for that fact, and the job waits for the owner
#     (CLAUDE.md hard rule 13).
#   - The decider is read for every job at To sort: only it gives the intake
#     answer. Only the answer eligible, with every fact there and nothing left
#     to write, says ready, and only that moves the job to Ready
#     (SF-INTAKE-READY-1). Anything else is a wait for the owner, whose
#     reason says what the owner can do.
#   - The sentences of what "done" means go into the status comment before
#     the job can be ready, one time. An answer that is not written is a wait
#     for the owner (SF-DONE-MEANS-INTAKE-1).
#   - The step adds labels and never removes one, so a run that stops after
#     the label call adds nothing in the next run (hard rule 3).
#
# Every function is pure: no call leaves the process (hard rule 2).

function Get-SfJobFactsAnswerSchemaText {
    <# The job-facts-answer schema (Get-SfFactoryFilePath says where it is). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $schemaPath = Get-SfFactoryFilePath -Path 'schemas/job-facts-answer.schema.json'
    [System.IO.File]::ReadAllText($schemaPath)
}

function ConvertFrom-SfJobFactsAnswer {
    <#
    .SYNOPSIS
        Reads the decider's answers about the job facts of one job ticket.
    .DESCRIPTION
        -Json is the document as text (schema job-facts-answer), or $null when
        the decider gave no answer. -Issue and -Item are the job ticket's
        number and item ID. Returns Intake (eligible, not-for-the-factory or
        not-sure), Scope (one-job, feature or not-sure),
        Complexity (simple, complex or not-sure), Risk (normal, risky or
        not-sure), DoneMeans (answer, written or not-sure, and sentences, as
        the decider gave them; $null when a Cause is there) and Cause: $null
        for a document that the reader accepts, or
        one plain sentence that says why each answer is not sure:
        - no answer, or an answer that is not text;
        - text that is not one JSON object, or that the schema refuses (an
          answer outside the fixed set or in other case, a field the schema
          does not know, a field that is missing);
        - a schema version that the reader does not know, by its number;
        - a document for another job ticket or another item.
        The reasons of the decider never go into a Cause: the decider reads
        an item file that anybody with write access can change.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][object]$Json,
        [Parameter(Mandatory)][long]$Issue,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$Item
    )
    $none = { param($cause) [pscustomobject]@{ Intake = 'not-sure'; Scope = 'not-sure'; Complexity = 'not-sure'; Risk = 'not-sure'; DoneMeans = $null; Cause = $cause } }
    $badForm = 'The answer of the decider does not have the form of its schema.'
    if ($Json -isnot [string] -or -not $Json.Trim()) { return (& $none 'The decider gave no answer.') }
    try { $doc = $Json | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop }
    catch { return (& $none $badForm) }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $none $badForm) }
    # A version the reader does not know is refused by its number (the
    # schemas-and-contracts skill). Only a whole number goes into the words.
    # Version 1 had no intake answer (SF-INTAKE-READY-1), and version 2 had
    # no answer for what "done" means (SF-DONE-MEANS-INTAKE-1).
    $version = $doc['schemaVersion']
    if (($version -is [int] -or $version -is [long]) -and $version -ne 3) {
        return (& $none "The answer of the decider has the schema version $version. The coordinator reads only version 3.")
    }
    # Test-Json's answer alone is not enough: it can answer True and still
    # write an error (measured in tests/unit/Schemas.Tests.ps1), so every
    # error it writes counts as a refusal.
    $tjErrors = $null
    $ok = Test-Json -Json $Json -Schema (Get-SfJobFactsAnswerSchemaText) -ErrorAction SilentlyContinue -ErrorVariable tjErrors
    if (-not $ok -or @($tjErrors).Count) { return (& $none $badForm) }
    if ([long]$doc['issue'] -ne $Issue -or -not $Item -or [string]$doc['item'] -cne $Item) { return (& $none 'The answer of the decider is for another job ticket or item.') }
    [pscustomobject]@{
        Intake     = [string]$doc['intake']['answer']
        Scope      = [string]$doc['scope']['answer']
        Complexity = [string]$doc['complexity']['answer']
        Risk       = [string]$doc['risk']['answer']
        DoneMeans  = [ordered]@{ answer = [string]$doc['doneMeans']['answer']; sentences = @($doc['doneMeans']['sentences']) }
        Cause      = $null
    }
}

function Test-SfJobFactsNeedDecider {
    <#
        True when a job at To sort needs an answer of the decider (design
        section 4, The intake step): every job does, also with each fact on a
        label, because only the decider gives the intake answer
        (SF-INTAKE-READY-1). False when a scope or complexity label is Not
        known: Get-SfJobFactsWrite says so before it reads the decider, so
        the coordinator then asks nothing. A feature needs no complexity
        label, so its complexity labels are not read.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels)
    $scopes = @($Labels | Where-Object { $_ -ilike 'scope:*' })
    if ($scopes.Count -gt 1 -or ($scopes.Count -eq 1 -and $scopes[0] -cnotin 'scope:one-job', 'scope:feature')) { return $false }
    if ($scopes -ccontains 'scope:feature') { return $true }
    $levels = @($Labels | Where-Object { $_ -ilike 'complexity:*' })
    $levels.Count -eq 0 -or ($levels.Count -eq 1 -and $levels[0] -cin 'complexity:simple', 'complexity:complex')
}

function Get-SfIntakeOwnerWords {
    <#
        What the owner can do for a job that the decider did not call
        eligible (design section 4, What the owner can do for such a job), or
        for which it did not write what "done" means (SF-DONE-MEANS-INTAKE-1).
        Each reason of such a wait ends with it: with only the wait label
        removed, the job waits again with the same reason.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'To build the job, the owner writes the scope and complexity labels that the job still needs. Then the owner changes its state label to Ready, and removes the label that makes the job wait. To stop the job, the owner closes the job ticket.'
}

function Get-SfRiskAccepted {
    <#
    .SYNOPSIS
        Whether the owner accepted a normal risk that the decider was not
        sure of (design section 4, The intake step; SF-INTAKE-READY-1).
    .DESCRIPTION
        No label says normal, so the owner accepts it by ending the wait.
        -ShownReason: the reason of the wait for the owner that the status
        comment shows, or $null when it shows none. -Series:
        Get-SfDeciderSeries for that wait. True only when the reason names
        this doubt, so the owner could read it, and an owner ended the wait
        after the answer that the job has now came (-AnswerAt, its time or
        $null). The status can still show the wait of an older answer: a run
        that asked the decider again can stop before it writes the status.
        So the end of that wait accepts nothing for the new answer.
        -TitleChangedAt: the newest change of the title, however old
        (Get-SfTitleChangedTime), or $null. The owner may then have ended the
        wait of a title with no item ID, which the status comment cannot show
        (SF-STATUS-NO-ITEM-1). So the shown reason must name that change.
        The reason must also say that the removal accepts the risk
        (Get-SfRiskAcceptWords). A reason with a second doubt, about the
        intake or what "done" means, says another act: set Ready by hand. A
        new answer can end that doubt before the owner removes the label.
        An owner who ended another wait (a failed read, a step that stopped)
        accepted nothing. Everything else is false: the job waits for the
        owner with the reason.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()][AllowNull()][object]$ShownReason,
        [Parameter()][AllowNull()][object]$Series,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$AnswerAt,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$TitleChangedAt
    )
    if ($ShownReason -isnot [string] -or -not $ShownReason.Contains((Get-SfRiskNotSureWords)) -or $null -eq $Series) { return $false }
    if (-not $ShownReason.Contains((Get-SfRiskAcceptWords))) { return $false }
    if ($null -ne $TitleChangedAt -and -not $ShownReason.Contains((Get-SfTitleChangedWords -At $TitleChangedAt))) { return $false }
    $Series.State -ceq 'open' -and $null -ne $Series.After -and $null -ne $AnswerAt -and $Series.After -gt $AnswerAt
}

function Get-SfRiskNotSureWords {
    <# The sentences for a risk that the decider is not sure of. Get-SfRiskAccepted finds them again in the status comment. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'Risk: Not known. The decider is not sure.'
}

function Get-SfRiskAcceptWords {
    <# The sentence that says what accepts a normal risk. Get-SfRiskAccepted finds it again in the status comment. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'To accept a normal risk, the owner removes the label that makes the job wait.'
}

function Get-SfTitleChangedWords {
    <#
        The sentence that names the newest change of the title in the reason
        of a risk doubt. Get-SfRiskAccepted finds it again in the status
        comment. The time also makes the reason new, so the step table writes
        the status comment again (Build-SfNextStepResult writes no status that
        is there already).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][DateTimeOffset]$At)
    'The title of the job ticket changed at {0} UTC.' -f $At.UtcDateTime.ToString('yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-SfTitleChangedTime {
    <#
        The time of the newest change of the title in the issue events of a
        job ticket (every page): Known and Time ($null with no change). GitHub
        gives an event "renamed" for each change of the title, in the REST API
        for issue events (its page "Issue event types", read 2026-12-25 in
        github/docs). Whoever made it, and whatever the titles were, it counts.
        Known is $false when the events were not read, or when an event has no
        name or a renamed event has no time.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Events)
    $unknown = [pscustomobject]@{ Known = $false; Time = $null }
    if ($Events -isnot [System.Collections.IList]) { return $unknown }
    $newest = $null
    foreach ($one in $Events) {
        if ($one -isnot [System.Collections.IDictionary] -or $one['event'] -isnot [string]) { return $unknown }
        if ($one['event'] -cne 'renamed') { continue }
        $at = ConvertTo-SfControlEventTime $one['created_at']
        if ($null -eq $at) { return $unknown }
        if ($null -eq $newest -or $at -gt $newest) { $newest = $at }
    }
    [pscustomobject]@{ Known = $true; Time = $(if ($null -ne $newest) { [DateTimeOffset]$newest } else { $null }) }
}

function Get-SfJobFactsWrite {
    <#
    .SYNOPSIS
        The job fact labels that the coordinator writes for a job at To sort
        (design section 4, The intake step).
    .DESCRIPTION
        -Issue: the job ticket as GitHub gives it (number, title, body,
        labels). -ItemFile: @{ path; found; text }, the item file from the
        default branch, or $null. -Settings: what Read-SfTargetSettings gave
        back, or $null. -Answer: the decider's answers as JSON text, or $null
        when there is none. -DeciderRead: what Get-SfJobFactsAnswer read
        from the job ticket's comments (Result, Text, Cause; SF-DECIDER-1).
        When it is given, -Answer is not read: answer gives its Text; waits
        gives a wait at To sort with its Cause, no label and no owner, when
        the decider is read; none and not-known make each fact that the
        decider gives not sure, with the Cause; any other read is not sure
        too. A waits with the property Ask (do, question, branch; Read-SfDeciderAsk)
        gives the facts document the key ask, for the step ask-decider
        (SF-DECIDER-FIRE-1).
        -RiskAccepted: the owner accepted a normal risk that the decider was
        not sure of (Get-SfRiskAccepted). -TitleChangedAt: the newest change of
        the title, which the reason of the risk doubt must name (Get-SfRiskAcceptedState),
        or $null.
        -StoredDoneMeans: the field doneMeans that the status comment holds,
        or $null when there is no status comment (SF-DONE-MEANS-INTAKE-1).
        Returns the step table's facts document: add (the labels to add, at
        most one of each kind), needsOwner, and reason (a plain sentence).
        One key more, ready ($true), only when the decider says eligible,
        every fact is there, nothing is to add and nothing needs the owner:
        the step table then moves the job to Ready (SF-INTAKE-READY-1).
        One key more, doneMeans (answer, sentences), when an answer for what
        "done" means is to be stored: the words that Set-SfStatusDoneMeans
        reads. It is never beside ready.
        - What "done" means (design section 4): a stored answer stays. With
          none stored, a written answer is stored. One that is not written
          waits for the owner, and is stored only for an eligible intake and
          one job. The risk is not accepted while it is not written. A
          feature needs none.
        - A scope or complexity label on the job ticket stays, whatever the
          decider says. Two of one kind, or a value outside the fixed words,
          is Not known: nothing is added.
        - The decider is read for each job: only it gives the intake answer.
          An answer other than eligible makes the job wait for the owner.
        - A feature gets only its scope label.
        - Risk: a risk: label stays. Else the rules: a risky Paths entry
          adds risk:risky. Else the decider: risky adds the label,
          normal adds none, and not sure waits for the owner until
          -RiskAccepted. Rules that cannot be read are Not known,
          unless the decider says risky.
        - Each fact with no label and no answer is Not known: the job waits
          for the owner, and the reason names the fact.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object]$Issue,
        [Parameter()][AllowNull()][object]$ItemFile,
        [Parameter()][AllowNull()][object]$Settings,
        [Parameter()][AllowNull()][AllowEmptyString()][object]$Answer,
        [Parameter()][AllowNull()][object]$DeciderRead,
        [Parameter()][bool]$RiskAccepted = $false,
        [Parameter()][AllowNull()][Nullable[DateTimeOffset]]$TitleChangedAt,
        [Parameter()][AllowNull()][object]$StoredDoneMeans
    )
    $notKnown = { param($why) [ordered]@{ add = [string[]]@(); needsOwner = $true; reason = $why } }
    $labels = @()
    $number = [long]0
    $title = $null
    if ($Issue -is [System.Collections.IDictionary]) {
        $labels = [string[]](Get-SfAppLabelName -Issue $Issue)
        if ($Issue['number'] -is [int] -or $Issue['number'] -is [long]) { $number = [long]$Issue['number'] }
        $title = [string]$Issue['title']
    }

    # ---- the labels on the job ticket: the words and the case of routing ----
    $scope = $null
    $scopes = @($labels | Where-Object { $_ -ilike 'scope:*' })
    if ($scopes.Count -gt 1) { return (& $notKnown 'Not known: the job ticket has more than one scope label.') }
    if ($scopes.Count -eq 1) {
        $scope = @{ 'scope:one-job' = 'one-job'; 'scope:feature' = 'feature' }[$scopes[0]]
        if (-not $scope -or $scopes[0] -cne "scope:$scope") { return (& $notKnown 'Not known: the scope label of the job ticket is not one job or a feature.') }
    }
    $complexity = $null
    if ($scope -cne 'feature') {
        $levels = @($labels | Where-Object { $_ -ilike 'complexity:*' })
        if ($levels.Count -gt 1) { return (& $notKnown 'Not known: the job ticket has more than one complexity label.') }
        if ($levels.Count -eq 1) {
            $complexity = @{ 'complexity:simple' = 'simple'; 'complexity:complex' = 'complex' }[$levels[0]]
            if (-not $complexity -or $levels[0] -cne "complexity:$complexity") { return (& $notKnown 'Not known: the complexity label of the job ticket is not simple or complex.') }
        }
    }

    # ---- the decider: read for each job, for the intake answer ----
    # The read of the decider's comments (Get-SfJobFactsAnswer;
    # SF-DECIDER-1), when the caller gives one: an answer is read as
    # its text; while the decider runs, the job waits at To sort and no
    # label is written; anything else is not sure, with its cause.
    $readCause = $null
    if ($PSBoundParameters.ContainsKey('DeciderRead')) {
        $Answer = $null
        $result = if ($null -ne $DeciderRead -and $null -ne $DeciderRead.PSObject.Properties['Result']) { [string]$DeciderRead.Result } else { $null }
        $said = if ($null -ne $DeciderRead -and $null -ne $DeciderRead.PSObject.Properties['Cause'] -and $DeciderRead.Cause -is [string] -and $DeciderRead.Cause) { $DeciderRead.Cause } else { $null }
        switch -CaseSensitive ($result) {
            'answer' { $Answer = $DeciderRead.Text }
            'waits' {
                if ($said) {
                    $waits = [ordered]@{ add = [string[]]@(); needsOwner = $false; reason = $said }
                    if ($null -ne $DeciderRead.PSObject.Properties['Ask']) { $waits['ask'] = $DeciderRead.Ask }
                    return $waits
                }
            }
            { $_ -cin 'none', 'not-known' } { $readCause = $said }
        }
        if ($result -cne 'answer' -and -not $readCause) { $readCause = 'The coordinator could not read the answer of the decider.' }
    }
    $decider = if ($readCause) { [pscustomobject]@{ Intake = 'not-sure'; Scope = 'not-sure'; Complexity = 'not-sure'; Risk = 'not-sure'; DoneMeans = $null; Cause = $readCause } }
    else { ConvertFrom-SfJobFactsAnswer -Json $Answer -Issue $number -Item (Get-SfJobItemId -Title $title) }
    # Two trusted answers that agree: the sentences are of the oldest one
    # (design section 4, The step at intake). An oldest answer that does not
    # count makes the whole answer not sure, never a guess.
    if (-not $decider.Cause -and $null -ne $DeciderRead -and $null -ne $DeciderRead.PSObject.Properties['FirstText'] -and $DeciderRead.FirstText -cne $Answer) {
        $first = ConvertFrom-SfJobFactsAnswer -Json $DeciderRead.FirstText -Issue $number -Item (Get-SfJobItemId -Title $title)
        if ($first.Cause) { $decider = $first } else { $decider.DoneMeans = $first.DoneMeans }
    }
    $cause = if ($decider.Cause) { $decider.Cause } else { 'The decider is not sure.' }
    $add = [System.Collections.Generic.List[string]]::new()
    $words = [System.Collections.Generic.List[string]]::new()
    $unknown = [System.Collections.Generic.List[string]]::new()
    $acceptRisk = $false

    if (-not $scope) {
        if ($decider.Scope -cin 'one-job', 'feature') {
            $scope = $decider.Scope
            $add.Add("scope:$scope")
            $words.Add($(if ($scope -ceq 'feature') { 'Scope: a feature.' } else { 'Scope: one job.' }))
        }
        else { $unknown.Add("Scope: Not known. $cause") }
    }
    # What "done" means (design section 4, The step at intake;
    # SF-DONE-MEANS-INTAKE-1). The first answer that is stored stays.
    $store = $null
    $doneWhy = $null
    $storedAnswer = if ($StoredDoneMeans -is [System.Collections.IDictionary]) { [string]$StoredDoneMeans['answer'] } else { 'none' }
    if ($scope -cne 'feature' -and $storedAnswer -cne 'written') {
        if ($storedAnswer -cne 'none') { $doneWhy = 'What "done" means: Not known. The first answer of the decider was not sure, and it stays.' }
        elseif ($null -ne $decider.DoneMeans) {
            $word = if ($decider.DoneMeans['answer'] -ceq 'not-sure') { 'not sure' } else { $decider.DoneMeans['answer'] }
            $said = ConvertTo-SfDoneMeans -Answer $word -Sentences $decider.DoneMeans['sentences']
            if ($said.NeedsOwner) {
                $doneWhy = 'What "done" means: Not known. ' + $said.Reason
                if ($word -ceq 'not sure') { $doneWhy += ' Its answer on the job ticket says why.' }
            }
            # Not sure stays for good, so it is stored only when nothing
            # else is missing that a new answer can still give.
            if (-not $said.NeedsOwner -or ($decider.Intake -ceq 'eligible' -and $scope -ceq 'one-job')) {
                $store = [ordered]@{ answer = $word; sentences = [object[]]@($decider.DoneMeans['sentences']) }
            }
        }
    }
    # A feature goes to no builder (design section 4a): its child items get
    # their own facts, so it gets no complexity and no risk label.
    if ($scope -cne 'feature') {
        if (-not $complexity) {
            if ($decider.Complexity -cin 'simple', 'complex') {
                $add.Add("complexity:$($decider.Complexity)")
                $words.Add($(if ($decider.Complexity -ceq 'simple') { 'Complexity: Simple.' } else { 'Complexity: Complex.' }))
            }
            else { $unknown.Add("Complexity: Not known. $cause") }
        }
        # Any risk: label makes the job risky, and the coordinator never
        # lowers it. In any case, as routing and the step table read it.
        if (-not (Test-SfRiskLabel -Labels $labels)) {
            $item = Get-SfJobItemText -Issue $Issue -ItemFile $ItemFile
            $rules = if ($null -ne $item.Why) { [pscustomobject]@{ Risky = $null; Why = $item.Why } } else { Get-SfItemPathsRisk -Text $item.Text -Settings $Settings }
            if ($rules.Risky -eq $true -or $decider.Risk -ceq 'risky') {
                $add.Add('risk:risky')
                $words.Add('Risk: risky.')
            }
            elseif ($null -ne $rules.Why) {
                # "Not known: the item file has no Paths line." becomes "Risk:
                # Not known. The item file has no Paths line."
                $rest = ([string]$rules.Why) -replace '^Not known: ', ''
                $unknown.Add('Risk: Not known. ' + $rest.Substring(0, 1).ToUpperInvariant() + $rest.Substring(1))
            }
            elseif ($decider.Risk -cne 'normal' -and ($decider.Cause -or -not $RiskAccepted -or $doneWhy)) {
                $unknown.Add($(if ($decider.Cause) { "Risk: Not known. $cause" } else { Get-SfRiskNotSureWords }))
                $acceptRisk = (-not $decider.Cause)
            }
        }
    }

    # The intake answer (design section 4, The intake answer;
    # SF-INTAKE-READY-1). The decider's reason is never copied: anybody with
    # write access can change the item file that the decider reads.
    $intakeWhy = $null
    if ($decider.Intake -cne 'eligible') {
        $said = 'Its answer on the job ticket says why.'
        $intakeWhy = if ($decider.Intake -ceq 'not-for-the-factory') { "Intake: the decider says that the job is not for the factory. $said" }
        elseif ($decider.Cause) { "Intake: Not known. $cause" }
        else { "Intake: Not known. $cause $said" }
    }

    if ($unknown.Count -or $intakeWhy -or $doneWhy) {
        $why = [System.Collections.Generic.List[string]]::new()
        foreach ($u in $unknown) { $why.Add($u) }
        if ($unknown.Count -and $add.Count) { $why.Add('The coordinator wrote the other job facts.') }
        if ($doneWhy) { $why.Add($doneWhy) }
        if ($intakeWhy) { $why.Add($intakeWhy) }
        if ($intakeWhy -or $doneWhy) { $why.Add((Get-SfIntakeOwnerWords)) }
        elseif ($acceptRisk) {
            # Only with the sentence that says what the removal does. A wait
            # for the intake or for "done" says another thing, so its end must
            # not count for the title change.
            if ($null -ne $TitleChangedAt) { $why.Add((Get-SfTitleChangedWords -At $TitleChangedAt)) }
            $why.Add((Get-SfRiskAcceptWords))
        }
        $waits = [ordered]@{ add = [string[]]$add.ToArray(); needsOwner = $true; reason = ($why -join ' ') }
        if ($store) { $waits['doneMeans'] = $store }
        return $waits
    }
    if ($add.Count) {
        $facts = [ordered]@{ add = [string[]]$add.ToArray(); needsOwner = $false; reason = 'The coordinator wrote the job facts. ' + ($words -join ' ') }
        if ($store) { $facts['doneMeans'] = $store }
        return $facts
    }
    # A run stopped between the labels and the status: the sentences first.
    if ($store) { return [ordered]@{ add = [string[]]@(); needsOwner = $false; reason = 'The coordinator stored what "done" means for the job. The job facts are known.'; doneMeans = $store } }
    [ordered]@{ add = [string[]]@(); needsOwner = $false; reason = 'The decider says that the factory can do the job. The job facts are known. The job is at Ready.'; ready = $true }
}
