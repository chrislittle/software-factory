# Which jobs need a test record (SF-FAIL-BEFORE-PASS-AFTER-1; design section
# 5, The test record, The switch and A job that needs no test). One rule for the whole
# factory, from the settings file alone: the guard asks it, and a later
# reader (the step that asks for the two test runs) asks the same function.

function Test-SfTestRecordOn {
    <#
        The switch of the test record check (design section 5, The test
        record, The switch). True only when the settings file has a
        testRecord section, in settings that Read-SfTargetSettings read. The
        reader gives no testRecord field for a file with no section. A
        section with nothing in it is on.

        The guard, the readiness check and the merge command ask this one
        function. SF-TEST-RECORD-WRITER-1 writes the section when a part
        writes the test record.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][PSTypeName('SoftwareFactory.TargetSettings')]$Settings)
    $field = $Settings.PSObject.Properties['testRecord']
    ($null -ne $field) -and ($null -ne $field.Value)
}

function Test-SfTestRecordNeeded {
    <#
        True when a change to these paths needs a test record: the check is
        on (Test-SfTestRecordOn), and at least one path is on no pattern of
        testRecord.notNeededPaths, in settings that Read-SfTargetSettings
        read. With the check on, false only when every path is on a pattern:
        a section with no list, or with an empty list, has no pattern, so
        every change needs a test record. With the check off, always false.

        The caller gives each changed path, and the old path of each renamed
        file (Get-SfChangedPath). An empty list of paths is refused: no path
        has no answer.

        A path is matched as GitHub gives it, with its case: a false "needs
        one" costs a wait, while a false "needs none" skips the proof. So
        Docs/a.md is not on the pattern docs/**. Test-SfRiskyPath ignores
        case for the same reason, in the other direction.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][PSTypeName('SoftwareFactory.TargetSettings')]$Settings,
        [Parameter(Mandatory)][string[]]$Path
    )
    if (-not (Test-SfTestRecordOn -Settings $Settings)) { return $false }
    $expressions = @(@($Settings.testRecord.notNeededPaths) | Where-Object { $_ } | ForEach-Object { ConvertFrom-SfPathGlob -Pattern $_ })
    foreach ($one in $Path) {
        $exempt = $false
        foreach ($rx in $expressions) {
            if ([regex]::IsMatch($one, $rx, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) { $exempt = $true; break }
        }
        if (-not $exempt) { return $true }
    }
    $false
}