# The files of the repository that a CI workflow calls (SF-CI-CALLED-FILES-1;
# design section 5, Merging, The files that the CI workflow calls).
#
# A job of the CI workflow can call a reusable workflow, and a step can use an
# action. Its steps are then in another file, and a step there can have
# continue-on-error too. So the factory follows each such call, reads each file
# with the reader of the CI workflow (Read-SfWorkflowYaml), and gives the same
# answer for it.
#
# A builder's branch writes these files, so nothing here guesses. A call whose
# form is not on the list of ConvertFrom-SfUsesValue, a file that was not
# read, and a set of files past a limit are each a problem, and a problem is
# Not known: the guard refuses the merge (CLAUDE.md hard rule 13).
#
# No call leaves the process here. Get-SfCalledFileText names the reader of a
# file. The merge proof and the bootstrap read from GitHub, in
# Private/external/. The plan and the readiness check read what the bootstrap
# has. The forms here are those that the no-merge gate of the coordinator
# accepts (tests/unit/_NoMergeCallGate.ps1): no script block from a parameter.

function Get-SfCalledFileLimit {
    <#
        The limits of one walk, for all files that one CI workflow calls
        together. The coordinator holds its lock while it reads, and a
        builder's branch writes the files. Folders is for the actions: each
        folder on their paths, with the root. For each one the merge proof
        reads its git tree, and its .gitattributes file when it has one. So
        the most is 121 reads: 20 files, 1 commit, 50 folders and 50
        .gitattributes files. AttributeCharacters is for all .gitattributes
        files together. GitHub's own limits are 10 levels and 50
        workflows (design section 5, with the source).
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{ Files = 20; Levels = 10; Characters = 200000; Nodes = 100000; Seconds = 30; Folders = 50; AttributeCharacters = 50000 }
}

function ConvertFrom-SfUsesValue {
    <#
        What one key uses calls (one of Calls of Read-SfYamlStepFact), as Kind:
        - workflow: a reusable workflow of this repository; Path is its file;
        - action: an action of this repository with $/, which GitHub reads at
          the commit of the run; Path is its folder, and empty for the root;
        - dotAction: an action with ./. GitHub reads it from the checked-out
          files, which a step before it can change, and not from the commit;
        - outside: another repository, or a Docker image. The guard does not
          read it;
        - own: this repository by its name, so at a commit that nobody
          checked. The name with .git at its end counts too;
        - unclear: each other value. An expression, a block text, a .. and a
          path with another character than letters, digits, . _ and - are here.
        An alias and an escape are read as the text that YAML gives.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Call, [Parameter(Mandatory)][string]$Repository)
    $answer = { param($kind, $calledPath = $null) [pscustomobject]@{ Kind = $kind; Path = $calledPath } }
    $node = Resolve-SfYamlAlias $Call.Value
    if ($null -eq $node -or $node.Kind -cne 'scalar' -or $node.Style -cnotin 'plain', 'quoted') { return (& $answer 'unclear') }
    $text = $node.Text
    if ($text -cmatch '\$\{\{') { return (& $answer 'unclear') }
    if ($text -cmatch '^docker://[!-~]+\z') { return (& $answer 'outside') }

    # The name of an owner has no dot, so ./x@v1 and $/x@v1 are never here.
    if ($text -cmatch '^(?<repo>[A-Za-z0-9][A-Za-z0-9_-]*/(?!\.{1,2}[/@])[A-Za-z0-9._-]+)(?:/[^@]*)?@[^@]+\z') {
        $named = $Matches['repo'].ToLowerInvariant() -creplace '(?:\.git)+\z', ''
        if (Test-SfSameText $named $Repository.ToLowerInvariant()) { return (& $answer 'own') }
        return (& $answer 'outside')
    }

    if ($text.Length -gt 200 -or $text -cnotmatch '^(?<from>[.$])/(?<path>[A-Za-z0-9._/-]*)\z') { return (& $answer 'unclear') }
    $dot = $Matches['from'] -ceq '.'
    $path = $Matches['path']
    if ($Call.Place -ceq 'job') {
        if ($path -cnotmatch '^\.github/workflows/[A-Za-z0-9._-]+\.ya?ml\z') { return (& $answer 'unclear') }
        return (& $answer 'workflow' $path)
    }
    # A uses at a place that is no job and no step, for example under a merge
    # key: what GitHub makes of it is not known.
    if ($Call.Place -cne 'step') { return (& $answer 'unclear') }
    $path = $path -creplace '(?<=.)/\z', ''
    # No empty part, no . and no .., and no part that ends with a dot: Windows
    # drops that dot.
    if ($path.Length) { foreach ($part in $path.Split('/')) { if (-not $part.Length -or $part.EndsWith('.')) { return (& $answer 'unclear') } } }
    if ($dot) { return (& $answer 'dotAction') }
    & $answer 'action' $path
}

