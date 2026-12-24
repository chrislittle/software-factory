# SF-LABEL-REPAIR-PARTIAL-1: a run that stops between two label removals leaves a job that only the owner can start again

**OPEN.** Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1 (review round 2). Kind: code.

> **Open board** | Open work | 144 | **SF-LABEL-REPAIR-PARTIAL-1** | **A run that stops between two label removals leaves two round labels, and no later run repairs them** |

## What is wrong

A step that sends a job back to the builder changes two labels: the state and
the round. `Set-SfCoordinatorLabels` adds the new labels in one call. Then it
removes the old labels one by one, the state label first.

A run can stop after `factory:review` is removed and before `round:1` is
removed. The job then has one state label (`factory:building`) and two round
labels (`round:1` and `round:2`). `Get-SfLabelRepair` returns early unless
the job has exactly two state labels, so it repairs nothing. The step table
reads two round labels as Not known, and the job waits for the owner. The
same can occur at each step that changes the state and the round: Review to
Building, and CI to Building.

No worker starts two times, and no merge opens. But a step that is stopped
must end in one correct state with no help (CLAUDE.md hard rule 3).

This was on main before SF-OWNER-LABEL-RULE-1. That rule does not see it: the
coordinator made both label events, so both labels count.

## What it must prove

- A kill-resume Pester test in `tests/unit/Coordinator.Tests.ps1`: for each
  step that removes more than one label, a run is stopped after each single
  `DELETE`. After the next runs, the job has one state label and one round
  label (the new ones), one status comment, and one worker start.
- A test that two round labels with no stopped step still wait for the owner:
  a round that is not the round of the status comment and the next one.
- A mutation check of each new rule of the repair.
