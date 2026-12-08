# The sign-in of the tool of a PC work type (design section 7, How the PC
# command works; SF-PC-TOOL-SIGNIN-1).
#
# Measured in factory-sandbox on 2026-12-05 (SF-PC-WORKER-SANDBOX-1): the PC
# command claimed a start record and started the Claude Code builder while the
# claude command was not signed in. The worker ended in seconds, and the next
# run wrote the end record failed: the job lost a round that nobody worked.
# So the command asks the tool before the claim. The read is in the boundary
# folder (Private/external/PcToolSignInProcess.ps1); what it means is here.

function Get-SfPcWorkerTool {
    <#
        The tool whose sign-in the command checks for one registry entry, or
        $null for none. The field needs of the entry names it (the
        work-types schema): claude gives claude.

        copilot-cli gives $null. Copilot CLI 1.0.117 has copilot login and no
        command that reads the sign-in (copilot --help and copilot login
        --help, read 2026-12-08). A Not known would stop the Copilot CLI
        builder on every run, so it gets no check (SF-PC-COPILOT-SIGNIN-1).
        Every other value, and an entry with no needs (a registry of version
        1), names no tool on the PC.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Entry)
    if ($Entry['needs'] -is [string] -and $Entry['needs'] -ceq 'claude') { return 'claude' }
    $null
}

function Get-SfPcWorkerProgramName {
    <#
        The name of the program that a worker of one registry entry runs on
        the PC, or $null for none: needs claude gives claude, and needs
        copilot-cli gives copilot (the names of Get-SfPcWorkerCommand). The
        command finds what runs for that name before the claim, for both
        tools (review round 3, SF-PC-TOOL-SIGNIN-1). Every other value, and an
        entry with no needs, names no program on the PC.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Entry)
    $needs = $Entry['needs']
    if ($needs -isnot [string]) { return $null }
    if ($needs -ceq 'claude') { return 'claude' }
    if ($needs -ceq 'copilot-cli') { return 'copilot' }
    $null
}

function Get-SfPcToolProgramLine {
    <#
        The words of the report line when what runs for the tool stops a
        start, or $null for a program file or a script. -State is the Kind
        of Resolve-SfPcToolProgram, or not-known when it threw. -Kind is the
        kind word of the worker (Get-SfPcWorkerKindWord).

        A batch file cuts its arguments at the first line break, and the brief
        has many lines: the start script refuses it too, but only after the
        claim and the clone, so the command stops it first.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('claude', 'copilot', IgnoreCase = $false)][string]$Name,
        [Parameter(Mandatory)][ValidateSet('program', 'script', 'batch', 'not-known', IgnoreCase = $false)][string]$State,
        [Parameter(Mandatory)][string]$Kind
    )
    switch -CaseSensitive ($State) {
        'batch' { return "The $Name command on this PC is a batch file (.cmd or .bat). A batch file cuts the brief at its first line break, so the command starts no $Kind." }
        'not-known' { return "Not known: the command found no program file and no PowerShell script for the $Name command on this PC. It starts no $Kind." }
    }
    $null
}

function ConvertFrom-SfPcToolSignIn {
    <#
        What one answer of claude auth status --json means: 'signed-in',
        'signed-out' or 'not-known'.

        -Read is the answer of Read-SfPcToolSignIn (ExitCode and Output), or
        $null when the read failed. The answer is JSON with the field
        loggedIn (measured with Claude Code 2.1.319: false on 2026-12-05,
        true with exit code 0 on 2026-12-08). Only loggedIn is read; the
        other fields hold the account's email and organization, and nothing
        keeps them.

        loggedIn false is signed out, whatever the exit code: the exit code of
        a signed-out answer is not measured. loggedIn true is signed in only
        with exit code 0. Anything else is Not known (CLAUDE.md hard rule 13).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Read)
    if ($null -eq $Read) { return 'not-known' }
    $text = [string]$Read.ExitCode
    $code = 0
    if (-not [int]::TryParse($text, [ref]$code)) { return 'not-known' }
    $doc = $null
    try { $doc = ConvertFrom-Json -InputObject ([string]$Read.Output) -AsHashtable -NoEnumerate -ErrorAction Stop } catch { return 'not-known' }
    # Empty output parses to $null, and a list or a plain value is no map:
    # each is Not known. Without this check, $null would throw at the index.
    if ($doc -isnot [System.Collections.IDictionary]) { return 'not-known' }
    $loggedIn = $doc['loggedIn']
    if ($loggedIn -isnot [bool]) { return 'not-known' }
    if (-not $loggedIn) { return 'signed-out' }
    if ($code -ne 0) { return 'not-known' }
    'signed-in'
}

function Get-SfPcToolSignInLine {
    <#
        The words of the report line when the sign-in stops a start, or $null
        when the tool is signed in. -Kind is the kind word of the worker
        (Get-SfPcWorkerKindWord).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('claude', IgnoreCase = $false)][string]$Tool,
        [Parameter(Mandatory)][ValidateSet('signed-in', 'signed-out', 'not-known', IgnoreCase = $false)][string]$State,
        [Parameter(Mandatory)][string]$Kind
    )
    switch -CaseSensitive ($State) {
        'signed-out' { return "The $Tool command on this PC is not signed in. Sign in, and the next run starts the $Kind." }
        'not-known' { return "Not known: the command could not read the sign-in of the $Tool command on this PC. It starts no $Kind." }
    }
    $null
}
