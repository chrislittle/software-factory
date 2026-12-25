# SF-CI-NO-RESULT-LIMIT-1: a pull request with no CI result waits with no end

**OPEN.** Filed 2026-12-24 by SF-WORKER-TIME-LIMIT-1 (it was there before that branch). Kind: code and design.

> **Open board** | Open work | 76 | **SF-CI-NO-RESULT-LIMIT-1** | **A pull request whose CI never starts or never ends keeps its job in a plain wait at CI** |

## What is wrong

At CI with main merged in, the step table answers "CI result: no result yet
on the head commit." or "CI runs on the head commit." (`Get-SfNextStep`).
Both are plain waits with no end. When the CI of the target never starts, or
a run never ends, Your actions does not show the job. Design section 14.3
said that SF-WORKER-TIME-LIMIT-1 ends this wait. It does not: CI has no start
record and no work type, so no time limit of the registry counts for it.

## What to decide

- The time that the wait starts at, from GitHub's own data, for example the
  time of the pull request's head commit in the list of runs.
- The limit, and where it is held.

## What it must prove

- A pull request past the limit with no `CI result` makes the job wait for
  the owner, with the reason. One inside the limit is a plain wait.
- A time that is missing or cannot be read is Not known, and the job waits
  for the owner.
- A mutation of the compare makes a test fail.
