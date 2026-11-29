#Requires -Version 7
<#
.SYNOPSIS
    Runs every node test file in tests/js (*.test.js), one node process each.

.DESCRIPTION
    The app is plain JavaScript with no build step, so its tests are plain node
    files that use tests/js/_harness.js. Each file exits 1 when a test in it
    fails or does not finish. This runner fails when any file fails, and when
    it finds no test file: a run that read nothing proves nothing.
#>
[CmdletBinding()]
param(
    [Parameter()][string]$TestPath = 'tests/js'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$folder = Join-Path $repoRoot $TestPath
Write-Host 'Node tests...' -ForegroundColor Cyan
if (-not (Get-Command node -CommandType Application -ErrorAction SilentlyContinue)) {
    throw 'node is not installed, so the node tests cannot run.'
}
$files = @(Get-ChildItem -LiteralPath $folder -Filter '*.test.js' -File -Recurse | Sort-Object FullName)
if (-not $files.Count) {
    Write-Host "  No test file in $TestPath." -ForegroundColor Red
    exit 1
}
$failed = @()
foreach ($file in $files) {
    & node $file.FullName
    if ($LASTEXITCODE) { $failed += $file.Name }
}
if ($failed.Count) {
    Write-Host "  These node test files failed: $($failed -join ', ')." -ForegroundColor Red
    exit 1
}
Write-Host ('  {0} file(s) passed' -f $files.Count) -ForegroundColor Green
$global:LASTEXITCODE = 0
