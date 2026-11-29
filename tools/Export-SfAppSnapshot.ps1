#Requires -Version 7
<#
.SYNOPSIS
    Reads one target repository from GitHub and writes the app snapshot that
    the Software Factory app shows (schema app-snapshot).

.DESCRIPTION
    SF-APP-1. The app cannot read GitHub yet (SF-APP-PROBE-1), so this tool
    reads it with gh and writes a snapshot file. The app's snapshot source
    reads that file. The tool only reads: every call is gh api with a GET.

    It reads:
    - every issue (all pages), and keeps the job tickets (a factory: label);
    - the comments of each job ticket, to find its status comment;
    - every pull request (all pages), and keeps each one that says
      "Closes #<issue>" for a job ticket;
    - the CI result check runs on the head commit of each such pull request;
    - .factory/settings.json and .factory/work-types.json, from the default
      branch that the repository names.

    A read that fails is Not known in the snapshot, with GitHub's answer as
    the reason: the tool still writes the rest. The file can hold several
    repositories; a second run for the same repository replaces its entry.

    The gh calls live in this tool for now. SF-APP-SNAPSHOT-BOUNDARY-1 moves
    them into src/SoftwareFactory/Private/external/ (CLAUDE.md hard rule 2).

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

function Get-SfNowText { [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture) }

function Invoke-SfSnapshotRead {
    <#
        One GET through gh api. Gives back Ok, NotFound, Reason and Data.
        With -Paginate, gh follows every page and --slurp puts the pages in
        one array; Data is then the items of every page. A failed call never
        throws: its stderr text is the reason (az-cli-traps: check the exit
        code of every gh call).
    #>
    param([Parameter(Mandatory)][string]$Path, [switch]$Paginate, [string]$PageField)
    $ghArgs = @('api', '-H', 'Accept: application/vnd.github+json')
    if ($Paginate) { $ghArgs += @('--paginate', '--slurp') }
    $ghArgs += $Path
    $ErrorActionPreference = 'Continue'
    $lines = @(& gh @ghArgs 2>&1)
    $code = $LASTEXITCODE
    $errText = (@($lines | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() }) -join ' ').Trim()
    $outText = @($lines | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { [string]$_ }) -join "`n"
    if ($code -ne 0) {
        $why = if ($errText) { $errText } else { "gh ended with exit code $code." }
        return [pscustomobject]@{ Ok = $false; NotFound = ($errText -match 'HTTP 404'); Reason = "GitHub refused the read: $why"; Data = $null }
    }
    try { $data = $outText | ConvertFrom-Json -AsHashtable -NoEnumerate -Depth 100 -ErrorAction Stop }
    catch { return [pscustomobject]@{ Ok = $false; NotFound = $false; Reason = 'GitHub gave an answer that is not JSON.'; Data = $null } }
    if ($Paginate) {
        # Each page is an array of items, or an object that holds them in one
        # field (check runs: check_runs).
        $items = [System.Collections.Generic.List[object]]::new()
        foreach ($page in @($data)) {
            $pageItems = if ($PageField) { $page[$PageField] } else { $page }
            foreach ($item in @($pageItems)) { if ($null -ne $item) { $items.Add($item) } }
        }
        $data = $items.ToArray()
    }
    [pscustomobject]@{ Ok = $true; NotFound = $false; Reason = $null; Data = $data }
}

function ConvertTo-SfListRead {
    param($Answer, [string]$ReadAt)
    @{ result = if ($Answer.Ok) { 'ok' } else { 'failed' }; readAt = $ReadAt; reason = $Answer.Reason; items = $Answer.Data }
}

function Read-SfFactoryFile {
    <#
        One file from the default branch, named by ref: the settings file and
        the registry count from main, the default branch (design section 9),
        never from another branch. Ok with its text, none when GitHub says
        404, or failed. With no default branch name, the read fails.
    #>
    param([string]$FilePath, [AllowNull()][string]$Branch, [AllowNull()][string]$BranchReason)
    $readAt = Get-SfNowText
    if (-not $Branch) {
        return @{ result = 'failed'; readAt = $readAt; reason = "The tool did not read $FilePath, because the default branch is not known. $BranchReason".Trim(); text = $null }
    }
    $ref = [uri]::EscapeDataString($Branch)
    $answer = Invoke-SfSnapshotRead -Path "repos/${Repository}/contents/${FilePath}?ref=${ref}"
    if (-not $answer.Ok) {
        if ($answer.NotFound) { return @{ result = 'none'; readAt = $readAt; reason = $null; text = $null } }
        return @{ result = 'failed'; readAt = $readAt; reason = $answer.Reason; text = $null }
    }
    $content = $answer.Data
    if ($content -isnot [System.Collections.IDictionary] -or $content['encoding'] -ne 'base64' -or $content['content'] -isnot [string]) {
        return @{ result = 'failed'; readAt = $readAt; reason = "GitHub did not give the text of $FilePath."; text = $null }
    }
    try { $text = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($content['content'] -replace '\s', ''))) }
    catch { return @{ result = 'failed'; readAt = $readAt; reason = "GitHub gave $FilePath in a form the tool cannot read."; text = $null } }
    @{ result = 'ok'; readAt = $readAt; reason = $null; text = $text }
}

