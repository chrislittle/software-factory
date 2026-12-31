# The app snapshot (SF-APP-1; schema schemas/app-snapshot.schema.json).
#
# tools/Export-SfAppSnapshot.ps1 reads one target with gh and hands the raw
# GitHub records here, as one hashtable of reads. These functions are pure (no
# call leaves the process, CLAUDE.md hard rule 2): they pick the job tickets,
# read each status comment with the factory's own reader, keep the pull
# requests that close a job ticket with the CI result runs on their head, read
# the settings file and the work-type registry with their own readers, and
# write the document the app's snapshot source reads.
#
# UNKNOWN IS ITS OWN ANSWER (hard rule 13). A read that failed is null with its
# reason, never an empty list. A status comment that the factory cannot prove
# the coordinator wrote is Not known: on a public repository anybody can
# comment, and the settings file names the coordinator's account (design
# section 5).
#
# The reads hashtable (what the tool hands over):
#   repository, readAt, gitHubRequests (how many GitHub requests the reads made)
#   issues    = @{ result = 'ok' | 'failed'; readAt; reason; items = <GitHub issues> }
#   comments  = @{ <issue number> = @{ result; reason; items = <GitHub issue comments> } }
#   pulls     = @{ result; readAt; reason; items = <GitHub pull requests> }
#   ciResultRuns = @{ readAt; bySha = @{ <commit> = @{ result; reason; workflowRuns = <GitHub workflow runs>;
#                  runJobs = @{ <run id> = <GitHub jobs of the run> } } } }  (SF-CI-RESULT-READ-1)
#   settings  = @{ result = 'ok' | 'none' | 'failed'; readAt; reason; text }
#   registry  = the same, for the work-type registry

function Get-SfAppSnapshotSchemaText {
    <# The app-snapshot schema, from schemas/ of the factory (Read-SfFactorySchema). #>
    [CmdletBinding()]
    param()
    Read-SfFactorySchema -Path 'schemas/app-snapshot.schema.json'
}

function Test-SfAppSnapshotDocument {
    <#
        Checks one JSON text against the app-snapshot schema. Returns the
        problems, one string each; empty means the schema accepts it
        (Get-SfSchemaProblem).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Json)
    Get-SfSchemaProblem -Json $Json -SchemaText (Get-SfAppSnapshotSchemaText)
}

function Format-SfAppTime {
    <#
        A time as the schema writes it (yyyy-MM-ddTHH:mm:ssZ, UTC), from GitHub
        text or a [datetime] that ConvertFrom-Json made. $null when it is not
        a time: the schema then refuses the document, so a wrong time is never
        written as a right one.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Value)
    $format = 'yyyy-MM-ddTHH:mm:ssZ'
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime().ToString($format, $culture) }
    if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime.ToString($format, $culture) }
    $parsed = [datetimeoffset]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal
    if ([datetimeoffset]::TryParse([string]$Value, $culture, $styles, [ref]$parsed)) { return $parsed.UtcDateTime.ToString($format, $culture) }
    $null
}

function Get-SfAppShortText {
    <# A reason no longer than the schema allows, so a long gh error cannot make the document invalid. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][int]$Max)
    if ($null -eq $Text) { return $null }
    $one = ($Text -replace '\s+', ' ').Trim()
    if ($one.Length -le $Max) { return $one }
    $one.Substring(0, $Max - 3) + '...'
}

function Get-SfAppLabelName {
    <# Every label name of a GitHub issue, as GitHub gives them. #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Issue)
    , @(@($Issue['labels']) | ForEach-Object {
            if ($_ -is [System.Collections.IDictionary]) { [string]$_['name'] } elseif ($null -ne $_) { [string]$_ }
        } | Where-Object { $_ })
}

