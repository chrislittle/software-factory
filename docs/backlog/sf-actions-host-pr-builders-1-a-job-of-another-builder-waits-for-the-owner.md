# SF-ACTIONS-HOST-PR-BUILDERS-1: on the GitHub Actions host, the job of a PC builder waits for the owner to open its pull request

**DONE 2026-12-31.** PR: feat/sf-ci-after-review-1-the-pull-request-opens-after-the-review. Filed 2026-12-28 by SF-ACTIONS-HOST-PR-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ACTIONS-HOST-PR-BUILDERS-1** | 2026-12-31. **The session of the last reviewer opens the pull request, whatever builder pushed the branch** |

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

## Done (2026-12-31)

Answered by SF-CI-AFTER-REVIEW-1 (design section 14.5, Who opens the job's pull
request). No builder opens the pull request any more. The session of the last
reviewer opens it after the review, with its own access. The command never asks
which builder pushed. So "one pull request before the review" of this item is
now "one pull request after the review".

- Tests: `tests/unit/JobPullRequest.Tests.ps1` holds one pull request, a second
  run that opens none, and the stops before and after each write.
- A job with no pull request after 15 minutes still waits for the owner with
  the reason of before (`tests/unit/Coordinator.Tests.ps1`).
- Left: SF-PR-OPEN-RECOVERY-1.
