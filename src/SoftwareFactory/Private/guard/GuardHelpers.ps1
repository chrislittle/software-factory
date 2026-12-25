# Small pure helpers of the guard (SF-GUARD-1). No external call: the guard
# reads only the merge proof document it is given (CLAUDE.md hard rule 2).

function Test-SfCommitId {
    <#
        True when the value is a full commit id: 40 characters, 0-9 and a-f
        in lower case, as merge-proof.schema.json says. Anything else is not
        readable, and a check that needs it is Not known.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Value)
    ($Value -is [string]) -and ($Value -cmatch '^[0-9a-f]{40}$')
}

function Get-SfShortCommit {
    <# The first 7 characters of a commit id, for a sentence the owner reads. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Commit)
    $Commit.Substring(0, 7)
}

function New-SfGuardReason {
    <# One reason of a guard decision, in the shape guard-decision.schema.json gives. #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)][string]$Check,
        [Parameter(Mandatory)][ValidateSet('refused', 'notKnown')][string]$Outcome,
        [Parameter(Mandatory)][string]$Text
    )
    [ordered]@{ check = $Check; outcome = $Outcome; text = $Text }
}

function Join-SfGuardPart {
    <#
        Joins a list of any length for one reason of the guard, inside a
        length limit (SF-CI-RESULT-STEP-1). The status comment keeps only
        whole reasons (Get-SfGuardRefusalWords), so one reason that lists
        every place can hide all the reasons. Every reason that joins a list
        with no fixed length uses this function.

        The contract:
        - All parts, joined with -Separator, when they fit in -Limit
          characters. No part gives an empty text.
        - Otherwise the first parts, in their order, as many as fit together
          with -More. In -More, {0} is how many parts are not shown.
        - When not even the first part fits with -More: -None, where {0} is
          how many parts there are. With no -None, the first part stays in
          full, over the limit, and -More after it when there are others.
        - A part is never cut. The caller keeps -None and -More short: only
          the first part with no -None can make the text longer than -Limit.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Parts,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Separator,
        [Parameter(Mandatory)][int]$Limit,
        [Parameter(Mandatory)][string]$More,
        [string]$None = ''
    )
    $whole = $Parts -join $Separator
    if ($whole.Length -le $Limit) { return $whole }
    $kept = 0
    $length = 0
    for ($i = 0; $i -lt $Parts.Count - 1; $i++) {
        if ($i) { $length += $Separator.Length }
        $length += $Parts[$i].Length
        if ($length -gt $Limit) { break }
        if ($length + ($More -f ($Parts.Count - $i - 1)).Length -le $Limit) { $kept = $i + 1 }
    }
    if (-not $kept) {
        if ($None) { return ($None -f $Parts.Count) }
        if ($Parts.Count -eq 1) { return $whole }
        $kept = 1
    }
    (@($Parts | Select-Object -First $kept) -join $Separator) + ($More -f ($Parts.Count - $kept))
}

function Test-SfGuardList {
    <#
        True when the value is a list (a JSON array). A string is not a list,
        and neither is a hashtable.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Value)
    ($Value -is [System.Collections.IList]) -and ($Value -isnot [string])
}

function Test-SfGuardSource {
    <#
        True when the value is the source of a record, in the shape of a
        trusted source of the settings file: a kind and a login (text that is
        not empty), and a performedViaGitHubApp that is given, as text that is
        not empty or as null. A source that does not say its GitHub App is not
        readable: "no GitHub App" and "not said" are two answers.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Value)
    if ($Value -isnot [System.Collections.IDictionary]) { return $false }
    if ($Value['kind'] -isnot [string] -or $Value['kind'].Length -eq 0) { return $false }
    if ($Value['login'] -isnot [string] -or $Value['login'].Length -eq 0) { return $false }
    if (-not $Value.Contains('performedViaGitHubApp')) { return $false }
    $app = $Value['performedViaGitHubApp']
    ($null -eq $app) -or (($app -is [string]) -and $app.Length -gt 0)
}

