function Test-SfDeciderJobStart {
    <#
    .SYNOPSIS
        The first step of each job of the decider workflow: refuses a run that
        is not on the head of the default branch.
    .DESCRIPTION
        The decider workflow (.github/workflows/factory-decider.yml, design
        section 5, The two jobs of the decider workflow) runs this step before
        it starts the model, and again before it makes a token of the decider
        GitHub App. A run that this step refuses starts no model and makes no
        token.

        The step reads the default branch and its head commit fresh from
        GitHub, with GITHUB_TOKEN (contents: read). The rule is
        Get-SfDeciderJobStartDecision. A bad input is refused before any read.
        A read that fails is Not known, and Not known refuses (CLAUDE.md hard
        rule 13).

        Returns Allowed and Lines. It writes nothing.
    .PARAMETER RunCommit
        GITHUB_SHA of the run.
    .PARAMETER RunRef
        GITHUB_REF of the run.
    .PARAMETER Job
        The input job of the dispatch, as text.
    .PARAMETER Question
        The input question of the dispatch, as text.
    .PARAMETER AppId
        The variable FACTORY_DECIDER_APP_ID of the environment.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter()][AllowEmptyString()][string]$RunCommit,
        [Parameter()][AllowEmptyString()][string]$RunRef,
        [Parameter()][AllowEmptyString()][string]$Job,
        [Parameter()][AllowEmptyString()][string]$Question,
        [Parameter()][AllowEmptyString()][string]$AppId
    )
    $branch = $null
    $head = $null
    # An input that is refused needs no read. The decision refuses it again,
    # by the same rule.
    if (-not (Get-SfDeciderJobInputProblem -Job $Job -Question $Question)) {
        try {
            $branch = Read-SfCoordinatorDefaultBranch -Repository $Repository
            $head = Read-SfCoordinatorBranchHead -Repository $Repository -Branch $branch
        }
        catch {
            $branch = $null
            $head = $null
        }
    }
    Get-SfDeciderJobStartDecision -RunCommit $RunCommit -RunRef $RunRef -DefaultBranch $branch -DefaultHead $head -Job $Job -Question $Question -AppId $AppId
}
