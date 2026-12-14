# SF-SCHEMA-DESCRIPTION-VERSION-1: the schemas skill says whether a change to a description alone bumps the schema version

**OPEN.** Filed 2026-12-14 by SF-APP-CI-READ-WORDS-1. Kind: docs and schema.

> **Open board** | Open work | 123 | **SF-SCHEMA-DESCRIPTION-VERSION-1** | **The schemas skill says "any change bumps the version", but does not say if a description edit alone is a change** |

## What it is

The schemas-and-contracts skill and CLAUDE.md hard rule 1 say that any
change to a schema bumps `schemaVersion`. A reader refuses a document of a
version it does not know.

The description of `ciResultRun` in `schemas/app-snapshot.schema.json`
says "One check run named CI result". Since SF-CI-RESULT-READ-1, a CI
result run is a job named CI result of a workflow run, and its link is the
page of the job. The shape did not change.

SF-APP-CI-READ-WORDS-1 first changed only that description and kept
version 1. Its review found that this breaks hard rule 1 as written, so
that branch left the schema as main has it. A bump to version 2 would make
the app's snapshot source and `Merge-SfSnapshot` refuse every version 1
snapshot, for no change in shape. Earlier description edits kept the version too
(for example commit 1ae53e2 in `merge-proof`, and commit f797986 in
`target-settings`), but each one was in a pull request that also made or
bumped that schema.

The rule does not say which is right. The next builder can read it either
way.

## What it must prove

- The description of `ciResultRun` says a job named CI result of a
  workflow run, and that its link is the page of the job. The version rule
  that this item decides is followed.
- The schemas-and-contracts skill (and hard rule 1, if needed) says in one
  sentence whether a change to a `description` alone keeps the version.
- If it keeps the version: a test in `tests/unit/Schemas.Tests.ps1`, or a
  review rule, that tells a description edit from a change of shape.
- If it bumps the version: `app-snapshot` moves to version 2 with an entry
  in `docs/schema-changes.md`, and the app reads it.
- `tools/Update-SfCopilotInstructions.ps1` runs if the skill's description
  or hard rule 1 changes.
