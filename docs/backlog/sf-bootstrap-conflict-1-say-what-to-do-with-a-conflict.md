# SF-BOOTSTRAP-CONFLICT-1: the bootstrap says what to do when its pull request has a conflict

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-BASE-RACE-1. Kind: code.

> **Open board** | Open work | 46 | **SF-BOOTSTRAP-CONFLICT-1** | **The bootstrap asks the owner to merge its pull request, also when a conflict stops the merge** |

## What is wrong

The bootstrap pull request can have a conflict with the default branch. A
push during the run can cause it (SF-BOOTSTRAP-BASE-RACE-1), and so can a
push while the pull request is open. A second run then still says "Merge the
bootstrap pull request #N". The owner cannot do that, and no line says what
to do: close the pull request, delete the branch `factory/bootstrap`, and run
the bootstrap again.

`Read-SfBootstrapTarget` does not read whether the pull request can merge.

## What it must prove

- When GitHub says that the open bootstrap pull request has a conflict, Your
  actions gives the three steps in place of the merge line (test).
- When GitHub gives no answer yet, the line says Not known, and never says
  that there is no conflict (test).
- The field that says it is named with its documentation page and the date it
  was read.
