# The files of the GitHub Actions coordinator that the bootstrap writes
# (design sections 13 and 14.5; SF-ACTIONS-BOOTSTRAP-1):
# - .github/workflows/factory-coordinator.yml, from the template, with the
#   name of the target's CI workflow;
# - the pinned module copy in .factory/module/: src/SoftwareFactory/ and
#   schemas/ of one factory commit, and factory-commit.txt with that commit.
#
# The copy is compared by git blob id: the target's file list gives the blob
# id of each file it holds, and the factory clone gives the blob id of each
# file of a commit. A copy that matches the commit it names is the factory's
# own; any other copy is the owner's, and the bootstrap never writes over it.
# Pure: the boundary reads the target and the factory clone.

function Get-SfModuleCopyRoot {
    <# The folder of the module copy in the target (design section 14.5). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    '.factory/module/'
}

function Get-SfCoordinatorWorkflowPath {
    <# The path of the coordinator workflow in the target (design section 14.5). #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    '.github/workflows/factory-coordinator.yml'
}

function Get-SfGitBlobId {
    <#
        The git blob id of a text, as git hash-object gives it: SHA-1 of
        "blob <length>", a zero byte, and the UTF-8 bytes of the text with
        no byte order mark. The bootstrap writes each file as that text, so
        the target's blob id of the file is this id.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Text)
    Get-SfGitBlobIdOfBytes -Bytes $bytes
}

function Get-SfGitBlobIdOfBytes {
    <# The git blob id of some bytes. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes)
    $head = [System.Text.Encoding]::ASCII.GetBytes("blob $($Bytes.Length)" + [char]0)
    $all = [byte[]]::new($head.Length + $Bytes.Length)
    [System.Array]::Copy($head, 0, $all, 0, $head.Length)
    [System.Array]::Copy($Bytes, 0, $all, $head.Length, $Bytes.Length)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { -join ($sha.ComputeHash($all) | ForEach-Object { $_.ToString('x2') }) }
    finally { $sha.Dispose() }
}

function Get-SfWorkflowName {
    <#
        The top-level name: of a workflow text, or $null when it has none.
        workflow_run names a workflow by that name (design section 14.5).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    foreach ($line in @($Text -split "`r?`n")) {
        if ($line -cmatch '^name:(?<v>.*)$') {
            $v = ConvertFrom-SfYamlScalar -Value $Matches['v']
            if ($v) { return $v }
            return $null
        }
    }
    $null
}

