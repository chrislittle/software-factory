# The reads and the clone of the part that starts the PC workers (design
# section 7, How a worker starts, the place pc; SF-WORKER-START-PC-1;
# CLAUDE.md hard rule 2).
#
# The command Invoke-SfPcWorkerRun runs on the owner's PC. It reads and writes
# GitHub with gh as the owner (design section 7: a PC worker writes with gh as
# the owner, with no GitHub App), through Invoke-SfGitHubRest. The other reads
# and the comment writes are the coordinator's own boundary functions
# (CoordinatorGitHub.ps1).

function Read-SfPcWorkerLogin {
    <#
        The login of the account that gh runs as on this PC (GET /user,
        docs.github.com/en/rest/users/users, read 2026-11-29: "Get the
        authenticated user"). Each claim and each end record that the command
        writes carries this login and no GitHub App, so the command checks
        that the settings file lets that account end a worker of each kind.
        A failed read, or an answer with no login, throws.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $me = Invoke-SfGitHubRest -Method GET -Path 'user'
    $login = if ($me -is [System.Collections.IDictionary] -and $me['login'] -is [string]) { $me['login'] } else { '' }
    if (-not $login) { throw 'Not known: GitHub gave no login for the account of gh.' }
    $login
}

function Copy-SfPcRepository {
    <#
    .SYNOPSIS
        Clones one branch of a GitHub repository into a new folder, with a
        time limit.
    .DESCRIPTION
        The worker of a PC work type works in a clone of the default branch,
        in a folder of its own (design section 7). The command makes that
        clone before it runs the start script. The clone goes through git and
        the owner's own git sign-in on this PC; this code reads no token.

        GIT_TERMINAL_PROMPT=0 makes git fail where it would ask for a user
        name or a password: nothing in the execution path waits for a
        keyboard (CLAUDE.md hard rule 6). Git documents the variable
        (https://git-scm.com/docs/git, read 2026-12-05: "If this Boolean
        environment variable is set to false, git will not prompt on the
        terminal").

        A clone that fails, or that does not end within -TimeoutSeconds,
        throws. The caller says Not known and starts nothing. The exception
        data says why (SF-PC-WORKER-PATH-1), for Get-SfPcCloneFailureWords:
          GitError  the error text of git, when git ended with an exit code
                    that is not 0;
          GitErrorRead  $true when that text is the whole error text, $false
                    when the read did not reach its end;
          TimedOut  $true, when git did not end in time.
        No key: git did not run. Before SF-PC-WORKER-PATH-1 the clone dropped
        the error text, and the owner could not see why a clone failed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9._/-]+$')][string]$Branch,
        [Parameter(Mandatory)][string]$Destination,
        [Parameter()][ValidateRange(10, 1800)][int]$TimeoutSeconds = 300
    )
    if (-not [System.IO.Path]::IsPathRooted($Destination)) { throw 'The clone needs a full path.' }
    $git = Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $url = 'https://github.com/{0}.git' -f $Repository
    # "--" ends the options: the URL and the folder are never read as one.
    $ran = Invoke-SfPcCloneProcess -FilePath $git.Source -ArgumentList @('clone', '--quiet', '--branch', $Branch, '--', $url, $Destination) -TimeoutSeconds $TimeoutSeconds
    if ($ran.TimedOut) {
        $late = [System.InvalidOperationException]::new("git clone did not end within $TimeoutSeconds seconds.")
        $late.Data['TimedOut'] = $true
        throw $late
    }
    if ($ran.ExitCode -ne 0) {
        $failed = [System.InvalidOperationException]::new("git clone failed with exit code $($ran.ExitCode).")
        $failed.Data['GitError'] = [string]$ran.ErrorText
        $failed.Data['GitErrorRead'] = ($ran.ErrorRead -eq $true)
        throw $failed
    }
}

function Invoke-SfPcCloneProcess {
    <#
        Runs one git process for Copy-SfPcRepository, with no window and no
        prompt, and a time limit. Returns ExitCode, ErrorText (the lines of
        the standard error that it read, at most 8000 characters), ErrorRead
        ($true when it read to the end of the standard error) and TimedOut.
        A clone that ends well can also wait up to 5 seconds for the end of
        the standard error. The
        standard output is read and dropped, so a full pipe never stops the
        process. -FilePath is the git that Copy-SfPcRepository found; a test
        gives pwsh, so the real process code runs in the test.

        GIT_TERMINAL_PROMPT=0 makes git fail where it would ask for a user
        name or a password (see Copy-SfPcRepository).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$ArgumentList,
        [Parameter(Mandatory)][ValidateRange(1, 1800)][int]$TimeoutSeconds
    )
    $start = [System.Diagnostics.ProcessStartInfo]::new($FilePath)
    foreach ($word in $ArgumentList) { $start.ArgumentList.Add($word) }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.RedirectStandardInput = $true
    $start.Environment['GIT_TERMINAL_PROMPT'] = '0'
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        $null = $process.Start()
        $process.StandardInput.Close()
        $process.BeginOutputReadLine()
        # The error text is read line by line, while the process runs. A
        # process that git started can hold the pipe open after git ends
        # (measured on Windows 11 on 2026-12-05 for a child of a child; design
        # section 7, The owner's PC): a read to the end would then give
        # nothing, and the lines that git wrote would be lost (review finding,
        # 2026-12-08). After the exit, the read waits 5 seconds at most for
        # the end of the pipe. ErrorRead says whether it came: a read that
        # did not end is never the same as "git wrote nothing".
        $kept = [System.Text.StringBuilder]::new()
        $ended = $false
        $exitClock = $null
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $next = $process.StandardError.ReadLineAsync()
        while (-not $ended) {
            if ($null -eq $exitClock) {
                if ($process.HasExited) { $exitClock = [System.Diagnostics.Stopwatch]::StartNew() }
                elseif ($clock.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
                    try { $process.Kill($true) } catch { $null = $_ }
                    return [pscustomobject]@{ ExitCode = $null; ErrorText = $kept.ToString(); ErrorRead = $false; TimedOut = $true }
                }
            }
            elseif ($exitClock.Elapsed.TotalSeconds -ge 5) { break }
            $got = $false
            try { $got = $next.Wait(200) } catch { break }
            if (-not $got) { continue }
            $line = $next.Result
            if ($null -eq $line) { $ended = $true; break }
            if ($kept.Length -lt 8000) { $null = $kept.Append($line).Append("`n") }
            $next = $process.StandardError.ReadLineAsync()
        }
        # The end of the pipe can come before the exit.
        $left = [int][Math]::Max(0, ($TimeoutSeconds - $clock.Elapsed.TotalSeconds) * 1000)
        if (-not $process.HasExited -and -not $process.WaitForExit($left)) {
            try { $process.Kill($true) } catch { $null = $_ }
            return [pscustomobject]@{ ExitCode = $null; ErrorText = $kept.ToString(); ErrorRead = $ended; TimedOut = $true }
        }
        $text = $kept.ToString()
        if ($text.Length -gt 8000) { $text = $text.Substring(0, 8000) }
        [pscustomobject]@{ ExitCode = $process.ExitCode; ErrorText = $text; ErrorRead = $ended; TimedOut = $false }
    }
    finally { $process.Dispose() }
}
