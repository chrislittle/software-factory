# The gate that the coordinator never makes the merge call (SF-COORDINATOR-
# GUARD-1). Two reviews broke a deny-list version of this gate: PowerShell
# has too many ways to run code built from text (a script block taken from a
# command, an alias, a child shell, a .NET call). So this gate is an
# ALLOW-LIST that FAILS CLOSED.
#
# It reads PowerShell through the PARSER, never as text: comments are not
# code. It starts at the functions of the root files and follows every
# module function they call. For every function it reaches, and for the
# top-level code of every file that holds one, it allows only:
#
#   1. Commands with a bare constant name that are either a module function
#      that is not a merge function (an explicit list and a name pattern), or
#      a built-in cmdlet on $script:SfGateCmdlets (no alias is on it), or gh
#      in the REST boundary file. Anything else is a finding: another
#      command, a name built at run time, an & or . call of anything but a
#      literal script block (or a variable that only ever holds one).
#   2. Script-block cmdlets (ForEach-Object, Where-Object, Sort-Object,
#      Select-Object, Group-Object, Measure-Object) with arguments that are constants,
#      literal script blocks, or literal tables and lists of those. A
#      variable may go only to the count parameters of Select-Object.
#      ForEach-Object takes literal script blocks, or one constant property
#      name that is not a method that runs code.
#   3. Instance method calls with a constant name on $script:SfGateMethods,
#      never a method that runs code (Invoke*, Create, AddScript, Start, and
#      the rest of $script:SfGateRunMethods). ForEach and Where take only a
#      literal script block.
#   4. Static calls and static member reads on a type of $script:SfGateTypes.
#   5. No member read named ScriptBlock, InvokeCommand, Module, SessionState
#      or ExecutionContext; no member name that is not a constant; no
#      $ExecutionContext; no variable on the function: or alias: drive.
#   6. Invoke-SfGitHubRest and Invoke-SfGitHubCall only with one constant
#      -Method of GET, POST, PATCH or DELETE, never splatted, outside the
#      boundary file (which refuses PUT itself: GitHubRest.Tests.ps1).
#   7. No string that is a merge function's name, or PUT.
#
# Every allow-list entry must be used by the code the gate reads
# (CoordinatorNoMerge.Tests.ps1), so a list cannot hold a spare entry, and a
# new cmdlet in the coordinator is a finding until somebody adds it on
# purpose.
#
# WHAT THIS DOES NOT PROVE. It is a static check of the module's own source.
# It cannot see what GitHub does with a call the coordinator is allowed to
# make (a POST to a path that merges: SF-REST-POST-PATHS-1), or code outside
# the module. The real control is the identity: the coordinator's GitHub
# identity and the guard at the merge command.
#
# Dot-sourced, not named *.Tests.ps1, so Pester does not discover it.

# The built-in cmdlets the coordinator uses today, and no alias.
$script:SfGateCmdlets = @('Add-Member', 'ConvertFrom-Json', 'ConvertTo-Json', 'ForEach-Object', 'Group-Object', 'Join-Path', 'Measure-Object', 'Remove-Item',
    'Select-Object', 'Sort-Object', 'Start-Sleep', 'Test-Json', 'Test-Path', 'Where-Object')
# The instance methods the coordinator calls today.
$script:SfGateMethods = @('Add', 'AddSeconds', 'Append', 'Clone', 'Contains', 'ContainsKey', 'Dispose', 'EndsWith', 'EnumerateArray', 'EnumerateObject',
    'GetString', 'GetType', 'IndexOf', 'IndexOfAny', 'Insert', 'Pop', 'Push', 'Replace', 'Split', 'StartsWith', 'Substring', 'ToArray',
    'ToLowerInvariant', 'ToString', 'ToUniversalTime', 'ToUnixTimeSeconds', 'ToUpperInvariant', 'Trim', 'TrimEnd', 'TrimStart')
