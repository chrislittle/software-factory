# SF-PC-WORKER-FOLDERS-1: the folder of each PC worker stays on the PC after the job ends

**OPEN.** Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: code.

> **Open board** | Open work | 67 | **SF-PC-WORKER-FOLDERS-1** | **Each PC worker leaves a full clone of the target on the PC, and nothing deletes it** |

## State on 2026-12-25: not finished

The work stopped here for the day. Nobody reviewed the joined code (step 2).
The last review read commit 2e2186f8, and it said FIX FIRST.

Step 1, the fix of that finding (head dc421549):

- Done and tested: the read of the entry itself before its read-only mark
  changes; the link check inside the move aside; the same check before the
  lock file and before a new worker folder; the advice in the report line; the
  words of the design. Test files that ran on that code: PcWorkerFolderCleanup,
  PcWorkerStart, Ledger, Boundary, FactoryWords and SourceHygiene. 18 mutations
  applied, 18 caught.
- Not run: the full suite on dc421549.

Step 2, the merge with SF-PC-WORKER-FOLDER-MOVE-1 (merge commits 2f5bf516 and
09321106):

- Done and tested, each with tests and mutation checks: one flow for a start;
  the claim file stays at each stop point; the order of the proofs; the
  clean-up knows the claim files; one set of link words; the kill-resume tests.
- Done, and no test reads them: the sentences in the design, in
  SF-PC-WORKER-FOLDER-MOVE-1 and in SF-PC-WORKER-FOLDER-NO-PROCESS-1.
- The mutation checks ran on the code of fc4aaeb9. Three ran again after new
  tests. None ran after the merge 09321106, which brought in a newer main.
- CI on 040899bb failed on Windows in two tests of a file with the name "... ".
  The tests could not make that file on Windows, so they never reached the
  delete there. They make it now, and they also prove that it stays. The
  product code did not change.
- The pull request says on which commit the full suite passed.
- Not started: the review and the security pass of the joined code; a run on
  Windows (SF-PC-WORKER-FOLDERS-WINDOWS-1); a sentence in the design about the
  empty folder that an interrupted move can leave (Known limits below).

Next step: an independent review and a security pass read the joined code.
When both are clean, this item closes.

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

## Built so far (2026-12-24)

What changed:

- `Private/workers/PcWorkerFolder.ps1` (new) holds the rules, and
  `Invoke-SfPcFolderCleanup` is the last step of `Invoke-SfPcWorkerRun`.
  `docs/design.md` section 7, How a worker folder goes away, describes them.
- The clone goes in the first run that finds the job ticket closed, the end
  record there and no process of the worker. The log and the other small
  files stay for 14 days after the later of the close and the end record.
  This is the same for a failed and a finished worker.
- The start into the folder of an earlier start no longer deletes that folder
  with a recursive call. It uses the same checks, and moves the files aside.
  When the old process still runs, or is Not known, it posts no claim.
- No call recurses. The delete reads each entry, and every folder above it,
  for a link just before each list and each change. It deletes a link itself,
  and it stops at a folder that became a link. A link that comes between the
  read and the call is the limit (design section 7). .NET documents that a recursive `Directory.Delete` deletes a mount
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

**No real PC run has proven this.** No real worker folder was deleted by it on
any PC. CI runs the unit tests on Windows, and no more than that. The clean-up
is on in the first PC run with this version, so SF-PC-WORKER-FOLDERS-WINDOWS-1
comes before the first real PC run.

Not measured: what Windows does in a real run. This was built on Linux. A
junction, a read-only Git object, a locked file and the move of a folder that
is in use are in SF-PC-WORKER-FOLDERS-WINDOWS-1. The test for a junction is
written, and it is skipped on Linux.

Tests: `tests/unit/PcWorkerFolderCleanup.Tests.ps1` (new, 130 tests, one of
them for Windows only) uses real files and real symbolic links.
`tests/unit/PcWorkerStart.Tests.ps1` has 4 new tests.

First round, at d6f3ce12: 70 mutations applied, 70 caught in the end. Eight
were not caught at first; two rules were a double check and went, and the
others got a test. Full suite: 7921 passed, 0 failed, 4 skipped.

### Fix round (2026-12-24)

The independent review said FIX FIRST. Each finding and what changed:

1. A folder that was replaced by a link after its list sent the delete of its
   children outside the worker root. Now every folder of the path is read
   again before each list, each delete and each change of the read-only mark,
   and the delete stops at the first link. Nine test cases put a link
   in the path while the delete runs. The window between the read and the call stays, and the
   design says what the move aside gives against it.
2. The first folder of a run came from the time, so runs one hour apart began
   at the same folder. Each run now takes a new random order. Tests with
   exactly 3600 seconds and 12, 20, 24 and 36 folders that all stay.
