# SF-PC-WORKER-FOLDERS-1: the folder of each PC worker stays on the PC after the job ends

**DONE 2026-12-25.** PR: fix/sf-pc-worker-folders-1-ended-worker-folders-are-deleted. Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKER-FOLDERS-1** | 2026-12-25. **The PC command deletes the clone of an ended worker when its job ticket is closed, and the log 14 days later. No real PC run has proven it.** |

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

## Done (2026-12-25)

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

How it fits SF-PC-OWN-END-DENIALS-1: see The join with SF-PC-OWN-END-DENIALS-1
below. A log goes only after an earlier run reported its denied commands.

**No real PC run has proven this.** No real worker folder was deleted by it on
any PC. CI runs the unit tests on Windows, and no more than that. The clean-up
is on in the first PC run with this version, so SF-PC-WORKER-FOLDERS-WINDOWS-1
comes before the first real PC run.

Not measured: what Windows does in a real run. This was built on Linux. A
junction, a read-only Git object, a locked file and the move of a folder that
is in use are in SF-PC-WORKER-FOLDERS-WINDOWS-1. The test for a junction is
written, and it is skipped on Linux.

Tests: `tests/unit/PcWorkerFolderCleanup.Tests.ps1` (new, 223 tests, one of
them for Windows only) uses real files and real symbolic links.
`tests/unit/PcWorkerStart.Tests.ps1` holds the tests of the joined start.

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

### The review of the joined code (2026-12-25)

It gave four findings.

1. A delete that stopped could leave a folder that stayed for good. `exit.json`
   went with the first files, and then `run-worker.ps1` alone said that the
   process is Not known. Now the files that a check reads go last, one by one,
   and only when all the rest is gone: `worker.json`, `exit.json`, the claim
   files, `worker-folder.json`. `exit.json` goes after `worker.json`, not
   before it. In the other order, a process that has the id of the worker kept
   the folder. The test stops the delete just after each file, in four kinds of
   folder, and the next run ends each one. A locked `run-worker.ps1`,
   `worker.json` or `exit.json` keeps every proof after it.
2. A start that stopped just after it made the `-old-` folder left it empty,
   and nothing deleted it. The clean-up now deletes an empty folder with such a
   name (`Remove-SfPcEmptyFolders`). A start makes the folder and moves the
   files under one lock, and the delete holds the same lock and reads the
   folder again. So no start can be about to use it. A delete that stopped
   after its last file leaves the same folder, and it goes too.
3. When the PC did not answer the read of the process, the line did not name
   the folder. It does now, with the same advice, and so does the line for a
   folder that cannot be listed.
4. The words on SF-PC-OWN-END-DENIALS-1 above are corrected.

Mutation checks on the code of 2640ca6e: 156 applied, 156 caught. 31 are new for these
findings, and 125 are the older rules of this item and of the join, run again
after the merge of main. The new ones:

empty: a fixed order; empty: any name; empty: ends at the first refusal;
empty: name end open; empty: name ignores case; empty: name start open; empty:
name without the aside end; empty: no limit; empty: no line for what stays;
empty: no line for what went; empty: no lock; empty: no time check; empty: not
listed; empty: not read again; empty: not read for a link; empty: the folder
itself not read for a link; empty: the job folder not read; empty: the job
folder stays; order: a folder with a proof name is kept; order: claim files
not kept; order: exit.json before worker.json; order: exit.json not kept;
order: goes on after a file that stays; order: names file before the claim
files; order: the last files not sorted; order: the name of a last file not
checked; order: worker-folder.json not kept; order: worker.json not kept;
words: a read that throws has no advice; words: an unread folder has no
advice; words: no answer has no advice.

The older ones, by their short names:

