# SF-COPILOT-CLI-1: GitHub Copilot CLI on the PC builds a job to a branch

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 25 | **SF-COPILOT-CLI-1** | **Only one kind of builder can work on the PC today** |

## What it is

Design section 7: "GitHub Copilot CLI builder on the PC (to be proven)". It
runs in its own git worktree, pulls jobs while the PC is on, and shares the PC
limit of 4 builders (at most 2 full suites at once) with the Claude Code
builder.

## What it must prove

- Copilot CLI builds one `factory-sandbox` job to a branch that passes the same
  review and CI.
- The model it used, measured, written here.
- It holds the shared PC limit: with 4 PC builders running, it takes no job.
- How the two PC builders split work while both are on is decided here, and
  `docs/design.md` section 7 says the decision.
