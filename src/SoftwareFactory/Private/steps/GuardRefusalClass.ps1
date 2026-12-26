# Which refusals of the guard clear by themselves (design section 5, The
# guard's answer, Which refusals clear by themselves; SF-SECURITY-PASS-STALL-1).
#
# Finding SR-06 of the independent review: a job that changes a risky path
# with no risk: label reaches CI with no security reviewer. The guard refused
# it with "no security pass is on record" in every run, the step table read
# that as a plain wait, and the job stood still where Your actions did not
# show it. A refusal that no later run can clear by itself now makes the job
# wait for the owner.
#
# Pure logic, no call leaves the process (CLAUDE.md hard rule 2). The guard is
# not changed: this file only reads the reasons it gives.

function Get-SfGuardRefusalRows {
    <#
        The table, as data: one row for each class of refused reason.
        - check: the guard's check (the guard-decision schema's enum).
        - textEnd: $null when the row is for every refused reason of the check;
          otherwise the exact end of the one reason's text, as the guard
          writes it (Get-SfGuardDecision, GuardHelpers).
        - textPattern (only some rows): a regular expression the whole text
          must match, case counts. For a reason that names a commit.
        - clears: always (a later run clears it with no step from the owner),
          never (the owner must act), while-security-reviewer-runs (it
          clears only while a security reviewer runs on the head commit), or
          while-item-version-is-later (it clears only when the reason names
          an item version later than the version in work:
          Test-SfItemVersionIsLater), or test-record-step (the step table
          acts on the test record: Get-SfNextStep; SF-TEST-RECORD-WRITER-1).
        - why: the reason for the class, in design section 5.
        Rows with a textEnd or a textPattern come before the row of the same
        check without one: the first row that matches decides. A refused reason that no row
        matches needs the owner (Test-SfGuardRefusalNeedsOwner).
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param()
    @(
        [ordered]@{ check = 'ciResult'; textEnd = ' did not finish.'; clears = 'always'; why = 'The run ends, and the next run asks the guard again.' }
        [ordered]@{ check = 'ciResult'; textEnd = $null; clears = 'never'; why = 'The CI workflow, or its runs, do not agree with the CI result that the step table read. No builder runs at CI.' }
        [ordered]@{ check = 'review'; textEnd = $null; clears = 'never'; why = 'No reviewer runs at CI.' }
        [ordered]@{ check = 'securityPass'; textEnd = 'Security pass: the branch changes a risky path, and no security pass is on record.'; clears = 'while-security-reviewer-runs'; why = 'A security reviewer that runs on the head commit writes its verdict. At CI the step table starts none.' }
        [ordered]@{ check = 'securityPass'; textEnd = $null; clears = 'never'; why = 'At CI the step table starts no security reviewer.' }
        [ordered]@{ check = 'layer2Scan'; textEnd = $null; clears = 'never'; why = 'The owner runs the layer-2 scan.' }
        [ordered]@{ check = 'mainMergedIn'; textEnd = $null; clears = 'always'; why = 'The next run reads that main is not merged in, and the step table''s own row for it answers.' }
        [ordered]@{ check = 'waitsForOwner'; textEnd = ' An account that is not an owner removed the label from the job ticket.'; clears = 'never'; why = 'Only an owner can clear the wait (SF-OWNER-LABEL-RULE-1).' }
        [ordered]@{ check = 'waitsForOwner'; textEnd = $null; clears = 'always'; why = 'The job already waits for the owner, and the step table moves nothing while the label is set.' }
        [ordered]@{ check = 'factoryPaused'; textEnd = $null; clears = 'always'; why = 'The owner set the pause, and the guard allows again when the pause ends.' }
        [ordered]@{ check = 'mainGreen'; textEnd = ' did not finish.'; clears = 'always'; why = 'The run on main ends, and the next run asks the guard again.' }
        [ordered]@{ check = 'mainGreen'; textEnd = $null; clears = 'never'; why = 'Nothing in the factory makes main green while the guard refuses every merge.' }
        [ordered]@{ check = 'version'; textEnd = $null; clears = 'while-item-version-is-later'; why = 'An item for a later version waits until the version in work moves up to it. An item for an earlier version never clears: nothing moves the version in work back.' }
        [ordered]@{ check = 'releaseStop'; textEnd = $null; clears = 'always'; why = 'Merges start again after the Release press.' }
        # The test record step (SF-TEST-RECORD-WRITER-1): the step table asks
        # for the test record run on the head commit, or sends the job back
        # to the builder (Get-SfNextStep). The texts are the guard's
        # (Get-SfTestRecordFinding, Get-SfRecordFinding). A reason that names
        # a commit changes with it, so these rows match the whole text with a
        # pattern (textPattern, case counts), and the commit with its form.
        [ordered]@{ check = 'testRecord'; textPattern = '^Test record: the branch changes a path that needs a test record, and the job ticket has none\.$'; textEnd = $null; clears = 'test-record-step'; why = 'The step table asks for the test record run on the head commit.' }
        [ordered]@{ check = 'testRecord'; textPattern = '^Test record: the PROVEN verdict is for commit [0-9a-f]{7,40}, not for the head commit [0-9a-f]{7,40}\.$'; textEnd = $null; clears = 'test-record-step'; why = 'The record is old evidence. The step table asks for the test record run on the head commit.' }
        [ordered]@{ check = 'testRecord'; textPattern = '^Test record: each new or changed test passed on the base commit [0-9a-f]{7,40}\. At least one must fail on that commit\.$'; textEnd = $null; clears = 'test-record-step'; why = 'The step table sends the job back to the builder, or asks for the run on the head commit when the record is old.' }
        [ordered]@{ check = 'testRecord'; textPattern = '^Test record: a new or changed test failed on commit [0-9a-f]{7,40}\.$'; textEnd = $null; clears = 'test-record-step'; why = 'The step table sends the job back to the builder, or asks for the run on the head commit when the record is old.' }
        [ordered]@{ check = 'testRecord'; textPattern = '^Test record: commit [0-9a-f]{7,40} adds or changes no test, and the branch changes a path that needs a test record\.$'; textEnd = $null; clears = 'test-record-step'; why = 'The step table sends the job back to the builder, or asks for the run on the head commit when the record is old.' }
        [ordered]@{ check = 'testRecord'; textEnd = $null; clears = 'never'; why = 'No step of the factory clears a source that is not trusted, or an account that another role can also use. No step clears another base commit, or a verdict outside the four.' }
        [ordered]@{ check = 'gaming'; textEnd = $null; clears = 'never'; why = 'No reviewer runs at CI, and no step sends the job back to the builder for a gaming answer (SF-GAMING-REVIEW-1).' }
        [ordered]@{ check = 'proof'; textEnd = $null; clears = 'never'; why = 'Each reason of this check is Not known.' }
        [ordered]@{ check = 'pullRequest'; textEnd = $null; clears = 'never'; why = 'Each reason of this check is Not known.' }
        [ordered]@{ check = 'settings'; textEnd = $null; clears = 'never'; why = 'Each reason of this check is Not known.' }
    )
}

