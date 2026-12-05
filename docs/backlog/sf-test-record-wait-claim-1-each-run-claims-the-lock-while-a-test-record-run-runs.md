# SF-TEST-RECORD-WAIT-CLAIM-1: each coordinator run claims the lock while a test record run runs

**OPEN.** Filed 2026-12-05 by SF-TEST-RECORD-WRITER-1. Kind: code.

> **Open board** | Stage 1: pieces | 36 | **SF-TEST-RECORD-WAIT-CLAIM-1** | **While a test record run runs, each coordinator run posts a claim and a release on the lock issue for the job** |

## What is wrong

Design section 5, The test record step. The step table gives `ask-test-run`
until the test record is on the job ticket. The coordinator learns that the
run is queued or in progress only when it does the action, after the claim.
So each coordinator run in that time posts a claim and a release on the lock
issue, and writes nothing else for the job. A test run can take many
minutes, and each event and each hourly run adds two lock comments.

## What to build

- The run list read before the claim, for a job whose step is
  `ask-test-run`, so a run that is queued or in progress gives a wait with
  no claim (Get-SfCoordinatorClaimNeed), as the guard is asked before the
  claim today.

## What it must prove

- A test that a job whose test record run is queued gets no claim, and a
  job with no run gets a claim and one dispatch.
- A kill-resume test of the ask with the new read: stopped at each point,
  one dispatch for the head commit.
- One mutation for each rule, each caught.