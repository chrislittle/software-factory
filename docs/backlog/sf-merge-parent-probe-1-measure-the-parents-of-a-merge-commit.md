# SF-MERGE-PARENT-PROBE-1: measure the parents of the merge commit that the merge call makes

**OPEN.** Filed 2026-11-30 by SF-READY-PROOF-1. Kind: probe.

> **Open board** | Stage 1: pieces | 102 | **SF-MERGE-PARENT-PROBE-1** | **The merge command can say that main changed when it did not, if GitHub merges by rebase** |

## What it is

After a merge call that merged, the merge command reads the merge commit and
compares its parent on main with the main the guard checked
(SF-READY-PROOF-1). It takes the one parent that is not the pull request's
head commit, because GitHub's "Get a commit" page does not give the order of
the parents (read 2026-11-29).

The merge call sends no `merge_method`. GitHub's "Merge a pull request" page
lists merge, squash and rebase, and gives no default (read 2026-11-29). With
a merge or a squash, the parent on main is main's head. With a rebase of more
than one commit, the commit GitHub gives has another rebased commit as its
parent: the merge command then says "main changed after the guard checked"
when it did not. Nothing merges or changes because of that line.

## What it must prove

- In `factory-sandbox`, a merge through the merge command of a pull request
  with two commits: record the merge call's answer and the merge commit's
  parents (names redacted) as a fixture, and say in design section 5 which
  merge method GitHub used.
- If GitHub can rebase: the merge call sends `merge_method` merge, or the
  compare reads the rebase case, with a Pester case on the recorded answer.
