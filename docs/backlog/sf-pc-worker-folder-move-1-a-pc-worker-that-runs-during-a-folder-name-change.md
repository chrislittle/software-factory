# SF-PC-WORKER-FOLDER-MOVE-1: a PC worker that runs while the module changes the worker folder name is read as ended

**OPEN.** Filed 2026-12-08 by SF-PC-WORKER-PATH-1. Kind: code.

> **Open board** | Open work | 68 | **SF-PC-WORKER-FOLDER-MOVE-1** | **A PC worker that runs during an update that changes the worker folder name gets the end record failed** |

## What it is

The PC command finds the folder of a worker by its name
(`Get-SfPcWorkerFolder`). SF-PC-WORKER-PATH-1 changed that name. A worker
that an older module started runs in a folder with the old name. After the
update, the status script reads the new folder, finds no `worker.json`, and
answers `not-running`. The command then writes the end record `failed`
while the worker can still run and push.

The PC command has run only in `factory-sandbox`, and that worker ended.
So no worker is in an old folder today. The next change of the name, or the
first update of a real install, meets this case.

## What it must prove

- A worker started under the old folder name is read by its status script
  and its stop script after the update: a test with a folder of each name.
- Or the command refuses to read the state of a worker whose folder it
  cannot find, and the job waits for the owner: a test.
- A mutation check for each rule.