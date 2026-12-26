# SF-OWNER-WAIT-ENDED-BY-1: a wait for the owner can end in the status comment when nobody checked who removed the label

**OPEN.** Filed 2026-12-26 by SF-READ-WAIT-TIME-1. Kind: code.

> **Open board** | Open work | 148 | **SF-OWNER-WAIT-ENDED-BY-1** | **The reason of a wait can go away when the owner did not remove the label** |

## What is wrong

The status comment can show a wait for the owner while the label
`factory:needs-owner` is off. In these cases the coordinator ends that wait in
the status comment, and no code checks who took the label off:

- **At Merged and at Stopped.** The next run that steps the job writes the
  sentence of the state in the place of the reason (`Get-SfNextStep.ps1`, the
  states that the step table does not move).
- **A title with no item ID, with an old count of failed reads or the count of a
  stale head.** The run writes
  the reason of the title in the place of the old one (`Get-SfReadCountReset`
  with `-EndsOwnerWait`).

The label can be off for three reasons:

- The owner removed it. The wait is then really ended.
- Another account removed it.
- It was never there: the label write of a stop failed, and its status write
  worked.

One case like these is correct and stays: the label write of a stale head past
its limit failed, and then a push comes. The push makes the old pair of commits
void, so the run ends that wait (design section 14.1).

In the last two cases the owner loses the reason. No job moves and nothing
merges because of it. In the case of the title, the owner still gets the label
and the reason of the title.

## What it must prove

- At Merged and at Stopped, a wait that another account ended keeps its reason,
  and the owner gets the label again.
- The same for a stop whose label write failed and whose status write worked.
- The same two cases for a title with no item ID and an old count, one of failed
  reads and one of a stale head: the count
  goes away, and the old reason is not lost.
- A wait that the owner ended goes away as it does now.
- A read of the issue events that failed is Not known: the reason stays.
- A mutation check for each rule.
