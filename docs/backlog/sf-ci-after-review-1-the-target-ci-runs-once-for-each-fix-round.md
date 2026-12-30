# SF-CI-AFTER-REVIEW-1: the CI of the target runs again in each fix round, also when the review sends the code back

**OPEN.** Filed 2026-12-30 by SF-FIRST-RUN-SANDBOX-1. Kind: design and code.

> **Open board** | Open work | 20 | **SF-CI-AFTER-REVIEW-1** | **On a target with a long CI, each fix round runs the full CI on code that the review then sends back** |

## What is wrong

The cloud builder opens the pull request when it ends its round (design section
14.5, Who opens the job's pull request). So the CI runs at once, before the
review. When the review says FIX FIRST, the builder pushes again and the CI runs
again. Reviewers change no code, so they start no CI.

Measured 2026-12-30 in the public sandbox (job ticket 11): CI passed on commit
ac25ccc5, and the review sent that commit back. The CI there takes about one
minute. The owner has projects with a CI of about 20 minutes and asked for
this.

## Options

1. **An option of the settings file: CI after the review.** The review and the
   security pass read the code first. The full CI runs one time, on the commit
   that they passed. The builder still runs the tests of its change itself. A
   failed CI then costs one more review.
2. **A small CI first, the full CI after the review.** The target gives the
   fast checks a workflow of their own.
3. **As today.** Good for a target with a short CI: the CI and the review run
   at the same time, so a job ends sooner.

Recommended: option 1 as a choice for each target, with today's order as the
default.

The proof stays the same in each option: the guard asks for `CI result` on the
exact commit (hard rule 12).

## Not verified

- How the coordinator starts the CI after the review. One way is a draft pull
  request and a CI that skips drafts. Another is a dispatch of the CI workflow
  on the job branch. GitHub's rules for a workflow that `GITHUB_TOKEN` starts
  must be read and measured first.
- If `CI result` of such a run counts on the head commit for the guard.
- SF-REVIEW-AFTER-CI-1 asks the opposite question (the review waits for the
  CI). Decide the two together.

## What it must prove

- With the option on, a job with one fix round runs the full CI one time.
- With the option on, no merge is possible with no `CI result` on the exact
  commit, with a mutation check.
- With the option off, nothing changes.
- A sandbox run of each choice, with the run ids and the minutes.
