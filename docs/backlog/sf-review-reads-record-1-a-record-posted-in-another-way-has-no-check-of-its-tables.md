# SF-REVIEW-READS-RECORD-1: a review record that a session posts in another way has no check of its tables

**OPEN.** Filed 2026-12-31 by SF-REVIEW-READS-ALL-1. Kind: design and the guard.

> **Open board** | Open work | 60 | **SF-REVIEW-READS-RECORD-1** | **A review record that is posted without the factory's command counts, also when it leaves out a changed file** |

## What is wrong

`Publish-SfReviewRecord` refuses a report that leaves out a changed file
(design section 5, What a reviewer read). The two Claude cloud reviewers post
with that command. The reader of the records (`Get-SfJobRecord`) does not read
the tables. So a record from the trusted source that was posted in another way
counts with no table:

- a cloud session that posts its report with `gh api`, which its prompt tells
  it not to do;
- a reviewer on the PC, which posts with `gh`. The coordinator starts none
  with the sources that the install writes, because its record does not count.

A check in the reader, or in the guard, changes a refusal of the guard. So it
needs the owner's Claude Security branch scan (AGENTS.md section 5).

## What to decide

- Where the check runs: when the coordinator reads the record at Review, in the
  merge proof, or in both. The guard has the changed files of the pull request
  in the merge proof already. They can differ from the compare that the
  reviewer read, because `main` can move after the review.
- What happens to a record from before the change that has no table.
- What happens to a record whose tables the command took out because the comment
  was too long, and to a record with `FIX FIRST` and a wrong table. The command
  checked both, and each one says so in one sentence.

## What it must prove

- A record with no table, or with a changed file missing, never opens the
  guard, and the reason names the file. Each refusal has a test and a mutation
  check.
- A record that `Publish-SfReviewRecord` posted still counts after `main` moved.
- A job with an older record waits with a reason that the owner can act on.
