function Invoke-SfBootstrap {
    <#
    .SYNOPSIS
        Puts the Software Factory into one repository: read, tool check,
        plan, then the missing labels and ONE pull request.
    .DESCRIPTION
        Design section 13. The steps:
        1. The tools on this PC (gh, Claude Code, GitHub Copilot CLI). With
           no gh, it stops before it reads anything.
        2. The target, through the GitHub REST interface. A failed read
           stops the run as not known (CLAUDE.md hard rule 13).
        3. The plan (New-SfBootstrapPlan): it stops, and names why, when a
           role has no choice that is on.
        4. Unless -PlanOnly: each missing label, then ONE pull request from
           the new branch factory/bootstrap. If a label write fails, it opens
           no pull request and says what failed.
        It never pushes to the default branch, never starts a worker, and
        waits for no keyboard (hard rule 6). A second run against a target
        that has everything writes nothing.

        -AcceptUnproven names the to-prove work types the owner sets on
        knowingly (design section 13, step 3).
    .OUTPUTS
        Plan, Applied, PullRequestUrl, Error, Made (the labels made, the step that
        failed and whether it was a read or a write, BranchMade, PullRequestMade)
        and Report (the lines the owner reads).
    .EXAMPLE
        Invoke-SfBootstrap -Repository contoso/app -AcceptUnproven routines-coordinator, routine-decider -PlanOnly
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [string[]]$AcceptUnproven = @(),
        [switch]$PlanOnly
    )

    $local = Get-SfLocalTools
    if ($local['gh'] -ne $true) {
        $plan = New-SfBootstrapPlan -Target @{ repository = $Repository } -Tools @{ gh = $false } -Owner @{ acceptUnproven = $AcceptUnproven }
    }
    else {
        $target = $null
        try { $target = Read-SfBootstrapTarget -Repository $Repository }
        catch { $plan = New-SfBootstrapStop -Repository $Repository -Reason "Not known: the bootstrap could not read $Repository. $($_.Exception.Message)" }
        if ($target) {
            $tools = @{
                gh                 = $true
                claudeCode         = ($local['claudeCode'] -eq $true)
                copilotCli         = ($local['copilotCli'] -eq $true)
                copilotCodingAgent = (Get-SfCopilotCodingAgentState -Repository $Repository)
            }
            $plan = New-SfBootstrapPlan -Target $target -Tools $tools -Owner @{ acceptUnproven = $AcceptUnproven }
        }
    }

    # What each step really made, so a failed write is reported as it is: the
    # labels made before it, and whether the branch or the pull request may
    # now be there (SF-BOOTSTRAP-1 review).
    $made = [ordered]@{ Labels = [System.Collections.Generic.List[string]]::new(); Step = $null; Kind = $null; BranchMade = $false; PullRequestMade = $false; Error = $null }
    $applied = $false
    $url = $null
    if (-not $PlanOnly -and -not $plan.Stop) {
        try {
            foreach ($label in $plan.Labels) {
                $made.Step = "make the label $($label.name)"; $made.Kind = 'write'
                New-SfGitHubLabel -Repository $Repository -Label $label
                $made.Labels.Add($label.name)
            }
            if ($plan.PullRequest) {
                $progress = @{}
                try {
                    $pr = New-SfBootstrapPullRequest -Repository $Repository -Base $plan.PullRequest.base -Branch $plan.PullRequest.branch `
                        -Files $plan.Files -Title $plan.PullRequest.title -Body $plan.PullRequest.body -Progress $progress
                    $url = $pr.url
                }
                finally {
                    if ($progress['Step']) { $made.Step = $progress['Step']; $made.Kind = $progress['Kind'] }
                    $made.BranchMade = ($progress['BranchMade'] -eq $true)
                    $made.PullRequestMade = ($progress['PullRequestMade'] -eq $true)
                }
            }
            $applied = $true
            $made.Step = $null; $made.Kind = $null
        }
        catch { $made.Error = $_.Exception.Message }
    }

    $report = @(ConvertTo-SfBootstrapReport -Plan $plan -Applied $applied -PullRequestUrl $url -Made $made)
    [pscustomobject]@{ Plan = $plan; Applied = $applied; PullRequestUrl = $url; Error = $made.Error; Made = $made; Report = $report }
}