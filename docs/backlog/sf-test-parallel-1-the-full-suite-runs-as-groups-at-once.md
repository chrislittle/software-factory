# SF-TEST-PARALLEL-1: the full Pester suite runs as groups of files at once on the PC

**DONE 2026-12-14.** PR: feat/sf-test-parallel-1. Filed 2026-12-14. Kind: tools.

> **Open board** | Closed since this list was last checked | 1 | **SF-TEST-PARALLEL-1** | 2026-12-14. **The Pester suite runs as groups of files at once, balanced on measured seconds: 20 minutes on the PC became under 3** |

## What it is

`tools/Invoke-SfTests.ps1` runs all 56 Pester files in one process, one file
after another. The CI job "Gates and Pester tests" takes about 14 minutes,
and the run on the owner's PC takes longer. Most of the time goes on the
start of each file (SF-TEST-SPEED-1), and one process uses one core.

The runner of another project already runs its files as groups in separate
processes, balanced on measured seconds kept in its repository. Its comments
hold the lessons it measured. This item ports that runner, with the names
and rules of this repository.

## What it must prove

- The split of the files into groups is deterministic: two processes make
  the same split, ties go to the name in ordinal order, and every file is in
  exactly one group.
- The groups are balanced on the measured seconds in `tests/test-timings.json`.
  A file with no time gets the median of the measured files. With no
  measured file, the size of each file is the weight.
- The run fails when a group fails, when a group ends with no result, when a
  group does not finish in its time limit, and when a file is missing from
  the merged result, runs twice, or was not asked for.
- Each group runs in its own pwsh process with no window, and each test
  file in its own TestDrive.
- The Pester version pin, the install check and the gates stay as before.
- A test that shared a temporary folder with other test processes no longer
  does.
- The wall time of the full suite on the PC, before and after, measured on
  the same commit.

## Done (2026-12-14)

What changed:

- `tools/Invoke-SfPesterParallel.ps1` (new) runs the Pester files as groups.
  Each group is its own pwsh process, started with no window of its own. The
  split uses only the commit's data: the measured seconds in
  `tests/test-timings.json`, the median for a file with no time, and the
  size of each file when no file has a time. Ties go to the name in ordinal
  order. The default is half the logical processors, at most 6 on a PC
  (`-Groups` changes it). The whole run has a time limit
  (`-TimeoutSeconds`, default 3600); a group still running at the limit is
  stopped with every process it started.
- The run fails on a failed test, a file that could not be read, a failed
  set-up, a group that Pester calls Failed, a group with no result, a group
  stopped at the time limit, a file missing from the merged result, a file
  that ran twice or was not asked for, and a run where no test passed.
- `tools/Invoke-SfTests.ps1` sends a folder to the new tool, with the Pester
  version it pins. One file still runs in the runner's own process, as before. The
  Pester install check, the pin and the gates did not change. New
  parameters: `-Groups` and `-ShowTimings`.
- `tools/Update-SfTestTimings.ps1` (new) writes `tests/test-timings.json` from
  the `sf-test-seconds` lines of a saved run. It reads no GitHub data.
- `tests/test-timings.json` (new): the seconds of all 57 files, measured
  with one group, one file after another, on a Windows 11 PC with 16
  logical processors. The slowest 10: Coordinator 54.3 s, PcWorkerScript
  41.0, PcToolSignIn 39.2, AppServerStall 36.9, PesterParallel 28.6,
  AppSnapshot 23.8, StepTable 20.0, CloudWorkerStart 14.3,
  CoordinatorNoMerge 12.4, MergeProof 11.9.
- Shared temporary state: `CloudWorkerStart.Tests.ps1` counted the
  `sf-worker-script-*` folders in the shared temporary folder, so a test
  process that ran at the same time could change the count. The test now
  gives the runner a temporary folder of its own, checks that .NET really
  gives that folder, and counts only there. No other test file shares a
  path: each uses Pester's TestDrive, which has a new GUID in its name.
- A temporary folder for each group was built first, and measured: its
  longer path made the clone path of `PcWorkerStart.Tests.ps1` 178
  characters, past the factory's limit of 160, and 43 tests failed. The
  groups now keep the caller's temporary folder. The fragile test is
  SF-TEST-PATH-LENGTH-1.
- The groups turn off Pester's TestRegistry: no test here uses it, and the
  other project measured that several Pester processes that write its one
  registry key at once are 3 to 6 times slower.

Measured on this PC, both runs on commit 47f8f82, the full
`./tools/Invoke-SfTests.ps1` (analyzer, Pester, node tests):

- Before (the runner of main, one process): 1221 s, 4895 passed, 1
  skipped.
- After (6 groups at once): 141 s, of which Pester took 85 s; 4895 passed,
  1 skipped. The same count of tests.
- The PC also ran the test suites of other sessions during both runs.

