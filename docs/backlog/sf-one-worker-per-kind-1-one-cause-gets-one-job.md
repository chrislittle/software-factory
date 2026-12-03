# SF-ONE-WORKER-PER-KIND-1: one cause that fails many checks can get many jobs, each with its own builder

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 108 | **SF-ONE-WORKER-PER-KIND-1** | **Two failures with one cause can become two jobs, so two builders write two fixes for one defect** |

## What is wrong

Design section 3b, The coordinating agent. In the source that section
names, a script first put the failures into groups, and one cause left one
fingerprint. A coordinating agent gave one worker agent to each new kind of
problem. Agents linked a new record to a known defect and wrote no second
fix.

In the factory, the outer loop (SF-OUTER-LOOP-1) will make jobs from
feedback. Ten issues about one defect, or a red `main` that fails ten
tests, must not start ten builders. Each builder costs a worker, a review
and a CI run (CLAUDE.md hard rule 7).

## What to build

- A fingerprint for each piece of feedback that names a failed check: made
  by code, from the place that the check names (SF-CHECK-SAYS-WHERE-1),
  for example the CI job, the test and the kind of failure. A model does
  not make the fingerprint.
- Before the sorting step makes a job or an item, the coordinator looks for
  an open job or a memory note with the same fingerprint. If one exists,
  the feedback joins it: a link, and no second job.
- Feedback with no failed check, for example an issue in plain words, has
  no fingerprint. The decider's answer "already known" is the only way to
  join it (SF-OUTER-LOOP-1).
- A fingerprint that could not be made is Not known. It never matches
  another one.

## What it must prove

- The design change in `docs/design.md` first: what a fingerprint is made
  from, and where it is stored on GitHub (design rule 4).
- A schema field for the fingerprint, with the `schemaVersion` bump and an
  entry in `docs/schema-changes.md`.
- A Pester test: two failures of one test give one fingerprint, and two
  failures of two tests give two. The test data has failures that differ
  only in time and run id, so a fingerprint made from those fails.
- A Pester test: a second piece of feedback with the fingerprint of an open
  job makes a link and no job. With a closed job, the sorting step answers
  (SF-OUTER-LOOP-1).
- A test with two coordinator runs at once for two pieces of feedback with
  one fingerprint: one job, by the coordinator's lock (design section 5).
- A kill-resume test: stopped after the link write and run again, it writes
  one link.
- Two Not known fingerprints do not match. One mutation for each rule.
