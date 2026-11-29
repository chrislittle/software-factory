# SF-MERGE-COMMAND-LOCK-1: the merge command takes the coordinator's lock before it writes to a job

**OPEN.** Filed 2026-11-29 by SF-MERGE-COMMAND-1. Kind: code.

> **Open board** | Stage 1: pieces | 28 | **SF-MERGE-COMMAND-LOCK-1** | **The merge command writes the labels and the status comment without the coordinator's lock** |

## What it is

The merge command (`tools/Merge-SfJob.ps1`) writes the labels and the status
comment of a job ticket after its merge call. The coordinator writes the same
two things. The coordinator's lock (design section 5, The lock) keeps two
coordinator runs apart, but the merge command does not ask it: the lock is
built on branch `feat/sf-coordinator-1`, which is not on main yet.

What happens now: a coordinator run at the same moment can write its status
comment ("the job waits for the merge call") after the merge command wrote
Merged. The labels still say Merged, and the coordinator's next run writes the
merge record again (the step table's record-merge step). So the job heals, but
for up to an hour the status comment can say CI for a merged job.

## What it must prove

- When SF-COORDINATOR-1 is on main: the merge command claims the lock for the
  job before its merge call and releases it after its last write, with the
  coordinator's own lock code.
- A Pester test: with the lock held by another run, the merge command makes no
  merge call and no write, and says that another run holds the lock.
- A kill-resume test: a run that stops while it holds the lock leaves a claim
  that the coordinator's stale-claim rule takes over.
