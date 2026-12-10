# SF-PC-WORKER-SANDBOX-1: the PC command, run by hand, takes one sandbox job from Ready to a pushed branch

**OPEN.** Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: sandbox run, on the PC. Waits for SF-WORKER-START-PC-1 on main.

> **Open board** | Stage 1: pieces | 102 | **SF-PC-WORKER-SANDBOX-1** | **A Claude Code builder on the PC pushed a branch in factory-sandbox; the stop and the Copilot CLI builder are still to prove** |

## What it is

SF-WORKER-START-PC-1 built the PC command and the start, status and stop
scripts of the Claude Code builder on the PC and of the GitHub Copilot CLI
builder on the PC. Every test mocks GitHub and the tools. No live run was
made in that branch: the scripts must first be on the default branch of
`factory-sandbox`, and the command reads them only from there.

The Copilot CLI call allows `git push` and `gh`, because a builder pushes.
SF-COPILOT-CLI-1 measured a call that denied both. The Claude Code call
used `--permission-mode acceptEdits`, `--allowedTools Bash` and
`--permission-prompts none` (https://code.claude.com/docs/en/headless.md,
read 2026-12-05) in the first four runs. Since 2026-12-10 it allows
`Bash,PowerShell` (SF-PC-BUILDER-GH-DENIED-1).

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

## The third run (2026-12-08)

The maintainer ran this with the owner's go-ahead, against `factory-sandbox`
only, on the owner's PC (Windows 11, Claude Code signed in). The module was
factory main c203552, with SF-PC-WORKER-PATH-1 (PR 96) and
SF-PC-TOOL-SIGNIN-1 (PR 97). Nothing was installed. No Azure. Times UTC.

1. **The job.** Job ticket 11 (SB-SEMVER-BUILD-1) had never started. The
   maintainer added the labels `factory:ready`,
   `worker:claude-code-pc-builder`, `scope:one-job` and `complexity:simple`.
   A work type label set by hand wins over routing (design section 7).
2. **The coordinator.** The sandbox coordinator task stays off. The
   maintainer fired it once by hand at 18:38. At 18:39 it posted the start
   record `start worker builder round 1 commit none type
   claude-code-pc-builder` through the Claude GitHub App, so the PC command
   trusts it. The item file has no Paths or Needs line. That did not stop
   the start, because the label was already set.
3. **The module.** `src/` and `schemas/` of c203552 were extracted to a
   temporary folder and imported by the full path of the manifest.
4. **The scheduled task.** One Claude Code Desktop scheduled task with no
   schedule ran the fixed prompt of `pc-worker-task.prompt.md`, with the
   import changed to that full path. It ran once at 18:39. The task paused
   once for the owner's approval of the `pwsh` command, because a task made
   from an agent session starts in the default permission mode. The owner
   approved that one command. The task was deleted after its run.
5. **The claim and the clone.** At 18:41 the command posted its claim. With
   no `SF_PC_WORKER_ROOT`, the worker folder was
   `%LOCALAPPDATA%\SoftwareFactory\pc-workers\b3eb3b9ca7f3\builder-1-fa607c90`.
   The clone into it worked (SF-PC-WORKER-PATH-1, measured). The sign-in
   check passed, and the builder process started (SF-PC-TOOL-SIGNIN-1, the
   signed-in path).
