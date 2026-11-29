# SF-LOCK-UNKNOWN-1: a lock read that keeps failing reaches the owner

**OPEN.** Filed 2026-11-29 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Stage 1: pieces | 29 | **SF-LOCK-UNKNOWN-1** | **If the lock cannot be read, the job does nothing and the owner sees no Not known** |

## What it is

When the coordinator cannot read the lock for a job, the step table does
nothing for that job (SF-STEP-TABLE-1). It does not even add the needs-owner
label, because a run that does not hold the lock must not write. That is
right for one run. If the lock read keeps failing, however, the job never
moves, and the owner sees nothing that says "Not known".

The coordinator (SF-COORDINATOR-1), not the step table, sees each lock read.
It reports a lock read that keeps failing, for example in the factory's
Problems list or Activity in the app.

## What it must prove

- A Pester test: after a set number of failed lock reads for one job, the
  coordinator reports "Lock: Not known" with what could not be read.
- One failed lock read reports nothing, and the next run tries again.
- The report says what was measured, never a pass or a fail.
