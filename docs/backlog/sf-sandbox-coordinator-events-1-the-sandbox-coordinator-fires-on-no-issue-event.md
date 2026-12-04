# SF-SANDBOX-COORDINATOR-EVENTS-1: the coordinator task of factory-sandbox starts no run on an issue event

**OPEN.** Filed 2026-12-04 by SF-WORKER-START-CLOUD-1. Kind: probe and setup.

> **Open board** | Stage 1: pieces | 51 | **SF-SANDBOX-COORDINATOR-EVENTS-1** | **A new job ticket in factory-sandbox started no coordinator run, so a job moves only when a run is started by hand** |

## What is wrong

Design section 3 says that GitHub events start the coordinator, with the
hourly schedule as the backstop. On 2026-12-04, job ticket 46 in
factory-sandbox was opened with `factory:ready` and `size:S` while the
coordinator task was switched on. No coordinator run started in 15
minutes. The task's last runs were on 2026-11-29. A run started by hand
moved the job.

Not known: whether the task has a GitHub trigger at all. The
remote-trigger tool can attach a trigger, but it cannot list or remove one;
the page of the task on claude.ai shows them. The task also has no
schedule, so the hourly backstop does not run either.

## What to build

- Read the coordinator task's triggers on its claude.ai page, or attach
  the events that `src/routines/README.md` names: the issue events and the
  pull request events of the target, and the hourly schedule `41 * * * *`.
- Then measure: a new job ticket with `factory:ready` starts one
  coordinator run, and the run moves the job.
- If a trigger can be attached only by the owner on the claude.ai page,
  write the steps for the owner in plain words, and tell the owner in the
  conversation.

## What it must prove

- A new job ticket starts a coordinator run within a few minutes, with no
  run started by hand.
- The hourly schedule starts a run with the issue `none`.
- `src/routines/README.md` says how to check that a task has its triggers.
