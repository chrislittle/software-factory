#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# CLAUDE.md hard rule 2: every external call the product makes lives in
# src/SoftwareFactory/Private/external/ (PowerShell) or src/app/external/ (the
# app). A call anywhere else in src/ cannot be mocked, so its test either
# reaches the real service or does not exist.
#
# The code is read as CODE: PowerShell through the parser (a call named in a
# comment or a string is not a call), JavaScript through Get-SfCodeOnly.
#
# A PROCESS STARTED THROUGH .NET (SF-BOUNDARY-PROCESS-SCAN-1). Each use of
# System.Diagnostics.Process or ProcessStartInfo counts, whatever program it
# names. The other choice was to count a blocked program name only. The name
# can come from a variable, a hashtable or a FileName set later, so that choice
# passes what it cannot read, with no word about it. No file outside the
# boundary folders used one of the two types on 2026-12-24.
#
# A COMMAND NAMED THROUGH A VARIABLE (& $tool, . $tool). The call counts unless
# the code shows that it runs a script block. src/ calls script blocks this way
# in several hundred places, so a refusal of each one is not possible. The scan
# leaves alone only:
#   - a literal script block, whose own code the scan reads;
#   - a variable with one write in its function: a literal script block, before
#     the call, in a block that holds the call;
#   - a [scriptblock] parameter that nothing writes again (PowerShell refuses to
#     convert a string to a script block);
#   - & (Get-Module <name>) { ... }, a literal script block that runs in a module;
#   - the one line of the module loader that loads each file of the module.
# All other forms count: a member, a value in brackets, a string with a variable
# in it. Some of these findings are false alarms. That is the safe direction: a
# person reads the finding, and no call passes unseen.
#
# OTHER WAYS TO START A PROGRAM. Start-Process counts when its -FilePath is
# not plain text, and New-Object when its type is not, by any name or place that
# PowerShell reads as that parameter. A splatted table counts. Each
# Invoke-Expression counts, because the scan does not read code inside text.
# Each call of a program or a cmdlet that starts another program counts too
# (env, sudo, xargs, cmd, sh, Invoke-Item and the rest of $starters).
#
# WHAT THIS CANNOT SEE. Review catches these (review-traps, "a static AST
# gate"), and SF-BOUNDARY-INDIRECT-CALLS-1 is the item for them:
#   - a script block made from text ([scriptblock]::Create, InvokeScript,
#     AddScript), and C# code in Add-Type;
#   - pwsh -c (SF-GATES-2), and a program that starts another one and is not in
#     $starters;
#   - an alias that the code makes for a blocked command, and a blocked command
#     with a module name or a Windows folder in front of it;
#   - a type found by reflection, by a name that the code builds, or by its
#     short name in a string, and the Process that Get-Process gives back;
#   - a variable that a command writes by its name (Set-Variable run,
#     Set-Item variable:run, -OutVariable run);
#   - a script block that a function gives back and that calls & $run: it runs
#     later, where $run can be a variable of the caller;
#   - the verb of git when it is a run-time value (git $verb).
#
# While src/ is empty the repository check passes because there is nothing to
# read, so the scanner is first proven on files planted in TestDrive: it must
# find each kind of call, and must leave the boundary folders, comments and
# strings alone.
BeforeAll {
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))

    function Get-SfVariableWrite {
        <#
            The code that writes each variable of a function or a file, as a
            table from the name to a list. A name is read without its scope:
            $local:x is $x.
        #>
        param([Parameter(Mandatory)][System.Management.Automation.Language.Ast]$Owner)
        $writes = @{}
        foreach ($variable in $Owner.FindAll({ $args[0] -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
            for ($child = $variable; $child.Parent; $child = $child.Parent) {
                $parent = $child.Parent
                if (($parent -is [System.Management.Automation.Language.AssignmentStatementAst] -and $parent.Left -eq $child) -or
                    ($parent -is [System.Management.Automation.Language.ParameterAst] -and $parent.Name -eq $child) -or
                    ($parent -is [System.Management.Automation.Language.ForEachStatementAst] -and $parent.Variable -eq $child) -or
                    ($parent -is [System.Management.Automation.Language.ConvertExpressionAst] -and $parent.Type.TypeName.FullName -match '(^|\.)(ref|psreference)$')) {
                    $key = $variable.VariablePath.UserPath -replace '^(local|private|script|global|variable):'
                    if (-not $writes.ContainsKey($key)) { $writes[$key] = [System.Collections.Generic.List[object]]::new() }
                    $writes[$key].Add($parent)
                    break
                }
                if ($parent -is [System.Management.Automation.Language.StatementAst]) { break }
            }
        }
        # A data section keeps the name of its variable as text.
        foreach ($data in $Owner.FindAll({ $args[0] -is [System.Management.Automation.Language.DataStatementAst] -and $args[0].Variable }, $true)) {
            if (-not $writes.ContainsKey($data.Variable)) { $writes[$data.Variable] = [System.Collections.Generic.List[object]]::new() }
            $writes[$data.Variable].Add($data)
        }
        $writes
    }

    function Test-SfScriptBlockCall {
        <#
            True when the code shows that a call with no plain command name
            (& $x, . $x) runs a script block, whose code the scan reads where
            it is written. What the code does not show is not a script block:
            the header says which forms these are.
        #>
        param(
            [Parameter(Mandatory)][System.Management.Automation.Language.CommandAst]$Command,
            # The writes already read, for each function: a step function has
            # up to 70 of these calls.
            [Parameter(Mandatory)][hashtable]$WritesByOwner
        )

        $target = $Command.CommandElements[0]
        if ($target -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) { return $true }
        if ($target -is [System.Management.Automation.Language.ParenExpressionAst]) {
            # & $module gh runs gh, so the block must be there as a literal.
            $inner = $target.Pipeline
            return $inner -is [System.Management.Automation.Language.PipelineAst] -and $inner.PipelineElements.Count -eq 1 -and
                $inner.PipelineElements[0] -is [System.Management.Automation.Language.CommandAst] -and
                $inner.PipelineElements[0].GetCommandName() -eq 'Get-Module' -and $Command.CommandElements.Count -gt 1 -and
                $Command.CommandElements[1] -is [System.Management.Automation.Language.ScriptBlockExpressionAst]
        }
        if ($target -isnot [System.Management.Automation.Language.VariableExpressionAst] -or -not $target.VariablePath.IsUnqualified) { return $false }

        # The writes of the name in the outermost function around the call (or
        # in the file, for a call outside a function).
        $owner = $null
        for ($node = $Command; $node; $node = $node.Parent) {
            $top = $node
            if ($node -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $owner = $node }
        }
        if (-not $owner) { $owner = $top }
        if (-not $WritesByOwner.ContainsKey($owner)) { $WritesByOwner[$owner] = Get-SfVariableWrite -Owner $owner }
        $writes = @($WritesByOwner[$owner][$target.VariablePath.UserPath])
        if ($writes.Count -ne 1) { return $false }
        $write = $writes[0]
        if ($write -is [System.Management.Automation.Language.ParameterAst]) {
            if ($write.StaticType -ne [scriptblock]) { return $false }
            # function F([scriptblock]$x) { } has no param block.
            $holder = if ($write.Parent -is [System.Management.Automation.Language.ParamBlockAst]) { $write.Parent.Parent } else { $write.Parent }
        }
        elseif ($write -is [System.Management.Automation.Language.AssignmentStatementAst]) {
            if ($write.Operator -ne [System.Management.Automation.Language.TokenKind]::Equals -or
                $write.Left -isnot [System.Management.Automation.Language.VariableExpressionAst] -or
                $write.Right -isnot [System.Management.Automation.Language.CommandExpressionAst] -or
                $write.Right.Expression -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst]) { return $false }
            $holder = $write.Parent
        }
        else { return $false }
        return $write.Extent.EndOffset -le $Command.Extent.StartOffset -and
            $Command.Extent.StartOffset -ge $holder.Extent.StartOffset -and $Command.Extent.EndOffset -le $holder.Extent.EndOffset
    }

    function Get-SfStartedProgram {
        <#
            The program that a Start-Process command names, or nothing when
            the code does not show it. PowerShell's own binder reads the
            command: a short name (-File), an alias (-Path), -FilePath:gh, and
            a program after other parameters. With -Cmdlet and -Parameter, the
            same for another command: the type that New-Object makes.
        #>
        param(
            [Parameter(Mandatory)][System.Management.Automation.Language.CommandAst]$Command,
            [string]$Cmdlet = 'Start-Process',
            [string]$Parameter = 'FilePath'
        )
        # A splatted table can hold -FilePath, and the plain word is then an
        # argument.
        if (@($Command.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count) { return }
        # By its full name: the alias "start" exists on Windows only.
        $text = $Cmdlet + $Command.Extent.Text.Substring($Command.CommandElements[0].Extent.EndOffset - $Command.Extent.StartOffset)
        $full = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$null).Find({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)
        $bound = [System.Management.Automation.Language.StaticParameterBinder]::BindCommand($full, $true).BoundParameters
        if (-not $bound.ContainsKey($Parameter)) { return }
        $value = $bound[$Parameter].Value
        if ($value -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $value.Value }
    }

    function Find-SfBoundaryViolation {
        <#
            Every external call in a .ps1, .psm1, .js, .mjs or .html file under
            $Root/src that is not in a boundary folder, as "path:line what".
        #>
        param(
            [Parameter(Mandatory)][string]$Root,
            # SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: each file the scan read, as a
            # path from $Root, so a test can prove that the scan reads the
            # script templates the bootstrap writes into a target.
            [System.Collections.Generic.List[string]]$Scanned
        )

        $allowed = @('src/SoftwareFactory/Private/external/', 'src/app/external/')
        $src = Join-Path $Root 'src'
        if (-not (Test-Path -LiteralPath $src)) { return @() }
        $commandNames = @('gh', 'az', 'curl', 'wget', 'invoke-restmethod', 'irm', 'invoke-webrequest', 'iwr',
                          'invoke-azrestmethod', 'start-bitstransfer',
                          # The tools of the PC workers talk to Claude or GitHub (SF-PC-TOOL-SIGNIN-1).
                          'claude', 'copilot')
        $gitNetworkVerbs = @('push', 'fetch', 'pull', 'clone', 'ls-remote')
        # git options whose value is the next word (git help git).
        $gitValueOptions = @('-C', '-c', '--git-dir', '--work-tree', '--namespace', '--super-prefix', '--config-env')
        # A listener opens a port that a browser or another program can reach
        # (SF-APP-LOCAL-1: Start-SfApp), so it is a network object too.
        $netTypes = 'HttpClient|WebClient|WebRequest|HttpWebRequest|TcpClient|ClientWebSocket|HttpListener|TcpListener|Socket'
        # The two types that start a process (SF-BOUNDARY-PROCESS-SCAN-1).
        $processTypes = 'Process|ProcessStartInfo'
        # Programs and cmdlets that start another program. What they start is
        # in an argument that has no one form, so each call counts.
        $starters = @('env', 'sudo', 'doas', 'xargs', 'nohup', 'setsid', 'nice', 'timeout', 'stdbuf',
                      'cmd', 'sh', 'bash', 'dash', 'zsh', 'wsl',
                      'invoke-item', 'ii', 'invoke-cimmethod', 'icim', 'invoke-wmimethod')
        # The load line of the module loader runs the files that this scan
        # reads. It is left alone as it is written, and in the loader only.
        $loaderFile = 'src/SoftwareFactory/SoftwareFactory.psm1'
        $loaderLine = '. $sfLoadFile.FullName'
        $jsCalls = @(
            '\bfetch\s*\(', '\bXMLHttpRequest\b', '\bWebSocket\b', '\bEventSource\b', '\bsendBeacon\b',
            'require\(\s*[''"](?:node:)?(?:https?|net|tls|child_process)[''"]\s*\)',
            '\bimport\b[^;\n]*[''"](?:node:)?(?:https?|net|tls|child_process)[''"]'
        )

        foreach ($file in Get-ChildItem -LiteralPath $src -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.js', '.mjs', '.html' }) {
            $rel = [System.IO.Path]::GetRelativePath($Root, $file.FullName) -replace '\\', '/'
            if ($allowed | Where-Object { $rel.StartsWith($_, [System.StringComparison]::OrdinalIgnoreCase) }) { continue }
            if ($null -ne $Scanned) { $Scanned.Add($rel) }

            if ($file.Extension -in '.ps1', '.psm1') {
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
                $writesByOwner = @{}
                foreach ($cmd in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                    $name = $cmd.GetCommandName()
                    $line = $cmd.Extent.StartLineNumber
                    if (-not $name) {
                        if ($rel -ceq $loaderFile -and $cmd.Extent.Text -ceq $loaderLine) { continue }
                        if (-not (Test-SfScriptBlockCall -Command $cmd -WritesByOwner $writesByOwner)) { "${rel}:$line runs a command that a run-time value names: $($cmd.CommandElements[0].Extent.Text). Only a script block that the code shows can run this way: set the variable once, to a literal script block, before the call." }
                        continue
                    }
                    $bare = ([System.IO.Path]::GetFileNameWithoutExtension($name)).ToLowerInvariant()
                    if ($bare -in $commandNames -or $bare -match '^[a-z]+-az[a-z]') {
                        "${rel}:$line calls $name"
                    }
                    elseif ($bare -in $starters) { "${rel}:$line starts another program through $name" }
                    elseif ($bare -eq 'git') {
                        # Skip the value of an option that takes one: in
                        # "git -C dir push" the verb is push, not dir.
                        $verb = $null
                        $skipNext = $false
                        foreach ($el in @($cmd.CommandElements | Select-Object -Skip 1)) {
                            if ($skipNext) { $skipNext = $false; continue }
                            $text = if ($el -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $el.Value }
                                    elseif ($el -is [System.Management.Automation.Language.CommandParameterAst]) { $el.Extent.Text }
                                    else { $null }
                            if ($null -eq $text) { if ($null -eq $verb) { $verb = '<run-time value>' }; break }
                            if ($text -cin $gitValueOptions) { $skipNext = $true; continue }
                            if ($text -like '-*') { continue }
                            $verb = $text
                            break
                        }
                        if ($verb -in $gitNetworkVerbs) { "${rel}:$line calls git $verb" }
                    }
                    elseif ($bare -in 'start-process', 'saps', 'start') {
                        # Start-Process gh ... runs the same command another way.
                        $target = Get-SfStartedProgram -Command $cmd
                        $tbare = if ($target) { ([System.IO.Path]::GetFileNameWithoutExtension($target)).ToLowerInvariant() }
                        if (-not $target) { "${rel}:$line starts a program that the code does not name" }
                        elseif ($tbare -in $commandNames -or $tbare -eq 'git' -or $tbare -in $starters) { "${rel}:$line starts $target" }
                    }
                    elseif ($bare -in 'invoke-expression', 'iex') {
                        # The scan does not read code inside text, so each
                        # call counts. The message names the plain case.
                        if ($cmd.Extent.Text -match '(?i)\b(gh|az|curl|wget|invoke-restmethod|irm|invoke-webrequest|iwr|claude|copilot)\b|\bgit\b.*\b(push|fetch|pull|clone|ls-remote)\b') {
                            "${rel}:$line runs a blocked command through $name"
                        }
                        else { "${rel}:$line runs text as code through $name" }
                    }
                    elseif ($bare -eq 'new-object') {
                        $made = Get-SfStartedProgram -Command $cmd -Cmdlet 'New-Object' -Parameter 'TypeName'
                        # The binder knows -ComObject on Windows only. On Linux it takes
                        # a word after it as the type.
                        if (@($cmd.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and 'ComObject' -like "$($_.ParameterName)*" }).Count) { $made = $null }
                        if ($cmd.Extent.Text -match $netTypes) { "${rel}:$line makes a network object" }
                        # The name with its namespace is found as a string, below.
                        elseif ($made -match "^($processTypes)$") { "${rel}:$line makes an object that starts a process" }
                        elseif (-not $made) { "${rel}:$line makes an object whose type is not plain text" }
                    }
                }
                foreach ($t in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.TypeExpressionAst] -or
                                               $args[0] -is [System.Management.Automation.Language.TypeConstraintAst] }, $true)) {
                    if ($t.TypeName.FullName -match "(^|\.)($netTypes)$") { "${rel}:$($t.Extent.StartLineNumber) uses $($t.TypeName.FullName)" }
                    # Also inside an array, a list, or a name with its assembly.
                    elseif ($t.TypeName.FullName -match "(^|[.,\[])($processTypes)($|[,\[\]])") { "${rel}:$($t.Extent.StartLineNumber) uses $($t.TypeName.FullName), which starts a process" }
                }
                # The full name of a process type in a string gives the type:
                # New-Object, -as [type], [Activator].
                foreach ($s in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true)) {
                    if ($s.Value -match "^\s*(System\.)?Diagnostics\.($processTypes)\s*(,.*)?$") { "${rel}:$($s.Extent.StartLineNumber) names the type $($s.Value), which starts a process" }
                }
            }
            else {
                $code = Get-SfCodeOnly -Path $file.FullName -Language CStyle
                foreach ($rx in $jsCalls) {
                    foreach ($m in [regex]::Matches($code, $rx)) {
                        $line = ($code.Substring(0, $m.Index) -split "`n").Count
                        "${rel}:$line calls $($m.Value.Trim())"
                    }
                }
            }
        }
    }

    function New-SfPlantedRepo {
        param([hashtable]$Files)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        foreach ($rel in $Files.Keys) {
            $path = Join-Path $root $rel
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($path, $Files[$rel])
        }
        $root
    }
}

