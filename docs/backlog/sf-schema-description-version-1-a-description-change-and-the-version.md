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

## Two more descriptions wait for this answer

Added 2026-12-24 by SF-APP-HONEST-1. The descriptions of
`schemas/work-types.schema.json` and `schemas/target-settings.schema.json`
say that the owner changes the file through the app. That is false: the app
can only pause and resume (`schemas/app-action.schema.json`). SF-APP-HONEST-1
left both schemas as `main` has them, because hard rule 1 as written asks for
a version bump, and a bump makes readers refuse documents for no change in
shape. This item now holds the change.

In each file, replace the words "the owner changes it through the app" in
the top `description` with these words, and keep the rest of the text:

> the owner changes it with a pull request; the app shows it and cannot change it

So the two sentences become:

- `work-types`: "The bootstrap writes it as .factory/work-types.json in the target (design section 13); the owner changes it with a pull request; the app shows it and cannot change it."
- `target-settings`: "The bootstrap writes it as .factory/settings.json in the target (design section 13); the owner changes it with a pull request; the app shows it and cannot change it."

The description of `model` in `work-types` also says "or what is still to be
measured". Check it at the same time against SF-MODEL-CHOICE-1.

## What it must prove

- The descriptions of `work-types` and `target-settings` have the exact words
  above, and no schema description says that the owner changes a file in the
  app.
- The description of `ciResultRun` says a job named CI result of a
  workflow run, and that its link is the page of the job. Done 2026-12-24 by
  SF-CONTROL-ISSUE-JOBS-1: `app-snapshot` version 2 changed its shape, and
  that bump holds this description too.
- The schemas-and-contracts skill (and hard rule 1, if needed) says in one
  sentence whether a change to a `description` alone keeps the version.
- If it keeps the version: a test in `tests/unit/Schemas.Tests.ps1`, or a
  review rule, that tells a description edit from a change of shape.
- If it bumps the version: `work-types` and `target-settings` each get a
  bump, with an entry in `docs/schema-changes.md`, and their readers read it.
- `tools/Update-SfCopilotInstructions.ps1` runs if the skill's description
  or hard rule 1 changes.
