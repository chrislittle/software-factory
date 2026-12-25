# SF-COORDINATOR-TEST-SPLIT-1: the coordinator tests are several files, so that CI can be faster

**OPEN.** Filed 2026-12-24 by SF-CI-SHARD-1. Kind: tests.

> **Open board** | Open work | 20 | **SF-COORDINATOR-TEST-SPLIT-1** | **The slowest test file takes 400 of 1281 seconds. It runs in parts now, and each part reads the whole file again** |

## What it is

CI runs the Pester files as shares (SF-CI-SHARD-1). One test file always runs
in one process. `tests/unit/Coordinator.Tests.ps1` takes 158.8 of the 995.0
seconds in `tests/test-timings.json` (measured 2026-12-24). With 3 shares,
each share takes about 176 of those seconds. A fourth share saves only 17: the coordinator
tests alone take 159. More shares save nothing.

## What SF-CI-BALANCE-1 changed (2026-12-25)

The runner now cuts this file into parts by its Describe blocks, so the file
no longer sets the lower limit of CI. This item is less urgent.

Measured on 2026-12-25 (Linux, 4 cores, one group): the file has 28 blocks,
and its blocks take 400.3 of the 1281.4 seconds in `tests/test-timings.json`.
It runs in 3 parts of about 133 s. An even group has 224 s with 3 shares of 2
groups.

SF-CI-FAST-1 (2026-12-25) cuts the file finer, into 4 parts. Its largest block
sets the lower limit of a CI job again: about 155 s of the expected CI times,
162 s in a container. The other groups of that job take 84 to 106 s. To divide
"a job at To sort gets its job facts" into two Describe blocks is enough to
take that limit away, and it needs no new file.

What is less urgent now:

- The new count of shares. More shares can help now, down to about 133 s for
  a group.

What stays:

- The largest block, "a job at To sort gets its job facts", takes 108.7 s. No
  part can take less than its largest block.
- Each part reads the whole file and runs its set-up again.
- Many pull requests edit this one file, and they conflict.

The work:

- Split `Coordinator.Tests.ps1` into two or more files, each with a part of
  its Describe blocks. The shared set-up moves to one file that each of them
  loads, as `tests/unit/_MergeProofAnswers.ps1` does.
- Measure the new files, and write them with `tools/Update-SfTestTimings.ps1`.
- Split the largest block too, or the new file that holds it is the limit.
- Then work out the count of shares again. SF-CI-SHARD-1 shows how.

## What it must prove

- The count of tests that pass is the same before and after the split.
- No new file takes more than half of the seconds the old file took.
- One CI run on a pull request is faster than the run before it, measured. If
  the count of shares does not change, the item says why.
