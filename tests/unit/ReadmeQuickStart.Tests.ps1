#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-QUICK-START-1: README.md holds a quick start for a new owner. A quick
# start that shows a parameter the command does not have fails at the
# owner's first step, and nothing else in the suite reads README.md. So this
# file checks three things:
#
# - The Quick start section has at most 12 lines (the item's limit).
# - Every factory command that README.md shows exists, with every parameter
#   it shows, every mandatory parameter, a -Tools value the command accepts,
#   and -AcceptUnproven keys that the work-type catalogue has. The commands
#   are parsed with the PowerShell parser and checked against the real
#   commands (Get-Command), never against a list written in this file.
# - While SF-GALLERY-PUBLISH-1 is open, README.md says that the module is not
#   on the PowerShell Gallery; when it is closed, README.md no longer says so.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:readme = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'README.md'))
    $catalogFile = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'
    $script:catalogKeys = @(([System.IO.File]::ReadAllText($catalogFile) | ConvertFrom-Json).workTypes | ForEach-Object { $_.key })

    function Get-SfQuickStartLine {
        <# The lines with text between the heading '## Quick start' and the next '## ' heading. #>
        param([string]$Text)
        $lines = $Text -split "`r?`n"
        $start = [array]::IndexOf($lines, '## Quick start')
        if ($start -lt 0) { return $null }
        $found = [System.Collections.Generic.List[string]]::new()
        for ($i = $start + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i].StartsWith('## ')) { break }
            if ($lines[$i].Trim()) { $found.Add($lines[$i]) }
        }
        , $found.ToArray()
    }

    function Get-SfReadmeCodeText {
        <# Each line of a fenced code block, and each inline code span outside one. #>
        param([string]$Text)
        $inFence = $false
        $prose = [System.Text.StringBuilder]::new()
        foreach ($line in ($Text -split "`r?`n")) {
            if ($line.TrimStart().StartsWith('```')) { $inFence = -not $inFence; continue }
            if ($inFence) { $line } else { [void]$prose.AppendLine($line) }
        }
        foreach ($m in [regex]::Matches($prose.ToString(), '`([^`]+)`')) { $m.Groups[1].Value }
    }

    function Resolve-SfReadmeCommand {
        <# The command a README name stands for, or $null when it is not a factory command. #>
        param([string]$Name)
        if ($Name -match '^\./tools/[A-Za-z]+-Sf[A-Za-z]+\.ps1$') {
            $file = Join-Path $script:repoRoot $Name.Substring(2)
            if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return 'missing' }
            return (Get-Command -Name $file)
        }
        if ($Name -match '^[A-Za-z]+-Sf[A-Za-z]+$') {
            $cmd = Get-Command -Module SoftwareFactory -Name $Name -ErrorAction SilentlyContinue
            if (-not $cmd) { return 'missing' }
            return $cmd
        }
        $null
    }

    function Test-SfReadmeCommand {
        <#
            Checks each factory command in the code texts. Gives back the
            problems, and the names of the commands it checked.
        #>
        param([string[]]$CodeText)
        $problems = [System.Collections.Generic.List[string]]::new()
        $checked = [System.Collections.Generic.List[string]]::new()
        foreach ($code in $CodeText) {
            # A placeholder such as <owner>/<repo> is not PowerShell: '<' is
            # a reserved operator. It stands for one value.
            $plain = [regex]::Replace($code, '<[^<>\s]+>', 'PLACEHOLDER')
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($plain, [ref]$tokens, [ref]$errors)
            $commands = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)
            foreach ($c in $commands) {
                $name = $c.GetCommandName()
                if (-not $name) { continue }
                $cmd = Resolve-SfReadmeCommand -Name $name
                if ($null -eq $cmd) { continue }
                if ($errors.Count) { $problems.Add("$code : it does not parse. $($errors[0].Message)"); continue }
                if ($cmd -eq 'missing') { $problems.Add("$code : the command $name does not exist."); continue }
                $checked.Add($name)
                $params = $cmd.Parameters
                $shown = @{}
                $elements = $c.CommandElements
                for ($i = 1; $i -lt $elements.Count; $i++) {
                    $el = $elements[$i]
                    if ($el -isnot [System.Management.Automation.Language.CommandParameterAst]) { continue }
                    $pn = $el.ParameterName
                    if (-not $params.ContainsKey($pn)) { $problems.Add("$code : $name has no parameter -$pn."); continue }
                    $shown[$pn] = $true
                    $valueAst = if ($el.Argument) { $el.Argument } elseif ($i + 1 -lt $elements.Count -and $elements[$i + 1] -isnot [System.Management.Automation.Language.CommandParameterAst]) { $elements[$i + 1] } else { $null }
                    if (-not $valueAst) { continue }
                    $values = @(if ($valueAst -is [System.Management.Automation.Language.ArrayLiteralAst]) { $valueAst.Elements | ForEach-Object { $_.Extent.Text } } else { $valueAst.Extent.Text })
                    $set = @($params[$pn].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] })
                    foreach ($v in $values) {
                        if ($v -eq 'PLACEHOLDER') { continue }
                        if ($set.Count -and $v -notin $set[0].ValidValues) { $problems.Add("$code : -$pn does not accept $v.") }
                        if ($pn -eq 'AcceptUnproven' -and $v -cnotin $script:catalogKeys) { $problems.Add("$code : the catalogue has no work type $v.") }
                    }
                }
                foreach ($key in $params.Keys) {
                    $mandatory = @($params[$key].Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] -and $_.Mandatory })
                    if ($mandatory.Count -and -not $shown.ContainsKey($key)) { $problems.Add("$code : $name needs -$key.") }
                }
            }
        }
        [pscustomobject]@{ Problems = $problems.ToArray(); Checked = $checked.ToArray() }
    }
}

