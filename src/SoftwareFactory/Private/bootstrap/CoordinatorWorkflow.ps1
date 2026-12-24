# The coordinator workflow for the GitHub Actions host (design section 14.5;
# SF-ACTIONS-HOST-1). The text is the template
# Templates/bootstrap/factory-coordinator.yml, with the name of the target's
# CI workflow filled in, so a finished CI run wakes the coordinator. The
# bootstrap writes it as .github/workflows/factory-coordinator.yml
# (SF-ACTIONS-BOOTSTRAP-1). Pure: no external call.

function Get-SfCoordinatorWorkflowText {
    <#
        The workflow text, with LF line ends. -CiWorkflow is the name of the
        target's CI workflow (its name: line). The name goes inside single
        quotes in the YAML, so a name with a quote, a bracket or a line
        break is refused: it could end the quotes and add text to the file.

        -Schedule adds the hourly backstop. Without it the workflow runs only
        on GitHub events: the backstop is the owner's choice, because each
        run uses GitHub Actions minutes (design section 14.5, decided
        2026-11-29 by the review of SF-ACTIONS-BOOTSTRAP-1).

        -Logins: the accounts whose comments start a run also when GitHub
        shows no association with the repository
        (Get-SfCoordinatorPersonLogin; SF-STRANGER-RUNS-1; design section
        14.5, Who can start a run). Each goes inside quotes, so a login with
        any other character than a letter, a digit or a dash is refused.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9 ._-]*\z')][string]$CiWorkflow,
        [Parameter()][AllowEmptyCollection()][ValidatePattern('^[A-Za-z0-9-]+\z')][string[]]$Logins = @(),
        [switch]$Schedule
    )
    $text = (Get-SfBootstrapTemplateText -Name 'factory-coordinator.yml') -replace "`r`n", "`n"
    $placeholder = "['<ci-workflow-name>']"
    if (-not $text.Contains($placeholder)) { throw 'The coordinator workflow template has no place for the CI workflow name.' }
    $text = $text.Replace($placeholder, "['$CiWorkflow']")
    $loginPlace = '["<trusted-login>"]'
    if (([regex]::Matches($text, [regex]::Escape($loginPlace))).Count -ne 2) { throw 'The coordinator workflow template does not have two places for the list of accounts.' }
    $text = $text.Replace($loginPlace, '[' + (@($Logins | ForEach-Object { '"' + $_ + '"' }) -join ',') + ']')
    if ($Schedule) {
        $anchor = "`n  workflow_dispatch:`n"
        if (([regex]::Matches($text, [regex]::Escape($anchor))).Count -ne 1) { throw 'The coordinator workflow template has no one place for the schedule.' }
        $block = "`n  # The hourly backstop: a run that steps every job the step table can move.`n" + (Get-SfCoordinatorScheduleText)
        $text = $text.Replace($anchor, $block + "  workflow_dispatch:`n")
    }
    $text
}

function Get-SfCoordinatorPersonLogin {
    <#
        The accounts that the coordinator workflow names: each login of
        owners and of trustedSources in the settings file that is not a bot,
        once. A bot is judged in the run, from the settings file of that
        moment (Invoke-SfCoordinatorRun -CommentBot; SF-STRANGER-RUNS-1).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object]$Settings)
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($login in @(@($Settings.owners) + @(@($Settings.trustedSources) | ForEach-Object { $_['login'] }))) {
        if ($login -is [string] -and $login -and -not $login.EndsWith('[bot]') -and $found -notcontains $login) { $found.Add($login) }
    }
    $found.ToArray()
}

function Get-SfCoordinatorWorkflowLogin {
    <#
        The accounts that the text of a coordinator workflow names for a
        comment and for an opened issue: a login counts only when both lists
        have it. $null when one of the two lists is not there.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $lists = @(foreach ($part in 'comment', 'issue') {
            $m = [regex]::Match($Text, "contains\(fromJSON\('\[(?<list>[^'\]]*)\]'\), github\.event\.$part\.user\.login\)")
            if (-not $m.Success) { return $null }
            , @([regex]::Matches($m.Groups['list'].Value, '"(?<login>[^"]+)"') | ForEach-Object { $_.Groups['login'].Value })
        })
    , @($lists[0] | Where-Object { $lists[1] -contains $_ })
}

function Get-SfCoordinatorCommentProblem {
    <#
        What is wrong with who can start a run, in the text of the target's
        coordinator workflow, as plain sentences (SF-STRANGER-RUNS-1). The
        list in the workflow is a copy of the settings file, so this compare
        is what finds a change of the settings file after the install. A
        workflow with no such list is a problem only when the target is not
        private: -Private $null (not known) counts as public. An account
        that only the workflow names is the owner's choice, and no problem.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][object]$Settings, [Parameter()][AllowNull()][object]$Private)
    $path = Get-SfCoordinatorWorkflowPath
    $named = Get-SfCoordinatorWorkflowLogin -Text $Text
    if ($null -eq $named) {
        if ($Private -isnot [bool] -or -not $Private) { "The coordinator workflow $path has no rule about who can start a run with a comment. A comment from any account can start a run." }
        return
    }
    $missing = @(Get-SfCoordinatorPersonLogin -Settings $Settings | Where-Object { $named -notcontains $_ })
    if ($missing.Count) {
        "The coordinator workflow $path does not name $($missing -join ' and '). When GitHub does not show the membership of such an account, its comment or its new issue can fail to start a run. Add each account to both lists of accounts in the if: condition."
    }
}

function Get-SfCoordinatorScheduleText {
    <#
        The schedule lines of the hourly backstop, under on: of the
        coordinator workflow: minute 17 of each hour, about 720 runs in a
        month of 30 days. Your actions shows them to the owner.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    "  schedule:`n    - cron: '17 * * * *'`n"
}
