# SF-RUNNING-WORKER-NO-END-1: a worker that stays running forever keeps the job in a plain wait with no end

**DONE 2026-12-25.** PR: fix/sf-running-worker-no-end-1-each-wait-ends. Filed 2026-11-30 by the review of SF-SECURITY-PASS-STALL-1 (it was there before that branch). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RUNNING-WORKER-NO-END-1** | 2026-12-25. **A job whose worker stopped and never reported waits for the owner after the time limit: proven at Building, Review and CI** |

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

## Done (2026-12-25)

**What changed.** No product code. SF-WORKER-TIME-LIMIT-1 already ends each
path of this item, through its one helper. This item adds the missing proof,
and three bullets in design section 5 (A worker past its time limit): the wait
"A worker runs for this job.", which run sees a silent worker, and that a
failed read comes first. No refusal of the guard changed, and no class in
`Get-SfGuardRefusalRows` changed.

**The paths.**

- Building, the builder: past the limit, the job waits for the owner.
- Review, the reviewer and the security reviewer: the same.
- CI, the security reviewer: past the limit it no longer runs, so the guard's
  refusal "no security pass is on record" needs the owner.
- "A worker runs for this job." at Building, Review and CI, and at the test
  record step: a reviewer past its limit no longer holds the next worker, and
  that worker starts once. A builder past its limit gives the job to the
  owner.

**Each wait of the step table, and what ends it** (read in the code on
2026-12-25).

| Wait | What ends it |
|---|---|
| The builder, a reviewer or a security reviewer runs; "A worker runs for this job."; the guard's refusal for a missing security pass while its reviewer runs | the time limit of the worker, or its end |
| The decider was asked, or its question is new (To sort) | the answer, or the limit of 30 minutes |
| A read of the job failed | a good read. The reads never make the job wait for the owner. After 2 hours and 3 runs in a row the app shows the job in Problems (SF-READ-WAIT-TIME-1) |
| The count of failed reads cannot be read, so nothing is written | a good read; else no limit: SF-READ-WAIT-UNCOUNTED-1 |
| Another run holds the lock | its release, or the next run after the stale limit. A lock issue that no run can read: SF-LOCK-UNREADABLE-1 |
| At Ready, the work type label names a type that is only off or not built. Or there is no label, and each type that can take the job is only off or not built | the owner sets a type on, or writes or replaces the label. Or a factory version builds the type. This wait has no owner flag, by the design (section 7) |
| No builder of the work type has room (Ready) | another job leaves Building. A late builder keeps its place until the owner acts |
| The factory is paused; a stop until the Release press; an item for a later version | the owner |
| The guard allowed, and the owner makes the merge call | the owner |
| The guard allowed, and the job waits for the merge call (Azure Functions host) | that host, which is not built: SF-FUNCTION-FALLBACK-1 |
| CI has no result yet, or CI runs | the CI run; no limit: SF-CI-NO-RESULT-LIMIT-1 |
| The guard says that a CI run on main, or on the head commit, did not finish | the CI run; no limit: SF-MAIN-CI-LIMIT-1 (new) |
| The test record run is not completed | the run; no limit: SF-TEST-RECORD-RUN-LIMIT-1 |
| The test record says PROVEN after the guard's read | the next run |
| The merge workflow run is not completed | the run; no limit: SF-MERGE-RUN-LIMIT-1 (new) |
| `factory:needs-owner` is on the job ticket | the owner |

The report of denied commands of the PC command is not a wait of a job. Each
of its parts starts no read after 10 seconds. The title rule of
SF-STATUS-NO-ITEM-1 (not merged on 2026-12-25) makes the job wait for the
owner, so it adds no wait without an end.

An end needs a run. On the GitHub Actions host no run is certain
(SF-LATE-WORKER-NO-RUN-1, new; SF-DECIDER-NO-ANSWER-RUN-1;
SF-OWNER-FLAG-NO-RUN-1).

**Tests.** `Coordinator.Tests.ps1`: 52 tests through whole coordinator runs
with the real reader, step table and guard. The merge proof document is a
test document. Each of the four owner paths runs with both lock choices: at
the limit, one minute past it, with a start record that has no time, and
stopped before each write. Each also runs with 2 and with 3 failed reads in a
row: the worker past its limit shows in the first run whose reads all work.
`StepTable.Tests.ps1`: 4 tests, 3 of them for the test record step, because a run does not
reach that send back yet (SF-GUARD-SCRIPTS-LOOP-1).

**After SF-READ-WAIT-TIME-1** (2026-12-25). One line changed: `$ownerAfterThree`
is `$false` in the failed read test, and the table row of a failed read has
the new rule.

**Mutation checks.** 25 applied. 24 were caught at once. One was not: the first
check for a time that is Not known, left out at Building. The worker start
checks it again, so the job still waited. With both checks left out at
Building, the tests failed. A new test in `StepTable.Tests.ps1` (the risk label
is not written first) now catches the first check alone. The list: 8 in the
helper and the reader (the limit left out for all workers and for each kind,
the compare turned off and moved by one step, a missing time read as inside
and as past), 13 in the step table (each path's use of the limit and of Not
known), 2 in the class of the security pass refusal (always, and never), and
2 in the failed read (no stop, and no count).

**New items.** SF-LATE-WORKER-NO-RUN-1, SF-MERGE-RUN-LIMIT-1 and
SF-MAIN-CI-LIMIT-1.

**Not verified.** No sandbox run. How long GitHub keeps a run that never ends
is not known.
