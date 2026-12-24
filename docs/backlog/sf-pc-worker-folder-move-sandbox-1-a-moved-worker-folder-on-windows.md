# SF-PC-WORKER-FOLDER-MOVE-SANDBOX-1: no run on Windows proves that a moved worker folder is Not known

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDER-MOVE-1. Kind: sandbox run, on the PC.

> **Open board** | Open work | 148 | **SF-PC-WORKER-FOLDER-MOVE-SANDBOX-1** | **The rules for a worker folder that the PC command cannot find ran on Linux only** |

## What it is

The PC part of the factory runs on Windows. The tests of
SF-PC-WORKER-FOLDER-MOVE-1 ran on Linux. Two things can differ on Windows:
the delete of a file that a process holds or that is read-only, and the
delete of a junction.

## What it must prove

- `PcWorkerStart.Tests.ps1` and `PcWorkerScript.Tests.ps1` pass on Windows
  (SF-CI-WINDOWS-1, or a run on the PC). The link test makes a junction
  there.
- In `factory-sandbox`, on the PC: a worker runs, and `SF_PC_WORKER_ROOT`
  changes to another folder. The next run says Not known and writes no end
  record. With the first root again, the next run reads the worker.
- The same with `factory:stopped`: the line says that the command stopped
  nothing. With the first root again, the stop script ends the worker.
- A second start into the folder of an earlier worker moves the earlier files
  into `<name>-old-<8 characters>` on Windows, or the line says that the
  command could not.