function Get-SfCalledFileFact {
    <#
        What one called file says about its steps, in the shape of
        Get-SfWorkflowStepFact. A workflow has one part for each job. An
        action has one part for each step of its runs, with the number of the
        step from 1, and one part with no number for the rest of runs. An
        action that is a program (runs with main or image) has no step.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('workflow', 'action')][string]$Kind,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)]$Budget
    )
    if ($Kind -ceq 'workflow') { return (Get-SfWorkflowStepFact -Tree (Read-SfWorkflowText -Text $Text).Tree -Budget $Budget) }
    $notKnown = { param($why) [pscustomobject]@{ Known = $false; Reason = $why; Parts = @() } }
    $tooLarge = Get-SfWorkflowSizeProblem -Text $Text -Lines ([string[]](Split-SfWorkflowLine $Text).Lines)
    if ($tooLarge) { return (& $notKnown $tooLarge) }
    $yaml = Read-SfWorkflowYaml -Text $Text
    if (-not $yaml.Readable) { return (& $notKnown $yaml.Reason) }
    # -eq: a second spelling of the key counts, so it hides nothing.
    $found = @($yaml.Root.Pairs | Where-Object { $_.Key -eq 'runs' })
    $runs = if ($found.Count -eq 1) { Resolve-SfYamlAlias $found[0].Value } else { $null }
    if ($null -eq $runs -or $runs.Kind -cne 'map' -or (Test-SfYamlKeyTwice $runs)) { return (& $notKnown 'it does not have its runs in one block') }

    $parts = [System.Collections.Generic.List[object]]::new()
    $rest = [System.Collections.Generic.List[object]]::new()
    foreach ($pair in $runs.Pairs) {
        $steps = if ($pair.Key -cmatch '^steps\z') { Resolve-SfYamlAlias $pair.Value } else { $null }
        if ($null -eq $steps -or $steps.Kind -cne 'list') { $rest.Add($pair); continue }
        for ($i = 0; $i -lt $steps.Items.Count; $i++) { $parts.Add([pscustomobject]@{ Job = $null; Step = $i + 1; Node = $steps.Items[$i]; Place = 'step' }) }
    }
    $parts.Add([pscustomobject]@{ Job = $null; Step = $null; Node = [pscustomobject]@{ Kind = 'map'; Pairs = $rest.ToArray() }; Place = 'runs' })
    Read-SfYamlPartFact -Budget $Budget -Part $parts.ToArray()
}

function Find-SfCalledFileEntry {
    <# The entry of $Files with exactly this key, or $null. A list, because a hashtable does not see the case of a path. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Files, [Parameter(Mandatory)][string]$Key)
    foreach ($entry in $Files) { if (Test-SfSameText $entry.Key $Key) { return $entry } }
    $null
}

function Get-SfCalledFileReach {
    <# The entry of every file that the keys in $From name, and that those files call, directly or through others. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][string[]]$From, [Parameter(Mandatory)][object[]]$Files)
    $reached = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $open = [System.Collections.Generic.Stack[object]]::new()
    foreach ($key in $From) { $open.Push($key) }
    while ($open.Count) {
        $key = $open.Pop()
        if (-not $reached.Add($key)) { continue }
        $entry = Find-SfCalledFileEntry -Files $Files -Key $key
        if ($null -eq $entry) { continue }
        $entry
        foreach ($next in $entry.Calls) { $open.Push($next) }
    }
}

