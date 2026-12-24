# The words the owner reads after a bootstrap run (design section 13, step 6;
# CLAUDE.md hard rule 9). Pure: the plan comes in, lines go out.

function ConvertTo-SfBootstrapReport {
    <#
    .SYNOPSIS
        The plan, what the run made, and Your actions, as plain lines for the owner.
    .DESCRIPTION
        -Applied says whether every label and the pull request were made.
        -PullRequestUrl names the pull request the run opened. -Made says
        what the run really made when a step failed: Labels (the names
        made), Step and Kind (the step that failed, and whether it was a read,
        a write, or a check that made no call), BranchMade, PullRequestMade and Error. A failed run never
        says that nothing was made when something was (SF-BOOTSTRAP-1 review).
        Every line goes through ConvertTo-SfPlainText, so no name from GitHub
        reaches the terminal with a control character (SF-BOOTSTRAP-VOUCH-2).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]$Plan,
        [Parameter(Mandatory)][bool]$Applied,
        [string]$PullRequestUrl,
        [System.Collections.IDictionary]$Made = @{}
    )
    $out = [System.Collections.Generic.List[string]]::new()
    $failed = [bool]$Made['Error']
    if ($Plan.Stop) {
        $out.Add("The bootstrap stopped. It made nothing in $($Plan.Repository).")
        foreach ($r in $Plan.StopReasons) { $out.Add("- $r") }
    }
    elseif ($failed) {
        $isCheck = $Made['Kind'] -eq 'check'
        $what = if ($isCheck) { 'A check of the bootstrap failed' } elseif ($Made['Kind'] -eq 'read') { 'A read from GitHub failed' } else { 'GitHub refused a write' }
        $out.Add("The bootstrap stopped in $($Plan.Repository). $what at this step: $($Made['Step']).")
        $out.Add("$(if ($isCheck) { 'The bootstrap' } else { 'GitHub' }) said: $($Made['Error'])")
        $labelsMade = @($Made['Labels'])
        $out.Add("It made $($labelsMade.Count) of $(@($Plan.Labels).Count) labels.")
        foreach ($l in $labelsMade) { $out.Add("- $l") }
        if ($null -ne $Made['ControlIssueNumber']) { $out.Add("It made the control issue #$($Made['ControlIssueNumber']).") }
        elseif ([string]$Made['Step'] -eq 'make the control issue') {
            $out.Add("The control issue may now be in $($Plan.Repository): GitHub can make it and still give an error. Run the bootstrap again. It finds the issue by its title.")
        }
        $branch = if ($Plan.PullRequest) { $Plan.PullRequest.branch } else { 'factory/bootstrap' }
        if ($Made['PullRequestMade']) { $out.Add('It opened the pull request.') }
        elseif ($Made['BranchMade']) {
            # A pull request call that timed out can still be accepted.
            $out.Add("It made the branch $branch. GitHub gave an error when the bootstrap opened the pull request, so the pull request may be open or not. Run the bootstrap again. It finds the pull request or the branch, and says what to do.")
        }
        elseif ([string]$Made['Step'] -like 'make the branch*') {
            $out.Add("The branch $branch may now be in $($Plan.Repository): GitHub can make it and still give an error. Run the bootstrap again. It finds the branch and says what to do.")
        }
        else { $out.Add('It made no branch and opened no pull request.') }
        $out.Add('Run the bootstrap again when the cause is fixed. It makes only what is still missing.')
    }
    else {
        $verb = if ($Applied) { 'made' } else { 'did not make' }
        if (-not $Applied) { $out.Add("The bootstrap made a plan for $($Plan.Repository). It did not make the labels or the pull request.") }
        else { $out.Add("The bootstrap ran on $($Plan.Repository).") }

        $out.Add('')
        if (@($Plan.Labels).Count) {
            $out.Add("Labels ($verb): $(@($Plan.Labels).Count).")
            foreach ($l in $Plan.Labels) { $out.Add("- $($l.name)") }
        }
        else { $out.Add('Labels: every factory label is there.') }

        $out.Add('')
        if (@($Plan.Files).Count) {
            $out.Add("Files in the bootstrap pull request ($verb): $(@($Plan.Files).Count).")
            # SF-ACTIONS-BOOTSTRAP-1: the module copy is one line, and a
            # removed file says removed.
            foreach ($line in @(Get-SfBootstrapFileLine -Files @($Plan.Files))) { $out.Add("- $line") }
            if ($PullRequestUrl) { $out.Add("The pull request: $PullRequestUrl") }
        }
        else { $out.Add('Files: the bootstrap adds no file.') }

        if ($Plan.CiResult) { $out.Add(''); $out.Add("CI result: $($Plan.CiResult.Sentence)") }

        # The control issue (SF-INSTALL-NOVICE-1).
        $control = $Plan.ControlIssue
        if ($control) {
            $out.Add('')
            if ($control.Make -and $null -ne $Made['ControlIssueNumber']) { $out.Add("Control issue: the bootstrap made issue #$($Made['ControlIssueNumber']), '$($control.Title)'. Its number is controlIssue in the settings file of the pull request.") }
            elseif ($control.Make) { $out.Add("Control issue: the bootstrap makes the issue '$($control.Title)' and writes its number as controlIssue in the settings file.") }
            elseif ($null -ne $control.Number) { $out.Add("Control issue: #$($control.Number).") }
            elseif ($control.Later) { $out.Add("Control issue: none yet. The bootstrap makes the issue '$($control.Title)' with its next pull request.") }
            else { $out.Add('Control issue: none. Your actions says what to do.') }
        }

        if (@($Plan.Import).Count) {
            $out.Add('')
            $out.Add("Backlog entries to import, after you approve: $(@($Plan.Import).Count).")
            foreach ($i in $Plan.Import) { $out.Add("- $($i.source): $($i.title)") }
        }
        if (@($Plan.Notes).Count) {
            $out.Add('')
            $out.Add('Notes:')
            foreach ($n in $Plan.Notes) { $out.Add("- $n") }
        }
    }
    if (@($Plan.YourActions).Count) {
        $out.Add('')
        $out.Add('Your actions:')
        $n = 0
        foreach ($a in $Plan.YourActions) {
            $n++
            $first = $true
            foreach ($line in ($a -split "`n")) {
                if ($first) { $out.Add("$n. $line"); $first = $false } else { $out.Add("   $line") }
            }
        }
    }
    @($out | ForEach-Object { ConvertTo-SfPlainText $_ })
}
