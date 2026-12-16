# The model and the effort of a work type (design section 7, The model and the
# effort of a work type; SF-MODEL-CHOICE-1).
#
# The owner's decisions of 2026-12-16: the owner chooses a model only from the
# models that the tool really offers, never from a fixed list in the factory;
# a chosen model is checked before use, so it never fails in the middle of a
# job. The registry (schema work-types v4) holds modelId and effort. The model
# list of a tool (schema model-list v1) holds what the tool offers.
#
# Pure: nothing here leaves the process. The read of a list is in the
# boundary folder (ModelListProcess.ps1).

function Get-SfWorkTypeModelAsk {
    <#
        What the factory asks the tool of one registry entry for: model (the
        entry's modelId) and effort, each $null when the entry has none. The
        key order is fixed. The model field is the name the owner reads and
        never goes to a tool: a text such as "The model chosen in Copilot
        CLI" is not an id that a tool takes.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter()][AllowNull()][object]$Entry)
    $model = $null
    $effort = $null
    if ($Entry -is [System.Collections.IDictionary]) {
        if ($Entry['modelId'] -is [string] -and $Entry['modelId']) { $model = [string]$Entry['modelId'] }
        if ($Entry['effort'] -is [string] -and $Entry['effort']) { $effort = [string]$Entry['effort'] }
    }
    [ordered]@{ model = $model; effort = $effort }
}

function Get-SfModelIdPattern {
    <# The form of a model id, the same as the pattern of modelId in the work-types schema. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    '^[a-z0-9]+([._-][a-z0-9]+)*$'
}

function Get-SfToolEffortLevel {
    <#
        The effort levels that each tool takes, from its own help (read on
        the owner's PC 2026-12-16): claude --help (Claude Code 2.1.346):
        "--effort <level> ... (low, medium, high, xhigh, max)"; copilot
        --help (GitHub Copilot CLI 1.0.128): "--reasoning-effort <level> ...
        [possible values: none, minimal, low, medium, high, xhigh, max]".
        Each model takes only some of them: the model list says which.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][ValidateSet('claude-code', 'copilot-cli', IgnoreCase = $false)][string]$Tool)
    switch -CaseSensitive ($Tool) {
        'claude-code' { return [string[]]@('low', 'medium', 'high', 'xhigh', 'max') }
        'copilot-cli' { return [string[]]@('none', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max') }
    }
}

function Join-SfOrWords {
    <# A list as "a", "a or b", "a, b or c". #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowEmptyCollection()][string[]]$Words = @())
    if ($Words.Count -le 1) { return ($Words -join '') }
    (($Words[0..($Words.Count - 2)]) -join ', ') + ' or ' + $Words[-1]
}

function Get-SfWorkTypeModelTool {
    <#
        The tool that the factory gives the model of a registry entry to, or
        $null when it gives the model to no tool:
          copilot-cloud-agent  the Copilot cloud agent (Test-SfCopilotAgentWorkType):
                               agent_assignment.model of its assignment call;
          copilot-cli          an entry on the PC that needs copilot-cli:
                               copilot --model;
          claude-code          an entry on the PC that needs claude:
                               claude --model.
        A Claude cloud scheduled task gets its model in its settings on the
        web: no call of the factory sets it (design section 7).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][object]$Entry)
    if ($Entry -isnot [System.Collections.IDictionary]) { return $null }
    if (Test-SfCopilotAgentWorkType -Entry $Entry) { return 'copilot-cloud-agent' }
    if ($Entry['runsOn'] -ceq 'pc' -and $Entry['needs'] -ceq 'copilot-cli') { return 'copilot-cli' }
    if ($Entry['runsOn'] -ceq 'pc' -and $Entry['needs'] -ceq 'claude') { return 'claude-code' }
    $null
}

function Get-SfModelToolWords {
    <# The name of a tool of a model list, as the owner reads it. #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Tool)
    switch -CaseSensitive ($Tool) {
        'copilot-cli' { return 'GitHub Copilot CLI' }
        'claude-code' { return 'Claude Code' }
        'copilot-cloud-agent' { return 'the Copilot cloud agent' }
    }
    'a tool that the factory does not know'
}

