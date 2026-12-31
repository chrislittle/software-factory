# The model that a Claude Code session uses, from the session's own log
# (design section 7, The newest Claude model; SF-MODEL-NEWEST-1).
#
# A cloud scheduled task asks for a family ("opus"), and Anthropic decides the
# version. So only the session itself can say which model it uses. Claude Code
# writes each answer of the model to a log on the machine of the session, and
# each answer names its model.
#
# Claude Code's page says that the form of the log "is internal to Claude Code
# and changes between versions" (https://code.claude.com/docs/en/sessions.md,
# read 2026-12-31). So everything that this file does not know is Not known
# ($null). The model is a fact for the owner: it starts no worker and stops none.
#
# No call leaves the process: it reads one local file.

function Test-SfClaudeModelId {
    <#
        Whether a text has the one form of a model id that the record of a job
        holds: claude-, then lower-case letters and digits in parts joined by
        one dash, at most 64 characters. The claim comment is public and its
        reader fills the control panel, so the writer and the reader both ask
        here. The page has the same rule (usedModelOf), and one fixture holds
        both (tests/fixtures/claude-model-ids.json).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter()][AllowNull()][object]$Id)
    $Id -is [string] -and $Id.Length -le 64 -and $Id -cmatch '\Aclaude(-[a-z0-9]+)+\z'
}

function Get-SfSessionLogModel {
    <#
        The model id of the last answer of the main session, from the text of
        the log, or $null (Not known).

        Each line is one JSON object. An answer has the type assistant and
        names its model in message.model. The reader goes past:
        - an answer of a subagent (isSidechain true): it can use another model;
        - a message that Claude Code wrote itself (the model <synthetic>, seen
          in logs on a PC, 2026-12-31);
        - a last line with no line end that does not parse: Claude Code can
          still write it.
        Any other line that does not parse gives Not known: the form of the log
        is then not the one that this function knows.

        The id goes into a public comment, so only one form passes
        (Test-SfClaudeModelId). When the last answer has another form, the
        answer is Not known, never the model of an older answer.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Text)
    $lines = ([string]$Text).Split([char]10)
    $model = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i].Trim()
        if (-not $line) { continue }
        $entry = $null
        try { $entry = $line | ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop }
        catch {
            if ($i -eq $lines.Count - 1) { break }
            return $null
        }
        if ($entry -isnot [System.Collections.IDictionary]) { return $null }
        if ($entry['type'] -isnot [string] -or $entry['type'] -cnotmatch '\Aassistant\z') { continue }
        if ($entry['isSidechain'] -is [bool] -and $entry['isSidechain']) { continue }
        $message = $entry['message']
        $model = if ($message -is [System.Collections.IDictionary] -and $message['model'] -is [string]) {
            if ($message['model'] -cmatch '\A<synthetic>\z') { $model } else { $message['model'] }
        }
    }
    if (Test-SfClaudeModelId $model) { return $model }
    $null
}

function Get-SfClaudeConfigFolder {
    <#
        The folder in which Claude Code keeps its session logs: the value of
        CLAUDE_CONFIG_DIR, or .claude in the folder of the user
        (https://code.claude.com/docs/en/env-vars.md, read 2026-12-31). $null
        when neither is known.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Setting, [Parameter()][AllowNull()][AllowEmptyString()][string]$UserFolder)
    if ($Setting) { return $Setting }
    if ($UserFolder) { return (Join-Path $UserFolder '.claude') }
    $null
}

function Read-SfSessionModel {
    <#
        The model of the session that runs this command, or $null (Not known).
        Claude Code gives the id of the session to each command in
        CLAUDE_CODE_SESSION_ID, and the log is
        <folder>/projects/<project>/<session id>.jsonl (the pages env-vars and
        sessions of Claude Code, read 2026-12-31). The name of the project
        folder comes from the working folder, so the reader looks in each
        project folder. No log, or two logs with this id, is Not known.

        It never throws: the caller starts a worker, and this fact must not
        stop it. It returns only the model, and no other text of the log.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$ConfigFolder = (Get-SfClaudeConfigFolder -Setting ([Environment]::GetEnvironmentVariable('CLAUDE_CONFIG_DIR')) -UserFolder ([Environment]::GetFolderPath('UserProfile'))),
        [Parameter()][AllowNull()][AllowEmptyString()][string]$SessionId = ([Environment]::GetEnvironmentVariable('CLAUDE_CODE_SESSION_ID'))
    )
    # The id becomes part of a path, so only the form of an id passes.
    if (-not $ConfigFolder -or $SessionId -cnotmatch '\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z') { return $null }
    try {
        $found = @(Get-ChildItem -LiteralPath (Join-Path $ConfigFolder 'projects') -Directory -ErrorAction Stop |
                ForEach-Object { Join-Path $_.FullName "$SessionId.jsonl" } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
        if ($found.Count -ne 1) { return $null }
        # Claude Code has the file open to write, so the reader shares it.
        $stream = [System.IO.FileStream]::new($found[0], [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try { $text = [System.IO.StreamReader]::new($stream).ReadToEnd() }
        finally { $stream.Dispose() }
        Get-SfSessionLogModel -Text $text
    }
    catch { $null }
}
