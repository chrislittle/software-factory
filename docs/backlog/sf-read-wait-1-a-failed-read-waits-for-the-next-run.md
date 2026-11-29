# SF-READ-WAIT-1: a failed read makes the job wait for the next run, and the owner only after 3 runs

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: design and code.

> **Open board** | Open work | 72 | **SF-READ-WAIT-1** | **A short GitHub outage asks the owner about every job it touched** |

## What it is

Design section 14.1 (decided 2026-11-29 from SF-ARCH-REVIEW-1). A read that
fails after its retries (SF-RETRY-1) gives Not known. The job then waits for
the next run with no owner flag. If a read for one job fails in 3 runs in a
row, the job waits for the owner, with the read that failed as the reason.
One good read starts the count again.

The count lives on GitHub (design rule 4). This item decides where, in
`docs/design.md` first: for example a field of the status comment (then a
`job-status` schema change with its `schemaVersion` bump), or the lock
issue's release comment. SF-LOCK-UNKNOWN-1 is the same rule for the lock
read; build both on one counter if it fits.

## What it must prove

- Pester tests: one failed read leaves the job with no owner flag; 3 runs in
  a row with a failed read set the flag with the read's name in the reason;
  a good read between them starts the count again.
- A kill-resume test: a run stopped after the count write and run again
  counts the run once.
- A mutation of the limit (3 to 2, and 3 to 4) fails a test each way.
- A mutation that treats the failed read as a pass fails a test (CLAUDE.md
  hard rule 13).
