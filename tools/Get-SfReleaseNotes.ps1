<#
.SYNOPSIS
    Reads the release notes that the factory depends on, and writes the list
    of the last seven whole days (SF-CHANGELOG-WATCH-1).
.DESCRIPTION
    The weekly workflow .github/workflows/changelog-watch.md runs this tool in
    its notes job. It reads the three sources of tools/_SfReleaseNotes.ps1 and
    writes two files in -OutDir:

    - release-notes.md: titles and links, for the one open issue;
    - release-notes-full.md: the same list with the text of each entry, for
      the AI agent.

    In GitHub Actions it also writes the outputs found and unread, and the
    full list to the job summary. A source that cannot be read is "Not read":
    the tool reports it and does not fail, so the issue still gets the list.
    The workflow fails the run for it in its own job.

    It sends no personal data. The only token is the job's own GITHUB_TOKEN
    (in SF_NOTES_TOKEN), and only to api.github.com, which raises the read
    limit of the GitHub REST API.
.PARAMETER Days
    The number of whole days before today (UTC) to list.
.PARAMETER OutDir
    The folder for the two files.
#>
[CmdletBinding()]
param(
    [int]$Days = 7,
    [string]$OutDir = '.'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_SfReleaseNotes.ps1')

$read = {
    param($Source)
    $headers = @{ 'User-Agent' = 'software-factory-changelog-watch' }
    if (([uri]$Source.Url).Host -eq 'api.github.com') {
        $headers['Accept'] = 'application/vnd.github+json'
        $headers['X-GitHub-Api-Version'] = '2022-11-28'
        if ($env:SF_NOTES_TOKEN) { $headers['Authorization'] = "Bearer $env:SF_NOTES_TOKEN" }
    }
    $response = Invoke-WebRequest -Uri $Source.Url -Headers $headers -TimeoutSec 60 -MaximumRetryCount 2 -RetryIntervalSec 10
    $content = $response.Content
    if ($content -is [byte[]]) { $content = [System.Text.Encoding]::UTF8.GetString($content) }
    [string]$content
}

$report = Get-SfReleaseNotesReport -Read $read -Now ([datetimeoffset]::UtcNow) -Days $Days

$null = New-Item -ItemType Directory -Force -Path $OutDir
$outFull = [System.IO.Path]::GetFullPath($OutDir)
[System.IO.File]::WriteAllText((Join-Path $outFull 'release-notes.md'), $report.Issue)
[System.IO.File]::WriteAllText((Join-Path $outFull 'release-notes-full.md'), $report.Full)

if ($env:GITHUB_OUTPUT) {
    "found=$($report.Found)" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
    "unread=$($report.Unread)" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
}
if ($env:GITHUB_STEP_SUMMARY) { $report.Full | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY }

foreach ($n in $report.NotRead) { Write-Host "Not read: $($n.Source) - $($n.Reason)" }
Write-Host "$($report.Found) new release notes from $($report.Since.ToString('yyyy-MM-dd')) to $($report.Until.AddDays(-1).ToString('yyyy-MM-dd')). $($report.Unread) sources could not be read."
