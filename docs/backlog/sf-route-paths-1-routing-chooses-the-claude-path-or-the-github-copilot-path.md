# SF-ROUTE-PATHS-1: routing takes the first builder in a fixed order, so a target with both tools cannot split its jobs by rule

**OPEN.** Filed 2026-12-04 by SF-QUEUE-AGENT-1. Kind: design, schema and code. Waits for SF-JOB-FACTS-1 and SF-DIFFICULTY-1, and for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 108 | **SF-ROUTE-PATHS-1** | **A target with Claude and GitHub Copilot sends each job to the first builder in a fixed order, not to the path that the rules choose** |

## What is wrong

Design section 7, The Claude path and the GitHub Copilot path (added by
SF-QUEUE-AGENT-1). When a target has both tools, six rules choose the path
of a job, and a tie is the decider's answer. Today `Select-SfWorkType` takes
the first builder in the routing order (`order`) that is on and can take the
job. So:

- no rule reads the owner's choice of a path, a spend limit, a record or a
  cost;
- a work type at its limit makes the job wait, and the job never goes to
  the other path of the same place;
- no step asks the decider about a tie, and the coordinator has no check
  that a decider's answer is one of the tied work types;
- the registry does not say which path a work type is on. The `needs` field
  is near to it, but it names what the owner must have, not the path.

## What to build

Read the design section first. If a rule there cannot be built as written,
change the design first, in the same pull request.

- The registry: one field on each builder entry that names its path. The
  schema change has a `schemaVersion` bump, samples, the bootstrap's
  catalogue and an entry in `docs/schema-changes.md`.
- The registry: one field that says what a work type uses, an allowance of
  a plan or paid credit, for the cost rule. Today `paidBy` is free text.
- The settings file: a path for each complexity, with the default
  "either". Changed 2026-12-05 by SF-JOB-FACTS-1: put it in the setting
  `complexity` that SF-JOB-FACTS-1 made, as a field `path` beside
  `definition` and `runsOn` of each entry (design section 7, rule 2 of the
  path rules). A second setting would be a second rule for the same choice.
  The field is a schema change of `target-settings` with a version bump.
- Rule 3 needs the use of each tool against the owner's spend limit. Find
  first what the factory can read: `spendLimits` has no limit for a builder
  run today. If nothing can be read, say so in the design and file the gap.
- The path rules as pure functions that `Select-SfWorkType` calls, with no
  external call.
- The tie step: the coordinator asks the decider with the tied work types,
  and reads any answer outside them as "not sure".
- The status comment of the job says which rule chose the path, in one
  plain sentence. If that needs a new field, the job status schema changes
  with a version bump.
- The app's Routing rules screen shows the six rules and the owner's choice.

The record of rule 4 is SF-PATH-RECORD-1.

## What it must prove

- A Pester test for each rule, with a registry where the two paths can
  disagree, and a test of the order: each rule decides only when the rules
  before it left both paths.
- A simple job reads the cost before the record, and a complex job reads
  the record before the cost.
- A target with one tool: no path rule runs, and the answer equals the
  answer of today.
- A job never goes to another place because one place is full.
- A risky job goes to a PC builder on each path. No path rule changes what
  the guard needs (CLAUDE.md hard rule 12).
- A limit that cannot be read is Not known: the job waits, and it is not
  routed.
- The tie: an answer that is one of the tied work types is taken; an empty
  answer, an extra answer and a work type that the rules left out are each
  "not sure", and the job waits for the owner.
- A kill-resume test of the tie step: a run that stops after it asked the
  decider does not ask twice and does not write two work type labels
  (CLAUDE.md hard rule 3).
- A mutation check for each rule and for the check of the tied set.
- One sandbox run in `factory-sandbox` with one builder of each path on:
  the status comment of each job names the rule that chose its path.
- The owner confirms, or changes, the six rules (design section 12).

## Added 2026-12-14 (SF-BUILDER-HOST-1)

The owner directed on 2026-12-14 that a target with both tools runs Claude
builders and GitHub Copilot builders at the same time, because the
allowance of one plan is not enough to empty a large backlog. Each path
stays within the limit of its own plan and its own work types (design
section 7, The Claude path and the GitHub Copilot path, Both paths run at
the same time). The path rules choose the path of one job, and never hold a
job back from a path with room while the other path is full.

- A test: two paths each below their limits get jobs in one coordinator
  run, and a full path does not stop the other.
