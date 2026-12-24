---
name: schemas-and-contracts
description: How a document that crosses a part boundary is defined and changed - the JSON schemas in schemas/ (job ticket status, per-target settings file, work-type registry, guard decision), their samples, the schemaVersion bump, and the entry in docs/schema-changes.md. Use when you add or change a schema in schemas/, a sample in schemas/samples, a document the coordinator, the guard, a worker, a cloud scheduled task or the app writes or reads, or docs/schema-changes.md.
---

# Schemas and contracts

CLAUDE.md hard rule 1: every document that crosses a part boundary has a JSON
schema in `/schemas`. Never pass live PowerShell objects across a boundary.

## The documents

| Document | Who writes it | Who reads it |
|---|---|---|
| Job ticket status (the one status comment on each issue, as data) | the coordinator | the coordinator, the guard, the app |
| Per-target settings file | the bootstrap; then the owner, with a pull request | the coordinator, the guard, the decider |
| Work-type registry | the bootstrap; then the owner, with a pull request | the coordinator, the app |
| Merge proof (the proof for one merge, with the settings file in it) | the coordinator | the guard |
| Guard decision | the guard | the coordinator, the status comment, the app |
| App snapshot (what the app shows, read from GitHub at one time) | `tools/Export-SfAppSnapshot.ps1`, `Start-SfApp` | the app's snapshot source, the app's server source |
| App action, and its answer (one owner action from the page that `Start-SfApp` serves) | the app; `Start-SfApp` | `Start-SfApp`; the app |
| The decider's answer about the job facts (job-facts-answer) | the decider's model, then `New-SfDeciderAnswerComment` | the coordinator |
| The decider's input (decider-input: the job ticket, its item file and the definitions of complexity) | `New-SfDeciderInput` | the decider's model |
| Worker script input, and the worker script result (what a start, status or stop script of a work type gets and answers) | the part that runs the script in the work type's place; the script | the script; the part that ran it |

Each has `schemas/<name>.schema.json` (draft 2020-12) and a valid sample in
`schemas/samples/` that the contract tests read. A new document that crosses a
boundary gets a schema before it has a writer.

## Rules

- Every schema has a `schemaVersion` property with a `const`. Any change to a
  schema bumps it and ships with a test and an entry in
  `docs/schema-changes.md`, in the same pull request.
- A reader refuses a document whose `schemaVersion` it does not know, by
  name, and the job waits for the owner. It never guesses at a field.
- Two open branches can take the same next version: before you take one, look
  at the version in the other open branches.
- A test builds a document with the factory's own writer, or checks its
  fixture against the schema. A fixture field that no writer writes is a
  defect (review-traps).
- A rule needed in the module and in the app reads one fixture in
  `tests/fixtures/` from both test suites.

## The entry in docs/schema-changes.md

The newest entry goes at the top, under the file's title. Its heading is one
of:

```
## <schema> vN -> vM (<date>, <ITEM-ID>)
## <schema> v1 new (<date>, <ITEM-ID>)
```

Then three paragraphs, in this order, each starting with its bold word:

- `**Change.**` what changed in the schema and who writes it.
- `**Why.**` the defect or the need.
- `**Old documents.**` what happens to a document of the old version, and the
  tests.
