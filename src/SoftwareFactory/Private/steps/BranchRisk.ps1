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
        Building and at Review, with a head commit, and with no risk: label
        (with its case, as the step table reads it; SF-RISK-LABEL-CASE-1). A
        job with a risk: label is risky already. One rule for the reader
        (Read-SfCoordinatorJob) and for ConvertTo-SfCoordinatorJob.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$State,
        [Parameter()][AllowNull()][AllowEmptyCollection()][string[]]$Labels,
        [Parameter()][AllowNull()][object]$Head
    )
    if ($State -cnotin 'building', 'review') { return $false }
    if ($Head -isnot [string] -or -not $Head) { return $false }
    -not [bool]@($Labels | Where-Object { $_ -clike 'risk:*' }).Count
}

function Get-SfBranchRiskUnreadWords {
    <# The reason when the changed files of the branch cannot be read. One sentence for the reader and the step table. #>
    'Not known: the coordinator could not read the changed files of the branch.'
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
        Returns result (risky, normal or not-known) and reason ($null, or a
        "Not known:" sentence for not-known).

        The compare's documentation says that the list "includes up to 300
        changed files", and the answer has no count of files
        (https://docs.github.com/en/rest/commits/commits, read 2026-12-16).
        So a list of 300 files or more can be cut short, and it is Not
        known, also when a file in it is risky: the answer never depends on
        which files GitHub left out.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Compare, [Parameter()][AllowNull()][object]$Settings)
    $notKnown = { param($why) [ordered]@{ result = 'not-known'; reason = $why } }
    if ($null -eq $Settings -or -not ($Settings.PSObject.TypeNames -contains 'SoftwareFactory.TargetSettings')) {
        return (& $notKnown 'Not known: the coordinator could not read the risky paths of the settings file.')
    }
    $unread = Get-SfBranchRiskUnreadWords
    if ($Compare -isnot [System.Collections.IDictionary] -or -not $Compare.Contains('files')) { return (& $notKnown $unread) }
    $files = $Compare['files']
    if ($files -isnot [System.Collections.IList]) { return (& $notKnown $unread) }
    $limit = 300
    if ($files.Count -ge $limit) {
        return (& $notKnown "Not known: the branch changes $limit files or more. GitHub gives at most $limit changed files in a compare, so the list can be cut short.")
    }
    # The merge proof's own converter and the guard's own path list: one
    # reading of a changed file for the whole factory.
    $changed = ConvertTo-SfMergeProofChangedFile -Files $files -ExpectedCount $files.Count
    $paths = Get-SfChangedPath -ChangedFiles $changed
    if ($null -eq $paths) { return (& $notKnown $unread) }
    $risky = Test-SfRiskyPath -Settings $Settings -Path $paths
    [ordered]@{ result = $(if ($risky) { 'risky' } else { 'normal' }); reason = $null }
}
