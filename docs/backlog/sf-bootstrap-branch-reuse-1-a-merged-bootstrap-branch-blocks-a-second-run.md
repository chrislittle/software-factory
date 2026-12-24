# SF-BOOTSTRAP-BRANCH-REUSE-1: a merged bootstrap branch stops every later bootstrap run

**DONE 2026-12-24.** PR: fix/sf-bootstrap-branch-reuse-1-a-merged-branch-does-not-block. Filed 2026-11-29 by SF-INSTALL-NOVICE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-BOOTSTRAP-BRANCH-REUSE-1** | 2026-12-24. **A later bootstrap run opens its pull request from a new branch name when the branch of a merged run is still there.** |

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

## Done (2026-12-24)

The branch is stacked on `fix/sf-bootstrap-vouch-2-name-the-checked-commit`,
which was stacked on SF-BOOTSTRAP-BASE-RACE-1 (merged since).

**The choice.** A fresh branch name, not a move of the old branch. The
existing POST to `git/refs` makes it, so there is no new write path and no
branch moves. The item allows both ways.

**The names.** `Get-SfBootstrapBranchName` is the one fixed list:
`factory/bootstrap`, then `factory/bootstrap-2` to `factory/bootstrap-9`. The
bootstrap takes the first free one. Two runs at one time take the same name,
and the second one gets a refused write and opens no pull request. That holds
only while no bootstrap branch is deleted between the reads of the two runs.
After such a deletion they can open two pull requests, and the next run finds
both and stops. When all
nine are there and merged, the bootstrap asks the owner to delete them.

**The history read.** The bootstrap compares the head commit of each branch
with the commit of the default branch that it read its files at. Yes and no
each need the status and the merge base to agree
(`Get-SfBootstrapBranchHistory`). Each other answer, a failed read, or a
branch with no full commit id is Not known, and the bootstrap opens nothing.
One branch that is not in the default branch, or Not known, stops every name.

**Every reader of the one name.** The search for an open pull request reads
each name that is there, after the branches. The stop reasons name the real
branch. Two open bootstrap pull requests stop the run: the new names make
that case possible, and the merge line names one commit only. The readiness
check uses the same read and no branch name. The coordinator, the guard and
the merge command look for `factory/job-<n>` only. The health check of
`docs/agent-guide.md` now lists the open pull requests with their branch.

**Changed words.** For a branch that stops the run, Your actions now names
its commit, says that a squash merge or a rebase merge can leave it, and says
to look at the commit before the branch is deleted.

**Documents.** Design section 13 (step 5) and section 14.5, the README, the
agent guide, `docs/architecture.md`, and SF-BOOTSTRAP-CONFLICT-1.

**Tests.** `tests/unit/BootstrapBranchReuse.Tests.ps1` (41) uses a fake
GitHub that keeps its branches and pull requests: each answer of the compare,
the first free name, the run after a merge, the run after that one, a race
for the name, and a stop at each kind of branch. The first 40 ran against the
old code too: 38 of them failed. The older bootstrap tests now give
the list `bootstrapBranches` in place of the field `bootstrapBranchExists`.

**Mutation checks: 43 applied, 43 caught.** The first run had 2 survivors of
44. One was a second check of the branch commit id: it is removed, because
the history read has the check. The other was the search of the first name
when its branch is not found: it has a test now.

**Not verified.** No sandbox run was made: SF-BOOTSTRAP-REUSE-SANDBOX-1. The
fields and status words are from GitHub's OpenAPI description
(github/rest-api-description at commit 969698b, read 2026-12-24).

**New items.** SF-BOOTSTRAP-REUSE-SANDBOX-1, and SF-SETTINGS-VERSION-WORDS-1
from the review.

**Review, round 1 (2 to fix, both Low; all handled).**

- The claim that two runs never open two pull requests was too wide. The
  design, the help of `Get-SfBootstrapBranchName` and this file now give its
  limit: no bootstrap branch is deleted between the reads. A test plays the
  deletion, and proves that the next run stops and names both.
- The README and `docs/architecture.md` promised a new name after every
  merge. They now limit it to a merge commit, and name the delete step.
- Note: the line that lets the owner delete a merged branch now names the
  commit that was read, and so does the line for nine merged branches (test).
- Note: a pull request counts only when its head repository is the target. A
  missing repository name stops the run as Not known (tests).
- Note: "settings version 4" in the documents was there before:
  SF-SETTINGS-VERSION-WORDS-1.
- The review-traps skill has the new kind.

The test file now has 45 tests. Mutation checks of this round: 7 applied, 7
caught.

**The re-check of round 1 (1 to fix, Medium; fixed).** The new check of the
head repository compared it with the name that the owner typed. For a renamed
target the open pull request then did not count, and the owner was told to
delete its branch. Now the read stops when GitHub gives the target another
name, and gives that name. A missing name is Not known. Letter case does not
matter, and a test holds that. The test file has 48 tests. The 2 tests of
the stop failed before the fix. Mutation checks: 4 applied, 4 caught (no
compare of the name; a missing name accepted; each of the two compares made
to see letter case). That GitHub answers to an old name is not verified.

The re-check of that commit found one more false sentence (Low): for a
renamed target, each readiness line starts with "GitHub did not answer". The
words were there before, for each other reason that stops the read, and two
other open branches change that file. Filed as SF-READY-READ-ERROR-WORDS-1.

**The security pass** said CLEAN for the branch and for the last commit.