function Test-SfAppJobIssue {
    <#
        True when a GitHub issue is a job ticket: it is not a pull request (the
        issues list holds pull requests too, with a pull_request field) and it
        has at least one label that starts with factory: (design section 4).
        The control issue and the lock issue can pass this test too: a reader
        that has the settings file also leaves out the issues it names
        (Select-SfAppJobIssue for the app, SF-CONTROL-ISSUE-JOBS-1).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Issue)
    if ($Issue -isnot [System.Collections.IDictionary]) { return $false }
    if ($Issue.Contains('pull_request') -and $null -ne $Issue['pull_request']) { return $false }
    [bool]@((Get-SfAppLabelName -Issue $Issue) | Where-Object { $_.StartsWith('factory:', [System.StringComparison]::Ordinal) }).Count
}

function Select-SfAppJobIssue {
    <#
        The job tickets of an issues list, for the app: each issue that
        Test-SfAppJobIssue takes, and that is not in -SkipIssues (the control
        issue and the lock issue, from ConvertTo-SfAppDocumentRead). When the
        settings file is not known, -SkipIssues is empty and no issue is left
        out: a real job never disappears in silence (hard rule 13;
        SF-CONTROL-ISSUE-JOBS-1).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Issues, [Parameter(Mandatory)][AllowEmptyCollection()][long[]]$SkipIssues)
    @($Issues) | Where-Object { (Test-SfAppJobIssue -Issue $_) -and $SkipIssues -notcontains [long]$_['number'] }
}

function Get-SfAppLeftOutIssue {
    <#
        Each issue that Select-SfAppJobIssue leaves out by its number, and
        that has the label of a job state (Get-SfJobLabelState knows the
        states). A correct control issue has at most the owner's two switches,
        and a correct lock issue has no label, so such an issue can be a real
        job that the settings file names by mistake. The coordinator skips it
        too, so the snapshot says so: number, link and a reason that the app
        and the export tool both show (SF-CONTROL-ISSUE-JOBS-1). Closed
        issues count: a merged job goes out of History the same way.
        -Settings is the document that Read-SfTargetSettings took, or $null.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyCollection()][object[]]$Issues, [Parameter()][AllowNull()][System.Collections.IDictionary]$Settings)
    if ($null -eq $Settings) { return }
    $named = @(
        [pscustomobject]@{ Number = $Settings['controlIssue']; Name = 'the control issue'; Field = 'controlIssue' }
        [pscustomobject]@{ Number = $(if ($Settings['coordinator'] -is [System.Collections.IDictionary]) { $Settings['coordinator']['lockIssue'] }); Name = 'the lock issue'; Field = 'coordinator.lockIssue' }
    ) | Where-Object { $null -ne $_.Number }
    foreach ($issue in @($Issues)) {
        if (-not (Test-SfAppJobIssue -Issue $issue)) { continue }
        $as = @($named | Where-Object { $_.Number -eq $issue['number'] })
        if (-not $as.Count) { continue }
        if (-not @((Get-SfAppLabelName -Issue $issue) | Where-Object { (Get-SfJobLabelState -Labels @($_)).State }).Count) { continue }
        [ordered]@{
            issue  = [int]$issue['number']
            link   = [string]$issue['html_url']
            reason = "Issue #$($issue['number']) has the label of a job state. The settings file (.factory/settings.json) names it as $($as.Name -join ' and '), so the factory does not step it. " +
                "The app does not show it as a job, or a pull request that closes only it. If it is a job ticket, correct $($as.Field -join ' and ') in that file."
        }
    }
}

