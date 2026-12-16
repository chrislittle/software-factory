# SF-COORDINATOR-READS-1: a coordinator run reads the lock issue, the settings file and the registry more than once

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-EVENTS-1. Kind: code.

> **Open board** | Open work | 87 | **SF-COORDINATOR-READS-1** | **Each coordinator run reads every page of the lock issue several times, and the settings file and the registry twice** |

## What it is

The architecture review (`docs/reviews/2026-11-29-architecture-review.md`,
finding Q2) counted the reads of one run. SF-COORDINATOR-EVENTS-1 listed the
fix and did not build it, because it changes the lock of design section 5:

- For each job it claims, a run reads every page of the lock issue after the
  claim, before each step, before the release, and after the release. Design
  section 5 asks for the read before each step: it is how a slow winner
  finds a takeover. One read for each run needs another way to find a
  takeover, so the design changes first.
- `Read-SfCoordinatorTargetFile` reads the repository (for its default
  branch) before each file, so the settings file and the registry make four
  reads. The default branch can be read once.

SF-COORDINATOR-EVENTS-1 already took the claim, and so all the lock reads,
away from a job that only waits. The growth of the lock issue is
SF-LOCK-SIZE-1.

## What it must prove

- `docs/design.md` section 5 says how a slow winner finds a takeover with
  fewer lock reads, before the code changes.
- A Pester test counts the reads of the lock issue in one run for one job
  with one step, and asserts the exact count, with a mutation.
- A Pester test counts the reads of `repos/<owner>/<repo>` in one run:
  exactly 1, with a mutation.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.