Describe 'the external call boundary: the repository' {

    It 'no file in src/ makes an external call outside the boundary folders' {
        $found = @(Find-SfBoundaryViolation -Root $script:repoRoot)
        $found -join '; ' | Should -BeNullOrEmpty -Because 'every external call goes in src/SoftwareFactory/Private/external/ or src/app/external/ (CLAUDE.md hard rule 2)'
    }
}

Describe 'the external call boundary: the script templates of the work types' {

    # SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the bootstrap writes these templates
    # into a target, where the factory runs them. A template makes no call
    # that leaves the process: the work is in the module, behind its
    # boundary folder (CLAUDE.md hard rule 2).
    It 'the repository scan reads every script template under Templates/bootstrap/work-types' {
        $scanned = [System.Collections.Generic.List[string]]::new()
        $null = @(Find-SfBoundaryViolation -Root $script:repoRoot -Scanned $scanned)
        $folder = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types'
        $templates = @(Get-ChildItem -LiteralPath $folder -Recurse -File -Filter '*.ps1' | ForEach-Object { [System.IO.Path]::GetRelativePath($script:repoRoot, $_.FullName) -replace '\\', '/' })
        $templates.Count | Should -BeGreaterThan 0
        foreach ($rel in $templates) { $scanned | Should -Contain $rel }
    }

    It 'finds a call in a script template' {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Templates/bootstrap/work-types/contoso-builder/start.ps1' = "param(`$InputPath)`ngh issue edit 3 --add-assignee x" }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be 1
    }
}

