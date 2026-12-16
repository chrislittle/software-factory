# SF-LOCK-SIZE-1: the lock issue gets two or more comments for each run, and each step reads all of them

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1. Kind: design and code.

> **Open board** | Open work | 35 | **SF-LOCK-SIZE-1** | **The lock issue gets longer with each coordinator run, and each step reads every page of it** |

## What it is

Design section 5: each coordinator run posts a claim on the lock issue, and
the winner posts a release. Every label the coordinator writes is itself an
event that starts a run, so one job step can add several comments. The run
reads every page of the lock issue before each step (SF-COORDINATOR-1), so
the reads grow with the life of the target.

Nothing measured how fast it grows, or when the reads become slow or reach
a GitHub limit. Options to weigh: a new lock issue when one has more than a
number of comments (the settings file names the current one), or the
release lines removed by the winner.

## What it must prove

- A measurement in `factory-sandbox` (SF-FLOWS-1): comments on the lock
  issue for each job that goes from intake to merged.
- `docs/design.md` section 5 names the rule that keeps the reads small, and
  a Pester test holds it, with a mutation.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.
