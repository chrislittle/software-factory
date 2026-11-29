# SF-COORDINATOR-EVENTS-1: a pull request event steps only its own job, and the lock is claimed only when there is a step

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Open work | 77 | **SF-COORDINATOR-EVENTS-1** | **Above about 20 jobs, each pull request event steps every open job and some jobs are never reached** |

## What it is

The review traced the coordinator entry point on the open coordinator branch
(SF-COORDINATOR-1, `Invoke-SfCoordinatorRun.ps1`): any pull request event
steps every open job, lowest issue first, inside a run budget of 420 seconds
with a 10 second wait for each claim. The claim comes before the first read,
so a job that only waits still gets two lock comments.

- Map a pull request event to its job by the head branch `factory/job-<n>`
  (`Get-SfJobBranchName`), or by `Closes #<n>` in its text.
- Read the job first. Claim the lock only when the step table gives an
  action, then decide again after the claim.
- The sweep of the hourly run starts at a job that moves with the hour, so
  every job is reached in time.
- The review also counted the reads of one run: the lock issue is read 4
  times, all pages, and the settings file and the registry are each read
  twice. Read each once in a run. The growth of the lock issue is
  SF-LOCK-SIZE-1 (on the coordinator branch).

It needs SF-COORDINATOR-1 merged first.

## What it must prove

- A Pester test: a pull request from `factory/job-7` steps only job 7.
- A job that only waits gets no lock comment.
- 40 jobs with a budget of 10 steps: four runs reach all 40.
- The count of lock issue reads in one run is exactly 1, with a mutation.
- Each rule has its mutation check.