function Get-SfChangedPath {
    <#
        Every path the pull request changes: each path, and the old path of
        each renamed file, so a file moved out of a risky path still counts
        as a change to that path. Gives $null when the list is not readable or
        is empty: a pull request with no changed file is more likely a failed
        read than a real change, so it is Not known (SF-GUARD-1 review).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][object]$ChangedFiles)
    if (-not (Test-SfGuardList $ChangedFiles) -or $ChangedFiles.Count -eq 0) { return $null }
    $paths = [System.Collections.Generic.List[string]]::new()
    foreach ($file in $ChangedFiles) {
        if ($file -isnot [System.Collections.IDictionary]) { return $null }
        $path = $file['path']
        if ($path -isnot [string] -or $path.Length -eq 0) { return $null }
        $paths.Add($path)
        if ($file.Contains('previousPath')) {
            $old = $file['previousPath']
            if ($old -isnot [string] -or $old.Length -eq 0) { return $null }
            $paths.Add($old)
        }
    }
    , $paths.ToArray()
}

function Test-SfJsonDuplicateName {
    <#
        True when one object anywhere in the JSON text has one field name two
        times. ConvertFrom-Json keeps only the last value of a name given two
        times, with no error (measured, PowerShell 7.6.10, 2026-11-28), so a
        proof with two head commits would be read as the second one. Names are
        compared exactly, as JSON compares them. Gives $false for text that is
        not JSON: the caller refuses that text by itself.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Json)
    try { $document = [System.Text.Json.JsonDocument]::Parse($Json) }
    catch { return $false }
    try {
        $stack = [System.Collections.Generic.Stack[System.Text.Json.JsonElement]]::new()
        $stack.Push($document.RootElement)
        while ($stack.Count) {
            $element = $stack.Pop()
            if ($element.ValueKind -eq [System.Text.Json.JsonValueKind]::Object) {
                $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($property in $element.EnumerateObject()) {
                    if (-not $names.Add($property.Name)) { return $true }
                    $stack.Push($property.Value)
                }
            }
            elseif ($element.ValueKind -eq [System.Text.Json.JsonValueKind]::Array) {
                foreach ($item in $element.EnumerateArray()) { $stack.Push($item) }
            }
        }
        $false
    }
    finally { $document.Dispose() }
}

