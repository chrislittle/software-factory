# SF-LATE-WORKER-NO-RUN-1: on the GitHub Actions host, no run sees that a worker is past its time limit

**OPEN.** Filed 2026-12-24 by SF-RUNNING-WORKER-NO-END-1. Kind: design and code.

> **Open board** | Open work | 150 | **SF-LATE-WORKER-NO-RUN-1** | **On the GitHub Actions host, a job whose worker is silent stays in a plain wait until something else starts a run** |

## What is wrong

Design section 5, A worker past its time limit. A coordinator run that reads
a worker past its limit makes the job wait for the owner. But a run must
come first.

On the GitHub Actions host, a run starts from an event, a finished CI run or
a dispatch. The bootstrap writes no schedule (design section 14.5). A worker
that stopped and wrote nothing makes no event. If nothing else happens in the
target, the status comment keeps "The reviewer runs on the head commit." with
no end, and Your actions does not show the job.

For a worker on the PC, the command on the PC writes the end record `failed`,
and that comment starts a run. It does so only while the command runs. No
part does it for a worker in the cloud.

On the cloud scheduled task host, the hourly run sees it.

SF-DECIDER-NO-ANSWER-RUN-1 is the same gap for the decider. One answer can
close both.

Two waits at Ready also need a run that no event of the job starts: "No
builder of this work type has room.", and a work type that is off or not
built. On the GitHub Actions host they end at the next run with no issue, for
example after a CI run of the target. Not verified in the sandbox.

A third wait has the same gap (SF-CI-AFTER-REVIEW-1). A job at Review whose
review is complete waits 15 minutes for the session of the last reviewer to
open the pull request. When that session stopped, no event comes after the 15
minutes. The status comment holds the steps for the owner, but Your actions
does not show the job. The note of the job panel in the control panel also says
nothing about it: "The coordinator does the next step when it runs."

The same item has a fourth case. A session opened the pull request and stopped
before its note, and the pull request has a merge conflict. GitHub then runs no
CI, so no event starts a run. A second run of the command writes the note, but
no part starts that second run.

## What to build

Decide in the design first. SF-DECIDER-NO-ANSWER-RUN-1 lists a schedule in the
coordinator workflow as one choice. A schedule uses GitHub Actions minutes, so
its hours are a choice of the owner (SF-ACTIONS-SPEND-1). The owner can
already add the schedule by hand: design section 14.5 gives the lines. So the
gap is the default only.

## What it must prove

- Design section 14.5 first: which run sees a silent worker, with the source
  of each GitHub fact.
- A test of the chosen part: a worker past its limit, with no event on the
  job, leads to a run that makes the job wait for the owner.
- A mutation that removes the chosen part makes that test fail.
- A sandbox run where a worker writes no end record: the job waits for the
  owner with no act of a person.