function Get-SfClosedIssueNumber {
    <#
        The one reader of "Closes #<issue>" in a pull request text (design
        section 4), for the app and the coordinator. Only that word counts;
        another closing word GitHub may know is not read here. Any account
        can write the text, so a number is parsed with no cast that can
        throw: a number outside 1 to 9999999999 (the range of the
        coordinator's -Issue) is left out (SF-COORDINATOR-EVENTS-1 review).
        Gives each number once, in the order of the text, as [long].
    #>
    [CmdletBinding()]
    [OutputType([long[]])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    if (-not $Body) { return }
    $found = [System.Collections.Generic.List[long]]::new()
    foreach ($m in [regex]::Matches($Body, '(?im)(?<![\w-])closes\s+#([0-9]+)\b')) {
        $n = [long]0
        if (-not [long]::TryParse($m.Groups[1].Value, [System.Globalization.NumberStyles]::None, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { continue }
        if ($n -lt 1 -or $n -gt 9999999999) { continue }
        if (-not $found.Contains($n)) { $found.Add($n) }
    }
    $found.ToArray()
}

function Get-SfAppClosedIssue {
    <#
        The issue numbers a pull request text closes, for the app snapshot,
        as [int] (Get-SfClosedIssueNumber reads them). A number past the
        Int32 range is left out, never a throw.
    #>
    [CmdletBinding()]
    [OutputType([int[]])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Body)
    $found = [System.Collections.Generic.List[int]]::new()
    foreach ($n in @(Get-SfClosedIssueNumber -Body $Body)) {
        if ($n -le [int]::MaxValue) { $found.Add([int]$n) }
    }
    if (-not $found.Count) { return }
    $found.ToArray()
}

function Test-SfAppCoordinatorAuthor {
    <#
        True when a comment carries the login and the GitHub App of one
        coordinator source of the settings file (design section 5). The
        comment's GitHub App is its performed_via_github_app slug. Measured
        2026-11-29 on a routine's comment in factory-sandbox (issue 17): the
        slug is "claude", and user.login is the owner's account.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Comment, [Parameter()][AllowNull()][object[]]$Sources)
    # One rule for every reader of the factory's comments (SF-MERGE-PROOF-1).
    Test-SfTrustedCommentAuthor -Comment $Comment -Sources $Sources -Kind coordinator
}

function Select-SfStatusComment {
    <#
    .SYNOPSIS
        Finds and reads the status comment of one job ticket.
    .DESCRIPTION
        Returns the status part of a job in the snapshot: result ('ok', 'none'
        or 'not-known'), document, reason, commentLink and updatedAt.
        - No comment holds the status block: none.
        - CoordinatorSources is $null (the settings file was not read, or its
          reader refused it): Not known. The factory cannot tell which comment
          the coordinator wrote.
        - No status comment from a coordinator source, or more than one: Not
          known. The coordinator writes one status comment and rewrites it.
        - The one comment: ConvertFrom-SfStatusComment reads it. A document for
          another issue is Not known.
    #>
    [CmdletBinding()]
    param(
        [Parameter()][AllowNull()][object[]]$Comments,
        [Parameter()][AllowNull()][object[]]$CoordinatorSources,
        [Parameter(Mandatory)][int]$Issue
    )
    $marker = (Get-SfJobStatusMarker).Start
    $notKnown = {
        param($why, $comment)
        [ordered]@{
            result      = 'not-known'
            document    = $null
            reason      = (Get-SfAppShortText -Text "Not known: $why" -Max 1000)
            commentLink = if ($comment) { [string]$comment['html_url'] } else { $null }
            updatedAt   = if ($comment) { Format-SfAppTime $comment['updated_at'] } else { $null }
        }
    }
    $withBlock = @(@($Comments) | Where-Object { $_ -is [System.Collections.IDictionary] -and ([string]$_['body']).Contains($marker) })
    if (-not $withBlock.Count) {
        return [ordered]@{ result = 'none'; document = $null; reason = $null; commentLink = $null; updatedAt = $null }
    }
    if ($null -eq $CoordinatorSources) {
        return (& $notKnown 'the factory did not read the settings file, so it cannot tell which comment the coordinator wrote.' $null)
    }
    # One rule with the coordinator, which finds the comment it rewrites the
    # same way (Find-SfCoordinatorStatusComment, SF-COORDINATOR-1).
    $found = Find-SfCoordinatorStatusComment -Comments $withBlock -Sources $CoordinatorSources
    if ($found.Result -eq 'none') {
        return (& $notKnown 'no status comment comes from a coordinator account that the settings file trusts.' $null)
    }
    if ($found.Result -eq 'not-known') {
        return (& $notKnown "the job ticket has $($found.Count) status comments from the coordinator." $null)
    }
    $comment = $found.Comment
    $parsed = ConvertFrom-SfStatusComment -Body ([string]$comment['body'])
    if ($parsed.Result -ne 'ok') { return (& $notKnown ($parsed.Reason -replace '^Not known:\s*', '') $comment) }
    if ($parsed.Status['issue'] -ne $Issue) {
        return (& $notKnown "the status comment names issue #$($parsed.Status['issue'])." $comment)
    }
    [ordered]@{
        result      = 'ok'
        document    = $parsed.Status
        reason      = $null
        commentLink = [string]$comment['html_url']
        updatedAt   = Format-SfAppTime $comment['updated_at']
    }
}

function ConvertTo-SfAppDocumentRead {
    <#
        One file the factory reads with its own reader, as the snapshot holds
        it: ok with the document, none when the file is not there, or Not
        known with the reason when the read failed or the reader refused it.
        Settings gives back the coordinator sources too ($null unless ok), and
        SkipIssues: the numbers of the control issue and the lock issue, which
        are never job tickets (design section 4; the same two that
        Invoke-SfCoordinatorRun skips). It is empty unless ok. Registry is the
        registry as its reader gives it, or $null (SF-APP-ONE-JOB-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Read, [Parameter(Mandatory)][ValidateSet('settings', 'registry')][string]$Kind)
    $result = [ordered]@{ result = 'none'; document = $null; reason = $null }
    $sources = $null
    $registryRead = $null
    $skip = [long[]]@()
    if ($Read['result'] -eq 'none') { return [pscustomobject]@{ Document = $result; CoordinatorSources = $null; SkipIssues = $skip } }
    if ($Read['result'] -ne 'ok') {
        $result.result = 'not-known'
        $result.reason = Get-SfAppShortText -Text ([string]$Read['reason'] ?? 'GitHub did not give the file.') -Max 1000
        if (-not $result.reason) { $result.reason = 'GitHub did not give the file.' }
        return [pscustomobject]@{ Document = $result; CoordinatorSources = $null; SkipIssues = $skip }
    }
    $text = [string]$Read['text']
    if ($Kind -eq 'settings') {
        try {
            $settings = Read-SfTargetSettings -Json $text
            $doc = $text | ConvertFrom-Json -AsHashtable -ErrorAction Stop
            $result.result = 'ok'
            $result.document = $doc
            $sources = @(@($doc['trustedSources']) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'coordinator' })
            $skip = [long[]]@(@($settings.coordinator.lockIssue, $settings.controlIssue) | Where-Object { $null -ne $_ })
        }
        catch {
            $result.result = 'not-known'
            $result.reason = Get-SfAppShortText -Text $_.Exception.Message -Max 1000
        }
    }
    else {
        $registry = ConvertFrom-SfWorkTypeRegistry -Json $text
        if ($registry.Result -eq 'ok') {
            $result.result = 'ok'
            $result.document = $text | ConvertFrom-Json -AsHashtable
            $registryRead = $registry.Registry
        }
        else {
            $result.result = 'not-known'
            $result.reason = Get-SfAppShortText -Text $registry.Reason -Max 1000
        }
    }
    [pscustomobject]@{ Document = $result; CoordinatorSources = $sources; SkipIssues = $skip; Registry = $registryRead }
}

function ConvertTo-SfAppRead {
    <# One entry of reads: ok, or failed with a reason. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$ReadAt, [Parameter()][bool]$Ok, [Parameter()][AllowNull()][string]$Reason)
    [ordered]@{
        result = if ($Ok) { 'ok' } else { 'failed' }
        readAt = Format-SfAppTime $ReadAt
        reason = if ($Ok) { $null } else { Get-SfAppShortText -Text ($Reason ? $Reason : 'GitHub did not answer.') -Max 500 }
    }
}

function Get-SfAppPullsByBranch {
    <#
        The pull requests from a branch of the target itself, by the name of
        that branch, from GitHub's list of all of them. $null when the list, or
        one item of it, is not in GitHub's shape: the pull request of a job is
        then Not known (SF-APP-ONE-JOB-1).

        A fork can have a branch of the same name. The coordinator asks GitHub
        for the branches of the owner only
        (Read-SfCoordinatorBranchPullRequests), and the merge command compares
        the head repository. This list has every pull request, so the head
        repository is compared here with the base, which is the target. GitHub gives null for a fork that is gone.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Pulls)
    if ($Pulls -isnot [System.Collections.IList]) { return $null }
    $byBranch = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[object]]]::new([System.StringComparer]::Ordinal)
    foreach ($pull in $Pulls) {
        if ($pull -isnot [System.Collections.IDictionary]) { return $null }
        $head = $pull['head']
        if ($head -isnot [System.Collections.IDictionary] -or $head['ref'] -isnot [string] -or -not $head.Contains('repo')) { return $null }
        if ($null -eq $head['repo']) { continue }
        $from = Get-SfMergeProofValue -Object $pull -Keys 'head', 'repo', 'full_name'
        $to = Get-SfMergeProofValue -Object $pull -Keys 'base', 'repo', 'full_name'
        if ($from -isnot [string] -or $to -isnot [string]) { return $null }
        if ($from -ne $to) { continue }
        if (-not $byBranch.ContainsKey($head['ref'])) { $byBranch[$head['ref']] = [System.Collections.Generic.List[object]]::new() }
        $byBranch[$head['ref']].Add($pull)
    }
    # The comma keeps an empty dictionary from being nothing.
    , $byBranch
}