function Test-SfGuardRefusalNeedsOwner {
    <#
        True when one reason of a guard refusal makes the job wait for the
        owner; false when a later run clears it by itself.
        - A reason that is not an object, or whose outcome is not refused
          (notKnown, or a word outside the fixed set), needs the owner: unknown
          is its own answer (hard rule 13).
        - A refused reason takes the class of the first row of
          Get-SfGuardRefusalRows that matches it (Find-SfGuardRefusalRow).
        - The class test-record-step does not need the owner: the step
          table acts on it (SF-TEST-RECORD-WRITER-1).
        - No row: it needs the owner, so a new refusal of the guard never
          makes a quiet wait.
        -SecurityReviewerRuns: a security reviewer runs on the head commit.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Reason, [switch]$SecurityReviewerRuns)
    $row = Find-SfGuardRefusalRow -Reason $Reason
    if ($null -eq $row) { return $true }
    switch -CaseSensitive ($row.clears) {
        'always' { return $false }
        'test-record-step' { return $false }
        'while-security-reviewer-runs' { return (-not $SecurityReviewerRuns) }
        'while-item-version-is-later' { return (-not (Test-SfItemVersionIsLater -Text ([string]$Reason['text']))) }
        default { return $true }
    }
}

function Find-SfGuardRefusalRow {
    <#
        The first row of Get-SfGuardRefusalRows that matches one reason of
        the guard, or $null:
        - $null for a reason that is not an object, whose outcome is not
          refused (notKnown, or a word outside the fixed set), or whose
          check or text is not a text: unknown is its own answer;
        - a row matches when its check is the same (case counts), its
          textEnd is $null or ends the text exactly, and its textPattern, if
          it has one, matches the whole text (case counts).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Reason)
    if ($Reason -isnot [System.Collections.IDictionary]) { return $null }
    if ($Reason['outcome'] -cne 'refused') { return $null }
    $check = $Reason['check']
    $text = $Reason['text']
    if ($check -isnot [string] -or $text -isnot [string]) { return $null }
    foreach ($row in (Get-SfGuardRefusalRows)) {
        if ($row.check -cne $check) { continue }
        if ($null -ne $row.textEnd -and -not $text.EndsWith($row.textEnd, [System.StringComparison]::Ordinal)) { continue }
        if ($row.Contains('textPattern') -and $text -cnotmatch $row.textPattern) { continue }
        return $row
    }
    $null
}

