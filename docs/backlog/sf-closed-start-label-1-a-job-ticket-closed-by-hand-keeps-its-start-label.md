# SF-CLOSED-START-LABEL-1: a job ticket that a person closes by hand can keep its start label

**DONE 2026-12-31.** PR: feat/sf-ready-to-merge-1-the-job-says-ready-to-merge. Filed 2026-12-30 by SF-CLOUD-WORKER-NOISE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CLOSED-START-LABEL-1** | 2026-12-31. **The start labels and `ready-to-merge` come off a job ticket that closed** |

## What it is

The coordinator steps only open job tickets. When a person closes a job ticket
between the start label and the claim of the worker, no run removes the label
(design section 7, When the start label comes off). Each label that somebody
adds to the closed ticket later starts one cloud session. That session finds
no open job ticket and does nothing. So the cost is one session for each such
label, and no job moves wrong.

What to build: the coordinator run of the event `closed` removes the start
labels of that job ticket, and does nothing else for it.

## What it must prove

- A Pester test: the run of a closed job ticket removes its start labels and
  makes no other write to the ticket.
- A Pester test: a closed issue that is not a job ticket gets no write.
- A kill-resume test at the removal, and a mutation check for each rule.

## Done (2026-12-31)

Built with SF-READY-TO-MERGE-1, because its review found the same gap for the
label `ready-to-merge`.

- The run of an event of a closed job ticket removes its start labels and
  `ready-to-merge`, and changes nothing else (`ClosedJob.ps1`; design section 7,
  The event of a closed job ticket). It takes the lock and reads the job ticket
  again after the claim, as for each other label write.
- A closed issue with no `factory:` label, the control issue and the lock issue
  get no write.
- If GitHub sends no event, the label stays until the next event of that job
  ticket. It moves nothing.

Tests: the Context "the job ticket is closed" in `Coordinator.Tests.ps1`, with a
stop before each write. Mutation checks: in SF-READY-TO-MERGE-1, the fix round.

Not measured: that the cloud host gets the event `closed`. The workflow of the
GitHub Actions host names it.
