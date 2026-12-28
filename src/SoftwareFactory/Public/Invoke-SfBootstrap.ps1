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
           a new branch (factory/bootstrap, or the next free name when the
           branch of a merged run is still there), built on the commit that step 2
           read. If a label write fails, it opens
           no pull request and says what failed.
        It never pushes to the default branch, never starts a worker, and
        waits for no keyboard (hard rule 6). A second run against a target
        that has everything writes nothing.

        -AcceptUnproven names the to-prove work types the owner sets on
        knowingly (design section 13, step 3).

        -Tools claude, copilot or both (SF-INSTALL-NOVICE-1): the tools the
        owner has. Only their work types can be on. The to-prove work types of
        the starter set that a sandbox probe measured are accepted, each named
        in the report as not proven (SF-WORKTYPE-STARTER-SET-1). No probe
        measured the two reviewers of the starter set, so the owner gives
        their keys to -AcceptUnproven: claude-cloud-reviewer,
        claude-cloud-security-reviewer. No probe measured the decider
        workflow (decider-workflow). The owner accepts it after action 16 of
        docs/owner-actions.md, not before.

        It also reads the branch protection of the default branch (one line
        in Your actions), and the pull request step makes the control issue
        when the settings file it proposes names none.

        The line that asks for the merge names the full id of the one commit
        that the run checked or made (SF-BOOTSTRAP-VOUCH-2).
    .OUTPUTS
        Plan, Applied, PullRequestUrl, Error, Made (the labels made, the step that
        failed and whether it was a read, a write or a check, BranchMade, PullRequestMade,
        ControlIssueNumber) and Report (the lines the owner reads).
        Only Report is safe to print. Error, PullRequestUrl, Made and Plan are
        for code: they can hold a text from GitHub as it came, with control
        characters (SF-BOOTSTRAP-VOUCH-2).
    .EXAMPLE
        Invoke-SfBootstrap -Repository contoso/app -Tools claude -AcceptUnproven claude-cloud-reviewer, claude-cloud-security-reviewer -PlanOnly
    .EXAMPLE
        Invoke-SfBootstrap -Repository contoso/app -Tools claude -AcceptUnproven routines-coordinator, claude-cloud-reviewer, claude-cloud-security-reviewer -PlanOnly
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$')][string]$Repository,
        [string[]]$AcceptUnproven = @(),
        [ValidateSet('claude', 'copilot', 'both')][string]$Tools,
        [switch]$PlanOnly
    )

    $owner = @{ acceptUnproven = $AcceptUnproven; tools = $Tools }
    $local = Get-SfLocalTools
    if ($local['gh'] -ne $true) {
        $plan = New-SfBootstrapPlan -Target @{ repository = $Repository } -Tools @{ gh = $false } -Owner $owner
    }
    else {
        $target = $null
        try { $target = Read-SfBootstrapTarget -Repository $Repository }
        catch { $plan = New-SfBootstrapStop -Repository $Repository -Reason "Not known: the bootstrap could not read $Repository. $($_.Exception.Message)" }
        if ($target) {
            # A failed read of branch protection is not known; it never
            # stops the bootstrap (SF-INSTALL-NOVICE-1).
            try { $target['branchProtection'] = Get-SfBranchProtectionState -Repository $Repository -Branch ([string]$target['defaultBranch']) }
            catch { $target['branchProtection'] = @{ State = 'not-known'; Reason = "GitHub did not answer. $($_.Exception.Message)" } }
            $foundTools = @{
                gh                 = $true
                claudeCode         = ($local['claudeCode'] -eq $true)
                copilotCli         = ($local['copilotCli'] -eq $true)
                copilotCodingAgent = (Get-SfCopilotCodingAgentState -Repository $Repository)
            }
            $plan = New-SfBootstrapPlan -Target $target -Tools $foundTools -Owner $owner
            # SF-ACTIONS-BOOTSTRAP-1: when the GitHub Actions coordinator is
            # on, the plan needs the module files of the factory commit and
            # the blob ids of the commit the target's copy names. The pure
            # plan runs again with them; a failed read is Not known there.
            # SF-COPILOT-AGENT-START-BOOTSTRAP-1: when the Copilot cloud agent
            # is on, the plan also needs what GitHub says of the environment
            # factory-copilot-start. The read never gets a secret's value. A
            # read that throws is $null: Not known, and no workflow.
            if ($plan.NeedsFactorySource -or $plan.NeedsCopilotStart) {
                $source = $null
                if ($plan.NeedsFactorySource) {
                    $recorded = if ($target['files'] -is [System.Collections.IDictionary]) { ([string]$target['files']['.factory/module/factory-commit.txt']).Trim() } else { '' }
                    $source = Read-SfFactoryModuleSource -RecordedCommit $recorded
                }
                $copilotStart = $null
                if ($plan.NeedsCopilotStart) {
                    try { $copilotStart = Get-SfCopilotStartEnvironmentState -Repository $Repository }
                    catch { $copilotStart = $null }
                }
                $plan = New-SfBootstrapPlan -Target $target -Tools $foundTools -Owner $owner -FactorySource $source -CopilotStart $copilotStart
            }
        }
    }

    # What each step really made, so a failed write is reported as it is: the
    # labels made before it, and whether the branch or the pull request may
    # now be there (SF-BOOTSTRAP-1 review).
    $made = [ordered]@{ Labels = [System.Collections.Generic.List[string]]::new(); Step = $null; Kind = $null; BranchMade = $false; PullRequestMade = $false; ControlIssueNumber = $null; Error = $null }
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
                $prArgs = @{
                    Repository = $Repository; Base = $plan.PullRequest.base; BaseCommit = [string]$target['headCommit']; Branch = $plan.PullRequest.branch
                    Files = $plan.Files; Title = $plan.PullRequest.title; Body = $plan.PullRequest.body; Progress = $progress
                }
                if ($plan.ControlIssue -and $plan.ControlIssue.Make) { $prArgs['ControlIssue'] = @{ title = $plan.ControlIssue.Title; body = $plan.ControlIssue.Body } }
                try {
                    $pr = New-SfBootstrapPullRequest @prArgs
                    $url = $pr.url
                    # The merge line of the plan names no commit: only now is
                    # there one (SF-BOOTSTRAP-VOUCH-2).
                    $planned = Get-SfBootstrapMergeAction -Repository $Repository
                    $mergeLine = Get-SfBootstrapMergeAction -Repository $Repository -Number $pr.number -Commit ([string]$pr.commit) -Made
                    $plan.YourActions = @($plan.YourActions | ForEach-Object { if ($_ -ceq $planned) { $mergeLine } else { $_ } })
                }
                finally {
                    if ($progress['Step']) { $made.Step = $progress['Step']; $made.Kind = $progress['Kind'] }
                    $made.ControlIssueNumber = $progress['ControlIssueNumber']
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