function Get-SfCalledFileText {
    <#
        One called file, for Read-SfCalledFile: State and, for read, File (the
        path of the file), Text and, for an action, Attributes: each
        .gitattributes file on its path, as Folder, File and Text. Every other
        State is a code of Get-SfCalledFileProblemText: notThere, twoFiles,
        notRead, link, attributesNotRead or tooSlow. For link and
        attributesNotRead, Called is the path of the link or of the
        .gitattributes file.
        $Source says who reads it, as From, and Until (Read-SfCalledFile):
        - head: the merge proof, at the head commit;
        - bootstrap: the bootstrap, at the commit that it reads;
        - target: nobody. It takes what the bootstrap has (Paths, Links and Files).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Source, [Parameter(Mandatory)][ValidateSet('workflow', 'action')][string]$Kind, [Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    if ($Source.From -ceq 'head') { return (Read-SfMergeProofCalledText -Source $Source -Kind $Kind -Path $Path) }
    if ($Source.From -ceq 'bootstrap') { return (Read-SfBootstrapCalledText -Source $Source -Kind $Kind -Path $Path) }
    Get-SfTargetCalledText -Source $Source -Kind $Kind -Path $Path
}

function Read-SfCalledFile {
    <#
    .SYNOPSIS
        Follows each call of a CI workflow to a file of its own repository.
    .DESCRIPTION
        -Path and -Tree: the CI workflow (Read-SfWorkflowTree).
        -Source: where the files come from (Get-SfCalledFileText), and
        Until: the time after which it follows no more calls, or $null. The
        time is asked before each call, also one that takes no read: a file
        can hold thousands of calls. The work on one file is not cut. The
        limits of characters and nodes hold that.

        Gives path (the CI workflow), continueOnError (each place in a called
        file that has it: file, job, step) and notKnown (each thing that the
        factory could not follow: why, file, job, step, called). The places
        in the CI workflow itself with continue-on-error are not here:
        Get-SfWorkflowContinueOnError gives them.

        A workflow with no such call reads no file. A file that is called two
        times is read one time. After a read that failed, and after a limit,
        it reads no more: the answer is Not known already.

        The text of an action counts as read only when no .gitattributes file
        on its path can change it (Get-SfActionAttributeProblem).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)]$Tree,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)]$Source
    )
    $limits = Get-SfCalledFileLimit
    $soft = [System.Collections.Generic.List[object]]::new()
    $problems = [System.Collections.Generic.List[object]]::new()
    $said = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $problem = {
        param($why, $file, $part, $called)
        $job = if ($null -ne $part) { $part.Job } else { $null }
        $step = if ($null -ne $part) { $part.Step } else { $null }
        if ($said.Add("$why|$file|$job|$step|$called")) { $problems.Add([ordered]@{ why = $why; file = $file; job = $job; step = $step; called = $called }) }
    }
    $done = { [ordered]@{ path = $Path; continueOnError = $soft.ToArray(); notKnown = $problems.ToArray() } }

    $facts = Get-SfWorkflowStepFact -Tree $Tree
    if (-not $facts.Known) { & $problem 'notClear' $Path $null $null; return (& $done) }

    # Each file one time, in the order of the reads: Key, File, Level, Parts
    # and Calls (each key one time). The first one is the CI workflow.
    $files = [System.Collections.Generic.List[object]]::new()
    $newFile = { param($key, $file, $level, $fileParts) [pscustomobject]@{ Key = $key; File = $file; Level = $level; Parts = $fileParts; Calls = [System.Collections.Generic.List[string]]::new() } }
    $files.Add((& $newFile "workflow $Path" $Path 0 $facts.Parts))
    $budget = [pscustomobject]@{ Left = $limits.Nodes }
    $characters = 0
    # The folders on the paths of the actions, and each .gitattributes file
    # there one time: Key (its path) and Risk.
    $folders = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $attributes = [System.Collections.Generic.List[object]]::new()
    $attributeCharacters = 0

    # The list grows while it is read: a file that is called goes at its end.
    for ($at = 0; $at -lt $files.Count; $at++) {
        $here = $files[$at]
        foreach ($part in $here.Parts) {
            if ($part.ContinueOnError -and $at -gt 0) { $soft.Add([ordered]@{ file = $here.File; job = $part.Job; step = $part.Step }) }
            foreach ($call in $part.Calls) {
                if ($null -ne $Source.Until -and (Get-SfGitHubClock) -ge $Source.Until) { & $problem 'tooSlow' $here.File $part $null; return (& $done) }
                $to = ConvertFrom-SfUsesValue -Call $call -Repository $Repository
                if ($to.Kind -ceq 'outside') { continue }
                if ($to.Kind -ceq 'unclear') { & $problem 'usesNotClear' $here.File $part $null; continue }
                if ($to.Kind -ceq 'dotAction') { & $problem 'dotAction' $here.File $part $null; continue }
                if ($to.Kind -ceq 'own') { & $problem 'thisRepository' $here.File $part $null; continue }
                $calledKey = "$($to.Kind) $($to.Path)"
                $called = if ($to.Path) { $to.Path } else { '.' }
                if (-not $here.Calls.Contains($calledKey)) { $here.Calls.Add($calledKey) }
                if ($null -ne (Find-SfCalledFileEntry -Files $files.ToArray() -Key $calledKey)) { continue }

                # The CI workflow is one of $files, and it is not a called one.
                if ($files.Count -gt $limits.Files -or $here.Level -ge $limits.Levels) { & $problem 'limit' $here.File $part $called; return (& $done) }
                if ($to.Kind -ceq 'action') {
                    foreach ($folder in @(Get-SfPathFolder $to.Path)) { $null = $folders.Add($folder) }
                    if ($folders.Count -gt $limits.Folders) { & $problem 'limit' $here.File $part $called; return (& $done) }
                }
                $answer = Get-SfCalledFileText -Source $Source -Kind $to.Kind -Path $to.Path
                if ($answer.State -ceq 'read' -and $to.Kind -ceq 'action') {
                    $onPath = @(foreach ($one in $answer.Attributes) {
                            $known = Find-SfCalledFileEntry -Files $attributes.ToArray() -Key $one.File
                            if ($null -eq $known) {
                                $attributeCharacters += $one.Text.Length
                                # Past the limit nobody reads the text.
                                $risk = if ($attributeCharacters -gt $limits.AttributeCharacters) { [pscustomobject]@{ Known = $false; Patterns = @() } } else { Get-SfAttributeRisk -Text $one.Text }
                                $known = [pscustomobject]@{ Key = $one.File; Risk = $risk }
                                $attributes.Add($known)
                            }
                            [pscustomobject]@{ Folder = $one.Folder; File = $one.File; Risk = $known.Risk }
                        })
                    $bad = Get-SfActionAttributeProblem -Folder $to.Path -Attributes $onPath
                    if ($null -ne $bad) { $answer = $bad }
                }
                if ($answer.State -cne 'read') {
                    & $problem $answer.State $here.File $part $(if ($answer.State -ceq 'tooSlow') { $null } elseif ($answer.Called) { $answer.Called } else { $called })
                    if ($answer.State -cin 'notRead', 'attributesNotRead', 'tooSlow') { return (& $done) }
                    $files.Add((& $newFile $calledKey $called ($here.Level + 1) @()))
                    continue
                }
                $characters += $answer.Text.Length
                if ($characters -gt $limits.Characters) { & $problem 'limit' $here.File $part $called; return (& $done) }
                $calledFacts = Get-SfCalledFileFact -Kind $to.Kind -Text $answer.Text -Budget $budget
                if (-not $calledFacts.Known) { & $problem 'notClear' $answer.File $null $null }
                $files.Add((& $newFile $calledKey $answer.File ($here.Level + 1) $calledFacts.Parts))
            }
        }
    }

    $all = $files.ToArray()
    foreach ($one in $all) {
        $reach = @(Get-SfCalledFileReach -From $one.Calls.ToArray() -Files $all)
        if ($null -ne (Find-SfCalledFileEntry -Files $reach -Key $one.Key)) { & $problem 'cycle' $one.File $null $null; break }
    }
    & $done
}

