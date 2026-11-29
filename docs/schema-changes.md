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
