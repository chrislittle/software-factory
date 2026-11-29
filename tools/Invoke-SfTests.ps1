#Requires -Version 7
<#
.SYNOPSIS
    The one way to run this repository's checks: the Pester install check, the
    analyzer, the Pester suite and the node tests - in CI's order.

.DESCRIPTION
    It CHECKS THE PESTER INSTALL BEFORE IT USES IT. In the target repository a
    script wrote through a variable named $p after calling Invoke-Pester, which
    wrote over Pester's own source. The damage was invisible until the next run,
    when every test in a file failed with a parse error that named a Pester
    line and nothing of yours. So the runner parses every installed Pester first
    and, if one is damaged, says so in one line with the repair command.

    It PINS the Pester version CI installs. A bare Invoke-Pester takes the
    newest installed version, which can be another major version than CI's.

    It fails on Pester's verdict, not only on the failed count: a Describe that
    throws while Pester reads it runs only the tests found before the throw and
    reports "0 failed". A container error, or a run that found no test, fails.

.PARAMETER TestPath
    A folder or ONE test file. Default: tests/unit.

.PARAMETER TestsOnly
    Run the Pester tests alone: no analyzer and no node tests.

.PARAMETER NoJs
    Run everything except the node tests (CI runs them in their own job).
#>
[CmdletBinding()]
param(
    # The version .github/workflows/ci.yml installs. Change both together.
    [Parameter()][string]$PesterVersion = '5.9.1',
    [Parameter()][string]$AnalyzerVersion = '1.25.0',
    [Parameter()][string]$TestPath = 'tests/unit',
    [Parameter()][switch]$TestsOnly,
    [Parameter()][switch]$NoJs
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
Push-Location $repoRoot
try {
    # ---- 0. is the toolchain intact? ------------------------------------
    # Every installed version, not only the pinned one: a damaged newer copy is
    # what a bare Invoke-Pester picks up next.
    $damaged = @()
    foreach ($mod in Get-Module Pester -ListAvailable) {
        $dir = Split-Path $mod.Path -Parent
        $files = Get-ChildItem $dir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -in '.ps1', '.psm1' }
        foreach ($file in $files) {
            $parseErrors = $null
            [System.Management.Automation.Language.Parser]::ParseFile(
                $file.FullName, [ref]$null, [ref]$parseErrors) | Out-Null
            if ($parseErrors.Count) {
                $damaged += [pscustomobject]@{ Version = $mod.Version; File = $file.Name; First = $parseErrors[0].Message }
            }
        }
    }
    if ($damaged.Count) {
        Write-Host 'YOUR PESTER INSTALL IS DAMAGED. This is not a fault in your tests.' -ForegroundColor Red
        foreach ($d in $damaged) { Write-Host ('  Pester {0}  {1}: {2}' -f $d.Version, $d.File, $d.First) -ForegroundColor Red }
        foreach ($v in ($damaged.Version | Sort-Object -Unique)) {
            Write-Host ('Repair it with: Install-Module Pester -RequiredVersion {0} -Force -SkipPublisherCheck -Scope CurrentUser' -f $v) -ForegroundColor Yellow
        }
        exit 2
    }

    # ---- 0b. pin Pester BEFORE anything else loads it -------------------
    # PSScriptAnalyzer loads the Pester assembly. After that, importing another
    # Pester version fails with "Assembly with same name is already loaded".
    if (-not (Get-Module Pester -ListAvailable | Where-Object { $_.Version -eq [version]$PesterVersion })) {
        throw "Pester $PesterVersion is not installed. Install it with: Install-Module Pester -RequiredVersion $PesterVersion -Force -SkipPublisherCheck -Scope CurrentUser"
    }
    Import-Module Pester -RequiredVersion $PesterVersion -Force

    if (-not $TestsOnly) {
        # ---- 1. analyzer --------------------------------------------------
        Write-Host 'PSScriptAnalyzer...' -ForegroundColor Cyan
        if (-not (Get-Module PSScriptAnalyzer -ListAvailable | Where-Object { $_.Version -eq [version]$AnalyzerVersion })) {
            throw "PSScriptAnalyzer $AnalyzerVersion is not installed. Install it with: Install-Module PSScriptAnalyzer -RequiredVersion $AnalyzerVersion -Force -Scope CurrentUser"
        }
        Import-Module PSScriptAnalyzer -RequiredVersion $AnalyzerVersion -Force
        $found = @(@('src', 'tools') | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object {
                Invoke-ScriptAnalyzer -Path $_ -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
            })
        $analyzerErrors = @($found | Where-Object Severity -eq 'Error')
        if ($analyzerErrors.Count) {
            $found | Format-Table -AutoSize | Out-String | Write-Host
            throw "$($analyzerErrors.Count) PSScriptAnalyzer error(s)."
        }
        Write-Host ('  clean ({0} warning(s))' -f $found.Count) -ForegroundColor Green
    }

    # ---- 2. the Pester suite, on the pinned version ---------------------
    Write-Host "Pester $PesterVersion on $TestPath..." -ForegroundColor Cyan
    $config = New-PesterConfiguration
    $config.Run.Path = $TestPath
    $config.Run.PassThru = $true
    $config.Output.Verbosity = 'Normal'
    $result = Invoke-Pester -Configuration $config

    $containerErrors = @($result.Containers | Where-Object { $_.ErrorRecord.Count -gt 0 })
    $problems = @()
    if ($result.Result -ne 'Passed') { $problems += "Pester says the run is $($result.Result)." }
    if ($result.FailedCount) { $problems += "$($result.FailedCount) test(s) failed." }
    if ($result.FailedBlocksCount) { $problems += "$($result.FailedBlocksCount) block(s) failed in BeforeAll or AfterAll." }
    if ($containerErrors.Count) { $problems += "$($containerErrors.Count) file(s) threw while Pester read them: $(($containerErrors | ForEach-Object { Split-Path ([string]$_.Item) -Leaf }) -join ', ')." }
    if ($result.PassedCount -eq 0) { $problems += 'No test passed, so the run proves nothing.' }
    if ($problems.Count) {
        foreach ($line in $problems) { Write-Host "  $line" -ForegroundColor Red }
        exit 1
    }
    Write-Host ('  {0} passed, {1} skipped' -f $result.PassedCount, $result.SkippedCount) -ForegroundColor Green

    # ---- 3. the node tests ----------------------------------------------
    if (-not $TestsOnly -and -not $NoJs) {
        & (Join-Path $PSScriptRoot 'Invoke-SfJsTests.ps1')
        if ($LASTEXITCODE) { exit 1 }
    }
    $global:LASTEXITCODE = 0
}
finally {
    Pop-Location
}
