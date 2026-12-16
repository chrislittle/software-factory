# SF-RUN-JOB-ISOLATION-1: one job that throws does not end the coordinator run for the jobs after it

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 6). Kind: code.

> **Open board** | Stage 1: pieces | 69 | **SF-RUN-JOB-ISOLATION-1** | **One job that throws ends the coordinator run, so the jobs after it do not move in that run** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 6) found
these lines in `main` at c2fc9f2:

- `Invoke-SfCoordinatorRun.ps1:167-173` steps each job with no try for
  that job.
- The catch-all in `CoordinatorRun.ps1:853-858` calls a stop path
  (`CoordinatorRun.ps1:630-647`) that has no try of its own.

So one job whose step throws ends the run. The jobs after it in the list do
not move in that run. If the same job throws in each run, the jobs after it
never move, and nothing tells the owner.

## What to do

- Step each job in its own try. A job that throws gets an unknown state
  that the app shows as Not known, with the reason, and the run goes on to
  the next job.
- Give the stop path its own try, so a throw there does not hide the first
  error.

## What it must prove

- A unit test: with three jobs, the second throws; the first and the third
  still move in that run, and the second records the error.
- A unit test: the stop path throws; the run still ends with a record that
  names both errors.
- A kill-resume test (hard rule 3): the run stops after the failed job and
  runs again; each job ends in one correct state.
- Mutation checks: remove the try for each job, and remove the try of the
  stop path; a test fails for each.