function Get-SfCiRunFinding {
    <#
        Checks the CI result runs for ONE commit. Gives $null when every run
        on that commit is completed with success, or one reason.

        A commit can have more than one CI result run (one from a push, one
        from a pull request: measured in factory-sandbox). Every run on the
        commit must pass; a run on another commit is not proof for this one
        and is left out. No run on the commit refuses.

        Merge proof version 5 (SF-CI-RESULT-READ-1): each run is a job named
        CI result of a GitHub Actions workflow run, with the workflow file of
        its run. Only GitHub Actions makes a workflow job, so a run has no
        GitHub App field.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$CiResult,
        [Parameter(Mandatory)][string]$Commit,
        [Parameter(Mandatory)][string]$WorkflowPath,
        [Parameter(Mandatory)][string]$Check,
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][string]$NotKnownText
    )
    $notKnown = New-SfGuardReason -Check $Check -Outcome notKnown -Text $NotKnownText
    if ($CiResult -isnot [System.Collections.IDictionary]) { return $notKnown }
    $runs = $CiResult['runs']
    if (-not (Test-SfGuardList $runs)) { return $notKnown }
    foreach ($run in $runs) {
        if ($run -isnot [System.Collections.IDictionary]) { return $notKnown }
        if (-not (Test-SfCommitId $run['commit'])) { return $notKnown }
        if ($run['status'] -isnot [string]) { return $notKnown }
        if ($null -ne $run['conclusion'] -and $run['conclusion'] -isnot [string]) { return $notKnown }
        # The workflow file must be said, as text or as null: "no workflow
        # file" and "not said" are two answers.
        if (-not $run.Contains('workflowPath')) { return $notKnown }
        if ($null -ne $run['workflowPath'] -and $run['workflowPath'] -isnot [string]) { return $notKnown }
    }
    $workflowRuns = $CiResult['workflowRuns']
    if (-not (Test-SfGuardList $workflowRuns)) { return $notKnown }
    foreach ($run in $workflowRuns) {
        if ($run -isnot [System.Collections.IDictionary]) { return $notKnown }
        if (-not (Test-SfCommitId $run['commit'])) { return $notKnown }
        if ($run['status'] -isnot [string]) { return $notKnown }
        if ($null -ne $run['conclusion'] -and $run['conclusion'] -isnot [string]) { return $notKnown }
        if (-not $run.Contains('workflowPath')) { return $notKnown }
        if ($null -ne $run['workflowPath'] -and $run['workflowPath'] -isnot [string]) { return $notKnown }
    }

    # Only a CI result job of the CI workflow counts (SF-MERGE-PROOF-1,
    # SF-CI-RESULT-READ-1). A CI result job of any other workflow is left
    # out, whatever it says: a branch with a new workflow can make one. Each
    # field is compared character by character: -ceq took a run of a file
    # whose name only looks like the CI workflow's (SF-CI-RESULT-STEP-1).
    $short = Get-SfShortCommit $Commit
    $onCommit = @($runs | Where-Object { (Test-SfSameText $_['commit'] $Commit) -and (Test-SfSameText $_['workflowPath'] $WorkflowPath) })
    if ($onCommit.Count -eq 0) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text "${Label}: no run of the CI workflow by GitHub Actions is on commit $short."
    }
    # A completed run that did not pass is a fact; it is said before a run
    # that has not finished yet.
    $notPassed = @($onCommit | Where-Object { (Test-SfSameText $_['status'] 'completed') -and -not (Test-SfSameText $_['conclusion'] 'success') })
    if ($notPassed.Count) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: {1} of {2} runs on commit {3} did not pass.' -f $Label, $notPassed.Count, $onCommit.Count, $short)
    }
    $unfinished = @($onCommit | Where-Object { -not (Test-SfSameText $_['status'] 'completed') })
    if ($unfinished.Count) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: {1} of {2} runs on commit {3} did not finish.' -f $Label, $unfinished.Count, $onCommit.Count, $short)
    }

    # Every workflow run of the CI workflow on the commit passed too. A step
    # can make a check run named CI result through the Checks API with the
    # workflow's own token, so a passing CI result run alone is not proof
    # (SF-MERGE-PROOF-1 review). Whether the jobs list of a workflow run can
    # show such a check run is not measured yet (SF-CI-CHECKRUN-PROBE-1).
    $ciRuns = @($workflowRuns | Where-Object { (Test-SfSameText $_['commit'] $Commit) -and (Test-SfSameText $_['workflowPath'] $WorkflowPath) })
    if ($ciRuns.Count -eq 0) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text "${Label}: no workflow run of the CI workflow is on commit $short."
    }
    $notPassed = @($ciRuns | Where-Object { (Test-SfSameText $_['status'] 'completed') -and -not (Test-SfSameText $_['conclusion'] 'success') })
    if ($notPassed.Count) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: {1} of {2} workflow runs of the CI workflow on commit {3} did not pass.' -f $Label, $notPassed.Count, $ciRuns.Count, $short)
    }
    $unfinished = @($ciRuns | Where-Object { -not (Test-SfSameText $_['status'] 'completed') })
    if ($unfinished.Count) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: {1} of {2} workflow runs of the CI workflow on commit {3} did not finish.' -f $Label, $unfinished.Count, $ciRuns.Count, $short)
    }
    $null
}

