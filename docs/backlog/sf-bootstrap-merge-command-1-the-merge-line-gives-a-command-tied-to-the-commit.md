# SF-BOOTSTRAP-MERGE-COMMAND-1: the merge line gives a command that merges only the checked commit

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-VOUCH-2. Kind: code.

> **Open board** | Open work | 30 | **SF-BOOTSTRAP-MERGE-COMMAND-1** | **The owner compares the commit of the bootstrap pull request by eye, so a push just before the merge is not refused** |

## What is wrong

The security pass of SF-BOOTSTRAP-VOUCH-2 (note, Low). The merge line names
the commit that the bootstrap checked, and the owner compares it with the
head on GitHub. A push between the look and the merge is merged too. It needs
write access to the target and exact timing.

`gh pr merge` has the option `--match-head-commit`. A command with that
option and the full commit id ties the merge to the commit.

## What it must prove

- The merge line gives a `gh pr merge` command with the full commit id in
  `--match-head-commit`, when the bootstrap names a commit (test for a pull
  request that this run made, and for one that it found).
- With no full commit id, the line gives no merge command (test).
- A mutation check: a command without the commit id makes a test fail.
