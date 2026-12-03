# SF-MEMORY-LOOP-1: a fix verdict or a job that opens again teaches the factory nothing, so the same defect comes back

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 104 | **SF-MEMORY-LOOP-1** | **Nothing keeps what a review found, so the next builder makes the same mistake and the owner is never asked for a rule** |

## What is wrong

Design section 3b, The memory loop. A fix verdict goes to the builder of
that job and then is history. No part of the factory reads the verdicts of
many jobs together. So a kind of defect that reviews find again and again
never becomes a rule or a check.

## What to build

1. **Memory notes.** Each fix verdict, each guard refusal that needs the
   owner and each job that opens again (SF-OUTER-LOOP-1) gives one memory
   note: what was wrong, in one or two plain sentences, and the job it came
   from. A note is a file in the target repository (design rule 4), never
   in a session or an agent's own memory folder.
2. **Proposed rules.** An agent reads the notes, puts them into groups, and
   writes one proposed rule for each group, in plain words by the
   owner-words skill. The proposal names the notes it came from.
3. **The owner says yes or no** to each proposed rule in the app, in Your
   actions. GitHub holds the answer (SF-APP-ACTIONS-1 is the app's writes).
4. **A check for each yes.** For each approved rule, an agent writes the
   rule into the target's rule files and writes its check: a lint, a test
   or a line in the review rules. That change is a job. The reviewers and
   the guard check it as every job.
5. **Already known.** The sorting step of the outer loop links new feedback
   to a note that exists (SF-OUTER-LOOP-1).

**A rule never makes the guard weaker.** A proposed rule cannot remove a
refusal of the guard, a path of the floor of risky paths or a trusted
source. The target's rule files are on the floor of risky paths (design
section 5), so each rule change gets the security pass. A reviewer reads its
rules from `main` (SF-REVIEWER-RULES-FROM-MAIN-1), so a rule counts only
after its merge.

SF-APP-PROPOSE-CHANGE-1 lets the owner propose a change to a setting from
the app. This item is the other direction: the factory proposes, and the
owner answers.

## To decide in the design first

- The folder of the memory notes, and what writes them: a note is a commit
  in the target, so it needs a writer with a job or its own pull request.
- When the agent makes groups: after a count of new notes, or at a time.
- The text of a note comes from a review of code that a builder wrote, so
  it is untrusted text for the agent that reads it.

## What it must prove

- The design change in `docs/design.md` first, with an answer to each point
  above.
- A schema for the memory note and for the proposed rule, each with a
  sample, an entry in `docs/schema-changes.md` and a contract test.
- A Pester test: one fix verdict gives exactly one note, and a second run
  gives no second note (a kill-resume test, CLAUDE.md hard rule 3).
- A test: a proposed rule with no owner answer, or an answer from an
  account that is not an owner, changes nothing. Only a yes starts the job
  that writes the rule and its check.
- A test for each thing a rule must not do: a proposed rule that removes a
  guard refusal, a floor path or a trusted source is refused, with the
  reason said. One mutation for each.
- A test that every guard decision is the same before and after a rule is
  approved, for the same merge proof.
- node tests of the yes and no dialog: Cancel and Escape write nothing
  (CLAUDE.md hard rule 10), and a failed write shows Not known.
- One run in `factory-sandbox`: three jobs get the same kind of fix
  verdict, one rule is proposed and approved, its check merges, and a
  fourth job with that defect fails the new check.
