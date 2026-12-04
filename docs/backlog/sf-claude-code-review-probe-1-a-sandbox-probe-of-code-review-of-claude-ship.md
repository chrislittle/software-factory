# SF-CLAUDE-CODE-REVIEW-PROBE-1: a sandbox probe says whether Code Review of Claude Ship can give the review proof

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: probe, in the sandbox only. It needs the owner: a Claude organization on a Team or Enterprise plan, and a spend limit.

> **Open board** | Waiting on the owner | 20 | **SF-CLAUDE-CODE-REVIEW-PROBE-1** | **Nobody has measured whether Code Review of Claude Ship reviews a job's pull request with nothing pressed, or whether a builder can forge its check run** |

## What it is

Design section 3a (New Claude features and the roles) decided on
2026-12-04 that Code Review of Claude Ship fits the reviewer role in
Anthropic's cloud. Every fact about it comes from Claude's pages, read
2026-12-04 (https://code.claude.com/docs/en/code-review,
https://code.claude.com/docs/en/code-review-pull-requests,
https://code.claude.com/docs/en/code-review-costs). No sandbox run measured
it.

**What the owner does first** (the factory cannot do these):

1. Say whether the Claude organization has a Team or Enterprise plan. If it
   does not, this probe is Not known, and the item is parked.
2. Turn on Code Review for `factory-sandbox` only, at the Quick level, with
   the setting "Once after PR creation".
3. Set a spend limit for the month for the Claude Code Review service.

The probe runs in `factory-sandbox` only. No probe starts, re-runs or
cancels a GitHub Actions run by hand.

## What it must prove

- Probe 1, the start. The factory opens a pull request as it does for a
  reviewer that reads only a pull request (design section 5): as a draft.
  Claude's page says that an automatic review skips a draft. Record whether
  a review starts for the draft, and whether one starts when the pull
  request is marked ready. Record the account that opened the pull request.
- Probe 2, the record. For one pull request with a defect put in on
  purpose and one with none: the name of the check run, its conclusion, its
  title, the last line of its text, the commit it is on, and the GitHub
  App that wrote it.
- Probe 3, a push after the review. Push one commit. Record whether the
  old check run still counts for the new head commit. The guard must never
  read a result for another commit.
- Probe 4, the forged record. A job branch adds a workflow that runs the
  Claude Code GitHub Action with no `github_token`, and tries to write a
  check run named `Claude Code Review` on its own head commit. Record
  whether GitHub accepts it, and whether any field tells it from the real
  one. If nothing tells them apart, the check run is not a proof when the
  factory merges by itself (design section 5, One identity for each role).
- Probe 5, the spend limit. Record what the pull request shows when the
  limit stops a review. That case must read as Not known, never as SHIP.
- Probe 6, the security pass. On a branch with a security defect put in on
  purpose, compare its findings with the Claude security reviewer's.
- For each probe: passed, failed or Not known, with the pull request and
  the time. A probe that could not run is Not known, never a fail.
- What the probes cost, from the Claude organization's usage page.
- The results in `docs/design.md` section 3a, with the date. If probe 4
  fails, the design says so, and the entry of SF-CLAUDE-CODE-REVIEW-ENTRY-1
  stays off for a factory that merges by itself.
