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
then the check read `StartTime`. .NET gave no start time, and the next call
on it threw. A process that ended is not running, so the right answer is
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
- Mutation checks: see the section below.
