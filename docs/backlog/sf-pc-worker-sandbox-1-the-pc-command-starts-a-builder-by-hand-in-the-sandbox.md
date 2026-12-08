# SF-PC-WORKER-SANDBOX-1: the PC command, run by hand, takes one sandbox job from Ready to a pushed branch

**OPEN.** Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: sandbox run, on the PC. Waits for SF-WORKER-START-PC-1 on main.

> **Open board** | Stage 1: pieces | 102 | **SF-PC-WORKER-SANDBOX-1** | **One run of the PC command by hand started a builder in factory-sandbox, but its claude command was not signed in, so no branch was pushed** |

## What it is

SF-WORKER-START-PC-1 built the PC command and the start, status and stop
scripts of the Claude Code builder on the PC and of the GitHub Copilot CLI
builder on the PC. Every test mocks GitHub and the tools. No live run was
made in that branch: the scripts must first be on the default branch of
`factory-sandbox`, and the command reads them only from there.

The Copilot CLI call allows `git push` and `gh`, because a builder pushes.
SF-COPILOT-CLI-1 measured a call that denied both. The Claude Code call
uses `--permission-mode acceptEdits`, `--allowedTools Bash` and
`--permission-prompts none` (https://code.claude.com/docs/en/headless.md,
read 2026-12-05). Neither call is measured with the brief of the factory.

## What it must prove

- With the scripts on the default branch of `factory-sandbox` and a job at
  a start record of `claude-code-pc-builder`, one run of
  `Invoke-SfPcWorkerRun` by hand starts one worker, and the job gets a
  pushed branch and the builder's end record.
- A second run while the worker runs reads it as running, and starts no
  second worker.
- A run after the worker ended with no end record writes the end record
  `failed`.
- `factory:stopped` on the job ends the worker and every process that it
  started.
- The same for `copilot-cli-pc-builder`: its call pushes the branch, and it
  asks for no permission.
- No window shows on the owner's screen during the run, also for each
  process that Claude Code or Copilot CLI starts. SF-WORKER-START-PC-1
  measured only the wrapper, a pwsh tool, its child and their console host.
- What one run uses of the owner's plan.
- With no `SF_PC_WORKER_ROOT` (the default root), the clone into the short
  worker folder works, and the worker starts (SF-PC-WORKER-PATH-1 left
  this run to measure here).
- Never a real target repository.

## The first run by hand (2026-12-05, branch feat/sf-pc-desktop-task-run-1)

The maintainer ran this on the owner's PC (Windows 11, PowerShell 7.6.10,
gh 2.98.0, Claude Code 2.1.319), against `factory-sandbox` only. No
cloud scheduled task was changed or fired. No Azure.

**The sandbox before the run.** The settings file was version 2, the
registry version 2, and the PC builders had no scripts. The bootstrap
(`tools/Install-SfFactory.ps1 -Tools claude`) made the 6 missing labels
(`factory:release-stop`, `scope:one-job`, `scope:feature`,
`complexity:simple`, `complexity:complex`, `risk:risky`). It does not
change an existing settings file of version 2 or a registry, and it
writes no script (SF-SCHEMA-MOVES-1, SF-FACTORY-UPDATE-JOB-1,
SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1). So sandbox pull request 47 moved the
settings file to version 5 with `ConvertTo-SfSettingsNewestVersion`, moved
the registry to version 3 with the reader's own move, and added the start,
status and stop scripts of `claude-code-pc-builder` and
`copilot-cli-pc-builder` from the templates at factory main 4203eae. Its CI
result passed, and it was merged at its checked head.

**The module.** Nothing was installed. The maintainer extracted `src/` and
`schemas/` of main 4203eae into a temporary folder and imported the
manifest by its full path. A copy of `src/SoftwareFactory` alone failed:
the registry reader reads `schemas/` next to `src/` (SF-MODULE-PACKAGE-1).
`pwsh -NoProfile -Command "Import-Module SoftwareFactory"` fails on this
PC: the module is in no folder of `PSModulePath`.

**The job.** Job ticket 41 (item SB-DURATION-DAYS-1) had a start record of
`claude-code-pc-builder` from 2026-11-29, from the coordinator source of
the settings file (the owner's login through the Claude GitHub App), with
no end record. The run used it. A new job at Ready was not made: a
coordinator run from the PC posts as the owner with no GitHub App, so its
start record does not count as the coordinator's, and the coordinator task
of the sandbox starts on no event (SF-SANDBOX-COORDINATOR-EVENTS-1). Firing
it by hand was outside this run.

**The runs** (`SF_PC_WORKER_ROOT` set to a temporary folder, times UTC):

1. 21:32. `0 started`. "Issue 41, builder, round 1: Not known: the command
   could not clone the default branch." The claim was posted first. The
   worker folder path was 215 characters long. The same clone by hand gave
   `fatal: '$GIT_DIR' too big` (SF-PC-WORKER-PATH-1). The maintainer
   deleted that claim, his own test comment, so that the start record had
   no claim again, and chose a short root.
2. 21:34. `1 started`. "the command started the worker." The claim, the
   clone, `start-record.json` (the id of the start record) and
   `worker.json` were written. The command took 29 seconds.
3. 21:35. `0 started, 1 running`. "The worker is starting. The command
   reads its status 15 minutes after its claim." No second worker started.
4. The worker ended within seconds with exit code 1. `worker.log` held one
   line: "Failed to authenticate: OAuth session expired and could not be
   refreshed". `claude auth status` gave `"loggedIn": false`
   (SF-PC-TOOL-SIGNIN-1). The worker posted nothing and pushed nothing.
5. 21:50, after the grace time. `1 ended`. "the worker ended with no end
   record. The command wrote the end record with failed." The end record
   says that the status script answered `failed`.
6. 21:51. "No job ticket has a start record for a PC work type." Nothing
   more was written.

No permission prompt showed in any run: each command ran in a shell with
no keyboard. The maintainer cannot see the screen, so whether a window
showed is not known. The worker process tree had ended before it could be
read, so no window handle was measured.

**What is measured of What it must prove:**

- A second run while the worker runs starts no second worker: measured
  (run 3).
- A run after the worker ended with no end record writes the end record
  `failed`: measured (run 5).
- One run starts one worker: measured (run 2). The pushed branch and the
  builder's end record: not measured, because the `claude` command was not
  signed in.
- `factory:stopped`, the Copilot CLI builder, no window, and the use of
  the owner's plan: not measured.
- Never a real target repository: held.

**Left for the next run.** The owner signs in the `claude` command on the
PC (`claude auth login`, in a terminal). Then the coordinator writes a new
start record of `claude-code-pc-builder`: job ticket 41 has the end record
`failed` for round 1, so the next coordinator run can start round 2, or a
new job at Ready gets its first start record. Then the same command runs
again.

## The second try (2026-12-05)

The owner signed in the `claude` command again (`claude auth status`
said loggedIn true). The maintainer started the factory-sandbox
coordinator task once by hand at 22:36 UTC, to get a start record for
round 2 of job ticket 41. The run printed: "Job 41: The job waits: The
builder stopped with an error. Job 46: The coordinator started the
reviewer." So a builder that ends with `failed` makes the job wait for the
owner. The coordinator does not start round 2 by itself. No new start
record came, so the PC command did not run again. The next try uses a new
sandbox job, or the owner's answer on job 41.
