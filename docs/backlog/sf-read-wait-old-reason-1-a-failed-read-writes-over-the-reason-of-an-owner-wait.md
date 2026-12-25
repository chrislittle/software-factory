# SF-READ-WAIT-OLD-REASON-1: a failed read writes over a reason that the step table cannot find again

**OPEN.** Filed 2026-12-25 by SF-READ-WAIT-TIME-1 (review). Kind: code.

> **Open board** | Open work | 95 | **SF-READ-WAIT-OLD-REASON-1** | **After a failed read, the owner can no longer read some reasons why the job waited for him** |

## What it is

1. A job waits for the owner, and the status comment holds the reason.
2. An account that is not an owner removes the label "Waits for the owner".
3. The next run has a failed read. The read wait comes before the label rules
   (`Get-SfNextStep`), so it writes the status comment with its own reason and
   `needsOwner` false.
4. The reads work again. The label rules set the label again
   (SF-OWNER-LABEL-RULE-1).

Since SF-OWNER-WAIT-REASON-1, step 4 finds the reason again when the step
table can work it out from GitHub, for example a refusal of the guard, a
failed builder or a missing script. A whole-run test holds that, with one
failed read and with failed reads past the limit.

These reasons are still lost, because no later run can work them out:

- a step that failed ("The coordinator could not do a step.");
- lock notes ("Lock: Not known");
- the cases of SF-OWNER-WAIT-ALLOW-1.

The owner then reads who removed the label, but not the task that the job
waited for. Nothing starts and nothing merges, so the job is safe.

**The owner accepts a risk and must do it two times** (review of 46f07441). A
trace of the code shows this case; no run showed it.

1. A job at To sort waits, because the decider is not sure of the risk. The
   status comment holds that doubt.
2. The owner accepts a normal risk: he removes the label "Waits for the owner".
3. A read fails in the next run. The read wait writes its own reason over the
   doubt, with `needsOwner` false.
4. The reads work again. `Get-SfRiskAcceptedState` needs a status comment that
   shows the wait with the doubt in its reason (`Get-SfShownOwnerWait`). It
   finds none, so the answer is "not accepted".
5. The job waits for the owner again with the same doubt. The owner must remove
   the label a second time.

The job is safe: a risk that the owner did not accept is never taken as
accepted. But one failed read loses an act of the owner.

SF-STOP-OLD-REASON-1 is another case: a reason that stays too long.

## What it must prove

- A whole-run test on the model of GitHub: the four steps above for a step
  that failed and for lock notes, with one failed read and with failed reads
  past the limit. At the end the reason has the notice and the old reason.
- An owner who removes the label himself ends the wait: the old reason does
  not come back.
- A whole-run test of the accepted risk: the owner removes the label one time,
  and the reads of the next run fail, with one failed read and with failed
  reads past the limit. After good reads the job goes to Ready with no second
  act of the owner.
- The same test with a removal by another account: the risk is not accepted.
- A kill-resume test between the two writes, and a mutation check of each
  rule.
