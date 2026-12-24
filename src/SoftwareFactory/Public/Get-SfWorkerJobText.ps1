function Get-SfWorkerJobText {
    <#
    .SYNOPSIS
        Prints the job of one worker: its start record, and for a builder the
        trusted records on its start commit. It prints no other comment.
    .DESCRIPTION
        Design section 7, What a worker reads as its task
        (SF-WORKER-UNTRUSTED-TEXT-1). Any GitHub account can comment on a job
        ticket of a public target. A worker runs this command in place of a
        read of the job ticket, so a stranger's comment is not in what it
        reads.

        The command reads the settings file from the target's default branch,
        and every page of the comments of the job ticket. The start record
        counts only from a coordinator source. The command only reads. It is
        safe to run again.

        -StartRecord is the comment id on the line "Start record:" of
        Invoke-SfCloudWorkerStart, or in the brief of a PC worker.
    .OUTPUTS
        An object with Known and Report. The first line of Report is
        "Job text: yes", and the last line is "End of the job text.". Each
        line of a comment starts with "| ". When the command cannot read the
        job, Known is $false, the first line is "Job text: Not known", and no
        line holds text of a comment. The worker then stops.
    .EXAMPLE
        (Get-SfWorkerJobText -Repository contoso/target -Issue 7 -StartRecord 5001).Report
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Issue,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$StartRecord
    )
    try { $settings = Read-SfTargetSettings -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json') }
    catch { return (New-SfWorkerJobTextRefusal -Reason 'The command could not read the settings file (.factory/settings.json).') }
    try { $comments = Read-SfCoordinatorComments -Repository $Repository -Issue $Issue }
    catch { $comments = $null }
    Get-SfWorkerJobTextAnswer -Comments $comments -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners)) -Issue $Issue -StartRecord $StartRecord
}
