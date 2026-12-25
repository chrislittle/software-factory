# SF-TEST-KILL-BY-ID-1: the clean-up of some tests stops a process by its id alone

**OPEN.** Filed 2026-12-24 by SF-PC-SESSION-VARIABLE-FLAKE-1. Kind: tests.

> **Open board** | Open work | 149 | **SF-TEST-KILL-BY-ID-1** | **The clean-up of some tests stops a process by its id alone, and that id can belong to another process by then** |

## What is wrong

Some tests stop their processes in a `finally` by the process id alone. When
the process already ended, the system can give its id to a new process. The
clean-up then stops that process and all that it started. It can be a worker
of another test group, or a program of the person who runs the tests.

The places, read on 2026-12-24:

- `tests/unit/PcWorkerScript.Tests.ps1`: the `finally` of three tests. In "a
  worker that runs reads as running, and the stop ends it", the process has
  always ended before the `finally` when the test passes.
- `tests/unit/PesterParallel.Tests.ps1`: `Stop-Process -Id $groupId`, twice.
- `tests/unit/PcWorkerFolder.Tests.ps1`: `Get-Process -Id $heldId`.

This is traced in the code. Nobody saw it happen. How soon Windows or Linux
gives an id again is not measured.

## What it must prove

- Each clean-up stops a process only when the start time matches too, as
  `Stop-SfPcWorkerProcess` does, or it holds the process object from the
  start.
- A test: a clean-up with the id of another live process leaves it running.
