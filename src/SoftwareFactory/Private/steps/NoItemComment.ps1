# The one comment for a job ticket whose title has no item ID (design section
# 4, A title with no item ID; SF-STATUS-NO-ITEM-1).
#
# The status comment needs an item ID (schema job-status), so it cannot give
# the reason of this wait. The coordinator gives it in a plain comment, one
# time for each job ticket. The mark, from a coordinator source, says that the
# comment is there. The text is fixed: it holds nothing from the title or from
# the job ticket, which other accounts can write.
#
# Every function is pure: no call leaves the process (hard rule 2).

function Get-SfNoItemWords {
    <# The reason that the owner reads: in the comment, in the run's line and in the app (tests/fixtures/job-ticket-titles.json). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'Not known: the job ticket names no backlog item.'
}

function Get-SfNoItemMark {
    <# The line that marks the comment. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    '<!-- software-factory:no-item -->'
}

function New-SfNoItemComment {
    <#
        The comment. It takes no input. It stays on the job ticket after the
        owner corrects the title, so its text says when it applies.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    @(
        (Get-SfNoItemWords)
        ''
        'The coordinator writes this comment one time, when the title of the job ticket does not start with an item ID. While the title has no item ID, the coordinator starts no worker for this job, and the status comment can show an older reason.'
        ''
        '1. Write the title in this form: `<ITEM-ID>: <sentence>`.'
        '2. Remove the label `factory:needs-owner` from the job ticket.'
        ''
        'When the title starts with an item ID, this comment no longer applies. Then the status comment gives the state of the job.'
        ''
        (Get-SfNoItemMark)
    ) -join "`n"
}

function Get-SfNoItemNote {
    <#
    .SYNOPSIS
        Whether the comment is on the job ticket: posted, missing or late.
    .DESCRIPTION
        - posted: a comment of a coordinator source holds the mark. A comment
          of another account counts for nothing.
        - late: no such comment is listed, GitHub counts more comments on the
          issue than it lists, and the issue changed in the last 10 minutes
          (or the time cannot be read). An earlier run can have written the
          comment, so nothing is written on this read.
        - missing: every other case. After 10 minutes a count that is still
          higher is no late comment, so the owner gets the reason.
        -Issue is read before -Comments. So a comment that comes between the
        two reads never makes the count higher than the list. GitHub's
        OpenAPI description gives comments and updated_at with each issue
        (https://github.com/github/rest-api-description, commit 969698b, read
        2026-12-24). Not verified: that GitHub lists a comment late, and that
        the count then holds it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Issue,
        [Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Comments,
        [Parameter()][AllowNull()][object[]]$Sources,
        [Parameter()][AllowNull()][object]$Now
    )
    $mark = Get-SfNoItemMark
    $listed = @($Comments | Where-Object { $_ -is [System.Collections.IDictionary] })
    if (@($listed | Where-Object { ([string]$_['body']).Contains($mark) -and (Test-SfTrustedCommentAuthor -Comment $_ -Sources $Sources -Kind coordinator) }).Count) { return 'posted' }
    $count = $Issue['comments']
    if (($count -is [int] -or $count -is [long]) -and $count -gt $listed.Count) {
        $changed = ConvertTo-SfLockTime -Value $Issue['updated_at']
        if ($null -eq $changed -or $Now -isnot [DateTimeOffset] -or ($Now - $changed).TotalMinutes -lt 10) { return 'late' }
    }
    'missing'
}

function Get-SfNoItemStep {
    <#
        The step of a job ticket that names no backlog item. The comment goes
        BEFORE the label factory:needs-owner: the run with no issue steps no
        job with that label, so a run that stops between the two must leave
        the job without the label. A label with no reason would stay.
        -Note is Get-SfNoItemNote's answer; -Labeled: the label is on the job
        ticket. With the note late, or a word that it does not know, the step
        writes nothing, and a later run reads the comments again.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Note, [Parameter(Mandatory)][bool]$Labeled)
    if ($Note -cnotin 'posted', 'missing') {
        return [pscustomobject]@{
            Step = 'wait'; Wait = $true; NeedsOwner = $Labeled; Actions = @(); Status = $null
            Reason = "$(Get-SfNoItemWords) Not known: GitHub counts more comments on the job ticket than it lists. A later run reads them again."
        }
    }
    $actions = @(
        if ($Note -ceq 'missing') { [ordered]@{ do = 'say-no-item' } }
        if (-not $Labeled) { [ordered]@{ do = 'labels'; add = @('factory:needs-owner'); remove = @() } }
    )
    [pscustomobject]@{ Step = 'wait-for-owner'; Wait = $true; NeedsOwner = $true; Reason = (Get-SfNoItemWords); Actions = $actions; Status = $null }
}
