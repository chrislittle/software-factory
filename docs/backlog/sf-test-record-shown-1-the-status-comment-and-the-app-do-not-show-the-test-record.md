# SF-TEST-RECORD-SHOWN-1: the status comment and the app do not show the test record

**OPEN.** Filed 2026-12-04 by SF-FAIL-BEFORE-PASS-AFTER-1. Kind: schema and code. Waits for SF-DONE-MEANS-1, which changes the status comment at the same time.

> **Open board** | Open work | 109 | **SF-TEST-RECORD-SHOWN-1** | **The owner sees the review, the security pass and CI result of a job, but not its test record** |

## What is wrong

Design section 5, Merging, The test record. The guard reads the test record
(SF-FAIL-BEFORE-PASS-AFTER-1), when main's settings file has a `testRecord`
section. The owner sees it only as a reason of the guard, when the guard
refuses, and in the lines of the merge command. That the check is off shows
only in the readiness check and in the merge command.

- The status comment of a job ticket (schema `job-status`) holds the
  review, the security pass and the `CI result`, each with its commit and a
  link. It holds no test record.
- The app shows the same three proofs for each job. It shows no test
  record, and it does not show `testRecord.notNeededPaths` among the
  settings of the target.
- The coordinator's job reader (`Get-SfJobVerdicts`) reads the review and
  the security pass from the record comments. It does not read the test
  record, so the step table cannot say that a job needs one.

## What to build

- The `job-status` schema holds the test record: the check on or off, needed or not, the
  verdict, the two commits and the link to the record comment. Not known is
  its own value.
- The coordinator and the merge command write it. The app shows it beside
  the other proofs, with "Not known" when it could not be read.
- The app's settings view shows if the test record check is on, the paths
  that need no test record, and the trusted source of the test record.

## What it must prove

- The `job-status` schema change with a `schemaVersion` bump, a sample, an
  entry in `docs/schema-changes.md` and a contract test.
- A test with two jobs whose test records differ: each status comment
  shows its own record, its own commits and its own link.
- A test that a record that could not be read shows as "Not known", never
  as passed and never as failed.
- A test that a job of a target with no `testRecord` section shows the
  check as off, never as passed.
- A node test of the app with the same two jobs, from one fixture in
  `tests/fixtures/` that the module tests read too.
- One mutation for each rule, each caught.
