# SF-PC-WORKER-START-TIME-1: on Linux, a PC worker that runs reads as ended

**OPEN.** Filed 2026-12-24 by SF-PC-SESSION-VARIABLE-FLAKE-1. Kind: code.

> **Open board** | Open work | 146 | **SF-PC-WORKER-START-TIME-1** | **On Linux, the status script reads a PC worker that still runs as ended, because each process reads another start time for it** |

## What is wrong

The factory knows a PC worker by its process id and its start time in ticks.
`Select-SfPcWorkerProcess`
(`src/SoftwareFactory/Private/external/PcWorkerProcess.ps1`) compares the
ticks for exact equality. The start script writes them in one process, and
the status script reads them in another.

Measured on Linux on 2026-12-24 (PowerShell 7.5.4):

- Five `pwsh` processes read the start time of one running process. They got
  five different values, up to 2.5 ms apart.
- One process started a worker with `Start-SfPcWorkerProcess`. Four other
  processes then called `Test-SfPcWorkerProcess` while the worker ran. All
  four got "not running".

SF-TEST-PARALLEL-1 found the same for the groups of the test runner, and its
`Test-SfSameParent` takes two reads less than half a second apart as one
process. The PC worker did not get that rule.

Traced, not run: the status script then answers `not-running`, so the PC
command writes the end record `failed` for a worker that still runs. The
stop script answers `not-running` and leaves the worker running.

The PC runs so far were on Windows. The unit tests start and read the worker
in one process, so they do not see this. macOS is not measured
(SF-WORKER-START-PC-MAC-1).

## What it must prove

- A test starts a worker in one process and reads it in another: the answer
  is "running", and a stop from the other process ends it. The test fails on
  Linux before the fix.
- A process with the same id and another start time is still not the worker.
- A measurement on Windows and on macOS: the start time of one process, read
  from three other processes. The values are in the item.
- `docs/design.md` says which systems the PC part supports, and how it tells a
  worker from another process with the same id on each.
- Where the command cannot tell, the answer is Not known. The stop never ends a
  process that is not the worker. Each rule has a mutation check.

SF-PC-WORKER-FOLDERS-1 measured the same on 2026-12-24 and filed it a second
time under this name. The last three points come from that file. The clean-up of
the worker folders does not trust this answer alone (design section 7, How a
worker folder goes away). The status and stop scripts do.
