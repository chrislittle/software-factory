# The rule for a paged GitHub list whose pages are objects that hold the
# items in one field: workflow_runs (GET actions/runs) and jobs (GET
# actions/runs/{id}/jobs). Pure logic: no call leaves the process here.
#
# SF-APP-CI-READ-WORDS-1: the merge proof's reader (Get-SfMergeProofList)
# threw on a page with no field, while the app snapshot's reader
# (Invoke-SfAppSnapshotRead) took it as a page with no items. A jobs page with
# no jobs field then showed in the app as "no CI result job yet". One rule in
# two places is how that happened (AGENTS.md section 1, item 7), so both
# readers now ask this one function, and tests/unit/PagedList.Tests.ps1 holds
# both to one fixture (tests/fixtures/paged-list/pages.json).

function ConvertFrom-SfPagedList {
    <#
        The items of every page, or a failed read with its reason. Each page
        must be an object with ItemField as a list, and the count of items
        must be the total_count of the first page, a whole number. No page at
        all is a failed read too. A failed read is never a shorter list
        (CLAUDE.md hard rule 13): a partial read is not a complete list.
        ReadName ends each reason: "GET <path>".
        Gives back Ok, Items (an array, or $null when the read failed) and
        Reason.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyCollection()][object[]]$Pages,
        [Parameter(Mandatory)][string]$ItemField,
        [Parameter(Mandatory)][string]$ReadName
    )
    $failed = { param($reason) [pscustomobject]@{ Ok = $false; Items = $null; Reason = $reason } }
    $allPages = @($Pages)
    if (-not $allPages.Count) { return (& $failed "GitHub gave no page for $ReadName.") }
    $items = [System.Collections.Generic.List[object]]::new()
    $total = $null
    foreach ($page in $allPages) {
        # A field that is null, or an object, is not a list of items.
        if ($page -isnot [System.Collections.IDictionary] -or -not $page.Contains($ItemField) -or $page[$ItemField] -isnot [System.Collections.IList]) {
            return (& $failed "GitHub gave a page with no $ItemField for $ReadName.")
        }
        if ($null -eq $total) { $total = $page['total_count'] }
        foreach ($item in $page[$ItemField]) { $items.Add($item) }
    }
    if (($total -isnot [int] -and $total -isnot [long]) -or $total -ne $items.Count) {
        return (& $failed "GitHub gave $($items.Count) of $total items for $ReadName.")
    }
    [pscustomobject]@{ Ok = $true; Items = $items.ToArray(); Reason = $null }
}
