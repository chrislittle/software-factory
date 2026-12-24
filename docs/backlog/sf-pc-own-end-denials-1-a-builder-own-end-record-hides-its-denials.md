# SF-PC-OWN-END-DENIALS-1: when a PC builder posts its own end record, no report names the commands that Claude Code denied it

**DONE 2026-12-24.** PR: fix/sf-pc-own-end-denials-1-denied-calls-are-reported. Filed 2026-12-10 by SF-PC-WORKER-SANDBOX-1 (the fourth run). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-OWN-END-DENIALS-1** | 2026-12-24. **The PC run names the commands that Claude Code denied an ended builder, one time, also when the builder posted its own end record** |

## What is wrong

Measured in the fourth sandbox run (2026-12-10, job ticket 48). The builder
ran after the scheduled task's run had ended. Claude Code denied two of its
commands, and the builder posted its own end record `result failed`. The
next run of the PC command reported "0 started, 0 running, 0 ended, 0
stopped". It did not read the worker again, so its report did not name the
two denials. The maintainer found them only by reading `worker.log` by
hand.

SF-PC-BUILDER-GH-DENIED-1 built the denial report for a worker that the PC
command reads as ended. A builder that posts its own end record ends that
path, so a denied command shows nowhere. Which code path drops the worker
is not traced yet.

## What it must prove

- A test with the boundary mocked: a worker folder whose builder posted its
  own end record, with a `worker.log` that holds a denial. The next PC run
  names the denied tool and command in the report line, one time only.
- The denied command never goes to GitHub (the rule of
  SF-PC-BUILDER-GH-DENIED-1).
- A mutation check for each rule.

## Done (2026-12-24)

**The cause, traced.** `Get-SfPcWorkerJobPlan` keeps only a worker whose
state is `running`: a start record with no end record. A builder that posted
its own end record is `finished` or `failed`, so it leaves the plan, and no
status script runs for it. Only the status script named the denials. A job
ticket that is closed, or is not at Building, at Review or stopped, is not
read at all (`Test-SfPcWorkerJobLabels`), so it hides the worker as well. The
first test of the new part of `PcWorkerStart.Tests.ps1` has the case of the
fourth sandbox run. It failed on the old code with no line.

**What changed**

- `Invoke-SfPcWorkerRun` has a new step between the status scripts and the
  starts (`Add-SfPcDenialLines`, in `PcWorkerDenialReport.ps1`). It walks the
  worker folders of this PC and adds one line for each ended Claude Code
  worker of the target. It reads nothing on GitHub and writes nothing there.
- The present readers read the log and give the words
  (`Read-SfPcWorkerDenials`, `Get-SfPcWorkerDenialWords`).
- A worker that denied nothing also gets its line, one time. Silence would
  look the same as a log that nobody read.
- The mark is an empty file beside the worker folder. The command writes it
  as its last act. Design section 7, How the PC command works, says why the
  mark is local, and which gap is left.
- A line of a status script uses the same mark. A status that stayed Not
  known gave the denied command in each run. Now it gives it one time.
- A start into the folder of an earlier worker deleted its log. When no
  finished run showed the denials, the folder is now set aside, without its
  clone. It stays on the PC until the clean-up of SF-PC-WORKER-FOLDERS-1
  deletes it.
- The first run after this change gives one line for each older worker folder
  on the PC.

**What the merge with two other branches must keep true**

- SF-PC-WORKER-FOLDERS-1 deletes worker folders. The new step must come before
  that delete. The delete of a folder with its log must also ask for a mark of
  an earlier run (`Get-SfPcDenialMark` is not `none`), or keep the folder: the
  marks of this run come after the delete. The clone can go at any time. The
  marks go last, or the job folder never becomes empty.
- That branch sets each older folder aside at a start, with the same name
  form (`-old-` and 8 characters). Then `Move-SfPcUnshownLog` can go. The walk
  reads such folders already. Both branches also read `worker-folder.json`.
  One reader is enough.
- `PcWorkerFolder.ps1` here is the same file, byte for byte, as in
  SF-PC-WORKER-FOLDER-MOVE-1. SF-PC-WORKER-FOLDERS-1 has the same two
  functions in its longer file of that name: take the longer file.
- SF-PC-WORKER-FOLDER-MOVE-1 clears the worker folder at a start.
  `Move-SfPcUnshownLog` must run before that clear. The new claim file must
  stay in the folder of the new start, or be written there again. Its claim
  file and its clear check the path for a link, with the same words. Then the
  two calls of `Get-SfPcWorkerLinkProblem` can go, if the move also comes
  after such a check.
- `Invoke-SfPcWorkerRun.ps1` makes the worker folder (`CreateDirectory`) before
  it runs a script, outside each `try`. A job folder that is a link with no
  target throws there, and stops every job. SF-PC-WORKER-FOLDER-MOVE-1 removes
  that call, and merges before this branch: the merge must not bring it back.
- The marks are written after every other step of the run.

**Tests.** `PcWorkerStart.Tests.ps1`, the part "the denied commands of a worker
that ended": the item's case, a ticket in another state or closed, the pause,
a run that stops, two runs at once, a mark that cannot be written, each log
that is Not known, a later read, a worker that runs, a planted link at each
level, planted names, the words of a status script, a start into the same
folder, and the time limits. `PcWorkerScript.Tests.ps1` reads the new file
for calls that only one system has.

**Mutation checks.** 41 applied, 41 caught. Five passed at first, and got a
test: a shown worker read again, a linked worker folder entered, a said
problem said again, status words that are not the denials, and the time limit
of the run. The others: the walk, the marks (time, single maker, a failed
write, the two kinds, the name), the state of the process, each link, the
proof of the names, the other target, the other tool, the status words, the
order, an error, the folder that is set aside, a post to GitHub, and the
cleaning of the text.

