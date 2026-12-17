<#
.SYNOPSIS
    Compiles the GitHub agentic workflows of this repository again
    (SF-CHANGELOG-WATCH-1).
.DESCRIPTION
    GitHub runs only the lock file that `gh aw compile` writes from each .md
    file in .github/workflows (<name>.lock.yml). So every change to a .md file
    is followed by this tool, and the two files are committed together.
    tests/unit/ChangelogWatch.Tests.ps1 fails when a lock file was not written
    from its .md file as it is now.

    The tool refuses a gh aw CLI of another version than $pinnedVersion: a
    lock file names the gh aw actions at the release of the CLI that compiled
    it, so a different CLI moves every action in the lock files. To move to a
    newer gh aw, update the CLI (gh extension upgrade gh-aw), change
    $pinnedVersion, and run this tool.

    `gh aw compile` reads GitHub to find the commit of each action, and keeps
    what it found in .github/aw/actions-lock.json. Commit that file too.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))

# The gh aw release that compiles the lock files. The test reads this line.
$pinnedVersion = '1.4.8'

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'The GitHub CLI (gh) is not installed.' }
$cli = (& gh aw version 2>&1 | Out-String)
if ($LASTEXITCODE -ne 0 -or $cli -notmatch 'v(?<v>\d+\.\d+\.\d+)') {
    throw "The gh aw extension is not installed. Install it with: gh extension install github/gh-aw --pin v$pinnedVersion. Output: $cli"
}
if ($matches['v'] -ne $pinnedVersion) {
    throw "gh aw is $($matches['v']), and this tool compiles with $pinnedVersion. Install gh aw $pinnedVersion (gh extension install github/gh-aw --pin v$pinnedVersion --force), or change the pinned version."
}

Push-Location $root
try {
    & gh aw compile --dir .github/workflows
    if ($LASTEXITCODE -ne 0) { throw "gh aw compile failed with exit code $LASTEXITCODE." }
}
finally { Pop-Location }

Write-Host "Compiled the .md files of .github/workflows with gh aw $pinnedVersion. Commit each .md file with its lock file, and .github/aw/actions-lock.json."