function Get-SfShortName {
    <# The name when it has -Length characters or less. Otherwise its start, ... and its end, together -Length characters: a path says the most at its two ends. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][int]$Length)
    if ($Name.Length -le $Length) { return $Name }
    $end = ($Length - 3 - ($Length - 3) % 2) / 2
    $Name.Substring(0, $Length - 3 - $end) + '...' + $Name.Substring($Name.Length - $end)
}

function Get-SfCalledFilePlace {
    <#
        The place that an entry of Read-SfCalledFile names, for a sentence, or
        $null when the entry is not in the form that this version writes. A
        branch chose the names in it, so only plain ones go into a sentence.
        -Short cuts a job to 40 characters and a file to 60, for a reason of
        the guard: the status comment holds 1000 characters.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Entry, [switch]$Short)
    if ($Entry -isnot [System.Collections.IDictionary]) { return $null }
    $file = $Entry['file']; $job = $Entry['job']; $step = $Entry['step']
    if (-not (Test-SfCalledFileName $file)) { return $null }
    if ($null -ne $job -and ($job -isnot [string] -or $job.Length -gt 100 -or $job -cnotmatch '^[A-Za-z_][A-Za-z0-9_-]*\z')) { return $null }
    if ($null -ne $step -and (($step -isnot [int] -and $step -isnot [long]) -or $step -lt 1)) { return $null }
    if ($Short) { $file = Get-SfShortName -Name $file -Length 60; if ($null -ne $job) { $job = Get-SfShortName -Name $job -Length 40 } }
    if ($null -ne $job) { return "the job $job of $file" }
    if ($null -ne $step) { return "step $step of $file" }
    "the file $file"
}

