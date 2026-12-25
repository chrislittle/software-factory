# The CI result job of a workflow, compared with the factory's own
# (SF-CI-RESULT-STEP-1, SF-CI-RESULT-READ-TREE-1; design section 5, Merging).
#
# A builder's branch writes the workflow, so the writer of the text can be an
# attacker: he wants CI result to pass when a job it needs fails. So nothing
# here says what is wrong with a job. It says what the factory's job has, and
# every other key, value or shape is a difference. All of it is read from the
# tree (Read-SfWorkflowYaml), never from the lines.
#
# The merge proof and the bootstrap read through Get-SfCiResultJobState: one
# rule for the guard, the install and the readiness check.
#
# Text is compared with Test-SfSameText or -cmatch and \z. -ceq does not see
# some characters: it says that pwsh with U+200B in it is pwsh. Pure, but for
# the script template that it reads from the factory's own files.

function Test-SfSameText {
    <# True when the value is this text, character by character (ordinal). #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Value, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    ($Value -is [string]) -and $Value.Length -eq $Text.Length -and $Value.IndexOf($Text, [System.StringComparison]::Ordinal) -eq 0
}

function Get-SfYamlPlainText {
    <#
        The text of a plain or quoted value on which every YAML reader
        agrees, or $null for each other node: a list, a mapping, an alias, an
        empty value, a block text, and a quoted text with a backslash (the
        tree keeps the backslash, and GitHub reads what it stands for).
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Node)
    if ($null -eq $Node -or $Node.Kind -cne 'scalar' -or $Node.Style -cnotin 'plain', 'quoted') { return $null }
    if ($Node.Style -ceq 'quoted' -and $Node.Value.Contains('\')) { return $null }
    $Node.Value
}

function Get-SfYamlKeyValue {
    <# The value node of the key $Key of a mapping, or $null when it has no such key. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Map, [Parameter(Mandatory)][string]$Key)
    foreach ($pair in $Map.Pairs) { if (Test-SfSameText $pair.Key $Key) { return $pair.Value } }
    $null
}

function Test-SfYamlKeyTwice {
    <#
        True when a mapping has one key two times. Two keys that differ only
        in case are one key here: whether GitHub sees the case is not verified.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Map)
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pair in $Map.Pairs) { if (-not $seen.Add($pair.Key)) { return $true } }
    $false
}

function Resolve-SfYamlAlias {
    <# The node that an alias stands for, or $null after 20 aliases of aliases. #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][object]$Node)
    for ($i = 0; $i -lt 20; $i++) {
        if ($null -eq $Node -or $Node.Kind -cne 'alias') { return $Node }
        $Node = $Node.Target
    }
    $null
}

function Read-SfWorkflowTree {
    <#
        One workflow text as a tree with its jobs: Known, Reason (one phrase,
        or $null), Root (the top mapping), Jobs (each a Key and a Value
        node) and Facts (a place for Get-SfWorkflowStepFact). $Read is the answer of Read-SfWorkflowJobs, which holds the
        limits on the size of a text. The two readers must agree on the ids
        of the jobs: if they do not, one of them was fooled.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Read)
    $answer = { param($why, $root, $jobs) [pscustomobject]@{ Known = ($null -eq $why); Reason = $why; Root = $root; Jobs = @($jobs); Facts = $null } }
    if (-not $Read.Readable) { return (& $answer $Read.Reason $null @()) }
    $yaml = Read-SfWorkflowYaml -Text ($Read.Lines -join "`n")
    if (-not $yaml.Readable) { return (& $answer $yaml.Reason $null @()) }
    # One id for two jobs hides one of them, and GitHub's choice is not known.
    # The same key two times throws in the reader, in every mapping; here a
    # second spelling in another case counts too.
    # The case of a key is ignored here on purpose: whether GitHub reads
    # "Jobs" as "jobs" is not verified, so a second spelling is not known.
    $jobsPairs = @($yaml.Root.Pairs | Where-Object { $_.Key -eq 'jobs' })
    if ($jobsPairs.Count -ne 1 -or $jobsPairs[0].Value.Kind -cne 'map') { return (& $answer 'it does not have its jobs in one block' $null @()) }
    if (Test-SfYamlKeyTwice $jobsPairs[0].Value) { return (& $answer 'two of its jobs have one id' $null @()) }
    $jobPairs = @($jobsPairs[0].Value.Pairs)
    if (-not (Test-SfSameText ($jobPairs.Key -join ',') (@($Read.Jobs | ForEach-Object Id) -join ','))) { return (& $answer 'its list of jobs is not clear' $null @()) }
    & $answer $null $yaml.Root $jobPairs
}

