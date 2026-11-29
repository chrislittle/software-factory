# Schema changes

One entry for each new schema and each schema change, newest first. The form is
in the schemas-and-contracts skill: a heading `## <schema> v1 new (<date>,
<ITEM-ID>)` or `## <schema> vN -> vM (<date>, <ITEM-ID>)`, then the paragraphs
**Change.**, **Why.** and **Old documents.**

The first schemas come with SF-GUARD-1 (`guard-decision`), SF-STEP-TABLE-1
(`job-status`), SF-SETTINGS-1 (`target-settings`) and SF-REGISTRY-1
(`work-types`).

## work-types v1 new (2026-11-28, SF-REGISTRY-1)

**Change.** New schema `schemas/work-types.schema.json`: the work-type
registry of one target (design section 7). It holds one entry for each choice
of each role of design section 3a. Each entry has its key, name, roles,
product, model, where it runs, what it can take, its CI runners, what pays for
it, on or off, proven or to prove, whether the owner accepts it unproven, and
its start, status and stop scripts. A builder entry also has its limit with
the reason, and its place in the routing order. The bootstrap writes it as
`.factory/work-types.json` in the target, and the owner changes it through the
app. `ConvertFrom-SfWorkTypeRegistry` reads it.

**Why.** CLAUDE.md hard rule 1: the registry crosses from the owner and the
bootstrap to the coordinator and the app, so it needs a contract before it has
a writer.

**Old documents.** No earlier version exists. The reader refuses any other
`schemaVersion` by name, and names a missing field. Tests:
`tests/unit/Registry.Tests.ps1`, and the samples `work-types.json` and
`work-types.copilot-only.json` in `tests/unit/Schemas.Tests.ps1`.
