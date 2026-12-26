# SF-COORDINATOR-TEST-SPLIT-1: the coordinator tests are several files, so that CI can be faster

**DONE 2026-12-26.** PR: fix/sf-coordinator-test-split-1-no-part-alone-limits-a-run. Filed 2026-12-24 by SF-CI-SHARD-1. Kind: tests.

> **Open board** | Closed since this list was last checked | 1 | **SF-COORDINATOR-TEST-SPLIT-1** | 2026-12-26. **The largest block of the coordinator tests is six blocks now, and the plan has no part that limits a CI run alone** |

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

## Done (2026-12-26)

**The split.** The runner cuts `Coordinator.Tests.ps1` by its top-level
Describe blocks. The block "a job at To sort gets its job facts" had a planned
155.8 s, and an even group had 118.7 s. It is six Describe blocks now, cut
along its Contexts. Two Contexts were too heavy, so they are in more than one
block. Each block repeats the name of its Context.

No test body changed. The helpers that more than one new block needs are in one
new file, `tests/unit/_ToSortGitHub.ps1`. Each block loads it in its
`BeforeAll`, and each block keeps its `AfterEach`.

| New block, by the start of its name | Tests | Share of the old block, 3 runs | Planned seconds |
|---|---|---|---|
| a job at To sort gets its job facts from the rules and the decider | 53 | 0.144, 0.161, 0.178 | 25.1 |
| the intake answer moves a job at To sort to Ready | 88 | 0.195, 0.178, 0.206 | 30.1 |
| the item or the risk changes beside the stored done sentences | 74 | 0.252, 0.229, 0.225 | 36.6 |
| the done sentences are stored at intake and stay | 62 | 0.139, 0.125, 0.145 | 21.3 |
| the move from To sort to Ready, stopped at each write | 41 | 0.148, 0.150, 0.133 | 22.4 |
| the coordinator asks the decider at To sort | 71 | 0.121, 0.157, 0.113 | 20.3 |

**The set-up has no cheap gain.** To make the model of GitHub took about 10 ms
for each test. One coordinator run took 200 to 850 ms. So the time is in the
runs that the tests prove. One test computes the same clean run again for each
stop. It stays, because no test body changes here.

### Where the times come from

- **The six new blocks:** 155.8 s, divided in the mean ratio of the table. The
  seconds are the sums of the test durations, on a Linux container with 4
  processors that another worker used too.
- **Two blocks that had no time:** the plan gave each of them a few seconds.
  With only the six new times, one part still held 33% of the file: about 164 s
  on the scale of this file. So they got a time too. It is the ratio of the
  block to the 31 blocks that had a time, in the CI logs of 2 runs, times the
  393.9 s of those 31 blocks.
  - "a read wait ends by itself": 0.185 and 0.198 on Linux, 0.176 and 0.158 on
    Windows. The mean gives 70.5 s. The container gave 0.188 and 0.159.
  - "a pull request head that stays behind the branch": 0.059 and 0.066 on
    Linux, 0.059 and 0.053 on Windows. The mean gives 23.3 s. The container
    gave 0.081 and 0.091, so the CI ratio is used.
  - The runs are 51998182763 (main at 7a88fe7b) and 51995134978.
- **The file:** 393.9 + 70.5 + 23.3 = 487.7 s. No other time changed.

All of these are computed. SF-CI-FAST-TIMES-1 replaces them with measured times.

### The plan before and after

Expected seconds of the 4 groups of each share. Share 1 has the 60 s of the
gates.

| | Before (main at 7a88fe7b) | After |
|---|---|---|
| Parts of the coordinator tests | 153.4, 80.2, 80.2, 80.2 | 97.6, 97.5, 97.3, 97.6, 97.5 |
| An even group | 118.7 | 124.5 |
| Share 1 of 4 | 118.7, 118.6, 118.6, 118.7 | 124.1, 124.9, 124.3, 124.9 |
| Share 2 of 4 | **153.4**, 107.4, 107.0, 106.7 | 124.4, 124.4, 124.9, 124.3 |
| Share 3 of 4 | 118.6, 118.8, 118.4, 119.0 | 124.7, 124.9, 124.3, 124.2 |
| Share 4 of 4 | 118.8, 118.9, 118.6, 118.5 | 124.6, 124.9, 124.3, 124.1 |

The even group is larger because the two blocks have a time now, not because
the tests are slower. The runner warned that part 1 limits the run. That
warning is gone. With 3 shares each group has 165.8 to 166.3 s.

The seconds that the blocks took in the CI logs, put into the new parts, say
what to expect. On Linux the longest part goes from 227 to 174 s in one run,
and from 210 to 146 s in the other. On Windows it goes from 164 to 125 s, and
from 222 to 143 s. This is computed. No CI run has measured it.

### The proofs

- **The same tests.** The file has 1507 tests before and after, and all pass.
  The Context path, the name, the data and the result of each test are equal as
  multisets. Only the Describe name of 389 tests changed.
  Pester finds 11644 tests in the 98 files of the folder before and after, and
  each file has the same count.
- **The runner runs each block once.** The full suite on b5634b59 ran the file in
  5 parts: 11640 passed, 0 failed, 4 skipped. The parts took 186 to 231 s with 4
  groups at once in the container, which is slower than CI. The runner gave its
  warning for all 5 parts, because each took longer than its plan. No part is
  far from the others.
- **The same bodies.** All 610 `It` blocks are equal byte for byte, in the same
  order. The 142 helper functions are equal without their indentation.
- **Mutation checks: 16 applied, 16 caught.** Each ran against the old block and
  against the six new ones, 389 tests each. The same tests failed in both, by
  Context path, name and data. The count of failed tests is in brackets:
  an answer that is not eligible is ignored (13); no 30 minute limit (24); the
  pause does not stop the ask (4); any account is the decider (9); an edited
  answer counts (1); two answers that disagree count (1); a risky path gives no
  label (2); a title change does not matter (22); a second doubt does not matter
  (2); the To sort label stays (241); the status of another item counts (72); a
  run that finds the labels but no stored sentences does not store them first,
  the last `if ($store)` line of `JobFacts.ps1` (103); a decider run that started does
  not count (26); a refused dispatch does not stop the step (1); no scope label
  (212); a stored not sure answer does not stay (2).
  Each new block has at least two of these mutations.

### What is not done, and why

- **The tests stay in one file.** Each part already runs alone, so more files
  make no CI job faster. More files help only when two pull requests edit the
  tests at once. SF-COORDINATOR-TEST-FILES-1 has that work.
- **The block "the job reader moves a job" is not divided.** It has 74.5 s, and
  a part has 97.6 s. So a cut gives no gain in the plan.
- **The count of shares stays 4.** SF-CI-FAST-TIMES-1 looks at it with measured
  times.
- **Not proven: that a CI run is faster.** No CI run has this change yet.
  SF-CI-FAST-TIMES-1 measures one.
