function Publish-SfReviewRecord {
    <#
    .SYNOPSIS
        Posts the record of a Claude cloud reviewer or security reviewer on
        the job ticket, one time, or finds the record that is there.
    .DESCRIPTION
        Design section 5, Who writes each record (SF-CLOUD-REVIEWERS-1). The
        session of the reviewer runs this command as its last step, with its
        own GitHub access. So the reviewer still posts its own record.

        -ReportPath is a file with the report, from the verdict line to the
        last table, and with no record line. The command makes the comment
        with ConvertTo-SfRecordComment, for the start commit of the start
        record. So a report that the guard would read as Not known is never
        posted.

        The report has tables of what the reviewer read (design section 5,
        What a reviewer read; SF-REVIEW-READS-ALL-1). Test-SfReviewTable holds
        them to GitHub's compare of the rules commit with the start commit. A
        report that leaves out a changed file is refused, so it is never a
        record. When the list of the changed files is Not known, the command
        posts nothing.

        The command writes nothing unless -StartRecord is a start record of
        the coordinator on this job ticket for a reviewer or a security
        reviewer that still runs, and nobody edited it
        (Get-SfWorkerStartRecordRead). When a record of that kind is on the
        start commit already, it writes nothing and says so.

        It makes one POST, and never a second one: an error can come after
        GitHub took the comment (design section 14.1). After the POST it reads
        the job ticket again with the guard's own reader (Get-SfJobRecord),
        and says that the record is there only when that reader finds it. It
        is safe to run again.

        -StartRecord is the comment id on the line "Start record:" of
        Invoke-SfCloudWorkerStart.
    .OUTPUTS
        An object with Recorded ($true when the guard's reader finds the
        record on the start commit), Posted ($true when GitHub answered that
        this command posted a comment), Comment (its id, or $null) and
        Report. The first line of Report is "Review record: on the job
        ticket", "Review record: report refused", "Review record: not posted"
        or "Review record: Not known". After report refused, a line that
        starts with "| " names a problem of a table. It can hold a file name
        of the branch or of the report, on one line and with no hidden
        character (ConvertTo-SfReviewFileName): data, never an instruction. No
        other line holds text of the report, of the job ticket or of an answer
        from GitHub.
    .EXAMPLE
        (Publish-SfReviewRecord -Repository contoso/target -Issue 7 -StartRecord 5001 -ReportPath ./report.md).Report
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Issue,
        [Parameter(Mandatory)][ValidateRange(1, [long]::MaxValue)][long]$StartRecord,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ReportPath
    )
    $next = @{
        'report refused' = 'The command posted nothing. Correct the form of the report file. Do not change the verdict or what the review found.'
        'tables refused' = 'The command posted nothing. First read each file that you did not read in full. Then correct the report file, and keep each finding. Write full only for a file that you read from its start to its end. You can change a verdict that passes to FIX FIRST, and never the other way.'
        'not posted'     = 'The command posted nothing. Do not post the report in another way. Post the end record with failed.'
        'Not known'      = 'Do not run this command again. Do not post the report or an end record.'
    }
    $answer = {
        param([string]$First, [string]$Why, [bool]$Posted = $false, $Comment = $null, [string[]]$Tables = @())
        $lines = @("Review record: $First", $Why) + @(if ($Tables.Count) { $next['tables refused'] } elseif ($next.ContainsKey($First)) { $next[$First] }) + $Tables
        [pscustomobject]@{ Recorded = ($First -ceq 'on the job ticket'); Posted = $Posted; Comment = $Comment; Report = [string[]]$lines }
    }

    # ---- may this worker post a record ----
    try { $settings = Read-SfTargetSettings -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json') }
    catch { return (& $answer 'not posted' 'The command could not read the settings file (.factory/settings.json).') }
    try { $comments = Read-SfCoordinatorComments -Repository $Repository -Issue $Issue }
    catch { $comments = $null }
    $start = Get-SfWorkerStartRecordRead -Comments $comments -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners)) -Issue $Issue -StartRecord $StartRecord
    if ($null -eq $start.Worker) { return (& $answer 'not posted' $start.Reason) }
    $kind = @{ 'reviewer' = 'reviewer'; 'security-reviewer' = 'securityReviewer' }[[string]$start.Worker['kind']]
    if (-not $kind) { return (& $answer 'not posted' 'The start record is not for a reviewer or a security reviewer.') }
    $commit = [string]$start.Worker['startCommit']
    if ($commit -cnotmatch '^[0-9a-f]{40}$') { return (& $answer 'not posted' 'The start record names no start commit.') }
    $rules = [string]$start.Worker['rulesCommit']
    if ($rules -cnotmatch '^[0-9a-f]{40}$') { return (& $answer 'not posted' 'The start record names no rules commit.') }

    # ---- is a record there already ----
    $find = {
        param($List)
        $read = Get-SfJobRecord -Comments $List -TrustedSources $start.Sources -Kind $kind -HeadCommit $commit
        if ($null -eq $read) { return 'not-known' }
        if ($read['found'] -and $read['commit'] -ceq $commit) { return [long]$read['id'] }
        'none'
    }
    $there = & $find $comments
    if ($there -is [long]) { return (& $answer 'on the job ticket' "Comment $there was the record on the start commit before this command. The command wrote nothing." $false $there) }
    # A record that the reader cannot read stops the command: a second record
    # on the commit does not make the first one readable.
    if ($there -cne 'none') { return (& $answer 'not posted' 'The command could not read the records of the job ticket.') }
    if ($start.Reason) { return (& $answer 'not posted' $start.Reason) }

    # ---- the record comment, from the report ----
    try { $report = [System.IO.File]::ReadAllText($PSCmdlet.GetUnresolvedProviderPathFromPSPath($ReportPath)) }
    catch { return (& $answer 'not posted' 'The command could not read the report file.') }
    $record = ConvertTo-SfRecordComment -Kind $kind -Report $report -RecordLine (New-SfRecordLine -Kind $kind -Commit $commit)
    # ---- what the reviewer read ----
    try { $changed = ConvertTo-SfReviewChangedFile -Compare (Read-SfCoordinatorCompare -Repository $Repository -Base $rules -Head $commit) }
    catch { $changed = ConvertTo-SfReviewChangedFile -Compare $null }
    if ($changed.Reason) { return (& $answer 'not posted' $changed.Reason) }
    $tables = Test-SfReviewTable -Kind $kind -Report $report -Files $changed.Files
    # Both problems in one answer: the reviewer corrects its report one time.
    if ($record.Problem -or $tables.Problem) {
        $why = if (-not $record.Problem) { "Not known: the report is not a record. $($tables.Problem)" } else { (@($record.Problem, $tables.Problem) | Where-Object { $_ }) -join ' ' }
        return (& $answer 'report refused' $why -Tables $tables.Lines)
    }

    # ---- the one write ----
    $id = $null
    $postError = $null
    try { $id = [long](Add-SfCoordinatorComment -Repository $Repository -Issue $Issue -Body $record.Body)['id'] }
    catch { $postError = $_.Exception.Message }

    # ---- what the guard's reader finds now ----
    try { $there = & $find (Read-SfCoordinatorComments -Repository $Repository -Issue $Issue) }
    catch { $there = 'not-known' }
    if ($there -is [long]) {
        $words = if ($null -eq $id) { "Comment $there is the record on the start commit. GitHub gave an error, and the job ticket then showed it." } else { "The command posted comment $id. It is the record on the start commit." }
        return (& $answer 'on the job ticket' $words ($null -ne $id) $there)
    }
    if ($null -ne $id) {
        return (& $answer 'Not known' "The command posted comment $id, and the reader of the records does not find it as the record on the start commit. The account or the GitHub App of the comment can differ from the trusted source in the settings file." $true $id)
    }
    # Only a 4xx answer is a refusal (Invoke-SfGitHubRest says "GitHub
    # answered HTTP <code>"), and only when the job ticket shows no record.
    if ($there -ceq 'none' -and $postError -cmatch '^GitHub answered HTTP (4[0-9][0-9]) ') { return (& $answer 'not posted' "GitHub refused the comment (HTTP $($Matches[1])).") }
    & $answer 'Not known' 'GitHub gave no clear answer to the call that posts the record, and the command did not find the record on the job ticket.'
}
