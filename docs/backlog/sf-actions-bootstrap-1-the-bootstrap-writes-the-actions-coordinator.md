# SF-ACTIONS-BOOTSTRAP-1: the bootstrap writes the coordinator workflow and the module copy

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-HOST-1. Kind: code.

> **Open board** | Stage 1: pieces | 41 | **SF-ACTIONS-BOOTSTRAP-1** | **An owner who chooses the GitHub Actions coordinator gets no workflow and no module copy from the bootstrap** |

## What it is

SF-ACTIONS-HOST-1 built the workflow template
(`src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml`) and
`Get-SfCoordinatorWorkflowText`, and decided in design section 14.5 that the
target holds a pinned copy of the module at `.factory/module/`. The
bootstrap does not write either yet. Today an owner can accept the GitHub
Actions coordinator in the bootstrap, and then nothing runs the coordinator:
the workflow is not there, and a routine run does nothing while the GitHub
Actions coordinator is on.

- When the GitHub Actions coordinator is on in the registry it writes, the
  bootstrap puts `.github/workflows/factory-coordinator.yml` into its pull
  request, with the name of the target's CI workflow.
- It puts the module copy into the same pull request: `src/SoftwareFactory/`
  and `schemas/` under `.factory/module/`, and
  `.factory/module/factory-commit.txt` with the factory commit (later the
  release of `factoryVersion`, SF-FACTORY-RELEASES-1).
- It writes `github-actions[bot]` as the coordinator's trusted source, with
  the GitHub App that probe 3 measured.
- A second run that finds an older copy says so in Your actions; it never
  writes over a copy the owner changed.
- The catalogue entry has no `measuredBy`, so the bootstrap's `-Tools`
  choice cannot accept it today. When the bootstrap writes the workflow,
  the entry gets `measuredBy` with the probe items, and the test in
  `tests/unit/Coordinator.Tests.ps1` that refuses one changes with it.

## What it must prove

- Pester tests of the bootstrap plan: with the GitHub Actions coordinator on,
  the plan holds the workflow and every module file; with it off, it holds
  neither; a second run plans nothing new. Each with a mutation check.
- The written workflow passes the template tests of
  `tests/unit/ActionsHost.Tests.ps1`.
- A bootstrap into a new sandbox repository gives a coordinator that moves a
  job on an issue event.
