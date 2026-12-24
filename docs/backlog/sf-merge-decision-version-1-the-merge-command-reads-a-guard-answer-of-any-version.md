# SF-MERGE-DECISION-VERSION-1: the readers of the guard decision do not refuse each document that its schema refuses

**OPEN.** Filed 2026-12-24 by SF-STEP-GUARD-JOIN-1. Kind: code.

> **Open board** | Open work | 146 | **SF-MERGE-DECISION-VERSION-1** | **The merge command does not check the version of the guard decision, and an allow that holds a reason can merge** |

## What it is

Three places read the guard decision: the step table, the merge command, and
the coordinator run. The run reads `headCommit` before the step table does, to
find a head that moved (`CoordinatorRun.ps1`, lines 860 and 861). It does not
check the version there. The step table then checks the whole decision, except
when the run finds another commit: then it writes nothing for the job.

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

**An allow that holds a reason.** The schema refuses an allow with a reason. The
readers do not. Measured on 2026-12-24 with an allow for the head commit that
also holds one refused reason: the schema refuses the document, and the step
table gives the step `merge`. The plan of the merge command does not read the
reasons of an allow either (`MergeCommandPlan.ps1`, lines 396 to 402). This was
there before SF-STEP-GUARD-JOIN-1. The guard writes no such document today.

The effect today is low. The merge command runs the guard in the same process,
from the same copy of the module, so the two versions are the same. A later
schema version that changes the meaning of a field has no check here.

The change touches the merge code, so it needs the security pass (AGENTS.md
section 5).

## What it must prove

- The plan gives Not known, and no merge call, for a guard decision of an
  older version, of a newer version, and with no version.
- An allow that holds a reason is Not known in the step table and in the plan,
  and no merge call is made.
- The plan, the step table and the coordinator run use one check of the shape
  of the decision.
- The hand-written decisions in `tests/unit/MergeCommand.Tests.ps1` have the
  version of the real schema, and the real schema accepts each allow.
- Each new refusal has a mutation check.
