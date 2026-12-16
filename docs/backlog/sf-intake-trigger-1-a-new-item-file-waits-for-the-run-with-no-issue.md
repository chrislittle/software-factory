# SF-INTAKE-TRIGGER-1: a new item file waits for the run with no issue, and no push starts it

**OPEN.** Filed 2026-12-16 by SF-INTAKE-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 39 | **SF-INTAKE-TRIGGER-1** | **A new item file gets its job ticket only in the hourly run or a run started by hand** |

## What is wrong

SF-INTAKE-1 made intake part of the coordinator run with no issue (design
section 4, How intake makes a job ticket). On the GitHub Actions host, that
run comes from the hourly backstop or from a dispatch with the issue
`none`. The bootstrap writes the coordinator workflow with no schedule by
default (design section 14.5, No schedule by default). So on that host,
with no schedule, a new item file gets no job ticket until the owner runs
the coordinator workflow by hand.

A `push` that changes `docs/backlog` on the default branch would be the
event. SF-INTAKE-1 did not add it: design section 14.5 and
`tests/unit/ActionsHost.Tests.ps1` say the workflow never starts on `push`,
and a `push` run takes the workflow file of the pushed branch, so a job
branch could change what runs. That is a security decision, not a build
detail.

For the first end-to-end run (SF-FIRST-RUN-LIST-1), the sandbox can turn
the schedule on, or the owner can start the workflow by hand.

## What it must prove

- Design section 14.5 first: the event that starts intake on the GitHub
  Actions host, and why it is safe. Candidates: a `push` with a
  `branches` filter on the default branch and a `paths` filter on
  `docs/backlog/*.md`, or the schedule on by default in a public target.
- A test of `Get-SfCoordinatorWorkflowText`: the event is in the text, and
  a run from any other branch does nothing.
- A sandbox run: a push of a new item file to `main` makes its job ticket
  with no other action.
