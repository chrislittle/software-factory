# SF-MERGE-DECISION-VERSION-1: the merge command reads a guard decision of any schema version

**OPEN.** Filed 2026-12-24 by SF-STEP-GUARD-JOIN-1. Kind: code.

> **Open board** | Open work | 146 | **SF-MERGE-DECISION-VERSION-1** | **The merge command does not check the schema version of the guard decision** |

## What it is

Two parts read the guard decision: the step table and the merge command.
The step table refuses a decision whose `schemaVersion` it does not know
(`Test-SfGuardDecisionShape`). The plan of the merge command
(`Get-SfMergeCommandPlan` in
`src/SoftwareFactory/Private/mergecommand/MergeCommandPlan.ps1`) reads
`decision`, `headCommit`, `pullRequest` and the text of each reason. It never
reads `schemaVersion`. CLAUDE.md hard rule 1 and the schemas-and-contracts
skill say that a reader refuses a version it does not know.

`tests/unit/MergeCommand.Tests.ps1` shows it. The schema is version 3, and the
test "an allow for ... is Not known, and nothing merges" gives the plan a
version 2 allow and expects the outcome `merge`.

The effect today is low. The merge command runs the guard in the same process,
from the same copy of the module, so the two versions are the same. A later
schema version that changes the meaning of a field has no check here.

The change touches the merge code, so it needs the security pass (AGENTS.md
section 5).

## What it must prove

- The plan gives Not known, and no merge call, for a guard decision of an
  older version, of a newer version, and with no version.
- The plan and the step table use one check of the shape of the decision.
- The hand-written decisions in `tests/unit/MergeCommand.Tests.ps1` have the
  version of the real schema, and the real schema accepts each allow.
- Each new refusal has a mutation check.
