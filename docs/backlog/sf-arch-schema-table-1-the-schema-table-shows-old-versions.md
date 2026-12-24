# SF-ARCH-SCHEMA-TABLE-1: the schema table of the architecture document shows old versions

**OPEN.** Filed 2026-12-16 by SF-DECIDER-PROMPT-1. Kind: docs.

> **Open board** | Open work | 50 | **SF-ARCH-SCHEMA-TABLE-1** | **The schema table of the architecture document shows old schema versions** |

## What is wrong

The table in `docs/architecture.md`, section 3.11 The schemas, gives
version 4 for `target-settings` and 2 for `work-types`. The schemas say 9
and 3. Another line of the same document already says `work-types` v3. The
row of `merge-proof` said 4 until SF-OWNER-LABEL-RULE-1 changed it to 6,
the version of its schema, on 2026-12-24. The table has no row for `test-run-result`. No test holds the table to the schemas.

## What it must prove

- Each row of the table gives the `schemaVersion` const of its schema, and
  each schema in `schemas/` has a row.
- A test reads the table and the schemas, and fails when they disagree.