function Get-SfCoordinatorWorkflowPlan {
    <#
        What the bootstrap does with the coordinator workflow. State: add (a
        File to put into the pull request), same (the target has the text the
        template gives), differs (the target has another text: the bootstrap
        never changes it), held (the target has none, and its module copy may
        not run it), or stop (the name of the CI workflow is not known).
        -Ci is the CI plan (Get-SfCiPlan); the CI workflow is the one it reads
        or writes. -Settings is the settings file, read: the workflow names
        its owners and trusted sources (SF-STRANGER-RUNS-1). A workflow that
        has the template's text and more accounts is the same; one that
        lacks an account differs, and Sentence names the account.
        -CopyState is the State of Get-SfModuleCopyPlan. The workflow gives
        the run the parameter -CommentBot. After the pull request, only a
        copy that is new, current or updated is known to take it; with
        another copy, each run could fail (SF-STRANGER-RUNS-1 review).
        Sentence is for Your actions or the stop.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target, [Parameter(Mandatory)]$Ci, [Parameter(Mandatory)][object]$Settings,
        [Parameter(Mandatory)][ValidateSet('add', 'current', 'update', 'changed', 'not-older', 'not-known')][string]$CopyState
    )
    $path = Get-SfCoordinatorWorkflowPath
    $result = { param($state, $sentence, $file) [pscustomobject]@{ State = $state; Sentence = $sentence; File = $file } }
    $ciText = $null
    $ciPath = $null
    if ($Ci.File) { $ciText = [string]$Ci.File.text; $ciPath = [string]$Ci.File.path }
    elseif ($Ci.Workflow -and $Ci.State -cin 'present-complete', 'present-incomplete', 'present-not-known') { $ciPath = [string]$Ci.Workflow; $ciText = [string]$Target['files'][$ciPath] }
    if ($null -eq $ciText) {
        return (& $result 'stop' "Not known: the GitHub Actions coordinator needs the name of the one CI workflow, so a finished CI run starts it. $($Ci.Sentence)" $null)
    }
    $name = Get-SfWorkflowName -Text $ciText
    if (-not $name) {
        return (& $result 'stop' "Not known: $ciPath has no name: line. The GitHub Actions coordinator starts after a finished run of the CI workflow, by its name. Add a name: line to $ciPath." $null)
    }
    # Get-SfCoordinatorWorkflowText holds the one rule for the name: it
    # refuses a name that could leave its quotes in the YAML.
    $logins = @(Get-SfCoordinatorPersonLogin -Settings $Settings)
    try { $text = Get-SfCoordinatorWorkflowText -CiWorkflow $name -Logins $logins }
    catch [System.Management.Automation.ParameterBindingException] {
        $plain = ConvertTo-SfPlainTitle $name
        return (& $result 'stop' "The name of the CI workflow in $ciPath is '$plain'. The coordinator workflow takes only letters, digits, spaces, dots, dashes and underscores in it. Change the name: line of $ciPath." $null)
    }
    $there = Find-SfTargetPath -Paths $Target['paths'] -Path $path
    if ($there.OtherCase) { return (& $result 'differs' $there.OtherCase $null) }
    if ($there.Found) {
        $have = [string]$Target['files'][$path]
        if ($have -ceq $text) { return (& $result 'same' $null $null) }
        $problems = @(Get-SfCoordinatorCommentProblem -Text $have -Settings $Settings -Private $Target['private'])
        # The template's text with another list of accounts is the factory's.
        $named = Get-SfCoordinatorWorkflowLogin -Text $have
        $ours = $false
        if ($null -ne $named) { try { $ours = $have -ceq (Get-SfCoordinatorWorkflowText -CiWorkflow $name -Logins @($named)) } catch { $ours = $false } }
        if ($ours -and -not $problems.Count) { return (& $result 'same' $null $null) }
        $words = @(if (-not $ours) { "$path is not the factory's coordinator workflow. The bootstrap does not change it. Compare it with the template of the factory." }) + $problems
        return (& $result 'differs' ($words -join ' ') $null)
    }
    if ($CopyState -cnotin 'add', 'current', 'update') {
        return (& $result 'held' "The bootstrap does not write $path. It cannot tell whether the module copy in $(Get-SfModuleCopyRoot) can run this workflow. Another line of Your actions says what the bootstrap found about the copy. Correct that first. Then run the bootstrap again." $null)
    }
    & $result 'add' $null ([pscustomobject]@{ path = $path; text = $text; change = 'add' })
}

function Get-SfBootstrapFileLine {
    <#
        One line for each file of the bootstrap pull request, "<path> (new)",
        "(changed)" or "(removed)", for the pull request body and the report.
        The files of the module copy are one line: they are the factory's,
        and a line for each one hides the other files.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Files)
    $root = Get-SfModuleCopyRoot
    $commitPath = $root + 'factory-commit.txt'
    foreach ($f in @($Files | Where-Object { -not ([string]$_.path).StartsWith($root, [System.StringComparison]::Ordinal) })) {
        $word = switch ($f.change) { 'add' { 'new' } 'delete' { 'removed' } default { 'changed' } }
        "$($f.path) ($word)"
    }
    $copy = @($Files | Where-Object { ([string]$_.path).StartsWith($root, [System.StringComparison]::Ordinal) })
    if ($copy.Count) {
        $module = @($copy | Where-Object { $_.path -cne $commitPath })
        $commitFile = @($copy | Where-Object { $_.path -ceq $commitPath })
        $commit = if ($commitFile.Count -and $commitFile[0].text) { ([string]$commitFile[0].text).Trim() } else { '' }
        $short = if ($commit.Length -ge 7) { $commit.Substring(0, 7) } else { 'Not known' }
        $new = @($module | Where-Object change -eq 'add').Count
        $changed = @($module | Where-Object change -eq 'change').Count
        $removed = @($module | Where-Object change -eq 'delete').Count
        "$root (the module copy of factory commit ${short}: $new new, $changed changed, $removed removed)"
    }
}