function Test-SfCalledFileName {
    <# True for a path that can go into a sentence: letters, digits, spaces and . _ - / only, and not too long. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Name)
    $Name -is [string] -and $Name.Length -le 220 -and $Name -cmatch '^[A-Za-z0-9._-][A-Za-z0-9._ /-]*\z'
}

function Get-SfCalledFileProblemText {
    <#
        What one entry of notKnown is and what the owner does, for the guard's
        reason, Your actions and the readiness check. $null for an entry that
        this version does not write: the guard then says only Not known.
        -Short cuts long names, as in Get-SfCalledFilePlace.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Entry, [switch]$Short)
    $place = Get-SfCalledFilePlace -Entry $Entry -Short:$Short
    if ($null -eq $place -or $Entry['why'] -isnot [string]) { return $null }
    $why = $Entry['why']; $called = $Entry['called']
    $place = $place.Substring(0, 1).ToUpperInvariant() + $place.Substring(1)
    if ($why -cmatch '^usesNotClear\z') { return "$place has a uses that the factory cannot follow. Write it in one of the forms of the section The files that the CI calls." }
    if ($why -cmatch '^thisRepository\z') { return "$place names this repository in its uses. Write `$/ and the path in the repository, with no @." }
    if ($why -cmatch '^dotAction\z') { return "$place uses an action with ./, which GitHub reads from files that a step before it can change. Write `$/ in place of ./ before the path of the action." }
    if ($why -cmatch '^notClear\z') { return "$place is not in the forms that the factory reads. Correct that file." }
    if ($why -cmatch '^cycle\z') { return "$place calls itself, directly or through another file. Remove that call." }
    if ($why -cmatch '^tooSlow\z') { return "The factory stopped at $(Get-SfCalledFilePlace -Entry $Entry -Short:$Short), because the work on the called files took more than $((Get-SfCalledFileLimit).Seconds) seconds. Call fewer files, and then try again." }
    if (-not (Test-SfCalledFileName $called)) { return $null }
    if ($Short) { $called = Get-SfShortName -Name $called -Length 60 }
    if ($why -cmatch '^attributes\z') { return "$place uses an action, and the factory cannot prove that a line of $called does not change it. Remove that line, or use a pattern like *.png or /docs with no match in the action's path." }
    if ($why -cmatch '^attributesNotRead\z') { return "$place uses an action, and the factory could not read $called. Make sure that it is UTF-8 text with no control character, and $((Get-SfCalledFileLimit).AttributeCharacters) characters or less, and then try again." }
    if ($why -cmatch '^link\z') { return "$place uses an action, and $called is a symbolic link or a submodule. Keep the file or the folder itself at that path." }
    if ($why -cmatch '^notThere\z') { return "$place uses $called, and the repository does not have it: no such workflow file, or no action.yml in that folder. Add the file, or correct the path." }
    if ($why -cmatch '^twoFiles\z') { return "$place uses $called, and that folder has more than one action file. Keep one, with the name action.yml." }
    if ($why -cmatch '^notRead\z') { return "$place uses $called, and GitHub did not give that file. Make sure that it is a text file, and then try again." }
    if ($why -cmatch '^limit\z') {
        $limits = Get-SfCalledFileLimit
        return "$place uses $called, and the factory stopped there. It follows at most $($limits.Files) files, $($limits.Levels) levels and $($limits.Characters) characters, with actions in $($limits.Folders) folders. Call fewer or smaller files."
    }
    $null
}

