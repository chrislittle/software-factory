# SF-INTAKE-READY-1: nothing moves a job from To sort to Ready, so every job stops at To sort

**OPEN.** Filed 2026-12-14 by SF-DECIDER-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 24 | **SF-INTAKE-READY-1** | **A job with every job fact stays at To sort: no intake answer moves it to Ready** |

## What is wrong

Design section 4 (The intake step, All facts written): a job with every
job fact waits at To sort for the decider's intake answer, eligible or not
for the factory. Nothing reads that answer, and nothing moves the job to
Ready.

The intake answer is not in any schema: `job-facts-answer` v1 holds the
scope, the complexity and the risk only. SF-DECIDER-1 did not build the
move: a new answer document (or a schema change to `job-facts-answer`), the
step that moves the job, and its kill-resume test do not fit in one
reviewable pull request with the reader.

## What it must prove

- Design sections 4 and 6 first: where the intake answer lives (a new field
  of `job-facts-answer`, with a schema bump, or a new schema), and what "not
  for the factory" does to the job ticket.
- The answer is read by the trusted reader of SF-DECIDER-1 (only a decider
  source of its own; two answers that do not agree are Not known).
- eligible, with every job fact, moves the job from To sort to Ready; not
  for the factory, not sure or no answer makes the job wait for the owner.
- A kill-resume test of the move (hard rule 3).
- A mutation of each rule, caught.
