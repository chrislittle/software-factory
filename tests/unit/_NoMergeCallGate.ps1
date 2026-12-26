# The gate that the coordinator never makes the merge call (SF-COORDINATOR-
# GUARD-1).
#
# SCOPE. This is a static check of the coordinator's source. It catches a
# plain or accidental merge call and the known ways to run code built at run
# time. It cannot prove that hostile code never merges: PowerShell has too
# many ways to run code. The controls that hold against hostile code are the
# independent review of each change, the merge identity, and the guard at
# the merge command.
#
# Three reviews broke earlier versions (a deny-list, then an allow-list of
# names only). So it is an ALLOW-LIST of names AND of argument kinds, and it
# FAILS CLOSED. It reads PowerShell through the PARSER, never as text:
# comments are not code. It starts at the functions of the root files and
# follows every module function they call. For every function it reaches,
# and for the top-level code of every file that holds one, it allows only:
#
#   1. Commands with a bare constant name that are a module function that is
#      not a merge function (an explicit list and a name pattern), a built-in
#      cmdlet on $script:SfGateCmdletParams, or gh in one of the two boundary functions (rule 7).
#      Each cmdlet takes only the parameters on its list; '(positional)' on
#      the list lets it take positional arguments.
#   2. Script-block cmdlets (ForEach-Object, Where-Object, Sort-Object,
#      Select-Object, Group-Object, Measure-Object): constants, literal
#      script blocks, and literal tables and lists of those. A variable may go
#      only to the count parameters of Select-Object. ForEach-Object takes
#      literal script blocks, or one property name that is not blocked.
#   3. An & or . call only of a literal script block, or of a variable that
#      the same function assigns exactly once, from a literal script block,
#      as a direct statement of a block that also holds the call, before the
#      call, and never writes in any other way (no parameter, loop variable,
#      [ref], ++, scope prefix or second write). A
#      [scriptblock] parameter of such a literal block may be called inside
#      it only when every call of the block in the function passes a literal
#      script block in that place (the $try pattern of MergeProofGitHub.ps1).
#   4. Instance methods on $script:SfGateMethods and static calls on
#      $script:SfGateStaticCalls (type and method), never a method that runs
#      code (Invoke*, Create, AddScript, Start and the rest). A method that
#      has an overload with a delegate parameter (found by reflection) takes
#      only constants, casts to a plain value type, and variables on
#      $script:SfGateDelegateArgs: a script block becomes a delegate.
#      ForEach and Where take only one literal script block.
#   5. Static member reads on $script:SfGateTypes.
#   6. No member read, ForEach-Object property, or string that names
#      ScriptBlock, Module, SessionState, InvokeCommand, ExecutionContext,
#      ExportedFunctions, ExportedCommands or MyCommand; no member name that
#      is not a constant; no $MyInvocation, $PSCmdlet, $ExecutionContext,
#      $Host or $args; no variable on the function: or alias: drive, and no
#      constant string that names one; no switch clause that is not a
#      constant or a literal script block; no [T]$x cast to a delegate type
#      or to [scriptblock]. SF-GATE-LIMITS-1 lists what is not checked.
#   7. Invoke-SfGitHubRest and Invoke-SfGitHubCall only with one constant
#      -Method of GET, POST, PATCH or DELETE, never splatted. Only those two
#      functions of GitHubRest.ps1, by name, are exempt from the rules on
#      -Method, gh and strings: Invoke-SfGitHubRest refuses PUT itself
#      (GitHubRest.Tests.ps1), and Invoke-SfGitHubCall sends the merge call
#      (PUT), so every call of it outside the two is checked. Every other
#      function of that file is read by every rule.
#   8. No string that is a merge function's name, or PUT.
#   9. The right side of -replace and -split only constants, expandable
#      strings, plain casts and listed variables: each runs a script block
#      given there.
#
# Every allow-list entry must be used by the code the gate reads
# (CoordinatorNoMerge.Tests.ps1), so a list holds no spare entry.
#
# WHAT THIS DOES NOT PROVE (besides the scope above): what GitHub does with
# an allowed call (the boundary refuses a POST that is not on its list, a
# POST that merges too: Get-SfGitHubWriteShape, SF-REST-POST-PATHS-1); code
# outside the module; and that System.IO.File writes only where the code
# means to: the REST boundary writes a temporary body file with
# File.WriteAllText, so a path built from text could write a module file.
#
# Dot-sourced, not named *.Tests.ps1, so Pester does not discover it.

