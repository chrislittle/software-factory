#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# SF-QUICK-START-1: README.md holds a quick start for a new owner. A quick
# start that shows a parameter the command does not have fails at the
# owner's first step, and nothing else in the suite reads README.md. So this
# file checks three things:
#
# - The quick start has at most 12 lines (the item's limit). SF-README-2
#   changed where it is, on purpose: the owner's README structure puts the
#   commands under '## Install', in the section '### The commands', and has
#   no '## Quick start' heading. The limit and every command check stay.
#   SF-AGENT-INSTALL-1 changed the heading, on purpose: the section starts
#   with the prompts for an AI agent, so the heading of the commands says
#   who they are for: '### The commands, if you run them yourself'.
# - Every factory command that README.md shows exists, with every parameter
#   it shows, every mandatory parameter, a -Tools value the command accepts,
#   and -AcceptUnproven keys that the work-type catalogue has. The commands
#   are parsed with the PowerShell parser and checked against the real
#   commands (Get-Command), never against a list written in this file.
#   A fragment (a code span that starts with a parameter, such as
#   `-NoBrowser` or `-Tools claude`) is checked against the parameters of
#   the factory commands the README shows. A choice placeholder such as
#   <claude|copilot|both> is checked value by value.
# - While SF-GALLERY-PUBLISH-1 is open, README.md says that the module is not
#   on the PowerShell Gallery; when it is closed, README.md no longer says so.
#
# SF-USER-GUIDE-1: docs/user-guide.md goes through the same command and link
# checks, with its links read from the docs folder. It also has checks of its
# own: each heading link of its contents names a heading, each picture has alt
# text and is a file of docs/images/guide that is at most 250 KB, each such
# file is shown, and the guide holds no factory item ID, no rejected word and
# no "team" (owner-words skill).
#
# SF-ARCHITECTURE-DOC-1: docs/architecture.md goes through the same link
# checks, from the docs folder, and the command checks for its fenced blocks.
# The README must link it in its text and in the documentation map. Each of
# its pictures is a light and a dark SVG file of docs/images/architecture, and
# its alt text is the desc text of both files, so the alt text says what the
# picture says. Its links into docs/design.md name headings that exist.
#
# SF-README-LOOPS-1: the README pictures go through the same picture check,
# with docs/images/readme as the folder. Before this item, nothing held the
# alt text of a README picture to the desc text of its files, and a word with
# no apostrophe ("Anthropics cloud") was in all three. Each README picture
# file is also read as XML, so an edit of a desc text cannot break the file.
#
# SF-FACTORY-EVOLVE-1: the design has one section, "How the factory changes",
# and the README sections "Update the factory" and "Version" link it. Before
# this item, nothing read a README link to a heading of the design: the file
# check passes docs/design.md with any text after the '#'. The Version
# section also said a version that nothing compared with the module manifest.
# So this file also checks: each README link to a heading of the design names
# a heading; the Version section says the manifest's version, and says "no
# releases yet" exactly while the releases item is open; the items that build
# the parts name the section; and each item that the section names has one
# item file.
BeforeAll {
    . (Join-Path $PSScriptRoot '_ExternalGuard.ps1')
    $script:repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..'))
    Import-Module (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1') -Force
    Block-SfExternalCalls

    $script:readme = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'README.md'))
    $catalogFile = Join-Path $script:repoRoot 'src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json'
    $script:catalogKeys = @(([System.IO.File]::ReadAllText($catalogFile) | ConvertFrom-Json).workTypes | ForEach-Object { $_.key })

    function Get-SfQuickStartLine {
        <#
            The lines with text between the heading of the commands and the
            next '## ' or '### ' heading. The heading counts only after
            '## Install' (SF-README-2: the owner's structure). The heading
            says who the commands are for (SF-AGENT-INSTALL-1: the prompts
            for an AI agent come first).
        #>
        param([string]$Text)
        $lines = $Text -split "`r?`n"
        $install = [array]::IndexOf($lines, '## Install')
        if ($install -lt 0) { return $null }
        $start = [array]::IndexOf($lines, '### The commands, if you run them yourself', $install)
        if ($start -lt 0) { return $null }
        $found = [System.Collections.Generic.List[string]]::new()
        for ($i = $start + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i].StartsWith('## ') -or $lines[$i].StartsWith('### ')) { break }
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
        # Every factory command found, so that a fragment such as
        # `-NoBrowser` can be checked against the commands the README names.
        $found = [System.Collections.Generic.List[object]]::new()
        $fragments = [System.Collections.Generic.List[string]]::new()

        function Test-SfReadmeValue {
            <# Checks the values shown for one parameter: its ValidateSet, and the catalogue for -AcceptUnproven. #>
            param([string]$Code, [string]$ParamName, [object[]]$Meta, [string[]]$Values)
            $sets = @($Meta | ForEach-Object { $_.Attributes } | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] })
            foreach ($v in $Values) {
                if ($v -eq 'PLACEHOLDER' -or -not $v) { continue }
                if ($sets.Count -and $v -notin $sets[0].ValidValues) { $problems.Add("$Code : -$ParamName does not accept $v.") }
                if ($ParamName -eq 'AcceptUnproven' -and $v -cnotin $script:catalogKeys) { $problems.Add("$Code : the catalogue has no work type $v.") }
            }
        }

        foreach ($code in $CodeText) {
            # A choice placeholder such as <claude|copilot|both> stands for
            # each of its values, so each one is checked. Any other
            # placeholder such as <owner>/<repo> is not PowerShell ('<' is a
            # reserved operator): it stands for one value.
            $plain = [regex]::Replace($code, '<([A-Za-z0-9-]+(?:\|[A-Za-z0-9-]+)+)>', { param($m) ($m.Groups[1].Value -split '\|') -join ', ' })
            $plain = [regex]::Replace($plain, '<[^<>\s]+>', 'PLACEHOLDER')
            # A fragment: a code span that starts with one parameter, such as
            # `-Tools claude` or `-AcceptUnproven github-actions-coordinator`.
            if ($plain -match '^\s*-[A-Za-z]') { $fragments.Add($plain); continue }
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
                $found.Add($cmd)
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
                    Test-SfReadmeValue -Code $code -ParamName $pn -Meta @($params[$pn]) -Values $values
                }
                # The mandatory parameters of the parameter set that the shown
                # parameters choose, as PowerShell chooses it (SF-APP-DEMO-1):
                # the sets that have every shown parameter; of several, the
                # default set. No such set is a problem of its own.
                $candidates = @($cmd.ParameterSets | Where-Object {
                        $inSet = @($_.Parameters | ForEach-Object Name)
                        @($shown.Keys | Where-Object { $_ -notin $inSet }).Count -eq 0
                    })
                if (-not $candidates.Count) { $problems.Add("$code : no parameter set of $name has -$(@($shown.Keys | Sort-Object) -join ' and -') together."); continue }
                $chosen = if ($candidates.Count -eq 1) { $candidates[0] } else { @($candidates | Where-Object IsDefault)[0] }
                if ($null -eq $chosen) { $problems.Add("$code : the parameters of $name choose no one parameter set."); continue }
                foreach ($setParam in $chosen.Parameters) {
                    if ($setParam.IsMandatory -and -not $shown.ContainsKey($setParam.Name)) { $problems.Add("$code : $name needs -$($setParam.Name).") }
                }
            }
        }

        # Each fragment: its parameter must belong to a factory command the
        # README shows, and its values pass the same checks as in a command.
        foreach ($frag in $fragments) {
            if ($frag -notmatch '^\s*-([A-Za-z]+)(?:\s+(.*))?$') { $problems.Add("$frag : it is not one parameter with its values."); continue }
            $pn = $Matches[1]
            $valueText = [string]$Matches[2]
            $meta = @($found | Where-Object { $_.Parameters.ContainsKey($pn) } | ForEach-Object { $_.Parameters[$pn] })
            if (-not $meta.Count) { $problems.Add("$frag : no factory command in the README has -$pn."); continue }
            $values = @($valueText -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            Test-SfReadmeValue -Code $frag -ParamName $pn -Meta $meta -Values $values
        }
        [pscustomobject]@{ Problems = $problems.ToArray(); Checked = $checked.ToArray() }
    }

    function Get-SfReadmeMissingLink {
        <#
            SF-README-2: each "Coming" line links its item file, and each
            picture has a light and a dark file. A renamed item file or a
            missing picture gives a broken link on the public page. Gives
            back each relative link target (a markdown link, an img src or a
            source srcset) that names no file or folder under $Root. Web
            addresses and links to a heading of the same page are not read.
        #>
        param([string]$Text, [string]$Root)
        $targets = @(
            [regex]::Matches($Text, '\]\(([^)\s]+)\)') | ForEach-Object { $_.Groups[1].Value }
            [regex]::Matches($Text, '(?:src|srcset)="([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
        )
        foreach ($target in $targets) {
            if ($target -match '^(?:[a-z]+:|#)') { continue }
            $rel = ($target -split '#')[0]
            if (-not (Test-Path -LiteralPath (Join-Path $Root $rel))) { $target }
        }
    }

    $script:guideFile = Join-Path $script:repoRoot 'docs/user-guide.md'
    $script:guideRoot = Join-Path $script:repoRoot 'docs'
    $script:guideImages = Join-Path $script:repoRoot 'docs/images/guide'
    $script:guide = if (Test-Path -LiteralPath $script:guideFile -PathType Leaf) { [System.IO.File]::ReadAllText($script:guideFile) } else { '' }
    # The limit of the item: each picture at most about 250 KB.
    $script:guideImageLimit = 250KB

    function Get-SfGuideSlug {
        <#
            The anchor that GitHub gives a heading: lower case, every character
            that is not a letter, a digit, a space, a dash or an underscore
            removed, then each space a dash. A heading that repeats gets -1,
            -2 and so on, in order.
        #>
        param([string]$Text)
        $seen = @{}
        foreach ($line in ($Text -split "`r?`n")) {
            if ($line -notmatch '^#{1,6}\s+(.+?)\s*$') { continue }
            $slug = ($Matches[1].ToLowerInvariant() -replace '[^\p{L}\p{Nd} _-]', '') -replace ' ', '-'
            if ($seen.ContainsKey($slug)) { $seen[$slug]++; "$slug-$($seen[$slug])" } else { $seen[$slug] = 0; $slug }
        }
    }

    function Get-SfGuideProblem {
        <#
            The problems of the guide that the README checks do not read: a
            link to a heading that is not there, a picture with no alt text
            or a short one, a picture outside docs/images/guide, an item ID of
            the factory in the text, a rejected word, and "team". Code spans,
            fenced blocks and link targets are not prose.
        #>
        param([string]$Text)
        $slugs = @(Get-SfGuideSlug -Text $Text)
        foreach ($m in [regex]::Matches($Text, '\]\(#([^)\s]+)\)')) {
            if ($m.Groups[1].Value -cnotin $slugs) { "The link #$($m.Groups[1].Value) names no heading." }
        }
        foreach ($m in [regex]::Matches($Text, '!\[([^\]]*)\]\(([^)\s]+)\)')) {
            if ($m.Groups[1].Value.Trim().Length -lt 20) { "The picture $($m.Groups[2].Value) has no alt text that says what it shows." }
            if ($m.Groups[2].Value -notmatch '^images/guide/[a-z0-9-]+\.png$') { "The picture $($m.Groups[2].Value) is not a PNG file in docs/images/guide." }
        }
        $inFence = $false
        $prose = [System.Text.StringBuilder]::new()
        foreach ($line in ($Text -split "`r?`n")) {
            if ($line.TrimStart().StartsWith('```')) { $inFence = -not $inFence; continue }
            if (-not $inFence) { [void]$prose.AppendLine($line) }
        }
        $plain = $prose.ToString() -replace '`[^`]*`', ' ' -replace '\]\([^)]*\)', '] '
        foreach ($m in [regex]::Matches($plain, '\bSF-[A-Z0-9-]*[0-9]\b')) { "The item ID $($m.Value) is in the text. Link the item file instead." }
        foreach ($m in [regex]::Matches($plain, '(?i)\bbelt\b|\binbox\b|\bnumbers\b|GitHub cloud|Delivery Desk|\bteams?\b')) { "The word '$($m.Value)' is a rejected word." }
    }

    # SF-ARCHITECTURE-DOC-1: the architecture document, its links read from
    # the docs folder, and its pictures in docs/images/architecture.
    $script:archFile = Join-Path $script:repoRoot 'docs/architecture.md'
    $script:archImages = Join-Path $script:repoRoot 'docs/images/architecture'
    $script:arch = if (Test-Path -LiteralPath $script:archFile -PathType Leaf) { [System.IO.File]::ReadAllText($script:archFile) } else { '' }

    function Get-SfArchitectureProblem {
        <#
            The problems of the architecture document that the README checks
            do not read: a link to a heading that is not there, a rejected
            word, and "team". It is a developer document, so an item ID is
            allowed. Code spans, fenced blocks and link targets are not prose.
        #>
        param([string]$Text)
        $slugs = @(Get-SfGuideSlug -Text $Text)
        foreach ($m in [regex]::Matches($Text, '\]\(#([^)\s]+)\)')) {
            if ($m.Groups[1].Value -cnotin $slugs) { "The link #$($m.Groups[1].Value) names no heading." }
        }
        $inFence = $false
        $prose = [System.Text.StringBuilder]::new()
        foreach ($line in ($Text -split "`r?`n")) {
            if ($line.TrimStart().StartsWith('```')) { $inFence = -not $inFence; continue }
            if (-not $inFence) { [void]$prose.AppendLine($line) }
        }
        $plain = $prose.ToString() -replace '`[^`]*`', ' ' -replace '\]\([^)]*\)', '] '
        foreach ($m in [regex]::Matches($plain, '(?i)\bbelt\b|\binbox\b|\bnumbers\b|GitHub cloud|Delivery Desk|\bteams?\b')) { "The word '$($m.Value)' is a rejected word." }
    }

    function Get-SfFencedCodeLine {
        <#
            Each line of a fenced code block, and nothing else. The
            architecture document names private functions in code spans
            (`Get-SfNextStep`) as references, not as commands to run; its
            commands are in fenced blocks.
        #>
        param([string]$Text)
        $inFence = $false
        foreach ($line in ($Text -split "`r?`n")) {
            if ($line.TrimStart().StartsWith('```')) { $inFence = -not $inFence; continue }
            if ($inFence) { $line }
        }
    }

    function Get-SfSvgDescription {
        <# The text of the desc element of one SVG file, decoded, with its white space made single. #>
        param([string]$Path)
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
        $svg = [System.IO.File]::ReadAllText($Path)
        $m = [regex]::Match($svg, '<desc id="desc">([^<]*)</desc>')
        if (-not $m.Success) { return $null }
        ([System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value) -replace '\s+', ' ').Trim()
    }

    function Get-SfArchitecturePictureProblem {
        <#
            Each picture block of the document: a dark source and a light img
            of one picture in docs/images/architecture, both files there, and
            an alt text that is the desc text of both files. The alt text then
            says everything that the picture says (the item's proof).
            SF-README-LOOPS-1: $Folder is the folder of the pictures as the
            document names it, so that the README pictures use this check too.
        #>
        param([string]$Text, [string]$Root, [string]$Folder = 'images/architecture')
        $folderPattern = [regex]::Escape($Folder)
        $blocks = @([regex]::Matches($Text, '(?s)<picture>(.*?)</picture>'))
        if (-not $blocks.Count) { 'The document has no picture.'; return }
        foreach ($b in $blocks) {
            $inner = $b.Groups[1].Value
            $img = [regex]::Match($inner, '<img\s+alt="([^"]*)"\s+src="([^"]+)"')
            $dark = [regex]::Match($inner, '<source\s+media="\(prefers-color-scheme: dark\)"\s+srcset="([^"]+)"')
            if (-not $img.Success) { 'A picture has no img with alt text and a source.'; continue }
            $src = $img.Groups[2].Value
            if ($src -notmatch "^$folderPattern/([a-z0-9-]+)-light\.svg`$") { "The picture $src is not a light SVG file in $Folder."; continue }
            $name = $Matches[1]
            if (-not $dark.Success) { "The picture $src has no dark variant."; continue }
            if ($dark.Groups[1].Value -cne "$Folder/$name-dark.svg") { "The dark variant of $src is $($dark.Groups[1].Value)." ; continue }
            $alt = ([System.Net.WebUtility]::HtmlDecode($img.Groups[1].Value) -replace '\s+', ' ').Trim()
            if ($alt.Length -lt 100) { "The picture $src has no alt text that says what it shows." }
            foreach ($file in "$Folder/$name-light.svg", "$Folder/$name-dark.svg") {
                $desc = Get-SfSvgDescription -Path (Join-Path $Root $file)
                if ($null -eq $desc) { "The file $file is not there, or has no desc text."; continue }
                if ($desc -cne $alt) { "The alt text of $src is not the desc text of $file." }
            }
        }
    }

    # SF-FACTORY-EVOLVE-1: the design section "How the factory changes".
    $script:designText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md'))
    $script:backlogRoot = Join-Path $script:repoRoot 'docs/backlog'
    $script:manifestVersion = [string](Import-PowerShellDataFile -LiteralPath (Join-Path $script:repoRoot 'src/SoftwareFactory/SoftwareFactory.psd1')).ModuleVersion

    function Get-SfMarkdownSection {
        <#
            The text under the heading line $Heading, up to the next heading
            of the same level or a higher one. A heading line inside a fenced
            block does not end it. $null when the heading is not there
            exactly one time.
        #>
        param([string]$Text, [string]$Heading)
        $lines = $Text -split "`r?`n"
        $at = @(for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -ceq $Heading) { $i } })
        if ($at.Count -ne 1) { return $null }
        $level = ([regex]::Match($Heading, '^#+')).Length
        $found = [System.Collections.Generic.List[string]]::new()
        $inFence = $false
        for ($i = $at[0] + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i].TrimStart().StartsWith('```')) { $inFence = -not $inFence }
            $mark = [regex]::Match($lines[$i], '^(#{1,6})\s')
            if (-not $inFence -and $mark.Success -and $mark.Groups[1].Length -le $level) { break }
            $found.Add($lines[$i])
        }
        $found -join "`n"
    }

    function Get-SfDesignChangeHeading {
        <# The one heading of the design section "How the factory changes": Heading, Number and Slug. $null when it is not there one time. #>
        param([string]$DesignText)
        $found = @([regex]::Matches($DesignText, '(?m)^## ([0-9]+[a-z]?)\. How the factory changes(?=\r?$)'))
        if ($found.Count -ne 1) { return $null }
        [pscustomobject]@{ Heading = $found[0].Value; Number = $found[0].Groups[1].Value; Slug = @(Get-SfGuideSlug -Text $found[0].Value)[0] }
    }

    function Get-SfDesignAnchorProblem {
        <# Each link of $Text to a heading of the design (<prefix>#<anchor>) that the design does not have. #>
        param([string]$Text, [string]$DesignText, [string]$Prefix = 'docs/design.md')
        $slugs = @(Get-SfGuideSlug -Text $DesignText)
        foreach ($m in [regex]::Matches($Text, '\]\(' + [regex]::Escape($Prefix) + '#([^)\s]+)\)')) {
            if ($m.Groups[1].Value -cnotin $slugs) { "The link ${Prefix}#$($m.Groups[1].Value) names no heading of the design." }
        }
    }

    function Get-SfReadmeVersionProblem {
        <#
            The Version section of the README against the module manifest and
            the state of the releases item: it says the manifest's version one
            time, and it says "no releases yet" exactly while that item is open.
        #>
        param([string]$Text, [string]$ManifestVersion, [bool]$ReleasesOpen)
        $section = Get-SfMarkdownSection -Text $Text -Heading '## Version'
        if ($null -eq $section) { 'The README has no one section "## Version".'; return }
        $said = @([regex]::Matches($section, 'The module version is ([0-9]+\.[0-9]+\.[0-9]+)\.'))
        if ($said.Count -ne 1) { 'The Version section does not say "The module version is <x.y.z>." one time.' }
        elseif ($said[0].Groups[1].Value -cne $ManifestVersion) { "The Version section says $($said[0].Groups[1].Value), and the module manifest says $ManifestVersion." }
        $saysNone = $section -cmatch 'The factory has no releases yet\.'
        if ($saysNone -and -not $ReleasesOpen) { 'The Version section says that the factory has no releases, and the releases item is closed.' }
        if (-not $saysNone -and $ReleasesOpen) { 'The Version section does not say that the factory has no releases yet, and the releases item is open.' }
    }

    function Get-SfItemFileProblem {
        <# Each item ID in $Text that does not have exactly one item file in $BacklogRoot. #>
        param([string]$Text, [string]$BacklogRoot)
        $ids = @([regex]::Matches($Text, '\bSF-[A-Z0-9]+(?:-[A-Z0-9]+)*-[0-9]+\b') | ForEach-Object { $_.Value } | Sort-Object -Unique)
        foreach ($id in $ids) {
            $files = @(Get-ChildItem -LiteralPath $BacklogRoot -Filter ($id.ToLowerInvariant() + '-*.md'))
            if ($files.Count -ne 1) { "The item $id has $($files.Count) item files." }
        }
    }

    function Get-SfItemFiledOrNotedBy {
        <#
            The ID of each item whose file says "Filed <date> by <By>", or
            has a heading "## Added <date> (<By>)", in the order of the file
            names. An item that only names <By> in its text is not one.
        #>
        param([string]$By, [string]$BacklogRoot)
        $id = [regex]::Escape($By)
        foreach ($file in @(Get-ChildItem -LiteralPath $BacklogRoot -Filter '*.md' | Sort-Object Name)) {
            $text = [System.IO.File]::ReadAllText($file.FullName)
            $filed = $text -cmatch ('(?m)^\*\*[A-Z]+[^\r\n]*\bFiled [0-9]{4}-[0-9]{2}-[0-9]{2} by ' + $id + '(?![0-9A-Z-])')
            $noted = $text -cmatch ('(?m)^## Added [0-9]{4}-[0-9]{2}-[0-9]{2} \(' + $id + '\)\s*$')
            if (-not ($filed -or $noted)) { continue }
            $first = [regex]::Match($text, '^# (SF-[A-Z0-9-]+):')
            if ($first.Success) { $first.Groups[1].Value }
        }
    }

    function Get-SfItemNotNamingSection {
        <# Each item of $Id whose file does not say "design section <Number>", also at the start of a sentence. #>
        param([string[]]$Id, [string]$Number, [string]$BacklogRoot)
        foreach ($one in $Id) {
            $files = @(Get-ChildItem -LiteralPath $BacklogRoot -Filter ($one.ToLowerInvariant() + '-*.md'))
            if ($files.Count -ne 1) { "The item $one has $($files.Count) item files."; continue }
            $flat = [System.IO.File]::ReadAllText($files[0].FullName) -replace '\s+', ' '
            if ($flat -cnotmatch ('[Dd]esign section ' + [regex]::Escape($Number) + '(?![0-9a-z])')) { "The item $one does not name design section $Number." }
        }
    }

    # SF-AGENT-INSTALL-1: the prompts that the owner copies, and the one
    # agent guide that they name.
    $script:agentGuideRel = 'docs/agent-guide.md'
    $script:agentGuideFile = Join-Path $script:repoRoot $script:agentGuideRel
    $script:agentGuide = if (Test-Path -LiteralPath $script:agentGuideFile -PathType Leaf) { [System.IO.File]::ReadAllText($script:agentGuideFile) } else { '' }
    # The four tasks of the item. Plan: the task can change the target, so
    # its prompt names a plan-only run. Section: the README section that
    # starts with the prompt.
    $script:agentTasks = @(
        @{ Task = 'Install into a new repository'; Plan = $true; Section = '## Install' }
        @{ Task = 'Install into an existing repository'; Plan = $true; Section = '## Install' }
        @{ Task = 'Run a health check'; Plan = $false; Section = '## Install' }
        @{ Task = 'Update to the newest release'; Plan = $true; Section = '## Update the factory' }
    )
    # What each prompt says about the owner: what the agent asks first, what
    # only the owner does, and what the agent never touches. The item and
    # design section 16 give the list.
    $script:agentOwnerRules = @(
        @{ What = 'what the agent may run'; Pattern = 'Run only these: the tools of the Software Factory, gh for a read, and git in the folder of the Software Factory\.' }
        @{ What = 'ask before anything that costs money'; Pattern = 'Ask me before[^.]*costs money' }
        @{ What = 'the owner changes a setting on GitHub'; Pattern = 'Ask me to[^.]*setting on GitHub' }
        @{ What = 'the owner makes a GitHub App'; Pattern = 'Ask me to[^.]*GitHub App' }
        @{ What = 'the owner enters a secret'; Pattern = 'Ask me to[^.]*secret' }
        @{ What = 'the owner makes a task in the Claude app'; Pattern = 'Ask me to[^.]*task in the Claude app' }
        @{ What = 'never a private key or a secret value'; Pattern = 'Never read or write a private key or a secret value' }
    )

    function Get-SfAgentPrompt {
        <#
            Each prompt of a document: a line '**Prompt: <task>**', then a
            fenced block that starts with ```text. Text is $null when the
            label has no such block after it, or the block does not close.
        #>
        param([string]$Text)
        $lines = $Text -split "`r?`n"
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $label = [regex]::Match($lines[$i], '^\*\*Prompt: (.+?)\*\*\s*$')
            if (-not $label.Success) { continue }
            $j = $i + 1
            while ($j -lt $lines.Count -and -not $lines[$j].Trim()) { $j++ }
            $body = $null
            if ($j -lt $lines.Count -and $lines[$j] -ceq '```text') {
                $found = [System.Collections.Generic.List[string]]::new()
                $k = $j + 1
                while ($k -lt $lines.Count -and -not $lines[$k].StartsWith('```')) { $found.Add($lines[$k]); $k++ }
                if ($k -lt $lines.Count) { $body = $found -join "`n" }
            }
            [pscustomobject]@{ Task = $label.Groups[1].Value; Text = $body }
        }
    }

    function Get-SfAgentPromptProblem {
        <#
            The problems of one prompt. It names the agent guide and its own
            task, which is a heading of the guide. Each script and each
            command that it names is a tool of the factory, read with
            Get-Command, with each parameter that the prompt shows. A prompt
            of a task that can change the target names a run with -PlanOnly.
            The last line names Test-SfFactoryReady. The prompt says each
            owner rule.
        #>
        param([string]$Task, [string]$Body, [bool]$Plan, [string]$GuideText, [string]$GuideRel, [object[]]$OwnerRule)
        if (-not $Body.Trim()) { "The prompt '$Task' has no text in a text block."; return }
        if (-not $Body.Contains($GuideRel)) { "The prompt '$Task' does not name the agent guide $GuideRel." }
        if ($null -eq (Get-SfMarkdownSection -Text $GuideText -Heading "## $Task")) { "The agent guide does not have the heading '## $Task' one time." }
        if (-not $Body.Contains('"' + $Task + '"')) { "The prompt '$Task' does not name its task in quotation marks." }

        # Each script (a token that ends in .ps1) and each command name
        # (Verb-SfNoun), with the parameters that follow it at once.
        $mention = [regex]'(?:(?<script>[A-Za-z0-9_./<>-]*\.ps1)|(?<![A-Za-z0-9/.-])(?<cmd>[A-Z][a-z]+-Sf[A-Za-z]+))(?<flags>(?:[ \t]+-[A-Z][A-Za-z]+)*)'
        $named = [System.Collections.Generic.List[object]]::new()
        $planRun = $false
        foreach ($m in $mention.Matches($Body)) {
            $shownName = if ($m.Groups['script'].Success) { $m.Groups['script'].Value } else { $m.Groups['cmd'].Value }
            if ($m.Groups['script'].Success) {
                $rel = $shownName -replace '^\./', ''
                if ($rel -notmatch '^tools/[A-Za-z]+-Sf[A-Za-z]+\.ps1$') { "The prompt '$Task' names the script $shownName, which is not a tool of the factory."; continue }
                $cmd = Resolve-SfReadmeCommand -Name "./$rel"
            }
            else { $cmd = Resolve-SfReadmeCommand -Name $shownName }
            if ($null -eq $cmd -or $cmd -eq 'missing') { "The prompt '$Task' names $shownName, which does not exist."; continue }
            $named.Add($cmd)
            foreach ($flag in @($m.Groups['flags'].Value -split '\s+' | Where-Object { $_ })) {
                $flagName = $flag.Substring(1)
                if (-not $cmd.Parameters.ContainsKey($flagName)) { "The prompt '$Task' : $shownName has no parameter $flag."; continue }
                if ($flagName -eq 'PlanOnly') { $planRun = $true }
            }
        }
        if (-not $named.Count) { "The prompt '$Task' names no tool of the factory." }

        # A parameter that stands alone in a sentence belongs to a tool that
        # the prompt names.
        $rest = $mention.Replace($Body, ' ')
        foreach ($m in [regex]::Matches($rest, '(?<![A-Za-z0-9<|/-])-([A-Z][A-Za-z]+)')) {
            $flagName = $m.Groups[1].Value
            if (-not @($named | Where-Object { $_.Parameters.ContainsKey($flagName) }).Count) { "The prompt '$Task' : no tool that it names has the parameter -$flagName." }
        }

        # A choice placeholder such as <claude|copilot|both>: one parameter of
        # a named tool accepts each of its values.
        foreach ($m in [regex]::Matches($Body, '<([A-Za-z0-9-]+(?:\|[A-Za-z0-9-]+)+)>')) {
            $choices = @($m.Groups[1].Value -split '\|')
            $sets = @($named | ForEach-Object { $_.Parameters.Values } | ForEach-Object { $_.Attributes } | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] })
            $fits = @($sets | Where-Object { $valid = $_.ValidValues; @($choices | Where-Object { $_ -cnotin $valid }).Count -eq 0 })
            if (-not $fits.Count) { "The prompt '$Task' : no tool that it names accepts each value of $($m.Value)." }
        }

        if ($Plan -and -not $planRun) { "The prompt '$Task' can change the target, and it names no run with -PlanOnly." }
        if ($Plan -and $Body -cnotmatch 'before you change anything[^.]*wait for my yes') { "The prompt '$Task' does not say: show the plan before you change anything, and wait for my yes." }
        $lastLine = @($Body -split "`n" | Where-Object { $_.Trim() })[-1]
        if ($lastLine -cnotmatch '(?<![A-Za-z0-9/.-])Test-SfFactoryReady(?![A-Za-z])') { "The prompt '$Task' does not end with Test-SfFactoryReady." }
        foreach ($rule in $OwnerRule) {
            if ($Body -cnotmatch $rule.Pattern) { "The prompt '$Task' does not say: $($rule.What)." }
        }
    }

    function Get-SfAgentGuideCommandProblem {
        <#
            Each command line of the agent guide that the prompts do not
            allow. The prompts allow the tools of the factory, gh for a read,
            and git in the factory folder: a read, and a fast-forward pull.
        #>
        param([string[]]$Line)
        $allowed = @(
            '^\./tools/[A-Za-z]+-Sf[A-Za-z]+\.ps1(?:\s|$)'
            '^[A-Z][a-z]+-Sf[A-Za-z]+(?:\s|$)'
            '^Import-Module \./src/SoftwareFactory/SoftwareFactory\.psd1(?:\s|$)'
            '^gh repo clone\s'
            '^gh auth status$'
            '^gh pr list\s'
            '^git rev-parse\s'
            '^git diff\s'
            '^git switch main$'
            '^git pull --ff-only$'
        )
        foreach ($one in $Line) {
            $text = $one.Trim()
            if (-not $text) { continue }
            if (-not @($allowed | Where-Object { $text -cmatch $_ }).Count) { "The agent guide runs '$text', which the prompts do not allow." }
        }
    }

    function Get-SfBeforeMergeRow {
        <# The rows of the table in the guide section "Before the owner merges the bootstrap pull request": Line and Result. #>
        param([string]$Text)
        $section = Get-SfMarkdownSection -Text $Text -Heading '## Before the owner merges the bootstrap pull request'
        if ($null -eq $section) { return }
        foreach ($row in ($section -split "`n")) {
            $cells = [regex]::Match($row, '^\| ([^|]+?) \| (Passed|Missing|Not known) \|')
            if ($cells.Success) { [pscustomobject]@{ Line = $cells.Groups[1].Value; Result = $cells.Groups[2].Value } }
        }
    }

    function Get-SfAgentClaimProblem {
        <#
            A claim about the prompts that no run measured (CLAUDE.md hard
            rules 13 and 14). The text does not say that a prompt works in a
            tool. It says "No run shows it yet." exactly while the sandbox
            run is open. It says what a prompt tells the agent, not what the
            agent does. It names GitHub Copilot CLI as the product on the PC.
        #>
        param([string]$Text, [bool]$SandboxOpen)
        if ($Text -cmatch '[Pp]rompt works in') { 'The text says that a prompt works in a tool. No run measured that.' }
        $says = $Text.Contains('No run shows it yet.')
        if ($SandboxOpen -and -not $says) { 'The sandbox run is open, and the text does not say "No run shows it yet."' }
        if (-not $SandboxOpen -and $says) { 'The sandbox run is recorded, and the text still says "No run shows it yet."' }
        if ($Text -cmatch '(?m)^- The agent (?:shows|asks|tells|never)\b') { 'A list line says what the agent does as a fact. Say what the prompt tells the agent.' }
        if ($Text -cmatch 'GitHub Copilot on your PC') { 'The text says "GitHub Copilot on your PC". The product on a PC is GitHub Copilot CLI.' }
    }

    function Get-SfAgentPromptPlaceProblem {
        <#
            A README section starts with its prompts: each prompt of the
            section is under the first '### ' heading of the section, and no
            powershell block of the section comes before it.
        #>
        param([string]$Text, [string]$Section, [string[]]$Task)
        $body = Get-SfMarkdownSection -Text $Text -Heading $Section
        if ($null -eq $body) { "The document does not have the section '$Section' one time."; return }
        $lines = $body -split "`n"
        $headings = @(for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].StartsWith('### ')) { $i } })
        $firstCommand = [array]::IndexOf($lines, '```powershell')
        foreach ($one in $Task) {
            $at = [array]::IndexOf($lines, "**Prompt: $one**")
            if ($at -lt 0) { "The section '$Section' does not have the prompt '$one'."; continue }
            if ($firstCommand -ge 0 -and $at -gt $firstCommand) { "The prompt '$one' comes after the commands of the section '$Section'." }
            if ($headings.Count -eq 0 -or $at -lt $headings[0] -or ($headings.Count -gt 1 -and $at -gt $headings[1])) { "The prompt '$one' is not under the first heading of the section '$Section'." }
        }
    }
}

