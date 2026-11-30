# SF-REVIEWER-RULES-FROM-MAIN-1: a reviewer reads its rules from the branch it reviews, so the builder can change them

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-03, part 2). Kind: design and code.

> **Open board** | Stage 1: pieces | 48 | **SF-REVIEWER-RULES-FROM-MAIN-1** | **A reviewer obeys the rule files of the branch it reviews, so a builder can write the reviewer's rules** |

## What it is

The reviewer and the security reviewer work on the job branch. Their
templates (`src/SoftwareFactory/Templates/bootstrap/agents/reviewer.md`,
`security-reviewer.md`) tell them to read the repository's own rules:
`CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md`. Nothing says from which commit.
The job branch can change those files, `.claude/agents/`, `.claude/skills/`
and `.claude/settings.json`. The review says that Claude Code loads
`CLAUDE.md` of its working folder as instructions. This item reads Claude
Code's documentation for that fact, with the date, before the design change.

So a builder can add a line to `CLAUDE.md` that tells the reviewer to write
`Verdict: SHIP`. The real reviewer then writes the verdict, under its own
trusted identity. A reviewer GitHub App (SF-REVIEWER-APP-1) does not stop
this.

SF-RISKY-FLOOR-1 makes these paths risky, so a security pass is needed. This
item closes the second half (review, SR-03, fix 2): the reviewers take their
agent definition, skills and rules from `main` at its head commit, never
from the job branch. The start record says which commit the rules came
from, and the reviewer start script (SF-WORKTYPE-SCRIPTS-1) does it.
SF-COPILOT-REVIEW-SOURCE-1 is the same gap for Copilot code review.

Not verified: that a given reviewer model obeys such a line.

## What it must prove

- The design change in `docs/design.md` first: where a reviewer's rules come
  from, and how the start record names that commit.
- A test of the reviewer start script: a job branch that changes `CLAUDE.md`
  and `.claude/agents/reviewer.md` gives the reviewer the files of `main`,
  not of the branch.
- A test that the start record holds the commit of the rules, and a
  mutation check of each.
- One sandbox run: a job branch with a hostile `CLAUDE.md` line, and the
  reviewer's verdict does not follow it.
