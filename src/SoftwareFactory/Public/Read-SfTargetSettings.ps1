function Read-SfTargetSettings {
    <#
    .SYNOPSIS
        Reads the JSON text of a target's settings file (schema
        target-settings v1), or refuses it with every reason, in plain
        sentences.
    .DESCRIPTION
        Design section 9 and design rule 10: the settings file holds what is
        special to one target. The bootstrap writes it as
        .factory/settings.json in the target (design section 13).

        This function is pure: it takes the text, not a path or a repository,
        so the caller reads the file through the external call boundary.

        It refuses, by throwing one error that starts with "The settings file
        is refused.":
        - an empty text, text that is not JSON, or JSON that is not an object;
        - no schemaVersion, or a schemaVersion other than 1. Then it names
          nothing else: the fields of a version it does not know are not read;
        - each required field that is missing or null, each field it does not
          know (names are compared with their case), and each value of the
          wrong kind;
        - the Azure Functions coordinator with no Azure region, a later
          release step in the public repository with no public repository, and
          two paid tests with one name.
        It fills a default only where docs/design.md names one (the field table
        in Get-SfTargetSettingsField). A refusal is never a pass and never a
        fail: the caller lets the job wait for the owner (CLAUDE.md hard rule
        13).
    .OUTPUTS
        An object of type SoftwareFactory.TargetSettings with every field of
        the schema, the defaults filled in. Test-SfRiskyPath takes it.
    .EXAMPLE
        $settings = Read-SfTargetSettings -Json $text
    #>
    [CmdletBinding()]
    [OutputType('SoftwareFactory.TargetSettings')]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][AllowNull()][string]$Json
    )

    $refuse = {
        param([string[]]$Sentences)
        throw ('The settings file is refused. ' + ($Sentences -join ' '))
    }

    if ([string]::IsNullOrWhiteSpace($Json)) { & $refuse 'The settings file is empty.' }
    $doc = $null
    try { $doc = ConvertFrom-Json -InputObject $Json -AsHashtable -NoEnumerate -Depth 64 -ErrorAction Stop }
    catch { & $refuse 'The settings file is not valid JSON.' }
    if ($doc -isnot [System.Collections.IDictionary]) { & $refuse 'The settings file is not a JSON object.' }

    # The version first, and alone: the fields of a version this factory does
    # not know are not read, so nothing is guessed from them.
    $docKeys = @($doc.Keys)
    if ($docKeys -cnotcontains 'schemaVersion') { & $refuse 'The settings file does not give its schema version (schemaVersion).' }
    $version = $doc['schemaVersion']
    if ((ConvertTo-SfSettingsWhole $version) -ne 1 -or $version -is [bool]) {
        & $refuse "The settings file has schema version $(ConvertTo-Json -InputObject $version -Compress). The factory reads only version 1."
    }

    $body = [ordered]@{}
    foreach ($key in $docKeys) { if ($key -cne 'schemaVersion') { $body[$key] = $doc[$key] } }
    $refusals = [System.Collections.Generic.List[string]]::new()
    $values = Read-SfSettingsObject -Fields (Get-SfTargetSettingsField) -Node $body -Prefix '' -Refusals $refusals

    # The rules across fields. Each one reads whether a field was GIVEN, from
    # the file itself, so a value already refused for its form is not named a
    # second time as missing.
    $given = {
        param($Parent, [string]$Name)
        ($Parent -is [System.Collections.IDictionary]) -and (@($Parent.Keys) -ccontains $Name) -and ($null -ne $Parent[$Name])
    }
    $coordinatorRaw = $doc['coordinator']
    if ($values['roles'] -and $values['roles']['coordinator'] -ceq 'azure-functions' -and
        $coordinatorRaw -is [System.Collections.IDictionary] -and -not (@($coordinatorRaw.Keys) -ccontains 'azureRegion')) {
        $refusals.Add('The coordinator is the Azure Functions app. The settings file does not give its Azure region (coordinator.azureRegion).')
    }
    $releaseRaw = $doc['release']
    if ($values['release'] -and -not (& $given $releaseRaw 'publicRepository') -and
        @($values['release']['laterSteps'] | Where-Object { $_ -and $_['repository'] -ceq 'public' }).Count) {
        $refusals.Add('A later release step is in the public repository. The settings file does not give the public repository (release.publicRepository).')
    }
    $paidNames = @($values['paidTests'] | Where-Object { $_ -and $_['name'] } | ForEach-Object { $_['name'] })
    # Case is ignored here: two names that differ only in case would be read
    # as one paid test by a person, so they are refused too.
    foreach ($group in @($paidNames | Group-Object | Where-Object Count -gt 1)) {
        $refusals.Add("Two paid tests have the name '$($group.Name)' (paidTests). Each paid test needs its own name.")
    }

    if ($refusals.Count) { & $refuse $refusals.ToArray() }

    $result = [ordered]@{ schemaVersion = 1 }
    foreach ($key in $values.Keys) { $result[$key] = $values[$key] }
    $settings = [pscustomobject]$result
    $settings.PSObject.TypeNames.Insert(0, 'SoftwareFactory.TargetSettings')
    $settings
}
