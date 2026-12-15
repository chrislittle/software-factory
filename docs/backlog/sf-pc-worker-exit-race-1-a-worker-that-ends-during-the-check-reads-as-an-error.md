# SF-PC-WORKER-EXIT-RACE-1: a PC worker that ends while the factory checks it reads as an error, not as ended

**DONE 2026-12-15.** PR: fix/sf-pc-worker-exit-race-1-process-ends-during-check.

Filed 2026-12-15 from CI on main. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKER-EXIT-RACE-1** | 2026-12-15. **A worker process on the PC that ends while the factory checks it now reads as ended, not as an error.** |

## What was wrong

CI on main failed on 2026-12-15 (the run of merge commit c06d871, a change
to documents only). The test "a worker ends, and exit.json holds its exit
code: the status script reads failed" failed on Linux with "You cannot call
a method on a null-valued expression" in `Get-SfPcWorkerProcessHandle`.

The cause: the check read `HasExited` (false), then the process ended,
then the check read `StartTime`. The read failed, and PowerShell (with no
strict mode) gives `$null` for a .NET property getter that throws (measured
by the review on 2026-12-15 with pwsh 7). The next call on that `$null`
threw. A process that ended is not running, so the right answer is
"not running". With the error, the status script says Not known (or
failed) for a worker that had just ended, and the test failed some of the
time.

## What it must prove

- A process that ends between the two reads gives "not running", never an
  error.
- A process that still runs and whose start time cannot be read still
  throws, so the caller says Not known (design rule: unknown is its own
  answer).
- The start time still tells the worker from another process with the
  same id.

## Done (2026-12-15)

- `Select-SfPcWorkerProcess` (new, in
  `src/SoftwareFactory/Private/external/PcWorkerProcess.ps1`) holds the
  check of one process. When the start time is missing or its read throws,
  it calls `Refresh` and reads `HasExited` again: ended is $null, still
  running throws. `Get-SfPcWorkerProcessHandle` calls it.
- Tests: `tests/unit/PcWorkerProcess.Tests.ps1`, 7 tests with a stand-in
  process that ends between the reads. Each failed before the code (the
  function did not exist) and passes after it.
- Mutation checks: 4 applied, 4 caught (`PcWorkerProcess.Tests.ps1`; the
  file restored and `git status` clean after each):
  - M1, no second read of `HasExited` after `Refresh`: the two race tests
    failed ("The start time of process 4242 cannot be read." was thrown).
  - M2, a running process with no start time returns $null: the two Not
    known tests failed (no exception was thrown).
  - M3, no compare of the start time: "started at another time" failed (the
    process came back).
  - M4, no first read of `HasExited`: "ended at the first read" failed (the
    process came back), and the two race tests failed.
- The existing PC worker tests (`PcWorkerScript.Tests.ps1`, 92 tests,
  real local processes) pass.
- Found on the way: nothing new.

**Independent review, round 1: FIX FIRST, 1 must fix.**

- MUST FIX: no test covered the catch around `Refresh` and the second
  `HasExited`. That catch keeps "cannot read" unknown. Changed to "ended",
  it would let a running worker read as not running, and no test failed
  (the reviewer's mutation). Fixed: a test with a stand-in whose `Refresh`
  throws; the read must throw and dispose. Mutation M5, that catch says
  "ended": applied, caught (the new test failed, no exception thrown).
  8 tests now.
- NOTE: no test holds `Get-SfPcWorkerProcessHandle` to the new function.
  `GetProcessById` cannot be faked, and the link is one line. The tests
  cover `Select-SfPcWorkerProcess` only, not the handle path.
- NOTE: with a real process, a `StartTime` read never throws in
  PowerShell: it gives `$null`. So the `throw $readError` line runs only
  with a stand-in. It stays as a guard for strict mode.
- NOTE: on Windows the reviewer measured that `StartTime` of a process
  object stays readable after the process ends. There the same window gives
  "running" for one check, and the next check is right.
- Not verified: a real process of another user, and CI on Linux before the
  merge.
