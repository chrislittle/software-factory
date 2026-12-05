# The two runs of the test record workflow start processes: the target's test
# command, and local git (SF-TEST-RECORD-WRITER-1; design section 5, The test
# record, What writes it; CLAUDE.md hard rule 2). Each leaves this process, so
# the calls live in the boundary folder and the tests mock them. Only local
# git verbs run here; none reaches a remote.
#
# A program and its arguments go one by one (ProcessStartInfo.ArgumentList),
# never through a shell: a test file's path is text from the job branch, and
# a shell would read a ; or a | in it as a second command.

function Invoke-SfTestProcess {
    <#
    .SYNOPSIS
        Runs one test command in one folder, and gives its exit code.
    .DESCRIPTION
        -FilePath: the program (the first item of testRecord.testCommand).
        -Arguments: the other items, with the path of the test file in
        place of {testFile}. -WorkingDirectory: the checkout of the merge
        base or of the head commit.

        Returns Started ($false when the program could not start), ExitCode
        ($null when it could not start, or did not end before
        -TimeoutSeconds: it is then stopped) and Reason (a plain sentence for
        each case with no exit code). The output is taken and dropped: only
        the exit code is an answer.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter()][AllowEmptyCollection()][string[]]$Arguments = @(),
        [Parameter(Mandatory)][string]$WorkingDirectory,
        [Parameter()][ValidateRange(1, 7200)][int]$TimeoutSeconds = 1800
    )
    $start = [System.Diagnostics.ProcessStartInfo]::new($FilePath)
    foreach ($word in $Arguments) { $start.ArgumentList.Add($word) }
    $start.WorkingDirectory = $WorkingDirectory
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.RedirectStandardInput = $true
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        try { $null = $process.Start() }
        catch { return [pscustomobject]@{ Started = $false; ExitCode = $null; Reason = "The program $FilePath did not start. $($_.Exception.Message)" } }
        $process.StandardInput.Close()
        $process.BeginOutputReadLine()
        $process.BeginErrorReadLine()
        if ($process.WaitForExit($TimeoutSeconds * 1000)) {
            return [pscustomobject]@{ Started = $true; ExitCode = [int]$process.ExitCode; Reason = $null }
        }
        try { $process.Kill($true) } catch { $null = $_ }
        $null = $process.WaitForExit(5000)
        [pscustomobject]@{ Started = $true; ExitCode = $null; Reason = "The test did not end in $TimeoutSeconds seconds." }
    }
    finally { $process.Dispose() }
}

function Get-SfTestRecordChangedFiles {
    <#
        The files that the head commit changes from the merge base:
        git diff --name-status -z --no-renames <base> <head>, in -Repository
        (a checkout that holds both commits), read by
        ConvertFrom-SfGitNameStatus. Throws when git does not end with 0,
        or does not end in 120 seconds: the caller makes the result Not known.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$BaseCommit,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$HeadCommit
    )
    $info = [System.Diagnostics.ProcessStartInfo]::new('git')
    $info.WorkingDirectory = $Repository
    foreach ($a in 'diff', '--name-status', '-z', '--no-renames', $BaseCommit, $HeadCommit) { $info.ArgumentList.Add($a) }
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($info)
    try {
        $errTask = $proc.StandardError.ReadToEndAsync()
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        if (-not $proc.WaitForExit(120000)) { $proc.Kill(); throw 'git diff did not end in 120 seconds.' }
        $null = $errTask.Result
        $text = $outTask.Result
        if ($proc.ExitCode -ne 0) { throw "git diff ended with code $($proc.ExitCode)." }
        @(ConvertFrom-SfGitNameStatus -Text $text)
    }
    finally { $proc.Dispose() }
}