function Read-SfWorkflowText {
    <#
        One workflow text as Read (Read-SfWorkflowJobs) and Tree
        (Read-SfWorkflowTree). $Known, a dictionary that compares its keys
        character by character, keeps each answer by its text: the merge proof
        asks for one text more than one time, and one read of a large text
        takes seconds (SF-CI-READ-TIME-1).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter()][AllowNull()][System.Collections.Generic.Dictionary[string, object]]$Known)
    if ($null -ne $Known -and $Known.ContainsKey($Text)) { return $Known[$Text] }
    $read = Read-SfWorkflowJobs -Text $Text
    $both = [pscustomobject]@{ Read = $read; Tree = (Read-SfWorkflowTree -Read $read) }
    if ($null -ne $Known) { $Known[$Text] = $both }
    $both
}

function Find-SfCiResultJob {
    <#
        The jobs of a tree whose name is CI result: Known, Reason and Jobs
        (their pairs). Not known when the name of a job has a form that could
        hide that name. A name on more than one line, in a block text or with
        an escape is another name when its text differs in more than its
        spaces and line breaks. When it does not, the job is not in the
        factory's own form, and what GitHub makes of the spaces is not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Tree)
    $answer = { param($why, $jobs) [pscustomobject]@{ Known = ($null -eq $why); Reason = $why; Jobs = @($jobs) } }
    if (-not $Tree.Known) { return (& $answer $Tree.Reason @()) }
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($pair in $Tree.Jobs) {
        $job = Resolve-SfYamlAlias $pair.Value
        if ($null -eq $job -or $job.Kind -cne 'map') { return (& $answer "its job $($pair.Key) is not a block of keys" @()) }
        # -eq: a second spelling of the key counts here, so it hides nothing.
        $names = @($job.Pairs | Where-Object { $_.Key -eq 'name' })
        if ($names.Count -eq 0) { continue }
        $name = Resolve-SfYamlAlias $names[0].Value
        $text = if ($null -ne $name -and $name.Kind -ceq 'scalar' -and $name.Style -cne 'empty') { $name.Text } else { $null }
        if ($names.Count -gt 1 -or $null -eq $text) { return (& $answer "the name of its job $($pair.Key) is not one plain text" @()) }
        if (-not (Test-SfSameText ($text -creplace '\s+', ' ').Trim() 'CI result')) { continue }
        if ($name.Style -cnotin 'plain', 'quoted' -or -not (Test-SfSameText $name.Value 'CI result')) { return (& $answer "the name of its job $($pair.Key) is CI result with an escape, or with other spaces or line breaks" @()) }
        $found.Add($pair)
    }
    & $answer $null $found.ToArray()
}

function Get-SfCiResultJobNeed {
    <# The ids in the needs of a job: one id, or a list of ids. Known is false for each other form. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Job)
    $node = Get-SfYamlKeyValue -Map $Job -Key 'needs'
    $known = $true
    $ids = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $node -and -not ($node.Kind -ceq 'scalar' -and $node.Style -ceq 'empty')) {
        foreach ($item in $(if ($node.Kind -ceq 'list') { $node.Items } else { $node })) {
            $id = Get-SfYamlPlainText $item
            if ($null -eq $id) { $known = $false } else { $ids.Add($id) }
        }
    }
    [pscustomobject]@{ Known = $known; Ids = $ids.ToArray() }
}

