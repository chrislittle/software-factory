# SF-REVIEW-READS-ALL-1: a builder and a reviewer read each changed file in full, and the review shows it

**OPEN.** Filed 2026-12-31. Kind: code. Built once, not merged: see the last section.

> **Open board** | Open work | 1 | **SF-REVIEW-READS-ALL-1** | **A review can skip a changed part and nobody sees it. The built rule asks for each file in full, which a large file makes impossible. It changes to: each changed line, its section and its users, with a list that the factory checks** |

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

## Done (2026-12-31)

**What changed.**

- A report of the reviewer or of the security reviewer has a table
  `files-read` with one row for each changed file. The report of the reviewer
  also has a table `claims`. The form is in design section 5, "What a reviewer
  read".
- `Publish-SfReviewRecord` checks the tables against GitHub's list of changed
  files before it posts the record. The first run refuses a wrong table with each
  problem and the form, and posts nothing. A second run posts only `FIX FIRST`
  with a wrong table. Thus a wrong table never counts as SHIP or CLEAN.
- A list that GitHub did not give, or that can be cut (300 files or more), is
  Not known. Nothing is posted, and the job waits for the owner.
- `part` and `not-proved` are refused with a passing verdict only. With
  `FIX FIRST`, the claims table is not checked.
- `tools/Test-SfReviewReport.ps1` applies the same rules to a report in this
  repository, with the list of Git.
- The builder, the reviewer and the security reviewer of this repository and
  of a target have the same reading rule. The two cloud reviewer prompts have
  the form of the tables.
- The app removes the tables before it reads the findings of a report.
- The reason for a change of 300 files or more now tells the owner to split
  the item. A risk label did not help there.

No refusal of the guard, no permission, no token and no key path changed.

**Tests.** New: `ReviewTable`, `ReviewReportTool`, `ReadingRule`. Changed:
`ReviewRecord`, `AppJobEvents`, `BranchRisk`, `CloudReviewerRoutine`,
`Coordinator`, `StepTable`, `JobReader`, `AgentGuide` (the security reviewer leaves no document out now).

**Mutation checks.** 58 applied, 58 caught. Three survived at first: names that
differ only in case, and the two errors of the tool (Git gave an error, and the
list is Not known). A new test and an exact message in a test catch them now.

**Not proven, and not covered.**

- The table is what the reviewer says that it read. No rule can check that it
  read the file, or that it left out no claim.
- Nothing ran in the sandbox. The read of the changed files from a cloud
  reviewer session, and a table that a real model writes, are not measured.
- A record that is posted in another way has no check of its tables
  (SF-REVIEW-READS-RECORD-1, new).
- Copilot code review has no record yet (SF-PR-REVIEW-RECORD-1).
- No rule checks what the builder read.

**Older targets.** The check starts for each target when this change is
merged. A reviewer with older agent files gets one refusal that prints the form
and the missing files. If a report that passes is refused again, the job waits
for the owner. The
steps of the owner are in action 23 of `docs/owner-actions.md`.

### The review, and what happened to each finding

The review of 8ea6de8a said FIX FIRST: 4 to fix, 3 notes. All are fixed here.

1. **A file whose name has a quote could not be read in full.** The reviewer now
   takes the id of the file from `git diff --raw --no-abbrev`, and `git show
   <id>` shows it whole. The review proposed `git diff -U1000000`. That command
   shows nothing of a file that was only moved or got another mode, so the id is
   used. The prompt and the agent file now say one thing: a file that cannot be
   read is no finding, and it starts no builder round.
2. **A comment had no size check.** More than 60,000 bytes is refused, with the
   length, the limit and the way to shorten it. The limit of GitHub is not
   verified. The second run (`-SecondTry`) takes the checked tables out.
3. **A job with a `risk:` label and 300 files or more started a review that
   could give no record.** The coordinator now reads the count for that job too,
   and the reason says: split the item. SF-BRANCH-RISK-LARGE-1 says so.
4. **The design said that the verdict stays in a correction.** It can change from
   a pass to `FIX FIRST`.
5. Note: with `FIX FIRST`, a wrong claims table refuses nothing. The second run
   posts the report as `FIX FIRST` also with a wrong table of the files. In each
   other case the findings go below the end record.
6. Note: `-Recheck` asks for no file that a merge of `main` brought.
7. Note: a changed submodule has the word `submodule`.

The app needs no new word. It shows the reason of the coordinator, and it reads
the findings of a comment that has no table or a wrong table.

The new trap kind (a rule demands what the prompt forbids) is in review-traps.

**Mutation checks of this round.** 33 applied, 33 caught.

**Not proven.** GitHub's count of changed lines for a submodule is not measured.
Git gives 2 for a changed one, and the check takes 0 to 2.

## Not merged: the rule changes (2026-12-31)

This item is OPEN again. The build at bc194d65 asks for each changed file in
full, and that does not work for a large file:

- `tests/unit/Coordinator.Tests.ps1` (829 KB) and `docs/design.md` (782 KB) do
  not fit in one reviewer session. 36 of the last 40 merges into main changed a
  file over 400 KB. The check refuses a pass with a `part` row, so nearly each
  job would wait.
- Two reviewers said so in their tables. The security pass has no verdict.
- Anthropic's guidance (Effective context engineering for AI agents, and Claude
  Code best practices, read 2026-12-31) says to give the smallest set of useful
  context. Neither page says to read whole files.

**The owner's decision (2026-12-31, "Yes"):**

1. Read every changed line, and the whole function or section around it.
2. Read the code that uses it.
3. Trace each new sentence or label to the code that proves it.
4. List what was read and what was not, with line ranges. The factory compares
   the list with the diff, and refuses a review that misses a changed line.

A small file is normally read whole.

**Also to do:**

- The full suite at bc194d65: 1 failed, 12,651 passed. `JobPullRequest.Tests.ps1`,
  "the default branch, just before the POST", fails each time on this branch and
  passes on main (433b74d3).
- The help at `CoordinatorJob.ps1:988` still says that `riskCompare` is given
  with no `risk:` label.
- `docs/design.md:1906-1912`: "A job whose reviews are done goes on" holds only
  with a `risk:` label.
