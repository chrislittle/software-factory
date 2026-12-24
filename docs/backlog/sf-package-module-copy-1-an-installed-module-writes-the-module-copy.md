# SF-PACKAGE-MODULE-COPY-1: the bootstrap of an installed module writes the module copy of a target

**OPEN.** Filed 2026-12-24 by SF-MODULE-PACKAGE-1. Kind: design and code.

> **Open board** | Open work | 141 | **SF-PACKAGE-MODULE-COPY-1** | **An owner who installs the module from the PowerShell Gallery still needs a clone of the factory for the first install** |

## What is wrong

Design section 14.5: the bootstrap writes the module copy into a target from
one commit on the factory's `main`, and `factory-commit.txt` names that
commit. It reads the files and the commit with git, from a clone.

An installed package has no git data. It names no commit, and nothing in it
proves that its files are a commit on `main`. So `Read-SfFactoryModuleSource`
is Not known, and the plan stops when the GitHub Actions coordinator is on.
The starter set has that coordinator on. With only the Copilot start on, the
pull request holds no Copilot start file, and Your actions says why. The one
install method of design section 14.6 then does not give a first install.

This does not stop the first end-to-end run: that run uses a clone.

## What to build

The design first (sections 14.5, 14.6 and 15). Two ways to compare:

- The package holds a list, written by `tools/Build-SfModulePackage.ps1` from
  a clean clone on `main`: the commit, and the git blob id of each file. The
  bootstrap checks each file against the list. The module copy keeps the
  layout of the factory, so the files go back to `src/SoftwareFactory/` and
  `schemas/`. The design says what the list proves: the same person or thing
  that changes a file of an installed module can change the list too.
- The workflow installs the published version, and the target needs no copy
  (SF-ACTIONS-GALLERY-1).

The update of an older copy also needs the blob ids of the commit that the
copy names. A package holds only its own. The design says what an update from
a package does: today it is Not known, and nothing is written over.

## What it must prove

- Pester tests: a plan from the package gives the same module copy, file by
  file, as a plan from the clone at that commit.
- A changed, a missing and an added file of the installed module each give
  Not known, and no copy. A mutation check for each.
- A package from a clone with a change that no commit holds, or at a commit
  that is not on `main`, names no commit, and the plan says so.
- The bootstrap of an installed module runs no git.
- The change is in `src/SoftwareFactory/Private/external/`, so it gets the
  security pass (AGENTS.md section 5).
