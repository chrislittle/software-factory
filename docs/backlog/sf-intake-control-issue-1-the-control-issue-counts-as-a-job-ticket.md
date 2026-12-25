# SF-INTAKE-CONTROL-ISSUE-1: intake and the builder count can take the control issue for a job ticket

**OPEN.** Filed 2026-12-24 by SF-CONTROL-ISSUE-JOBS-1. Kind: code.

> **Open board** | Open work | 146 | **SF-INTAKE-CONTROL-ISSUE-1** | **An item file that the text of the control issue names gets no job ticket, and nothing says so** |

## What is wrong

The control issue and the lock issue are never job tickets (design section
4, The control issue). SF-CONTROL-ISSUE-JOBS-1 traced each reader that takes
an issue with a `factory:` label for a job ticket. Two readers in the
coordinator do not leave the two issues out:

- **Intake** (`Get-SfIntakePathTicket`, through `Get-SfIntakeCandidates`).
  When the control issue has `factory:paused` and its text names one item
  file, intake takes it for the job ticket of that file. The answer is
  `has-ticket`, so the file gets no job ticket, and the run says nothing.
  Measured 2026-12-24: `Get-SfIntakeCandidates` with one such issue gave
  `has-ticket`. The text that the bootstrap writes names no item file, so
  this needs a person who writes a path into the issue.
- **The count of running builders** (`Get-SfRunningBuilderCount`). An issue
  at `factory:building` with a `worker:` label counts as a running job. The
  factory never writes these labels on the two issues, so this needs a
  person too. The count is then one too high, and a builder can wait.

SF-CONTROL-ISSUE-JOBS-1 did not change them: other branches change the
coordinator files at the same time, and no write of the factory reaches
either case.

## What it must prove

- A Pester test: with the control issue at `factory:paused` and an item path
  in its text, intake makes the job ticket of that item file. The same test
  for the lock issue.
- A Pester test: the count of running builders leaves out the two issues,
  and still counts each real job.
- Both use the `SkipIssues` of the run (`Invoke-SfCoordinatorRun`).
- A mutation check for each: the filter removed, and its test fails.
