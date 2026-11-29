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

function Get-SfCiRunFinding {
    <#
        Checks the CI result runs for ONE commit. Gives $null when every run
        on that commit is completed with success, or one reason.

        A commit can have more than one CI result run (one from a push, one
        from a pull request: measured in factory-sandbox). Every run on the
        commit must pass; a run on another commit is not proof for this one
        and is left out. No run on the commit refuses.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$CiResult,
        [Parameter(Mandatory)][string]$Commit,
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
    }

    $short = Get-SfShortCommit $Commit
    $onCommit = @($runs | Where-Object { $_['commit'] -ceq $Commit })
    if ($onCommit.Count -eq 0) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text "${Label}: no run is on commit $short."
    }
    # A completed run that did not pass is a fact; it is said before a run
    # that has not finished yet.
    $notPassed = @($onCommit | Where-Object { $_['status'] -ceq 'completed' -and $_['conclusion'] -cne 'success' })
    if ($notPassed.Count) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: {1} of {2} runs on commit {3} did not pass.' -f $Label, $notPassed.Count, $onCommit.Count, $short)
    }
    $unfinished = @($onCommit | Where-Object { $_['status'] -cne 'completed' })
    if ($unfinished.Count) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: {1} of {2} runs on commit {3} did not finish.' -f $Label, $unfinished.Count, $onCommit.Count, $short)
    }
    $null
}

function Get-SfRecordFinding {
    <#
        Checks a review, a security pass or a layer-2 scan record against the
        head commit. Gives $null when the record is found, its verdict is
        exactly the passing verdict, and it is for the head commit; otherwise
        one reason. A verdict on an older commit is not proof for the head.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$Record,
        [Parameter(Mandatory)][string]$HeadCommit,
        [Parameter(Mandatory)][string]$Check,
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][string]$PassVerdict,
        [Parameter(Mandatory)][string]$NotKnownText,
        [Parameter(Mandatory)][string]$NoneText,
        [Parameter(Mandatory)][string]$NotPassText,
        [Parameter(Mandatory)][string]$PassName
    )
    $notKnown = New-SfGuardReason -Check $Check -Outcome notKnown -Text $NotKnownText
    if ($Record -isnot [System.Collections.IDictionary]) { return $notKnown }
    $found = $Record['found']
    if ($found -isnot [bool]) { return $notKnown }
    if (-not $found) { return New-SfGuardReason -Check $Check -Outcome refused -Text $NoneText }
    $verdict = $Record['verdict']
    $commit = $Record['commit']
    if ($verdict -isnot [string] -or -not (Test-SfCommitId $commit)) { return $notKnown }
    if ($verdict -cne $PassVerdict) { return New-SfGuardReason -Check $Check -Outcome refused -Text $NotPassText }
    if ($commit -cne $HeadCommit) {
        return New-SfGuardReason -Check $Check -Outcome refused -Text ('{0}: the {1} is for commit {2}, not for the head commit {3}.' -f $Label, $PassName, (Get-SfShortCommit $commit), (Get-SfShortCommit $HeadCommit))
    }
    $null
}