function Get-SfCiWorkflowUnknownText {
    <#
        Why the guard does not know which workflow on main is the CI, or $null
        when it does (SF-CI-RESULT-STEP-1, review round 1). $NotRead is the
        proof's list of the workflow files on main that the factory could not
        read: one of them can hold the CI result job, so any one is enough.
        Each path goes into the sentence. So a path in another form than one
        of a workflow file, or a very long one, is only counted, and the
        sentence names three paths at most. The readiness check names all.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Path, [Parameter()][AllowNull()][object]$NotRead)
    $plain = 'Not known. The guard could not read which workflow on main has the CI result job.'
    if (-not (Test-SfGuardList $NotRead)) { return $plain }
    if ($NotRead.Count) {
        $named = @($NotRead | Where-Object { $_ -is [string] -and $_.Length -le 100 -and $_ -cmatch '^\.github/workflows/[A-Za-z0-9._ -]+\.ya?ml\z' } | Select-Object -First 3)
        $more = $NotRead.Count - $named.Count
        $files = if (-not $named.Count) { "$more of the workflow files on main" } else { "these workflow files on main: $($named -join ', ')$(if ($more) { " and $more more" })" }
        return "Not known. The guard cannot read $files. One of them can hold the CI result job. Write each one in a form that the factory reads: see the section The CI result job of the factory's docs/agent-guide.md. The readiness check names the line or the job."
    }
    if ($Path -isnot [string] -or $Path.Length -eq 0) { return $plain }
    $null
}

function Get-SfCiResultJobFinding {
    <#
        Checks the CI result job of the CI workflow, as the head commit holds
        it (SF-CI-RESULT-NEEDS-1). Gives $null when the job is there, needs
        every other job of its workflow, runs with if: always(), no job of
        the workflow has continue-on-error, and nothing differs from the
        factory's own job; otherwise one reason. A job
        that CI result does not need can fail while CI result passes, so a
        pass would not cover the whole CI. A job with continue-on-error can
        pass when a step in it failed (SF-CI-CONTINUE-ON-ERROR-1). A CI
        result job with another script can pass when a job it needs failed
        (SF-CI-RESULT-STEP-1).

        The names of the jobs go into the sentence, so each one
        must be a job id as GitHub writes it (letters, digits, _ and -):
        anything else is not readable, and never put into a sentence.

        Each reason says what is wrong and what the owner does. It gives one
        kind of fault at a time: after a correction, the guard names the next.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter()][AllowNull()][object]$CiResultJob)
    $notKnown = New-SfGuardReason -Check ciResult -Outcome notKnown -Text 'CI result: Not known. The guard could not read the CI result job of the CI workflow on the head commit.'
    if ($CiResultJob -isnot [System.Collections.IDictionary]) { return $notKnown }
    if (-not $CiResultJob.Contains('found')) { return $notKnown }
    $found = $CiResultJob['found']
    # null: the file is there, and the writer could not be sure of the job.
    if ($null -eq $found) {
        return New-SfGuardReason -Check ciResult -Outcome notKnown -Text 'CI result: Not known. The text of the CI workflow on the head commit is not clear to the guard. Write it in plain YAML, with one job named CI result: its name on one line and not as a block text, each quoted value on one line, no tag, no tab, no alias in that job, and no key or job id two times.'
    }
    if ($found -isnot [bool]) { return $notKnown }
    if (-not $found) {
        return New-SfGuardReason -Check ciResult -Outcome refused -Text "CI result: the CI workflow on the head commit has no CI result job. Copy the job from the section The CI result job of the factory's docs/agent-guide.md."
    }
    $missing = $CiResultJob['missingNeeds']
    $hasAlways = $CiResultJob['hasAlways']
    if (-not (Test-SfGuardList $missing) -or $hasAlways -isnot [bool]) { return $notKnown }
    # A document with no such field is not one that this version's writer made.
    if (-not $CiResultJob.Contains('continueOnError')) { return $notKnown }
    $continueOnError = $CiResultJob['continueOnError']
    if ($null -ne $continueOnError -and -not (Test-SfGuardList $continueOnError)) { return $notKnown }
    # A code that the guard does not know is not one that this version wrote.
    $differences = $CiResultJob['differences']
    if (-not (Test-SfGuardList $differences)) { return $notKnown }
    $differenceTexts = @(foreach ($code in $differences) { Get-SfCiResultDifferenceText -Code $code })
    if (@($differenceTexts | Where-Object { $_ }).Count -ne $differences.Count) { return $notKnown }
    foreach ($jobId in @($missing) + @(if ($null -ne $continueOnError) { $continueOnError })) {
        if ($jobId -isnot [string] -or $jobId -cnotmatch '^[A-Za-z_][A-Za-z0-9_-]*$') { return $notKnown }
    }
    # The limit of each list below. The status comment holds 1000 characters.
    # The longest text around a list is 200 characters (continue-on-error),
    # so a reason has at most 600. "The guard refused the merge." takes 29
    # with a space, and "The guard gave <n> more reasons." takes 31 with a
    # space and a count of one digit. 1000 - 600 - 29 - 31 leaves 340: room
    # for a space and another reason of 300 characters. The longest
    # difference has 204 characters and the text after it 74, so the first
    # difference always fits in full.
    $listLimit = 400
    $moreJobs = ' and {0} more. The guard names the others after you correct these'
    $noJobFits = '{0} in total, and the first name is too long to show here'
    if ($missing.Count) {
        return New-SfGuardReason -Check ciResult -Outcome refused -Text ('CI result: the CI result job on the head commit does not need these jobs: {0}. Add every other job of the workflow to the needs of the CI result job.' -f (Join-SfGuardPart -Parts $missing -Separator ', ' -Limit $listLimit -More $moreJobs -None $noJobFits))
    }
    if (-not $hasAlways) {
        return New-SfGuardReason -Check ciResult -Outcome refused -Text 'CI result: the if: of the CI result job on the head commit is not exactly always(), so GitHub can skip the job when a job it needs fails. Set the if of the CI result job to always().'
    }
    # null: the writer could not read the workflow by the rules of YAML.
    if ($null -eq $continueOnError) {
        return New-SfGuardReason -Check ciResult -Outcome notKnown -Text 'CI result: Not known. The guard could not read if a job of the CI workflow on the head commit has continue-on-error. Write that workflow in plain YAML: each quoted value on one line, no tag and no tab.'
    }
    if ($continueOnError.Count) {
        return New-SfGuardReason -Check ciResult -Outcome refused -Text ('CI result: these jobs of the CI workflow on the head commit have continue-on-error: {0}. Such a job can pass when a test in it fails. Remove continue-on-error from each job and each step of the workflow.' -f (Join-SfGuardPart -Parts $continueOnError -Separator ', ' -Limit $listLimit -More $moreJobs -None $noJobFits))
    }
    if ($differenceTexts.Count) {
        return New-SfGuardReason -Check ciResult -Outcome refused -Text ('CI result: the CI result job on the head commit is not in the form that the guard accepts. {0}' -f (Join-SfGuardPart -Parts $differenceTexts -Separator ' ' -Limit $listLimit -More ' Other differences: {0}. The guard names the others after you correct these.'))
    }
    $null
}