Describe 'README quick start: its length' {

    It 'has a Quick start section with at most 12 lines' {
        $lines = Get-SfQuickStartLine -Text $script:readme
        $lines | Should -Not -BeNullOrEmpty -Because 'README.md needs the heading "## Quick start"'
        $lines.Count | Should -BeLessOrEqual 12
    }

    It 'counts the lines of a planted section and stops at the next heading' {
        $planted = "# T`n`n## Quick start`n`n1. a`n2. b`n`n3. c`n## Next`nx`n"
        (Get-SfQuickStartLine -Text $planted).Count | Should -Be 3
    }
}

Describe 'README quick start: every command it shows is real' {

    It 'finds and checks each factory command a new owner runs' {
        $result = Test-SfReadmeCommand -CodeText @(Get-SfReadmeCodeText -Text $script:readme)
        foreach ($name in './tools/Install-SfFactory.ps1', 'Test-SfFactoryReady', 'Start-SfApp', './tools/Merge-SfJob.ps1') {
            $result.Checked | Should -Contain $name
        }
    }

    It 'shows no parameter, value or work type that the command does not have' {
        $result = Test-SfReadmeCommand -CodeText @(Get-SfReadmeCodeText -Text $script:readme)
        $result.Problems | Should -BeNullOrEmpty
    }

    It 'finds each planted defect' {
        $planted = @(
            './tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tool claude'
            './tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools gemini'
            './tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -AcceptUnproven copilot-code-review, no-such-type'
            './tools/Install-SfFactory.ps1 -Tools claude -PlanOnly'
            './tools/Merge-SfJob.ps1 -Repository <owner>/<repo> -Job <issue>'
            'Start-SfApp -Repository <owner>/<repo> -Browser'
            'Get-SfNoSuchThing -Repository <owner>/<repo>'
            './tools/Install-SfNoSuchTool.ps1 -Repository <owner>/<repo>'
        )
        foreach ($text in $planted) {
            (Test-SfReadmeCommand -CodeText @($text)).Problems.Count | Should -BeGreaterThan 0 -Because $text
        }
    }

    It 'passes a planted correct command' {
        $good = './tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools copilot -AcceptUnproven copilot-code-review, code-scanning-release-scan -PlanOnly'
        $result = Test-SfReadmeCommand -CodeText @($good)
        $result.Problems | Should -BeNullOrEmpty
        $result.Checked | Should -Be @('./tools/Install-SfFactory.ps1')
    }

    It 'reads commands from fenced blocks and inline spans' {
        $planted = "Run ``Start-SfApp -Repository <owner>/<repo>``.`n``````powershell`nTest-SfFactoryReady -Repository <owner>/<repo>`n```````n"
        $codes = @(Get-SfReadmeCodeText -Text $planted)
        $codes | Should -Contain 'Start-SfApp -Repository <owner>/<repo>'
        $codes | Should -Contain 'Test-SfFactoryReady -Repository <owner>/<repo>'
    }
}

Describe 'README quick start: the PowerShell Gallery' {

    It 'says the module is not on the PowerShell Gallery exactly while SF-GALLERY-PUBLISH-1 is open' {
        $item = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'docs/backlog') -Filter 'sf-gallery-publish-1-*.md')
        $item.Count | Should -Be 1
        $open = [System.IO.File]::ReadAllText($item[0].FullName) -match '\*\*OPEN\.\*\*'
        $says = $script:readme -match 'not on the PowerShell Gallery'
        $says | Should -Be $open
    }
}
