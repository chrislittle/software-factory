# SF-ARCH-SCHEMA-TABLE-1: the schema table of the architecture document shows old versions

**DONE 2026-12-24.** PR: fix/sf-readme-state-1-a-coming-link-to-a-done-item-fails. Filed 2026-12-16 by SF-DECIDER-PROMPT-1. Kind: docs.

> **Open board** | Closed since this list was last checked | 1 | **SF-ARCH-SCHEMA-TABLE-1** | 2026-12-24. **The schema table names each schema and states no version, and a test holds it to the schemas** |

## What is wrong

The table in `docs/architecture.md`, section 3.11 The schemas, gives
version 4 for `target-settings`, 2 for `work-types` and 4 for
`merge-proof`. The schemas say 10, 3 and 5. Other lines of the same
document already say `work-types` v3 and `merge-proof` v5. The table has
no row for `test-run-result`. No test holds the table to the schemas.

## What it must prove

- Each row of the table gives the `schemaVersion` const of its schema, and
  each schema in `schemas/` has a row.
- A test reads the table and the schemas, and fails when they disagree.

## Done (2026-12-24)

SF-README-STATE-1 did this work, because finding 12 of SF-ARCH-REVIEW-1 names
the same defect.

- The table states no version. Each schema file gives its own version, so the
  document cannot show an old one. This replaces the first point above.
- `tests/unit/DocumentState.Tests.ps1` fails when a schema has no row, when a
  row has no schema, and when the document states a schema version again.
- Mutation checks: 6 applied, 6 caught, with the names that the list in the
  Done section of `sf-readme-state-1-readme-claims-follow-the-item-states.md`
  gives them:
  - A03: a schema left out of the table;
  - A06: a schema version written again;
  - P1: the pattern of a schema version switched off;
  - R06: no message for a name that the document leaves out;
  - R07: no message for a name that the code does not have;
  - R08: no message for a name that is there two times.
