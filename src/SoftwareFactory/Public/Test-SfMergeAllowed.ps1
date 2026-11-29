function Test-SfMergeAllowed {
    <#
        .SYNOPSIS
            The guard's entry point (SF-GUARD-1): reads a merge proof as JSON
            and gives the guard decision as JSON.
        .DESCRIPTION
            The proof is schemas/merge-proof.schema.json; the decision is
            schemas/guard-decision.schema.json. Both cross a part boundary, so
            both are JSON text, never live objects (CLAUDE.md hard rule 1).

            The decision is "allow" only when every check passed for the exact
            head commit. The merge call must carry the decision's headCommit;
            if anyone pushed after the checks, GitHub refuses the merge
            (design section 5). This function never throws: a proof it cannot
            read is refused as Not known (hard rule 13).
        .PARAMETER ProofJson
            The merge proof document as JSON text.
        .EXAMPLE
            $decision = Test-SfMergeAllowed -ProofJson $proofJson | ConvertFrom-Json -AsHashtable
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowNull()][AllowEmptyString()][string]$ProofJson)

    $proof = $null
    try {
        if (-not [string]::IsNullOrWhiteSpace($ProofJson)) {
            # -NoEnumerate keeps a JSON list as one list, so it is refused as
            # a list and not read as its first item.
            $proof = ConvertFrom-Json -InputObject $ProofJson -AsHashtable -NoEnumerate -ErrorAction Stop
        }
    }
    catch { $proof = $null }

    # One field name two times in one object: ConvertFrom-Json keeps the last
    # value with no error, so the guard would read a proof nobody can see
    # whole. It is refused, and nothing else is checked.
    if ($null -ne $proof -and (Test-SfJsonDuplicateName -Json $ProofJson)) {
        $reasons = [System.Collections.Generic.List[object]]::new()
        $reasons.Add((New-SfGuardReason -Check proof -Outcome notKnown -Text 'Merge proof: Not known. One field name is two times in one object of the proof.'))
        return (ConvertTo-Json -InputObject (New-SfGuardDecisionDocument -HeadCommit $null -PullRequest $null -Reasons $reasons) -Depth 10 -Compress)
    }

    ConvertTo-Json -InputObject (Get-SfGuardDecision -Proof $proof) -Depth 10 -Compress
}
