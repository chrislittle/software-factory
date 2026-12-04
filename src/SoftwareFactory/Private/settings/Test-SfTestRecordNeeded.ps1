# Which jobs need a test record (SF-FAIL-BEFORE-PASS-AFTER-1; design section
# 5, The test record, A job that needs no test). One rule for the whole
# factory, from the settings file alone: the guard asks it, and a later
# reader (the step that asks for the two test runs) asks the same function.

function Test-SfTestRecordNeeded {
    <#
        True when a change to these paths needs a test record: at least one
        path is on no pattern of testRecord.notNeededPaths, in settings that
        Read-SfTargetSettings read. False only when every path is on a
        pattern. Settings with no list, or with an empty list, have no
        pattern: every change needs a test record until the owner writes one.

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