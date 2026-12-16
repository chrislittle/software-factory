# SF-WAKE-LABEL-1: every worker ends with one wake label, and the coordinator removes it

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Open work | 76 | **SF-WAKE-LABEL-1** | **Nothing wakes the coordinator when a worker ends, so each hand-off waits for the hourly run** |

## What it is

Design section 14.4 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Every worker
ends with one label write on its job ticket: `wake:<kind>` (`wake:builder`,
`wake:reviewer`, `wake:security-reviewer`). A `wake:` label is not a
`factory:` label, so the step table and the app never read it as a state.

- The worker's start record (SF-COORDINATOR-1) tells the worker to write the
  label last. Each work type's agent definition says so too.
- The coordinator removes the label in the run it started. A failed remove
  is done by a later run.
- The label is never proof: the run reads the job fresh.
- The remove is itself a label event, so each hand-off starts two runs: the
  one the wake label starts, and one more that the remove starts and that
  finds nothing to do. The spend limit counts both (SF-SPEND-LIMIT-1). This
  item measures the runs for one hand-off and writes the count here.
- The bootstrap makes the `wake:` labels (design section 13, step 4).
- The app's label fixture (`tests/fixtures/job-labels.json`) gets a case
  that shows a `wake:` label beside a state label is not a second state.

## What it must prove

- Pester tests: a run started by a wake label removes it; a job with a wake
  label and no other change gets no step; the label never changes the step
  table's answer.
- The node test and the Pester test both read the fixture case.
- In `factory-sandbox`, a builder's wake label starts a coordinator run in
  less than a minute, measured.
- A mutation that leaves the label in place fails a test.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 8 (should fix): the design keeps two coordinator hosts equal, and neither is proven. The cloud scheduled task waits for the hourly run at three hand-offs; its lock rests on two facts nobody verified (`CoordinatorLock.ps1:18-21`). The review advises to prove the GitHub Actions host first and park the other. A private target must not use included minutes (design line 3590), but the template fixes `ubuntu-latest`. The decision is SF-COORDINATOR-HOST-CHOICE-1.
