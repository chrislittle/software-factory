# SF-PC-WORKER-FOLDERS-WINDOWS-1: the clean-up of the PC worker folders is not measured on Windows

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDERS-1. Kind: probe, on the owner's PC, in the sandbox only.

> **Open board** | Open work | 146 | **SF-PC-WORKER-FOLDERS-WINDOWS-1** | **The PC command deletes the folders of ended workers, and no run on Windows has measured what it does with a junction or a locked file** |

**This item comes before the first real PC run** with a version that has
SF-PC-WORKER-FOLDERS-1. The clean-up deletes folders on the PC, it has no
switch, and no real PC run has proven it. The steps below use a temporary
worker root first, and `factory-sandbox` last.

## What it is

SF-PC-WORKER-FOLDERS-1 was built and tested on Linux, with symbolic links.
The PC part runs on Windows. These facts are not measured there:

- .NET marks a junction and a mount point as a reparse point, and
  `Directory.Delete` with recursive false deletes the junction and not its
  target.
- A read-only Git object refuses the first delete, and goes after the
  read-only mark is cleared.
- A file that a program holds open refuses the delete, or refuses the move of
  the folder. The report then says Not known.
- An entry name that ends with a dot or a space is refused, and is never read
  as another path.
- `(Get-Item).LinkType` gives `HardLink` for a file with two names, and no
  value for a file with one.
- The start time of a worker that runs, read from another process, is the one
  in `worker.json`. On Linux it is not (SF-PC-WORKER-START-TIME-1).
- The time that the delete of a large clone takes. On Linux, 20 000 small
  files took about 50 seconds on a busy machine.

## What it must prove

- `./tools/Invoke-SfTests.ps1 -TestsOnly -TestPath tests/unit/PcWorkerFolderCleanup.Tests.ps1`
  on Windows 11 passes, with the junction test run and not skipped. A
  symbolic link can need a right on Windows: write down what was needed.
- In a temporary worker root: a clone with real Git objects goes, and a
  junction in it goes while its target keeps every file.
- In the same root: a file that is open in another program keeps its folder,
  the report says Not known, and the next run deletes the folder.
- With a real worker that runs and a closed job ticket that has its end
  record: the folder stays, and the report says that the process still runs.
  After the worker ends, the next run deletes the clone.
- A read-only file with a second name (a hard link) outside the clone: the
  other name keeps its content and its read-only mark.
- One run of the PC command in `factory-sandbox` with a closed job ticket. Its
  report lines are in the item.