function Get-SfCalledFileSentence {
    <# What Read-SfCalledFile found, for Your actions and the readiness check: each place, or $null when nothing is wrong. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)]$Called)
    $sentences = [System.Collections.Generic.List[string]]::new()
    if ($Called.continueOnError.Count) {
        $places = @(foreach ($entry in $Called.continueOnError) { $place = Get-SfCalledFilePlace -Entry $entry; if ($place) { $place } else { 'a file whose name the factory does not write' } })
        $sentences.Add("These places in files that $($Called.path) calls have continue-on-error: $($places -join ', '). CI result can then pass when a test fails, and the guard refuses each merge. Remove continue-on-error, or set it to false.")
    }
    if ($Called.notKnown.Count) {
        $sentences.Add("Not known: the factory cannot follow each file that $($Called.path) calls, and the guard then refuses each merge. The forms are in the section The files that the CI calls of the factory's docs/agent-guide.md.")
        foreach ($entry in $Called.notKnown) { $text = Get-SfCalledFileProblemText -Entry $entry; $sentences.Add($(if ($text) { $text } else { "One place in $($Called.path) or in a file that it calls has a name that the factory does not write. Use only letters, digits, ., _, - and / in the names of the called files and their jobs." })) }
    }
    if ($sentences.Count) { $sentences -join ' ' } else { $null }
}

function Get-SfCalledFileName {
    <# The paths that a call can mean: the workflow file, or action.yml and action.yaml in the folder. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateSet('workflow', 'action')][string]$Kind, [Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    if ($Kind -ceq 'workflow') { return $Path }
    $folder = if ($Path) { "$Path/" } else { '' }
    "${folder}action.yml"; "${folder}action.yaml"
}

function Find-SfCalledFilePath {
    <#
        The file of one call, from a list of every path of the repository:
        State (found, notThere or twoFiles) and File. An action has action.yml
        or action.yaml. With both, which one GitHub takes is not known. A name
        that differs only in case counts as a second one, because a folder on
        the runner can hold only one of them; alone, it is not there.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('workflow', 'action')][string]$Kind, [Parameter(Mandatory)][AllowEmptyString()][string]$Path, [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Paths)
    $names = @(Get-SfCalledFileName -Kind $Kind -Path $Path)
    $found = @($Paths | Where-Object { $_ -in $names })
    if ($found.Count -gt 1) { return [pscustomobject]@{ State = 'twoFiles'; File = $null } }
    # -cnotin does not see some characters, so the one name is compared exactly.
    if ($found.Count -eq 0 -or -not @($names | Where-Object { Test-SfSameText $found[0] $_ }).Count) { return [pscustomobject]@{ State = 'notThere'; File = $null } }
    [pscustomobject]@{ State = 'found'; File = $found[0] }
}

function Get-SfTargetPathIndex {
    <#
        The Paths and the Links of a source, for Get-SfTargetCalledText. They
        are read one time for a source, and kept in it: a target can have
        many thousand paths, and each action asks for each folder on its path.
        Paths and Links: every path, exact. Below: every folder that has a
        path or a link in it, exact. Alike and Twice: the names that one path
        or more, and two paths or more, have when case is ignored as -in does,
        for Find-SfCalledFilePath. All is the list itself.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Source)
    if ($null -ne $Source.Index) { return $Source.Index }
    $index = [pscustomobject]@{
        Paths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        Links = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        Below = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        Alike = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::InvariantCultureIgnoreCase)
        Twice = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::InvariantCultureIgnoreCase)
        All   = $Source.Paths
    }
    foreach ($one in $Source.Links) { $null = $index.Links.Add([string]$one) }
    foreach ($one in $Source.Paths) {
        $path = [string]$one
        $null = $index.Paths.Add($path)
        if (-not $index.Alike.Add($path)) { $null = $index.Twice.Add($path) }
    }
    foreach ($set in $index.Paths, $index.Links) {
        foreach ($path in $set) {
            $at = $path.IndexOf('/')
            while ($at -gt 0) {
                $null = $index.Below.Add($path.Substring(0, $at))
                $at = $path.IndexOf('/', $at + 1)
            }
        }
    }
    $Source.Index = $index
    $index
}

