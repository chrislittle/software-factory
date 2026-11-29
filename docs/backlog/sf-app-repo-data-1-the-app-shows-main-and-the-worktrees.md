# SF-APP-REPO-DATA-1: the app shows the head of main, its CI result, whether each pull request can merge, and the worktrees on the PC

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Open work | 42 | **SF-APP-REPO-DATA-1** | **The Repository screen says Not known yet for main, its CI result, the mergeable state of a pull request and the worktrees on the PC** |

## What it is

The approved mock-up's Repository screen shows the head commit of `main`
with its CI result, the newest tag, whether each open pull request can
merge, and the branches and worktrees on the owner's PC. The app snapshot
reads none of these, so SF-APP-MOCKUP-1 shows them as "Not known yet". The
open pull requests of job tickets, with their CI result runs, are already
real.

The worktrees are on the PC, so only `Start-SfApp` can read them, with
`git worktree list`. A snapshot file made on another PC cannot.

## What it must prove

- The reads of `main` and of the mergeable state are in
  `src/SoftwareFactory/Private/external/`, with a schema change of
  `app-snapshot`.
- node tests drive the screen with the new sample; a read that failed is Not
  known.
- `Start-SfApp` against `factory-sandbox` shows the head of `main` and its CI
  result.
