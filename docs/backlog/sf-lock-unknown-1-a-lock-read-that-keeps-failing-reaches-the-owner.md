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

**A failed read just before the release blocks the job for 30 minutes.**
The winner reads the lock issue again before it posts its release. If that
read fails, the read is Not known, and the run posts no release
(SF-COORDINATOR-1, `CoordinatorRun.ps1`): it cannot know that it still holds
the lock. Its claim then stays. Every other run for that job does nothing
until the claim is stale, 30 minutes after it (`Get-SfCoordinatorLimits`).
The run's one line says "Not known: the coordinator could not read the lock
issue before its release." Nothing tells the owner. Decide, in
`docs/design.md` first, whether such a run posts its release anyway
(first check what that release does to a run that took the claim over), or
whether the wait is reported to the owner.

## What it must prove

- A Pester test: after a set number of failed lock reads for one job, the
  coordinator reports "Lock: Not known" with what could not be read.
- One failed lock read reports nothing, and the next run tries again.
- The report says what was measured, never a pass or a fail.
- A Pester test of the failed read before the release: the job does not
  wait 30 minutes with no word to the owner, by the rule `docs/design.md`
  then holds.