function Get-SfCalledFileFinding {
    <#
        Checks the files of the repository that the CI workflow calls, as the
        head commit holds them (SF-CI-CALLED-FILES-1): one reason when a place
        in one has continue-on-error, and one when the factory could not
        follow each of them. No reason when neither is there. A null, or an
        entry in a form that this version does not write, is Not known.

        A branch chose the names in the entries. Get-SfCalledFilePlace and
        Get-SfCalledFileProblemText put only plain names into a sentence, and
        -Short cuts the long ones.

        The limits of the two lists (Join-SfGuardPart). The status comment
        holds 1000 characters. The text around the places has 201 characters
        and the text around the problems 185. With 180 and 370 for the lists,
        both reasons, "The guard refused the merge." and two spaces have 966
        at most: room for a short reason more. The longest place has 112
        characters and the longest problem 307, so the first one always fits
        in full, with the count of the others.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$CalledFiles)
    $notKnown = New-SfGuardReason -Check ciResult -Outcome notKnown -Text 'CI result: Not known. The guard could not read the files that the CI workflow calls on the head commit. Use only letters, digits, ., _, - and / in the names of the called files and their jobs, and then try again.'
    if ($CalledFiles -isnot [System.Collections.IDictionary]) { return $notKnown }
    $soft = $CalledFiles['continueOnError']
    $problems = $CalledFiles['notKnown']
    if (-not (Test-SfGuardList $soft) -or -not (Test-SfGuardList $problems)) { return $notKnown }
    if ($soft.Count) {
        $places = @(foreach ($entry in $soft) { Get-SfCalledFilePlace -Entry $entry -Short })
        if (@($places | Where-Object { $_ }).Count -ne $soft.Count) { $notKnown }
        else {
            New-SfGuardReason -Check ciResult -Outcome refused -Text ('CI result: these places in files that the CI workflow calls on the head commit have continue-on-error: {0}. A test can fail there, and CI result still passes. Remove continue-on-error, or set it to false.' -f (Join-SfGuardPart -Parts $places -Separator ', ' -Limit 180 -More ' and {0} more'))
        }
    }
    if ($problems.Count) {
        $texts = @(foreach ($entry in $problems) { Get-SfCalledFileProblemText -Entry $entry -Short })
        if (@($texts | Where-Object { $_ }).Count -ne $problems.Count) { $notKnown }
        else {
            New-SfGuardReason -Check ciResult -Outcome notKnown -Text ("CI result: Not known. The guard cannot follow each file that the CI workflow calls on the head commit. {0} See the section The files that the CI calls of the factory's docs/agent-guide.md." -f (Join-SfGuardPart -Parts $texts -Separator ' ' -Limit 370 -More ' Other problems: {0}.'))
        }
    }
}

