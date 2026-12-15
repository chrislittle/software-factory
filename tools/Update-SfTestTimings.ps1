#Requires -Version 7
<#
.SYNOPSIS
    SF-TEST-PARALLEL-1: write tests/test-timings.json - the measured seconds
    of each test file, which tools/Invoke-SfPesterParallel.ps1 balances its
    groups on - from the saved output of a run.

.DESCRIPTION
    tools/Invoke-SfPesterParallel.ps1 -ShowTimings writes one line for each
    test file it ran: "sf-test-seconds <seconds> <file>". This tool reads
    those lines and writes the timings file.

    A file this output does not name keeps the time the timings file gives
    it. A file that is no longer in the test folder is removed. The names are
    in ordinal order, so the file changes only where a time changes. A run
    never writes the timings file by itself: every run reads the same numbers
    from the commit, so every run makes the same split.

    Measure with one group (-Groups 1) when you can: groups that run at the
    same time share the processor, so their times are larger and less even.

.PARAMETER LogPath
    Saved output of tools/Invoke-SfPesterParallel.ps1 -ShowTimings, or of
    tools/Invoke-SfTests.ps1 -ShowTimings.

.PARAMETER Source
    What the file says the times were measured on.

.PARAMETER TestRoot
    The test folder the file names are relative to. Default tests/unit.

.PARAMETER OutPath
    Default tests/test-timings.json.

.EXAMPLE
    ./tools/Invoke-SfTests.ps1 -TestsOnly -Groups 1 -ShowTimings *> pester.log
    ./tools/Update-SfTestTimings.ps1 -LogPath pester.log
#>
[CmdletBinding()]
param(
    # Required for a run. Not Mandatory: a Mandatory parameter makes a
    # dot-source (the tests load the functions so) wait for a keyboard.
    [Parameter()][string[]]$LogPath,
    [Parameter()][string]$Source = 'one group on a PC',
    [Parameter()][string]$TestRoot = (Join-Path $PSScriptRoot '..' 'tests' 'unit'),
    [Parameter()][string]$OutPath = (Join-Path $PSScriptRoot '..' 'tests' 'test-timings.json')
)

$ErrorActionPreference = 'Stop'

function Get-SfTimingLines {
    <#
    .SYNOPSIS
        The seconds of each test file named in a text, by file. A log can put
        a time stamp before each line, so the line may start anywhere. A file
        named twice keeps its larger time.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $found = @{}
    foreach ($m in [regex]::Matches($Text, '(?m)sf-test-seconds (\d+(?:\.\d+)?) (\S+\.Tests\.ps1)\s*$')) {
        $value = [double]::Parse($m.Groups[1].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $key = $m.Groups[2].Value
        if (-not $found.ContainsKey($key) -or $found[$key] -lt $value) { $found[$key] = $value }
    }
    $found
}

function Merge-SfTestTimings {
    <#
    .SYNOPSIS
        The new timings: a measured file gets its new time, rounded to a
        tenth of a second; another file keeps the time it had; a file not in
        the test folder now is removed. Ordered by name, ordinal.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Old,
        [Parameter(Mandatory)][hashtable]$Measured,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Present
    )
    $merged = @{}
    foreach ($key in $Present) {
        if ($Measured.ContainsKey($key)) { $merged[$key] = [Math]::Round([double]$Measured[$key], 1) }
        elseif ($Old.ContainsKey($key)) { $merged[$key] = [double]$Old[$key] }
    }
    $names = [string[]]@($merged.Keys)
    [Array]::Sort($names, [System.StringComparer]::Ordinal)
    $ordered = [ordered]@{}
    foreach ($name in $names) { $ordered[$name] = $merged[$name] }
    $ordered
}

if ($MyInvocation.InvocationName -eq '.') { return }
if (-not $LogPath) { throw 'Give -LogPath: the saved output of a run with -ShowTimings.' }

$measured = @{}
foreach ($log in $LogPath) {
    $lines = Get-SfTimingLines -Text ([System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $log).Path))
    foreach ($key in $lines.Keys) { if (-not $measured.ContainsKey($key) -or $measured[$key] -lt $lines[$key]) { $measured[$key] = $lines[$key] } }
}
if (-not $measured.Count) {
    throw 'The output names no test file time (no "sf-test-seconds" line). Give the output of a run with -ShowTimings.'
}

$root = (Resolve-Path -LiteralPath $TestRoot).Path
$present = @(Get-ChildItem -LiteralPath $root -Filter '*.Tests.ps1' -Recurse -File |
        ForEach-Object { [System.IO.Path]::GetRelativePath($root, $_.FullName).Replace('\', '/') })
$old = @{}
if (Test-Path -LiteralPath $OutPath -PathType Leaf) {
    $data = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $OutPath).Path) | ConvertFrom-Json
    foreach ($prop in @($data.seconds.PSObject.Properties)) { $old[[string]$prop.Name] = [double]$prop.Value }
}
$seconds = Merge-SfTestTimings -Old $old -Measured $measured -Present $present
$out = [ordered]@{
    about    = 'SF-TEST-PARALLEL-1: the seconds of each test file, which tools/Invoke-SfPesterParallel.ps1 balances its groups on. Written by tools/Update-SfTestTimings.ps1; a test run only reads it.'
    measured = [DateTime]::UtcNow.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    source   = $Source
    seconds  = $seconds
}
$json = ($out | ConvertTo-Json -Depth 4) -replace "`r`n", "`n"
$fullOut = [System.IO.Path]::GetFullPath($OutPath)
[System.IO.File]::WriteAllText($fullOut, $json + "`n", [System.Text.UTF8Encoding]::new($false))
$measuredHere = @($present | Where-Object { $measured.ContainsKey($_) }).Count
Write-Host ('{0}: {1} test files measured, {2} kept from before, {3} with no time.' -f $fullOut, $measuredHere, (@($seconds.Keys).Count - $measuredHere), ($present.Count - @($seconds.Keys).Count))
