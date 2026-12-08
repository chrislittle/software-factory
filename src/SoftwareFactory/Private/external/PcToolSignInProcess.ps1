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
        input, so it never waits for a keyboard (CLAUDE.md hard rule 6). It
        runs without the variables of the Claude Code session that runs the
        PC command (Test-SfPcSessionVariableName), as a worker does.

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
    # The tool runs without the variables of the Claude Code session that
    # runs the PC command, as the worker does (SF-PC-WORKER-CLEAN-ENV-1): the
    # read answers for the environment that the worker gets. With
    # UseShellExecute false, the change is to the copy in $start only, never
    # to this process.
    foreach ($name in (Select-SfPcSessionVariableName -Name @($start.Environment.Keys))) { $null = $start.Environment.Remove($name) }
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
        when the tool has nothing that it can run (Resolve-SfPcToolProgram),
        does not start or does not end within 30 seconds: the command reads
        that as Not known.

        The read always runs as its own process, through
        Invoke-SfPcToolCommand: the time limit, no window and an empty
        standard input. It never runs a PowerShell command in this process
        (review finding of 2026-12-08: a claude.ps1 that slept held the read,
        and so the whole PC run).
          - a program file or a batch file: the read runs it. A batch file
            gets the three words of this read on one line, which it keeps;
          - a script: the read runs pwsh -NoProfile -NonInteractive -File
            with the script, the pwsh of this run.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('claude', IgnoreCase = $false)][string]$Tool)
    $found = Resolve-SfPcToolProgram -Name $Tool
    $words = [string[]]@('auth', 'status', '--json')
    if ($found.Kind -ceq 'script') {
        $words = [string[]](@('-NoProfile', '-NonInteractive', '-File', $found.Path) + $words)
        return (Invoke-SfPcToolCommand -FilePath ([System.Environment]::ProcessPath) -Arguments $words -TimeoutSeconds 30)
    }
    Invoke-SfPcToolCommand -FilePath $found.Path -Arguments $words -TimeoutSeconds 30
}

function Resolve-SfPcToolProgram {
    <#
    .SYNOPSIS
        What runs for the name of a PC worker's tool: its full path and its
        kind. The sign-in read and the worker start both use this answer, so
        they run one program.
    .DESCRIPTION
        Get-Command finds what PowerShell runs for the name, which is what
        the wrapper of a worker ran before (re-review of 2026-12-08). Kind is:
          - program: a program file (Application);
          - batch: a program file that is a .cmd or .bat file. A batch file
            cuts its arguments at the first line break (measured by the
            re-review of 2026-12-08), so the worker start refuses it: the
            brief has many lines;
          - script: a PowerShell script (ExternalScript), as an npm install
            puts claude.ps1 beside claude.cmd. The path is the script's own
            path, never a program file of the same name later on PATH: that
            can be another install.
        A function, an alias or a cmdlet throws: it would run in the
        process of the run. The external-call guard of the tests is such a
        function, so an unmocked read in a test stops here and runs nothing.
        A name that is not on PATH throws. The caller says Not known.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('claude', 'copilot', IgnoreCase = $false)][string]$Name)
    $first = Get-Command -Name $Name -ErrorAction Stop | Select-Object -First 1
    if ($null -eq $first) { throw "Not known: the $Name command is not on PATH." }
    $type = [System.Management.Automation.CommandTypes]$first.CommandType
    $path = [string]$first.Source
    if ($type -eq [System.Management.Automation.CommandTypes]::ExternalScript) { return [pscustomobject]@{ Path = $path; Kind = 'script' } }
    if ($type -ne [System.Management.Automation.CommandTypes]::Application) { throw "Not known: the $Name command on this PC is a PowerShell $type, not a program file." }
    $extension = [System.IO.Path]::GetExtension($path)
    if ($extension -eq '.cmd' -or $extension -eq '.bat') { return [pscustomobject]@{ Path = $path; Kind = 'batch' } }
    [pscustomobject]@{ Path = $path; Kind = 'program' }
}
