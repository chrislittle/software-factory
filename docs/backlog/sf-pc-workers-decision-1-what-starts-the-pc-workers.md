# SF-PC-WORKERS-DECISION-1: the owner decides what keeps running on the PC to start the PC workers

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: owner decision.

> **Open board** | Waiting on the owner | 20 | **SF-PC-WORKERS-DECISION-1** | **Nothing on the PC starts a PC builder or a PC reviewer, and what keeps running there is the owner's choice** |

## What it is

Design section 7 (How a worker starts). The coordinator writes a start
record on GitHub. A coordinator in the cloud cannot run a script on the PC.
So a part on the PC must read the start records and run the start script of
each PC work type. Today nothing does. The Claude Code builder, the Claude
reviewer and the Claude security reviewer run on the PC in the bootstrap's
catalogue, so no job passes Building or Review without this part.

The owner rejected a script on the PC with Windows Task Scheduler as the
coordinator ("the PC must not be needed", design section 5). This part is
not the coordinator: it starts only the workers that run on the PC.

## The choices

| Choice | What the owner does | What it costs |
|---|---|---|
| A (recommended): a command of the factory module in a PowerShell window, with a time limit, as `Start-SfApp` | Start the command when PC workers must run. | Nothing is installed and nothing is always on. PC jobs wait while the window is closed. |
| B: a Windows Task Scheduler task at sign-in that runs the same command | Approve one task. | A process that is always on. The owner rejected Task Scheduler for the coordinator. |
| C: a local scheduled task of Claude Code Desktop | Make one task in the app. | It runs only "while the app is open and your computer is awake", and its forms take one run an hour at most (https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read 2026-11-30). A model reads the start records, not tested code. |
| D: a self-hosted GitHub Actions runner on the PC | Install the runner. | GitHub says self-hosted runners "should almost never be used for public repositories" (https://docs.github.com/en/actions/reference/security/secure-use, read 2026-11-30). Design rule 3 keeps the target's own runners for CI. |

**Recommendation: A.** It is the smallest part, the owner sees it run, and
B can run the same command later with no new code.

## What it must prove

- The owner's answer is in `docs/design.md` section 12 and section 7, with
  the date.
- SF-WORKER-START-PC-1 builds the choice.
