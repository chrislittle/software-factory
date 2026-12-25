# The start, status and stop scripts that the bootstrap writes into a target
# (design section 7, How a worker starts; section 13, step 5;
# SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1).
#
# The catalogue names the template of each script: the script path of a
# catalogue entry, .factory/work-types/<key>/<name>.ps1, has its template at
# Templates/bootstrap/work-types/<key>/<name>.ps1 in the factory. So a new
# catalogue entry needs its entry and its template files, and no code here,
# as agentFile does for the agent definitions. A script whose template the
# factory does not have is not written, and the script check
# (Get-SfWorkTypeScriptProblem) names it in Your actions.
#
# The rules:
# - only a work type that is on and fills a role with a start record
#   (Get-SfWorkerScriptKind): the same entries the script check reads;
# - only an entry that the catalogue has, and only at the path the catalogue
#   names: a path that the owner changed in the target's own registry is
#   never written;
# - a script the target has is never changed. When its text is not the
#   template's, Sentences says so, for Your actions.
#
# The Copilot cloud agent keeps its own gate: its scripts go with the Copilot
# start workflow only when the environment factory-copilot-start is ready
# (Get-SfCopilotAgentScriptPlan, SF-COPILOT-AGENT-START-BOOTSTRAP-1).
# Pure: no external call.

function Get-SfWorkTypeScriptTemplateName {
    <#
        The template of one script path of the catalogue, as a name for
        Get-SfBootstrapTemplateText: work-types/<key>/<name>.ps1 for the
        path .factory/work-types/<key>/<name>.ps1. Nothing for any other
        path, so a template is never read from outside that folder.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter()][AllowNull()][AllowEmptyString()][string]$Path)
    if ($Path -cmatch '\A\.factory/(work-types/[a-z0-9]+(?:-[a-z0-9]+)*/[a-z]+\.ps1)\z') { return $Matches[1] }
    $null
}

function Get-SfWorkTypeScriptPlan {
    <#
    .SYNOPSIS
        The start, status and stop scripts of the work types that are on, for
        the bootstrap pull request.
    .DESCRIPTION
        -Registry: the registry of the plan (the target's own, or the new
        one). -Catalog: the catalogue (Get-SfBootstrapCatalog). -Entries: a
        scriptblock that takes one registry entry and says if this plan
        holds it; the caller keeps the Copilot cloud agent out, or takes
        only it.

        Files: the scripts to add (path, text with LF line ends, change add).
        Sentences: one for each script the target has with another text.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Target,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Registry,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Catalog,
        [Parameter(Mandatory)][scriptblock]$Entries
    )
    $files = [System.Collections.Generic.List[object]]::new()
    $sentences = [System.Collections.Generic.List[string]]::new()
    $have = @($Target['paths'] | ForEach-Object { [string]$_ })
    $kinds = @(Get-SfWorkerScriptKind)
    foreach ($entry in @($Registry['workTypes'])) {
        if ($entry -isnot [System.Collections.IDictionary] -or $entry['on'] -ne $true) { continue }
        if (-not @(@($entry['roles']) | Where-Object { $kinds -ccontains [string]$_ }).Count) { continue }
        if (-not (& $Entries $entry)) { continue }
        $key = [string]$entry['key']
        $known = @(@($Catalog['workTypes']) | Where-Object { [string]$_['key'] -ceq $key })
        if (-not $known.Count) { continue }
        foreach ($scriptName in (Get-SfWorkerScriptName)) {
            $path = [string]$entry['scripts'][$scriptName]
            if ($path -cne [string]$known[0]['scripts'][$scriptName] -or -not (Test-SfWorkerScriptPath -Path $path)) { continue }
            $template = Get-SfWorkTypeScriptTemplateName -Path $path
            if (-not $template -or -not (Test-SfBootstrapTemplate -Name $template)) { continue }
            $text = (Get-SfBootstrapTemplateText -Name $template) -replace "`r`n", "`n"
            $there = Find-SfTargetPath -Paths $have -Path $path
            # The plan names it, with each other missing script
            # (Get-SfWorkTypeScriptCaseSentence).
            if ($there.OtherCase) { continue }
            if ($there.Found) {
                if ([string]$Target['files'][$path] -cne $text) {
                    $sentences.Add("$path is not the factory's $scriptName script of $([string]$entry['name']). The bootstrap does not change it. Compare it with the template of the factory.")
                }
                continue
            }
            if (@($files | Where-Object { $_.path -ceq $path }).Count) { continue }
            $files.Add([pscustomobject]@{ path = $path; text = $text; change = 'add' })
        }
    }
    [pscustomobject]@{ Files = $files.ToArray(); Sentences = $sentences.ToArray() }
}