# The built-in cmdlets the coordinator uses today, each with the parameters
# it uses. No alias is a key.
$script:SfGateCmdletParams = @{
    'Add-Member'       = @('NotePropertyName', 'NotePropertyValue')
    'ConvertFrom-Json' = @('AsHashtable', 'Depth', 'ErrorAction', 'InputObject', 'NoEnumerate')
    'ConvertTo-Json'   = @('Compress', 'Depth', 'EscapeHandling', 'InputObject')
    'ForEach-Object'   = @('(positional)')
    'Group-Object'     = @()
    'Join-Path'        = @('(positional)')
    'Measure-Object'   = @('Maximum', 'Property')
    'Remove-Item'      = @('Force', 'LiteralPath')
    'Select-Object'    = @('First', 'Last')
    'Sort-Object'      = @('(positional)', 'CaseSensitive', 'Unique')
    'Start-Sleep'      = @('Milliseconds', 'Seconds')
    'Test-Json'        = @('ErrorAction', 'ErrorVariable', 'Json', 'Schema')
    'Test-Path'        = @('LiteralPath')
    'Where-Object'     = @('(positional)', 'gt')
}
# The instance methods the coordinator calls today.
$script:SfGateMethods = @('Add', 'AddSeconds', 'Append', 'Clone', 'Contains', 'ContainsKey', 'Dispose', 'EndsWith', 'EnumerateArray', 'EnumerateObject',
    'GetString', 'GetType', 'IndexOf', 'IndexOfAny', 'Insert', 'Pop', 'Push', 'Replace', 'Split', 'StartsWith', 'Substring', 'ToArray',
    'ToLowerInvariant', 'ToString', 'ToUniversalTime', 'ToUnixTimeSeconds', 'ToUpperInvariant', 'Trim', 'TrimEnd', 'TrimStart')
# The static calls the coordinator makes today, as <type>::<method>.
$script:SfGateStaticCalls = @('System.Collections.Generic.HashSet`1::new', 'System.Collections.Generic.List`1::new', 'System.Collections.Generic.Stack`1::new',
    'System.Convert::FromBase64String', 'System.DateTime::SpecifyKind', 'System.DateTime::TryParse', 'System.DateTimeOffset::new', 'System.DateTimeOffset::TryParse',
    'System.Guid::NewGuid', 'System.Int32::TryParse', 'System.Int64::TryParse', 'System.IO.File::ReadAllText', 'System.IO.File::WriteAllText',
    'System.IO.Path::GetFullPath', 'System.IO.Path::GetTempPath', 'System.Math::Ceiling', 'System.Math::Floor', 'System.Math::Max', 'System.Math::Min',
    'System.Math::Pow', 'System.Math::Truncate', 'System.String::IsNullOrWhiteSpace', 'System.Text.Json.JsonDocument::Parse',
    'System.Text.RegularExpressions.Regex::Escape', 'System.Text.RegularExpressions.Regex::IsMatch', 'System.Text.RegularExpressions.Regex::Match',
    'System.Text.RegularExpressions.Regex::Matches', 'System.Text.StringBuilder::new', 'System.Text.UTF8Encoding::new', 'System.Uri::EscapeDataString')
# The .NET types whose static members the coordinator reads today.
$script:SfGateTypes = @('System.DateTime', 'System.DateTimeKind', 'System.DateTimeOffset', 'System.Globalization.CultureInfo',
    'System.Globalization.DateTimeStyles', 'System.Globalization.NumberStyles', 'System.Int32', 'System.Int64', 'System.StringComparer',
    'System.StringComparison', 'System.Text.Encoding', 'System.Text.Json.JsonValueKind', 'System.Text.RegularExpressions.RegexOptions')
# The variables the coordinator passes today to a method that has a
# delegate overload.
$script:SfGateDelegateArgs = @()
# Methods that run code: never allowed, on any object.
$script:SfGateRunMethods = @('invoke', 'invokereturnasis', 'invokewithcontext', 'invokescript', 'newscriptblock', 'addscript',
    'addcommand', 'addstatement', 'begininvoke', 'getsteppablepipeline', 'getnewclosure', 'create', 'start', 'invokecommand')
# Names that hand back code or the engine, as a member, a property name or a string.
$script:SfGateBlockedMembers = @('scriptblock', 'invokecommand', 'module', 'sessionstate', 'executioncontext', 'exportedfunctions',
    'exportedcommands', 'mycommand')
