#Requires -Version 7
<#
.SYNOPSIS
    Reads one target repository from GitHub and writes the app snapshot that
    the Software Factory app shows (schema app-snapshot).

.DESCRIPTION
    SF-APP-1. The artifact cannot read GitHub yet (SF-APP-PROBE-1), so this
    tool reads it with gh and writes a snapshot file. The app's snapshot source
    reads that file. The tool only reads: every call is gh api with a GET.

    It reads:
    - every issue (all pages), and keeps the job tickets (a factory: label). The
      control issue and the lock issue that the settings file names are no
      job tickets (SF-CONTROL-ISSUE-JOBS-1);
    - the comments of each job ticket, to find its status comment;
    - every pull request (all pages), and keeps each one that says
      "Closes #<issue>" for a job ticket;
    - the CI result runs on the head commit of each such pull request: the
      jobs named CI result of the workflow runs of that commit
      (SF-CI-RESULT-READ-1);
    - .factory/settings.json and .factory/work-types.json, from the default
      branch that the repository names.

    A read that fails is Not known in the snapshot, with GitHub's answer as
    the reason: the tool still writes the rest. The file can hold several
    repositories; a second run for the same repository replaces its entry.

    The gh calls live in src/SoftwareFactory/Private/external/AppSnapshotGitHub.ps1
    (CLAUDE.md hard rule 2). Start-SfApp makes the same reads for its
    snapshot (SF-APP-LOCAL-1).

.PARAMETER Repository
    The target, as <owner>/<name>.

.PARAMETER OutFile
    The snapshot file. Default: src/app/snapshot.json, beside the app's page,
    which git ignores: the file holds a target's data and is never committed.

.EXAMPLE
    ./tools/Export-SfAppSnapshot.ps1 -Repository contoso/factory-sandbox
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?/[A-Za-z0-9._-]+$')][string]$Repository,
    [Parameter()][string]$OutFile
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
if (-not $OutFile) { $OutFile = Join-Path $repoRoot 'src' 'app' 'snapshot.json' }
$OutFile = [System.IO.Path]::GetFullPath($OutFile)
$sf = Import-Module (Join-Path $repoRoot 'src' 'SoftwareFactory' 'SoftwareFactory.psd1') -Force -PassThru

Write-Host "Reading $Repository from GitHub..." -ForegroundColor Cyan
# The reads live in the boundary folder (CLAUDE.md hard rule 2), where
# Start-SfApp uses the same ones (SF-APP-LOCAL-1).
$reads = & $sf { param($r) Read-SfAppSnapshotReads -Repository $r } $Repository
$entry = & $sf { param($r) ConvertTo-SfAppSnapshotEntry -Reads $r } $reads
$existing = if (Test-Path -LiteralPath $OutFile -PathType Leaf) { [System.IO.File]::ReadAllText($OutFile) } else { $null }
$json = & $sf { param($e, $n) Merge-SfAppSnapshot -ExistingJson $e -Entry $n } $existing $entry
$folder = Split-Path $OutFile -Parent
if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
[System.IO.File]::WriteAllText($OutFile, ($json -replace "`r`n", "`n") + "`n")

$failed = @($entry.reads.Keys | Where-Object { $entry.reads[$_].result -ne 'ok' })
$jobCount = if ($null -eq $entry.jobs) { 'Not known' } else { @($entry.jobs).Count }
Write-Host "Wrote $OutFile. Job tickets: $jobCount." -ForegroundColor Green
# With no settings file read, the snapshot leaves out no issue (hard rule 13).
if ($entry.settings.result -ne 'ok' -and $null -ne $entry.jobs -and @($entry.jobs).Count) {
    Write-Host 'Control issue and lock issue: Not known. The tool has no settings file that it can read, so the count can include them.' -ForegroundColor Yellow
}
foreach ($one in @($entry.leftOutIssues | Where-Object { $_ })) { Write-Host $one.reason -ForegroundColor Yellow }
if ($failed.Count) { Write-Host "These reads failed, and the app shows them as Not known: $($failed -join ', ')." -ForegroundColor Yellow }
