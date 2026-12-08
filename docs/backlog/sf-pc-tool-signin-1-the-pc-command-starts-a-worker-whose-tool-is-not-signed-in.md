# SF-PC-TOOL-SIGNIN-1: the PC command starts a worker whose tool is not signed in, and the job loses a round

**DONE 2026-12-08.** PR: fix/sf-pc-tool-signin-1-check-signin. Filed 2026-12-05 by SF-PC-WORKER-SANDBOX-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-TOOL-SIGNIN-1** | 2026-12-08. **Before the claim, the PC command asks the claude command if it is signed in; signed out or Not known posts nothing** |

## What is wrong

Measured in `factory-sandbox` on 2026-12-05 (SF-PC-WORKER-SANDBOX-1, job
ticket 41). The PC command claimed the start record and started the Claude
Code builder. The `claude` command on the PC was not signed in. The worker
wrote one line to `worker.log` and ended with exit code 1:

```
Failed to authenticate: OAuth session expired and could not be refreshed
```

`claude auth status` on the same PC answered `"loggedIn": false`. Nothing
checks the sign-in before the start. So the command posts a claim, makes a
clone and starts a worker that cannot work. 15 minutes later, the next run
reads the worker as ended and writes the end record `failed`. The
coordinator then counts a failed round for a job that nobody worked on.
Three such runs use all three rounds, and the job waits for the owner.

The same is true for `copilot` and the Copilot CLI builder (not measured).

## What to build

- Before the claim, the command asks the tool of the work type whether it
  is signed in, through the boundary folder: `claude auth status` (its JSON
  field `loggedIn`, measured with Claude Code 2.1.319 on 2026-12-05), and
  the matching read of Copilot CLI (to find, with a source).
- Signed out: the command posts no claim and starts nothing. Its report
  says so in one line, for example "The claude command on this PC is not
  signed in. Sign in, and the next run starts the builder."
- A read that fails or cannot be parsed is Not known: the command starts
  nothing and says so (CLAUDE.md hard rule 13).
- `Test-SfFactoryReady` cannot read the owner's PC, so this check lives in
  the command only.

## What it must prove

- A test with the boundary mocked: signed out, the command posts no claim,
  clones nothing and runs no start script; its report has the sign-in line.
- A test: a read that fails gives Not known and no claim.
- A test: signed in, the command starts the worker as before.
- A mutation check for each rule.
- In `factory-sandbox`: with the `claude` command signed out, a run posts
  nothing on the job ticket.

## Done (2026-12-08)

**What changed.** Before the claim, `Invoke-SfPcWorkerRun` asks the tool of
the work type if it is signed in. The field `needs` of the registry entry
names the tool (`Get-SfPcWorkerTool`). For `claude`, the boundary function
`Read-SfPcToolSignIn` runs `claude auth status --json` with no window, an
empty standard input and a limit of 30 seconds (`Invoke-SfPcToolCommand`, a
new file in `Private/external/`). `ConvertFrom-SfPcToolSignIn` reads only
`loggedIn`:

- `false` is signed out;
- `true` with exit code 0 is signed in;
- anything else is Not known, including a read that throws.

Signed out or Not known: no claim, no clone, no start script, and one report
line (`Get-SfPcToolSignInLine`). The command asks each tool once in a run,
and only when a start comes to that point. The insertion in
`Invoke-SfPcWorkerRun` is one block after the PC limit check and before the
first read of the start, so it comes before the only claim post. Design
section 7 (How the PC command works) has a new bullet that says all of this.

**Copilot CLI.** Copilot CLI 1.0.117 has `copilot login` and no command that
reads the sign-in (`copilot --help`, `copilot login --help`, read on the PC
on 2026-12-08). A Not known for it would stop the Copilot CLI builder on
every run, so the command does not check it. Filed as SF-PC-COPILOT-SIGNIN-1.

