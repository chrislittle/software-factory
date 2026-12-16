# SF-STOP-REASON-KILL-1: a stop cut after its label leaves the job waiting for the owner with no reason

**OPEN.** Filed 2026-12-16 by SF-LOCK-UNKNOWN-1. Kind: code.

> **Open board** | Open work | 92 | **SF-STOP-REASON-KILL-1** | **A run that stops after the needs-owner label and before the status comment leaves no reason** |

## What it is

When the coordinator makes a job wait for the owner, the step table writes
the `factory:needs-owner` label first, then the status comment with the
reason (`Build-SfNextStepResult`). If the run stops between the two writes,
the job has the label and no new reason. The next run reads a job with the
label and a status comment that does not show the wait. The step table then
writes "The job waits for the owner.", or the reason it finds without the
label (`Get-SfNextStep`). The reason of the stop is lost.

The stop for lock notes (SF-LOCK-UNKNOWN-1) does not lose its reason: its
notes stay, so the next run that holds the lock writes the reason again
(`Coordinator.Tests.ps1`, "the run that reports, stopped at its write 5").
Every other stop of the coordinator has the same order and no such count,
so the fix is not special to the lock.

A read wait writes its status comment first for this reason (design section
14.1). Decide in `docs/design.md` first whether every stop writes the status
first, or whether a later run writes a reason that is missing.

## What it must prove

- A kill-resume Pester test: a stop cut after its label write ends, after
  later runs, with the label and a status comment that holds the stop's
  reason.
- A stop whose status write fails still adds the label.
