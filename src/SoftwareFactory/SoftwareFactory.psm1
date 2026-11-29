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
# This first check reads the plain top-level functions before anything loads,
# so it names both files; the check while loading (below) catches the rest.
$twice = @($defined | Group-Object { $_.Name.ToLowerInvariant() } | Where-Object Count -gt 1)
if ($twice.Count) {
    $where = foreach ($g in $twice) { '{0} ({1})' -f $g.Group[0].Name, (($g.Group.File) -join ', ') }
    throw ('SoftwareFactory: one function name is defined more than once. Rename one: ' + ($where -join '; '))
}

# A part defines its functions with a plain "function Name". A scoped name
# (function global:X) or an assignment to ${function:X} reaches past this
# module or past the checks here (SF-MODULE-1 re-review), so it is refused.
$scoped = foreach ($file in @($private + $public)) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    $rel = [System.IO.Path]::GetRelativePath($PSScriptRoot, $file.FullName)
    foreach ($fn in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
        if ($fn.Name -match '^(global|script|local|private):') { "$rel defines $($fn.Name)" }
    }
    foreach ($as in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
        $left = $as.Left
        if ($left -is [System.Management.Automation.Language.ConvertExpressionAst]) { $left = $left.Child }
        if ($left -is [System.Management.Automation.Language.VariableExpressionAst] -and $left.VariablePath.DriveName -eq 'function') {
            "$rel assigns $($left.Extent.Text)"
        }
    }
}
if (@($scoped).Count) {
    throw ('SoftwareFactory: a part file must define each function with a plain "function Name": ' + (@($scoped) -join '; '))
}

# CLAUDE.md hard rule 8: an exported cmdlet is Verb-SfNoun, with an approved
# verb (Get-Verb), in this case. ConvertTo and ConvertFrom are approved verbs
# with an inner capital letter (SF-MODULE-1 re-review).
$approvedVerbs = @((Get-Verb).Verb)
$publicNames = @($defined | Where-Object IsPublic | ForEach-Object Name)
$badNames = @($publicNames | Where-Object {
        -not ($_ -cmatch '^(?<verb>[A-Za-z]+)-Sf[A-Z][A-Za-z0-9]*$' -and $approvedVerbs -ccontains $Matches['verb'])
    })
if ($badNames.Count) {
    throw ('SoftwareFactory: an exported function must be named Verb-SfNoun with an approved verb (CLAUDE.md hard rule 8): ' + ($badNames -join ', '))
}

# Stop on the first error a part file writes while it loads: a Write-Error at
# the top of a file did not stop the import before (SF-MODULE-1 review), and a
# module half loaded is worse than one that refuses.
#
# The module had no $ErrorActionPreference of its own before the load, so its
# functions follow the caller's preference. The one made for the load is
# removed after it, or every module function would keep the load-time value
# (measured by the SF-MODULE-1 re-review).
$hadPreference = [bool](Get-Variable -Name ErrorActionPreference -Scope Script -ErrorAction Ignore)
$loadPreference = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Stop'
    # While loading: every function a file leaves behind, read by the file
    # its code came from. A name a second file defines again (in a nested
    # block, for example) is refused, so no part replaces another's function.
    $ownerOf = @{}
    foreach ($file in @($private + $public | Sort-Object FullName)) {
        . $file.FullName
        foreach ($item in @(Get-ChildItem -Path function: | Where-Object { $_.ScriptBlock.File -eq $file.FullName })) {
            $key = $item.Name.ToLowerInvariant()
            if ($ownerOf.ContainsKey($key) -and $ownerOf[$key] -ne $file.FullName) {
                throw ('SoftwareFactory: one function name is defined more than once. Rename one: {0} ({1}, {2})' -f $item.Name,
                    [System.IO.Path]::GetRelativePath($PSScriptRoot, $ownerOf[$key]), [System.IO.Path]::GetRelativePath($PSScriptRoot, $file.FullName))
            }
            $ownerOf[$key] = $file.FullName
        }
    }
}
finally {
    if ($hadPreference) { $ErrorActionPreference = $loadPreference }
    else { Remove-Variable -Name ErrorActionPreference -Scope Script -ErrorAction Ignore }
}
Remove-Variable -Name hadPreference, loadPreference, ownerOf, item, key, file, ast, rel, fn, as, left, scoped, twice, approvedVerbs, badNames -ErrorAction Ignore

Export-ModuleMember -Function $publicNames
