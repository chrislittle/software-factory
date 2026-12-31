# The branch risk step (design section 5, The branch risk step;
# SF-ROUTE-RISK-LABEL-1). The intake writes risk:risky from the item's Paths
# line. A branch can still change a risky path that the item did not name:
# before this step, such a job reached Review with the reviewer alone, and
# the guard refused it at the merge with no security reviewer to clear it.
#
# Pure logic: the coordinator's job reader gives GitHub's compare of the
# default branch's head with the head commit (Read-SfCoordinatorMainCompare,
# Private/external) and main's settings. The classifier is the guard's one
# classifier, Test-SfRiskyPath with the floor of risky paths, and the paths
# are the guard's (Get-SfChangedPath: a renamed file counts with its old path
# too). A list that cannot be read is Not known, never "not risky" (hard
# rule 13).

function Test-SfBranchRiskNeed {
    <#
        Whether the coordinator reads the changed files of the branch: at
        Building and at Review, with a head commit. A job with a risk: label
        is risky already, and the coordinator still reads the list: a review
        of too many files gives no record (tooLarge of Get-SfBranchRisk;
        SF-REVIEW-READS-ALL-1). One rule for the reader
        (Read-SfCoordinatorJob) and for ConvertTo-SfCoordinatorJob.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$State,
        [Parameter()][AllowNull()][object]$Head
    )
    if ($State -cnotin 'building', 'review') { return $false }
    $Head -is [string] -and [bool]$Head
}

function Get-SfBranchRiskOwnerStep {
    <#
        The owner's step after a Not known of the branch risk step (review
        of SF-ROUTE-RISK-LABEL-1), except for a branch with too many files.
        With any risk: label the step table does not ask if the branch is
        risky, and the security reviewer starts. So the label is the one way
        on, and it is always safe.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    ' Add the risk label to the job ticket. Then the security reviewer reads the branch.'
}

function Get-SfBranchRiskUnreadWords {
    <# The reason when the changed files of the branch cannot be read. One reason for the reader and the step table. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'Not known: the coordinator could not read the changed files of the branch.' + (Get-SfBranchRiskOwnerStep)
}

function Get-SfRiskyBuilderPlaceWords {
    <#
        The reason a risky job starts no builder: $null when the builder of
        the job's work type runs at a place that may take a risky job
        (Get-SfRiskyJobPlace; design section 7). -Place is the runsOn of the
        job's work type, or $null when it is not known. Routing reads the
        rule once; the branch risk step can make a job risky after routing,
        so each builder start reads it again (SF-ROUTE-RISK-LABEL-1 review).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Place)
    $riskyPlaces = Get-SfRiskyJobPlace
    $where = Get-SfPlaceText -Places $riskyPlaces
    if ($Place -isnot [string] -or -not $Place) {
        return "Not known: the coordinator could not read where the builder of the job's work type runs. A risky job runs only $where."
    }
    if ($riskyPlaces -ccontains $Place) { return $null }
    "The job is risky, and the builder of its work type runs $(Get-SfPlaceText -Places @($Place)). A risky job runs only $where. Replace the work type label of the job ticket with one of a builder there."
}

function Get-SfCompareFileLimit {
    <#
        The count of changed files at which GitHub can cut the list of a
        compare short (the documentation is in Get-SfBranchRisk). A list of
        this length or longer is Not known for each reader of a compare: this
        step, and the tables of a review report (ConvertTo-SfReviewChangedFile).
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()
    300
}

function Get-SfBranchRisk {
    <#
    .SYNOPSIS
        Whether the branch changes a risky path, from GitHub's compare of the
        default branch's head with the head commit.
    .DESCRIPTION
        -Compare: GitHub's compare answer (its files list: filename, and
        previous_filename for a renamed file), or $null when it was not
        read. -Settings: what Read-SfTargetSettings gave back, or $null.
        Returns result (risky, normal or not-known), reason ($null, or a
        "Not known:" sentence for not-known) and tooLarge ($true when the list
        has as many files as GitHub gives, or more). With tooLarge no reviewer
        starts, also for a job with a risk: label.

        The compare's documentation, under "Working with large comparisons",
        says that with pagination the list of changed files "includes up to
        300 changed files for the entire comparison"
        (https://docs.github.com/en/rest/commits/commits, read 2026-12-16).
        The reader asks for no pages; that the same cap holds then is not
        verified. The answer has no count of files. So a list of 300 files
        or more can be cut short, and it is Not known, also when a file in
        it is risky: the answer never depends on which files GitHub left out.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Compare, [Parameter()][AllowNull()][object]$Settings)
    # Each Not known names the owner's step.
    $notKnown = { param($why, $large = $false) [ordered]@{ result = 'not-known'; reason = $why; tooLarge = $large } }
    $ownerStep = Get-SfBranchRiskOwnerStep
    $limit = Get-SfCompareFileLimit
    # First, because no settings file and no label is a way on here: the record
    # of a review needs the whole list too (SF-REVIEW-READS-ALL-1).
    if ($Compare -is [System.Collections.IDictionary] -and $Compare['files'] -is [System.Collections.IList] -and $Compare['files'].Count -ge $limit) {
        return (& $notKnown "Not known: the branch changes $limit files or more. The factory reads at most $limit changed files, so it cannot see the whole list. Split the item into smaller items." $true)
    }
    if ($null -eq $Settings -or -not ($Settings.PSObject.TypeNames -contains 'SoftwareFactory.TargetSettings')) {
        return (& $notKnown ('Not known: the coordinator could not read the risky paths of the settings file.' + $ownerStep))
    }
    $unread = Get-SfBranchRiskUnreadWords
    if ($Compare -isnot [System.Collections.IDictionary] -or -not $Compare.Contains('files')) { return (& $notKnown $unread) }
    $files = $Compare['files']
    if ($files -isnot [System.Collections.IList]) { return (& $notKnown $unread) }
    # An empty list is more likely a failed read than a branch with no
    # change, as for the guard (Get-SfChangedPath). Its reason says so.
    if ($files.Count -eq 0) { return (& $notKnown ('Not known: GitHub listed no changed file for the branch.' + $ownerStep)) }
    # The merge proof's own converter and the guard's own path list: one
    # reading of a changed file for the whole factory.
    $changed = ConvertTo-SfMergeProofChangedFile -Files $files -ExpectedCount $files.Count
    $paths = Get-SfChangedPath -ChangedFiles $changed
    if ($null -eq $paths) { return (& $notKnown $unread) }
    $risky = Test-SfRiskyPath -Settings $Settings -Path $paths
    [ordered]@{ result = $(if ($risky) { 'risky' } else { 'normal' }); reason = $null; tooLarge = $false }
}