above: no check; above: not before a list; above: not before the first delete;
above: not before the mark; above: not before the second delete; above: the
next folder only; alive ok; clean: clone in place; clean: comments of open;
clean: job folder; clean: lock check problem; clean: max; clean: open jobs;
clean: repo; clean: root link; clean: start record again; clean: time; clean:
young; clean: young future; clean: young with clone; decide: closed_at;
decide: days ignored; decide: days off; decide: end record; decide: end record
with the words of the close; decide: end time; decide: fields; decide: future;
decide: known; decide: no time; decide: number; decide: one start; decide:
open; decide: round only; decide: state word; entry name dots; entry path
parent; exit code of any kind; folder problem no link; folder problem no
process; hard link: mark cleared; hidden skipped; id absent throws; id never
runs; id with another start time ok; id with another start time, exit code not
asked; j claim: no check of the earlier process; j claim: no lock; j claim: no
names in it; j claim: not read for a link; j entry: the name not checked; j
entry: the new place not read; j entry: the old place not read; j list: claim
files give no age; j names: a broken names file ignored; j names: a claim file
with no names stops the read; j names: claim files not read; j names: the
oldest worker; j new: aside not read for a link; j new: claim file not made
again; j new: claim files are no proof; j new: names file not read for a link;
j new: no check after the claim; j new: no lock; j new: nothing moves; j new:
the claim file moves too; j new: the names file is no proof; j new: the
wrapper goes first; j new: the wrapper goes last; j new: the wrapper moves; j
new: worker.json goes last; j run: the reason of the claim file ignored; j
run: the reason of the move ignored; j words: link advice lost; limit days;
limit max; limit seconds; link check always no in path; list: job folder name;
list: job folder name+link; list: worker link; names: aside end; names: job
folder; names: leaf; names: link read; names: list; names: number types; no
lock; no-worker.json = never started always; no-worker.json: exit code not
asked; no-worker.json: only the exit code; no-worker.json: wrapper not asked;
only the folder itself, not above; order: by the time; order: not random;
process read fail ok; r2 above: a missing part throws; r2 clean: a linked
clone moves; r2 clean: link words lost; r2 id: no advice; r2 lock: no check;
r2 lock: the file itself not read; r2 mark: the entry itself not read; r2
move: no check; r2 move: only the folder itself; r2 move: the folder itself
not read; r2 record: no advice; readonly not cleared; readonly of link target;
refused: link kind not read; refused: tried again when not read-only; run:
open jobs; run: step gone; top does not ask names; tree does not ask names;
tree: always gone; tree: goes on after a link; tree: kind not read; tree: last
read through a link; tree: links entered; tree: no time limit; unreadable
worker.json ok; worker folder: goes on after a link; worker folder: link words
lost; worker folder: no link check first.

### The join with SF-PC-OWN-END-DENIALS-1 (2026-12-25)

Commit cd6d6a0d of that branch is merged in. The decisions:

1. **One flow for the start, and no copy.** The move aside keeps the log, so
   `Copy-SfPcUnshownLog` and the line of a failed copy are gone. The order of
   the moves is: the claim files and `worker-folder.json`, `run-worker.ps1`
   (deleted), `worker.json`, the rest, `worker.log`, `start-record.json`. The
   claim file of the new start never moves.
2. **Whose log it is.** `Read-SfPcLogNames` reads `worker-folder.json`. When
   that file is gone, it takes the id in `start-record.json` and the names with
   that id in an `-old-` folder. So a start that stops at any move still gets
   the line of the earlier worker, one time.
3. **The denials come first, then the clean-up, then the marks.** The clean-up
   deletes a log only with a mark, and that mark is of an earlier run
   (`Test-SfPcDenialsWait`). The clone goes at any time.
4. **A log that no report names stays, and each run says so.** The line says
   why, and that the command perhaps cannot write its marks.
5. **The delete keeps `start-record.json` until the log is gone.** The order of
   the last files is `start-record.json`, `worker.json`, `exit.json`, the claim
   files, `worker-folder.json`.
6. **The marks go last.** They go with the last folder of their name. A mark
   whose folders are gone goes in a later run (`Remove-SfPcLeftMarks`).
7. **The mark of a folder with no names goes where its files go.** A mark that is
   there moves with them. A mark that the run still holds back goes to the
   folder that has the log at the end of the run (`Add-SfPcFolderMark`). This
   closes the limit that SF-PC-OWN-END-DENIALS-1 records: that mark hid the line
   of a later worker in the same folder. The first version of the join did only
   the first part (The review of the join, below).
