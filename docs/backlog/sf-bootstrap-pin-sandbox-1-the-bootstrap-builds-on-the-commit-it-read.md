# SF-BOOTSTRAP-PIN-SANDBOX-1: a sandbox run shows that the bootstrap builds on the commit it read

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-BASE-RACE-1. Kind: probe.

> **Open board** | Stage 2: flows | 55 | **SF-BOOTSTRAP-PIN-SANDBOX-1** | **No sandbox run yet: the bootstrap reads and builds at one commit while the default branch moves** |

## What it is

Since SF-BOOTSTRAP-BASE-RACE-1 the bootstrap reads the head commit of the
default branch once, reads the files at that commit, and builds its pull
request on it. Tests with the boundary mocked prove what the bootstrap asks
GitHub for. No run has measured GitHub's answers:

- the answer for the head of the default branch
  (`git/ref/heads/<branch>`) in a repository with no commit. The code takes
  HTTP 404 or 409 there as a reason to read the tree, and only HTTP 409 for
  the tree as "no commit" (measured 2026-11-29, SF-BOOTSTRAP-1). Any other
  answer stops the run as Not known;
- the file list that `git/trees/<tree id>` gives for the tree id of a commit;
- a new branch and a pull request from a commit that is no longer the head
  of the default branch;
- what GitHub shows and does for that pull request when the later push and
  the bootstrap change the same lines of one file. The design expects a
  conflict and a refused merge, and that is not verified;
- the reads of the open bootstrap pull request (SF-BOOTSTRAP-VOUCH-2): the
  `sha` of its one entry in the commit list, and the file trees of that
  commit and of its parent.

## What it must prove

- In an empty sandbox repository, the bootstrap stops with "has no commit",
  and the answer for the head read is written down with its date.
- In a sandbox repository, a push to the default branch lands after the
  bootstrap's read and before its write. The parent of the bootstrap's commit
  is the commit that was read, and the pull request does not remove or change
  the push.
- The same run again, with a push that changes a line that the bootstrap also
  changes. What the pull request shows, and the answer to a merge, are written
  down.
- A second run finds the pull request of the first run unchanged, and its
  merge line names the head commit that GitHub shows. After a push to
  `factory/bootstrap`, the next run does not vouch for the pull request.
- The measured answers and their date go into `docs/design.md` section 13.
