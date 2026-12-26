# SF-RISK-ACCEPT-ITEM-1: the end of a wait for one item can accept the risk of another item

**OPEN.** Filed 2026-12-25 by SF-DONE-MEANS-INTAKE-1. Kind: code.

> **Open board** | Open work | 153 | **SF-RISK-ACCEPT-ITEM-1** | **No code compares the item when the owner accepts a risk, and GitHub can list the change of the title late** |

## What is wrong

Design section 4, The intake step. The owner accepts a normal risk: the owner
ends the wait whose reason names the doubt. `Get-SfRiskAccepted` compares the
words of that reason and the time of the decider's answer. It does not compare
the item. The words are the same for each item.

The case:

1. The status comment shows the doubt about the risk for item A.
2. The title of the job ticket changes to item B, and the decider answers for
   item B that it is not sure of the risk.
3. No coordinator run writes the status comment between that answer and the next
   step.
4. The owner ends the wait and reads the reason for item A.

The next run takes the risk of item B as accepted, and no text on the job
ticket showed the doubt for item B. The job still does not go to Ready. That
run first stores what "done" means for item B, and that status write replaces
the reason that the acceptance needs. So the job waits for the owner again,
with the doubt for item B, and no worker starts. The reviewer of
SF-DONE-MEANS-INTAKE-1 ran the four steps in the model of GitHub on 2026-12-25
and saw this.

**Impact: Low.** SF-STATUS-NO-ITEM-1 now protects the job with a rule. Each
change of the title is an issue event, and a removal accepts nothing until the
shown reason names the newest change. A test in the model of GitHub holds the
four steps with that event. What stays: GitHub can list the event late, and
how late is not verified. A run in that time sees no change of the title. Then
only the side effect above protects the job.

## What it must prove

- `Get-SfShownOwnerWait` also gives the item of the status comment, and a wait
  for another item accepts nothing. `Test-SfStatusForItem` in
  `src/SoftwareFactory/Private/steps/DoneMeans.ps1` compares the two today.
- A Pester test in the model of GitHub with the four steps above, and no event
  for the changed title yet: the job waits for the owner again, with the doubt
  for item B.
- A Pester test: with the same item ID and other words in the title, the
  acceptance counts when the shown reason names the change.
- A mutation of the compare, caught.