function Get-SfTargetCalledText {
    <#
        One called file (Get-SfCalledFileText) from what the bootstrap read of
        a target: its Paths, its Links (each symbolic link and each submodule)
        and the texts of its Files. A file that is there with no text was not
        read, and File names it. A folder with the name .gitattributes gives
        attributesNotRead, as in the merge proof, and no File: it has no text.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Source, [Parameter(Mandatory)][ValidateSet('workflow', 'action')][string]$Kind, [Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    $action = $Kind -ceq 'action'
    $folders = @(if ($action) { Get-SfPathFolder $Path })
    $link = {
        param([string[]]$of)
        foreach ($one in $of) { if ($index.Links.Contains($one)) { [pscustomobject]@{ State = 'link'; File = $null; Called = $one }; break } }
    }
    if ($action) {
        # No list of the links is no answer about them.
        if ($Source.Links -isnot [System.Collections.IList]) { return [pscustomobject]@{ State = 'notRead'; File = $null } }
        $index = Get-SfTargetPathIndex $Source
        $linked = & $link @($folders | Where-Object { $_ })
        if ($null -ne $linked) { return $linked }
    }
    $index = Get-SfTargetPathIndex $Source
    # A name that one path has, and exactly so, needs no look at the list.
    $alike = @(foreach ($name in @(Get-SfCalledFileName -Kind $Kind -Path $Path)) {
            if (-not $index.Alike.Contains($name)) { continue }
            if ($index.Paths.Contains($name) -and -not $index.Twice.Contains($name)) { $name } else { $index.All | Where-Object { $_ -in $name } }
        })
    $where = Find-SfCalledFilePath -Kind $Kind -Path $Path -Paths ([string[]]$alike)
    if ($where.State -cne 'found') { return $where }
    $attributes = @(foreach ($folder in $folders) { [pscustomobject]@{ Folder = $folder; File = $(if ($folder) { "$folder/.gitattributes" } else { '.gitattributes' }); Text = $null } })
    if ($action) {
        $linked = & $link (@($where.File) + @($attributes | ForEach-Object File))
        if ($null -ne $linked) { return $linked }
    }
    foreach ($one in $attributes) {
        if ($index.Below.Contains($one.File)) { return [pscustomobject]@{ State = 'attributesNotRead'; File = $null; Called = $one.File } }
    }
    $attributes = @($attributes | Where-Object { $index.Paths.Contains($_.File) })
    # A name in another case is another file, and a hashtable does not see that.
    foreach ($one in $attributes) {
        $one.Text = if (Test-SfSameKey -Table $Source.Files -Key $one.File) { $Source.Files[$one.File] } else { $null }
        if ($one.Text -isnot [string]) { return [pscustomobject]@{ State = 'attributesNotRead'; File = $one.File; Called = $one.File } }
    }
    $text = if (Test-SfSameKey -Table $Source.Files -Key $where.File) { $Source.Files[$where.File] } else { $null }
    if ($text -isnot [string]) { return [pscustomobject]@{ State = 'notRead'; File = $where.File } }
    [pscustomobject]@{ State = 'read'; File = $where.File; Text = $text; Attributes = $attributes }
}

function Test-SfSameKey {
    <# True when the table has exactly this key: a hashtable does not see its case. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.IDictionary]$Table, [Parameter(Mandatory)][string]$Key)
    foreach ($name in @($Table.Keys)) { if (Test-SfSameText $name $Key) { return $true } }
    $false
}

function Read-SfTargetCalledFile {
    <# Read-SfCalledFile for one workflow of a target that the bootstrap read. It makes no read. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Target, [Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)]$Tree)
    Read-SfCalledFile -Path $Path -Tree $Tree -Repository ([string]$Target['repository']) -Source ([pscustomobject]@{ From = 'target'; Until = $null; Paths = @($Target['paths']); Links = $Target['links']; Files = $Target['files']; Index = $null })
}
