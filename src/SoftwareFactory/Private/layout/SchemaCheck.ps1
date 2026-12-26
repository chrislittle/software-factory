# The one check of a JSON text against a schema (CLAUDE.md hard rule 1).
#
# SF-CI-FAST-1: Test-Json reads the schema again for each document, and that
# was a fifth of the time of a coordinator run in the tests. A run checks the
# same text again and again: the registry, and the status comment of each job
# at each step. The answer comes from the two texts alone, so a text that this
# schema accepted is not checked again. Only an accepted text is kept. A refused
# one is measured each time, with its problems.
$script:SfSchemaAccepted = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

function Get-SfSchemaProblem {
    <#
        Checks one JSON text against one schema text. Returns the problems, one
        string each; empty means the schema accepts it. Test-Json's answer
        alone is not enough: it can answer True and still write an error
        (measured in tests/unit/Schemas.Tests.ps1, SF-MODULE-1), so every error
        it writes counts.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Json, [Parameter(Mandatory)][string]$SchemaText)
    # The length first, so no other pair of texts gives the same key.
    $key = "$($SchemaText.Length):$SchemaText$Json"
    if ($script:SfSchemaAccepted.Contains($key)) { return }
    $tjErrors = $null
    $ok = Test-Json -Json $Json -Schema $SchemaText -ErrorAction SilentlyContinue -ErrorVariable tjErrors
    $messages = @($tjErrors | ForEach-Object { $_.Exception.Message })
    if (-not $ok -and -not $messages.Count) { $messages = @('Test-Json refused the document.') }
    if (-not $messages.Count -and ($SchemaText.Length + $Json.Length) -le 100000) {
        # Two limits, so a process that runs for days does not fill the memory:
        # 200 pairs, and no pair of more than 100,000 characters. The app reads
        # a new snapshot each time, and one can be large.
        if ($script:SfSchemaAccepted.Count -ge 200) { $script:SfSchemaAccepted = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal) }
        $null = $script:SfSchemaAccepted.Add($key)
    }
    $messages
}

# The text of each schema that this process has read, by its path.
$script:SfSchemaTexts = @{}

function Read-SfFactorySchema {
    <#
        The text of one schema of the factory, from its path in the factory
        repository (Get-SfFactoryFilePath says where it is). The module reads
        a schema one time in a process, as it reads its own code one time, so
        the code and its schema are always of one version. A file that is not
        there throws each time.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)
    $text = $script:SfSchemaTexts[$Path]
    if ($null -eq $text) {
        $text = [System.IO.File]::ReadAllText((Get-SfFactoryFilePath -Path $Path))
        $script:SfSchemaTexts[$Path] = $text
    }
    $text
}
