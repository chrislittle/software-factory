# SF-PC-WORKER-FOLDER-NO-PROCESS-1: a folder with a wrapper file and no process record keeps its clone

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDERS-1. Kind: code.

> **Open board** | Open work | 158 | **SF-PC-WORKER-FOLDER-NO-PROCESS-1** | **A start that stopped before it wrote the process record leaves a full clone that only a person can delete** |

## What is wrong

The start script writes `run-worker.ps1`, begins the process, and then writes
`worker.json`. A folder with the first file, no `worker.json` and no exit code
in `exit.json` does not say if a process began. So the clean-up says Not known
and the folder stays. It keeps its full clone, and it costs two reads and one
line in each run that takes it. A new start of the same worker posts no claim.
The line names the folder and says that the owner can delete it when no worker
runs. SF-PC-WORKER-FOLDERS-1 traced this in the code.

Two ways lead there:

- The process did not begin, and the start script failed. The branch of
  SF-PC-WORKER-FOLDER-MOVE-1 (not on main on 2026-12-24) deletes
  `run-worker.ps1` in that case. After its merge, the clean-up reads such a
  folder as one where no worker began, and its clone goes.
- The start script stopped between the two files. That merge does not change
  this case: a process can run.

The status script on main says `not-running` for such a folder, and the start
says Not known. The branch of SF-PC-WORKER-FOLDER-MOVE-1 makes the status script say Not
known too.

## What it must prove

- After the merge of SF-PC-WORKER-FOLDER-MOVE-1, a test: a start whose process did not
  begin leaves a folder whose clone the clean-up deletes.
- `docs/design.md` says how the command later knows that no process began, or
  that the wrapper itself records its process.
- A test that stops the start between the two files, and then runs the
  clean-up: a worker that runs keeps its folder, and one that ended does not.
- The status script, the start and the clean-up give answers that agree for
  the same folder. A test, and a mutation check for each rule.
