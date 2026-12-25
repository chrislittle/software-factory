# SF-PC-SESSION-VARIABLE-FLAKE-1: a test that starts a real process failed once in the full suite and passed alone

**OPEN.** Filed 2026-12-16 by SF-ROUTE-RISK-LABEL-1. Kind: code.

> **Open board** | Open work | 41 | **SF-PC-SESSION-VARIABLE-FLAKE-1** | **A test of the PC worker start failed once in the full suite. The cause is not known; the next failure now says what it saw** |

## What is wrong

In one full run of `./tools/Invoke-SfTests.ps1` (6 groups at once,
2026-12-16, branch fix/sf-route-risk-label-1-branch-risk-label), the test
"the PC command keeps its own variables and values after the start" in
`tests/unit/PcSessionVariable.Tests.ps1` failed at its line 182 with
"Expected $true, but got $false". That line waits up to 60 seconds for the
worker's `exit.json`. The same file passed alone (41 of 41), and the next
full run passed (5389 passed, 0 failed). The branch did not change that
code. The cause is not known: a slow process start under load is one
possible cause, and nothing measured it.

Seen again on 2026-12-24 (SF-CI-CONTINUE-ON-ERROR-1, 2 groups at once, with
other test runs on the same machine): the test "the tool that the wrapper runs
has none of the session names, and keeps PATH and the other names" failed at
line 163 with "Expected 0, but got $null". The file passed alone two times (41
of 41). The test waits until `exit.json` exists, then reads it. One possible
cause is a read between the creation of the file and its text. Nothing measured
it then. The empty file that was measured below fits this failure: it is the
probable cause, and it is not proven.

## What it must prove

- The cause, measured: the time the process start takes in a full run, or
  the state of the folder when the wait ends.
- A fix that makes the test fail only for a real defect, with a test or a
  run log that shows it.
- Still open on 2026-12-24: the cause of the failure of 2026-12-16. The error
  text of the next failure separates a worker that ended with no code from a
  worker that still runs at the time limit. It does not name the cause.

## Measured on 2026-12-24 (the cause is still not known)

**The system.** No file of the repository names the system of the failed
run. The run had 6 groups. SF-TEST-PARALLEL-1 made that the default on a PC
with 12 or more logical processors, and measured it on Windows 11. So Windows is
probable, and it is not certain. Everything below is from Linux: 4
processors, PowerShell 7.5.4. **Nothing was measured on Windows.** The scripts
and the logs of the measurements are not in the repository.

**The time from the start to `exit.json`** (the start of the test: a
`pwsh` tool that runs `exit 0`). "Load" is the first value of `/proc/loadavg`.

| Case | Starts | Median | Maximum | Load, median and highest | No `exit.json` |
|---|---|---|---|---|---|
| Alone | 150 | 0.7 s | 0.9 s | 1.8, 2.5 | 0 |
| Beside a full Pester run with 6 groups | 433 | 3.4 s | 8.6 s | 25.7, 33.7 | 0 |
| 12 starts at once | 300 | 14.7 s | 20.1 s | 79, 84 | 0 |
| 40 starts at once | 120 | 35.2 s | 44.7 s | 218, 233 | 0 |

Another builder ran tests on the same machine for a part of the time. In
1003 starts, no start reached 60 seconds, also at a load of 233 on 4
processors. That makes a slow start less probable. It does not rule it out on
Windows.

**Ways that `exit.json` comes never, or late, each made on purpose:**

- **Never: `pwsh` stops at its own start.** A damaged startup file of PowerShell
  (SF-TEST-PWSH-PROFILE-1) stopped the wrapper in 20 of 20 starts. The folder
  then held only `run-worker.ps1` and `worker-command.json`. The old wait
  gives the exact failure of 2026-12-16 for that: 60 seconds, then "Expected
  $true, but got $false". A file cut in half, and a file with one damaged name, stopped 0
  of 20 starts each. No damage came by itself: 1440 plain starts of `pwsh`,
  12 at once with one shared cache folder, had no crash.
- **Never: the wrapper cannot write `worker.log`.** Its catch then writes to the
  same file, throws, and the wrapper ends with no `exit.json`.
- **Late: a process that the tool started holds the output open.** The wrapper
  waits for that process, and then writes `exit.json`. The tool of this test starts no process.

The last two are SF-PC-WORKER-EXIT-LOST-1. None of the three was seen in the
failed run, because that run kept no state of the folder.

**A second fault of the same wait.** `exit.json` exists for a short time with
no text in it. Reads right after the file appeared were empty in 7 of 150
starts alone and in 31 of 433 beside a full run. In 4 of those 433 the file was
still empty 20 ms later. The first test of the same Describe, and a test in
`PcWorkerScript.Tests.ps1`, read the code right after the file existed. The status
script of the factory does not have this fault: it reads `exit.json` only
after the process ended.