Describe 'the external call boundary: the scanner finds what it must' {

    It 'finds <What> in a step file' -ForEach @(
        @{ What = 'gh';                Code = "function Move-SfJob { gh pr merge 12 }" }
        @{ What = 'gh.exe';            Code = "function Move-SfJob { & 'gh.exe' issue edit 3 }" }
        @{ What = 'az';                Code = "function Move-SfJob { az functionapp list }" }
        @{ What = 'Invoke-RestMethod'; Code = "function Move-SfJob { Invoke-RestMethod -Uri 'https://api.github.com' }" }
        @{ What = 'irm';               Code = "function Move-SfJob { irm 'https://api.github.com' }" }
        @{ What = 'Invoke-WebRequest'; Code = "function Move-SfJob { Invoke-WebRequest 'https://example.com' }" }
        @{ What = 'an Az cmdlet';      Code = "function Move-SfJob { Get-AzKeyVaultSecret -VaultName x }" }
        @{ What = 'git push';          Code = "function Move-SfJob { git push origin HEAD }" }
        @{ What = 'git -C dir push';   Code = "function Move-SfJob { git -C ../target push origin HEAD }" }
        @{ What = 'git -c k=v push';   Code = "function Move-SfJob { git -c http.extraHeader=x push }" }
        @{ What = 'git --git-dir d fetch'; Code = "function Move-SfJob { git --git-dir d/.git fetch }" }
        @{ What = 'Start-Process gh';  Code = "function Move-SfJob { Start-Process gh -ArgumentList 'pr','merge' }" }
        @{ What = 'Start-Process -FilePath az'; Code = "function Move-SfJob { Start-Process -FilePath az.cmd }" }
        @{ What = 'Invoke-Expression gh'; Code = "function Move-SfJob { Invoke-Expression 'gh pr merge 1' }" }
        @{ What = 'HttpClient';        Code = "function Move-SfJob { [System.Net.Http.HttpClient]::new() }" }
        @{ What = 'New-Object WebClient'; Code = "function Move-SfJob { New-Object System.Net.WebClient }" }
        @{ What = 'HttpListener';      Code = "function Move-SfJob { [System.Net.HttpListener]::new() }" }
        @{ What = 'TcpListener';       Code = "function Move-SfJob { [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0) }" }
        @{ What = 'New-Object HttpListener'; Code = "function Move-SfJob { New-Object System.Net.HttpListener }" }
        @{ What = 'claude';            Code = "function Move-SfJob { claude auth status --json }" }
        @{ What = 'copilot.exe';       Code = "function Move-SfJob { & 'copilot.exe' -p 'build' }" }
        @{ What = 'Start-Process claude'; Code = "function Move-SfJob { Start-Process claude -ArgumentList '-p' }" }
        @{ What = 'Invoke-Expression claude'; Code = "function Move-SfJob { Invoke-Expression 'claude auth status' }" }
        @{ What = 'iex copilot';       Code = "function Move-SfJob { iex 'copilot -p build' }" }
        # SF-BOUNDARY-PROCESS-SCAN-1: a process started through .NET, in each
        # spelling of the type. Count is 1 unless the case uses the type twice.
        @{ What = 'Process.Start gh'; Says = ' uses '; Code = "function Move-SfJob { [System.Diagnostics.Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start gh with no System.'; Says = ' uses '; Code = "function Move-SfJob { [Diagnostics.Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start gh after using namespace'; Says = ' uses '; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { [Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start gh with the assembly in the type name'; Says = ' uses '; Code = "function Move-SfJob { [System.Diagnostics.Process, System.Diagnostics.Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start of a run-time value'; Says = ' uses '; Code = "function Move-SfJob { param(`$tool) [System.Diagnostics.Process]::Start(`$tool, 'pr merge 12') }" }
        @{ What = 'a Process whose StartInfo is set afterwards'; Says = ' uses '; Code = "function Move-SfJob { `$run = [System.Diagnostics.Process]::new(); `$run.StartInfo.FileName = 'gh'; `$run.Start() }" }
        @{ What = 'a list of Process'; Says = ' uses '; Code = "function Move-SfJob { [System.Collections.Generic.List[System.Diagnostics.Process]]::new() }" }
        @{ What = 'a Process array'; Says = ' uses '; Code = "function Move-SfJob { param([System.Diagnostics.Process[]]`$Running) `$Running[0].Start() }" }
        @{ What = 'ProcessStartInfo::new gh'; Says = ' uses '; Code = "function Move-SfJob { [System.Diagnostics.ProcessStartInfo]::new('gh') }" }
        @{ What = 'ProcessStartInfo::new gh with no System.'; Says = ' uses '; Code = "function Move-SfJob { [Diagnostics.ProcessStartInfo]::new('gh') }" }
        @{ What = 'ProcessStartInfo::new gh after using namespace'; Says = ' uses '; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { [ProcessStartInfo]::new('gh') }" }
        @{ What = 'a ProcessStartInfo cast from a hashtable'; Says = ' uses '; Code = "function Move-SfJob { [System.Diagnostics.ProcessStartInfo]@{ FileName = 'gh'; Arguments = 'pr merge 12' } }" }
        @{ What = 'a ProcessStartInfo whose FileName is set afterwards'; Says = ' uses '; Code = "function Move-SfJob { `$info = [System.Diagnostics.ProcessStartInfo]::new(); `$info.FileName = 'gh'; `$info }" }
        @{ What = 'a ProcessStartInfo and the start of it'; Count = 2; Says = ' uses '; Code = "function Move-SfJob { `$info = [System.Diagnostics.ProcessStartInfo]::new(); `$info.FileName = 'gh'; [System.Diagnostics.Process]::Start(`$info) }" }
        @{ What = 'New-Object ProcessStartInfo'; Says = 'names the type'; Code = "function Move-SfJob { New-Object System.Diagnostics.ProcessStartInfo 'gh' }" }
        @{ What = 'New-Object Process with no System.'; Says = 'names the type'; Code = "function Move-SfJob { New-Object -TypeName Diagnostics.Process }" }
        @{ What = 'New-Object ProcessStartInfo after using namespace'; Says = 'makes an object that starts a process'; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { New-Object ProcessStartInfo 'gh' }" }
        @{ What = 'New-Object of a run-time type'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { param(`$type) New-Object `$type 'gh' }" }
        @{ What = 'the type of Process from its name in a string'; Says = 'names the type'; Code = "function Move-SfJob { ('System.Diagnostics.Process' -as [type])::Start('gh', 'pr merge 12') }" }
        # SF-BOUNDARY-PROCESS-SCAN-1: a command that a variable or another
        # run-time value names.
        @{ What = '& of a variable that holds gh'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool = 'gh'; & `$tool pr merge 12 }" }
        @{ What = '. of a variable that holds gh'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool = 'gh'; . `$tool pr merge 12 }" }
        @{ What = '& of a parameter'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { param([string]`$Tool) & `$Tool pr merge 12 }" }
        @{ What = '& of a variable nothing in the function sets'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & `$tool pr merge 12 }" }
        @{ What = '& of an environment variable'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$env:TOOL = { 1 }; & `$env:TOOL pr merge 12 }" }
        @{ What = '& of a variable of the script scope'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$script:tool = { 1 }; & `$script:tool pr merge 12 }" }
        @{ What = '& of a script block variable that gets a second value'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool = { 1 }; `$tool = 'gh'; & `$tool pr merge 12 }" }
        @{ What = '& of a script block variable that a scoped name sets again'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool = { 1 }; `$local:tool = 'gh'; & `$tool pr merge 12 }" }
        @{ What = '& of a script block variable set again in a list'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool = { 1 }; `$other, `$tool = 'x', 'gh'; & `$tool pr merge 12 }" }
        @{ What = '& of a script block variable that a loop sets again'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool = { 1 }; foreach (`$tool in 'gh') { & `$tool pr merge 12 } }" }
        @{ What = '& of a script block variable passed as [ref]'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool = { 1 }; Set-X ([ref]`$tool); & `$tool pr merge 12 }" }
        @{ What = '& of a [scriptblock] parameter that gets a second value'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { param([scriptblock]`$Run) [string]`$Run = 'gh'; & `$Run pr merge 12 }" }
        @{ What = '& of a variable set to a script block only after the call'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & `$tool pr merge 12; `$tool = { 1 } }" }
        @{ What = '& of a variable set to a script block only in a branch'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { if (`$x) { `$tool = { 1 } }; & `$tool pr merge 12 }" }
        @{ What = '& of a [scriptblock] parameter of another script block'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$run = { param([scriptblock]`$Tool) `$Tool }; & `$Tool pr merge 12 }" }
        @{ What = '& of a parameter with no type, in brackets after the name'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob(`$Tool) { & `$Tool pr merge 12 }" }
        @{ What = '& of a variable that a file sets outside every function'; Says = 'runs a command that a run-time value names'; Code = "`$tool = 'gh'; & `$tool pr merge 12" }
        @{ What = '& of a variable another function sets to a script block'; Says = 'runs a command that a run-time value names'; Code = "function Get-SfOther { `$tool = { 1 } }`nfunction Move-SfJob { & `$tool pr merge 12 }" }
        @{ What = '& of a variable added to'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$tool += { 1 }; & `$tool pr merge 12 }" }
        @{ What = '& of a string with a variable in it'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & `"`$name.exe`" pr merge 12 }" }
        @{ What = '& of a member'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & `$settings.Tool pr merge 12 }" }
        @{ What = '& of a value built in brackets'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & ('g' + 'h') pr merge 12 }" }
        @{ What = '& of Get-Command'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & (Get-Command gh) pr merge 12 }" }
        @{ What = '& of Get-Command with a script block as its argument'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & (Get-Command gh) { 1 } }" }
        @{ What = '& of a script block that a type turns into text'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { [string]`$tool = { tool.exe }; & `$tool }" }
        @{ What = '& of a module that runs a named command'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { & (Get-Module SoftwareFactory) gh pr merge 12 }" }
        @{ What = 'gh inside a script block that a variable holds'; Says = 'calls gh'; Code = "function Move-SfJob { `$run = { gh pr merge 12 }; & `$run }" }
        @{ What = 'Start-Process of a variable'; Says = 'starts a program that the code does not name'; Code = "function Move-SfJob { Start-Process `$tool -ArgumentList 'pr' }" }
        @{ What = 'Start-Process -FilePath of a variable'; Says = 'starts a program that the code does not name'; Code = "function Move-SfJob { Start-Process -FilePath:`$tool }" }
        @{ What = 'Start-Process with its parameters in a variable'; Says = 'starts a program that the code does not name'; Code = "function Move-SfJob { Start-Process @with }" }
        @{ What = 'Invoke-Expression of a variable'; Says = 'runs text as code through'; Code = "function Move-SfJob { Invoke-Expression `$line }" }
        @{ What = 'Invoke-Expression of a string with a variable in it'; Says = 'runs text as code through'; Code = "function Move-SfJob { iex `"`$tool pr merge 12`" }" }
        # The review of SF-BOUNDARY-PROCESS-SCAN-1: a value joined to its
        # parameter with a colon, and another plain argument after it.
        @{ What = 'Start-Process -FilePath:variable, then an argument'; Says = 'starts a program that the code does not name'; Code = "function Move-SfJob { Start-Process -FilePath:`$tool -ArgumentList 'pr merge 1' }" }
        @{ What = 'Start-Process -FilePath:gh, then an argument'; Says = 'starts gh'; Code = "function Move-SfJob { Start-Process -FilePath:gh -ArgumentList 'pr merge 1' }" }
        @{ What = 'Start-Process sudo gh'; Says = 'starts sudo'; Code = "function Move-SfJob { Start-Process sudo -ArgumentList 'gh pr merge 1' }" }
        @{ What = 'New-Object -TypeName:variable, then an argument'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -TypeName:`$t 'gh' }" }
        @{ What = 'New-Object -TypeName:ProcessStartInfo, then an argument'; Says = 'makes an object that starts a process'; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { New-Object -TypeName:ProcessStartInfo 'gh' }" }
        @{ What = 'New-Object with a run-time type after another argument'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -ArgumentList 'gh' -TypeName `$t }" }
        @{ What = 'New-Object with a short parameter name'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -ArgumentList 'gh' -Type `$t }" }
        @{ What = 'New-Object with a run-time type after a common parameter'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -ErrorAction Stop `$t }" }
        @{ What = 'New-Object -ComObject'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -ComObject WScript.Shell }" }
        @{ What = 'Invoke-Expression -Command:variable, then an argument'; Says = 'runs text as code through'; Code = "function Move-SfJob { iex -Command:`$t -OutVariable x }" }
        @{ What = 'Invoke-Expression of text that names no blocked command'; Says = 'runs text as code through'; Code = "function Move-SfJob { Invoke-Expression 'Get-Date' }" }
        @{ What = 'git -C:dir push'; Says = 'calls git push'; Code = "function Move-SfJob { git -C:dir push }" }
        # The re-check: PowerShell's own binder reads the parameters.
        @{ What = 'Start-Process -FilePath gh after -WindowStyle:Hidden'; Says = 'starts gh'; Code = "function Move-SfJob { Start-Process -WindowStyle:Hidden -FilePath gh -ArgumentList 'pr merge 1' }" }
        @{ What = 'Start-Process gh after -WindowStyle:Hidden'; Says = 'starts gh'; Code = "function Move-SfJob { Start-Process -WindowStyle:Hidden gh }" }
        @{ What = 'Start-Process of a variable after -WindowStyle:Hidden'; Says = 'starts a program that the code does not name'; Code = "function Move-SfJob { Start-Process -WindowStyle:Hidden `$tool }" }
        @{ What = 'Start-Process -FilePath git after -ErrorAction:Stop'; Says = 'starts git'; Code = "function Move-SfJob { Start-Process -ErrorAction:Stop -FilePath git -ArgumentList 'push' }" }
        @{ What = 'Start-Process -FilePath of a variable after a plain value'; Says = 'starts a program that the code does not name'; Code = "function Move-SfJob { Start-Process -WindowStyle Hidden -FilePath `$tool }" }
        @{ What = 'Start-Process -FilePath git after its arguments'; Says = 'starts git'; Code = "function Move-SfJob { Start-Process -ArgumentList push -FilePath git }" }
        @{ What = 'Start-Process of a plain word with a splatted table'; Says = 'starts a program that the code does not name'; Code = "function Move-SfJob { Start-Process notepad @with }" }
        @{ What = 'start gh, the alias of Windows'; Says = 'starts gh'; Code = "function Move-SfJob { start -WindowStyle Hidden -File gh }" }
        @{ What = 'New-Object -Verbose of a run-time type'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -Verbose `$t 'gh' }" }
        @{ What = 'New-Object -Debug of a run-time type'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -Debug `$t 'gh' }" }
        @{ What = 'New-Object -Verbose ProcessStartInfo'; Says = 'makes an object that starts a process'; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { New-Object -Verbose ProcessStartInfo 'gh' }" }
        @{ What = 'New-Object -Com'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -Com:WScript.Shell }" }
        @{ What = 'New-Object -Com and a word after it'; Says = 'makes an object whose type is not plain text'; Code = "function Move-SfJob { New-Object -Com WScript.Shell Contoso.Type }" }
        # The same review: a program or a cmdlet that starts another program.
        @{ What = 'env gh'; Says = 'starts another program'; Code = "function Move-SfJob { env gh pr merge 1 }" }
        @{ What = 'sudo gh'; Says = 'starts another program'; Code = "function Move-SfJob { sudo gh pr merge 1 }" }
        @{ What = 'xargs gh'; Says = 'starts another program'; Code = "function Move-SfJob { '1' | xargs gh pr merge }" }
        @{ What = 'cmd /c gh'; Says = 'starts another program'; Code = "function Move-SfJob { cmd.exe /c 'gh pr merge 1' }" }
        @{ What = 'sh -c gh'; Says = 'starts another program'; Code = "function Move-SfJob { sh -c 'gh pr merge 1' }" }
        @{ What = 'Invoke-Item gh'; Says = 'starts another program'; Code = "function Move-SfJob { Invoke-Item /usr/bin/gh }" }
        @{ What = 'Invoke-CimMethod Win32_Process'; Says = 'starts another program'; Code = "function Move-SfJob { Invoke-CimMethod Win32_Process -MethodName Create }" }
        @{ What = '& of a script block variable passed as [psreference]'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$run = { 1 }; Set-X ([psreference]`$run); & `$run }" }
        @{ What = '& of a script block variable that a data section sets again'; Says = 'runs a command that a run-time value names'; Code = "function Move-SfJob { `$run = { 1 }; data run { 'gh' }; & `$run }" }
        @{ What = 'Invoke-Expression of the pipeline'; Says = 'runs text as code through'; Code = "function Move-SfJob { `$line | Invoke-Expression }" }
    ) {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Move-SfJob.ps1' = $Code }
        $expected = if ($Count) { $Count } else { 1 }
        $found = @(Find-SfBoundaryViolation -Root $root)
        $found.Count | Should -Be $expected -Because "$What outside the boundary is a defect"
        # The rule that must find it, so that another rule cannot hide a gap.
        if ($Says) { foreach ($one in $found) { $one | Should -BeLike "*$Says*" } }
    }

    # Each name of $starters, written here a second time on purpose: a name that
    # somebody removes from the scan fails its own case.
    It 'finds <_>, a program or a cmdlet that starts another program' -ForEach @(
        'env', 'sudo', 'doas', 'xargs', 'nohup', 'setsid', 'nice', 'timeout', 'stdbuf',
        'cmd', 'sh', 'bash', 'dash', 'zsh', 'wsl',
        'Invoke-Item', 'ii', 'Invoke-CimMethod', 'icim', 'Invoke-WmiMethod'
    ) {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Move-SfJob.ps1' = "function Move-SfJob { $_ gh pr merge 1 }" }
        $found = @(Find-SfBoundaryViolation -Root $root)
        $found.Count | Should -Be 1
        $found[0] | Should -BeLike "*starts another program through $_"
    }

    It 'finds <What> in the app' -ForEach @(
        @{ What = 'fetch';          Code = "async function load() { return fetch('https://example.com/x'); }" }
        @{ What = 'XMLHttpRequest'; Code = "function load() { return new XMLHttpRequest(); }" }
        @{ What = 'WebSocket';      Code = "function open() { return new WebSocket('wss://example.com'); }" }
    ) {
        $root = New-SfPlantedRepo @{ 'src/app/live-view.js' = $Code }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be 1 -Because "$What outside src/app/external is a defect"
    }

    It 'finds a fetch inside a page script' {
        $root = New-SfPlantedRepo @{ 'src/app/index.html' = "<html><script>`nfetch('/x');`n</script></html>" }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be 1
    }
}

Describe 'the external call boundary: the scanner leaves alone what it must' {

    It 'allows every kind of call inside the boundary folders' {
        $root = New-SfPlantedRepo @{
            'src/SoftwareFactory/Private/external/Invoke-SfGitHub.ps1' = "function Invoke-SfGitHub { gh api repos; Invoke-RestMethod 'https://api.github.com'; git push origin HEAD }"
            'src/app/external/github.js' = "async function get(u) { return fetch(u); }"
        }
        @(Find-SfBoundaryViolation -Root $root) | Should -BeNullOrEmpty
    }

    It 'does not count a call named in a comment, or in a PowerShell string' {
        # A JavaScript string is kept by Get-SfCodeOnly, so 'fetch(' inside one
        # would count: write such a sentence another way.
        $root = New-SfPlantedRepo @{
            'src/SoftwareFactory/Private/steps/Step.ps1' = "function Step { # gh pr merge`n  'gh pr merge' | Out-Null }"
            'src/app/view.js' = "// fetch('/x') moved to external`n/* new XMLHttpRequest() too */`nconst s = 1;"
        }
        @(Find-SfBoundaryViolation -Root $root) | Should -BeNullOrEmpty
    }

    It 'does not count local git' {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Step.ps1' = 'function Step { git rev-parse HEAD; git -C some/dir status; git -c core.x=y log }' }
        @(Find-SfBoundaryViolation -Root $root) | Should -BeNullOrEmpty
    }

    It 'does not count <What>' -ForEach @(
        # SF-BOUNDARY-PROCESS-SCAN-1: the forms the factory uses, and names
        # that only look like the types that start a process.
        @{ What = '& of a variable that holds a literal script block'; Code = "function Step { `$no = { param(`$why) `$why }; if (`$x) { & `$no 'a' }; & `$no 'b' }" }
        @{ What = '& of one name in two functions, each a script block'; Code = "function Step { `$no = { 1 }; & `$no }`nfunction Step2 { `$no = { 2 }; & `$no }" }
        @{ What = '& of a [scriptblock] parameter'; Code = "function Step { param([Parameter(Mandatory)][scriptblock]`$Entries) & `$Entries 'x' }" }
        @{ What = '& of a [scriptblock] parameter in brackets after the name'; Code = "function Step([scriptblock]`$Entries) { & `$Entries 'x' }" }
        @{ What = '& of a script block variable outside every function'; Code = "`$no = { 1 }; & `$no" }
        @{ What = '& of a literal script block'; Code = "function Step { & { 1 } }" }
        @{ What = 'a literal script block run in a module'; Code = "function Step { & (Get-Module SoftwareFactory) { param(`$r) `$r } 1 }" }
        @{ What = 'a type whose name only contains Process'; Code = "function Step { [System.Diagnostics.ProcessPriorityClass]::Normal; [Contoso.SubProcess]::Start('x'); [System.Diagnostics.Stopwatch]::StartNew() }" }
        @{ What = 'Start-Process of a local program after a switch with a value'; Code = "function Step { Start-Process -Wait:`$true notepad }" }
        @{ What = 'Start-Process of a local program with a run-time argument first'; Code = "function Step { Start-Process -ArgumentList `$list -FilePath notepad }" }
        @{ What = 'New-Object of another type'; Code = "function Step { New-Object System.Text.StringBuilder }" }
        @{ What = 'the name of the type inside a sentence'; Code = "function Step { 'The call of System.Diagnostics.Process is refused.' }" }
        @{ What = 'Start-Process of a local program named in plain text'; Code = "function Step { Start-Process notepad }" }
        @{ What = 'New-Object of another type, with a short parameter name'; Code = "function Step { New-Object -ArgumentList `$size -Type System.Text.StringBuilder }" }
        @{ What = 'New-Object of another type, with a run-time argument'; Code = "function Step { New-Object -ArgumentList `$size -TypeName:System.Text.StringBuilder }" }
    ) {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Step.ps1' = $Code }
        @(Find-SfBoundaryViolation -Root $root) | Should -BeNullOrEmpty
    }

    It 'allows <What> inside the boundary folder' -ForEach @(
        @{ What = 'Process.Start'; Code = "function Start-SfX { [System.Diagnostics.Process]::Start('gh', 'api user') }" }
        @{ What = 'a ProcessStartInfo'; Code = "function Start-SfX { [System.Diagnostics.ProcessStartInfo]::new('git') }" }
        @{ What = '& of a variable'; Code = "function Start-SfX { param(`$Tool) & `$Tool api user }" }
    ) {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/external/Start-SfX.ps1' = $Code }
        @(Find-SfBoundaryViolation -Root $root) | Should -BeNullOrEmpty
    }

    It 'allows the load line of the module loader, in the loader only and as it is written' {
        $line = '. $sfLoadFile.FullName'
        $loader = 'src/SoftwareFactory/SoftwareFactory.psm1'
        @(Find-SfBoundaryViolation -Root (New-SfPlantedRepo @{ $loader = $line })) | Should -BeNullOrEmpty
        @(Find-SfBoundaryViolation -Root (New-SfPlantedRepo @{ $loader = "$line pr merge 12" })).Count | Should -Be 1
        @(Find-SfBoundaryViolation -Root (New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Step.ps1' = $line })).Count | Should -Be 1
    }

    It 'the module loader has the one line that the scan leaves alone, once' {
        # An exception that no code uses any more would hide a later call.
        $code = Get-SfCodeOnly -Path (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psm1')
        [regex]::Matches($code, [regex]::Escape('. $sfLoadFile.FullName')).Count | Should -Be 1
    }

    It 'does not take a folder whose name only starts like a boundary folder' {
        $root = New-SfPlantedRepo @{ 'src/app/externally/view.js' = "fetch('/x');" }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be 1
    }
}
