# SF-MODULE-1: the module skeleton and the schema checker, so parts can be built at the same time

**DONE 2026-11-28.** PR: chore/module-skeleton.

> **Open board** | Closed since this list was last checked | 1 | **SF-MODULE-1** | 2026-11-28. **The module loads every part from its own files, and one test checks every schema against its sample.** |

## What it is

Four stage 1 parts (SF-GUARD-1, SF-SETTINGS-1, SF-REGISTRY-1, SF-STEP-TABLE-1)
are pure logic in the `SoftwareFactory` module, each with a schema. If the
first of them made the module, the others would wait for it or edit the same
file. This item makes the module first, with a loader that never needs an
edit, and one contract test for every schema.

## Done (2026-11-28)

**Built.**

- `src/SoftwareFactory/SoftwareFactory.psd1` and `.psm1`: the loader
  dot-sources every `.ps1` under `Private/` and `Public/`, and exports the
  top-level functions that `Public/` defines, read through the parser. A new
  part adds files only.
- `tests/unit/Module.Tests.ps1`: on a copy of the real loader with planted
  files, only what `Public/` defines is exported, the name comes from the
  code and not the file name, a nested helper is not exported, the real
  module loads, and every exported name has the `Sf` noun prefix.
- `tests/unit/Schemas.Tests.ps1`: every `schemas/*.schema.json` is draft
  2020-12, has a required `schemaVersion` with a `const`, has a sample named
  `<schema>.json` or `<schema>.<case>.json` that it accepts, and every sample
  has a schema. `Test-Json` in PowerShell 7.6 reads draft 2020-12 (`$defs`,
  `enum`, `const`; measured on this PC, 2026-11-28).
- `docs/progress.md` (the log the owner reads) and `docs/owner-actions.md`
  (what only the owner can do).

**Tests.** Module 5, Schemas 10 (planted cases first, because `schemas/` is
empty until the parts land).

**Mutation checks: 9 applied, 8 caught, 1 equivalent.**

| # | Mutation | Result |
|---|---|---|
| 1 | The loader exports Private/ functions too | caught |
| 2 | The loader also reads functions nested in a function body | equivalent: PowerShell cannot export a function that exists only inside another, so nothing changes; the loader now reads top-level statements only |
| 3 | The loader exports by file name | caught |
| 4-9 | The schema checker forgets: the draft check, the const check, the required check, the sample check, a refused sample, a sample with no schema | caught |