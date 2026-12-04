# SF-CI-SUITE-TIME-1: the test suite gets slower with each item

**OPEN.** Filed 2026-12-04 by SF-CI-TEST-TIMEOUT-1. Kind: CI and tools.

> **Open board** | Open work | 60 | **SF-CI-SUITE-TIME-1** | **The test suite gets slower with each item** |

## What it is

On 2026-12-04 the job "Gates and Pester tests" took 6 to 8.5 minutes, and two
runs on main went past the old limit of 10 minutes (SF-CI-TEST-TIMEOUT-1). Each
item adds tests. A slow suite delays each merge and each builder's full run.

## What it must prove

- The time of the tests job is measured on main before and after the change.
- The suite runs faster (for example, test files in parallel jobs) and still
  runs every test and every gate that `tools/Invoke-SfTests.ps1` runs today.
- `CI result` still needs every job.