The full `./tools/Invoke-SfTests.ps1` on Linux with main merged in: 7872
passed, 0 failed, 3 skipped, and the node tests passed.

**Not measured on the PC.** The builder ran the tests on Linux only. No real
builder was denied a command in a run of this code
(SF-PC-OWN-END-DENIALS-WINDOWS-1).

## The review (2026-12-24, FIX FIRST: 2 must-fix, 3 notes, all fixed)

1. **One log could stop every start.** The new step reads a log in the command
   itself, with no limit of 120 seconds, and the reader parsed each line that
   starts with `{`. The reviewer measured 725 seconds for a log of 8.4 MB, and
   a named pipe that never returned. Now the shared reader looks at 100
   possible result lines at most, and opens only a plain file. The status
   script gains both. The same log takes 0.2 seconds, and the slowest log that
   was tried takes 9 seconds. The words of a status line are read under the
   time limit of the step too.
2. **A start followed a link.** A job folder that was a link got its target
   moved, and the worker started through it. Now a link in the path of the
   worker folder posts no claim, and the path is checked again after the
   claim. `Get-SfPcFolderLinkProblem` and `Get-SfPcFolderLinkWords` are copies
   of those of SF-PC-WORKER-FOLDER-MOVE-1, so the merge must leave one of each.
3. **No limit of the lines.** 20,000 planted folders gave 20,000 lines. Now a
   report shows 20 folders at most and counts the rest. The list of the
   folders stops at the time limit. Its order is by chance, so each run
   reaches other folders.
4. **A worker that starts now** could get a line that says Not known. Now it
   gets no line until its wrapper is 15 minutes old, or it ended.
5. **The marks came minutes after the check for a link.** Now each mark checks
   the path again.

**Tests of this round.** `PcWorkerScript.Tests.ps1`: a log of many lines, 100
and more possible result lines, a result with 0 and 99 lines after it, a normal
run, and a named pipe in a process with a limit of 60 seconds (not on
Windows). `PcWorkerStart.Tests.ps1`: a link at three places of the path with
and without a worker folder, a link that comes after the claim, a path that
cannot be read, a linked root, the 20 lines, the two time limits of the list,
the status words after the limit, the age of the wrapper, and a link just
before the mark. On the code of the first round, 17 of the 150 tests of
`PcWorkerStart.Tests.ps1` failed (3 only for changed words), and 5 of
`PcWorkerScript.Tests.ps1`.

**Mutation checks of this round.** 26 applied, 26 caught.

The full `./tools/Invoke-SfTests.ps1` on Linux with main merged in: 8173
passed, 0 failed, 3 skipped, and the node tests passed. A later merge of main
(SF-REGISTRY-REMOVE-1) got the touched test files only.

**Not measured:** the named pipe and the time of a read on Windows.

### The re-check (2026-12-24, FIX FIRST at 03fdaa44: 1 must-fix, 3 notes)

1. **The new limits could hide the denials of other workers for ever.** The
   list of the folders and the reads of the logs had one limit of 30 seconds.
   A list that took it all left no time for a log. Now the status lines, the
   list and the logs have 10 seconds each. The 20 lines were the first 20 by
   path, so lines whose marks could not be written kept their places. Now each
   run takes the folders in a new random order. The two sentences no longer
   say that the next run looks at the rest.
2. **Names that are no worker folder** were passed with no look at the clock.
   Now they count too.
3. **The memory of one read** is a limit in the design, and
   SF-PC-DENIAL-READ-MEMORY-1. A smaller limit for one line is not proven safe.
4. **A job folder that is a link with no target** stops the run in a call that
   SF-PC-WORKER-FOLDER-MOVE-1 removes. The merge list above names it.

The tests run the command again and again with the same folders and the same
clock step, and the random order has a fixed seed. On the code of 03fdaa44, 10
of the 163 tests failed, 3 of them only for changed words. The old test of the
list passed only because its second run had a faster clock.

**Measured** (Linux, the real clock, 4,000 planted folders with a
`worker-folder.json` of about 45 KB, no mark written): the true worker was
named in 8 of 12 runs, and the step took 10 seconds in each. The review saw 0
of 3 before. These planted folders had no `worker.log`, so none of them got a
line: only the list was slow. In the set of the reviewer each planted folder
had a log, and the true worker was named in 1 of 6 runs. There each planted
folder in the list also waits for one of the 20 lines and for the time of the
logs. Each line that shows gets its mark in a true run, so the number that
waits goes down.

**Mutation checks.** 16 applied, 16 caught. Two passed at first, and got a
test: the worker folders of one job in a fixed order, and one limit for the
status lines and the list. The others: one limit for the list and the logs, no
limit for each of the three parts, no limit of the run, the lines in the order
of the path, the said folders first, the job folders in a fixed order, other
names not counted (two places), the look at the clock gone (two places), no
limit of 20 lines, and a cut list not said.

This round ran the touched test files, Ledger, Boundary, SourceHygiene and
FactoryWords. CI runs the full suite on the head.

### The notes of the second re-check (2026-12-24, SHIP at 7766050e)

1. A check of the test of the 20 lines failed for 2 of 200 seeds, because the
   order of the file system is not fixed. The check is gone: the honest
   worker, last by path, proves the rule. The test passed for 200 seeds.
2. A worker whose status line was not read in time got a second line. Now the
   folder part leaves it out, when the line says the denials.
3. The read of the names of one folder has no limit. The design says why.
4. The paragraph "Measured" above says what the planted folders held.

Mutation checks of these notes: 3 applied, 3 caught (the workers of unread
lines not left out, a line with other words left out too, no time limit for
the status logs).