Describe 'README links' {

    It 'reads links in the README' {
        # A matcher that finds nothing passes every file: the README has the
        # three pictures in two variants and many item links.
        $count = ([regex]::Matches($script:readme, '\]\(docs/backlog/[^)]+\)')).Count + ([regex]::Matches($script:readme, 'srcset="')).Count
        $count | Should -BeGreaterThan 8
    }

    It 'names only files and folders that exist' {
        @(Get-SfReadmeMissingLink -Text $script:readme -Root $script:repoRoot) | Should -BeNullOrEmpty
    }

    It 'finds each planted broken link: <Text>' -ForEach @(
        @{ Text = '[Coming](docs/backlog/sf-no-such-item-1-nothing.md): a thing.' }
        @{ Text = '<img alt="x" src="docs/images/readme/no-such-light.svg">' }
        @{ Text = '<source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/no-such-dark.svg">' }
        @{ Text = '[The design](docs/no-such-design.md#4-a-job-ticket)' }
    ) {
        @(Get-SfReadmeMissingLink -Text $Text -Root $script:repoRoot).Count | Should -Be 1
    }

    It 'passes planted good links: <Text>' -ForEach @(
        @{ Text = '[The design](docs/design.md#4-a-job-ticket)' }
        @{ Text = '[Scope](#scope) and [cli.github.com](https://cli.github.com)' }
        @{ Text = '[Work items](docs/backlog)' }
    ) {
        @(Get-SfReadmeMissingLink -Text $Text -Root $script:repoRoot) | Should -BeNullOrEmpty
    }
}

