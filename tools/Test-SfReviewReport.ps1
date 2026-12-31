#Requires -Version 7
<#
.SYNOPSIS
    Checks the tables of a review report of this repository: each changed file,
    read in full or not, and the proof of each claim.

.DESCRIPTION
    Design section 5, What a reviewer read (SF-REVIEW-READS-ALL-1). The session
    that coordinates the work runs this tool on the report of sf-reviewer or
    sf-security-reviewer, before the pull request opens (AGENTS.md section 5).
    The rules are those of Publish-SfReviewRecord (Test-SfReviewTable). The
    list of the changed files comes from git, so it has no limit of 300 files.

    The tool prints "Report: complete", or "Report: refused" with each problem
    and the form of the tables. A refused report ends with exit code 1. A list
    that git did not give is an error, never "complete".

    The tables say what the reviewer read. They do not prove it.

.PARAMETER ReportPath
    A file with the whole report. The first line is the verdict.

.PARAMETER Range
    The range of the review, for example main...HEAD.

.PARAMETER Kind
    reviewer (the tables files-read and claims) or securityReviewer
    (files-read only).

.PARAMETER Recheck
    The report is the answer to a re-check of the commits after a verdict. It
    has the table files-read only, for the files of -Range.

.PARAMETER Root
    The repository. Default: the one that holds this tool.

.EXAMPLE
    ./tools/Test-SfReviewReport.ps1 -ReportPath C:/temp/review.md -Range main...HEAD
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReportPath,
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._/~^-]*\.\.\.?[A-Za-z0-9][A-Za-z0-9._/~^-]*$')][string]$Range,
    [Parameter()][ValidateSet('reviewer', 'securityReviewer')][string]$Kind = 'reviewer',
    [Parameter()][switch]$Recheck,
    [Parameter()][string]$Root
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
if (-not $Root) { $Root = $repoRoot }
$sf = Import-Module (Join-Path $repoRoot 'src' 'SoftwareFactory' 'SoftwareFactory.psd1') -Force -PassThru
$report = [System.IO.File]::ReadAllText($PSCmdlet.GetUnresolvedProviderPathFromPSPath($ReportPath))

# git writes each list to a file, so no console code page changes a name.
$lists = @{}
$temp = [System.IO.Path]::GetTempFileName()
try {
    foreach ($form in '--name-status', '--numstat') {
        & { $PSNativeCommandUseErrorActionPreference = $false; & git -C $Root diff $form -z -M --no-ext-diff "--output=$temp" $Range -- }
        if ($LASTEXITCODE) { throw "git could not list the changed files of $Range (exit code $LASTEXITCODE)." }
        $lists[$form] = [System.IO.File]::ReadAllText($temp)
    }
}
finally { Remove-Item -LiteralPath $temp -Force }

$changed = & $sf { param($s, $n) ConvertTo-SfReviewChangedFile -Compare (ConvertFrom-SfGitChangedFile -NameStatus $s -NumStat $n) -Complete } $lists['--name-status'] $lists['--numstat']
if ($changed.Reason) { throw "Not known: $($changed.Reason)" }
$tableKind = if ($Recheck) { 'securityReviewer' } else { $Kind }
$answer = & $sf { param($k, $r, $f) Test-SfReviewTable -Kind $k -Report $r -Files $f } $tableKind $report $changed.Files
if ($answer.Problem) {
    'Report: refused'
    $answer.Problem
    $answer.Lines
    exit 1
}
'Report: complete'
"Changed files: $($changed.Files.Count). The tables say what the reviewer read. They do not prove it."
