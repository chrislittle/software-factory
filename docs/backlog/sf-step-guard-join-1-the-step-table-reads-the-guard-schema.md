# SF-STEP-GUARD-JOIN-1: the step table's tests read the guard's real schema and samples, and the copy goes

**DONE 2026-12-24.** PR: fix/sf-step-guard-join-1-tests-read-the-merged-schema. Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-STEP-GUARD-JOIN-1** | 2026-12-24. **The step table's tests read the guard's real schema and samples, and a changed field fails a test.** |

## What it is

SF-STEP-TABLE-1 was built while SF-GUARD-1 was open. The step table reads the
guard's answer in the guard-decision v1 shape from the guard branch
(`headCommit`; reasons as objects with `outcome` and `text`). Its tests build
every guard answer from a copy of that schema and its two samples, in
`tests/fixtures/guard-decision/` (commit 1300b80 of the guard branch).

`tests/unit/StepTable.Tests.ps1` reads `schemas/guard-decision.schema.json`
and `schemas/samples/guard-decision*.json` first, when they exist. A copy can
drift from the schema the guard really writes.

## What it must prove

- After SF-GUARD-1 merges: `tests/fixtures/guard-decision/` is removed, and
  the step table's tests pass on the merged schema and samples.
- A test fails when the guard-decision schema changes a field the step table
  reads (headCommit, reasons, outcome, text, decision, schemaVersion).
- If the guard's schema version changes, `Test-SfGuardDecisionShape` reads
  the new version by name, or the job waits for the owner.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.

## Done (2026-12-24)

**What main proved before.** Measured on copies of main, commit 60e994e.

- Point 1, in part: the tests read the real files, but fell back to the copy
  when the schema was missing. With the schema file deleted, the test of the
  schema still passed on the version 1 copy.
- Point 2, in part: 15 changes of the schema were tried on the step table's
  tests of the guard's allow. Three were caught: S01, S02 and S06 below. The
  other 12 were missed: S03 to S05, and S07 to S15. `Guard.Tests.ps1` and
  `Schemas.Tests.ps1` also missed nine of the 12: S04, S05, S08, S09, S10, S12,
  S13, S14 and S15. They caught S03, S07 and S11.
- Point 3: `Test-SfGuardDecisionShape` already read version 3 by name, and
  versions 1, 2 and 4 already waited for the owner.

**What changed.** Tests only. No file in `src/` or `schemas/` changed.

- `tests/fixtures/guard-decision/` is gone. `tests/unit/StepTable.Tests.ps1`
  was its only reader. It now reads the files in `schemas/` with no fallback.
- Each document that the step table must refuse goes to the real schema too,
  and both must refuse it. The document must pass the schema before the
  change. The cases grew from 7 to 18, and the decision word has 2 cases.
- One new test holds the words of `decision` and `outcome` in the schema, and
  drives the step table with the version of the schema and the next version.
- The test of the documents that the tests build has 2 more cases: a check
  that is Not known, and no commit.

**Tests.** `StepTable.Tests.ps1` has 530 tests, and had 515.

**Mutation checks: 41 applied, 40 caught, 1 survived (F2).** Each ran on a copy
of the branch, with the step table's tests of the guard's allow only.

The schema or a sample (23 applied, 23 caught):

- S01: the schema file is deleted.
- S02: the version is 4. S03: the version is any whole number.
- S04: `decision` has a new word.
- S05: a commit id can have 40 to 64 characters. S06: `headCommit` is renamed.
- S07: no top field is required. S08: `reasons` is not required. S09:
  `headCommit` is not required.
- S10: `outcome` has a new word. S11: `outcome` has no `notKnown`. S12:
  `outcome` is not required.
- S13: `text` is not required. S14: `text` can be empty. S15: `text` can have
  any type. S17: `text` is renamed. No mutation has the number S16.
- S18: `reasons` can have any type.
- S19: `decision` is not required. It survived the first run, because its case
  had a second fault. The case now starts from an allow, and S19 is caught.
- S20: `schemaVersion` is not required. S21: `headCommit` cannot be null.
- S22: the schema has no `properties`.
- S24: the allow sample is deleted. S25: the refuse sample is deleted. S23 (a
  refuse with no reason) was not run here: `Guard.Tests.ps1` catches it.

The schema and both samples at version 4 (3 applied, 3 caught):

- J1: the step table stays at version 3.
- J2: the step table reads version 3 and each newer version.
- F4: the step table reads version 4, and does not check the type of the
  version.

The step table, `Get-SfNextStep.ps1` (15 applied, 14 caught):

- R1: a newer version passes. R2: an older version passes. R3: the type of the
  version is not checked.
- R4: a missing `headCommit` passes. R5: a commit id of 7 to 64 characters
  passes. F1: the type of `headCommit` is not checked. F3: a null `headCommit`
  does not pass.
- R6: a missing `reasons` passes. R7: `outcome` is not checked. R8: `text` is
  not checked. R9: an empty `text` passes. R10: the type of `text` is not
  checked.
- R11: the decision word is not checked. R12: the shape is not checked.
- **F2 survived:** the check that the decision is a JSON object
  (`-isnot [System.Collections.IDictionary]`) is removed. The next line then
  reads no version, and refuses the value. This was measured for a text, a
  number, a boolean, a list, an empty list and a PowerShell object. The guard
  answers in JSON, and no other kind of JSON value except null is left. A null
  decision never reaches the function. So no test can catch F2 with a value
  that the guard's JSON can give.

**Review (draft pull request 186): FIX FIRST, 1 to fix. What happened to each
finding:**

- This section said that each check of the shape has a caught mutation. Two had
  none, F1 and F2. F1 is not equivalent: PowerShell compares a list item by
  item, so without the check a `headCommit` that is a list with the head commit
  gave the step `merge`. A new case catches F1. F2 survives, for the reason above.
- The mutations had no names here. They are named now.
- The case of a version as text held the literal 3. It now uses the version of
  the document, and F4 proves it.
- SF-MERGE-DECISION-VERSION-1 now names a third reader, and an allow that holds
  a reason.

**Found on the way.** SF-MERGE-DECISION-VERSION-1: the merge command does not
check the schema version of the guard decision, and no reader refuses an allow
that holds a reason.

**Finding 14 is not part of this work.** The note above names later work, and
SF-ARCH-REVIEW-1 records it. Where it stands on 2026-12-24:

- The same reads again: SF-COORDINATOR-READS-1, SF-LOCK-SIZE-1 and
  SF-GUARD-READ-COST-1.
- Two writers of the status comment: SF-MERGE-COMMAND-WRITERS-1 is done.
- The guard's mutation list in CI: SF-GUARD-MUTATION-CI-1 is open.
- The length of `Get-SfNextStep`: 717 lines now. This branch did not change it.
