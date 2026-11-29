# SF-BOOTSTRAP-BRANCH-REUSE-1: a merged bootstrap branch stops every later bootstrap run

**OPEN.** Filed 2026-11-29 by SF-INSTALL-NOVICE-1. Kind: code.

> **Open board** | Open work | 45 | **SF-BOOTSTRAP-BRANCH-REUSE-1** | **After the first bootstrap is merged, a second run asks the owner to delete a branch** |

## What is wrong

The bootstrap writes no files while a branch `factory/bootstrap` is in the
target with no open pull request, and asks the owner to delete it. The
branch can stay after its pull request merges (measured below). So after
the first bootstrap is merged,
every later run (for example, the run that moves a version 1 settings file
to version 2) stops at that line until the owner deletes the branch by hand.
Measured 2026-11-29 on `factory-sandbox-new`: pull request 1 was merged, and
`factory/bootstrap` was still there.

## What it must prove

- When the head of `factory/bootstrap` is in the default branch's history
  (its pull request merged), the bootstrap opens its new pull request from a
  fresh branch, or moves the branch forward with no force, and never loses a
  commit. A test for each answer of the history read, and Not known when that
  read fails.
- A branch whose head is not in the default branch still stops the run, as
  today.