function Test-SfGuardRefusalIsTestRecordStep {
    <#
        True when one reason of a guard refusal is of the class
        test-record-step: the step table asks for the test record run on
        the head commit, or sends the job back to the builder with the test
        record (design section 5, The test record step;
        SF-TEST-RECORD-WRITER-1).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Reason)
    $row = Find-SfGuardRefusalRow -Reason $Reason
    ($null -ne $row -and $row.clears -ceq 'test-record-step')
}

function Test-SfGuardRefusalIsOwnerFlag {
    <#
        True only for the guard's two refusals about the label
        factory:needs-owner itself, in the guard's exact words
        (Get-SfGuardDecision): the label is on the job ticket, or an account
        that is not an owner removed it (SF-OWNER-LABEL-RULE-1). Neither is
        why the job waits (Get-SfNextStep; SF-OWNER-WAIT-REASON-1).
        Every other reason of the check waitsForOwner gives false.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Reason)
    ($Reason -is [System.Collections.IDictionary] -and $Reason['check'] -ceq 'waitsForOwner' -and $Reason['outcome'] -ceq 'refused' -and $Reason['text'] -cin 'The job waits for the owner.', 'The job waits for the owner. An account that is not an owner removed the label from the job ticket.')
}

function Test-SfItemVersionIsLater {
    <#
        True only when a version refusal of the guard names an item version
        later than the version in work, compared by their numbers (1.10.0 is
        later than 1.9.0). The guard refuses a version in either direction
        with one text (Get-SfVersionFinding): "Version: the item is for
        version <x.y.z>, and the factory works on version <x.y.z>." A text of
        any other shape, or two versions that are not in that order, give
        false: the job then waits for the owner (review of
        SF-SECURITY-PASS-STALL-1).
        Each number compares as digits, with no cast: leading zeros go, then
        the longer number is the larger, then the digits compare. So a number
        of any length compares, and the coordinator's no-merge gate
        (tests/unit/_NoMergeCallGate.ps1) needs no new static call.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][string]$Text)
    $m = [regex]::Match([string]$Text, '^Version: the item is for version ([0-9]+)\.([0-9]+)\.([0-9]+), and the factory works on version ([0-9]+)\.([0-9]+)\.([0-9]+)\.$')
    if (-not $m.Success) { return $false }
    for ($i = 1; $i -le 3; $i++) {
        $a = $m.Groups[$i].Value.TrimStart('0')
        $b = $m.Groups[$i + 3].Value.TrimStart('0')
        if ($a.Length -ne $b.Length) { return ($a.Length -gt $b.Length) }
        # Same length, digits only: the string compare is the number compare.
        if ($a -cne $b) { return ($a -cgt $b) }
    }
    $false
}
