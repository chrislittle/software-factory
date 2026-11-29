# SF-GALLERY-PUBLISH-1: the SoftwareFactory module is on the PowerShell Gallery

**OPEN.** Filed 2026-11-29 by SF-INSTALL-NOVICE-1. Kind: code and owner action.

> **Open board** | Waiting on the owner | 20 | **SF-GALLERY-PUBLISH-1** | **Nobody can install the factory from the PowerShell Gallery yet** |

## What is wrong

SF-INSTALL-NOVICE-1 made the module manifest ready for the PowerShell
Gallery, but nothing is published. Three things are still open:

- The manifest has no GUID. `tests/unit/NoLiveIdentifiers.Tests.ps1` refuses
  every id that is not a placeholder, so a module id needs its own allowance
  in that test, for that one file.
- `ProjectUri` is a placeholder (`https://example.com/software-factory`), and
  `LicenseUri` is left out. The owner chooses the licence and whether the
  repository is public (design section 12).
- Publishing needs the owner's PowerShell Gallery account and API key. The
  key lives in a GitHub secret; no build session holds it.
- The module loads `schemas/` and `Templates/` from the repository folders
  around it (`Get-SfWorkTypeSchemaText` reads `../../../../schemas`). A
  published module holds only `src/SoftwareFactory`, so the package must take
  the schemas with it, and the readers must find them there.

## What it must prove

- A test that the published package holds every file the module reads at
  run time (schemas, templates), and that `Import-Module` of the package
  alone runs `Test-SfFactoryReady` and `Invoke-SfBootstrap -PlanOnly`.
- The GUID allowance in the identifier test, with a planted wrong id that
  still fails.
- `Install-PSResource SoftwareFactory` on a clean Windows 11, macOS and
  Ubuntu account, with no prompt but the package manager's own.
