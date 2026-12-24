# SF-ARCH-SCHEMA-TABLE-1: the schema table of the architecture document shows old versions

**OPEN.** Filed 2026-12-16 by SF-DECIDER-PROMPT-1. Kind: docs.

> **Open board** | Open work | 50 | **SF-ARCH-SCHEMA-TABLE-1** | **The schema table of the architecture document shows old schema versions** |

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
