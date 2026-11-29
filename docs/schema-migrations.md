# Schema migrations

One entry for each new schema and each schema change, newest first. The form is
in the schemas-and-contracts skill: a heading `## <schema> v1 new (<date>,
<ITEM-ID>)` or `## <schema> vN -> vM (<date>, <ITEM-ID>)`, then the paragraphs
**Change.**, **Why.** and **Migrating.**

No schema exists yet. `tests/unit/Schemas.Tests.ps1` checks each one against its sample. The first ones come with SF-GUARD-1 (`guard-decision`),
SF-STEP-TABLE-1 (`job-status`), SF-SETTINGS-1 (`target-settings`) and
SF-REGISTRY-1 (`work-types`).
