# SF-REVIEW-COMMANDS-ENTRY-1: the catalogue has entries for Claude Code's own /code-review and /security-review on the PC

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: work types. After SF-REVIEW-COMMANDS-PROBE-1.

> **Open board** | Open work | 113 | **SF-REVIEW-COMMANDS-ENTRY-1** | **An owner cannot choose Claude Code's own /code-review or /security-review as a reviewer, because the catalogue has no entry for them** |

## What it is

Design section 3a (New Claude features and the roles) decided on
2026-12-04 that `/code-review` fits the reviewer role on the PC, and that
`/security-review` can fit the security reviewer role on the PC. Both are
to prove.

`/code-review` is a command of Claude Code with built-in instructions. A
non-interactive `claude -p` run waits for the review and gives the findings
in its answer. It works on any plan and counts toward the plan's usage
(https://code.claude.com/docs/en/code-review-local, read 2026-12-04).
`/security-review` reads the diff of the current branch for security
defects (https://code.claude.com/docs/en/commands, read 2026-12-04).
Whether a `claude -p` run starts `/security-review` is not stated.

The catalogue's Claude reviewer and Claude security reviewer run the
target's own agents. These two commands are a second choice with the same
product and place. Their GitHub Copilot matches are the Copilot CLI
reviewer and the Copilot CLI security reviewer.

Each command gives findings, not the record line that the guard reads
(design section 5). So the work type's script writes the record for the
exact commit, by a fixed rule.

## What it must prove

- SF-REVIEW-COMMANDS-PROBE-1 passed for each command that gets an entry. A
  command whose probe failed or is Not known gets no entry, and the design
  says why.
- One catalogue entry for each such command, role reviewer or security
  reviewer, place `pc`, to prove, off. Samples and the contract tests pass.
- The schema version: look at `schemaVersion` in the other open branches
  before you take one.
- The start script runs the command with `claude -p` at a fixed effort
  level, and never with `--fix` or `--comment`. The call lives in the
  boundary folder (CLAUDE.md hard rule 2), and the tests mock it.
- A pure function maps the answer to SHIP, FIX FIRST or Not known. An
  answer that does not parse, an empty answer and a run that failed are
  each Not known, never SHIP. Each case has a test and a mutation check.
- The record names the head commit that the script checked out before the
  review, and the script refuses when the head moved during the review.
- Design sections 3a and 7 name each entry.
