# SF-INTAKE-OWNER-REASON-1: a stop before the status write at intake loses why the job waits, when the decider was not sure of the risk only

**OPEN.** Filed 2026-12-14 by the review of SF-ROUTE-INPUTS-1. Kind: code.

> **Open board** | Open work | 93 | **SF-INTAKE-OWNER-REASON-1** | **After a stop at intake, the owner reads "The job waits for the owner." and not that the decider was not sure of the risk** |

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