Describe 'README quick start: its length' {

    It 'has a section of the commands under Install with at most 12 lines' {
        $lines = Get-SfQuickStartLine -Text $script:readme
        $lines | Should -Not -BeNullOrEmpty -Because 'README.md needs the heading "### The commands, if you run them yourself" under "## Install"'
        $lines.Count | Should -BeLessOrEqual 12
    }

    It 'counts the lines of a planted section and stops at the next heading: <Name>' -ForEach @(
        @{ Name = 'a ### heading'; Next = '### Then' }
        @{ Name = 'a ## heading'; Next = '## Update' }
    ) {
        $planted = "# T`n`n## Install`n`n### The commands, if you run them yourself`n`n1. a`n2. b`n`n3. c`n$Next`nx`n"
        (Get-SfQuickStartLine -Text $planted).Count | Should -Be 3
    }

    It 'finds no section when the heading of the commands is not under Install, or is the old heading' {
        Get-SfQuickStartLine -Text "# T`n`n## Install`n`n### The commands`n`n1. a`n" | Should -BeNullOrEmpty
        $planted = "# T`n`n### The commands, if you run them yourself`n`n1. a`n`n## Install`n`nb`n"
        Get-SfQuickStartLine -Text $planted | Should -BeNullOrEmpty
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

    It 'finds each planted defect in a fragment' {
        # The review of SF-QUICK-START-1 found that a fragment with no command
        # was not checked: these three passed.
        $commands = @('./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -PlanOnly', 'Start-SfApp -Repository <owner>/<repo>')
        $planted = @(
            '-AcceptUnproven github-actions-coordinatr'
            '-NoBrowsr'
            '-Tools all'
            '-Tools <claude|copilot|gemini>'
            '-AcceptUnproven copilot-code-review, no-such-type'
        )
        foreach ($text in $planted) {
            (Test-SfReadmeCommand -CodeText (@($commands) + $text)).Problems.Count | Should -BeGreaterThan 0 -Because $text
        }
    }

    It 'passes planted correct fragments' {
        $commands = @('./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -PlanOnly', 'Start-SfApp -Repository <owner>/<repo>')
        $good = @('-AcceptUnproven github-actions-coordinator', '-NoBrowser', '-Tools claude', '-Tools <claude|copilot|both>', '-Minutes <n>', '-PlanOnly')
        (Test-SfReadmeCommand -CodeText (@($commands) + $good)).Problems | Should -BeNullOrEmpty
    }

    It 'checks each value of a choice placeholder in a command' {
        (Test-SfReadmeCommand -CodeText @('./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|gemini> -PlanOnly')).Problems.Count | Should -Be 1
        (Test-SfReadmeCommand -CodeText @('./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both> -PlanOnly')).Problems | Should -BeNullOrEmpty
    }

    It 'checks the parameter sets of a command: <What>' -ForEach @(
        # SF-APP-DEMO-1: Start-SfApp has two parameter sets, Repository (the
        # default) and Demo. A mandatory parameter is needed only in the set
        # that the shown parameters choose, as PowerShell chooses it.
        @{ What = 'the Demo set alone';                 Text = 'Start-SfApp -Demo';                                 Problems = 0; Says = $null }
        @{ What = 'the Demo set with a common choice';  Text = 'Start-SfApp -Demo -NoBrowser -Minutes <n>';         Problems = 0; Says = $null }
        @{ What = 'the Repository set';                 Text = 'Start-SfApp -Repository <owner>/<repo> -NoBrowser';  Problems = 0; Says = $null }
        @{ What = 'two sets at once';                   Text = 'Start-SfApp -Demo -Repository <owner>/<repo>';      Problems = 1; Says = '*no parameter set*' }
        @{ What = 'no set chosen: the default set needs -Repository'; Text = 'Start-SfApp -Minutes <n>';            Problems = 1; Says = '*needs -Repository.' }
    ) {
        $result = Test-SfReadmeCommand -CodeText @($Text)
        @($result.Problems).Count | Should -Be $Problems -Because ($result.Problems -join '; ')
        if ($Says) { $result.Problems[0] | Should -BeLike $Says }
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

Describe 'User guide: the same checks as the README' {

    It 'exists, and the README links it' {
        $script:guide | Should -Not -BeNullOrEmpty -Because 'docs/user-guide.md is the user guide'
        $script:readme | Should -Match '\]\(docs/user-guide\.md\)'
    }

    It 'finds and checks each factory command the guide shows' {
        $result = Test-SfReadmeCommand -CodeText @(Get-SfReadmeCodeText -Text $script:guide)
        foreach ($name in 'Start-SfApp', 'Test-SfFactoryReady', './tools/Merge-SfJob.ps1') {
            $result.Checked | Should -Contain $name
        }
    }

    It 'shows no parameter, value or work type that the command does not have' {
        $result = Test-SfReadmeCommand -CodeText @(Get-SfReadmeCodeText -Text $script:guide)
        $result.Problems | Should -BeNullOrEmpty
    }

    It 'reads links in the guide' {
        ([regex]::Matches($script:guide, '\]\((?:backlog|images/guide)/[^)]+\)')).Count | Should -BeGreaterThan 15
    }

    It 'names only files and folders that exist, from the docs folder' {
        @(Get-SfReadmeMissingLink -Text $script:guide -Root $script:guideRoot) | Should -BeNullOrEmpty
    }

    It 'finds a planted broken link read from the docs folder' {
        # The same link is good from the repository root and broken from docs:
        # the guide's links must be read from the docs folder.
        @(Get-SfReadmeMissingLink -Text '[The design](docs/design.md)' -Root $script:guideRoot).Count | Should -Be 1
        @(Get-SfReadmeMissingLink -Text '[The design](design.md)' -Root $script:guideRoot) | Should -BeNullOrEmpty
    }
}

Describe 'User guide: its own checks' {

    It 'has no problem of its own' {
        @(Get-SfGuideProblem -Text $script:guide) | Should -BeNullOrEmpty
    }

    It 'has a picture for many screens, and reads the headings of the contents' {
        ([regex]::Matches($script:guide, '!\[')).Count | Should -BeGreaterThan 15
        @(Get-SfGuideSlug -Text $script:guide) | Should -Contain '5-the-screens'
        @(Get-SfGuideSlug -Text $script:guide) | Should -Contain 'routing-rules'
    }

    It 'shows each picture of docs/images/guide, and each is at most 250 KB' {
        $files = @(Get-ChildItem -LiteralPath $script:guideImages -File)
        $files.Count | Should -BeGreaterThan 15
        foreach ($f in $files) {
            $script:guide | Should -Match ([regex]::Escape("](images/guide/$($f.Name))")) -Because "$($f.Name) is in docs/images/guide"
            $f.Length | Should -BeLessOrEqual $script:guideImageLimit -Because "$($f.Name) is $($f.Length) bytes"
            $f.Extension | Should -BeExactly '.png'
        }
    }

    It 'gives the GitHub anchor of a heading: <Heading>' -ForEach @(
        @{ Heading = '## 1. What the control panel is'; Slug = '1-what-the-control-panel-is' }
        @{ Heading = '### Pause the factory and remove the pause'; Slug = 'pause-the-factory-and-remove-the-pause' }
        @{ Heading = '## 8. When the page says Not known'; Slug = '8-when-the-page-says-not-known' }
    ) {
        @(Get-SfGuideSlug -Text $Heading) | Should -Be @($Slug)
    }

    It 'numbers a heading that repeats' {
        @(Get-SfGuideSlug -Text "## Live view`n## Live view") | Should -Be @('live-view', 'live-view-1')
    }

    It 'finds each planted problem: <What>' -ForEach @(
        @{ What = 'a link to no heading'; Text = "## One`n[Go](#two)" }
        @{ What = 'a picture with no alt text'; Text = '![](images/guide/live-view.png)' }
        @{ What = 'a picture with short alt text'; Text = '![Live view](images/guide/live-view.png)' }
        @{ What = 'a picture outside the guide folder'; Text = '![The Live view of the demo, with its stages.](images/readme/banner-light.svg)' }
        @{ What = 'an item ID in the text'; Text = ('Intake comes in SF-' + 'INTAKE-1.') }
        @{ What = 'a rejected word'; Text = 'Open your ' + 'inbox.' }
        @{ What = 'the word team'; Text = 'The ' + 'team works the backlog.' }
    ) {
        @(Get-SfGuideProblem -Text $Text).Count | Should -Be 1 -Because $What
    }

    It 'passes planted good text' {
        $good = @(
            '## Live view'
            '[Live view](#live-view) and [Coming](backlog/sf-intake-1-intake-makes-a-job-ticket-for-each-item-file.md).'
            '![The Live view of the demo, with its six stages.](images/guide/live-view.png)'
            'The label `factory:ready` and the example `APP-12`.'
            '```'
            'SF-NOT-PROSE-1 team'
            '```'
        ) -join "`n"
        @(Get-SfGuideProblem -Text $good) | Should -BeNullOrEmpty
    }
}

Describe 'Architecture document: the same checks as the user guide' {
    # SF-ARCHITECTURE-DOC-1: docs/architecture.md shows what is built on main,
    # with pictures. Its links, its commands and the links of its contents go
    # through the checks above. It is a developer document, so it may name
    # item IDs; it still has no rejected word and no "team".

    It 'exists, and the README links it in its text and in the documentation map' {
        $script:arch | Should -Not -BeNullOrEmpty -Because 'docs/architecture.md is the architecture document'
        $script:readme | Should -Match '\]\(docs/architecture\.md\)'
        $script:readme | Should -Match '(?m)^\| \[[^\]]+\]\(docs/architecture\.md\) \|'
    }

    It 'replaces the README line that named it as coming' {
        $script:readme | Should -Not -Match 'sf-architecture-doc-1-'
    }

    It 'finds and checks each factory command it shows in a fenced block' {
        $result = Test-SfReadmeCommand -CodeText @(Get-SfFencedCodeLine -Text $script:arch)
        foreach ($name in 'Invoke-SfCoordinatorRun', 'Start-SfApp', './tools/Merge-SfJob.ps1', './tools/Install-SfFactory.ps1') {
            $result.Checked | Should -Contain $name
        }
        $result.Problems | Should -BeNullOrEmpty
    }

    It 'reads commands from fenced blocks only, and finds a planted defect there' {
        $planted = "The step table is ``Get-SfNextStep``.`n``````powershell`nStart-SfApp -Repository <owner>/<repo> -Browser`n```````n"
        @(Get-SfFencedCodeLine -Text $planted) | Should -Be @('Start-SfApp -Repository <owner>/<repo> -Browser')
        (Test-SfReadmeCommand -CodeText @(Get-SfFencedCodeLine -Text $planted)).Problems.Count | Should -Be 1
    }

    It 'reads links, and names only files and folders that exist, from the docs folder' {
        ([regex]::Matches($script:arch, '\]\((?:backlog/|\.\./src/|\.\./tests/|design\.md)[^)]*\)')).Count | Should -BeGreaterThan 15
        @(Get-SfReadmeMissingLink -Text $script:arch -Root $script:guideRoot) | Should -BeNullOrEmpty
    }

    It 'links only headings of the design that exist' {
        $designSlugs = @(Get-SfGuideSlug -Text ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md'))))
        $anchors = @([regex]::Matches($script:arch, '\]\(design\.md#([^)\s]+)\)') | ForEach-Object { $_.Groups[1].Value })
        $anchors.Count | Should -BeGreaterThan 5
        @($anchors | Where-Object { $_ -cnotin $designSlugs }) | Should -BeNullOrEmpty
    }

    It 'has contents whose links each name a heading, and no rejected word' {
        ([regex]::Matches($script:arch, '\]\(#')).Count | Should -BeGreaterThan 6
        @(Get-SfArchitectureProblem -Text $script:arch) | Should -BeNullOrEmpty
    }

    It 'shows each picture of docs/images/architecture in a light and a dark variant, with the alt text of the picture' {
        $files = @(Get-ChildItem -LiteralPath $script:archImages -File -Filter '*.svg' -ErrorAction SilentlyContinue)
        $files.Count | Should -Be 4
        ([regex]::Matches($script:arch, '<picture>')).Count | Should -Be 2
        @(Get-SfArchitecturePictureProblem -Text $script:arch -Root $script:guideRoot) | Should -BeNullOrEmpty
        foreach ($f in $files) {
            $script:arch | Should -Match ([regex]::Escape("images/architecture/$($f.Name)")) -Because "$($f.Name) is in docs/images/architecture"
        }
    }

    It 'finds each planted problem: <What>' -ForEach @(
        @{ What = 'a link to no heading'; Text = "## One`n[Go](#two)" }
        @{ What = 'a rejected word'; Text = 'Open your ' + 'inbox.' }
        @{ What = 'the word team'; Text = 'The ' + 'team works the backlog.' }
    ) {
        @(Get-SfArchitectureProblem -Text $Text).Count | Should -Be 1 -Because $What
    }

    It 'finds each planted picture problem: <What>' -ForEach @(
        @{ What = 'no dark variant'; Text = '<picture><img alt="ALT" src="images/architecture/system-light.svg"></picture>' }
        @{ What = 'a dark variant of another picture'; Text = '<picture><source media="(prefers-color-scheme: dark)" srcset="images/architecture/job-flow-dark.svg"><img alt="ALT" src="images/architecture/system-light.svg"></picture>' }
        @{ What = 'an alt text that is not the text of the picture'; Text = '<picture><source media="(prefers-color-scheme: dark)" srcset="images/architecture/system-dark.svg"><img alt="ALT More words." src="images/architecture/system-light.svg"></picture>' }
        @{ What = 'a picture outside the folder'; Text = '<picture><source media="(prefers-color-scheme: dark)" srcset="images/readme/tools-dark.svg"><img alt="ALT" src="images/readme/tools-light.svg"></picture>' }
        @{ What = 'a picture file that is not there'; Text = '<picture><source media="(prefers-color-scheme: dark)" srcset="images/architecture/nothing-dark.svg"><img alt="ALT" src="images/architecture/nothing-light.svg"></picture>' }
        @{ What = 'no picture'; Text = 'Only words.' }
    ) {
        # ALT stands for the real text of the system picture, so only the
        # planted defect is wrong.
        $desc = Get-SfSvgDescription -Path (Join-Path $script:archImages 'system-light.svg')
        $desc | Should -Not -BeNullOrEmpty
        $planted = $Text.Replace('ALT', [System.Net.WebUtility]::HtmlEncode($desc))
        @(Get-SfArchitecturePictureProblem -Text $planted -Root $script:guideRoot).Count | Should -BeGreaterThan 0 -Because $What
    }

    It 'finds a picture whose own text is too short to say what it shows' {
        # The alt text matches the desc text of both files, but both are short.
        $folder = Join-Path $TestDrive 'images/architecture'
        $null = New-Item -ItemType Directory -Path $folder -Force
        foreach ($theme in 'light', 'dark') {
            [System.IO.File]::WriteAllText((Join-Path $folder "short-$theme.svg"), '<svg xmlns="http://www.w3.org/2000/svg"><title id="title">Short</title><desc id="desc">A picture.</desc></svg>')
        }
        $planted = '<picture><source media="(prefers-color-scheme: dark)" srcset="images/architecture/short-dark.svg"><img alt="A picture." src="images/architecture/short-light.svg"></picture>'
        @(Get-SfArchitecturePictureProblem -Text $planted -Root $TestDrive) | Should -Be @('The picture images/architecture/short-light.svg has no alt text that says what it shows.')
    }

    It 'passes a planted good picture' {
        $desc = Get-SfSvgDescription -Path (Join-Path $script:archImages 'system-light.svg')
        $good = '<picture><source media="(prefers-color-scheme: dark)" srcset="images/architecture/system-dark.svg"><img alt="' + [System.Net.WebUtility]::HtmlEncode($desc) + '" src="images/architecture/system-light.svg"></picture>'
        @(Get-SfArchitecturePictureProblem -Text $good -Root $script:guideRoot) | Should -BeNullOrEmpty
    }

    It 'each picture file names no outside font, image or script: <Name>' -ForEach @(
        @{ Name = 'system-light.svg' }, @{ Name = 'system-dark.svg' }, @{ Name = 'job-flow-light.svg' }, @{ Name = 'job-flow-dark.svg' }
    ) {
        $file = Join-Path $script:archImages $Name
        Test-Path -LiteralPath $file -PathType Leaf | Should -BeTrue
        $svg = [System.IO.File]::ReadAllText($file)
        $svg | Should -Not -Match '(?i)@import|@font-face|<script|<image|<foreignObject|href\s*=|url\(\s*["'']?https?:'
        $svg | Should -Match '<title id="title">[^<]+</title>'
    }
}

Describe 'README pictures: the alt text is the text of the picture' {
    # SF-README-LOOPS-1. The README pictures are SVG files in two variants.
    # GitHub shows the alt text to a reader who cannot see the picture, so it
    # must say what the picture says: it is the desc text of both files.

    BeforeAll {
        $script:readmeImages = Join-Path $script:repoRoot 'docs/images/readme'
        $script:readmeImageFolder = 'docs/images/readme'
    }

    It 'shows each picture of docs/images/readme in a light and a dark variant, with the alt text of the picture' {
        $files = @(Get-ChildItem -LiteralPath $script:readmeImages -File)
        # SF-README-ONE-PICTURE-1: one picture of the whole factory replaces
        # "How a job moves" and "The three loops", so 6 files and 3 pictures.
        $files.Count | Should -Be 6
        ([regex]::Matches($script:readme, '<picture>')).Count | Should -Be 3
        @(Get-SfArchitecturePictureProblem -Text $script:readme -Root $script:repoRoot -Folder $script:readmeImageFolder) | Should -BeNullOrEmpty
        foreach ($f in $files) {
            $f.Extension | Should -BeExactly '.svg'
            $script:readme | Should -Match ([regex]::Escape("$($script:readmeImageFolder)/$($f.Name)")) -Because "$($f.Name) is in docs/images/readme"
        }
    }

    It 'shows the whole factory in one picture, under its own heading' {
        # SF-README-ONE-PICTURE-1: the owner asked for one picture of the
        # entire factory, not two. The old headings and files are gone.
        $lines = $script:readme -split "`r?`n"
        $works = [array]::IndexOf($lines, '## How the factory works')
        $tools = [array]::IndexOf($lines, '## Supported tools (summary)')
        $works | Should -BeGreaterThan 0
        $tools | Should -BeGreaterThan $works
        [array]::IndexOf($lines, '## How a job moves') | Should -Be -1
        [array]::IndexOf($lines, '## The three loops') | Should -Be -1
        $section = ($lines[$works..($tools - 1)]) -join "`n"
        ([regex]::Matches($section, '<picture>')).Count | Should -Be 1
        $section | Should -Match 'src="docs/images/readme/factory-loops-light\.svg"'
        $section | Should -Match 'srcset="docs/images/readme/factory-loops-dark\.svg"'
        foreach ($old in 'job-flow-light.svg', 'job-flow-dark.svg', 'three-loops-light.svg', 'three-loops-dark.svg') {
            Test-Path -LiteralPath (Join-Path $script:readmeImages $old) | Should -BeFalse -Because "$old is replaced by the one picture"
        }
    }

    It 'the design shows the same picture of the whole factory, with the alt text of the picture' {
        # Design section 14.9: the picture of the whole factory is the README's
        # SVG file. The design is in docs, so its folder is images/readme.
        $design = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/design.md'))
        $blocks = @([regex]::Matches($design, '(?s)<picture>(.*?)</picture>'))
        $blocks.Count | Should -Be 1
        $blocks[0].Value | Should -Match 'src="images/readme/factory-loops-light\.svg"'
        @(Get-SfArchitecturePictureProblem -Text $design -Root $script:guideRoot -Folder 'images/readme') | Should -BeNullOrEmpty
    }

    It 'every link to the README picture names its heading' {
        $guide = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'docs/user-guide.md'))
        $guide | Should -Match ([regex]::Escape('../README.md#how-the-factory-works'))
        $guide | Should -Not -Match ([regex]::Escape('README.md#the-three-loops'))
        $script:readme | Should -Not -Match ([regex]::Escape('(#the-three-loops)'))
        $script:readme | Should -Not -Match ([regex]::Escape('(#how-a-job-moves)'))
    }

    It 'finds each planted picture problem in the README folder: <What>' -ForEach @(
        @{ What = 'no dark variant'; Text = '<picture><img alt="ALT" src="docs/images/readme/banner-light.svg"></picture>' }
        @{ What = 'a dark variant of another picture'; Text = '<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/tools-dark.svg"><img alt="ALT" src="docs/images/readme/banner-light.svg"></picture>' }
        @{ What = 'an alt text that is not the text of the picture'; Text = '<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/banner-dark.svg"><img alt="ALT More words." src="docs/images/readme/banner-light.svg"></picture>' }
        @{ What = 'a picture of another folder'; Text = '<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/architecture/system-dark.svg"><img alt="ALT" src="docs/images/architecture/system-light.svg"></picture>' }
    ) {
        # ALT stands for the real text of the banner, so only the planted
        # defect is wrong.
        $desc = Get-SfSvgDescription -Path (Join-Path $script:readmeImages 'banner-light.svg')
        $desc | Should -Not -BeNullOrEmpty
        $planted = $Text.Replace('ALT', [System.Net.WebUtility]::HtmlEncode($desc))
        @(Get-SfArchitecturePictureProblem -Text $planted -Root $script:repoRoot -Folder $script:readmeImageFolder).Count | Should -BeGreaterThan 0 -Because $What
    }

    It 'passes a planted good README picture' {
        $desc = Get-SfSvgDescription -Path (Join-Path $script:readmeImages 'banner-light.svg')
        $good = '<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/banner-dark.svg"><img alt="' + [System.Net.WebUtility]::HtmlEncode($desc) + '" src="docs/images/readme/banner-light.svg"></picture>'
        @(Get-SfArchitecturePictureProblem -Text $good -Root $script:repoRoot -Folder $script:readmeImageFolder) | Should -BeNullOrEmpty
    }

    It 'each picture file is valid XML, has a title, and names no outside font, image or script' {
        $files = @(Get-ChildItem -LiteralPath $script:readmeImages -File -Filter '*.svg')
        $files.Count | Should -BeGreaterThan 0
        foreach ($f in $files) {
            $svg = [System.IO.File]::ReadAllText($f.FullName)
            { [xml]$svg } | Should -Not -Throw -Because "$($f.Name) must be valid XML"
            $svg | Should -Not -Match '(?i)@import|@font-face|<script|<image|<foreignObject|href\s*=|url\(\s*["'']?https?:' -Because $f.Name
            $svg | Should -Match '<title id="title">[^<]+</title>' -Because $f.Name
        }
    }

    It 'the light and the dark variant of a picture have the same text' {
        # A fact changed in one variant only is a picture that says two things.
        $light = @(Get-ChildItem -LiteralPath $script:readmeImages -File -Filter '*-light.svg')
        # SF-README-ONE-PICTURE-1: banner, factory-loops and tools.
        $light.Count | Should -Be 3
        foreach ($f in $light) {
            $darkFile = Join-Path $script:readmeImages ($f.Name -replace '-light\.svg$', '-dark.svg')
            $words = foreach ($file in $f.FullName, $darkFile) {
                (([xml][System.IO.File]::ReadAllText($file)).DocumentElement.InnerText -replace '\s+', ' ').Trim()
            }
            $words[0].Length | Should -BeGreaterThan 50
            $words[1] | Should -BeExactly $words[0] -Because $f.Name
        }
    }

    It 'writes the possessive of a company name with its apostrophe' {
        $texts = @($script:readme) + @(Get-ChildItem -LiteralPath $script:readmeImages -File -Filter '*.svg' | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) })
        $pattern = '\b(?:Anthropic|GitHub|Microsoft)s\b'
        ('in Anthropic' + 's cloud') | Should -Match $pattern
        "in Anthropic's cloud, on GitHub's page" | Should -Not -Match $pattern
        # The README and its 6 picture files (SF-README-ONE-PICTURE-1).
        $texts.Count | Should -Be 7
        @($texts | ForEach-Object { [regex]::Matches($_, $pattern) } | ForEach-Object { $_.Value }) | Should -BeNullOrEmpty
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

Describe 'README and design: the guard is a rule of the factory, not a rule of GitHub (SF-MERGE-IDENTITY-BYPASS-1)' {
    # Review finding SR-02, part 2: GitHub knows nothing of the guard. Until
    # a ruleset lets only the merge GitHub App change main, and a sandbox
    # probe proves it, the README and the design say so in one sentence.

    BeforeAll {
        $script:bypassItem = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'docs/backlog') -Filter 'sf-merge-identity-bypass-1-*.md')
        $script:factoryRule = 'The guard is a rule of the factory, not a rule of GitHub'
    }

    It 'the item has one file' {
        $script:bypassItem.Count | Should -Be 1
    }

    It 'says the sentence in <Rel> exactly while SF-MERGE-IDENTITY-BYPASS-1 is open' -ForEach @(
        @{ Rel = 'README.md' }
        @{ Rel = 'docs/design.md' }
    ) {
        $open = [System.IO.File]::ReadAllText($script:bypassItem[0].FullName) -match '\*\*OPEN\.\*\*'
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $Rel))
        $text.Contains($script:factoryRule) | Should -Be $open
    }

    It 'while the item is open, the README says it in the list under the first picture, beside the guard' {
        $open = [System.IO.File]::ReadAllText($script:bypassItem[0].FullName) -match '\*\*OPEN\.\*\*'
        if (-not $open) { return }
        $script:readme | Should -Match '(?m)^- The guard is tested code\. No AI model can change its rules\. The guard is a rule of the factory, not a rule of GitHub\.'
    }
}

