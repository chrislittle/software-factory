# Schema changes

One entry for each new schema and each schema change, newest first. The form is
in the schemas-and-contracts skill: a heading `## <schema> v1 new (<date>,
<ITEM-ID>)` or `## <schema> vN -> vM (<date>, <ITEM-ID>)`, then the paragraphs
**Change.**, **Why.** and **Old documents.**

The first schemas come with SF-GUARD-1 (`guard-decision`), SF-STEP-TABLE-1
(`job-status`), SF-SETTINGS-1 (`target-settings`) and SF-REGISTRY-1
(`work-types`).

## target-settings v1 new (2026-11-28, SF-SETTINGS-1)

**Change.** New schema `schemas/target-settings.schema.json`: what is special
to one target (design section 9). The bootstrap writes it as
`.factory/settings.json` in the target, and the owner changes it through the
app. `Read-SfTargetSettings` reads it for the coordinator, the guard and the
decider. Samples: `target-settings.json` (the sandbox, with a public
repository), `target-settings.minimal.json` (the required fields only) and
`target-settings.azure-functions.json` (the Azure Functions coordinator and
the GitHub Copilot choices).

**Why.** Design rule 10: the factory names no target, so every target fact is
a setting. Before this item the factory had no place for them.

**Old documents.** None: this is the first version. The reader refuses any
other `schemaVersion` by name and reads nothing else of that file.
`tests/unit/Settings.Tests.ps1` holds the reader and the schema to each
other, field by field, and `tests/unit/Schemas.Tests.ps1` checks the three
samples.
