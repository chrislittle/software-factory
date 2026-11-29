# The SoftwareFactory module: every .ps1 under Private/ and Public/ is loaded;
# only the functions defined in Public/ are exported.
#
# Layout (CLAUDE.md "Layout"): Public/ = one exported cmdlet per file;
# Private/external/ = every call that leaves the process (hard rule 2);
# Private/guard/, Private/steps/ and the other folders = pure logic.
#
# A new part adds files only; it never edits this file. Two builders working
# at once therefore never meet here - except by giving two functions one name,
# which the loader refuses below.

$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -Recurse -File -ErrorAction SilentlyContinue)
$public = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -Recurse -File -ErrorAction SilentlyContinue)

# Read every file's top-level functions through the parser BEFORE loading any.
# Top-level statements only: a helper nested in a function body is not a
# module function. The exported names come from the code, not the file names.
$defined = foreach ($file in @($private + $public)) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    foreach ($fn in @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })) {
        [pscustomobject]@{
            Name     = $fn.Name
            File     = [System.IO.Path]::GetRelativePath($PSScriptRoot, $file.FullName)
            IsPublic = ($public.FullName -contains $file.FullName)
        }
    }
}
$defined = @($defined)

# One name in two places: the definition loaded last would replace the other
# with no error, and its callers would run the wrong code (found by the
# SF-MODULE-1 review). Function names ignore case, so this check does too.
$twice = @($defined | Group-Object { $_.Name.ToLowerInvariant() } | Where-Object Count -gt 1)
if ($twice.Count) {
    $where = foreach ($g in $twice) { '{0} ({1})' -f $g.Group[0].Name, (($g.Group.File) -join ', ') }
    throw ('SoftwareFactory: one function name is defined more than once. Rename one: ' + ($where -join '; '))
}

# CLAUDE.md hard rule 8: an exported cmdlet is Verb-SfNoun, in this case.
$publicNames = @($defined | Where-Object IsPublic | ForEach-Object Name)
$badNames = @($publicNames | Where-Object { $_ -cnotmatch '^[A-Z][a-z]+-Sf[A-Z][A-Za-z0-9]*$' })
if ($badNames.Count) {
    throw ('SoftwareFactory: an exported function must be named Verb-SfNoun (CLAUDE.md hard rule 8): ' + ($badNames -join ', '))
}

# Stop on the first error a part file writes while it loads: a Write-Error at
# the top of a file did not stop the import before (SF-MODULE-1 review), and a
# module half loaded is worse than one that refuses. The preference is put
# back after: a module-scope Stop would change how every module function runs.
$loadPreference = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Stop'
    foreach ($file in @($private + $public | Sort-Object FullName)) {
        . $file.FullName
    }
}
finally { $ErrorActionPreference = $loadPreference }
Remove-Variable loadPreference

Export-ModuleMember -Function $publicNames
