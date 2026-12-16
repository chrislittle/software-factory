# SF-READ-WAIT-TIME-1: a short GitHub fault clears itself and does not leave the job waiting for the owner

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 7). Kind: code.

> **Open board** | Stage 1: pieces | 72 | **SF-READ-WAIT-TIME-1** | **A short GitHub fault can put a job in a wait for the owner that never clears itself** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 7) found
these lines in `main` at c2fc9f2:

- Failed reads count coordinator runs, not time
  (`Get-SfNextStep.ps1:635-651`). Several runs close together, for example
  a burst of events, reach the limit in a few minutes.
- A wait for the owner never clears itself (`Get-SfNextStep.ps1:591-602`),
  even when the read works again.
- The sweep skips such jobs (`CoordinatorJob.ps1:856`).

So a short GitHub fault becomes hand work for the owner.

## What to do

- Count failed reads by time since the first failure, not by runs.
- When a read works again, clear the wait that a failed read caused. Never
  clear a wait that the owner set, or a wait for another reason.

## What it must prove

- A unit test: five failed reads in two minutes do not put the job in a
  wait for the owner; failed reads over the time limit do.
- A unit test: a job that waits because of failed reads goes back to its
  step when the read works again.
- A unit test: a job that waits for the owner for another reason stays in
  the wait when a read works.
- Mutation checks: count runs again in place of time; clear every wait; a
  test fails for each.
