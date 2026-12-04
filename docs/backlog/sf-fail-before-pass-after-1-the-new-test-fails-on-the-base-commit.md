# SF-FAIL-BEFORE-PASS-AFTER-1: nothing proves that a builder's new test fails on the old code and passes on the new code

**DONE 2026-12-04.** PR: feat/sf-fail-before-pass-after-1. Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. The scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Closed since this list was last checked | 1 | **SF-FAIL-BEFORE-PASS-AFTER-1** | 2026-12-04. **The guard reads a test record and refuses a merge whose new tests are not proven, when main's settings file has a testRecord section; the check is off until a part writes the record** |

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

## Done (2026-12-04)

**What changed.** The guard has a new check, `testRecord`, with its own
refusals. The part that runs the tests is not built, so the check is off
until a settings file has a `testRecord` section.

- The design first (`docs/design.md` sections 3b, 5 and 9): the test
  record, where it comes from, its four verdicts, the guard's rule, the
  switch, a job that needs no test, the row in the table of refusals, and
  the settings.
- The proof is the test record: a record comment on the job ticket, read by
  the one record reader (`Get-SfJobRecord`), from a trusted source of the
  new kind `testRecord` in main's settings. Its record line names the head
  commit and the base commit. A builder's own report is not a test record.
- The guard allows only a `PROVEN` record from a trusted source, for the
  head commit, with a base commit that is the merge base of the merge
  proof. It refuses: no record; a record for another head commit; a record
  for another base commit; `PASSES ON BASE`; `FAILS ON HEAD`; `NO TEST`; a
  source that is not trusted; an account that a builder can also use, when
  the factory merges by itself. A record, a merge base or changed files
  that the guard cannot read are Not known. Each refusal needs the owner.
- The switch (decided by the coordinating session on 2026-12-04, after the
  first build stopped each merge): the check is on only when main's
  settings file has a `testRecord` section (`Test-SfTestRecordOn`). With no
  section, the guard asks for no test record. The readiness check says on
  its Settings file line that the check is off, and the merge command
  prints it. The bootstrap writes no section.
- A job that needs no test: `testRecord.notNeededPaths`, a list of path
  patterns with no default. A job needs no record only when each changed
  path, and each old path of a renamed file, is on a pattern, with its
  case. It reads main's settings, never the job's branch.
- Contracts: `merge-proof` v2 to v3 (the `testRecord` field),
  `guard-decision` v1 to v2 (the check `testRecord`), `target-settings` v2
  to v3 (the `testRecord` section and the source kind; the reader reads 2
  and 3). Each has its sample, its entry in `docs/schema-changes.md` and
  its tests. The `job-status` schema did not change.
- The merge command prints the test record with the other proofs. The
  readiness line names the schema version that the settings file has; it
  said version 2 for each file before.

**Tests.** `tests/unit/Guard.Tests.ps1`: a row for each refusal and each
Not known of the test record, the switch, the exemption, the merge base,
the identity rule, and two jobs whose commits and records differ.
`tests/unit/MergeProof.Tests.ps1`: the reader of the record line, the
recorded answers through the writer to the guard, and settings of the job's
branch that do not count. `tests/unit/Settings.Tests.ps1`: versions 2 and
3, the switch, and the classifier. `tests/unit/FactoryReady.Tests.ps1` and
`tests/unit/MergeCommand.Tests.ps1`: the words for on and off. The tests of
the step table, the coordinator, the bootstrap, the install and the demo
data follow the new versions.

**Mutation checks: 57 applied, 57 caught.** Each ran in a scratch copy of
the worktree, with the test file's own assertions as the catch (a file
that does not load is not a catch).

- The guard (G01 to G07): never asks for a record; no reason for changed
  files that are not readable; the base held to the head of main; the
  identity rule off; the proof field not known; proof version 2 taken;
  decision version 1 written.
- The refusals of the record (H01 to H15): no base commit; merge base not
  readable; another base commit; the passing verdict changed; an older
  head commit; the record's own source trusted; a source of any kind; the
  identity rule not passed on; each of the three verdict sentences; the
  commit a sentence names; no record; a record that is not readable; the
  verdict compare without case.
- The switch (O01 to O09): always on; always off; the guard does not ask
  it; the classifier does not ask it; the reader gives a section that the
  file does not have; the readiness line always on, and always off; the
  merge command never says off, and always says off.
