# SF-LIMIT-FIX-ROUND-1: a fix round starts its builder with no check of the builder limit

**OPEN.** Filed 2026-12-24 by SF-REGISTRY-REMOVE-1. Kind: code.

> **Open board** | Open work | 61 | **SF-LIMIT-FIX-ROUND-1** | **A job that goes back to its builder does not check the limit of that builder** |

## What it is

The step table (`Get-SfNextStep`) reads the builder room only at Ready. When
a review or CI sends a job back to Building, the coordinator starts the
builder with no check of the room. The limit counts the job tickets at
Building, so the count can go over the limit.

On the PC the limit still holds: `Invoke-SfPcWorkerRun` checks it before each
start. A builder in another place with a limit of its own or a shared limit
has no such second check. In the registry sample, only the PC builders have
such a limit, so this needs a registry that the owner changed. Found by
reading the code, not by a run.

## What it must prove

- A decision first, in design section 5: what a job does when its fix round
  has no room.
- A test for each move back to Building (from Review, and from CI): with the
  limit reached, no builder starts, and the job starts it when a place is
  free.
- A test: a room that is Not known starts no builder.
- A kill-resume test of the new step, and a mutation check for each rule.
