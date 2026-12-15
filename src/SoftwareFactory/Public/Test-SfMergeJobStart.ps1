function Test-SfMergeJobStart {
    <#
    .SYNOPSIS
        The first step of the merge job: refuses a run that is not on the
        head of the default branch, before the token step.
    .DESCRIPTION
        The merge workflow (.github/workflows/factory-merge.yml, design
        section 5, The merge identity) runs this step before it makes a token
        of the merge GitHub App. A run that this step refuses makes no token.

        The step reads the default branch and its head commit fresh from
        GitHub, with GITHUB_TOKEN (contents: read). The rule is
        Get-SfMergeJobStartDecision. A bad input is refused before any read.
        A read that fails is Not known, and Not known makes no token
        (CLAUDE.md hard rule 13).

        Returns Allowed and Lines. It writes nothing.
    .PARAMETER RunCommit
        GITHUB_SHA of the run.
    .PARAMETER RunRef
        GITHUB_REF of the run.
    .PARAMETER Job
        The input job of the dispatch, as text.
    .PARAMETER PullRequest
        The input pull-request of the dispatch, as text.
    .PARAMETER Commit
        The input commit of the dispatch, as text.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter()][AllowEmptyString()][string]$RunCommit,
        [Parameter()][AllowEmptyString()][string]$RunRef,
        [Parameter()][AllowEmptyString()][string]$Job,
        [Parameter()][AllowEmptyString()][string]$PullRequest,
        [Parameter()][AllowEmptyString()][string]$Commit
    )
    # An input that is refused needs no read. The decision refuses it again,
    # by the same rule, so the refusal has one wording.
    $readFirst = -not (Get-SfMergeJobInputProblem -Job $Job -PullRequest $PullRequest -Commit $Commit)
    $branch = $null
    $head = $null
    if ($readFirst) {
        try {
            $branch = Read-SfCoordinatorDefaultBranch -Repository $Repository
            if ($branch) { $head = Read-SfCoordinatorBranchHead -Repository $Repository -Branch $branch }
        }
        catch {
            $branch = $null
            $head = $null
        }
    }
    Get-SfMergeJobStartDecision -RunCommit $RunCommit -RunRef $RunRef -DefaultBranch $branch -DefaultHead $head -Job $Job -PullRequest $PullRequest -Commit $Commit
}
