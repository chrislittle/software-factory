# What both jobs of the decider workflow read from GitHub (SF-DECIDER-WORKFLOW-1;
# design section 5, The two jobs of the decider workflow). Each job reads
# everything fresh, through the boundary (CLAUDE.md hard rules 2 and 3), and
# asks one rule: Get-SfDeciderRun.

function Read-SfDeciderJob {
    <#
        Reads main's settings file and registry, the job ticket and its
        comments, and says whether a run of the decider workflow answers now.
        -Question is the comment id that the run has as its input.
        Returns Run (Get-SfDeciderRun: Answer is ask or skip), Issue and
        Settings. When the registry does not let the decider workflow get work
        (Test-SfDeciderWorkflowOn, the coordinator's own rule), Answer is
        skip: a run that a person starts by hand uses no Claude credit that
        the owner did not accept.
        A read that fails throws, with the part that it could not read: Not
        known is never "no question" (hard rule 13).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][long]$Job, [Parameter(Mandatory)][long]$Question)
    $read = {
        param([string]$what, [scriptblock]$how)
        try { & $how } catch { throw "Not known: the decider job could not read $what. $($_.Exception.Message)" }
    }
    $settings = & $read 'the settings file' { Read-SfTargetSettings -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/settings.json') }
    $registry = & $read 'the registry' {
        $made = ConvertFrom-SfWorkTypeRegistry -Json (Read-SfCoordinatorTargetFile -Repository $Repository -Path '.factory/work-types.json')
        if ($made.Result -cne 'ok') { throw $made.Reason }
        $made.Registry
    }
    if (-not (Test-SfDeciderWorkflowOn -Registry $registry)) {
        $off = [pscustomobject]@{ Answer = 'skip'; Item = $null; ItemPath = $null; Cause = 'The registry of the target does not let the decider workflow get work.' }
        return [pscustomobject]@{ Run = $off; Issue = $null; Settings = $settings }
    }
    $issue = & $read 'the job ticket' { Read-SfCoordinatorIssue -Repository $Repository -Issue $Job }
    # Read-SfCoordinatorComments gives the list as one object.
    $comments = & $read 'the comments' { @{ All = Read-SfCoordinatorComments -Repository $Repository -Issue $Job } }
    $sources = @(@($settings.trustedSources) | Where-Object { $_['kind'] -ceq 'coordinator' })
    $run = Get-SfDeciderRun -Question $Question -Issue $issue -Comments @($comments.All) -TrustedSources @($settings.trustedSources) -Owners ([string[]]@($settings.owners)) -CoordinatorSources $sources -Now (Get-SfCoordinatorClock)
    [pscustomobject]@{ Run = $run; Issue = $issue; Settings = $settings }
}

function Read-SfDeciderInput {
    <#
        The data for the model (New-SfDeciderInput) of a run that answers. The
        item file comes from the default branch. A failed read of it gives the
        rule $null, which it never reads as "no item file".
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][object]$Read)
    $itemFile = $null
    $path = $Read.Run.ItemPath
    if ($path) {
        try {
            $file = Get-SfMergeProofFile -Repository $Repository -FilePath $path -Ref (Read-SfCoordinatorDefaultBranch -Repository $Repository)
            $itemFile = @{ path = $path; found = [bool]$file['found']; text = $file['text'] }
        }
        catch { $itemFile = $null }
    }
    New-SfDeciderInput -Issue $Read.Issue -Item $Read.Run.Item -ItemFile $itemFile -Settings $Read.Settings
}
