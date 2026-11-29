# The one call to the GitHub REST interface through gh (CLAUDE.md hard rule 2).
#
# REST only: GraphQL is refused from Claude Code routines (design section 5,
# measured 2026-11-29), so the factory uses one kind of call everywhere.
# Facts about gh come from `gh api --help` (gh 2.98.0, read 2026-11-28):
# --method GET sends -f fields as the query string; --paginate --slurp gives
# every page as one outer JSON array; --input <file> sends a body.
#
# Only GET and POST: nothing that goes through here can change or delete a
# git reference or anything else (SF-BOOTSTRAP-1). A caller that needs more
# adds the method here, with a test.

function Invoke-SfGitHubRest {
    <#
    .SYNOPSIS
        Calls the GitHub REST interface through gh and gives back the parsed JSON.
    .DESCRIPTION
        -Query: fields of a GET, sent as the query string. -Body: a document
        for a POST, sent through a file. -Paginate: read every page and give
        back one list. A failed call throws "GitHub answered HTTP <code> for
        <method> <path>." (or "GitHub did not answer" when gh gives no
        status): a failed read is never an empty answer (hard rule 13).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('GET', 'POST')][string]$Method,
        # Only a repository path, or user (the account gh runs as): a caller
        # cannot reach another endpoint family (SF-BOOTSTRAP-1 review).
        [Parameter(Mandatory)][ValidatePattern('^(repos/[^/]+/[^/]+(/|$)|user$)')][string]$Path,
        [System.Collections.IDictionary]$Query = @{},
        [object]$Body = $null,
        [switch]$Paginate
    )
    $ghArgs = [System.Collections.Generic.List[string]]::new()
    foreach ($a in 'api', '--method', $Method, '-H', 'Accept: application/vnd.github+json', '-H', 'X-GitHub-Api-Version: 2022-11-28') { $ghArgs.Add($a) }
    foreach ($k in @($Query.Keys | Sort-Object)) { $ghArgs.Add('-f'); $ghArgs.Add("$k=$($Query[$k])") }
    if ($Paginate) { $ghArgs.Add('--paginate'); $ghArgs.Add('--slurp') }
    $bodyFile = $null
    try {
        if ($null -ne $Body) {
            $bodyFile = Join-Path ([System.IO.Path]::GetTempPath()) ('sf-gh-body-' + [guid]::NewGuid().ToString('n') + '.json')
            [System.IO.File]::WriteAllText($bodyFile, ($Body | ConvertTo-Json -Depth 20 -Compress), [System.Text.UTF8Encoding]::new($false))
            $ghArgs.Add('--input'); $ghArgs.Add($bodyFile)
        }
        $ghArgs.Add($Path)
        $allLines = @(& gh @ghArgs 2>&1)
        $out = @($allLines | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $errorLines = @($allLines | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() })
        if ($LASTEXITCODE -ne 0) {
            $said = ($errorLines + @($out)) -join ' '
            $status = [regex]::Match($said, 'HTTP (\d{3})').Groups[1].Value
            if ($status) { throw "GitHub answered HTTP $status for $Method $Path." }
            throw "GitHub did not answer $Method ${Path}: $said"
        }
    }
    finally {
        if ($bodyFile -and (Test-Path -LiteralPath $bodyFile)) { Remove-Item -LiteralPath $bodyFile -Force }
    }
    $text = (@($out) -join "`n").Trim()
    if (-not $text) { return $null }
    $parsed = ConvertFrom-Json -InputObject $text -AsHashtable -NoEnumerate -Depth 64
    if ($Paginate) {
        # --slurp gives an array of pages; a list endpoint gives each page as an array.
        return @(foreach ($page in $parsed) { foreach ($item in @($page)) { $item } })
    }
    $parsed
}
