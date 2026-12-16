# SF-PC-CLONE-LIMIT-1: the PC worker's clone time limit and path limit fit a large target

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 3). Kind: code.

> **Open board** | Open work | 30 | **SF-PC-CLONE-LIMIT-1** | **A PC builder stops when the clone of a large target takes more than 180 seconds or a path is longer than 160 characters** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 3) found
fixed limits in the PC worker (`PcWorkerStart.ps1:50,141-146`, `main` at
c2fc9f2): the clone has a time limit of 180 seconds, and the path limit is
160 characters. A large target can need more time for its first clone, and
can have deeper paths. Then the PC builder stops before it starts work, and
the PC is the only builder that a Windows target has today.

## What to do

- Measure the clone time of one large sandbox repository on the PC.
- Make the time limit and the path limit settings with safe defaults, or
  derive them from the target, and say each limit in the stop reason.

## What it must prove

- A unit test: a clone that passes the limit stops with a reason that says
  the limit and the time it took.
- A unit test: a limit from the settings file replaces the default.
- A measurement on the PC: the clone of one large sandbox repository fits
  the default limit, with the time recorded here.
