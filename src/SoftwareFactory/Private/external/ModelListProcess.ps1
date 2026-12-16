# The read of the model list of GitHub Copilot CLI on this PC (design section
# 7, The model and the effort of a work type; SF-MODEL-CHOICE-1; CLAUDE.md
# hard rule 2).
#
# copilot --acp runs Copilot CLI as an agent of the Agent Client Protocol on
# standard input and output (copilot help acp, 1.0.128). The read sends
# initialize, session/new, one session/set_config_option for each model (to
# read the effort levels of that model) and session/close. It never sends
# session/prompt (New-SfAcpRequest refuses that method), so no prompt goes to
# any model and nothing is spent. Measured on the owner's PC on 2026-12-16:
# the answers held 22 models and their effort levels, and the saved settings
# of Copilot CLI did not change. Each session/new is saved in Copilot CLI's
# own session store on the PC.
#
# NO WINDOW, AND NOTHING LEFT RUNNING: the process starts with CreateNoWindow,
# every wait has a fixed limit, and the finally block ends the process and
# every process that it started.

function Invoke-SfCopilotAcpModelRead {
    <#
    .SYNOPSIS
        Starts copilot --acp, reads the model list and the effort levels of
        each model, and ends the process.
    .DESCRIPTION
        -WorkingDirectory: a full path of a folder for the session (the cwd
        of session/new). Returns SessionNew (the result of session/new),
        EffortAnswers (model id to the result of its set_config_option) and
        ToolVersion (agentInfo.version of initialize, or $null). Throws "Not
        known: ..." when the tool does not start, refuses a request, or does
        not answer in time. ConvertFrom-SfCopilotAcpModelList reads the
        answers.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$WorkingDirectory)
    if (-not [System.IO.Path]::IsPathRooted($WorkingDirectory)) { throw 'Not known: the folder for the read of the model list is not a full path.' }
    $found = Resolve-SfPcToolProgram -Name copilot
    if ($found.Kind -ceq 'batch') { throw 'Not known: the copilot command on this PC is a batch file (.cmd or .bat). The read of the model list did not start it.' }
    $file = $found.Path
    $words = [string[]]@('--acp')
    if ($found.Kind -ceq 'script') { $file = [System.Environment]::ProcessPath; $words = [string[]]@('-NoProfile', '-NonInteractive', '-File', $found.Path, '--acp') }

    $start = [System.Diagnostics.ProcessStartInfo]::new($file)
    foreach ($word in $words) { $start.ArgumentList.Add($word) }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.WorkingDirectory = $WorkingDirectory
    foreach ($name in (Select-SfPcSessionVariableName -Name @($start.Environment.Keys))) { $null = $start.Environment.Remove($name) }
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $start
    $started = $false
    try {
        $started = $process.Start()
        $null = $process.StandardError.ReadToEndAsync()
        $send = { param([string]$line) $process.StandardInput.WriteLine($line); $process.StandardInput.Flush() }
        # One answer, by its id, within a fixed time. A line with a method is
        # a notification of the agent, and is passed over.
        $readAnswer = {
            param([int]$id, [int]$seconds, [string]$what)
            $until = [DateTime]::UtcNow.AddSeconds($seconds)
            while ($true) {
                $left = [int]($until - [DateTime]::UtcNow).TotalMilliseconds
                if ($left -le 0) { throw "Not known: Copilot CLI did not answer $what within $seconds seconds." }
                $task = $process.StandardOutput.ReadLineAsync()
                if (-not $task.Wait($left)) { throw "Not known: Copilot CLI did not answer $what within $seconds seconds." }
                $line = $task.Result
                if ($null -eq $line) { throw "Not known: Copilot CLI ended before it answered $what." }
                $msg = $null
                try { $msg = ConvertFrom-Json -InputObject $line -AsHashtable -ErrorAction Stop } catch { continue }
                if ($msg -isnot [System.Collections.IDictionary] -or $msg.Contains('method') -or -not $msg.Contains('id')) { continue }
                if ($msg['id'] -ne $id) { continue }
                if ($msg.Contains('error')) { throw "Not known: Copilot CLI refused $what." }
                return $msg['result']
            }
        }
        & $send (New-SfAcpRequest -Id 1 -Method 'initialize' -Params ([ordered]@{
                    protocolVersion    = 1
                    clientInfo         = [ordered]@{ name = 'software-factory'; version = '1' }
                    clientCapabilities = [ordered]@{ fs = [ordered]@{ readTextFile = $false; writeTextFile = $false }; terminal = $false; _meta = @{ 'github.com/copilot' = @{ interactive = $false } } }
                }))
        $init = & $readAnswer 1 60 'initialize'
        $version = $null
        if ($init -is [System.Collections.IDictionary] -and $init['agentInfo'] -is [System.Collections.IDictionary] -and $init['agentInfo']['version'] -is [string]) { $version = [string]$init['agentInfo']['version'] }
        & $send (New-SfAcpRequest -Id 2 -Method 'session/new' -Params ([ordered]@{ cwd = $WorkingDirectory; mcpServers = @() }))
        $session = & $readAnswer 2 90 'session/new'
        if ($session -isnot [System.Collections.IDictionary] -or $session['sessionId'] -isnot [string]) { throw 'Not known: Copilot CLI opened no session.' }
        $efforts = @{}
        $ids = @()
        if ($session['models'] -is [System.Collections.IDictionary] -and $session['models']['availableModels'] -is [System.Collections.IList]) {
            $ids = @($session['models']['availableModels'] | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['modelId'] -is [string] } | ForEach-Object { [string]$_['modelId'] } | Select-Object -First 500)
        }
        $next = 10
        foreach ($modelId in $ids) {
            $next++
            & $send (New-SfAcpRequest -Id $next -Method 'session/set_config_option' -Params ([ordered]@{ sessionId = $session['sessionId']; configId = 'model'; value = $modelId }))
            # A model that the tool refuses to set keeps no effort answer:
            # its levels are Not known in the list.
            try { $efforts[$modelId] = & $readAnswer $next 30 "the model $modelId" } catch { if ($_.Exception.Message -notlike 'Not known: Copilot CLI refused*') { throw } }
        }
        $next++
        & $send (New-SfAcpRequest -Id $next -Method 'session/close' -Params ([ordered]@{ sessionId = $session['sessionId'] }))
        try { $null = & $readAnswer $next 15 'session/close' } catch { $null = $_ }
        [pscustomobject]@{ SessionNew = $session; EffortAnswers = $efforts; ToolVersion = $version }
    }
    finally {
        if ($started) {
            try { $process.StandardInput.Close() } catch { $null = $_ }
            try { if (-not $process.WaitForExit(5000)) { $process.Kill($true); $null = $process.WaitForExit(5000) } } catch { $null = $_ }
        }
        $process.Dispose()
    }
}
