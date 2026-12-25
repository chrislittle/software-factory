# SF-READ-WAIT-OLD-REASON-1: a failed read writes over the reason of a wait for the owner whose label another account removed

**OPEN.** Filed 2026-12-25 by SF-READ-WAIT-TIME-1 (review). Kind: code.

> **Open board** | Open work | 93 | **SF-READ-WAIT-OLD-REASON-1** | **After a failed read, the owner can no longer read why the job waited for him** |

## What it is

1. A job waits for the owner, and the status comment holds the reason.
2. An account that is not an owner removes the label "Waits for the owner".
3. The next run has a failed read. The read wait comes before the label rules
   (`Get-SfNextStep`), so it writes the status comment with its own reason and
   `needsOwner` false.
4. The reads work again. The label rules set the label again
   (SF-OWNER-LABEL-RULE-1). They take the old reason only from a status comment
   that shows the wait, and it does not now.

The owner then reads who removed the label, but not the task that the job
waited for. Nothing starts and nothing merges, so the job is safe.

This was there before SF-READ-WAIT-TIME-1: the count of failed reads wrote the
status comment in the same way. SF-STOP-OLD-REASON-1 is another case: a reason
that stays too long.

## What it must prove

- A whole-run test on the model of GitHub: the four steps above, with one
  failed read and with failed reads past the limit. At the end the reason has
  the notice and the old reason.
- An owner who removes the label himself ends the wait: the old reason does
  not come back.
- A kill-resume test between the two writes, and a mutation check of each
  rule.
