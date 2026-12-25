# The target's CI workflows, as the bootstrap reads and changes them (design
# section 13, step 5, and "An existing CI"; SF-BOOTSTRAP-1).
#
# The bootstrap adds ONE job named "CI result" to the target's CI: it needs
# every other job, runs with if: always(), and passes only when every result
# is success (AGENTS.md section 3, design section 5). If a job by that name is
# already there, the bootstrap reads it and says whether the guard accepts it
# (CiResultJob.ps1). It never writes over it.
#
# This is a reader of the YAML shapes a GitHub workflow uses, not a YAML
# parser: no YAML module is part of the factory, and the change must keep
# every line of the target's own file as it is. A shape it does not know
# (flow style jobs: {}, a tab) is "not known", never a guess (hard rule 13),
# and the bootstrap then changes nothing in that file.
#
# Pure: the text comes in, text goes out. The boundary reads the files.

function Split-SfWorkflowLine {
    <# The lines of a text, and the line ending it uses (CRLF when any line ends so). #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $newLine = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
    [pscustomobject]@{ Lines = @($Text -split "`r?`n"); NewLine = $newLine }
}

function Get-SfYamlIndent {
    <# The count of spaces at the start of a line. #>
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Line)
    $Line.Length - $Line.TrimStart(' ').Length
}

function Test-SfYamlContent {
    <# True for a line that holds a key or a value: not blank, not only a comment. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Line)
    $t = $Line.Trim()
    [bool]($t -and -not $t.StartsWith('#'))
}

function ConvertFrom-SfYamlScalar {
    <# One plain YAML value: the comment after it removed, then its quotes. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    $v = ($Value -replace '\s+#.*$', '').Trim()
    if ($v.Length -ge 2 -and (($v[0] -eq '"' -and $v[-1] -eq '"') -or ($v[0] -eq "'" -and $v[-1] -eq "'"))) {
        $v = $v.Substring(1, $v.Length - 2)
    }
    $v
}

function ConvertFrom-SfYamlList {
    <# The values of a flow list "[a, b]", or of one scalar "a". #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    $v = ($Value -replace '\s+#.*$', '').Trim()
    if ($v.StartsWith('[') -and $v.EndsWith(']')) {
        return @($v.Substring(1, $v.Length - 2) -split ',' | ForEach-Object { ConvertFrom-SfYamlScalar $_ } | Where-Object { $_ })
    }
    @(ConvertFrom-SfYamlScalar $v | Where-Object { $_ })
}

function Get-SfYamlBlock {
    <#
        The lines under the key at line $At, up to the next line with content
        at the key's indent or less. Returns Start, End (exclusive) and the
        indent of the first line with content (0 when the block is empty).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string[]]$Lines, [Parameter(Mandatory)][int]$At)
    $keyIndent = Get-SfYamlIndent $Lines[$At]
    $end = $Lines.Count
    $childIndent = 0
    for ($i = $At + 1; $i -lt $Lines.Count; $i++) {
        if (-not (Test-SfYamlContent $Lines[$i])) { continue }
        $ind = Get-SfYamlIndent $Lines[$i]
        if ($ind -le $keyIndent) { $end = $i; break }
        if (-not $childIndent) { $childIndent = $ind }
    }
    [pscustomobject]@{ Start = $At + 1; End = $end; ChildIndent = $childIndent }
}

function Get-SfYamlListValue {
    <#
        The values of the key at line $At: a flow list or a scalar on the
        same line ($Value), or the "- item" lines under it, up to $End.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string[]]$Lines, [Parameter(Mandatory)][int]$At, [Parameter(Mandatory)][AllowEmptyString()][string]$Value, [Parameter(Mandatory)][int]$End)
    if (($Value -replace '\s+#.*$', '').Trim()) { return @(ConvertFrom-SfYamlList $Value) }
    $keyIndent = Get-SfYamlIndent $Lines[$At]
    @(for ($j = $At + 1; $j -lt $End; $j++) {
            if (-not (Test-SfYamlContent $Lines[$j])) { continue }
            if ((Get-SfYamlIndent $Lines[$j]) -le $keyIndent) { break }
            $t = $Lines[$j].Trim()
            if ($t.StartsWith('- ')) { ConvertFrom-SfYamlScalar $t.Substring(2) }
        })
}

