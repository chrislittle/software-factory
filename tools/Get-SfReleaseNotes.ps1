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
    The number of whole days before today (UTC) to read.
.PARAMETER OutDir
    The folder for the two files.
#>
[CmdletBinding()]
param(
    [int]$Days = 14,
    [string]$OutDir = '.'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_SfReleaseNotes.ps1')

# The entries that earlier lists named, from the posts of the workflow on the
# open release notes issue. A failed read stops the run: a list without them
# would name each entry again.
$listed = @()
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
    $issue = Find-SfOpenIssueByTitle -Rest $readPage -Api $api -Title (Get-SfReleaseNotesIssueTitle)
    if ($issue) {
        $posts = [System.Collections.Generic.List[object]]::new()
        $posts.Add([pscustomobject]@{ Login = [string]$issue.user.login; Body = [string]$issue.body })
        for ($page = 1; $page -le 50; $page++) {
            $comments = @(& $readPage "$api/issues/$($issue.number)/comments?per_page=100&page=$page" | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
            foreach ($c in $comments) { $posts.Add([pscustomobject]@{ Login = [string]$c.user.login; Body = [string]$c.body }) }
            if ($comments.Count -lt 100) { break }
            if ($page -eq 50) { throw "The comments of issue $($issue.number) fill all 50 pages of 100 that were read. The earlier lists were not all read." }
        }
        $listed = @(Get-SfListedKey -Posts $posts.ToArray())
        Write-Host "Issue $($issue.number): $($listed.Count) entries named by earlier lists."
    }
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

$report = Get-SfReleaseNotesReport -Read $read -ReadEntry $readEntry -Now ([datetimeoffset]::UtcNow) -Days $Days -Listed $listed

$null = New-Item -ItemType Directory -Force -Path $OutDir
$outFull = [System.IO.Path]::GetFullPath($OutDir)
[System.IO.File]::WriteAllText((Join-Path $outFull 'release-notes.md'), $report.Issue)
[System.IO.File]::WriteAllText((Join-Path $outFull 'release-notes-full.md'), $report.Full)

if ($env:GITHUB_OUTPUT) {
    "found=$($report.Found)" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
    "unread=$($report.Unread)" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
}
# The issue copy: it is cut at 60,000 characters. The full copy, with the text of each entry, can be far longer; it goes to the agent as an artifact.
if ($env:GITHUB_STEP_SUMMARY) { $report.Issue | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY }

foreach ($n in $report.NotRead) { Write-Host "Not read: $($n.Source) - $($n.Reason)" }
Write-Host "$($report.Found) new release notes from $($report.Since.ToString('yyyy-MM-dd')) to $($report.Until.AddDays(-1).ToString('yyyy-MM-dd')). $($report.Unread) sources could not be read."