# The .NET types the coordinator calls or reads statically today.
$script:SfGateTypes = @('System.Collections.Generic.HashSet`1', 'System.Collections.Generic.List`1', 'System.Collections.Generic.Stack`1', 'System.Convert',
    'System.DateTime', 'System.DateTimeKind', 'System.DateTimeOffset', 'System.Globalization.CultureInfo', 'System.Globalization.DateTimeStyles',
    'System.Globalization.NumberStyles', 'System.Guid', 'System.Int32', 'System.Int64', 'System.IO.File', 'System.IO.Path', 'System.Math', 'System.String',
    'System.StringComparer', 'System.StringComparison', 'System.Text.Encoding', 'System.Text.Json.JsonDocument', 'System.Text.Json.JsonValueKind',
    'System.Text.RegularExpressions.Regex', 'System.Text.RegularExpressions.RegexOptions', 'System.Text.StringBuilder', 'System.Text.UTF8Encoding', 'System.Uri')
# Methods that run code: never allowed, on any object.
$script:SfGateRunMethods = @('invoke', 'invokereturnasis', 'invokewithcontext', 'invokescript', 'newscriptblock', 'addscript',
    'addcommand', 'addstatement', 'begininvoke', 'getsteppablepipeline', 'getnewclosure', 'create', 'start', 'invokecommand')
# Member reads that hand back code or the engine.
$script:SfGateBlockedMembers = @('scriptblock', 'invokecommand', 'module', 'sessionstate', 'executioncontext')
# The merge functions: an explicit list, and a name pattern for new ones.
$script:SfGateMergeFunctions = @('invoke-sfgithubmergecall', 'invoke-sfjobmerge')
$script:SfGateMergePattern = '(?i)^(Invoke|Start|Submit|Complete|Send)-Sf\w*Merge\w*$'
$script:SfGateScriptBlockCmdlets = @('foreach-object', 'where-object', 'sort-object', 'select-object', 'group-object', 'measure-object')