$script:SfGateBlockedVariables = @('myinvocation', 'pscmdlet', 'executioncontext', 'args', 'host')
# The merge functions: an explicit list, and a name pattern for new ones.
$script:SfGateMergeFunctions = @('invoke-sfgithubmergecall', 'invoke-sfjobmerge')
$script:SfGateMergePattern = '(?i)^(Invoke|Start|Submit|Complete|Send)-Sf\w*Merge\w*$'
$script:SfGateScriptBlockCmdlets = @('foreach-object', 'where-object', 'sort-object', 'select-object', 'group-object', 'measure-object')
# The types whose instance methods the delegate rule reads by reflection:
# the objects the coordinator calls methods on.
$script:SfGateInstanceTypes = @([string], [System.Text.StringBuilder], [System.Collections.Generic.List[object]], [System.Collections.Generic.HashSet[string]],
    [System.Collections.Generic.Stack[object]], [System.Collections.Hashtable], [System.Collections.Specialized.OrderedDictionary],
    [System.Collections.Generic.Dictionary[string, object]], [System.Text.Json.JsonElement], [System.Text.Json.JsonDocument],
    [System.Text.RegularExpressions.Regex], [datetime], [datetimeoffset], [object[]], [System.Array], [System.Text.UTF8Encoding])

$script:SfGateDelegateNames = [System.Collections.Generic.Dictionary[type, string[]]]::new()
function Get-SfGateDelegateMethods {
    <#
        The method names, of the instance types above and of the listed
        static types, that have an overload with a delegate parameter.
        Reflection decides, not a list kept by hand.
    #>
    param([string[]]$StaticTypes = @())
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $types = [System.Collections.Generic.List[type]]::new()
    foreach ($t in $script:SfGateInstanceTypes) { $types.Add($t) }
    foreach ($n in $StaticTypes) { $t = $n -as [type]; if ($null -ne $t) { $types.Add($t) } }
    # A type is asked one time in a process: its methods never change, and the
    # same question for each planted text was 4 of 10 seconds (SF-CI-FAST-1).
    foreach ($t in $types) {
        if (-not $script:SfGateDelegateNames.ContainsKey($t)) {
            $script:SfGateDelegateNames[$t] = @(foreach ($m in $t.GetMethods()) {
                    if (@($m.GetParameters() | Where-Object { [Delegate].IsAssignableFrom($_.ParameterType) }).Count) { $m.Name }
                })
        }
        foreach ($name in $script:SfGateDelegateNames[$t]) { $null = $names.Add($name) }
    }
    # The comma keeps an empty set a set: a function gives back nothing for it otherwise.
    , $names
}

