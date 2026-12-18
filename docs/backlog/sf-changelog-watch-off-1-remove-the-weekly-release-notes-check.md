# SF-CHANGELOG-WATCH-OFF-1: remove the weekly release notes check

**DONE 2026-12-18.** PR: chore/sf-changelog-watch-off-1-remove-the-weekly-check. Filed 2026-12-18 by the owner's decision. Kind: removal.

> **Open board** | Closed since this list was last checked | 1 | **SF-CHANGELOG-WATCH-OFF-1** | 2026-12-18. **The weekly release notes check is removed: its workflow, its tools and its tests** |

## What was wrong

SF-CHANGELOG-WATCH-1 added a weekly GitHub agentic workflow. It read the
GitHub changelog, the Claude Code releases and the Claude platform release
notes. An AI agent then said what each entry meant for the factory.

Its first run (SF-CHANGELOG-WATCH-RUN-1) read 97 entries and named 16. A
session checked the 16 against the release pages and the code:

- The facts were true. One version number was wrong: the retry of
  scheduled task runs is in Claude Code v2.1.345, not v2.1.341.
- The agent sorted the entries. It did not find out whether a change
  stops a part. Most rows said "not verified" or "probe".
- One entry can stop a part: Claude Code v2.1.347 asks for permission
  for read-only Bash commands with shell syntax in the Claude Code GitHub
  Action. The first sandbox run of that builder will show it. This branch adds it
  to SF-ACTION-BUILDER-1, with its source.

The factory runs no real job yet, so a sandbox run finds such a change
too. Each comment needs a session to check it. The owner decided on
2026-12-18 to remove the check, and not to keep it off in the repository.

## Done (2026-12-18)

Removed:

- `.github/workflows/changelog-watch.md`, its lock file
  `changelog-watch.lock.yml` and `.github/aw/actions-lock.json`.
- `tools/Get-SfReleaseNotes.ps1`, `tools/_SfReleaseNotes.ps1` and
  `tools/Update-SfAgenticWorkflows.ps1`. The last one compiled agentic
  workflows, and the check was the only one.
- `tests/unit/ChangelogWatch.Tests.ps1`, `tests/unit/_AgenticWorkflow.ps1`
  and `tests/fixtures/release-notes/`.
- The row for agentic workflow files in the generated files table of
  CLAUDE.md, and the lock file line in `.gitattributes`.

Changed:

- `docs/design.md` section 14.10 records the decision. Section 15 keeps a
  short note on what the check did, and the outer loop no longer names it.
- SF-CHANGELOG-WATCH-RUN-1 and SF-CHANGELOG-WATCH-SHELL-1 are closed as
  DECIDED, with the proofs that were not made.
- The open question of SHELL-1 also holds for the Copilot CLI builder on
  the PC: can a chained command get past its deny rule for `curl`? That
  question moved to SF-PC-COPILOT-DENIALS-1, which stays open.
- SF-BUILDER-IDEAS-AGENSH-1 no longer points at design section 15 for a
  credit cap.

Review: sf-reviewer said FIX FIRST with three findings, each fixed in this
branch. The SHELL-1 gap for the PC builder moved to SF-PC-COPILOT-DENIALS-1.
The v2.1.347 change went into SF-ACTION-BUILDER-1. The line on issue 148
now says what happens at merge.

Git history keeps every removed file. No test was added: the change only
removes code, and the full suite runs without the removed tests.

Not in the repository, for the owner:

- The repository secret `COPILOT_GITHUB_TOKEN` and the fine-grained token
  behind it are not used now. The owner can delete both.
- The session closes issue 148 ("Release notes: what changed for the
  factory") when this pull request merges.
