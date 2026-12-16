# SF-STEP-GUARD-JOIN-1: the step table's tests read the guard's real schema and samples, and the copy goes

**OPEN.** Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Stage 1: pieces | 37 | **SF-STEP-GUARD-JOIN-1** | **The step table's tests read a copy of the guard's schema, not the merged one** |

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