**The guard of the tests and the boundary scan.** `Block-SfExternalCalls`
now blocks `claude`, `claude.exe`, `claude.cmd`, `copilot`, `copilot.exe` and
`copilot.cmd`. The boundary function finds the tool with `Get-Command`. It
refuses a PowerShell function, so an unmocked read in a test meets the
guard's function and runs nothing (review round 1 changed this; see below).
The first red run of the new tests proved the gap: with no guard, an
unmocked test ran the real `claude` and `copilot`.
`tests/unit/Boundary.Tests.ps1` now also refuses a call of `claude` or
`copilot` outside the boundary folders: by name, through `Start-Process`,
and through `Invoke-Expression` (the last one since review round 1). Five
planted cases cover it.

**Tests.** New: `tests/unit/PcToolSignIn.Tests.ps1` (41 tests). It covers
the tool of each `needs` value, each answer of `claude auth status`, the
words of the line, and the boundary with real local processes: exit code and
output, an empty standard input, the stop at the time limit, no window (read
from the parsed code), the arguments `auth status --json`, and the guard.
Added to `tests/unit/PcWorkerStart.Tests.ps1` (8 tests, with the model of one
target):

- signed out, failed read and unparseable read each post nothing, clone
  nothing and run no script;
- signed in starts as before;
- one read for three jobs, and one read for two starts;
- the Copilot CLI builder starts with no read;
- a signed-out `claude` command does not stop a Copilot CLI start;
- a run with no start asks nothing;
- a Claude reviewer is stopped too.

The OS-only check in `tests/unit/PcWorkerScript.Tests.ps1` reads the two new
files.

**Mutation checks.** 20 applied, 18 caught, 1 equivalent, 1 rule removed:

- caught: the gate, the cache, a failed read as signed in, no tool asked,
  `needs` compared with no case, `copilot-cli` checked, signed out as Not
  known, the exit code ignored, the type of `loggedIn` not checked, the map
  check (after the fix below), the words of the line, `CreateNoWindow` false,
  standard input left open, no kill at the time limit, no `--json`, another
  time limit, the guard without `claude`, the scan without `claude` and
  `copilot`.
- M12, the check for a missing read, survived. It is equivalent: with no
  read, the exit code parse fails and the answer is Not known anyway. The
  check stays because it says the rule in plain words.
- M10 and M11 survived at first: the empty-output check and the map check
  each hid the other, and removing both makes the function throw. The
  empty-output line is removed; the map check alone now refuses empty output,
  and M10 is caught by three tests.

**Still to measure.** The sandbox line of "What it must prove" (a signed-out
run posts nothing on the job ticket) is not done. It is
SF-PC-TOOL-SIGNIN-SANDBOX-1. The exit code of a signed-out
`claude auth status` is not measured; the rule does not need it.

**Not verified.** A real npm install of Claude Code was not measured: the PC
had `claude.exe`. Tests plant `claude.ps1` beside `claude.cmd` on a PATH of
their own, and run them for real (review round 2).

### Review round 1 (2026-12-08)

The independent review of 3704f8a found two must-fix points and three
notes.

1. **MUST FIX: the read could run in the process of the run, with no time
   limit.** `Read-SfPcToolSignIn` ran any command that was not a program
   file with `& $found`: no time limit, no closed standard input, no window
   setting. The review measured it. An npm install puts `claude.ps1` beside
   `claude.cmd`, and PowerShell finds the script first. A planted script
   that slept 40 seconds held the read for 40 seconds, and so the whole PC
   run. Also, the worker start ran `claude` by name in its wrapper, so the
   check and the worker could find two different programs. The first Done
   section named only the `.cmd` case. It said nothing of the script case or
   the missing limit.
   **Fix (round 1, corrected in round 2):** the new boundary function
   `Resolve-SfPcToolProgram` says what runs for the name. The read always
   goes through `Invoke-SfPcToolCommand`, and the worker start
   (`Get-SfPcWorkerScriptAnswer`) runs the same path. Round 1 chose "the
   first program file of that name on PATH" when a script came first. That
   was wrong for the worker: on an npm install it is `claude.cmd`, which
   cuts the brief. Round 2 below has the rule that stands.
   **Tests of round 1:** a function, an alias and a cmdlet each throw, and
   nothing runs. A missing program answers `failed`. Round 2 replaced the
   tests of the script case.
