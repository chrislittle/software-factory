# SF-PC-WORKER-FOLDER-MOVE-1: a PC worker that runs while the module changes the worker folder name is read as ended

**DONE 2026-12-24.** PR: fix/sf-pc-worker-folder-move-1-a-moved-folder-is-not-a-failure. Filed 2026-12-08 by SF-PC-WORKER-PATH-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKER-FOLDER-MOVE-1** | 2026-12-24. **A PC worker whose folder the command cannot find is Not known, and gets no end record** |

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

## Done (2026-12-24)

The item offered two ways. This is the second: the command refuses to read
a worker whose folder it cannot find. It covers every name, also one that
nobody listed. Design section 7, How the PC command works, says why and
holds the table of the cases.

**What changed**

- `Invoke-SfPcWorkerRun` makes no folder before a status or a stop script.
  It first checks that the folder is this worker's
  (`Test-SfPcWorkerFolderOwner`). Without that proof, no script runs and no
  end record is written. The line says that the worker can still run and
  push. For a stopped job, it says that the command stopped nothing.
- Before the claim, the command writes `claim-<token>` into the worker
  folder. So a run that stopped just after its claim still recovers: the
  next run knows that this PC posted the claim and that nothing started.
- A new start clears the folder and keeps that file. A link in the folder
  is deleted, not followed.
- The status and the stop script of both PC work types answer
  `not-running` for a folder with no `worker.json` only when the files
  prove it. A worker process that began and has no `worker.json` is
  `not-known`, until the wrapper writes `exit.json`.
- The start script answers `not-known`, not `failed`, when a process began
  and the script then lost it. Before, the command wrote the end record
  `failed` for a worker that could still run.
- The line gives the owner the end record to post when he knows that the
  worker does not run.

**The item's words and this change.** A folder with no `worker.json` is not
always Not known. The files of the command prove that nothing started after
a stop between the claim and the start. That case still gets the end record
`failed`, as before.

**What ends the wait.** The time limit of the work type, which is not built
(SF-WORKER-TIME-LIMIT-1; a note there names this case). Until then, the
owner's own end record ends it: a test posts the line from the report, and
the coordinator's reader gives a failed worker.

**Tests.** `PcWorkerStart.Tests.ps1` and `PcWorkerScript.Tests.ps1`: a
folder of each name, each other cause of a folder that is not found, status
and stop, both work types, a stop of the run at each point between the claim
and the start, the clear, the link, and the boundary. The claims of the older
tests now have the worker folder that the command leaves. The tests of the
new rules failed on the old code. The tests that a stopped run recovers passed
on the old code too: they hold what must not change.

**Mutation checks.** 27 applied, 27 caught: the check of the folder and each of
its two proofs, the words of a stop and of a status, the claim file before
the claim, the clear, each answer for a folder with no `worker.json`, the
two answers of the start script, and the boundary.

**Not measured on Windows.** All tests ran on Linux.
SF-PC-WORKER-FOLDER-MOVE-SANDBOX-1 holds the run on Windows.

**New items.** SF-PC-WORKER-NOT-KNOWN-WORD-1 (the job ticket and the app do
not show the line), SF-PC-WORKER-STOP-RACE-1 (a stop during a start of
another run) and SF-PC-WORKER-FOLDER-MOVE-SANDBOX-1.