8. **One place for the names** of worker folders, and one reader of a names
   file (`Read-SfPcNamesFile`). It opens only a plain file: no link and no named
   pipe. The read of the process in the clean-up does the same for `exit.json`
   and `worker.json`.
9. **The time limits stay as they were.** The report takes 3 parts of 10 seconds
   before the starts. The clean-up begins no folder after 510 seconds and stops
   a delete at 570.

Mutation checks on the code of the join: 205 applied, 205 caught. 53 are new for the
join, and 152 are the older rules, run again. Four were not caught at first. Three
got a test: the worker root itself stays, a refused empty folder does not end
the delete of the others, and the case of a folder name counts. The fourth
changed nothing in the code, so another mutation of the same rule replaced it,
and the test now also reads that the clone is gone. One mutation gave code that
does not parse; it was corrected and run again. These five ran on 4c53f894, the
others on feecc6f0; only tests changed between the two. The mutations that
SF-PC-OWN-END-DENIALS-1 lists for its own rules ran later (see below). The new
ones:

delete: start-record.json not kept; kept: a mark is no proof; marks: any end;
marks: any name; marks: go while a folder is there; marks: left after an empty
folder; marks: left marks not listed in a job folder; marks: left marks not
listed in the root; marks: listed while a folder is there; marks: no limit;
marks: no lock; marks: no time check; marks: of every folder of the job;
marks: silent; marks: stay after the delete; marks: the job folder stays;
marks: the root can go; names: a broken names file is as none; names: a link
counts; names: another start record counts; names: another worker name counts;
names: not from the folder beside it; names: the newest claim is the owner of
the log; pipe: a names file opened; pipe: exit.json opened; pipe: worker.json
opened; place: aside not asked; place: name end open; place: name ignores
case; place: name start open; place: round 4 is a name; run: the marks before
the clean-up; start: start-record.json has no place in the order; start:
start-record.json moves before the log; start: the folder mark does not go to
the new folder; start: the folder mark is not looked for; start: the log has
no place in the order; start: the log moves before the other files; start: the
old folder mark stays; wait: a folder with no log waits; wait: another tool
waits; wait: every log of the name; wait: goes on with no clone; wait: never
waits; wait: not asked in the clean-up; wait: only its own log; wait: silent;
wait: the clone stays too; wait: the folder mark counts for a named log; wait:
the folder mark is not read; walk: a first folder with no log is not looked
at; walk: a folder moved aside with no log counts; walk: any name.

### The review of the join (2026-12-25, FIX FIRST at 9b3bdd2c)

1. **A held-back mark landed on the wrong folder.** The report said Not known of
   a folder. Then a start of the same run moved its files aside. The mark came
   at the end of the run, on the path of the new worker. So the next run said
   the line again. When the new worker lost its two files too, its log could go
   with no report. Now the run keeps a stamp of the log (its size and its write
   time). At the end, under the lock, it finds the folder that has that log.

   The writes that a run holds back are the marks, and only them. The steps
   between are the starts and the clean-up of this run, and all steps of another
   run. The mark of a start record has the id in its name, so no step makes it
   false. The clean-up can delete the folder first. Then the mark is left over,
   and a later run deletes it. The mark of a folder follows the log:
   - The move is complete: the mark is for the `-old-` folder.
   - The move stops partway: the mark is for the folder that has the log. A test
     stops it after 0, 1, 2 and 3 moves.
   - The run stops between the move and the mark: there is no mark. A later run
     says the line again, and marks the right folder.
   - The log is gone, a link became a folder, or the lock is not free: there is
     no mark.
2. **The worker root in another form.** With `/a//w` as the root, the command
   did not find the folders of one worker name. `Get-SfPcWorkerRoot` now gives
   one form. The test has two separators, one at the end, a step up, and forward
   slashes. The last one is another text on Windows only, so only CI shows it.

Mutation checks of this round: 20 applied, 20 caught. Three passed at first,
and got a test: the stamp of a link, and the two for a folder that another run
marked first. One more passed because its line had no effect. That line is
gone. The rules:

