# SF-REVIEWER-APP-1: the reviewer posts its verdict as its own GitHub App

**OPEN.** Filed 2026-11-29 by SF-VERDICT-SOURCE-1. Kind: probe, code and design.

> **Open board** | Waiting on the owner | 14 | **SF-REVIEWER-APP-1** | **The reviewer still posts as the owner's GitHub user: it waits for the owner's reviewer GitHub App** |

## What it is

Design section 5 (One identity for each role) recommends a reviewer GitHub
App of the owner for the reviewer and the security reviewer. The owner makes
the App, its key and the environment secret (docs/owner-actions.md, action
11). Nothing in the factory uses the App yet:

- The reviewer is a cloud scheduled task that posts as the owner. It needs a
  run that makes an installation token from the key and posts the verdict
  record with it. The candidate is a reviewer workflow on the default branch
  of the target, with the environment `factory-reviewer`, which runs the
  Claude Code GitHub Action with that token in `github_token`
  (https://code.claude.com/docs/en/github-actions.md, read 2026-11-29).
- The login of a comment made with a new App's installation token is not
  measured. The design writes it as `<slug>[bot]`, measured only for
  `github-actions[bot]`.
- That an environment limited to the default branch keeps its secret from a
  workflow that a builder pushes on a job branch is not verified (Managing
  environments for deployment, read 2026-11-29, does not say it).
- The bootstrap writes the owner's login through `claude` as the reviewer and
  the security reviewer, which works while the owner presses merge. With the
  App's name it can write `<slug>[bot]` through `<slug>` for both instead.

## What it must prove

- A sandbox probe: a comment made with the App's installation token has the
  login and the `performed_via_github_app` slug the design names, measured.
- A sandbox probe: a workflow pushed on a job branch that asks for the
  environment `factory-reviewer` does not get its secret, measured.
- A Pester test: the merge proof reads a verdict from the App's source as a
  `reviewer` record, and the guard allows it when the factory merges by
  itself; a mutation check.
- In the sandbox: the reviewer's verdict and an owner comment with the same
  words are both on one pull request, and only the reviewer's counts
  (SF-VERDICT-SOURCE-1, What it must prove).

Found again by SF-SECURITY-REVIEW-1 (SR-01), 2026-11-29: one GitHub account signs every proof, so a cloud worker can write a SHIP or CLEAN record that the guard trusts. The review ranks it High and a block on cut-over (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