function Get-SfModuleCopyPlan {
    <#
    .SYNOPSIS
        Says what the bootstrap does with the module copy in .factory/module/.
    .DESCRIPTION
        -Target: what the boundary read; blobs holds the blob id of each file
        under .factory/module/, and files the text of factory-commit.txt.
        -Source: what Read-SfFactoryModuleSource read from the factory clone:
        State (ok or not-known), Reason, Commit, Files (path, text, blob) and
        Recorded (commit, and blobs of the commit the target's copy names, or
        null blobs when the clone does not have that commit).
        -For: which parts of the pull request run the copy: actions (the
        GitHub Actions coordinator and its merge workflow), copilot (the
        Copilot start workflow), or both. The sentences name only these parts:
        a sentence that names a part that is off is false to the owner
        (SF-COPILOT-AGENT-START-BOOTSTRAP-1 review).

        State is one of:
        - add: the target has no copy; Files holds every file and the commit file.
        - current: the copy is the copy of the factory's commit; nothing to do.
        - update: the copy is the unchanged copy of an older commit; Files
          holds each new, changed and removed file, and the commit file.
        - changed: the copy is not the copy of the commit it names; nothing
          is written over it.
        - not-older: the copy is unchanged, and its commit is newer than the
          clone's, or not in its history; nothing is written over it.
        - not-known: the copy, or the factory source, could not be read.
          Stop is true when the target has no copy: the parts of -For then
          have no module to run.
        Sentence says it in plain words.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        [AllowNull()][System.Collections.IDictionary]$Source,
        [Parameter(Mandatory)][ValidateSet('actions', 'copilot')][string[]]$For
    )
    $root = Get-SfModuleCopyRoot
    # The parts that run the copy, by name, and the verb that agrees.
    $users = @(
        if ($For -ccontains 'actions') { 'The GitHub Actions coordinator' }
        if ($For -ccontains 'copilot') { $(if ($For -ccontains 'actions') { 'the Copilot start workflow' } else { 'The Copilot start workflow' }) }
    ) -join ' and '
    $many = ($For -ccontains 'actions') -and ($For -ccontains 'copilot')
    $needs = if ($many) { 'need' } else { 'needs' }
    $runs = if ($many) { 'run' } else { 'runs' }
    $commitPath = $root + 'factory-commit.txt'
    $have = @(@($Target['paths']) | Where-Object { ([string]$_).StartsWith($root, [System.StringComparison]::Ordinal) })
    $blobs = if ($Target['blobs'] -is [System.Collections.IDictionary]) { $Target['blobs'] } else { @{} }
    $result = {
        param($state, $sentence, $files, [bool]$stop, $commit)
        [pscustomobject]@{ State = $state; Sentence = $sentence; Files = @($files); Stop = $stop; Commit = $commit }
    }
    # A copy in a folder with other capital letters: no second copy beside it.
    if (-not $have.Count) {
        $near = @(@($Target['paths']) | Where-Object { ([string]$_).StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase) })
        # The commit file says the most, so it is named when it is there.
        $named = @($near | Where-Object { [string]::Equals([string]$_, $commitPath, [System.StringComparison]::OrdinalIgnoreCase) }) + $near
        if ($near.Count) { return (& $result 'other-case' (Find-SfTargetPath -Paths $near -Path ($root + ([string]$named[0]).Substring($root.Length))).OtherCase @() $true $null) }
    }
    $short = { param($c) if ($c -and $c.Length -ge 7) { $c.Substring(0, 7) } else { [string]$c } }

    if (-not $Source -or $Source['State'] -ne 'ok') {
        $why = if ($Source -and $Source['Reason']) { [string]$Source['Reason'] } else { 'The bootstrap did not read it.' }
        if (-not $have.Count) {
            # For the GitHub Actions coordinator the sentence is a stop reason
            # of the bootstrap; for the Copilot start alone it is a line of
            # Your actions, in the words of the other module copy lines.
            $lead = if ($For -ccontains 'actions') { 'Not known: the bootstrap' } else { 'Module copy: Not known. The bootstrap' }
            return (& $result 'not-known' "$lead could not read the factory module. $why $users $needs the module copy in $root." @() $true $null)
        }
        return (& $result 'not-known' "Module copy: Not known. The bootstrap could not read the factory module. $why It does not change $root." @() $false $null)
    }
    $commit = [string]$Source['Commit']
    # The tables of paths see case, as a Git tree does (SF-CI-CALLED-FILES-1).
    $want = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    # The boundary reads only a commit on the factory's main branch; the
    # plan says which branch (SF-ACTIONS-BOOTSTRAP-1 review).
    $onMain = if ($Source['MainRef']) { " That commit is on $($Source['MainRef'])." } else { '' }
    foreach ($f in @($Source['Files'])) { $want[$root + [string]$f['path']] = $f }

    if (-not $have.Count) {
        $files = @(foreach ($k in $want.Keys) { [pscustomobject]@{ path = $k; text = [string]$want[$k]['text']; change = 'add' } })
        $files += [pscustomobject]@{ path = $commitPath; text = "$commit`n"; change = 'add' }
        return (& $result 'add' "The pull request adds the module copy of factory commit $(& $short $commit) in $root.$onMain" $files $false $commit)
    }

    $commitFile = Find-SfTargetPath -Paths $have -Path $commitPath
    if ($commitFile.OtherCase) { return (& $result 'not-known' "Module copy: Not known. $($commitFile.OtherCase)" @() $false $null) }
    $recorded = if ($commitFile.Found) { ([string]$Target['files'][$commitPath]).Trim() } else { '' }
    if ($recorded -cnotmatch '^[0-9a-f]{40}$') {
        return (& $result 'not-known' "Module copy: Not known. $root has files, and factory-commit.txt does not name one factory commit. The bootstrap does not write over the copy." @() $false $null)
    }
    # The blob ids of the commit the copy names: the factory's own commit,
    # or the older one the boundary read.
    $named = $null
    if ($recorded -ceq $commit) {
        $named = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $want.Keys) { $named[$k] = [string]$want[$k]['blob'] }
    }
    elseif ($Source['Recorded'] -is [System.Collections.IDictionary] -and [string]$Source['Recorded']['commit'] -ceq $recorded -and $Source['Recorded']['blobs'] -is [System.Collections.IDictionary]) {
        $named = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $Source['Recorded']['blobs'].Keys) { $named[$root + [string]$k] = [string]$Source['Recorded']['blobs'][$k] }
    }
    if ($null -eq $named) {
        return (& $result 'not-known' "Module copy: Not known. The copy names factory commit $(& $short $recorded), and this factory clone does not have it. The bootstrap does not write over the copy." @() $false $recorded)
    }
    $copyPaths = @($have | Where-Object { $_ -cne $commitPath })
    $differ = @($copyPaths | Where-Object { -not $named.ContainsKey($_) -or [string]$blobs[$_] -cne $named[$_] })
    $differ += @($named.Keys | Where-Object { $copyPaths -cnotcontains $_ })
    if ($differ.Count) {
        $word = if ($differ.Count -eq 1) { '1 file differs' } else { "$($differ.Count) files differ" }
        return (& $result 'changed' "The module copy in $root is not the copy of factory commit $(& $short $recorded): $word. The bootstrap does not write over it. $users $runs the copy as it is." @() $false $recorded)
    }
    if ($recorded -ceq $commit) { return (& $result 'current' $null @() $false $commit) }
    # Only an older copy is updated: a copy of a newer commit, or of a
    # commit that is not in the clone's history, is never written over
    # (SF-ACTIONS-BOOTSTRAP-1 review: "different" is not "newer").
    switch ($Source['Recorded']['relation']) {
        'older' { }
        'newer' { return (& $result 'not-older' "The module copy names factory commit $(& $short $recorded), which is newer than commit $(& $short $commit) of this factory clone. The bootstrap does not change the copy. Update the factory clone, then run the bootstrap again." @() $false $recorded) }
        'sibling' { return (& $result 'not-older' "The module copy names factory commit $(& $short $recorded), which is not in the history of commit $(& $short $commit) of this factory clone. The bootstrap does not change the copy." @() $false $recorded) }
        default { return (& $result 'not-known' "Module copy: Not known. The bootstrap could not tell whether factory commit $(& $short $recorded) is older than commit $(& $short $commit) of this factory clone. It does not change the copy." @() $false $recorded) }
    }

    $files = [System.Collections.Generic.List[object]]::new()
    foreach ($k in $want.Keys) {
        if ($copyPaths -cnotcontains $k) { $files.Add([pscustomobject]@{ path = $k; text = [string]$want[$k]['text']; change = 'add' }) }
        elseif ([string]$blobs[$k] -cne [string]$want[$k]['blob']) { $files.Add([pscustomobject]@{ path = $k; text = [string]$want[$k]['text']; change = 'change' }) }
    }
    foreach ($k in @($copyPaths | Where-Object { -not $want.Contains($_) } | Sort-Object)) { $files.Add([pscustomobject]@{ path = $k; text = $null; change = 'delete' }) }
    $files.Add([pscustomobject]@{ path = $commitPath; text = "$commit`n"; change = 'change' })
    & $result 'update' "The module copy in $root comes from factory commit $(& $short $recorded). The pull request updates it to factory commit $(& $short $commit).$onMain" $files.ToArray() $false $commit
}
