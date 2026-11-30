# The gate that the coordinator never makes the merge call (SF-COORDINATOR-
# GUARD-1, review finding: a text match on a few files passed a call through
# a helper, a -Method built from parts and a splatted call).
#
# It reads PowerShell through the PARSER, never as text: comments are not
# code, and a string in a comment cannot trip it. It starts at the functions
# of the root files and follows every command name that the module defines,
# so a helper one or more calls away is read too. In every function it
# reaches it refuses, and FAILS CLOSED on anything it cannot read:
#
#   - a call of a banned command (the merge call, the merge command, or a way
#     to run text as code or to call the web outside the boundary);
#   - a string that IS a banned command name, or PUT: a name kept in a
#     variable and called later;
#   - a call whose command name is not a constant, unless it calls a script
#     block that the same function writes, or a [scriptblock] parameter;
#   - a call of Invoke-SfGitHubRest or Invoke-SfGitHubCall whose -Method is
#     not one constant word of GET, POST, PATCH or DELETE, or that is
#     splatted;
#   - gh called anywhere but the REST boundary (GitHubRest.ps1), which
#     refuses PUT itself (Test-SfGitHubRestCall, GitHubRest.Tests.ps1);
#   - code built at run time and run (re-review): a method call named
#     Invoke, InvokeScript, NewScriptBlock, AddScript and the like, Create on
#     the script block type, a method name that is not a constant, the
#     execution context's InvokeCommand, Invoke-Command and the job cmdlets,
#     ForEach-Object with no script block (ForEach-Object Invoke), a
#     dot-sourced file or value, and a script called by its path.
#
# Dot-sourced, not named *.Tests.ps1, so Pester does not discover it.