function Select-SfAppJobPullRequest {
    <# The pull request of one job for the snapshot, by the coordinator's rule: @{ result; number }. -ByBranch: from Get-SfAppPullsByBranch. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$ByBranch, [Parameter(Mandatory)][int]$Issue)
    if ($null -eq $ByBranch) { return [ordered]@{ result = 'not-known'; number = $null } }
    $branch = Get-SfJobBranchName -Issue $Issue
    # Not an if expression: it gives $null for an empty list.
    $mine = [System.Collections.Generic.List[object]]::new()
    if ($ByBranch.ContainsKey($branch)) { $mine = $ByBranch[$branch] }
    $one = Select-SfJobPullRequest -Pulls $mine -Branch $branch
    [ordered]@{ result = [string]$one.Result; number = $(if ($one.Result -ceq 'one') { [int]$one.PullRequest['number'] } else { $null }) }
}

function ConvertTo-SfAppSnapshotEntry {
    <#
    .SYNOPSIS
        One repository of the app snapshot, from the raw reads the tool made.
    .DESCRIPTION
        The shape of one entry of schemas/app-snapshot.schema.json. The tool
        writes it into the file with Merge-SfAppSnapshot, which checks the
        whole document against the schema.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Reads)

    $settings = ConvertTo-SfAppDocumentRead -Read $Reads['settings'] -Kind settings
    $registry = ConvertTo-SfAppDocumentRead -Read $Reads['registry'] -Kind registry

    # The pull request of each job is the one of its own branch. A read that
    # failed has no list, and that is Not known.
    $byBranch = Get-SfAppPullsByBranch -Pulls $Reads['pulls']['items']
    $ownPulls = [System.Collections.Generic.HashSet[int]]::new()

    # ---- the job tickets ----
    $issuesRead = $Reads['issues']
    $jobs = $null
    $leftOut = $null
    $jobNumbers = $null
    if ($issuesRead['result'] -eq 'ok') {
        $jobs = [System.Collections.Generic.List[object]]::new()
        $leftOut = @(Get-SfAppLeftOutIssue -Issues $issuesRead['items'] -Settings $settings.Document.document)
        $jobNumbers = [System.Collections.Generic.HashSet[int]]::new()
        foreach ($issue in @(Select-SfAppJobIssue -Issues $issuesRead['items'] -SkipIssues $settings.SkipIssues)) {
            $number = [int]$issue['number']
            $null = $jobNumbers.Add($number)
            $commentsRead = $Reads['comments'][$number]
            $status = if ($commentsRead -is [System.Collections.IDictionary] -and $commentsRead['result'] -eq 'ok') {
                Select-SfStatusComment -Comments @($commentsRead['items']) -CoordinatorSources $settings.CoordinatorSources -Issue $number
            }
            else {
                $why = if ($commentsRead -is [System.Collections.IDictionary] -and $commentsRead['reason']) { ' ' + [string]$commentsRead['reason'] } else { '' }
                [ordered]@{
                    result = 'not-known'; document = $null; commentLink = $null; updatedAt = $null
                    reason = Get-SfAppShortText -Text "Not known: GitHub did not give the comments of issue #$number.$why" -Max 1000
                }
            }
            # What happened to the job (SF-APP-ONE-JOB-1). Not an if
            # expression: it gives $null for an empty list, and a job with
            # no event yet is an answer, not Not known.
            $events = $null
            if ($commentsRead -is [System.Collections.IDictionary] -and $commentsRead['result'] -eq 'ok') {
                $events = (Get-SfAppJobEvent -Comments @($commentsRead['items']) -Issue $number -Title ([string]$issue['title']) -Settings $settings.Document.document -Registry $registry.Registry -Now ([DateTimeOffset]::UtcNow)).Events
            }
            $own = Select-SfAppJobPullRequest -ByBranch $byBranch -Issue $number
            if ($own['number']) { $null = $ownPulls.Add($own['number']) }
            $jobs.Add([ordered]@{
                    issue     = $number
                    title     = Get-SfAppShortText -Text ([string]$issue['title']) -Max 300
                    link      = [string]$issue['html_url']
                    open      = ([string]$issue['state'] -eq 'open')
                    labels    = (Get-SfAppLabelName -Issue $issue)
                    updatedAt = Format-SfAppTime $issue['updated_at']
                    status    = $status
                    events    = $events
                    pullRequest = $own
                })
        }
    }

    # ---- the pull requests that close a job ticket or are the job's own, with their CI result runs ----
    $pullsRead = $Reads['pulls']
    $pulls = $null
    $runsFailed = [System.Collections.Generic.List[int]]::new()
    $runsUnreadable = [System.Collections.Generic.List[int]]::new()
    if ($pullsRead['result'] -eq 'ok') {
        $pulls = [System.Collections.Generic.List[object]]::new()
        foreach ($pull in @($pullsRead['items'] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            $closes = @(Get-SfAppClosedIssue -Body ([string]$pull['body']) | Where-Object { $settings.SkipIssues -notcontains $_ })
            if ($null -ne $jobNumbers) { $closes = @($closes | Where-Object { $jobNumbers.Contains($_) }) }
            if (-not $closes.Count -and -not $ownPulls.Contains([int]$pull['number'])) { continue }
            $sha = [string]$pull['head']['sha']
            $runsRead = $Reads['ciResultRuns']['bySha'][$sha]
            $runs = $null
            if ($runsRead -is [System.Collections.IDictionary] -and $runsRead['result'] -eq 'ok') {
                # The factory's one reader of CI result (SF-CI-RESULT-READ-1):
                # the jobs named CI result of the workflow runs of the head.
                # A read it cannot read, or a job with no link, is Not known.
                $list = Get-SfCiResultJobList -WorkflowRuns $runsRead['workflowRuns'] -RunJobs $runsRead['runJobs']
                # Not an if expression: it gives $null for an empty list, and
                # no CI result job yet is an answer, not Not known.
                $mine = $null
                if ($null -ne $list) { $mine = @($list.runs | Where-Object { $_.commit -ceq $sha }) }
                if ($null -eq $mine -or @($mine | Where-Object { -not $_.link }).Count) { $runsUnreadable.Add([int]$pull['number']) }
                else {
                    $runs = @($mine | ForEach-Object { [ordered]@{ status = [string]$_.status; conclusion = $_.conclusion; commit = [string]$_.commit; link = [string]$_.link; completedAt = (Format-SfAppTime $_.completedAt) } })
                }
            }
            else { $runsFailed.Add([int]$pull['number']) }
            $state = if ($pull['merged_at']) { 'merged' } elseif ([string]$pull['state'] -eq 'closed') { 'closed' } else { 'open' }
            $pulls.Add([ordered]@{
                    number       = [int]$pull['number']
                    title        = Get-SfAppShortText -Text ([string]$pull['title']) -Max 300
                    link         = [string]$pull['html_url']
                    state        = $state
                    draft        = ($pull['draft'] -eq $true)
                    headCommit   = $sha
                    closesIssues = $closes
                    mergedAt     = Format-SfAppTime $pull['merged_at']
                    ciResultRuns = $runs
                })
        }
    }
    $runsReason = if ($pullsRead['result'] -ne 'ok') { 'The app did not read the CI result runs, because GitHub did not give the pull requests.' }
    else {
        $parts = @(
            if ($runsFailed.Count) { 'GitHub did not give the CI result runs of pull request ' + (($runsFailed | ForEach-Object { "#$_" }) -join ', ') + '.' }
            if ($runsUnreadable.Count) { 'GitHub gave the CI result runs of pull request ' + (($runsUnreadable | ForEach-Object { "#$_" }) -join ', ') + ' in a form that the app cannot read.' }
        )
        if ($parts.Count) { $parts -join ' ' } else { $null }
    }

    [ordered]@{
        repository   = [string]$Reads['repository']
        readAt       = Format-SfAppTime $Reads['readAt']
        gitHubRequests = $Reads['gitHubRequests']
        reads        = [ordered]@{
            issues       = ConvertTo-SfAppRead -ReadAt $issuesRead['readAt'] -Ok ($issuesRead['result'] -eq 'ok') -Reason $issuesRead['reason']
            pullRequests = ConvertTo-SfAppRead -ReadAt $pullsRead['readAt'] -Ok ($pullsRead['result'] -eq 'ok') -Reason $pullsRead['reason']
            ciResultRuns = ConvertTo-SfAppRead -ReadAt ($Reads['ciResultRuns']['readAt'] ?? $pullsRead['readAt']) -Ok ($null -eq $runsReason) -Reason $runsReason
            settings     = ConvertTo-SfAppRead -ReadAt $Reads['settings']['readAt'] -Ok ($Reads['settings']['result'] -in 'ok', 'none') -Reason $Reads['settings']['reason']
            registry     = ConvertTo-SfAppRead -ReadAt $Reads['registry']['readAt'] -Ok ($Reads['registry']['result'] -in 'ok', 'none') -Reason $Reads['registry']['reason']
        }
        jobs         = if ($null -eq $jobs) { $null } else { , @($jobs) }
        leftOutIssues = if ($null -eq $leftOut) { $null } else { , @($leftOut) }
        pullRequests = if ($null -eq $pulls) { $null } else { , @($pulls) }
        settings     = $settings.Document
        registry     = $registry.Document
    }
}

