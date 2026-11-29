# Schema changes

One entry for each new schema and each schema change, newest first. The form is
in the schemas-and-contracts skill: a heading `## <schema> v1 new (<date>,
<ITEM-ID>)` or `## <schema> vN -> vM (<date>, <ITEM-ID>)`, then the paragraphs
**Change.**, **Why.** and **Old documents.**

The first schemas come with SF-GUARD-1 (`guard-decision`), SF-STEP-TABLE-1
(`job-status`), SF-SETTINGS-1 (`target-settings`) and SF-REGISTRY-1
(`work-types`).

## job-status v1 new (2026-11-28, SF-STEP-TABLE-1)

**Change.** New schema `schemas/job-status.schema.json`: the one status comment
on a job ticket, as data (design section 4). It holds the state, the round,
the work type, the CI runners, the review and security verdicts and the CI
result on the head commit, whether the owner is needed, a plain reason, and for
a merge the commit checked with the links to the review and the CI run. The
coordinator writes it from the step table's output (`Get-SfNextStep`) through
`ConvertTo-SfStatusComment`, as one fenced json block between the markers
`<!-- software-factory:job-status -->` and `<!-- /software-factory:job-status -->`.
`ConvertFrom-SfStatusComment` reads it back and reads nothing after the end
marker (Claude Code adds a footer to every comment a routine posts).

**Why.** CLAUDE.md hard rule 1: the status comment crosses from the
coordinator to the guard and the app, so it needs a contract before it has a
writer.

**Old documents.** No earlier version exists. The reader refuses any other
`schemaVersion` by name and the job waits for the owner; the step table never
writes over a status comment it cannot read. Tests:
`tests/unit/JobStatusComment.Tests.ps1`, `tests/unit/StepTable.Tests.ps1`, and
the two samples in `tests/unit/Schemas.Tests.ps1`.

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

## target-settings v1 new (2026-11-28, SF-SETTINGS-1)

**Change.** New schema `schemas/target-settings.schema.json`: what is special
to one target (design section 9). The bootstrap writes it as
`.factory/settings.json` in the target, and the owner changes it through the
app. `Read-SfTargetSettings` reads it for the coordinator, the guard and the
decider. It holds the risky paths, the version limits, the paid tests, the CI
runners, the release steps, the builder share for later versions, whether the
factory merges by itself, who makes the merge call (`mergeCall`), the spend
limits, the trusted sources (`trustedSources`: the accounts whose comments
count as the factory's own) and the coordinator's lock issue and Azure
region. It holds no role choices: the work-type registry holds those. A path
pattern that can never match a path is refused by the schema and the reader.
Samples: `target-settings.json` (the sandbox, with a public repository),
`target-settings.minimal.json` (the required fields only) and
`target-settings.azure-functions.json` (the Azure Functions app makes the
merge call, with no lock issue).

The independent review changed v1 before it reached `main`, so no version
was bumped: `roles` was removed, `trustedSources` and `mergeCall` were added,
`coordinator` and its lock issue became optional (the coordinator settings
are checked against the registry's choice), and the path pattern rule became
strict.

**Why.** Design rule 10: the factory names no target, so every target fact is
a setting. Before this item the factory had no place for them.

**Old documents.** None: this is the first version. The reader refuses any
other `schemaVersion` by name and reads nothing else of that file.
`tests/unit/Settings.Tests.ps1` holds the reader and the schema to each
other, field by field, and `tests/unit/Schemas.Tests.ps1` checks the three
samples.
