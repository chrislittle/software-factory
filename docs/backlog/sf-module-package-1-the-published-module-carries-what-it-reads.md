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
- `FunctionsToExport` names each Public function by hand, and
  `tests/unit/ModulePackage.Tests.ps1` fails when one is missing. Done for
  `Invoke-SfCoordinatorRun`: SF-INSTALL-NOVICE-1 added it when it merged
  feat/sf-coordinator-1 from main (2026-11-29).

Publishing itself is SF-GALLERY-PUBLISH-1.

## What it must prove

- A test that copies only the package's files to a temporary folder,
  imports the module from there, and runs `Invoke-SfBootstrap -PlanOnly`
  (mocked boundary) and `Test-SfFactoryReady` (mocked boundary).
- A test that the manifest's GUID is the one allowed id, with a planted
  second id in another file that still fails the identifier test.


## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", names one more file that the
package must hold: the release record (SF-RELEASE-RECORD-1). The readers
take their schema versions from it, so a package with no record cannot read
a settings file.

## Added 2026-12-04 (SF-AGENT-INSTALL-1)

Design section 16: an AI agent reads `docs/agent-guide.md` from the factory
before it installs, updates or checks a target. Today it reads the file
from a clone. A module from the PowerShell Gallery has no `docs` folder. So
the package also holds the agent guide, and the prompts in the README say
where the guide is in an installed module. A test reads the guide from the
copied package.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 10 (blocks v1): the one install method cannot ship. The module reads files outside its folder (`Start-SfApp.ps1:61`; `WorkTypeRegistry.ps1:19`), and the manifest has no GUID. The review orders the work: SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1, SF-INSTALL-CLEAN-PC-1, SF-APP-LOCAL-2.

## Added 2026-12-24 (SF-SHARING-FILES-1)

The MIT licence says that each copy holds the copyright line and the licence
text. The `LICENSE` file is at the root of the repository, outside the module
folder. So a package built from `src/SoftwareFactory` alone does not hold it.
The package must also hold `LICENSE`. The test that copies only the package's
files checks that the file is there and is the same as the one at the root.