function Get-SfMergeCallGateFindings {
    <#
        -Sources: file path (relative, with forward slashes) to its text.
        -RootFiles: the paths whose functions the walk starts from.
        Returns Findings (strings, empty when clean), Reached (the function
        names the walk read, in lower case), and Used (what the code it read
        uses of each allow-list).
    #>
    param(
        [Parameter(Mandatory)][hashtable]$Sources,
        [Parameter(Mandatory)][string[]]$RootFiles,
        [string]$BoundaryFile = 'src/SoftwareFactory/Private/external/GitHubRest.ps1',
        [hashtable]$CmdletParams = $script:SfGateCmdletParams,
        [AllowEmptyCollection()][string[]]$Methods = $script:SfGateMethods,
        [AllowEmptyCollection()][string[]]$StaticCalls = $script:SfGateStaticCalls,
        [AllowEmptyCollection()][string[]]$Types = $script:SfGateTypes,
        [AllowEmptyCollection()][string[]]$DelegateArgs = $script:SfGateDelegateArgs
    )
    $ci = [System.StringComparer]::OrdinalIgnoreCase
    $findings = [System.Collections.Generic.List[string]]::new()
    $used = @{ Params = @{}; Cmdlets = [System.Collections.Generic.HashSet[string]]::new($ci); Methods = [System.Collections.Generic.HashSet[string]]::new($ci); StaticCalls = [System.Collections.Generic.HashSet[string]]::new($ci)
        Types = [System.Collections.Generic.HashSet[string]]::new($ci); DelegateArgs = [System.Collections.Generic.HashSet[string]]::new($ci) }
    $delegateMethods = Get-SfGateDelegateMethods -StaticTypes @($StaticCalls | ForEach-Object { ($_ -split '::')[0] } | Sort-Object -Unique)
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
    $isBlocked = { param($name) $script:SfGateBlockedMembers -contains ([string]$name).Trim().ToLowerInvariant() }
    $typeName = {
        param($typeAst)
        $t = $null
        try { $t = $typeAst.TypeName.GetReflectionType() } catch { $t = $null }
        # A generic type is named by its definition (List`1).
        if ($null -ne $t -and $t.IsGenericType) { return $t.GetGenericTypeDefinition().FullName }
        if ($null -ne $t) { $t.FullName } else { $typeAst.TypeName.FullName }
    }
    $useParam = { param($cmdlet, $p) if (-not $used.Params.ContainsKey($cmdlet)) { $used.Params[$cmdlet] = [System.Collections.Generic.HashSet[string]]::new($ci) }; $null = $used.Params[$cmdlet].Add($p) }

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

    # One unit of code: a function body, or the top-level code of a file.
    $scanUnit = {
        param([object[]]$Nodes, [string]$File, [string]$Where, [object]$Body, [bool]$Exempt)
        # Only the two boundary functions, by name, are exempt (re-review 5):
        # any other function of that file, and its top-level code, is read
        # by every rule.
        $inBoundary = $Exempt
        $all = { param($pred) foreach ($n in $Nodes) { $n.FindAll($pred, $true) } }

        # ---- the variables a call through & or . may name (rule 3) ----
        $writes = @{}
        $addWrite = { param($vn, $kind) $k = $vn.ToLowerInvariant(); if (-not $writes.ContainsKey($k)) { $writes[$k] = [System.Collections.Generic.List[object]]::new() }; $writes[$k].Add($kind) }
        foreach ($asg in (& $all { param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] })) {
            foreach ($v in $asg.Left.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
                $right = $asg.Right
                if ($right -is [System.Management.Automation.Language.PipelineAst] -and $right.PipelineElements.Count -eq 1) { $right = $right.PipelineElements[0] }
                $isBlock = $asg.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $asg.Operator -eq [System.Management.Automation.Language.TokenKind]::Equals -and
                    $right -is [System.Management.Automation.Language.CommandExpressionAst] -and $right.Expression -is [System.Management.Automation.Language.ScriptBlockExpressionAst]
                # A direct statement of a block (the function's body, or a
                # block inside it): the block that holds the call is checked
                # at the call.
                $topLevel = $asg.Parent -is [System.Management.Automation.Language.NamedBlockAst] -or $asg.Parent -is [System.Management.Automation.Language.StatementBlockAst]
                $scoped = $v.VariablePath.IsScript -or $v.VariablePath.IsGlobal -or $v.VariablePath.IsPrivate -or $v.VariablePath.DriveName
                & $addWrite $v.VariablePath.UserPath ([pscustomobject]@{ Block = ($isBlock -and $topLevel -and -not $scoped); Ast = $asg; Literal = $right })
            }
        }
        foreach ($fe in (& $all { param($n) $n -is [System.Management.Automation.Language.ForEachStatementAst] })) { & $addWrite $fe.Variable.VariablePath.UserPath ([pscustomobject]@{ Block = $false }) }
        foreach ($par in (& $all { param($n) $n -is [System.Management.Automation.Language.ParameterAst] })) { & $addWrite $par.Name.VariablePath.UserPath ([pscustomobject]@{ Block = $false; Param = $par }) }
        foreach ($cv in (& $all { param($n) $n -is [System.Management.Automation.Language.ConvertExpressionAst] -and $n.Type.TypeName.Name -ieq 'ref' })) {
            foreach ($v in $cv.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) { & $addWrite $v.VariablePath.UserPath ([pscustomobject]@{ Block = $false }) }
        }
        foreach ($un in (& $all { param($n) $n -is [System.Management.Automation.Language.UnaryExpressionAst] -and $n.TokenKind -in 'PlusPlus', 'MinusMinus', 'PostfixPlusPlus', 'PostfixMinusMinus' })) {
            if ($un.Child -is [System.Management.Automation.Language.VariableExpressionAst]) { & $addWrite $un.Child.VariablePath.UserPath ([pscustomobject]@{ Block = $false }) }
        }
        # A variable named by a call: one write, a literal block at the top
        # level, before the call. Returns the block literal, or $null.
        $blockOf = {
            param($varAst, $callAst)
            if ($varAst.VariablePath.IsScript -or $varAst.VariablePath.IsGlobal -or $varAst.VariablePath.IsPrivate -or $varAst.VariablePath.DriveName) { return $null }
            $k = $varAst.VariablePath.UserPath.ToLowerInvariant()
            if (-not $writes.ContainsKey($k) -or $writes[$k].Count -ne 1) { return $null }
            $w = $writes[$k][0]
            if (-not $w.Block -or $w.Ast.Extent.StartOffset -ge $callAst.Extent.StartOffset) { return $null }
            # The block that holds the assignment must hold the call: an
            # assignment in a branch the call is outside of does not count.
            $blk = $w.Ast.Parent.Extent
            if (-not ($callAst.Extent.StartOffset -ge $blk.StartOffset -and $callAst.Extent.EndOffset -le $blk.EndOffset)) { return $null }
            $w.Literal.Expression
        }
        # The [scriptblock] parameter exception of rule 3.
        $paramCallOk = {
            param($varAst)
            $k = $varAst.VariablePath.UserPath.ToLowerInvariant()
            if (-not $writes.ContainsKey($k) -or $writes[$k].Count -ne 1 -or $null -eq $writes[$k][0].Param) { return $false }
            $par = $writes[$k][0].Param
            if ($par.StaticType -ne [scriptblock]) { return $false }
            $paramBlock = $par.Parent
            $sbAst = $paramBlock.Parent
            $literal = $sbAst.Parent
            # The call must be inside that literal block.
            if (-not ($varAst.Extent.StartOffset -gt $literal.Extent.StartOffset -and $varAst.Extent.EndOffset -le $literal.Extent.EndOffset)) { return $false }
            # The literal must be the one top-level assignment of a variable,
            $holder = @($writes.Keys | Where-Object { $writes[$_].Count -eq 1 -and $writes[$_][0].Block -and $writes[$_][0].Literal.Expression -eq $literal })
            if ($holder.Count -ne 1) { return $false }
            $position = [array]::IndexOf(@($paramBlock.Parameters), $par)
            # and every call of that variable must pass a literal block there.
            $calls = @(& $all { param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.CommandElements[0] -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.CommandElements[0].VariablePath.UserPath -ieq $holder[0] })
            if (-not $calls.Count) { return $false }
            foreach ($c in $calls) {
                $args2 = @($c.CommandElements | Select-Object -Skip 1)
                if (@($args2 | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] }).Count) { return $false }
                if ($position -ge $args2.Count -or $args2[$position] -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst]) { return $false }
            }
            $true
        }

        $inert = $null
        $inert = {
            param($e)
            if ($e -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $e -is [System.Management.Automation.Language.ConstantExpressionAst] -or $e -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) { return $true }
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
                $ok = ($first -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) -or
                    ($first -is [System.Management.Automation.Language.VariableExpressionAst] -and ($null -ne (& $blockOf $first $cmd) -or (& $paramCallOk $first))) -or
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
            $isCmdlet = $false
            if ($defs.ContainsKey($lower)) {
                if (& $isMerge $cmdName) { $findings.Add("${Where}: calls the merge function $cmdName"); continue }
                if ($reached.Add($lower)) { $queue.Enqueue($lower) }
            }
            elseif ($lower -eq 'gh' -and $inBoundary) { }
            elseif ($lower -eq 'gh') { $findings.Add("${Where}: calls gh outside the REST boundary"); continue }
            elseif (& $isMerge $cmdName) { $findings.Add("${Where}: calls the merge function $cmdName"); continue }
            elseif ($CmdletParams.ContainsKey($cmdName)) { $isCmdlet = $true; $null = $used.Cmdlets.Add($cmdName) }
            else { $findings.Add("${Where}: calls $cmdName, which is not a module function or a built-in cmdlet on the allow-list"); continue }

            $rest = @($cmd.CommandElements | Select-Object -Skip 1)
            if (@($rest | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count) {
                $findings.Add("${Where}: a splatted call of $cmdName")
                continue
            }
            if ($isCmdlet) {
                # Each cmdlet takes only the parameters on its list (rule 1).
                $key = @($CmdletParams.Keys | Where-Object { $_ -ieq $cmdName })[0]
                $allowed = @($CmdletParams[$key])
                $expectArg = $false
                foreach ($e in $rest) {
                    if ($e -is [System.Management.Automation.Language.CommandParameterAst]) {
                        if ($allowed -notcontains $e.ParameterName) { $findings.Add("${Where}: $cmdName with the parameter -$($e.ParameterName), which is not on its allow-list") } else { & $useParam $key $e.ParameterName }
                        # A parameter given a value after a space takes the
                        # next element; a switch takes none (read from the
                        # cmdlet's own metadata).
                        $meta = $null
                        $info = Get-Command -Name $key -CommandType Cmdlet -ErrorAction SilentlyContinue
                        if ($null -ne $info -and $info.Parameters.ContainsKey($e.ParameterName)) { $meta = $info.Parameters[$e.ParameterName] }
                        $isSwitch = $null -ne $meta -and $meta.SwitchParameter
                        $expectArg = ($null -eq $e.Argument) -and -not $isSwitch
                        continue
                    }
                    if ($expectArg) { $expectArg = $false; continue }
                    if ($allowed -notcontains '(positional)') { $findings.Add("${Where}: $cmdName with a positional argument, which its allow-list does not take ($($e.Extent.Text))") } else { & $useParam $key '(positional)' }
                }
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
                        $rest[0].StringConstantType -eq [System.Management.Automation.Language.StringConstantType]::BareWord -and
                        $script:SfGateRunMethods -notcontains $rest[0].Value.ToLowerInvariant() -and -not (& $isBlocked $rest[0].Value)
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

        # A value that cannot be a delegate: a constant, or a cast to a plain
        # value type.
        $plainArg = {
            param($a)
            if ($a -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $a -is [System.Management.Automation.Language.ConstantExpressionAst]) { return $true }
            if ($a -is [System.Management.Automation.Language.ConvertExpressionAst] -and $a.Type.TypeName.Name -in 'string', 'int', 'long', 'char', 'bool', 'double') { return $true }
            if ($a -is [System.Management.Automation.Language.VariableExpressionAst] -and $DelegateArgs -contains $a.VariablePath.UserPath) { $null = $used.DelegateArgs.Add($a.VariablePath.UserPath); return $true }
            $false
        }
        foreach ($call in (& $all { param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] })) {
            $member = $call.Member
            if ($member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { $findings.Add("${Where}: a method call whose name is not a constant ($($call.Extent.Text))"); continue }
            $m = $member.Value
            if ($script:SfGateRunMethods -contains $m.ToLowerInvariant()) { $findings.Add("${Where}: calls a method that runs code ($m`: $($call.Extent.Text))"); continue }
            if ($delegateMethods.Contains($m)) {
                foreach ($a in @($call.Arguments)) {
                    if (-not (& $plainArg $a)) { $findings.Add("${Where}: the method $m has a delegate overload, and an argument is not a constant, a plain cast or a listed variable ($($a.Extent.Text))") }
                }
            }
            if ($call.Static) {
                $tn = if ($call.Expression -is [System.Management.Automation.Language.TypeExpressionAst]) { & $typeName $call.Expression } else { $null }
                $pair = "${tn}::$m"
                if ($null -eq $tn -or $StaticCalls -notcontains $pair) { $findings.Add("${Where}: a static call $pair, which is not on the allow-list ($($call.Extent.Text))"); continue }
                $null = $used.StaticCalls.Add($pair)
                continue
            }
            if ($m -in 'ForEach', 'Where') {
                if (@($call.Arguments).Count -ne 1 -or $call.Arguments[0] -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst]) { $findings.Add("${Where}: .$m with something other than one literal script block ($($call.Extent.Text))"); continue }
            }
            if ($Methods -notcontains $m) { $findings.Add("${Where}: calls the method $m, which is not on the allow-list ($($call.Extent.Text))"); continue }
            $null = $used.Methods.Add($m)
        }
        # -replace runs a script block given as its replacement, and -split
        # runs a script block given as its separator (PowerShell 6 and
        # later): their right side takes only constants, expandable strings
        # and plain casts.
        foreach ($bin in (& $all { param($n) $n -is [System.Management.Automation.Language.BinaryExpressionAst] -and $n.Operator -in 'Ireplace', 'Creplace', 'Isplit', 'Csplit' })) {
            $parts = if ($bin.Right -is [System.Management.Automation.Language.ArrayLiteralAst]) { @($bin.Right.Elements) } else { @($bin.Right) }
            foreach ($p in $parts) {
                if (-not ((& $plainArg $p) -or $p -is [System.Management.Automation.Language.ExpandableStringExpressionAst])) { $findings.Add("${Where}: the right side of $($bin.ErrorPosition.Text) is not a constant, a string or a plain cast ($($bin.Extent.Text))") }
            }
        }
        # A switch clause runs a script block held in a variable (re-review 5).
        foreach ($sw in (& $all { param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] })) {
            foreach ($clause in $sw.Clauses) {
                $cond = $clause.Item1
                if (-not ($cond -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $cond -is [System.Management.Automation.Language.ConstantExpressionAst] -or $cond -is [System.Management.Automation.Language.ScriptBlockExpressionAst])) {
                    $findings.Add("${Where}: a switch clause that is not a constant or a literal script block ($($cond.Extent.Text))")
                }
            }
        }
        # A cast to a delegate or a script block makes code from a value.
        foreach ($cv in (& $all { param($n) $n -is [System.Management.Automation.Language.ConvertExpressionAst] })) {
            $ct = $null
            try { $ct = $cv.Type.TypeName.GetReflectionType() } catch { $ct = $null }
            if ($null -ne $ct -and ([Delegate].IsAssignableFrom($ct) -or $ct -eq [scriptblock])) { $findings.Add("${Where}: a cast to a delegate or script block type ($($cv.Extent.Text))") }
        }
        foreach ($mem in (& $all { param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and $n -isnot [System.Management.Automation.Language.InvokeMemberExpressionAst] })) {
            if ($mem.Member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { $findings.Add("${Where}: a member whose name is not a constant ($($mem.Extent.Text))"); continue }
            if (& $isBlocked $mem.Member.Value) { $findings.Add("${Where}: reads the member $($mem.Member.Value) ($($mem.Extent.Text))") }
            if ($mem.Static) {
                $tn = if ($mem.Expression -is [System.Management.Automation.Language.TypeExpressionAst]) { & $typeName $mem.Expression } else { $null }
                if ($null -eq $tn -or $Types -notcontains $tn) { $findings.Add("${Where}: a static member of the type $tn, which is not on the allow-list ($($mem.Extent.Text))") } else { $null = $used.Types.Add($tn) }
            }
        }
        foreach ($var in (& $all { param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] })) {
            if ($script:SfGateBlockedVariables -contains $var.VariablePath.UserPath.ToLowerInvariant()) { $findings.Add("${Where}: uses the automatic variable `$$($var.VariablePath.UserPath)") }
            if ($var.VariablePath.DriveName -in 'function', 'alias') { $findings.Add("${Where}: uses the $($var.VariablePath.DriveName): drive ($($var.Extent.Text))") }
        }
        foreach ($s in (& $all { param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] })) {
            $text = ([string]$s.Value).Trim()
            if (& $isBlocked $text) { $findings.Add("${Where}: the string '$($s.Value)' names a member that hands back code") }
            if ($text -match '(?i)^(function|alias):') { $findings.Add("${Where}: the string '$($s.Value)' names the $($Matches[1].ToLowerInvariant()): drive") }
            if (-not $inBoundary -and ($text -ieq 'PUT' -or (& $isMerge $text))) { $findings.Add("${Where}: the string '$($s.Value)'") }
        }
    }

    $scannedFiles = [System.Collections.Generic.HashSet[string]]::new()
    while ($queue.Count) {
        $name = $queue.Dequeue()
        $fnAst = $defs[$name].Ast
        $file = $defs[$name].File
        $exempt = ($file -ceq $BoundaryFile) -and ($fnAst.Name -ceq 'Invoke-SfGitHubRest' -or $fnAst.Name -ceq 'Invoke-SfGitHubCall')
        & $scanUnit @($fnAst.Body) $file "$file, function $($fnAst.Name)" $fnAst.Body $exempt
        if ($scannedFiles.Add($file)) {
            # The top-level code of the file: everything outside its functions.
            $top = @(foreach ($blk in @($fileAsts[$file].BeginBlock, $fileAsts[$file].ProcessBlock, $fileAsts[$file].EndBlock)) {
                    if ($null -eq $blk) { continue }
                    foreach ($st in $blk.Statements) { if ($st -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $st } }
                })
            if ($top.Count) { & $scanUnit $top $file "$file, top-level code" $fileAsts[$file] $false }
        }
    }
    [pscustomobject]@{ Findings = @($findings | Select-Object -Unique); Reached = @($reached); Used = $used }
}