function Get-SfWorkflowSizeProblem {
    <#
        Why a text is too large to read, or $null. A builder's branch can
        write the text, and the coordinator holds its lock while it reads: a
        large text must not hold it for minutes.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][AllowEmptyString()][string[]]$Lines)
    if ($Text.Length -gt 200000) { return 'it has more than 200000 characters' }
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i].Length -gt 20000) { return "line $($i + 1) has more than 20000 characters" }
    }
    $null
}

function Read-SfWorkflowJobs {
    <#
    .SYNOPSIS
        Reads the trigger and the jobs of one GitHub workflow text.
    .DESCRIPTION
        Returns Readable (false when a shape is not known, with Reason),
        OnPullRequest (the workflow runs on pull_request), PullRequestFilters
        (the filters that keep some pull requests from a run),
        DefaultsWorkingDirectory (the top-level defaults set one), Jobs (Id,
        Name, Needs, HasAlways, If, RunsOn, Line), JobIndent, Unit (the indent step of
        the file), InsertAt (the line after the last line of the last job)
        and the Lines and NewLine of the text.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    $split = Split-SfWorkflowLine $Text
    # A typed list goes to each helper as it is. An untyped one is copied for
    # each call, which took 40 seconds on a text with 15000 jobs.
    $lines = [string[]]$split.Lines
    $notKnown = {
        param($why)
        [pscustomobject]@{ Readable = $false; Reason = $why; OnPullRequest = $false; PullRequestFilters = @(); TriggerNotRead = $null; DefaultsWorkingDirectory = $false; Jobs = @(); JobIndent = 0; Unit = 2; InsertAt = -1; Lines = $lines; NewLine = $split.NewLine }
    }
    $tooLarge = Get-SfWorkflowSizeProblem -Text $Text -Lines $lines
    if ($tooLarge) { return (& $notKnown $tooLarge) }
    if (@($lines | Where-Object { $_ -match '^\s*\t' }).Count) { return (& $notKnown 'it has a tab at the start of a line') }

    $topKey = '^(?<k>"[^"]*"|''[^'']*''|[^\s:#''"][^:#]*?)\s*:(?:\s+(?<rest>.*)|\s*)$'
    $onAt = -1; $jobsAt = -1; $defaultsAt = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if (-not (Test-SfYamlContent $lines[$i]) -or (Get-SfYamlIndent $lines[$i]) -ne 0) { continue }
        if ($lines[$i] -notmatch $topKey) { continue }
        $k = ConvertFrom-SfYamlScalar $Matches['k']
        # YAML 1.1 reads a bare on as true; GitHub's own files write on.
        if ($k -in 'on', 'true') { $onAt = $i }
        if ($k -eq 'jobs') { $jobsAt = $i }
        if ($k -eq 'defaults') { $defaultsAt = $i }
    }

    # A working directory in the top-level defaults applies to every run
    # step, also the CI result step, which has no checkout to start in.
    $defaultsWorkingDirectory = $false
    if ($defaultsAt -ge 0) {
        $block = Get-SfYamlBlock -Lines $lines -At $defaultsAt
        for ($i = $block.Start; $i -lt $block.End; $i++) {
            if ($lines[$i] -match '^\s*working-directory\s*:') { $defaultsWorkingDirectory = $true }
        }
    }

    # The trigger: on: pull_request, on: [push, pull_request], or a block
    # whose keys or list items name pull_request. In the block form, a filter
    # under pull_request (branches, paths, their -ignore forms, or types
    # without the default three) means some pull requests start no run.
    $pullRequestFilters = [System.Collections.Generic.List[string]]::new()
    $triggerNotRead = $null
    $onPullRequest = $false
    if ($onAt -ge 0) {
        $null = $lines[$onAt] -match $topKey
        $rest = $Matches['rest']
        if ($rest -and ($rest -replace '(^|\s+)#.*$', '').Trim()) {
            # A flow mapping on the on: line ({pull_request: {...}}) can hold
            # filters this reader does not parse: not known (review round 2).
            if (($rest -replace '(^|\s+)#.*$', '').Trim().StartsWith('{')) { $triggerNotRead = 'its on: trigger is written on one line in braces' }
            else { $onPullRequest = @(ConvertFrom-SfYamlList $rest) -contains 'pull_request' }
        }
        else {
            $block = Get-SfYamlBlock -Lines $lines -At $onAt
            for ($i = $block.Start; $i -lt $block.End; $i++) {
                if (-not (Test-SfYamlContent $lines[$i]) -or (Get-SfYamlIndent $lines[$i]) -ne $block.ChildIndent) { continue }
                $t = $lines[$i].Trim()
                $name = if ($t.StartsWith('- ')) { ConvertFrom-SfYamlScalar $t.Substring(2) } else { ConvertFrom-SfYamlScalar ($t -replace ':.*$', '') }
                if ($name -ne 'pull_request') { continue }
                $onPullRequest = $true
                if ($t.StartsWith('- ')) { continue }
                # Anything after "pull_request:" but a comment is a flow form
                # ({ paths: [...] }) this reader does not parse: not known.
                if (((($t -replace '^[^:]*:', '') -replace '(^|\s+)#.*$', '')).Trim()) { $triggerNotRead = 'its pull_request trigger is written on one line' }
                $sub = Get-SfYamlBlock -Lines $lines -At $i
                for ($j = $sub.Start; $j -lt $sub.End; $j++) {
                    if (-not (Test-SfYamlContent $lines[$j]) -or (Get-SfYamlIndent $lines[$j]) -ne $sub.ChildIndent) { continue }
                    if ($lines[$j] -notmatch '^\s*(?<k>[A-Za-z_-]+)\s*:\s*(?<v>.*)$') { continue }
                    $filter = $Matches['k']; $value = $Matches['v']
                    if ($filter -in 'branches', 'branches-ignore', 'paths', 'paths-ignore') { $pullRequestFilters.Add($filter) }
                    if ($filter -eq 'types') {
                        $types = Get-SfYamlListValue -Lines $lines -At $j -Value $value -End $sub.End
                        if (@('opened', 'synchronize', 'reopened' | Where-Object { $types -cnotcontains $_ }).Count) { $pullRequestFilters.Add('types') }
                    }
                }
            }
        }
    }

    if ($jobsAt -lt 0) { return (& $notKnown 'it has no jobs') }
    $null = $lines[$jobsAt] -match $topKey
    if ($Matches['rest'] -and ($Matches['rest'] -replace '(^|\s+)#.*$', '').Trim()) { return (& $notKnown 'its jobs are not written as a block') }
    $jobsBlock = Get-SfYamlBlock -Lines $lines -At $jobsAt
    $jobIndent = $jobsBlock.ChildIndent
    if (-not $jobIndent) { return (& $notKnown 'it has no jobs') }

    $jobStarts = [System.Collections.Generic.List[int]]::new()
    for ($i = $jobsBlock.Start; $i -lt $jobsBlock.End; $i++) {
        if (-not (Test-SfYamlContent $lines[$i])) { continue }
        $ind = Get-SfYamlIndent $lines[$i]
        if ($ind -lt $jobIndent) { return (& $notKnown "line $($i + 1) is not indented as a job") }
        if ($ind -eq $jobIndent) {
            if ($lines[$i] -notmatch '^\s*[A-Za-z_][A-Za-z0-9_-]*\s*:\s*(#.*)?$') { return (& $notKnown "line $($i + 1) is not a job id") }
            $jobStarts.Add($i)
        }
    }

    $jobs = [System.Collections.Generic.List[object]]::new()
    $unit = 0
    foreach ($start in $jobStarts) {
        $id = ($lines[$start].Trim() -replace '\s*:.*$', '')
        $block = Get-SfYamlBlock -Lines $lines -At $start
        if (-not $unit -and $block.ChildIndent) { $unit = $block.ChildIndent - $jobIndent }
        $job = [ordered]@{ Id = $id; Name = $null; Needs = @(); HasAlways = $false; If = $null; RunsOn = $null; Line = $start }
        for ($i = $block.Start; $i -lt $block.End; $i++) {
            if (-not (Test-SfYamlContent $lines[$i]) -or (Get-SfYamlIndent $lines[$i]) -ne $block.ChildIndent) { continue }
            if ($lines[$i] -notmatch '^\s*(?<k>[A-Za-z_-]+)\s*:\s*(?<v>.*)$') { continue }
            $key = $Matches['k']; $value = $Matches['v']
            switch ($key) {
                'name' { $job.Name = ConvertFrom-SfYamlScalar $value }
                'runs-on' { $job.RunsOn = ConvertFrom-SfYamlScalar $value }
                'if' { $job.HasAlways = $value -match 'always\(\)'; $job.If = ConvertFrom-SfYamlScalar $value }
                # A flow list written over more than one line ([a,
                # b]) is not read whole: its jobs read as not needed. That
                # is safe: the bootstrap and the guard then say a job is
                # missing, never that every job is needed.
                'needs' { $job.Needs = @(Get-SfYamlListValue -Lines $lines -At $i -Value $value -End $block.End) }
            }
        }
        $jobs.Add([pscustomobject]$job)
    }

    # The new job goes after the last line of the last job that is indented
    # under it, so a comment that ends a run script stays in that script.
    $insertAt = $jobsBlock.Start
    for ($i = $jobsBlock.Start; $i -lt $jobsBlock.End; $i++) {
        if ($lines[$i].Trim() -and (Get-SfYamlIndent $lines[$i]) -ge $jobIndent) { $insertAt = $i + 1 }
    }

    [pscustomobject]@{
        Readable                 = $true
        Reason                   = $null
        OnPullRequest            = $onPullRequest
        PullRequestFilters       = $pullRequestFilters.ToArray()
        TriggerNotRead           = $triggerNotRead
        DefaultsWorkingDirectory = $defaultsWorkingDirectory
        Jobs          = $jobs.ToArray()
        JobIndent     = $jobIndent
        Unit          = $(if ($unit -gt 0) { $unit } else { 2 })
        InsertAt      = $insertAt
        Lines         = $lines
        NewLine       = $split.NewLine
    }
}

