# SF-TEST-RECORD-RUN-LIMIT-1: a test record run that never finishes holds the job at CI with no limit

**OPEN.** Filed 2026-12-05 by SF-TEST-RECORD-WRITER-1 (review finding). Kind: code.

> **Open board** | Stage 1: pieces | 38 | **SF-TEST-RECORD-RUN-LIMIT-1** | **A test record run that never finishes holds the job at CI with no time limit** |

## What is wrong

Design section 5, The test record step. When the test record run for the
head commit is queued or in progress, the coordinator returns, and the job
waits (`CoordinatorRun.ps1`, the `ask-test-run` case). The wait has no time
limit. A run that stays queued (no runner) or never ends holds the job at CI,
and the owner sees no reason.

## What to build

- A time limit for the wait, from the time the run was made (its
  `created_at` on GitHub). The limit is a value in the settings file or a
  fixed value that the design names.
- Past the limit, the job waits for the owner with a reason that names the
  run and says what to do: cancel it, or push a new commit.
- The time is checked against the clock of the coordinator run, never as a
  length alone (review-traps).

## What it must prove

- A test with a run in progress that is younger than the limit: the job
  waits, and no reason is written.
- A test with a run in progress that is older than the limit: the job waits
  for the owner, with the reason.
- A test with a queued run older than the limit: the same.
- One mutation for each rule, each caught.
