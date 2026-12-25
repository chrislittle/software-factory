# The .gitattributes files that can change an action (SF-CI-CALLED-FILES-1;
# design section 5, Merging, The text of an action must be the text that runs).
#
# The factory reads the stored text of an action. git archive can write another
# text, or leave the file out, when a .gitattributes file says so. That GitHub
# gives an action to the runner from an archive is not verified
# (SF-CI-CALLED-FILES-SANDBOX-1), so the answer here is the stricter one: a
# list of the safe attributes, and each other one counts.
#
# A builder's branch writes these files. Nothing here is a full reader of the
# patterns of git: a pattern counts unless one of two plain facts proves that
# it cannot match. No call leaves the process here.

function Get-SfSafeAttributeName {
    <#
        The attributes that do not change the text of a file, but for its line
        ends (measured with git archive 2.43.0, design section 5). Always:
        with any value, with - and with !. linguist-<name> is one of these
        too. OnlyOff: safe only with - or !, which take the attribute away.
        docs/agent-guide.md has the same list, and a test compares the two.
    #>
    [CmdletBinding()]
    param()
    [pscustomobject]@{
        Always  = @('text', 'crlf', 'eol', 'binary', 'diff', 'merge', 'whitespace', 'conflict-marker-size', 'delta')
        OnlyOff = @('export-subst', 'export-ignore', 'ident', 'filter')
    }
}

function Test-SfSafeAttribute {
    <# True when one attribute of a line, for example -text or eol=lf, is on the list. The name is exact: git sees its case. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Attribute)
    if ($Attribute -cnotmatch '^(?<sign>[-!]?)(?<name>[a-z][A-Za-z0-9._-]*)(?<value>=.*)?\z') { return $false }
    $sign = [string]$Matches['sign']; $name = $Matches['name']; $value = [string]$Matches['value']
    # What git makes of a sign and a value together is not asked here.
    if ($sign -and $value) { return $false }
    $safe = Get-SfSafeAttributeName
    if ($safe.OnlyOff -ccontains $name) { return [bool]$sign }
    if ($name -cmatch '^linguist-.') { return $true }
    if ($safe.Always -cnotcontains $name) { return $false }
    if ($name -ceq 'eol') { return $sign -or $value -cmatch '^=(?:lf|crlf)\z' }
    # binary is a macro of git, and a macro takes no value.
    if ($name -ceq 'binary') { return -not $value }
    $true
}

function Get-SfAttributeRisk {
    <#
        What one .gitattributes text can do to a file: Known, and Patterns,
        the pattern of each line that has an attribute that is not on the
        safe list. Known is false when the text has a control character other
        than a tab, CR and LF, or the mark that .NET writes for bytes that are
        not UTF-8.

        The lines are read as git reads them (attr.c): a line ends at LF only,
        a CR is a space, a # starts a comment only as the first character that
        is not a space, and a pattern in quotes ends at its quote. A quote that
        does not end, or with an escape that git does not know, is a plain
        character. git leaves out some lines whole, for example one that is
        too long. Such a line counts here.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    if ($Text -cmatch '[^\P{Cc}\t\r\n]|\uFFFD') { return [pscustomobject]@{ Known = $false; Patterns = @() } }
    $patterns = [System.Collections.Generic.List[string]]::new()
    foreach ($line in ($Text -creplace '^\uFEFF', '').Split("`n")) {
        $line = $line -creplace '^[ \t\r]+', ''
        if (-not $line.Length -or $line[0] -eq '#') { continue }
        if ($line -cnotmatch '^(?<pattern>"(?:[^"\\]|\\(?:[abfnrtv"\\]|[0-3][0-7]{2}))*")(?<rest>.*)\z') { $null = $line -cmatch '^(?<pattern>[^ \t\r]+)(?<rest>.*)\z' }
        $pattern = $Matches['pattern']
        foreach ($attribute in ($Matches['rest'] -csplit '[ \t\r]+')) {
            if ($attribute.Length -and -not (Test-SfSafeAttribute $attribute)) { $patterns.Add($pattern); break }
        }
    }
    [pscustomobject]@{ Known = $true; Patterns = $patterns.ToArray() }
}

function Test-SfAttributePatternApart {
    <#
        True when a pattern provably matches no action.yml, no action.yaml and
        no folder on their path. -Folder is the folder of the action, from the
        folder of the .gitattributes file, and empty for the same one.
        False means only that nothing proves it.

        A quote, a backslash, a set in [ ] and a ? are not read, so they prove
        nothing. An [attr] line, which defines a macro, starts with [ too. git
        reads no pattern with a ! at its start, and here it proves nothing.
        The two facts, for a pattern with only * and /:
        - what a pattern matches ends with its text after the last * or /;
        - a pattern with a / before its end is held to the whole path, and
          what it matches starts with its text before the first *.
        The case is not seen, because git can be set to not see it.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Pattern, [Parameter(Mandatory)][AllowEmptyString()][string]$Folder)
    if ($Pattern -cmatch '^!|["\\\[?]') { return $false }
    # git archive asks for a folder with a / at its end (measured).
    $body = $Pattern -creplace '/\z', ''
    $last = $body -creplace '^.*[*/]', ''
    $path = if ($Folder) { "$Folder/action.yaml" } else { 'action.yaml' }
    $names = @($path.Split('/')) + 'action.yml'
    if (-not @($names | Where-Object { $_.EndsWith($last, [System.StringComparison]::OrdinalIgnoreCase) }).Count) { return $true }
    if (-not $body.Contains('/')) { return $false }
    # One / at the start only says that the pattern is held to the path.
    $first = ($body -creplace '^/', '') -creplace '\*.*\z', ''
    -not ($path.StartsWith($first, [System.StringComparison]::OrdinalIgnoreCase) -or ($path -creplace 'yaml\z', 'yml').StartsWith($first, [System.StringComparison]::OrdinalIgnoreCase))
}

function Get-SfActionAttributeProblem {
    <#
        THE RULE: the first .gitattributes file that can change the action in
        -Folder, or $null when none can. -Attributes: each file on the path,
        as Folder (its own folder, empty for the root), File (its path) and
        Risk (Get-SfAttributeRisk of its text). Gives State and Called:
        - attributesNotRead: nobody can say what the file does;
        - attributes: a line of it can match the action or a folder on its path.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Folder, [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Attributes)
    foreach ($one in $Attributes) {
        if (-not $one.Risk.Known) { return [pscustomobject]@{ State = 'attributesNotRead'; Called = $one.File } }
        # The path of the action from the folder of this file.
        $below = if (-not $one.Folder) { $Folder } elseif ($Folder.Length -gt $one.Folder.Length) { $Folder.Substring($one.Folder.Length + 1) } else { '' }
        foreach ($pattern in $one.Risk.Patterns) {
            if (-not (Test-SfAttributePatternApart -Pattern $pattern -Folder $below)) { return [pscustomobject]@{ State = 'attributes'; Called = $one.File } }
        }
    }
    $null
}

function Get-SfPathFolder {
    <# Every folder on the path of a folder, from the root (an empty text) to the folder itself. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Path)
    ''
    $at = ''
    if ($Path) { foreach ($part in $Path.Split('/')) { $at = if ($at) { "$at/$part" } else { $part }; $at } }
}
