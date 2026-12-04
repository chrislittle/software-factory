# SF-PRIORITY-DECIDER-1: nothing proposes a job's priority, so a person writes each priority label

**OPEN.** Filed 2026-12-04 by SF-QUEUE-AGENT-1. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 106 | **SF-PRIORITY-DECIDER-1** | **Nothing proposes the priority of a job, so the owner writes each priority label by hand** |

## What is wrong

Design section 4b (changed by SF-QUEUE-AGENT-1): at intake, the decider
proposes the priority of each job, with a one-line reason. The owner gets a
question only when the decider is not sure, and can change any priority at
any time. None of this is built:

- The decider has no code (SF-DECIDER-1), and no step of it answers a
  priority.
- The settings file has no rule for each priority
  (`schemas/target-settings.schema.json`).
- The bootstrap makes the four `priority:` labels with the description "The
  owner set the priority ..." (`BootstrapPlan.ps1`). That sentence is false
  for a label that the decider wrote.
- Design section 4 lists the labels of a job ticket and leaves out the
  `priority:` labels.

Items that this one builds on, and does not repeat:

- SF-DECIDER-1: the decider, and the parser that accepts only a fixed set.
- SF-INTAKE-1: the step that makes the job ticket.
- SF-PRIORITY-1: the order in which a builder takes the ready jobs.
- SF-JUDGEMENT-QUESTIONS-1: the question that the owner gets.

## What to build

- The decider step Priority, with the answers top, high, normal, low and
  "not sure" (design section 6).
- The write: one `priority:` label and a one-line reason on the job ticket,
  only when the job ticket has no priority label. A label that is on the job
  ticket is never replaced, whoever set it.
- A "not sure" answer writes no label. The job waits for the owner with a
  judgement question: the four priorities as choices, and a recommendation.
- The settings file holds the owner's rule for each priority as plain text,
  with a default. The schema change has a `schemaVersion` bump, samples and
  an entry in `docs/schema-changes.md`. Design section 9 names the setting.
- The label names do not change. The description of each label changes to a
  sentence that is true for both writers.
- Design section 4 lists the `priority:` labels.
- The app shows the priority and the reason on each job, and lets the owner
  change the priority. Activity shows each change with who made it.

## What it must prove

- A Pester test for each answer: the label that is written, and the reason.
- An empty answer, an extra answer and an answer outside the five are each
  "not sure": no label is written, and the job waits for the owner.
- A job ticket with a priority label gets no second label and no change,
  with a test for a label from the owner and a test for a label from the
  decider. A kill-resume test: a run that stops after the label write does
  not write a second label (CLAUDE.md hard rule 3).
- A job ticket with no priority label, or with two, reads as Not known.
- No decider answer puts a job into "Fixed first, always" or takes one out
  (a test with a red main and a job of priority low).
- A failed read of the settings rule is Not known, and the decider is not
  asked.
- A mutation check for each rule.
- The reason is one plain sentence (the owner-words skill), with node tests
  for the app that use real-shaped data.
- One sandbox run in `factory-sandbox`: five items whose priority was set
  before the run, as SF-DECIDER-1 measured its other steps. The result is
  written here, and the owner decides whether it is good enough.
- The owner confirms, or changes, the rule that no priority is a default
  (design section 12).
