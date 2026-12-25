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
- The line gives the owner the end record to post when it is known that the
  worker does not run, and names the accounts that count.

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

**Mutation checks.** 43 applied, 43 caught, all run on the code after the
review. One survived at first ("only the folder itself is checked for a
link"): the test of a worker folder that is there under a link was missing,
and now catches it.

The first round, 27: no owner check; folder made before the check; stop words
as status words; no by-hand words in the run; no claim file before the claim;
claim file failure goes on; no clear at a start; clear deletes the claim file;
claim file does not prove; any claim file proves; any start record id proves;
names file never proves; unreadable names file proves; names file list read as
object; began reads as not-started; ended not read; names file not enough for
not-started; claim file not enough for not-started; empty folder reads as
not-started; stop of an ended worker; status of an ended worker; start lost
process is failed; stop failure after start is failed; wrapper stays after its
worker was stopped; boundary keeps the wrapper with no process; boundary
always deletes the wrapper; no by-hand words in the script.

The review, 16: no link check before the claim file; no link check before the
clear; a claim is posted for a linked folder; a start goes on after a refused
clear; only the folder itself is checked for a link; no link is ever seen; a
link whose target is gone is not seen; the clear deletes the wrapper first;
the clear deletes the wrapper last; the names file is not a proof in the
clear; the claim files are not proofs in the clear; a stop with no process
says stopped; a stop of a process says did not run; the words for a reviewer
name owners; the words for a security reviewer name owners; the words for a
builder name a trusted source.

**Not measured on Windows.** All tests ran on Linux.
SF-PC-WORKER-FOLDER-MOVE-SANDBOX-1 holds the run on Windows.

**New items.** SF-PC-WORKER-NOT-KNOWN-WORD-1 (the job ticket and the app do
not show the line), SF-PC-WORKER-STOP-RACE-1 (a stop during a start of
another run) and SF-PC-WORKER-FOLDER-MOVE-SANDBOX-1.

### The review of 2026-12-24 (FIX FIRST at 9ca52773)

1. **A worker folder that is a link lost the files of its target.** Fixed.
   The command checks the whole path for a link before it writes the claim
   file, and again just before the clear. It refuses, and the line says what
   the owner can do. The two functions of the check are those of
   SF-PC-WORKER-FOLDERS-1, with the same text and in the same file
   (`PcWorkerFolder.ps1`). A linked worker root also posts no claim, as in
   that item. The status and the stop script read through a link, so a
   worker that runs under a linked root is still read and stopped.
   `Write-SfPcWorkerFolderFile`, the start record file and the clone come
   only after the second check.
2. **Old words about a second PC.** Fixed in `PcWorkerStart.ps1` and in
   SF-PC-WORKER-TWO-PCS-1.
3. **The windows that read as a worker that began.** The clear deletes first
   the proofs of an earlier claim, then `run-worker.ps1`, then the rest.
   With `run-worker.ps1` first of all, a clear that stopped partway could
   say that an earlier worker never started while it still runs. Two windows
   remain, and both are Not known: a stop in the clear before the delete of
   an old `run-worker.ps1`, and a stop between the write of a new one and
   the begin of its process. The design table names both.
4. **Who can post the end record.** The line names the accounts, for each
   kind of worker.
5. **The causes.** The line says "Possible causes", with the file that the
   command cannot read and an older factory version.
6. **The mutations.** Each has its name above.
7. **"The command stopped the worker" after `not-running`.** Fixed here, one
   line and a test: this item gives a stopped job whose run stopped just
   after its claim that answer, and no worker ran.

### The re-check of 2026-12-24 (FIX FIRST at ca4bfd53)

1. **"The worker did not run." was false for a worker that ran and ended.**
   The line now says "The worker was not running." A test has a builder that
   ran and ended with no end record, and a stopped job. The test where
   nothing started stays.
2. **The refusal for a path that cannot be read had no test.** Three tests
   make the read fail: at the worker folder and at the job folder before the
   claim, and at the worker folder before the clear. The walk to the first
   part that is there now ends at a part that it cannot read, so the owner
   gets that reason.
3. **The advice about a link also followed the reason with no link.** Each
   reason has its own advice (`Get-SfPcFolderLinkWords`), and it names the
   worker folder. The two functions that are shared with
   SF-PC-WORKER-FOLDERS-1 did not change.

**Mutation checks of the re-check.** 7 applied, 7 caught. New: a path that
cannot be read counts as no link; the walk throws at a part that it cannot
read; every reason gets the link advice; every reason gets the read advice;
the advice names the full path. Run again, because their code changed: a stop
with no process says stopped; a link whose target is gone is not seen.

### After the merge with SF-PC-WORKER-FOLDERS-1 (2026-12-24)

That item changes two things that this one built. The clear of the folder is
now a move aside (`New-SfPcWorkerFolder`), with the same order for the proofs,
and `Clear-SfPcWorkerFolder` is gone. A stop in that move is now Known, not Not
known. The claim file holds the names of the worker too. That item is
still open, and it lists the tests and the mutation checks.
