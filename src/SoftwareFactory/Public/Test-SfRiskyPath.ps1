function Test-SfRiskyPath {
    <#
    .SYNOPSIS
        Says whether a change to one or more paths is risky, from the target's
        settings file.
    .DESCRIPTION
        Design section 5: a job on a risky path gets the security reviewer.
        The answer comes from the settings that Read-SfTargetSettings gave
        back (risk.securityPassPaths and risk.layer2ScanPaths) and from the
        floor of risky paths (Get-SfRiskyPathFloor; SF-RISKY-FLOOR-1). The
        settings add to the floor and never remove from it.

        Without -Layer2Scan: true when any path matches a pattern of either
        list or of the floor, because a path that needs the layer-2 scan
        needs the security pass too. With -Layer2Scan: true when any path
        matches a pattern of risk.layer2ScanPaths; the floor is for the
        security pass only (design section 5, Merging).

        Case is ignored, and \ is read as /: a false "risky" costs one more
        review, while a false "not risky" skips the security pass. A leading
        ./ or / is removed. An empty list of paths, or an empty path, is
        refused: no path has no answer.
    .EXAMPLE
        Test-SfRiskyPath -Settings $settings -Path 'infra/main.bicep' -Layer2Scan
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][PSTypeName('SoftwareFactory.TargetSettings')]$Settings,
        [Parameter(Mandatory)][string[]]$Path,
        [switch]$Layer2Scan
    )

    $patterns = @($Settings.risk.layer2ScanPaths)
    if (-not $Layer2Scan) { $patterns += @($Settings.risk.securityPassPaths) + @(Get-SfRiskyPathFloor) }
    $expressions = @($patterns | ForEach-Object { ConvertFrom-SfPathGlob -Pattern $_ })

    foreach ($one in $Path) {
        $normal = $one.Replace([char]92, [char]47)
        while ($normal.StartsWith('./')) { $normal = $normal.Substring(2) }
        $normal = $normal.TrimStart([char]47)
        foreach ($rx in $expressions) {
            if ([regex]::IsMatch($normal, $rx, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) { return $true }
        }
    }
    $false
}
