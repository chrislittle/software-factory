# SF-COORDINATOR-TEST-SPLIT-1: the coordinator tests are several files, so that CI can be faster

**OPEN.** Filed 2026-12-24 by SF-CI-SHARD-1. Kind: tests.

> **Open board** | Open work | 20 | **SF-COORDINATOR-TEST-SPLIT-1** | **The slowest test file takes 159 of 995 seconds, and one file runs in one process: no more CI jobs can make CI faster than that file** |

## What it is

CI runs the Pester files as shares (SF-CI-SHARD-1). One test file always runs
in one process. `tests/unit/Coordinator.Tests.ps1` takes 158.8 of the 995.0
seconds in `tests/test-timings.json` (measured 2026-12-24). With 3 shares,
each share takes about 176 of those seconds. A fourth share saves only 17: the coordinator
tests alone take 159. More shares save nothing.

The work:

- Split `Coordinator.Tests.ps1` into two or more files, each with a part of
  its Describe blocks. The shared set-up moves to one file that each of them
  loads, as `tests/unit/_MergeProofAnswers.ps1` does.
- Measure the new files, and write them with `tools/Update-SfTestTimings.ps1`.
- Then work out the count of shares again. SF-CI-SHARD-1 shows how.

## What it must prove

- The count of tests that pass is the same before and after the split.
- No new file takes more than half of the seconds the old file took.
- One CI run on a pull request is faster than the run before it, measured. If
  the count of shares does not change, the item says why.
