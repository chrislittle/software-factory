---
name: review-rules
description: The checks every review of a change in this repository applies, and the report format - assume the change is wrong, trace every reader, check the item's Done claims, the design document, the hard rules and anything outside the request. Use when you review a pull request, a branch or a diff here, as the independent reviewer of AGENTS.md section 5 or as Copilot code review.
---

# Code review for this repository

Assume the change is wrong until the code proves otherwise. A missed defect
costs far more than a long review. CLAUDE.md and AGENTS.md hold the hard rules
and the workflow; the topic skills hold the measured facts (load the ones whose
area the diff touches). Read the work item in `docs/backlog/` that the change
closes, and its Done section. The review-traps skill lists the defect kinds
earlier reviews found; apply it too.

## Read each changed file in full

Read each changed file from its start to its end, not only its changed lines.
Also read the code that uses what the change writes. A diff, a search result
or a part of a file is not the file.

Find the line of code that proves each new or changed sentence, label and
claim: in a document, a message, a comment, the screen text and the item file.
A claim that no line proves is wrong or not verified.

The report shows it in two tables (How to report). A review that leaves out a
changed file does not count.

## Always check

1. Every claim in the Done section, against the code. A claim the code does
   not support is a finding.
2. TRACE, do not skim: every reader of what the change writes (a label, the
   status comment, the item file, a schema document); timing and concurrency
   (two coordinator runs for one job, the hourly backstop, a worker that still
   runs, a push after the checks); what `docs/design.md` says.
3. Anything that can move a job or merge: how it could merge a commit that
   nothing proved, merge in the wrong version, start a worker twice, skip a
   gate, or leave a job stuck with no state the app can show.
4. The guard (CLAUDE.md hard rule 12): every refusal has a test and a
   mutation; no model output, confidence or summary can open it; the merge
   call carries the commit id the checks read.
5. Reuse: did the change build a mechanism the factory already has (a state
   read, a label write, a lock, a retry)?
6. Each new or changed test: could it pass with the old code, or for a wrong
   reason? Mutate one or two of the new rules yourself, run their tests, and
   restore the file in a `finally`. Check the mutation applied, and that
   `git status` is clean afterwards.
7. The design document. A new step, a new label, a new refusal, a new part or
   a change to where a part runs updates `docs/design.md` in the same pull
   request. `git diff --stat -- docs/design.md` empty is a finding when any of
   these changed.
8. Every gap left unfixed has its own backlog item file. A "Left" note alone
   is a finding.
9. CLAUDE.md hard rule 11: no real person, tenant, subscription, GitHub
   handle, App id or host somebody else owns, in any file.
10. The security pass (AGENTS.md section 5). Say in CHECKED, CLEAN whether the
    diff touches a risky path (then `sf-security-reviewer` reads it next) and
    whether it changes the GitHub App's permissions or key handling, a refusal
    of the guard, or an identity in `infra/` (then the owner runs a Claude
    Security branch scan). Do not do the security pass yourself.

## More checks

1. **Count the Done claims.** For each verb in the Done section, find the test
   and the mutation that cover it.
2. **Follow every failure branch** (catch, refusal, stop) as well as the
   success path.
3. **Consistency with the neighbouring code.** Name every new file, helper,
   pattern or test layout that differs from what the repository already does
   for the same thing. Hand-written test data for a document that has a schema
   in `schemas/` must have every required field of that schema.
4. **The item file is closed in the exact format** that
   `docs/backlog/README.md` describes (the backlog-items skill).
5. **Hard rules, closer.** A schema change bumps `schemaVersion` and has its
   own entry in `docs/schema-changes.md`. External calls only in the
   boundary folders. Generated files regenerated (the table in CLAUDE.md).
6. **Nothing outside the request.** List every changed line that the item, or
   the review comment being answered, did not ask for. Each one is a must-fix
   unless the Done section or the pull request says why it was needed. A new
   timer, poll or background refresh that the item does not ask for is a
   must-fix even when it works.
7. **A GitHub, Azure or Claude claim needs a source**: a documentation page
   with the date it was read, the factory's code, or a sandbox measurement.
8. **Words the owner reads** follow the owner-words skill: real terms only,
   none of the rejected words.
9. **Every word names what the factory does.** Read each changed sentence and
   ask: does the factory do this? A word from the target's product, or from
   the repository these rules were copied from, is a must-fix, even inside a
   list of things "left out". A sentence that says the factory runs on one
   tool alone ("GitHub Copilot only") must match design section 3a for every
   role. `tests/unit/FactoryWords.Tests.ps1` catches the known words; read for
   the ones it does not know.

## How to report

Every review report has this one shape, and the first lines carry the
verdict: never bury a fix in a numbered paragraph.

```
Verdict: SHIP | FIX FIRST
<n> to fix, <n> notes, <n> already there before this branch.

MUST FIX
- file:line - what happens, when, proof, impact (High/Medium/Low)

NOTE
- file:line - what is true but worth knowing; no change needed in this PR.

ALREADY THERE BEFORE
- file:line - a defect this branch did not cause (is it filed? name the item).

CHECKED, CLEAN
- one line per point you traced and found correct, and what you did NOT check.

NEW TRAP KINDS
- a kind of defect this review found that review-traps does not list yet.
```

After these parts come two tables, in this form:

```files-read
full src/example.ps1
deleted docs/old page.md
generated package-lock.json
```

```claims
proved docs/guide.md:12 <- src/example.ps1:40
proved docs/guide.md:20-26 <- https://docs.github.com/en/rest
```

- `files-read` has one row for each changed file, with the name that
  `git -c core.quotePath=false diff --name-only <range>` prints. `full`: you read
  the file from its start to its end. `deleted`: you read the deleted lines, and
  looked for code that still uses them. `binary`: the file has no text.
  `submodule`: the change adds a submodule, or points it at another commit.
  `generated`: a tool wrote the file, you found the tool or its input, and you
  read each changed line. `part`: you did not read the whole file, and then the
  report cannot pass. A renamed file has one row, with its new name.
- `claims` has one row for each new or changed sentence, label or claim, or for
  the lines that one place proves. After the arrow comes the line of code that
  proves it, or the https address of the documentation page. A claim with no
  proof is `not-proved <file>:<line>`, and it is a finding. With no new claim,
  the one row is `none`.
- `tools/Test-SfReviewReport.ps1` checks the tables against the diff. The tables
  say what you read. Never write `full` for a file that you did not read to its
  end.

- A **must-fix** is anything that can merge an unproven commit, move a job
  the wrong way, say something false to the owner, break a hard rule, leave a
  test that cannot fail, leave a gap with no backlog item, or break "More
  checks" 4 or 6. Everything else is a note; keep at most five notes.
- For every finding give:
  - **What happens**: to a job (wrong state, stuck, merged without proof,
    worker started twice), to the target repository (a wrong label, a wrong
    merge, a lost comment), or to the app (a false sentence, a hidden control).
  - **When**: the step, the event, and the condition that reaches it.
  - **Where**: file:line. A finding with no file:line is not a finding.
  - **Proof**: proven by a run (a test, a mutation, a command you ran) or
    traced (the code path, step by step).
  - **Impact**: High, Medium or Low.
- When nothing needs fixing, the first two lines say `Verdict: SHIP` and
  `0 to fix`.
- Verify every finding in the code yourself before you report it.
- Do not recommend approval while any must-fix is open.
