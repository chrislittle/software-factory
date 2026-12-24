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
- Point 2, in part: the step table's tests missed 12 of the 15 schema changes
  that were tried there. `Guard.Tests.ps1` and `Schemas.Tests.ps1` also missed
  nine of the 12: a new decision word, a new outcome word, a commit id of 64
  characters, and `headCommit`, `reasons`, `outcome` or `text` no longer
  required, an empty text, and a text of any type.
- Point 3: `Test-SfGuardDecisionShape` already read version 3 by name, and
  versions 1, 2 and 4 already waited for the owner.

**What changed.** Tests only. No file in `src/` or `schemas/` changed.

- `tests/fixtures/guard-decision/` is gone. `tests/unit/StepTable.Tests.ps1`
  was its only reader. It now reads the files in `schemas/` with no fallback.
- Each document that the step table must refuse goes to the real schema too,
  and both must refuse it. The document must pass the schema before the
  change. The cases grew from 7 to 17, and the decision word has 2 cases.
- One new test holds the words of `decision` and `outcome` in the schema, and
  drives the step table with the version of the schema and the next version.
- The test of the documents that the tests build has 2 more cases: a check
  that is Not known, and no commit.

**Tests.** `StepTable.Tests.ps1` has 529 tests, and had 515.

**Mutation checks: 37 applied, 37 caught.** Each ran on a copy of the branch,
with the tests of the guard's allow only.

- 23 changes of the schema or a sample: a file deleted, a field renamed or no
  longer required, a new, removed or looser value. One survived the first run:
  `decision` no longer required. Its case had a second fault. The case now
  starts from an allow, and the mutation is caught.
- 2 changes of the schema and both samples to version 4: with the step table
  at version 3, and with a step table that reads any newer version.
- 12 changes of the step table: each check of `Test-SfGuardDecisionShape`, its
  call, and the check of the decision word.

**Found on the way.** SF-MERGE-DECISION-VERSION-1: the merge command does not
check the schema version of the guard decision.

**Finding 14 is not part of this work.** The note above names later work, and
SF-ARCH-REVIEW-1 records it. Where it stands on 2026-12-24:

- The same reads again: SF-COORDINATOR-READS-1, SF-LOCK-SIZE-1 and
  SF-GUARD-READ-COST-1.
- Two writers of the status comment: SF-MERGE-COMMAND-WRITERS-1 is done.
- The guard's mutation list in CI: SF-GUARD-MUTATION-CI-1 is open.
- The length of `Get-SfNextStep`: 717 lines now. This branch did not change it.