2. **MUST FIX: the `Invoke-Expression` pattern of the boundary scan did not
   name `claude` or `copilot`.** The review planted
   `Invoke-Expression 'claude auth status'`, and the scan found nothing, so
   the first Done section claimed too much. **Fix:** the pattern names both,
   with a planted case for each (`Invoke-Expression` and `iex`).
3. **Note: the time check for a start did not count the sign-in read.**
   **Fix:** after a read, the command checks the time of the run again
   before the claim. **Tests:** a read that takes 300 seconds posts no claim
   and reports the time limit; a read of 5 seconds still starts the worker.
4. **Note: the guard did not block `claude.cmd` and `copilot.cmd`.**
   **Fix:** both are blocked, with tests.
5. **Note: an older gap of the boundary scan.** It does not find
   `[System.Diagnostics.Process]::Start('gh', ...)`, a `ProcessStartInfo`
   or `& $variable`, for any blocked name. It is not fixed here; filed as
   SF-BOUNDARY-PROCESS-SCAN-1.

**Mutation checks of round 1.** 9 applied, 9 caught:

- a function or an alias is not refused;
- the script path is used in place of the program;
- a script with no program file is not refused;
- the read runs in the process of the run;
- the worker runs the name, not the resolved path;
- the worker starts with no program file;
- no time check after the read;
- the `Invoke-Expression` pattern without `claude` and `copilot`;
- the guard without `claude.cmd`.

One rule has no mutation of its own: `$readNow`, so the time is checked
again only after a read in that pass. With it always true, the check runs
seconds after the same check before the sign-in block, so no test can tell
the difference. That mutation is equivalent.

### Review round 2 (2026-12-08)

The re-review of 9e0949d found one must-fix point, impact High.

1. **MUST FIX: the worker ran the batch file, which cuts the brief.** The
   first review was wrong about the worker start: its wrapper runs
   `& $command['filePath']`, so before round 1 the worker ran what
   PowerShell finds first. On an npm install that is `claude.ps1`, which
   gets the brief whole. Round 1 made the worker run `claude.cmd` or
   `copilot.cmd` in its place. A batch file cuts its arguments at the first
   line break. So the builder would start with only the first line of its
   brief: no start record, no branch rule and no end record. The re-review
   measured it with planted files.
   **Fix:** `Resolve-SfPcToolProgram` gives a path and a kind:
   - `program`: a program file. The read and the worker run it.
   - `script`: the script that PowerShell finds first, by its own path,
     never a program file of that name later on PATH. The read runs it
     with `pwsh -NoProfile -NonInteractive -File`, through the time limit.
     The worker's wrapper runs it by its path.
   - `batch`: a `.cmd` or `.bat` program file. The read runs it: its three
     words fit on one line. The worker start answers `failed` with a plain
     reason, and starts no worker.
   - a function, an alias, a cmdlet or no command: the read is Not known,
     and the worker start answers `failed`.

   **Tests:** with real files on a PATH of their own and the real wrapper,
   a start through `Invoke-SfPcWorkerScript` runs the `claude.ps1` found
   first. The tool gets every argument of the real brief, and the `.cmd`
   beside it never runs. A brief with line breaks, quotes and `&` reaches
   the resolved path whole. A `.cmd` alone answers `failed` (Windows). For
   the read:
   - a script found first is read as its own process;
   - a script found first keeps its own path when a program file of the
     same name comes later on PATH;
   - a script that hangs is stopped at 30 seconds, and its process ends;
   - a `.cmd` file alone is read;
   - a program file is read (runs off Windows only, so CI runs it);
   - the arguments of a script read are checked with a mock.

   Against 9e0949d, the new worker tests failed: the worker did not run
   `claude.ps1`, and a `.cmd` alone started a worker.

