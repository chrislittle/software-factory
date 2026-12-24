# SF-WORKER-TIME-LIMIT-1: each work type has a time limit, and a worker past it reads as failed

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code and schema.

> **Open board** | Open work | 74 | **SF-WORKER-TIME-LIMIT-1** | **A worker that never ends keeps its job waiting with no end and no reason** |

## What it is

Design sections 7 and 14.3 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Each
entry in the work-type registry gets a time limit for one worker run. The
time starts at the worker's start record (SF-COORDINATOR-1). A worker past
the limit reads as failed, and the step table handles it as a failed worker.

- The `work-types` schema gets the field, with its `schemaVersion` bump and
  an entry in `docs/schema-changes.md` (CLAUDE.md hard rule 1). Look at the
  version in the other open branches first: the bootstrap's branch also
  changes this schema today (`not-built`, design section 14.7).
- The step table gets an answer for a failed worker if it has none: this
  item says in `docs/design.md` section 5 what the job does then.

## What it must prove

- Pester tests: a worker inside its limit is a plain wait; a worker one
  minute past it reads as failed; a start record with no time is Not known,
  never a pass.
- A test data pair that can disagree: two jobs with different start times
  against one clock.
- A mutation of the compare (past to not past) fails a test.
- The schema sample and the contract test read the new field.

## Note from SF-WORKER-START-PC-1 (2026-12-05)

The PC command (`Invoke-SfPcWorkerRun`) does not stop a PC worker at a time
limit. It stops a worker only on `factory:stopped`. When this item gives a
work type its time limit, the PC command must also run the stop script of
a PC worker past that limit, and then write the end record `failed`. A
test and a mutation check for it.

## Note from SF-PC-WORKER-FOLDER-MOVE-1 (2026-12-24)

The PC command does not run the stop script for a worker whose folder it
cannot find on the PC, and it writes no end record: the worker is Not known
and can still run. Only the time limit ends that wait without the owner.
Past the limit, the step table reads the worker as failed from its start
record, also when the PC command cannot stop it. A test for that case, and
a test that the line of the PC command still says that the worker can push.
