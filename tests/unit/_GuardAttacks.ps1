# The attack list of the guard (SF-GUARD-ATTACK-TESTS-1): read it, build each
# case's merge proof, run the real guard on it, and say what is wrong.
#
# tests/unit/GuardAttacks.Tests.ps1 dot-sources this file in its BeforeAll,
# after it imports the module. Not named *.Tests.ps1 on purpose: Pester
# discovers only test files. The functions here have no Should in them, so a
# mutation check can run them without Pester, and the test asserts on what
# they give back.
#
# The list is tests/fixtures/guard-attacks/attacks.json. It holds its own
# passing proof (baseProof), so a change to schemas/samples/merge-proof.json
# cannot change what an attack starts from.

function Get-SfAttackList {
    <# The attack list as a hashtable. #>
    param([Parameter(Mandatory)][string]$RepoRoot)
    $path = Join-Path $RepoRoot 'tests/fixtures/guard-attacks/attacks.json'
    ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($path)) -AsHashtable
}

function Get-SfAttackSchemaCheck {
    <# Every value of check in the guard decision schema, read from the schema. #>
    param([Parameter(Mandatory)][string]$RepoRoot)
    $path = Join-Path $RepoRoot 'schemas/guard-decision.schema.json'
    $schema = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($path)) -AsHashtable
    @($schema.properties.reasons.items.properties.check.enum)
}

function Get-SfAttackMissingCheck {
    <# The schema check values that no attack case names. #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$SchemaCheck,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Case
    )
    $named = @($Case | ForEach-Object { $_.check })
    @($SchemaCheck | Where-Object { $named -cnotcontains $_ })
}

function Set-SfAttackEdit {
    <#
        Applies one edit of a case to a proof hashtable. The path is a list of
        field names and list indexes. op is set, remove or append. An edit
        whose path does not reach a field throws: a case that changes nothing
        would test the passing proof.
    #>
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Proof,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Edit
    )
    $segments = @($Edit.path)
    if ($segments.Count -lt 1) { throw 'An attack edit has an empty path.' }
    $parent = $Proof
    for ($i = 0; $i -lt $segments.Count - 1; $i++) {
        $segment = $segments[$i]
        if ($segment -is [string]) {
            if (-not ($parent -is [System.Collections.IDictionary] -and $parent.Contains($segment))) { throw "An attack edit names no field '$segment'." }
            $parent = $parent[$segment]
        }
        else {
            if (-not ($parent -is [System.Collections.IList] -and $segment -lt $parent.Count)) { throw "An attack edit names no list item $segment." }
            $parent = $parent[[int]$segment]
        }
    }
    $last = $segments[-1]
    # A copy of the value, never the list's own object: a later edit of a
    # case changes the copy in its proof. Without the copy, a case that edits
    # inside a value of its allowed variant changed the variant for every
    # case after it.
    $value = $Edit.value
    if ($value -is [System.Collections.IDictionary] -or $value -is [System.Collections.IList]) {
        # -InputObject keeps a list of one item a list; -NoEnumerate keeps it
        # a list on the way back.
        $value = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $value -Depth 64) -AsHashtable -NoEnumerate
    }
    switch -CaseSensitive ($Edit.op) {
        'set' {
            if ($last -is [string]) { $parent[$last] = $value }
            else {
                if (-not ($parent -is [System.Collections.IList] -and $last -lt $parent.Count)) { throw "An attack edit names no list item $last." }
                $parent[[int]$last] = $value
            }
        }
        'remove' {
            if (-not ($parent -is [System.Collections.IDictionary] -and $parent.Contains($last))) { throw "An attack edit removes no field '$last'." }
            $parent.Remove($last)
        }
        'append' {
            if (-not ($parent -is [System.Collections.IDictionary] -and $parent[$last] -is [System.Collections.IList])) { throw "An attack edit appends to no list '$last'." }
            $parent[$last] = @($parent[$last]) + @($value)
        }
        default { throw "An attack edit has the op '$($Edit.op)', which is not set, remove or append." }
    }
}

function Get-SfAttackVariant {
    <#
        The allowed variant of baseProof that a case names in "from", or
        $null when the case names none. A variant is a list of edits that the
        guard still allows (the test proves it), for example a factory that
        merges by itself. A name that is no variant throws: the case would
        start from a proof nobody checked.
    #>
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$List,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Case
    )
    if (-not $Case.Contains('from') -or $null -eq $Case.from) { return $null }
    $found = @(@($List.allowedVariants) | Where-Object { $null -ne $_ -and $_.id -ceq $Case.from })
    if ($found.Count -ne 1) { throw "An attack case starts from '$($Case.from)', which is not one allowed variant." }
    $found[0]
}

