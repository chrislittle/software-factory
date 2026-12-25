# SF-RUNNING-WORKER-NO-END-1: a worker that stays running forever keeps the job in a plain wait with no end

**OPEN.** Filed 2026-11-30 by the review of SF-SECURITY-PASS-STALL-1 (it was there before that branch). Kind: code.

> **Open board** | Stage 1: pieces | 50 | **SF-RUNNING-WORKER-NO-END-1** | **A worker that stopped and never reported keeps its job in a plain wait in Review and at CI** |

## What is wrong

The step table reads a worker as running from its start record until an end
record comes (`Get-SfNextStep`). A worker that stopped and never wrote its
end record stays `running` forever. Each path that waits on a running worker
then waits with no end and no owner flag, and Your actions does not show the
job:

- Review: "The reviewer runs on the head commit." (and the security
  reviewer), while no verdict comes.
- CI, the class of SF-SECURITY-PASS-STALL-1: "no security pass is on record"
  clears by itself while a security reviewer runs on the head commit. A
  security reviewer that never ends keeps that refusal a plain wait.
- Building: "The builder runs for round <n> of 3."

SF-WORKER-TIME-LIMIT-1 decides the general rule (design section 14.3): a
worker past the time limit of its work type reads as failed. This item makes
sure that each of these paths uses it, so the wait ends.

## Note from SF-WORKER-TIME-LIMIT-1 (2026-12-24)

The general rule is built (design section 5, A worker past its time limit).
One shared helper holds it: `Get-SfWorkerTimeLimitState` and
`Add-SfWorkerTimeLimit` (`src/SoftwareFactory/Private/workers/WorkerTimeLimit.ps1`).
The job reader (`ConvertTo-SfCoordinatorJob`) puts it on every worker, so the
step table gets a worker past its limit as `failed` with `pastLimit`, and one
whose time is Not known as `not-known`. Left for this item: the proof of each
path below through a whole coordinator run, mainly the security reviewer at
CI with the guard's refusal, which no test of that branch runs.

## What it must prove

- When SF-WORKER-TIME-LIMIT-1 is built: a test for each path above, with a
  worker one minute past its limit, that makes the job wait for the owner
  (Review and Building: the worker stopped; CI: the security pass refusal
  needs the owner), and a test inside the limit that stays a plain wait.
- A start record with no time is Not known, and the job waits for the owner.
- A mutation of each path's use of the limit makes a test fail.