function Get-SfWorkflowContinueOnError {
    <#
        The jobs of one workflow that have continue-on-error on the job or on
        a step (SF-CI-CONTINUE-ON-ERROR-1; design section 5, Merging). GitHub
        lets such a step fail and the job still pass, so CI result can pass
        on a test that failed.

        Known (false when the text has a shape that the factory does not
        read, with Reason), Jobs (their ids, in the order of the file; the CI
        result job counts too) and Sentence (what the bootstrap says, or
        $null when there is nothing to say).

        It reads the whole file as a tree (Read-SfWorkflowTree), not the
        lines that Read-SfWorkflowJobs reads. A caller that has the tree of
        $Read gives it in -Tree.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)]$Read, [Parameter()][AllowNull()][object]$Tree)
    $notKnown = {
        param($why)
        [pscustomobject]@{ Known = $false; Reason = $why; Jobs = [string[]]@(); Sentence = "Not known: the factory cannot read if a job in $Path has continue-on-error: $why. The guard then refuses each merge." }
    }
    if ($null -eq $Tree) { $Tree = Read-SfWorkflowTree -Read $Read }
    $facts = Get-SfWorkflowStepFact -Tree $Tree
    if (-not $facts.Known) { return (& $notKnown $facts.Reason) }
    $ids = [string[]]@($facts.Parts | Where-Object ContinueOnError | ForEach-Object Job)
    [pscustomobject]@{
        Known    = $true
        Reason   = $null
        Jobs     = $ids
        Sentence = $(if ($ids.Count) { "These jobs in $Path have continue-on-error, on the job or on a step: $($ids -join ', '). CI result can then pass when a test fails, and the guard refuses each merge. Remove continue-on-error, or set it to false." })
    }
}

