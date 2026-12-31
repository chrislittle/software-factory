# A job ticket that is closed (design section 7, The event of a closed job
# ticket; SF-READY-TO-MERGE-1, SF-CLOSED-START-LABEL-1).
#
# The coordinator steps no closed job. Two kinds of label say "do something
# now", so they come off: ready-to-merge tells the owner to merge, and each
# label that somebody adds beside a start label starts one cloud session. No
# other run would take them off. Every other label stays, as history.

function Get-SfClosedJobLabel {
    <#
        The labels that come off a closed job ticket: the factory's start
        labels, then each spelling of ready-to-merge. None for an issue with no
        factory: label: that is no job ticket, so the factory leaves it alone.
        The caller checks that the issue is closed. Pure.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Labels)
    $names = @($Labels | Where-Object { $_ } | ForEach-Object { [string]$_ })
    if (-not @($names | Where-Object { $_.StartsWith('factory:', [System.StringComparison]::Ordinal) }).Count) { return }
    $names | Where-Object { Test-SfStartLabelName -Name $_ }
    $names | Where-Object { $_ -eq (Get-SfReadyLabelName) }
}

function Remove-SfClosedJobLabel {
    <#
        Removes those labels from a job ticket that -Read shows as closed, and
        returns the sentences for the line of the run. It never throws, and a
        failure makes no job wait for the owner: these labels move nothing.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Read)
    $gone = @(Get-SfClosedJobLabel -Labels $Read.Job['labels'])
    if (-not $gone.Count) { return 'The job ticket is closed. Nothing to do.' }
    try { Set-SfCoordinatorLabels -Repository $Context.Repository -Issue $Job -Remove $gone }
    catch { return "The job ticket is closed. The coordinator could not remove each of these labels: $($gone -join ', '). The next event of the job ticket tries again." }
    "The job ticket is closed. The coordinator removed these labels: $($gone -join ', ')."
}
