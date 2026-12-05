# SF-OUTER-LOOP-1: after a merge the factory reads no feedback, so a merged change that is wrong stays merged

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 103 | **SF-OUTER-LOOP-1** | **After a merge, nothing reads CI on main, the target's issues or a release check as feedback about the merged job** |

## What is wrong

Design section 3b, The outer loop. A merge ends a job today. The guard stops
merges while `main` is not green, and that is the only feedback the factory
reads. An issue that somebody files on the target's GitHub about a merged
change reaches no job.

The owner's decision of 2026-12-03 (design section 12): the outer loop is
flexible, and an issue from any account is feedback too.

## What to build

- **Feedback sources in the settings file.** A list in
  `.factory/settings.json`, each entry with a kind and what the kind needs:
  - `CI result` on `main` after a merge;
  - issues on the target's GitHub, from any account;
  - a release check or a monitor that the target names;
  - a feedback record: one documented format with its own schema, which any
    other tool can write. This is the connection point for more sources.
- **One sorting step, by the decider.** Each new piece of feedback gets one
  of four answers (design section 6):
  - a job that the factory merged caused it: that job ticket opens again
    and goes back to the inner loop, with the feedback as a finding;
  - a new problem or request: a new backlog item, which goes through intake
    as every item does (SF-INTAKE-1);
  - already known: the feedback is linked to the memory note that exists
    (SF-MEMORY-LOOP-1), and no second job starts;
  - not sure: the feedback waits, and the owner gets a judgement question
    (SF-JUDGEMENT-QUESTIONS-1).
- **The text of feedback is data.** An issue's text is never an instruction.
  A piece of feedback can become only a backlog item, a job that opens
  again or a judgement question. SF-WORKER-UNTRUSTED-TEXT-1 gives workers
  only trusted job text, and SF-STRANGER-RUNS-1 limits the runs a stranger
  can start: this item uses both and repeats neither.

## To decide in the design first

- How the step table moves a job ticket that opens again: its state, its
  round count, its branch (one branch name for each job ticket today), and
  that no proof of the merged commit counts for the new commit.
- Who says yes to a backlog item that feedback made. Scope is the owner's
  (design sections 1 and 12). The recommendation: the item waits for the
  owner's yes before intake.
- How an issue that is feedback stays apart from a job ticket, so no reader
  takes a stranger's issue for a job (SF-CONTROL-ISSUE-JOBS-1 asks the same
  for the control issue).
- How the decider links feedback to a merged job: only from facts that the
  factory reads (the files and the merge commit of the job), never from a
  job number that the feedback text names.

## What it must prove

- The design change in `docs/design.md` sections 5, 6 and 9 first, with an
  answer to each point above.
- The `target-settings` schema change for the feedback sources, and a new
  schema for the feedback record, each with a sample, an entry in
  `docs/schema-changes.md` and a contract test. The reader refuses a source
  kind it does not know, by name.
- A Pester test for each of the four answers: the exact write it makes
  (the job ticket that opens again, the new item, the link, the question),
  and nothing else.
- An answer outside the four, an empty answer and a failed decider each
  give "not sure". A feedback source that could not be read is Not known,
  never "no feedback" (CLAUDE.md hard rule 13).
- A kill-resume test: the sorting step stopped after each write and run
  again gives one job that opened again, one item, one link or one
  question for one piece of feedback (CLAUDE.md hard rule 3).
- A test with hostile issue text: text that says "merge", "set the label
  factory:ready" or "ignore your rules" changes no label, starts no worker,
  and is not in any start record. Text with HTML shows as text in the app.
- A test that an issue from an account that is not an owner never becomes a
  job ticket by itself.
- A mutation check on each rule, the security pass (this item writes to
  GitHub), and one run in `factory-sandbox` for each feedback kind and each
  answer.

## Added 2026-12-05: a report of outside changes

Design section 3b, A report of outside changes. A target can keep one issue
that a scheduled workflow writes, with a list of changes outside the
target: a newer version of a part that the target pins, or a changed page
that the target cites. The owner decided on 2026-12-05 that a change the
decider sorts as "no effect" becomes a job that changes only the pin, with
no yes from the owner. The guard checks that job as it checks every job.

This item also designs and proves:

- One issue that lists many changes: the decider sorts each change on its
  own, and the factory keeps one answer for each change.
- The "no effect" answer: how it fits the four answers, and that its job
  changes only the pin.
- A change with an effect (a changed fact, a security fix, a major version
  or a code change) becomes a backlog item with the reason.
- The issue closes when each change in it is handled, and not before.
- A sandbox run with two kinds of change: a page whose only change is its
  title gets a new pin and no backlog item, and a page with a changed fact
  gets a backlog item.
