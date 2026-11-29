# SF-PAUSE-WORKERS-1: the coordinator reads the pause before it starts a worker

**DONE 2026-11-29.** PR: feat/sf-pause-workers-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PAUSE-WORKERS-1** | 2026-11-29. **A paused factory starts no worker, and a pause that is Not known makes the job wait for the owner** |

## What it is

Design sections 4 and 14.2 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Only
the merge proof and the guard read `factory:paused` today. This item makes
the coordinator read the pause from the control issue before any worker
start, by the owner-only rule of design section 4
(`src/SoftwareFactory/Private/mergeproof/MergeProofOwnerFields.ps1`). One
rule, one function: the coordinator calls the same function as the merge
proof.

- Pause true: no worker starts, and the job keeps its state.
- Pause Not known: nothing starts, and the rule of SF-READ-WAIT-1 applies.
- A worker that already runs is not stopped.

It needs SF-COORDINATOR-1 merged first.

## What it must prove

- Pester tests: a pause set by an owner starts no builder and no reviewer; a
  pause label set through a GitHub App (Not known) starts nothing; no pause
  starts the worker.
- A kill-resume test: a run stopped after the pause read and run again
  starts no worker while the pause is on.
- A mutation that skips the pause read fails a test, and so does one that
  reads Not known as false.
- In `factory-sandbox`, with the pause on, a ready job stays at Ready
  through one coordinator run (SF-FLOWS-1, the pause flow).

## Done (2026-11-29)

Built in one branch with SF-READ-WAIT-1, which the pause needs for a pause
read that fails.

**What changed.**

- `Read-SfCoordinatorPause` (`CoordinatorRun.ps1`) reads the labels and every
  page of the issue events of the control issue with the merge proof's own
  boundary call (`Get-SfMergeProofList`), and gives the pause by
  `Get-SfControlLabelState`, the function the merge proof calls. No second
  reader. The run reads it before every step of a job at Ready, Building,
  Review or CI. `Invoke-SfCoordinatorRun` puts the control issue and the
  owners of the settings file into the run's context.
- The step table takes a new input, `paused`. The rule is in one place,
  `Build-SfNextStepResult`, which every step that starts a worker passes
  through. A pause that is true makes the step a wait: no label, no worker,
  and the job keeps its state. The status comment says "The factory is
  paused. The coordinator starts no worker." Any other value (Not known: a
  label set through a GitHub App or by another account, or no control issue
  in the settings) makes the job wait for the owner. A worker that already
  runs is not stopped. A step that starts no worker still moves; the guard
  reads the pause again before a merge.
- A failed read of the pause is a failed read of the job (SF-READ-WAIT-1).
- `docs/design.md` sections 5 and 14.2 say how it is built.

**Tests.** `tests/unit/StepTable.Tests.ps1`: each step that starts a worker
(the builder at Ready, the reviewers at Building and Review, back to the
builder from Review and from CI) starts its worker with the pause off, and
waits with no label and its state kept with the pause on; Not known waits
for the owner; a value that is not a boolean, and a document with no pause,
start nothing; Review to CI still moves while paused.
`tests/unit/Coordinator.Tests.ps1`: a pause an owner set starts no builder; a
pause set through a GitHub App, and one removed by another account, are Not
known; one an owner set and removed starts the builder; the reads are the
control issue's labels and every page of its events, before the start; the
pause comes from `Get-SfControlLabelState` with the owners of the settings
file; a failed pause read counts as a failed read; no control issue is Not
known. Kill-resume: a run stopped before each of its writes with the pause
on (a stop at write 2 is right after the pause read) starts no worker in 3
later runs, and after the owner removes the pause the builder starts once.

**Mutation checks.** 7 applied, 7 caught (each run with a time limit, the
file restored in a `finally`, `git status` clean after):

- the pause read skipped (read as false): caught, 8 tests;
- Not known read as false in the step table: caught, 3;
- the pause rule removed: caught, 8;
- a pause that is true read as Not known: caught, 5;
- a failed pause read not counted as a failed read: caught, 1;
- the wrong label read (`factory:release-stop`): caught, 8;
- no pause read at Ready: caught, 44.

**Left.** The sandbox run (a ready job stays at Ready through one coordinator
run with the pause on) belongs to the pause flow of SF-FLOWS-1, which is
still open.
