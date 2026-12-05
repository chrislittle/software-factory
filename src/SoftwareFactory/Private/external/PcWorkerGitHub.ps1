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
        throws. The caller says Not known and starts nothing.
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
    $start = [System.Diagnostics.ProcessStartInfo]::new($git.Source)
    # "--" ends the options: the URL and the folder are never read as one.
    foreach ($word in 'clone', '--quiet', '--branch', $Branch, '--', $url, $Destination) { $start.ArgumentList.Add($word) }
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
        $process.BeginErrorReadLine()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill($true) } catch { $null = $_ }
            throw "git clone did not end within $TimeoutSeconds seconds."
        }
        # No second WaitForExit() with no limit: it waits for the end of the
        # output, and a process that git started can hold it open (measured
        # on Windows 11 on 2026-12-05 for a child of a child; design section
        # 7, The owner's PC).
        if ($process.ExitCode -ne 0) { throw "git clone failed with exit code $($process.ExitCode)." }
    }
    finally { $process.Dispose() }
}