function Get-SfMergeCallGateFindings {
    <#
        -Sources: file path (relative, with forward slashes) to its text.
        -RootFiles: the paths whose functions the walk starts from.
        Returns Findings (strings, empty when clean) and Reached (the names
        of the functions the walk read, in lower case).
    #>
    param(
        [Parameter(Mandatory)][hashtable]$Sources,
        [Parameter(Mandatory)][string[]]$RootFiles,
        [string]$BoundaryFile = 'src/SoftwareFactory/Private/external/GitHubRest.ps1'
    )
    $banned = @('invoke-sfgithubmergecall', 'invoke-sfjobmerge', 'invoke-expression', 'iex', 'invoke-restmethod', 'irm',
        'invoke-webrequest', 'iwr', 'curl', 'wget', 'start-process', 'saps', 'new-object', 'invoke-command', 'icm',
        'start-job', 'sajb', 'start-threadjob', 'invoke-item', 'ii', 'add-type', 'import-module', 'ipmo', 'new-module', 'nmo')
    # Methods that run code (a script block, a command, a script text).
    $runMethods = @('invoke', 'invokereturnasis', 'invokewithcontext', 'invokescript', 'newscriptblock', 'addscript',
        'addcommand', 'begininvoke', 'getsteppablepipeline', 'getnewclosure')
    $forEachNames = @('foreach-object', '%', 'foreach')
    $bannedWords = @('invoke-sfgithubmergecall', 'invoke-sfjobmerge', 'put')
    $boundaryCalls = @('invoke-sfgithubrest', 'invoke-sfgithubcall')
    $methods = @('GET', 'POST', 'PATCH', 'DELETE')
    $findings = [System.Collections.Generic.List[string]]::new()
    $defs = @{}
    foreach ($path in $Sources.Keys) {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput([string]$Sources[$path], $path, [ref]$tokens, [ref]$errors)
        if (@($errors).Count) { $findings.Add("${path}: the file does not parse, so the gate cannot read it"); continue }
        foreach ($fn in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
            $defs[$fn.Name.ToLowerInvariant()] = @{ Ast = $fn; File = $path }
        }
    }
    $queue = [System.Collections.Generic.Queue[string]]::new()
    $reached = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($name in $defs.Keys) { if ($RootFiles -contains $defs[$name].File) { $queue.Enqueue($name); $null = $reached.Add($name) } }
    if (-not $queue.Count) { $findings.Add('the root files define no function, so the gate read nothing') }

    while ($queue.Count) {
        $name = $queue.Dequeue()
        $fnAst = $defs[$name].Ast
        $file = $defs[$name].File
        $inBoundary = ($file -ceq $BoundaryFile)
        $where = "$file, function $($fnAst.Name)"
        # The variables of this function that hold a script block it wrote,
        # and its [scriptblock] parameters: a call of one of them runs code
        # this walk already reads.
        $blocks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $notBlocks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($asg in $fnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
            $right = $asg.Right
            # The parser gives "$x = { ... }" as a command expression, and
            # inside a pipeline in some forms: both are read.
            if ($right -is [System.Management.Automation.Language.PipelineAst] -and $right.PipelineElements.Count -eq 1) { $right = $right.PipelineElements[0] }
            $isBlock = $right -is [System.Management.Automation.Language.CommandExpressionAst] -and
                $right.Expression -is [System.Management.Automation.Language.ScriptBlockExpressionAst]
            if ($asg.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
                if ($isBlock) { $null = $blocks.Add($asg.Left.VariablePath.UserPath) } else { $null = $notBlocks.Add($asg.Left.VariablePath.UserPath) }
            }
        }
        # A variable that is ever given anything but a script block is not
        # one: a call of it fails closed.
        foreach ($v in $notBlocks) { $null = $blocks.Remove($v) }
        foreach ($par in $fnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.ParameterAst] }, $true)) {
            if ($par.StaticType -eq [scriptblock]) { $null = $blocks.Add($par.Name.VariablePath.UserPath) }
        }

        foreach ($cmd in $fnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
            if ($cmd.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Dot) {
                $findings.Add("${where}: dot-sources $($cmd.CommandElements[0].Extent.Text)")
                continue
            }
            $cmdName = $cmd.GetCommandName()
            if ($cmdName -and ($cmdName -match '[\\/]' -or $cmdName -match '\.(ps1|psm1|psd1|exe|cmd|bat)$') -and $cmdName -notmatch '^gh(\.exe)?$') {
                $findings.Add("${where}: calls a script by its path ($cmdName)")
                continue
            }
            if (-not $cmdName) {
                $first = $cmd.CommandElements[0]
                $ok = ($first -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) -or
                    ($first -is [System.Management.Automation.Language.VariableExpressionAst] -and $blocks.Contains($first.VariablePath.UserPath))
                if (-not $ok) { $findings.Add("${where}: a call whose command name is not a constant ($($cmd.Extent.Text))") }
                continue
            }
            $lower = $cmdName.ToLowerInvariant()
            if ($banned -contains $lower) { $findings.Add("${where}: calls $cmdName") }
            if ($forEachNames -contains $lower -and -not @($cmd.CommandElements | Select-Object -Skip 1 | Where-Object { $_ -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }).Count) {
                # The real code reads a property this way (ForEach-Object
                # Verdict, Value, Id). That stays allowed only for one constant
                # name that is not a method that runs code; anything else, such
                # as ForEach-Object Invoke or a name from a variable, fails closed.
                $memberArg = $null
                $rest = @($cmd.CommandElements | Select-Object -Skip 1)
                for ($i = 0; $i -lt $rest.Count; $i++) {
                    $e = $rest[$i]
                    if ($e -is [System.Management.Automation.Language.CommandParameterAst]) {
                        if ($e.ParameterName -like 'M*') { $memberArg = if ($null -ne $e.Argument) { $e.Argument } elseif ($i + 1 -lt $rest.Count) { $rest[$i + 1] } else { $null }; break }
                        continue
                    }
                    $memberArg = $e
                    break
                }
                $safeMember = $memberArg -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $runMethods -notcontains $memberArg.Value.ToLowerInvariant()
                if (-not $safeMember) { $findings.Add("${where}: ForEach-Object with no script block ($($cmd.Extent.Text))") }
            }
            if (($lower -eq 'gh' -or $lower -eq 'gh.exe') -and -not $inBoundary) { $findings.Add("${where}: calls gh outside the REST boundary") }
            if ($boundaryCalls -contains $lower -and -not $inBoundary) {
                if (@($cmd.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count) {
                    $findings.Add("${where}: a splatted call of $cmdName")
                    continue
                }
                $value = $null
                $elements = $cmd.CommandElements
                for ($i = 1; $i -lt $elements.Count; $i++) {
                    $e = $elements[$i]
                    if ($e -is [System.Management.Automation.Language.CommandParameterAst] -and $e.ParameterName -eq 'Method') {
                        $value = if ($null -ne $e.Argument) { $e.Argument } elseif ($i + 1 -lt $elements.Count) { $elements[$i + 1] } else { $null }
                    }
                }
                $constant = $value -is [System.Management.Automation.Language.StringConstantExpressionAst]
                if (-not $constant -or $methods -cnotcontains $value.Value) {
                    $shown = if ($null -eq $value) { 'no -Method' } else { $value.Extent.Text }
                    $findings.Add("${where}: a call of $cmdName whose -Method is not one constant GET, POST, PATCH or DELETE ($shown)")
                }
            }
            if ($defs.ContainsKey($lower) -and $reached.Add($lower)) { $queue.Enqueue($lower) }
        }

        foreach ($call in $fnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
            $member = $call.Member
            if ($member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
                $findings.Add("${where}: a method call whose name is not a constant ($($call.Extent.Text))")
                continue
            }
            $m = $member.Value.ToLowerInvariant()
            if ($runMethods -contains $m) { $findings.Add("${where}: runs code built at run time ($($member.Value): $($call.Extent.Text))") }
            if ($m -eq 'create' -and $call.Expression -is [System.Management.Automation.Language.TypeExpressionAst] -and $call.Expression.TypeName.FullName -match '(?i)(^|\.)(scriptblock|powershell)$') {
                $findings.Add("${where}: runs code built at run time (Create: $($call.Extent.Text))")
            }
        }
        foreach ($mem in $fnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and $n -isnot [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
            if ($mem.Member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { $findings.Add("${where}: a member whose name is not a constant ($($mem.Extent.Text))"); continue }
            if ($mem.Member.Value -ieq 'InvokeCommand') { $findings.Add("${where}: reads the execution context's InvokeCommand ($($mem.Extent.Text))") }
        }
        foreach ($var in $fnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
            if ($var.VariablePath.UserPath -ieq 'ExecutionContext') { $findings.Add("${where}: reads `$ExecutionContext") }
        }

        if (-not $inBoundary) {
            foreach ($s in $fnAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true)) {
                $text = ([string]$s.Value).Trim().ToLowerInvariant()
                if ($bannedWords -contains $text) { $findings.Add("${where}: the string '$($s.Value)'") }
            }
        }
    }
    [pscustomobject]@{ Findings = @($findings | Select-Object -Unique); Reached = @($reached) }
}
