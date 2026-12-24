# SF-PC-WORKER-FOLDERS-1: the folder of each PC worker stays on the PC after the job ends

**DONE 2026-12-24.** PR: fix/sf-pc-worker-folders-1-ended-worker-folders-are-deleted. Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKER-FOLDERS-1** | 2026-12-24. **The PC command deletes the clone of an ended worker when its job ticket is closed, and the log 14 days later** |

## What it is

For each PC worker, the PC command makes a folder with a new clone of the
default branch, the worker's log and its exit code (design section 7, How
the PC command works). The command deletes a folder only before a new
start into the same folder. Nothing deletes the folder of a job that
ended. Over many jobs, the clones fill the storage of the owner's PC.

## What it must prove

- The command deletes the folder of a worker when the job ticket has its
  end record, the job ticket is closed, and no process of that worker
  runs. A test for each condition.
- It never deletes a folder outside the worker root
  (`Get-SfPcWorkerRoot`), and never follows a link out of it. A test.
- A folder that it cannot delete is Not known in the report, never an
  error that ends the run.
- The log of a failed worker stays for a time that the owner can read
  first. Say how long, and why.
- A mutation check for each rule.

## Done (2026-12-24)

What changed:

- `Private/workers/PcWorkerFolder.ps1` (new) holds the rules, and
  `Invoke-SfPcFolderCleanup` is the last step of `Invoke-SfPcWorkerRun`.
  `docs/design.md` section 7, How a worker folder goes away, describes them.
- The clone goes in the first run that finds the job ticket closed, the end
  record there and no process of the worker. The log and the other small
  files stay for 14 days after the later of the close and the end record.
  This is the same for a failed and a finished worker.
- The start into the folder of an earlier start no longer deletes that folder
  with a recursive call. It uses the same checks, and moves the folder aside.
  When the old process still runs, or is Not known, it posts no claim.
- No call recurses. The delete reads each entry for a link, and deletes a link
  itself. .NET documents that a recursive `Directory.Delete` deletes a mount
  point or a symbolic link inside the folder and does not go through it
  (https://learn.microsoft.com/en-us/dotnet/api/system.io.directory.delete,
  read on 2026-12-24 only as the summary of a web search: the site is blocked
  in this session). The command uses only the call that does not recurse, so
  it does not rest on that page.

How it fits SF-PC-OWN-END-DENIALS-1: today no report reads the `worker.log`
of a worker that posted its own end record. The log stays at its place for at
least 14 days after the end record, so that item can read it there. After 14
days the log goes, also when no report has read it. That item puts its read
before the clean-up step of the run. A second start into the same folder moves
the log aside, to `<name>-old-<8 characters>/worker.log`.

Not measured: everything on Windows. This was built and tested on Linux. A
junction, a read-only Git object, a locked file and the move of a folder that
is in use are in SF-PC-WORKER-FOLDERS-WINDOWS-1. The test for a junction is
written, and it is skipped on Linux.

Tests: `tests/unit/PcWorkerFolderCleanup.Tests.ps1` (new, 82 tests, one of
them for Windows only) uses real files and real symbolic links.
`tests/unit/PcWorkerStart.Tests.ps1` has 4 new tests.

Mutation checks: 70 applied, 70 caught. A first round of 70 left 8 that no
test caught. Two were a second check of the same thing in the delete walk,
which is simpler now. The other six got a test: the lock file, the name of a
job folder, a Not known read of the workers, a root that is a link, the place
where a run begins, and a young folder with its clone. The
second round left one (a refused name directly in the worker folder). It got
a test, and then it was caught.

Full suite on Linux after main was merged in: 7921 passed, 0 failed, 4
skipped. The junction test is one of the 4. The node tests passed.

Known limits:

- A process that the tool started and that outlives the wrapper is not known
  to the command. It could change a folder between the last check for a link
  and the list of that folder.
- A folder whose files give no names stays until a person deletes it.

New items: SF-PC-WORKER-FOLDERS-WINDOWS-1 (the run on Windows) and
SF-PC-CLOSED-TICKET-END-1 (a job ticket that closes before its worker has an
end record).