the mark goes to the path of the read; only the first path is looked at; the
first path is not looked at for a link; the stamp is not compared; the content
is nowhere: a mark on the first path; the stamp has no size and no time; the
stamp reads the log only; the stamp takes exit.json before the log; a link has
no stamp of its own; no lock for the folder marks; a lock that is not free
ends the run; the folder mark another run made does not hide the line; a
status line goes when the folder mark is there; a problem line keeps a mark by
path; a problem line gets no folder mark; a status line gets no folder mark;
each status line gets a folder mark; the mark that is there does not move; the
root is not in one form; the root keeps its last separator.

### The mutation checks of SF-PC-OWN-END-DENIALS-1, run again on the join

That item lists 143 mutations in seven rounds. 11 of them are the same change
two times. 26 have no rule on the joined code. The other 106 were applied to
the tests of 9b3bdd2c: 101 were caught, and 5 were not.

The five:

- A link as a file, and a worker folder that is a link. Each has a second check
  that hides the first one in the old tests. Each got a test.
- `exit.json` alone proves the end of a worker. It got a test.
- The check after the claim. `PcWorkerFolderCleanup.Tests.ps1` catches it.
- The kept words of an earlier worker go out of the status line. This condition
  came from the copy of the log, and the join left it with no use. It could
  also lose denials: a log that was Not known first, and that can be read later.
  The condition is gone, and a test reads that case.

So 105 of the rules hold, and each one is caught. 21 of them, near the fix of
the review, ran again on 7a61c442, and all were caught. After that, only a line
with no effect went out of the code.

The rules that are gone with the join:

- The start always keeps the log in its move: shown log kept; a shown log is
  copied; a Copilot CLI log is copied; a log over the limit is copied whole.
- The clone moves aside too, and the clean-up deletes it: clone kept aside.
- Nothing is copied: no copy before the clear; the copy comes before the check
  for a link; the copy comes after the first deletes; the log has its name
  before it is whole; a copy with no whole log is proof.
- No copy can fail: a copy that fails stops the start; a copy that fails says
  no line; the clear does not pass the failed copy on; the part of a failed
  copy stays; only the files of a failed copy go; the line of a failed copy
  always says Not known; the line of a failed copy always says that the report
  has the line; the line of a failed copy uses the plan, not the marks that
  this run wrote; the line of a failed copy never says that this report has
  the line; the line of a failed copy does not name another run; the line of a
  failed copy names another run with no mark; the command does not pass the
  failed copies on.
- Gone before the join, in a later round of that item: words after a partial
  clear stay in the status line; a partial clear gives its own line; a names
  file that is there counts as a partial clear; a missing names file with no
  claim file counts as a partial clear.

The pull request says on which commit the full suite passed.

Known limits:

- Two runs at once: one can read a folder while the other moves the log out of
  it. Its line can say Not known, and a later run still names the denials.
- An empty job folder, or an empty worker folder with no `-old-` name, stays
  (SF-PC-WORKER-FOLDER-NO-NAMES-1).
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
SF-PC-WORKER-CHILD-PROCESS-1, SF-PC-WORKER-FOLDER-NO-NAMES-1 and
SF-PC-WORKER-FOLDER-NO-PROCESS-1. Another branch filed SF-PC-WORKER-START-TIME-1
on the same day and merged first. Its file stays, with the needs of ours.

### The security pass (2026-12-25, CLEAN at a13aa17a)

The pass had nothing to fix and one low note. A `worker-folder.json` with an
empty work type, in a folder with the right name for it, ended the walk of the
worker folders with an error. Each run then said only that it could not read
every worker folder, and the denials of the other workers stayed hidden. No
delete, no job and no merge used that value.

`Read-SfPcNamesFile` now refuses an empty work type, so that folder gets its own
line Not known and the walk goes on. One new test, which failed before the fix
(1 of 2 lines). With the new line taken out, the test fails: 1 mutation, caught.
`PcWorkerStart.Tests.ps1` has 310 tests now.
