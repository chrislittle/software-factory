# SF-PR-REVIEW-RECORD-1: a reviewer that reads only a pull request has no path to a record the guard reads

**OPEN.** Filed 2026-12-05 by SF-RECORD-WRITE-1 (review round 1). Kind: design and code.

> **Open board** | Open work | 95 | **SF-PR-REVIEW-RECORD-1** | **A Copilot code review never counts, so a job with that reviewer waits at Review** |

## What it is

SF-RECORD-WRITE-1 decided that each reviewer posts its own record: one
comment on the job ticket, with the verdict first line and the record line
of its start record as the last line (design section 5, Who writes each
record). The coordinator never posts a record for a reviewer.

A reviewer that reads only a pull request (Copilot code review) cannot do
that. The design offers it to an owner who has only GitHub Copilot (design
section 5, the options for the reviewer's identity, option c, and section
13). It writes a pull request review. It reads no start record, and it
posts no job ticket comment with a record line. So no part turns its
review into a record, the merge proof finds no review, and the job waits
at Review.

Decide the path, without a coordinator that posts a record:

- the record reader also reads a pull request review, bound to its
  `commit_id`, from a trusted source of the kind `reviewer`; or
- another way that the review bake-off (SF-REVIEW-BAKEOFF-1) measures.

The verdict words, the gaming answer and the source rules of design
section 5 still hold. So does the rule of the tables (design section 5, What a
reviewer read; SF-REVIEW-READS-ALL-1): a review counts only when it names each
changed file. No measurement says if Copilot code review can write that table,
so the path must say what counts for it. SF-COPILOT-REVIEW-SOURCE-1 holds the risk that a
builder changes the review instructions in its own branch.

## What it must prove

- A design change in section 5 first: where the verdict, the gaming answer
  and the commit of a pull request review come from, and who may write it.
- A Pester test: a pull request review of the chosen shape, from the
  trusted source, on the head commit, reaches the guard as a review; one on
  an older commit, or from another account, does not.
- In the sandbox: one Copilot code review is read back as a review for one
  pull request, with the date of the run.
