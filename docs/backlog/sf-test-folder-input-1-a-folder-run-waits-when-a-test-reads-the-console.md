# SF-TEST-FOLDER-INPUT-1: a run of a test folder waits when a test reads the console directly

**OPEN.** Filed 2026-12-24 by SF-TEST-ONE-FILE-PROMPT-1. Kind: tests.

> **Open board** | Open work | 146 | **SF-TEST-FOLDER-INPUT-1** | **A run of a test folder waits, up to its time limit of one hour, when a test reads the console directly** |

## What it is

`tools/Invoke-SfPesterParallel.ps1` starts each group with `-NonInteractive`,
so a prompt of PowerShell is an error. The group still gets the input of the
caller. A direct read of the console, or a program that a test starts and that
reads its input, waits for that input.

Measured 2026-12-24 on Linux, with PowerShell 7.5.4: a folder with one file,
whose test calls `[Console]::In.ReadLine()`, ran with an input that stayed
open. A time limit of 80 seconds stopped it. The tool's own limit is 3600
seconds. No test of this repository is known to read its input so.

A run of one file does not wait: SF-TEST-ONE-FILE-PROMPT-1 gives it an empty
input.

## What it must prove

- Each group gets an empty input. A test with a planted read, in a run whose
  own input stays open, ends and does not wait.
- The verdict, the time limit and the stop of a group stay as they are.
