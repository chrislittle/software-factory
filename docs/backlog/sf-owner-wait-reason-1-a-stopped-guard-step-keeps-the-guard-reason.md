# SF-OWNER-WAIT-REASON-1: a run stopped before the status write at the guard step loses the guard's reason

**DONE 2026-12-24.** PR: fix/sf-owner-wait-reason-1-the-guard-reason-stays. Filed 2026-11-29 by SF-STEP-INPUT-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-OWNER-WAIT-REASON-1** | 2026-12-24. **After a stop at the guard step, a later run for the job asks the guard again and writes its refusal to the status comment, also when another account removed the label** |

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
- **Not again and again.** After the status shows the wait (`needsOwner`
  true), no run asks the guard for the job. A stale head writes nothing, and the next run asks again.
  A guard that cannot be asked stops the step, and the status says so.
- **An answer that a later run can change does not end the search** (review
  round 1). It writes `needsOwner` false: a failed read writes its count, and
  a wait writes "The job waits for the owner." Design section 5 has the table
  of every answer. SF-READ-WAIT-TIME-1 changed the rule for failed reads (Merge
  with SF-READ-WAIT-TIME-1, below).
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

Left out, as items of their own: SF-OWNER-WAIT-ALLOW-1 (a wait after an allow,
a missing script after a failed test record, and another settled answer that
comes first) and SF-NEEDS-OWNER-WORDS-1 (the schema's words for `needsOwner`).
On the GitHub Actions host
no run comes for such a job until an event (SF-OWNER-FLAG-NO-RUN-1, open
before).

### Review round 1 (independent review: FIX FIRST, 1 to fix)

- **MUST FIX, fixed.** In the run after the stop, one failed read, or CI in
  progress again, wrote `needsOwner` true with "The job waits for the owner."
  No later run asked the guard, so the reason was lost. Now a failed read
  writes its count as without the label, and run 3 gave that read as the
  reason (changed later, below). A wait that a later run can change writes `needsOwner` false. The
  design, this section and the board line claimed too much, and now say what
  is true.
- One old test changed on purpose: the owner sets the label by hand while the
  builder runs. The status says "The job waits for the owner." one time, with
  `needsOwner` false until the builder ends.
- **Note, no change.** SF-FIRST-RUN-LIST-1 names this item. That list does not
  mark each closed item, so it stays.
- Tests: kill-resume with one failed read, with CI in progress again, and with
  a read that keeps failing, each with the lock and with no lock; each answer
  of the table in `StepTable.Tests.ps1`.
- Mutation checks: 15 applied, 15 caught: the read wait not passed on; every
  action of the read wait kept; every wait ends the search; no answer ends it;
  a start does not end it; the state not checked; each of Ready, Building,
  Review and CI left out; no wait after the guard kept open; each one kept
  open; each of the pause, the release stop and the version left out.

### Review round 2 (the re-check: FIX FIRST, 1 to fix)

- **MUST FIX, fixed.** The status record in the job panel of the app took the
  wait from the field `needsOwner`. It said "waits for the owner: no" for a job
  with the label whose reason is not found yet. It now takes the wait from the
  label, and says "Not known" when the labels could not be read.
- SF-NEEDS-OWNER-WORDS-1 said that no reader goes wrong. That was not true, and
  it is corrected.
- Test: one node test, with the label on, off and not read, each with the field
  true and false. It failed before the change.
- Mutation checks: 3 applied, 3 caught: the field used again; the answer for
  labels that were not read left out; the two answers changed over.

### Merge with SF-OWNER-LABEL-RULE-1 (2026-12-25)

`main` got SF-OWNER-LABEL-RULE-1 first. Both items changed the branch of a job
that waits in `Get-SfNextStep`. Both parts stay: the guard's refusal for the
label is left out, and the label rules do not count the wait in the search for
the reason.

- **Found: a lost reason.** A run stops between the label and the status
  comment, and another account then removes the label. The next run set the
  label again and wrote only the notice of the removal, with `needsOwner` true.
  No later run looked for the guard's reason. Now that run finds the reason
  first, with the same code as for a job with the label. It writes the label,
  then the notice and the reason, one time each.
- **The second text of the guard.** The guard says in other words that another
  account removed the label. The step table leaves out this refusal too
  (`Test-SfGuardRefusalIsOwnerFlag`). It is not why the job waits, and the
  notice says it already. The guard and `JobLabelRules.ps1` did not change.
- **Not known.** A failed read of the label events, or a removal that GitHub
  lists late, is a failed read. The next good run finds the reason. With the
  label on, a Not known author of the round label does not stop the search,
  because nothing moves.
- **Left.** A stop between the two writes of the run that sets the label again
  keeps the guard's reason and loses the notice (SF-STOP-REASON-KILL-1).
  SF-OWNER-WAIT-ALLOW-1 has a new part 4: the reason is still lost when CI
  runs again in that run, or when that run cannot ask the guard.
- One fixture changed: the model job of `JobLabelRules.Tests.ps1` now has the
  job facts, which the coordinator always gives at To sort.

Tests, in `StepTable.Tests.ps1` and `Coordinator.Tests.ps1`: one and two
removals after the stop; a second stop before each write of the run that sets
the label again; a failed, a late and a Not known read of the label events;
each with the lock and with no lock. Also: a head that moved, a guard that
cannot be asked, an allow, a missing script, and the label on at the job read
and off at the proof. The tests of the lost reason and of the second text
failed before the change.

Mutation checks: 12 applied, 11 caught: no search after a removal; a Not known
owner wait starts the search; the question to the guard not passed on; the
question for the scripts not passed on; the general sentence kept as a reason;
the found reason dropped; the first text not left out; the second text not left
out; each text of the check left out; the wait kept in the label rules of the
search; the decision passed on whole. The one that survived removed a condition
that changed nothing (a status comment that shows the wait gives its own
reason). The code no longer has that condition, and the first two mutations
were applied again and caught.

### Review round 3 (the re-check at commit 008e9d4b: FIX FIRST, 1 to fix)

- **MUST FIX, fixed.** At To sort, the reason after a removal by another
  account was false: "The job waited for the owner, and no owner ended that
  wait." `Read-SfDeciderAsk` saw the label off, so its answer was about the
  removed label. `Read-SfCoordinatorJob` now gives it the labels with the wait
  on, when the label rules say that another account removed it. The
  reason is then the true one, for example that the decider did not answer in
  30 minutes. `DeciderAsk.ps1` and the step table did not change. The
  coordinator asks the decider nothing in this case, as before.
- The other fields of the job read were checked. Only two reads use the label:
  the question to the decider, and the check that the owner accepted a risk
  (`Get-SfRiskAcceptedState`). The second one says "not accepted" with the
  label on and after such a removal, so it did not change.
- **Note, filed.** SF-APP-OWNER-WAIT-EVENTS-1 names the status record of the job
  panel.
- **Note, in the design.** While the guard's head commit differs in every run,
  the label stays off (SF-GUARD-STALE-LOOP-1).
- Tests: a stop after the label and before the status, with and without the
  removal, and a label that the owner set by hand before the question and while
  the decider runs. Each runs with the lock and with no lock. The six with a
  removal failed before the change.
- Mutation checks: 3 applied, 3 caught: the label never added for the read; the
  label also added when the owner wait is Not known; the label added for each
  job.

### Merge with SF-READ-WAIT-TIME-1 (2026-12-25)

A failed read past its limit has its own mark now (`readWaitAt`), and never
sets `needsOwner`. So the rule "run 3 gives that read as the reason, with
`needsOwner` true" is gone. A failed read never ends the search, however long
it lasts. The label stays, and the first run whose reads all work finds the
reason. SF-READ-WAIT-TIME-1 holds the tests and the mutation checks of this.
