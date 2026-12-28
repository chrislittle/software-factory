# One rule for each workflow of the factory that uses the key of a GitHub App:
# the run is on the head of the default branch now (design section 5, The merge
# identity, and The two jobs of the decider workflow). The merge workflow and
# the decider workflow ask it before the step that makes a token. Pure: no
# call leaves the process.

function Get-SfRunHeadProblem {
    <#
        The sentences that refuse a run that is not on the head of the default
        branch, or an empty list when it is. -RunCommit and -RunRef are
        GITHUB_SHA and GITHUB_REF of the run. -DefaultBranch and -DefaultHead
        were read from GitHub at the start of the job; empty when the read
        failed, and then the answer is Not known (CLAUDE.md hard rule 13).
        -Name is the job in the owner's words, such as "merge job".

        A re-run keeps GITHUB_SHA and GITHUB_REF of its first run (GitHub,
        Re-running workflows and jobs, read 2026-12-05), so a re-run of an old
        run is refused, and so is a run that waited while main moved.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RunCommit,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$RunRef,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$DefaultBranch,
        [Parameter()][AllowNull()][AllowEmptyString()][string]$DefaultHead,
        [Parameter(Mandatory)][string]$Name
    )
    if (-not $DefaultBranch -or $DefaultHead -cnotmatch '^[0-9a-f]{40}$') {
        return "Not known: the $Name could not read the head of the default branch."
    }
    if ($RunRef -cne "refs/heads/$DefaultBranch") { return "The run is on the ref '$RunRef', not on the branch $DefaultBranch." }
    if ($RunCommit -cne $DefaultHead) {
        "The run is on commit $RunCommit. The head of $DefaultBranch is commit $DefaultHead."
        "A re-run keeps the commit of its first run. The $Name runs only on the head of $DefaultBranch."
    }
}