Describe 'How the factory changes: the design section and the README (SF-FACTORY-EVOLVE-1)' {

    BeforeAll {
        $script:changeHeading = Get-SfDesignChangeHeading -DesignText $script:designText
        # The items that build the parts of the section: each item that
        # SF-FACTORY-EVOLVE-1 filed, and each item that got a dated note from
        # it. The list comes from the item files, so an item with a new note
        # cannot be left out of it (review of SF-FACTORY-EVOLVE-1: a list
        # kept by hand had 7 of the 16 items).
        $script:changeItems = @(Get-SfItemFiledOrNotedBy -By 'SF-FACTORY-EVOLVE-1' -BacklogRoot $script:backlogRoot)
    }

    It 'the design has one section "How the factory changes"' {
        $script:changeHeading | Should -Not -BeNullOrEmpty
        $script:changeHeading.Slug | Should -Match '^[0-9]+[a-z]?-how-the-factory-changes$'
    }

    It 'finds the heading only when it is there one time: <Name>' -ForEach @(
        @{ Name = 'one'; Text = "## 8. Versions`n`n## 15. How the factory changes`ntext"; Want = '15' }
        @{ Name = 'none'; Text = "## 8. Versions`n### How the factory changes`n"; Want = $null }
        @{ Name = 'two'; Text = "## 15. How the factory changes`n## 16. How the factory changes`n"; Want = $null }
        @{ Name = 'a longer heading'; Text = "## 15. How the factory changes its mind`n"; Want = $null }
    ) {
        $got = Get-SfDesignChangeHeading -DesignText $Text
        if ($null -eq $Want) { $got | Should -BeNullOrEmpty } else { $got.Number | Should -Be $Want }
    }

    It 'the README links only headings of the design that exist' {
        ([regex]::Matches($script:readme, '\]\(docs/design\.md#')).Count | Should -BeGreaterThan 1
        @(Get-SfDesignAnchorProblem -Text $script:readme -DesignText $script:designText) | Should -BeNullOrEmpty
    }

    It 'finds a planted link to a heading that the design does not have, and passes a good one' {
        $design = "## 4. A job ticket`n`n## 15. How the factory changes`n"
        @(Get-SfDesignAnchorProblem -Text '[a](docs/design.md#15-how-the-factory-changed)' -DesignText $design).Count | Should -Be 1
        @(Get-SfDesignAnchorProblem -Text '[a](docs/design.md#15-how-the-factory-changes) and [b](docs/design.md#4-a-job-ticket)' -DesignText $design) | Should -BeNullOrEmpty
    }

    It 'the README section "<Heading>" links the design section' -ForEach @(
        @{ Heading = '## Update the factory' }
        @{ Heading = '## Version' }
    ) {
        $section = Get-SfMarkdownSection -Text $script:readme -Heading $Heading
        $section | Should -Not -BeNullOrEmpty
        $section.Contains("](docs/design.md#$($script:changeHeading.Slug))") | Should -BeTrue
    }

    It 'reads one section and stops at the next heading of the same level' {
        $text = "## A`none`n### A1`ntwo`n``````text`n## not a heading`n```````n## B`nthree`n"
        $got = Get-SfMarkdownSection -Text $text -Heading '## A'
        $got | Should -Match 'one'
        $got | Should -Match 'two'
        $got | Should -Match 'not a heading'
        $got | Should -Not -Match 'three'
        Get-SfMarkdownSection -Text $text -Heading '## C' | Should -BeNullOrEmpty
        Get-SfMarkdownSection -Text "## A`n## A`n" -Heading '## A' | Should -BeNullOrEmpty
    }

    It 'the Version section says the version of the module manifest, and "no releases yet" exactly while SF-FACTORY-RELEASES-1 is open' {
        $script:manifestVersion | Should -Match '^[0-9]+\.[0-9]+\.[0-9]+$'
        $item = @(Get-ChildItem -LiteralPath $script:backlogRoot -Filter 'sf-factory-releases-1-*.md')
        $item.Count | Should -Be 1
        $open = [System.IO.File]::ReadAllText($item[0].FullName) -match '\*\*OPEN\.\*\*'
        @(Get-SfReadmeVersionProblem -Text $script:readme -ManifestVersion $script:manifestVersion -ReleasesOpen $open) | Should -BeNullOrEmpty
    }

    It 'finds each planted problem of the Version section: <What>' -ForEach @(
        @{ What = 'another version'; Text = "## Version`n`nThe module version is 0.2.0. The factory has no releases yet.`n"; Open = $true; Count = 1 }
        @{ What = 'no version'; Text = "## Version`n`nThe factory has no releases yet.`n"; Open = $true; Count = 1 }
        @{ What = 'the version in another section'; Text = "## Version`n`nThe factory has no releases yet.`n`n## Licence`n`nThe module version is 0.1.0.`n"; Open = $true; Count = 1 }
        @{ What = 'no releases, and the item is closed'; Text = "## Version`n`nThe module version is 0.1.0. The factory has no releases yet.`n"; Open = $false; Count = 1 }
        @{ What = 'releases, and the item is open'; Text = "## Version`n`nThe module version is 0.1.0.`n"; Open = $true; Count = 1 }
        @{ What = 'no section'; Text = "## Licence`n`nThe module version is 0.1.0.`n"; Open = $true; Count = 1 }
        @{ What = 'a good section, item open'; Text = "## Version`n`nThe module version is 0.1.0. The factory has no releases yet.`n"; Open = $true; Count = 0 }
        @{ What = 'a good section, item closed'; Text = "## Version`n`nThe module version is 0.1.0.`n"; Open = $false; Count = 0 }
    ) {
        @(Get-SfReadmeVersionProblem -Text $Text -ManifestVersion '0.1.0' -ReleasesOpen $Open).Count | Should -Be $Count
    }

    It 'finds each item that SF-FACTORY-EVOLVE-1 filed or gave a note, from the item files' {
        # The two items that the item's proof names, one new item, and a count
        # that a matcher which finds nothing cannot reach.
        $script:changeItems | Should -Contain 'SF-FACTORY-RELEASES-1'
        $script:changeItems | Should -Contain 'SF-ACTIONS-WORKFLOW-UPDATE-1'
        $script:changeItems | Should -Contain 'SF-FACTORY-UPDATE-JOB-1'
        $script:changeItems.Count | Should -BeGreaterThan 15
    }

    It 'finds a planted item by its Filed line or its note heading, and no other item' {
        $folder = Join-Path $TestDrive 'backlog-by'
        $null = New-Item -ItemType Directory -Path $folder
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-filed-1-x.md'), "# SF-FILED-1: x`n`n**OPEN.** Filed 2026-12-04 by SF-MAKER-1, from its review. Kind: code.`n")
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-noted-1-x.md'), "# SF-NOTED-1: x`n`n**OPEN.** Filed 2026-11-29 by SF-OLD-1.`n`n## Added 2026-12-04 (SF-MAKER-1)`n`ntext`n")
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-names-1-x.md'), "# SF-NAMES-1: x`n`n**OPEN.** Filed 2026-11-29 by SF-OLD-1.`n`nSF-MAKER-1 builds on this. Filed by SF-MAKER-10.`n")
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-ten-1-x.md'), "# SF-TEN-1: x`n`n**OPEN.** Filed 2026-12-04 by SF-MAKER-10. Kind: code.`n`n## Added 2026-12-04 (SF-MAKER-10)`n")
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-maker-1-x.md'), "# SF-MAKER-1: x`n`n**DONE 2026-12-04.**`n")
        @(Get-SfItemFiledOrNotedBy -By 'SF-MAKER-1' -BacklogRoot $folder) | Should -Be @('SF-FILED-1', 'SF-NOTED-1')
    }

    It 'each item that builds a part names the design section' {
        @(Get-SfItemNotNamingSection -Id $script:changeItems -Number $script:changeHeading.Number -BacklogRoot $script:backlogRoot) | Should -BeNullOrEmpty
    }

    It 'finds a planted item that does not name the section, and reads a name that a line break splits' {
        $folder = Join-Path $TestDrive 'backlog-names'
        $null = New-Item -ItemType Directory -Path $folder
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-good-1-x.md'), "# SF-GOOD-1: x`n`nSee design`nsection 15.`n")
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-other-1-x.md'), "# SF-OTHER-1: x`n`nSee design section 150 and design section 1.`n")
        [System.IO.File]::WriteAllText((Join-Path $folder 'sf-start-1-x.md'), "# SF-START-1: x`n`nDesign section 15 holds it.`n")
        @(Get-SfItemNotNamingSection -Id 'SF-GOOD-1', 'SF-START-1' -Number '15' -BacklogRoot $folder) | Should -BeNullOrEmpty
        @(Get-SfItemNotNamingSection -Id 'SF-OTHER-1' -Number '15' -BacklogRoot $folder).Count | Should -Be 1
        @(Get-SfItemNotNamingSection -Id 'SF-NONE-1' -Number '15' -BacklogRoot $folder).Count | Should -Be 1
    }

    It 'each item that the design section names has one item file' {
        $section = Get-SfMarkdownSection -Text $script:designText -Heading $script:changeHeading.Heading
        # A matcher that finds nothing passes: the section names many items.
        ([regex]::Matches($section, '\bSF-[A-Z0-9-]+-[0-9]+\b')).Count | Should -BeGreaterThan 15
        @(Get-SfItemFileProblem -Text $section -BacklogRoot $script:backlogRoot) | Should -BeNullOrEmpty
    }

    It 'finds a planted item ID that has no item file' {
        @(Get-SfItemFileProblem -Text 'SF-FACTORY-EVOLVE-1 and SF-NO-SUCH-ITEM-9.' -BacklogRoot $script:backlogRoot) | Should -Be 'The item SF-NO-SUCH-ITEM-9 has 0 item files.'
    }
}

