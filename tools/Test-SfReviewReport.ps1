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
    has the table files-read only, for the files of -Range, from the reviewed
    commit to the new one. A file that a merge of main brought needs no row:
    the branch does not change it, before the re-check or after it.

.PARAMETER Main
    The branch that the pull request goes to, for -Recheck. Default:
    origin/main. An older copy of it can only ask for more files.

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
    [Parameter()][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._/~^-]*$')][string]$Main = 'origin/main',
    [Parameter()][string]$Root
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
if (-not $Root) { $Root = $repoRoot }
$sf = Import-Module (Join-Path $repoRoot 'src' 'SoftwareFactory' 'SoftwareFactory.psd1') -Force -PassThru
$report = [System.IO.File]::ReadAllText($PSCmdlet.GetUnresolvedProviderPathFromPSPath($ReportPath))

function Get-SfGitDiffText {
    <# One list of git diff. git writes it to a file, so no console code page changes a name. #>
    param([Parameter(Mandatory)][string]$Of, [Parameter(Mandatory)][string[]]$Form)
    $temp = [System.IO.Path]::GetTempFileName()
    try {
        & { $PSNativeCommandUseErrorActionPreference = $false; & git -C $Root diff @Form -z --no-ext-diff "--output=$temp" $Of -- }
        if ($LASTEXITCODE) { throw "git could not list the changed files of $Of (exit code $LASTEXITCODE)." }
        [System.IO.File]::ReadAllText($temp)
    }
    finally { Remove-Item -LiteralPath $temp -Force }
}

$status = Get-SfGitDiffText -Of $Range -Form '--name-status', '-M'
$count = Get-SfGitDiffText -Of $Range -Form '--numstat', '-M'
$changed = & $sf { param($s, $n) ConvertTo-SfReviewChangedFile -Compare (ConvertFrom-SfGitChangedFile -NameStatus $s -NumStat $n) -Complete } $status $count
if ($changed.Reason) { throw "Not known: $($changed.Reason)" }
$files = @($changed.Files)
$fromMain = @()
if ($Recheck) {
    # The files that the branch changes, at the reviewed commit and now.
    $own = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($commit in $Range -split '\.\.\.?') {
        foreach ($name in (Get-SfGitDiffText -Of "$Main...$commit" -Form '--name-only', '--no-renames').Split([char]0)) { $null = $own.Add($name) }
    }
    # git can pair a file of main with one that the branch deleted, as a rename.
    $isOwn = { $own.Contains($_.path) -or ($_.previousPath -and $own.Contains($_.previousPath)) }
    $fromMain = @($files | Where-Object { -not (& $isOwn) } | ForEach-Object { $_.path })
    $files = @($files | Where-Object $isOwn)
}
$tableKind = if ($Recheck) { 'securityReviewer' } else { $Kind }
$answer = & $sf { param($k, $r, $f, $m) Test-SfReviewTable -Kind $k -Report $r -Files $f -Allowed $m } $tableKind $report $files $fromMain
if ($answer.Problem) {
    'Report: refused'
    $answer.Problem
    $answer.Lines
    exit 1
}
'Report: complete'
"Changed files: $($files.Count). The tables say what the reviewer read. They do not prove it."
