# SF-DONE-MEANS-1: no job ticket says what "done" means, so each verifier checks against its own reading of the item

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. The scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Stage 1: pieces | 22 | **SF-DONE-MEANS-1** | **No job ticket says in plain words what "done" means, so a builder and a reviewer can each read the item in another way** |

## What is wrong

Design section 3b, The inner loop. The owner's judgement goes into what
"correct" means, and into nothing else at the seam (design section 12,
decided 2026-12-03). Today nothing on a job ticket says what "done" means.
The builder, the reviewer and the security reviewer each read the item file
and decide alone. A fix that passes the tests can still miss what the item
asked for.

## What to build

- At intake, the decider writes two or three plain sentences that say what
  "done" means for the job. This is one more step of the decider (design
  section 6), with the answers written / not sure. SF-DECIDER-1 is the
  decider, and SF-INTAKE-1 makes the job ticket: this item adds to both and
  repeats neither.
- The sentences follow the owner-words skill: one fact in each sentence, at
  most 25 words, real terms only.
- The start record of each worker gives the sentences to the worker. The
  builder builds to them. The reviewer and the security reviewer check the
  change against them, and the review report says which sentence a finding
  is about.
- If the decider is not sure, the job waits for the owner. The owner sees
  the proposed sentences as a judgement question (SF-JUDGEMENT-QUESTIONS-1)
  and chooses or changes them. In every other case the owner does not see
  them in Your actions.
- The sentences are text for the verifiers. The guard never reads them as
  proof (CLAUDE.md hard rule 12).

## To decide in the design first

- Where the sentences are stored: in the status comment (schema
  `job-status`, a `schemaVersion` bump) or in the issue text. The issue text
  can be edited by any account with write access
  (SF-JOB-TICKET-ITEM-PATH-1 has the same problem for the item path), so
  the status comment from the coordinator's trusted source is the
  recommendation.
- What happens when the item file changes after intake.

## What it must prove

- The design change in `docs/design.md` sections 4 and 6 first.
- The schema change with a `schemaVersion` bump, a sample, an entry in
  `docs/schema-changes.md` and a contract test. A reader refuses the old
  version by name.
- A Pester test: intake with a decider answer "written" stores exactly the
  sentences that the decider gave, and a second run stores them once (a
  kill-resume test, CLAUDE.md hard rule 3).
- A Pester test: a decider answer "not sure", an empty answer, or an answer
  with more than three sentences makes the job wait for the owner. It is
  never read as written (CLAUDE.md hard rule 13).
- A Pester test: the start record of the builder, the reviewer and the
  security reviewer each hold the stored sentences, read from the trusted
  source only. A sentence in a comment from another account is not used.
- A test that the guard's decision is the same with and without the
  sentences.
- A mutation check on each rule, and one run in `factory-sandbox`: a job
  ticket shows its sentences, and the review report names them.
