# SF-CATALOGUE-NEEDS-1: a catalogue entry carries what it needs and its agent file, so a new work type needs no code change

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code and schema.

> **Open board** | Open work | 81 | **SF-CATALOGUE-NEEDS-1** | **A new work type needs code edits in four places** |

## What it is

The review found that a new work type needs code edits in four places:

- `Get-SfBootstrapToolNeed` throws on a key it does not know
  (`BootstrapPlan.ps1`, lines 60 to 83).
- The agent file map is fixed (`BootstrapPlan.ps1`, lines 217 to 225).
- `Get-SfCoordinatorSettingsProblem.ps1` (line 35) has a fixed set.
- The `mergeCall` list is fixed (`target-settings.schema.json`, line 132).

On the coordinator branch, `Invoke-SfCoordinatorRun.ps1` also names
`routines-coordinator` and never reads the registry.

Each catalogue entry carries `needs` and `agentFile`, and the code reads
them. The `work-types` schema changes, with its `schemaVersion` bump. Check
the version in the other open branches first.

**Done in SF-INSTALL-NOVICE-1 (2026-11-29):** `work-types` v2 adds `needs`
and `agentFile`; `Get-SfBootstrapToolNeed` and `Get-SfAgentFilePlan` read the
catalogue, with the test and the mutations (M28, M29) that the first point
below asks for. Still open here: the fixed set in
`Get-SfCoordinatorSettingsProblem.ps1`, the fixed `mergeCall` list in the
`target-settings` schema, and the coordinator entry point that names
`routines-coordinator`.

## What it must prove

- A Pester test: a new catalogue entry in a test copy of the catalogue gives
  a bootstrap plan with its tool need and its agent file, with no code
  change. (Done: `tests/unit/InstallNovice.Tests.ps1`.)
- A mutation that brings back the fixed map fails the test. (Done: M28.)
- A new coordinator entry needs no change to `Get-SfCoordinatorSettingsProblem`
  or to the `mergeCall` list.
