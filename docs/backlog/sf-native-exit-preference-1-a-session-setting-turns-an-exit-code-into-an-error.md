# SF-NATIVE-EXIT-PREFERENCE-1: a setting of the caller's session turns a non-zero exit code into an error that no code expects

**OPEN.** Filed 2026-12-24 by SF-TEST-ONE-FILE-PROMPT-1. Kind: code.

> **Open board** | Open work | 148 | **SF-NATIVE-EXIT-PREFERENCE-1** | **In a PowerShell session that makes a non-zero exit code an error, the factory loses the answer that GitHub gave** |

## What it is

PowerShell has the setting `$PSNativeCommandUseErrorActionPreference`. Its
default value in PowerShell 7.5.4 is false. A person can set it to true in a
session or a startup file. With `$ErrorActionPreference` set to `Stop` too, a
program that ends with a non-zero exit code then throws, before the code that
reads the exit code runs.

Measured 2026-12-24 on Linux with PowerShell 7.5.4, with a stand-in `gh` that
answers HTTP 404 and ends with exit code 1:

- `Invoke-SfGitHubRest` says "GitHub answered HTTP 404". With both settings, it
  throws "Program "gh" ended with non-zero exit code: 1." The code that reads
  the status and decides on a retry (`GitHubRest.ps1`) does not run.
- `tools/Invoke-SfJsTests.ps1` runs each test file and names each one that
  failed. With the setting, it stops at the first failure and names no file.
  The run still fails.

`Private/external/PcWorkerProcess.ps1` reads an exit code too. It was not
measured. `tools/Invoke-SfTests.ps1` is fixed for a run of one file.

## What it must prove

- With both settings on, `Invoke-SfGitHubRest` gives the same answer, and makes
  the same retries, as with both off. A test with a stand-in `gh` shows it.
- The node test runner runs every file and names each failed one.
- Each other place in `src/` and `tools/` that reads an exit code is listed,
  and is fixed or shown to be safe.
- The setting of the caller's session does not change.
