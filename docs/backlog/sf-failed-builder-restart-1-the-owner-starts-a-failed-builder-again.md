# SF-FAILED-BUILDER-RESTART-1: the owner can start a failed worker again

**OPEN.** Filed 2026-12-24 by SF-WORKER-TIME-LIMIT-1 (it was there before that branch). Kind: code and design.

> **Open board** | Open work | 75 | **SF-FAILED-BUILDER-RESTART-1** | **A builder, a reviewer or a security reviewer that failed leaves its job waiting, and the owner has no step that starts it again** |

## What is wrong

At Building, a builder with the end record `failed` whose branch did not
change makes the job wait for the owner: "The builder stopped with an
error." (`Get-SfNextStep`). The owner removes "Waits for the owner", and the
next run gives the same answer, because the start record and the end record
are still on the job ticket. No step of the design says how the owner starts
a builder again in the same round.

At Review, a reviewer or a security reviewer that ended, or that is past its
time limit, with no verdict on the head commit makes the job wait in the
same way. The owner removes "Waits for the owner", and the next run gives the
same answer. Only a verdict from a trusted source or a new head commit moves
the job. So the owner must push a commit that changes nothing to get a new
review. SF-WORKER-TIME-LIMIT-1 wrote this into the reason on the job ticket.

SF-WORKER-TIME-LIMIT-1 makes both cases more common. A builder past its time limit
gets the end record `failed` from the command on the PC, or from the owner.
A start record on a PC that was off for more than one day ends the same way,
and no builder ever ran for it.

## What to decide

- The owner's step that means "start this worker again", for a builder, a
  reviewer and a security reviewer. It must be the
  owner's own act and not a model's, and it must be on GitHub (CLAUDE.md
  hard rule 3).
- Whether the new start keeps the round, and whether it has a limit.

## What it must prove

- For a builder: after the owner's step, one coordinator run starts one
  builder from the head commit of the branch. A second run starts no other.
- For a reviewer, and for a security reviewer: after the owner's step, one
  coordinator run starts one new worker of that kind on the same head commit.
  A second run starts no other. The other kind, with its verdict on that
  commit, does not start again.
- A late verdict of the first reviewer beside the verdict of the second:
  two verdicts that do not agree are Not known, as today.
- Without the step, no failed worker is ever started again.
- A builder past its limit with no end record still blocks the new start.
- A kill-resume test at each write, and a mutation of each rule that a test
  catches.
