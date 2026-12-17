<#
.SYNOPSIS
    Reads the release notes that the factory depends on, and writes the list
    of the entries that no earlier list named (SF-CHANGELOG-WATCH-1).
.DESCRIPTION
    The weekly workflow .github/workflows/changelog-watch.md runs this tool in
    its notes job. It reads the three sources of tools/_SfReleaseNotes.ps1 for
    the last -Days whole days. In GitHub Actions it first reads the open
    release notes issue, and leaves out each entry that an earlier list of the
    workflow named. The window of a weekly run overlaps the one before it, so
    an entry that appears after a run, dated inside its window, is in the next
    list. It writes two files in -OutDir:

    - release-notes-1.md (and -2, -3 for a long list): titles and links,
      one file for each post on the one open issue;
    - release-notes-full.md: the same list with the text of each entry, for
      the AI agent.

    In GitHub Actions it also writes the outputs found and unread, and the
    issue copy to the job summary. A source that cannot be read is "Not read":
    the tool reports it and does not fail, so the issue still gets the list.
    The workflow fails the run for it in its own job.

    It sends no personal data. The only token is the job's own GITHUB_TOKEN
    (in SF_NOTES_TOKEN), and only to api.github.com, which raises the read
    limit of the GitHub REST API.
.PARAMETER Days
    The number of whole days before today (UTC) to read.
.PARAMETER Now
    The time of the run. The default is now; a test gives a fixed time.
.PARAMETER OutDir
    The folder for the two files.
#>
[CmdletBinding()]
param(
    [int]$Days = 14,
    [datetimeoffset]$Now = [datetimeoffset]::UtcNow,
    [string]$OutDir = '.'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_SfReleaseNotes.ps1')

# The entries that earlier lists named, from the posts of the workflow on the
# open release notes issue. A failed read stops the run: a list without them
# would name each entry again.
$listed = @()
if ($env:GITHUB_ACTIONS -eq 'true' -and -not ($env:GITHUB_REPOSITORY -and $env:SF_NOTES_TOKEN)) {
    throw 'In GitHub Actions the tool needs GITHUB_REPOSITORY and SF_NOTES_TOKEN to read the earlier lists. Without them, each entry would be listed again.'
}
if ($env:GITHUB_REPOSITORY -and $env:SF_NOTES_TOKEN) {
    $gh = @{
        Authorization          = "Bearer $env:SF_NOTES_TOKEN"
        Accept                 = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
        'User-Agent'           = 'software-factory-changelog-watch'
    }
    $apiBase = if ($env:GITHUB_API_URL) { $env:GITHUB_API_URL } else { 'https://api.github.com' }
    $api = "$apiBase/repos/$env:GITHUB_REPOSITORY"
    $readPage = { param($Uri) Invoke-RestMethod -Method Get -Headers $gh -Uri $Uri -MaximumRetryCount 2 -RetryIntervalSec 10 }.GetNewClosure()
    $listed = @(Get-SfListedKeyFromIssue -Rest $readPage -Api $api)
    Write-Host "$($listed.Count) entries named by earlier lists."
}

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

# The page of each new GitHub changelog entry: the index has titles only.
# Only a page of the GitHub changelog is read, and with no token.
$readEntry = {
    param($Url)
    if (([uri]$Url).Host -ne 'blog.github.com') { throw "The link is not a page of the GitHub changelog: $Url" }
    $response = Invoke-WebRequest -Uri $Url -Headers @{ 'User-Agent' = 'software-factory-changelog-watch' } -TimeoutSec 60 -MaximumRetryCount 2 -RetryIntervalSec 10
    $content = $response.Content
    if ($content -is [byte[]]) { $content = [System.Text.Encoding]::UTF8.GetString($content) }
    [string]$content
}

$report = Get-SfReleaseNotesReport -Read $read -ReadEntry $readEntry -Now $Now -Days $Days -Listed $listed

$null = New-Item -ItemType Directory -Force -Path $OutDir
$outFull = [System.IO.Path]::GetFullPath($OutDir)
# One file for each post of the list: release-notes-1.md, release-notes-2.md, and on.
for ($k = 0; $k -lt $report.IssueParts.Count; $k++) {
    [System.IO.File]::WriteAllText((Join-Path $outFull "release-notes-$($k + 1).md"), $report.IssueParts[$k])
}
[System.IO.File]::WriteAllText((Join-Path $outFull 'release-notes-full.md'), $report.Full)

if ($env:GITHUB_OUTPUT) {
    "found=$($report.Found)" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
    "unread=$($report.Unread)" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
}
# The issue copy. The full copy, with the text of each entry, can be far longer; it goes to the agent as an artifact.
if ($env:GITHUB_STEP_SUMMARY) { $report.Issue | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY }

foreach ($n in $report.NotRead) { Write-Host "Not read: $($n.Source) - $($n.Reason)" }
Write-Host "$($report.Found) new release notes from $($report.Since.ToString('yyyy-MM-dd')) to $($report.Until.AddDays(-1).ToString('yyyy-MM-dd')). $($report.Unread) sources could not be read."
