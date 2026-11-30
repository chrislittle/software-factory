# SF-FIXED-LIMITS-1: some limits are fixed in code, so a target cannot tune them

**OPEN.** Filed 2026-11-30 from the app review of what the owner can set. Kind: design and code.

> **Open board** | Open work | 32 | **SF-FIXED-LIMITS-1** | **The review round limit and the coordinator's run limits are fixed in code, not settings** |

## What is wrong

These limits are numbers in code, not settings:

- the review round limit of 3 (`Get-SfNextStep.ps1` and the app's round
  text);
- the coordinator's run limits: claim wait 10 seconds, run budget 420
  seconds, stale after 1800 seconds, at most 5 steps (`CoordinatorJob.ps1`);
- the app's "quiet coordinator" time of 3600 seconds (`src/app/index.html`,
  `LIMITS`).

The coordinator limits follow measured limits of the host, so they may be
right to stay fixed. The round limit is a choice a target may want to make.

## What it must prove

- A design decision for each limit: a setting with a default, or fixed with
  the reason written in the design.
- For each limit that becomes a setting: the schema change, a test that the
  setting changes the behaviour, a mutation, and a row on the Settings screen.
