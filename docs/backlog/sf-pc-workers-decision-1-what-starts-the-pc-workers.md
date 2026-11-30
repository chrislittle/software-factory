# SF-PC-WORKERS-DECISION-1: the owner decides what keeps running on the PC to start the PC workers

**DECIDED.** Decided 2026-11-30 by the owner: the PC is not a default place. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: owner decision.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKERS-DECISION-1** | 2026-11-30. **The owner decided: the PC is not a default place, and no PC work type is on by default** |

## What it is

Design section 7 (How a worker starts). The coordinator writes a start
record on GitHub. A coordinator in the cloud cannot run a script on the PC.
So a part on the PC must read the start records and run the start script of
each PC work type. Today nothing does. When this item was filed, the Claude
Code builder, the Claude reviewer and the Claude security reviewer ran on
the PC in the bootstrap's catalogue, so a job needed this part to pass
Building or Review. The decision below takes that need away.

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

## Decided (2026-11-30)

The owner's goal is a factory that runs with nothing pressed by hand and
with the PC not needed. So:

- The PC is not a default place. The bootstrap's catalogue sets no `pc`
  work type on by default. The Claude builder and the Claude reviewers
  default to `anthropic-cloud` (SF-NO-PC-DEFAULT-1 changes the catalogue).
- `pc` stays a place that an owner can set on. Choice A, a command of the
  factory module in a PowerShell window, serves only that case
  (SF-WORKER-START-PC-1). Choices B, C and D are not taken.
- The end to end run of SF-FLOWS-1 does not need a PC work type.

`docs/design.md` design rule 2, section 7 (How a worker starts) and section
12 hold the decision with its date.
