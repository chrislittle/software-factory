# The guard (SF-GUARD-1; design section 5, Merging; CLAUDE.md hard rules 12
# and 13). Plain tested code with no external call: it reads one merge proof
# (schemas/merge-proof.schema.json) and gives one guard decision
# (schemas/guard-decision.schema.json).
#
# The guard is the gate, whatever branch rules the target's GitHub plan
# enforces. Whether a plan enforces them on a private repository is not
# verified (docs/design.md section 5). Each refusal below has its own test and
# its own mutation check (tests/unit/Guard.Tests.ps1).
#
# Rules that hold for every check:
# - Every proof is for the exact head commit. A proof for another commit is
#   no proof.
# - A proof that is missing, null or of the wrong type is Not known, and Not
#   known refuses (hard rule 13). It is never read as a pass or a fail.
# - Every refusal is given, not only the first.
# - Only the fields named here are read. No field can open the guard: a field
#   the guard does not know refuses.
# - What is risky, and whose records count, come from the target's settings
#   file through Read-SfTargetSettings and Test-SfRiskyPath: one classifier
#   for the whole factory, never a second matcher here. Test-SfRiskyPath adds
#   the floor of risky paths, which the settings cannot remove
#   (SF-RISKY-FLOOR-1).

function Get-SfGuardDecision {
    <#
        .SYNOPSIS
            The guard's decision for one merge proof, as an ordered hashtable
            in the shape of guard-decision.schema.json.
        .PARAMETER Proof
            The merge proof as a hashtable (ConvertFrom-Json -AsHashtable).
            Anything else is refused as Not known.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter()][AllowNull()][object]$Proof)

    $reasons = [System.Collections.Generic.List[object]]::new()
    $head = $null
    $prNumber = $null

    try {
        if ($Proof -isnot [System.Collections.IDictionary]) {
            $reasons.Add((New-SfGuardReason -Check proof -Outcome notKnown -Text 'Merge proof: Not known. The guard could not read the merge proof.'))
            return (New-SfGuardDecisionDocument -HeadCommit $null -PullRequest $null -Reasons $reasons)
        }

        $pr = $Proof['pullRequest']
        if (($pr -is [int] -or $pr -is [long]) -and $pr -ge 1) { $prNumber = [long]$pr }

        # The version of the proof first: a document of a version the guard
        # does not know is never guessed at (the schemas-and-contracts skill).
        $version = $Proof['schemaVersion']
        # Version 1 had no GitHub App and no workflow file on a CI result
        # run, so the guard could not tell a run that counts from one that
        # does not (SF-MERGE-PROOF-1). Version 2 had no test record
        # (SF-FAIL-BEFORE-PASS-AFTER-1). Version 3 had no gaming answer
        # (SF-GAMING-REVIEW-1). Version 4 read its CI result runs as check
        # runs with a GitHub App; version 5 reads them as the jobs of the
        # workflow runs (SF-CI-RESULT-READ-1). Version 5 did not say which
        # jobs have continue-on-error (SF-CI-CONTINUE-ON-ERROR-1). Version 6
        # had no owner wait (SF-OWNER-LABEL-RULE-1). Version 7 did
        # not say if the CI result job is the factory's own, or which workflow
        # files on main were not read (SF-CI-RESULT-STEP-1). Version 8 did not
        # say what the files that the CI workflow calls hold
        # (SF-CI-CALLED-FILES-1).
        if (-not (($version -is [int] -or $version -is [long]) -and $version -eq 9)) {
            $reasons.Add((New-SfGuardReason -Check proof -Outcome notKnown -Text 'Merge proof: Not known. The guard knows only merge proof version 9.'))
            return (New-SfGuardDecisionDocument -HeadCommit $null -PullRequest $prNumber -Reasons $reasons)
        }

        # Every other proof is keyed by the head commit. Without it the guard
        # cannot say what any proof is for, so it checks nothing else.
        if (-not (Test-SfCommitId $Proof['headCommit'])) {
            $reasons.Add((New-SfGuardReason -Check proof -Outcome notKnown -Text 'Head commit: Not known. The guard could not read the head commit, so it checked nothing else.'))
            return (New-SfGuardDecisionDocument -HeadCommit $null -PullRequest $prNumber -Reasons $reasons)
        }
        $head = $Proof['headCommit']

        # A field the guard does not know refuses: an "override" or a
        # model's "confidence" must never be the thing that opens a merge
        # (hard rule 12), and a writer that adds a field needs a new version.
        # Names are compared with their case: ConvertFrom-Json keeps
        # "HeadCommit" beside "headCommit" (measured, PowerShell 7.6.10).
        $known = @('schemaVersion', 'pullRequest', 'headCommit', 'ciResult', 'review', 'changedFiles',
            'securityPass', 'layer2ScanNeeded', 'layer2Scan', 'testRecord', 'gaming', 'mainHeadCommit', 'mergeBaseCommit', 'mainCiResult',
            'ciWorkflowPath', 'ciWorkflowsNotRead', 'ciResultJob', 'ciCalledFiles', 'labels', 'ownerWait', 'factoryPaused', 'version', 'mergingStoppedForRelease', 'settings')
        $unknownFields = @($Proof.Keys | Where-Object { $known -cnotcontains $_ })
        if ($unknownFields.Count) {
            $reasons.Add((New-SfGuardReason -Check proof -Outcome notKnown -Text 'Merge proof: Not known. The proof has a field that the guard does not know.'))
        }

        # The merge call names the pull request; a number the guard cannot
        # read is not the one it checked.
        if ($null -eq $prNumber) {
            $reasons.Add((New-SfGuardReason -Check pullRequest -Outcome notKnown -Text 'Pull request: Not known. The guard could not read the pull request number.'))
        }

        # ---- 1. CI result passed on the head commit, every run of it ----
        # A run counts only when it is a CI result job of the CI workflow:
        # the one workflow file on main that has the CI result job. A branch
        # that adds a workflow with its own "CI result" job adds nothing that
        # counts. A GitHub App that writes a check run with that name makes
        # no workflow job, so the proof does not hold it (SF-MERGE-PROOF-1,
        # SF-CI-RESULT-READ-1; design section 5, Merging).
        $ciPath = $Proof['ciWorkflowPath']
        $noCiPathText = Get-SfCiWorkflowUnknownText -Path $ciPath -NotRead $Proof['ciWorkflowsNotRead']
        $ciPathKnown = -not $noCiPathText
        if (-not $ciPathKnown) {
            $reasons.Add((New-SfGuardReason -Check ciResult -Outcome notKnown -Text "CI result: $noCiPathText"))
        }
        else {
            $finding = Get-SfCiRunFinding -CiResult $Proof['ciResult'] -Commit $head -WorkflowPath $ciPath -Check ciResult -Label 'CI result' `
                -NotKnownText 'CI result: Not known. The guard could not read the CI result runs.'
            if ($finding) { $reasons.Add($finding) }
        }

        # ---- 1b. the CI result job needs every other job (SF-CI-RESULT-NEEDS-1),
        # ---- no job has continue-on-error (SF-CI-CONTINUE-ON-ERROR-1), and it
        # ---- is the factory's own job (SF-CI-RESULT-STEP-1) ----
        # Read at the head commit: that is the workflow the runs above ran.
        $finding = Get-SfCiResultJobFinding -CiResultJob $Proof['ciResultJob']
        if ($finding) { $reasons.Add($finding) }
        # ---- 1c. the files that the CI workflow calls (SF-CI-CALLED-FILES-1) ----
        # The writer gives none beside a CI result job that it did not find:
        # then the reason above says why, and one more would say nothing.
        if (-not ($finding -and $null -eq $Proof['ciCalledFiles'])) {
            foreach ($called in @(Get-SfCalledFileFinding -CalledFiles $Proof['ciCalledFiles'])) { $reasons.Add($called) }
        }

        # ---- the settings: the risky paths and the trusted sources ----
        # The review, the security pass and the layer-2 scan all need them.
        # Without them one reason says so, and those three are not checked.
        $settings = $null
        $settingsDoc = $Proof['settings']
        if ($settingsDoc -is [System.Collections.IDictionary]) {
            try { $settings = Read-SfTargetSettings -Json (ConvertTo-Json -InputObject $settingsDoc -Depth 64 -Compress) }
            catch { $settings = $null }
        }
        if ($null -eq $settings) {
            $reasons.Add((New-SfGuardReason -Check settings -Outcome notKnown -Text 'Settings: Not known. The guard could not read the settings file.'))
        }
        else {
            $trustedSources = @($settings.trustedSources)
            # SF-VERDICT-SOURCE-1 (design section 5, One identity for each
            # role): when the factory merges by itself, no verdict counts from
            # an account that a builder, the coordinator or the decider can
            # also use (the decider: SF-DECIDER-SOURCE-1). While the owner
            # presses merge, the owner's press is the check.
            $otherRoles = @(if ($settings.factoryMergesByItself -eq $true) { Get-SfOtherRoleLogin -Settings $settings })
            $sharedTail = 'comes from an account that a builder, the coordinator or the decider can also use.'

            # ---- 2. the review said SHIP on the head commit ----
            # The pass words of the review and the security pass come from
            # one place, which the reviewers' templates are held to
            # (Get-SfRecordPassVerdict; SF-RECORD-WRITE-1).
            $finding = Get-SfRecordFinding -Record $Proof['review'] -TrustedSources $trustedSources -HeadCommit $head -Check review -Label 'Review' -SourceKind reviewer -PassVerdict (Get-SfRecordPassVerdict -Kind reviewer) -PassName 'SHIP verdict' `
                -NotKnownText 'Review: Not known. The guard could not read the review verdict.' `
                -NoneText 'Review: no review verdict is on record.' `
                -NotPassText 'Review: the verdict is not SHIP.' `
                -NotTrustedText 'Review: the verdict is not from a trusted reviewer.' `
                -OtherRoleLogins $otherRoles -SharedText "Review: the verdict $sharedTail"
            if ($finding) { $reasons.Add($finding) }

            # ---- 2b. the gaming answer of the review (SF-GAMING-REVIEW-1) ----
            # The check is on only when main's settings file has gamingCheck
            # true (Test-SfGamingCheckOn): with it off the guard asks for no
            # gaming answer and gives no reason here. With it on, only the
            # answer "solves the problem", in a review record from a trusted
            # reviewer, for the head commit, passes. The review verdict above
            # does not decide it: each is its own proof.
            if (Test-SfGamingCheckOn -Settings $settings) {
                $finding = Get-SfGamingFinding -Record $Proof['gaming'] -TrustedSources $trustedSources -HeadCommit $head `
                    -OtherRoleLogins $otherRoles -SharedText "Gaming answer: the answer $sharedTail"
                if ($finding) { $reasons.Add($finding) }
            }

            # Each changed path, and the old path of each renamed file.
            $paths = Get-SfChangedPath -ChangedFiles $Proof['changedFiles']

            # ---- 3. the security pass, when a changed path is risky ----
            if ($null -eq $paths) {
                $reasons.Add((New-SfGuardReason -Check securityPass -Outcome notKnown -Text 'Security pass: Not known. The guard could not read the changed files, or the list is empty.'))
            }
            elseif (Test-SfRiskyPath -Settings $settings -Path $paths) {
                $finding = Get-SfRecordFinding -Record $Proof['securityPass'] -TrustedSources $trustedSources -HeadCommit $head -Check securityPass -Label 'Security pass' -SourceKind securityReviewer -PassVerdict (Get-SfRecordPassVerdict -Kind securityReviewer) -PassName 'CLEAN result' `
                    -NotKnownText 'Security pass: Not known. The guard could not read the security pass.' `
                    -NoneText 'Security pass: the branch changes a risky path, and no security pass is on record.' `
                    -NotPassText 'Security pass: the result is not CLEAN.' `
                    -NotTrustedText 'Security pass: the result is not from a trusted security reviewer.' `
                    -OtherRoleLogins $otherRoles -SharedText "Security pass: the result $sharedTail"
                if ($finding) { $reasons.Add($finding) }
            }

            # ---- 4. the layer-2 scan record, when the job needs one ----
            # The intake answer OR a changed path on a layer-2 scan path makes
            # it necessary. Either one known to be true is enough; otherwise
            # each must be known to be false.
            $intakeNeeds = $Proof['layer2ScanNeeded']
            $pathNeeds = if ($null -eq $paths) { $null } else { Test-SfRiskyPath -Settings $settings -Path $paths -Layer2Scan }
            if ($intakeNeeds -eq $true -or $pathNeeds -eq $true) {
                $finding = Get-SfRecordFinding -Record $Proof['layer2Scan'] -TrustedSources $trustedSources -HeadCommit $head -Check layer2Scan -Label 'Layer-2 scan' -SourceKind layer2ScanRecord -PassVerdict 'CLEAN' -PassName 'CLEAN result' `
                    -NotKnownText 'Layer-2 scan: Not known. The guard could not read the layer-2 scan record.' `
                    -NoneText 'Layer-2 scan: the job needs a layer-2 scan, and no scan record is on record.' `
                    -NotPassText 'Layer-2 scan: the result is not CLEAN.' `
                    -NotTrustedText 'Layer-2 scan: the record is not from a trusted layer-2 scan record source.' `
                    -OtherRoleLogins $otherRoles -SharedText "Layer-2 scan: the record $sharedTail"
                if ($finding) { $reasons.Add($finding) }
            }
            elseif ($intakeNeeds -isnot [bool]) {
                $reasons.Add((New-SfGuardReason -Check layer2Scan -Outcome notKnown -Text 'Layer-2 scan: Not known. The guard could not read if the job needs a layer-2 scan.'))
            }
            elseif ($null -eq $pathNeeds) {
                $reasons.Add((New-SfGuardReason -Check layer2Scan -Outcome notKnown -Text 'Layer-2 scan: Not known. The guard could not read the changed files, or the list is empty.'))
            }
        }

        # ---- 5. main is merged into the branch ----
        # Main is merged in when the merge base of the head and main IS the
        # head commit of main.
        $mainHead = $Proof['mainHeadCommit']
        $mainHeadKnown = Test-SfCommitId $mainHead
        $mergeBase = $Proof['mergeBaseCommit']
        if (-not $mainHeadKnown -or -not (Test-SfCommitId $mergeBase)) {
            $reasons.Add((New-SfGuardReason -Check mainMergedIn -Outcome notKnown -Text 'Main merged in: Not known. The guard could not read the head commit of main or the merge base.'))
        }
        elseif ($mergeBase -cne $mainHead) {
            $reasons.Add((New-SfGuardReason -Check mainMergedIn -Outcome refused -Text ('Main merged in: the branch does not contain commit {0}, the head commit of main.' -f (Get-SfShortCommit $mainHead))))
        }

        # ---- 5b. the test record: a new test fails on the merge base and
        # ---- passes on the head (SF-FAIL-BEFORE-PASS-AFTER-1) ----
        # The check is on only when main's settings file has a testRecord
        # section (Test-SfTestRecordOn): with no section the guard asks for
        # no test record and gives no reason here. With the check on, a
        # record is necessary unless every changed path is on the settings'
        # list of paths that need none. Nothing else passes without a
        # record. It needs the settings, as the three records above: without
        # them the one settings reason says so. The record's base commit is
        # held to the merge base of 5.
        if ($null -ne $settings -and (Test-SfTestRecordOn -Settings $settings)) {
            if ($null -eq $paths) {
                $reasons.Add((New-SfGuardReason -Check testRecord -Outcome notKnown -Text 'Test record: Not known. The guard could not read the changed files, or the list is empty.'))
            }
            elseif (Test-SfTestRecordNeeded -Settings $settings -Path $paths) {
                $finding = Get-SfTestRecordFinding -Record $Proof['testRecord'] -TrustedSources $trustedSources -HeadCommit $head -MergeBaseCommit $mergeBase `
                    -OtherRoleLogins $otherRoles -SharedText "Test record: the record $sharedTail"
                if ($finding) { $reasons.Add($finding) }
            }
        }

        # ---- 6. nothing on the job waits for the owner ----
        $labels = $Proof['labels']
        if (-not (Test-SfGuardList $labels) -or @($labels | Where-Object { $_ -isnot [string] }).Count) {
            $reasons.Add((New-SfGuardReason -Check waitsForOwner -Outcome notKnown -Text 'Waits for the owner: Not known. The guard could not read the labels of the job ticket.'))
        }
        elseif ($labels -contains 'factory:needs-owner') {
            # -contains ignores case: a label that differs in case only still
            # refuses. A wrong refusal costs a wait; a wrong allow costs a merge.
            $reasons.Add((New-SfGuardReason -Check waitsForOwner -Outcome refused -Text 'The job waits for the owner.'))
        }
        # The label is off. It is a pass only when an owner removed it, or
        # nobody set it (design section 4, The labels of a job ticket that
        # gate a step; SF-OWNER-LABEL-RULE-1).
        elseif ($Proof['ownerWait'] -isnot [bool]) {
            $reasons.Add((New-SfGuardReason -Check waitsForOwner -Outcome notKnown -Text 'Waits for the owner: Not known. The guard could not read who removed that label from the job ticket.'))
        }
        elseif ($Proof['ownerWait']) {
            $reasons.Add((New-SfGuardReason -Check waitsForOwner -Outcome refused -Text 'The job waits for the owner. An account that is not an owner removed the label from the job ticket.'))
        }

        # ---- 7. the factory is not paused ----
        $paused = $Proof['factoryPaused']
        if ($paused -isnot [bool]) {
            $reasons.Add((New-SfGuardReason -Check factoryPaused -Outcome notKnown -Text 'Factory pause: Not known. The guard could not read if the factory is paused.'))
        }
        elseif ($paused) {
            $reasons.Add((New-SfGuardReason -Check factoryPaused -Outcome refused -Text 'The factory is paused.'))
        }

        # ---- 8. main itself is green ----
        if (-not $mainHeadKnown) {
            $reasons.Add((New-SfGuardReason -Check mainGreen -Outcome notKnown -Text 'CI result on main: Not known. The guard could not read the head commit of main.'))
        }
        elseif (-not $ciPathKnown) {
            # The same cause as in 1, which gave the files and what to do. A
            # second long text would hide the reasons after it from the owner
            # (Get-SfGuardRefusalWords), so this one is short.
            $reasons.Add((New-SfGuardReason -Check mainGreen -Outcome notKnown -Text 'CI result on main: Not known. The guard could not read which workflow on main has the CI result job.'))
        }
        else {
            $finding = Get-SfCiRunFinding -CiResult $Proof['mainCiResult'] -Commit $mainHead -WorkflowPath $ciPath -Check mainGreen -Label 'CI result on main' `
                -NotKnownText 'CI result on main: Not known. The guard could not read the CI result runs on main.'
            if ($finding) { $reasons.Add($finding) }
        }

        # ---- 9. the item is in the version being worked on, or has none ----
        $finding = Get-SfVersionFinding -Version $Proof['version']
        if ($finding) { $reasons.Add($finding) }

        # ---- 10. merging is not stopped for a release ----
        $releaseStop = $Proof['mergingStoppedForRelease']
        if ($releaseStop -isnot [bool]) {
            $reasons.Add((New-SfGuardReason -Check releaseStop -Outcome notKnown -Text 'Release stop: Not known. The guard could not read if merging stopped for a release.'))
        }
        elseif ($releaseStop) {
            $reasons.Add((New-SfGuardReason -Check releaseStop -Outcome refused -Text 'Merging stopped for a release. It starts again after the Release press.'))
        }
    }
    catch {
        # An error the checks above did not foresee is Not known, never an
        # allow. The error text is not given: it can hold text from the proof.
        $reasons.Add((New-SfGuardReason -Check proof -Outcome notKnown -Text 'Merge proof: Not known. The guard stopped on an error.'))
    }

    New-SfGuardDecisionDocument -HeadCommit $head -PullRequest $prNumber -Reasons $reasons
}

function Get-SfVersionFinding {
    <#
        Design section 8: only items of the version being worked on, and
        items with no version, may merge. Gives $null when the item may merge,
        or one reason. A version is x.y.z in digits; anything else is not
        readable (and is never put into a sentence).
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter()][AllowNull()][object]$Version)
    $notKnown = New-SfGuardReason -Check version -Outcome notKnown -Text 'Version: Not known. The guard could not read the item version or the version in work.'
    if ($Version -isnot [System.Collections.IDictionary]) { return $notKnown }
    $hasVersion = $Version['hasVersion']
    if ($hasVersion -isnot [bool]) { return $notKnown }
    if (-not $hasVersion) { return $null }
    $itemVersion = $Version['itemVersion']
    $inWork = $Version['versionInWork']
    foreach ($value in @($itemVersion, $inWork)) {
        if ($value -isnot [string] -or $value -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { return $notKnown }
    }
    if ($itemVersion -cne $inWork) {
        return New-SfGuardReason -Check version -Outcome refused -Text ('Version: the item is for version {0}, and the factory works on version {1}.' -f $itemVersion, $inWork)
    }
    $null
}

function New-SfGuardDecisionDocument {
    <#
        The decision document. allow only when there is no reason AND the
        head commit is known: an empty reason list alone never allows.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()][AllowNull()][object]$HeadCommit,
        [Parameter()][AllowNull()][object]$PullRequest,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[object]]$Reasons
    )
    $allow = ($Reasons.Count -eq 0) -and (Test-SfCommitId $HeadCommit)
    if (-not $allow -and $Reasons.Count -eq 0) {
        $Reasons.Add((New-SfGuardReason -Check proof -Outcome notKnown -Text 'Head commit: Not known. The guard could not read the head commit, so it checked nothing else.'))
    }
    [ordered]@{
        schemaVersion = 3
        decision      = if ($allow) { 'allow' } else { 'refuse' }
        headCommit    = $HeadCommit
        pullRequest   = $PullRequest
        reasons       = @($Reasons)
    }
}
