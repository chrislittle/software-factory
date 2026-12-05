function Publish-SfTestRecord {
    <#
    .SYNOPSIS
        The post job of the test record workflow: reads the test run result
        and posts the test record comment on the job ticket.
    .DESCRIPTION
        Design section 5, The test record, What writes it
        (SF-TEST-RECORD-WRITER-1). The post job runs no code of the job
        branch. It runs this function from the module copy of main, with
        the token of the test record GitHub App in the environment.

        -Job and -HeadCommit come from the dispatch inputs, and -BaseCommit
        from the post job's own git merge base: never from the result file,
        which the run job wrote while the job branch's code ran. A result for
        another job ticket, head commit or base commit posts nothing.

        Returns Posted ($true when the comment was posted), Verdict and
        Reason (a "Not known:" sentence when nothing was posted). Nothing is
        posted for a result file that is missing or not readable, a
        not-known result, or results that give no verdict (hard rule 13).
    .EXAMPLE
        Publish-SfTestRecord -Repository contoso/target -Job 7 -HeadCommit $head -BaseCommit $base -ResultPath ./result.json
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidateRange(1, 9999999999)][long]$Job,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$HeadCommit,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$BaseCommit,
        [Parameter(Mandatory)][string]$ResultPath
    )
    $none = { param($why) [pscustomobject]@{ Posted = $false; Verdict = $null; Reason = $why } }
    $full = [System.IO.Path]::GetFullPath($ResultPath)
    $json = if ([System.IO.File]::Exists($full)) { [System.IO.File]::ReadAllText($full) } else { $null }
    $read = ConvertFrom-SfTestRunResult -Json $json
    if ($read.Result -ne 'ok') { return (& $none $read.Reason) }
    $doc = $read.Document
    if ([long]$doc['job'] -ne $Job -or $doc['headCommit'] -cne $HeadCommit -or $doc['baseCommit'] -cne $BaseCommit) {
        return (& $none 'Not known: the test run result is for another job ticket, head commit or base commit.')
    }
    $made = ConvertTo-SfTestRecordComment -Result $doc
    if (-not $made.Body) { return (& $none $made.Problem) }
    $null = Add-SfTestRecordComment -Repository $Repository -Issue $Job -Body $made.Body
    [pscustomobject]@{ Posted = $true; Verdict = $made.Body.Split("`n")[0].Substring('Verdict: '.Length); Reason = $null }
}
