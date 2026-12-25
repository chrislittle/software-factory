# SF-PC-DESKTOP-TASK-RUN-1: the Desktop task runs the PC command with nothing pressed

**OPEN.** Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: sandbox run, on the owner's PC, with the owner. SF-FLOWS-1 needs it.

> **Open board** | Stage 1: pieces | 105 | **SF-PC-DESKTOP-TASK-RUN-1** | **No local scheduled task of Claude Code Desktop has run the PC command yet, so a PC job with nothing pressed is not measured** |

**SF-PC-WORKER-FOLDERS-WINDOWS-1 comes first.** The PC command deletes the
folders of ended workers, and no real PC run has proven that delete.

## What it is

SF-WORKER-START-PC-1 built the PC command (`Invoke-SfPcWorkerRun`), its
fixed prompt (`src/SoftwareFactory/Templates/pc-worker-task.prompt.md`) and
the Your actions line of the bootstrap that gives the steps and the prompt
(design section 7, How the PC command works; section 13). It did not make
a Desktop task: only the owner makes one, in the Claude app on the PC.

The Desktop scheduled tasks page
(https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read
2026-12-05) does not say how long one run can go on, whether a process
that a run starts goes on after the run ends, or whether the app opens by
itself when the owner signs in. Each of these is not verified.

This item is a run in `factory-sandbox` with the owner. The owner follows
the Your actions line once. After that, the owner presses nothing.

## What it must prove

- The owner makes the task from the Your actions line alone. Record each
  step that the line does not say, and fix the line.
- The first run, from Run now, shows each permission prompt. Record each
  one, and that a later run shows none.
- A later run that nobody pressed runs the command, and its session shows
  the lines that the command printed.
- A job goes from Ready to a pushed branch on the PC, and the owner presses
  nothing from the start record to the end record.
- The worker that a run started still runs after the session of that run
  ends. If it does not, file the fix.
- The wait of one start record with the Hourly preset, and what one run
  uses of the owner's plan, against the spend limit (SF-SPEND-LIMIT-1).
- What a run does while the run before it still works (the page lists "the
  previous run was still in progress" as a reason for a skipped run).
- Whether the Claude app opens by itself when the owner signs in to the
  PC. If it does not, say what the owner sets once, with a source, and use
  nothing that only one operating system has.
- What a job does after a day with the PC off (design section 14.3), with
  SF-FLOWS-1.

## Measured before the Desktop task (2026-12-05, SF-PC-WORKER-SANDBOX-1)

No Desktop task was made. These facts come from the runs by hand in
SF-PC-WORKER-SANDBOX-1:

- The command of the fixed prompt fails as written on the owner's PC:
  `Import-Module SoftwareFactory` finds no module, because the module is in
  no folder of `PSModulePath`. The Your actions line asks for the module
  there, but no install puts it there yet: the module is not on the
  PowerShell Gallery (SF-GALLERY-PUBLISH-1), and a copy of the module
  folder alone cannot read the registry. The folder that
  `tools/Build-SfModulePackage.ps1` makes can (SF-MODULE-PACKAGE-1, done
  2026-12-24).
- The same command with the module imported by its full path from a copy
  of `src/` and `schemas/` ran, and printed its report lines.
- The `claude` command must be signed in before the first run. Signed out,
  the worker ends in seconds, and the job loses a round
  (SF-PC-TOOL-SIGNIN-1).
- One run that started a worker took 29 seconds. A run that only read took
  under 20 seconds.
