# SF-COPILOT-REVIEW-SOURCE-1: a builder can change the instructions that Copilot code review reads

**OPEN.** Filed 2026-11-29 by SF-VERDICT-SOURCE-1. Kind: design and code.

> **Open board** | Open work | 93 | **SF-COPILOT-REVIEW-SOURCE-1** | **Copilot code review reads its instructions from the job branch, which the builder writes** |

## What it is

Design section 5 (One identity for each role) names Copilot code review as
the reviewer for an owner with only GitHub Copilot. Its reviews come from
Copilot, not from the owner's login. But GitHub says "Copilot reads
instructions from the pull request's head branch" (About Copilot code
review, https://docs.github.com/en/copilot/concepts/agents/code-review, read
2026-11-29). The builder writes the head branch. So a builder can add or
change `.github/copilot-instructions.md` or a file in
`.github/instructions/`, and so change what Copilot says, a SHIP too.

The guard needs a rule for this before a Copilot verdict counts: for
example, a Copilot verdict does not count on a branch that changes a review
instruction file. The account name of a Copilot review is not given in that
page (not verified).

Open question (SF-VERDICT-SOURCE-1 review): do the Copilot cloud agent (a
builder) and Copilot code review (a reviewer) post with one login? If they
do, a Copilot builder can write a verdict with the login of Copilot code
review, and the guard must count that login as a builder's login. Not
verified; a sandbox measurement decides it.

## What it must prove

- A sandbox measurement of the login of a Copilot cloud agent comment and
  of a Copilot code review; the design says whether they differ.

- `docs/design.md` section 5 names the Copilot reviewer's login, from a
  sandbox measurement, and the guard's rule for instruction files.
- A Pester test: a Copilot verdict on a branch that changes a review
  instruction file is refused; a mutation check.
