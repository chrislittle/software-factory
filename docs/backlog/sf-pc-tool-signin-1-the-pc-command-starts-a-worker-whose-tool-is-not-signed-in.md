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
now blocks `claude`, `claude.exe`, `copilot` and `copilot.exe`. The boundary
function finds the tool with `Get-Command`, so an unmocked read in a test
meets the guard and fails with its error. The first red run of the new tests
proved the gap: with no guard, an unmocked test ran the real `claude` and
`copilot`. `tests/unit/Boundary.Tests.ps1` now also refuses a call of
`claude` or `copilot` outside the boundary folders, with three planted cases.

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

**Not verified.** The read through a `claude.cmd` file (an npm install) is
not measured: the PC had `claude.exe`. A `claude` function or alias in the
session runs in place of the program, with no window setting of its own.