function Get-SfWorkflowStepFact {
    <#
        What the jobs of one workflow tree say about their steps: Known,
        Reason (one phrase, or $null) and Parts, one for each job: Job (its
        id), Step ($null), ContinueOnError and Calls (Read-SfYamlStepFact).
        The tree keeps the answer, so a second question reads nothing again.
        -Budget: how many nodes can still be read, when more files share it.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Tree, [Parameter()][AllowNull()][object]$Budget)
    if (-not $Tree.Known) { return [pscustomobject]@{ Known = $false; Reason = $Tree.Reason; Parts = @() } }
    if ($null -ne $Tree.Facts) { return $Tree.Facts }
    if ($null -eq $Budget) { $Budget = [pscustomobject]@{ Left = 100000 } }
    $Tree.Facts = Read-SfYamlPartFact -Budget $Budget -Part @(foreach ($pair in $Tree.Jobs) { [pscustomobject]@{ Job = $pair.Key; Step = $null; Node = $pair.Value; Place = 'job' } })
    $Tree.Facts
}

function Read-SfYamlPartFact {
    <# Known, Reason and Parts for a list of parts of one file: each a Job, a Step, a Node and the Place of that node. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Part, [Parameter(Mandatory)]$Budget)
    $parts = [System.Collections.Generic.List[object]]::new()
    foreach ($one in $Part) {
        $fact = Read-SfYamlStepFact -Node $one.Node -Budget $Budget -Place $one.Place
        if ($null -eq $fact) { return [pscustomobject]@{ Known = $false; Reason = 'its aliases stand for too many lines'; Parts = @() } }
        $parts.Add([pscustomobject]@{ Job = $one.Job; Step = $one.Step; ContinueOnError = $fact.ContinueOnError; Calls = $fact.Calls })
    }
    [pscustomobject]@{ Known = $true; Reason = $null; Parts = $parts.ToArray() }
}

