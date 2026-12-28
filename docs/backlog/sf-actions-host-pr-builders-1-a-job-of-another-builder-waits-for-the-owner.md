# SF-ACTIONS-HOST-PR-BUILDERS-1: on the GitHub Actions host, the job of a PC builder waits for the owner to open its pull request

**OPEN.** Filed 2026-12-28 by SF-ACTIONS-HOST-PR-1. Kind: design and code.

> **Open board** | Open work | 159 | **SF-ACTIONS-HOST-PR-BUILDERS-1** | **On the GitHub Actions host, a job that a PC builder built waits for the owner after SHIP, because no part of the factory opens its pull request** |

## What it is

The Claude cloud builder opens the job's pull request after its push (design
section 14.5, Who opens the job's pull request). Another builder does not:

- a PC builder, Claude Code or GitHub Copilot CLI: its brief
  (`Get-SfPcWorkerBrief`) names no command that opens a pull request, and the
  builder definition then says to open none;
- a cloud builder whose task still has an older prompt;
- a cloud builder whose command failed or refused.

The coordinator on GitHub Actions opens none either. So the job waits for the
owner after SHIP, with the steps in the reason. The factory works with no
person at the PC (design section 7), so this wait is a stop for each such job.

On the cloud scheduled task host nothing changed: that coordinator opens the
pull request.

The Copilot cloud agent opens a draft pull request itself. SF-STEP-DRAFT-PR-1
holds the draft. That its branch and its text match what the coordinator reads
is not checked here.

## A way to look at first

The PC command (`Invoke-SfPcWorkerRun`) runs the worker and then knows the end
of it. The brief of a PC builder can name `Open-SfJobPullRequest`, or the PC
command can open the pull request itself after the end record. The first way
gives the worker a write that its token must have (SF-WORKER-ADMIN-TOKEN-1).

## What it must prove

- The decision, in design section 14.5: which part opens the pull request of a
  PC builder on the GitHub Actions host, and with whose access.
- A unit test: a PC builder's job on that host has one pull request before the
  review, and a second run opens no second one. The test stops the run before
  the POST and after it (CLAUDE.md hard rule 3).
- A job whose builder opened none still waits for the owner with the reason of
  today.