function Get-SfMergeCallGateFindings {
    <#
        -Sources: file path (relative, with forward slashes) to its text.
        -RootFiles: the paths whose functions the walk starts from.
        Returns Findings (strings, empty when clean), Reached (the function
        names the walk read, in lower case), and Used (the cmdlets, methods
        and types of the allow-lists that the code it read uses).
    #>
    param(
        [Parameter(Mandatory)][hashtable]$Sources,
        [Parameter(Mandatory)][string[]]$RootFiles,
        [string]$BoundaryFile = 'src/SoftwareFactory/Private/external/GitHubRest.ps1',
        [AllowEmptyCollection()][string[]]$Cmdlets = $script:SfGateCmdlets,
        [AllowEmptyCollection()][string[]]$Methods = $script:SfGateMethods,
        [AllowEmptyCollection()][string[]]$Types = $script:SfGateTypes
    )
    $findings = [System.Collections.Generic.List[string]]::new()
    $used = @{ Cmdlets = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        Methods = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        Types = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase) }
    $restMethods = @('GET', 'POST', 'PATCH', 'DELETE')
    $defs = @{}
    $fileAsts = @{}
    foreach ($path in $Sources.Keys) {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput([string]$Sources[$path], $path, [ref]$tokens, [ref]$errors)
        if (@($errors).Count) { $findings.Add("${path}: the file does not parse, so the gate cannot read it"); continue }
        $fileAsts[$path] = $ast
        foreach ($fn in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
            $defs[$fn.Name.ToLowerInvariant()] = @{ Ast = $fn; File = $path }
        }
    }
    $isMerge = { param($name) ($script:SfGateMergeFunctions -contains $name.ToLowerInvariant()) -or ($name -match $script:SfGateMergePattern) }
    $typeName = {
        param($typeAst)
        $t = $null
        try { $t = $typeAst.TypeName.GetReflectionType() } catch { $t = $null }
        # A generic type is named by its definition (List`1): its type
        # arguments only say what it holds.
        if ($null -ne $t -and $t.IsGenericType) { return $t.GetGenericTypeDefinition().FullName }
        if ($null -ne $t) { $t.FullName } else { $typeAst.TypeName.FullName }
    }

    $queue = [System.Collections.Generic.Queue[string]]::new()
    $reached = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($name in $defs.Keys) {
        if ($RootFiles -notcontains $defs[$name].File) { continue }
        # A root file that defines a merge function is a finding, and the
        # function is read like any other.
        if (& $isMerge $name) { $findings.Add("$($defs[$name].File): a root file defines the merge function $($defs[$name].Ast.Name)") }
        $queue.Enqueue($name); $null = $reached.Add($name)
    }
    if (-not $queue.Count) { $findings.Add('the root files define no function, so the gate read nothing') }

    # One unit of code: a function, or the top-level code of a file.
    $scanUnit = {
        param([object[]]$Nodes, [string]$File, [string]$Where)
        $inBoundary = ($File -ceq $BoundaryFile)
        $all = { param($pred) foreach ($n in $Nodes) { $n.FindAll($pred, $true) } }
        $blocks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $notBlocks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($asg in (& $all { param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] })) {
            $right = $asg.Right
            if ($right -is [System.Management.Automation.Language.PipelineAst] -and $right.PipelineElements.Count -eq 1) { $right = $right.PipelineElements[0] }
            $isBlock = $right -is [System.Management.Automation.Language.CommandExpressionAst] -and $right.Expression -is [System.Management.Automation.Language.ScriptBlockExpressionAst]
            if ($asg.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
                if ($isBlock) { $null = $blocks.Add($asg.Left.VariablePath.UserPath) } else { $null = $notBlocks.Add($asg.Left.VariablePath.UserPath) }
            }
        }
        # A [scriptblock] parameter of a script block literal written in this
        # unit (the $try pattern): its callers here pass literal blocks. A
        # [scriptblock] parameter of the function itself takes anything from
        # its caller, so a call of it is a finding.
        foreach ($par in (& $all { param($n) $n -is [System.Management.Automation.Language.ParameterAst] })) {
            $owner = $par.Parent.Parent
            if ($par.StaticType -eq [scriptblock] -and $owner.Parent -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) { $null = $blocks.Add($par.Name.VariablePath.UserPath) }
        }
        foreach ($v in $notBlocks) { $null = $blocks.Remove($v) }

        $inert = $null
        $inert = {
            param($e)
            if ($e -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $e -is [System.Management.Automation.Language.ConstantExpressionAst] -or
                $e -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) { return $true }
            if ($e -is [System.Management.Automation.Language.HashtableAst]) {
                foreach ($kv in $e.KeyValuePairs) {
                    $val = $kv.Item2
                    if ($val -is [System.Management.Automation.Language.PipelineAst] -and $val.PipelineElements.Count -eq 1 -and $val.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst]) { $val = $val.PipelineElements[0].Expression }
                    elseif ($val -is [System.Management.Automation.Language.CommandExpressionAst]) { $val = $val.Expression }
                    if (-not (& $inert $kv.Item1) -or -not (& $inert $val)) { return $false }
                }
                return $true
            }
            if ($e -is [System.Management.Automation.Language.ArrayLiteralAst]) { foreach ($x in $e.Elements) { if (-not (& $inert $x)) { return $false } }; return $true }
            $false
        }

        foreach ($cmd in (& $all { param($n) $n -is [System.Management.Automation.Language.CommandAst] })) {
            $first = $cmd.CommandElements[0]
            $op = $cmd.InvocationOperator
            if ($op -eq [System.Management.Automation.Language.TokenKind]::Dot -or $op -eq [System.Management.Automation.Language.TokenKind]::Ampersand) {
                # The one exception: "& gh" in the REST boundary file, the
                # factory's one call of gh (GitHubRest.ps1).
                $ok = ($first -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) -or
                    ($op -eq [System.Management.Automation.Language.TokenKind]::Ampersand -and $first -is [System.Management.Automation.Language.VariableExpressionAst] -and $blocks.Contains($first.VariablePath.UserPath)) -or
                    ($op -eq [System.Management.Automation.Language.TokenKind]::Ampersand -and $inBoundary -and $first -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $first.Value -ceq 'gh')
                $kind = if ($op -eq [System.Management.Automation.Language.TokenKind]::Dot) { 'dot' } else { 'ampersand' }
                if (-not $ok) { $findings.Add("${Where}: an $kind call of something that is not a literal script block ($($cmd.Extent.Text))") }
                continue
            }
            if ($first -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -or $first.StringConstantType -ne [System.Management.Automation.Language.StringConstantType]::BareWord) {
                $findings.Add("${Where}: a command name that is not a bare constant ($($cmd.Extent.Text))")
                continue
            }
            $cmdName = $first.Value
            $lower = $cmdName.ToLowerInvariant()
            if ($defs.ContainsKey($lower)) {
                if (& $isMerge $cmdName) { $findings.Add("${Where}: calls the merge function $cmdName"); continue }
                if ($reached.Add($lower)) { $queue.Enqueue($lower) }
            }
            elseif ($lower -eq 'gh' -and $inBoundary) { }
            elseif ($lower -eq 'gh') { $findings.Add("${Where}: calls gh outside the REST boundary"); continue }
            elseif (& $isMerge $cmdName) { $findings.Add("${Where}: calls the merge function $cmdName"); continue }
            elseif ($Cmdlets -contains $cmdName) { $null = $used.Cmdlets.Add($cmdName) }
            else { $findings.Add("${Where}: calls $cmdName, which is not a module function or a built-in cmdlet on the allow-list"); continue }

            $rest = @($cmd.CommandElements | Select-Object -Skip 1)
            if (@($rest | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count) {
                $findings.Add("${Where}: a splatted call of $cmdName")
                continue
            }
            if (@('invoke-sfgithubrest', 'invoke-sfgithubcall') -contains $lower -and -not $inBoundary) {
                $value = $null
                for ($i = 0; $i -lt $rest.Count; $i++) {
                    $e = $rest[$i]
                    if ($e -is [System.Management.Automation.Language.CommandParameterAst] -and $e.ParameterName -eq 'Method') {
                        $value = if ($null -ne $e.Argument) { $e.Argument } elseif ($i + 1 -lt $rest.Count) { $rest[$i + 1] } else { $null }
                    }
                }
                if ($value -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -or $restMethods -cnotcontains $value.Value) {
                    $shown = if ($null -eq $value) { 'no -Method' } else { $value.Extent.Text }
                    $findings.Add("${Where}: a call of $cmdName whose -Method is not one constant GET, POST, PATCH or DELETE ($shown)")
                }
            }
            if ($script:SfGateScriptBlockCmdlets -contains $lower) {
                if ($lower -eq 'foreach-object') {
                    $blocksOnly = $rest.Count -and -not @($rest | Where-Object {
                            -not ($_ -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -or
                                ($_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -in 'Begin', 'Process', 'End' -and ($null -eq $_.Argument -or $_.Argument -is [System.Management.Automation.Language.ScriptBlockExpressionAst]))) }).Count
                    $property = $rest.Count -eq 1 -and $rest[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                        $rest[0].StringConstantType -eq [System.Management.Automation.Language.StringConstantType]::BareWord -and $script:SfGateRunMethods -notcontains $rest[0].Value.ToLowerInvariant()
                    if (-not ($blocksOnly -or $property)) { $findings.Add("${Where}: ForEach-Object with something other than literal script blocks or one property name ($($cmd.Extent.Text))") }
                    continue
                }
                for ($i = 0; $i -lt $rest.Count; $i++) {
                    $e = $rest[$i]
                    if ($e -is [System.Management.Automation.Language.CommandParameterAst]) {
                        $countParam = ($lower -eq 'select-object' -and $e.ParameterName -in 'First', 'Last', 'Skip', 'SkipLast', 'Index')
                        $arg = $e.Argument
                        if ($null -eq $arg -and $countParam -and $i + 1 -lt $rest.Count) { $i++; continue }
                        if ($null -ne $arg -and -not $countParam -and -not (& $inert $arg)) { $findings.Add("${Where}: $cmdName with an argument that is not a constant or a literal script block ($($cmd.Extent.Text))") }
                        continue
                    }
                    if (-not (& $inert $e)) { $findings.Add("${Where}: $cmdName with an argument that is not a constant or a literal script block ($($cmd.Extent.Text))") }
                }
            }
        }

        foreach ($call in (& $all { param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] })) {
            $member = $call.Member
            if ($member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { $findings.Add("${Where}: a method call whose name is not a constant ($($call.Extent.Text))"); continue }
            $m = $member.Value
            if ($script:SfGateRunMethods -contains $m.ToLowerInvariant()) { $findings.Add("${Where}: calls a method that runs code ($m`: $($call.Extent.Text))"); continue }
            if ($call.Static) {
                $tn = if ($call.Expression -is [System.Management.Automation.Language.TypeExpressionAst]) { & $typeName $call.Expression } else { $null }
                if ($null -eq $tn -or $Types -notcontains $tn) { $findings.Add("${Where}: a static call on the type $tn, which is not on the allow-list ($($call.Extent.Text))"); continue }
                $null = $used.Types.Add($tn)
                continue
            }
            if ($m -in 'ForEach', 'Where') {
                if (@($call.Arguments).Count -ne 1 -or $call.Arguments[0] -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst]) { $findings.Add("${Where}: .$m with something other than one literal script block ($($call.Extent.Text))"); continue }
            }
            if ($Methods -notcontains $m) { $findings.Add("${Where}: calls the method $m, which is not on the allow-list ($($call.Extent.Text))"); continue }
            $null = $used.Methods.Add($m)
        }
        foreach ($mem in (& $all { param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and $n -isnot [System.Management.Automation.Language.InvokeMemberExpressionAst] })) {
            if ($mem.Member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { $findings.Add("${Where}: a member whose name is not a constant ($($mem.Extent.Text))"); continue }
            if ($script:SfGateBlockedMembers -contains $mem.Member.Value.ToLowerInvariant()) { $findings.Add("${Where}: reads the member $($mem.Member.Value) ($($mem.Extent.Text))") }
            if ($mem.Static) {
                $tn = if ($mem.Expression -is [System.Management.Automation.Language.TypeExpressionAst]) { & $typeName $mem.Expression } else { $null }
                if ($null -eq $tn -or $Types -notcontains $tn) { $findings.Add("${Where}: a static member of the type $tn, which is not on the allow-list ($($mem.Extent.Text))") } else { $null = $used.Types.Add($tn) }
            }
        }
        foreach ($var in (& $all { param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] })) {
            if ($var.VariablePath.UserPath -ieq 'ExecutionContext') { $findings.Add("${Where}: reads `$ExecutionContext") }
            if ($var.VariablePath.DriveName -in 'function', 'alias') { $findings.Add("${Where}: uses the $($var.VariablePath.DriveName): drive ($($var.Extent.Text))") }
        }
        if (-not $inBoundary) {
            foreach ($s in (& $all { param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] })) {
                $text = ([string]$s.Value).Trim()
                if ($text -ieq 'PUT' -or (& $isMerge $text)) { $findings.Add("${Where}: the string '$($s.Value)'") }
            }
        }
    }

    $scannedFiles = [System.Collections.Generic.HashSet[string]]::new()
    while ($queue.Count) {
        $name = $queue.Dequeue()
        $fnAst = $defs[$name].Ast
        $file = $defs[$name].File
        & $scanUnit @($fnAst.Body) $file "$file, function $($fnAst.Name)"
        if ($scannedFiles.Add($file)) {
            # The top-level code of the file: everything outside its functions.
            $top = @(foreach ($blk in @($fileAsts[$file].BeginBlock, $fileAsts[$file].ProcessBlock, $fileAsts[$file].EndBlock)) {
                    if ($null -eq $blk) { continue }
                    foreach ($st in $blk.Statements) { if ($st -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $st } }
                })
            if ($top.Count) { & $scanUnit $top $file "$file, top-level code" }
        }
    }
    [pscustomobject]@{ Findings = @($findings | Select-Object -Unique); Reached = @($reached); Used = $used }
}