Describe 'An AI agent installs, updates and checks the factory: the prompts and the agent guide (SF-AGENT-INSTALL-1)' {

    BeforeAll {
        $script:readmePrompts = @(Get-SfAgentPrompt -Text $script:readme)
        $script:guidePrompts = @(Get-SfAgentPrompt -Text $script:guide)
        $script:agentHeading = '## 16. An AI agent installs, updates and checks the factory'
        $script:agentSlug = @(Get-SfGuideSlug -Text $script:agentHeading)[0]
        # One good prompt and a guide with its heading: each planted defect
        # below changes one thing of it.
        $script:plantedGuide = "# Guide`n`n## Install into a new repository`n`ntext`n"
        $script:plantedPrompt = @(
            'Install the Software Factory into my new GitHub repository <owner>/<repo>.'
            'My tools: <claude|copilot|both>.'
            'Read docs/agent-guide.md first, and do only its task "Install into a new repository".'
            'Run only these: the tools of the Software Factory, gh for a read, and git in the folder of the Software Factory.'
            'Show me the plan of tools/Install-SfFactory.ps1 -PlanOnly before you change anything, and wait for my yes.'
            'Ask me before anything that costs money.'
            'Ask me to do these steps myself: change a setting on GitHub, make a GitHub App, enter a secret, make a scheduled task in the Claude app.'
            'Never read or write a private key or a secret value.'
            'End with Test-SfFactoryReady, and tell me in plain words what is left.'
        ) -join "`n"
        function Get-SfPlantedPromptProblem {
            param([string]$Body, [bool]$Plan = $true)
            @(Get-SfAgentPromptProblem -Task 'Install into a new repository' -Body $Body -Plan $Plan -GuideText $script:plantedGuide -GuideRel 'docs/agent-guide.md' -OwnerRule $script:agentOwnerRules)
        }
    }

    It 'the README has one prompt for each of the four tasks, and no other' {
        @($script:readmePrompts | ForEach-Object Task) | Should -Be @($script:agentTasks | ForEach-Object { $_.Task })
    }

    It 'the README prompt "<Task>" has no problem' -ForEach @(
        @{ Task = 'Install into a new repository' }
        @{ Task = 'Install into an existing repository' }
        @{ Task = 'Run a health check' }
        @{ Task = 'Update to the newest release' }
    ) {
        $spec = @($script:agentTasks | Where-Object { $_.Task -ceq $Task })
        $spec.Count | Should -Be 1
        $prompt = @($script:readmePrompts | Where-Object { $_.Task -ceq $Task })
        $prompt.Count | Should -Be 1
        $script:agentGuide | Should -Not -BeNullOrEmpty -Because 'docs/agent-guide.md is the agent guide'
        @(Get-SfAgentPromptProblem -Task $Task -Body ([string]$prompt[0].Text) -Plan $spec[0].Plan -GuideText $script:agentGuide -GuideRel $script:agentGuideRel -OwnerRule $script:agentOwnerRules) | Should -BeNullOrEmpty
    }

    It 'the README prompts name the tools that the manual commands use' {
        # The checks above pass a prompt that names any tool. The install,
        # the update and the health check each have their own.
        foreach ($prompt in $script:readmePrompts) {
            $wants = if ($prompt.Task -ceq 'Run a health check') { @('Test-SfFactoryReady') } else { @('tools/Install-SfFactory.ps1 -PlanOnly', 'Test-SfFactoryReady') }
            foreach ($want in $wants) { ([string]$prompt.Text).Contains($want) | Should -BeTrue -Because "$($prompt.Task) names $want" }
        }
        $script:readmePrompts.Count | Should -Be 4
    }

    It 'passes the planted good prompt' {
        @(Get-SfPlantedPromptProblem -Body $script:plantedPrompt) | Should -BeNullOrEmpty
    }

    It 'finds each planted defect of a prompt: <What>' -ForEach @(
        @{ What = 'no text'; Old = $null; New = $null; Says = '*has no text*' }
        @{ What = 'no agent guide'; Old = 'docs/agent-guide.md'; New = 'the guide'; Says = '*does not name the agent guide*' }
        @{ What = 'another task than its label'; Old = '"Install into a new repository"'; New = '"Install into a new repo"'; Says = '*does not name its task*' }
        @{ What = 'a tool that does not exist'; Old = 'tools/Install-SfFactory.ps1 -PlanOnly'; New = 'tools/Install-SfFactory.ps1 -PlanOnly, then tools/Update-SfFactory.ps1'; Says = '*tools/Update-SfFactory.ps1, which does not exist.' }
        @{ What = 'a script that is not in the tools folder'; Old = 'tools/Install-SfFactory.ps1 -PlanOnly'; New = 'tools/Install-SfFactory.ps1 -PlanOnly, then install.ps1'; Says = '*install.ps1, which is not a tool of the factory.' }
        @{ What = 'a command that does not exist'; Old = 'End with Test-SfFactoryReady,'; New = 'Run Test-SfFactoryHealth. End with Test-SfFactoryReady,'; Says = '*Test-SfFactoryHealth, which does not exist.' }
        @{ What = 'a parameter that the tool does not have'; Old = 'End with Test-SfFactoryReady,'; New = 'End with Test-SfFactoryReady -PlanOnly,'; Says = '*Test-SfFactoryReady has no parameter -PlanOnly.' }
        @{ What = 'a parameter alone that no named tool has'; Old = 'My tools:'; New = 'Use -Tool for my tools:'; Says = '*has the parameter -Tool.' }
        @{ What = 'a choice that the tool does not accept'; Old = '<claude|copilot|both>'; New = '<claude|copilot|gemini>'; Says = '*accepts each value of <claude|copilot|gemini>.' }
        @{ What = 'no plan-only run'; Old = 'tools/Install-SfFactory.ps1 -PlanOnly'; New = 'tools/Install-SfFactory.ps1'; Says = '*names no run with -PlanOnly.' }
        @{ What = 'a run of the tool with another parameter than -PlanOnly'; Old = 'tools/Install-SfFactory.ps1 -PlanOnly'; New = 'tools/Install-SfFactory.ps1 -Repository'; Says = '*names no run with -PlanOnly.' }
        @{ What = 'no wait for the yes'; Old = ', and wait for my yes'; New = ''; Says = '*wait for my yes.' }
        @{ What = 'another last line'; Old = 'End with Test-SfFactoryReady, and tell me in plain words what is left.'; New = "Run Test-SfFactoryReady.`nThen stop."; Says = '*does not end with Test-SfFactoryReady.' }
        @{ What = 'the old line, which allowed less than the guide runs'; Old = 'Run only these: the tools of the Software Factory, gh for a read, and git in the folder of the Software Factory.'; New = 'Run only the tools of the Software Factory.'; Says = '*what the agent may run.' }
        @{ What = 'no ask about money'; Old = 'Ask me before anything that costs money.'; New = 'Ask me before you spend.'; Says = '*costs money.' }
        @{ What = 'no ask about a setting on GitHub'; Old = 'change a setting on GitHub, '; New = ''; Says = '*changes a setting on GitHub.' }
        @{ What = 'no GitHub App'; Old = 'make a GitHub App, '; New = ''; Says = '*makes a GitHub App.' }
        @{ What = 'no secret step'; Old = 'enter a secret, '; New = ''; Says = '*enters a secret.' }
        @{ What = 'no Claude app task'; Old = ', make a scheduled task in the Claude app'; New = ''; Says = '*a task in the Claude app.' }
        @{ What = 'no private key rule'; Old = 'Never read or write a private key or a secret value.'; New = 'Be careful with keys.'; Says = '*never a private key or a secret value.' }
    ) {
        $body = if ($null -eq $Old) { '' } else { $script:plantedPrompt.Replace($Old, $New) }
        if ($null -ne $Old) { $body | Should -Not -Be $script:plantedPrompt -Because 'the planted change applies' }
        $problems = @(Get-SfPlantedPromptProblem -Body $body)
        $problems.Count | Should -Be 1 -Because ($problems -join '; ')
        $problems[0] | Should -BeLike $Says
    }

    It 'finds a task heading that the guide does not have, or has two times' {
        $problems = @(Get-SfAgentPromptProblem -Task 'Install into a new repository' -Body $script:plantedPrompt -Plan $true -GuideText "# Guide`n`n## Install`n" -GuideRel 'docs/agent-guide.md' -OwnerRule $script:agentOwnerRules)
        $problems | Should -Be @("The agent guide does not have the heading '## Install into a new repository' one time.")
        $twice = $script:plantedGuide + $script:plantedGuide
        @(Get-SfAgentPromptProblem -Task 'Install into a new repository' -Body $script:plantedPrompt -Plan $true -GuideText $twice -GuideRel 'docs/agent-guide.md' -OwnerRule $script:agentOwnerRules).Count | Should -Be 1
    }

    It 'finds a prompt that names no tool of the factory' {
        $body = $script:plantedPrompt.Replace('tools/Install-SfFactory.ps1 -PlanOnly', 'the install tool').Replace('Test-SfFactoryReady', 'the readiness check')
        $body | Should -Not -Match 'Sf[A-Z]'
        @(Get-SfPlantedPromptProblem -Body $body) | Should -Contain "The prompt 'Install into a new repository' names no tool of the factory."
    }
    It 'asks no plan-only run of a task that changes nothing' {
        # A prompt that names no install tool has no choice of tools either.
        $body = $script:plantedPrompt.Replace('Show me the plan of tools/Install-SfFactory.ps1 -PlanOnly before you change anything, and wait for my yes.', 'Change nothing.').Replace("My tools: <claude|copilot|both>.`n", '')
        $body | Should -Not -Match 'PlanOnly|My tools'
        @(Get-SfPlantedPromptProblem -Body $body -Plan $false) | Should -BeNullOrEmpty
        @(Get-SfPlantedPromptProblem -Body $body -Plan $true).Count | Should -Be 2
    }

    It 'reads a prompt only from a label with a closed text block: <What>' -ForEach @(
        @{ What = 'a good prompt'; Text = "**Prompt: A task**`n`n``````text`nline 1`nline 2`n```````n"; Body = "line 1`nline 2" }
        @{ What = 'a powershell block'; Text = "**Prompt: A task**`n`n``````powershell`nline 1`n```````n"; Body = $null }
        @{ What = 'a block that does not close'; Text = "**Prompt: A task**`n`n``````text`nline 1`n"; Body = $null }
        @{ What = 'text between the label and the block'; Text = "**Prompt: A task**`nCopy this.`n``````text`nline 1`n```````n"; Body = $null }
    ) {
        $got = @(Get-SfAgentPrompt -Text $Text)
        $got.Count | Should -Be 1
        $got[0].Task | Should -Be 'A task'
        $got[0].Text | Should -Be $Body
    }

    It 'finds no prompt in a document that has no label' {
        @(Get-SfAgentPrompt -Text "## Install`n`n``````text`nline`n```````n") | Should -BeNullOrEmpty
    }

    It 'the README section "<Section>" starts with its prompts, and the commands come after them' -ForEach @(
        @{ Section = '## Install' }
        @{ Section = '## Update the factory' }
    ) {
        $tasks = @($script:agentTasks | Where-Object { $_.Section -ceq $Section } | ForEach-Object { $_.Task })
        $tasks.Count | Should -BeGreaterThan 0
        @(Get-SfAgentPromptPlaceProblem -Text $script:readme -Section $Section -Task $tasks) | Should -BeNullOrEmpty
        # The manual commands stay, below the prompts.
        (Get-SfMarkdownSection -Text $script:readme -Heading $Section) | Should -Match '(?m)^```powershell$'
    }

    It 'finds each planted place problem: <What>' -ForEach @(
        @{ What = 'the prompt is not in the section'; Text = "## Install`n`n### Ask`n`ntext`n`n## Update`n`n**Prompt: A**`n"; Count = 1 }
        @{ What = 'the commands come first'; Text = "## Install`n`n### Ask`n`n``````powershell`nx`n```````n`n**Prompt: A**`n"; Count = 1 }
        @{ What = 'the prompt is under the second heading'; Text = "## Install`n`n### What you need`n`ntext`n`n### Ask`n`n**Prompt: A**`n"; Count = 1 }
        @{ What = 'the prompt is before the first heading'; Text = "## Install`n`n**Prompt: A**`n`n### Ask`n"; Count = 1 }
        @{ What = 'no such section'; Text = "## Update`n`n**Prompt: A**`n"; Count = 1 }
        @{ What = 'a good section'; Text = "## Install`n`ntext`n`n### Ask`n`n**Prompt: A**`n`n### The commands`n`n``````powershell`nx`n```````n"; Count = 0 }
    ) {
        @(Get-SfAgentPromptPlaceProblem -Text $Text -Section '## Install' -Task 'A').Count | Should -Be $Count
    }

    It 'the user guide has the same prompts as the README, word for word' {
        $script:guidePrompts.Count | Should -Be 4
        @($script:guidePrompts | ForEach-Object Task) | Should -Be @($script:readmePrompts | ForEach-Object Task)
        for ($i = 0; $i -lt $script:readmePrompts.Count; $i++) {
            $script:guidePrompts[$i].Text | Should -Not -BeNullOrEmpty
            $script:guidePrompts[$i].Text | Should -BeExactly $script:readmePrompts[$i].Text
        }
    }

    It 'the agent guide exists, and the README, the user guide and AGENTS.md link it' {
        $script:agentGuide | Should -Not -BeNullOrEmpty -Because 'docs/agent-guide.md is the one agent guide'
        $script:readme | Should -Match '\]\(docs/agent-guide\.md\)'
        $script:readme | Should -Match '(?m)^\| \[[^\]]+\]\(docs/agent-guide\.md\) \|'
        $script:guide | Should -Match '\]\(agent-guide\.md\)'
        [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'AGENTS.md')) | Should -Match '\]\(docs/agent-guide\.md\)'
    }

    It 'each README part with prompts links the agent guide' -ForEach @(
        @{ Section = '## Install' }
        @{ Section = '## Update the factory' }
    ) {
        (Get-SfMarkdownSection -Text $script:readme -Heading $Section).Contains('](docs/agent-guide.md)') | Should -BeTrue
    }

    It 'the agent guide shows only commands, parameters and work types that exist' {
        $result = Test-SfReadmeCommand -CodeText @(Get-SfReadmeCodeText -Text $script:agentGuide)
        foreach ($name in './tools/Install-SfFactory.ps1', 'Test-SfFactoryReady', 'Start-SfApp') {
            $result.Checked | Should -Contain $name
        }
        $result.Problems | Should -BeNullOrEmpty
    }

    It 'the agent guide shows a plan-only run before each run that changes the target' {
        # In each task that runs the install tool, the first run of the tool
        # has -PlanOnly.
        $ran = 0
        foreach ($spec in @($script:agentTasks | Where-Object { $_.Plan })) {
            $section = Get-SfMarkdownSection -Text $script:agentGuide -Heading "## $($spec.Task)"
            $section | Should -Not -BeNullOrEmpty -Because "the guide has the task $($spec.Task)"
            $runs = @(Get-SfReadmeCodeText -Text $section | Where-Object { $_ -match '^\s*\./tools/Install-SfFactory\.ps1\b' })
            if ($runs.Count) { $ran++; $runs[0] | Should -Match ' -PlanOnly\b' -Because "$($spec.Task): the first run is plan only" }
        }
        # The review of SF-AGENT-INSTALL-1: "greater than 0" passed when the
        # update task lost its plan-only command. Two tasks of the guide run
        # the install tool: the install into a new repository, and the update.
        $ran | Should -Be 2
    }

    It 'the agent guide runs only what the prompts allow: tools of the factory, gh for a read, git in the factory folder' {
        # The one yaml block is the CI result job, which nobody runs as a
        # command: CiResultJob.Tests.ps1 holds each character of it.
        $yamlBlock = [regex]::new('(?s)\n```yaml\r?\n.*?\n```')
        $yamlBlock.Matches($script:agentGuide).Count | Should -Be 1
        $lines = @(Get-SfFencedCodeLine -Text ($yamlBlock.Replace($script:agentGuide, '')) | Where-Object { $_.Trim() })
        $lines.Count | Should -BeGreaterThan 8
        @(Get-SfAgentGuideCommandProblem -Line $lines) | Should -BeNullOrEmpty
        foreach ($want in 'gh repo clone', 'gh auth status', 'gh pr list', 'git pull --ff-only') {
            @($lines | Where-Object { $_.Trim().StartsWith($want) }).Count | Should -BeGreaterThan 0 -Because "the guide shows $want in a block, where this test reads it"
        }
        # A command in the text of the guide, outside a block, is not read
        # here. So the text names no gh or git command that writes.
        $script:agentGuide | Should -Not -Match '`(?:gh (?:pr (?:merge|create|close)|api|repo create|label|issue)|git (?:push|commit|reset|checkout))\b'
    }

    It 'finds a command that the prompts do not allow: <Line>' -ForEach @(
        @{ Line = 'gh pr merge 3 --repo <owner>/<repo>' }
        @{ Line = 'gh api repos/<owner>/<repo>/labels -f name=x' }
        @{ Line = 'git push' }
        @{ Line = 'git pull' }
        @{ Line = 'winget install --id GitHub.cli' }
        @{ Line = 'Remove-Item <factory-folder> -Recurse' }
        @{ Line = '   gh repo delete <owner>/<repo>' }
    ) {
        @(Get-SfAgentGuideCommandProblem -Line $Line).Count | Should -Be 1
    }

    It 'passes each command that the prompts allow' {
        $good = @(
            '   gh repo clone <factory-owner>/software-factory <factory-folder>'
            'gh auth status'
            'gh pr list --repo <owner>/<repo> --state open --limit 1000 --json number,url,headRefName,isCrossRepository'
            'git rev-parse HEAD', 'git switch main', 'git pull --ff-only', 'git diff --stat <old-commit> HEAD -- src/routines'
            'Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1 -Force'
            './tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -PlanOnly'
            'Test-SfFactoryReady -Repository <owner>/<repo>'
        )
        @(Get-SfAgentGuideCommandProblem -Line $good) | Should -BeNullOrEmpty
    }

    It 'the agent guide says the lines that the readiness check gives before the merge, as the check gives them' {
        # The review of SF-AGENT-INSTALL-1: the guide ended an install with
        # the readiness check, and did not say that the check reads the
        # default branch while the factory files are in the open pull
        # request. The table of the guide is held to the check itself: a
        # target with one commit, each label made, and no factory file.
        $rows = @(Get-SfBeforeMergeRow -Text $script:agentGuide)
        # Re-review of SF-AGENT-INSTALL-1: the CI result job is in the table
        # too. The bootstrap adds that job in the pull request, so the line
        # is Missing before the merge. Only branch protection is left out.
        # SF-DECIDER-SOURCE-1 added the line Decider identity. It reads the
        # settings file, so it is Not known before the merge, and the table
        # has its row. SF-COPILOT-AGENT-START-NO-PC-1 added the line Copilot
        # start. It reads the registry, so it is Not known before the merge.
        # SF-REVIEWER-SOURCE-MATCH-1 added the line Reviewer source. It reads
        # both files, so it is Not known before the merge.
        $rows.Count | Should -Be 11
        $lines = InModuleScope SoftwareFactory {
            $target = @{ repository = 'contoso/app'; defaultBranch = 'main'; hasCommits = $true; paths = @('README.md'); files = @{ 'README.md' = "# A`n" }; labels = @(); issues = @(); bootstrapBranches = @(); ghLogin = 'contoso-owner' }
            $plan = New-SfBootstrapPlan -Target $target -Tools @{ gh = $true; claudeCode = $false; copilotCli = $false; copilotCodingAgent = 'not-found' } -Owner @{ tools = 'claude'; acceptUnproven = @('routines-coordinator', 'claude-cloud-reviewer', 'claude-cloud-security-reviewer') }
            $target['labels'] = @($plan.Labels | ForEach-Object name)
            @(Get-SfFactoryReadiness -Target $target -Protection @{ State = 'protected'; Reason = $null })
        }
        # SF-MERGE-IDENTITY-BYPASS-1 added the line Merge identity. It reads
        # the rules of the default branch, as branch protection does, so it
        # does not depend on the merge either, and the table leaves it out.
        # SF-WORKER-ADMIN-TOKEN-1 added the line Worker admin rights. It
        # reads the account that gh uses, not a file of the pull request, so
        # the table leaves it out too. The security pass of
        # SF-MERGE-WORKFLOW-1 added the line Merge environment. Before the
        # merge the merge workflow is only in the pull request, so the line
        # is Passed and the table leaves it out; the guide says so below it.
        # SF-STRANGER-RUNS-1 added the line Comment limit. It reads a setting
        # of GitHub, so it does not depend on the merge either.
        $lines.Count | Should -Be 16
        @($lines | Where-Object Check -ceq 'Merge environment')[0].Result | Should -BeExactly 'Passed'
        foreach ($row in $rows) {
            $line = @($lines | Where-Object { $_.Check -ceq $row.Line })
            $line.Count | Should -Be 1 -Because "the readiness check has the line $($row.Line)"
            $line[0].Result | Should -BeExactly $row.Result -Because "the guide says $($row.Result) for $($row.Line)"
        }
        # Each line of the check that the open pull request explains is in the table.
        $explained = @($lines | Where-Object { $_.Result -cne 'Passed' -and $_.Check -cnotin 'Branch protection', 'Merge identity', 'Comment limit', 'Worker admin rights' } | ForEach-Object Check | Sort-Object)
        @($rows | ForEach-Object Line | Sort-Object) | Should -Be $explained
    }

    It 'reads the rows of the table before the merge, and no other table' {
        $text = "## Other`n`n| Line | Result |`n|---|---|`n| Labels | Passed |`n`n## Before the owner merges the bootstrap pull request`n`n| Line | Result before the merge | Why |`n|---|---|---|`n| Settings file | Missing | x |`n| Labels | Not known | y |`n`n## Next`n"
        $rows = @(Get-SfBeforeMergeRow -Text $text)
        $rows.Count | Should -Be 2
        $rows[0].Line | Should -Be 'Settings file'
        $rows[0].Result | Should -Be 'Missing'
        $rows[1].Result | Should -Be 'Not known'
    }

    It 'the end of a task puts the merge of the bootstrap pull request first, and offers no second install' {
        $end = Get-SfMarkdownSection -Text $script:agentGuide -Heading '## How you end each task'
        $end | Should -Not -BeNullOrEmpty
        $steps = @($end -split "`n" | Where-Object { $_ -match '^[0-9]+\. ' })
        $first = @($steps | Where-Object { $_ -match 'the first line is' })
        $first.Count | Should -Be 1
        $first[0] | Should -Match 'If the bootstrap pull request is open, the first line is: "Merge the bootstrap pull request"'
        $before = Get-SfMarkdownSection -Text $script:agentGuide -Heading '## Before the owner merges the bootstrap pull request'
        $before | Should -Match 'a second run of the install tool changes nothing\. Do not offer one\.'
        (Get-SfMarkdownSection -Text $script:agentGuide -Heading '## Run a health check') | Should -Match 'Offer no run of the install tool for them\.'
    }

    It 'says that no run shows the prompts in both tools, exactly while the sandbox run is open: <Rel>' -ForEach @(
        @{ Rel = 'README.md' }
        @{ Rel = 'docs/user-guide.md' }
    ) {
        $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $Rel))
        $item = @(Get-ChildItem -LiteralPath $script:backlogRoot -Filter 'sf-agent-prompt-sandbox-1-*.md')
        $item.Count | Should -Be 1
        $open = [System.IO.File]::ReadAllText($item[0].FullName) -match '\*\*OPEN\.\*\*'
        @(Get-SfAgentClaimProblem -Text $text -SandboxOpen $open) | Should -BeNullOrEmpty
    }

    It 'finds each planted claim that nothing measured: <What>' -ForEach @(
        @{ What = 'the prompt works in both tools'; Text = 'Each prompt works in Claude Code and in GitHub Copilot.'; Open = $true; Count = 2 }
        @{ What = 'no word about the missing run'; Text = 'Each prompt is written for both tools.'; Open = $true; Count = 1 }
        @{ What = 'the missing run, after the run is recorded'; Text = 'Each prompt is written for both tools. No run shows it yet.'; Open = $false; Count = 1 }
        @{ What = 'the agent as a measured fact'; Text = "Each prompt is written for both tools. No run shows it yet.`n- The agent shows you a plan, and it waits for your yes."; Open = $true; Count = 1 }
        @{ What = 'GitHub Copilot with no product'; Text = "No run shows it yet.`n1. Open Claude Code or GitHub Copilot on your PC."; Open = $true; Count = 1 }
        @{ What = 'good text, the run is open'; Text = "Each prompt is written for both tools. No run shows it yet.`n1. Open Claude Code or GitHub Copilot CLI on your PC.`nEach prompt tells the agent these things:"; Open = $true; Count = 0 }
        @{ What = 'good text, the run is recorded'; Text = 'Each prompt is written for both tools.'; Open = $false; Count = 0 }
    ) {
        @(Get-SfAgentClaimProblem -Text $Text -SandboxOpen $Open).Count | Should -Be $Count
    }

    It 'the agent guide names the owner, with no pronoun, and gives the owner only the commands that it says' {
        $script:agentGuide | Should -Not -Match '(?i)\b(?:he|him|his|himself)\b'
        $script:agentGuide | Should -Not -Match 'runs no command'
    }

    It 'the agent guide names each git command that changes the factory folder, where it says what the agent runs' {
        # Re-review of SF-AGENT-INSTALL-1: the guide said that the one change
        # is a fast-forward pull, and it also runs git switch main.
        $changes = @(Get-SfFencedCodeLine -Text $script:agentGuide | ForEach-Object { $_.Trim() } | Where-Object { $_ -cmatch '^git (?!rev-parse|diff)' } | Sort-Object -Unique)
        $changes | Should -Be @('git pull --ff-only', 'git switch main')
        $runs = Get-SfMarkdownSection -Text $script:agentGuide -Heading '### What you run'
        $never = Get-SfMarkdownSection -Text $script:agentGuide -Heading '### What you never do'
        foreach ($one in $changes) {
            $runs.Contains('`' + $one + '`') | Should -BeTrue -Because "What you run names $one"
            $never.Contains('`' + $one + '`') | Should -BeTrue -Because "the never-rule names $one as an exception"
        }
        $script:agentGuide | Should -Not -Match 'The one change that you make there'
        'The owner asks him. He runs no command.' | Should -Match '(?i)\b(?:he|him|his|himself)\b'
    }

    It 'the hook of design section 15 agrees with section 16: the builder of the update job writes the update pull request' {
        $hook = Get-SfMarkdownSection -Text $script:designText -Heading '### The hook for an agent that installs or updates'
        $hook | Should -Not -BeNullOrEmpty
        $flat = $hook -replace '\s+', ' '
        $flat | Should -Not -Match 'it builds the pull request of an update job'
        $flat | Should -Match 'The builder of an update job\*\* is a worker of the factory\. It runs the update command in the job branch, and it writes the update pull request'
        $flat | Should -Match 'The agent of a prompt\*\* runs on the owner''s PC\. It never writes the update pull request'
        $flat | Should -Match 'What the agent reads first:\*\* the agent guide'
        $flat.Contains('`tools/Install-SfFactory.ps1 -PlanOnly`') | Should -BeTrue
        $flat | Should -Not -Match '`Invoke-SfBootstrap -PlanOnly` today'
    }

    It 'the agent guide names only files, folders and design headings that exist, and no rejected word' {
        ([regex]::Matches($script:agentGuide, '\]\((?:backlog/|design\.md|\.\./)[^)]*\)')).Count | Should -BeGreaterThan 5
        @(Get-SfReadmeMissingLink -Text $script:agentGuide -Root $script:guideRoot) | Should -BeNullOrEmpty
        @(Get-SfDesignAnchorProblem -Text $script:agentGuide -DesignText $script:designText -Prefix 'design.md') | Should -BeNullOrEmpty
        @(Get-SfArchitectureProblem -Text $script:agentGuide) | Should -BeNullOrEmpty
    }

    It 'the design has one section for the agent, the guide links it, and each item that it names has one item file' {
        $section = Get-SfMarkdownSection -Text $script:designText -Heading $script:agentHeading
        $section | Should -Not -BeNullOrEmpty -Because "docs/design.md has the heading '$($script:agentHeading)' one time"
        $script:agentGuide.Contains("](design.md#$($script:agentSlug))") | Should -BeTrue
        ([regex]::Matches($section, '\bSF-[A-Z0-9-]+-[0-9]+\b')).Count | Should -BeGreaterThan 3
        @(Get-SfItemFileProblem -Text $section -BacklogRoot $script:backlogRoot) | Should -BeNullOrEmpty
        $section.Contains('docs/agent-guide.md') | Should -BeTrue
    }

    It 'the README no longer names the agent prompt as coming' {
        $script:readme | Should -Not -Match 'sf-agent-install-1-'
    }
}