function Test-SfCiResultStep {
    <#
        True when a step is the factory's check, and nothing more: shell
        pwsh, one variable that holds the results of the needed jobs, and the
        script of Templates/bootstrap/ci-result-step.txt as a block text with
        |. The step can have any name. The variable can be SF_NEEDS or
        another <word>_NEEDS, the same in env and in the script: the workflow
        recorded from the sandbox has SB_NEEDS.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Step)
    if ($Step.Kind -cne 'map') { return $false }
    foreach ($pair in $Step.Pairs) { if ($pair.Key -cnotmatch '^(name|shell|env|run)\z') { return $false } }
    $name = Get-SfYamlKeyValue -Map $Step -Key 'name'
    if ($null -ne $name -and $name.Kind -cne 'scalar') { return $false }
    if (-not (Test-SfSameText (Get-SfYamlPlainText (Get-SfYamlKeyValue -Map $Step -Key 'shell')) 'pwsh')) { return $false }
    $env1 = Get-SfYamlKeyValue -Map $Step -Key 'env'
    if ($null -eq $env1 -or $env1.Kind -cne 'map' -or $env1.Pairs.Count -ne 1) { return $false }
    $variable = $env1.Pairs[0]
    if ($variable.Key -cnotmatch '^[A-Z][A-Z0-9]*_NEEDS\z') { return $false }
    if (-not (Test-SfSameText (Get-SfYamlPlainText $variable.Value) '${{ toJSON(needs) }}')) { return $false }
    $run = Get-SfYamlKeyValue -Map $Step -Key 'run'
    if ($null -eq $run -or $run.Kind -cne 'scalar' -or $run.Style -cne 'block') { return $false }
    $script = ((Get-SfBootstrapTemplateText -Name 'ci-result-step.txt') -replace "`r`n", "`n").TrimEnd("`n") -creplace '\bSF_NEEDS\b', "$($variable.Key)"
    Test-SfSameText $run.Value $script
}

function Test-SfCiResultLaterStep {
    <#
        True when a step after the check cannot hide its failure: a run step
        with only name, run, shell and env. With no if: GitHub does not run
        it after a failure, so it can only add one (design section 5, with
        the source). An action can have a part that runs before the check, so
        uses is not here.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Step)
    if ($Step.Kind -cne 'map') { return $false }
    foreach ($pair in $Step.Pairs) { if ($pair.Key -cnotmatch '^(name|run|shell|env)\z') { return $false } }
    $null -ne (Get-SfYamlKeyValue -Map $Step -Key 'run')
}