6. **The builder.** It ended after about 2 minutes, with nothing built,
   committed or pushed, and with no end record. Its first command,
   `gh api repos/<owner>/factory-sandbox/issues/comments/<id>`, which
   reads its start record, needed approval. With
   `--permission-prompts none`, Claude Code denied it. The builder then
   stopped and did not guess its task from another comment or item file.
   That is the right behaviour. The call had
   `--permission-mode acceptEdits` and `--allowedTools Bash`. The headless
   page (https://code.claude.com/docs/en/headless.md, read 2026-12-08) says
   that listing `Bash` allows shell commands, except in a run that starts in
   auto mode. So the denial does not match the documentation, and its cause
   is not verified (SF-PC-BUILDER-GH-DENIED-1).
7. **The run after the grace time.** At 18:58 the maintainer ran the PC
   command once by hand. Report: "0 started, 0 running, 1 ended, 0
   stopped." For job ticket 11, the worker ended with no end record, and
   the command wrote the end record with failed. For job ticket 46, the
   command started no reviewer, because the settings file does not trust
   the owner's account without the GitHub App for the reviewer.
8. **Clean up.** The task, the worker folder, the temporary module and the
   task file were deleted. Nothing stays installed or scheduled on the PC.

**What is measured now of What it must prove:**

- The default root: the clone into the short worker folder works, and the
  worker starts. Measured.
- One run starts one worker: measured again, from a scheduled task.
- A run after the worker ended with no end record writes the end record
  `failed`: measured again.
- The pushed branch and the builder's end record: not measured. Claude Code
  denied the builder's `gh` command (SF-PC-BUILDER-GH-DENIED-1).
- `factory:stopped`, the Copilot CLI builder and the use of the owner's plan:
  not measured.
- No window: measured by the owner, who watched the screen. Only the
  approval card of the scheduled task showed. No console window opened for
  the PC command or the builder. The builder ran for about 2 minutes only,
  so a longer builder run is not yet covered.
- The owner chose "always approve" on that card. The approval was stored on
  the test task, and the task was deleted, so no standing approval is left.
- Never a real target repository: held.

Job ticket 11 has the end record `failed` for round 1. The next coordinator
run makes it wait for the owner, as for job ticket 41.

## The fourth run (2026-12-10)

The maintainer ran this with the owner's go-ahead ("Yes, start it"),
against `factory-sandbox` only, on the owner's PC (Windows 11, Claude Code
signed in). The module was factory main aa345a8, with SF-PC-WORKER-CLEAN-ENV-1
(PR 100) and the denial report of SF-PC-BUILDER-GH-DENIED-1 (PR 101).
Nothing was installed. No Azure. Times UTC.

1. **The job.** A new job ticket, 48, for the sandbox item SB-TEXT-LIMIT-1,
   opened by hand (SF-INTAKE-1 is not built). Its labels: `factory:ready`,
   `worker:claude-code-pc-builder`, `scope:one-job`, `complexity:simple`.
2. **The coordinator.** The maintainer fired the sandbox coordinator task
   once by hand at 18:42. It posted the start record `start worker builder
   round 1 commit none type claude-code-pc-builder` and the status
   comment "State: Building. Round 1 of 3."
3. **The module.** `src/` and `schemas/` of aa345a8 were extracted to a
   temporary folder and imported by the full path of the manifest.
4. **The scheduled task.** One Claude Code Desktop scheduled task with no
   schedule ran the fixed prompt of `pc-worker-task.prompt.md`, with the
   import changed to that full path. It ran once at 18:44. It paused once
   for the owner's approval of the `pwsh` command, and the owner approved
   it. The task was deleted after its run.
5. **The claim, the clone and the start.** The command posted its claim,
   cloned into the default worker root, and started the builder. The
   call: `claude -p <brief> --permission-mode acceptEdits --allowedTools
   Bash --permission-prompts none --output-format json`.
6. **The builder.** It ran 77 seconds, in 14 turns, and exited with code 0.
   - It read its start record with `gh api`, with no denial. That is the
     command that the third run denied.
   - It wrote `tests/unit/Limit-SbText.Tests.ps1` and
     `src/Sandbox/Public/Limit-SbText.ps1`, and committed them in its local
     clone only.
   - Claude Code denied both of its runs of `./tools/Invoke-SbTests.ps1`,
     through the `PowerShell` tool (SF-PC-BUILDER-GH-DENIED-1).
   - With no test run, it pushed nothing, as the sandbox CLAUDE.md asks.
   - It posted the end record `end worker builder round 1 commit none
     result failed` on job ticket 48 with `gh`, and its reason in its
     result.
   - It found a conflict in the sandbox item: "exactly MaxLength
     characters" and "cuts at the last space" cannot both hold when the
     space comes early. That is a defect of the sandbox item, not of the
     factory.
   - The JSON result reports a cost of 0.52 USD at list price, on the
     owner's plan.
7. **The run after.** At 18:47 the maintainer ran the PC command once by
   hand. Report: "0 started, 0 running, 0 ended, 0 stopped." The builder
   had written its own end record, so the command did not read the worker
   again, and the report did not name the two denials
   (SF-PC-OWN-END-DENIALS-1). Job ticket 46 got no reviewer, as in the
   third run.
8. **Clean up.** The task, the task file, the worker folder with its local
   commit, and the temporary module were deleted. No builder process was
   left. Nothing stays installed or scheduled on the PC.

**What is measured now of What it must prove:**

