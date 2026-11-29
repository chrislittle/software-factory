# SF-OWNER-WAIT-REASON-1: a run stopped before the status write at the guard step loses the guard's reason

**OPEN.** Filed 2026-11-29 by SF-STEP-INPUT-1. Kind: code.

> **Open board** | Open work | 92 | **SF-OWNER-WAIT-REASON-1** | **After a stop at the guard step, the owner reads "The job waits for the owner." in place of the guard's reason** |

## What it is

Found by the kill-resume test of SF-STEP-INPUT-1 (`Coordinator.Tests.ps1`,
kill and resume from Building to CI). At CI the coordinator asks the guard.
A refusal with a check the guard could not read makes the job wait for the
owner: the run adds `factory:needs-owner`, then writes the status comment
with the guard's reason.

If the run stops after the label and before the status write, the next run
sees the label with a status comment that does not show the wait. The step
table then works out the reason without the label (design section 5, Waits
for the owner). That inner answer is "ask the guard", not an owner wait,
because the step table never runs the guard itself. So the status comment
says "The job waits for the owner." The job state, the labels and the
workers are right; only the reason is lost. The test holds this gap as a
named exception at that stop point.

## What it must prove

- The kill-resume test of the flow from Building to CI has no exception: a
  stop before the status write at the guard step ends with the guard's
  reason in the status comment.
- A mutation that drops the fix makes that test fail.
