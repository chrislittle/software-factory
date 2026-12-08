# The environment variables of the Claude Code session that runs the PC
# command, which a PC worker and the sign-in read must not get (design
# section 7, How the PC command works; SF-PC-WORKER-CLEAN-ENV-1).
#
# The PC command runs inside a Claude Code Desktop session (the local
# scheduled task). Claude Code puts variables of that session into every
# process that it starts: CLAUDECODE, CLAUDE_CODE_SESSION_ID, CLAUDE_PID, and
# the session's messaging socket and token. With that token, a script "can
# prove it belongs to the session" (CLAUDE_CODE_MESSAGING_TOKEN,
# https://code.claude.com/docs/en/env-vars.md, read 2026-12-08). A worker is
# a separate worker: it must not act as a part of that session.
#
# Pure logic: no external call. Start-SfPcWorkerProcess and
# Invoke-SfPcToolCommand (Private/external/) remove the names this rule gives.

# Names in the CLAUDE_CODE_ family that sign the tool in, choose the provider,
# or give the certificates of the connection (the env-vars page, read
# 2026-12-08). The owner can set them for his own claude, and the tool needs
# them to sign in, so the rule keeps them. None was set in the Claude Code
# Desktop session of 2026-12-08 that the maintainer read.
$script:SfPcSignInVariableNames = [string[]]@(
    'CLAUDE_CODE_OAUTH_TOKEN', 'CLAUDE_CODE_OAUTH_REFRESH_TOKEN', 'CLAUDE_CODE_OAUTH_SCOPES',
    'CLAUDE_CODE_API_KEY_HELPER_TTL_MS',
    'CLAUDE_CODE_CLIENT_CERT', 'CLAUDE_CODE_CLIENT_KEY', 'CLAUDE_CODE_CLIENT_KEY_PASSPHRASE', 'CLAUDE_CODE_CERT_STORE',
    'CLAUDE_CODE_USE_BEDROCK', 'CLAUDE_CODE_USE_VERTEX', 'CLAUDE_CODE_USE_FOUNDRY', 'CLAUDE_CODE_USE_MANTLE',
    'CLAUDE_CODE_USE_ANTHROPIC_AWS', 'CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD',
    'CLAUDE_CODE_SKIP_BEDROCK_AUTH', 'CLAUDE_CODE_SKIP_VERTEX_AUTH', 'CLAUDE_CODE_SKIP_FOUNDRY_AUTH', 'CLAUDE_CODE_SKIP_MANTLE_AUTH',
    'CLAUDE_CODE_SKIP_ANTHROPIC_AWS_AUTH', 'CLAUDE_CODE_SKIP_ANTHROPIC_GOOGLE_CLOUD_AUTH'
)

function Test-SfPcSessionVariableName {
    <#
    .SYNOPSIS
        True when -Name is a variable of the Claude Code session that a PC
        worker must not get.
    .DESCRIPTION
        A name that starts with CLAUDECODE, CLAUDE_CODE_ or
        CLAUDE_AGENT_SDK_, or the name CLAUDE_PID. A sign-in name of
        $script:SfPcSignInVariableNames is kept. ANTHROPIC_* names are kept:
        they are the tool's API key, token and endpoint (design section 7).

        The compare ignores case: on Windows, environment variable names
        ignore case, so claudecode is the same variable as CLAUDECODE.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Name)
    $ignore = [System.StringComparison]::OrdinalIgnoreCase
    foreach ($keep in $script:SfPcSignInVariableNames) { if ([string]::Equals($Name, $keep, $ignore)) { return $false } }
    if ([string]::Equals($Name, 'CLAUDE_PID', $ignore)) { return $true }
    foreach ($prefix in 'CLAUDECODE', 'CLAUDE_CODE_', 'CLAUDE_AGENT_SDK_') { if ($Name.StartsWith($prefix, $ignore)) { return $true } }
    $false
}

function Select-SfPcSessionVariableName {
    <#
        The names of -Name that Test-SfPcSessionVariableName gives as session
        variables, in their order, one string at a time (none for none).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowEmptyCollection()][string[]]$Name = @())
    foreach ($one in $Name) { if (Test-SfPcSessionVariableName -Name $one) { $one } }
}
