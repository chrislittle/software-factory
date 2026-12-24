function ConvertFrom-SfPathGlob {
    <#
    .SYNOPSIS
        The regular expression for one path pattern of the settings file.
    .DESCRIPTION
        A pattern is a whole path from the root of the repository, with / between
        folders:
        - ** is any number of folders, none included, when it stands alone
          between slashes or at an end ("src/**/x.ps1" matches "src/x.ps1");
        - * is any characters inside one folder or file name;
        - ? is one character that is not /;
        - every other character means itself. The settings reader refuses a
          pattern with !, {, } or a comma, which other tools read as a rule
          (SF-RISKY-GLOB-1; Get-SfTargetSettingsField).
        A pattern with no * and no ? names a file or a folder (design section
        9), so it matches that path and every path under it, as if /** were
        added: "infra" matches "infra" and "infra/main.bicep", not
        "infrastructure/a" (SF-SETTINGS-1 re-review: ".github" matched nothing
        under .github).
        The caller matches the expression with case ignored (Test-SfRiskyPath).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Pattern)

    $rx = [System.Text.StringBuilder]::new('^')
    $i = 0
    while ($i -lt $Pattern.Length) {
        $c = $Pattern[$i]
        if ($c -eq '*' -and $i + 1 -lt $Pattern.Length -and $Pattern[$i + 1] -eq '*') {
            $atStart = ($i -eq 0) -or ($Pattern[$i - 1] -eq '/')
            $slashAfter = ($i + 2 -lt $Pattern.Length) -and ($Pattern[$i + 2] -eq '/')
            if ($atStart -and $slashAfter) {
                # "**/" : no folder, or any folders.
                [void]$rx.Append('(?:.*/)?')
                $i += 3
                continue
            }
            [void]$rx.Append('.*')
            $i += 2
            continue
        }
        if ($c -eq '*') { [void]$rx.Append('[^/]*') }
        elseif ($c -eq '?') { [void]$rx.Append('[^/]') }
        else { [void]$rx.Append([regex]::Escape([string]$c)) }
        $i++
    }
    if ($Pattern.IndexOfAny([char[]]'*?') -lt 0) { [void]$rx.Append('(?:/.*)?') }
    [void]$rx.Append('$')
    $rx.ToString()
}
