#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# CLAUDE.md hard rule 2: every external call the product makes lives in
# src/SoftwareFactory/Private/external/ (PowerShell) or src/app/external/ (the
# app). A call anywhere else in src/ cannot be mocked, so its test either
# reaches the real service or does not exist.
#
# The code is read as CODE: PowerShell through the parser (a call named in a
# comment or a string is not a call), JavaScript through Get-SfCodeOnly.
#
# WHAT THIS CANNOT SEE: a command named through a variable (& $cmd) or built at
# run time. Review catches those (review-traps, "a static AST gate").
#
# While src/ is empty the repository check passes because there is nothing to
# read, so the scanner is first proven on files planted in TestDrive: it must
# find each kind of call, and must leave the boundary folders, comments and
# strings alone.
BeforeAll {
    . (Join-Path $PSScriptRoot '_CodeOnly.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))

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
                foreach ($cmd in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                    $name = $cmd.GetCommandName()
                    if (-not $name) { continue }
                    $bare = ([System.IO.Path]::GetFileNameWithoutExtension($name)).ToLowerInvariant()
                    $line = $cmd.Extent.StartLineNumber
                    if ($bare -in $commandNames -or $bare -match '^[a-z]+-az[a-z]') {
                        "${rel}:$line calls $name"
                    }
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
                        $target = @($cmd.CommandElements | Select-Object -Skip 1 |
                                Where-Object { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $_.Value -notlike '-*' } |
                                ForEach-Object Value)[0]
                        if ($target) {
                            $tbare = ([System.IO.Path]::GetFileNameWithoutExtension($target)).ToLowerInvariant()
                            if ($tbare -in $commandNames -or $tbare -eq 'git') { "${rel}:$line starts $target" }
                        }
                    }
                    elseif ($bare -in 'invoke-expression', 'iex') {
                        # A command built as text: any blocked name in the
                        # text counts, because the gate cannot run it to see.
                        if ($cmd.Extent.Text -match '(?i)\b(gh|az|curl|wget|invoke-restmethod|irm|invoke-webrequest|iwr|claude|copilot)\b|\bgit\b.*\b(push|fetch|pull|clone|ls-remote)\b') {
                            "${rel}:$line runs a blocked command through $name"
                        }
                    }
                    elseif ($bare -eq 'new-object' -and $cmd.Extent.Text -match $netTypes) {
                        "${rel}:$line makes a network object"
                    }
                }
                foreach ($t in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.TypeExpressionAst] -or
                                               $args[0] -is [System.Management.Automation.Language.TypeConstraintAst] }, $true)) {
                    if ($t.TypeName.FullName -match "(^|\.)($netTypes)$") { "${rel}:$($t.Extent.StartLineNumber) uses $($t.TypeName.FullName)" }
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
    ) {
        $root = New-SfPlantedRepo @{ 'src/SoftwareFactory/Private/steps/Move-SfJob.ps1' = $Code }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be 1 -Because "$What outside the boundary is a defect"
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

    It 'does not take a folder whose name only starts like a boundary folder' {
        $root = New-SfPlantedRepo @{ 'src/app/externally/view.js' = "fetch('/x');" }
        @(Find-SfBoundaryViolation -Root $root).Count | Should -Be 1
    }
}
