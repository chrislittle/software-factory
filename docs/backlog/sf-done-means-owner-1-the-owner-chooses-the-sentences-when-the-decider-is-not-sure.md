# SF-DONE-MEANS-OWNER-1: the owner cannot choose or change the sentences when the decider is not sure

**OPEN.** Filed 2026-12-04 by SF-DONE-MEANS-1. Kind: design and code. Waits for SF-JUDGEMENT-QUESTIONS-1 (SF-DONE-MEANS-INTAKE-1 is done).

> **Open board** | Open work | 106 | **SF-DONE-MEANS-OWNER-1** | **When the decider is not sure what "done" means, the owner sees a reason but cannot choose or change the sentences in the app** |

## What is wrong

Design section 3b, The owner's role: the owner says what "done" means for a
job when the decider is not sure. SF-DONE-MEANS-1 stores a "not sure" answer
with the sentences that the decider proposed. The status comment shows them
in its plain lines, and the job waits for the owner with a reason.

Nothing lets the owner answer:

- The app accepts a status comment of version 3, but it does not show the
  field `doneMeans`. Your actions shows only the reason.
- No action writes the owner's sentences. `Set-SfStatusDoneMeans` keeps the
  first answer, so a stored "not sure" answer never changes.
- At To sort, the job waits again when the owner removes only the label
  `factory:needs-owner` (SF-DONE-MEANS-INTAKE-1). The owner must also set
  Ready by hand. Each start record then says
  `What "done" means: Not known. The decider is not sure.`

## What to build

- In Your actions, a job with the answer "not sure" shows the proposed
  sentences as a judgement question (SF-JUDGEMENT-QUESTIONS-1): use them,
  or change them.
- The owner's answer goes to GitHub through the owner's actions of the app
  (SF-APP-ACTIONS-1). It counts only from an owner of the settings file.
- The coordinator stores the owner's sentences as the answer `written`. The
  rules for a sentence are the same (`ConvertTo-SfDoneMeans`).
- In every other case, Your actions does not show the sentences.
- Decide in the design first: if the owner can change sentences that the
  decider wrote, and what the reviewers of a later round then check against.

## What it must prove

- The design change in `docs/design.md` section 4 first.
- A node test: a job with the answer "not sure" shows the proposed
  sentences in Your actions. A job with the answer `written` or `none` does
  not.
- A Pester test: the owner's sentences replace a "not sure" answer one
  time, and a second run changes nothing (CLAUDE.md hard rule 3).
- A Pester test: sentences from an account that is not an owner are not
  used.
- A Pester test: owner sentences that break a rule are not stored, and the
  app says which rule failed.
- A mutation check on each rule, and one run in `factory-sandbox`.
