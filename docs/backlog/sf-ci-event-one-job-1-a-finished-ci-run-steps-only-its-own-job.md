# SF-CI-EVENT-ONE-JOB-1: a finished CI run steps only the job of its own pull request

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 14). Kind: code.

> **Open board** | Open work | 120 | **SF-CI-EVENT-ONE-JOB-1** | **Each finished CI run steps every job, not only the job of its pull request** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 14) found
that each finished CI run makes the coordinator step every job (`main` at
c2fc9f2). Only the job of that run's pull request can change. Each other
read uses the GitHub request allowance and the run's time for nothing.

## What to do

- When the event is a finished CI run, find the job of the run's pull
  request and step only that job.
- If the job cannot be found, step every job, as today, so nothing is lost.

## What it must prove

- A unit test: a finished CI run of one pull request steps only that job.
- A unit test: a finished CI run with no job found steps every job.
- A mutation check: step every job on each CI event; the first test fails.
