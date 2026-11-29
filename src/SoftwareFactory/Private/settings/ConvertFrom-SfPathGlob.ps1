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
        - every other character means itself.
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
    [void]$rx.Append('$')
    $rx.ToString()
}
