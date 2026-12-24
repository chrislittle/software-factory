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
# in it. In the same way, New-Object and Invoke-Expression count when their first
# argument is not plain text, and Start-Process when its -FilePath is not, by any
# name or place that PowerShell reads as -FilePath (SF-GATES-2).
#
# START-PROCESS GIT COUNTS, LOCAL GIT TOO (SF-GATES-2). Its verb is inside
# -ArgumentList, as one text or as a list, so a rule for local git there needs a
# second reader of git's words. No code needs it: a step that runs local git
# calls git, and the scan reads the verb there.
#
# ANOTHER POWERSHELL COUNTS (pwsh, powershell), WHATEVER IT RUNS (SF-GATES-2).
# Its code can come from -Command, -EncodedCommand, -File or the pipeline, in
# short forms too. No file outside the boundary folders started one on
# 2026-12-24.
#
# A PAGE (.html) THAT LOADS FROM ANOTHER HOST COUNTS (SF-GATES-2): a src or an
# href of any tag but a link that a person follows (a, area). The scan reads the
# text of the page as it is, so a tag inside a comment counts too: only a reader
# of HTML can tell the two apart.
#
# WHAT THIS CANNOT SEE. Review catches these (review-traps, "a static AST
# gate"), and SF-BOUNDARY-INDIRECT-CALLS-1 is the item for them:
#   - a script block made from text ([scriptblock]::Create, InvokeScript,
#     AddScript), C# code in Add-Type, and a COM object;
#   - another shell than PowerShell (cmd /c, sh -c);
#   - an alias that the code makes for a blocked command, and a blocked command
#     with a module name or a Windows folder in front of it;
#   - a type found by reflection, by a name that the code builds, or by its
#     short name in a string, and the Process that Get-Process gives back;
#   - a variable that Set-Variable or a parameter such as -OutVariable writes;
#   - the words of git when they are run-time values (git $verb, git remote
#     $verb), and a git command that starts another one (an alias of git,
#     submodule foreach).
# And in the app, with SF-BOUNDARY-PAGE-LOADS-1 as the item: a load in a style
# (url(), @import) or in srcset, an import from an address, and an address that a
# script sets.
#
# While src/ is empty the repository check passes because there is nothing to
# read, so the scanner is first proven on files planted in TestDrive: it must
# find each kind of call, and must leave the boundary folders, comments and
# strings alone.
BeforeAll {
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    # For Get-SfGitRemoteCall, the rule of which git command reaches a remote.
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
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
                    ($parent -is [System.Management.Automation.Language.ConvertExpressionAst] -and $parent.Type.TypeName.Name -eq 'ref')) {
                    $key = $variable.VariablePath.UserPath -replace '^(local|private|script|global|variable):'
                    if (-not $writes.ContainsKey($key)) { $writes[$key] = [System.Collections.Generic.List[object]]::new() }
                    $writes[$key].Add($parent)
                    break
                }
                if ($parent -is [System.Management.Automation.Language.StatementAst]) { break }
            }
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

    function Test-SfPlainFirstArgument {
        <#
            True when the first argument of a command is plain text. A variable,
            a string with a variable in it, a splatted table and no argument at
            all (the pipeline, or -Name:$value) are run-time values.
        #>
        param([Parameter(Mandatory)][System.Management.Automation.Language.CommandAst]$Command)
        $first = @($Command.CommandElements | Select-Object -Skip 1 |
                Where-Object { $_ -isnot [System.Management.Automation.Language.CommandParameterAst] })[0]
        $first -is [System.Management.Automation.Language.StringConstantExpressionAst]
    }

    function Get-SfStartedProgram {
        <#
            The program that a Start-Process command names, or nothing when
            the code does not show it. PowerShell's own binder reads the
            command: a short name (-File), an alias (-Path), -FilePath:gh, and
            a program after other parameters.
        #>
        param([Parameter(Mandatory)][System.Management.Automation.Language.CommandAst]$Command)
        # A splatted table can hold -FilePath, and the plain word is then an
        # argument.
        if (@($Command.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count) { return }
        # By its full name: the alias "start" exists on Windows only.
        $text = 'Start-Process' + $Command.Extent.Text.Substring($Command.CommandElements[0].Extent.EndOffset - $Command.Extent.StartOffset)
        $full = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$null).Find({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)
        $bound = [System.Management.Automation.Language.StaticParameterBinder]::BindCommand($full, $true).BoundParameters
        if (-not $bound.ContainsKey('FilePath')) { return }
        $value = $bound['FilePath'].Value
        if ($value -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $value.Value }
    }

    function Get-SfGitCall {
        # The remote command that one git command in the code runs, or nothing.
        param([Parameter(Mandatory)][System.Management.Automation.Language.CommandAst]$Command)
        $words = foreach ($el in @($Command.CommandElements | Select-Object -Skip 1)) {
            if ($el -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                # --remote=$url: the option is there to read.
                $el -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) { $el.Value }
            elseif ($el -is [System.Management.Automation.Language.CommandParameterAst]) { $el.Extent.Text }
            else { , $null }
        }
        Get-SfGitRemoteCall -Words @($words)
    }

    function Find-SfPageLoad {
        # Each src and href of a page that names another host, as
        # [pscustomobject] Index, Address.
        param([Parameter(Mandatory)][AllowEmptyString()][string]$Html)
        foreach ($tag in [regex]::Matches($Html, '(?i)<(?!(?:a|area)[\s/>])[a-z][\w:-]*(?:"[^"]*"|''[^'']*''|[^>"''])*')) {
            foreach ($m in [regex]::Matches($tag.Value, '(?i)(?<=[\s/"''])(?:xlink:)?(?:src|href)\s*=\s*(?:"(?<u>[^"]*)"|''(?<u>[^'']*)''|(?<u>[^\s>"'']+))')) {
                # As a browser reads an address: entities, then no line break
                # or tab, then no space around it, and a backslash is a slash.
                $address = ([System.Net.WebUtility]::HtmlDecode($m.Groups['u'].Value) -replace '[\t\r\n]').Trim()
                if ($address -match '^(?!data:)([a-z][a-z0-9+.-]*:|[\\/]{2})') {
                    [pscustomobject]@{ Index = $tag.Index + $m.Index; Address = $address }
                }
            }
        }
    }

    function Find-SfBoundaryViolation {
        <#
            Every external call in a .ps1, .psm1, .js, .mjs, .cjs or .html file under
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
                          'claude', 'copilot',
                          # Another PowerShell (SF-GATES-2).
                          'pwsh', 'powershell')
        # A blocked command inside a text.
        $commandText = '(?i)\b(' + ($commandNames -join '|') + ')\b|\bgit\b.*\b(' + ((Get-SfGitRemoteVerb) -join '|') + ')\b'
        # A listener opens a port that a browser or another program can reach
        # (SF-APP-LOCAL-1: Start-SfApp), so it is a network object too.
        $netTypes = 'HttpClient|WebClient|WebRequest|HttpWebRequest|TcpClient|ClientWebSocket|HttpListener|TcpListener|Socket'
        # The two types that start a process (SF-BOUNDARY-PROCESS-SCAN-1).
        $processTypes = 'Process|ProcessStartInfo'
        # The load line of the module loader runs the files that this scan
        # reads. It is left alone as it is written, and in the loader only.
        $loaderFile = 'src/SoftwareFactory/SoftwareFactory.psm1'
        $loaderLine = '. $sfLoadFile.FullName'
        $jsCalls = @(
            '\bfetch\s*\(', '\bXMLHttpRequest\b', '\bWebSocket\b', '\bEventSource\b', '\bsendBeacon\b',
            'require\(\s*[''"](?:node:)?(?:https?|net|tls|child_process)[''"]\s*\)',
            '\bimport\b[^;\n]*[''"](?:node:)?(?:https?|net|tls|child_process)[''"]'
        )

        foreach ($file in Get-ChildItem -LiteralPath $src -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.js', '.mjs', '.cjs', '.html' }) {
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
                        if (-not (Test-SfScriptBlockCall -Command $cmd -WritesByOwner $writesByOwner)) { "${rel}:$line runs a command that a run-time value names: $($cmd.CommandElements[0].Extent.Text)" }
                        continue
                    }
                    $bare = ([System.IO.Path]::GetFileNameWithoutExtension($name)).ToLowerInvariant()
                    if ($bare -in $commandNames -or $bare -match '^[a-z]+-az[a-z]') {
                        "${rel}:$line calls $name"
                    }
                    elseif ($bare -eq 'git') {
                        $verb = Get-SfGitCall -Command $cmd
                        if ($verb) { "${rel}:$line calls git $verb" }
                    }
                    elseif ($bare -in 'start-process', 'saps', 'start') {
                        # Start-Process gh ... runs the same command another way.
                        $target = Get-SfStartedProgram -Command $cmd
                        $tbare = if ($target) { ([System.IO.Path]::GetFileNameWithoutExtension($target)).ToLowerInvariant() }
                        if (-not $target) { "${rel}:$line starts a program that the code does not name" }
                        elseif ($tbare -in $commandNames -or $tbare -eq 'git') { "${rel}:$line starts $target" }
                    }
                    elseif ($bare -in 'invoke-expression', 'iex') {
                        # A command built as text: any blocked name in the
                        # text counts, because the gate cannot run it to see.
                        $texts = $cmd.FindAll({ $args[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true).Value
                        $gitInText = foreach ($text in $texts) {
                            [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$null).FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] -and $args[0].GetCommandName() -in 'git', 'git.exe' }, $true) |
                                ForEach-Object { Get-SfGitCall -Command $_ }
                        }
                        if ($cmd.Extent.Text -match $commandText -or $gitInText) {
                            "${rel}:$line runs a blocked command through $name"
                        }
                        elseif (-not (Test-SfPlainFirstArgument -Command $cmd)) { "${rel}:$line runs a run-time value through $name" }
                    }
                    elseif ($bare -eq 'new-object') {
                        if ($cmd.Extent.Text -match $netTypes) { "${rel}:$line makes a network object" }
                        # The name with its namespace is found as a string, below.
                        elseif (@($cmd.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $_.Value -match "^($processTypes)$" }).Count) {
                            "${rel}:$line makes an object that starts a process"
                        }
                        elseif (-not (Test-SfPlainFirstArgument -Command $cmd)) { "${rel}:$line makes an object whose type is a run-time value" }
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
                if ($file.Extension -eq '.html') {
                    $html = [System.IO.File]::ReadAllText($file.FullName)
                    foreach ($load in Find-SfPageLoad -Html $html) {
                        "${rel}:$(($html.Substring(0, $load.Index) -split "`n").Count) loads $($load.Address)"
                    }
                }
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
        @{ What = 'Process.Start gh'; Code = "function Move-SfJob { [System.Diagnostics.Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start gh with no System.'; Code = "function Move-SfJob { [Diagnostics.Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start gh after using namespace'; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { [Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start gh with the assembly in the type name'; Code = "function Move-SfJob { [System.Diagnostics.Process, System.Diagnostics.Process]::Start('gh', 'pr merge 12') }" }
        @{ What = 'Process.Start of a run-time value'; Code = "function Move-SfJob { param(`$tool) [System.Diagnostics.Process]::Start(`$tool, 'pr merge 12') }" }
        @{ What = 'a Process whose StartInfo is set afterwards'; Code = "function Move-SfJob { `$run = [System.Diagnostics.Process]::new(); `$run.StartInfo.FileName = 'gh'; `$run.Start() }" }
        @{ What = 'a list of Process'; Code = "function Move-SfJob { [System.Collections.Generic.List[System.Diagnostics.Process]]::new() }" }
        @{ What = 'a Process array'; Code = "function Move-SfJob { param([System.Diagnostics.Process[]]`$Running) `$Running[0].Start() }" }
        @{ What = 'ProcessStartInfo::new gh'; Code = "function Move-SfJob { [System.Diagnostics.ProcessStartInfo]::new('gh') }" }
        @{ What = 'ProcessStartInfo::new gh with no System.'; Code = "function Move-SfJob { [Diagnostics.ProcessStartInfo]::new('gh') }" }
        @{ What = 'ProcessStartInfo::new gh after using namespace'; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { [ProcessStartInfo]::new('gh') }" }
        @{ What = 'a ProcessStartInfo cast from a hashtable'; Code = "function Move-SfJob { [System.Diagnostics.ProcessStartInfo]@{ FileName = 'gh'; Arguments = 'pr merge 12' } }" }
        @{ What = 'a ProcessStartInfo whose FileName is set afterwards'; Code = "function Move-SfJob { `$info = [System.Diagnostics.ProcessStartInfo]::new(); `$info.FileName = 'gh'; `$info }" }
        @{ What = 'a ProcessStartInfo and the start of it'; Count = 2; Code = "function Move-SfJob { `$info = [System.Diagnostics.ProcessStartInfo]::new(); `$info.FileName = 'gh'; [System.Diagnostics.Process]::Start(`$info) }" }
        @{ What = 'New-Object ProcessStartInfo'; Code = "function Move-SfJob { New-Object System.Diagnostics.ProcessStartInfo 'gh' }" }
        @{ What = 'New-Object Process with no System.'; Code = "function Move-SfJob { New-Object -TypeName Diagnostics.Process }" }
        @{ What = 'New-Object ProcessStartInfo after using namespace'; Code = "using namespace System.Diagnostics`nfunction Move-SfJob { New-Object ProcessStartInfo 'gh' }" }
        @{ What = 'New-Object of a run-time type'; Code = "function Move-SfJob { param(`$type) New-Object `$type 'gh' }" }
        @{ What = 'the type of Process from its name in a string'; Code = "function Move-SfJob { ('System.Diagnostics.Process' -as [type])::Start('gh', 'pr merge 12') }" }
        # SF-BOUNDARY-PROCESS-SCAN-1: a command that a variable or another
        # run-time value names.
        @{ What = '& of a variable that holds gh'; Code = "function Move-SfJob { `$tool = 'gh'; & `$tool pr merge 12 }" }
        @{ What = '. of a variable that holds gh'; Code = "function Move-SfJob { `$tool = 'gh'; . `$tool pr merge 12 }" }
        @{ What = '& of a parameter'; Code = "function Move-SfJob { param([string]`$Tool) & `$Tool pr merge 12 }" }
        @{ What = '& of a variable nothing in the function sets'; Code = "function Move-SfJob { & `$tool pr merge 12 }" }
        @{ What = '& of an environment variable'; Code = "function Move-SfJob { `$env:TOOL = { 1 }; & `$env:TOOL pr merge 12 }" }
        @{ What = '& of a variable of the script scope'; Code = "function Move-SfJob { `$script:tool = { 1 }; & `$script:tool pr merge 12 }" }
        @{ What = '& of a script block variable that gets a second value'; Code = "function Move-SfJob { `$tool = { 1 }; `$tool = 'gh'; & `$tool pr merge 12 }" }
        @{ What = '& of a script block variable that a scoped name sets again'; Code = "function Move-SfJob { `$tool = { 1 }; `$local:tool = 'gh'; & `$tool pr merge 12 }" }
        @{ What = '& of a script block variable set again in a list'; Code = "function Move-SfJob { `$tool = { 1 }; `$other, `$tool = 'x', 'gh'; & `$tool pr merge 12 }" }
        @{ What = '& of a script block variable that a loop sets again'; Code = "function Move-SfJob { `$tool = { 1 }; foreach (`$tool in 'gh') { & `$tool pr merge 12 } }" }
        @{ What = '& of a script block variable passed as [ref]'; Code = "function Move-SfJob { `$tool = { 1 }; Set-X ([ref]`$tool); & `$tool pr merge 12 }" }
        @{ What = '& of a [scriptblock] parameter that gets a second value'; Code = "function Move-SfJob { param([scriptblock]`$Run) [string]`$Run = 'gh'; & `$Run pr merge 12 }" }
        @{ What = '& of a variable set to a script block only after the call'; Code = "function Move-SfJob { & `$tool pr merge 12; `$tool = { 1 } }" }
        @{ What = '& of a variable set to a script block only in a branch'; Code = "function Move-SfJob { if (`$x) { `$tool = { 1 } }; & `$tool pr merge 12 }" }
        @{ What = '& of a [scriptblock] parameter of another script block'; Code = "function Move-SfJob { `$run = { param([scriptblock]`$Tool) `$Tool }; & `$Tool pr merge 12 }" }
        @{ What = '& of a parameter with no type, in brackets after the name'; Code = "function Move-SfJob(`$Tool) { & `$Tool pr merge 12 }" }
        @{ What = '& of a variable that a file sets outside every function'; Code = "`$tool = 'gh'; & `$tool pr merge 12" }
        @{ What = '& of a variable another function sets to a script block'; Code = "function Get-SfOther { `$tool = { 1 } }`nfunction Move-SfJob { & `$tool pr merge 12 }" }
        @{ What = '& of a variable added to'; Code = "function Move-SfJob { `$tool += { 1 }; & `$tool pr merge 12 }" }
        @{ What = '& of a string with a variable in it'; Code = "function Move-SfJob { & `"`$name.exe`" pr merge 12 }" }
        @{ What = '& of a member'; Code = "function Move-SfJob { & `$settings.Tool pr merge 12 }" }
        @{ What = '& of a value built in brackets'; Code = "function Move-SfJob { & ('g' + 'h') pr merge 12 }" }
        @{ What = '& of Get-Command'; Code = "function Move-SfJob { & (Get-Command gh) pr merge 12 }" }
        @{ What = '& of Get-Command with a script block as its argument'; Code = "function Move-SfJob { & (Get-Command gh) { 1 } }" }
        @{ What = '& of a script block that a type turns into text'; Code = "function Move-SfJob { [string]`$tool = { tool.exe }; & `$tool }" }
        @{ What = '& of a module that runs a named command'; Code = "function Move-SfJob { & (Get-Module SoftwareFactory) gh pr merge 12 }" }
        @{ What = 'gh inside a script block that a variable holds'; Code = "function Move-SfJob { `$run = { gh pr merge 12 }; & `$run }" }
        @{ What = 'Start-Process of a variable'; Code = "function Move-SfJob { Start-Process `$tool -ArgumentList 'pr' }" }
        @{ What = 'Start-Process -FilePath of a variable'; Code = "function Move-SfJob { Start-Process -FilePath:`$tool }" }
        @{ What = 'Start-Process with its parameters in a variable'; Code = "function Move-SfJob { Start-Process @with }" }
        @{ What = 'Invoke-Expression of a variable'; Code = "function Move-SfJob { Invoke-Expression `$line }" }
        @{ What = 'Invoke-Expression of a string with a variable in it'; Code = "function Move-SfJob { iex `"`$tool pr merge 12`" }" }
        @{ What = 'Invoke-Expression of the pipeline'; Code = "function Move-SfJob { `$line | Invoke-Expression }" }
        # SF-GATES-2: git itself refuses -C:dir (ExternalGuard.Tests.ps1).
        @{ What = 'git -C:dir push'; Code = "function Move-SfJob { git -C:dir push }" }
        # SF-GATES-2: git commands whose first word alone does not say that they
        # reach a remote, and the low-level ones.
        @{ What = 'git remote update'; Code = "function Move-SfJob { git remote update }" }
        @{ What = 'git remote -v update'; Code = "function Move-SfJob { git remote -v update }" }
        @{ What = 'git remote prune origin'; Code = "function Move-SfJob { git remote prune origin }" }
        @{ What = 'git remote show origin'; Code = "function Move-SfJob { git remote show origin }" }
        @{ What = 'git remote show of a run-time name'; Code = "function Move-SfJob { git remote show `$name }" }
        @{ What = 'git remote add -f o ../o'; Code = "function Move-SfJob { git remote add -f o ../o }" }
        @{ What = 'git remote add --fetch o ../o'; Code = "function Move-SfJob { git remote add --fetch o ../o }" }
        @{ What = 'git remote set-head origin -a'; Code = "function Move-SfJob { git remote set-head origin -a }" }
        @{ What = 'git remote set-head origin --auto'; Code = "function Move-SfJob { git remote set-head origin --auto }" }
        @{ What = 'git submodule update'; Code = "function Move-SfJob { git submodule update }" }
        @{ What = 'git submodule update --remote'; Code = "function Move-SfJob { git submodule update --remote }" }
        @{ What = 'git submodule --quiet update'; Code = "function Move-SfJob { git submodule --quiet update }" }
        @{ What = 'git submodule add ../o'; Code = "function Move-SfJob { git submodule add ../o }" }
        @{ What = 'git archive --remote=../o HEAD'; Code = "function Move-SfJob { git archive --remote=../o HEAD }" }
        @{ What = 'git archive --remote ../o HEAD'; Code = "function Move-SfJob { git archive --remote ../o HEAD }" }
        @{ What = 'git archive -o x.tar HEAD --remote=../o'; Code = "function Move-SfJob { git archive -o x.tar HEAD --remote=../o }" }
        @{ What = 'git fetch-pack ../o main'; Code = "function Move-SfJob { git fetch-pack ../o main }" }
        @{ What = 'git send-pack ../o main'; Code = "function Move-SfJob { git send-pack ../o main }" }
        @{ What = 'git http-fetch x'; Code = "function Move-SfJob { git http-fetch x }" }
        @{ What = 'git http-push x'; Code = "function Move-SfJob { git http-push x }" }
        @{ What = 'git remote-https x'; Code = "function Move-SfJob { git remote-https x }" }
        @{ What = 'git remote-ext x'; Code = "function Move-SfJob { git remote-ext x }" }
        @{ What = 'git send-email x'; Code = "function Move-SfJob { git send-email x }" }
        @{ What = 'git imap-send'; Code = "function Move-SfJob { git imap-send }" }
        @{ What = 'git request-pull v1 ../o'; Code = "function Move-SfJob { git request-pull v1 ../o }" }
        @{ What = 'git.exe push'; Code = "function Move-SfJob { & 'git.exe' push }" }
        @{ What = 'git -C $dir remote update'; Code = "function Move-SfJob { git -C `$dir remote update }" }
        @{ What = 'git archive --remote of a run-time value'; Code = "function Move-SfJob { git archive --remote=`$url HEAD }" }
        @{ What = 'git remote update in Invoke-Expression'; Code = "function Move-SfJob { Invoke-Expression 'git remote update' }" }
        @{ What = 'git push in the text of another shell in Invoke-Expression'; Code = "function Move-SfJob { iex 'cmd /c git push origin' }" }
        @{ What = 'git fetch-pack in Invoke-Expression'; Code = "function Move-SfJob { iex 'git fetch-pack ../o main' }" }
        # SF-GATES-2: each start of another PowerShell, whatever it runs.
        @{ What = 'pwsh -c'; Code = "function Move-SfJob { pwsh -c 'gh pr merge 1' }" }
        @{ What = 'pwsh -Command'; Code = "function Move-SfJob { pwsh -NoProfile -Command 'Get-Date' }" }
        @{ What = 'pwsh -EncodedCommand'; Code = "function Move-SfJob { pwsh -EncodedCommand x }" }
        @{ What = 'pwsh of a script block'; Code = "function Move-SfJob { pwsh { 1 } }" }
        @{ What = 'powershell.exe'; Code = "function Move-SfJob { & 'powershell.exe' -c 'gh pr merge 1' }" }
        @{ What = 'pwsh from the pipeline'; Code = "function Move-SfJob { 'gh pr merge 1' | pwsh - }" }
        @{ What = 'Start-Process pwsh'; Code = "function Move-SfJob { Start-Process pwsh -ArgumentList '-c', 'gh pr merge 1' }" }
        @{ What = 'pwsh in Invoke-Expression'; Code = "function Move-SfJob { iex 'pwsh -c x' }" }
        # SF-GATES-2: Start-Process, read by the name of its parameter.
        @{ What = 'Start-Process with -FilePath after the arguments'; Code = "function Move-SfJob { Start-Process -ArgumentList push -FilePath git }" }
        @{ What = 'Start-Process with a short parameter name'; Code = "function Move-SfJob { Start-Process -ArgumentList push -File gh }" }
        @{ What = 'Start-Process with an alias of the parameter'; Code = "function Move-SfJob { Start-Process -Args push -Path gh }" }
        @{ What = 'Start-Process -FilePath:gh'; Code = "function Move-SfJob { Start-Process -FilePath:gh }" }
        @{ What = 'Start-Process -FilePath:gh with an argument after it'; Code = "function Move-SfJob { Start-Process -FilePath:gh -ArgumentList 'x' }" }
        @{ What = 'Start-Process -FilePath: of a variable with an argument after it'; Code = "function Move-SfJob { Start-Process -FilePath:`$tool -ArgumentList 'x' }" }
        @{ What = 'Start-Process gh after a switch'; Code = "function Move-SfJob { Start-Process -NoNewWindow gh }" }
        @{ What = 'Start-Process gh after another parameter'; Code = "function Move-SfJob { Start-Process -WindowStyle Hidden gh pr }" }
        @{ What = 'Start-Process -FilePath of a variable after another parameter'; Code = "function Move-SfJob { Start-Process -WindowStyle Hidden -FilePath `$tool }" }
        @{ What = 'Start-Process of a variable after another parameter'; Code = "function Move-SfJob { Start-Process -WindowStyle Hidden `$tool }" }
        @{ What = 'Start-Process of a program and a splatted table'; Code = "function Move-SfJob { Start-Process notepad @with }" }
        @{ What = 'Start-Process with a parameter name that names two'; Code = "function Move-SfJob { Start-Process -W notepad }" }
        @{ What = 'Start-Process with no program'; Code = "function Move-SfJob { 'gh' | Start-Process }" }
        @{ What = 'saps with -FilePath after the arguments'; Code = "function Move-SfJob { saps -ArgumentList push -FilePath git }" }
        @{ What = 'start with -FilePath after the arguments'; Code = "function Move-SfJob { start -ArgumentList push -FilePath git }" }
        @{ What = 'Start-Process of local git (SF-GATES-2 keeps this)'; Code = "function Move-SfJob { Start-Process git -ArgumentList 'status' }" }
    ) {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Move-SfJob.ps1' = $Code }
        $expected = if ($Count) { $Count } else { 1 }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be $expected -Because "$What outside the boundary is a defect"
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

    It 'finds a call in a .cjs file' {
        $root = New-SfPlantedRepo @{ 'src/app/live-view.cjs' = "const https = require('https');`nfetch('https://example.com/x');" }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be 2
    }

    # SF-GATES-2: a page that loads a file from another host makes a call that
    # no function in src/app/external/ makes.
    It 'finds a page that loads from another host: <What>' -ForEach @(
        @{ What = 'a script';                  Tag = '<script src="https://example.com/x.js"></script>' }
        @{ What = 'a style sheet';             Tag = '<link rel="stylesheet" href="https://example.com/x.css">' }
        @{ What = 'a picture';                 Tag = '<img alt="" src="http://example.com/x.png">' }
        @{ What = 'a tag that starts with an a'; Tag = '<audio src="https://example.com/x.mp3"></audio>' }
        @{ What = 'the base of each address';  Tag = '<base href="https://example.com/">' }
        @{ What = 'no scheme';                 Tag = '<script src="//example.com/x.js"></script>' }
        @{ What = 'no scheme, backslashes';    Tag = '<script src="\\example.com/x.js"></script>' }
        @{ What = 'single quotes';             Tag = "<script src='https://example.com/x.js'></script>" }
        @{ What = 'no quotes';                 Tag = '<script src=https://example.com/x.js></script>' }
        @{ What = 'no quotes and no scheme';   Tag = '<script src=//example.com/x.js></script>' }
        @{ What = 'capital letters and lines'; AtLine = 4; Tag = "<SCRIPT`n  defer`n  SRC = `"HTTPS://example.com/x.js`"></SCRIPT>" }
        @{ What = 'a slash for the space';     Tag = '<script/src="https://example.com/x.js"></script>' }
        @{ What = 'a value with > before it';  Tag = '<script data-x="a>b" src="https://example.com/x.js"></script>' }
        @{ What = 'the scheme as an entity';   Tag = '<script src="&#104;ttps://example.com/x.js"></script>' }
        @{ What = 'a space and a line in it';  Tag = "<script src=`" ht`ntps://example.com/x.js`"></script>" }
        @{ What = 'the second of two';         Tag = '<use href="#a" xlink:href="https://example.com/x.svg"></use>' }
        @{ What = 'a tag in a comment';        Tag = '<!-- <script src="https://example.com/x.js"></script> -->' }
    ) {
        $root = New-SfPlantedRepo @{ 'src/app/index.html' = "<html>`n$Tag`n</html>" }
        $found = @(Find-SfBoundaryViolation -Root $root)
        $found.Count | Should -Be 1 -Because $What
        $found[0] | Should -BeLike "src/app/index.html:$(if ($AtLine) { $AtLine } else { 2 }) loads *example.com*"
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
        @{ What = 'start and saps of a local program after another parameter'; Code = "function Step { start -WindowStyle Hidden -FilePath notepad; saps -NoNewWindow notepad }" }
        @{ What = 'git with a run-time verb, which this scan cannot read'; Code = "function Step { git `$verb origin; git remote `$verb }" }
        @{ What = 'New-Object of another type'; Code = "function Step { New-Object System.Text.StringBuilder }" }
        @{ What = 'the name of the type inside a sentence'; Code = "function Step { 'The call of System.Diagnostics.Process is refused.' }" }
        @{ What = 'Start-Process of a local program named in plain text'; Code = "function Step { Start-Process notepad }" }
        @{ What = 'Invoke-Expression of plain text with no blocked command'; Code = "function Step { Invoke-Expression 'Get-Date' }" }
        # SF-GATES-2.
        @{ What = 'git commands with a remote word that stay local'; Code = "function Step { git remote; git remote -v; git remote show; git remote show -n origin; git remote add o ../o; git remote get-url origin; git remote set-head origin main; git submodule status; git submodule init; git archive HEAD; git archive -o x.tar HEAD; git log update }" }
        @{ What = 'git remote text in Invoke-Expression'; Code = "function Step { iex 'git remote -v' }" }
        @{ What = 'Start-Process of a local program after another parameter'; Code = "function Step { Start-Process -WindowStyle Hidden -ArgumentList gh -FilePath notepad }" }
    ) {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Step.ps1' = $Code }
        @(Find-SfBoundaryViolation -Root $root) | Should -BeNullOrEmpty
    }

    It 'does not count a page that loads only its own files' {
        $root = New-SfPlantedRepo @{ 'src/app/index.html' = @'
<html><head><link rel="stylesheet" href="view.css"><script src="external/data.js"></script><script src="/x.js"></script></head>
<body><a href="https://example.com/">Read</a><A
 href="https://example.com/">Read</A><map><area href="https://example.com/"></map>
<img alt="" src="data:image/png;base64,AA=="><svg xmlns="http://www.w3.org/2000/svg"></svg>
<div data-src="https://example.com/x">The page names https://example.com/x.js in words.</div></body></html>
'@ }
        @(Find-SfBoundaryViolation -Root $root) | Should -BeNullOrEmpty
    }

    It 'allows <What> inside the boundary folder' -ForEach @(
        @{ What = 'Process.Start'; Code = "function Start-SfX { [System.Diagnostics.Process]::Start('gh', 'api user') }" }
        @{ What = 'a ProcessStartInfo'; Code = "function Start-SfX { [System.Diagnostics.ProcessStartInfo]::new('git') }" }
        @{ What = '& of a variable'; Code = "function Start-SfX { param(`$Tool) & `$Tool api user }" }
        @{ What = 'pwsh -c and git remote update'; Code = "function Start-SfX { pwsh -c 'gh api user'; git remote update }" }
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