**Mutation checks of round 2.** 7 applied, 7 caught:

- a script found first is not kept;
- a batch file is read as a program;
- `.bat` is not a batch file;
- the worker starts a batch file;
- the read runs a script path as a program;
- the read of a script without `-NoProfile`;
- the worker runs the name, not the resolved path.

### Review round 3 (2026-12-08)

The re-check of ac4e561 found one must-fix point, impact Medium.

1. **MUST FIX: a tool that is only a batch file still lost a round on every
   run.** On a PC where `claude` is only a `.cmd` or `.bat` file, the
   sign-in read runs the batch file and can read signed in. The command then
   posted its claim and cloned. Only then did the start script answer
   `failed`, and the job lost a round, on every run. The same was true for
   `copilot`, which has no sign-in read.
   **Fix:** before the claim, `Invoke-SfPcWorkerRun` calls
   `Resolve-SfPcToolProgram` once in a run for each tool, for both `claude`
   and `copilot`. The new pure function `Get-SfPcWorkerProgramName` names
   the program, and `Get-SfPcToolProgramLine` gives the line. A batch file,
   or a function, an alias, a cmdlet or no command, posts no claim, makes
   no clone and writes no end record. A resolve that throws is Not known.
   The start script keeps its own refusal as a second check. The time check
   after a read now also counts a resolve, for both tools.
   The run's line ends "so the command starts no builder", because no
   script ran yet. The start script's line ends "so the script started no
   worker". The reason is the same.
   **Tests:**
   - a batch-only `claude` and a batch-only `copilot` each post nothing,
     clone nothing and run no start script;
   - a resolve that throws gives Not known and no claim, for each tool;
   - a program and a script each start as before, for each tool;
   - one resolve for three jobs;
   - a kind that the command does not know is Not known, with no claim;
   - a resolve that uses the time of the run posts no claim, for the
     Copilot CLI builder, which has no sign-in read;
   - a batch-only `claude` does not stop a Copilot CLI start;
   - the words and the program names, as pure functions.

   Against ac4e561 the new command tests failed: a batch-only tool got a
   claim.

   **Mutation checks (round 3): 9 applied, 9 caught.**
   - P1: the stop for a batch file or Not known removed. Caught by 6 tests.
   - P2: the program resolved again for each job. Caught by the
     one-resolve test.
   - P3: a resolve that throws read as a program. Caught for `claude` and
     `copilot`.
   - P4: `copilot-cli` gives no program name. Caught by the pure test, and
     by 3 command tests.
   - P5: a batch file allowed to start. Caught by 4 tests.
   - P6: the batch words changed. Caught by 2 tests.
   - P7: the resolve not counted for the time check. Caught by the
     Copilot CLI time test.
   - P8: a kind the command does not know kept as it is. It survived at
     first. A new test (`other`, `Program`, an empty kind) now catches it
     3 times.

**Merge of main with SF-PC-WORKER-PATH-1 (PR 96).** Git merged it with no
conflict. Before the claim, the command now does these checks in this order:
1. the program and the sign-in of the tool, and the time;
2. the start script and the default branch;
3. the short worker folder and the length of its path.

The start script keeps the batch refusal, and the clone failure keeps the
reason that git gives. The measured paragraph in design section 7 now names
the sign-in fix and its sandbox item.

**First run on CI.** Two checks have not run on this PC, which has
Windows. The Linux CI runner gives them their first run:
- the test that reads a program file (it runs off Windows only);
- the assertion that PowerShell finds `claude.ps1` first, in the
  script-first test. On Windows it is measured. Off Windows, PowerShell
  finds no other file of that name in the planted folder, so the test
  expects the script there too.
