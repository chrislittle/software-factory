# SF-OWNER-WAIT-REASON-1: a run stopped before the status write at the guard step loses the guard's reason

**DONE 2026-12-24.** PR: fix/sf-owner-wait-reason-1-the-guard-reason-stays. Filed 2026-11-29 by SF-STEP-INPUT-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-OWNER-WAIT-REASON-1** | 2026-12-24. **After a stop at the guard step, the next run for the job writes the guard's reason to the status comment** |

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

## Done (2026-12-24)

- **The step table** (`Get-SfNextStep`, the branch of a job with
  `factory:needs-owner`). When the status comment does not show the wait and
  the reason needs the guard, the step gives back `ask-guard` only. The
  coordinator already asks the guard for that action and runs the step table
  again, before the claim and after it. So `CoordinatorRun.ps1` did not
  change.
- **The flag's own refusal.** The guard refuses each job with the label. The
  step table leaves out that one refusal, by its check, outcome and exact text
  (`Test-SfGuardRefusalIsOwnerFlag`). The guard did not change. With no other
  reason that needs the owner, the status comment says "The job waits for the
  owner." and does not name the guard.
- **Nothing moves while the label is on.** The branch gives a status write
  only, also when the guard allows, or when its answer would start a builder,
  a test record run or a merge run. The label is never removed.
- **Not again and again.** After the status shows the wait, no run asks the
  guard for the job. A stale head writes nothing, and the next run asks again.
  A guard that cannot be asked stops the step, and the status says so.
- **After the guard's answer the branch asks for no scripts.** The scripts
  step drops the guard's decision (SF-GUARD-SCRIPTS-LOOP-1), so the run would
  go to its step limit. That item is not part of this one.
- `docs/design.md` section 5: A wait whose reason needs the guard.

Tests: the kill-resume tests of the flow from Building to CI, with the lock
and with no lock, and those of SF-SECURITY-PASS-STALL-1 in
`Coordinator.Tests.ps1` and `StepTable.Tests.ps1`, have no named exception
now. New tests, in the same two files: the flag set by hand, an allow for four
values of who makes the merge call, a decision for another commit, a head or
labels that the guard could not read, a failed test record, a decision of
another shape, a stale head, a guard that cannot be asked, and no second
question after the status shows the wait.

Mutation checks: 14 applied, 14 caught: no question to the guard; a question
again when only the flag is refused; every action of the question kept; the
flag's refusal not left out; a refuse with no reason passed on; a decision for
another commit used; the scripts asked after the guard's answer; the shape not
checked; the decision word not checked; the outcome and text of the flag's
refusal not compared; the text alone not compared; the decision changed in
place; every action done with the flag on; the guard asked again when the
status shows the wait.

Left out, as an item of its own: SF-OWNER-WAIT-ALLOW-1 (a wait after an allow,
and a missing script after a failed test record). On the GitHub Actions host
no run comes for such a job until an event (SF-OWNER-FLAG-NO-RUN-1, open
before).
