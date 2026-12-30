# SF-ACTIONS-HOST-EVENTS-1: a finished CI run and the schedule start the coordinator workflow

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-HOST-1. Kind: probe.

> **Open board** | Stage 1: pieces | 16 | **SF-ACTIONS-HOST-EVENTS-1** | **Only an issue label and an issue comment are measured to start the GitHub Actions coordinator** |

## What it is

SF-ACTIONS-HOST-1 measured probe 1 of design section 14.5 for two events
only: an issue label and an issue comment. Its probe copy of the workflow
left out `workflow_run`, `pull_request_target` and `schedule`, because each
of them stepped every open job ticket, and other probe jobs in
`factory-sandbox` had to stay as they were. The template had all three.
SF-ACTIONS-HOST-PRT-POLICY-1 took `pull_request_target` out on 2026-12-30, so
this item measures the other two.
Since SF-COORDINATOR-EVENTS-1, a `pull_request_target` run steps only the
job its pull request names; `workflow_run` and `schedule` give no issue, so
they still step every open job ticket.

What is not measured:

- a finished run of the target's CI workflow starts the coordinator
  workflow from the default branch (`workflow_run`);
- the hourly schedule starts it, and how late a scheduled run can start;
- a pull request that the coordinator workflow opens with `GITHUB_TOKEN`
  waits for an approval (design section 14.5).

Run it in a sandbox where every open job ticket may move, and keep the
schedule on only for the probe. Record the minutes.

## What it must prove

- One run for each of the two events, each on the default branch at its
  newest commit, with the run ids in the design.
- A finished CI run of a branch that changed the workflow file runs the
  default branch's file, not the branch's.
