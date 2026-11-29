# The guard decision, as the step table's tests read it

These three files are copies of `schemas/guard-decision.schema.json` and its
two samples from the branch `feat/sf-guard-1-the-guard` (commit 1300b80,
2026-11-29). SF-STEP-TABLE-1 was built while SF-GUARD-1 was open, so the
schema was not on `main` yet.

`tests/unit/StepTable.Tests.ps1` builds every guard answer from this shape.
It reads `schemas/` first and this folder only when `schemas/` has no
guard-decision schema. When SF-GUARD-1 merges, the tests read the real files,
and SF-STEP-GUARD-JOIN-1 removes this folder.
