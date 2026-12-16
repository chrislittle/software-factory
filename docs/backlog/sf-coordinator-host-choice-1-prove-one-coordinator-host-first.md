# SF-COORDINATOR-HOST-CHOICE-1: the owner decides which coordinator host is proven first, and how a private target pays for its runs

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 8). Kind: owner decision, then design.

> **Open board** | Waiting on the owner | 16 | **SF-COORDINATOR-HOST-CHOICE-1** | **Choose which coordinator host the factory proves first: two hosts are kept equal, and neither is proven** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 8) found
that the design keeps two coordinator hosts equal (design section 14.5),
and neither is proven. The lines are of `main` at c2fc9f2:

- The cloud scheduled task waits for the hourly run at three hand-offs. The
  GitHub Actions workflow has an event for each.
- The lock of the cloud scheduled task rests on two facts that nobody
  verified (`CoordinatorLock.ps1:18-21`).

The review advises: prove the GitHub Actions host first, and park the cloud
scheduled task.

This meets an earlier owner rule. A private target must not use included
GitHub Actions minutes (design line 3590). But the coordinator workflow
template fixes `ubuntu-latest`, a GitHub-hosted runner.

## The choices

1. Prove the GitHub Actions host first, on the public sandbox. Park the
   cloud scheduled task. A private target waits for a runner choice that
   uses no included minutes (SF-ACTIONS-SPEND-1).
2. Prove the GitHub Actions host first, and let the owner allow included
   minutes for a private target, with a spend limit.
3. Prove the cloud scheduled task first, and accept the hourly waits.

The build session recommends choice 1.

## What it must prove

- The owner's decision is recorded here and in `docs/design.md` section
  14.5, with the date.
- SF-FIRST-RUN-LIST-1 names the chosen host for the first run.
- The parked host's items move to `Assessed and recorded, not wanted yet`,
  each with one line that says why.
