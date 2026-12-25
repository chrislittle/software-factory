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
#
# Every variable of the loader itself starts with $sfLoad, and all of them are
# removed at the end. The part files are dot-sourced into this same scope, so a
# shorter name ($file, $key) would overwrite a part's own variable, and the
# clean-up would remove it (found by the SF-MODULE-1 re-review). No part may
# name a variable $sfLoad*.

$sfLoadPrivate = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -Recurse -File -ErrorAction SilentlyContinue)
$sfLoadPublic = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -Recurse -File -ErrorAction SilentlyContinue)
$sfLoadFiles = @($sfLoadPrivate + $sfLoadPublic | Sort-Object FullName)

# Read every file through the parser BEFORE loading any of them.
# Top-level statements only: a helper nested in a function body is not a
# module function. The exported names come from the code, not the file names.
# Each file is parsed once: the check of scoped names below reads the same
# trees (SF-CI-BALANCE-1). They are in a list, each beside its file: a table
# by path ignores case, and lost the tree of a.ps1 when A.ps1 was there too.
$sfLoadTrees = [System.Collections.Generic.List[object]]::new()
$sfLoadDefined = @(foreach ($sfLoadFile in $sfLoadFiles) {
        $sfLoadAst = [System.Management.Automation.Language.Parser]::ParseFile($sfLoadFile.FullName, [ref]$null, [ref]$null)
        $sfLoadTrees.Add([pscustomobject]@{ File = $sfLoadFile.FullName; Ast = $sfLoadAst })
        foreach ($sfLoadFn in @($sfLoadAst.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })) {
            [pscustomobject]@{
                Name     = $sfLoadFn.Name
                File     = [System.IO.Path]::GetRelativePath($PSScriptRoot, $sfLoadFile.FullName)
                IsPublic = ($sfLoadPublic.FullName -contains $sfLoadFile.FullName)
            }
        }
    })

# One name in two places: the definition loaded last would replace the other
# with no error, and its callers would run the wrong code (found by the
# SF-MODULE-1 review). Function names ignore case, so this check does too.
# This first check reads the plain top-level functions before anything loads,
# so it names both files; the check while loading (below) catches the rest.
$sfLoadTwice = @($sfLoadDefined | Group-Object { $_.Name.ToLowerInvariant() } | Where-Object Count -gt 1)
if ($sfLoadTwice.Count) {
    $sfLoadWhere = foreach ($sfLoadGroup in $sfLoadTwice) { '{0} ({1})' -f $sfLoadGroup.Group[0].Name, (($sfLoadGroup.Group.File) -join ', ') }
    throw ('SoftwareFactory: one function name is defined more than once. Rename one: ' + ($sfLoadWhere -join '; '))
}

# A part defines its functions with a plain "function Name". A scoped name
# (function global:X) or an assignment to ${function:X} reaches past this
# module or past the checks here (SF-MODULE-1 re-review), so it is refused.
$sfLoadScoped = @(foreach ($sfLoadTree in $sfLoadTrees) {
        $sfLoadRel = [System.IO.Path]::GetRelativePath($PSScriptRoot, $sfLoadTree.File)
        foreach ($sfLoadPart in $sfLoadTree.Ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -or $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
            if ($sfLoadPart -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                if ($sfLoadPart.Name -match '^(global|script|local|private):') { "$sfLoadRel defines $($sfLoadPart.Name)" }
                continue
            }
            $sfLoadLeft = $sfLoadPart.Left
            if ($sfLoadLeft -is [System.Management.Automation.Language.ConvertExpressionAst]) { $sfLoadLeft = $sfLoadLeft.Child }
            if ($sfLoadLeft -is [System.Management.Automation.Language.VariableExpressionAst] -and $sfLoadLeft.VariablePath.DriveName -eq 'function') {
                "$sfLoadRel assigns $($sfLoadLeft.Extent.Text)"
            }
        }
    })
if ($sfLoadScoped.Count) {
    throw ('SoftwareFactory: a part file must define each function with a plain "function Name": ' + ($sfLoadScoped -join '; '))
}

# CLAUDE.md hard rule 8: an exported cmdlet is Verb-SfNoun, with an approved
# verb (Get-Verb), in this case. ConvertTo and ConvertFrom are approved verbs
# with an inner capital letter (SF-MODULE-1 re-review).
$sfLoadVerbs = @((Get-Verb).Verb)
$sfLoadPublicNames = @($sfLoadDefined | Where-Object IsPublic | ForEach-Object Name)
$sfLoadBadNames = @($sfLoadPublicNames | Where-Object {
        -not ($_ -cmatch '^(?<verb>[A-Za-z]+)-Sf[A-Z][A-Za-z0-9]*$' -and $sfLoadVerbs -ccontains $Matches['verb'])
    })
