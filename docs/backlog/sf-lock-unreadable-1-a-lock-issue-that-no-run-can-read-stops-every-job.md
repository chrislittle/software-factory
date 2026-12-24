# SF-LOCK-UNREADABLE-1: a lock issue that no run can read stops every job with no word to the owner

**OPEN.** Filed 2026-12-16 by SF-LOCK-UNKNOWN-1. Kind: design and code.

> **Open board** | Open work | 91 | **SF-LOCK-UNREADABLE-1** | **If no run can read the lock issue, no job moves and the owner sees no Not known** |

## What it is

SF-LOCK-UNKNOWN-1 counts failed lock reads as lock notes on the lock issue
(design section 5, A lock read that fails). Only a run that reads the lock
issue can count the notes. If the read fails in every run, for example
because the lock issue was deleted or GitHub cannot list its comments, no run
counts them. No job moves, and the coordinator writes nothing to any job.
A lock comment that the code cannot take has the same effect, and the run's
line names it as a failed read of the lock issue (SF-RUN-JOB-ISOLATION-1).

All jobs share one lock issue, so this stops the factory. The owner sees no
Not known. The coordinator still runs, so SF-COORDINATOR-HEARTBEAT-1 must
tell a quiet coordinator from one whose runs all end with a lock that is Not
known. Decide in `docs/design.md` first where this reaches the owner. One
place is the run record of SF-COORDINATOR-HEARTBEAT-1. Another is a check
outside the coordinator's host.

## What it must prove

- A Pester test: the lock issue read fails in every run, and the owner sees
  "Lock: Not known" with the lock issue that could not be read, by the rule
  `docs/design.md` then holds.
- One failed run reports nothing, and a run whose read works ends the report.
