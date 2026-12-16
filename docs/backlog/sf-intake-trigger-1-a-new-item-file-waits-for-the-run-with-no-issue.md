# SF-INTAKE-TRIGGER-1: a new item file waits for the run with no issue, and no push starts it

**OPEN.** Filed 2026-12-16 by SF-INTAKE-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 39 | **SF-INTAKE-TRIGGER-1** | **A new item file gets its job ticket only after a finished CI run, the hourly run or a run started by hand** |

## What is wrong

SF-INTAKE-1 made intake part of the coordinator run with no issue (design
section 4, How intake makes a job ticket). On the GitHub Actions host,
that run comes from:

- a finished run of the target's CI workflow (`workflow_run`): its event
  gives the workflow no issue number, so the run has the issue `none`
  (design section 14.5; not verified, SF-INTAKE-SANDBOX-1);
- a dispatch with the issue `none`;
- the hourly backstop, which the bootstrap does not write by default
  (design section 14.5, No schedule by default).

So a new item file gets its job ticket after the next finished CI run of
the target. The review of SF-INTAKE-1 decided on 2026-12-16 that intake in
a `workflow_run` run is intended. The gap that is left: a push of an item
file to `main` that starts no CI run gets no job ticket until another CI
run finishes, or the owner starts the workflow by hand. Examples: a target
whose CI skips `docs/**`, or a push with a skip instruction for CI.

A `push` that changes `docs/backlog` on the default branch would be the
event. SF-INTAKE-1 did not add it: design section 14.5 and
`tests/unit/ActionsHost.Tests.ps1` say the workflow never starts on `push`,
and a `push` run takes the workflow file of the pushed branch, so a job
branch could change what runs. That is a security decision, not a build
detail.

The first end-to-end run (SF-FIRST-RUN-LIST-1) does not need this item:
its item file reaches `main` with a CI run on `main`, and that finished CI
run starts intake.

## What it must prove

- Design section 14.5 first: the event that starts intake on the GitHub
  Actions host when no CI run comes, and why it is safe. Candidates: a
  `push` with a `branches` filter on the default branch and a `paths`
  filter on `docs/backlog/*.md`, or the schedule on by default in a public
  target.
- A test of `Get-SfCoordinatorWorkflowText`: the event is in the text, and
  a run from any other branch does nothing.
- A sandbox run: a push of a new item file to `main` that starts no CI run
  makes its job ticket with no other action.