function ConvertTo-SfAppPlainValue {
    <#
        A copy of a parsed document with each [datetime] that ConvertFrom-Json
        made turned back into the schema's time text, so a file read again
        keeps its times as text.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime] -or $Value -is [datetimeoffset]) { return (Format-SfAppTime $Value) }
    if ($Value -is [System.Collections.IDictionary]) {
        $copy = [ordered]@{}
        foreach ($key in $Value.Keys) { $copy[$key] = ConvertTo-SfAppPlainValue $Value[$key] }
        return $copy
    }
    if ($Value -is [System.Collections.IList] -and $Value -isnot [string]) {
        return , @(foreach ($item in $Value) { , (ConvertTo-SfAppPlainValue $item) })
    }
    $Value
}

function Update-SfAppSnapshotEntry {
    <#
        Moves one entry of a version 1, 2 or 3 snapshot to version 4
        (SF-APP-ONE-JOB-1, SF-MODEL-NEWEST-1). The tool that wrote version 1
        or 2 did not read the events of a job, the end of a CI result job or
        the count of requests, so each is null: not known. The tool that wrote
        version 3 did not read the model of a worker, so it is null in each
        event. A part that is no object stays as it is, and the schema refuses
        it.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Entry, [Parameter(Mandatory)][int]$Version)
    if ($Entry -isnot [System.Collections.IDictionary]) { return }
    if ($Version -eq 3) {
        foreach ($job in @($Entry['jobs'])) {
            if ($job -isnot [System.Collections.IDictionary]) { continue }
            foreach ($happened in @($job['events'])) { if ($happened -is [System.Collections.IDictionary]) { $happened['model'] = $null } }
        }
        return
    }
    $Entry['gitHubRequests'] = $null
    foreach ($job in @($Entry['jobs'])) { if ($job -is [System.Collections.IDictionary]) { $job['events'] = $null; $job['pullRequest'] = [ordered]@{ result = 'not-known'; number = $null } } }
    foreach ($pull in @($Entry['pullRequests'])) {
        if ($pull -isnot [System.Collections.IDictionary]) { continue }
        foreach ($run in @($pull['ciResultRuns'])) { if ($run -is [System.Collections.IDictionary]) { $run['completedAt'] = $null } }
    }
}

