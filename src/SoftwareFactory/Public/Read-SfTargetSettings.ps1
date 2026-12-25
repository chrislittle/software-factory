function Read-SfTargetSettings {
    <#
    .SYNOPSIS
        Reads the JSON text of a target's settings file (schema
        target-settings v10, and v2, v3, v4, v5, v6, v7, v8 and v9), or refuses it
        with every reason, in plain sentences.
    .DESCRIPTION
        Design section 9 and design rule 10: the settings file holds what is
        special to one target. The bootstrap writes it as
        .factory/settings.json in the target (design section 13).

        This function is pure: it takes the text, not a path or a repository,
        so the caller reads the file through the external call boundary.

        It refuses, by throwing one error that starts with "The settings file
        is refused.":
        - an empty text, text that is not JSON, or JSON that is not an object;
        - no schemaVersion, or a schemaVersion other than 2, 3, 4, 5, 6, 7, 8, 9
          or 10. Then it names nothing else: the fields of a version it does not know are
          not read. A version 1 file gets one more sentence: the three fields
          to add (owners, controlIssue, versionInWork; SF-MERGE-PROOF-2);
        - a version 2 file that holds a part of version 3: the testRecord
          field, or a trusted source of the kind testRecord
          (SF-FAIL-BEFORE-PASS-AFTER-1). A version 2 file with neither is
          read as version 10;
        - a version 2 or 3 file that holds the gamingCheck field of version 4
          (SF-GAMING-REVIEW-1). A version 3 file with no gamingCheck is read
          as version 10, with the gaming check off;
        - a version 2, 3 or 4 file that holds the complexity field of version
          5 (SF-JOB-FACTS-1). A version 4 file with no complexity is read as
          version 10, with the defaults of each complexity;
        - a version 3, 4 or 5 file whose testRecord section holds testCommand
          or testPaths of version 6 (SF-TEST-RECORD-WRITER-1). A version 5
          file with neither is read as version 10;
        - a version 2 to 6 file with a trusted source of the kind decider of
          version 7 (SF-DECIDER-1). A version 6 file with none is read as
          version 10;
        Version 8 (SF-ROUTE-BUILDER-HOST-1) changed only the default of the
        places of a complex job (complexity.complex.runsOn). A file of
        version 2 to 7 that does not give them keeps its old default, the
        PC only (Get-SfComplexPlaceDefault). A version 7 file is read as
        version 10 with that value;
        - a version 2 to 8 file with the mergeCall value merge-workflow of
          version 9 (SF-MERGE-WORKFLOW-1). A version 8 file with another
          value is read as version 10;
        - a testCommand with no {testFile} item, with two, or with
          {testFile} as its first item;
        - each required field that is missing or null, each field it does not
          know (names are compared with their case), and each value of the
          wrong kind;
        - a path pattern that cannot match a path (it names each one, and says
          once how to write a pattern);
        - a path pattern that holds !, {, } or a comma, in a file of any
          version (SF-RISKY-GLOB-1): the factory reads each one as plain
          text, not as a rule, so the pattern matches only a path with that
          character in its name. Version 10 changed this rule
          only. A version 9 file with no such pattern is read as version 10;
        - a later release step in the public repository with no public
          repository, and two paid tests with one name.
        The coordinator's own settings (the lock issue, the Azure region)
        depend on the coordinator the work-type registry chooses, so
        Get-SfCoordinatorSettingsProblem checks them, not this function.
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
        throw ('The factory refuses the settings file. ' + ($Sentences -join ' '))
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
    $whole = if ($version -is [bool]) { $null } else { ConvertTo-SfSettingsWhole $version }
    if ($whole -ne 2 -and $whole -ne 3 -and $whole -ne 4 -and $whole -ne 5 -and $whole -ne 6 -and $whole -ne 7 -and $whole -ne 8 -and $whole -ne 9 -and $whole -ne 10) {
        $said = "The settings file has schema version $(ConvertTo-Json -InputObject $version -Compress). The factory reads only versions 2, 3, 4, 5, 6, 7, 8, 9 and 10."
        # Version 1 is the form the factory wrote before SF-MERGE-PROOF-2:
        # the owner adds the three new fields, and nothing is guessed.
        if ($whole -eq 1) { & $refuse @($said, 'Add owners, controlIssue and versionInWork, and set schemaVersion to 2.') }
        & $refuse $said
    }
    # Version 3 (SF-FAIL-BEFORE-PASS-AFTER-1) added the testRecord field and
    # the trusted source kind testRecord. A version 2 file is still read: it
    # is a version 3 file with neither, after a check that it holds neither.
    # Version 4 (SF-GAMING-REVIEW-1) added the gamingCheck field: a version 2
    # or 3 file is a version 4 file with no gamingCheck, after a check that
    # it has none. The refusal asks for the lowest version that has every
    # part the file holds.
    $later = [System.Collections.Generic.List[string]]::new()
    if ($whole -eq 2) {
        if ($docKeys -ccontains 'testRecord') { $later.Add('The settings file has schema version 2, and it has the field testRecord of version 3.') }
        $sources = $doc['trustedSources']
        if ((Test-SfSettingsList $sources) -and @($sources | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'testRecord' }).Count) {
            $later.Add('The settings file has schema version 2, and it has a trusted source of the kind testRecord of version 3.')
        }
    }
    $needs = 3
    if ($whole -lt 4 -and $docKeys -ccontains 'gamingCheck') {
        $later.Add("The settings file has schema version $whole, and it has the field gamingCheck of version 4.")
        $needs = 4
    }
    # Version 5 (SF-JOB-FACTS-1) added the complexity field: a file of an
    # older version is a version 5 file with no complexity, after a check
    # that it has none.
    if ($whole -lt 5 -and $docKeys -ccontains 'complexity') {
        $later.Add("The settings file has schema version $whole, and it has the field complexity of version 5.")
        $needs = 5
    }
    # Version 6 (SF-TEST-RECORD-WRITER-1) added testCommand and testPaths to
    # the testRecord section: a file of an older version is a version 6 file
    # with neither, after a check that its section has neither.
    $section = $doc['testRecord']
    if ($whole -lt 6 -and $section -is [System.Collections.IDictionary]) {
        foreach ($newField in 'testCommand', 'testPaths') {
            if (@($section.Keys) -ccontains $newField) {
                $later.Add("The settings file has schema version $whole, and it has the field testRecord.$newField of version 6.")
                $needs = 6
            }
        }
    }
    # Version 7 (SF-DECIDER-1) added the trusted source kind decider: a
    # file of an older version is a version 7 file with no decider source,
    # after a check that it has none.
    $listed = $doc['trustedSources']
    if ($whole -lt 7 -and (Test-SfSettingsList $listed) -and @($listed | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['kind'] -ceq 'decider' }).Count) {
        $later.Add("The settings file has schema version $whole, and it has a trusted source of the kind decider of version 7.")
        $needs = 7
    }
    # Version 9 (SF-MERGE-WORKFLOW-1) added the mergeCall value
    # merge-workflow: a file of an older version is a version 9 file with
    # another value, after a check that it has not that value.
    # Version 10 (SF-RISKY-GLOB-1) added no field and no value. It refuses a
    # path pattern with !, {, } or a comma, and the field table refuses the
    # same pattern in a file of an older version, so nothing is checked here.
    if ($whole -lt 9 -and $doc['mergeCall'] -ceq 'merge-workflow') {
        $later.Add("The settings file has schema version $whole, and it has the mergeCall value merge-workflow of version 9.")
        $needs = 9
    }
    if ($later.Count) { & $refuse @($later.ToArray() + "Set schemaVersion to $needs.") }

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
    $releaseRaw = $doc['release']
    if ($values['release'] -and -not (& $given $releaseRaw 'publicRepository') -and
        @($values['release']['laterSteps'] | Where-Object { $_ -and $_['repository'] -ceq 'public' }).Count) {
        $refusals.Add('A later release step is in the public repository. The settings file does not give the public repository (release.publicRepository).')
    }
    # SF-MERGE-WORKFLOW-1 (security pass): the merge workflow merges with no
    # press of the owner. With factoryMergesByItself false the guard takes a
    # SHIP from an account the builders share, because the owner's press is
    # the check (design section 5). So merge-workflow needs true.
    if ($values['mergeCall'] -ceq 'merge-workflow' -and $values['factoryMergesByItself'] -ne $true) {
        $refusals.Add('The value merge-workflow of who makes the merge call (mergeCall) needs factoryMergesByItself true. The merge workflow merges with no press of the owner.')
    }
    $paidNames = @($values['paidTests'] | Where-Object { $_ -and $_['name'] } | ForEach-Object { $_['name'] })
    # Case is ignored here: two names that differ only in case would be read
    # as one paid test by a person, so they are refused too.
    foreach ($group in @($paidNames | Group-Object | Where-Object Count -gt 1)) {
        $refusals.Add("Two paid tests have the name '$($group.Name)' (paidTests). Each paid test needs its own name.")
    }

    # The test command (SF-TEST-RECORD-WRITER-1; design section 5, The test
    # record, What writes it): the workflow puts the path of the test file in
    # the one {testFile} item, and runs the first item as the program. No
    # item, two, or the path as the program is refused.
    $command = if ($values['testRecord'] -is [System.Collections.IDictionary]) { $values['testRecord']['testCommand'] } else { $null }
    if ($null -ne $command) {
        $marks = @(@($command) | Where-Object { $_ -ceq '{testFile}' }).Count
        if ($marks -ne 1 -or @($command)[0] -ceq '{testFile}') {
            $refusals.Add('The test command (testRecord.testCommand) must hold the item {testFile} exactly once, and not as its first item.')
        }
    }

    if ($refusals.Count) { & $refuse $refusals.ToArray() }

    # Version 8 (SF-ROUTE-BUILDER-HOST-1) changed the default of the places
    # of a complex job. The field table fills the default of version 8, so a
    # file of an older version that does not give the places gets its own
    # version's default back here: a new module never moves an old file's
    # complex jobs to a new place (CLAUDE.md hard rule 1).
    $complexRaw = if ($doc['complexity'] -is [System.Collections.IDictionary]) { $doc['complexity']['complex'] } else { $null }
    if ($whole -lt 8 -and -not (& $given $complexRaw 'runsOn')) {
        $values['complexity']['complex']['runsOn'] = Get-SfComplexPlaceDefault -SchemaVersion $whole
    }

    # The testRecord section is the switch of the test record check
    # (SF-FAIL-BEFORE-PASS-AFTER-1; design section 5, The test record, The
    # switch). A file with no section gives a result with no testRecord
    # field: Test-SfTestRecordOn reads that as off. A section that is null
    # was refused above, so it never reads as off.
    # The gamingCheck field is always given back: false when the file has
    # none (its default), so Test-SfGamingCheckOn reads it as off.
    # The complexity field is always given back, with the default of each
    # value the file does not give (Get-SfTargetSettingsField).
    $result = [ordered]@{ schemaVersion = 10 }
    foreach ($key in $values.Keys) {
        if ($key -ceq 'testRecord' -and $docKeys -cnotcontains 'testRecord') { continue }
        $result[$key] = $values[$key]
    }
    $settings = [pscustomobject]$result
    $settings.PSObject.TypeNames.Insert(0, 'SoftwareFactory.TargetSettings')
    $settings
}
