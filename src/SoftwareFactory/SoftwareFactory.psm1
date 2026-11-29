# The SoftwareFactory module: every .ps1 under Private/ and Public/ is loaded;
# only the functions defined in Public/ are exported.
#
# Layout (CLAUDE.md "Layout"): Public/ = one exported cmdlet per file;
# Private/external/ = every call that leaves the process (hard rule 2);
# Private/guard/, Private/steps/ and the other folders = pure logic.
#
# A new part adds files only; it never edits this file. Two builders working
# at once therefore never meet here.

$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -Recurse -File -ErrorAction SilentlyContinue)
$public = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -Recurse -File -ErrorAction SilentlyContinue)

foreach ($file in @($private + $public | Sort-Object FullName)) {
    . $file.FullName
}

# Export by what Public/ DEFINES, read through the parser, not by file name:
# a file named after one function that defines another must not export a name
# that does not exist.
$exported = foreach ($file in $public) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    # Top-level statements only: a helper nested in a function body is not a
    # module function and cannot be exported.
    @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }).Name
}
Export-ModuleMember -Function @($exported)