function Read-SfYamlStepFact {
    <#
        Two facts about a node and every node in it, from one walk. $null
        when $Budget ends first: not known.

        ContinueOnError: true when one has the key continue-on-error with any
        value but the plain word false. true, an expression, a text in
        quotes, an alias and an empty value all count: only false is known to
        change nothing.

        Calls: each key uses (SF-CI-CALLED-FILES-1), as Value (its node),
        Place and Map (the mapping that holds it). ConvertFrom-SfUsesValue
        says what it calls.

        $Node is the value of one job, or a part of an action ($Place). A key
        at any depth counts, so a step in a parallel group and a step that
        comes through an alias count too. Only the names that the workflow's
        writer chooses are left out, and only at the place where GitHub lets
        him choose them (Get-SfWorkflowPlace): the same word at another place
        leaves nothing out.

        It holds its own list of nodes to read, and does not call itself. An
        alias is one line, and a chain of aliases can be as long as the file,
        so the depth limit of Read-SfWorkflowYaml does not bound it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Node,
        # Left: how many nodes can still be read, for all jobs of one file
        # together. Many jobs can each have an alias of one long list.
        [Parameter(Mandatory)]$Budget,
        [Parameter()][string]$Place = 'job'
    )
    $continueOnError = $false
    $calls = [System.Collections.Generic.List[object]]::new()
    # The anchors that were read already, by name and place: the reader gives
    # each name one node. A few lines of aliases can stand for millions of
    # nodes; each is read one time for each place.
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $open = [System.Collections.Generic.Stack[object]]::new()
    $open.Push([pscustomobject]@{ Node = $Node; Place = $Place })
    while ($open.Count) {
        $next = $open.Pop()
        $here = $next.Node
        $at = $next.Place
        if ($here.Kind -ceq 'alias') {
            # The target can be an alias too, so it goes back on the list.
            if ($seen.Add("$at $($here.Name)")) { $open.Push([pscustomobject]@{ Node = $here.Target; Place = $at }) }
            continue
        }
        if ($here.Kind -ceq 'scalar') { continue }
        $inside = if ($here.Kind -ceq 'list') { $here.Items } else { $here.Pairs }
        $Budget.Left -= $inside.Count
        if ($Budget.Left -lt 0) { return $null }
        if ($here.Kind -ceq 'list') {
            # Only the steps are a list whose items have a place of their own.
            $itemPlace = if ($at -ceq 'step') { 'step' } else { 'other' }
            foreach ($item in $inside) { $open.Push([pscustomobject]@{ Node = $item; Place = $itemPlace }) }
            continue
        }
        foreach ($pair in $inside) {
            # -eq ignores case, and characters that nobody sees: whether
            # GitHub reads Continue-On-Error is not verified, and a wrong
            # refusal costs less than a wrong allow. A service can have the
            # name as its id: the id is no key, but its value is read.
            if ($at -cne 'services' -and $pair.Key -eq 'continue-on-error') {
                # Only a scalar node has a Style, so a list, a mapping and an
                # alias are not plain. -cmatch, and not -ceq, because -ceq
                # says that false with U+200B in it is false.
                if ($pair.Value.Style -cne 'plain' -or $pair.Value.Value -cnotmatch '^false\z') { $continueOnError = $true }
                continue
            }
            if ($at -cne 'services' -and $pair.Key -eq 'uses') { $calls.Add([pscustomobject]@{ Value = $pair.Value; Place = $at; Map = $here }) }
            $valuePlace = Get-SfWorkflowPlace -Place $at -Key $pair.Key
            if ($valuePlace -cne 'free') { $open.Push([pscustomobject]@{ Node = $pair.Value; Place = $valuePlace }) }
        }
    }
    # The list of open nodes gives the last one first: this gives the order of
    # the file again, so the first call is the first one that is read and named.
    $calls.Reverse()
    [pscustomobject]@{ ContinueOnError = $continueOnError; Calls = $calls.ToArray() }
}

