# SF-MODULE-1: the module skeleton and the schema checker, so parts can be built at the same time

**DONE 2026-11-29.** PR: chore/module-skeleton.

> **Open board** | Closed since this list was last checked | 1 | **SF-MODULE-1** | 2026-11-29. **The module loads every part from its own files, and one test checks every schema against its sample.** |

## What it is

Four stage 1 parts (SF-GUARD-1, SF-SETTINGS-1, SF-REGISTRY-1, SF-STEP-TABLE-1)
are pure logic in the `SoftwareFactory` module, each with a schema. If the
first of them made the module, the others would wait for it or edit the same
file. This item makes the module first, with a loader that never needs an
edit, and one contract test for every schema.

## Done (2026-11-29)

**Built.**

- `src/SoftwareFactory/SoftwareFactory.psd1` and `.psm1`: the loader reads
  every `.ps1` under `Private/` and `Public/` through the parser, refuses to
  load when one function name is defined in two files (in any case) or when an
  exported name is not Verb-SfNoun, then dot-sources the files and exports the
  top-level functions that `Public/` defines. A new part adds files only.
- `tests/unit/Module.Tests.ps1`: on a copy of the real loader with planted
  files, only what `Public/` defines is exported, the name comes from the
  code and not the file name, a nested helper is not exported, the real
  module loads, five bad public names are refused and a good one loads, and
  one name in two files is refused (two private parts, public and private,
  two cases).
- `tests/unit/Schemas.Tests.ps1`: every `schemas/*.schema.json` is draft
  2020-12, has a required `schemaVersion` with a `const`, has a sample named
  `<schema>.json` or `<schema>.<case>.json` that it accepts, and every sample
  has a schema. A schema that cannot load (a `$ref` it cannot resolve) is
  reported as a broken schema, not as a refused sample. `Test-Json` in
  PowerShell 7.6 reads draft 2020-12 (`$defs`, `enum`, `const`; measured on
  this PC, 2026-11-28). CI's PowerShell version is not pinned; the CI run of
  this pull request is the measurement there.
- `docs/progress.md` (the log the owner reads) and `docs/owner-actions.md`
  (what only the owner can do). They are here because the build session works
  while the owner is away, and the parallel parts that start after this item
  each add lines to them; the session brief asks for both before that work
  starts.

**Tests.** Module 27, Schemas 12 (planted cases first, because `schemas/` is
empty until the parts land).

**Mutation checks: 26 applied, 25 caught, 1 equivalent.**

| # | Mutation | Result |
|---|---|---|
| 1 | The loader exports Private/ functions too | caught |
| 2 | The loader also reads functions nested in a function body | equivalent: PowerShell cannot export a function that exists only inside another, so nothing changes; the loader now reads top-level statements only |
| 3 | The loader exports by file name | caught |
| 4-9 | The schema checker forgets: the draft check, the const check, the required check, the sample check, a refused sample, a sample with no schema | caught |
| 10-11 | The loader: no check for one name in two files; that check made case-sensitive | caught (3, 1 failed) |
| 12-13 | The loader: no Verb-SfNoun rule; the rule made case-insensitive | caught (5, 3 failed) |
| 14 | The loader: no Stop while part files load | caught (1 failed) |
| 15 | The loader exports every function it read | caught (2 failed) |
| 16 | The schema checker calls a broken schema a refused sample | caught (1 failed) |
| 17-18 | The loader: no check of scoped definitions; the function drive not read | caught (3, 1 failed) |
| 19 | The loader: no duplicate check while loading | caught (1 failed) |
| 20-21 | The loader: the verb list not read; the old verb pattern | caught (1, 2 failed) |
| 22 | The loader keeps the load-time error preference as a module variable | caught (1 failed) |
| 23 | The schema checker reads Test-Json errors only on a False answer | caught (1 failed) |
| 24-25 | The loader: owned functions not checked after each file; script blocks not compared | caught (5, 4 failed) |
| 26 | The loader removes every variable after loading, parts' included | caught (1 failed) |

**Independent review: FIX FIRST, 3 must fix, all fixed.**

1. The Sf-prefix test read the real module's exports, which are empty, so it
   could not fail; and `-notmatch` ignores case. Fixed: the rule is in the
   loader, case-sensitive, and five planted bad names are refused.
2. Two parts could define one function name, and the file loaded last
   replaced the other with no error. Fixed: the loader refuses, with both file
   names.
3. The two new docs files had no reason in this section. Fixed above.

Its notes, also fixed: the log's heading and wording; the file title "Owner
actions" (the app's panel is "Your actions"); the external-call guard in
`Module.Tests.ps1`; a broken schema reported as broken; a `Write-Error` while
a part file loads now stops the import (test).

**Re-review of the fixes: FIX FIRST, 1 must fix, 3 should fix, all fixed.**

1. `Test-Json` answers True for a schema it cannot parse and only writes the
   error "Cannot parse the JSON schema." (measured). The checker read errors
   only on False, so an unchecked contract reported clean. Fixed: every error
   is read, whatever the answer; test with `"type":"objekt"`.
2. The load-time error preference stayed as a module variable, so module
   functions stopped following the caller. Fixed: the variable made for the
   load is removed after it; test.
3. The name rule refused the approved verbs ConvertTo and ConvertFrom. Fixed:
   the verb must be in `Get-Verb`; tests for both and for an unapproved verb.
4. `function global:X`, `${function:X} = {}` and a function inside a
   top-level block passed the duplicate check. Fixed: scoped definitions and
   function-drive assignments are refused, and a second check while loading
   refuses any name a second file leaves behind; tests for each.

**Second re-check: FIX, 1 must fix, 1 should fix, both fixed.**

1. The loader's own variables (`$file`, `$key`, `$approvedVerbs`) shared the
   scope the parts load into, and its clean-up removed a part's variable of
   the same name. Fixed: every loader variable starts with `$sfLoad`, and
   only those are removed; test.
2. A later file could still replace or remove a part's function through
   `Set-Item`, `Invoke-Expression`, a helper dot-sourced from outside `src`,
   or `Remove-Item`. Fixed: after each file, every function an earlier part
   left behind must still be there with the same script block; a test for
   each way.
