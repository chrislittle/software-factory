# SF-MODULE-COPY-LICENSE-1: the module copy in a target has no licence text

**OPEN.** Filed 2026-12-24 by SF-MODULE-PACKAGE-1. Kind: code.

> **Open board** | Open work | 142 | **SF-MODULE-COPY-LICENSE-1** | **The module copy that the bootstrap writes into a target has no licence text** |

## What is wrong

The bootstrap writes `.factory/module/` into a target that runs the GitHub
Actions coordinator (design section 14.5). The copy has
`src/SoftwareFactory/`, `schemas/` and `factory-commit.txt`. It has no
`LICENSE`. The MIT licence asks for its text in each copy, and design section
14.6 says the same of the package. The package has the file. The module copy
does not.

## What to build

- `Get-SfFactoryTreeBlobs` in
  `src/SoftwareFactory/Private/external/FactorySource.ps1` also reads
  `LICENSE`, and the copy has it at `.factory/module/LICENSE`.
- The plan knows a copy from before this change: the update adds the file and
  does not read its absence as a change that the owner made.
- Design section 14.5 names the file.

## What it must prove

- Pester tests: a first install and an update of an older copy each write
  `.factory/module/LICENSE` with the bytes of the commit.
- A second run on that target changes nothing.
- A mutation check: the file left out makes a test fail.