function Get-SfWorkflowPlace {
    <#
        The place of the value of $Key in a mapping at $Place: job, step (the
        steps list, and each step), services (its keys are the ids), service
        (one service, or the container), runs (the runs of an action), other,
        or free (every name in it is the writer's own, and GitHub reads no
        step there).

        From GitHub's Workflow syntax page (read 2026-12-24, design section
        5). Every place that is not named here is other, and nothing in it is
        left out. The words are compared with -cmatch and \z: -ceq says that
        env with U+200B in it is env.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Place, [Parameter(Mandatory)][AllowEmptyString()][string]$Key)
    if ($Place -ceq 'services') { return 'service' }
    if ($Place -ceq 'job') {
        if ($Key -cmatch '^(env|with|secrets|outputs|strategy)\z') { return 'free' }
        if ($Key -cmatch '^steps\z') { return 'step' }
        if ($Key -cmatch '^services\z') { return 'services' }
        if ($Key -cmatch '^container\z') { return 'service' }
    }
    if ($Place -ceq 'step') {
        if ($Key -cmatch '^(env|with)\z') { return 'free' }
        if ($Key -cmatch '^parallel\z') { return 'step' }
    }
    if ($Place -ceq 'service' -and $Key -cmatch '^env\z') { return 'free' }
    # The runs of an action (the page Metadata syntax, the same source): the
    # env of a Docker action holds the writer's own names.
    if ($Place -ceq 'runs') {
        if ($Key -cmatch '^steps\z') { return 'step' }
        if ($Key -cmatch '^env\z') { return 'free' }
    }
    'other'
}

