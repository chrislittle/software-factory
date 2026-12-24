# SF-BOOTSTRAP-REUSE-SANDBOX-1: a sandbox run shows a second bootstrap after the first one is merged

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-BRANCH-REUSE-1. Kind: probe.

> **Open board** | Stage 2: flows | 56 | **SF-BOOTSTRAP-REUSE-SANDBOX-1** | **No sandbox run yet: a second bootstrap opens its pull request while the branch of the merged first one is still there** |

## What it is

Since SF-BOOTSTRAP-BRANCH-REUSE-1 the bootstrap takes the next free branch
name when the default branch has the commit of the earlier bootstrap branch.
Tests with the boundary mocked prove what the bootstrap asks GitHub for. The
fields and the status words come from GitHub's OpenAPI description. No run has
measured these answers:

- the compare of a merged branch with the head of the default branch, after a
  merge commit, a squash merge and a rebase merge;
- the compare of a branch that has no common commit with the default branch.
  The code takes a failed read there as Not known;
- the refused write when the branch name is already there;
- the open pull requests of `factory/bootstrap-2`, by the `head` filter.

## What it must prove

- In a sandbox repository where the first bootstrap is merged with a merge
  commit and its branch is still there, a second run opens one pull request
  from `factory/bootstrap-2`. `factory/bootstrap` has the same head commit
  before and after the run.
- A third run finds that pull request and opens no other one.
- After a squash merge, the next run opens nothing and asks the owner to
  delete the branch. After the owner deletes it, the next run opens its pull
  request.
- The answers and their date are written into `docs/design.md` section 13,
  step 5.
