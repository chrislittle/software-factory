# SF-MERGE-RUN-LIMIT-1: a merge workflow run that never ends holds the job at CI with no limit

**OPEN.** Filed 2026-12-24 by SF-RUNNING-WORKER-NO-END-1 (it was there before that branch). Kind: code.

> **Open board** | Open work | 151 | **SF-MERGE-RUN-LIMIT-1** | **A merge workflow run that never ends holds the job at CI with no time limit** |

## What is wrong

Design section 5, The merge identity. While a run of the merge workflow for
the commit is not completed, the ask answers wait (`Get-SfMergeRunAsk`). The
coordinator then sends no second dispatch, and the job stays at CI with no
`factory:needs-owner` label. The wait has no time limit in the factory. It
also ends when main moves, because the ask reads only the runs on the head of
main. While main is quiet, a run that stays queued or never ends holds the job, and Your actions does not show
it.

Not verified: how long GitHub keeps such a run before it ends it.

SF-TEST-RECORD-RUN-LIMIT-1 is the same gap for the test record run. The time
limit of a work type does not count here: the merge workflow has no start
record.

## What it must prove

- A test with a merge run inside the limit: the job stays in a plain wait,
  and no second dispatch goes out.
- A test with a merge run one minute past the limit: the job waits for the
  owner, with a reason that names the run. No second dispatch goes out.
- A run with no time that can be read is Not known, and the job waits for the
  owner.
- A mutation of the compare makes a test fail.
