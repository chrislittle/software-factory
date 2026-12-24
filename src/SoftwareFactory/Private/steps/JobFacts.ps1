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
#   - The step adds labels and never removes one, so a run that stops after
#     the label call adds nothing in the next run (hard rule 3).
#
# Every function is pure: no call leaves the process (hard rule 2).

function Get-SfJobFactsAnswerSchemaText {
    <# The job-facts-answer schema, read from schemas/ in the same clone as the module. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $schemaPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' '..' '..' 'schemas' 'job-facts-answer.schema.json'))
    [System.IO.File]::ReadAllText($schemaPath)
}

function ConvertFrom-SfJobFactsAnswer {
    <#
    .SYNOPSIS
        Reads the decider's answers about the job facts of one job ticket.
    .DESCRIPTION
        -Json is the document as text (schema job-facts-answer), or $null when
        the decider gave no answer. -Issue and -Item are the job ticket's
        number and item ID. Returns Scope (one-job, feature or not-sure),
        Complexity (simple, complex or not-sure), Risk (normal, risky or
        not-sure) and Cause: $null for a document that the reader accepts, or
        one plain sentence that says why each fact is not sure:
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
    $none = { param($cause) [pscustomobject]@{ Scope = 'not-sure'; Complexity = 'not-sure'; Risk = 'not-sure'; Cause = $cause } }
    $badForm = 'The answer of the decider does not have the form of its schema.'
    if ($Json -isnot [string] -or -not $Json.Trim()) { return (& $none 'The decider gave no answer.') }
    try { $doc = $Json | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop }
    catch { return (& $none $badForm) }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $none $badForm) }
    # A version the reader does not know is refused by its number (the
    # schemas-and-contracts skill). Only a whole number goes into the words.
    $version = $doc['schemaVersion']
    if (($version -is [int] -or $version -is [long]) -and $version -ne 1) {
        return (& $none "The answer of the decider has the schema version $version. The coordinator reads only version 1.")
    }
    # Test-Json's answer alone is not enough: it can answer True and still
    # write an error (measured in tests/unit/Schemas.Tests.ps1), so every
    # error it writes counts as a refusal.
    $tjErrors = $null
    $ok = Test-Json -Json $Json -Schema (Get-SfJobFactsAnswerSchemaText) -ErrorAction SilentlyContinue -ErrorVariable tjErrors
    if (-not $ok -or @($tjErrors).Count) { return (& $none $badForm) }
    if ([long]$doc['issue'] -ne $Issue -or -not $Item -or [string]$doc['item'] -cne $Item) { return (& $none 'The answer of the decider is for another job ticket or item.') }
    [pscustomobject]@{
        Scope      = [string]$doc['scope']['answer']
        Complexity = [string]$doc['complexity']['answer']
        Risk       = [string]$doc['risk']['answer']
        Cause      = $null
    }
}

function Test-SfJobFactsNeedDecider {
    <#
        True when a job at To sort has a fact that only the decider gives
        (design section 4, The intake step): no scope label, or the scope one
        job and no complexity label. A label outside the fixed words is Not
        known before the decider is read (Get-SfJobFactsWrite), so it is
        false here: the coordinator then asks nothing.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels)
    $scopes = @($Labels | Where-Object { $_ -ilike 'scope:*' })
    $levels = @($Labels | Where-Object { $_ -ilike 'complexity:*' })
    if (-not $scopes.Count) { return ($levels.Count -eq 0 -or ($levels.Count -eq 1 -and $levels[0] -cin 'complexity:simple', 'complexity:complex')) }
    $scopes.Count -eq 1 -and $scopes[0] -ceq 'scope:one-job' -and -not $levels.Count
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
        Returns the step table's facts document: add (the labels to add, at
        most one of each kind), needsOwner, and reason (a plain sentence).
        - A scope or complexity label on the job ticket stays, and the
          decider is not read for it. Two of one kind, or a value outside the
          fixed words, is Not known: nothing is added.
        - The decider is read only when the scope label is missing, or the
          complexity label of one job is missing.
        - A feature gets only its scope label.
        - Risk: a risk: label stays. Else the rules: a risky Paths entry
          adds risk:risky. Else the decider, when it was read: risky adds the
          label, normal adds none. Rules that cannot be read are Not known,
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
        [Parameter()][AllowNull()][object]$DeciderRead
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

    # ---- the decider: read only for a missing scope or complexity ----
    $decider = $null
    if (-not $scope -or ($scope -ceq 'one-job' -and -not $complexity)) {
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
        $decider = if ($readCause) { [pscustomobject]@{ Scope = 'not-sure'; Complexity = 'not-sure'; Risk = 'not-sure'; Cause = $readCause } }
        else { ConvertFrom-SfJobFactsAnswer -Json $Answer -Issue $number -Item (Get-SfJobItemId -Title $title) }
    }
    $cause = if ($null -ne $decider -and $decider.Cause) { $decider.Cause } else { 'The decider is not sure.' }
    $add = [System.Collections.Generic.List[string]]::new()
    $words = [System.Collections.Generic.List[string]]::new()
    $unknown = [System.Collections.Generic.List[string]]::new()

    if (-not $scope) {
        if ($decider.Scope -cin 'one-job', 'feature') {
            $scope = $decider.Scope
            $add.Add("scope:$scope")
            $words.Add($(if ($scope -ceq 'feature') { 'Scope: a feature.' } else { 'Scope: one job.' }))
        }
        else { $unknown.Add("Scope: Not known. $cause") }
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
        # lowers it. With its case, as routing and the step table read it.
        if (-not @($labels | Where-Object { $_ -clike 'risk:*' }).Count) {
            $item = Get-SfJobItemText -Issue $Issue -ItemFile $ItemFile
            $rules = if ($null -ne $item.Why) { [pscustomobject]@{ Risky = $null; Why = $item.Why } } else { Get-SfItemPathsRisk -Text $item.Text -Settings $Settings }
            $deciderRisk = if ($null -ne $decider) { $decider.Risk } else { $null }
            if ($rules.Risky -eq $true -or $deciderRisk -ceq 'risky') {
                $add.Add('risk:risky')
                $words.Add('Risk: risky.')
            }
            elseif ($null -ne $rules.Why) {
                # "Not known: the item file has no Paths line." becomes "Risk:
                # Not known. The item file has no Paths line."
                $rest = ([string]$rules.Why) -replace '^Not known: ', ''
                $unknown.Add('Risk: Not known. ' + $rest.Substring(0, 1).ToUpperInvariant() + $rest.Substring(1))
            }
            elseif ($null -ne $decider -and $deciderRisk -cne 'normal') { $unknown.Add("Risk: Not known. $cause") }
        }
    }

    if ($unknown.Count) {
        $why = $unknown -join ' '
        if ($add.Count) { $why += ' The coordinator wrote the other job facts.' }
        return [ordered]@{ add = [string[]]$add.ToArray(); needsOwner = $true; reason = $why }
    }
    if ($add.Count) { return [ordered]@{ add = [string[]]$add.ToArray(); needsOwner = $false; reason = 'The coordinator wrote the job facts. ' + ($words -join ' ') } }
    [ordered]@{ add = [string[]]@(); needsOwner = $false; reason = 'The job facts are on the job ticket. The job waits for the intake answer of the decider.' }
}
