# SF-CI-FAST-TIMES-1: the split uses the times of CI on both systems, and the CI time is measured

**OPEN.** Filed 2026-12-25 by SF-CI-FAST-1. Kind: CI, measurement.

> **Open board** | Open work | 43 | **SF-CI-FAST-TIMES-1** | **The time of one CI run after SF-CI-FAST-1 is not measured, and the plan of the shares uses computed times** |

## What it is

SF-CI-FAST-1 made the tests faster and gave each CI job 4 groups. The time of a
CI run after it was computed, not measured. The computed time of the longest
job rests on one number that only CI can give: how much slower 4 groups at once
make each file than 2 groups.

`tests/test-timings.json` has computed times, and its `source` field says so.
Each is the time of the file in the CI logs of 2026-12-25, the larger of Linux
and Windows, times how much faster or slower the file became on one Linux
container since then. Two new test files have no CI time at all.

The work, after the first CI run of SF-CI-FAST-1:

- Read the logs of all the shares, of Linux and of Windows.
- Write the start to `CI result`, and the seconds of each job, into this item.
- Give all the logs to `tools/Update-SfTestTimings.ps1` together. Each file and
  each block then keeps the larger of its two times.
- Look if 3 shares, on Windows or on Linux, still reach the target. Each job
  more takes a place from another pull request.

## What it must prove

- One CI run from its start to `CI result`, measured: less than 5 minutes, or
  the job that takes longer and its cause.
- The plan of each share before and after the new times, and the seconds that
  each group then took in CI.
- The count of shares on each system, with the reason.