function Get-SfModelListSchemaText {
    <# The model-list schema, from schemas/ in the same clone as the module. #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    [System.IO.File]::ReadAllText([System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' '..' '..' 'schemas' 'model-list.schema.json')))
}

function ConvertFrom-SfModelList {
    <#
        Reads a model list from its JSON text. Returns Result ('ok' or
        'not-known'), List (a hashtable, only for ok) and Reason (a sentence
        that starts "Not known:", only for not-known). The version is read
        first, by name; a document of another version is never read field
        by field.
    #>
    [CmdletBinding()]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Json)
    $notKnown = { param($why) [pscustomobject]@{ Result = 'not-known'; List = $null; Reason = "Not known: $why" } }
    $doc = $null
    try { $doc = ConvertFrom-Json -InputObject $Json -AsHashtable -NoEnumerate -ErrorAction Stop } catch { return (& $notKnown 'the model list is not valid JSON.') }
    if ($doc -isnot [System.Collections.IDictionary]) { return (& $notKnown 'the model list is not one JSON object.') }
    $version = $doc['schemaVersion']
    if ($version -isnot [int] -and $version -isnot [long]) { return (& $notKnown 'the model list has no schema version that is a whole number.') }
    if ($version -ne 1) { return (& $notKnown "the model list has schema version $version. This factory reads version 1.") }
    if (@(Test-SfWorkTypeDocument -Json $Json -SchemaText (Get-SfModelListSchemaText)).Count) { return (& $notKnown 'the model list does not match the model-list schema.') }
    [pscustomobject]@{ Result = 'ok'; List = $doc; Reason = $null }
}

function Test-SfWorkTypeModelChoice {
    <#
    .SYNOPSIS
        Checks the model and the effort of one work type against the model
        list of its tool, before any job uses them (the owner's decision of
        2026-12-16: a chosen model never fails in the middle of a job).
    .DESCRIPTION
        -Entry: one registry entry. -ModelList: the list from
        ConvertFrom-SfModelList, or $null when there is none.

        Returns Result, Reasons (plain sentences) and Warnings:
          ok         the entry asks for nothing (the tool chooses), or the
                     list has the model, says that it is available, and
                     names the effort among the model's levels;
          refused    the list does not have the model, says that it is not
                     available, or does not name the effort for the model;
          not-known  no list, a list of another tool, a work type whose tool
                     takes no model from the factory, or a list that does
                     not say what the check needs. Never a pass (CLAUDE.md
                     hard rule 13).
        A model that the list marks as Retiring passes, with a warning that
        tells the owner to choose another model before it goes.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Entry,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$ModelList
    )
    $ask = Get-SfWorkTypeModelAsk -Entry $Entry
    $answer = { param($r, [string[]]$why, [string[]]$warn = @()) [pscustomobject]@{ Result = $r; Reasons = [string[]]$why; Warnings = [string[]]$warn } }
    if ($null -eq $ask['model'] -and $null -eq $ask['effort']) { return (& $answer 'ok' @('The tool chooses its own model and effort.')) }
    $tool = Get-SfWorkTypeModelTool -Entry $Entry
    if ($null -eq $tool) { return (& $answer 'not-known' @("Not known: the factory gives the model to no tool of the work type $($Entry['key']).")) }
    $toolWords = Get-SfModelToolWords -Tool $tool
    if ($null -eq $ModelList) { return (& $answer 'not-known' @("Not known: the factory has no model list of $toolWords. Read the list first.")) }
    if ([string]$ModelList['tool'] -cne $tool) {
        return (& $answer 'not-known' @("Not known: the model list is for $(Get-SfModelToolWords -Tool ([string]$ModelList['tool'])), and the work type runs $toolWords."))
    }
    $model = $ask['model']
    if ($null -eq $model) {
        # An effort with no model: the effort goes to the tool's default
        # model, which the list may name.
        $model = $ModelList['defaultModel']
        if ($model -isnot [string] -or -not $model) { return (& $answer 'not-known' @("Not known: the list of $toolWords does not name the model that it uses by default, so the effort cannot be checked.")) }
    }
    $day = ([string]$ModelList['capturedAt']).Substring(0, [Math]::Min(10, ([string]$ModelList['capturedAt']).Length))
    $found = @(@($ModelList['models']) | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['id'] -ceq $model })
    if ($found.Count -ne 1) { return (& $answer 'refused' @("$toolWords has no model $model in its list of $day. Choose a model from that list.")) }
    $one = $found[0]
    $refused = [System.Collections.Generic.List[string]]::new()
    $unknown = [System.Collections.Generic.List[string]]::new()
    $warnings = [System.Collections.Generic.List[string]]::new()
    if ($one['enabled'] -is [bool] -and -not $one['enabled']) { $refused.Add("$toolWords lists the model $model as not available to you.") }
    elseif ($one['enabled'] -isnot [bool]) { $unknown.Add("Not known: the list of $toolWords does not say if the model $model is available to you.") }
    if ($null -ne $ask['effort']) {
        $levels = $one['effortLevels']
        if ($levels -isnot [System.Collections.IList]) { $unknown.Add("Not known: the list of $toolWords does not say which effort the model $model takes.") }
        elseif ($levels.Count -eq 0) { $refused.Add("The model $model takes no effort, and the work type asks for $($ask['effort']).") }
        elseif (@($levels) -cnotcontains $ask['effort']) { $refused.Add("The model $model takes the effort $(Join-SfOrWords -Words ([string[]]@($levels))), and the work type asks for $($ask['effort']).") }
    }
    if ($one['retiring'] -is [bool] -and $one['retiring']) { $warnings.Add("$toolWords marks the model $model as Retiring. Choose another model before it goes.") }
    if ($refused.Count) { return (& $answer 'refused' ([string[]](@($refused) + @($unknown))) $warnings.ToArray()) }
    if ($unknown.Count) { return (& $answer 'not-known' $unknown.ToArray() $warnings.ToArray()) }
    & $answer 'ok' @("$toolWords lists the model $model as available.") $warnings.ToArray()
}

