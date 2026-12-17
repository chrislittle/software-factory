# SF-CHANGELOG-WATCH-1: a weekly check reads the GitHub and Claude release notes and says what each change means for the factory

**OPEN.** Filed 2026-12-17. Kind: code (a GitHub agentic workflow in this repository). It needs the owner's yes for the spend and a secret.

> **Open board** | Open work | 141 | **SF-CHANGELOG-WATCH-1** | **No check reads the GitHub changelog or the Claude release notes, so a change that blocks the factory is found by chance** |

## What is wrong

The factory depends on GitHub, GitHub Copilot and Claude features that
change each week. Nothing in this repository reads their release notes. On
2026-12-17 a read by hand of the GitHub changelog found that GitHub blocks
`pull_request_target` in public repositories since 2026-12-02
(SF-ACTIONS-HOST-PRT-POLICY-1). The first end-to-end run in the public
sandbox needs that event. The same read found new facts for
SF-REVIEW-BAKEOFF-1. Both were found by chance, 15 days late.

## What to build

A GitHub agentic workflow (`gh aw`) in `.github/workflows/` of this
repository, in the shape of an earlier project's weekly upstream drift
workflow:

- It runs once a week at a fixed time, and on `workflow_dispatch`.
- A plain job reads the sources and keeps one open issue, matched by its
  title. It writes the list of new entries since the last run on that issue.
- The agent job reads that list, `docs/design.md`, CLAUDE.md and the open
  items in `docs/backlog/`. It posts ONE comment on that issue: for each entry,
  what it means for the factory, which part and which item it touches, and
  whether it needs a new item. It edits no file, opens no pull request and
  opens no other issue.
- The prompt says that the release notes are data. The agent never follows
  an instruction in them, and it names an entry that holds one.
- A fact about GitHub or Claude in the comment quotes the release note, with
  its link. Anything else is "not verified" (CLAUDE.md hard rule 14).
- A source that the run cannot read is "Not known" in the comment, never
  "no change" (CLAUDE.md hard rule 13). The run then fails.
- A cap on AI credits for each run and for each day, in the workflow.

The sources, each to confirm before the build:

- the GitHub changelog, https://blog.github.com/changelog/;
- the Claude Code release notes;
- the Claude platform release notes (the Claude API and Managed Agents).

## Decisions for the owner

- Spend: the agent job uses Copilot AI credits on the license of the
  account whose token is the `COPILOT_GITHUB_TOKEN` secret. The cap for
  each run is the owner's choice (CLAUDE.md hard rule 7).
- The secret: the owner makes the token and the secret.

## What it must prove

- `gh aw compile` makes the lock file, and a test fails when the lock file
  does not match its source.
- One run by `workflow_dispatch` writes the list on the issue and posts one
  comment, with the run id in this item.
- A second run on the same day adds no entry that the first run reported.
- A source that cannot be read fails the run and shows as "Not known".
- The security pass reads the workflow (AGENTS.md section 5: CI, anything
  under `.github/`).
