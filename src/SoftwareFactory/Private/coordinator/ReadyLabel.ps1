# The label ready-to-merge on a job ticket (design section 4, The label
# ready-to-merge and the field ownerMerge; SF-READY-TO-MERGE-1).
#
# It is for the owner's eye in the issue list of GitHub: the guard allowed the
# merge, and the owner makes the merge call. It is no state and no proof. The
# step table, the guard and the merge command never decide from it, so a label
# that somebody sets by hand merges nothing.

function Get-SfReadyLabelName {
    <# The label. It has no factory: prefix: each factory: label is a state (Get-SfJobLabelState). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'ready-to-merge'
}

function Get-SfReadyLabelChange {
    <#
    .SYNOPSIS
        Which change the label ready-to-merge needs, from one read of a job and
        the answer of the step table on it. Pure.
    .DESCRIPTION
        Returns Add and Remove, each a list with at most the one label (Remove
        holds each spelling that is on the job ticket: GitHub has one label for
        every case).
        - The answer has ownerMerge in its status, and -MergesByItself
          (factoryMergesByItself of the settings file) is exactly $false: the
          label is needed. It is added only when no start label is on the job
          ticket but the ones that the run removes first: an added label
          starts one more session of the task of each start label (design
          section 7; SF-CLOUD-WORKER-NOISE-1).
        - Any other answer: the label goes.
        - No change with a failed read, in a read wait, before the guard
          answered, and with no answer: nothing there says that the last
          answer is old. A run with a failed read writes only the count
          (design section 14.1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Read, [Parameter()][AllowNull()][object]$Next, [Parameter()][AllowNull()][object]$MergesByItself)
    $change = { param([string[]]$add, [string[]]$remove) [pscustomobject]@{ Add = @($add | Where-Object { $_ }); Remove = @($remove | Where-Object { $_ }) } }
    if ($null -eq $Next -or @($Read.Job['failedReads']).Count -or $Next.Step -ceq 'read-wait') { return (& $change @() @()) }
    if (@($Next.Actions | Where-Object { $_['do'] -ceq 'ask-guard' }).Count) { return (& $change @() @()) }
    $labels = @($Read.Job['labels'] | ForEach-Object { [string]$_ })
    $there = @($labels | Where-Object { $_ -eq (Get-SfReadyLabelName) })
    $ownerMerges = ($null -ne $Next.Status -and $null -ne $Next.Status['ownerMerge'] -and $MergesByItself -is [bool] -and -not $MergesByItself)
    if (-not $ownerMerges) { return (& $change @() $there) }
    $spent = @(Get-SfReadSpentStartLabel -Read $Read)
    $starts = @($labels | Where-Object { (Test-SfStartLabelName -Name $_) -and $spent -cnotcontains $_ })
    if ($there.Count -or $starts.Count) { return (& $change @() @()) }
    & $change @(Get-SfReadyLabelName) @()
}

function Remove-SfReadyLabel {
    <#
        Takes the label off, when Get-SfReadyLabelChange says so. Returns the
        sentence for the line of the run when the write failed, with a space
        before it, else an empty string. It never throws: the label moves
        nothing, so a failed write stops no step, and the next run tries again.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Change)
    if (-not @($Change.Remove).Count) { return '' }
    try { Set-SfCoordinatorLabels -Repository $Context.Repository -Issue $Job -Remove @($Change.Remove) }
    catch { return " The coordinator could not remove the label $(Get-SfReadyLabelName). The next run tries again." }
    ''
}

function Add-SfReadyLabel {
    <#
        Adds the label, when Get-SfReadyLabelChange says so, as the last write
        of the step. A start label that the run could not remove is tried once
        more. While it stays, the label is not added. Returns words as
        Remove-SfReadyLabel does, and never throws. A failure here must not make
        the job wait for the owner: the guard refuses a job that waits.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Context, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][object]$Read, [Parameter(Mandatory)][object]$Change)
    if (-not @($Change.Add).Count) { return '' }
    $failed = " The coordinator could not add the label $(Get-SfReadyLabelName). The next run tries again."
    Remove-SfSpentStartLabel -Context $Context -Job $Job -Read $Read
    if (@(Get-SfReadSpentStartLabel -Read $Read).Count) { return $failed }
    try { Set-SfCoordinatorLabels -Repository $Context.Repository -Issue $Job -Add @($Change.Add) }
    catch { return $failed }
    ''
}
