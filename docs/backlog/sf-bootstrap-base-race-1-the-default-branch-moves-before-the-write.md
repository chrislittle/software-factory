# SF-BOOTSTRAP-BASE-RACE-1: the default branch can move between the bootstrap's read and its write

**OPEN.** Filed 2026-11-29 by the review of SF-ACTIONS-BOOTSTRAP-1. Kind: code.

> **Open board** | Stage 1: pieces | 46 | **SF-BOOTSTRAP-BASE-RACE-1** | **A push to the default branch during a bootstrap run can be written over by the bootstrap pull request** |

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
