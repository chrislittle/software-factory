# SF-COORDINATOR-HOST-CHOICE-1: the owner decides which coordinator host is proven first, and how a private target pays for its runs

**DECIDED.** Decided 2026-12-16 by the owner: the first end-to-end run uses the GitHub Actions coordinator. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 8). Kind: owner decision, then design.

> **Open board** | Closed since this list was last checked | 1 | **SF-COORDINATOR-HOST-CHOICE-1** | 2026-12-16. **The owner decided: the first end-to-end run uses the GitHub Actions coordinator** |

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

## Decided (2026-12-16)

The owner decided on 2026-12-16, in the conversation with the build
session: the first end-to-end run of SF-FLOWS-1 uses the GitHub Actions
coordinator.

Why:

- It is the cheapest host to prove. In a public repository, GitHub-hosted
  runners are free (design section 14.5, Cost).
- It needs no Azure.
- It runs inside GitHub. Each hand-off has a GitHub event, so no hand-off
  waits for an hourly run.
- The architecture review of 2026-12-16 recommended it (finding 8).

What changed from the choices above:

- The owner took the first part of choice 1: the GitHub Actions host is
  proven first.
- The owner did not park the other hosts. The Claude Code cloud scheduled
  task and the Azure Functions app stay hosts for later. So their items
  stay on the board. SF-FIRST-RUN-LIST-1 names them as one group that the
  first run does not need.
- How a private target pays for its GitHub Actions minutes is not decided.
  SF-ACTIONS-SPEND-1 keeps that question. The first run uses
  `factory-sandbox-public`, a public repository, so its minutes are free.

`docs/design.md` holds the decision in sections 3, 3a, 12, 14.5 and 14.10.
SF-FIRST-RUN-LIST-1 names this host, and the one set of work types of the
first run.