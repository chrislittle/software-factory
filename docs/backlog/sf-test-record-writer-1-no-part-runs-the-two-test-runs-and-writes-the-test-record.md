# SF-TEST-RECORD-WRITER-1: no part runs the new tests on the merge base and on the head commit, and writes the test record

**OPEN.** Filed 2026-12-04 by SF-FAIL-BEFORE-PASS-AFTER-1. Kind: design, schema and code. It is the second part of SF-FAIL-BEFORE-PASS-AFTER-1, so the scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Stage 1: pieces | 23 | **SF-TEST-RECORD-WRITER-1** | **The guard refuses each merge that needs a test record, because no part of the factory writes one** |

## What is wrong

Design section 5, Merging, The test record. The guard reads the test record
and refuses a merge without it (SF-FAIL-BEFORE-PASS-AFTER-1). Nothing writes
the test record:

- No part runs the new or changed tests of a pull request on the merge base
  and on the head commit.
- No trusted source of the kind `testRecord` exists. The bootstrap writes
  none.
- No step of the step table asks for the two runs. A refusal of the check
  `testRecord` makes the job wait for the owner, also when the record says
  `PASSES ON BASE`, `FAILS ON HEAD` or `NO TEST`. Those three are work for
  the builder.
- The settings file does not say which changed files are tests.

So each job that changes a path outside `testRecord.notNeededPaths` waits
for the owner at the guard. The owner can write `**` in that list to switch
the check off for one target.

## What to build

- The design first (section 5, The test record, What writes it). Decide
  which part runs the tests:
  - a step of the coordinator host that checks out the merge base and the
    head commit; or
  - a workflow of the target that GitHub runs from the file on the default
    branch, not from the file on the job's branch. Which trigger does that,
    and what its token can read and write, is not verified. Read GitHub's
    documentation, and measure it in `factory-sandbox`.
- The rule that binds each choice: the part takes its script and its test
  command from `main`, never from the job's branch. It posts the record
  with an identity that no builder and no coordinator can use (design
  section 5, One identity for each role).
- The settings file names the test files (a list of path patterns) and the
  test command of the target, each with a schema version step.
- The part writes one record comment for each head commit, with one of the
  four verdicts and the record line
  `<!-- software-factory:record kind=testRecord commit=<commit id> base=<commit id> -->`.
- The step table asks for the two runs when a job needs a test record and
  has none for the head commit. A `PASSES ON BASE`, `FAILS ON HEAD` or
  `NO TEST` record sends the job back to the builder, with the record as a
  finding. The rows of the check `testRecord` in the table of refusals that
  clear by themselves change with it (`Get-SfGuardRefusalRows`).
- The bootstrap proposes the `testRecord` source, and the readiness check
  says when a target has none. Until then, the merge command refuses on a
  new target, and nothing in Your actions tells the owner why.
- The bootstrap moves a version 1 settings file to version 2, and it leaves
  a version 2 file as it is. It moves each to version 3 when it writes the
  `testRecord` source.

## What it must prove

- The design change in `docs/design.md` section 5 first: the part, its
  identity, its trigger and the step table rows.
- A test that the part reads its script, its test command and its test
  patterns from `main`: a job branch that changes each of them changes
  nothing in the two runs.
- A test for each verdict: a new test that fails on the merge base and
  passes on the head commit gives `PROVEN`; a new test that passes on both
  gives `PASSES ON BASE`; a new test that fails on the head commit gives
  `FAILS ON HEAD`; a pull request with no new or changed test gives
  `NO TEST`. A run that could not start gives no record, never a verdict.
- A kill-resume test of the step that asks for the two runs: stopped at
  each point and run again, it gives one record for the head commit.
- A step table test: each of the three verdicts that are not `PROVEN`
  sends the job back to the builder, and round 4 never starts.
- One mutation for each rule, each caught.
- One run in `factory-sandbox` with two branches: one whose new test fails
  on the merge base, and one whose new test passes on the merge base. The
  guard allows the first and refuses the second. The record of each branch
  comes from the trusted `testRecord` source, and a record that a builder
  posts for its own head commit does not count.
