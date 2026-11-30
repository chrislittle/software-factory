# SF-PC-WORKERS-DECISION-1: what starts the PC workers, with nothing pressed by the owner

**DECIDED.** Decided 2026-11-30 by the maintainer, not by the owner: a local scheduled task of Claude Code Desktop. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Corrected 2026-11-30 by SF-PC-CHOICE-1. Kind: technical decision, inside the owner's limits.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKERS-DECISION-1** | 2026-11-30. **Decided by the maintainer: one local scheduled task of Claude Code Desktop runs the module command that starts the PC workers** |

## What it is

Design section 7 (How a worker starts). The coordinator writes a start
record on GitHub. A coordinator in the cloud cannot run a script on the PC.
So a part on the PC must read the start records and run the start script of
each PC work type. Today nothing does. The Claude Code builder, the GitHub
Copilot CLI builder, the Claude reviewer and the Claude security reviewer
run on the PC in the bootstrap's catalogue, so a job of these work types
needs this part to pass Building or Review.

## What the owner said (2026-11-30)

- "the goal is total automation so why would I press something"
- "local coding is fine. its a choice"
- "make sure you are using AI based tasks. that's all. no windows task
  scheduler junk"
- "as this could be on a mac for example"

The owner also leaves the technical design to the maintainer. So the
owner's limits are:

- The owner presses nothing to start a worker.
- A work type on the PC is a valid choice. The bootstrap's catalogue keeps
  its PC work types.
- A part that starts on a schedule is a scheduled task of Claude. Nothing
  uses Windows Task Scheduler.
- The PC is the owner's computer, with Windows or macOS.

## The correction (SF-PC-CHOICE-1)

SF-WORKTYPE-SCRIPTS-1 recorded this item as "the PC is not a default
place". That was a wrong reading of the first quote. The owner did not take
the PC work types out of the catalogue. SF-NO-PC-DEFAULT-1, which that
reading filed, is withdrawn.

## The choices

| Choice | What the owner does | Result |
|---|---|---|
| A: a command of the factory module in a PowerShell window that the owner starts | Start the command each time PC workers must run. | Not taken: the owner presses something each time. |
| B: a Windows Task Scheduler task at sign-in that runs the same command | Approve one task. | Rejected by the owner: "no windows task scheduler junk". It also exists on Windows only. |
| C: a local scheduled task of Claude Code Desktop, whose fixed prompt runs the module command | Make one task in the Claude app, once. | **Decided.** |
| D: a self-hosted GitHub Actions runner on the PC | Install the runner. | Rejected by the owner: "make sure you are using AI based tasks. that's all." GitHub also says self-hosted runners "should almost never be used for public repositories" (https://docs.github.com/en/actions/reference/security/secure-use, read 2026-11-30). |

## Decided (2026-11-30, by the maintainer)

This is a technical decision of the maintainer. It is not an owner
decision, and the owner can reverse it.

- One local scheduled task of Claude Code Desktop starts the PC workers.
- Its prompt is fixed and holds no job details. It tells Claude to run one
  command of the factory module and to report what the command printed.
- The command is tested code. It reads the start records and runs the
  start, status and stop scripts. The model decides nothing about a job.
- The bootstrap gives the exact prompt in Your actions. The owner makes the
  task once in the Claude app. After that, the owner presses nothing.
- The command and the task use nothing that only Windows or only macOS
  has. The command runs under PowerShell 7 (`pwsh`).
- The same command makes the call that starts the Copilot cloud agent, with
  `gh` as the owner (SF-COPILOT-AGENT-START-DECISION-1).

What the Desktop scheduled tasks page says
(https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read
2026-11-30):

- A local task "only fires while the app is open and your computer is
  awake". A run that the computer sleeps through is skipped. When the app
  starts or the computer wakes, Desktop starts "exactly one catch-up run for
  the most recently missed time".
- The shortest interval is "1 minute when Claude sets it, 1 hour in the
  forms". An earlier text of this item said only "one run an hour at most".
  That is the limit of the forms, not of a task that Claude sets.
- A run can stop at a permission prompt. The owner answers "always allow"
  at the first run, once.
- The page names no operating system. That a local scheduled task runs on
  macOS is not measured (SF-WORKER-START-PC-MAC-1).
- The page does not say that the app opens by itself when the owner signs
  in to the computer. Not verified (SF-WORKER-START-PC-1).

What it means for a PC job: with an hourly task from the form, a start
record waits up to one hour, plus a delay of a few minutes. With a shorter
interval that Claude set, the wait is that interval. While the app is
closed, or the PC sleeps or is off, PC jobs wait.

**Why this is not the PC coordinator that design section 5 rejects.** The
owner rejected a script on the PC as coordinator: "the PC must not be
needed". This task is not a coordinator. It moves no job, writes no label
and merges nothing. It runs only the scripts of the PC work types, for
start records that the coordinator wrote. The coordinator stays in the
cloud, and the factory runs without this task: cloud jobs still start,
finish and merge.

## What it must prove

- The decision is in `docs/design.md` design rule 2, section 7 (How a
  worker starts) and section 12, with the date and the owner's quotes. Done
  by SF-PC-CHOICE-1.
- SF-WORKER-START-PC-1 builds the choice. SF-FLOWS-1 needs it.
- SF-WORKER-START-PC-MAC-1 runs it once on macOS.