function New-SfAcpRequest {
    <#
        One line of JSON-RPC 2.0 for the Agent Client Protocol on standard
        input (https://agentclientprotocol.com, read 2026-12-16): jsonrpc,
        id, method and params, with no line break inside. The read of a
        model list builds only initialize, session/new,
        session/set_config_option and session/close: never session/prompt,
        so the read sends no prompt to any model.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][int]$Id,
        [Parameter(Mandatory)][ValidateSet('initialize', 'session/new', 'session/set_config_option', 'session/close', IgnoreCase = $false)][string]$Method,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Params
    )
    [ordered]@{ jsonrpc = '2.0'; id = $Id; method = $Method; params = $Params } | ConvertTo-Json -Depth 20 -Compress
}

function ConvertFrom-SfCopilotAcpModelList {
    <#
    .SYNOPSIS
        The model list of GitHub Copilot CLI (schema model-list v1), from
        what copilot --acp answered, as JSON text.
    .DESCRIPTION
        -SessionNew: the result of session/new. Measured on 2026-12-16 with
        Copilot CLI 1.0.128 (SF-MODEL-CHOICE-1, Measured): it has
        models.currentModelId and models.availableModels, each with modelId,
        name, description and _meta (copilotUsage, copilotEnablement,
        copilotPriceCategory). Auto has no _meta.
        -EffortAnswers: for each model id, the result of
        session/set_config_option with configId model. Its configOptions
        hold the option reasoning_effort with the levels of that model, or
        no such option when the model takes no effort (measured:
        claude-haiku-4.5).

        enabled is true for copilotEnablement "enabled", false for another
        word, and null with none. ACP gives no Retiring mark and no picker
        group: both are null (Not known). A model with no effort answer has
        effortLevels null (Not known), never an empty list. Throws "Not
        known: ..." for an answer with no list, or a list that the schema
        refuses.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][System.Collections.IDictionary]$SessionNew,
        [Parameter()][AllowNull()][System.Collections.IDictionary]$EffortAnswers,
        [Parameter(Mandatory)][string]$CapturedAt,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$ToolVersion
    )
    $models = if ($SessionNew -is [System.Collections.IDictionary] -and $SessionNew['models'] -is [System.Collections.IDictionary]) { $SessionNew['models'] } else { $null }
    if ($null -eq $models -or $models['availableModels'] -isnot [System.Collections.IList]) { throw 'Not known: Copilot CLI gave no list of models.' }
    $idPattern = Get-SfModelIdPattern
    $text = { param($v, [int]$max) if ($v -is [string] -and $v) { if ($v.Length -gt $max) { $v.Substring(0, $max) } else { $v } } else { $null } }
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($m in $models['availableModels']) {
        if ($m -isnot [System.Collections.IDictionary] -or $m['modelId'] -isnot [string] -or $m['modelId'] -cnotmatch $idPattern) { throw 'Not known: Copilot CLI gave a model with no id that the factory can read.' }
        $id = [string]$m['modelId']
        $meta = if ($m['_meta'] -is [System.Collections.IDictionary]) { $m['_meta'] } else { @{} }
        $enabled = if ($meta['copilotEnablement'] -is [string]) { $meta['copilotEnablement'] -ceq 'enabled' } else { $null }
        $levels = $null
        $defaultEffort = $null
        $answerOne = if ($EffortAnswers -is [System.Collections.IDictionary]) { $EffortAnswers[$id] } else { $null }
        if ($answerOne -is [System.Collections.IDictionary] -and $answerOne['configOptions'] -is [System.Collections.IList]) {
            $opt = @($answerOne['configOptions'] | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['id'] -ceq 'reasoning_effort' })
            if ($opt.Count -eq 0) { $levels = [string[]]@() }
            elseif ($opt.Count -eq 1 -and $opt[0]['options'] -is [System.Collections.IList]) {
                $levels = [string[]]@($opt[0]['options'] | Where-Object { $_ -is [System.Collections.IDictionary] } | ForEach-Object { [string]$_['value'] })
                if ($opt[0]['currentValue'] -is [string]) { $defaultEffort = [string]$opt[0]['currentValue'] }
            }
        }
        $out.Add([ordered]@{
                id            = $id
                name          = $(if ($m['name'] -is [string] -and $m['name']) { & $text $m['name'] 200 } else { $id })
                enabled       = $enabled
                retiring      = $null
                group         = $null
                description   = (& $text $m['description'] 300)
                usage         = (& $text $meta['copilotUsage'] 20)
                priceCategory = (& $text $meta['copilotPriceCategory'] 40)
                cost          = $null
                effortLevels  = $levels
                defaultEffort = $defaultEffort
            })
    }
    $current = if ($models['currentModelId'] -is [string] -and $models['currentModelId'] -cmatch $idPattern) { [string]$models['currentModelId'] } else { $null }
    $doc = [ordered]@{
        schemaVersion = 1
        tool          = 'copilot-cli'
        source        = 'copilot-acp'
        capturedAt    = $CapturedAt
        toolVersion   = $(if ($ToolVersion) { $ToolVersion } else { $null })
        defaultModel  = $current
        models        = $out.ToArray()
    }
    $json = $doc | ConvertTo-Json -Depth 10
    if (@(Test-SfWorkTypeDocument -Json $json -SchemaText (Get-SfModelListSchemaText)).Count) { throw 'Not known: the model list of Copilot CLI does not match the model-list schema.' }
    $json
}

function Get-SfCopilotModelList {
    <#
        Reads the model list of GitHub Copilot CLI on this PC through its
        ACP mode (Invoke-SfCopilotAcpModelRead, in the boundary folder), and
        gives it as JSON text of schema model-list v1. No prompt goes to any
        model, and nothing is spent. Throws "Not known: ..." when the read
        or the answer fails.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$WorkingDirectory,
        [Parameter()][string]$CapturedAt = ([DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture))
    )
    $read = Invoke-SfCopilotAcpModelRead -WorkingDirectory $WorkingDirectory
    ConvertFrom-SfCopilotAcpModelList -SessionNew $read.SessionNew -EffortAnswers $read.EffortAnswers -CapturedAt $CapturedAt -ToolVersion $read.ToolVersion
}
