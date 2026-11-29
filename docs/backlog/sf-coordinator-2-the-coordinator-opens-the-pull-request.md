# SF-COORDINATOR-2: the coordinator opens the job's pull request when the review says SHIP

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code.

> **Open board** | Stage 1: pieces | 32 | **SF-COORDINATOR-2** | **When the review says SHIP, no code opens the pull request yet: the job waits for the owner** |

## What it is

Design section 5, the step table: at Review with the verdict SHIP, the
coordinator opens the pull request (or marks the draft ready) and the job
goes to CI. SF-COORDINATOR-1 built the run, and the step table gives the
action `open-pull-request`. The run has no write for it yet: the step stops
with "The coordinator could not open the pull request. The step stopped.",
and the job waits for the owner.

This item builds the write in `src/SoftwareFactory/Private/external/`
(CLAUDE.md hard rule 2): a pull request from the job's branch
`factory/job-<issue>` (design section 4) to the default branch, with
`Closes #<issue>` in its text. A pull request that already exists for the
branch is not opened a second time (hard rule 3).

## What it must prove

- A Pester test with the boundary mocked: the action opens one pull request
  from `factory/job-<issue>` with `Closes #<issue>`.
- A kill-resume test: a run stopped after the pull request was opened and
  before the status write opens no second pull request.
- A pull request read that fails is Not known, and no pull request opens.
- In `factory-sandbox`: a job whose review said SHIP gets its pull request
  from a routine run (the proxy may refuse the write: the probe says).
