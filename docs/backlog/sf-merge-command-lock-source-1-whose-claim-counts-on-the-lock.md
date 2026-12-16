# SF-MERGE-COMMAND-LOCK-SOURCE-1: the owner decides whose claim on the lock issue the merge command can post

**OPEN.** Filed 2026-12-16 by SF-MERGE-COMMAND-LOCK-1. Kind: decision.

> **Open board** | Waiting on the owner | 23 | **SF-MERGE-COMMAND-LOCK-SOURCE-1** | **The coordinator does not count a claim from the merge command, so the merge command cannot take the lock** |

## What it is

SF-MERGE-COMMAND-LOCK-1 needs the merge command to claim the coordinator's
lock for a job before its merge call (design section 5, The lock). The
coordinator must count that claim, or the lock keeps nothing apart.

The lock counts a comment only when its login AND its GitHub App match a
trusted source of kind `coordinator` (`Get-SfLockDecision` and
`Test-SfLockClaimBetween` in
`src/SoftwareFactory/Private/coordinator/CoordinatorLock.ps1`, through
`Test-SfTrustedCommentAuthor`). On the cloud scheduled task host the
coordinator posts as the owner's account through the GitHub App `claude`
(measured 2026-11-29, SF-ROUTINE-PROBES-1).

The merge command runs `gh` on the owner's PC. Its comment has the owner's
account and no GitHub App. Not verified: what `performed_via_github_app` is
for a comment that `gh` posts with the owner's sign-in. The factory has no
measurement of it.

`tests/unit/CoordinatorLock.Tests.ps1` holds an earlier decision: a claim or
a release from "the coordinator account with no GitHub App (the owner by
hand)" counts for nothing. So the merge command's claim counts for nothing
today, and the coordinator acts beside it.

## The choices

1. **A new trusted source kind, `mergeCommand`.** The settings file names the
   merge command's account and GitHub App (none). The lock counts claims of
   kind `coordinator` and `mergeCommand`. The owner's account with no GitHub
   App counts only when the settings file names it. This is a schema change
   of the per-target settings file (a new `schemaVersion`).
2. **Reverse the rule.** The lock counts a claim from a coordinator login
   with no GitHub App. No schema change. A PC builder that runs `gh` as the
   owner's account can then also post a claim or a release.
3. **Keep the merge command off the lock.** The race of
   SF-MERGE-COMMAND-LOCK-1 stays: the status comment can say CI for up to an
   hour after a merge, and the record-merge step heals it.

The merge job of the merge workflow (SF-MERGE-WORKFLOW-1) runs the merge
command as the merge GitHub App. Choices 1 and 2 also need a rule for that
identity. The GitHub Actions coordinator host uses a concurrency group, not
the comment lock, so a claim on the lock issue keeps nothing apart there.

## What it must prove

- The owner chooses 1, 2 or 3, and the choice is written in
  `docs/design.md` (section 5, The lock).
- For 1 or 2: a measurement in `factory-sandbox` of the user login and
  `performed_via_github_app` of a comment that `gh` posts from the owner's
  PC.
- For 1 or 2: a test in `tests/unit/CoordinatorLock.Tests.ps1` that a
  coordinator run does not hold the lock while the merge command's claim is
  the lowest, and a test that every other account still counts for nothing.
- Then SF-MERGE-COMMAND-LOCK-1 is built on the chosen rule.
