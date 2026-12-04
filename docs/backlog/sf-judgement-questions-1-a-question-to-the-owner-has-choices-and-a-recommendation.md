# SF-JUDGEMENT-QUESTIONS-1: a job that waits for the owner gives him a reason, not a question with choices and a recommendation

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 105 | **SF-JUDGEMENT-QUESTIONS-1** | **When the factory needs the owner's judgement, it shows a reason and a link, not a question with plain choices and a recommendation** |

## What is wrong

Design section 3b, The owner's role. The owner's decision of 2026-12-03
(design section 12): he is the judgement in plain words, and he reviews no
code. Today a job that waits for the owner has `factory:needs-owner` and one
reason sentence in its status comment. The reason says what happened. It
does not say what the owner can choose, or what the factory recommends.

Items that this one builds on, and does not repeat:

- SF-APP-ACTIONS-1 writes the owner's actions from the app to GitHub.
- SF-GUARD-WAIT-OWNER-STEP-1 names the owner's next step for each guard
  refusal that needs him.
- SF-OWNER-LABEL-RULE-1 and SF-OWNER-LABEL-APP-1 say whose label and whose
  answer count.

## What to build

- A judgement question is a document with a schema: the question in one
  plain sentence, two to four plain choices, the recommended choice with a
  one-sentence reason, what each choice makes the factory do, and the job
  ticket or the feedback it is about. Example: "Was this behaviour a
  defect, or did you want it?"
- The part that needs the answer writes the question: the decider when it
  is not sure (intake, what "done" means, the sorting step of the outer
  loop), and the coordinator for an owner wait.
- The app shows each open question in Your actions, with the choices as
  buttons and the recommendation marked. It shows no code and no diff.
- The answer is recorded on GitHub, on the job ticket or the control issue.
  It counts only from an owner of the settings file, made directly and not
  through a GitHub App (design section 4, The control issue).
- The coordinator reads the answer and does what that choice says. The app
  moves no job (design rule 1).
- A question never asks the owner to approve a merge that the guard
  refused. No answer opens the guard (CLAUDE.md hard rule 12).

## What it must prove

- The design change in `docs/design.md` sections 5 and 11 first.
- A schema for the judgement question and its answer, with a sample, an
  entry in `docs/schema-changes.md` and a contract test. A question with
  fewer than two choices, or with no recommendation, is refused.
- A Pester test: one owner wait gives exactly one question, and a second
  run gives no second question (a kill-resume test).
- A Pester test: an answer from another account, an answer through a GitHub
  App, or an answer that is not one of the choices is not an answer. The
  question stays open and shows Not known for the answer.
- A test for each choice of one example question: the coordinator makes
  the write that the choice names, once.
- A guard test: with any answer on record, a merge proof that the guard
  refused is still refused. One mutation for it.
- node tests: the dialog shows the choices and the recommendation from the
  document, Cancel and Escape write nothing, and a failed write shows Not
  known. One fixture in `tests/fixtures/` holds the module and the app to
  one reading of the question.
- Each sentence of the questions that the factory's own code writes passes
  the owner-words rules.
- One run in `factory-sandbox`: a decider that is not sure gives a question
  in Your actions, the owner answers, and the job goes on.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", has one more judgement
question: "Factory 0.3.0 is ready. This repository runs factory 0.2.0. Do
you want the update?" SF-FACTORY-VERSION-QUESTION-1 builds it on the
question document of this item. Its recommendation comes from a rule, not
from the decider.
