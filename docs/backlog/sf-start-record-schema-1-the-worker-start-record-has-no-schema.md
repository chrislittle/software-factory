# SF-START-RECORD-SCHEMA-1: the worker start record crosses from the coordinator to a worker as plain lines, with no schema

**OPEN.** Filed 2026-11-30 by SF-REVIEWER-RULES-FROM-MAIN-1. Kind: design and code.

> **Open board** | Open work | 60 | **SF-START-RECORD-SCHEMA-1** | **The start record that tells a worker its job has no schema, so a new line in it has no version** |

## What it is

The coordinator starts a worker with one comment on the job ticket, the
start record (design section 4). The coordinator writes it
(`New-SfWorkerStartRecord`) and reads its first line back
(`ConvertFrom-SfWorkerStartRecord`). The worker reads the lines after it:
the item, the branch, the start commit, the start script, the findings, the
end record line, and, for a reviewer or a security reviewer, the rules
commit (SF-REVIEWER-RULES-FROM-MAIN-1).

The record crosses a part boundary, from the coordinator to a worker, and
SF-REVIEWER-RULES-CHECKOUT-1 adds a start script that reads it. CLAUDE.md
hard rule 1 says such a document has a JSON schema with a `schemaVersion`.
The start record has none. SF-REVIEWER-RULES-FROM-MAIN-1 added the
`Rules commit:` line with no version: a reader that knows the line and a
record made before it can only tell them apart by the missing line.

## What it must prove

- A design decision in `docs/design.md`: the start record carries a data
  part with a schema (for example a fenced JSON block or a hidden marker,
  as the status comment does), or the design says why plain lines are
  enough.
- If a schema: `schemas/worker-start-record.schema.json` with a sample,
  an entry in `docs/schema-changes.md`, and a test that the writer's output
  passes the schema and the reader refuses an unknown `schemaVersion` by
  name.
- A mutation check of the reader's refusal.
