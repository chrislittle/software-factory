# SF-ACTIONS-SPEND-1: the settings file has no spend limit for GitHub Actions minutes

**OPEN.** Filed 2026-11-29 by the review of SF-ACTIONS-BOOTSTRAP-1. Kind: schema and code.

> **Open board** | Stage 1: pieces | 45 | **SF-ACTIONS-SPEND-1** | **The CI and the GitHub Actions coordinator use GitHub Actions minutes, and no spend limit in the settings file covers them** |

## What is wrong

CLAUDE.md hard rule 7: a limited allowance is used only within the limits
the owner set in the settings file. The settings file has spend limits for
Azure, the Claude API, paid reviews, routine runs and paid tests
(`spendLimits`, schema `target-settings`). It has none for GitHub Actions
minutes. The CI workflow uses them on each pull request and each push to
`main`, and the GitHub Actions coordinator uses them on each GitHub event,
and on each hourly run when the owner adds the backstop.

On a private repository the minutes count against the minutes the GitHub
plan includes; GitHub Free includes $12 of use each month
(https://docs.github.com/en/billing/concepts/product-billing/github-actions,
read 2026-11-29). SF-ACTIONS-BOOTSTRAP-1 writes the coordinator workflow
with no schedule, and Your actions says that the spend limits do not cover
these minutes. That is a sentence, not a limit.

## What it must prove

- A spend limit field for GitHub Actions minutes in `target-settings`, with
  the `schemaVersion` bump, a sample, an entry in `docs/schema-changes.md`
  and a test.
- The design says what the factory does when the limit is reached (for
  example: the coordinator workflow does nothing and the job waits for the
  owner), and what it reads to know the use (a GitHub source with its
  date, or Not known).
- Pester tests of that rule, each with a mutation check.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 8 (should fix): the design keeps two coordinator hosts equal, and neither is proven. The cloud scheduled task waits for the hourly run at three hand-offs; its lock rests on two facts nobody verified (`CoordinatorLock.ps1:18-21`). The review advises to prove the GitHub Actions host first and park the other. A private target must not use included minutes (design line 3590), but the template fixes `ubuntu-latest`. The decision is SF-COORDINATOR-HOST-CHOICE-1.
