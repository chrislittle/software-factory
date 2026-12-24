# SF-MERGE-COMMAND-INSTALLED-1: the merge command that a job names is not in an installed module

**OPEN.** Filed 2026-12-24 by SF-MODULE-PACKAGE-1. Kind: code.

> **Open board** | Open work | 143 | **SF-MERGE-COMMAND-INSTALLED-1** | **A job tells the owner to run a merge command that an installed module does not have** |

## What is wrong

When the owner makes the merge call, the next step says "Run:
tools/Merge-SfJob.ps1" (`src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1`,
line 1103). That tool is in a clone of the factory. An installed module and
the module copy of a target have no `tools/` folder, so an owner with no clone
cannot run the command.

## What to build

- One command that works in a clone and in an installed module. Read first
  what `tools/Merge-SfJob.ps1` does before it calls `Invoke-SfJobMerge`, which
  the module has. That part must not be lost.
- The sentence of the step, `docs/user-guide.md` and design section 5 name the
  same command.

## What it must prove

- A Pester test runs the command of the sentence, as it is written, from the
  folder that `tools/Build-SfModulePackage.ps1` makes, with the boundary
  mocked. The command reaches the guard.
- The guard still decides the merge, for the exact commit.
- No sentence for the owner names `tools/Merge-SfJob.ps1` as the only way.