function Merge-SfAppSnapshot {
    <#
    .SYNOPSIS
        Writes one repository entry into the snapshot file's text.
    .DESCRIPTION
        Gives back the JSON text of the whole document: the entries of the
        existing file, with the entry of the same repository (GitHub names
        ignore case) replaced in its place, or the new entry at the end. A
        file of version 1, 2 or 3 becomes version 4. It
        throws, and the tool writes nothing, when the existing file is not
        JSON or has another schema version, or when the app-snapshot schema
        refuses the document.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$ExistingJson,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Entry
    )
    $repositories = [System.Collections.Generic.List[object]]::new()
    $placed = $false
    if ($ExistingJson) {
        # -NoEnumerate: a list with one object in it must stay a list, never
        # read as that object (SF-JSON-LIST-READ-1).
        try { $existing = $ExistingJson | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop }
        catch { throw 'The snapshot file is not valid JSON. The tool does not write over it.' }
        if ($existing -isnot [System.Collections.IDictionary]) { throw 'The snapshot file is not one JSON object. The tool does not write over it.' }
        $version = $existing['schemaVersion']
        if ($version -notin 1, 2, 3, 4) { throw "The snapshot file has schema version $version. This tool writes version 4, and does not write over it." }
        foreach ($old in @($existing['repositories'])) {
            if ($old -is [System.Collections.IDictionary] -and [string]$old['repository'] -eq [string]$Entry['repository']) {
                if (-not $placed) { $repositories.Add($Entry); $placed = $true }
                continue
            }
            $kept = ConvertTo-SfAppPlainValue $old
            # Version 1 has no leftOutIssues, and its tool left no issue out:
            # none, or not known (null) when it did not read the issues. An
            # entry that is no object stays as it is, and the schema refuses it.
            if ($version -eq 1 -and $kept -is [System.Collections.IDictionary]) { $kept['leftOutIssues'] = if ($null -eq $kept['jobs']) { $null } else { , @() } }
            if ($version -lt 4) { Update-SfAppSnapshotEntry -Entry $kept -Version $version }
            $repositories.Add($kept)
        }
    }
    if (-not $placed) { $repositories.Add($Entry) }
    $document = [ordered]@{ schemaVersion = 4; repositories = @($repositories) }
    $json = ConvertTo-Json -InputObject $document -Depth 40
    $problems = @(Test-SfAppSnapshotDocument -Json $json)
    if ($problems.Count) { throw ('The app-snapshot schema refuses the snapshot. The tool writes nothing: ' + ($problems -join ' ')) }
    $json
}
