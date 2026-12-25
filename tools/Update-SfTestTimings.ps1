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

    SF-CI-BALANCE-1: it also reads one line for each top-level Describe block
    of a heavy file ("sf-block-seconds <seconds> <file> <block name>"), and
    writes them as "blocks". The runner cuts a very heavy file into parts on
    them. The time of a file that ran in parts is the sum of its blocks: each
    part reads the whole file and runs its set-up again, so the times of the
    parts added up are more than the file takes. A block that is no longer in
    its file is removed.

    In GitHub Actions each share writes these lines without a switch. Give
    the logs of all the shares of one system together: a line may start with
    GitHub's time stamp. Give the logs of Linux and of Windows together to
    plan for both: each file and each block then keeps its larger time. The tool warns, by name, when the logs have no time
    for a test file or for a part of one.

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

.EXAMPLE
    ./tools/Update-SfTestTimings.ps1 -LogPath share1.log, share2.log, share3.log, share4.log -Source 'the 4 Linux shares of one CI run'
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
        named twice keeps its larger time. The line of a part of a file is
        not the time of a file (Get-SfCutFiles).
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

function Get-SfCutFiles {
    <# The files that a text names as run in parts: "sf-test-seconds <seconds> <file> (part 2 of 3)". #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    [regex]::Matches($Text, '(?m)sf-test-seconds \d+(?:\.\d+)? (\S+\.Tests\.ps1) \(part \d+ of \d+\)\s*$') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
}

function Get-SfMissingTimings {
    <#
    .SYNOPSIS
        The test files, and the parts of a cut file, that no log has a time
        for: the logs of only some shares give an old and a new time in one
        file. A name counts by its exact text. In ordinal order.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string[]]$Texts, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Present)
    $whole = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $parts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $cuts = [System.Collections.Generic.Dictionary[string, int[]]]::new([System.StringComparer]::Ordinal)
    foreach ($text in $Texts) {
        foreach ($m in [regex]::Matches($text, '(?m)sf-test-seconds \d+(?:\.\d+)? (\S+\.Tests\.ps1)(?: \(part (\d+) of (\d+)\))?\s*$')) {
            $file = $m.Groups[1].Value
            if (-not $m.Groups[2].Success) { $null = $whole.Add($file); continue }
            $of = [int]$m.Groups[3].Value
            $null = $parts.Add("$file (part $([int]$m.Groups[2].Value) of $of)")
            $cuts[$file] = [int[]]@(@(if ($cuts.ContainsKey($file)) { $cuts[$file] }) + $of | Select-Object -Unique)
        }
    }
    $missing = [string[]]@(foreach ($file in $Present) {
            if ($whole.Contains($file)) { continue }
            if (-not $cuts.ContainsKey($file)) { $file; continue }
            # Logs of two runs can cut a file in two ways: one whole set is enough.
            $least = $null
            foreach ($of in $cuts[$file]) {
                $gone = @(foreach ($n in 1..$of) { $name = "$file (part $n of $of)"; if (-not $parts.Contains($name)) { $name } })
                if ($null -eq $least -or $gone.Count -lt $least.Count) { $least = $gone }
            }
            $least
        })
    [Array]::Sort($missing, [System.StringComparer]::Ordinal)
    $missing
}

function Add-SfBlockTimingLines {
    <#
    .SYNOPSIS
        Adds the seconds of each block that a text names to -Found, by file
        and then by block name. A block named twice keeps its larger time.
    #>
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Found)
    foreach ($m in [regex]::Matches($Text, '(?m)sf-block-seconds (\d+(?:\.\d+)?) (\S+\.Tests\.ps1) (\S[^\r\n]*?)\s*$')) {
        $value = [double]::Parse($m.Groups[1].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $file = $m.Groups[2].Value
        $name = $m.Groups[3].Value
        if (-not $Found.ContainsKey($file)) { $Found[$file] = @{} }
        if (-not $Found[$file].ContainsKey($name) -or $Found[$file][$name] -lt $value) { $Found[$file][$name] = $value }
    }
}

function Merge-SfBlockTimings {
    <#
    .SYNOPSIS
        The new block times: a measured block gets its new time, rounded to a
        tenth of a second; another block keeps the time it had; a block or a
        file that is not in -Present is removed. Ordered by name, ordinal.
        -Present gives the names of the blocks of each file.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Old,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Measured,
        [Parameter(Mandatory)][AllowEmptyCollection()][hashtable]$Present
    )
    $files = [string[]]@($Present.Keys)
    [Array]::Sort($files, [System.StringComparer]::Ordinal)
    $ordered = [ordered]@{}
    foreach ($file in $files) {
        $was = if ($Old.ContainsKey($file)) { $Old[$file] } else { @{} }
        $now = if ($Measured.ContainsKey($file)) { $Measured[$file] } else { @{} }
        $blocks = Merge-SfTestTimings -Old $was -Measured $now -Present ([string[]]@($Present[$file]))
        if ($blocks.Count) { $ordered[$file] = $blocks }
    }
    $ordered
}

