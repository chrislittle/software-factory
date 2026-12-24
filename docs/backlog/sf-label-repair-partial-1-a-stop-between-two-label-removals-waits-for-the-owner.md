# SF-LABEL-REPAIR-PARTIAL-1: a run that stops between two label removals leaves a job that only the owner can start again

**DONE 2026-12-24.** PR: fix/sf-label-repair-partial-1-a-stop-between-removals-is-repaired. Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1 (review round 2). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-LABEL-REPAIR-PARTIAL-1** | 2026-12-24. **A run that stops between two label removals leaves a job that the next run repairs, with no help from the owner.** |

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

## Done (2026-12-24)

This branch took the item over from the branch of SF-OWNER-LABEL-RULE-1. That
branch filed it, waits for the owner, and is not merged. This branch does not
use its code. The repair fits its rule for round labels: the coordinator
removes the old round after it adds the next one, and never the newest round.

**What changed.**

- `Set-SfCoordinatorLabels` removes a state label last, whatever order the
  caller gives. So the job keeps two state labels until the last removal, and
  the repair that was there covers each stop. The repair removes two labels
  with the same writer, so a stop inside the repair is covered too.
- `Get-SfLabelRepair` also repairs a stop that an older version left: one
  state label, Building, and two round labels. The status comment must show
  Review or CI, and the lower of the two rounds.
- `Get-SfLabelRepair` removes a round label only for a step that takes the
  next round. Before, it also did so for Review to CI, Building to Review and
  Ready to Building, which change no round, and for rounds 3 and 4.
- `docs/design.md` section 5 has the rule: The label repair.

**What was traced.** Two steps remove more than one label: Review to Building
after a FIX FIRST, and CI to Building after a test record. The merge command
removes one label (CI), and its own run finishes a stop there. The merge proof
writer writes no label. The app removes one label, on the control issue. The
start of a worker removes one start label. No other copy of the repair exists.

**Tests** (`tests/unit/Coordinator.Tests.ps1`). For both steps, with
`-Lock comments` and `-Lock none`, from round 1 and from round 2: a stop after
the add and after each `DELETE`; the labels that an older version left; a stop
at each point of the repair; and two round labels with no stopped step. Also a
job that already waits for the owner, and a removal that GitHub refuses. The
pure tests of the repair have ten more mixes that it must leave alone.

**Mutation checks.** 18 applied, 18 caught. The label writer (2): the caller's
order, and the state label first. The proof (2): one state label is not
repaired, and the move is not checked. The step that takes a round (7): any
state, Review only, CI only, any target state, no limit at round 3, a limit at
round 2, and no check of the step at all. The two round labels (3): no count of
two, the round of the status comment not checked, and the next round not
checked. The removal (4): the higher round goes, no round goes, no state goes,
and the state label of the status comment always goes.

**The full suite** on 2026-12-24, with main merged in: 6828 passed, 0 failed, 3
skipped, and all 11 node test files passed.

**Found on the way.** In a run, the step CI to Building after a test record
never happens: the coordinator drops the guard's answer when it reads the
worker scripts. Filed as SF-GUARD-SCRIPTS-LOOP-1. The tests of that step here
give the step table both answers with a mock.