## What changed on 2026-12-24

- `tests/unit/_WorkerExit.ps1` (new): `Wait-SfTestWorkerExit` waits for a
  code that can be read, not for the file. The time limit is still 60
  seconds.
- When the worker ended with no code, the wait fails at once. When the limit
  comes, it fails and says if the worker still runs, or Not known.
- The error text gives the time, the process and its direct child processes, the
  processors, the load, each file with its size and time, and the text of
  `exit.json` and `worker.log`. So a worker that still runs and a worker
  that ended with no code read differently.
- All seven waits for `exit.json` use it: two in
  `PcSessionVariable.Tests.ps1` and five in `PcWorkerScript.Tests.ps1`. Each
  now also checks the exit code. The seventh came with
  SF-PC-WORKER-FOLDER-MOVE-1 and moved to the helper on 2026-12-25.
- No product code changed.

Tests: `tests/unit/WorkerExitWait.Tests.ps1` (11 tests). With the old wait
under the new name, 8 of the first 10 failed. With the damaged startup file,
the new wait failed after 0.3 seconds and named the two files.

Mutation checks of the first build: 13 applied, 13 caught. An `exit.json` with no code read as 0
(it survived first; the case `{}` was added and catches it); an empty
file read as 0; half a file read as 0; no second read after the end; an ended
worker not seen; Not known read as ended; Not known read as running; a failed
check of the process read as ended; no wait; and the report without the files, the
log text, the missing files, or the machine state.

New items: SF-PC-WORKER-START-TIME-1, SF-PC-WORKER-EXIT-LOST-1,
SF-PC-START-HANG-TEST-1 and SF-TEST-KILL-BY-ID-1.

## Review round 1 (2026-12-24, FIX FIRST: 2 to fix, 4 notes; each is fixed)

1. **The wait could fail with a false statement.** A code that came during the
   check of the process at the time limit was not read, and the error then
   showed that code in its own text. Now the last read comes after the check and after
   the report, just before each throw. An `exit.json` that cannot be read counted as "no
   exit code". Now it is Not known: the wait goes on until the limit, and the
   error says that the file is there and cannot be read.
2. **The item said that the error names the cause. It does not.** The sentence
   above is corrected. Two of the causes gave the same text. The report also
   said "none" for the processes that the worker started, while one ran. Its
   line now says that it lists direct child processes only.
3. Notes: the late case is not called "never" now. The failure at line 163 is linked to
   the empty file as its probable cause. A folder with the name `worker.log` has its own
   words. The item says that the logs are not in the repository.

The causes, made again on Linux, and the text that the report gives now:

| Cause | First words | `worker.log` |
|---|---|---|
| A damaged startup file of PowerShell | The worker process ended. There is no exit.json. | No worker.log. |
| A folder with the name `worker.log` | The worker process ended. There is no exit.json. | worker.log is a folder, not a file. |
| Another process holds `worker.log`, also when the report is made | The worker process ended. There is no exit.json. | Not known, with the error of the read |
| A process of the tool holds the output open | The time limit passed, and the worker process still runs. There is no exit.json. | 0 bytes |

"No worker.log." says only that the wrapper did not get to the run of the
tool, or that it could not make the file. The error output of the wrapper names the
reason, and no part keeps it (SF-PC-WORKER-EXIT-LOST-1).

Tests: 6 new, 17 in the file. The helper from before the review failed all 6.
Two of them hold `exit.json` open with no sharing, which .NET refuses to read
on Linux also for root. That it does the same on Windows is not measured here.

Mutation checks of round 1, all on the new helper: 19 applied, 19 caught. No last
read; the last read before the report; the last read for an ended worker only; a file
that cannot be read said as no code, said as no file, or failed at once; a
worker that ended with no file waits until the limit; a folder said as no file; the
process line with no limit of what it lists; and again no code read as 0, an
ended worker not seen, Not known read as ended, Not known read as running, a
failed check read as ended, no wait, and the report without the files, the log
text, the missing files, or the machine state.

Two new kinds are in the review-traps skill: a report that is said to name the
cause, and a wait that checks its limit after a slow check with no last read.

## Review round 2 (2026-12-24, FIX FIRST: 1 to fix, 1 note; both are fixed)

- The stand-in worker of the tests had the id 4242, which a real process can
  have. The report reads the real process list, so the test failed when a live
  process had that id and a child (the reviewer measured it). The id is now
  the largest `int`, which no process has.
- The list of what changed still said "what it started" for the process. It
  now says direct child processes.

The new kind is in the writing-tests skill.

Risky path: yes, `.claude/` (the review-traps and writing-tests skills), so
the branch gets the security pass (AGENTS.md section 5).
