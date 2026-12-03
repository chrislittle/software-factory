# SF-CHECK-SAYS-WHERE-1: a guard refusal and a verifier result say that a check failed, and not always where

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 106 | **SF-CHECK-SAYS-WHERE-1** | **A refusal or a failed check does not always name the place that failed, so the next builder must find it again** |

## What is wrong

Design section 3b, The seam. In the source that section names, a check
pointed at the place where it failed. A bare pass or fail gave the next
worker nothing to start from.

In the factory today:

- A guard reason holds a check code, an outcome and a text
  (`schemas/guard-decision.schema.json`). It holds no place: not the commit,
  the CI job, the run or the record that the guard read.
- The step table sends a job back to the builder "with the failing test"
  (design section 5). No schema says how the failing test is named in the
  start record.
- A review report names file:line for each finding (the review-rules
  skill). No schema holds a finding's place for the next builder.

SF-GUARD-WAIT-OWNER-STEP-1 names the owner's next step for a refusal. This
item is about the place for the next worker, and for
SF-ONE-WORKER-PER-KIND-1, which makes its fingerprint from it.

## What to build

- Each guard reason also names the proof it read and the place: the commit,
  and where there is one, the CI run and job, or the comment of the record.
- Each verifier result that sends a job back names the place: the CI job
  and the test that failed, or the file and line of a finding.
- The start record of the next builder holds those places, from trusted
  sources only.
- A place that the factory could not read is Not known, said as such. It is
  never left out in silence.

## What it must prove

- The design change in `docs/design.md` section 5 first.
- The `guard-decision` schema change with a `schemaVersion` bump, a sample,
  an entry in `docs/schema-changes.md` and a contract test.
- A guard test for each check of the schema's enum: its refusal names the
  proof and the place. A test holds every check to this, so a new check
  with no place fails.
- A test with two jobs whose commits and CI runs differ: each refusal names
  its own job's place.
- A step table test: after a failed `CI result`, the builder's start record
  names the CI job and the test that failed. With a CI log that could not
  be read, it says Not known.
- The guard's allow or refuse answer is the same as before for every
  existing guard test: the place is a fact beside the decision, not a rule.
- A mutation check on each rule.
