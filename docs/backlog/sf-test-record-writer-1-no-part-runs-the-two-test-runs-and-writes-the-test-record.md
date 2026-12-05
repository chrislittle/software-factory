# SF-TEST-RECORD-WRITER-1: no part runs the new tests on the merge base and on the head commit, and writes the test record

**DONE 2026-12-05.** PR: feat/sf-test-record-writer-1. Filed 2026-12-04 by SF-FAIL-BEFORE-PASS-AFTER-1. Kind: design, schema and code. It is the second part of SF-FAIL-BEFORE-PASS-AFTER-1, so the scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Closed since this list was last checked | 1 | **SF-TEST-RECORD-WRITER-1** | 2026-12-05. **The factory has the code that runs the new tests on the merge base and on the head commit, and posts the test record. The check stays off until the workflow and its GitHub App are in the install.** |

## What is wrong

Design section 5, Merging, The test record. When main's settings file has a
`testRecord` section, the guard reads the test record and refuses a merge
without it (SF-FAIL-BEFORE-PASS-AFTER-1). With no section, the check is
off. Nothing writes the test record, so no settings file has the section:

- No part runs the new or changed tests of a pull request on the merge base
  and on the head commit.
- No trusted source of the kind `testRecord` exists. The bootstrap writes
  none.
- No step of the step table asks for the two runs. A refusal of the check
  `testRecord` makes the job wait for the owner, also when the record says
  `PASSES ON BASE`, `FAILS ON HEAD` or `NO TEST`. Those three are work for
  the builder.
- The settings file does not say which changed files are tests.

So the check is off on each target, and a builder can still add a test that
also passes on the old code. The readiness check and the merge command say
that the check is off. If an owner writes the section today, each job that
changes a path outside `testRecord.notNeededPaths` waits for the owner at
the guard.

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
- The switch: the bootstrap writes the `testRecord` section and proposes
  the `testRecord` source, for a new target and for a target that has a
  settings file. The readiness check says when a target has the section
  and no source.
- The bootstrap moves a version 1 settings file to version 2, and it leaves
  a version 2 file as it is. It moves each to version 3 when it writes the
  `testRecord` section (SF-SCHEMA-MOVES-1 holds the rule for a move).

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
- A test that the bootstrap writes the `testRecord` section and the source
  only together with the part that writes the record, and that a settings
  file of version 2 moves to version 3 with each field the owner wrote.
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

## Done (2026-12-05)

**The versions in this item were stale.** It says settings version 2 and 3.
Main had settings version 5 (SF-JOB-FACTS-1) when this item was built. So
the change is settings version 6, with a move from version 5
(`ConvertTo-SfSettingsVersion6`, the rule of SF-SCHEMA-MOVES-1).

**The decision** (design section 5, The test record, What writes it). The
part is a workflow of the target, `.github/workflows/factory-test-record.yml`,
with the trigger `workflow_dispatch`, which the coordinator sends to the
default branch. The workflow file must be on the default branch for the
event to start it, but a dispatch can name any branch or tag (GitHub's
events page, read 2026-12-05; the first text here said that the event
starts only from the default branch, which was wrong). `pull_request_target` and `workflow_run` were
refused: GitHub says that their workflows must not check out untrusted
code (GitHub's secure-use page, read 2026-12-05). The workflow has two jobs:
a run job with no secret and `contents: read`, and a post job that runs no
code of the job branch and posts with the token of a test record GitHub App
of its own, from an environment that only the default branch can use. Not
verified: which workflow file a dispatch to another branch runs, and that
the environment keeps the key from a run on a job branch.

**No identity exists today.** No install has the test record GitHub App,
and on GitHub Free an environment secret works only in a public repository;
every sandbox repository is private. So the bootstrap still writes no
`testRecord` section and no source, and the check stays off. The rule was
not weakened.

**What was built:**

- `schemas/test-run-result.schema.json` (v1, new) with a sample: the
  document between the run job and the post job.
- Settings version 6: `testRecord.testCommand` (a list that holds
  `{testFile}` once, not first) and `testRecord.testPaths`. The reader
  refuses a version 2 to 5 file with either field, by name. The bootstrap
  writes version 6. `ConvertTo-SfSettingsNewestVersion` moves a version 5
  text to version 6, but the bootstrap calls it only for a version 1 file
  (`BootstrapPlan.ps1`). A version 2 to 5 file stays as it is, and the
  reader still reads it. (The first text here said that the bootstrap moves
  a version 5 file, which was wrong.)
- `Invoke-SfTestRecordRun` (the run job): the settings of main only, the
  changed files from `git diff --name-status -z --no-renames`, each new or
  changed test file copied into the merge base, each file run alone with no
  shell, on the merge base and on the head commit. It always writes one
  result: `ran`, or `not-known` with a reason.
- `Publish-SfTestRecord` (the post job): the result is held to the post
  job's own job ticket, head commit and merge base; a `not-known` result,
  a result for another job, or no verdict posts nothing.
- The verdict (`Get-SfTestRecordVerdict`) and the record comment, with
  `New-SfRecordLine -Kind testRecord -Base`.
- The boundary calls: `Read-SfTestRecordRuns`, `Send-SfTestRecordDispatch`,
  `Add-SfTestRecordComment`, `Invoke-SfTestProcess` (no window) and
  `Get-SfTestRecordChangedFiles`.
- The test record step: five guard reasons of the check `testRecord` (no
  record, a `PROVEN` record for another head commit, and the three other
  verdicts) are of the new class `test-record-step`
  (`Get-SfGuardRefusalRows`, matched by `textPattern`). With no reason that
  needs the owner, the step table sends the job back to the builder for a
  record on the head commit that is not `PROVEN` (round + 1; round 3 waits
  for the owner), and else gives `ask-test-run`. A record on an older
  commit never sends the job back. The pause stops the ask. The coordinator
  finds the run by its name, waits for a run that is not completed, reads
  the comments again for a finished run, and sends one dispatch when there
  is no run; the run then does no more steps for the job. The job reader
  gives the step table the trusted test record (`testRecord`).
- Another base commit, a source that is not trusted and a verdict outside
  the four still need the owner. The guard's code did not change; its
  refusal classes did (`Guard.Tests.ps1` Owner flags).

**Tests:** `TestRecordWriter.Tests.ps1` (77, new), a new Describe in
`StepTable.Tests.ps1` (39, with a kill-resume life stopped at each of its
5 actions), a new Describe in `Coordinator.Tests.ps1` (14), and the version
6 changes in the Settings, Bootstrap, InstallNovice, FactoryReady and Guard
tests.

**Mutation checks:** 27 applied, 26 caught, 1 equivalent. Caught:

- the writer: the verdict order (PASSES ON BASE before FAILS ON HEAD); no
  copy of the head test file into the base; the settings read from the head,
  not main; the testCommand `{testFile}` rule removed; `{testFile}` as the
  first item; a settings file before version 6 with a testCommand; the move
  to version 6 from any version; a `..` folder in a changed path; the post
  job ignores the head commit of the result; a removed file counts as a
  test; a not-known result gives a record comment.
- the step table: the test-record-step class needs the owner; the row
  pattern is not checked; a record on an older commit sends the job back;
  round 4 starts; the pause does not stop the ask; an unreadable record asks
  anyway; the findings drop the record link; a running worker does not stop
  the send-back; the guard's testRecord owner flags.
- the coordinator: a queued run gets a second dispatch; a finished run with
  no record does not stop; a finished run ignores a late record; the run
  steps on after the ask; the job reader gives no test record; the dispatch
  names a fixed branch.

Equivalent: the post job's own check that the result is `ran` (the result
reader gives a document only for a `ran` result). The comment builder's own
not-known refusal first survived; a new test (a not-known result with a list
of tests) now catches it.

