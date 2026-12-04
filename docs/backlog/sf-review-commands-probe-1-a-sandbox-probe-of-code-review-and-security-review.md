# SF-REVIEW-COMMANDS-PROBE-1: a sandbox probe compares /code-review and /security-review with the Claude reviewers

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: probe, in the sandbox only.

> **Open board** | Open work | 112 | **SF-REVIEW-COMMANDS-PROBE-1** | **Nobody has measured whether Claude Code's own /code-review and /security-review find what the factory's Claude reviewers find** |

## What it is

Design section 3a (New Claude features and the roles) decided on
2026-12-04 that `/code-review` fits the reviewer role on the PC, and that
`/security-review` can fit the security reviewer role. Each fact comes from
Claude's pages, read 2026-12-04
(https://code.claude.com/docs/en/code-review-local,
https://code.claude.com/docs/en/commands). No sandbox run measured them.

Not verified today:

- whether a `claude -p` run starts `/security-review`;
- the form of the answer of a `claude -p` run with JSON output;
- whether either command finds what the target's reviewer agents find. The
  commands follow `CLAUDE.md` only. They do not read the target's reviewer
  agent or its review skills.

The probe is part of the review bake-off (design section 10). It runs on
the PC against `factory-sandbox` only, and uses the owner's plan usage.

## What it must prove

- Probe 1, the start. Run each command with `claude -p` on a sandbox
  branch. Record whether it started with nothing pressed, every prompt that
  appeared, the exit code and the time.
- Probe 2, the answer. Record the form of the answer with text output and
  with JSON output, and how "no findings" differs from a run that failed.
- Probe 3, the findings. On the bake-off branches (past branches with known
  findings, and branches with defects put in on purpose), list what each
  command found and what the Claude reviewer and the Claude security
  reviewer found. Use one effort level, and name it.
- Probe 4, no write. Record that a run with no `--comment` and no `--fix`
  changed no file and wrote nothing on GitHub.
- For each probe and each command: passed, failed or Not known, with the
  branch and the time. A probe that could not run is Not known, never a
  fail.
- The results in `docs/design.md` section 3a and section 10, with the date.
  SF-REVIEW-COMMANDS-ENTRY-1 builds an entry only for a command that
  passed.
