# SF-PC-WORKER-FOLDER-NO-PROCESS-1: a folder with a wrapper file and no process record keeps its clone

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDERS-1. Kind: code.

> **Open board** | Open work | 158 | **SF-PC-WORKER-FOLDER-NO-PROCESS-1** | **A start that stopped before it wrote the process record leaves a full clone that only a person can delete** |

## What is wrong

The start script writes `run-worker.ps1`, begins the process, and then writes
`worker.json`. When the script stops between the two files, the folder has the
first file, no `worker.json` and no exit code in `exit.json`. Then nothing says
if a process began. The status script, the start and the clean-up all say Not
known, and the folder stays. It keeps its full clone, and it costs two reads
and one line in each run that takes it. A new start of the same worker posts no
claim. The line names the folder and says that the owner can delete it when no
worker runs. SF-PC-WORKER-FOLDERS-1 traced this in the code.

A start whose process did not begin no longer leads there. Since
SF-PC-WORKER-FOLDER-MOVE-1 it deletes `run-worker.ps1`. The clean-up then
reads that no worker began, and the clone goes
(`tests/unit/PcWorkerFolderCleanup.Tests.ps1`). An interrupted move aside does
not lead there either: it deletes the old `run-worker.ps1` and moves it
nowhere.

## What it must prove

- `docs/design.md` says how the command later knows that no process began, for
  example that the wrapper itself records its process.
- A test that stops the start between the two files, and then runs the
  clean-up: a worker that runs keeps its folder, and one that ended does not.
- The status script, the start and the clean-up give answers that agree for
  the same folder. A test, and a mutation check for each rule.