- The classifier (N01 to N05): no change needs a record; the list does
  nothing; only the first path; only the last path; case ignored.
- The step table (C01 to C03): the refusal clears by itself; no row for
  the check; decision version 1 taken.
- The merge proof writer (W01 to W07): the base rule of the record line;
  the base written as the head; the base read as the commit; the review
  given as the test record; the reviewer's source counted; version 2
  written; the base not given back.
- The settings reader (S01 to S08): version 2 refused; version 4 taken;
  each of the three checks of a version 2 file with a part of version 3;
  the result version; the source kind; the pattern check.
- The readiness line, the merge command and the bootstrap (R01, M01, B01):
  version 2 always said; the test record not printed; a new settings file
  written as version 2.

**Full suite.** `./tools/Invoke-SfTests.ps1` on the head with `main` merged
in (SF-DONE-MEANS-1 and SF-FACTORY-EVOLVE-1 included): 3480 tests passed, 0
failed, and the 8 node test files passed. An earlier full run found one
failure: the gate over the functions the coordinator reaches refused a
`Remove` call in the settings reader. The reader now leaves the field out
with no method call, and the mutation of that rule ran again and was
caught.

**Found on the way.** The readiness line said "schema version 2" for each
settings file that the reader accepted. It now names the version of the
file.

**Left out, each as its own item.**

- SF-TEST-RECORD-WRITER-1: no part runs the two test runs and writes the
  test record, and nothing writes the `testRecord` section, so the check is
  off on each target. That item also holds the two proofs of this item that
  need the part: the kill-resume test of the step that asks for the two
  runs, and the run in `factory-sandbox` with two branches.
- SF-TEST-RECORD-SHOWN-1: the status comment and the app do not show the
  test record, or that the check is off.

### Review round 1 (2026-12-04)

The independent review said FIX FIRST: one must-fix and four notes. Each is
fixed, with a test and a mutation.

1. **Must fix: the settings file went to version 3 with no move** (design
   section 15). `ConvertTo-SfSettingsVersion3` moves a version 2 file to
   version 3. It changes the version number only: a version 2 file has no
   `testRecord` section and no `testRecord` source, and no rule gives a
   value for them. `ConvertTo-SfSettingsNewestVersion` runs the moves in
   order, and the bootstrap runs it for a version 1 file: version 1 to 2 to
   3. A text of a version with no move is refused. A version 2 file of the
   owner stays as it is: the reader reads version 2, and the update job
   runs the move (SF-FACTORY-UPDATE-JOB-1). A test holds the newest version
   the moves reach to the `const` of the schema. The first run of the new
   tests found a defect in the move: an `if` expression made an empty list
   null. It is fixed.
2. **The merge command** said "no record on commit" for a job that needs no
   test record. It now says that no record is needed, from the guard's own
   classifier, and it names the base commit of a test record.
3. **The design** said that each reason names the commit. It now says which
   reasons name a commit, and why three name none.
4. **The identity rule.** With the test record check on, the readiness
   check (Reviewer identity) and Your actions of the bootstrap hold the
   test record source to the same rule as the reviewer. The readiness check
   also says when the check is on and no test record source exists.
5. **The schema accepts version 3 only, and the reader reads version 2.**
   The entry in `docs/schema-changes.md` says that the move is the answer
   for a version 2 file. The README and the agent guide name version 3 for
   a moved version 1 file.

**Mutation checks of round 1: 16 applied, 16 caught.** The moves (V01 to
V07): version 2 written; a text of any version taken; the moves stop at
version 2; a version after 3 taken; a version before 1 taken; the bootstrap
runs the move to version 2 only; the values of the fields dropped. The
identity rule (I01 to I06): the readiness check with the check off; no
shared source found; no missing source said; Your actions with the check
off; the words for a factory that merges by itself; each source named. The
merge command (P01 to P03): never "no record is needed"; always; no base
commit. All mutations of the item ran again on this head, in scratch copies
of the worktree: 73 applied, 73 caught.

**Full suite of round 1.** `./tools/Invoke-SfTests.ps1` on the head with
`main` merged in (SF-WORKER-START-CLOUD-1 and SF-AGENT-INSTALL-1 included):
3728 tests passed, 0 failed, and the 8 node test files passed.

SF-SCHEMA-MOVES-1 stays open for the rest of the moves: the registry, and
the gate over each schema of a file that a target keeps.