if ($sfLoadBadNames.Count) {
    throw ('SoftwareFactory: an exported function must be named Verb-SfNoun with an approved verb (CLAUDE.md hard rule 8): ' + ($sfLoadBadNames -join ', '))
}

# Stop on the first error a part file writes while it loads: a Write-Error at
# the top of a file did not stop the import before (SF-MODULE-1 review), and a
# module half loaded is worse than one that refuses.
#
# The module had no $ErrorActionPreference of its own before the load, so its
# functions follow the caller's preference. The one made for the load is
# removed after it, or every module function would keep the load-time value
# (measured by the SF-MODULE-1 re-review).
$sfLoadHadPreference = [bool](Get-Variable -Name ErrorActionPreference -Scope Script -ErrorAction Ignore)
$sfLoadPreference = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Stop'
    # While loading: each function a part leaves behind is owned by that part,
    # with the exact script block it has. After every later file, each owned
    # function must still be there with the same script block. A file that
    # replaces or removes another part's function, by any means (a nested
    # block, Set-Item, Invoke-Expression, a helper dot-sourced from elsewhere,
    # Remove-Item), is refused (SF-MODULE-1 re-reviews).
    #
    # The function drive is listed ONCE after each file. One question for each
    # function after each file was 47,517 questions, and most of the 4 to 5 s
    # that an import took (SF-CI-BALANCE-1). A listing gives the function that
    # a call would run, as the question did, so a global function that shows
    # through in place of a part's own is still a refusal. The keys are in lower
    # case, because function names ignore case.
    $sfLoadOwned = @{}
    $sfLoadNames = @{}
    $sfLoadNow = @{}
    foreach ($sfLoadItem in @(Get-ChildItem -Path function:)) { $sfLoadNow[$sfLoadItem.Name.ToLowerInvariant()] = $sfLoadItem.ScriptBlock; $sfLoadNames[$sfLoadItem.Name.ToLowerInvariant()] = $sfLoadItem.Name }
    foreach ($sfLoadFile in $sfLoadFiles) {
        $sfLoadBefore = $sfLoadNow

        . $sfLoadFile.FullName

        $sfLoadRel = [System.IO.Path]::GetRelativePath($PSScriptRoot, $sfLoadFile.FullName)
        $sfLoadNow = @{}
        foreach ($sfLoadItem in @(Get-ChildItem -Path function:)) { $sfLoadNow[$sfLoadItem.Name.ToLowerInvariant()] = $sfLoadItem.ScriptBlock; $sfLoadNames[$sfLoadItem.Name.ToLowerInvariant()] = $sfLoadItem.Name }
        foreach ($sfLoadKey in $sfLoadOwned.Keys) {
            if (-not [object]::ReferenceEquals($sfLoadNow[$sfLoadKey], $sfLoadOwned[$sfLoadKey].ScriptBlock)) {
                throw ('SoftwareFactory: {0} replaced or removed the function {1} that {2} defines. Rename one.' -f $sfLoadRel, $sfLoadOwned[$sfLoadKey].Name, $sfLoadOwned[$sfLoadKey].File)
            }
        }
        # A function is this part's own when it was not there before the file,
        # or when it is another one now: a global function can have the name of
        # a part's function before the load (SF-CI-BALANCE-1). So two parts
        # that set one global function are refused in that case too.
        foreach ($sfLoadKey in $sfLoadNow.Keys) {
            if (-not $sfLoadOwned.ContainsKey($sfLoadKey) -and -not [object]::ReferenceEquals($sfLoadBefore[$sfLoadKey], $sfLoadNow[$sfLoadKey])) {
                $sfLoadOwned[$sfLoadKey] = [pscustomobject]@{ Name = $sfLoadNames[$sfLoadKey]; ScriptBlock = $sfLoadNow[$sfLoadKey]; File = $sfLoadRel }
            }
        }
    }
}
finally {
    if ($sfLoadHadPreference) { $ErrorActionPreference = $sfLoadPreference }
    else { Remove-Variable -Name ErrorActionPreference -Scope Script -ErrorAction Ignore }
}

# No parameter name here. PSScriptAnalyzer asks PowerShell to resolve one from
# two rules at the same time, and that call can fail
# (SF-RUNNER-STOP-1). The first position is -Function.
Export-ModuleMember $sfLoadPublicNames
Get-Variable -Name 'sfLoad*' -Scope Script | Remove-Variable -Scope Script