Tests: `tests/unit/PesterParallel.Tests.ps1` (50 tests). They run the split
in two other processes and compare the split ids, and they run the tool and
the test runner in a child pwsh on small test folders: all green, one
failed test, a group process that exits with no result, and a group that
does not finish in 8 s.

Mutation checks: 23 applied, 23 caught.

- The split: the ordinal tie rule removed; every file to group 1; no median
  for a file with no time; no size fallback; carriage returns counted; a
  time below zero read; the PC limit of 6 removed; every file in one
  process.
- The verdict: a missing file, a file that ran twice, a file not asked for,
  no test passed, a group with no result, Pester's Failed verdict, no run
  record, a file that Pester stopped while it read it: each accepted. Each
  caught.
- The run: the tool exits 0 on a failure; the time limit 30 times longer;
  the test runner ignores the tool's exit code. Each caught.
- The timings tool: culture order for ordinal order; a removed file kept;
  the smaller time of a file named twice kept. Each caught.
- `WorkerScriptRun.ps1` leaves its folder behind: caught by the changed
  CloudWorkerStart test.

New items:

- SF-CI-SHARD-1: CI still runs all Pester files in one job. A matrix of
  jobs needs a change to `.github/workflows/ci.yml`, which this item did
  not make. In CI the tool runs half the runner's processors as groups.
- SF-TEST-PATH-LENGTH-1: the PC worker start tests fail when the temporary
  folder path is 12 or more characters longer.

Review round 1 (SHIP, with 3 notes; each is fixed in this pull request):

1. A parent that stops left its groups running with no limit. Now the parent
   waits in slices of 500 ms inside a try/finally. A stop (Ctrl+C, or a host
   that stops the script) lands between two slices, and the finally stops
   every group that still runs. A parent that is killed runs no finally, so
   each group watches its parent once a second and ends itself when the
   parent is gone. The start time keeps a new process with the same id from
   being read as the parent. Measured on the way: `Kill($true)` refuses a
   tree that holds the calling process, so the group ends itself alone. A
   process that one of its tests started ends by that test's own time limit.
   Tests: a parent killed from outside, and a parent stopped in a runspace
   of the test process; the group is gone in each case, and the stop takes
   less than 15 s.
2. A failed run printed only 4 lines of each error. Now a failed run prints
   the whole message and the script stack trace of each failure, and what
   each group wrote to its error output, before the run folder is removed.
   Tests: `Format-SfFailureDetail` with planted data, and a run whose test
   throws a message of 6 lines and writes to its error output.
3. A group passed unless Pester said Failed. Now only Passed passes a group.
   A group whose files hold no test fails with its own sentence. Pester
   5.9.1 calls that case Passed: measured 2026-12-14 with an empty Describe
   and with a file that has no Describe. A group of skipped-only or
   inconclusive-only tests passes, as before. Tests: the results NotRun,
   Inconclusive and an empty result; a group with no test; a run with a
   skipped-only and an inconclusive-only file.

Mutation checks of round 1: 10 applied, 10 caught. The group's watch of its
parent removed; the finally that stops the groups removed; one long wait in
place of the slices; only Failed fails a group; a group with no test
accepted; a skipped-only group read as no test; the details not printed; the
group's error output not printed; the detail of a failed test not kept; the
stack trace dropped.

Re-check of round 1 (FIX FIRST, one must-fix and one note; both are fixed in
this pull request):

1. Must-fix: each group compared its parent's start time with exact
   equality. On Linux, .NET works out a start time from the boot time that
   each process reads for itself, so two processes read one parent 0.4 to
   2.8 ms apart (the reviewer measured it in WSL Ubuntu, pwsh on .NET
   10.0.12). Every group on Linux ended itself in its first second, so CI on
   ubuntu-latest could never pass. Now `Test-SfSameParent` takes two reads
   less than half a second apart as the same parent. The watch thread runs
   the text of that one function. Tests: reads 0, 0.4 ms, 2.8 ms and just
   under half a second apart are the same parent; half a second and a
   minute apart are not. Proof on Linux (WSL Ubuntu, pwsh 7.6.6 on .NET
   10.0.12): a two-file run with the exact compare ended with "0 passed, 3
   failed" and both groups without a result; the same run with this fix gave
   "2 passed, 0 failed". The whole `PesterParallel.Tests.ps1` file passed
   there too, 69 of 69, with the tests of a killed and a stopped parent.
2. Note: the rule "a group whose files hold no test fails" judged a group,
   so a file with no test passed when it shared a group. Now each group
   lists each file with no test, from Pester's result for that file, and
   each such file fails the run with its own line. A file that threw while
   Pester read it is in the list of files that could not run, not here.
   Tests: planted data with two such files in a group with passed tests;
   `ConvertTo-SfGroupResult` lists a file with no test and not a file with
   only a skipped test; a real run with the file in a group of its own and
   in a group with a passing file.

Mutation checks of the re-check: 4 applied, 4 caught. The exact compare back;
no file listed as one with no test; a skipped-only file listed as one with
no test; the list not judged.
