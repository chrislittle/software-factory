# SF-REVIEW-READS-ALL-1: a builder and a reviewer read each changed file in full, and the review shows it

**OPEN.** Filed 2026-12-31, asked for by the owner. Kind: design, agent rules and product code.

> **Open board** | Open work | 2 | **SF-REVIEW-READS-ALL-1** | **No rule makes a builder or a reviewer read each changed file in full, and no review report shows what the reviewer read** |

## What is wrong

In another project of the owner, a defect passed the build and the review,
because both read only a part of the code. This repository has the same gap:

- The saved agents and the review-rules skill say to trace each reader of what
  a change writes. They do not say to read each changed file in full.
- A review report has no list of what the reviewer read. A review that skipped
  a file looks the same as one that did not.
- Only the claims of the Done section must be traced to the code. A new
  sentence, label or claim in the app, a guide or a message need not be.
- The agent files that the factory puts in a target have weaker rules than the
  ones of this repository, and each target gets them.

## Decided 2026-12-31 by the owner

1. A builder and a reviewer read each changed file from its start to its end,
   and the code that uses what the change writes.
2. Each review report has a required table: each changed file, read in full or
   not; and each new sentence, label or claim, with the line of code that proves
   it.
3. The factory checks the table. A review that leaves out a changed file does
   not count.

This holds here and in each target.

## What to decide in the design first

- The exact form of the table, which the factory can read with tested rules.
  A deleted, renamed, binary, generated or very large file each needs its answer.
  A file that the reviewer did not read in full is stated with a reason, and
  what the factory does with it is a rule.
- Where the check runs. Find how the record of a review is posted and read
  today, for each kind of reviewer (the cloud, the PC, GitHub Copilot), and use
  that. A list of changed files that GitHub could not give, or gave only in
  part, is Not known: never "complete".
- A reviewer whose report the factory cannot shape, such as Copilot code
  review: say what the factory knows about it, and what it does not.
- A target with older agent files or prompts: its jobs must not stop with no
  reason that the owner can read.

## What it must prove

- A report with no table, with a changed file missing, or with a file that is
  not in the change is refused with a reason that names the file, and it never
  counts as SHIP. Each refusal has a test and a mutation check.
- A complete report passes, also with a renamed and a deleted file, and with a
  file name that has a space or a letter outside ASCII.
- A re-check of one commit after a verdict has its own rule for the table.
- The security pass has the same reading rule.
- The builder, the reviewer and the security reviewer of this repository and
  of a target have the same rules. A test holds them together.
- The table proves what the reviewer says that it read. It does not prove that
  the reviewer understood it. The design and the guide say so.