function Get-SfCutFileSeconds {
    <#
    .SYNOPSIS
        The time of a file that ran in parts: the sum of its blocks. A block
        with no time counts as the median of the others, as it does in the
        split. $null when no block has a time.
    #>
    param([Parameter(Mandatory)][AllowNull()][System.Collections.IDictionary]$Blocks, [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Present)
    if (-not $Blocks -or -not $Blocks.Count) { return $null }
    $sizes = @{}
    $ms = @{}
    foreach ($name in $Present) { $sizes[$name] = [long]0 }
    foreach ($name in $Blocks.Keys) { $ms[$name] = [long][Math]::Round([double]$Blocks[$name] * 1000) }
    $sum = [long]0
    foreach ($value in (Get-SfTestWeights -Sizes $sizes -Measured $ms).Values) { $sum += $value }
    $sum / 1000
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
# The runner's own functions: which blocks a file has, and how a block with no
# time counts, are decided there. A dot-source runs nothing.
. (Join-Path $PSScriptRoot 'Invoke-SfPesterParallel.ps1')

$measured = @{}
$blockSeconds = @{}
$cutFiles = @{}
$texts = [System.Collections.Generic.List[string]]::new()
foreach ($log in $LogPath) {
    $text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $log).Path)
    $texts.Add($text)
    Add-SfBlockTimingLines -Text $text -Found $blockSeconds
    foreach ($key in @(Get-SfCutFiles -Text $text)) { $cutFiles[$key] = $true }
    $lines = Get-SfTimingLines -Text $text
    foreach ($key in $lines.Keys) { if (-not $measured.ContainsKey($key) -or $measured[$key] -lt $lines[$key]) { $measured[$key] = $lines[$key] } }
}
if (-not $measured.Count -and -not $cutFiles.Count) {
    throw 'The output names no test file time (no "sf-test-seconds" line). Give the output of a run with -ShowTimings.'
}

$root = (Resolve-Path -LiteralPath $TestRoot).Path
$present = @(Get-ChildItem -LiteralPath $root -Filter '*.Tests.ps1' -Recurse -File |
        ForEach-Object { [System.IO.Path]::GetRelativePath($root, $_.FullName).Replace('\', '/') })
# The tables here ignore case, so two such files would share one time. The
# runner refuses them too (Get-SfSplitErrors).
$twins = @($present | Group-Object | Where-Object Count -gt 1 | ForEach-Object { $_.Group -join ', ' })
if ($twins.Count) { throw "The names of these test files differ only in case: $($twins -join '; '). Rename one." }
$old = @{}
$oldBlocks = @{}
if (Test-Path -LiteralPath $OutPath -PathType Leaf) {
    $data = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $OutPath).Path) | ConvertFrom-Json
    foreach ($prop in @($data.seconds.PSObject.Properties)) { $old[[string]$prop.Name] = [double]$prop.Value }
    $ms = Read-SfBlockTimings -Path $OutPath
    foreach ($file in $ms.Keys) {
        $oldBlocks[$file] = @{}
        foreach ($name in $ms[$file].Keys) { $oldBlocks[$file][$name] = $ms[$file][$name] / 1000 }
    }
}
$presentBlocks = @{}
foreach ($file in @($present | Where-Object { $blockSeconds.ContainsKey($_) -or $oldBlocks.ContainsKey($_) })) {
    $presentBlocks[$file] = @((Get-SfTestBlocks -Path (Join-Path $root $file)).Blocks | ForEach-Object Key)
}
$blocks = Merge-SfBlockTimings -Old $oldBlocks -Measured $blockSeconds -Present $presentBlocks
foreach ($file in $cutFiles.Keys) {
    if ($measured.ContainsKey($file) -or -not $presentBlocks.ContainsKey($file)) { continue }
    $sum = Get-SfCutFileSeconds -Blocks $blocks[$file] -Present $presentBlocks[$file]
    if ($null -ne $sum) { $measured[$file] = $sum }
}
$seconds = Merge-SfTestTimings -Old $old -Measured $measured -Present $present
$out = [ordered]@{
    about    = 'SF-TEST-PARALLEL-1: the seconds of each test file, which tools/Invoke-SfPesterParallel.ps1 balances its groups on. Written by tools/Update-SfTestTimings.ps1; a test run only reads it.'
    measured = [DateTime]::UtcNow.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    source   = $Source
    seconds  = $seconds
}
if ($blocks.Count) { $out.blocks = $blocks }
$json = ($out | ConvertTo-Json -Depth 4) -replace "`r`n", "`n"
$fullOut = [System.IO.Path]::GetFullPath($OutPath)
[System.IO.File]::WriteAllText($fullOut, $json + "`n", [System.Text.UTF8Encoding]::new($false))
$measuredHere = @($present | Where-Object { $measured.ContainsKey($_) }).Count
Write-Host ('{0}: {1} test files measured, {2} kept from before, {3} with no time.' -f $fullOut, $measuredHere, (@($seconds.Keys).Count - $measuredHere), ($present.Count - @($seconds.Keys).Count))
$missing = @(Get-SfMissingTimings -Texts $texts -Present $present)
if ($missing.Count) {
    Write-Host (Format-SfWarningLine -InActions $false -Text "The logs have no time for $($missing.Count) test files or parts: $($missing -join ', '). Give the logs of all the shares.") -ForegroundColor Yellow
}
