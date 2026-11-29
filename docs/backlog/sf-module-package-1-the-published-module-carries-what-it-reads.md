# SF-MODULE-PACKAGE-1: the published module carries every file it reads, and a fixed module id

**OPEN.** Filed 2026-11-29 by SF-INSTALL-NOVICE-1. Kind: code.

> **Open board** | Open work | 46 | **SF-MODULE-PACKAGE-1** | **A module installed from the PowerShell Gallery would not find the schemas it reads** |

## What is wrong

SF-INSTALL-NOVICE-1 made the module manifest ready for the PowerShell
Gallery. Two things stop a package built from `src/SoftwareFactory` alone:

- The module reads files from the repository folders around it.
  `Get-SfWorkTypeSchemaText` reads `../../../../schemas/work-types.schema.json`
  from the module folder, and other readers may do the same. A package holds
  only the module folder, so those reads fail after an install from the
  Gallery.
- The manifest has no GUID. `tests/unit/NoLiveIdentifiers.Tests.ps1` refuses
  every id that is not a placeholder, so a module id needs its own allowance
  in that test, for the manifest only.
- `FunctionsToExport` names each Public function by hand. When
  feat/sf-coordinator-1 merges, its `Invoke-SfCoordinatorRun` must be added
  to the list in the same merge, or `tests/unit/ModulePackage.Tests.ps1`
  fails (review round 1 of SF-INSTALL-NOVICE-1).

Publishing itself is SF-GALLERY-PUBLISH-1.

## What it must prove

- A test that copies only the package's files to a temporary folder,
  imports the module from there, and runs `Invoke-SfBootstrap -PlanOnly`
  (mocked boundary) and `Test-SfFactoryReady` (mocked boundary).
- A test that the manifest's GUID is the one allowed id, with a planted
  second id in another file that still fails the identifier test.
- After feat/sf-coordinator-1 merges, `ModulePackage.Tests.ps1` passes with
  `Invoke-SfCoordinatorRun` in `FunctionsToExport`.
