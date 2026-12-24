# SF-BOOTSTRAP-CONFLICT-1: the bootstrap says what to do when its pull request has a conflict

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-BASE-RACE-1. Kind: code.

> **Open board** | Open work | 46 | **SF-BOOTSTRAP-CONFLICT-1** | **The bootstrap asks the owner to merge its pull request, also when a conflict stops the merge** |

## What is wrong

A push to the default branch can change the same lines as the bootstrap pull
request, during the run (SF-BOOTSTRAP-BASE-RACE-1) or while the pull request
is open. Not verified: that GitHub then shows a conflict and refuses the merge
(SF-BOOTSTRAP-PIN-SANDBOX-1). A second run still says "Merge the bootstrap
pull request #N". No line says what to do: close the pull request, delete the
branch `factory/bootstrap`, and run the bootstrap again.

A force push during the run has the same answer. The bootstrap's commit still
has the removed commits as ancestors, so a merge commit brings them back into
the default branch. A second run stops there and says "Its commit does not
start from a commit of the default branch". It does not give the three steps.

`Read-SfBootstrapTarget` does not read whether the pull request can merge.

## What it must prove

- When GitHub says that the open bootstrap pull request has a conflict, Your
  actions gives the three steps in place of the merge line (test).
- When the parent of the bootstrap's commit is not in the default branch, the
  bootstrap still stops, and its reasons give the same three steps (test).
- When GitHub gives no answer yet, the line says Not known, and never says
  that there is no conflict (test).
- The field that says it is named with its documentation page and the date it
  was read.
