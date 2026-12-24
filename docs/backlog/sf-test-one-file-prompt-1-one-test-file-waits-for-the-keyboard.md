# SF-TEST-ONE-FILE-PROMPT-1: a run of one test file can wait for the keyboard and never end

**OPEN.** Filed 2026-12-24 by SF-APP-HONEST-1. Kind: tests.

> **Open board** | Open work | 145 | **SF-TEST-ONE-FILE-PROMPT-1** | **A run of one test file can wait for the keyboard with no end, while the full suite passes** |

## What it is

Measured 2026-12-24 on Linux, with PowerShell 7.5.4 and Pester 5.9.1:

- `./tools/Invoke-SfTests.ps1 -TestsOnly -TestPath tests/unit/AppDemo.Tests.ps1`,
  started from a shell script, showed the prompt "Repository:" and waited. A
  time limit of 540 seconds stopped it.
- The same command with `pwsh -NonInteractive` and no keyboard input passed:
  26 passed, 0 failed.

The full suite does not show this: `tools/Invoke-SfPesterParallel.ps1` starts
each group with `-NonInteractive`. A run of one file runs in the caller's own
process, so a call with a missing mandatory parameter asks for it.

Not known: which test makes the prompt. A call of `Start-SfApp -Demo
-Repository` by hand gave an error and no prompt.

## What it must prove

- The test that makes the prompt is named, and no longer makes it.
- A run of one file that would ask for a value fails with a message, and does
  not wait. A test with a planted prompt shows it.