function Get-SfRecordFinding {
    <#
        Checks a review, a security pass or a layer-2 scan record against the
        head commit. Gives $null when the record is found, its verdict is
        exactly the passing verdict, and it is for the head commit; otherwise
        one reason. A verdict on an older commit is not proof for the head.

        A record counts only when its source is trusted: its kind is the kind
        this check needs, and its kind, login AND performedViaGitHubApp match
        one trusted source of the settings file exactly. Words alone
        ("Verdict: SHIP") from another login, from the trusted login with no
        GitHub App (the owner by hand), or from a trusted source of another
        kind, are not proof. The trusted sources come from Read-SfTargetSettings,
        which checked their shape; never from the proof writer.

        -OtherRoleLogins (SF-VERDICT-SOURCE-1, design section 5, One identity
        for each role): the logins that a builder, the coordinator or the
        decider can post as (Get-SfOtherRoleLogin). The caller gives them only when the factory
        merges by itself. A trusted record whose login is one of them, in any
        case, is refused with -SharedText: a builder could have written it.
        Empty, the check is off, as it was before.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$Record,
        [Parameter()][AllowNull()][object]$TrustedSources,
        [Parameter(Mandatory)][string]$HeadCommit,
        [Parameter(Mandatory)][string]$Check,
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][string]$SourceKind,
        [Parameter(Mandatory)][string]$PassVerdict,
        [Parameter(Mandatory)][string]$NotKnownText,
        [Parameter(Mandatory)][string]$NoneText,
        [Parameter(Mandatory)][string]$NotPassText,
        [Parameter(Mandatory)][string]$NotTrustedText,
        [Parameter(Mandatory)][string]$PassName,
        [AllowEmptyCollection()][string[]]$OtherRoleLogins = @(),
        [string]$SharedText = ''
    )
    if (@($OtherRoleLogins).Count -and -not $SharedText) { throw 'Get-SfRecordFinding needs -SharedText with -OtherRoleLogins.' }
    $notKnown = New-SfGuardReason -Check $Check -Outcome notKnown -Text $NotKnownText
    if ($Record -isnot [System.Collections.IDictionary]) { return $notKnown }
    $found = $Record['found']
    if ($found -isnot [bool]) { return $notKnown }
    if (-not $found) { return New-SfGuardReason -Check $Check -Outcome refused -Text $NoneText }
    $verdict = $Record['verdict']
    $commit = $Record['commit']
    if ($verdict -isnot [string] -or -not (Test-SfCommitId $commit)) { return $notKnown }
    $source = $Record['source']
    if (-not (Test-SfGuardSource $source)) { return $notKnown }
    $trusted = @(@($TrustedSources) | Where-Object {
            $_ -is [System.Collections.IDictionary] -and
            $_['kind'] -ceq $SourceKind -and
            $_['login'] -ceq $source['login'] -and
            $_['performedViaGitHubApp'] -ceq $source['performedViaGitHubApp']
        })
    if ($source['kind'] -cne $SourceKind -or $trusted.Count -eq 0) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text $NotTrustedText
    }
    # A login compares without its case here: GitHub logins ignore case, and
    # a refusal must not miss an owner written in another case.
    if (@($OtherRoleLogins) -contains [string]$source['login']) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text $SharedText
    }
    if ($verdict -cne $PassVerdict) { return New-SfGuardReason -Check $Check -Outcome refused -Text $NotPassText }
    if ($commit -cne $HeadCommit) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: the {1} is for commit {2}, not for the head commit {3}.' -f $Label, $PassName, (Get-SfShortCommit $commit), (Get-SfShortCommit $HeadCommit))
    }
    $null
}

