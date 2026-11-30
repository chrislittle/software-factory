#Requires -Version 7
<#
.SYNOPSIS
    Writes src/app/demo/demo-snapshot.js from src/app/demo/demo-snapshot.json.
.DESCRIPTION
    SF-APP-DEMO-1, design section 11 (The demo mode). The demo of the app
    shows the example data in demo-snapshot.json, an app snapshot (schema
    app-snapshot). A page that a browser opens as a local file cannot read a
    JSON file beside it, so the page reads the same data from a script file.
    This tool writes that script file: one line that sets
    window.SF_DEMO_SNAPSHOT to the JSON text, as it is.

    It refuses a JSON file that the app-snapshot schema refuses, and then
    writes nothing.

    Run it after you change demo-snapshot.json.
    tests/unit/AppDemo.Tests.ps1 fails when the committed script file differs
    from what this tool writes.
.PARAMETER Root
    The repository root. Default: the folder above tools.
.PARAMETER OutPath
    Where to write the script file. Default: src/app/demo/demo-snapshot.js
    under -Root.
#>
[CmdletBinding()]
param(
    [string]$Root = (Join-Path $PSScriptRoot '..'),
    [string]$OutPath
)

$ErrorActionPreference = 'Stop'
$rootFull = [System.IO.Path]::GetFullPath($Root)
$jsonPath = Join-Path $rootFull 'src/app/demo/demo-snapshot.json'
$schemaPath = Join-Path $rootFull 'schemas/app-snapshot.schema.json'
if (-not $OutPath) { $OutPath = Join-Path $rootFull 'src/app/demo/demo-snapshot.js' }
$outFull = [System.IO.Path]::GetFullPath($OutPath)

# Line ends are LF on every machine (.gitattributes), so the written file is
# the same everywhere.
$json = ([System.IO.File]::ReadAllText($jsonPath) -replace "`r`n", "`n").Trim()
$schemaErrors = $null
$valid = Test-Json -Json $json -SchemaFile $schemaPath -ErrorAction SilentlyContinue -ErrorVariable schemaErrors
if (-not $valid -or @($schemaErrors).Count) {
    $why = if (@($schemaErrors).Count) { $schemaErrors[0].Exception.Message } else { 'no reason given' }
    throw "The app-snapshot schema refuses $jsonPath, so Update-SfAppDemo wrote nothing. $why"
}

$lines = @(
    '/* The example data of the demo mode of the app (SF-APP-DEMO-1, design'
    ' * section 11, The demo mode). tools/Update-SfAppDemo.ps1 writes this file'
    ' * from demo-snapshot.json: change that file, then run the tool.'
    ' * tests/unit/AppDemo.Tests.ps1 fails when the two differ. */'
    "window.SF_DEMO_SNAPSHOT = $json;"
)
[System.IO.File]::WriteAllText($outFull, (($lines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
Write-Host "Update-SfAppDemo wrote $outFull."
