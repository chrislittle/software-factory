# SF-FAIL-BEFORE-PASS-AFTER-1: nothing proves that a builder's new test fails on the old code and passes on the new code

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. The scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Stage 1: pieces | 23 | **SF-FAIL-BEFORE-PASS-AFTER-1** | **A builder can add a test that also passes on the old code, and the guard still allows the merge** |

## What is wrong

Design section 3b, The inner loop and The seam. In the source that section
names, each fix came with a test that fails on the old code and passes on
the new code. In the factory, the guard reads that `CI result` passed on the
head commit. It does not read whether the new test can fail. A test that
passes on the old code proves nothing about the change, and no person reads
the test at the seam (design section 12, decided 2026-12-03).

The review bake-off already found this kind of defect by a reviewer's
judgement (SF-REVIEW-BAKEOFF-1, a test that passes on the old code). This
item makes it a measured proof.

## What to build

- The factory runs the builder's new or changed tests two times: on the base
  commit, where at least one must fail, and on the head commit, where every
  one must pass. The builder's own report of these runs is not proof.
- The result is a record for the exact head commit and the exact base
  commit, from a trusted source of the settings file.
- The merge proof holds the record. The guard gets a new check with its own
  refusals: no record, a record for another commit, a new test that passes
  on the base commit, and a record that could not be read (Not known).
- Each refusal has a row in the table of refusals that clear by themselves
  or need the owner (design section 5).

## To decide in the design first

- What runs the two test runs: a job of the target's CI that `CI result`
  needs, or a step of the coordinator host. The builder writes the job
  branch, so the part that runs the tests and writes the record must not
  take its script from that branch (SF-CI-RESULT-STEP-1 and
  SF-REVIEWER-RULES-FROM-MAIN-1 have the same question).
- How the factory knows which tests are new: from the changed files of the
  pull request, by a pattern in the settings file.
- A job that needs no new test, for example a change to documents only. It
  must be a rule with a fixed answer at intake, never a quiet pass.

## What it must prove

- The design change in `docs/design.md` section 5 first: the new proof, the
  new refusals and their rows.
- The `merge-proof` and `guard-decision` schema changes, each with a
  `schemaVersion` bump, a sample, an entry in `docs/schema-changes.md` and a
  contract test.
- A guard test for each refusal: no record; a record for an older head
  commit; a record whose base commit is not the base of the pull request; a
  new test that passed on the base commit; a failed test on the head commit;
  a record from an account that is not the trusted source; a record that
  could not be read gives Not known.
- A test with two jobs whose commits and records differ, so a guard that
  reads the wrong record fails.
- One mutation for each refusal, each caught (CLAUDE.md hard rule 12).
- A kill-resume test of the step that asks for the two runs: stopped at each
  point and run again, it gives one record.
- One run in `factory-sandbox` with two branches: one whose new test fails
  on the base commit, and one whose new test passes on the base commit. The
  guard allows the first and refuses the second.