- One run starts one worker: measured again.
- The builder reads its start record and posts its own end record: measured.
- The pushed branch: not measured. Claude Code denied the builder's
  PowerShell tool (SF-PC-BUILDER-GH-DENIED-1).
- No window: measured by the owner, who watched the screen. The owner
  said: "no black console opened." Only the approval card of the scheduled
  task showed.
- `factory:stopped`, the Copilot CLI builder: not measured.
- The use of the owner's plan: one builder run of 77 seconds reports 0.52
  USD at list price.
- Never a real target repository: held.

Job ticket 48 has the end record `failed` for round 1. The next coordinator
run makes it wait for the owner, as for job tickets 11 and 41.

## The fifth run (2026-12-10)

The maintainer ran this with the owner's go-ahead ("Yes, start it"),
against `factory-sandbox` only, on the owner's PC (Windows 11, Claude Code
signed in). The module was factory main 4961cd6, with the builder call
`--allowedTools Bash,PowerShell` (SF-PC-BUILDER-GH-DENIED-1, PR 105).
Nothing was installed. No Azure. Times UTC.

1. **The job.** A new job ticket, 49, for the sandbox item SB-SEMVER-SORT-1,
   opened by hand with the labels `factory:ready`,
   `worker:claude-code-pc-builder`, `scope:one-job`, `complexity:simple`.
   The fourth run's item, SB-TEXT-LIMIT-1, has a conflict in its spec, so
   this run took another item.
2. **The coordinator.** The maintainer fired the sandbox coordinator task
   once by hand at 20:40. At 20:41 it posted the start record `start worker
   builder round 1 commit none type claude-code-pc-builder` and the status
   comment "State: Building. Round 1 of 3."
3. **The module.** `src/` and `schemas/` of 4961cd6 were extracted to a
   temporary folder and imported by the full path of the manifest.
4. **The scheduled task.** One Claude Code Desktop scheduled task with no
   schedule ran the fixed prompt of `pc-worker-task.prompt.md`, with the
   import changed to that full path. It was saved in Auto mode, so it asked
   for no approval. It ran once, from 20:42:09 to 20:43:02.
5. **The claim, the clone and the start.** The command posted its claim at
   20:42:33, cloned into the default worker root, and started the builder.
6. **The builder.** It ran 435 seconds, in 19 turns, with no error.
   - Claude Code denied none of its calls: `permission_denials` was empty.
   - It wrote `tests/unit/Get-SbSortedVersion.Tests.ps1` first (10 cases),
     then `src/Sandbox/Public/Get-SbSortedVersion.ps1`, and added the
     function to `FunctionsToExport`.
   - Its run of `./tools/Invoke-SbTests.ps1`: the analyzer was clean, 132
     tests passed, 0 failed. It reported three mutation checks, each caught.
   - It closed the sandbox item in the same commit.
   - It pushed one commit, 6c552d0, to the branch `factory/job-49`.
   - At 20:50 it posted the end record `end worker builder round 1 commit
     none result finished`, with the branch, the commit, what changed and
     its test results.
   - The JSON result reports a cost of 0.72 USD at list price, on the
     owner's plan.
7. **CI.** The sandbox CI ran on 6c552d0: `Lint`, `Pester tests` and `CI
   result` passed.
8. **The app.** The owner opened the app with `Start-SfApp` during the run.
   For about 15 seconds the page showed "Not known. The app reads the
   snapshot." and nothing else, while it read GitHub (SF-APP-FIRST-LOAD-1).
   Then it showed the jobs.
9. **Clean up.** The task, the task file, the worker folder and the
   temporary module were deleted. No builder process was left. Nothing
   stays installed or scheduled on the PC.

**What is measured now of What it must prove:**

- One run starts one worker, and the job gets a pushed branch and the
  builder's end record: measured, for `claude-code-pc-builder`.
- With no `SF_PC_WORKER_ROOT`, the clone into the short worker folder works:
  measured again.
- What one run uses of the owner's plan: one builder run of 435 seconds
  reports 0.72 USD at list price.
- No window: not watched in this run. The fourth run measured it with the
  same start code.
- A second run while the worker runs, a run after a worker ended with no
  end record, `factory:stopped`, the Copilot CLI builder: not measured.
- Never a real target repository: held.

Job ticket 49 has the end record `finished` and the branch `factory/job-49`.
No pull request is open. No coordinator run has read the end record yet.
