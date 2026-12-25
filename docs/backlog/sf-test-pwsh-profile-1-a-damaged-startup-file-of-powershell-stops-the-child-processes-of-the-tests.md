# SF-TEST-PWSH-PROFILE-1: a damaged startup file of PowerShell stops the child processes of the tests

**OPEN.** Filed 2026-12-24 by SF-TEST-PATH-LENGTH-1. Kind: tests.

> **Open board** | Open work | 42 | **SF-TEST-PWSH-PROFILE-1** | **A full test run failed 25 tests because a startup file that all pwsh processes of one user share was probably damaged** |

## What it is

One full run of the suite on 2026-12-24, on Linux with PowerShell 7.5.4,
failed 25 tests in three files that start a child `pwsh`:
`MergeWorkflow.Tests.ps1`, `PcWorkerScript.Tests.ps1` and
`PesterParallel.Tests.ps1`. Each child that gave a reason stopped at its start:

    Unhandled exception. System.IO.FileLoadException: The given assembly name was invalid.
    File name: 'JsonSchema.Net, Version=7.0.0.0, Culture=neutral, PublicKeyT'

The same commit passed the next full run, which had a cache folder of its own
(`XDG_CACHE_HOME`). Another test run of the same user ran at the same time as
the run that failed.

## The cause

- **Measured:** `pwsh` keeps the file `StartupProfileData-NonInteractive` in
  the cache folder of the user (`~/.cache/powershell` on Linux). The file
  holds assembly names. With the name of `JsonSchema.Net` in it cut at
  `PublicKeyT`, two starts of `pwsh` out of two stopped with the exact error
  above.
- **Not certain:** the crash may depend on time. In a second measurement, two
  starts with a damaged file both printed their output, and one crash was seen.
  A proof test must not trust one start.
- **Not known:** if the file was damaged in the run that failed, and what damaged it. The file was
  written again before anybody read it. All `pwsh` processes of one user
  write the same file, and the groups of one test run are such processes, so
  two writes at the same time are the likely cause. Nothing measured that.
- **Not measured:** Windows, and a CI runner.

## What it must prove

- The test runner gives each group of tests, and each child that a test
  starts, a cache folder that no other run uses. A test plants a damaged
  startup file in the user's cache folder, and a run of the groups passes.
- On Windows, the item says which setting moves the file, with a source or a
  measurement, or it says that this is not known.

## Measured again on 2026-12-24 (SF-PC-SESSION-VARIABLE-FLAKE-1)

- With every assembly name in the file cut at `PublicKeyT`, 20 of 20 worker
  starts stopped at the start of `pwsh`. With one name cut, or with the file
  cut in half, 0 of 20 stopped.
- No damage came by itself in 1440 starts of `pwsh`, 12 at once with one
  shared cache folder, on Linux.
