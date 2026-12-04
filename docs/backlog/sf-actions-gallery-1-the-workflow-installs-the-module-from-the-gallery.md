# SF-ACTIONS-GALLERY-1: the coordinator workflow installs the module from the PowerShell Gallery

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-HOST-1. Kind: code.

> **Open board** | Assessed and recorded, not wanted yet | 20 | **SF-ACTIONS-GALLERY-1** | **Each target keeps its own copy of the factory module until the module is on the PowerShell Gallery** |

## What it is

Design section 14.5: the GitHub Actions coordinator runs the module from a
pinned copy in the target (`.factory/module/`), because the module is not on
the PowerShell Gallery yet. Publishing it is an owner action (design section
14.6). When it is published, the workflow can install the version that
`factoryVersion` names (section 14.8) instead of the copy. Then a factory
release reaches a target by a settings change, not by a pull request that
changes 60 files.

- The workflow installs the module with `Install-PSResource` at the exact
  version, from the PowerShell Gallery only.
- A version that is not on the PowerShell Gallery stops the run with Not
  known, and the job waits for the owner.
- The copy stays the fallback for a factory that is not published.

## What it must prove

- Pester tests of the workflow text: the install names an exact version and
  the PowerShell Gallery, each with a mutation check.
- A run in `factory-sandbox` installs the published module and moves a job.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", says how the GitHub Actions
coordinator runs the pin. The version that the workflow installs is
`factoryVersion` of the settings file. A run of another version refuses
(SF-FACTORY-VERSION-CHECK-1).
