# The pieces of Read-SfTargetSettings that walk the field table
# (Get-SfTargetSettingsField). Pure: they read the parsed JSON and add one
# plain sentence to the refusal list for each problem. They never guess: a
# missing field is a default only when the table names one.

function Join-SfSettingsPath {
    <# 'release' + 'workflow' -> 'release.workflow'; '' + 'risk' -> 'risk'. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyString()][string]$Prefix, [Parameter(Mandatory)][string]$Name)
    if ($Prefix) { "$Prefix.$Name" } else { $Name }
}

function Test-SfSettingsList {
    <# True for a JSON list. A text is not a list, and an object is not one. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()]$Value)
    ($Value -is [System.Collections.IList]) -and ($Value -isnot [string]) -and ($Value -isnot [System.Collections.IDictionary])
}

function Test-SfSettingsNumber {
    <# True for a JSON number. true and false are not numbers, and "10" is a text. #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()]$Value)
    ($Value -is [int]) -or ($Value -is [long]) -or ($Value -is [double]) -or ($Value -is [decimal]) -or
    ($Value -is [System.Numerics.BigInteger]) -or ($Value -is [single]) -or ($Value -is [int16]) -or ($Value -is [byte])
}

function Test-SfSettingsPattern {
    <#
        True when a text matches a pattern of the field table as JSON Schema
        reads it. In .NET, $ also matches before a last line break, so
        "1.2.0" plus a line break would pass a pattern the schema refuses
        (SF-MERGE-PROOF-2): a text that ends in a line break never matches.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()]$Value, [Parameter(Mandatory)][string]$Pattern)
    ($Value -is [string]) -and -not $Value.EndsWith([char]10) -and ($Value -cmatch $Pattern)
}

function ConvertTo-SfSettingsWhole {
    <#
        The whole number a JSON number holds, as a long, or $null when it is
        not a whole number. 1.0 is the whole number 1, as JSON Schema reads it.
    #>
    [CmdletBinding()]
    [OutputType([long])]
    param([AllowNull()]$Value)
    if (-not (Test-SfSettingsNumber $Value)) { return $null }
    if (($Value -is [double] -or $Value -is [single] -or $Value -is [decimal]) -and [math]::Truncate($Value) -ne $Value) { return $null }
    if ($Value -gt [long]::MaxValue -or $Value -lt [long]::MinValue) { return $null }
    [long]$Value
}

function Read-SfSettingsObject {
    <#
        Checks one JSON object against a list of fields. Returns an ordered
        dictionary of the values, with the defaults filled in; adds a sentence
        to $Refusals for each field it cannot read.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Fields,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Node,
        [AllowEmptyString()][string]$Prefix,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Refusals
    )
    $out = [ordered]@{}
    # Names are compared with their case, as JSON Schema compares them: a
    # misspelt optional field would otherwise be dropped in silence and its
    # default used, which is a guess.
    $known = @($Fields | ForEach-Object { $_.Name })
    $given = @($Node.Keys)
    foreach ($key in $given) {
        if ($known -cnotcontains $key) {
            $Refusals.Add("The settings file has a field that the factory does not know ($(Join-SfSettingsPath $Prefix $key)).")
        }
    }
    foreach ($field in $Fields) {
        $fieldPath = Join-SfSettingsPath $Prefix $field.Name
        if ($given -cnotcontains $field.Name) {
            if ($field.Required) {
                $Refusals.Add("The settings file does not give $($field.Words) ($fieldPath).")
            }
            elseif ($field.ContainsKey('Default')) {
                $out[$field.Name] = $field.Default
            }
            elseif ($field.Kind -eq 'object') {
                # An optional object left out: each of its fields takes its
                # own default.
                $out[$field.Name] = Read-SfSettingsObject -Fields $field.Fields -Node @{} -Prefix $fieldPath -Refusals $Refusals
            }
            else {
                # Optional, and the design names no default: not given.
                $out[$field.Name] = $null
            }
            continue
        }
        $out[$field.Name] = Read-SfSettingsValue -Field $field -Value $Node[$field.Name] -FieldPath $fieldPath -Refusals $Refusals
    }
    $out
}