function New-SfAttackProofJson {
    <#
        The merge proof of one case, as JSON text: a fresh copy of baseProof,
        the edits of the allowed variant that the case names in "from" (if
        any), then the case's own edits.

        A case with raw (SF-GUARD-ATTACK-TESTS-RAW-1) is its own text: its
        lines, joined with a line feed, and nothing else. A proof with one
        field name two times, or a proof that is not an object, cannot come
        from edits on a hashtable.
    #>
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$List,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$Case
    )
    if ($null -ne $Case -and $null -ne $Case.raw) { return (@($Case.raw) -join "`n") }
    $proof = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $List.baseProof -Depth 64) -AsHashtable
    if ($null -ne $Case) {
        $variant = Get-SfAttackVariant -List $List -Case $Case
        if ($null -ne $variant) {
            foreach ($edit in @($variant.edits)) { Set-SfAttackEdit -Proof $proof -Edit $edit }
        }
        foreach ($edit in @($Case.edits | Where-Object { $null -ne $_ })) { Set-SfAttackEdit -Proof $proof -Edit $edit }
    }
    ConvertTo-Json -InputObject $proof -Depth 64
}

function Invoke-SfAttackGuard {
    <#
        Runs the real guard on one proof in two ways, and gives back both
        decisions as hashtables: Get-SfGuardDecision, the function in
        src/SoftwareFactory/Private/guard/, on the proof the entry point
        reads; and Test-SfMergeAllowed, the public entry point that the merge
        command and the coordinator call. Text that is not JSON gives the
        first one no proof, as the entry point does.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$ProofJson)
    # The call operator on the module runs the block in the module scope, as
    # Pester InModuleScope does, and works without Pester (for a mutation run).
    $direct = & (Get-Module SoftwareFactory) {
        param($j)
        $proofTable = $null
        try { $proofTable = ConvertFrom-Json -InputObject $j -AsHashtable -NoEnumerate -ErrorAction Stop } catch { $proofTable = $null }
        ConvertTo-Json -InputObject (Get-SfGuardDecision -Proof $proofTable) -Depth 10 -Compress
    } $ProofJson
    $public = Test-SfMergeAllowed -ProofJson $ProofJson
    [ordered]@{
        directJson = $direct
        publicJson = $public
        direct     = ConvertFrom-Json -InputObject $direct -AsHashtable
        public     = ConvertFrom-Json -InputObject $public -AsHashtable
    }
}

function Get-SfAttackProblem {
    <#
        What is wrong with the guard's answer to one case, as a list of
        sentences. An empty list means the guard refused the attack as the
        case expects: decision refuse; every reason of the named check or of
        its alsoChecks; a reason of each check in alsoChecks; one reason of
        the named check with the expected outcome; and the same decision from
        Get-SfGuardDecision and from Test-SfMergeAllowed.

        A case with text: the one reason has that exact sentence too. Three
        refusals of the check proof have the same check and outcome, so only
        the sentence says which one refused.

        A case with onlyEntryPoint: the refusal is in Test-SfMergeAllowed
        alone, so its decision is the one that counts. Get-SfGuardDecision
        must ALLOW the proof: that shows that nothing else stops it.
    #>
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Case,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Result,
        [Parameter(Mandatory)][string]$BaseHead
    )
    $problems = [System.Collections.Generic.List[string]]::new()
    # A case for any check but proof keeps the head commit, so the decision
    # must be for it: a decision for another commit is not this attack's.
    $decision = $Result.direct
    if ($Case.check -cne 'proof' -and $Result.direct.headCommit -cne $BaseHead) {
        $problems.Add("The decision is for commit '$($Result.direct.headCommit)', not for the head commit $BaseHead.")
    }
    if ($Case.onlyEntryPoint -eq $true) {
        $decision = $Result.public
        if ($Result.direct.decision -cne 'allow') {
            $problems.Add("Get-SfGuardDecision gave '$($Result.direct.decision)', not allow, so the entry point is not the only refusal.")
        }
    }
    elseif ($Result.directJson -cne $Result.publicJson) {
        $problems.Add('Get-SfGuardDecision and Test-SfMergeAllowed give different decisions.')
    }
    if ($decision.decision -cne 'refuse') {
        $problems.Add("The guard gave '$($decision.decision)', not refuse.")
    }
    $reasons = @($decision.reasons)
    # alsoChecks: the checks that one fact also refuses, by design. An
    # unreadable list of changed files is Not known for the security pass,
    # the layer-2 scan and the test record at once. Each one listed must give
    # a reason too, so a case with alsoChecks still catches the removal of
    # each of them.
    $also = @($Case.alsoChecks | Where-Object { $null -ne $_ })
    $allowed = @($Case.check) + $also
    $other = @($reasons | Where-Object { $allowed -cnotcontains $_.check } | ForEach-Object { '{0}:{1}' -f $_.check, $_.outcome })
    if ($other.Count) {
        $problems.Add("The guard refused for another check too: $($other -join ', ').")
    }
    $hits = @($reasons | Where-Object { $_.check -ceq $Case.check -and $_.outcome -ceq $Case.outcome })
    if (-not $hits.Count) {
        $problems.Add("No reason has the check $($Case.check) with the outcome $($Case.outcome).")
    }
    elseif ($null -ne $Case.text -and -not @($hits | Where-Object { $_.text -ceq $Case.text }).Count) {
        $problems.Add("The reason is '$(@($hits | ForEach-Object { $_.text }) -join ' ')', not '$($Case.text)'.")
    }
    foreach ($alsoCheck in $also) {
        if (-not @($reasons | Where-Object { $_.check -ceq $alsoCheck }).Count) {
            $problems.Add("No reason has the check $alsoCheck, which the case names in alsoChecks.")
        }
    }
    $problems.ToArray()
}