3. Three gaps had no item. They are filed: SF-PC-WORKER-CHILD-PROCESS-1,
   SF-PC-WORKER-FOLDER-NO-NAMES-1 and SF-PC-WORKER-FOLDER-NO-PROCESS-1. For
   the third, `worker-command.json` no longer counts as a sign of a process.
   After the merge of SF-PC-WORKER-FOLDER-MOVE-1 a start whose process did not
   begin leaves no `run-worker.ps1`, so its clone goes. A start that stopped
   between `run-worker.ps1` and `worker.json` still keeps its folder.
4. The change of the read-only mark reached a hard link outside the root. The
   mark now stays on a file with more than one name, and the file stays too
   when the system refuses its delete.
5. With no `worker.json`, the start and the status script now agree. With
   `run-worker.ps1` alone, both say Not known since the merge with
   SF-PC-WORKER-FOLDER-MOVE-1, and the start posts no claim. The report line
   names the folder that the owner can delete.
   SF-PC-WORKER-FOLDER-NO-PROCESS-1 holds the rest.
6. The comment on read-only files says that Windows is not measured. The
   report names the time that is wrong: the close, or the end of the worker.
7. One test uses a real process: the folder stays while it runs, also with
   another start time in `worker.json`, and the clone goes after it ends. The
   Windows item has a real worker that runs.
8. On Linux another process reads another start time for a worker that runs.
   A process with the id of the worker now keeps the folder, unless
   `exit.json` holds an exit code. SF-PC-WORKER-START-TIME-1 is filed for the
   status and stop scripts.

Mutation checks of the fix round, over all the rules: 91 applied, 91 caught. Two were
not caught at first: the last read of the delete through a new link, and the
refusal of a link whose kind PowerShell does not name. Each got a test.

Full suite on Linux after main was merged in: 8257 passed, 0 failed, 4
skipped, and the node tests passed. A run before it failed one test, a word
in a new item.

### Second fix round (2026-12-24)

The re-check found one more way out of the worker root. Two calls changed
something through a link that came after the check:

- The change of the read-only mark follows a link in the last part of the
  path, and only the folders above were read. The entry itself is read now.
- The move aside ran after other reads, with no new check. The check is now
  inside `Move-SfPcFolderAside`, for the start and for the clean-up.
- The same check now comes before the lock file is opened and before a new
  worker folder is made. The search for other such calls found these two.
- The report line for a process that has the id of an old worker says what
  the owner can do.

Mutation checks of this round: 18 applied, 18 caught, one of them
after a new test for the advice in the report line.

### The merge with SF-PC-WORKER-FOLDER-MOVE-1 (2026-12-24)

Both items changed the start. The one flow now:

- Before the claim, under the lock: the check for a link, the check of the
  earlier process, and then the claim file. When a check refuses, there is no
  claim.
- After the claim won, under the lock: both checks again. Then every entry but
  the claim file moves into `<name>-old-<8 characters>`. The claim file never
  moves, so a stop at any point leaves the proof of the claim. The move of the
  whole folder had a point where the next run would read Not known.
- The order of `Clear-SfPcWorkerFolder` stays: the proofs of an earlier claim,
  `run-worker.ps1`, `worker.json`, the rest. `Clear-SfPcWorkerFolder` is
  gone, because nothing needs it. `run-worker.ps1` is deleted and not moved.
- The claim file holds the names of the worker. So the clean-up knows a folder
  that holds only a claim file. A folder with the claim of a newer worker is
  the newer worker's, and it stays until that worker ends.
- The refusals for a link have one set of words (`Get-SfPcFolderLinkWords`).

Tests: a second start that stops at each of its 9 changes, and the next run
writes one end record and starts nothing; the same with a closed job ticket,
and the clean-up knows every folder; a move that stops partway for an earlier
worker that still runs; and the claim files in the clean-up.

Mutation checks, over all the rules of this item and of the join: 128 applied,
128 caught. Three were not caught at first, and each got a test: the check
just before the move, the advice about a link in the clean-up, and a refused
link whose kind PowerShell does not name.

The full suite has not finished on the joined code.

Known limits:

- A start that stops just after it made the new folder beside the old one
  leaves an empty folder. It holds nothing, and nothing deletes it.
- A process that the tool started and that outlives the wrapper is not known
  to the command (SF-PC-WORKER-CHILD-PROCESS-1).
- A process that puts a link in the path between the read and the call sends
  that one call through the link.
- A folder whose files give no names stays until a person deletes it
  (SF-PC-WORKER-FOLDER-NO-NAMES-1).
- When another process keeps the id of an ended worker that wrote no exit
  code, the folder stays while that process runs. A new start of the same
  worker posts no claim in that time. The report line names the folder, and
  the owner can delete it when the worker does not run.

New items: SF-PC-WORKER-FOLDERS-WINDOWS-1, SF-PC-CLOSED-TICKET-END-1,
SF-PC-WORKER-CHILD-PROCESS-1, SF-PC-WORKER-FOLDER-NO-NAMES-1,
SF-PC-WORKER-FOLDER-NO-PROCESS-1 and SF-PC-WORKER-START-TIME-1.