function Get-SfCiResultDifference {
    <#
        What differs between the CI result job (its mapping, $Job) with the
        workflow around it ($Tree), and the factory's own: a list of the
        codes of Get-SfCiResultDifferenceText, empty when nothing does.
        needs and if are not here: the proof has a field for each.
        $null when a mapping has a key two times.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Tree, [Parameter(Mandatory)]$Job)
    if ((Test-SfYamlKeyTwice $Tree.Root) -or (Test-SfYamlKeyTwice $Job)) { return $null }
    $codes = [System.Collections.Generic.List[string]]::new()

    # ---- the workflow around the job ----
    foreach ($pair in $Tree.Root.Pairs) {
        if ($pair.Key -cmatch '^(name|run-name|on|permissions|concurrency|cache-mode|jobs)\z') { continue }
        if ($pair.Key -cmatch '^env\z') { $codes.Add('workflowEnv'); continue }
        if ($pair.Key -cnotmatch '^defaults\z') { $codes.Add('workflowKey'); continue }
        # Only run, with only shell: the check step names its own shell.
        $inner = $pair.Value
        $ok = $inner.Kind -ceq 'map' -and $inner.Pairs.Count -eq 1 -and $inner.Pairs[0].Key -cmatch '^run\z'
        if ($ok) {
            $inner = $inner.Pairs[0].Value
            $ok = $inner.Kind -ceq 'map' -and $inner.Pairs.Count -eq 1 -and $inner.Pairs[0].Key -cmatch '^shell\z'
        }
        if (-not $ok) { $codes.Add('workflowDefaults') }
    }

    # ---- the job ----
    foreach ($pair in $Job.Pairs) {
        if ($pair.Key -cnotmatch '^(name|needs|if|runs-on|permissions|timeout-minutes|steps)\z') { $codes.Add('jobKey') }
    }
    if (-not (Test-SfSameText (Get-SfYamlPlainText (Get-SfYamlKeyValue -Map $Job -Key 'runs-on')) 'ubuntu-latest')) { $codes.Add('runsOn') }
    $minutes = Get-SfYamlKeyValue -Map $Job -Key 'timeout-minutes'
    if ($null -ne $minutes -and ($minutes.Kind -cne 'scalar' -or $minutes.Style -cne 'plain' -or $minutes.Value -cnotmatch '^[1-9][0-9]{0,2}\z')) { $codes.Add('timeout') }

    # ---- its steps ----
    $steps = Get-SfYamlKeyValue -Map $Job -Key 'steps'
    if ($null -eq $steps -or $steps.Kind -cne 'list' -or $steps.Items.Count -eq 0) { $codes.Add('step') }
    else {
        foreach ($step in $steps.Items) { if ($step.Kind -ceq 'map' -and (Test-SfYamlKeyTwice $step)) { return $null } }
        if (-not (Test-SfCiResultStep $steps.Items[0])) { $codes.Add('step') }
        for ($i = 1; $i -lt $steps.Items.Count; $i++) {
            if (-not (Test-SfCiResultLaterStep $steps.Items[$i])) { $codes.Add('laterStep') }
        }
    }
    # Each code one time, in the order of the checks above.
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    , [string[]]@($codes | Where-Object { $seen.Add($_) })
}

function Get-SfCiResultDifferenceText {
    <#
        What one difference is and what the owner does, for the guard's
        reason, Your actions and the readiness check. $null for a code that
        is not one of these: the guard then says Not known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Code)
    if ($Code -isnot [string]) { return $null }
    $job = "Copy the job from the section The CI result job of the factory's docs/agent-guide.md."
    if ($Code -cmatch '^workflowEnv\z') { return 'The workflow has env at its top level, so its variables reach the CI result job. Move each variable to the env of the jobs that use it.' }
    if ($Code -cmatch '^workflowDefaults\z') { return 'The workflow has defaults at its top level that are not only the shell of its run steps. Move them to the defaults of the jobs that use them.' }
    if ($Code -cmatch '^workflowKey\z') { return 'The workflow has a key at its top level that the factory does not accept. Keep only name, run-name, on, permissions, concurrency, cache-mode, defaults and jobs.' }
    if ($Code -cmatch '^jobKey\z') { return 'The CI result job has a key that the factory does not accept. Keep only name, needs, if, runs-on, permissions, timeout-minutes and steps.' }
    if ($Code -cmatch '^runsOn\z') { return 'The CI result job does not run on ubuntu-latest. Set its runs-on to ubuntu-latest.' }
    if ($Code -cmatch '^timeout\z') { return 'The timeout-minutes of the CI result job is not a whole number from 1 to 999. Correct it.' }
    if ($Code -cmatch '^step\z') { return "The first step of the CI result job is not the check of this factory version. It can be the check of an older version. $job" }
    if ($Code -cmatch '^laterStep\z') { return 'The CI result job has a step after the check that is not a plain run step. Remove that step, or keep only its name, run, shell and env.' }
    $null
}