function Read-SfSettingsValue {
    <# Checks one given value against its field; returns the value to keep. #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Field,
        [AllowNull()]$Value,
        [Parameter(Mandatory)][string]$FieldPath,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Refusals
    )
    if ($null -eq $Value) {
        if ($Field.Nullable) { return $null }
        $Refusals.Add("The settings file gives no value for $($Field.Words) ($FieldPath).")
        return $null
    }
    $mustBe = "The value of $($Field.Words) ($FieldPath) must be"
    switch ($Field.Kind) {
        'object' {
            if ($Value -isnot [System.Collections.IDictionary]) { $Refusals.Add("$mustBe an object."); return $null }
            return Read-SfSettingsObject -Fields $Field.Fields -Node $Value -Prefix $FieldPath -Refusals $Refusals
        }
        'objects' {
            if (-not (Test-SfSettingsList $Value)) { $Refusals.Add("$mustBe a list of objects."); return $null }
            $items = for ($i = 0; $i -lt $Value.Count; $i++) {
                $itemPath = "$FieldPath[$i]"
                if ($Value[$i] -isnot [System.Collections.IDictionary]) {
                    $Refusals.Add("The value of $($Field.Words) ($itemPath) must be an object.")
                    continue
                }
                Read-SfSettingsObject -Fields $Field.Fields -Node $Value[$i] -Prefix $itemPath -Refusals $Refusals
            }
            return , @($items)
        }
        'integer' {
            $whole = ConvertTo-SfSettingsWhole $Value
            if ($null -eq $whole -or $whole -lt $Field.Min) { $Refusals.Add("$mustBe a whole number of $($Field.Min) or more."); return $null }
            return $whole
        }
        'number' {
            if (-not (Test-SfSettingsNumber $Value) -or $Value -lt $Field.Min) { $Refusals.Add("$mustBe a number of $($Field.Min) or more."); return $null }
            return $Value
        }
        'boolean' {
            if ($Value -isnot [bool]) { $Refusals.Add("$mustBe true or false."); return $null }
            return $Value
        }
        'string' {
            if ($Value -isnot [string] -or $Value.Length -eq 0) { $Refusals.Add("$mustBe a text."); return $null }
            if ($Field.Pattern -and -not (Test-SfSettingsPattern -Value $Value -Pattern $Field.Pattern)) { $Refusals.Add("$mustBe a text of the form $($Field.Form)."); return $null }
            return $Value
        }
        'enum' {
            if ($Value -isnot [string] -or $Field.Values -cnotcontains $Value) { $Refusals.Add("$mustBe one of: $($Field.Values -join ', ')."); return $null }
            return $Value
        }
        'strings' {
            $ok = (Test-SfSettingsList $Value) -and $Value.Count -ge $Field.MinItems
            if ($ok) { foreach ($one in $Value) { if ($one -isnot [string] -or $one.Length -eq 0) { $ok = $false } } }
            if (-not $ok) {
                $entries = if ($Field.MinItems -eq 1) { 'entry' } else { 'entries' }
                $Refusals.Add("$mustBe a list of texts with at least $($Field.MinItems) $entries.")
                return $null
            }
            if ($Field.Pattern) {
                # Each text that is not of the form is named (the owners,
                # SF-MERGE-PROOF-2).
                $bad = 0
                for ($i = 0; $i -lt $Value.Count; $i++) {
                    if (-not (Test-SfSettingsPattern -Value $Value[$i] -Pattern $Field.Pattern)) {
                        $Refusals.Add("The value of $($Field.Words) ($FieldPath[$i]) must be a text of the form $($Field.Form).")
                        $bad++
                    }
                }
                if ($bad) { return $null }
            }
            return , [string[]]@($Value)
        }
        'globs' {
            if (-not (Test-SfSettingsList $Value)) { $Refusals.Add("$mustBe a list of path patterns."); return $null }
            # One sentence names each pattern that cannot match, and the way
            # to write a pattern is said once for the list. The pattern rule
            # needs at least one character, so it refuses an empty pattern too.
            # A pattern with a character of RefusedCharacters gets its own
            # sentence, and its own hint once for the list (SF-RISKY-GLOB-1):
            # the factory reads such a character as plain text. The same
            # pattern with x for each of them shows if it breaks the other
            # part of the rule too.
            $bad = 0
            $plainText = 0
            $noMatch = 0
            $refused = "[$($Field.RefusedCharacters)]"
            for ($i = 0; $i -lt $Value.Count; $i++) {
                $one = $Value[$i]
                if ($one -isnot [string]) { $Refusals.Add("The value of $($Field.Words) ($FieldPath[$i]) must be a text."); $bad++; continue }
                if ($one -cnotmatch $Field.Pattern) {
                    $bad++
                    $named = "The path pattern $(ConvertTo-Json -InputObject $one -Compress) in $($Field.Words) ($FieldPath[$i])"
                    if ($one -cmatch $refused) {
                        $Refusals.Add("$named holds a character that a path pattern cannot hold.")
                        $plainText++
                        $one = $one -creplace "$refused", 'x'
                    }
                    if ($one -cnotmatch $Field.Pattern) {
                        $Refusals.Add("$named cannot match a path.")
                        $noMatch++
                    }
                }
            }
            if ($plainText) {
                $Refusals.Add('A path pattern cannot hold an exclamation mark (!), a brace ({ or }) or a comma (,). The factory reads each one as plain text, not as a rule. Write one path pattern for each path, such as src/a/** and src/b/**. A path pattern never removes a path from a list. If a real path holds one of these characters, write ? in its place. A pattern for a file ends with the file name, such as docs/a?b.md. A pattern for a folder must end with /**, such as infra?old/**.')
            }
            if ($noMatch) {
                $Refusals.Add('Write each path pattern from the root of the repository, with / between folders. For a folder, write infra/**. A pattern has no ./ or / at the start, no / at the end and no space at either end. A pattern has no backslash and no empty folder name. Use ** only as a whole folder name.')
            }
            if ($bad) { return $null }
            return , [string[]]@($Value)
        }
        default { throw "Get-SfTargetSettingsField has a kind that Read-SfSettingsValue does not know: $($Field.Kind)" }
    }
}