function Add-SfCiResultJob {
    <#
    .SYNOPSIS
        Adds the CI result job to one workflow text, after its last job.
    .DESCRIPTION
        The job needs every other job, runs with if: always(), and runs the
        script in Templates/bootstrap/ci-result-step.txt: the same script as
        the factory's own CI result job (a test holds the two to one text).
        Every line of the workflow stays as it was, and its line ending and
        indent are kept. The job id is ci-result, or factory-ci-result when
        ci-result is taken.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)]$Read)

    if (-not $Read.Readable) { throw "The workflow cannot be read: $($Read.Reason)." }
    $ids = @($Read.Jobs | ForEach-Object Id)
    $jobId = if ($ids -ccontains 'ci-result') { 'factory-ci-result' } else { 'ci-result' }
    $j = ' ' * $Read.JobIndent
    $u = ' ' * $Read.Unit
    $stepItem = $j + $u + $u
    $stepProp = $stepItem + '  '
    $scriptIndent = $stepProp + $u
    $script = (Get-SfBootstrapTemplateText -Name 'ci-result-step.txt').TrimEnd() -split "`r?`n"

    $block = @(
        "$j${jobId}:"
        "$j${u}name: CI result"
        "$j${u}needs: [$($ids -join ', ')]"
        "$j${u}if: `${{ always() }}"
        "$j${u}runs-on: ubuntu-latest"
        "$j${u}timeout-minutes: 5"
        "$j${u}steps:"
        "$stepItem# Every result except success fails: failure, cancelled, skipped,"
        "$stepItem# and no result at all. A job that did not run proved nothing."
        "$stepItem- name: Every job passed"
        "${stepProp}shell: pwsh"
        "${stepProp}env:"
        "$stepProp${u}SF_NEEDS: `${{ toJSON(needs) }}"
        "${stepProp}run: |"
    ) + @($script | ForEach-Object { if ($_) { "$scriptIndent$_" } else { '' } })

    $lines = $Read.Lines
    $before = if ($Read.InsertAt -gt 0) { @($lines[0..($Read.InsertAt - 1)]) } else { @() }
    $after = if ($Read.InsertAt -lt $lines.Count) { @($lines[$Read.InsertAt..($lines.Count - 1)]) } else { @() }
    $all = $before + $block + $after
    # A text that ended with a line break still ends with one.
    if ($after.Count -eq 0) { $all += '' }
    $all -join $Read.NewLine
}

function New-SfCiWorkflowText {
    <#
        The small CI workflow for a target that has no CI on pull requests:
        one job that checks the factory files are valid JSON, and the CI
        result job that needs it. The target's own tests go in as more jobs;
        Your actions says so.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$DefaultBranch)
    $branch = "'" + ($DefaultBranch -replace "'", "''") + "'"
    $checkout = Get-SfCheckoutPin
    $text = @(
        'name: CI'
        ''
        '# Made by the Software Factory bootstrap. Its last job is named exactly'
        '# "CI result" and passes only when every other job passed. Add the'
        "# repository's tests as more jobs; CI result must need each one."
        'on:'
        '  pull_request:'
        '  push:'
        "    branches: [$branch]"
        ''
        'permissions:'
        '  contents: read'
        ''
        'jobs:'
        '  factory-files:'
        '    name: Factory files'
        '    runs-on: ubuntu-latest'
        '    timeout-minutes: 5'
        '    steps:'
        "      - uses: $checkout"
        '      - name: The factory files are valid JSON'
        '        shell: pwsh'
        '        run: |'
        "          foreach (`$file in '.factory/settings.json', '.factory/work-types.json') {"
        '            Get-Content -Raw -LiteralPath $file | ConvertFrom-Json -ErrorAction Stop | Out-Null'
        '            Write-Host "$file is valid JSON."'
        '          }'
        ''
    ) -join "`n"
    Add-SfCiResultJob -Read (Read-SfWorkflowJobs -Text $text)
}

function Get-SfCheckoutPin {
    <#
        actions/checkout, pinned by its full commit SHA (AGENTS.md section 3).
        The same pin as the factory's own CI; a test holds the two together.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1'
}