Write-Host "Reading $Repository from GitHub..." -ForegroundColor Cyan
$reads = @{ repository = $Repository; readAt = (Get-SfNowText) }

# The settings file first: it names the coordinator account, which tells the
# status comment from other comments. Both are read from the default branch,
# whose name the repository itself gives (default_branch).
$repoAnswer = Invoke-SfSnapshotRead -Path "repos/${Repository}"
$branch = if ($repoAnswer.Ok -and $repoAnswer.Data -is [System.Collections.IDictionary] -and $repoAnswer.Data['default_branch'] -is [string]) { $repoAnswer.Data['default_branch'] } else { $null }
$branchReason = if ($repoAnswer.Ok) { 'GitHub did not name the default branch.' } else { $repoAnswer.Reason }
$reads.settings = Read-SfFactoryFile -FilePath '.factory/settings.json' -Branch $branch -BranchReason $branchReason
$reads.registry = Read-SfFactoryFile -FilePath '.factory/work-types.json' -Branch $branch -BranchReason $branchReason

$readAt = Get-SfNowText
$reads.issues = ConvertTo-SfListRead -Answer (Invoke-SfSnapshotRead -Path "repos/${Repository}/issues?state=all&per_page=100" -Paginate) -ReadAt $readAt
$reads.comments = @{}
if ($reads.issues.result -eq 'ok') {
    foreach ($issue in @($reads.issues.items | Where-Object { & $sf { param($i) Test-SfAppJobIssue -Issue $i } $_ })) {
        $number = [int]$issue['number']
        $reads.comments[$number] = ConvertTo-SfListRead -Answer (Invoke-SfSnapshotRead -Path "repos/${Repository}/issues/${number}/comments?per_page=100" -Paginate) -ReadAt (Get-SfNowText)
    }
}

$readAt = Get-SfNowText
$reads.pulls = ConvertTo-SfListRead -Answer (Invoke-SfSnapshotRead -Path "repos/${Repository}/pulls?state=all&per_page=100" -Paginate) -ReadAt $readAt
$reads.checkRuns = @{ readAt = (Get-SfNowText); bySha = @{} }
if ($reads.pulls.result -eq 'ok') {
    $jobNumbers = @($reads.comments.Keys)
    foreach ($pull in @($reads.pulls.items)) {
        $closes = @(& $sf { param($b) Get-SfAppClosedIssue -Body $b } ([string]$pull['body']))
        if ($reads.issues.result -eq 'ok') { $closes = @($closes | Where-Object { $jobNumbers -contains $_ }) }
        if (-not $closes.Count) { continue }
        $sha = [string]$pull['head']['sha']
        if ($sha -notmatch '^[0-9a-f]{40}$' -or $reads.checkRuns.bySha.ContainsKey($sha)) { continue }
        $answer = Invoke-SfSnapshotRead -Path "repos/${Repository}/commits/${sha}/check-runs?check_name=CI%20result&per_page=100" -Paginate -PageField 'check_runs'
        $reads.checkRuns.bySha[$sha] = @{ result = if ($answer.Ok) { 'ok' } else { 'failed' }; reason = $answer.Reason; items = $answer.Data }
    }
}

$entry = & $sf { param($r) ConvertTo-SfAppSnapshotEntry -Reads $r } $reads
$existing = if (Test-Path -LiteralPath $OutFile -PathType Leaf) { [System.IO.File]::ReadAllText($OutFile) } else { $null }
$json = & $sf { param($e, $n) Merge-SfAppSnapshot -ExistingJson $e -Entry $n } $existing $entry
$folder = Split-Path $OutFile -Parent
if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
[System.IO.File]::WriteAllText($OutFile, ($json -replace "`r`n", "`n") + "`n")

$failed = @($entry.reads.Keys | Where-Object { $entry.reads[$_].result -ne 'ok' })
$jobCount = if ($null -eq $entry.jobs) { 'Not known' } else { @($entry.jobs).Count }
Write-Host "Wrote $OutFile. Job tickets: $jobCount." -ForegroundColor Green
if ($failed.Count) { Write-Host "These reads failed, and the app shows them as Not known: $($failed -join ', ')." -ForegroundColor Yellow }
