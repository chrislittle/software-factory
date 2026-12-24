# SF-BOOTSTRAP-BASE-RACE-1: the default branch can move between the bootstrap's read and its write

**DONE 2026-12-24.** PR: fix/sf-bootstrap-base-race-1-build-on-the-commit-that-was-read.
Filed 2026-11-29 by the review of SF-ACTIONS-BOOTSTRAP-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-BOOTSTRAP-BASE-RACE-1** | 2026-12-24. **The bootstrap builds its pull request on the commit it read, not on a later push that the plan did not see.** |

## What is wrong

The bootstrap reads the target (`Read-SfBootstrapTarget`), plans, and then
`New-SfBootstrapPullRequest` reads the head of the default branch again and
builds its one commit on that head with `base_tree`. If somebody pushes to
the default branch between the two reads, the plan was made from an older
tree:

- a file of the module copy that the push changed is written over by the
  planned text, though the plan would have said "the owner changed it";
- a planned removal of a file that the push already removed makes GitHub
  refuse the tree ("Returns an error if you try to delete a file that does
  not exist", https://docs.github.com/en/rest/git/trees#create-a-tree, read
  2026-11-29), and the run stops with a failed write.

The window is short (seconds), and the pull request is still reviewed and
merged by the owner, so nothing reaches the default branch unseen.

## What it must prove

- The pull request step builds its commit on the exact commit the plan
  read (the read keeps the head commit id), or reads the head again and
  stops when it moved: with a Pester test for each path.
- A mutation check: a moved head with the check removed makes the test fail.

## Done (2026-12-24)

**What changed.** The first of the two ways above: the bootstrap builds on
the commit that the plan read.

- `Read-SfBootstrapTarget` reads the head commit id of the default branch
  once (`Read-SfBootstrapHead`). It reads the file list by the tree id of that
  commit, and each file text at that commit id. It returns the id as
  `headCommit`.
- `New-SfBootstrapPullRequest` has a new parameter `-BaseCommit`. It takes the
  tree of that commit as the base tree and that commit as the one parent. It
  does not read the head of the branch again.
- A missing or malformed commit id or tree id is Not known, and the run
  stops. Nothing falls back to a read by the branch name. The pull request
  step checks the id before it makes the control issue.
- A repository with no commit: only HTTP 409 for the tree is measured
  (SF-BOOTSTRAP-1), and the answer for the head read is not verified. So when
  the head read answers HTTP 404 or 409, the code asks for the tree by the
  branch name. HTTP 409 there means "no commit". After any other answer, the
  failed head read stops the run.
- Design section 13 (steps 1 and 5) and section 14.5 say this.

Why not "read again and stop when it moved": a second check leaves a shorter
window open, between the check and the write. A build on the read commit has
no window, and the owner does not have to run it again.

**What a moved branch means now.** The pull request starts from the older
commit, so the push is not in the bootstrap's commit. Not verified: that
GitHub shows a conflict and refuses the merge when both change the same lines
(SF-BOOTSTRAP-PIN-SANDBOX-1). If a force push took commits out of the default
branch during the run, the bootstrap's commit still has them as ancestors. A
merge commit then brings them back into the default branch. The old code did
not have this case, because it built on the head after the force push. A
second run stops on such a pull request, as before: its commit does not start
from a commit of the default branch.
SF-BOOTSTRAP-CONFLICT-1 holds the words for the owner in both cases.

**Not changed.** The compare that tells whether the default branch holds the
parent of an open bootstrap pull request still names the branch. It decides
no file text. `Test-SfFactoryReady` uses the same read, so its lines now come
from one commit too.

**Tests.** `tests/unit/BootstrapRun.Tests.ps1` (79 after the review): a run with a fake GitHub
whose default branch moves after the read (it failed on the old code, which
built on the later push); one head read, and the tree and each file text at
that commit; missing and malformed ids in the read and in the write; the
repository with no commit; the failed head reads. The mocks in
`ActionsBootstrap.Tests.ps1`, `CopilotStartBootstrap.Tests.ps1` and
`InstallNovice.Tests.ps1` answer the new reads.

**Mutation checks: 17 applied, 17 caught.** Files read at the branch name;
the tree read at the branch name; the commit id, the tree id and
`-BaseCommit` each not checked; the pull request step reads the head again;
another parent; no base tree; `headCommit` not returned; the run gives no
`-BaseCommit`; HTTP 404 or 409 for the head alone read as "no commit"; any
failed tree read as "no commit"; HTTP 409 for the tree not read as "no
commit"; any failed head read asks the tree; HTTP 404, and HTTP 409, for the
head not asked further; the refused commit named as a write.

**Not verified.** GitHub's documentation could not be read from this session
(the network does not allow it), and no sandbox run was made.

**New items.** SF-BOOTSTRAP-PIN-SANDBOX-1 (the sandbox run) and
SF-BOOTSTRAP-CONFLICT-1 (the bootstrap says what to do with a conflict).

**The review, round 1.** Each finding and what was done:

1. A commit with no file list was read as an empty target. Fixed: with a
   commit, an answer that is null, has no `tree`, or has a `tree` that is not
   a list is Not known. An empty list is a commit with no files. The same
   shape in the two file text reads is fixed in one function,
   `Read-SfBootstrapFileText`: no `content` is Not known, and an empty
   `content` is an empty file only when the answer says size 0. The other
   reads of the function already stop on a null answer.
2. The sentences about a conflict had no source. They now say "not
   verified", and SF-BOOTSTRAP-PIN-SANDBOX-1 holds the case.
3. No test held `recursive` of the tree read. One does now.
4. The force push case is in design section 13 and above.
5. A commit id that the pull request step refuses was reported as a failed
   read from GitHub. The step now has the kind `check`, and the report says
   that a check of the bootstrap failed.
6. The review-traps skill has the new kind.

**Mutation checks of round 1: 16 applied, 15 caught.** The survivor removed a
test for a missing size that the next test already covers, so that term is
gone from the code. Caught: the file list not checked; a null answer read as
an empty target; a `tree` of any type; an empty list refused; `recursive`
left out; the file text not checked; a content of any type; any size read as
an empty file; an empty file refused; a text read at no commit; the text of
the pull request, and of the default branch, read at another commit; the
refused commit named as a read; the report does not know a check; the report
says that GitHub said it.

**The re-check of round 1** said SHIP, with one note. A file with no text in
the open bootstrap pull request stopped the whole read, so the owner lost
the line "The bootstrap did not make it, or it changed", and the readiness
check lost the target. Fixed: that file alone has no text, and the plan
refuses the pull request as before. A failed read still stops. Mutation
checks: 3 applied, 3 caught (the stop back for that file; a failed read taken
as no text; an empty text in place of no text).
