# The words the owner reads after a bootstrap run (design section 13, step 6;
# CLAUDE.md hard rule 9). Pure: the plan comes in, lines go out.

function ConvertTo-SfBootstrapReport {
    <#
    .SYNOPSIS
        The plan and Your actions as plain lines for the owner.
    .DESCRIPTION
        -Applied says whether the labels and the pull request were made. With
        -PullRequestUrl the report names the pull request the run opened.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]$Plan,
        [Parameter(Mandatory)][bool]$Applied,
        [string]$PullRequestUrl
    )
    $out = [System.Collections.Generic.List[string]]::new()
    if ($Plan.Stop) {
        $out.Add("The bootstrap stopped. It made nothing in $($Plan.Repository).")
        foreach ($r in $Plan.StopReasons) { $out.Add("- $r") }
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
            foreach ($f in $Plan.Files) { $out.Add("- $($f.path) ($(if ($f.change -eq 'add') { 'new' } else { 'changed' }))") }
            if ($PullRequestUrl) { $out.Add("The pull request: $PullRequestUrl") }
        }
        else { $out.Add('Files: the bootstrap adds no file.') }

        if ($Plan.CiResult) { $out.Add(''); $out.Add("CI result: $($Plan.CiResult.Sentence)") }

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
    $out.ToArray()
}