function Get-SfTestRecordFinding {
    <#
        Checks the test record (SF-FAIL-BEFORE-PASS-AFTER-1; design section
        5, The test record). Gives $null when the record is found, comes from
        a trusted source of the kind testRecord, says exactly PROVEN, is for
        the head commit, and its base commit is the merge base of the proof;
        otherwise one reason.

        The trust, the verdict and the head commit are checked by
        Get-SfRecordFinding, as for every record. Two things are the test
        record's own:
        - the base commit. A PROVEN record for another base says nothing
          about this pull request's old code;
        - the reason for a verdict that is not PROVEN names what the record
          says and the commit it says it for (SF-CHECK-SAYS-WHERE-1). Only
          the three other verdicts of the fixed set have their own sentence;
          the verdict text itself never goes into a sentence.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$Record,
        [Parameter()][AllowNull()][object]$TrustedSources,
        [Parameter(Mandatory)][string]$HeadCommit,
        [Parameter()][AllowNull()][object]$MergeBaseCommit,
        [AllowEmptyCollection()][string[]]$OtherRoleLogins = @(),
        [Parameter(Mandatory)][string]$SharedText
    )
    $notKnownText = 'Test record: Not known. The guard could not read the test record.'
    $notPassText = 'Test record: the verdict is not PROVEN.'
    if ($Record -is [System.Collections.IDictionary] -and $Record['found'] -eq $true) {
        # A found record that does not name its base commit is not readable.
        if (-not (Test-SfCommitId $Record['baseCommit'])) { return New-SfGuardReason -Check testRecord -Outcome notKnown -Text $notKnownText }
        if (Test-SfCommitId $Record['commit']) {
            $onCommit = Get-SfShortCommit $Record['commit']
            $onBase = Get-SfShortCommit $Record['baseCommit']
            switch -CaseSensitive ($Record['verdict']) {
                'PASSES ON BASE' { $notPassText = "Test record: each new or changed test passed on the base commit $onBase. At least one must fail on that commit." }
                'FAILS ON HEAD' { $notPassText = "Test record: a new or changed test failed on commit $onCommit." }
                'NO TEST' { $notPassText = "Test record: commit $onCommit adds or changes no test, and the branch changes a path that needs a test record." }
            }
        }
    }
    $finding = Get-SfRecordFinding -Record $Record -TrustedSources $TrustedSources -HeadCommit $HeadCommit -Check testRecord -Label 'Test record' -SourceKind testRecord -PassVerdict 'PROVEN' -PassName 'PROVEN verdict' `
        -NotKnownText $notKnownText `
        -NoneText 'Test record: the branch changes a path that needs a test record, and the job ticket has none.' `
        -NotPassText $notPassText `
        -NotTrustedText 'Test record: the record is not from a trusted test record source.' `
        -OtherRoleLogins $OtherRoleLogins -SharedText $SharedText
    if ($finding) { return $finding }

    # From here the record is PROVEN, trusted and for the head commit.
    if (-not (Test-SfCommitId $MergeBaseCommit)) {
        return New-SfGuardReason -Check testRecord -Outcome notKnown -Text 'Test record: Not known. The guard could not read the merge base of the pull request.'
    }
    if ($Record['baseCommit'] -cne $MergeBaseCommit) {
        return New-SfGuardReason -Check testRecord -Outcome refused -Text ('Test record: the record is for the base commit {0}, not for the merge base {1} of the pull request.' -f (Get-SfShortCommit $Record['baseCommit']), (Get-SfShortCommit $MergeBaseCommit))
    }
    $null
}

function Get-SfGamingAnswerText {
    <#
        The two fixed answers of the gaming line (SF-GAMING-REVIEW-1; design
        section 5, The gaming answer), as the reviewer writes them after
        "Gaming: ". Solves is the one answer the guard allows. The reader of
        the review record, the guard, the merge command and the bootstrap's
        reviewer agent all take the words from here.
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Solves = 'solves the problem'; Games = 'games the checks' }
}

function Get-SfGamingFinding {
    <#
        Checks the gaming answer (SF-GAMING-REVIEW-1; design section 5, The
        gaming answer). Gives $null when the answer is found, comes from a
        trusted source of the kind reviewer, says exactly "solves the
        problem", and is for the head commit; otherwise one reason.

        The trust, the shared identity and the head commit are checked by
        Get-SfRecordFinding, as for every record: the answer is a line of
        the review record, so it counts only from that record's source.
        Three things are the gaming answer's own:
        - no Gaming line (answer null) is "no answer", and refuses;
        - "games the checks" refuses, and names the commit of the review;
        - any other words are Not known: an answer outside the fixed set is
          never read as one of the set. The words never go into a sentence.
        The answer is checked before the commit, as a verdict is.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$Record,
        [Parameter()][AllowNull()][object]$TrustedSources,
        [Parameter(Mandatory)][string]$HeadCommit,
        [AllowEmptyCollection()][string[]]$OtherRoleLogins = @(),
        [Parameter(Mandatory)][string]$SharedText
    )
    $words = Get-SfGamingAnswerText
    $notKnownText = 'Gaming answer: Not known. The guard could not read the gaming answer.'
    $outsideText = 'Gaming answer: Not known. The review gives words outside the two fixed answers.'
    $notPassText = $outsideText
    $asRecord = $Record
    # found must be the boolean true: a text "true" is equal to $true for -eq,
    # and Get-SfRecordFinding reads the raw record as Not known.
    if ($Record -is [System.Collections.IDictionary] -and $Record['found'] -is [bool] -and $Record['found']) {
        # A found answer must say its answer: null (no line) or a text.
        if (-not $Record.Contains('answer')) { return New-SfGuardReason -Check gaming -Outcome notKnown -Text $notKnownText }
        $answer = $Record['answer']
        if ($null -ne $answer -and $answer -isnot [string]) { return New-SfGuardReason -Check gaming -Outcome notKnown -Text $notKnownText }
        $onCommit = if (Test-SfCommitId $Record['commit']) { Get-SfShortCommit $Record['commit'] } else { $null }
        if ($null -eq $answer) { $notPassText = "Gaming answer: the review on commit $onCommit has no Gaming line." }
        elseif ($answer -ceq $words.Games) { $notPassText = "Gaming answer: the review on commit $onCommit says that the fix games the checks." }
        # Get-SfRecordFinding reads a verdict as a text: no line is the
        # empty text, which is never the passing answer.
        $asRecord = [ordered]@{
            found   = $true
            verdict = $(if ($null -eq $answer) { '' } else { $answer })
            commit  = $Record['commit']
            source  = $Record['source']
        }
    }
    $finding = Get-SfRecordFinding -Record $asRecord -TrustedSources $TrustedSources -HeadCommit $HeadCommit -Check gaming -Label 'Gaming answer' -SourceKind reviewer `
        -PassVerdict $words.Solves -PassName ('answer "{0}"' -f $words.Solves) `
        -NotKnownText $notKnownText `
        -NoneText 'Gaming answer: the job ticket has no review with a gaming answer.' `
        -NotPassText $notPassText `
        -NotTrustedText 'Gaming answer: the answer is not from a trusted reviewer.' `
        -OtherRoleLogins $OtherRoleLogins -SharedText $SharedText
    # Words outside the fixed set, from a trusted source: Not known, never a
    # refusal that reads as an answer.
    if ($finding -and $finding['text'] -ceq $outsideText) {
        return New-SfGuardReason -Check gaming -Outcome notKnown -Text $outsideText
    }
    $finding
}