function Get-SfComplexPlaceDefault {
    <#
        The default places of a complex job, by the schema version of the
        settings file (design section 9; SF-ROUTE-BUILDER-HOST-1).

        Version 8 changed the default of complexity.complex.runsOn from the
        PC only to the PC and Anthropic's cloud (design section 12, the
        owner's decision of 2026-12-15). A file of version 2 to 7 that does
        not give the value keeps its old meaning, the PC only: a new factory
        module must not move an old file's complex jobs to a new place
        (CLAUDE.md hard rule 1). Version 8 gives the default of the field
        table (Get-SfTargetSettingsField), which is the schema's default.
        Versions 9 (SF-MERGE-WORKFLOW-1) and 10 (SF-RISKY-GLOB-1) changed no
        default: they give the value of version 8.

        A version the reader does not read has no default: the function
        stops and names it, and nothing is guessed (hard rule 13).
        tests/fixtures/complex-places-by-version.json holds the rule; the
        app's complexPlaceDefault reads the same fixture in its tests.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][int]$SchemaVersion)
    if ($SchemaVersion -ge 2 -and $SchemaVersion -le 7) { return , [string[]]@('pc') }
    if ($SchemaVersion -ge 8 -and $SchemaVersion -le 10) {
        $complexity = @(Get-SfTargetSettingsField | Where-Object { $_.Name -ceq 'complexity' })[0]
        $complex = @($complexity.Fields | Where-Object { $_.Name -ceq 'complex' })[0]
        $places = @($complex.Fields | Where-Object { $_.Name -ceq 'runsOn' })[0]
        return , [string[]]@($places.Default)
    }
    throw "The settings file has schema version $SchemaVersion. No default of the places of a complex job is known for it."
}
