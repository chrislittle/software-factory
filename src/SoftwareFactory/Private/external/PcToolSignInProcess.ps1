# The read of the sign-in of a PC worker's tool (design section 7, How the PC
# command works; SF-PC-TOOL-SIGNIN-1; CLAUDE.md hard rule 2).
#
# claude auth status asks Claude Code on this PC about its sign-in. It is a
# process of a tool that talks to Claude, so it lives in the boundary folder,
# and a test mocks it. What the answer means is pure logic
# (Private/workers/PcToolSignIn.ps1).
#
# NO WINDOW. The PC command runs in a local scheduled task of Claude Code
# Desktop. A tool that it starts must never open a window on the owner's
# screen (AGENTS.md section 8), so the process starts with CreateNoWindow and
# no shell, as the clone does (Copy-SfPcRepository).
#
# Nothing here uses a call that only one operating system has
# (tests/unit/PcWorkerScript.Tests.ps1 reads this file).

function Invoke-SfPcToolCommand {
    <#
    .SYNOPSIS
        Runs one short command of a tool on this PC, with no window and a
        time limit, and gives its exit code and its standard output.
    .DESCRIPTION
        -FilePath: the program file of the tool. -Arguments: its arguments,
        as a list; no shell reads them. The tool gets an empty standard
        input, so it never waits for a keyboard (CLAUDE.md hard rule 6).

        Returns ExitCode and Output. Throws when the process does not start,
        or does not end within -TimeoutSeconds: then it ends the process and
        every process that it started.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter()][AllowEmptyCollection()][string[]]$Arguments = @(),
        [Parameter()][ValidateRange(1, 300)][int]$TimeoutSeconds = 30
    )
    $start = [System.Diagnostics.ProcessStartInfo]::new($FilePath)
    foreach ($word in $Arguments) { $start.ArgumentList.Add($word) }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.RedirectStandardInput = $true
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        $null = $process.Start()
        $process.StandardInput.Close()
        # Both outputs are read at once: a full error pipe would stop the tool.
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $null = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill($true) } catch { $null = $_ }
            throw "The $([System.IO.Path]::GetFileNameWithoutExtension($FilePath)) command did not end within $TimeoutSeconds seconds."
        }
        # The output can stay open while a process that the tool started
        # still runs (Copy-SfPcRepository says where that was measured): wait
        # for it with a limit, never with none.
        if (-not $outTask.Wait(5000)) { throw "The output of the $([System.IO.Path]::GetFileNameWithoutExtension($FilePath)) command did not end." }
        [pscustomobject]@{ ExitCode = [int]$process.ExitCode; Output = [string]$outTask.Result }
    }
    finally { $process.Dispose() }
}

function Read-SfPcToolSignIn {
    <#
    .SYNOPSIS
        Asks the tool of a PC work type about its sign-in on this PC.
    .DESCRIPTION
        claude: runs claude auth status --json. Its help says "Show
        authentication status" and that JSON is the default output (claude
        auth status --help, Claude Code 2.1.319, read 2026-12-08). The answer
        has the field loggedIn (measured, design section 7).

        Returns ExitCode and Output for ConvertFrom-SfPcToolSignIn. Throws
        when the tool has no program file (Resolve-SfPcToolProgram), does not
        start or does not end within 30 seconds: the command reads that as
        Not known.

        The read always runs the program file as its own process, with the
        time limit, no window and an empty standard input. It never runs a
        PowerShell command in this process: review finding of 2026-12-08, a
        claude.ps1 that slept held the read, and so the whole PC run.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('claude', IgnoreCase = $false)][string]$Tool)
    $program = Resolve-SfPcToolProgram -Name $Tool
    Invoke-SfPcToolCommand -FilePath $program -Arguments ([string[]]@('auth', 'status', '--json')) -TimeoutSeconds 30
}

function Resolve-SfPcToolProgram {
    <#
    .SYNOPSIS
        The full path of the program file of a PC worker's tool. The sign-in
        read and the worker start both run this path, so they run one
        program.
    .DESCRIPTION
        Get-Command finds what PowerShell runs for the name:
          - a program file (Application): its path;
          - a PowerShell script (ExternalScript), as an npm install puts
            claude.ps1 beside claude.cmd (measured by the review of
            2026-12-08): the first program file of that name on PATH. The
            script is never run;
          - a function, an alias or a cmdlet: it throws. The external-call
            guard of the tests is such a function, so an unmocked read in a
            test stops here and runs nothing.
        A name that is not on PATH, or a script with no program file, throws.
        The caller says Not known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][ValidateSet('claude', 'copilot', IgnoreCase = $false)][string]$Name)
    $first = Get-Command -Name $Name -ErrorAction Stop | Select-Object -First 1
    if ($null -eq $first) { throw "Not known: the $Name command is not on PATH." }
    $type = [System.Management.Automation.CommandTypes]$first.CommandType
    if ($type -eq [System.Management.Automation.CommandTypes]::Application) { return [string]$first.Source }
    if ($type -ne [System.Management.Automation.CommandTypes]::ExternalScript) { throw "Not known: the $Name command on this PC is a PowerShell $type, not a program file." }
    $program = Get-Command -Name $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $program) { throw "Not known: the $Name command on this PC is a PowerShell script with no program file beside it." }
    [string]$program.Source
}
