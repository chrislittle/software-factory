# SF-CHANGELOG-WATCH-1. Readers of a GitHub agentic workflow file (.md) and of
# the lock file that `gh aw compile` writes from it
# (tools/Update-SfAgenticWorkflows.ps1). ChangelogWatch.Tests.ps1 dot-sources
# this file in its BeforeAll.
#
# There is no YAML parser here: the files are read by the shape that they are
# written in, and every caller asserts that it found work.

# The front matter and the instructions of a .md file.
function script:Split-ItMarkdown([string]$Text) {
    $m = [regex]::Match($Text, '(?s)\A---\r?\n(?<front>.*?)\r?\n---\r?\n(?<body>.*)\z')
    if (-not $m.Success) { throw 'The .md file has no front matter between two --- lines.' }
    [pscustomobject]@{ Front = $m.Groups['front'].Value; Body = $m.Groups['body'].Value }
}

# The lines under a key, at the next indent, as a list of "key: value"
# (comments and blank lines left out). The key is a path: 'safe-outputs/add-comment'.
function script:Get-ItBlock([string]$Front, [string]$Path) {
    $lines = @($Front -split '\r?\n')
    $indent = 0; $start = 0; $end = $lines.Count
    foreach ($part in $Path -split '/') {
        $found = $false
        for ($i = $start; $i -lt $end; $i++) {
            if ($lines[$i] -match ('^' + (' ' * $indent) + [regex]::Escape($part) + ':\s*(#.*)?$')) {
                $start = $i + 1; $found = $true
                $j = $start
                while ($j -lt $end -and ($lines[$j] -match '^\s*(#.*)?$' -or $lines[$j] -match ('^' + (' ' * ($indent + 2))))) { $j++ }
                $end = $j; $indent += 2; break
            }
        }
        if (-not $found) { return $null }
    }
    @(for ($i = $start; $i -lt $end; $i++) {
            if ($lines[$i] -match ('^' + (' ' * $indent) + '(?<k>[a-z-]+):\s*(?<v>[^#]*?)\s*(#.*)?$')) { "$($matches['k']): $($matches['v'])".TrimEnd() }
        })
}

function script:Get-ItSha256([string]$Text) {
    ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-', '').ToLowerInvariant()
}

# The gh-aw header lines: '# gh-aw-metadata: {...}' and '# gh-aw-manifest: {...}'.
function script:Get-ItHeader([string]$LockText, [string]$Name) {
    $m = [regex]::Match($LockText, '(?m)^# gh-aw-' + $Name + ': (?<json>\{.*\})\s*$')
    if (-not $m.Success) { throw "The lock file has no gh-aw-$Name line." }
    $m.Groups['json'].Value | ConvertFrom-Json
}

# The top-level on: block of a workflow, as its lines.
function script:Get-ItOnBlock([string]$LockText) {
    $m = [regex]::Match($LockText, '(?ms)^on:\s*\r?\n(?<block>.*?)(?=^\S)')
    if (-not $m.Success) { throw 'The lock file has no on: block.' }
    @($m.Groups['block'].Value -split '\r?\n' | Where-Object { $_ -match '\S' -and $_ -notmatch '^\s*#' })
}

# The text of one job of the lock file, from its id line to the next job.
function script:Get-ItJobText([string]$LockText, [string]$Job) {
    $m = [regex]::Match($LockText, '(?ms)^  ' + [regex]::Escape($Job) + ':\s*\r?\n(?<job>.*?)(?=^  [A-Za-z0-9_-]+:\s*$|\z)')
    if (-not $m.Success) { return $null }
    $m.Groups['job'].Value
}

# The permissions of one job of the lock file, as "scope=level" lines.
function script:Get-ItJobPermissions([string]$LockText, [string]$Job) {
    $jobText = Get-ItJobText $LockText $Job
    if ($null -eq $jobText) { return $null }
    $p = [regex]::Match($jobText, '(?m)^    permissions:[ \t]*\r?\n(?<p>(?:^      [^\r\n]*\r?\n)+)')
    if (-not $p.Success) { return @() }
    @($p.Groups['p'].Value -split '\r?\n' | Where-Object { $_ -match '^      (?<k>[a-z-]+):\s*(?<v>[a-z]+)' } | ForEach-Object {
            $null = $_ -match '^      (?<k>[a-z-]+):\s*(?<v>[a-z]+)'; "$($matches['k'])=$($matches['v'])" } | Sort-Object)
}

# The ids of the jobs of a lock file: the keys under its top-level jobs:.
function script:Get-ItJobIds([string]$LockText) {
    $at = [regex]::Match($LockText, '(?m)^jobs:\s*$')
    if (-not $at.Success) { throw 'The lock file has no jobs: section.' }
    @([regex]::Matches($LockText.Substring($at.Index), '(?m)^  (?<j>[A-Za-z0-9_-]+):\s*$') | ForEach-Object { $_.Groups['j'].Value })
}

# The safe outputs configuration that GitHub runs, from one environment line of the lock file.
function script:Get-ItSafeOutputsConfig([string]$LockText, [string]$Name) {
    $m = [regex]::Match($LockText, '(?m)^\s+' + $Name + ': "(?<json>.*)"\s*$')
    if (-not $m.Success) { return $null }
    $m.Groups['json'].Value.Replace('\"', '"') | ConvertFrom-Json
}