**Found on the way:** an `if` expression turns a list of one trusted
source into the source itself, and the record reader then gives nothing
(fixed with a plain assignment, and caught by a test). The GitHub Actions
coordinator's workflow has `actions: read` only; whether that lets it send
a dispatch is not verified.

**Left out, each its own item:**

- SF-TEST-RECORD-WORKFLOW-1: the workflow file, the bootstrap's part, and
  the coordinator's permission to dispatch.
- SF-TEST-RECORD-APP-1: the test record GitHub App, its environment, and
  the bootstrap's `testRecord` section and source.
- SF-TEST-RECORD-SANDBOX-1: the two-branch run in `factory-sandbox`. Not
  done here: it needs the App and an environment secret, which a private
  repository on GitHub Free cannot hold.
- SF-TEST-RECORD-WAIT-CLAIM-1: each coordinator run claims the lock while
  a test record run runs.
- SF-TEST-RECORD-RUN-LIST-1: past 1,000 runs, each ask for the test record
  run stops (review finding 2).
- SF-TEST-RECORD-RUN-LIMIT-1: a run that never finishes holds the job with
  no time limit (review finding 3).

**The independent review** (sf-reviewer, verdict FIX FIRST) and what
happened to each finding:

1. An administrator can bypass the environment, and a PC worker runs `gh`
   with the owner's administrator rights. Fixed in the design (The
   identity, with GitHub's deployments and environments page, read
   2026-12-05). SF-TEST-RECORD-APP-1 now depends on
   SF-WORKER-ADMIN-TOKEN-1, and must measure the setting that stops the
   bypass.
2. The run list gives at most 1,000 results, and the list reader then
   throws. Filed as SF-TEST-RECORD-RUN-LIST-1, and said in the design.
3. The wait for a queued or running run has no limit. Filed as
   SF-TEST-RECORD-RUN-LIMIT-1, and said in the design.
4. Two false claims in this Done section: the dispatch rule and the move of
   a version 5 file. Both corrected above.

Notes:

- The script that the sample test command runs comes from the job
  branch's checkout. Said in the design (The script of the test command).
- A finished run with no record gave the owner no step. The sentence now
  says: "Read the log of the run on GitHub. Then run the workflow again, or
  push a new commit to the pull request." The tests in
  `Coordinator.Tests.ps1` hold the new words; with the old words, 3 of them
  fail (seen before the code change).
- A re-run keeps the commit of main of its first run. Said in the design,
  with GitHub's re-run page (read 2026-12-05).
- The fake in the kill-resume test of `StepTable.Tests.ps1` counts the
  dispatch itself. The one-dispatch rule is held by the coordinator tests
  (mutation M21 and M24 caught), not by that fake.
- The comment in `FactoryReady.ps1` now says versions 2 to 6.