function Get-SfCiResultJobState {
    <#
        The CI result job of one workflow, for the merge proof, the bootstrap
        and the readiness check. It never changes the job.
        - Known, and Reason when it is false: the text has a form in which
          the factory cannot be sure of the job.
        - Count: how many jobs have the name CI result. The fields below say
          something only when Known is true and Count is 1.
        - Missing: the ids of the other jobs it does not need.
        - HasAlways: its if is exactly always(), with or without ${{ }}.
        - ContinueOnError: the ids of the jobs of the workflow that have it,
          or $null when that is not known (SF-CI-CONTINUE-ON-ERROR-1).
        - Differences: the codes of what differs from the factory's own job.
        - Called: $Called, the answer of Read-SfCalledFile, or $null when
          nobody asked it (SF-CI-CALLED-FILES-1).
        - Complete: nothing above is wrong, so the guard accepts the job.
        - Sentence: all of it in plain words.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)]$Read, [Parameter()][AllowNull()][object]$Tree, [Parameter()][AllowNull()][object]$Called)
    $notKnown = {
        param($why)
        [pscustomobject]@{
            Known = $false; Reason = $why; Count = 0; Complete = $false; Missing = [string[]]@(); HasAlways = $false; ContinueOnError = $null; Differences = [string[]]@(); Called = $Called
            Sentence = "Not known: the factory cannot read $Path, so it cannot tell if the job CI result is there: $why. The guard then refuses each merge. The forms that the factory reads are in the section The CI result job of the factory's docs/agent-guide.md."
        }
    }
    if ($null -eq $Tree) { $Tree = Read-SfWorkflowTree -Read $Read }
    $found = Find-SfCiResultJob -Tree $Tree
    if (-not $found.Known) { return (& $notKnown $found.Reason) }
    $state = [pscustomobject]@{
        Known = $true; Reason = $null; Count = $found.Jobs.Count; Complete = $false; Missing = [string[]]@(); HasAlways = $false; ContinueOnError = $null; Differences = [string[]]@(); Called = $Called
        Sentence = "$($found.Jobs.Count) jobs in $Path have the name CI result. The guard then refuses each merge. Keep one job with that name."
    }
    if ($found.Jobs.Count -ne 1) { return $state }

    $job = $found.Jobs[0].Value
    if ($job.Kind -cne 'map') { return (& $notKnown 'the job is an alias') }
    $differences = Get-SfCiResultDifference -Tree $tree -Job $job
    if ($null -eq $differences) { return (& $notKnown 'the workflow, the job or one of its steps has a key two times') }
    $needs = Get-SfCiResultJobNeed -Job $job
    if (-not $needs.Known) { return (& $notKnown 'the needs of the job is not a plain list of jobs') }

    $needed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($id in $needs.Ids) { $null = $needed.Add($id) }
    $state.Missing = [string[]]@($tree.Jobs | Where-Object { -not (Test-SfSameText $_.Key $found.Jobs[0].Key) -and -not $needed.Contains($_.Key) } | ForEach-Object Key)
    $condition = Get-SfYamlPlainText (Get-SfYamlKeyValue -Map $job -Key 'if')
    $state.HasAlways = $null -ne $condition -and $condition -cmatch '^(always\(\)|\$\{\{ *always\(\) *\}\})\z'
    $state.Differences = $differences
    $continue = Get-SfWorkflowContinueOnError -Path $Path -Read $Read -Tree $tree
    if ($continue.Known) { $state.ContinueOnError = $continue.Jobs }

    $sentences = [System.Collections.Generic.List[string]]::new()
    if ($state.Missing.Count) { $sentences.Add("The job CI result in $Path does not need these jobs: $($state.Missing -join ', ').") }
    else { $sentences.Add("The job CI result in $Path needs every other job.") }
    if (-not $state.HasAlways) { $sentences.Add('Its if: is not exactly always(), so GitHub can skip it when a job it needs fails.') }
    if ($continue.Sentence) { $sentences.Add($continue.Sentence) }
    $calledSentence = if ($null -ne $Called) { Get-SfCalledFileSentence -Called $Called } else { $null }
    if ($calledSentence) { $sentences.Add($calledSentence) }
    if ($differences.Count) {
        $sentences.Add('The job or its workflow is not in the form that the guard accepts, and the guard refuses each merge.')
        foreach ($code in $differences) { $sentences.Add((Get-SfCiResultDifferenceText -Code $code)) }
    }
    $state.Sentence = $sentences -join ' '
    $state.Complete = -not $state.Missing.Count -and $state.HasAlways -and $continue.Known -and -not $continue.Jobs.Count -and -not $differences.Count -and -not $calledSentence
    $state
}
