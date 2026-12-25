# SF-INTAKE-OWNER-REASON-1: a stop before the status write at intake loses why the job waits, when the decider was not sure of the risk only

**DONE 2026-12-24.** PR: feat/sf-intake-ready-1-to-sort-to-ready. Filed 2026-12-14 by the review of SF-ROUTE-INPUTS-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-INTAKE-OWNER-REASON-1** | 2026-12-24. **After a stop at intake, the owner still reads that the decider was not sure of the risk** |

## What is wrong

The intake step (design section 4, The intake step) has this case:

- the decider is sure of the scope and the complexity, and not sure of the
  risk;
- the risk rules say normal.

One label call adds `factory:needs-owner`, the scope label and the
complexity label. Then the status write gives the reason "Risk: Not known.
The decider is not sure."

If the run stops after the label call and before the status write, the next
run sees the owner flag. It works out the step without the flag, to find
the reason. The scope and complexity labels are on the job ticket now, so
the step does not read the decider. The rules say normal, so the step finds
no fact that is Not known. The status then says only "The job waits for
the owner."

The owner flag stays, so the job does not move without the owner. But the
owner does not read that the decider was not sure of the risk. An owner who
removes the flag without a check lets a job go on as normal that the decider
had doubts about. This is the intake form of SF-OWNER-WAIT-REASON-1.

## What it must prove

- A choice, with the design changed first (section 4, The intake step).
  For example: when the decider is not sure of the risk, the owner-wait
  label call leaves out the complexity label. The next run then reads the
  decider again and gives the same reason. Or: the reason comes from a
  record that the label call itself leaves.
- A kill-resume test in `StepTable.Tests.ps1` for this case: a life stopped
  after the label call ends with the status reason that names the risk.
- A mutation of the new rule, caught.

## Done (2026-12-24)

**What changed.** SF-INTAKE-READY-1 closed this item. The coordinator now
reads the decider's answer for each job at To sort, also when the scope and
complexity labels are there. So a run after the stop finds the same doubt and
writes the same reason. A job with this doubt moves only after an owner ended
the wait whose reason names it (design section 4, The intake step).

**Tests.** `StepTable.Tests.ps1`: a life stopped before the label call, and
one stopped after it, end with the reason that names the risk.
`Coordinator.Tests.ps1`: the same stop with the whole coordinator.

**Mutation checks.** They are in the list of SF-INTAKE-READY-1: the doubt
that is dropped, and the accepted risk with no owner, are caught.
