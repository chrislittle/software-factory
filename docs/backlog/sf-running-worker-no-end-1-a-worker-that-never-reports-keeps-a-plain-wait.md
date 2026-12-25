# SF-RUNNING-WORKER-NO-END-1: a worker that stays running forever keeps the job in a plain wait with no end

**OPEN.** In work on branch fix/sf-running-worker-no-end-1-each-wait-ends. Filed 2026-11-30 by the review of SF-SECURITY-PASS-STALL-1 (it was there before that branch). Kind: code.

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

## Progress (2026-12-24, not finished)

**What changed.** No product code. The trace showed that
SF-WORKER-TIME-LIMIT-1 already ends each path of this item, through its one
helper. This item adds the missing proof, and two bullets in design section 5
(A worker past its time limit): the wait "A worker runs for this job.", and
which run sees a silent worker. No refusal of the guard changed, and no class
in `Get-SfGuardRefusalRows` changed.

**The paths.**

- Building, the builder: past the limit, the job waits for the owner.
- Review, the reviewer and the security reviewer: the same.
- CI, the security reviewer: past the limit it no longer runs, so the guard's
  refusal "no security pass is on record" needs the owner.
- "A worker runs for this job." at Building, Review and CI, and at the test
  record step: a reviewer past its limit no longer holds the next worker, and
  that worker starts once. A builder past its limit gives the job to the
  owner.

**Tests.** `Coordinator.Tests.ps1`: 44 tests through whole coordinator runs
with the real reader, step table and guard. The merge proof document is a
test document. Each of the four owner paths runs with both lock choices: at
the limit, one minute past it, with a start record that has no time, and
stopped before each write. `StepTable.Tests.ps1`: 3 tests for the test record
step, because a run does not reach that send back yet
(SF-GUARD-SCRIPTS-LOOP-1).

**A named exception.** At CI, a run that stops after the owner flag and before
the status loses the guard's reason (SF-OWNER-WAIT-REASON-1). The kill and
resume test names it. The branch that closes that item must remove the
exception.

**Mutation checks.** 22 applied, 22 caught: 8 in the helper and the reader (the
limit left out for all workers and for each kind, the compare turned off and
moved by one step, a missing time read as inside and as past), 12 in the step
table (each path's use of the limit and of Not known), and 2 in the class of
the security pass refusal (always, and never).

**Not done.** The full suite did not finish: it was stopped. The branch does
not hold the fix round of SF-WORKER-TIME-LIMIT-1 or the newest main (a
conflict in `Get-SfNextStep.ps1`, which that branch resolves).

**Next step.** Merge the base branch after its fix round. Correct the reasons
that the new tests compare, because that round changes the words. Run the
mutation checks and the full suite again. Then close this item.

**New items.** SF-LATE-WORKER-NO-RUN-1 (on the GitHub Actions host no run comes
for a silent worker) and SF-MERGE-RUN-LIMIT-1 (a merge workflow run that never
ends). SF-CI-NO-RESULT-LIMIT-1, SF-TEST-RECORD-RUN-LIMIT-1 and
SF-DECIDER-NO-ANSWER-RUN-1 hold the other waits that were found.
